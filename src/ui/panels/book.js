// Księga kur: wszystkie rasy; nieodkryte pokazane jako „?”. Odkrycie = rasa pojawiła się w twoim stadzie.
import { el, setText } from '../dom.js';
import { zl } from '../texts.js';

export function bookPanel(game) {
  const grid = el('div', { class: 'book-grid' });
  const summary = el('p', { class: 'note' });
  const body = el('div', {}, summary, grid);
  let sig = '';
  return {
    kind: 'book',
    title: '📖 Księga kur',
    className: 'book-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const s = JSON.stringify(farm.book);
      if (s === sig) return;
      sig = s;
      const breeds = Object.entries(data.breeds.breeds);
      const known = breeds.filter(([id]) => farm.book[id]).length;
      setText(summary, `Odkryte rasy: ${known}/${breeds.length}. Rasowe kury dostaniesz od kolekcjonera albo wyhodujesz – pisklę po rasowych rodzicach czasem okazuje się czymś jeszcze rzadszym…`);
      const order = (r) => data.breeds.rarities.find((x) => x.id === r).rank;
      grid.replaceChildren(...breeds.sort((a, b) => order(a[1].rarity) - order(b[1].rarity)).map(([id, b]) => {
        const r = data.breeds.rarities.find((x) => x.id === b.rarity);
        const entry = farm.book[id];
        if (!entry) {
          return el('div', { class: 'book-tile unknown', style: `border-color:${r.color}` }, el('div', { class: 'book-pic' }, '?'), el('b', {}, '???'), el('span', { class: 'rarity-tag', style: `background:${r.color}` }, r.name));
        }
        return el('div', { class: 'book-tile', style: `border-color:${r.color}` },
          el('div', { class: 'book-pic', style: `background:${b.hen.body}; box-shadow: inset 0 -8px 0 ${b.hen.wing}` }, b.glow ? '✨' : b.crest ? '👑' : ''),
          el('b', {}, b.name),
          el('span', { class: 'rarity-tag', style: `background:${r.color}` }, r.name),
          el('div', { class: 'note' }, `Nieśność ${Math.round(b.layRate * 100)}% · zdrowie ${Math.round(b.health * 100)}% · wartość ok. ${zl(b.value)}`),
          el('div', { class: 'note' }, `${b.eggClass === 'eggGolden' ? '🌟 złote jajka' : b.eggClass === 'eggPremium' ? '✨ jajka rasowe (droższe)' : '🥚 zwykłe jajka'} · odkryta w dniu ${entry.firstDay} · w stadzie było: ${entry.count}`));
      }));
    },
  };
}
