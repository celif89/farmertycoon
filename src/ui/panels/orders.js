// Tablica zamówień mieszkańców: kilka naraz, z terminem i nagrodą. Kto pierwszy przyjmie, ten realizuje.
import { el, setText } from '../dom.js';
import { btn } from '../windows.js';
import { zl } from '../texts.js';
import { canFulfill, animalsForOrder } from '../../sim/index.js';

const ITEM_NAMES = {
  egg: 'jajka', eggPremium: 'jajka rasowe', eggGolden: 'złote jajka', chick: 'pisklęta', rooster: 'kogut', hen: 'kura', oldHen: 'kura na rosół',
  rabbit: 'króliki (najpierw podrośnięte młode)', fattener: 'tucznik (min. 90% docelowej wagi)',
};
const orderItemName = (data, item) => ITEM_NAMES[item] ?? data.items[item]?.name?.toLowerCase() ?? item;

function have(data, farm, o) {
  if (o.item in farm.inventory) return farm.inventory[o.item];
  return animalsForOrder(data, farm, o).length;
}

export function ordersPanel(game, focusId) {
  const list = el('div', { class: 'orders' });
  const note = el('p', { class: 'note' });
  const body = el('div', {}, note, list);
  let sig = '';
  return {
    kind: 'orders',
    title: '📜 Zamówienia mieszkańców',
    className: 'orders-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const mineCount = state.orders.active.filter((o) => o.takenBy === farm.id).length;
      setText(note, `Przyjmij zamówienie, a potem oddaj towar przed terminem. Możesz mieć naraz ${data.balance.orders.maxTakenPerFarm} przyjęte (masz ${mineCount}). Spóźnienie = mała strata reputacji. Sąsiedzi też biorą zamówienia!`);
      const visible = state.orders.active.filter((o) => o.notFor !== farm.id);
      const s = JSON.stringify(visible.map((o) => [o.id, o.takenBy, have(data, farm, o), Math.floor((o.deadline - state.time.minute) / 60)])) + mineCount;
      if (s === sig) return;
      sig = s;
      list.replaceChildren(...(visible.length ? visible.sort((a, b) => (b.takenBy === farm.id) - (a.takenBy === farm.id) || a.deadline - b.deadline).map((o) => {
        const hours = Math.max(0, Math.round((o.deadline - state.time.minute) / 60));
        const mine = o.takenBy === farm.id;
        const other = o.takenBy && !mine ? state.farms.find((f) => f.id === o.takenBy) : null;
        const h = have(data, farm, o);
        const buttons = [];
        if (mine) {
          const b = btn(`✅ Oddaj (${zl(o.total)})`, () => game.dispatch({ type: 'fulfillOrder', orderId: o.id }), 'btn-primary btn-small');
          b.disabled = !canFulfill(data, farm, o);
          buttons.push(b);
        } else if (!other) {
          const b = btn('Przyjmuję', () => game.dispatch({ type: 'acceptOrder', orderId: o.id }), 'btn-small');
          b.disabled = mineCount >= data.balance.orders.maxTakenPerFarm;
          buttons.push(b);
        }
        return el('div', { class: `order-card ${mine ? 'mine' : ''} ${o.urgent ? 'urgent' : ''} ${other ? 'taken' : ''} ${focusId === o.id ? 'focus' : ''}` },
          el('div', { class: 'order-icon' }, o.icon),
          el('div', { class: 'order-text' },
            el('b', {}, o.client), ` ${o.text}`,
            el('div', { class: 'note' }, `${o.qty}× ${orderItemName(data, o.item)}${o.breed ? ` (${data.breeds.breeds[o.breed]?.name})` : ''} · ${zl(o.unitPrice)}/szt. = ${zl(o.total)} · +${o.xp} PD · termin: ${o.deadlineText} (${hours > 48 ? `${Math.round(hours / 24)} dni` : `${hours} h`})${o.urgent ? ' · ⚡ pilne' : ''}`),
            el('div', { class: `note ${h >= o.qty ? 'good' : ''}` }, other ? `Przyjął: ${other.owner}` : `Masz: ${h}/${o.qty}`)),
          el('div', { class: 'col' }, ...buttons));
      }) : [el('p', {}, 'Na razie nikt nic nie zamawia. Nowe zamówienia pojawiają się rano.')]));
    },
  };
}
