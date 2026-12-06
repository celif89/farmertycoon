// Okno „Tymczasowy kojec” (etap 5.1): zwierzęta, które nie zmieściły się w budynkach (np. stary zapis z przepełnioną
// klatką). Trzyma je sąsiad – nie jedzą naszych zapasów. Można je sprzedać do skupu albo przenieść, gdy zrobi się miejsce.
import { el } from '../dom.js';
import { section, btn } from '../windows.js';
import { zl, ageText } from '../texts.js';
import { ROLE_NAMES, BUILDING_ICONS } from '../farmText.js';
import {
  holdingSpecies, holdingPrice, animalPlaces, speciesOfPlace, capacityOf, usedPlaces,
} from '../../sim/index.js';

const SPECIES_ICON = { hen: '🐔', rabbit: '🐇', pig: '🐖', cow: '🐄' };

function animalLabel(entry) {
  const a = entry.animal;
  if (entry.kind === 'hen') return a.stage === 'chick' ? 'pisklę' : a.sex === 'rooster' ? 'kogut' : 'kura';
  return ROLE_NAMES[a.role] ?? a.role;
}

function placeName(data, farm, place) {
  if (Array.isArray(place.nest)) return `🏠 Kurnik ${farm.coops.indexOf(place) + 1}`;
  return `${BUILDING_ICONS[place.type] ?? '🏚️'} ${data.buildings[place.type]?.name ?? place.type}`;
}

export function holdingPanel(game) {
  const body = el('div');
  let sig = '';
  return {
    kind: 'holding',
    title: '🚧 Tymczasowy kojec',
    className: 'holding-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const list = farm.holding ?? [];
      const places = animalPlaces(data, farm);
      const s = JSON.stringify([list.map((e) => e.animal.id), places.map((p) => [p.id, usedPlaces(farm, p), capacityOf(data, p)]), Math.floor(farm.cash)]);
      if (s === sig) return;
      sig = s;
      if (!list.length) {
        body.replaceChildren(el('div', { class: 'note' }, 'Kojec jest pusty – wszystkie zwierzęta mieszczą się w budynkach. 👍'));
        return;
      }
      const total = list.reduce((sum, e) => sum + holdingPrice(state, data, farm, e), 0);
      // komunikat o sprzedaży pokazuje branchWorld (zdarzenie holdingSold)
      const sellAll = btn(`💰 Sprzedaj wszystkie do skupu (${list.length}) – ${zl(total)}`, () => game.dispatch({ type: 'holdingSell', all: true }), 'btn-small btn-primary');
      const rows = list.map((e) => {
        const a = e.animal;
        const sp = holdingSpecies(e);
        const price = holdingPrice(state, data, farm, e);
        const free = places.filter((p) => speciesOfPlace(data, p) === sp && usedPlaces(farm, p) < capacityOf(data, p));
        const moveBtns = free.slice(0, 3).map((p) => btn(`➜ ${placeName(data, farm, p)} (${usedPlaces(farm, p)}/${capacityOf(data, p)})`,
          () => game.dispatch({ type: 'holdingPlace', animalId: a.id, placeId: p.id }), 'btn-tiny'));
        const sell = btn(`Sprzedaj (${zl(price)})`, () => game.dispatch({ type: 'holdingSell', animalId: a.id }), 'btn-tiny');
        return el('li', {},
          el('span', { class: 'hen-name' }, el('b', {}, `${SPECIES_ICON[sp] ?? '🐾'} ${a.name ?? animalLabel(e)}`),
            ` – ${animalLabel(e)}${a.ageDays !== undefined ? `, ${ageText(a.ageDays)}` : ''}`),
          el('span', { class: 'row' }, sell, ...moveBtns));
      });
      body.replaceChildren(
        el('div', { class: 'note warn' }, `Te zwierzęta (${list.length}) nie zmieściły się w budynkach – przechowuje je sąsiad. Nie jedzą Twoich zapasów, `
          + 'ale też nic nie dają. Sprzedaj je do skupu albo zrób miejsce (rozbudowa, nowy budynek, sprzedaż) i przenieś.'),
        section('Wszystkie naraz', el('div', { class: 'row buttons' }, sellAll)),
        section('Zwierzęta w kojcu', el('ul', { class: 'hen-list' }, ...rows)));
    },
  };
}
