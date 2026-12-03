// Punkt startowy gry: łączy symulację (src/sim), grafikę (src/view) i interfejs (src/ui).
import './ui/styles.css';
import { Simulation, gameData, isHenSad, findCoop, playerFarm, shopEggRoom, isMarketOpen, nextMarketDay, dayStartMinute, plotDef, plotOwner, plotPrice, plotArea, breedDef } from './sim/index.js';
import { addXpRaw } from './sim/progression.js';
import { startBrood } from './sim/animals.js';
import { createAnimal } from './sim/state.js';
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
import { ordersPanel } from './ui/panels/orders.js';
import { plotPanel } from './ui/panels/plot.js';
import { helperPanel } from './ui/panels/helper.js';
import { collectorPanel } from './ui/panels/collector.js';
import { bookPanel } from './ui/panels/book.js';
import { statsPanel, henCardPanel } from './ui/panels/stats.js';
import { Tutorial } from './ui/tutorial.js';
import { el } from './ui/dom.js';
import { saveToLocal, loadFromLocal, exportFile, importFile, clearLocal } from './ui/storage.js';
import { ERRORS, FLAVOR, HOUSE_NAMES, VILLAGER_NAMES, HEN_CLUCKS, nEggs, zl, ageText, animalKind, breedName, rarityInfo } from './ui/texts.js';

const data = gameData;
const MINUTES_PER_SECOND = data.balance.time.minutesPerDay / data.balance.time.realSecondsPerDayAtSpeed1;
const MAX_STEPS_PER_FRAME = 1500;
// Przewijanie („Przewiń do…”): ile minut gry liczymy w jednej klatce.
const SKIP_STEPS_PER_FRAME = 180;
// Panel testowy F9 tylko w trybie deweloperskim albo z ?debug=1 w adresie.
const DEBUG = import.meta.env.DEV || new URLSearchParams(location.search).get('debug') === '1';
// Zdarzenia, przy których gra sama zwalnia do ×1 i przerywa przewijanie.
const IMPORTANT = new Set(['levelUp', 'rareHatched', 'henBroody', 'auctionAnnounced', 'goalCompleted', 'farmBankrupt']);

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

    this.skip = null;
    this.uiScale = 1;
    try { this.uiScale = Number(localStorage.getItem('kokoszkowo.uiScale')) || 1; } catch { /* brak */ }
    this.setUiScale(this.uiScale);
    this.toasts = new Toasts(document.getElementById('toasts'), document.getElementById('bell-panel'));
    this.toasts.dayLabel = () => (this.sim ? `d${this.sim.calendar.day} ${String(Math.floor(this.sim.calendar.hour)).padStart(2, '0')}:00` : '');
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
      onSkip: (kind) => this.startSkip(kind),
      onBell: () => this.toasts.toggleBell(),
      onOrders: (id) => this.openPanel(ordersPanel(this, typeof id === 'string' ? id : null)),
      onBook: () => this.openPanel(bookPanel(this)),
      onStats: (tab) => this.openStats(tab),
      onPlot: (id) => this.openPlot(id),
      onHelper: () => this.openPanel(helperPanel(this)),
    });
    this.view = new GameView(document.getElementById('scene'), data, FARMS_META, {
      onClick: (pick) => this.onWorldClick(pick),
      onHover: (pick) => this.onWorldHover(pick),
    });
    this.tutorial = new Tutorial(document.getElementById('tutorial'), {
      screenPos: (a) => this.view.screenPos(a === 'playerCoop' ? this.player.coops[0]?.id : a),
      focus: (a) => this.view.focusOn(a === 'playerCoop' ? this.player.coops[0]?.id : a, 26),
      onFinish: () => this.toasts.show('🎓 Samouczek ukończony! Cel: 6 kur. Potem czeka targ, kogut, zamówienia i sąsiedzi do wyprzedzenia.', 'good', 5000),
    });

    const saved = loadFromLocal();
    let started = false;
    if (saved) {
      try {
        const loaded = Simulation.fromSave(saved, data);
        this.startFrom(loaded);
        this.toasts.show(loaded.save.migratedFrom ? '📂 Wczytano starszy zapis. Kokoszkowo urosło: są zamówienia, rasy kur i działki na sprzedaż!' : '📂 Wczytano zapisaną grę. Witaj z powrotem!', 'good', 5000);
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
    if (s > 0 && s <= 8) this.lastSpeed = s;
    if (this.skip) this.stopSkip();
  }

  setUiScale(v) {
    this.uiScale = v;
    document.documentElement.style.setProperty('--ui-scale', String(v));
    try { localStorage.setItem('kokoszkowo.uiScale', String(v)); } catch { /* brak */ }
  }

  // ---------- przewijanie czasu ----------
  /** Cel przewijania: minuta gry, do której liczymy (albo null, gdy nie ma do czego). */
  skipTarget(kind) {
    const st = this.sim.state;
    const MPD = data.balance.time.minutesPerDay;
    const now = st.time.minute;
    if (kind === 'morning') {
      const day = Math.floor(now / MPD) + 1;
      let t = dayStartMinute(day, data) + 6 * 60;
      if (t <= now) t += MPD;
      return t;
    }
    if (kind === 'market') {
      if (isMarketOpen(st)) return null;
      const md = nextMarketDay(st, data);
      return md ? dayStartMinute(md, data) + 6 * 60 : null;
    }
    if (kind === 'hatch') {
      const times = this.player.animals.filter((a) => a.brood?.eggs.length).map((a) => a.brood.hatchAt);
      if (this.player.incubator.eggs.length) times.push(this.player.incubator.hatchAt);
      return times.length ? Math.max(...times) + 1 : null;
    }
    return null;
  }

  startSkip(kind) {
    const target = this.skipTarget(kind);
    if (target === null) {
      const msg = { market: 'Targ jest właśnie otwarty!', hatch: 'Teraz nic się nie wykluwa – najpierw podłóż jajka pod kwokę albo do inkubatora.' }[kind] ?? 'Nie ma do czego przewijać.';
      return this.toasts.show(msg, 'info');
    }
    this.windows.close();
    this.skip = { kind, target, stopReason: null };
    document.body.classList.add('skipping');
  }

  stopSkip(reason = null) {
    if (!this.skip) return;
    this.skip = null;
    document.body.classList.remove('skipping');
    this.speed = 1;
    this.lastSpeed = 1;
    if (reason) this.toasts.show(`⏸️ Przewijanie zatrzymane: ${reason}`, 'info', 3000);
  }

  /** Ważne zdarzenie: przerwij przewijanie i zwolnij do ×1, żeby gracz to zauważył. */
  attention(reason) {
    if (this.skip) this.stopSkip(reason);
    else if (this.speed > 1) {
      this.speed = 1;
      this.toasts.show(`🐢 Zwalniam do ×1: ${reason}`, 'info', 2500, { quiet: true });
    }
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
    this.view.coops.startPlacement();
    this.buildMode = true;
    this.placeHint = el('div', { class: 'place-hint' }, '📐 Wybierz miejsce na swojej działce: ', el('b', {}, 'klik'), ' – postaw, ', el('b', {}, 'R'), ' – obróć, ', el('b', {}, 'Esc'), ' – anuluj');
    document.getElementById('fx').append(this.placeHint);
    this.view.focusOn(this.player.coops[0]?.id, 46);
  }

  exitBuildMode() {
    this.buildMode = false;
    this.view?.coops.stopPlacement();
    this.placeHint?.remove();
    this.placeHint = null;
  }

  placeCoop() {
    const g = this.view.coops.ghost;
    if (!g?.pos) return;
    if (!g.valid) return this.toasts.show(`⚠️ ${ERRORS[g.reason] ?? 'Tu nie można budować.'}`, 'error', 2000);
    this.dispatch({ type: 'buildCoop', plotId: g.plotId, x: g.pos.x, z: g.pos.z, rot: g.rot });
  }

  /** Sprzątanie z krótką animacją miotły nad kurnikiem. */
  cleanCoop(coopId) {
    const at = this.view.screenPos(coopId);
    const go = () => this.dispatch({ type: 'cleanCoop', coopId });
    if (!at?.visible) return go();
    const broom = el('div', { class: 'broom-fx' }, '🧹');
    broom.style.left = `${at.x}px`;
    broom.style.top = `${at.y}px`;
    document.getElementById('fx').append(broom);
    setTimeout(() => { broom.remove(); go(); }, 750);
  }

  openPlot(plotId) {
    this.openPanel(plotPanel(plotId, this));
  }

  openCollector() {
    this.openPanel(collectorPanel(this));
    this.view.focusOn('van', 30);
  }

  openStats(tab) {
    if (this.windows.isOpen('stats') && !tab) return this.windows.close();
    this.openPanel(statsPanel(this, typeof tab === 'string' ? tab : undefined));
  }

  openHenCard(animalId) {
    this.openPanel(henCardPanel(this, animalId));
  }

  debugRareHatch(breed) {
    const hen = this.player.animals.find((a) => a.sex === 'hen' && a.stage === 'adult' && !a.brood);
    if (!hen) return;
    startBrood(this.sim.state, data, hen, [{ fertile: true, breed, sire: breed, motherId: hen.id }]);
    hen.brood.hatchAt = this.sim.state.time.minute + 30;
    this.toasts.show(`${hen.name} wysiaduje jajko rasy ${breedName(data, breed)} – wylęg za pół godziny gry.`, 'good');
  }

  debugGiveBreed(breed) {
    const coop = this.player.coops[0];
    createAnimal(this.sim.state, data, this.player, coop.id, { breed, origin: 'collector' });
    this.view.syncAll(this.sim.state);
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
    return this.sim.state.events.active.filter((a) => (a.farmId === this.playerId || (!a.farmId && !(a.decided ?? []).includes(this.playerId))) && ['disease', 'wholesaler', 'festival', 'roofHen', 'collector'].includes(a.defId));
  }

  openPendingEvent() {
    const act = this.pendingEvents()[0];
    if (!act) return;
    if (act.defId === 'collector') return this.openCollector();
    const def = data.events.defs[act.defId];
    const text = act.defId === 'wholesaler' ? `Hurtownik czeka: ${act.qty} jajek po ${zl(act.price)}.` : act.defId === 'roofHen' ? 'Kura wciąż siedzi na dachu kościoła! Kliknij ją.' : act.defId === 'festival' ? 'Festyn! Zgłaszasz kurę do konkursu?' : 'Kury chorują. Wezwać weterynarza?';
    this.openPanel(eventPanel({ type: 'eventHappened', defId: act.defId, eventId: act.id, title: def.title, icon: def.icon, text, qty: act.qty, price: act.price, vetPrice: data.balance.shop.vetPrice }, this));
  }

  onSimEvent(e) {
    const state = this.sim.state;
    this.view.handleEvent(e, state);
    this.tutorial.handleEvent(e, this.playerId);
    const mine = this.isMine(e);
    if (mine && IMPORTANT.has(e.type)) this.attention({ levelUp: 'nowy poziom!', rareHatched: 'wykluło się coś rzadkiego!', henBroody: 'kura została kwoką', auctionAnnounced: 'licytacja działki', goalCompleted: 'cel osiągnięty', farmBankrupt: 'bankructwo' }[e.type]);
    if ((e.type === 'eventHappened' || e.type === 'eventForewarned') && !e.minor && (mine || (e.defId === 'fox' && e.farmId === this.playerId))) this.attention(e.title ?? 'zdarzenie we wsi');
    if (e.type === 'orderNew' && e.urgent && this.skip) this.stopSkip('pilne zamówienie we wsi');
    if (this.skip && e.type === 'broodHatched' && mine && this.skip.kind !== 'hatch') this.stopSkip('pisklęta się wykluły');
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
        this.toasts.show(e.rooster ? `🐓 Nowy kogut: ${hen?.name}! Rano obudzi całą wieś.` : `🐣 Nowa kura: ${hen?.name}! (${hen ? animalKind(data, hen) : ''})`, 'good', 3500);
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
      case 'animalMoved': {
        if (!mine) break;
        const a = this.player.animals.find((x) => x.id === e.animalId);
        const idx = this.player.coops.findIndex((c) => c.id === e.coopId);
        this.toasts.show(`➡️ ${a?.name ?? 'Zwierzę'} przeprowadza się do kurnika ${idx + 1}.`, 'info', 2200);
        break;
      }
      case 'waterEmpty':
        if (mine) this.toasts.show('💧 Poidło puste! Bez wody kury niosą się gorzej.', 'warn', 4000);
        break;
      case 'coopCleaned':
        if (mine) this.toasts.show(e.byHelper ? '🧹 Pomocnik posprzątał kurnik.' : '🧹 Czysto! Świeża słoma pachnie latem.', 'good', 2200, { quiet: !!e.byHelper });
        break;
      case 'waterRefilled':
        if (mine && !e.byHelper) this.toasts.show('💧 Poidło pełne.', 'good', 1800);
        break;
      case 'rareHatched': {
        if (!mine) break;
        const b = breedDef(data, e.breed);
        const r = rarityInfo(data, e.breed);
        this.fly.confetti(e.rarity === 'legendary' ? 160 : 60);
        this.view.focusOn(e.coopId, 18);
        this.queueEvent(() => messagePanel(`${e.rarity === 'legendary' ? '🌟' : '✨'} ${r.name} pisklę!`, `Wykluła się ${b.name}${e.upgraded ? ' – rzadsza niż rodzice! Dobra krew się odezwała.' : '.'} ${e.rarity === 'legendary' ? 'Cała wieś przyszła zobaczyć to cudo! Złotopióra znosi złote jajka.' : e.rarity === 'rare' ? 'Sąsiedzi zaglądają przez płot – takiej kury tu dawno nie było!' : 'Jej jajka są rasowe i droższe. Kolekcjoner też chętnie kupi.'} Zapisano w Księdze kur.`, 'Wspaniale!').bind(this.windows));
        break;
      }
      case 'orderNew':
        if (this.player.level >= 2 || this.sim.state.orders.active.length <= 3) this.toasts.show(`📜 Nowe zamówienie: ${e.client}${e.urgent ? ' (pilne!)' : ''}`, 'info', 2600, { quiet: this.speed > 2 });
        break;
      case 'orderAccepted':
        if (!mine) this.toasts.show(`📜 ${this.sim.farm(e.farmId).owner} – przyjęte zamówienie: ${e.client}.`, 'info', 2500, { quiet: true });
        break;
      case 'orderDone':
        if (mine) {
          this.hold.cash += e.total;
          this.fly.floatText(`+${zl(e.total)}`, { x: innerWidth / 2, y: innerHeight / 2 - 100 }, 'good');
          this.fly.fly('coin', { x: innerWidth / 2, y: innerHeight / 2 - 60 }, this.hud.anchor('cash'), 8, { onEach: () => { this.hold.cash = Math.max(0, this.hold.cash - e.total / 8); this.hud.bump('cash'); }, onDone: () => { this.hold.cash = 0; } });
          this.toasts.show(`✅ ${e.client} dziękuje! Zamówienie zrealizowane (${zl(e.total)}).`, 'good', 3500);
        } else this.toasts.show(`📜 ${this.sim.farm(e.farmId).owner} – zrealizowane zamówienie: ${e.client}.`, 'info', 2500, { quiet: true });
        break;
      case 'orderFailed':
        if (mine) this.toasts.show(`⌛ Zamówienie przepadło: ${e.client} czekał(a) na próżno. Reputacja trochę spadła.`, 'error', 5000);
        break;
      case 'auctionAnnounced':
        this.toasts.show(`🔨 Sołtys ogłasza licytację: ${e.name} (cena wywoławcza ok. ${zl(Math.round(e.price * data.balance.land.auctionMinFactor))}). Koniec za ${data.balance.land.auctionNoticeDays} dni.`, 'info', 6000);
        break;
      case 'bidPlaced':
        if (!mine && this.sim.state.land.auction?.bids[this.playerId]) this.toasts.show(`🔨 ${this.sim.farm(e.farmId).owner} przebija: ${zl(e.amount)}!`, 'warn', 3500);
        break;
      case 'auctionWon':
        this.toasts.show(e.farmId === this.playerId ? `🎉 Licytacja wygrana! ${e.name} należy do ciebie (${zl(e.price)}).` : `🔨 ${this.sim.farm(e.farmId).owner} wygrywa licytację: ${e.name} za ${zl(e.price)}.`, e.farmId === this.playerId ? 'good' : 'info', 6000);
        if (e.farmId === this.playerId) this.fly.confetti(50);
        break;
      case 'auctionFailed':
        this.toasts.show(`🔨 Nikt nie licytował: ${e.name} wraca do zwykłej sprzedaży.`, 'info', 4000, { quiet: true });
        break;
      case 'plotBought':
        if (mine) {
          this.toasts.show(`🗺️ Nowa działka: ${e.name}! Postaw na niej kurnik (B).`, 'good', 5000);
          this.view.focusOn(`plot:${e.plotId}`, 50);
        } else this.toasts.show(`🗺️ Działka „${e.name}” ma nowego właściciela: ${this.sim.farm(e.farmId).owner}.`, 'info', 4000);
        break;
      case 'helperHired':
        if (mine) this.toasts.show(`👨‍🌾 ${e.name} zaczyna u ciebie pracę! Zaznacz w oknie pomocnika, czym ma się zajmować.`, 'good', 5000);
        else this.toasts.show(`👨‍🌾 ${e.name} pracuje teraz u: ${this.sim.farm(e.farmId).owner}.`, 'info', 3000, { quiet: true });
        break;
      case 'helperFired':
        if (mine) this.toasts.show(`👋 ${e.name} już u ciebie nie pracuje.`, 'info');
        break;
      case 'helperAbsent':
        if (mine) this.toasts.show(`😴 ${e.name} dziś nie przyjdzie: ${e.reason}.`, 'warn', 4000);
        break;
      case 'collectorBought':
        if (mine) this.toasts.show(`🚐 Kupiono od kolekcjonera: ${breedName(data, e.breed)} (${zl(e.price)}).`, 'good');
        break;
      case 'collectorSold':
        if (mine) this.toasts.show(`🚐 Kolekcjoner zabiera ${e.name} (${breedName(data, e.breed)}) i płaci ${zl(e.total)}.`, 'good');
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
        if (e.minor) {
          if (mine) this.toasts.show(`${e.icon ?? '📯'} ${e.text}`, 'info', 4500);
          break;
        }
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
          this.toasts.show(`📉 Gospodarstwo ${f.name} zbankrutowało! Wieś aż huczy od plotek.`, 'warn', 6000);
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
        if (this.skip?.kind === 'market') this.stopSkip();
        break;
      default:
    }
  }

  // ---------- świat 3D: klik i podpowiedzi ----------
  onWorldClick(pick) {
    if (this.buildMode) return this.placeCoop();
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
        if (pick.farmId === this.playerId) this.openHenCard(pick.id);
        break;
      }
      case 'plot':
        this.openPlot(pick.plotId);
        break;
      case 'collector':
        this.openCollector();
        break;
      case 'helper':
        this.openPanel(helperPanel(this));
        break;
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
        const owner = farm.id === this.playerId ? '' : ` · ${farm.owner}`;
        const r = rarityInfo(data, a.breed);
        const tag = r.rank > 0 ? ` <span class="rarity-tag" style="background:${r.color}">${r.name}</span>` : '';
        return `<b>${a.name}</b>${tag} <span class="tip">(${animalKind(data, a)}, ${ageText(a.ageDays, data.balance.time.daysPerSeason)}${owner})</span><br>${text}${isHenSad(a, data) ? '<br>Potrzebuje paszy!' : ''}${tip(pick.type === 'roofHen' ? 'Kliknij, żeby ją ściągnąć z dachu!' : farm.id === this.playerId ? 'Kliknij – karta kury' : 'Kliknij – ko ko!')}`;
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
      case 'plot': {
        const owner = plotOwner(state, pick.plotId);
        const p = plotDef(data, pick.plotId);
        const auction = state.land.auction?.plotId === pick.plotId;
        const who = owner ? (owner === this.playerId ? 'Twoja działka' : `Właściciel: ${this.sim.farm(owner).owner}`) : auction ? '🔨 Na licytacji!' : `Na sprzedaż: ${zl(plotPrice(data, pick.plotId))}`;
        return `<b>🗺️ ${p.name}</b><br>${Math.round(plotArea(data, pick.plotId))} m²${p.terrain ? `, ${p.terrain}` : ''}${p.roadside ? ', przy drodze' : ''}<br>${who}${tip('Kliknij, aby zobaczyć szczegóły')}`;
      }
      case 'collector':
        return `<b>🚐 Kolekcjoner z miasta</b><br>Kupuje i sprzedaje rasowe kury.${tip('Kliknij, aby pohandlować')}`;
      case 'helper':
        return this.player.helper ? `<b>👨‍🌾 ${this.player.helper.name}</b><br>Twój pomocnik.${tip('Kliknij – zadania pomocnika')}` : null;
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
        if (DEBUG) this.openPanel(debugPanel(this));
        return;
      }
      if (this.buildMode && (e.key === 'r' || e.key === 'R')) {
        this.view.coops.rotateGhost();
        return;
      }
      if (this.windows.current?.panel.modal) return;
      if (e.code === 'Space') {
        e.preventDefault();
        this.setSpeed(this.speed === 0 ? this.lastSpeed : 0);
      } else if (e.key === '1') this.setSpeed(1);
      else if (e.key === '2') this.setSpeed(2);
      else if (e.key === '3') this.setSpeed(4);
      else if (e.key === '4') this.setSpeed(8);
      else if (e.key === 'i' || e.key === 'I') this.openStats();
      else if (e.key === 'o' || e.key === 'O') this.windows.isOpen('orders') ? this.windows.close() : this.openPanel(ordersPanel(this));
      else if (e.key === 'k' || e.key === 'K') this.windows.isOpen('skills') ? this.windows.close() : this.openSkills();
      else if (e.key === 'b' || e.key === 'B') this.windows.isOpen('build') ? this.windows.close() : this.openBuild();
      else if (e.key === 'Escape') {
        if (this.buildMode) {
          this.exitBuildMode();
          this.toasts.show('Budowa anulowana.', 'info');
        } else if (this.toasts.bell?.classList.contains('open')) this.toasts.bell.classList.remove('open');
        else if (!this.windows.current) this.windows.open(menuPanel(this));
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
    const t0 = performance.now();
    let steps = 0;
    if (this.skip) {
      // przewijanie: dużo minut na klatkę, aż do celu albo ważnego zdarzenia (stopSkip w onSimEvent)
      this.acc = 0;
      while (this.skip && steps < SKIP_STEPS_PER_FRAME) {
        if (this.sim.state.time.minute >= this.skip.target) {
          this.stopSkip();
          break;
        }
        this.sim.step();
        steps += 1;
      }
      if (steps > 30) this.view.syncAll(this.sim.state);
    } else {
      this.acc += dt * this.speed * MINUTES_PER_SECOND;
      steps = Math.floor(this.acc);
      if (steps > MAX_STEPS_PER_FRAME) {
        steps = MAX_STEPS_PER_FRAME;
        this.acc = steps;
      }
      for (let i = 0; i < steps; i++) this.sim.step();
      this.acc -= steps;
    }
    // strażnik zawieszeń (tylko w trybie testowym): klatka symulacji > 200 ms → szczegóły w konsoli
    const simMs = performance.now() - t0;
    if (DEBUG && simMs > 200) {
      const st = this.sim.state;
      console.warn(`[strażnik] Symulacja liczyła ${Math.round(simMs)} ms (${steps} kroków, prędkość ${this.speed}, minuta ${st.time.minute}). Zwierzęta: ${st.farms.map((f) => `${f.id}:${f.animals.length}`).join(', ')}, zdarzenia aktywne: ${st.events.active.length}.`);
    }

    const ctx = this.frameCtx();
    const vt = performance.now();
    this.view.update(dt, { ...ctx, speed: this.skip ? 8 : this.speed });
    if (DEBUG && now > 10000 && performance.now() - vt > 200) console.warn(`[strażnik] Widok liczył ${Math.round(performance.now() - vt)} ms.`);
    this.hud.update(ctx.state, data, this.player, ctx.minute, this.skip ? 99 : this.speed, { holdEggs: this.hold.eggs, holdCash: this.hold.cash, pendingEvents: this.pendingEvents().length, unread: this.toasts.unread });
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
