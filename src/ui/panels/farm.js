// Okno „Gospodarstwo” (etap 4): magazyny i śrutownik, mleko, pogoda z prognozą (radio i Krysia) oraz lista budynków.
import { el, setText } from '../dom.js';
import { section, btn, tabs } from '../windows.js';
import { zl } from '../texts.js';
import { itemLabel, qtyText, weatherText, meter, qtyButton, BUILDING_ICONS } from '../farmText.js';
import { clockText } from '../farmText.js';
import {
  storeCapacity, storeUsed, millableBags, hasTool, todayWeather, forecastFor, calendarOf, isInsured, dairyPrice, isUnlocked,
  beastsIn, buildingDef,
} from '../../sim/index.js';

const GROUPS = [
  { id: 'granary', icon: '🏛️', name: 'Zboże (spichlerz)' },
  { id: 'cellar', icon: '🚪', name: 'Warzywa (piwniczka)' },
  { id: 'barn', icon: '🛖', name: 'Pasza objętościowa (stodoła)' },
];

export function farmPanel(game, initial = 'store') {
  const store = el('div');
  const milk = el('div');
  const weather = el('div');
  const buildings = el('div');
  const t = tabs([
    { id: 'store', label: '📦 Magazyny', body: store },
    { id: 'milk', label: '🥛 Mleko', body: milk },
    { id: 'weather', label: '🌦️ Pogoda', body: weather },
    { id: 'buildings', label: '🏠 Budynki', body: buildings },
  ], { initial });
  let sig = '';
  return {
    kind: 'farm',
    title: '🏡 Gospodarstwo',
    className: 'farm-window',
    body: t.node,
    refresh({ state, data }) {
      const farm = game.player;
      const cal = calendarOf(state.time.minute, data);
      const s = JSON.stringify([farm.inventory, farm.milk, farm.buildings, farm.machines.tools, Math.floor(farm.cash), farm.dairyReserve, state.weather.today, state.weather.ahead, farm.insurance, farm.level, cal.day, farm.livestock.length]);
      if (s === sig) return;
      sig = s;

      // ---- magazyny ----
      const groups = GROUPS.map((g) => {
        const def = data.buildings[g.id];
        const cap = storeCapacity(data, farm, g.id);
        const used = storeUsed(data, farm, g.id);
        return section(`${g.icon} ${g.name}`,
          el('div', { class: 'note' }, `Zajęte ${Math.round(used)} / ${Math.round(cap)}${farm.buildings.some((b) => b.type === g.id) ? '' : ' (tylko spiżarnia w domu – postaw budynek, żeby zmieścić więcej)'}`),
          meter(used / Math.max(1, cap), used > cap * 0.9 ? 'low' : ''),
          el('div', { class: 'inv-list' }, ...def.store.map((item) => el('span', { class: 'inv-item' }, `${itemLabel(data, item)}: ${qtyText(item, farm.inventory[item] ?? 0)}`))));
      });
      const other = ['feed', 'manure', 'fertilizer', 'fuel'].map((item) => el('span', { class: 'inv-item' }, `${itemLabel(data, item)}: ${qtyText(item, farm.inventory[item] ?? 0)}`));
      const mill = [];
      if (hasTool(farm, 'mill')) {
        const bags = millableBags(data, farm);
        mill.push(el('div', { class: 'note' }, `Z ${data.buildings.storage.millGrainPerBag} kg zboża (najpierw jęczmień) robisz worek paszy dla kur albo świń. Możesz zmielić: ${bags} worków.`),
          qtyButton('⚙️ Zmiel na paszę', bags, (n) => game.dispatch({ type: 'millFeed', bags: n }), { value: Math.min(5, bags) }));
      } else mill.push(el('div', { class: 'note' }, 'Śrutownik (miasteczko → Maszyny) zrobi z twojego zboża tanią paszę dla kur i świń.'));
      store.replaceChildren(...groups, section('Inne', el('div', { class: 'inv-list' }, ...other)), section('⚙️ Śrutownik', ...mill),
        el('p', { class: 'note' }, 'Plon, który się nie zmieści, sprzedajesz od razu taniej. Warzywa w domu psują się szybciej niż w piwniczce.'));

      // ---- mleko ----
      const cows = farm.livestock.filter((a) => a.species === 'cow' && a.role === 'cow');
      const reserve = el('input', { type: 'number', min: 0, max: 500, step: 1, class: 'qty-input', value: String(farm.dairyReserve ?? 0) });
      milk.replaceChildren(
        el('div', {}, el('b', {}, `🥛 W bańkach: ${qtyText('milk', farm.inventory.milk ?? 0)}`), ` · krów dojnych: ${cows.filter((c) => c.lactation > 0).length}/${cows.length}`),
        el('p', { class: 'note' }, `Wóz ze zlewni przyjeżdża codziennie o ${clockText(data.town.dairy.truckHour)} i płaci ${zl(dairyPrice(state, data))}/l (rasowe krowy – drożej). Mleko psuje się po ${data.livestock.cow.milkSpoilHours} h.`),
        section('Rezerwa na zamówienia', el('div', { class: 'note' }, 'Tyle litrów wóz zostawi – na zamówienia mieszkańców (np. codzienna dostawa dla pani Zosi).'),
          el('div', { class: 'row buttons' }, reserve, btn('Ustaw', () => game.dispatch({ type: 'setDairyReserve', liters: Math.max(0, Math.floor(Number(reserve.value) || 0)) }), 'btn-small'))));

      // ---- pogoda ----
      const w = todayWeather(state);
      const fc = forecastFor(state, data, farm);
      const days = ['Jutro', 'Pojutrze', 'Za 3 dni'];
      weather.replaceChildren(
        el('div', { class: 'weather-today' }, el('span', { class: 'big' }, data.weather.types[w.type]?.icon ?? '❔'), el('div', {}, el('b', {}, `Dziś: ${weatherText(data, w)}`), el('div', { class: 'note' }, data.weather.types[w.type]?.desc ?? ''))),
        section('📻 Prognoza (radio i plotki u Krysi)', el('div', { class: 'forecast' }, ...fc.map((f, i) => el('div', { class: 'fc-day' },
          el('div', { class: 'note' }, days[i] ?? `Dzień ${f.day}`), el('div', { class: 'big' }, data.weather.types[f.type]?.icon ?? '❔'), el('div', {}, data.weather.types[f.type]?.name ?? f.type),
          el('div', { class: 'note' }, `pewność ${Math.round(f.accuracy * 100)}%`)))),
          el('p', { class: 'note' }, 'Im dalej, tym mniej pewnie. Umiejętność „Nos do pogody” w drzewku Pole poprawia trafność.')),
        section('🛡️ Ubezpieczenie upraw', el('div', { class: 'note' }, isInsured(state, data, farm) ? `Uprawy ubezpieczone do końca tej pory roku (${cal.season.name.toLowerCase()}).` : `Nie ubezpieczone. Koszt: ${zl(data.weather.insurance.pricePerSeason)} na porę roku – zwraca ${Math.round(data.weather.insurance.payout * 100)}% strat po gradzie, przymrozku i suszy.`),
          isInsured(state, data, farm) || !isUnlocked(data, farm, 'field') ? '' : btn('Ubezpiecz', () => game.dispatch({ type: 'buyInsurance' }), 'btn-small btn-primary')));

      // ---- budynki ----
      buildings.replaceChildren(...(farm.buildings.length ? farm.buildings.map((b) => {
        const def = buildingDef(data, b);
        const n = beastsIn(farm, b.id).length;
        return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, el('b', {}, `${BUILDING_ICONS[b.type]} ${def.name}`), el('div', { class: 'note' }, buildingNote(data, farm, b, def, n))),
          el('div', { class: 'col' }, btn('Otwórz', () => game.openBuilding(b.id), 'btn-small btn-primary'), btn('👀', () => { game.windows.close(); game.view.focusOn(b.id, 26); }, 'btn-tiny')));
      }) : [el('div', { class: 'note' }, 'Nie masz jeszcze budynków gospodarskich. Obora, chlewik, stodoła, spichlerz i piwniczka – w oknie Budowa (B).')]));
    },
  };
}

/** Krótki opis budynku na liście (etap 5: klatki, ule, szklarnia, stoisko nie mają „pojemności”). */
function buildingNote(data, farm, b, def, n) {
  const D = data.buildings[b.type];
  if (D.species) return `${n}/${def.capacity} zwierząt`;
  if (D.colonies) return `rodzin: ${(farm.hives ?? []).filter((h) => h.buildingId === b.id).length}/${D.colonies}`;
  if (def.beds) return `${def.beds.length} grządki pod folią`;
  if (def.slots) return `${def.slots} miejsca na ladzie`;
  return def.capacity !== undefined ? `pojemność ${def.capacity}` : '';
}
