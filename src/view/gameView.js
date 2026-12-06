// Widok gry: łączy scenę Three.js z symulacją. Tylko CZYTA stan symulacji
// i reaguje na jej zdarzenia (np. „kura idzie do gniazda”, „lis w kurniku”).
import * as THREE from 'three';
import { createWorld } from './world.js';
import { CameraController } from './cameraController.js';
import { DayNight } from './dayNight.js';
import { Effects } from './effects.js';
import { CoopsView } from './coopsView.js';
import { HensView } from './hensView.js';
import { VillagersView } from './villagersView.js';
import { SeasonsView } from './seasons.js';
import { PlotsView } from './plotsView.js';
import { FarmView } from './farmView.js';
import { BranchesView } from './branchesView.js';
import { TrafficView } from './trafficView.js';
import { windUniforms } from './wind.js';
import { makeShopMarker } from './sprites.js';
import { createModel } from './models/registry.js';
import { matPlain } from './materials.js';
import { PALETTE } from './palette.js';
import { SHOP, PLOTS, PLACES } from './layout.js';
import { heightAt } from './terrain.js';
import { hourOf, isDaytimeForHens, isHenSad, calendarOf, isMarketOpen, stallTotal, helperNow } from '../sim/index.js';

export class GameView {
  /**
   * @param farmsMeta lista gospodarstw (id, name, color, plotId, ownerType, ownerShort) – do zbudowania działek
   */
  constructor(container, data, farmsMeta, { onClick, onHover } = {}) {
    this.container = container;
    this.data = data;
    this.onClick = onClick;
    this.onHover = onHover;
    this.playerFarmId = farmsMeta.find((f) => f.ownerType === 'player')?.id ?? 'farm1';

    const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
    renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2)); // ustawiane potem przez setQuality()
    renderer.setSize(container.clientWidth, container.clientHeight);
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = THREE.PCFShadowMap;
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    container.appendChild(renderer.domElement);
    this.renderer = renderer;
    // utrata grafiki (kontekstu WebGL): przeglądarka może ją odebrać, gdy brakuje pamięci karty graficznej.
    // Three.js sam ją przywraca, gdy przeglądarka odda; gra (main.js) pilnuje, by wróciła – w razie czego odświeża stronę.
    this.contextLost = false;
    // rozszerzenie do przywracania trzeba wziąć zawczasu – po utracie przeglądarka już go nie wyda
    this.loseExt = renderer.getContext().getExtension('WEBGL_lose_context');
    renderer.domElement.addEventListener('webglcontextlost', () => {
      this.contextLost = true;
      this.onContextLost?.();
    });
    renderer.domElement.addEventListener('webglcontextrestored', () => {
      this.contextLost = false;
      this.onContextRestored?.();
    });

    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(30, container.clientWidth / container.clientHeight, 0.5, 600);
    const home = PLOTS[farmsMeta.find((f) => f.id === this.playerFarmId).plotId].slots[0];
    this.cameraCtl = new CameraController(this.camera, renderer.domElement, { target: new THREE.Vector3(home.x - 6, 0, home.z + 2), distance: 46 });

    this.world = createWorld(this.scene, farmsMeta);
    this.dayNight = new DayNight(this.scene, renderer);
    for (const l of this.world.lanterns) this.dayNight.addLantern(l.lamp, l.pos);
    this.effects = new Effects(this.scene);
    this.effects.setChimneys(this.world.chimneys);
    this.coops = new CoopsView(this.scene, data, this.effects);
    this.hens = new HensView(this.scene, this.coops, this.effects);
    this.villagers = new VillagersView(this.scene, this.world, farmsMeta);
    this.seasons = new SeasonsView(this.scene, this.world);
    this.plots = new PlotsView(this.scene, data);
    this.farm = new FarmView(this.scene, data, this.effects);
    // etap 5: króliki, pszczoły i rój, drzewa owocowe, cechy działki, resztki przy domach
    this.branches = new BranchesView(this.scene, data, this.farm, this.effects, this.playerFarmId);
    this.traffic = new TrafficView(this.scene, data, this.effects);
    // busik kolekcjonera (widoczny w dniu jego wizyty)

    this.shopMarker = makeShopMarker();
    this.shopMarker.position.set(SHOP.x, 9, SHOP.z);
    this.scene.add(this.shopMarker);

    // jajka na straganach
    this.eggGeo = new THREE.SphereGeometry(0.07, 8, 6);
    this.eggGeo.scale(1, 1.3, 1);
    this.stallEggs = {};
    for (const [fid, st] of Object.entries(this.world.stalls)) {
      this.stallEggs[fid] = Array.from({ length: 18 }, (_, i) => {
        const e = new THREE.Mesh(this.eggGeo, matPlain(i % 3 ? PALETTE.egg : PALETTE.eggWhite));
        e.position.set(-0.95 + (i % 6) * 0.14, 0.12, -0.2 + Math.floor(i / 6) * 0.14);
        e.rotation.z = 1.2;
        e.visible = false;
        st.eggs.add(e);
        return e;
      });
    }

    this.raycaster = new THREE.Raycaster();
    this.pointer = new THREE.Vector2();
    this.pointerInside = false;
    this.hoverKey = '';
    this.touchGhost = null; // tablet: punkt na ziemi, gdzie palec postawił podgląd budowy (null = środek ekranu)
    this.time = 0;
    this.speed = 1;

    const dom = renderer.domElement;
    dom.addEventListener('pointermove', (e) => {
      this.setPointer(e);
      // dotyk nie ma „najechania” – podpowiedzi tylko dla myszy
      this.pointerInside = e.pointerType !== 'touch';
      this.hoverDirty = true;
    });
    // długie przytrzymanie palcem nie otwiera menu przeglądarki
    dom.addEventListener('contextmenu', (e) => e.preventDefault());
    dom.addEventListener('pointerup', (e) => {
      if (e.pointerType === 'touch') {
        this.pointerInside = false;
        this.setHover(null);
      }
    });
    dom.addEventListener('pointerleave', () => {
      this.pointerInside = false;
      this.setHover(null);
    });
    dom.addEventListener('click', (e) => {
      if (this.cameraCtl.consumeDrag()) return;
      this.setPointer(e);
      const hit = this.pick();
      this.onClick?.(hit?.pick ?? null, { x: e.clientX, y: e.clientY }, hit?.object);
    });
    window.addEventListener('resize', () => this.resize());
  }

  /**
   * Jakość grafiki: 'high' – ostro (do 2× pikseli), 'balanced' – tablet (1,5×), 'fast' – słabszy sprzęt
   * (1× i mniejsza mapa cieni). Nie wpływa na grę, tylko na wygląd i płynność.
   */
  /** Ile brył i tekstur trzyma karta graficzna (do dziennika problemów). */
  gpuStats() {
    const m = this.renderer.info.memory;
    return `brył ${m.geometries}, tekstur ${m.textures}, programów ${this.renderer.info.programs?.length ?? '?'}`;
  }

  setQuality(q) {
    const ratio = { high: 2, balanced: 1.5, fast: 1 }[q] ?? 2;
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, ratio));
    this.renderer.setSize(this.container.clientWidth, this.container.clientHeight);
    const size = q === 'fast' ? 1024 : 2048;
    const sh = this.dayNight.sun.shadow;
    if (sh.mapSize.x !== size) {
      sh.mapSize.set(size, size);
      sh.map?.dispose();
      sh.map = null;
    }
  }

  setPointer(e) {
    const rect = this.renderer.domElement.getBoundingClientRect();
    this.pointer.set(((e.clientX - rect.left) / rect.width) * 2 - 1, -((e.clientY - rect.top) / rect.height) * 2 + 1);
  }

  pick() {
    this.raycaster.setFromCamera(this.pointer, this.camera);
    const first = (targets) => {
      const hits = this.raycaster.intersectObjects(targets, true);
      for (const h of hits) {
        for (let o = h.object; o; o = o.parent) {
          if (o.userData.pick && o.visible !== false) return { pick: o.userData.pick, object: o };
        }
      }
      return null;
    };
    // najpierw zwierzęta i podgląd budowy (są małe i mogą być „w środku” pudełek budynków)
    return first(this.hens.pickables.filter((m) => m.visible))
      ?? first([...this.farm.beastPickables, ...this.branches.beastPickables])
      ?? first([...this.coops.pickables, ...this.world.pickables, ...this.villagers.pickables, ...this.traffic.pickables, ...this.farm.pickables, ...this.branches.pickables, ...this.plots.pickables]);
  }

  /** Raycast decyduje tylko, CO jest pod kursorem; zgłaszamy zmianę (bez migania między częściami budynku). */
  setHover(pick) {
    const key = pick ? JSON.stringify(pick) : '';
    if (key === this.hoverKey) return;
    this.hoverKey = key;
    this.renderer.domElement.style.cursor = pick && ['coop', 'shop', 'hen', 'market', 'board', 'roofHen', 'krysia', 'plot', 'collector', 'helper', 'bed', 'meadow', 'building', 'beast', 'tractor', 'town', 'milkCans', 'tree', 'feature', 'scraps', 'swarm'].includes(pick.type) ? 'pointer' : '';
    this.onHover?.(pick);
  }

  resize() {
    const w = this.container.clientWidth;
    const h = this.container.clientHeight;
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(w, h);
  }

  worldPosOf(what) {
    if (what instanceof THREE.Vector3) return what.clone();
    if (what === 'shop') return new THREE.Vector3(SHOP.x, 2.8, SHOP.z + 1);
    if (what === 'market') return this.world.marketCenter.clone().setY(this.world.marketCenter.y + 2);
    if (what === 'board') return new THREE.Vector3(PLACES.noticeBoard.x, 2.6, PLACES.noticeBoard.z);
    if (what === 'krysia') return this.villagers.krysiaHead();
    if (what === 'church') return this.world.churchRoof.clone();
    if (what === 'van') return this.traffic.van.pos.clone().setY(this.traffic.van.pos.y + 2.5);
    if (typeof what !== 'string') return null;
    if (what.startsWith('plot:')) {
      const p = PLOTS[what.slice(5)];
      if (!p) return null;
      const x = (p.rect[0] + p.rect[2]) / 2;
      const z = (p.rect[1] + p.rect[3]) / 2;
      return new THREE.Vector3(x, heightAt(x, z) + 1, z);
    }
    if (what.startsWith('nest:')) {
      const ref = this.coops.get(what.slice(5));
      return ref ? ref.nest.getWorldPosition(new THREE.Vector3()).add(new THREE.Vector3(0, 0.4, 0)) : null;
    }
    const coop = this.coops.get(what);
    if (coop) return coop.object.position.clone().add(new THREE.Vector3(1, 1.5, 0));
    if (what.startsWith('slot:')) {
      const [, plotId, slotId] = what.split(':');
      const s = PLOTS[plotId].slots.find((x) => x.id === slotId);
      return new THREE.Vector3(s.x, heightAt(s.x, s.z) + 1.5, s.z);
    }
    const a = this.hens.get(what);
    if (a) return a.pos.clone().add(new THREE.Vector3(0, 0.6, 0));
    return this.farm.worldPos(what) ?? this.branches.worldPos(what, this.lastState);
  }

  /** Pozycja obiektu na ekranie (piksele). */
  screenPos(what) {
    const p = this.worldPosOf(what);
    if (!p) return null;
    p.project(this.camera);
    const rect = this.renderer.domElement.getBoundingClientRect();
    return { x: rect.left + ((p.x + 1) / 2) * rect.width, y: rect.top + ((1 - p.y) / 2) * rect.height, visible: p.z < 1 && Math.abs(p.x) < 1.05 && Math.abs(p.y) < 1.05 };
  }

  focusOn(what, distance = 32) {
    const p = this.worldPosOf(what);
    if (!p) return;
    // dach kościoła patrzymy „na wysokości”, resztę – od ziemi
    if (what !== 'church') p.y = 0;
    this.cameraCtl.flyTo(p.clone().add(new THREE.Vector3(0, 0, 2)), distance);
  }

  /** Nowy stan gry (nowa gra / wczytanie). */
  reset(state) {
    this.guard('kury', () => this.hens.clear());
    this.guard('kurniki', () => this.coops.clear());
    this.guard('gospodarstwo', () => this.farm.clear());
    this.guard('gałęzie', () => this.branches.clear());
    this.guard('pojazdy', () => this.traffic.clear());
    this.syncAll(state);
  }

  /** Pełna synchronizacja z symulacją; każda część osobno – jedna zepsuta nie blokuje pozostałych. */
  syncAll(state, popIds) {
    this.guard('kurniki (sync)', () => this.coops.sync(state, this.playerFarmId));
    this.guard('kury (sync)', () => this.hens.sync(state, { daytime: isDaytimeForHens(state.time.minute, this.data) }, { popIds }));
    this.guard('działki (sync)', () => this.plots.sync(state));
    this.guard('gospodarstwo (sync)', () => this.farm.sync(state));
    this.guard('gałęzie (sync)', () => this.branches.sync(state));
    this.guard('pojazdy (sync)', () => this.traffic.sync(state));
    this.guard('ogródek (ozdoby)', () => this.syncGardenDecor(state));
    this.lastState = state;
  }

  /** Ozdobny warzywnik przy domu znika, gdy gospodarstwo ma własne grządki albo zagonek (etap 5) – nie nakładają się. */
  syncGardenDecor(state) {
    for (const farm of state.farms) {
      const deco = this.world.gardens?.[farm.id];
      if (deco) deco.visible = !(farm.beds ?? []).some((b) => b.garden && !b.cover && b.plotId === farm.plotId);
    }
  }

  /** Czy gracz używa teraz dotyku (tablet) – ostatni dotyk ekranu był palcem. */
  get isTouch() {
    return this.cameraCtl.lastPointerType === 'touch';
  }

  /** Punkt na ziemi na środku ekranu (podgląd budowy na tablecie). */
  groundAtCenter() {
    return this.cameraCtl.target.clone().setY(0);
  }

  /** Punkt na ziemi pod kursorem (do stawiania budynków). */
  groundUnderPointer() {
    this.raycaster.setFromCamera(this.pointer, this.camera);
    const p = new THREE.Vector3();
    return this.raycaster.ray.intersectPlane(new THREE.Plane(new THREE.Vector3(0, 1, 0), 0), p) ? p : null;
  }

  handleEvent(e, state) {
    switch (e.type) {
      case 'henAte':
        this.hens.onHenAte(e.henId);
        break;
      case 'henBought':
        this.syncAll(state, new Set([e.henId]));
        break;
      case 'plotBought':
      case 'auctionWon':
      case 'auctionAnnounced':
      case 'auctionFailed':
      case 'collectorBought':
      case 'collectorSold':
      case 'orderDone':
      case 'animalMoved':
      case 'coopUpgraded':
      case 'coopBuilt':
      case 'upgradeBought':
      case 'chickGrown':
      case 'broodHatched':
      case 'incubatorHatched':
      case 'animalSold':
      case 'buildingBuilt':
      case 'buildingUpgraded':
      case 'livestockBought':
      case 'livestockSold':
      case 'livestockMoved':
      case 'calfGrown':
      case 'pigletsWeaned':
      case 'bedBuilt':
      case 'bedRemoved':
      case 'calfBorn':
      case 'pigletsBorn':
      case 'machineBought':
      case 'fieldLaidOut':
      case 'meadowSet':
        this.syncAll(state);
        break;
      case 'fieldWorkDone': {
        this.farm.sync(state);
        const p = e.bedId ? this.farm.worldPos(e.bedId) : null;
        if (p && e.farmId === this.playerFarmId && (e.action === 'harvest' || e.action === 'sow')) this.effects.burst(p, e.action === 'harvest' ? PALETTE.straw : PALETTE.soilLight, 14);
        break;
      }
      case 'weatherDamage':
      case 'cropLost':
        this.farm.sync(state);
        break;
      case 'eggLaid': {
        const ref = this.coops.get(e.coopId);
        if (ref && ref.isPlayer) this.effects.sparkle(ref.nest.getWorldPosition(new THREE.Vector3()).add(new THREE.Vector3(0, 0.4, 0)), 8, 0xfff2c0);
        break;
      }
      case 'rareHatched': {
        const ref = this.coops.get(e.coopId);
        const pos = ref ? ref.rampBottom.clone() : this.cameraCtl.target.clone();
        const legendary = e.rarity === 'legendary';
        this.effects.rareFlash(pos, legendary ? 0xffd86a : 0xbfe0ff);
        if (ref?.isPlayer && (legendary || e.rarity === 'rare')) this.villagers.gatherAt(pos, legendary ? 90 : 40);
        this.syncAll(state);
        break;
      }
      case 'coopCleaned': {
        const ref = this.coops.get(e.coopId);
        if (ref) this.effects.burst(ref.object.position.clone().setY(ref.object.position.y + 1), PALETTE.straw, 18);
        break;
      }
      case 'waterRefilled': {
        const ref = this.coops.get(e.coopId);
        if (ref) this.effects.burst(ref.waterPos.clone().setY(ref.waterPos.y + 0.4), 0x8fc9f5, 10);
        break;
      }
      case 'eventHappened':
        if (e.defId === 'fox') {
          const ref = this.coops.get(e.coopId);
          if (ref) {
            const plot = PLOTS[state.farms.find((f) => f.id === e.farmId).plotId];
            const from = new THREE.Vector3(plot.rect[0] - 3, 0, plot.rect[3] + 2);
            from.y = heightAt(from.x, from.z);
            this.effects.foxRun(from, ref.rampBottom.clone(), createModel);
          }
          this.syncAll(state);
        }
        break;
      default:
    }
  }

  /**
   * Pomocnicy gracza (etap 5.1): chodzą po swoim rewirze; gdy właśnie coś zrobili (h.doing), idą tam,
   * a nad głową mają ikonkę zadania (🥚 jajka, 💧 woda, 🧹 sprzątanie…). Tylko czyta stan symulacji.
   */
  helperDuties(state, data, farm) {
    const spotOf = (placeId) => {
      if (placeId === 'garden' || placeId === 'field') {
        return (farm.beds ?? []).filter((b) => !!b.garden === (placeId === 'garden')).slice(0, 8)
          .map((b) => this.farm.worldPos(b.id)).filter(Boolean).map((p) => p.setY(p.y - 1));
      }
      if (placeId === 'apiary') {
        return (farm.buildings ?? []).filter((b) => b.type === 'hive' || b.type === 'beePavilion')
          .map((b) => this.farm.buildings.get(b.id)?.door).filter(Boolean);
      }
      const ramp = this.coops.get(placeId)?.rampBottom;
      if (ramp) return [ramp];
      const door = this.farm.buildings.get(placeId)?.door;
      return door ? [door] : [];
    };
    const taskDefs = data.balance.helper.taskDefs;
    return (farm.helpers ?? []).map((h) => {
      const now = helperNow(state, data, farm, h);
      const last = now.list.at(-1);
      const focus = last ? spotOf(last.placeId) : [];
      const spots = focus.length ? focus : now.rewir.flatMap(spotOf);
      return {
        name: h.name,
        absentToday: h.absentToday,
        working: now.working && now.tasks.length > 0 && now.rewir.length > 0,
        icon: last ? taskDefs[last.task]?.icon ?? null : null,
        spots,
      };
    });
  }

  /**
   * Jedna część widoku w osłonie: wyjątek w niej (np. w kurach albo w ulach) nie może zatrzymać reszty świata
   * ani rysowania. BŁĄD Z TABLETU (po etapie 5): wyjątek w aktualizacji co klatkę → obraz w ogóle się nie rysował
   * (samo niebo), także po odświeżeniu, bo zapis gry zawierał stan, na którym widok się wywracał.
   * Pierwszy błąd każdej części idzie do onPartError (main.js → dziennik w menu i komunikat).
   */
  guard(part, fn) {
    try {
      fn();
    } catch (err) {
      this.partErrors ??= new Map();
      const n = (this.partErrors.get(part) ?? 0) + 1;
      this.partErrors.set(part, n);
      if (n === 1 || n % 600 === 0) this.onPartError?.(part, err, n);
    }
  }

  /**
   * Jedna klatka.
   * @param frame { state, data, minute (z ułamkiem), speed }
   */
  update(dt, { state, data, minute, speed }) {
    try {
      this.updateParts(dt, { state, data, minute, speed });
    } finally {
      // rysujemy ZAWSZE – nawet gdy któraś część się wywróciła; tylko bez grafiki (utracony kontekst) nie ma czym
      if (!this.contextLost && !this.renderer.getContext().isContextLost()) this.renderer.render(this.scene, this.camera);
    }
  }

  updateParts(dt, { state, data, minute, speed }) {
    this.time += dt;
    this.speed = speed;
    this.lastState = state;
    windUniforms.uTime.value = this.time;
    const hour = hourOf(minute, data);
    const cal = calendarOf(minute, data);
    const daytime = isDaytimeForHens(minute, data);

    this.guard('kamera', () => this.cameraCtl.update(dt));
    this.guard('niebo i pory roku', () => {
      const viewSize = this.cameraCtl.distance * 0.75;
      this.dayNight.update(hour, this.cameraCtl.target, viewSize, cal.season);
      this.seasons.update(dt, cal, hour, this.camera, this.cameraCtl.target, speed);
      const L = this.seasons.look;
      this.world.terrain.update(dt, L.ice);
      this.effects.winter = L.snow;
      this.effects.autumn = L.leaves;
      this.effects.update(dt, this.dayNight.nightFactor, speed);
      for (const c of this.world.cloths) c.rotation.x = Math.sin(this.time * 2 + c.position.x) * 0.15;
    });

    const roofPos = this.world.churchRoof;
    const lateNight = hour > cal.season.henSleep + 0.6 || hour < cal.season.henWake - 0.2;
    this.guard('kury', () => this.hens.update(dt, state, data, { daytime, hour, speed, roofPos, lateNight }, (h) => isHenSad(h, data)));
    const marketOpen = isMarketOpen(state);
    const pf = state.farms.find((f) => f.id === this.playerFarmId);
    // pomocnicy: miejsca i ikonki liczone co ~0,5 s (nie co klatkę)
    this.helperT = (this.helperT ?? 0) - dt;
    if (this.helperT <= 0 || !this.helperList) {
      this.helperT = 0.5;
      this.guard('pomocnicy', () => { this.helperList = pf ? this.helperDuties(state, data, pf) : []; });
    }
    this.guard('ludzie', () => this.villagers.update(dt, {
      hour, speed, marketOpen,
      stallHasEggs: (fid) => stallTotal(state.farms.find((f) => f.id === fid) ?? {}) > 0,
      helpers: this.helperList ?? [],
      helperDoor: this.world.farmDoors[this.playerFarmId],
    }));
    // pole, obora, chlewik, ciągnik, pogoda (stan sprawdzany co ~0,25 s – przebudowa tylko po zmianie)
    this.farmSyncT = (this.farmSyncT ?? 0) - dt;
    if (this.farmSyncT <= 0) {
      this.farmSyncT = 0.25;
      this.guard('gospodarstwo (sync)', () => this.farm.sync(state));
      this.guard('gałęzie (sync)', () => this.branches.sync(state));
      this.guard('pojazdy (sync)', () => this.traffic.sync(state));
      this.guard('ogródek (ozdoby)', () => this.syncGardenDecor(state));
    }
    this.guard('gospodarstwo', () => this.farm.update(dt, state, data, { hour, speed, cameraDistance: this.cameraCtl.distance, focus: this.cameraCtl.target, season: cal.season, minute }));
    this.guard('gałęzie', () => this.branches.update(dt, state, { hour, speed, cameraDistance: this.cameraCtl.distance, focus: this.cameraCtl.target }));
    // pojazdy na drogach: ciągniki, wóz ze zlewni, busiki kolekcjonera i hurtownika
    this.guard('pojazdy', () => this.traffic.update(dt, state, data, { minute, speed, focus: this.cameraCtl.target, cameraDistance: this.cameraCtl.distance, hour }));
    // budowa: myszą podgląd idzie za kursorem; na tablecie stoi na środku ekranu (przesuwasz mapę palcem)
    if (this.coops.ghost) this.guard('podgląd budowy', () => this.coops.updateGhost(this.isTouch ? (this.touchGhost ?? this.groundAtCenter()) : this.groundUnderPointer(), state, pf));
    this.guard('kurniki', () => this.coops.update(dt, state, data, { daytime, cameraDistance: this.cameraCtl.distance }));
    this.guard('drobiazgi (stragany, festyn, cienie)', () => {
      // jajka na straganach i festyn
      for (const farm of state.farms) {
        const eggs = this.stallEggs[farm.id];
        if (!eggs) continue;
        const onStall = stallTotal(farm);
        const n = Math.min(eggs.length, onStall > 0 ? Math.ceil(onStall / 2) : 0);
        eggs.forEach((e, i) => (e.visible = i < n));
      }
      const festival = state.market.session.festival && marketOpen;
      this.world.festival.visible = festival || (state.events.festivalDay === cal.day && hour < 19);
      if (this.world.festival.visible) this.world.festival.children.forEach((c) => c.userData.balloon !== undefined && (c.position.y = 4.6 + Math.sin(this.time * 1.5 + c.userData.balloon) * 0.25));
      // chore kurniki „bąbelkują”
      this.bubbleTimer = (this.bubbleTimer ?? 0) - dt;
      if (this.bubbleTimer <= 0) {
        this.bubbleTimer = 0.4;
        for (const farm of state.farms) for (const c of farm.coops) if (c.sickUntil > state.time.minute) {
          const ref = this.coops.get(c.id);
          if (ref) this.effects.bubbles(ref.object.position.clone().setY(ref.object.position.y + 2));
        }
      }
      // z daleka cienie kur i ludzików są niewidoczne – oszczędzamy kartę graficzną
      const smallShadows = this.cameraCtl.distance < 70;
      if (smallShadows !== this.smallShadows || this.shadowSyncTimer-- <= 0) {
        this.smallShadows = smallShadows;
        this.shadowSyncTimer = 60;
        const set = (m) => m.traverse((o) => o.isMesh && (o.castShadow = smallShadows));
        for (const a of this.hens.actors.values()) set(a.model);
        for (const v of [...this.villagers.villagers, ...this.villagers.farmers]) set(v.model);
        for (const b of this.farm.beasts.values()) set(b.model);
        for (const r of this.branches.rabbits.values()) set(r.model);
      }
      this.shopMarker.position.y = 9.3 + Math.sin(this.time * 2) * 0.25;
      this.shopMarker.visible = this.cameraCtl.distance > 12;

      // podpowiedź: co jakiś czas sprawdzamy, co jest pod kursorem (kamera i kury się ruszają)
      this.hoverTimer = (this.hoverTimer ?? 0) - dt;
      if ((this.hoverDirty || this.hoverTimer <= 0) && this.pointerInside && !this.cameraCtl.drag?.moved) {
        this.hoverDirty = false;
        this.hoverTimer = 0.12;
        this.setHover(this.pick()?.pick ?? null);
      }
    });
  }
}
