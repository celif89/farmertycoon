// Księga kur: wszystkie rasy; nieodkryte pokazane jako „?”. Odkrycie = rasa pojawiła się w twoim stadzie.
import { el, setText } from '../dom.js';
import { zl } from '../texts.js';
import { tabs } from '../windows.js';
import { isUnlocked } from '../../sim/index.js';

/** @param initial zakładka na start: hens | beasts | rabbits | queens | honey */
export function bookPanel(game, initial) {
  const grid = el('div', { class: 'book-grid' });
  const summary = el('p', { class: 'note' });
  // etap 4: Księga zwierząt – krowy i świnie (te same rzadkości co u kur)
  const grid2 = el('div', { class: 'book-grid' });
  const summary2 = el('p', { class: 'note' });
  // etap 5: króliki, matki pszczele i Księga miodów
  const grid3 = el('div', { class: 'book-grid' });
  const summary3 = el('p', { class: 'note' });
  const grid4 = el('div', { class: 'book-grid' });
  const summary4 = el('p', { class: 'note' });
  const grid5 = el('div', { class: 'book-grid' });
  const summary5 = el('p', { class: 'note' });
  const t = tabs([
    { id: 'hens', label: '🐔 Kury', body: el('div', {}, summary, grid) },
    { id: 'beasts', label: '🐄 Krowy i świnie', body: el('div', {}, summary2, grid2) },
    { id: 'rabbits', label: '🐇 Króliki', body: el('div', {}, summary3, grid3) },
    { id: 'queens', label: '👑 Pszczoły', body: el('div', {}, summary4, grid4) },
    { id: 'honey', label: '🍯 Miody', body: el('div', {}, summary5, grid5) },
  ], { initial });
  const body = t.node;
  let sig = '';
  return {
    kind: 'book',
    title: '📖 Księga zwierząt',
    className: 'book-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const s = JSON.stringify([farm.book, farm.honeyTypes, farm.development?.owned]);
      if (s === sig) return;
      sig = s;
      renderBranches(data, farm);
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

  /** Zakładki etapu 5 – widoczne, gdy gałąź jest rozwinięta albo coś już odkryto. */
  function renderBranches(data, farm) {
    const book = farm.book ?? {};
    const tile = (known, color, pic, picStyle, name, tag, ...notes) => el('div', { class: `book-tile ${known ? '' : 'unknown'}`, style: `border-color:${color}` },
      el('div', { class: 'book-pic', style: known ? picStyle : '' }, known ? pic : '?'), el('b', {}, known ? name : '???'), tag, ...(known ? notes : []));
    const rar = (id) => data.breeds.rarities.find((x) => x.id === id) ?? data.breeds.rarities[0];
    const tag = (r) => el('span', { class: 'rarity-tag', style: `background:${r.color}` }, r.name);

    // króliki
    const rb = Object.entries(data.breeds.rabbits ?? {}).sort((a, b) => rar(a[1].rarity).rank - rar(b[1].rarity).rank);
    const showR = isUnlocked(data, farm, 'rabbits') || rb.some(([id]) => book[id]);
    t.setVisible('rabbits', showR);
    setText(summary3, `Odkryte rasy królików: ${rb.filter(([id]) => book[id]).length}/${rb.length}. Pospolite kupisz u Krysi, rasowe u hodowcy, a rzadkie umaszczenie czasem trafia się w miocie.`);
    grid3.replaceChildren(...rb.map(([id, b]) => {
      const r = rar(b.rarity);
      const e = book[id];
      return tile(Boolean(e), r.color, '🐇', `background:${b.colors?.body}; box-shadow: inset 0 -8px 0 ${b.colors?.belly ?? b.colors?.body}`, b.name, tag(r),
        el('div', { class: 'note' }, `${b.kg} kg · wartość ok. ${zl(b.value)}${b.litter ? ` · miot +${b.litter}` : ''} · zdrowie ${Math.round((b.health ?? 1) * 100)}%`),
        e ? el('div', { class: 'note' }, `odkryta w dniu ${e.firstDay} · było: ${e.count}`) : null);
    }));

    // matki pszczele
    const qb = Object.entries(data.breeds.queens ?? {}).sort((a, b) => rar(a[1].rarity).rank - rar(b[1].rarity).rank);
    const showQ = isUnlocked(data, farm, 'bees') || qb.some(([id]) => book[`queen:${id}`]);
    t.setVisible('queens', showQ);
    setText(summary4, `Odkryte matki pszczele: ${qb.filter(([id]) => book[`queen:${id}`]).length}/${qb.length}. Matka decyduje o charakterze całej rodziny: ile miodu, czy się roi, jak zimuje i czy żądli.`);
    grid4.replaceChildren(...qb.map(([id, q]) => {
      const r = rar(q.rarity);
      const e = book[`queen:${id}`];
      return tile(Boolean(e), r.color, '👑', `background:${q.color}`, q.name, tag(r),
        el('div', { class: 'note' }, `miód ×${q.honey} · rójka ×${q.swarm} · zima ×${q.winter} · ${q.temper <= 1 ? 'łagodne' : 'nerwowe'}${q.price ? ` · ${zl(q.price)}` : ''}`),
        e ? el('div', { class: 'note' }, `odkryta w dniu ${e.firstDay} · było: ${e.count}`) : null);
    }));

    // Księga miodów
    const ht = Object.entries(data.bees.honeyTypes ?? {});
    const mine = farm.honeyTypes ?? {};
    t.setVisible('honey', showQ || Object.keys(mine).length > 0);
    setText(summary5, `Zebrane rodzaje miodu: ${ht.filter(([id]) => mine[id]).length}/${ht.length}. Rodzaj miodu zależy od tego, co kwitnie wokół pasieki: rzepak, lipy, gryka, akacje, łąka, las.`);
    grid5.replaceChildren(...ht.map(([id, h]) => {
      const n = mine[id];
      const node = tile(Boolean(n), h.color, h.icon, `background:${h.color}`, `Miód ${h.name.toLowerCase()}`, null,
        el('div', { class: 'note' }, h.desc), el('div', { class: 'note' }, `zebrane: ${n} ${n === 1 ? 'słoik' : n < 5 ? 'słoiki' : 'słoików'}`));
      // nieodkryty miód: podpowiedź, skąd go wziąć (opis z bees.json)
      if (!n) node.append(el('div', { class: 'note' }, `${h.icon} ${h.desc}`));
      return node;
    }));
    if (!t.buttons.get(t.current) || t.buttons.get(t.current).style.display === 'none') t.select('hens');
  }
}
