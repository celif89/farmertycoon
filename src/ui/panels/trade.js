// Tabela handlu (etap 5.1) – JEDEN komponent dla każdego miejsca: targ (stragan, własna cena) i skup (zawsze czynny).
// Kolumny: Towar | Mam | Cena | Trend (14 dni) | Moja cena (targ) | Ilość | Sprzedaj/Wystaw | Auto (skup).
// Filtry kategorii (balance.json → trade.categories), wyszukiwarka, sortowanie po kolumnach, duży wykres po kliknięciu nazwy.
// Na wąskim ekranie tabela przewija się w poziomie, a pierwsza kolumna (towar) jest przyklejona.
import { el } from '../dom.js';
import { btn } from '../windows.js';
import { zl } from '../texts.js';
import { unitOf } from '../farmText.js';
import { drawPriceChart, sparkline } from '../charts.js';
import { tradeRows, isMarketOpen, isUnlocked, param, forecastPrice, calendarOf } from '../../sim/index.js';

const fmtQty = (item, n) => (item === 'milk' ? (Math.round(n * 10) / 10).toString() : String(Math.floor(n)));

/**
 * @param place 'market' | 'skup'
 * @returns { node, refresh(ctx) }
 */
export function tradeTable(game, { place, initialCat = 'all' }) {
  const data = game.data;
  let cat = initialCat;
  let query = '';
  let showAll = false;
  let sort = { key: 'value', dir: -1 };
  let open = null; // towar z rozwiniętym wykresem
  let editAuto = null; // towar z otwartą edycją automatycznej sprzedaży
  let sig = '';
  const qty = {}; // wpisane ilości (przetrwają odświeżenie tabeli)

  const search = el('input', { type: 'search', class: 'trade-search', placeholder: '🔍 Szukaj…', oninput: () => { query = search.value.trim().toLowerCase(); sig = ''; } });
  const allToggle = el('label', { class: 'check trade-all' }, el('input', { type: 'checkbox', onchange: (e) => { showAll = e.target.checked; sig = ''; } }), ' wszystkie towary');
  const chips = el('div', { class: 'trade-chips' });
  const table = el('table', { class: 'trade-table' });
  const scroller = el('div', { class: 'trade-scroll' }, table);
  const note = el('div', { class: 'note trade-note' });
  const node = el('div', { class: `trade trade-${place}` }, el('div', { class: 'trade-tools' }, chips, search, allToggle), scroller, note);

  const cats = [{ id: 'all', name: 'Wszystko', icon: '📦' }, ...data.balance.trade.categories];
  const renderChips = (rows) => {
    const counts = {};
    for (const r of rows) if (r.have > 0 || r.onStall > 0) counts[r.cat] = (counts[r.cat] ?? 0) + 1;
    chips.replaceChildren(...cats.map((c) => {
      const n = c.id === 'all' ? Object.values(counts).reduce((a, b) => a + b, 0) : counts[c.id] ?? 0;
      return el('button', { class: `chip ${cat === c.id ? 'active' : ''}`, title: c.name, onclick: () => { cat = c.id; sig = ''; } },
        `${c.icon} ${c.name}${n ? ` ${n}` : ''}`);
    }));
  };

  const priceOf = (r) => (place === 'market' ? r.market : r.skup);
  const sorters = {
    name: (r) => data.items[r.item].name,
    have: (r) => r.have + r.onStall,
    price: (r) => priceOf(r) ?? 0,
    value: (r) => (r.have + r.onStall) * (priceOf(r) ?? 0),
    trend: (r) => trendOf(r),
  };
  const head = (key, label, title) => el('th', { class: `sortable ${sort.key === key ? 'sorted' : ''}`, title: title ?? 'Sortuj', onclick: () => { sort = { key, dir: sort.key === key ? -sort.dir : key === 'name' ? 1 : -1 }; sig = ''; } },
    label, sort.key === key ? (sort.dir > 0 ? ' ▲' : ' ▼') : '');

  function trendOf(r) {
    const h = r.history;
    if (!h.length || r.market === null) return 0;
    const ref = h[Math.max(0, h.length - 7)].price;
    return ref > 0 ? r.market / ref - 1 : 0;
  }

  const qtyInput = (r, max) => {
    const input = el('input', { type: 'number', class: 'qty-input', min: 1, step: r.item === 'milk' ? 0.5 : 1, value: qty[r.item] ?? String(Math.max(1, Math.floor(max))),
      oninput: () => { qty[r.item] = input.value; } });
    return input;
  };
  const want = (r, input, max) => Math.max(0, Math.min(max, r.item === 'milk' ? Number(input.value) : Math.floor(Number(input.value))));

  function rowNode(state, farm, r, ctx) {
    const def = data.items[r.item];
    const name = el('td', { class: 'trade-name', title: 'Pokaż wykres ceny' },
      el('button', { class: 'linkish', onclick: () => { open = open === r.item ? null : r.item; sig = ''; } }, `${def.icon} ${def.name}`),
      r.auto ? el('span', { class: 'trade-auto-tag', title: autoText(r) }, ' 🤖') : '');
    const unit = unitOf(r.item);
    const price = priceOf(r);
    const t = trendOf(r);
    const trend = el('td', { class: 'trade-trend' },
      r.history.length ? sparkline([...r.history.map((h) => h.price), r.market ?? price], { width: 64, height: 18 }) : el('span', { class: 'note' }, '—'),
      Math.abs(t) >= 0.03 ? el('span', { class: t > 0 ? 'up' : 'down' }, t > 0 ? ' ▲' : ' ▼') : '');
    const cells = [name, el('td', { class: 'num' }, fmtQty(r.item, r.have), r.onStall ? el('span', { class: 'note' }, ` +${r.onStall} na str.`) : '')];
    if (place === 'market') {
      const own = r.ownPrice !== null;
      const step = data.balance.trade.stepPct;
      const setPrice = (p) => game.dispatch({ type: 'marketSetPrice', item: r.item, price: p });
      const priceIn = el('input', { type: 'number', class: 'price-input', step: '0.05', min: '0.01', value: r.ask.toFixed(2),
        onchange: () => { const v = Number(priceIn.value); if (v > 0) setPrice(Math.round(v * 100) / 100); } });
      const mine = el('td', { class: 'trade-myprice' },
        btn('−5%', () => setPrice(Math.round(r.ask * (1 - step) * 100) / 100), 'btn-tiny'),
        priceIn,
        btn('+5%', () => setPrice(Math.round(r.ask * (1 + step) * 100) / 100), 'btn-tiny'),
        btn(own ? 'rynkowa' : '✓ rynk.', () => setPrice(null), `btn-tiny ${own ? '' : 'active'}`));
      const can = ctx.canTrade;
      const input = qtyInput(r, r.have);
      const list = btn('Wystaw', () => { const n = want(r, input, r.have); if (n > 0) game.dispatch({ type: 'marketList', item: r.item, qty: n }); }, 'btn-tiny btn-primary');
      const all = btn('Wszystko', () => r.have > 0 && game.dispatch({ type: 'marketList', item: r.item, qty: Math.floor(r.have) }), 'btn-tiny');
      const back = btn('↩', () => game.dispatch({ type: 'marketWithdraw', item: r.item }), 'btn-tiny');
      back.title = 'Zabierz ze straganu';
      list.disabled = all.disabled = !can || r.have < 1;
      back.disabled = !r.onStall;
      cells.push(
        el('td', { class: 'num' }, zl(r.market), el('span', { class: 'note' }, `/${unit}`), ctx.forecast ? forecastNote(state, r) : ''),
        trend, mine,
        el('td', { class: 'trade-qty' }, input),
        el('td', { class: 'trade-go' }, list, all, back),
        el('td', { class: 'num note' }, r.demandLeft !== null ? String(r.demandLeft) : '—'));
    } else {
      const input = qtyInput(r, r.have);
      const sell = btn('Sprzedaj', () => { const n = want(r, input, r.have); if (n > 0) game.dispatch({ type: 'skupSell', item: r.item, qty: n }); }, 'btn-tiny btn-primary');
      const all = btn('Wszystko', () => r.have > 0 && game.dispatch({ type: 'skupSell', item: r.item, qty: r.item === 'milk' ? r.have : Math.floor(r.have) }), 'btn-tiny');
      sell.disabled = all.disabled = r.have <= 0 || !(price > 0);
      cells.push(
        el('td', { class: 'num' }, price > 0 ? zl(price) : '—', el('span', { class: 'note' }, r.animal ? '/szt.' : `/${unit}`),
          r.market ? el('div', { class: 'note' }, `targ ${zl(r.market)}`) : ''),
        trend,
        el('td', { class: 'trade-qty' }, input),
        el('td', { class: 'trade-go' }, sell, all),
        el('td', {}, btn(r.auto ? '🤖' : '⚙️', () => { editAuto = editAuto === r.item ? null : r.item; sig = ''; }, `btn-tiny ${r.auto ? 'active' : ''}`)));
    }
    return el('tr', { class: `${r.have > 0 || r.onStall ? '' : 'empty'} ${open === r.item ? 'opened' : ''}` }, ...cells);
  }

  function forecastNote(state, r) {
    const fc = forecastPrice(state, data, r.item);
    if (!fc) return '';
    return el('div', { class: 'note', title: '🔮 Prognoza na najbliższy targ (Czytanie rynku)' }, `🔮 ${zl(fc.price)}`);
  }

  function autoText(r) {
    const a = r.auto;
    return a ? `Automatycznie: ponad ${a.keep} ${unitOf(r.item)} → ${a.to === 'market' ? 'na targ' : 'do skupu'}` : '';
  }

  function chartRow(state, r, cols) {
    const canvas = el('canvas', { class: 'chart' });
    const cal = calendarOf(state.time.minute, data);
    const fc = r.market !== null && param(data, game.player, 'marketForecast', 0) >= 1 ? forecastPrice(state, data, r.item) : null;
    requestAnimationFrame(() => {
      if (canvas.isConnected && r.history.length) drawPriceChart(canvas, r.history, { day: cal.day, price: r.market ?? priceOf(r) }, fc && fc.day > cal.day ? fc : null);
    });
    const def = data.items[r.item];
    const text = r.market === null
      ? `${def.name}: tylko skup (${zl(r.skup)}/${unitOf(r.item)}).`
      : `${def.name}: cena targowa ${zl(r.market)}, skup płaci ${zl(r.skup)}. Wykres – ceny z ostatnich 14 dni${fc ? ' i prognoza' : ''}; zielone słupki – dni, gdy coś sprzedano.`;
    return el('tr', { class: 'trade-chart-row' }, el('td', { colspan: cols }, r.history.length ? canvas : '', el('div', { class: 'note' }, text)));
  }

  function autoRow(r, cols) {
    const a = r.auto ?? { keep: 0, to: 'skup' };
    const keep = el('input', { type: 'number', class: 'qty-input', min: 0, value: String(a.keep) });
    const to = el('select', {}, el('option', { value: 'skup' }, 'do skupu (codziennie)'), r.market !== null ? el('option', { value: 'market' }, 'na targ (w dni targowe)') : '');
    to.value = a.to;
    const helper = (game.player.helpers ?? []).length > 0;
    const fee = data.balance.trade;
    return el('tr', { class: 'trade-auto-row' }, el('td', { colspan: cols },
      el('div', { class: 'row' }, el('b', {}, '🤖 Automatyczna sprzedaż: '), 'zostaw ', keep, ` ${unitOf(r.item)}, nadwyżkę sprzedawaj `, to,
        btn('Zapisz', () => { game.dispatch({ type: 'setAutoSell', item: r.item, keep: Math.max(0, Math.floor(Number(keep.value))), to: to.value }); editAuto = null; sig = ''; }, 'btn-tiny btn-primary'),
        r.auto ? btn('Wyłącz', () => { game.dispatch({ type: 'setAutoSell', item: r.item, to: null }); editAuto = null; sig = ''; }, 'btn-tiny') : ''),
      el('div', { class: 'note' }, helper
        ? `Sprzedaje Twój pomocnik – bez prowizji (do skupu o ${fee.autoSellHour}:00).`
        : `Nie masz pomocnika – sprzedaje pośrednik: prowizja ${Math.round(fee.brokerFee * 100)}% od skupu, ${zl(fee.brokerMarketFee)} za dzień na targu.`)));
  }

  return {
    node,
    /** Odświeżenie – tylko gdy coś się zmieniło i gracz nie pisze w polu tabeli. */
    refresh({ state }) {
      const farm = game.player;
      const ctx = {
        canTrade: place !== 'market' || (isMarketOpen(state) && isUnlocked(data, farm, 'market')),
        forecast: place === 'market' && param(data, farm, 'marketForecast', 0) >= 1,
      };
      const rows = tradeRows(state, data, farm).filter((r) => place === 'skup' || r.market !== null);
      const s = JSON.stringify([cat, query, showAll, sort, open, editAuto, ctx, rows.map((r) => [r.have, r.onStall, priceOf(r), r.ownPrice, r.demandLeft, r.auto, r.history.length])]);
      if (s === sig) return;
      if (node.contains(document.activeElement) && document.activeElement.tagName !== 'BUTTON' && sig) return;
      sig = s;
      renderChips(rows);
      let list = rows.filter((r) => (cat === 'all' || r.cat === cat) && (showAll || query || r.have > 0 || r.onStall > 0 || r.auto || open === r.item));
      if (query) list = list.filter((r) => data.items[r.item].name.toLowerCase().includes(query));
      const key = sorters[sort.key];
      list.sort((a, b) => {
        const x = key(a);
        const y = key(b);
        return (typeof x === 'string' ? x.localeCompare(y, 'pl') : x - y) * sort.dir;
      });
      const headers = place === 'market'
        ? [head('name', 'Towar'), head('have', 'Mam'), head('price', 'Cena', 'Cena rynkowa'), head('trend', 'Trend', '14 dni'), el('th', {}, 'Moja cena'), el('th', {}, 'Ilość'), el('th', {}, ''), el('th', { title: 'Ile jeszcze dziś kupią' }, 'Popyt')]
        : [head('name', 'Towar'), head('have', 'Mam'), head('price', 'Skup', 'Cena w skupie'), head('trend', 'Trend', '14 dni na targu'), el('th', {}, 'Ilość'), el('th', {}, ''), el('th', { title: 'Automatyczna sprzedaż nadwyżek' }, 'Auto')];
      const body = [];
      for (const r of list) {
        body.push(rowNode(state, farm, r, ctx));
        if (open === r.item) body.push(chartRow(state, r, headers.length));
        if (editAuto === r.item) body.push(autoRow(r, headers.length));
      }
      table.replaceChildren(el('thead', {}, el('tr', {}, ...headers)), el('tbody', {}, ...body));
      if (!list.length) table.append(el('tbody', {}, el('tr', {}, el('td', { colspan: headers.length, class: 'note' }, showAll || query ? 'Nic nie pasuje.' : 'Nie masz nic do sprzedania w tej kategorii (zaznacz „wszystkie towary”, żeby zobaczyć ceny).'))));
      note.replaceChildren(place === 'market'
        ? 'Kupujący wybierają tańsze stragany (trochę wolą gospodarzy z dobrą reputacją). Sprzedaż ponad dzisiejszy popyt zbija cenę. Niesprzedany towar wraca po targu do magazynu, zwierzęta zostają w budynkach.'
        : 'Skup kupuje wszystko – zawsze i bez limitu, ale taniej niż targ. Kliknij nazwę towaru, żeby zobaczyć wykres ceny; ⚙️ – automatyczna sprzedaż nadwyżek.');
    },
  };
}
