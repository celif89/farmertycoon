// Punkt startowy gry: łączy symulację (src/sim), grafikę (src/view) i interfejs (src/ui).
import './ui/styles.css';
import { Simulation, gameData, isHenSad, findCoop, playerFarm, shopEggRoom } from './sim/index.js';
import { addXpRaw } from './sim/progression.js';
import { startBrood } from './sim/animals.js';
import { GameView } from './view/gameView.js';
import { Hud } from './ui/hud.js';
import { Toasts, Tooltip, FlyFx } from './ui/feedback.js';
import { WindowManager, messagePanel, confirmPanel } from './ui/windows.js';
import { coopPanel, animalStatus } from './ui/panels/coop.js';
import { shopPanel } from './ui/panels/shop.js';
import { marketPanel } from './ui/panels/market.js';
import { boardPanel } from './ui/panels/board.js';
import { eventPanel } from './ui/panels/events.js';
import { buildPanel } from './ui/panels/build.js';
import { skillsPanel } from './ui/panels/skills.js';
import { newGamePanel, levelUpPanel, bankruptPanel } from './ui/panels/newgame.js';
import { debugPanel } from './ui/panels/debug.js';
import { menuPanel } from './ui/panels/menu.js';
import { Tutorial } from './ui/tutorial.js';
import { el } from './ui/dom.js';
import { saveToLocal, loadFromLocal, exportFile, importFile, clearLocal } from './ui/storage.js';
import { ERRORS, FLAVOR, HOUSE_NAMES, VILLAGER_NAMES, HEN_CLUCKS, nEggs, zl, ageText, variantName } from './ui/texts.js';

const data = gameData;
const MINUTES_PER_SECOND = data.balance.time.minutesPerDay / data.balance.time.realSecondsPerDayAtSpeed1;
const MAX_STEPS_PER_FRAME = 1500;

// Gospodarstwa do zbudowania działek (świat powstaje raz, przed wczytaniem gry).
const FARMS_META = [
  { id: 'farm1', name: data.balance.start.playerName, ownerShort: 'Ty', ownerType: 'player', color: data.balance.start.playerColor, plotId: data.balance.start.playerPlotId },
  ...data.ai.farms.map((f) => ({ ...f, ownerType: 'ai' })),
];

class Game {
  constructor() {
    this.data = data;
    this.speed = 1;
    this.lastSpeed = 1;
    this.acc = 0;
    this.hold = { eggs: 0, cash: 0 };
    this.eventQueue = [];
    this.buildMode = false;

    this.toasts = new Toasts(document.getElementById('toasts'));
    this.tooltip = new Tooltip(document.getElementById('tooltip'));
    this.fly = new FlyFx(document.getElementById('fx'));
    this.windows = new WindowManager(document.getElementById('windows'));
    this.windows.onAnyClose = () => setTimeout(() => this.showNextEvent(), 250);
    this.hud = new Hud(document.getElementById('hud'), {
      onSpeed: (s) => this.setSpeed(s),
      onMenu: () => this.windows.open(menuPanel(this)),
      onSkills: () => this.openSkills(),
      onBuild: () => this.openBuild(),
      onBoard: () => this.openPanel(boardPanel(this)),
      onEvents: () => this.openPendingEvent(),
    });
    this.view = new GameView(document.getElementById('scene'), data, FARMS_META, {
      onClick: (pick) => this.onWorldClick(pick),
      onHover: (pick) => this.onWorldHover(pick),
    });
    this.tutorial = new Tutorial(document.getElementById('tutorial'), {
      screenPos: (a) => this.view.screenPos(a === 'playerCoop' ? this.player.coops[0]?.id : a),
      focus: (a) => this.view.focusOn(a === 'playerCoop' ? this.player.coops[0]?.id : a, 26),
      onFinish: () => this.toasts.show('🎓 Samouczek ukończony! Cel: 6 kur. Potem czeka targ, kogut i sąsiedzi do wyprzedzenia.', 'good', 5000),
    });

    const saved = loadFromLocal();
    let started = false;
    if (saved) {
      try {
        const loaded = Simulation.fromSave(saved, data);
        this.startFrom(loaded);
        this.toasts.show(loaded.save.migratedFrom ? '📂 Wczytano grę z etapu 1. Witaj w nowym Kokoszkowie – obok gospodarzą Heniek i Grażyna!' : '📂 Wczytano zapisaną grę. Witaj z powrotem!', 'good', 5000);
        started = true;
      } catch (err) {
        console.warn('Zapis uszkodzony – zaczynamy od nowa.', err);
      }
    }
    if (!started) {
      this.startFrom({ sim: Simulation.newGame({}, data), save: null });
      this.setSpeed(0);
      this.windows.open(newGamePanel(this, { first: true }));
    }

    this.bindKeys();
    window.addEventListener('beforeunload', () => this.saveGame(false));
    document.addEventListener('visibilitychange', () => document.hidden && this.saveGame(false));
    this.lastTime = performance.now();
    requestAnimationFrame((t) => this.frame(t));
    setTimeout(() => document.getElementById('loading').classList.add('hidden'), 300);
  }

  // ---------- stan gry ----------
  get player() {
    return playerFarm(this.sim.state);
  }

  get playerId() {
    return this.player.id;
  }

  startFrom({ sim, save }) {
    this.sim = sim;
    this.acc = 0;
    this.hold = { eggs: 0, cash: 0 };
    this.eventQueue = [];
    this.exitBuildMode();
    this.sim.on('*', (e) => this.onSimEvent(e));
    this.view.reset(sim.state);
    this.tutorial.setStep(save?.ui?.tutorialStep ?? 0);
    this.seenEvents = new Set(save?.ui?.seenEvents ?? []);
    this.windows.close(true);
  }

  startNewGame(level, custom) {
    clearLocal();
    const seed = Date.now() % 1000000007;
    this.startFrom({ sim: Simulation.newGame({ seed, difficulty: level, customDifficulty: custom }, data), save: null });
    this.setSpeed(1);
    this.saveGame(false);
    this.toasts.show('🐣 Nowa gra! Dwie kury już czekają.', 'good');
  }

  /** Polecenie gracza – zawsze z farmId gracza. */
  dispatch(command) {
    const result = this.sim.dispatch({ farmId: this.playerId, ...command });
    if (!result.ok) this.toasts.show(`⚠️ ${ERRORS[result.error] ?? result.error}`, 'error');
    this.windows.refresh(this.frameCtx());
    return result;
  }

  setSpeed(s) {
    this.speed = s;
    if (s > 0 && s <= 4) this.lastSpeed = s;
  }

  saveText() {
    return this.sim.toSave({ ui: { tutorialStep: this.tutorial.step, seenEvents: [...(this.seenEvents ?? [])].slice(-50) } });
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

  openNewGame() {
    this.windows.open(newGamePanel(this));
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

  openPanel(panel) {
    this.windows.open(panel);
    this.windows.refresh(this.frameCtx());
  }

  openSkills() {
    this.openPanel(skillsPanel(this));
  }

  openBuild() {
    this.openPanel(buildPanel(this));
  }

  // ---------- akcje z animacją ----------
  /** Owoskop: krótka animacja lampy, potem wynik. */
  candle(coopId) {
    const coop = findCoop(this.player, coopId);
    if (!this.player.upgrades.candler || !coop?.nest.length) return this.dispatch({ type: 'candleEggs', coopId });
    const eggs = coop.nest.slice(0, 12).map(() => el('span', { class: 'candle-egg' }));
    const overlay = el('div', { class: 'candling' }, el('div', { class: 'candle-lamp' }), el('div', { class: 'candle-eggs' }, ...eggs), el('div', { class: 'candle-text' }, 'Prześwietlanie…'));
    document.getElementById('fx').append(overlay);
    eggs.forEach((e, i) => setTimeout(() => e.classList.add('lit'), 150 + i * 90));
    setTimeout(() => {
      const r = this.dispatch({ type: 'candleEggs', coopId });
      if (r.ok) {
        const res = coop.nest.slice(0, 12);
        eggs.forEach((e, i) => e.classList.add(res[i]?.fertile ? 'fertile' : 'blind'));
        overlay.querySelector('.candle-text').textContent = `Zapłodnione: ${r.events[0].fertile} z ${r.events[0].total}`;
      }
      setTimeout(() => overlay.remove(), 1500);
    }, 1300);
  }

  sellAnimal(animalId) {
    const a = this.player.animals.find((x) => x.id === animalId);
    if (!a) return;
    const young = a.stage === 'adult' && a.sex === 'hen' && a.ageDays < data.balance.hens.oldAgeDays;
    const go = () => {
      const r = this.dispatch({ type: 'sellAnimal', animalId });
      if (r.ok) this.toasts.show(`${r.events[0].item === 'oldHen' ? '🍲' : '💰'} Sprzedano: ${r.events[0].name} (${zl(r.events[0].total)}).`, 'good');
    };
    if (young) {
      const back = coopPanel(a.coopId, this);
      this.windows.open(confirmPanel('🍲 Na rosół?', `${a.name} jest jeszcze młoda (${ageText(a.ageDays)}) i dobrze się niesie. Na pewno sprzedać ją za grosze na rosół?`, () => { go(); this.openPanel(back); }, this.windows));
    } else go();
  }

  listEggs(qty) {
    if (qty <= 0) return;
    this.dispatch({ type: 'marketList', qty });
  }

  enterBuildMode() {
    this.windows.close(true);
    const n = this.view.coops.showBuildGhosts(this.player);
    if (!n) return this.toasts.show('Na działce nie ma wolnego miejsca.', 'warn');
    this.buildMode = true;
    this.view.focusOn(`slot:${this.player.plotId}:${data.map.plots[this.player.plotId].slots.find((s) => !this.player.coops.some((c) => c.slotId === s.id)).id}`, 40);
    this.toasts.show('📐 Kliknij zielony kurnik na działce, żeby go postawić. Esc – anuluj.', 'info', 5000);
  }

  exitBuildMode() {
    this.buildMode = false;
    this.view?.coops.hideBuildGhosts();
  }

  skipTime(minutes) {
    for (let i = 0; i < minutes; i++) this.sim.step();
    this.view.syncAll(this.sim.state);
  }

  debugXp(n) {
    const events = [];
    addXpRaw(data, this.player, n, 'debug', events);
    this.sim.emit(events);
  }

  debugBrood() {
    const hen = this.player.animals.find((a) => a.sex === 'hen' && a.stage === 'adult' && !a.brood);
    if (!hen) return;
    startBrood(this.sim.state, data, hen, Array.from({ length: 5 }, () => ({ fertile: true })));
    hen.brood.hatchAt = this.sim.state.time.minute + 120;
    this.toasts.show(`${hen.name} wysiaduje 5 jajek – pisklęta za 2 godziny gry.`, 'good');
  }

  // ---------- zdarzenia symulacji ----------
  isMine(e) {
    return !e.farmId || e.farmId === this.playerId;
  }

  /**
   * Okno do pokazania, gdy gracz skończy z bieżącym. isValid – czy wciąż aktualne
   * (np. oferta hurtownika nie wygasła); wieści starsze niż ~pół dnia gry przepadają.
   */
  queueEvent(panelFactory, key, isValid = null) {
    if (key && this.seenEvents.has(key)) return;
    if (key) this.seenEvents.add(key);
    const born = this.sim.state.time.minute;
    this.eventQueue.push({ panelFactory, isValid: isValid ?? (() => this.sim.state.time.minute - born < 720) });
    this.showNextEvent();
  }

  showNextEvent() {
    if (this.windows.current || this.buildMode) return;
    while (this.eventQueue.length) {
      const item = this.eventQueue.shift();
      if (!item.isValid()) continue;
      this.openPanel(item.panelFactory());
      return;
    }
  }

  pendingEvents() {
    return this.sim.state.events.active.filter((a) => (a.farmId === this.playerId || (!a.farmId && !(a.decided ?? []).includes(this.playerId))) && ['disease', 'wholesaler', 'festival', 'roofHen'].includes(a.defId));
  }

  openPendingEvent() {
    const act = this.pendingEvents()[0];
    if (!act) return;
    const def = data.events.defs[act.defId];
    const text = act.defId === 'wholesaler' ? `Hurtownik czeka: ${act.qty} jajek po ${zl(act.price)}.` : act.defId === 'roofHen' ? 'Kura wciąż siedzi na dachu kościoła! Kliknij ją.' : act.defId === 'festival' ? 'Festyn! Zgłaszasz kurę do konkursu?' : 'Kury chorują. Wezwać weterynarza?';
    this.openPanel(eventPanel({ type: 'eventHappened', defId: act.defId, eventId: act.id, title: def.title, icon: def.icon, text, qty: act.qty, price: act.price, vetPrice: data.balance.shop.vetPrice }, this));
  }

  onSimEvent(e) {
    const state = this.sim.state;
    this.view.handleEvent(e, state);
    this.tutorial.handleEvent(e, this.playerId);
    const mine = this.isMine(e);
    switch (e.type) {
      case 'dayStarted':
        this.saveGame(false);
        if (e.seasonChanged) this.toasts.show(`${data.balance.time.seasons.find((s) => s.id === e.season).icon} Zaczyna się ${data.balance.time.seasons.find((s) => s.id === e.season).name.toLowerCase()}!`, 'good', 4000);
        break;
      case 'eggsCollected': {
        if (!mine) break;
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
        if (!mine) break;
        const coins = Math.max(2, Math.min(12, Math.round(e.total)));
        const from = e.place === 'market' ? this.view.screenPos('market') : null;
        const origin = from?.visible ? from : { x: innerWidth / 2, y: innerHeight / 2 - 80 };
        this.hold.cash += e.total;
        this.fly.floatText(`+${zl(e.total)}`, { x: origin.x, y: origin.y - 40 }, 'good');
        this.fly.fly('coin', origin, this.hud.anchor('cash'), coins, {
          burst: 90,
          onEach: () => {
            this.hold.cash = Math.max(0, this.hold.cash - e.total / coins);
            this.hud.bump('cash');
          },
          onDone: () => { this.hold.cash = 0; },
        });
        if (e.limited) this.toasts.show('Krysia wzięła tylko część – dzienny limit skupu.', 'warn');
        break;
      }
      case 'bought':
        if (!mine) break;
        this.hud.bump('feed');
        this.fly.floatText(`−${zl(e.total)}`, { x: innerWidth / 2, y: innerHeight / 2 - 120 });
        if (e.credit) this.toasts.show('📒 Na zeszyt u Krysi – pamiętaj, żeby wyjść na plus!', 'warn');
        break;
      case 'feederFilled':
        if (mine) this.toasts.show(`🌾 Wsypano ${e.bags === 1 ? '1 worek' : `${e.bags} worki`} paszy do karmnika.`, 'good', 2200);
        break;
      case 'henBought': {
        if (!mine) break;
        const hen = this.player.animals.find((h) => h.id === e.henId);
        this.hud.bump('hens');
        this.toasts.show(e.rooster ? `🐓 Nowy kogut: ${hen?.name}! Rano obudzi całą wieś.` : `🐣 Nowa kura: ${hen?.name}! (${hen ? variantName(hen) : ''}) Już biega po wybiegu.`, 'good', 4000);
        break;
      }
      case 'eggsSpoiled':
        if (mine) this.toasts.show(`🤢 ${e.reason === 'nestFull' ? 'Gniazdo pełne – jajko się zmarnowało' : `${nEggs(e.count)} się zepsuło. Zbieraj częściej!`}`, 'warn');
        break;
      case 'henSad': {
        if (!mine) break;
        const hen = this.player.animals.find((h) => h.id === e.henId);
        this.toasts.show(`😢 ${hen?.name} jest bardzo smutna – nie jadła od 3 dni! Nasyp paszy.`, 'error', 5000);
        break;
      }
      case 'henBroody': {
        if (!mine) break;
        const hen = this.player.animals.find((h) => h.id === e.henId);
        this.toasts.show(`🐔 ${hen?.name} została kwoką i ${e.eggs ? `wysiaduje ${nEggs(e.eggs)}` : 'czeka na jajka'}!`, 'good', 4500);
        break;
      }
      case 'broodHatched':
      case 'incubatorHatched':
        if (mine) this.toasts.show(e.chicks ? `🐥 Pip-pip! Wykluło się ${e.chicks} z ${e.eggs} jajek!` : `🥚 Z ${e.eggs} jajek nic się nie wykluło… Bez koguta i prześwietlenia to loteria.`, e.chicks ? 'good' : 'warn', 5000);
        break;
      case 'chickGrown':
        if (mine) this.toasts.show(`🐔 Pisklę dorosło: ${e.sex === 'rooster' ? 'to kogut' : 'to kurka'} – ${e.name}!`, 'good');
        break;
      case 'eggsCandled':
        if (mine) this.toasts.show(`🔦 Zapłodnione: ${e.fertile} z ${e.total}. Możesz je odłożyć pod kwokę.`, 'good');
        break;
      case 'eggsToHatch':
        if (mine) this.toasts.show(`🥚 ${nEggs(e.count)} ${e.target === 'incubator' ? 'w inkubatorze' : 'pod kwoką'}. Wylęg za ok. 3 dni.`, 'good');
        break;
      case 'animalSold':
        break;
      case 'coopUpgraded':
        if (mine) this.toasts.show(`🔨 Kurnik rozbudowany do poziomu ${e.level}!`, 'good');
        break;
      case 'coopBuilt':
        if (mine) {
          this.toasts.show('🏗️ Nowy kurnik stoi! Kup kury, żeby go zapełnić.', 'good');
          this.exitBuildMode();
        }
        break;
      case 'upgradeBought':
        if (mine) this.toasts.show(`${data.items[e.item]?.icon ?? '✔'} Kupiono: ${data.items[e.item]?.name}.`, 'good');
        break;
      case 'skillLearned':
        if (mine) this.toasts.show(`🌳 Nowa umiejętność: ${e.name}!`, 'good');
        break;
      case 'firstTime':
        if (mine) this.fly.floatText(`⭐ ${e.title}! +${data.progression.xp.firstTime} PD`, { x: innerWidth / 2, y: innerHeight / 2 - 160 }, 'good');
        break;
      case 'levelUp':
        if (!mine) break;
        this.fly.confetti(80);
        this.hud.bump('level');
        this.queueEvent(() => levelUpPanel(this, e));
        break;
      case 'goalCompleted':
        if (!mine) break;
        this.fly.confetti(50);
        this.queueEvent(() => messagePanel(`🎉 ${e.title}!`, e.message, 'Hura!').bind(this.windows));
        break;
      case 'eventForewarned':
        if (mine) this.queueEvent(() => eventPanel(e, this), `fw:${e.eventId}`, () => this.sim.state.events.scheduled.some((x) => x.id === e.eventId));
        break;
      case 'eventHappened':
        if (mine) {
          const needsChoice = this.sim.state.events.active.some((a) => a.id === e.eventId);
          this.queueEvent(() => eventPanel(e, this), `ev:${e.eventId}:${e.farmId}`, needsChoice ? () => this.sim.state.events.active.some((a) => a.id === e.eventId) : null);
        }
        else if (e.defId === 'fox') this.toasts.show(`🦊 ${e.text}`, 'warn', 4500);
        break;
      case 'eventExpired':
      case 'eventResolved':
        if (mine && e.text && e.type === 'eventExpired') this.toasts.show(e.text, 'warn', 5000);
        if (mine && e.type === 'eventResolved' && e.defId === 'roofHen') this.queueEvent(() => messagePanel('⛪ Uratowana!', e.text, 'Hura!').bind(this.windows));
        break;
      case 'contestResult':
        if (e.playerEntered || e.winnerFarmId === this.playerId) this.queueEvent(() => messagePanel(`${e.icon} ${e.title}`, e.text, e.winnerFarmId === this.playerId ? 'Hura!' : 'Następnym razem!').bind(this.windows));
        break;
      case 'farmBankrupt':
        if (mine) this.queueEvent(() => bankruptPanel(this));
        else {
          const f = this.sim.farm(e.farmId);
          this.toasts.show(`📉 ${f.owner} zbankrutował! Wieś aż huczy od plotek.`, 'warn', 6000);
        }
        break;
      case 'gossip': {
        const at = this.view.screenPos('krysia');
        if (at?.visible && e.lines?.length) this.fly.speech(`🗣️ ${e.lines[0]}`, at, 9000, 'gossip-bubble');
        break;
      }
      case 'roosterCrow': {
        if (!mine) break;
        const r = this.view.hens.crow(this.player, e.coopId);
        const at = r && this.view.screenPos(r.id);
        if (at?.visible) this.fly.speech('Kukuryku! 🐓', at, 1800);
        break;
      }
      case 'marketOpened':
        if (this.player.level >= 2) this.toasts.show(e.festival ? '🎪 Festynowy targ otwarty!' : '🧺 Targ otwarty! Kliknij plac przy kościele, żeby wystawić jajka.', 'info', 3500);
        break;
      default:
    }
  }

  // ---------- świat 3D: klik i podpowiedzi ----------
  onWorldClick(pick) {
    if (this.buildMode) {
      if (pick?.type === 'buildSlot') {
        const price = data.buildings.coop.newCoopCost;
        this.windows.open(confirmPanel('🏗️ Nowy kurnik', `Postawić tu mały kurnik za ok. ${zl(price)}?`, () => this.dispatch({ type: 'buildCoop', slotId: pick.slotId }), this.windows));
      }
      return;
    }
    if (!pick) return;
    switch (pick.type) {
      case 'coop':
        if (pick.farmId === this.playerId) this.openPanel(coopPanel(pick.id, this));
        else this.toasts.show(`To kurnik: ${this.sim.farm(pick.farmId).owner}. Podglądać można, ruszać nie! 😉`, 'info');
        break;
      case 'shop':
      case 'krysia':
        this.openPanel(shopPanel(this));
        break;
      case 'market':
        this.openPanel(marketPanel(this));
        break;
      case 'board':
        this.openPanel(boardPanel(this));
        break;
      case 'roofHen': {
        const act = this.sim.state.events.active.find((a) => a.defId === 'roofHen' && a.henId === pick.id);
        if (act && pick.farmId === this.playerId) this.dispatch({ type: 'eventChoice', eventId: act.id, choice: 'rescue' });
        else this.toasts.show('To nie twoja kura – niech właściciel sam ją ściąga! 😄', 'info');
        break;
      }
      case 'hen': {
        const a = this.view.hens.poke(pick.id);
        const at = a && this.view.screenPos(pick.id);
        if (at) this.fly.speech(HEN_CLUCKS[Math.floor(Math.random() * HEN_CLUCKS.length)], at);
        break;
      }
      default:
    }
  }

  tooltipFor(pick) {
    const state = this.sim.state;
    const tip = (t) => `<div class="tip">${t}</div>`;
    switch (pick.type) {
      case 'coop': {
        const farm = this.sim.farm(pick.farmId);
        const coop = findCoop(farm, pick.id);
        if (!coop) return null;
        const animals = farm.animals.filter((h) => h.coopId === coop.id);
        if (farm.id !== this.playerId) return `<b>🐔 Kurnik: ${farm.owner}</b><br>Poziom ${coop.level}, zwierząt: ${animals.length}${coop.sickUntil > state.time.minute ? '<br>🤒 Chore kury!' : ''}`;
        return `<b>🐔 ${pick.part === 'feeder' ? 'Karmnik' : `Kurnik (poziom ${coop.level})`}</b><br>Zwierząt: ${animals.length} · W gnieździe: ${nEggs(coop.nest.length)}<br>Karmnik: ${Math.round(coop.feeder)} porcji${tip('Kliknij, aby otworzyć kurnik')}`;
      }
      case 'shop':
        return `<b>🏪 Sklep spożywczy „U Krysi”</b><br>Skup jajek (dziś weźmie jeszcze ${shopEggRoom(state, data, this.player)}), pasza, kury, narzędzia.${tip('Kliknij, aby handlować')}`;
      case 'hen':
      case 'roofHen': {
        const farm = this.sim.farm(pick.farmId);
        const a = farm?.animals.find((h) => h.id === pick.id);
        if (!a) return null;
        const coop = findCoop(farm, a.coopId);
        const { text } = animalStatus(a, data, coop, state.time.minute);
        const kind = a.stage === 'chick' ? 'pisklę' : a.sex === 'rooster' ? `${variantName(a)} kogut` : `${variantName(a)} kura`;
        const owner = farm.id === this.playerId ? '' : ` · ${farm.owner}`;
        return `<b>${a.name}</b> <span class="tip">(${kind}, ${ageText(a.ageDays)}${owner})</span><br>${text}${isHenSad(a, data) ? '<br>Potrzebuje paszy!' : ''}${tip(pick.type === 'roofHen' ? 'Kliknij, żeby ją ściągnąć z dachu!' : 'Kliknij – ko ko!')}`;
      }
      case 'house':
        return `<b>🏠 ${HOUSE_NAMES[pick.index % HOUSE_NAMES.length]}</b>${tip('Sąsiedzi. Kupują jajka u Krysi i na targu.')}`;
      case 'farmHouse': {
        const f = this.sim.farm(pick.farmId);
        return `<b>🏡 ${f.name}</b><br>Poziom ${f.level}, reputacja ${Math.round(f.reputation)}${f.bankrupt ? '<br>☠️ Zbankrutował' : ''}`;
      }
      case 'farmer': {
        const f = this.sim.farm(pick.farmId);
        return `<b>${f.owner}</b>${tip(f.stall.egg ? `Niesie jajka na targ (${f.stall.egg} szt.)` : 'Krząta się po gospodarstwie.')}`;
      }
      case 'villager':
        return `<b>${VILLAGER_NAMES[pick.seed % VILLAGER_NAMES.length]}</b>${tip('Spaceruje po wsi i plotkuje.')}`;
      case 'buildSlot':
        return `<b>📐 Wolne miejsce na kurnik</b>${tip('Kliknij, żeby postawić tu nowy kurnik')}`;
      default:
        return FLAVOR[pick.type] ? `<b>${FLAVOR[pick.type].split('.')[0]}</b>${tip(FLAVOR[pick.type].split('.').slice(1).join('.').trim())}` : null;
    }
  }

  onWorldHover(pick) {
    this.hoverPick = pick;
    this.updateTooltip();
  }

  updateTooltip() {
    if (this.windows.current || !this.hoverPick) return this.tooltip.hide(!this.hoverPick ? false : true);
    this.tooltip.show(this.tooltipFor(this.hoverPick));
  }

  // ---------- klawiatura ----------
  bindKeys() {
    window.addEventListener('keydown', (e) => {
      if (e.target && ['INPUT', 'TEXTAREA'].includes(e.target.tagName)) return;
      if (e.key === 'F9') {
        e.preventDefault();
        this.openPanel(debugPanel(this));
        return;
      }
      if (this.windows.current?.panel.modal) return;
      if (e.code === 'Space') {
        e.preventDefault();
        this.setSpeed(this.speed === 0 ? this.lastSpeed : 0);
      } else if (e.key === '1') this.setSpeed(1);
      else if (e.key === '2') this.setSpeed(2);
      else if (e.key === '3') this.setSpeed(4);
      else if (e.key === 'k' || e.key === 'K') this.windows.isOpen('skills') ? this.windows.close() : this.openSkills();
      else if (e.key === 'b' || e.key === 'B') this.windows.isOpen('build') ? this.windows.close() : this.openBuild();
      else if (e.key === 'Escape') {
        if (this.buildMode) {
          this.exitBuildMode();
          this.toasts.show('Budowa anulowana.', 'info');
        } else if (!this.windows.current) this.windows.open(menuPanel(this));
      }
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
    this.hud.update(ctx.state, data, this.player, ctx.minute, this.speed, { holdEggs: this.hold.eggs, holdCash: this.hold.cash, pendingEvents: this.pendingEvents().length });
    this.tutorial.update(!!this.windows.current);

    this.uiTimer = (this.uiTimer ?? 0) - dt;
    if (this.uiTimer <= 0) {
      this.uiTimer = 0.2;
      this.windows.refresh(ctx);
      this.updateTooltip();
      this.showNextEvent();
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
