// Tworzenie stanu gry. Stan to zwykły obiekt JSON (bez klas i funkcji).
//
// state = {
//   version, seed, rng, time: { minute }, nextId,
//   settings: { difficulty: { level, rank, params } },
//   farms: [ farm ],           // gracz + gospodarstwa komputerowe – identyczna struktura
//   market: { ... },           // sklep i targ (src/sim/market.js)
//   events: { ... },           // zdarzenia losowe (src/sim/events/)
//   gossip: { day, lines },    // plotki Krysi
// }
import { random, pick, seedToUint32, randomInt } from './rng.js';
import { resolveDifficulty } from './params.js';
import { createMarketState } from './market.js';

export const SAVE_VERSION = 2;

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

/** Szuka kurnika we wszystkich gospodarstwach. Zwraca { farm, coop }. */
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

/** Ile miejsc zajmują zwierzęta (pisklęta się nie liczą). */
export function coopOccupancy(farm, coopId) {
  return farm.animals.filter((a) => a.coopId === coopId && a.stage === 'adult').length;
}

export function coopHasRoom(farm, coop, data) {
  return coopOccupancy(farm, coop.id) < coopLevelDef(data, coop).capacity;
}

export function totalCapacity(farm, data) {
  return farm.coops.reduce((s, c) => s + coopLevelDef(data, c).capacity, 0);
}

// ---------- tworzenie ----------
/** Kura, kogut albo pisklę. Imię i umaszczenie losowane z ziarnem. */
export function createAnimal(state, data, farm, coopId, { sex = 'hen', stage = 'adult', ageDays = data.balance.hens.boughtAgeDays, motherId = null } = {}) {
  const kind = sex === 'rooster' ? data.animals.rooster : data.animals.hen;
  const used = new Set(farm.animals.map((h) => h.name));
  const free = kind.names.filter((n) => !used.has(n));
  const name = stage === 'chick' ? 'Pisklę' : free.length > 0 ? pick(state, free) : `${pick(state, kind.names)} ${state.nextId}`;
  const animal = {
    id: nextId(state, stage === 'chick' ? 'chick' : sex === 'rooster' ? 'rooster' : 'hen'),
    name,
    coopId,
    sex,
    stage,
    ageDays,
    variant: pick(state, kind.variants),
    motherId,
    fedToday: false,
    hungryDays: 0,
    layAt: null, // minuta doby, o której kura zniesie dziś jajko (null = dziś nie)
    activity: 'out', // out | toNest | nesting | sleeping | brooding | roof
    brood: null, // { eggs: [bool zapłodnione], since, hatchAt } – kwoka
  };
  farm.animals.push(animal);
  return animal;
}

/** Dorosłe pisklę: nadaje płeć i imię. */
export function growUpChick(state, data, farm, chick) {
  const rooster = random(state) < data.balance.hens.roosterShare;
  chick.sex = rooster ? 'rooster' : 'hen';
  chick.stage = 'adult';
  const kind = rooster ? data.animals.rooster : data.animals.hen;
  chick.variant = pick(state, kind.variants);
  const used = new Set(farm.animals.map((h) => h.name));
  const free = kind.names.filter((n) => !used.has(n));
  chick.name = free.length > 0 ? pick(state, free) : `${pick(state, kind.names)} ${state.nextId++}`;
  return chick;
}

export function createCoop(state, slotId, level = 1) {
  return {
    id: nextId(state, 'coop'),
    slotId,
    level,
    nest: [], // jajka w gnieździe: { laidAt, fertile, candled }
    feeder: 0, // porcje paszy w karmniku
    insulated: false,
    sickUntil: 0, // minuta gry, do której kury chorują
    frostUntil: 0,
  };
}

function emptyStats() {
  return {
    eggsLaid: 0, eggsCollected: 0, eggsSpoiled: 0, eggsSoldShop: 0, eggsSoldMarket: 0, eggsSoldWholesale: 0,
    feedBought: 0, feedUsedPortions: 0, hensBought: 0, hensLost: 0, chicksHatched: 0, animalsSold: 0,
    moneyEarned: 0, moneySpent: 0, weekMarketSold: 0,
  };
}

export function createFarm(state, data, { id, name, owner, ownerShort, ownerType, profile = null, color, plotId, cash, feed = 3 }) {
  const farm = {
    id,
    name,
    owner,
    ownerShort: ownerShort ?? owner,
    ownerType, // 'player' | 'ai' (w etapie 6: 'remote')
    profile, // strategia bota (ai.json → profiles)
    color,
    plotId,
    cash,
    inventory: { egg: 0, feed },
    coops: [],
    animals: [],
    upgrades: { candler: false, fenceUpgrade: false, incubator: false },
    vaccinatedUntil: 0,
    incubator: { eggs: [], hatchAt: 0 },
    stall: { egg: 0, price: null }, // stragan na targu: wystawione jajka i cena (null = rynkowa)
    reputation: data.balance.reputation.start,
    xp: 0,
    level: 1,
    skillPoints: 0,
    skills: [],
    firsts: [],
    goals: { completed: [] },
    negativeDays: 0,
    bankrupt: false,
    stats: emptyStats(),
  };
  state.farms.push(farm);
  return farm;
}

/** Ustawia losowe jajko dla kury na dzisiaj (woła to rules.js o północy). */
export function scheduleLayTime(state, data, hen, season) {
  const b = data.balance.hens;
  // kura musi zdążyć wstać i dojść do gniazda
  const start = Math.max(b.layWindowStartHour * 60, Math.round(season.henWake * 60) + b.nestWalkMinutes + 10);
  const end = Math.max(start + 60, b.layWindowEndHour * 60);
  hen.layAt = start + Math.floor(random(state) * (end - start));
}

export function createNewGame(data, { seed, difficulty = data.difficulty.default, customDifficulty = null } = {}) {
  const b = data.balance;
  const realSeed = seedToUint32(seed ?? b.start.seed);
  const diff = resolveDifficulty(data, difficulty, customDifficulty);
  const state = {
    version: SAVE_VERSION,
    seed: realSeed,
    rng: realSeed,
    time: { minute: b.time.startHour * 60 },
    nextId: 1,
    villageId: 'kokoszkowo',
    settings: { difficulty: diff },
    farms: [],
    market: createMarketState(data),
    events: { scheduled: [], active: [], log: [], nextEventId: 1 },
    gossip: { day: 0, lines: [] },
  };

  // Gospodarstwo gracza
  const player = createFarm(state, data, {
    id: 'farm1', name: b.start.playerName, owner: 'Ty', ownerShort: 'Ty', ownerType: 'player',
    color: b.start.playerColor, plotId: b.start.playerPlotId, cash: diff.params.startCash, feed: b.start.inventory.feed,
  });
  setupStartingCoop(state, data, player, b.start.hens, b.start.eggsInNest);

  // Gospodarstwa komputerowe – te same zasady, ten sam kod
  for (const f of data.ai.farms) {
    const farm = createFarm(state, data, { ...f, ownerType: 'ai', cash: f.startCash, feed: f.startFeed });
    setupStartingCoop(state, data, farm, f.startHens, randomInt(state, 0, 2));
    farm.coops[0].feeder = 10;
  }
  return state;
}

function setupStartingCoop(state, data, farm, hens, eggsInNest) {
  const plot = data.map.plots[farm.plotId];
  const coop = createCoop(state, plot.slots[0].id);
  coop.feeder = data.balance.start.feederPortions;
  for (let i = 0; i < eggsInNest; i++) coop.nest.push({ laidAt: state.time.minute - 60, fertile: false, candled: false });
  farm.coops.push(coop);
  for (let i = 0; i < hens; i++) {
    const hen = createAnimal(state, data, farm, coop.id, { ageDays: data.balance.hens.boughtAgeDays + randomInt(state, 0, 10) });
    hen.fedToday = data.balance.start.hensAlreadyFed;
    // pierwszego dnia kura też może znieść jajko (jeśli zdąży dojść do gniazda)
    if (random(state) < data.balance.hens.eggChancePerDay) {
      scheduleLayTime(state, data, hen, data.balance.time.seasons[0]);
      if (hen.layAt - data.balance.hens.nestWalkMinutes <= state.time.minute % data.balance.time.minutesPerDay) hen.layAt = null;
    }
  }
}
