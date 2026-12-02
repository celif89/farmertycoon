// Tworzenie stanu nowej gry. Stan to zwykły obiekt JSON (bez klas i funkcji),
// dzięki czemu zapis gry to po prostu JSON.stringify(state).
import { random, pick, seedToUint32 } from './rng.js';

export const SAVE_VERSION = 1;

/** Nowe, unikalne id (np. 'hen7'). */
export function nextId(state, prefix) {
  const id = `${prefix}${state.nextId}`;
  state.nextId += 1;
  return id;
}

/** Tworzy kurę z losowym (ale powtarzalnym dzięki ziarnu) imieniem i umaszczeniem. */
export function createHen(state, data, coopId) {
  const henData = data.animals.hen;
  const used = new Set(state.hens.map((h) => h.name));
  const free = henData.names.filter((n) => !used.has(n));
  const name = free.length > 0 ? pick(state, free) : `${pick(state, henData.names)} ${state.nextId}`;
  const hen = {
    id: nextId(state, 'hen'),
    name,
    coopId,
    variant: pick(state, henData.variants),
    fedToday: false,
    hungryDays: 0,
    layAt: null, // minuta doby, o której kura dziś zniesie jajko (null = dziś nie)
  };
  state.hens.push(hen);
  return hen;
}

/** Losuje, czy i kiedy kura zniesie dziś jajko. Wołane o północy. */
export function rollDailyEgg(state, data, hen) {
  const { layWindowStartHour, layWindowEndHour } = data.balance.hens;
  if (random(state) < data.animals.hen.eggChancePerDay) {
    const start = layWindowStartHour * 60;
    const end = layWindowEndHour * 60;
    hen.layAt = start + Math.floor(random(state) * (end - start));
  } else {
    hen.layAt = null;
  }
}

export function createNewGame(data, { seed } = {}) {
  const b = data.balance;
  const realSeed = seedToUint32(seed ?? b.start.seed);
  const state = {
    version: SAVE_VERSION,
    seed: realSeed,
    rng: realSeed,
    time: { minute: b.time.startHour * 60 },
    nextId: 1,
    villageId: b.start.villageId,
    player: {
      cash: b.start.cash,
      inventory: { ...b.start.inventory },
    },
    coops: [],
    hens: [],
    goals: { completed: [] },
    stats: {
      eggsLaid: 0,
      eggsCollected: 0,
      eggsSpoiled: 0,
      eggsSold: 0,
      feedBought: 0,
      feedUsedPortions: 0,
      hensBought: 0,
      moneyEarned: 0,
      moneySpent: 0,
    },
  };

  const coop = {
    id: nextId(state, 'coop'),
    type: b.start.coopType,
    nest: [], // lista jajek; każde jajko to minuta zniesienia
    feeder: b.start.feederPortions, // porcje paszy w karmniku
  };
  for (let i = 0; i < b.start.eggsInNest; i++) coop.nest.push(state.time.minute - 60);
  state.coops.push(coop);

  for (let i = 0; i < b.start.hens; i++) {
    const hen = createHen(state, data, coop.id);
    hen.fedToday = b.start.hensAlreadyFed;
    rollDailyEgg(state, data, hen);
    // jeśli wylosowana godzina już minęła – dziś bez jajka (startowe jajka leżą w gnieździe)
    if (hen.layAt !== null && hen.layAt <= state.time.minute) hen.layAt = null;
  }
  return state;
}

export function findCoop(state, coopId) {
  return state.coops.find((c) => c.id === coopId) ?? null;
}

export function coopHens(state, coopId) {
  return state.hens.filter((h) => h.coopId === coopId);
}

export function totalCapacity(state, data) {
  return state.coops.reduce((sum, c) => sum + data.buildings[c.type].capacity, 0);
}
