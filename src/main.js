// Punkt startowy gry: łączy symulację (src/sim), grafikę (src/view) i interfejs (src/ui).
import './ui/styles.css';
import { Simulation, gameData, isHenSad, findCoop, playerFarm, shopEggRoom, isMarketOpen, nextMarketDay, dayStartMinute, plotDef, plotOwner, plotPrice, plotArea, breedDef, findBed, cropDef, weatherDamage, findFreeSpot, plotsForSale, bedPhase, isReady, findBuilding, buildingDef, beastsIn, beastBreed, isTownOpen, findMeadow, todayWeather, herdCounts } from './sim/index.js';
import { codeFromNumber, currentGoal, scenarioDef, unlockedScenarios, forceScenarioEnd, debugSwarm, debugKits, stallTotal } from './sim/index.js';
import { addXpRaw, setLegacyLevel } from './sim/progression.js';
import { startBrood } from './sim/animals.js';
import { createAnimal } from './sim/state.js';
import { GameView } from './view/gameView.js';
import { preloadModels } from './view/assets/models.js';
import { Hud } from './ui/hud.js';
import { Toasts, Tooltip, FlyFx } from './ui/feedback.js';
import { WindowManager, messagePanel, confirmPanel, btn } from './ui/windows.js';
import { coopPanel, animalStatus } from './ui/panels/coop.js';
import { shopPanel } from './ui/panels/shop.js';
import { marketPanel } from './ui/panels/market.js';
import { boardPanel } from './ui/panels/board.js';
import { eventPanel } from './ui/panels/events.js';
import { buildPanel } from './ui/panels/build.js';
import { skillsPanel } from './ui/panels/skills.js';
import { developmentPanel } from './ui/panels/development.js';
import { newGamePanel, levelUpPanel, bankruptPanel } from './ui/panels/newgame.js';
import { debugPanel } from './ui/panels/debug.js';
import { menuPanel } from './ui/panels/menu.js';
import { ordersPanel } from './ui/panels/orders.js';
import { plotPanel } from './ui/panels/plot.js';
import { helperPanel } from './ui/panels/helper.js';
import { AttentionLayer } from './ui/attention.js';
import { collectorPanel } from './ui/panels/collector.js';
import { bookPanel } from './ui/panels/book.js';
import { statsPanel, henCardPanel, beastCardPanel } from './ui/panels/stats.js';
import { fieldPanel } from './ui/panels/field.js';
import { buildingPanel } from './ui/panels/barn.js';
import { gardenPanel } from './ui/panels/garden.js';
import { rabbitPanel } from './ui/panels/rabbits.js';
import { apiaryPanel } from './ui/panels/apiary.js';
import { orchardPanel } from './ui/panels/orchard.js';
import { standPanel } from './ui/panels/stand.js';
import { featurePanel } from './ui/panels/feature.js';
import { catchSwarm, collectScraps } from './ui/branchActions.js';
import { branchTooltip, branchEvent } from './ui/branchWorld.js';
import { holdingPanel } from './ui/panels/holding.js';
import { featureInfo } from './ui/branchText.js';
import { townPanel } from './ui/panels/town.js';
import { farmPanel } from './ui/panels/farm.js';
import { ACTION_NAMES, itemLabel, qtyText, speciesIcon } from './ui/farmText.js';
import { scenarioIntroPanel, scenarioPanel, scenarioEndPanel } from './ui/panels/scenario.js';
import { Tutorial, TUTORIAL_STEPS } from './ui/tutorial.js';
import { TapGuard } from './ui/tapGuard.js';
import { el } from './ui/dom.js';
import { saveToLocal, loadFromLocal, exportFile, importFile, clearLocal, lastSlot, loadScenarioProgress, saveScenarioProgress } from './ui/storage.js';
import { ERRORS, FLAVOR, HOUSE_NAMES, VILLAGER_NAMES, HEN_CLUCKS, nEggs, zl, ageText, animalKind, breedName, rarityInfo } from './ui/texts.js';

const data = gameData;
const MINUTES_PER_SECOND = data.balance.time.minutesPerDay / data.balance.time.realSecondsPerDayAtSpeed1;
const MAX_STEPS_PER_FRAME = 1500;
// Przewijanie („Przewiń do…”): ile minut gry liczymy w jednej klatce.
const SKIP_STEPS_PER_FRAME = 180;
// Panel testowy F9 tylko w trybie deweloperskim albo z ?debug=1 w adresie.
const DEBUG = import.meta.env.DEV || new URLSearchParams(location.search).get('debug') === '1';
// Zdarzenia, przy których gra sama zwalnia do ×1 i przerywa przewijanie.
const IMPORTANT = new Set(['levelUp', 'rareHatched', 'henBroody', 'auctionAnnounced', 'goalCompleted', 'farmBankrupt', 'tractorBroken', 'calfBorn', 'pigletsBorn', 'helperQuit', 'weatherDamage', 'cropLost', 'scenarioEnded']);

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
    this.buildMode = false;

    this.skip = null;
    // tablet: klasa „touch” na <body> (większe przyciski, przyciski kamery) – wg ostatniego dotknięcia ekranu
    const markInput = (touch) => document.body.classList.toggle('touch', touch);
    markInput(matchMedia('(pointer: coarse)').matches);
    window.addEventListener('pointerdown', (e) => markInput(e.pointerType === 'touch'), true);
    // iPad: blokujemy powiększanie całej strony gestem (szczypanie służy do zoomu kamery)
    for (const ev of ['gesturestart', 'gesturechange']) document.addEventListener(ev, (e) => e.preventDefault());
    this.uiScale = 1;
    try { this.uiScale = Number(localStorage.getItem('kokoszkowo.uiScale')) || 1; } catch { /* brak */ }
    this.setUiScale(this.uiScale);
    // etap 5.1: gęstość okien – „Kompaktowy” (domyślnie na dużym ekranie z myszą) albo „Normalny”
    let density = null;
    try { density = localStorage.getItem('kokoszkowo.density'); } catch { /* brak */ }
    this.setDensity(density === 'compact' || density === 'normal' ? density : (innerWidth >= 1100 && matchMedia('(pointer: fine)').matches ? 'compact' : 'normal'), false);
    this.toasts = new Toasts(document.getElementById('toasts'), document.getElementById('bell-panel'));
    this.toasts.dayLabel = () => (this.sim ? `d${this.sim.calendar.day} ${String(Math.floor(this.sim.calendar.hour)).padStart(2, '0')}:00` : '');
    this.tooltip = new Tooltip(document.getElementById('tooltip'));
    this.fly = new FlyFx(document.getElementById('fx'));
    this.windows = new WindowManager(document.getElementById('windows'));
    this.windows.onAnyClose = () => setTimeout(() => this.showNextEvent(), 250);
    this.windows.canShowQueued = () => !this.buildMode;
    this.windows.onError = (err) => this.reportError(err);
    this.installErrorHandler();
    this.hud = new Hud(document.getElementById('hud'), {
      onSpeed: (s) => this.setSpeed(s),
      onMenu: () => this.windows.open(menuPanel(this)),
      onSkills: () => this.openSkills(),
      onDevelopment: () => this.openDevelopment(),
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
      onField: () => this.openField(),
      onFarm: (tab) => this.openFarm(tab),
      onTown: () => this.openTown(),
      onBranch: (kind) => this.openBranch(kind),
      onScenario: () => this.openScenario(),
      onRound: () => this.doRound(),
      onAttention: () => this.attnLayer.setFilter(!this.attnLayer.filter),
    });
    this.view = new GameView(document.getElementById('scene'), data, FARMS_META, {
      onClick: (pick) => this.onWorldClick(pick),
      onHover: (pick) => this.onWorldHover(pick),
    });
    this.attnLayer = new AttentionLayer(this); // etap 5.1: ikony „!” nad budynkami
    this.quality = 'auto';
    try { this.quality = localStorage.getItem('kokoszkowo.quality') || 'auto'; } catch { /* brak */ }
    this.setQuality(this.quality);
    this.buildCameraControls();
    this.bindTouch();
    // tablet: zgubione kliknięcia i „zawieszony” dotyk naprawiane w locie, z dziennikiem (Menu → 🩺)
    this.tapGuard = new TapGuard(this);
    // eslint-disable-next-line no-undef
    this.buildId = typeof __BUILD_ID__ !== 'undefined' ? __BUILD_ID__ : 'dev';
    // część widoku (kury, pole, ule…) się wywraca: reszta świata dalej się rysuje, błąd do dziennika
    this.view.onPartError = (part, err, n) => {
      console.error(`[widok] ${part}:`, err);
      this.logError(`błąd widoku: ${part}`, err);
      if (n === 1) this.reportError(err);
    };
    this.view.cameraCtl.onLost = () => this.tapGuard.log('kamera zgubiona (NaN) – powrót do widoku startowego');
    this.view.onContextLost = () => this.onGraphicsLost();
    this.view.onContextRestored = () => this.onGraphicsRestored();
    // po powrocie do karty pierwsza klatka nie liczy się jako zacięcie
    document.addEventListener('visibilitychange', () => { this.lastTime = 0; });
    this.tutorial = new Tutorial(document.getElementById('tutorial'), {
      screenPos: (a) => this.view.screenPos(this.resolveAnchor(a)),
      focus: (a) => this.view.focusOn(this.resolveAnchor(a), 26),
      onFinish: () => this.onTutorialFinished(),
    });

    // etap 5: dwa sloty zapisu – zwykła gra (stary klucz) i piaskownica; wczytujemy ostatnio graną
    const first = lastSlot();
    let started = false;
    for (const slot of [first, first === 'main' ? 'sandbox' : 'main']) {
      const saved = loadFromLocal(slot);
      if (!saved || started) continue;
      try {
        const loaded = Simulation.fromSave(saved, data);
        this.startFrom(loaded);
        this.started = true;
        this.toasts.show(loaded.save.migratedFrom ? '📂 Wczytano starszy zapis. Kokoszkowo urosło: nowe gałęzie gospodarstwa w Rozwoju (🌳), króliki, pasieka i sad!' : `📂 Wczytano zapisaną grę${this.slot === 'sandbox' ? ' (piaskownica)' : ''}. Witaj z powrotem!`, 'good', 5000);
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
    // tablet: przeglądarka często zamyka kartę w tle bez ostrzeżenia – zapisujemy przy każdym zejściu w tło
    document.addEventListener('visibilitychange', () => document.hidden && this.saveGame(false));
    window.addEventListener('pagehide', () => this.saveGame(false));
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
    this.windows.queue = [];
    this.exitBuildMode();
    this.sim.on('*', (e) => this.onSimEvent(e));
    // błąd w reakcji na zdarzenie gry (dymek, okno, efekt) nie przerywa minuty symulacji – trafia do dziennika
    this.sim.onListenerError = (err, e) => {
      this.logError(`błąd przy zdarzeniu ${e?.type ?? '?'}`, err);
      this.reportError(err);
    };
    this.view.reset(sim.state);
    // etap 5: slot zapisu wg trybu (piaskownica ma osobny), samouczek wg startu
    this.slot = sim.state.mode?.type === 'sandbox' ? 'sandbox' : 'main';
    this.tutorial.setSteps(this.tutorialSteps());
    this.tutorial.setStep(save?.ui?.tutorialStep ?? 0);
    this.seenEvents = new Set(save?.ui?.seenEvents ?? []);
    this.windows.close(true);
    // etap 5.1: stary zapis z przepełnionym budynkiem – nadwyżka czeka w tymczasowym kojcu, gracz dostaje okno
    const p = this.player;
    if (p.holdingNotice) {
      delete p.holdingNotice;
      this.windows.enqueue(() => holdingPanel(this), () => (this.player.holding ?? []).length > 0);
      this.toasts.show(`🚧 ${p.holding.length} zwierząt nie mieściło się w budynkach – czekają w tymczasowym kojcu u sąsiada (przycisk 🚧).`, 'warn', 7000);
    }
  }

  /** Tryb bieżącej gry: 'free' | 'scenario' | 'sandbox'. */
  get mode() {
    return this.sim.state.mode?.type ?? 'free';
  }

  /** Kroki samouczka dla startu bieżącej gry (starts.json → tutorial); zapasowo – kurnik. */
  tutorialSteps() {
    const start = this.player.development?.start ?? data.starts.default;
    return data.starts.starts[start]?.tutorial ?? TUTORIAL_STEPS;
  }

  onTutorialFinished() {
    const start = this.player.development?.start ?? data.starts.default;
    const g = currentGoal(this.player, data);
    if (start === 'kurnik') return this.toasts.show('🎓 Samouczek ukończony! Cel: 6 kur. Potem czeka targ, kogut, zamówienia i sąsiedzi do wyprzedzenia.', 'good', 5000);
    this.toasts.show(`🎓 Samouczek ukończony!${g && this.mode === 'free' ? ` Następny cel: ${g.title}.` : ''} Cele i sprawy na dziś są w panelu „Na dziś”.`, 'good', 5000);
  }

  /**
   * Kotwica dymka samouczka → to, co rozumie widok (id obiektu albo nazwa miejsca).
   * 'playerCoop', 'playerGarden', 'playerPatch', 'playerHutch', 'playerPigPen', 'playerHives',
   * 'player<Rodzaj budynku>' (pierwszy taki budynek gracza), a 'shop', 'market', 'scraps' itd. – bez zmian.
   */
  resolveAnchor(a) {
    const p = this.player;
    const firstOf = (...types) => p.buildings?.find((b) => types.includes(b.type))?.id;
    switch (a) {
      case 'playerCoop': return p.coops[0]?.id ?? this.homeAnchor();
      case 'playerGarden': return p.beds.find((b) => b.garden && !b.patch)?.id ?? p.beds[0]?.id ?? this.homeAnchor();
      case 'playerPatch': return p.beds.find((b) => b.patch)?.id ?? p.beds[0]?.id ?? this.homeAnchor();
      case 'playerHutch': return firstOf('hutch') ?? this.homeAnchor();
      case 'playerPigPen': return firstOf('pigPen', 'pigsty') ?? this.homeAnchor();
      case 'playerHives': return firstOf('hive', 'beePavilion') ?? 'hive';
      default:
        if (typeof a === 'string' && /^player[A-Z]/.test(a)) {
          const kind = a.slice(6, 7).toLowerCase() + a.slice(7);
          return firstOf(kind) ?? this.homeAnchor();
        }
        return a;
    }
  }

  /** „Do mojego gospodarstwa”: kurnik, a bez kurnika – pierwszy budynek albo środek działki. */
  homeAnchor() {
    const p = this.player;
    return p.coops[0]?.id ?? p.buildings?.[0]?.id ?? `plot:${p.plotId}`;
  }

  /**
   * Nowa gra (etap 5). opts: { mode: 'free'|'scenario'|'sandbox', start, code, difficulty, customDifficulty,
   * rivals: 'classic'|'random', scenario, sandboxCash }. Stary sposób (level, custom) też działa.
   * Swobodna gra i scenariusz zapisują się w slocie 'main', piaskownica w 'sandbox' (nie nadpisują się nawzajem).
   */
  startNewGame(opts = {}, custom = null) {
    if (typeof opts === 'string' || opts === null) opts = { difficulty: opts ?? undefined, customDifficulty: custom };
    const mode = opts.scenario ? 'scenario' : opts.mode ?? 'free';
    const slot = mode === 'sandbox' ? 'sandbox' : 'main';
    // przejście do drugiego slotu: bieżąca gra zostaje zapisana w swoim
    if (this.sim && this.slot !== slot && this.started) this.saveGame(false);
    clearLocal(slot);
    const seed = Date.now() % 1000000007;
    const options = { seed, rivals: 'classic', ...opts, mode, code: opts.code || codeFromNumber(data, seed) };
    // każda próba scenariusza: ta sama wieś (kod ze scenariusza), ale inny los
    if (mode === 'scenario') options.playSeed = opts.playSeed ?? seed;
    this.startFrom({ sim: Simulation.newGame(options, data), save: null });
    this.started = true;
    this.setSpeed(1);
    const start = data.starts.starts[this.player.development?.start] ?? data.starts.starts[data.starts.default];
    if (mode === 'scenario') {
      // scenariusz: zamiast samouczka – rozmowa na początek i okno celów (samouczek startu można włączyć w menu)
      this.tutorial.skip();
      const progress = loadScenarioProgress();
      const cur = progress[opts.scenario] ?? { stars: 0, wins: 0, tries: 0 };
      progress[opts.scenario] = { ...cur, tries: (cur.tries ?? 0) + 1 };
      saveScenarioProgress(progress);
      this.saveGame(false);
      this.openScenarioIntro();
      return;
    }
    if (mode === 'sandbox') this.tutorial.skip();
    this.saveGame(false);
    this.toasts.show(mode === 'sandbox'
      ? '🏖️ Piaskownica! Wszystko odblokowane – buduj dla przyjemności (🔨 B, 🌳 R).'
      : `${start.icon} Nowa gra: ${start.name}! Na początek: ${start.summary}.`, 'good', 5000);
  }

  // ---------- etap 5: scenariusze ----------
  /** Rozmowa na początek scenariusza (gra stoi, dopóki gracz nie przeczyta). */
  openScenarioIntro() {
    if (!this.sim.state.scenario) return;
    this.setSpeed(0);
    this.openPanel(scenarioIntroPanel(this, { onDone: () => { this.setSpeed(1); this.focusHome(); } }));
  }

  focusHome() {
    this.view.focusOn(this.homeAnchor(), 46);
  }

  /** Okno celów scenariusza (żeton w HUD). */
  openScenario() {
    if (!this.sim.state.scenario) return;
    if (this.windows.isOpen('scenario')) return this.windows.close();
    this.openPanel(scenarioPanel(this));
  }

  /** Ekran końca scenariusza (też z okna scenariusza – „Podsumowanie”). */
  openScenarioEnd() {
    const s = this.sim.state.scenario;
    if (!s?.result) return;
    const progress = loadScenarioProgress();
    const nextId = this.nextScenarioId(s.id, progress);
    this.openPanel(scenarioEndPanel(this, { newBest: false, nextId }));
  }

  /** Następny scenariusz w kolejności – jeśli jest odblokowany. */
  nextScenarioId(id, progress) {
    const order = data.scenarios.order;
    const next = order[order.indexOf(id) + 1];
    return next && unlockedScenarios(data, progress).includes(next) ? next : null;
  }

  /** Koniec scenariusza: zapis postępu (najlepsze kłosy – osobno od gry) i ekran końca. */
  onScenarioEnded(e) {
    const progress = loadScenarioProgress();
    const cur = progress[e.scenarioId] ?? { stars: 0, wins: 0, tries: 1 };
    const win = e.result === 'win';
    const newBest = win && e.stars > (cur.stars ?? 0);
    progress[e.scenarioId] = { ...cur, stars: Math.max(cur.stars ?? 0, win ? e.stars : 0), wins: (cur.wins ?? 0) + (win ? 1 : 0) };
    saveScenarioProgress(progress);
    this.saveGame(false);
    const nextId = this.nextScenarioId(e.scenarioId, progress);
    const unlockedNow = win && nextId && !(cur.wins > 0);
    this.queueEvent(() => scenarioEndPanel(this, { newBest, nextId }), `scen:${e.scenarioId}:${e.result}`, () => true);
    if (unlockedNow) this.toasts.show(`🔓 Odblokowano scenariusz: ${scenarioDef(data, nextId).name}!`, 'good', 5000);
  }

  /** Przełączenie na grę z drugiego slotu (zwykła gra ⇄ piaskownica) – bieżąca zostaje zapisana. */
  switchSlot(slot) {
    if (slot === this.slot) return this.windows.close();
    const text = loadFromLocal(slot);
    if (!text) return this.toasts.show('Brak takiej zapisanej gry.', 'warn');
    this.saveGame(false);
    try {
      this.startFrom(Simulation.fromSave(text, data));
      this.started = true;
      this.saveGame(false);
      this.toasts.show(slot === 'sandbox' ? '🏖️ Wracasz do piaskownicy.' : '🌻 Wracasz do swojej gry.', 'good');
    } catch (err) {
      this.toasts.show(`⚠️ ${err.message}`, 'error');
    }
  }

  /** Krótki opis gry do menu i zapisu: tryb, start, kod wsi, dzień. */
  gameInfo() {
    const st = this.sim.state;
    return {
      mode: this.mode,
      start: this.player.development?.start ?? null,
      scenario: st.scenario?.id ?? null,
      code: st.world?.code ?? null,
      day: this.sim.calendar.day,
    };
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

  /** Jakość grafiki (menu): auto = na tablecie „balanced”, na komputerze „high”. */
  setQuality(q) {
    this.quality = q;
    try { localStorage.setItem('kokoszkowo.quality', q); } catch { /* brak */ }
    this.view.setQuality(q === 'auto' ? (matchMedia('(pointer: coarse)').matches ? 'balanced' : 'high') : q);
  }

  /**
   * Przeglądarka odebrała grze grafikę (utrata kontekstu WebGL – zwykle brak pamięci karty graficznej).
   * BŁĄD Z TABLETU/SAFARI (dziennik: „shaderSource must be an instance of WebGLShader”): świat znikał na dobre.
   * Teraz: zapis gry → po 3 s prośba o zwrot grafiki → po 10 s bez grafiki odświeżenie strony
   * z niższą jakością grafiki (najwyżej 2 razy na 10 minut – potem tylko komunikat, bez odświeżania w kółko).
   */
  onGraphicsLost() {
    this.tapGuard?.log('grafika utracona (WebGL)', { el: this.view.gpuStats() });
    try { this.saveGame(false); } catch { /* nic */ }
    this.toasts.show('🖥️ Przeglądarka wyłączyła grafikę gry – przywracam…', 'info', 5000);
    clearTimeout(this.glTimers?.[0]);
    clearTimeout(this.glTimers?.[1]);
    this.glTimers = [
      setTimeout(() => {
        if (this.view.contextLost) try { this.view.loseExt?.restoreContext(); } catch { /* nie każda przeglądarka pozwala */ }
      }, 3000),
      setTimeout(() => { if (this.view.contextLost) this.reloadForGraphics(); }, 10000),
    ];
  }

  onGraphicsRestored() {
    clearTimeout(this.glTimers?.[0]);
    clearTimeout(this.glTimers?.[1]);
    this.tapGuard?.log('grafika przywrócona');
    this.toasts.show('🖥️ Grafika wróciła.', 'good', 3000);
  }

  /** Grafika nie wróciła: zapis, niższa jakość i odświeżenie strony (świeża pamięć karty graficznej). */
  reloadForGraphics() {
    let recent = [];
    try { recent = JSON.parse(sessionStorage.getItem('kokoszkowo.glReloads') ?? '[]').filter((t) => Date.now() - t < 10 * 60 * 1000); } catch { /* brak */ }
    if (recent.length >= 2) {
      this.tapGuard?.log('grafika nie wróciła – bez odświeżania (za często)');
      this.toasts.show('🖥️ Grafika nie wróciła. Odśwież stronę, a w Menu ustaw grafikę „szybka”.', 'error', 15000);
      return;
    }
    const lower = { auto: 'balanced', high: 'balanced', balanced: 'fast' }[this.quality] ?? this.quality;
    try {
      sessionStorage.setItem('kokoszkowo.glReloads', JSON.stringify([...recent, Date.now()]));
      localStorage.setItem('kokoszkowo.quality', lower);
    } catch { /* brak */ }
    this.tapGuard?.log('grafika nie wróciła – odświeżam stronę', { el: `jakość ${this.quality} → ${lower}` });
    try { this.saveGame(false); } catch { /* nic */ }
    location.reload();
  }

  /** Pełny ekran (tablet: chowa pasek przeglądarki). */
  toggleFullscreen() {
    const d = document;
    const root = d.documentElement;
    if (d.fullscreenElement || d.webkitFullscreenElement) (d.exitFullscreen ?? d.webkitExitFullscreen)?.call(d);
    else (root.requestFullscreen ?? root.webkitRequestFullscreen)?.call(root)?.catch?.(() => this.toasts.show('Przeglądarka nie pozwala na pełny ekran – dodaj grę do ekranu początkowego.', 'info'));
  }

  // ---------- błędy i dotyk (etap 4.2) ----------
  /** Globalna obsługa błędów: wyjątek w interfejsie nie może zablokować gry. */
  installErrorHandler() {
    window.addEventListener('error', (e) => {
      const msg = String(e.message ?? '');
      if (msg.includes('ResizeObserver')) return; // nieszkodliwe ostrzeżenie przeglądarki
      this.reportError(e.error ?? msg);
    });
    window.addEventListener('unhandledrejection', (e) => this.reportError(e.reason));
  }

  /**
   * Wyjątek: zapisz grę, pokaż mały komunikat (nie częściej niż co kilka sekund), odblokuj wejście
   * (zapomnij przerwane gesty, usuń osierocone okna). Gra działa dalej.
   */
  reportError(err) {
    console.error('[gra] Błąd:', err);
    this.logError('błąd', err);
    const now = performance.now();
    if (now - (this.lastErrorAt ?? -1e9) < 5000) return;
    this.lastErrorAt = now;
    try { this.view?.cameraCtl.resetGestures(); } catch { /* nic */ }
    try { this.windows?.sweep(); } catch { /* nic */ }
    let saved = false;
    try { saved = this.saveGame(false) !== false; } catch { /* nic */ }
    try { this.toasts?.show(saved ? '⚠️ Coś poszło nie tak – zapisano grę.' : '⚠️ Coś poszło nie tak.', 'error', 4000); } catch { /* nic */ }
  }

  /**
   * Treść błędu do dziennika (Menu → 🩺 Dziennik problemów): komunikat i kilka linijek „gdzie”.
   * Ten sam błąd zapisujemy raz na sesję – dziennik ma pokazać przyczynę, a nie tysiąc powtórzeń.
   */
  logError(kind, err) {
    try {
      const msg = String(err?.message ?? err).slice(0, 200);
      const key = `${kind}|${msg}`;
      this.loggedErrors ??= new Set();
      if (this.loggedErrors.has(key)) return;
      this.loggedErrors.add(key);
      const where = String(err?.stack ?? '').split('\n').slice(1, 5).map((l) => l.trim().replace(/^at /, '').replace(/https?:\/\/[^/]+/g, '')).join(' ‹ ');
      this.tapGuard?.log(kind, { el: `${msg}${where ? ` @ ${where}` : ''}` });
    } catch { /* dziennik nie może sam rzucać błędów */ }
  }

  /** Tablet: przytrzymanie palca = podpowiedź; palcem po podglądzie budowy = przesuwanie budynku. */
  bindTouch() {
    const cam = this.view.cameraCtl;
    cam.onLongPress = (x, y) => this.showPressTip(x, y);
    cam.dragHook = {
      start: (x, y) => {
        const g = this.buildMode && this.view.coops.ghost;
        if (!g?.pos) return false;
        const p = cam.groundPoint(x, y);
        if (!p || Math.hypot(p.x - g.pos.x, p.z - g.pos.z) > 7) return false;
        this.view.touchGhost = p;
        return true;
      },
      move: (x, y) => {
        const p = cam.groundPoint(x, y);
        if (p) this.view.touchGhost = p;
      },
      end: () => {},
    };
    // nowy dotyk chowa podpowiedź z przytrzymania
    window.addEventListener('pointerdown', () => {
      if (!this.pressTipUntil) return;
      this.pressTipUntil = 0;
      this.tooltip.hide(true);
    }, true);
  }

  showPressTip(x, y) {
    this.view.setPointer({ clientX: x, clientY: y });
    const hit = this.view.pick();
    const html = hit?.pick ? this.tooltipFor(hit.pick) : null;
    if (!html) return;
    this.pressTipUntil = performance.now() + 3500;
    this.tooltip.mouse.x = x;
    this.tooltip.mouse.y = y - 60; // nad palcem, żeby go nie zasłaniał
    this.tooltip.show(html);
    navigator.vibrate?.(12);
  }

  get canFullscreen() {
    return Boolean(document.fullscreenEnabled || document.webkitFullscreenEnabled);
  }

  /** Przyciski kamery dla tabletu (zoom, obrót, „do domu”) i – w trybie testowym – przycisk panelu F9. */
  buildCameraControls() {
    const cam = this.view.cameraCtl;
    const b = (label, title, fn, cls = '') => el('button', { class: `cam-btn ${cls}`, title, onclick: fn }, label);
    const box = el('div', { class: 'cam-ctl' },
      b('＋', 'Przybliż', () => cam.zoomBy(0.7), 'touch-only'),
      b('－', 'Oddal', () => cam.zoomBy(1.4), 'touch-only'),
      b('↺', 'Obróć w lewo (Q)', () => cam.rotateBy(-1), 'touch-only'),
      b('↻', 'Obróć w prawo (E)', () => cam.rotateBy(1), 'touch-only'),
      b('🏠', 'Do mojego gospodarstwa', () => this.focusHome(), 'touch-only'),
      this.canFullscreen ? b('⛶', 'Pełny ekran', () => this.toggleFullscreen(), 'touch-only') : '',
      DEBUG ? b('🛠️', 'Panel testowy (F9)', () => this.openPanel(debugPanel(this))) : '');
    document.body.append(box);
  }

  /** Tryb gęstości okien (klasa body.dense): mniejsze marginesy, nagłówki i odstępy. */
  setDensity(mode, remember = true) {
    this.density = mode;
    document.body.classList.toggle('dense', mode === 'compact');
    if (remember) try { localStorage.setItem('kokoszkowo.density', mode); } catch { /* brak */ }
    this.windows?.fit();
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
  /** Etap 5.1: obchód gospodarza – proste czynności jednym kliknięciem (bez decyzji). */
  doRound() {
    const r = this.dispatch({ type: 'farmRound' });
    if (!r.ok) return r;
    const done = r.events.find((e) => e.type === 'farmRoundDone');
    const notes = (done?.notes ?? []).map((n) => ERRORS[n] ?? n);
    this.toasts.show(`🚶 Obchód: ${done?.done ?? 0} ${done?.done === 1 ? 'czynność' : 'czynności'} zrobione${notes.length ? ` · ${notes.join(', ')}` : ''}.`, notes.length ? 'warn' : 'good', 3500);
    return r;
  }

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
    // pierwsze uruchomienie: zanim gracz wybierze grę na ekranie nowej gry, nie ma czego zapisywać
    if (!this.sim || !this.started) return false;
    const ok = saveToLocal(this.saveText(), this.slot, this.gameInfo());
    if (notify) this.toasts.show(ok ? '💾 Gra zapisana.' : '⚠️ Nie udało się zapisać gry w przeglądarce.', ok ? 'good' : 'error');
    return ok;
  }

  loadGame() {
    const text = loadFromLocal(this.slot);
    if (!text) return this.toasts.show('Brak zapisanej gry w tej przeglądarce.', 'warn');
    try {
      this.startFrom(Simulation.fromSave(text, data));
      this.started = true;
      this.toasts.show('📂 Gra wczytana.', 'good');
    } catch (err) {
      this.toasts.show(`⚠️ ${err.message}`, 'error');
    }
  }

  /** Ekran nowej gry; opts.mode – otwórz od razu na trybie (np. 'scenario' z ekranu końca scenariusza). */
  openNewGame(opts = {}) {
    this.windows.open(newGamePanel(this, opts));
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
      this.started = true;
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
    try {
      this.windows.open(panel);
      this.windows.refresh(this.frameCtx());
      // samouczek: krok „otwórz okno …” (starts.json → doneOn: 'panelOpened', doneIf: { panel })
      const [base, id] = String(panel.kind ?? '').split(':');
      const type = base === 'building' ? this.player.buildings?.find((b) => b.id === id)?.type : null; // okno budynku → jego rodzaj (np. 'hive')
      this.tutorial.handleEvent({ type: 'panelOpened', panel: type ?? base }, this.playerId);
    } catch (err) {
      // zepsute okno nie może zostawić gry bez reakcji – zamykamy je i zgłaszamy błąd
      this.windows.close(true);
      this.reportError(err);
    }
  }

  openSkills() {
    this.openPanel(skillsPanel(this));
  }

  /** Etap 5: drzewko rozwoju gospodarstwa (R / 🌳). */
  openDevelopment(branch = null) {
    this.openPanel(developmentPanel(this, { branch }));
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

  enterBuildMode(kind = 'coop') {
    this.windows.close(true);
    this.view.coops.startPlacement(kind);
    this.buildMode = kind;
    // podpowiedź z przyciskami – na tablecie nie ma klawiszy R i Esc, a podgląd stoi na środku ekranu
    const touch = this.view.isTouch;
    this.placeHint = el('div', { class: 'place-hint' },
      el('div', {}, touch
        ? ['📐 Stuknij miejsce albo przeciągnij budynek palcem, aż będzie zielony, i stuknij ', el('b', {}, 'Postaw')]
        : ['📐 Wybierz miejsce na swojej działce: ', el('b', {}, 'klik'), ' – postaw, ', el('b', {}, 'R'), ' – obróć, ', el('b', {}, 'Esc'), ' – anuluj']),
      el('div', { class: 'row buttons' },
        btn('↻ Obróć', () => this.view.coops.rotateGhost(), 'btn-small'),
        touch ? btn('✔ Postaw', () => this.placeCoop(), 'btn-small btn-primary') : '',
        btn('✖ Anuluj', () => { this.exitBuildMode(); this.toasts.show('Budowa anulowana.', 'info'); }, 'btn-small')));
    document.body.append(this.placeHint); // nie do #fx – warstwa efektów nigdy nie łapie dotyku
    this.view.touchGhost = null;
    this.focusHome();
  }

  exitBuildMode() {
    this.buildMode = false;
    this.view?.coops.stopPlacement();
    this.placeHint?.remove();
    this.placeHint = null;
    if (this.view) this.view.touchGhost = null;
  }

  placeCoop() {
    const g = this.view.coops.ghost;
    if (!g?.pos) return;
    if (!g.valid) return this.toasts.show(`⚠️ ${ERRORS[g.reason] ?? 'Tu nie można budować.'}`, 'error', 2000);
    if (g.kind && g.kind !== 'coop') {
      const r = this.dispatch({ type: 'build', kind: g.kind, plotId: g.plotId, x: g.pos.x, z: g.pos.z, rot: g.rot });
      if (r.ok) {
        this.exitBuildMode();
        this.toasts.show(`🏗️ ${data.buildings[g.kind].name} stoi!`, 'good');
        this.view.syncAll(this.sim.state);
      }
      return;
    }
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

  // ---------- etap 4: pole, budynki, miasteczko ----------
  openField(opts = {}) {
    if (this.windows.isOpen('field') && !opts.plotId && !opts.bedId) return this.windows.close();
    this.openPanel(fieldPanel(this, opts));
  }

  openBuilding(buildingId, opts = {}) {
    this.openPanel(buildingPanel(this, buildingId, opts));
  }

  openBeastCard(animalId) {
    this.openPanel(beastCardPanel(this, animalId));
  }

  /** Okno targu (też z panelu bocznego i kliknięcia w targ na mapie). */
  openMarket() {
    this.openPanel(marketPanel(this));
  }

  openTown() {
    if (this.windows.isOpen('town')) return this.windows.close();
    this.openPanel(townPanel(this));
  }

  openFarm(tab) {
    if (this.windows.isOpen('farm') && !tab) return this.windows.close();
    this.openPanel(farmPanel(this, typeof tab === 'string' ? tab : 'store'));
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

  // ---------- etap 5: ogródek, króliki, świnka, pasieka, sad, stoisko ----------
  openGarden(opts = {}) {
    if (this.windows.isOpen('garden') && !opts.bedId && !opts.coverId) return this.windows.close();
    this.openPanel(gardenPanel(this, opts));
  }

  /** Klatki z królikami (pierwsze albo te, w których siedzi wskazany królik). */
  openRabbits(opts = {}) {
    const a = opts.animalId ? this.player.livestock.find((x) => x.id === opts.animalId) : null;
    const b = a ? findBuilding(this.player, a.buildingId) : this.player.buildings.find((x) => data.buildings[x.type]?.species === 'rabbit');
    if (b) this.openPanel(rabbitPanel(this, b.id, opts));
    else this.openBuild();
  }

  openPigPen() {
    const b = this.player.buildings.find((x) => x.type === 'pigPen') ?? this.player.buildings.find((x) => data.buildings[x.type]?.species === 'pig');
    if (b) this.openBuilding(b.id);
    else this.openBuild();
  }

  openApiary(opts = {}) {
    if (this.windows.isOpen('apiary') && !opts.hiveId && !opts.buildingId) return this.windows.close();
    this.openPanel(apiaryPanel(this, opts));
  }

  openOrchard(opts = {}) {
    if (this.windows.isOpen('orchard') && !opts.treeId) return this.windows.close();
    this.openPanel(orchardPanel(this, opts));
  }

  openStand() {
    this.openPanel(standPanel(this));
  }

  openFeature(featureId) {
    this.openPanel(featurePanel(this, featureId));
  }

  /** Księga (kury / króliki / pszczoły / miody) – opcjonalnie od wskazanej zakładki. */
  openBook(tab) {
    this.openPanel(bookPanel(this, typeof tab === 'string' ? tab : undefined));
  }

  /** Szybkie przyciski gałęzi w HUD (🥕 🐇 🐷 🐝 🍎 🧺). */
  /** Etap 5.1: tymczasowy kojec (zwierzęta bez miejsca w budynkach). */
  openHolding() {
    this.openPanel(holdingPanel(this));
  }

  openBranch(kind) {
    ({ garden: () => this.openGarden(), rabbits: () => this.openRabbits(), pigPen: () => this.openPigPen(), apiary: () => this.openApiary(), orchard: () => this.openOrchard(), stand: () => this.openStand(), holding: () => this.openHolding() })[kind]?.();
  }

  /**
   * Budowa z menu: budynek z podglądem stawia się jak kurnik; gdy podglądu nie da się pokazać
   * (np. brak modelu 3D) – budynek staje sam w pierwszym wolnym miejscu na działce.
   */
  placeBuilding(kind) {
    if (data.buildings[kind]?.levels?.[0]?.footprint) {
      try {
        return this.enterBuildMode(kind);
      } catch (err) {
        console.warn(`[budowa] brak podglądu dla „${kind}” – stawiam automatycznie`, err);
        this.exitBuildMode();
      }
    }
    const spot = findFreeSpot(this.sim.state, data, this.player, 1, kind);
    if (!spot) return this.toasts.show(`⚠️ ${ERRORS.noSpace}`, 'error', 3000);
    const r = this.dispatch({ type: 'build', kind, plotId: spot.plotId, x: spot.x, z: spot.z, rot: spot.rot ?? 0 });
    if (r.ok) {
      this.windows.close(true);
      this.toasts.show(`🏗️ ${data.buildings[kind].name} stoi!`, 'good');
      try {
        this.view.syncAll(this.sim.state);
        this.view.focusOn(r.events.find((e) => e.buildingId)?.buildingId, 30);
      } catch (err) {
        console.warn('[budowa] widok nie pokazał nowego budynku', err);
      }
    }
    return r;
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

  // ---------- F9: etap 4 ----------
  /** Podnosi poziom gracza do co najmniej `level` (odblokowania pola, ciągnika, obory, chlewika). */
  debugLevel(level) {
    const events = [];
    const p = this.player;
    while (p.level < level) addXpRaw(data, p, 200, 'debug', events);
    setLegacyLevel(data, p, p.level); // etap 5: szczeble drzewka odpowiadające poziomowi
    this.sim.emit(events);
  }

  /** F9 (etap 5): cały rozwój gospodarstwa od razu. */
  debugUnlockTree() {
    const p = this.player;
    p.development.owned = data.development.branches.flatMap((b) => b.rungs.map((r) => r.id));
    this.toasts.show('🌳 Całe drzewko rozwoju odblokowane.', 'good', 3000);
  }

  // ---------- F9: etap 5 ----------
  /** Przewiń do dnia `dayInSeason` pory roku o indeksie `seasonIdx` (rano, 7:00). */
  debugSkipToSeasonDay(seasonIdx, dayInSeason = 1) {
    const MPD = data.balance.time.minutesPerDay;
    const per = data.balance.time.daysPerSeason;
    const perYear = per * data.balance.time.seasons.length;
    const cal = this.sim.calendar;
    const nowIdx = cal.seasonIndex * per + (cal.dayInSeason - 1);
    let days = seasonIdx * per + (dayInSeason - 1) - nowIdx;
    if (days <= 0) days += perYear;
    this.windows.close();
    this.skipTime(days * MPD - (this.sim.state.time.minute % MPD) + 7 * 60);
  }

  debugSwarmNow() {
    const events = debugSwarm(this.sim.state, data, this.player);
    if (!events.length) return this.toasts.show(this.player.swarm ? 'Rój już siedzi na drzewie – złap go!' : 'Nie masz uli z pszczołami.', 'warn');
    this.sim.emit(events);
    this.toasts.show('🐝 Rójka! Rój siedzi na drzewie – złap go do pustego ula, zanim odleci.', 'good', 5000);
  }

  debugKitsNow() {
    const events = debugKits(this.sim.state, data, this.player);
    if (!events.length) return this.toasts.show('Brak samicy królika w klatce.', 'warn');
    this.sim.emit(events);
    this.view.syncAll(this.sim.state);
    this.toasts.show(`🐇 Króliczki! ${events.find((e) => e.type === 'kitsBorn')?.count ?? 0} młodych w klatce.`, 'good', 4000);
  }

  debugScenarioEnd(result) {
    if (!this.sim.state.scenario) return this.toasts.show('To nie jest scenariusz – zacznij go z ekranu nowej gry.', 'warn');
    const events = forceScenarioEnd(this.sim.state, data, result);
    if (!events.length) return this.toasts.show('Scenariusz już się skończył.', 'warn');
    this.windows.close();
    this.sim.emit(events);
  }

  debugUnlockFarm() {
    this.debugLevel(10);
    this.player.cash += 600;
    this.toasts.show('🔓 Pole, ciągnik, obora i chlewik odblokowane (+600 zł). Wytycz pole: P, budynki: B.', 'good', 5000);
  }

  debugGiveTractor() {
    this.debugLevel(8);
    const m = this.player.machines;
    m.tractor = { model: 'old', condition: 0.9, brokenUntil: 0, broken: false, hours: 0 };
    for (const t of ['plow', 'seeder', 'trailer', 'mower', 'sprayer']) m.tools[t] = true;
    this.player.inventory.fuel = (this.player.inventory.fuel ?? 0) + 60;
    this.toasts.show('🚜 Masz ciągnik z pługiem, siewnikiem, przyczepą, kosiarką i opryskiwaczem (+60 l paliwa).', 'good', 4000);
    this.view.syncAll(this.sim.state);
  }

  /** Gotowe zagony: jeśli nie ma pola – wytycza je i obsiewa (dla testu wyglądu upraw). */
  debugEnsureBeds() {
    const p = this.player;
    if (!p.beds.length) {
      this.debugLevel(7);
      p.cash += 200;
      this.sim.dispatch({ type: 'layoutField', farmId: p.id, plotId: p.plotId });
    }
    const crops = Object.keys(data.crops.crops);
    p.beds.forEach((b, i) => {
      if (b.crop) return;
      b.soil = 'sown';
      b.crop = crops[i % crops.length];
      b.growth = 0.1;
      b.sownDay = this.sim.calendar.day;
    });
  }

  debugGrow(amount) {
    this.debugEnsureBeds();
    for (const b of this.player.beds) if (b.crop) b.growth = Math.min(1, b.growth + amount);
    this.view.syncAll(this.sim.state);
    this.toasts.show(amount >= 1 ? '🌾 Wszystko dojrzało – żniwa! (okno Pole → Gotowe → Zbiór)' : '🌱 Uprawy podrosły.', 'good');
  }

  debugWeather(kind) {
    const st = this.sim.state;
    const today = st.weather.today ?? { day: this.sim.calendar.day };
    if (kind === 'storm') st.weather.today = { ...today, type: 'storm', hail: false };
    if (kind === 'drought') {
      st.weather.today = { ...today, type: 'drought', hail: false };
      for (const b of this.player.beds) b.moisture = Math.min(b.moisture, 0.1);
      this.sim.forceEvent('drought', this.playerId);
    }
    if (kind === 'hail') {
      st.weather.today = { ...today, type: 'storm', hail: true };
      for (const b of this.player.beds) if (b.crop) b.growth = Math.max(b.growth, 0.3);
      const e = weatherDamage(st, data, this.player, 'hail');
      if (e) this.sim.emit([e]);
    }
    this.sim.emit([{ type: 'weatherChanged', day: today.day, weather: st.weather.today.type, hail: st.weather.today.hail }]);
  }

  debugCowBirth() {
    const p = this.player;
    let cow = p.livestock.find((a) => a.role === 'cow');
    if (!cow) {
      this.debugLevel(9);
      p.cash += 500;
      let shed = p.buildings.find((b) => b.type === 'cowshed');
      if (!shed) {
        const spot = findFreeSpot(this.sim.state, data, p, 1, 'cowshed');
        if (spot) this.sim.dispatch({ type: 'build', farmId: p.id, kind: 'cowshed', ...spot });
        shed = p.buildings.find((b) => b.type === 'cowshed');
      }
      if (shed) this.sim.dispatch({ type: 'buyLivestock', farmId: p.id, kind: 'cow', breed: 'polishRed', buildingId: shed.id });
      cow = p.livestock.find((a) => a.role === 'cow');
    }
    if (!cow) return this.toasts.show('Nie udało się postawić obory – brak miejsca na działce.', 'warn');
    cow.pregnantDays = 1;
    cow.sireBreed = cow.breed;
    const MPD = data.balance.time.minutesPerDay;
    this.skipTime(MPD - (this.sim.state.time.minute % MPD) + 5);
    this.view.syncAll(this.sim.state);
  }

  /** „Rozbudowane gospodarstwo”: 40 kur, 10 krów, 10 świń, 30 zagonów – test wydajności. */
  debugBigFarm() {
    const st = this.sim.state;
    const p = this.player;
    this.debugLevel(14);
    p.cash += 20000;
    const fid = p.id;
    const go = (cmd) => this.sim.dispatch({ farmId: fid, ...cmd });
    // kurniki i kury – NAJPIERW (zanim zagony zajmą podwórko): stawiamy kurniki z miejscem na pełną rozbudowę,
    // aż zmieści się 40 kur, i dokupujemy kury do 40 dorosłych
    const coopLevels = data.buildings.coop.levels;
    const coopCap = () => p.coops.reduce((s, c) => s + coopLevels[c.level - 1].capacity, 0);
    for (const c of p.coops) while (c.level < coopLevels.length && go({ type: 'upgradeCoop', coopId: c.id }).ok);
    for (let n = 0; n < 6 && coopCap() < 42; n++) {
      const spot = findFreeSpot(st, data, p, coopLevels.length, 'coop') ?? findFreeSpot(st, data, p, 1, 'coop');
      if (!spot || !go({ type: 'buildCoop', plotId: spot.plotId, x: spot.x, z: spot.z, rot: spot.rot }).ok) break;
      const c = p.coops[p.coops.length - 1];
      while (c.level < coopLevels.length && go({ type: 'upgradeCoop', coopId: c.id }).ok);
    }
    const adults = () => p.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length;
    for (let i = 0; i < 80 && adults() < 40; i++) if (!go({ type: 'buyHen' }).ok) break;
    // działki: pierwsza dokupiona – na oborę i chlewik, kolejne – pod zagony (aż będzie 30)
    const forSale = plotsForSale(st, data).filter((id) => st.land.auction?.plotId !== id);
    const barnPlot = forSale.shift();
    if (barnPlot) go({ type: 'buyPlot', plotId: barnPlot });
    for (const kind of ['cowshed', 'pigsty']) {
      if (!p.buildings.some((b) => b.type === kind)) {
        let spot = findFreeSpot(st, data, p, 3, kind, { plots: barnPlot ? [barnPlot] : null });
        // nie mieści się obok obory – dokupujemy kolejną działkę na ten budynek
        if (!spot && forSale.length) {
          const extra = forSale.shift();
          if (go({ type: 'buyPlot', plotId: extra }).ok) spot = findFreeSpot(st, data, p, 3, kind, { plots: [extra] });
        }
        spot ??= findFreeSpot(st, data, p, 3, kind) ?? findFreeSpot(st, data, p, 1, kind);
        if (spot) go({ type: 'build', kind, ...spot });
      }
      const b = p.buildings.find((x) => x.type === kind);
      if (b) while (go({ type: 'upgradeBuilding', buildingId: b.id }).ok);
    }
    for (const plotId of forSale) {
      if (p.beds.length >= 30) break;
      go({ type: 'buyPlot', plotId });
      go({ type: 'layoutField', plotId });
    }
    if (p.beds.length < 30) go({ type: 'layoutField', plotId: p.plotId });
    const cs = p.buildings.find((b) => b.type === 'cowshed');
    const ps = p.buildings.find((b) => b.type === 'pigsty');
    for (let i = 0; cs && i < 10; i++) go({ type: 'buyLivestock', kind: 'cow', breed: i % 3 ? 'holstein' : 'polishRed', buildingId: cs.id });
    for (let i = 0; ps && i < 10; i++) go({ type: 'buyLivestock', kind: i < 2 ? 'sow' : 'piglet', breed: ['whitePig', 'pulawska', 'zlotnicka'][i % 3], buildingId: ps.id });
    this.debugGiveTractor();
    this.debugEnsureBeds();
    for (const b of p.beds) if (b.crop) b.growth = 0.2 + (Math.abs(Math.round(b.x * 3 + b.z)) % 9) / 10;
    Object.assign(p.inventory, { hay: (p.inventory.hay ?? 0) + 40, feed: p.inventory.feed + 40, barley: (p.inventory.barley ?? 0) + 60 });
    this.view.syncAll(st);
    this.toasts.show(`🏭 Rozbudowane gospodarstwo: ${adults()} kur, ${p.livestock.filter((a) => a.species === 'cow').length} krów, ${p.livestock.filter((a) => a.species === 'pig').length} świń, ${p.beds.length} zagonów.`, 'good', 6000);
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
    this.windows.enqueue(panelFactory, isValid ?? (() => this.sim.state.time.minute - born < 720));
  }

  /** Następne okno z kolejki (jedna kolejka w menedżerze okien; nie w trybie budowy). */
  showNextEvent() {
    this.windows.showNext();
  }

  pendingEvents() {
    return this.sim.state.events.active.filter((a) => (a.farmId === this.playerId || (!a.farmId && !(a.decided ?? []).includes(this.playerId))) && ['disease', 'wholesaler', 'festival', 'roofHen', 'collector', 'cowEscape', 'drought', 'harvestBreakdown', 'flies', 'dozynki', 'hornets', 'rabbitEscape', 'honeyFestival'].includes(a.defId));
  }

  openPendingEvent() {
    const act = this.pendingEvents()[0];
    if (!act) return;
    if (act.defId === 'collector') return this.openCollector();
    const def = data.events.defs[act.defId];
    const text = {
      wholesaler: `Hurtownik czeka: ${act.qty} jajek po ${zl(act.price)}.`,
      roofHen: 'Kura wciąż siedzi na dachu kościoła! Kliknij ją.',
      festival: 'Festyn! Zgłaszasz kurę do konkursu?',
      cowEscape: 'Sąsiad wciąż czeka na rozliczenie za kapustę, którą zjadła twoja krowa.',
      drought: 'Susza! Beczkowóz może podlać zagony.',
      harvestBreakdown: 'Ciągnik stoi zepsuty w środku żniw. Co robimy?',
      flies: 'Muchy męczą krowy – mleka coraz mniej.',
      dozynki: 'Dożynki! Zgłaszasz dynię i krowę do konkursów?',
      hornets: 'Szerszenie wciąż polują przy ulach. Co robimy?',
      rabbitEscape: 'Królik wciąż siedzi w kapuście sąsiada!',
      honeyFestival: 'Święto miodu! Zgłaszasz swój miód do konkursu? (wyniki o 15:00)',
    }[act.defId] ?? 'Kury chorują. Wezwać weterynarza?';
    this.openPanel(eventPanel({ type: 'eventHappened', defId: act.defId, eventId: act.id, title: def.title, icon: def.icon, text, qty: act.qty, price: act.price, fine: act.fine, vetPrice: data.balance.shop.vetPrice }, this));
  }

  onSimEvent(e) {
    const state = this.sim.state;
    this.view.handleEvent(e, state);
    this.tutorial.handleEvent(e, this.playerId);
    const mine = this.isMine(e);
    branchEvent(this, e); // etap 5: rój, pszczoły, króliki, resztki, sad, stoisko, konkurs miodów
    if (mine && IMPORTANT.has(e.type)) this.attention({ levelUp: 'nowy poziom!', rareHatched: 'wykluło się coś rzadkiego!', henBroody: 'kura została kwoką', auctionAnnounced: 'licytacja działki', goalCompleted: 'cel osiągnięty', farmBankrupt: 'bankructwo', tractorBroken: 'ciągnik się zepsuł', calfBorn: 'urodziło się cielę', pigletsBorn: 'urodziły się prosięta', helperQuit: 'pomocnik odchodzi', weatherDamage: 'szkody w uprawach', cropLost: 'uprawa zmarzła', scenarioEnded: 'koniec scenariusza' }[e.type]);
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
        // etap 5.1: automatyczna sprzedaż nadwyżek (pomocnik albo pośrednik)
        if (e.auto) this.toasts.show(`🤖 ${e.fee > 0 ? 'Pośrednik' : 'Pomocnik'} sprzedał do skupu: ${data.items[e.item]?.icon ?? ''} ${data.items[e.item]?.name ?? e.item} ×${e.qty} za ${zl(e.total)}${e.fee > 0 ? ` (prowizja ${zl(e.fee)})` : ''}.`, 'info', 4000, { quiet: true });
        break;
      }
      case 'stallListed':
        if (mine && e.auto) this.toasts.show(`🤖 Na stragan trafiło: ${data.items[e.item]?.icon ?? ''} ${data.items[e.item]?.name ?? e.item} ×${e.qty} (automatyczna sprzedaż).`, 'info', 3500, { quiet: true });
        break;
      case 'autoSellSet':
        if (mine) this.toasts.show(e.to ? `🤖 Ustawiono: ${data.items[e.item]?.name ?? e.item} – zostaw ${e.keep}, nadwyżkę ${e.to === 'market' ? 'na targ' : 'do skupu'}.` : `🤖 Wyłączono automatyczną sprzedaż: ${data.items[e.item]?.name ?? e.item}.`, 'good', 3000);
        break;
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
        // w scenariuszu bankructwo kończy scenariusz – pokaże to ekran końca, nie okno bankructwa
        if (mine && this.mode !== 'scenario') this.queueEvent(() => bankruptPanel(this));
        else if (mine) break;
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
      // ---------- etap 4 ----------
      case 'fieldWorkDone': {
        if (e.farmId !== this.playerId) break;
        if (e.failed) {
          this.toasts.show(`⚠️ ${ACTION_NAMES[e.action]} nie wyszła: ${ERRORS[e.failed] ?? e.failed}`, 'warn', 3500);
          break;
        }
        if (e.targetFarmId !== this.playerId) break;
        if (e.action === 'harvest' || e.action === 'mow') {
          const sold = e.sold ? ` (nie zmieściło się ${e.sold} – sprzedane od ręki za ${zl(e.total ?? 0)})` : '';
          this.toasts.show(`🧺 ${e.action === 'mow' ? 'Skoszone' : 'Zebrane'}: ${itemLabel(data, e.item)} ${qtyText(e.item, e.qty)}${sold}`, 'good', 3500, { quiet: e.byHelper });
        }
        break;
      }
      case 'cropReady':
        if (mine) this.toasts.show(`🌾 Dojrzało: ${cropDef(data, e.crop)?.name}! Zbierz w ciągu kilku dni, zanim przejrzeje.`, 'good', 4000, { quiet: true });
        break;
      case 'cropLost':
        if (mine) this.toasts.show(`❄️ ${cropDef(data, e.crop)?.name} zmarzła – zima przyszła przed zbiorem.`, 'error', 5000);
        break;
      case 'weatherChanged': {
        const w = data.weather.types[e.weather];
        if (['storm', 'drought', 'frost'].includes(e.weather) || e.hail) this.toasts.show(`${w.icon} Dziś: ${w.name}${e.hail ? ' – może sypnąć gradem!' : ''}`, 'warn', 4000);
        break;
      }
      case 'weatherDamage':
        if (mine) this.toasts.show(`${e.kind === 'hail' ? '🌨️ Grad' : '🥶 Przymrozek'} zniszczył część upraw (${e.beds.length} zag., strata ok. ${zl(e.lostValue)})${e.payout ? ` – ubezpieczenie wypłaca ${zl(e.payout)}` : ''}.`, e.payout ? 'warn' : 'error', 6000);
        break;
      case 'insurancePaid':
        if (mine) this.toasts.show(`🛡️ Ubezpieczenie wypłaca ${zl(e.payout)} za suszę.`, 'good', 4000);
        break;
      case 'tractorBroken':
        if (mine) this.toasts.show('🔧 Ciągnik się zepsuł! Mechanik w miasteczku (okno Miasteczko → Maszyny).', 'error', 6000);
        break;
      case 'workBlocked':
        if (mine) this.toasts.show(`⛽ ${ACTION_NAMES[e.action] ?? 'Praca'} czeka: brak paliwa do ciągnika. Kup w miasteczku.`, 'warn', 5000);
        break;
      case 'combineDone':
        if (mine) this.toasts.show(`🚜 Kombajn skosił ${e.beds} zagonów zboża.`, 'good', 4000);
        break;
      case 'milkCollected':
        if (mine) this.toasts.show(`🥛 Wóz ze zlewni zabrał ${e.liters} l mleka: +${zl(e.total)}.`, 'good', 3000, { quiet: true });
        break;
      case 'milkSpoiled':
        if (mine) this.toasts.show(`🥛 ${e.liters} l mleka się zepsuło – zbyt długo stało.`, 'warn', 4000);
        break;
      case 'calfBorn':
        if (!mine) break;
        this.fly.confetti(e.rare ? 80 : 30);
        this.toasts.show(`🐮 ${e.motherName} urodziła cielę${e.rare ? ` – rzadkiej rasy: ${beastBreed(data, e.breed).name}!` : '!'}`, 'good', 6000);
        break;
      case 'pigletsBorn':
        if (mine) this.toasts.show(`🐷 ${e.motherName} ma ${e.count} prosiąt!`, 'good', 5000);
        break;
      case 'beastSick':
        if (mine) this.toasts.show(`🤒 ${e.name} choruje – wezwij weterynarza (okno budynku).`, 'warn', 5000);
        break;
      case 'livestockBought':
        if (mine) this.toasts.show(`${speciesIcon(e.species ?? e.kind)} Nowe zwierzę: ${e.name} (${beastBreed(data, e.breed).name}).`, 'good', 3500);
        break;
      case 'livestockSold':
        if (mine) this.toasts.show(`💰 Sprzedano: ${e.name}${e.weight ? ` (${Math.round(e.weight)} kg)` : ''} za ${zl(e.price)}.`, 'good', 3500);
        break;
      case 'machineBought':
        if (mine) this.toasts.show(`🚜 Kupiono: ${data.machines.tools[e.item]?.name ?? (e.item === 'tractor' ? data.machines.tractors.old.name : data.machines.tractors.new.name)}!`, 'good', 4000);
        break;
      case 'feedMilled':
        if (mine) this.toasts.show(`⚙️ Śrutownik zrobił ${e.bags} worków paszy.`, 'good', 2500);
        break;
      case 'buildingUpgraded':
        if (mine) this.toasts.show(`🔨 ${data.buildings[e.kind].name} rozbudowana!`, 'good', 3000);
        break;
      case 'fieldLaidOut':
        if (mine) this.toasts.show(`📐 Wytyczono ${e.beds.length} zagonów. Zaoraj je i obsiej (okno Pole).`, 'good', 4000);
        break;
      case 'helperQuit':
        if (mine) this.toasts.show(`😠 ${e.name} rzuca robotę${e.toFarmId ? ` i idzie do: ${this.sim.farm(e.toFarmId).owner}` : ''}! Za niska dniówka.`, 'error', 6000);
        break;
      case 'orderDelivery':
        if (mine) this.toasts.show(`🥛 Dostawa dla: ${e.client} (${e.delivered}/${e.of}) +${zl(e.total)}`, 'good', 2500, { quiet: true });
        break;
      case 'marketOpened':
        if (this.player.level >= 2) this.toasts.show(e.festival ? '🎪 Festynowy targ otwarty!' : '🧺 Targ otwarty! Kliknij plac przy kościele, żeby wystawić jajka.', 'info', 3500);
        if (this.skip?.kind === 'market') this.stopSkip();
        break;
      // ---------- etap 5: scenariusze ----------
      case 'scenarioEnded':
        if (mine) this.onScenarioEnded(e);
        break;
      case 'debtInstallment':
        if (mine) this.toasts.show(`🏦 Bank pobrał ratę: ${zl(e.amount)}. ${e.left > 0 ? `Do spłaty zostało ${zl(e.left)}.` : 'Dług spłacony!'}`, 'info', 5000);
        break;
      default:
    }
  }

  // ---------- świat 3D: klik i podpowiedzi ----------
  onWorldClick(pick) {
    if (this.buildMode) {
      // tablet: stuknięcie przenosi podgląd w to miejsce (stawia przycisk „Postaw”)
      if (this.view.isTouch) {
        // tablet: podgląd budynku staje tam, gdzie stuknął palec (potem można go przeciągnąć palcem)
        const p = this.view.groundUnderPointer();
        if (p) this.view.touchGhost = p;
        return;
      }
      return this.placeCoop();
    }
    if (!pick) {
      // stuknięcie w puste miejsce na mapie zamyka okno („dotknięcie tła”)
      if (this.windows.current && !this.windows.current.panel.modal) this.windows.close();
      return;
    }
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
        this.openMarket();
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
      // etap 4
      case 'bed':
        if (pick.farmId === this.playerId && findBed(this.player, pick.id)?.garden) this.openGarden({ bedId: pick.id });
        else if (pick.farmId === this.playerId) this.openField({ plotId: pick.plotId, bedId: pick.id });
        else this.toasts.show(`To pole: ${this.sim.farm(pick.farmId).owner}.`, 'info');
        break;
      case 'meadow':
        if (pick.farmId === this.playerId) this.openPanel(fieldPanel(this, { plotId: pick.plotId }));
        break;
      case 'building':
        if (pick.farmId === this.playerId) this.openBuilding(pick.id);
        else this.toasts.show(`To ${data.buildings[pick.kind].name.toLowerCase()}: ${this.sim.farm(pick.farmId).owner}.`, 'info');
        break;
      case 'beast':
        if (pick.farmId === this.playerId && this.player.livestock.find((a) => a.id === pick.id)?.species === 'rabbit') this.openRabbits({ animalId: pick.id });
        else if (pick.farmId === this.playerId) this.openBeastCard(pick.id);
        break;
      // etap 5
      case 'tree':
        if (pick.farmId === this.playerId) this.openOrchard({ treeId: pick.id });
        else this.toasts.show(`To drzewo: ${this.sim.farm(pick.farmId).owner}. Cudzych owoców nie zrywamy! 🍎`, 'info');
        break;
      case 'feature':
        if (pick.farmId === this.playerId) this.openFeature(pick.id);
        else this.toasts.show(`To ${featureInfo(data, pick.kind).name}: ${this.sim.farm(pick.farmId).owner}.`, 'info');
        break;
      case 'scraps':
        if (pick.farmId === this.playerId) collectScraps(this, pick.houseId);
        else this.toasts.show('Te resztki sąsiedzi wystawili dla innej świnki. 🐷', 'info');
        break;
      case 'swarm':
        if (pick.farmId === this.playerId) catchSwarm(this);
        else this.toasts.show(`To rój z pasieki: ${this.sim.farm(pick.farmId).owner}. Niech sam go łapie! 🐝`, 'info');
        break;
      case 'tractor':
        if (pick.farmId === this.playerId) this.openField();
        break;
      case 'town':
        this.openTown();
        break;
      case 'milkCans':
        if (pick.farmId === this.playerId) this.openFarm('milk');
        break;
      default:
    }
  }

  tooltipFor(pick) {
    const branch = branchTooltip(this, pick); // etap 5: grządki, ule, klatki, drzewa, cechy działki, resztki, rój
    if (branch !== undefined) return branch;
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
        return `<b>${f.owner}</b>${tip(stallTotal(f) ? `Handluje na targu (${stallTotal(f)} szt. na straganie)` : 'Krząta się po gospodarstwie.')}`;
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
      case 'helper': {
        const h = this.player.helpers?.find((x) => x.name === pick.name) ?? this.player.helpers?.[0];
        return h ? `<b>👨‍🌾 ${h.name}</b><br>Twój pomocnik.${tip('Kliknij – grafik pomocników')}` : null;
      }
      // etap 4
      case 'bed': {
        const farm = this.sim.farm(pick.farmId);
        const bed = findBed(farm, pick.id);
        if (!bed) return null;
        const c = bed.crop ? cropDef(data, bed.crop) : null;
        const phase = ['kiełki', 'młode rośliny', 'dojrzewa', 'gotowe do zbioru!'][bedPhase(data, bed)] ?? '';
        const what = c ? `${c.icon} ${c.name} – ${phase}${isReady(bed) ? '' : ` (${Math.round(bed.growth * 100)}%)`}` : { grass: 'Darń – trzeba zaorać', plowed: 'Zaorane – można siać', stubble: 'Ściernisko' }[bed.soil] ?? '';
        return `<b>🌾 Zagon${farm.id === this.playerId ? '' : `: ${farm.owner}`}</b><br>${what}${farm.id === this.playerId ? `<br>💧 ${Math.round(bed.moisture * 100)}% · 🌿 chwasty ${Math.round(bed.weeds * 100)}%${tip('Kliknij – okno pola')}` : ''}`;
      }
      case 'meadow': {
        const farm = this.sim.farm(pick.farmId);
        const m = findMeadow(farm, pick.plotId);
        return m ? `<b>🌿 Łąka${farm.id === this.playerId ? '' : `: ${farm.owner}`}</b><br>Trawa: ${Math.round(m.grass * 100)}%` : null;
      }
      case 'building': {
        const farm = this.sim.farm(pick.farmId);
        const b = findBuilding(farm, pick.id);
        if (!b) return null;
        const def = buildingDef(data, b);
        const n = beastsIn(farm, b.id).length;
        const isShed = b.type === 'cowshed' || b.type === 'pigsty';
        const mine = farm.id === this.playerId;
        const c = herdCounts(farm, b.id);
        const kind = b.type === 'cowshed' ? ['krowa', 'krowy', 'krów'] : ['świnia', 'świnie', 'świń'];
        const plural = (k) => (k === 1 ? kind[0] : k % 10 >= 2 && k % 10 <= 4 && (k % 100 < 10 || k % 100 >= 20) ? kind[1] : kind[2]);
        const where = [
          `W ${b.type === 'cowshed' ? 'oborze' : 'chlewiku'}: ${c.inside} ${plural(c.inside)}`,
          c.pen ? `na wybiegu: ${c.pen}` : '',
          c.meadow ? `na łące: ${c.meadow}` : '',
          c.moving ? `w drodze: ${c.moving}` : '',
        ].filter(Boolean).join(' · ');
        return `<b>${data.buildings[b.type].icon} ${def.name}${mine ? '' : `: ${farm.owner}`}</b>${isShed ? `<br>${where}<br>Miejsc: ${n}/${def.capacity}${mine ? `<br>Żłób: ${Math.round(b.trough)} porcji · woda ${Math.round(b.water * 100)}%` : ''}` : ''}${mine ? tip('Kliknij, aby otworzyć') : ''}`;
      }
      case 'beast': {
        const farm = this.sim.farm(pick.farmId);
        const a = farm?.livestock.find((x) => x.id === pick.id);
        if (!a) return null;
        const br = beastBreed(data, a.breed);
        const info = a.species === 'pig' ? `${Math.round(a.weight)} kg` : a.role === 'cow' ? `${Math.round(a.yieldToday * 10) / 10} l mleka dziennie` : '';
        return `<b>${speciesIcon(a.species)} ${a.name}</b> <span class="tip">(${br.name}${farm.id === this.playerId ? '' : ` · ${farm.owner}`})</span><br>${info}${a.sickUntil > state.time.minute ? '<br>🤒 chora' : ''}${farm.id === this.playerId ? tip('Kliknij – karta zwierzęcia') : ''}`;
      }
      case 'tractor': {
        const farm = this.sim.farm(pick.farmId);
        const t = farm.machines.tractor;
        return t ? `<b>🚜 ${data.machines.tractors[t.model].name}${farm.id === this.playerId ? '' : `: ${farm.owner}`}</b><br>Stan: ${Math.round(t.condition * 100)}%${t.broken ? ' · zepsuty!' : ''}` : null;
      }
      case 'town':
        return `<b>🏘️ Do miasteczka</b><br>Skup zboża i żywca, paliwo, nawóz, maszyny, mechanik.<br>${isTownOpen(state, data) ? 'Teraz otwarte.' : 'Teraz zamknięte.'}${tip('Kliknij, aby pojechać')}`;
      case 'milkCans':
        return `<b>🥛 Bańki na mleko</b><br>${qtyText('milk', this.sim.farm(pick.farmId).inventory.milk ?? 0)} – wóz ze zlewni przyjeżdża o ${data.town.dairy.truckHour}:00.`;
      default:
        return FLAVOR[pick.type] ? `<b>${FLAVOR[pick.type].split('.')[0]}</b>${tip(FLAVOR[pick.type].split('.').slice(1).join('.').trim())}` : null;
    }
  }

  onWorldHover(pick) {
    this.hoverPick = pick;
    this.updateTooltip();
  }

  updateTooltip() {
    if (this.pressTipUntil > performance.now()) return; // podpowiedź z przytrzymania palca
    this.pressTipUntil = 0;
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
      else if (e.key === 'r' && !this.buildMode) this.windows.isOpen('development') ? this.windows.close() : this.openDevelopment();
      else if (e.key === 'b' || e.key === 'B') this.windows.isOpen('build') ? this.windows.close() : this.openBuild();
      else if (e.key === 'p' || e.key === 'P') this.openField();
      else if (e.key === 'g' || e.key === 'G') this.openFarm();
      else if (e.key === 'm' || e.key === 'M') this.openTown();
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
    // następna klatka zamówiona NA POCZĄTKU: wyjątek w tej klatce nie zatrzyma gry
    requestAnimationFrame((t) => this.frame(t));
    try {
      this.frameBody(now);
    } catch (err) {
      this.reportError(err);
    }
  }

  /** Kroki symulacji na tę klatkę (stały krok = 1 minuta gry); zwraca liczbę kroków. */
  stepSim(dt) {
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
    return steps;
  }

  frameBody(now) {
    // zacięcie: przerwa między klatkami > 2 s przy widocznej karcie → do dziennika dotyku
    if (this.lastTime && now > 15000 && now - this.lastTime > 2000 && !document.hidden && this.tapGuard) this.tapGuard.log('zacięcie gry', { ms: Math.round(now - this.lastTime) });
    const dt = Math.min(0.1, (now - this.lastTime) / 1000);
    this.lastTime = now;
    // Stały krok symulacji: 1 minuta gry; liczba kroków zależy od czasu i prędkości.
    const t0 = performance.now();
    let steps = 0;
    // symulacja w osłonie: jej błąd idzie do dziennika, a świat i tak się narysuje (niżej view.update)
    try {
      steps = this.stepSim(dt);
    } catch (err) {
      if (this.skip) this.stopSkip();
      this.logError('błąd symulacji', err);
      this.reportError(err);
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
    try {
      this.attnLayer.update(dt);
    } catch (err) {
      this.logError('ikony uwagi', err);
    }
    this.hud.update(ctx.state, data, this.player, ctx.minute, this.skip ? 99 : this.speed, { holdEggs: this.hold.eggs, holdCash: this.hold.cash, pendingEvents: this.pendingEvents().length, unread: this.toasts.unread, attention: this.attnLayer.count(), attnFilter: this.attnLayer.filter });
    this.tutorial.update(!!this.windows.current);

    this.uiTimer = (this.uiTimer ?? 0) - dt;
    if (this.uiTimer <= 0) {
      this.uiTimer = 0.2;
      this.windows.sweep();
      try {
        this.windows.refresh(ctx);
      } catch (err) {
        // okno, które nie umie się odświeżyć, zamykamy – zamiast zostawiać zepsute na ekranie
        this.windows.close(true);
        this.reportError(err);
      }
      this.updateTooltip();
      this.showNextEvent();
    }
    if (DEBUG) this.updateFps(now, simMs);
  }

  /** Mały licznik FPS na dole ekranu (tylko w trybie testowym: npm run dev albo ?debug=1). */
  updateFps(now, simMs) {
    if (!this.fps) {
      const el = document.createElement('div');
      el.id = 'fps';
      document.body.appendChild(el);
      this.fps = { el, frames: 0, since: now, sim: 0 };
    }
    const f = this.fps;
    f.frames += 1;
    f.sim = Math.max(f.sim, simMs);
    if (now - f.since < 500) return;
    const fps = Math.round((f.frames * 1000) / (now - f.since));
    const calls = this.view.renderer?.info?.render?.calls ?? 0;
    f.el.textContent = `${fps} FPS · sym ${f.sim.toFixed(1)} ms · ${calls} wyw.`;
    f.el.title = 'Klatki na sekundę · najdłuższy krok symulacji · wywołania rysowania';
    f.el.classList.toggle('slow', fps < 30);
    f.frames = 0;
    f.since = now;
    f.sim = 0;
  }
}

window.addEventListener('DOMContentLoaded', async () => {
  // modele z plików .glb wczytujemy raz, przed startem gry (brak pliku = model z brył i ostrzeżenie w konsoli)
  const note = document.querySelector('#loading > div:last-child');
  await preloadModels((p) => {
    if (note) note.textContent = `Ładowanie modeli… ${Math.round(p * 100)}%`;
  });
  try {
    window.game = new Game();
  } catch (err) {
    console.error(err);
    document.getElementById('loading').innerHTML = `<div class="logo">Ups!</div><div>Gra nie mogła się uruchomić: ${err.message}</div><div style="font-size:14px;margin-top:8px">Spróbuj odświeżyć stronę albo użyj innej przeglądarki (z obsługą WebGL).</div>`;
  }
});
