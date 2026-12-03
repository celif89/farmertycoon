// Kolekcjoner z miasta: przyjeżdża busem (zapowiada go plotka), kupuje rasowe kury, koguty i jajka, sprzedaje swoje okazy.
import { el, setText } from '../dom.js';
import { section, btn } from '../windows.js';
import { zl, breedName, rarityInfo } from '../texts.js';
import { rarityOf, calendarOf } from '../../sim/index.js';

export function collectorPanel(game) {
  const status = el('div', { class: 'note' });
  const offers = el('div');
  const animals = el('div');
  const eggs = el('div');
  const body = el('div', {}, el('p', { class: 'gossip' }, '„Szukam porządnych, rasowych ptaków. Zwykłymi nie handluję!” – pan kolekcjoner'), status,
    section('Sprzedaje', offers), section('Kupi od ciebie – zwierzęta', animals), section('Kupi od ciebie – jajka', eggs));
  let sig = '';
  return {
    kind: 'collector',
    title: '🚐 Kolekcjoner z miasta',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const act = state.events.active.find((a) => a.defId === 'collector');
      const s = JSON.stringify(act?.offers ?? null) + farm.animals.length + farm.inventory.eggPremium + farm.inventory.eggGolden + Math.floor(farm.cash);
      if (s === sig) return;
      sig = s;
      if (!act) {
        setText(status, 'Kolekcjoner odjechał. Wróci kiedyś – plotki zdradzą kiedy.');
        offers.replaceChildren();
        animals.replaceChildren();
        eggs.replaceChildren();
        return;
      }
      const cfg = data.balance.collector;
      setText(status, `Stoi na placu do ${cfg.closeHour}:00 (${calendarOf(act.expiresAt, data).weekdayName.toLowerCase()}).`);
      offers.replaceChildren(...act.offers.map((o) => {
        const r = rarityInfo(data, o.breed);
        const b = btn(o.sold ? 'sprzedane' : `Kup (${zl(o.price)})`, () => game.dispatch({ type: 'collectorTrade', eventId: act.id, action: 'buy', offerId: o.id }), 'btn-small btn-primary');
        b.disabled = o.sold || farm.cash < o.price;
        return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, el('b', {}, `${o.sex === 'rooster' ? '🐓' : '🐔'} ${breedName(data, o.breed)}${o.sex === 'rooster' ? ' – kogut' : ''}`), ' ', el('span', { class: 'rarity-tag', style: `background:${r.color}` }, r.name)), b);
      }));
      const sellable = farm.animals.filter((a) => a.stage === 'adult' && (cfg.buys[a.sex]?.[rarityOf(data, a.breed)] ?? 0) > 0);
      animals.replaceChildren(...(sellable.length ? sellable.map((a) => {
        const price = cfg.buys[a.sex][rarityOf(data, a.breed)];
        const b = btn(`Sprzedaj (${zl(price)})`, () => game.dispatch({ type: 'collectorTrade', eventId: act.id, action: 'sellAnimal', animalId: a.id }), 'btn-small');
        b.disabled = !!a.brood || a.activity === 'roof';
        return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, `${a.sex === 'rooster' ? '🐓' : '🐔'} ${a.name} – ${breedName(data, a.breed)}`), b);
      }) : [el('div', { class: 'note' }, 'Nie masz rasowych zwierząt. Kupuje tylko rasowe, rzadkie i legendarne.')]));
      const eggRows = ['eggPremium', 'eggGolden'].filter((it) => farm.inventory[it] > 0).map((it) => {
        const n = farm.inventory[it];
        return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, `${it === 'eggGolden' ? '🌟 Złote' : '✨ Rasowe'} jajka: ${n} szt. po ${zl(cfg.buys[it])}`),
          btn(`Sprzedaj wszystkie (${zl(n * cfg.buys[it])})`, () => game.dispatch({ type: 'collectorTrade', eventId: act.id, action: 'sellEggs', item: it, qty: n }), 'btn-small'));
      });
      eggs.replaceChildren(...(eggRows.length ? eggRows : [el('div', { class: 'note' }, 'Zwykłych jajek nie bierze. Rasowe i złote – chętnie.')]));
    },
  };
}
