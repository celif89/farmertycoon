// Zapis i wczytanie gry (czysty JSON – o miejsce zapisu dba UI).
// Każda zmiana struktury stanu = nowa wersja + migracja poniżej.
import { SAVE_VERSION, createNewGame } from './state.js';
import { addXpRaw } from './progression.js';

export function serializeSave(state, extra = {}) {
  return JSON.stringify({ version: SAVE_VERSION, savedAt: new Date().toISOString(), state, ...extra });
}

/**
 * Odczytuje zapis (tekst albo obiekt) i migruje go do bieżącej wersji.
 * Rzuca Error z czytelnym komunikatem, gdy plik jest uszkodzony.
 */
export function deserializeSave(text, data) {
  let save;
  try {
    save = typeof text === 'string' ? JSON.parse(text) : text;
  } catch {
    throw new Error('Plik zapisu jest uszkodzony (to nie jest poprawny JSON).');
  }
  if (!save || typeof save !== 'object' || !save.state) throw new Error('To nie jest plik zapisu tej gry.');
  if (typeof save.version !== 'number') throw new Error('Zapis nie ma numeru wersji.');
  if (save.version > SAVE_VERSION) throw new Error('Zapis pochodzi z nowszej wersji gry.');
  if (save.version === 1) save = migrateV1toV2(save, data);
  const s = save.state;
  if (!Array.isArray(s.farms) || !s.time || !s.market) throw new Error('Zapis jest niekompletny.');
  return save;
}

/**
 * Etap 1 → etap 2: jeden gracz (state.player) staje się gospodarstwem farm1,
 * a gospodarstwa komputerowe, rynek i zdarzenia dostają świeży stan.
 */
export function migrateV1toV2(save, data) {
  const old = save.state;
  if (!old.player || !Array.isArray(old.hens) || !Array.isArray(old.coops)) throw new Error('Zapis z etapu 1 jest niekompletny.');
  const fresh = createNewGame(data, { seed: old.seed });
  const farm = fresh.farms.find((f) => f.ownerType === 'player');
  const s = fresh;
  s.seed = old.seed;
  s.rng = old.rng;
  s.time = { minute: old.time.minute };
  s.nextId = Math.max(old.nextId, fresh.nextId) + 100;
  farm.cash = old.player.cash;
  farm.inventory = { egg: old.player.inventory.egg ?? 0, feed: old.player.inventory.feed ?? 0 };
  const slot = data.map.plots[farm.plotId].slots[0].id;
  farm.coops = old.coops.map((c, i) => ({
    id: c.id,
    slotId: data.map.plots[farm.plotId].slots[i]?.id ?? slot,
    level: 1,
    nest: c.nest.map((m) => ({ laidAt: m, fertile: false, candled: false })),
    feeder: c.feeder,
    insulated: false,
    sickUntil: 0,
    frostUntil: 0,
  }));
  farm.animals = old.hens.map((h) => ({
    id: h.id, name: h.name, coopId: h.coopId, sex: 'hen', stage: 'adult',
    ageDays: data.balance.hens.boughtAgeDays + Math.floor(old.time.minute / data.balance.time.minutesPerDay),
    variant: h.variant, motherId: null, fedToday: h.fedToday, hungryDays: h.hungryDays,
    layAt: h.layAt, activity: 'out', brood: null,
  }));
  const st = old.stats ?? {};
  Object.assign(farm.stats, {
    eggsLaid: st.eggsLaid ?? 0, eggsCollected: st.eggsCollected ?? 0, eggsSpoiled: st.eggsSpoiled ?? 0,
    eggsSoldShop: st.eggsSold ?? 0, feedBought: st.feedBought ?? 0, hensBought: st.hensBought ?? 0,
    moneyEarned: st.moneyEarned ?? 0, moneySpent: st.moneySpent ?? 0,
  });
  // cele z etapu 1 (6 kur) przechodzą dalej
  farm.goals.completed = [...(old.goals?.completed ?? [])];
  // trochę PD za dotychczasową pracę, żeby weteran nie zaczynał od zera
  addXpRaw(data, farm, Math.min(150, (st.eggsCollected ?? 0) * data.progression.xp.eggCollected), 'migration');
  return { ...save, version: 2, state: s, migratedFrom: 1 };
}
