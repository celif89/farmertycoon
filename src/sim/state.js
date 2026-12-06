// Tworzenie stanu gry. Stan to zwykły obiekt JSON (bez klas i funkcji).
//
// state = {
//   version, seed, rng, time: { minute }, nextId,
//   settings: { difficulty },
//   farms: [ farm ],      // gracz + boty – identyczna struktura
//   market, events, gossip,
//   land: { owners, auction },   // działki (src/sim/land.js)
//   orders: { active, nextId },  // zamówienia mieszkańców (src/sim/orders.js)
//   playerStats: { ... },        // statystyki gracza (src/sim/stats.js)
//   weather: { today, ahead, ... }, // pogoda i prognoza (src/sim/farming/weather.js)
//   town: { grain, pigPrice, ... }, // miasteczko: skup zboża i żywca (src/sim/farming/town.js)
// }
import { emptyStall } from './goods.js';
import { random, pick, seedToUint32, randomInt } from './rng.js';
import { resolveDifficulty } from './params.js';
import { createMarketState } from './market.js';
import { breedDef, recordInBook } from './breeds.js';
import { createLandState } from './land.js';
import { createStatsState, registerAnimal, animalGone } from './stats.js';
import { createWeatherState, ensureWeather } from './farming/weather.js';
import { createTownState } from './farming/town.js';
import { createMachinesState } from './farming/machines.js';
import { createWorkState } from './farming/work.js';
import { applyStart, applyWorldToFarm } from './starts.js';
import { generateWorld, codeToSeed } from './worldgen.js';
import { applyScenarioWorld, createScenarioState } from './scenarios.js';
import { applyScenarioSetup } from './starts.js';

export const SAVE_VERSION = 8;

export function nextId(state, prefix) {
  const id = `${prefix}${state.nextId}`;
  state.nextId += 1;
  return id;
}

// ---------- wyszukiwanie ----------
export function findFarm(state, farmId) {
  return state.farms.find((f) => f.id === farmId) ?? null;
}

export function playerFarm(state) {
  return state.farms.find((f) => f.ownerType === 'player') ?? state.farms[0];
}

export function findCoop(farm, coopId) {
  return farm?.coops.find((c) => c.id === coopId) ?? null;
}

export function locateCoop(state, coopId) {
  for (const farm of state.farms) {
    const coop = findCoop(farm, coopId);
    if (coop) return { farm, coop };
  }
  return { farm: null, coop: null };
}

export function findAnimal(farm, animalId) {
  return farm?.animals.find((a) => a.id === animalId) ?? null;
}

export function coopAnimals(farm, coopId) {
  return farm.animals.filter((a) => a.coopId === coopId);
}

/** Dorosłe kury (bez kogutów i piskląt). */
export function adultHens(farm, coopId) {
  return farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen' && (!coopId || a.coopId === coopId));
}

export function coopLevelDef(data, coop) {
  return data.buildings.coop.levels[coop.level - 1];
}

/**
 * Miejsca w kurniku: dorosłe kury i pisklęta (etap 5.1 – pisklę kiedyś dorośnie, więc jego miejsce jest zajęte;
 * dawniej sklep sprzedawał kury „na miejsca piskląt” i kurnik się przepełniał). Kogut ma własną grzędę.
 */
export function coopOccupancy(farm, coopId) {
  return farm.animals.filter((a) => a.coopId === coopId && (a.stage === 'chick' || (a.stage === 'adult' && a.sex === 'hen'))).length;
}

export function coopHasRoom(farm, coop, data) {
  return coopOccupancy(farm, coop.id) < coopLevelDef(data, coop).capacity;
}

export function totalCapacity(farm, data) {
  return farm.coops.reduce((s, c) => s + coopLevelDef(data, c).capacity, 0);
}

export function roostersIn(farm, coopId) {
  return farm.animals.filter((a) => a.coopId === coopId && a.sex === 'rooster' && a.stage === 'adult');
}

// ---------- tworzenie ----------
function randomName(state, data, farm, sex) {
  const kind = sex === 'rooster' ? data.animals.rooster : data.animals.hen;
  const used = new Set(farm.animals.map((h) => h.name));
  const free = kind.names.filter((n) => !used.has(n));
  return free.length > 0 ? pick(state, free) : `${pick(state, kind.names)} ${state.nextId}`;
}

/**
 * Kura, kogut albo pisklę.
 * @param origin skąd: 'start' | 'shop' | 'hatch' | 'collector' | 'order'
 */
export function createAnimal(state, data, farm, coopId, { sex = 'hen', stage = 'adult', ageDays = data.balance.hens.boughtAgeDays, motherId = null, fatherId = null, breed = null, origin = 'shop' } = {}) {
  const pool = sex === 'rooster' ? data.animals.rooster.variants : data.animals.hen.variants;
  const animal = {
    id: nextId(state, stage === 'chick' ? 'chick' : sex === 'rooster' ? 'rooster' : 'hen'),
    name: stage === 'chick' ? 'Pisklę' : randomName(state, data, farm, sex),
    coopId,
    sex,
    stage,
    ageDays,
    breed: breed ?? pick(state, pool),
    homegrown: origin === 'hatch',
    origin,
    motherId,
    fatherId,
    fedToday: false,
    hungryDays: 0,
    layAt: null, // minuta doby, o której kura zniesie dziś jajko (null = dziś nie)
    activity: 'out', // out | toNest | nesting | sleeping | brooding | roof
    brood: null, // { eggs: [{ fertile, breed, sire }], since, hatchAt } – kwoka
  };
  farm.animals.push(animal);
  if (stage !== 'chick') recordInBook(state, data, farm, animal.breed);
  registerAnimal(state, data, farm, animal);
  return animal;
}

/** Usuwa zwierzę ze stada (sprzedaż, lis, zamówienie...) i porządkuje odwołania. */
const LOSS_REASONS = ['fox', 'marten', 'disease', 'hunger', 'age', 'escaped', 'died', 'cold', 'old', 'sick', 'winter', 'weak'];

/** Licznik strat zwierząt (scenariusz „Zima stulecia”, statystyki): sprzedaż się nie liczy. */
export function countLoss(farm, reason) {
  if (LOSS_REASONS.includes(reason)) farm.stats.animalsLost = (farm.stats.animalsLost ?? 0) + 1;
}

export function removeAnimal(state, data, farm, animal, reason, price = 0) {
  countLoss(farm, reason);
  farm.animals = farm.animals.filter((x) => x !== animal);
  for (const x of farm.animals) if (x.motherId === animal.id) x.motherId = null;
  animalGone(state, data, farm, animal, reason, price);
}

/** Dorosłe pisklę: płeć i imię (rasa jest od wyklucia). */
export function growUpChick(state, data, farm, chick) {
  const rooster = random(state) < data.balance.hens.roosterShare;
  chick.sex = rooster ? 'rooster' : 'hen';
  chick.stage = 'adult';
  chick.name = randomName(state, data, farm, chick.sex);
  const isNew = recordInBook(state, data, farm, chick.breed);
  return { chick, isNew };
}

/** Kurnik stoi na działce w punkcie (x, z) z obrotem rot (0..3 × 90°). */
export function createCoop(state, plotId, x, z, rot = 0, level = 1) {
  return {
    id: nextId(state, 'coop'),
    plotId,
    x,
    z,
    rot,
    level,
    nest: [], // jajka w gnieździe: { laidAt, fertile, candled, breed, sire }
    feeder: 0, // porcje paszy
    water: 1, // poidło 0..1
    dirt: 0, // brud 0..1
    insulated: false,
    sickUntil: 0,
    frostUntil: 0,
  };
}

/** Magazyn gospodarstwa: jajka, pasza i (od etapu 4) płody, mleko, nawozy, paliwo. */
export function emptyInventory() {
  return {
    egg: 0, eggPremium: 0, eggGolden: 0, feed: 0,
    wheat: 0, barley: 0, potato: 0, cabbage: 0, pumpkin: 0, silage: 0, hay: 0, straw: 0,
    milk: 0, manure: 0, fertilizer: 0, fuel: 0,
  };
}

/** Pola etapu 4 (pole, obora, maszyny, pomocnicy) – też dla migracji starych zapisów. */
export function farmingFields() {
  return {
    helpers: [], // pomocnicy ze wsi (src/sim/helpers.js)
    beds: [], // zagony (src/sim/farming/fields.js)
    meadows: [], // łąki: { plotId, grass, cuts, year }
    buildings: [], // obory, chlewiki, stodoły, spichlerze, piwniczki
    livestock: [], // krowy, byki, cielęta, świnie (src/sim/farming/livestock.js)
    machines: createMachinesState(),
    work: createWorkState(), // kolejka prac polowych
    milk: [], // partie mleka { l, q, at }
    pumpkins: [], // wagi dyń w magazynie
    spoilAcc: {},
    dairyReserve: 0,
    insurance: null,
    grazeShare: 0,
    fliesUntil: 0,
  };
}

/** Pola gospodarstwa z etapu 5 (ogródek, króliki, pasieka, sad) – też dla migracji starych zapisów. */
export function stage5FarmFields() {
  return {
    trees: [], // sad (src/sim/branches/orchard.js)
    hives: [], // rodziny pszczele (src/sim/branches/apiary.js)
    features: [], // cechy działki ze świata: staw, stary sad, skraj lasu, kwietna łąka, ruina stodoły
    honeyTypes: {}, // zebrane rodzaje miodu → słoiki (Księga miodów)
    pollination: 0,
    swarm: null,
    scraps: null, // resztki od sąsiadów (start Świnka)
    stand: null, // stoisko przy drodze { items, earned }
    slugGuardUntil: 0,
  };
}

/**
 * Pola gospodarstwa z etapu 5.1 (zapis v7–v8). Nowe pola etapu 5.1 dopisuj TU – migracje v6→v7 i v7→v8 (save.js)
 * i nowa gra biorą je stąd (istniejące pola zapisu mają pierwszeństwo).
 */
export function stage51FarmFields() {
  return {
    holding: [], // tymczasowy kojec (src/sim/capacity.js, holding.js) – zwierzęta, które nie zmieściły się w budynkach
    autoSell: {}, // automatyczna sprzedaż nadwyżek (trade.js): { towar: { keep, to: 'skup' | 'market' } }
    auto: {}, // sprzęt automatyzujący ogródka / pola / pasieki (automation.js): { garden: { dripLine: true } }; kurniki i budynki mają własne .auto
    actions: null, // pomiar rutyny (automation.js → countAction)
  };
}

/** Pola całej gry z etapu 5.1 (zapis v7) – jak wyżej. */
export function stage51StateFields() {
  return {};
}

/** Pola całej gry z etapu 5 (świat z ziarna, tryb, scenariusz). */
export function stage5StateFields() {
  return {
    scenario: null, // scenariusz (src/sim/scenarios.js) albo null
    world: null, // świat z kodu wsi (src/sim/worldgen.js); null = klasyczne Kokoszkowo (stare zapisy, testy)
    mode: { type: 'free', scenario: null }, // free | scenario | sandbox
  };
}

function emptyStats() {
  return {
    eggsLaid: 0, eggsCollected: 0, eggsSpoiled: 0, eggsSoldShop: 0, eggsSoldMarket: 0, eggsSoldWholesale: 0,
    feedBought: 0, feedUsedPortions: 0, hensBought: 0, hensLost: 0, chicksHatched: 0, animalsSold: 0,
    moneyEarned: 0, moneySpent: 0, weekMarketSold: 0, ordersDone: 0, ordersFailed: 0, rareHatched: 0, careTasks: 0,
  };
}

export function createFarm(state, data, { id, name, owner, ownerShort, ownerType, profile = null, color, plotId, cash, feed = 3 }) {
  const farm = {
    id, name, owner, ownerShort: ownerShort ?? owner,
    ownerType, // 'player' | 'ai' (w etapie 6: 'remote')
    profile, color, plotId, cash,
    inventory: { ...emptyInventory(), feed },
    coops: [],
    animals: [],
    upgrades: { candler: false, fenceUpgrade: false, incubator: false },
    vaccinatedUntil: 0,
    incubator: { eggs: [], hatchAt: 0 },
    stall: emptyStall(), // etap 5.1: { goods: { towar: ilość }, prices: { towar: cena|null }, animals: { towar: [id] } }
    book: {}, // Księga zwierząt: breedId → { firstDay, count } (kury, krowy, świnie)
    ...farmingFields(),
    ...stage5FarmFields(),
    ...stage51FarmFields(),
    reputation: data.balance.reputation.start,
    xp: 0, level: 1, skillPoints: 0, skills: [], firsts: [],
    // etap 5: drzewko rozwoju (src/data/development.json) – start, punkty rozwoju i kupione szczeble
    development: { start: 'kurnik', points: 0, owned: ['poultry1'] },
    mods: [], // modyfikatory parametrów ze startu, scenariusza i świata: { param, op, value }
    goals: { completed: [] },
    negativeDays: 0,
    bankrupt: false,
    stats: emptyStats(),
  };
  state.farms.push(farm);
  return farm;
}

/** Ustawia losowe jajko dla kury na dzisiaj (woła to animals.js o północy). */
export function scheduleLayTime(state, data, hen, season) {
  const b = data.balance.hens;
  const start = Math.max(b.layWindowStartHour * 60, Math.round(season.henWake * 60) + b.nestWalkMinutes + 10);
  const end = Math.max(start + 60, b.layWindowEndHour * 60);
  hen.layAt = start + Math.floor(random(state) * (end - start));
}

/**
 * Nowa gra. Opcje etapu 5: start (kurnik | ogrodek | swinka | pasieka), code – kod wsi (świat z generatora;
 * bez kodu klasyczne Kokoszkowo bez cech działki), rivals: 'legacy' (boty z kurnikiem – testy), 'classic'
 * (Heniek i Grażyna ze startem wg charakteru) albo 'random' (losowi sąsiedzi z puli starts.json → rivals.pool).
 */
export function createNewGame(data, options = {}) {
  const scen = options.scenario ? data.scenarios.scenarios[options.scenario] : null;
  const opts = scen ? { ...options, start: scen.start, code: scen.code, rivals: options.rivals ?? 'classic', mode: 'scenario' } : options;
  const { seed, difficulty = data.difficulty.default, customDifficulty = null, start = data.starts.default, code = null, rivals = 'legacy', mode = 'free', sandboxCash = null } = opts;
  const b = data.balance;
  const realSeed = code ? codeToSeed(data, code) : seedToUint32(seed ?? b.start.seed);
  const diff = resolveDifficulty(data, difficulty, customDifficulty);
  const state = {
    version: SAVE_VERSION,
    seed: realSeed,
    // playSeed: ta sama wieś (kod), ale inny przebieg losowości (np. kolejna próba scenariusza, symulacja)
    rng: code && opts.playSeed != null ? seedToUint32(`gra:${realSeed}:${opts.playSeed}`) : realSeed,
    time: { minute: b.time.startHour * 60 },
    nextId: 1,
    villageId: 'kokoszkowo',
    settings: { difficulty: diff },
    farms: [],
    market: createMarketState(data),
    events: { scheduled: [], active: [], log: [], nextEventId: 1 },
    gossip: { day: 0, lines: [] },
    land: createLandState(data),
    orders: { active: [], nextId: 1 },
    playerStats: createStatsState(),
    weather: createWeatherState(),
    town: createTownState(data),
    ...stage5StateFields(),
    ...stage51StateFields(),
  };
  state.mode = { type: mode, scenario: scen ? options.scenario : null };
  if (scen?.startDay) state.time.minute = (scen.startDay - 1) * b.time.minutesPerDay + b.time.startHour * 60;
  if (code) state.world = generateWorld(data, code, { start });
  if (scen && state.world) applyScenarioWorld(data, state.world, scen);
  const player = createFarm(state, data, {
    id: 'farm1', name: b.start.playerName, owner: 'Ty', ownerShort: 'Ty', ownerType: 'player',
    color: b.start.playerColor, plotId: b.start.playerPlotId, cash: diff.params.startCash, feed: b.start.inventory.feed,
  });
  state.land.owners[player.plotId] = player.id;
  if (start === 'kurnik' && !code) setupStartingCoop(state, data, player, b.start.hens, b.start.eggsInNest);
  else applyStart(state, data, player, start, { eggsInNest: b.start.eggsInNest });
  if (scen) applyScenarioSetup(state, data, player, scen);
  if (state.world) applyWorldToFarm(state, data, player, state.world);
  if (scen) state.scenario = createScenarioState(state, data, options.scenario, player);
  if (mode === 'sandbox') {
    player.unlockAll = true;
    player.development.owned = data.development.branches.flatMap((br) => br.rungs.map((r) => r.id));
    player.cash = sandboxCash ?? data.scenarios.sandbox.cash.default;
  }
  const pool = rivals === 'random' ? shuffledPool(state, data) : null;
  data.ai.farms.forEach((f, i) => {
    const who = pool ? { ...f, ...pool[i] } : f;
    const farm = createFarm(state, data, { ...who, ownerType: 'ai', cash: f.startCash, feed: f.startFeed });
    state.land.owners[farm.plotId] = farm.id;
    if (pool) farm.trait = pool[i].trait;
    const options = rivals === 'legacy' ? ['kurnik'] : pool ? data.starts.order : data.starts.rivals.classicStarts[f.id] ?? ['kurnik'];
    const rivalStart = options.length > 1 ? pick(state, options) : options[0];
    if (rivalStart === 'kurnik' && rivals === 'legacy') setupStartingCoop(state, data, farm, f.startHens, randomInt(state, 0, 2));
    else applyStart(state, data, farm, rivalStart, { hens: f.startHens, eggsInNest: randomInt(state, 0, 2) });
    if (farm.coops[0]) farm.coops[0].feeder = 10;
  });
  ensureWeather(state, data);
  return state;
}

/** Losowi sąsiedzi: dwie osoby z puli (imię, kolor, charakter = profil bota). */
function shuffledPool(state, data) {
  const list = [...data.starts.rivals.pool];
  const out = [];
  while (out.length < data.ai.farms.length && list.length) out.push(list.splice(Math.floor(random(state) * list.length), 1)[0]);
  return out;
}

function setupStartingCoop(state, data, farm, hens, eggsInNest) {
  const slot = data.map.plots[farm.plotId].slots[0];
  const coop = createCoop(state, farm.plotId, slot.x, slot.z, 0);
  coop.feeder = data.balance.start.feederPortions;
  farm.coops.push(coop);
  for (let i = 0; i < hens; i++) {
    const hen = createAnimal(state, data, farm, coop.id, { ageDays: data.balance.hens.boughtAgeDays + randomInt(state, 0, 10), origin: 'start' });
    hen.fedToday = data.balance.start.hensAlreadyFed;
    if (random(state) < data.balance.hens.eggChancePerDay) {
      scheduleLayTime(state, data, hen, data.balance.time.seasons[0]);
      if (hen.layAt - data.balance.hens.nestWalkMinutes <= state.time.minute % data.balance.time.minutesPerDay) hen.layAt = null;
    }
  }
  const mother = farm.animals.find((a) => a.coopId === coop.id);
  for (let i = 0; i < eggsInNest; i++) coop.nest.push({ laidAt: state.time.minute - 60, fertile: false, candled: false, breed: mother?.breed ?? 'white', sire: null });
}

export { breedDef };
