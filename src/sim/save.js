// Zapis i wczytanie gry (czysty JSON – o miejsce zapisu dba UI).
// Każda zmiana struktury stanu = nowa wersja + migracja poniżej.
import { SAVE_VERSION, createNewGame, emptyInventory, farmingFields, stage5FarmFields, stage5StateFields, stage51FarmFields, stage51StateFields } from './state.js';
import { enforceCapacity } from './capacity.js';
import { emptyStall } from './goods.js';
import { createWeatherState, ensureWeather } from './farming/weather.js';
import { createTownState } from './farming/town.js';
import { expectedWage } from './helpers.js';
import { addXpRaw, legacyRungs } from './progression.js';
import { createLandState } from './land.js';
import { createMarketState } from './market.js';
import { createStatsState, registerAnimal } from './stats.js';
import { normalizeHelper } from './helpers.js';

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
  if (save.version === 2) save = migrateV2toV3(save, data);
  if (save.version === 3) save = migrateV3toV4(save, data);
  if (save.version === 4) save = migrateV4toV5(save, data);
  if (save.version === 5) save = migrateV5toV6(save, data);
  if (save.version === 6) save = migrateV6toV7(save, data);
  if (save.version === 7) save = migrateV7toV8(save, data);
  const s = save.state;
  if (!Array.isArray(s.farms) || !s.time || !s.market) throw new Error('Zapis jest niekompletny.');
  // pojemność to twardy limit (etap 5.1): nadwyżka ze starego zapisu → inny budynek albo tymczasowy kojec;
  // UI pokazuje to graczowi po wczytaniu (farm.holdingNotice)
  for (const farm of s.farms) {
    const held = enforceCapacity(s, data, farm);
    if (held) farm.holdingNotice = held;
  }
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
  // statystyki i Księga kur zbudują się od nowa w migracji do wersji 3
  delete s.playerStats;
  farm.book = {};
  // cele z etapu 1 (6 kur) przechodzą dalej
  farm.goals.completed = [...(old.goals?.completed ?? [])];
  // trochę PD za dotychczasową pracę, żeby weteran nie zaczynał od zera
  addXpRaw(data, farm, Math.min(150, (st.eggsCollected ?? 0) * data.progression.xp.eggCollected), 'migration');
  return { ...save, version: 2, state: s, migratedFrom: 1 };
}

const VARIANT_TO_BREED = { white: 'white', brown: 'brown', speckled: 'speckled', ginger: 'brown', black: 'black', red: 'brown' };

/**
 * Etap 2 → etap 3: kurniki dostają pozycję na siatce, wodę i czystość; kury – rasę;
 * dochodzą działki, zamówienia, Księga kur i statystyki gracza.
 */
export function migrateV2toV3(save, data) {
  const s = save.state;
  s.version = 3;
  s.land = s.land ?? createLandState();
  s.orders = s.orders ?? { active: [], nextId: 1 };
  const fresh = !s.playerStats;
  s.playerStats = s.playerStats ?? createStatsState();
  for (const farm of s.farms) {
    s.land.owners[farm.plotId] = farm.id;
    farm.inventory = { egg: 0, eggPremium: 0, eggGolden: 0, feed: 0, ...farm.inventory };
    farm.helper = farm.helper ?? null;
    farm.book = farm.book ?? {};
    for (const k of ['ordersDone', 'ordersFailed', 'rareHatched', 'careTasks']) farm.stats[k] = farm.stats[k] ?? 0;
    const plot = data.map.plots[farm.plotId];
    for (const c of farm.coops) {
      if (c.x === undefined) {
        const slot = plot.slots.find((sl) => sl.id === c.slotId) ?? plot.slots[0];
        Object.assign(c, { plotId: farm.plotId, x: slot.x, z: slot.z, rot: 0 });
      }
      delete c.slotId;
      c.water = c.water ?? 1;
      c.dirt = c.dirt ?? 0;
    }
    for (const a of farm.animals) {
      if (!a.breed) a.breed = VARIANT_TO_BREED[a.variant] ?? 'white';
      delete a.variant;
      a.origin = a.origin ?? 'start';
      a.homegrown = a.homegrown ?? false;
      a.fatherId = a.fatherId ?? null;
      if (a.stage === 'adult') {
        const day = Math.floor(s.time.minute / data.balance.time.minutesPerDay) + 1;
        farm.book[a.breed] = farm.book[a.breed] ?? { firstDay: day, count: 0 };
        farm.book[a.breed].count += 1;
      }
      if (a.brood) a.brood.eggs = a.brood.eggs.map((e) => ({ breed: a.breed, sire: e.fertile ? 'brown' : null, motherId: null, fatherId: null, ...e }));
    }
    for (const c of farm.coops) {
      const mother = farm.animals.find((a) => a.coopId === c.id && a.sex === 'hen');
      c.nest = c.nest.map((e) => ({ breed: mother?.breed ?? 'white', sire: e.fertile ? 'brown' : null, motherId: null, fatherId: null, ...e }));
    }
    farm.incubator.eggs = farm.incubator.eggs.map((e) => ({ breed: 'white', sire: e.fertile ? 'brown' : null, ...e }));
    if (farm.ownerType === 'player' && fresh) for (const a of farm.animals) registerAnimal(s, data, farm, a);
  }
  return { ...save, version: 3, state: s, migratedFrom: save.migratedFrom ?? 2 };
}

/**
 * Etap 3 → etap 4: dochodzą pole, łąki, obory, chlewiki, maszyny, pogoda i miasteczko.
 * Jeden pomocnik (farm.helper) staje się listą pomocników z grafikiem.
 */
export function migrateV3toV4(save, data) {
  const s = save.state;
  s.version = 4;
  s.weather = s.weather ?? createWeatherState();
  s.town = s.town ?? createTownState(data);
  for (const farm of s.farms) {
    farm.inventory = { ...emptyInventory(), ...farm.inventory };
    const fresh = farmingFields();
    for (const [k, v] of Object.entries(fresh)) if (farm[k] === undefined) farm[k] = v;
    const old = farm.helper;
    if (old && !farm.helpers.length) {
      const base = data.balance.helper.startSkill;
      const skill = Math.max(base, old.skill ?? base);
      const h = {
        name: old.name,
        skills: { poultry: skill, barn: base - 0.1, field: base - 0.1, machines: base - 0.15 },
        // dawne zadania (karmienie, jajka, woda) = kury rano i po południu
        schedule: { morning: 'poultry', afternoon: 'poultry' },
        buyFeed: Boolean(old.tasks?.buyFeed ?? old.buyFeed),
        hiredDay: old.hiredDay ?? 1,
        absentToday: Boolean(old.absentToday),
        absentReason: old.absentReason ?? '',
        daysWorked: old.daysWorked ?? 0,
        satisfaction: data.balance.helper.satisfaction.start,
        wage: 0,
      };
      h.wage = expectedWage(data, h);
      farm.helpers.push(h);
    }
    delete farm.helper;
  }
  if (!s.weather.today) ensureWeather(s, data);
  return { ...save, version: 4, state: s, migratedFrom: save.migratedFrom ?? 3 };
}

/**
 * Etap 4 → etap 4.1: zwierzęta gospodarskie wiedzą, gdzie są (budynek / wybieg / łąka) i chodzą
 * ścieżkami; ciągnik wie, gdzie stoi, i dojeżdża drogami. Po wczytaniu wszyscy są w budynkach
 * (rano sami wyjdą), a ciągnik stoi na podwórku. Rozpoczęte prace maszynowe liczą dojazd od nowa.
 */
export function migrateV4toV5(save) {
  const s = save.state;
  s.version = 5;
  for (const farm of s.farms) {
    for (const a of farm.livestock ?? []) {
      a.place = 'inside';
      a.trip = null;
    }
    delete farm.herdNext;
    const tr = farm.machines?.tractor;
    if (tr) {
      tr.at = null;
      tr.trip = null;
    }
    for (const t of farm.work?.queue ?? []) {
      if (t.method !== 'machine') continue;
      t.travel = null;
      t.travelLeft = 0;
    }
  }
  return { ...save, version: 5, state: s, migratedFrom: save.migratedFrom ?? 4 };
}

/**
 * Etap 4.x → etap 5: drabina poziomów zamienia się w drzewko rozwoju. Stara gra = start „Kurnik”;
 * gospodarz dostaje te szczeble, których funkcje miał już odblokowane na swoim poziomie
 * (wg starej drabiny progression.json → legacyUnlocks), razem z poprzednimi szczeblami tej gałęzi.
 */
export function migrateV5toV6(save, data) {
  const s = save.state;
  s.version = 6;
  for (const farm of s.farms) {
    const owned = legacyRungs(data, farm.level);
    farm.development = { start: 'kurnik', points: 0, owned };
    farm.mods = farm.mods ?? [];
    Object.assign(farm, { ...stage5FarmFields(), ...farm });
  }
  Object.assign(s, { ...stage5StateFields(), ...s });
  // nowe towary na targu (warzywa z ogródka, owoce, miody)
  const fresh = createMarketState(data);
  for (const [id, m] of Object.entries(fresh.items)) if (!s.market.items[id]) s.market.items[id] = m;
  return { ...save, version: 6, state: s, migratedFrom: save.migratedFrom ?? 5 };
}

/**
 * Etap 5 → etap 5.1: tymczasowy kojec i nowe pola etapu 5.1 (state.js → stage51FarmFields / stage51StateFields).
 * Przepełnione budynki naprawia enforceCapacity w deserializeSave (przy każdym wczytaniu).
 */
export function migrateV6toV7(save) {
  const s = save.state;
  s.version = 7;
  for (const farm of s.farms) Object.assign(farm, { ...stage51FarmFields(), ...farm });
  Object.assign(s, { ...stage51StateFields(), ...s });
  return { ...save, version: 7, state: s, migratedFrom: save.migratedFrom ?? 6 };
}

/**
 * Etap 5.1 (część 2) → zapis v8: stragan dla każdego towaru (stall.goods/prices/animals zamiast stall.egg/price),
 * automatyczna sprzedaż, nowe towary na targu (zwierzęta) i pozostałe pola etapu 5.1 (stage51FarmFields).
 */
export function migrateV7toV8(save, data) {
  const s = save.state;
  s.version = 8;
  for (const farm of s.farms) {
    const old = farm.stall ?? {};
    if (!old.goods) {
      const st = emptyStall();
      if (old.egg > 0) st.goods.egg = old.egg;
      if (old.price !== null && old.price !== undefined) st.prices.egg = old.price;
      farm.stall = st;
    }
    Object.assign(farm, { ...stage51FarmFields(), ...farm });
    // pomocnicy: grafik rano/po południu → godziny, zadania i rewir (helpers.js → normalizeHelper)
    for (const h of farm.helpers ?? []) normalizeHelper(data, farm, h);
  }
  Object.assign(s, { ...stage51StateFields(), ...s });
  const fresh = createMarketState(data);
  for (const [id, m] of Object.entries(fresh.items)) if (!s.market.items[id]) s.market.items[id] = m;
  return { ...save, version: 8, state: s, migratedFrom: save.migratedFrom ?? 7 };
}
