// Okno stoiska przy drodze (etap 5): co leży na ladzie, po ile, co można dołożyć z magazynu i ile już zarobiło.
// Przechodnie kupują sami co godzinę (8–19) – szansa rośnie z reputacją. Akcje: stockStand / unstockStand.
import { el, setText } from '../dom.js';
import { section, btn } from '../windows.js';
import { zl } from '../texts.js';
import { itemLabel, qtyText, moneyLine } from '../farmText.js';
import { standPrice, minuteOfDay, marketGoods, animalGood } from '../../sim/index.js';

export function standPanel(game) {
  const head = el('div', { class: 'note' });
  const shelf = el('div');
  const stock = el('div');
  const money = el('div');
  let sig = '';
  const body = el('div', {}, head, section('🧺 Na ladzie', shelf), section('➕ Dołóż z magazynu', stock), section('💰 Utarg', money));
  return {
    kind: 'stand',
    title: '🧺 Stoisko przy drodze',
    className: 'stand-window branch-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const St = data.balance.stand;
      const stand = (farm.buildings ?? []).find((b) => b.type === 'roadStand');
      const items = farm.stand?.items ?? {};
      const goods = marketGoods(data).filter((it) => !animalGood(data, it));
      const s = JSON.stringify([Boolean(stand), items, goods.map((i) => farm.inventory[i] ?? 0), farm.stand?.earned, farm.reputation]);
      if (s === sig) return;
      sig = s;
      if (!stand) {
        setText(head, 'Nie masz jeszcze stoiska. Postaw je w menu Budowa 🔨 (gałąź Pasieka w Rozwoju).');
        shelf.replaceChildren();
        stock.replaceChildren(btn('🔨 Postaw stoisko', () => game.placeBuilding('roadStand'), 'btn-primary'));
        money.replaceChildren();
        return;
      }
      const slots = data.buildings.roadStand.levels[0].slots;
      const used = Object.entries(items).filter(([, q]) => q > 0);
      const hour = Math.floor(minuteOfDay(state.time.minute, data) / 60);
      const open = hour >= St.hours[0] && hour < St.hours[1];
      setText(head, `${open ? '🟢 Otwarte' : '🌙 Zamknięte'} – przechodnie kupują od ${St.hours[0]}:00 do ${St.hours[1]}:00. Miejsca na ladzie: ${used.length}/${slots} (po ${St.maxPerSlot} szt.). Im lepsza reputacja, tym więcej klientów.`);

      shelf.replaceChildren(...(used.length ? used.map(([item, q]) => el('div', { class: 'upgrade-row' },
        el('div', { class: 'upgrade-text' }, el('b', {}, itemLabel(data, item)), el('div', { class: 'note' }, `${qtyText(item, q)} po ${zl(standPrice(state, data, farm, item))}`)),
        btn('↩️ Zdejmij', () => game.dispatch({ type: 'unstockStand', item }), 'btn-small'))) : [el('div', { class: 'note' }, 'Lada jest pusta – dołóż coś z magazynu niżej.')]));

      const have = goods.filter((i) => (farm.inventory[i] ?? 0) >= 1);
      const full = used.length >= slots;
      stock.replaceChildren(...(have.length ? have.map((item) => {
        const inv = Math.floor(farm.inventory[item] ?? 0);
        const room = St.maxPerSlot - (items[item] ?? 0);
        const blocked = room <= 0 || (full && !(items[item] > 0));
        const put = (n) => game.dispatch({ type: 'stockStand', item, qty: Math.max(1, Math.min(n, inv, room)) });
        const b5 = btn('+5', () => put(5), 'btn-small');
        const bAll = btn(`+${Math.max(1, Math.min(inv, room))}`, () => put(inv), 'btn-small btn-primary');
        b5.disabled = blocked;
        bAll.disabled = blocked;
        return el('div', { class: 'upgrade-row' },
          el('div', { class: 'upgrade-text' }, el('b', {}, itemLabel(data, item)), el('div', { class: 'note' }, `w magazynie: ${qtyText(item, inv)} · na stoisku po ${zl(standPrice(state, data, farm, item))}`)),
          el('div', { class: 'row buttons' }, b5, bAll));
      }) : [el('div', { class: 'note' }, 'Nie masz nic do wystawienia: jajka, warzywa z ogródka, owoce z sadu, miód, wosk.')]));

      money.replaceChildren(moneyLine('Stoisko zarobiło razem', farm.stand?.earned ?? 0));
    },
  };
}
