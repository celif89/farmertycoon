// Księga kur: wszystkie rasy; nieodkryte pokazane jako „?”. Odkrycie = rasa pojawiła się w twoim stadzie.
import { el, setText } from '../dom.js';
import { zl } from '../texts.js';
import { tabs } from '../windows.js';

export function bookPanel(game) {
  const grid = el('div', { class: 'book-grid' });
  const summary = el('p', { class: 'note' });
  // etap 4: Księga zwierząt – krowy i świnie (te same rzadkości co u kur)
  const grid2 = el('div', { class: 'book-grid' });
  const summary2 = el('p', { class: 'note' });
  const t = tabs([
    { id: 'hens', label: '🐔 Kury', body: el('div', {}, summary, grid) },
    { id: 'beasts', label: '🐄 Krowy i świnie', body: el('div', {}, summary2, grid2) },
  ]);
  const body = t.node;
  let sig = '';
  return {
    kind: 'book',
    title: '📖 Księga zwierząt',
    className: 'book-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const s = JSON.stringify(farm.book);
      if (s === sig) return;
      sig = s;
      const breeds = Object.entries(data.breeds.breeds);
      const known = breeds.filter(([id]) => farm.book[id]).length;
      const lb = Object.entries(data.livestock.breeds);
      const known2 = lb.filter(([id]) => farm.book[id]).length;
      setText(summary2, `Odkryte rasy: ${known2}/${lb.length}. Krowy i świnie kupisz w miasteczku, a rzadkie rasy czasem rodzą się z rasowych matek.`);
      const rank = (r) => data.breeds.rarities.find((x) => x.id === r)?.rank ?? 0;
      grid2.replaceChildren(...lb.sort((a, b) => a[1].species.localeCompare(b[1].species) || rank(a[1].rarity) - rank(b[1].rarity)).map(([id, b]) => {
        const r = data.breeds.rarities.find((x) => x.id === b.rarity);
        const entry = farm.book[id];
        const icon = b.species === 'cow' ? '🐄' : '🐖';
        if (!entry) return el('div', { class: 'book-tile unknown', style: `border-color:${r.color}` }, el('div', { class: 'book-pic' }, '?'), el('b', {}, `${icon} ???`), el('span', { class: 'rarity-tag', style: `background:${r.color}` }, r.name));
        const stats = b.species === 'cow' ? `mleko ×${b.milk} · cena mleka ×${b.milkPrice} · zdrowie ${Math.round(b.health * 100)}%` : `przyrost ×${b.gain} · cena ×${b.price} · zdrowie ${Math.round(b.health * 100)}%`;
        return el('div', { class: 'book-tile', style: `border-color:${r.color}` },
          el('div', { class: 'book-pic', style: `background:${b.colors.body}; box-shadow: inset 0 -8px 0 ${b.colors.spots ?? b.colors.back ?? b.colors.body}` }, icon),
          el('b', {}, b.name), el('span', { class: 'rarity-tag', style: `background:${r.color}` }, r.name),
          el('div', { class: 'note' }, stats), b.desc ? el('div', { class: 'note' }, b.desc) : null,
          el('div', { class: 'note' }, `odkryta w dniu ${entry.firstDay} · w gospodarstwie było: ${entry.count}`));
      }));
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
