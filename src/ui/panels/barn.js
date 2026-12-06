// Okna budynków gospodarskich (etap 4, etap 5 – zagroda świnki i przekierowanie do okien nowych gałęzi):
// - obora / chlewik: żłób, woda, czystość, obornik, dojenie, lista zwierząt (karty), zakup zwierząt, rozbudowa;
// - stodoła / spichlerz / piwniczka: zapasy i pojemność.
import { el, setText } from '../dom.js';
import { section, btn, lockNote, tabs } from '../windows.js';
import { zl } from '../texts.js';
import { ROLE_NAMES, BUILDING_ICONS, meter, itemLabel, qtyText } from '../farmText.js';
import { clockText } from '../farmText.js';
import {
  findBuilding, buildingDef, beastsIn, occupancy, troughCapacity, dailyNeed, isBeastSick, isLactating, milkingWindow, beastBreed,
  beastSalePrice, isTownOpen, isUnlocked, unlockLevel, unlockHint, buildPrice, storeCapacity, storeUsed, hasTool, calendarOf,
  gameData, freePlaces, isNearlyFull,
} from '../../sim/index.js';
import { rabbitPanel } from './rabbits.js';
import { apiaryPanel } from './apiary.js';
import { gardenPanel } from './garden.js';
import { standPanel } from './stand.js';
import { deviceSection } from './automation.js';

// gatunek zwierząt budynku – z buildings.json (obora: cow, chlewik i zagroda świnki: pig, klatki: rabbit)
const SPECIES = Object.fromEntries(Object.entries(gameData.buildings).filter(([, d]) => d?.species).map(([type, d]) => [type, d.species]));

/**
 * Okno budynku gracza. Etap 5: klatki królików, ule i pawilon, szklarnia, stoisko mają własne okna;
 * zagroda świnki korzysta z okna chlewika (plus resztki od sąsiadów).
 */
export function buildingPanel(game, buildingId, opts = {}) {
  const b0 = findBuilding(game.player, buildingId);
  if (!b0) return { kind: 'missing', title: 'Budynek', body: el('div', {}, 'Tego budynku już nie ma.') };
  if (SPECIES[b0.type] === 'rabbit') return rabbitPanel(game, buildingId, opts);
  if (game.data.buildings[b0.type]?.colonies) return apiaryPanel(game, { buildingId, ...opts });
  if (b0.type === 'greenhouse') return gardenPanel(game, { coverId: buildingId });
  if (b0.type === 'roadStand') return standPanel(game);
  if (SPECIES[b0.type]) return shedPanel(game, buildingId);
  if (game.data.buildings[b0.type]?.store) return storePanel(game, buildingId);
  return { kind: `building:${buildingId}`, title: game.data.buildings[b0.type]?.name ?? 'Budynek', body: el('div', { class: 'note' }, 'Ten budynek nie ma nic do ustawienia.') };
}

/** Wiersz rozbudowy budynku (też dla klatek królików i zagrody świnki). */
export function upgradeRow(game, data, farm, b) {
  const def = data.buildings[b.type];
  const cur = buildingDef(data, b);
  const next = def.levels[b.level];
  const price = next ? buildPrice(data, farm, next.cost) : 0;
  const ok = next && isUnlocked(data, farm, next.unlock);
  const up = btn(next ? `Rozbuduj: ${next.name} (${zl(price)})` : 'Najwyższy poziom', () => game.dispatch({ type: 'upgradeBuilding', buildingId: b.id }), 'btn-small btn-primary');
  up.disabled = !ok || farm.cash < price;
  return el('div', { class: 'upgrade-row' },
    el('div', { class: 'upgrade-text' }, el('b', {}, `${cur.name} (poziom ${b.level})`),
      el('div', { class: 'note' }, next ? `Następny poziom: ${next.capacity}${SPECIES[b.type] ? ' miejsc' : ' jednostek miejsca'}.` : ''),
      next && !ok ? lockNote(unlockHint(data, next.unlock)) : null),
    up);
}

function shedPanel(game, buildingId) {
  const care = el('div');
  const dev = deviceSection(game, buildingId); // etap 5.1: sprzęt automatyzujący
  const animals = el('div');
  const shop = el('div');
  const upgrade = el('div');
  const t = tabs([
    { id: 'care', label: '🧺 Opieka', body: el('div', { class: 'split' }, care, dev.node) },
    { id: 'animals', label: '🐾 Zwierzęta', body: animals },
    { id: 'buy', label: '🛒 Zakup', body: shop },
    { id: 'build', label: '🔨 Rozbudowa', body: upgrade },
  ]);
  let sig = '';
  const b0 = findBuilding(game.player, buildingId);
  return {
    kind: `building:${buildingId}`,
    title: `${BUILDING_ICONS[b0.type]} ${game.data.buildings[b0.type].name}`,
    className: `barn-window ${b0.type === 'pigPen' ? 'branch-window' : ''}`,
    body: t.node,
    refresh({ state, data }) {
      const farm = game.player;
      const b = findBuilding(farm, buildingId);
      if (!b) return game.windows.close();
      dev.refresh({ data });
      const sp = SPECIES[b.type];
      const L = data.livestock[sp];
      const list = beastsIn(farm, b.id);
      const def = buildingDef(data, b);
      const win = milkingWindow(state, data);
      const s = JSON.stringify([b, list.map((a) => [a.id, a.role, Math.round(a.weight ?? 0), a.milked, a.sickUntil > state.time.minute, a.pregnantDays, a.hungry, a.nurseDays]),
        farm.inventory, Math.floor(farm.cash), farm.level, win?.id, isTownOpen(state, data), Math.floor(state.time.minute / 60), state.town.pigPrice, farm.scraps, farm.development?.owned]);
      if (s === sig) return;
      sig = s;

      // ---- opieka ----
      const need = dailyNeed(data, farm, b);
      const cap = troughCapacity(data, b);
      // resztki od sąsiadów nie leżą w magazynie – odbiera się je osobnym przyciskiem (niżej)
      const feedButtons = Object.entries(L.feeds).filter(([item]) => item !== 'scraps').map(([item, f]) => {
        const have = Math.floor(farm.inventory[item] ?? 0);
        const room = Math.max(0, cap - b.trough);
        const want = Math.max(need * 1.5 - b.trough, f.value);
        const qty = Math.max(1, Math.min(have, Math.ceil(Math.min(room, want) / f.value)));
        const bt = btn(`${itemLabel(data, item)} ×${qty} (masz ${have})`, () => game.dispatch({ type: 'feedTrough', buildingId: b.id, item, qty }), 'btn-tiny');
        bt.disabled = have < 1 || room < f.value * 0.5;
        bt.title = `1 ${item === 'feed' ? 'worek' : 'jednostka'} = ${f.value} porcji, jakość ${Math.round(f.quality * 100)}%`;
        return bt;
      });
      const water = btn('💧 Nalej wody', () => game.dispatch({ type: 'waterBuilding', buildingId: b.id }), 'btn-small');
      water.disabled = b.water >= 0.999;
      const clean = btn(`🧹 Posprzątaj${b.manure >= 1 ? ` (+${Math.floor(b.manure)} obornika)` : ''}`, () => game.dispatch({ type: 'cleanBuilding', buildingId: b.id }), 'btn-small');
      const lact = list.filter((a) => isLactating(a));
      const toMilk = win ? lact.filter((a) => !a.milked[win.id]) : [];
      const milkBtn = btn(win ? `🥛 Wydój (${toMilk.length} ${toMilk.length === 1 ? 'krowa' : 'krów'})` : '🥛 Dojenie: 5–10 i 16–21', () => {
        const r = game.dispatch({ type: 'milk', buildingId: b.id });
        if (r.ok) game.toasts.show(`🥛 Udój: ${r.events[0].liters} l od ${r.events[0].cows} krów.`, 'good', 2500);
      }, 'btn-small btn-primary');
      milkBtn.disabled = !win || !toMilk.length;
      care.replaceChildren(
        el('div', { class: `note ${isNearlyFull(data, farm, b) ? 'warn' : ''}` }, `${list.length} zwierząt · miejsca: ${occupancy(farm, b.id)}/${def.capacity}`
          + `${def.capacity - occupancy(farm, b.id) - freePlaces(data, farm, b) > 0 ? ` (+${def.capacity - occupancy(farm, b.id) - freePlaces(data, farm, b)} zarezerwowane dla młodych w drodze)` : ''}`
          + `${isNearlyFull(data, farm, b) ? ' – CIASNO: zwierzęta częściej chorują, a młode mogą się nie zmieścić. Sprzedaj część albo rozbuduj.' : ''}`),
        el('div', { class: 'care-list' },
          careRow('🍽️', `Żłób: ${Math.round(b.trough * 10) / 10} / ${cap} porcji (dzienne potrzeby ok. ${Math.round(need * 10) / 10})${b.trough > 0 ? ` · jakość ${Math.round((b.troughQ ?? 1) * 100)}%` : ''}`, b.trough / Math.max(1, cap), b.trough < need ? 'low' : ''),
          careRow('💧', `Woda: ${Math.round(b.water * 100)}%`, b.water, b.water < 0.3 ? 'low' : 'water', water),
          careRow('🧹', `Czystość: ${Math.round((1 - b.dirt) * 100)}%${b.manure >= 1 ? ` · obornik do wywiezienia: ${Math.floor(b.manure)}` : ''}`, 1 - b.dirt, b.dirt > 0.5 ? 'bad' : 'clean', clean)),
        section('Nasyp do żłobu', el('div', { class: 'row buttons' }, ...feedButtons),
          el('div', { class: 'note' }, sp === 'cow' ? 'Krowy jedzą siano i kiszonkę (wiosną–jesienią pasą się też na łące). Lepsza pasza = więcej mleka.' : 'Świnie jedzą zboże, ziemniaki, kiszonkę i paszę. Im lepsza pasza, tym szybciej przybierają.')),
        sp === 'pig' ? scrapsSection(game, state, data, farm, b) : '',
        sp === 'cow' && list.some((a) => a.role === 'bull') ? bullSection(game, data, farm, b) : '',
        sp === 'cow' ? section('Dojenie', el('div', { class: 'row buttons' }, milkBtn),
          el('div', { class: 'note' }, `${hasTool(farm, 'milker') ? '🤖 Dojarka doi sama pół godziny po rozpoczęciu dojenia. ' : ''}Mleko: ${Math.round((farm.inventory.milk ?? 0) * 10) / 10} l w bańkach – wóz ze zlewni zabiera je codziennie o ${clockText(data.town.dairy.truckHour)}. Mleko psuje się po dobie.`)) : '');

      // ---- zwierzęta ----
      const others = farm.buildings.filter((x) => x.type === b.type && x.id !== b.id);
      const townOpen = isTownOpen(state, data);
      animals.replaceChildren(list.length ? el('ul', { class: 'hen-list beast-list' }, ...list.map((a) => beastRow(game, state, data, farm, a, { others, townOpen }))) : el('div', { class: 'note' }, 'Pusto. Kup zwierzęta w zakładce „Zakup”.'),
        el('p', { class: 'note' }, townOpen ? `Skup żywca w miasteczku czynny. Cena tucznika: ${zl(state.town.pigPrice)}/kg.` : 'Skup żywca w miasteczku jest teraz zamknięty (7:00–17:00, bez niedziel).'));

      // ---- zakup ----
      const S = data.livestock.shop;
      const offers = sp === 'cow'
        ? [...Object.entries(S.cow).map(([breed, price]) => ({ kind: 'cow', breed, price, unlock: 'cowshed' })), { kind: 'bull', breed: 'holstein', price: S.bull, unlock: 'bull' }]
        : [...Object.entries(S.piglet).map(([breed, price]) => ({ kind: 'piglet', breed, price, unlock: isUnlocked(data, farm, 'pigsty') ? 'pigsty' : 'pigPen' })), ...Object.entries(S.sow).map(([breed, price]) => ({ kind: 'sow', breed, price, unlock: 'sow' }))];
      const full = occupancy(farm, b.id) >= def.capacity;
      shop.replaceChildren(
        full ? el('div', { class: 'note warn' }, 'Budynek jest pełny – rozbuduj go albo postaw drugi.') : '',
        ...offers.map((o) => {
          const br = beastBreed(data, o.breed);
          const ok = isUnlocked(data, farm, o.unlock);
          const bt = btn(`Kup (${zl(o.price)})`, () => game.dispatch({ type: 'buyLivestock', kind: o.kind, breed: o.breed, buildingId: b.id }), 'btn-small btn-primary');
          bt.disabled = !ok || full || farm.cash < o.price;
          const what = { cow: 'Krowa mleczna', bull: 'Byk (krowy cielą się bez inseminacji)', piglet: 'Warchlak do tuczu', sow: 'Maciora (prosięta)' }[o.kind];
          const extra = sp === 'cow' && o.kind === 'cow' ? `mleko ×${br.milk}, cena mleka ×${br.milkPrice}` : sp === 'pig' ? `przyrost ×${br.gain}, cena ×${br.price}` : '';
          return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, el('b', {}, `${what}: ${o.kind === 'bull' ? 'byk' : br.name}`), el('div', { class: 'note' }, extra), ok ? '' : lockNote(unlockHint(data, o.unlock))), bt);
        }),
        el('p', { class: 'note' }, 'Rzadkie rasy (Białogrzbieta, Krasula Miodowa) rodzą się czasem z cieląt rasowych krów – jak u kur.'));

      upgrade.replaceChildren(upgradeRow(game, data, farm, b),
        btn('👀 Pokaż budynek', () => { game.windows.close(); game.view.focusOn(b.id, 26); }, 'btn-small'));
    },
  };
}

/** Nazwa domu sąsiada (wylosowana wieś: world.village.houses). */
export function houseName(state, houseId) {
  return state.world?.village?.houses?.find((h) => h.id === houseId)?.name ?? `dom ${houseId}`;
}

/** Etap 5: resztki kuchenne od sąsiadów dla świnki – wiadra przy domach, odbiór jednym przyciskiem. */
function scrapsSection(game, state, data, farm, b) {
  if (!isUnlocked(data, farm, 'scraps')) return '';
  const S = data.livestock.scraps;
  const sc = farm.scraps;
  const n = sc?.buckets ?? 0;
  const go = btn(`🪣 Zbierz wszystkie (${n})`, () => {
    const r = game.dispatch({ type: 'collectScraps', buildingId: b.id });
    if (r.ok) game.toasts.show(`🪣 Zebrano ${r.events[0].buckets} wiader resztek – świnka ma ucztę!${r.events[0].rep ? ' Sąsiedzi zadowoleni (+reputacja).' : ''}`, 'good');
  }, 'btn-small btn-primary');
  go.disabled = !n;
  const per = {};
  for (const h of sc?.houses ?? []) per[h] = (per[h] ?? 0) + 1;
  const who = Object.entries(per).map(([h, k]) => `${houseName(state, h)}${k > 1 ? ` ×${k}` : ''}`).join(', ');
  return section('🪣 Resztki od sąsiadów',
    el('div', { class: 'note' }, n
      ? `Czeka ${n} ${n === 1 ? 'wiadro' : n < 5 ? 'wiadra' : 'wiader'}: ${who}. Darmowa pasza i lepsza reputacja! (Możesz też stuknąć wiadro przy domu na mapie.)`
      : `Sąsiedzi wystawiają wiadra z resztkami rano (od ${S.readyHour}:00) i po obiedzie (${S.lunchHour}:00). Niezabrane do ${S.goneHour}:00 przepadają.`),
    el('div', { class: 'row buttons' }, go,
      farm.beds?.some((x) => x.patch) ? btn('🥔 Zagonek ziemniaków', () => game.openGarden(), 'btn-small') : ''));
}

export function careRow(icon, text, value, cls, button = null) {
  return el('div', { class: 'care-row' }, el('span', { class: 'care-icon' }, icon), el('div', { class: 'care-mid' }, el('span', { class: 'care-text' }, text), meter(value, cls)), button ?? el('span'));
}

function beastRow(game, state, data, farm, a, { others, townOpen }) {
  const br = beastBreed(data, a.breed);
  const sick = isBeastSick(state, a);
  const bits = [];
  if (a.species === 'cow' && a.role === 'cow') bits.push(isLactating(a) ? `🥛 ok. ${Math.round(a.yieldToday * 10) / 10} l/dzień` : 'zasuszona');
  if (a.species === 'pig') bits.push(a.role === 'fattener' ? `⚖️ ${Math.round(a.weight)} / ${data.livestock.pig.targetWeight} kg${a.weight >= data.livestock.pig.targetWeight ? ' – gotowy do sprzedaży!' : ''}` : `⚖️ ${Math.round(a.weight)} kg`);
  if (a.pregnantDays !== null && a.pregnantDays !== undefined) bits.push(`🤰 ${a.species === 'cow' ? 'cielna' : 'prośna'} (${a.pregnantDays} d)`);
  if (a.role === 'piglet' && a.nurseDays > 0) bits.push(`ssie matkę jeszcze ${a.nurseDays} d`);
  if (sick) bits.push('🤒 chora');
  if (a.hungry > 0) bits.push('😟 głodna');
  const btns = [];
  const price = beastSalePrice(state, data, a);
  if (price > 0) {
    const sell = btn(`Sprzedaj (${zl(price)})`, () => game.dispatch({ type: 'sellLivestock', animalId: a.id }), 'btn-tiny');
    sell.disabled = !townOpen;
    sell.title = townOpen ? 'Skup żywca w miasteczku' : 'Miasteczko zamknięte';
    btns.push(sell);
  }
  if ((a.role === 'cow' || a.role === 'sow') && (a.pregnantDays === null || a.pregnantDays === undefined)) {
    const L = data.livestock[a.species];
    const cost = a.species === 'cow' ? L.inseminationCost : L.boarServiceCost;
    btns.push(btn(a.species === 'cow' ? `Inseminacja (${zl(cost ?? 0)})` : `Knur (${zl(cost ?? 0)})`, () => {
      const r = game.dispatch({ type: 'breedAnimal', animalId: a.id });
      if (r.ok) game.toasts.show(r.events[0].success ? `💕 ${a.name} – udało się! Młode za ok. ${r.events[0].days} dni.` : `${a.name} – tym razem się nie udało.`, r.events[0].success ? 'good' : 'warn');
    }, 'btn-tiny'));
  }
  if (sick) btns.push(btn(`💉 Weterynarz (${zl(data.livestock[a.species].vetPrice ?? data.livestock.cow.vetPrice)})`, () => game.dispatch({ type: 'vetLivestock', animalId: a.id }), 'btn-tiny'));
  for (const o of others) btns.push(btn(`➡️ do ${data.buildings[o.type].name.toLowerCase()} ${farm.buildings.indexOf(o) + 1}`, () => game.dispatch({ type: 'moveLivestock', animalId: a.id, buildingId: o.id }), 'btn-tiny'));
  const color = br.colors?.body ?? '#ddd';
  return el('li', { class: 'clickable', onclick: (e) => { if (!e.target.closest('button')) game.openBeastCard(a.id); } },
    el('span', { class: 'hen-dot', style: `background:${color}` }),
    el('span', { class: 'hen-name' }, el('b', {}, a.name), ` – ${ROLE_NAMES[a.role] ?? a.role}, ${br.name}`),
    el('span', { class: `hen-status ${sick ? 'bad' : ''}` }, bits.join(' · ')),
    el('span', { class: 'row' }, ...btns));
}

/** Etap 5.1: byk w oborze – „Oddziel byka” / „Połącz parę” (b.breeding), informacja o wstrzymanym rozrodzie. */
function bullSection(game, data, farm, b) {
  const paired = b.breeding !== false;
  const toggle = btn(paired ? '🚧 Oddziel byka' : '💕 Wpuść byka do krów', () => game.dispatch({ type: 'setBreeding', buildingId: b.id, on: !paired }), `btn-small ${paired ? '' : 'btn-primary'}`);
  const full = freePlaces(data, farm, b) < 1;
  return section('Rozród', el('div', { class: `note ${paired && full ? 'warn' : ''}` }, !paired
    ? '🚧 Byk oddzielony – krowy nie zacielą się same (inseminacja dalej działa).'
    : full ? '🚫 Obora pełna – rozród wstrzymany: na cielę nie ma miejsca.' : '💕 Byk chodzi z krowami – krowy cielą się same, gdy jest miejsce na cielę.'),
  el('div', { class: 'row buttons' }, toggle));
}

function storePanel(game, buildingId) {
  const body = el('div');
  let sig = '';
  const b0 = findBuilding(game.player, buildingId);
  return {
    kind: `building:${buildingId}`,
    title: `${BUILDING_ICONS[b0.type]} ${game.data.buildings[b0.type].name}`,
    body,
    refresh({ data }) {
      const farm = game.player;
      const b = findBuilding(farm, buildingId);
      if (!b) return game.windows.close();
      const s = JSON.stringify([b, farm.inventory, Math.floor(farm.cash), farm.level]);
      if (s === sig) return;
      sig = s;
      const def = data.buildings[b.type];
      const cap = storeCapacity(data, farm, b.type);
      const used = storeUsed(data, farm, b.type);
      body.replaceChildren(
        el('p', { class: 'note' }, `Wszystkie ${def.name.toLowerCase()}${b.type === 'barn' ? 'y' : 'e'} i spiżarnia w domu mają wspólne miejsce. Gdy zabraknie miejsca, nadmiar plonu sprzedajesz od razu – taniej.`),
        el('div', { class: 'care-row' }, el('span', { class: 'care-icon' }, '📦'), el('div', { class: 'care-mid' }, el('span', {}, `Zajęte: ${Math.round(used)} / ${Math.round(cap)}`), meter(used / Math.max(1, cap), used > cap * 0.9 ? 'low' : '')), el('span')),
        section('W środku', el('ul', { class: 'news' }, ...def.store.map((item) => el('li', {}, `${itemLabel(data, item)}: ${qtyText(item, farm.inventory[item] ?? 0)}`)))),
        b.type === 'barn' ? el('p', { class: 'note' }, 'W deszczowe dni siano w drewnianej stodole trochę gnije – murowana chroni lepiej.') : '',
        b.type === 'cellar' ? el('p', { class: 'note' }, 'W piwniczce warzywa psują się dużo wolniej niż w domu.') : '',
        section('Rozbudowa', upgradeRow(game, data, farm, b)));
    },
  };
}
