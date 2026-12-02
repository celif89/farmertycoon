// Punkt startowy gry: łączy symulację (src/sim), grafikę (src/view) i interfejs (src/ui).
import './ui/styles.css';
import { Simulation, gameData, isHenSad, findCoop, isDaytimeForHens } from './sim/index.js';
import { GameView } from './view/gameView.js';
import { Hud } from './ui/hud.js';
import { Toasts, Tooltip, FlyFx } from './ui/feedback.js';
import { WindowManager, coopPanel, shopPanel, menuPanel, confirmPanel, messagePanel, henStatus } from './ui/windows.js';
import { Tutorial } from './ui/tutorial.js';
import { saveToLocal, loadFromLocal, exportFile, importFile, clearLocal } from './ui/storage.js';
import { ERRORS, FLAVOR, HOUSE_NAMES, VILLAGER_NAMES, HEN_CLUCKS, VARIANT_NAMES, nEggs, zl } from './ui/texts.js';

const data = gameData;
const SPEEDS = data.balance.time.speeds; // [0, 1, 2, 4]
const MINUTES_PER_SECOND = data.balance.time.minutesPerDay / data.balance.time.realSecondsPerDayAtSpeed1;
const MAX_STEPS_PER_FRAME = 400;

class Game {
  constructor() {
    this.speed = 1;
    this.lastSpeed = 1;
    this.acc = 0; // ułamek minuty gry „w drodze” do następnego kroku
    this.hold = { eggs: 0, cash: 0 }; // wartości wstrzymane w HUD, dopóki nie dolecą efekty

    this.toasts = new Toasts(document.getElementById('toasts'));
    this.tooltip = new Tooltip(document.getElementById('tooltip'));
    this.fly = new FlyFx(document.getElementById('fx'));
    this.windows = new WindowManager(document.getElementById('windows'));
    this.hud = new Hud(document.getElementById('hud'), {
      onSpeed: (s) => this.setSpeed(s),
      onMenu: () => this.windows.open(menuPanel(this)),
    });

    this.view = new GameView(document.getElementById('scene'), {
      onClick: (pick) => this.onWorldClick(pick),
      onHover: (pick, at) => this.onWorldHover(pick, at),
    });

    this.tutorial = new Tutorial(document.getElementById('tutorial'), {
      screenPos: (a) => this.view.screenPos(a),
      focus: (a) => this.view.focusOn(a),
      onFinish: () => this.toasts.show('🎓 Samouczek ukończony! Dalej radzisz sobie sam(a). Cel: 6 kur!', 'good', 5000),
    });

    // Wczytaj zapis z przeglądarki albo zacznij nową grę.
    const saved = loadFromLocal();
    let started = false;
    if (saved) {
      try {
        this.startFrom(Simulation.fromSave(saved, data));
        this.toasts.show('📂 Wczytano zapisaną grę. Witaj z powrotem!', 'good');
        started = true;
      } catch (err) {
        console.warn('Zapis uszkodzony – zaczynamy od nowa.', err);
      }
    }
    if (!started) this.startFrom({ sim: Simulation.newGame({}, data), save: null });

    this.bindKeys();
    window.addEventListener('beforeunload', () => this.saveGame(false));
    document.addEventListener('visibilitychange', () => document.hidden && this.saveGame(false));

    this.lastTime = performance.now();
    requestAnimationFrame((t) => this.frame(t));
    setTimeout(() => document.getElementById('loading').classList.add('hidden'), 300);
  }

  // ---------- stan gry ----------
  startFrom({ sim, save }) {
    this.sim = sim;
    this.acc = 0;
    this.hold = { eggs: 0, cash: 0 };
    this.sim.on('*', (e) => this.onSimEvent(e));
    this.view.reset(sim.state, data);
    this.tutorial.setStep(save?.ui?.tutorialStep ?? 0);
    this.windows.close();
  }

  dispatch(command) {
    const result = this.sim.dispatch(command);
    if (!result.ok) {
      this.toasts.show(`⚠️ ${ERRORS[result.error] ?? result.error}`, 'error');
    }
    this.windows.refresh(this.frameCtx());
    return result;
  }

  setSpeed(s) {
    this.speed = s;
    if (s > 0) this.lastSpeed = s;
  }

  saveText() {
    return this.sim.toSave({ ui: { tutorialStep: this.tutorial.step } });
  }

  saveGame(notify) {
    if (!this.sim) return;
    const ok = saveToLocal(this.saveText());
    if (notify) this.toasts.show(ok ? '💾 Gra zapisana.' : '⚠️ Nie udało się zapisać gry w przeglądarce.', ok ? 'good' : 'error');
  }

  loadGame() {
    const text = loadFromLocal();
    if (!text) return this.toasts.show('Brak zapisanej gry w tej przeglądarce.', 'warn');
    try {
      this.startFrom(Simulation.fromSave(text, data));
      this.toasts.show('📂 Gra wczytana.', 'good');
    } catch (err) {
      this.toasts.show(`⚠️ ${err.message}`, 'error');
    }
  }

  confirmNewGame() {
    this.windows.open(confirmPanel('🆕 Nowa gra', 'Na pewno zacząć od nowa? Obecna gra zostanie nadpisana.', () => {
      clearLocal();
      const seed = Date.now() % 1000000007;
      this.startFrom({ sim: Simulation.newGame({ seed }, data), save: null });
      this.saveGame(false);
      this.toasts.show('🐣 Nowa gra! Dwie kury już czekają.', 'good');
    }, this));
  }

  exportSave() {
    exportFile(this.saveText(), this.sim.day);
    this.toasts.show('⬇️ Zapis pobrany jako plik.', 'good');
  }

  async importSave() {
    try {
      const text = await importFile();
      if (!text) return;
      this.startFrom(Simulation.fromSave(text, data));
      this.saveGame(false);
      this.toasts.show('⬆️ Zapis zaimportowany.', 'good');
    } catch (err) {
      this.toasts.show(`⚠️ ${err.message}`, 'error');
    }
  }

  restartTutorial() {
    this.windows.close();
    this.tutorial.setStep(0);
  }

  // ---------- zdarzenia symulacji ----------
  onSimEvent(e) {
    const state = this.sim.state;
    this.view.handleEvent(e, state, data);
    this.tutorial.handleEvent(e);
    switch (e.type) {
      case 'dayStarted':
        this.saveGame(false);
        this.toasts.show(`🌄 Dzień ${e.day}. Gra zapisana automatycznie.`, 'info', 2500);
        break;
      case 'eggsCollected': {
        const from = this.view.screenPos(`nest:${e.coopId}`);
        if (from) {
          this.hold.eggs += e.count;
          const per = Math.ceil(e.count / Math.min(e.count, 14));
          this.fly.fly('egg', from, this.hud.anchor('eggs'), e.count, {
            onEach: () => {
              this.hold.eggs = Math.max(0, this.hold.eggs - per);
              this.hud.bump('eggs');
            },
            onDone: () => { this.hold.eggs = 0; },
          });
        }
        break;
      }
      case 'sold': {
        // monety wylatują z okna sklepu (środek ekranu) do licznika gotówki
        const coins = Math.max(3, Math.min(14, Math.round(e.total)));
        this.hold.cash += e.total;
        this.fly.floatText(`+${zl(e.total)}`, { x: innerWidth / 2, y: innerHeight / 2 - 120 }, 'good');
        this.fly.fly('coin', { x: innerWidth / 2, y: innerHeight / 2 - 80 }, this.hud.anchor('cash'), coins, {
          burst: 90,
          onEach: () => {
            this.hold.cash = Math.max(0, this.hold.cash - e.total / coins);
            this.hud.bump('cash');
          },
          onDone: () => { this.hold.cash = 0; },
        });
        break;
      }
      case 'bought':
        this.hud.bump('feed');
        this.fly.floatText(`−${zl(e.total)}`, { x: innerWidth / 2, y: innerHeight / 2 - 120 });
        break;
      case 'feederFilled':
        this.toasts.show(`🌾 Wsypano ${e.bags === 1 ? '1 worek' : `${e.bags} worki`} paszy do karmnika.`, 'good', 2200);
        break;
      case 'henBought': {
        const hen = state.hens.find((h) => h.id === e.henId);
        this.hud.bump('hens');
        this.toasts.show(`🐣 Nowa kura: ${hen?.name}! (${VARIANT_NAMES[hen?.variant] ?? ''}) Już biega po wybiegu.`, 'good', 4000);
        break;
      }
      case 'eggsSpoiled':
        this.toasts.show(`🤢 ${e.reason === 'nestFull' ? 'Gniazdo pełne – jajko się zmarnowało' : `${nEggs(e.count)} się zepsuło. Zbieraj częściej!`}`, 'warn');
        break;
      case 'henSad': {
        const hen = state.hens.find((h) => h.id === e.henId);
        this.toasts.show(`😢 ${hen?.name} jest bardzo smutna – nie jadła od 3 dni! Nasyp paszy.`, 'error', 5000);
        break;
      }
      case 'goalCompleted':
        this.windows.open(messagePanel(`🎉 ${e.title}!`, e.message, 'Hura!').bind(this.windows));
        this.view.effects.sparkle(this.view.world.coops.coop1.object.position.clone().setY(3), 24);
        break;
      default:
    }
  }

  // ---------- świat 3D: klik i podpowiedzi ----------
  onWorldClick(pick) {
    if (pick.type === 'coop') {
      this.windows.open(coopPanel(pick.id, this));
      this.windows.refresh(this.frameCtx());
    } else if (pick.type === 'shop') {
      this.windows.open(shopPanel(pick.villageId, this));
      this.windows.refresh(this.frameCtx());
    } else if (pick.type === 'hen') {
      const a = this.view.hens.poke(pick.id);
      const at = a && this.view.screenPos(pick.id);
      if (at) this.fly.speech(HEN_CLUCKS[Math.floor(Math.random() * HEN_CLUCKS.length)], at);
    }
  }

  tooltipFor(pick) {
    const state = this.sim.state;
    const tip = (t) => `<div class="tip">${t}</div>`;
    switch (pick.type) {
      case 'coop': {
        const coop = findCoop(state, pick.id);
        if (!coop) return null;
        const hens = state.hens.filter((h) => h.coopId === coop.id).length;
        const cap = data.buildings[coop.type].feederCapacityPortions;
        return `<b>🐔 ${pick.part === 'feeder' ? 'Karmnik' : 'Kurnik'}</b><br>Kury: ${hens}/${data.buildings[coop.type].capacity} · W gnieździe: ${nEggs(coop.nest.length)}<br>Karmnik: ${coop.feeder}/${cap} porcji${tip('Kliknij, aby otworzyć kurnik')}`;
      }
      case 'shop':
        return `<b>🏪 Sklep spożywczy „U Krysi”</b><br>Skup jajek, pasza, kury nioski.${tip('Kliknij, aby handlować')}`;
      case 'hen': {
        const hen = state.hens.find((h) => h.id === pick.id);
        if (!hen) return null;
        const coop = findCoop(state, hen.coopId);
        const { text } = henStatus(hen, data, coop, isDaytimeForHens(state.time.minute, data));
        return `<b>${hen.name}</b> <span class="tip">(${VARIANT_NAMES[hen.variant]} kura)</span><br>${text}${isHenSad(hen, data) ? '<br>Potrzebuje paszy!' : ''}${tip('Kliknij – ko ko!')}`;
      }
      case 'house':
        return `<b>🏠 ${HOUSE_NAMES[pick.index % HOUSE_NAMES.length]}</b>${tip('Sąsiedzi. Kiedyś będą od ciebie kupować.')}`;
      case 'villager':
        return `<b>${VILLAGER_NAMES[pick.seed % VILLAGER_NAMES.length]}</b>${tip('Spaceruje po wsi i plotkuje.')}`;
      default:
        return FLAVOR[pick.type] ? `<b>${FLAVOR[pick.type].split('.')[0]}</b>${tip(FLAVOR[pick.type].split('.').slice(1).join('.').trim())}` : null;
    }
  }

  onWorldHover(pick, at) {
    this.hoverPick = pick;
    this.hoverAt = at;
    if (!pick) this.tooltip.hide();
  }

  // ---------- klawiatura ----------
  bindKeys() {
    window.addEventListener('keydown', (e) => {
      if (e.target && ['INPUT', 'TEXTAREA'].includes(e.target.tagName)) return;
      if (e.code === 'Space') {
        e.preventDefault();
        this.setSpeed(this.speed === 0 ? this.lastSpeed : 0);
      } else if (e.key === '1') this.setSpeed(1);
      else if (e.key === '2') this.setSpeed(2);
      else if (e.key === '3') this.setSpeed(4);
      else if (e.key === 'Escape' && !this.windows.current) this.windows.open(menuPanel(this));
    });
  }

  // ---------- pętla gry ----------
  frameCtx() {
    return { state: this.sim.state, data, minute: this.sim.state.time.minute + this.acc };
  }

  frame(now) {
    const dt = Math.min(0.1, (now - this.lastTime) / 1000);
    this.lastTime = now;

    // Stały krok symulacji: 1 minuta gry; liczba kroków zależy od czasu i prędkości.
    this.acc += dt * this.speed * MINUTES_PER_SECOND;
    let steps = Math.floor(this.acc);
    if (steps > MAX_STEPS_PER_FRAME) {
      steps = MAX_STEPS_PER_FRAME;
      this.acc = steps;
    }
    for (let i = 0; i < steps; i++) this.sim.step();
    this.acc -= steps;

    const ctx = this.frameCtx();
    this.view.update(dt, { ...ctx, speed: this.speed });
    this.hud.update(ctx.state, data, ctx.minute, this.speed, { holdEggs: this.hold.eggs, holdCash: this.hold.cash });
    this.tutorial.update(!!this.windows.current);

    this.uiTimer = (this.uiTimer ?? 0) - dt;
    if (this.uiTimer <= 0) {
      this.uiTimer = 0.2;
      this.windows.refresh(ctx);
      if (this.windows.current) this.tooltip.hide();
      else if (this.hoverPick && this.hoverAt) this.tooltip.show(this.tooltipFor(this.hoverPick), this.hoverAt.x, this.hoverAt.y);
    }
    requestAnimationFrame((t) => this.frame(t));
  }
}

window.addEventListener('DOMContentLoaded', () => {
  try {
    window.game = new Game();
  } catch (err) {
    console.error(err);
    document.getElementById('loading').innerHTML = `<div class="logo">Ups!</div><div>Gra nie mogła się uruchomić: ${err.message}</div><div style="font-size:14px;margin-top:8px">Spróbuj odświeżyć stronę albo użyj innej przeglądarki (z obsługą WebGL).</div>`;
  }
});
