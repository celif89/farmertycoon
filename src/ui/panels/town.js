// Miasteczko gminne (etap 4): skup płodów (zboże tanieje po żniwach), zaopatrzenie (paliwo, nawóz, siano),
// sklep z maszynami i mechanik. Czynne 7–17, w niedzielę zamknięte.
import { el, setText } from '../dom.js';
import { section, btn, lockNote, tabs } from '../windows.js';
import { zl } from '../texts.js';
import { itemLabel, qtyText, unitOf, qtyButton } from '../farmText.js';
import { isTownOpen, grainPrice, dairyPrice, isUnlocked, unlockLevel, unlockHint, hasTool, calendarOf } from '../../sim/index.js';

export function townPanel(game) {
  const status = el('div', { class: 'note' });
  const sellBox = el('div');
  const buyBox = el('div');
  const machBox = el('div');
  const t = tabs([
    { id: 'sell', label: '💰 Skup', body: sellBox },
    { id: 'buy', label: '🛒 Zaopatrzenie', body: buyBox },
    { id: 'machines', label: '🚜 Maszyny', body: machBox },
  ]);
  const body = el('div', {}, status, t.node);
  let sig = '';
  return {
    kind: 'town',
    title: `🏘️ ${game.data.town.name ?? 'Miasteczko'}`,
    className: 'town-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const open = isTownOpen(state, data);
      const s = JSON.stringify([farm.inventory, Math.floor(farm.cash), farm.level, open, farm.machines, state.town.grain, state.town.pigPrice, Math.floor(state.time.minute / 60)]);
      if (s === sig) return;
      sig = s;
      const cal = calendarOf(state.time.minute, data);
      setText(status, open ? `✅ Otwarte do ${data.town.openHours[1]}:00. Skup mleka (zlewnia): ${zl(dairyPrice(state, data))}/l – wóz sam przyjeżdża rano.` : `🔒 Zamknięte. Czynne ${data.town.openHours[0]}:00–${data.town.openHours[1]}:00, w niedzielę nieczynne.`);

      // ---- skup ----
      const rows = [];
      for (const item of Object.keys(data.town.grain)) {
        const price = grainPrice(state, data, item);
        const base = data.town.grain[item].base;
        const trend = price < base * 0.9 ? ' 📉 tanio (po żniwach)' : price > base * 1.1 ? ' 📈 drogo' : '';
        rows.push(sellRow(game, data, farm, item, `${zl(price)}/kg${trend}`, open, 'town'));
      }
      for (const [item, price] of Object.entries(data.town.vegetables)) if (price > 0) rows.push(sellRow(game, data, farm, item, `${zl(price)}/${unitOf(item)}`, open, 'town'));
      sellBox.replaceChildren(
        el('p', { class: 'note' }, 'Zboże: każdy sprzedany kilogram trochę obniża cenę – po żniwach wszyscy sprzedają naraz. Można przeczekać w spichlerzu. Warzywa i dynie lepiej idą na targu (środa, sobota).'),
        ...rows,
        el('p', { class: 'note' }, `Skup żywca: tucznik ${zl(state.town.pigPrice)}/kg – sprzedajesz z okna chlewika lub obory.`));

      // ---- zaopatrzenie ----
      buyBox.replaceChildren(
        el('p', { class: 'note' }, 'Paliwo do ciągnika, nawóz, siano i słoma dla krów. Paszę dla kur kupisz też u Krysi.'),
        ...Object.entries(data.town.sells).map(([item, price]) => {
          const max = Math.floor(Math.max(0, farm.cash) / price);
          return el('div', { class: 'upgrade-row' },
            el('div', { class: 'upgrade-text' }, el('b', {}, itemLabel(data, item)), el('div', { class: 'note' }, `${zl(price)}/${unitOf(item)} · masz ${qtyText(item, farm.inventory[item] ?? 0)}`)),
            open ? qtyButton('Kup', max, (n) => game.dispatch({ type: 'buy', item, qty: n, place: 'town' }), { value: item === 'fuel' ? 20 : item === 'hay' ? 10 : 5 }) : el('span', { class: 'note' }, 'zamknięte'));
        }));

      // ---- maszyny ----
      const M = data.machines;
      const tr = farm.machines.tractor;
      const tractorRows = Object.entries(M.tractors).map(([model, def]) => {
        const item = model === 'old' ? 'tractor' : 'newTractor';
        const ok = isUnlocked(data, farm, def.unlock);
        const owned = tr?.model === model;
        const price = def.price - (tr && model === 'new' ? Math.round(M.tractors.old.price * 0.4) : 0);
        const b = btn(owned ? 'Masz' : `Kup (${zl(price)})`, () => game.dispatch({ type: 'buyMachine', item }), 'btn-small btn-primary');
        b.disabled = owned || !ok || !open || farm.cash < price || (model === 'old' && !!tr);
        return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, el('b', {}, `🚜 ${def.name}`),
          el('div', { class: 'note' }, `szybkość ×${def.speed}, awaryjność ${Math.round(def.breakChance * 1000) / 10}%${model === 'new' && tr?.model === 'old' ? ' · stary ciągnik w rozliczeniu' : ''}`), ok ? '' : lockNote(unlockHint(data, def.unlock))), b);
      });
      const toolRows = Object.entries(M.tools).map(([id, def]) => {
        const ok = isUnlocked(data, farm, def.unlock);
        const owned = hasTool(farm, id);
        const b = btn(owned ? 'Masz' : `Kup (${zl(def.price)})`, () => game.dispatch({ type: 'buyMachine', item: id }), 'btn-small');
        b.disabled = owned || !ok || !open || farm.cash < def.price;
        return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, el('b', {}, def.name), el('div', { class: 'note' }, def.desc ?? ''), ok ? '' : lockNote(unlockHint(data, def.unlock))), b);
      });
      const mech = [];
      if (tr) {
        const broken = tr.broken;
        const repairing = !broken && tr.brokenUntil > state.time.minute;
        mech.push(el('div', { class: 'note' }, `Twój ${M.tractors[tr.model].name.toLowerCase()}: stan ${Math.round(tr.condition * 100)}%${broken ? ' · 🔧 ZEPSUTY' : repairing ? ' · w naprawie' : ''} · paliwo ${qtyText('fuel', farm.inventory.fuel ?? 0)}`));
        const service = btn(`🔧 Przegląd (${zl(M.service.price)})`, () => game.dispatch({ type: 'repairTractor', mode: 'service' }), 'btn-small');
        service.disabled = broken || tr.condition >= M.service.condition || farm.cash < M.service.price;
        const fast = btn(`⚡ Naprawa ekspresowa (${zl(M.repair.fast.price)}, ${M.repair.fast.hours} h)`, () => game.dispatch({ type: 'repairTractor', mode: 'fast' }), 'btn-small');
        const slow = btn(`🐢 Naprawa tania (${zl(M.repair.slow.price)}, ${M.repair.slow.hours} h)`, () => game.dispatch({ type: 'repairTractor', mode: 'slow' }), 'btn-small');
        fast.disabled = !broken || farm.cash < M.repair.fast.price;
        slow.disabled = !broken || farm.cash < M.repair.slow.price;
        mech.push(el('div', { class: 'row buttons' }, service, fast, slow));
      } else mech.push(el('div', { class: 'note' }, 'Nie masz ciągnika.'));
      machBox.replaceChildren(section('Ciągniki', ...tractorRows), section('Narzędzia i urządzenia', ...toolRows), section('Mechanik', ...mech));
      void cal;
    },
  };
}

function sellRow(game, data, farm, item, priceText, open, place) {
  const have = Math.floor(farm.inventory[item] ?? 0);
  return el('div', { class: 'upgrade-row' },
    el('div', { class: 'upgrade-text' }, el('b', {}, itemLabel(data, item)), el('div', { class: 'note' }, `${priceText} · masz ${qtyText(item, farm.inventory[item] ?? 0)}`)),
    open ? qtyButton('Sprzedaj', have, (n) => game.dispatch({ type: 'sell', item, qty: Math.min(n, have), place })) : el('span', { class: 'note' }, 'zamknięte'));
}
