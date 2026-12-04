// Okno targu: cena, trend, wykres 14 dni (z prognozą – umiejętność „Czytanie rynku”),
// stragan gracza (własna cena, wystawianie jajek) i stragany sąsiadów.
import { el, setText } from '../dom.js';
import { section, btn, lockNote } from '../windows.js';
import { zl, nEggs } from '../texts.js';
import { itemLabel, unitOf, qtyButton } from '../farmText.js';
import { marketPrice, isMarketOpen, nextMarketDay, forecastPrice, stallAsk, isUnlocked, unlockLevel, unlockHint, calendarOf, param, getPrice } from '../../sim/index.js';

function drawChart(canvas, history, today, forecast) {
  const dpr = Math.min(2, window.devicePixelRatio || 1);
  const W = canvas.clientWidth || 400;
  const H = 130;
  canvas.width = W * dpr;
  canvas.height = H * dpr;
  const ctx = canvas.getContext('2d');
  ctx.scale(dpr, dpr);
  ctx.clearRect(0, 0, W, H);
  const pts = [...history.map((h) => ({ day: h.day, price: h.price, sold: h.sold })), { day: today.day, price: today.price, today: true }];
  if (forecast) pts.push({ day: forecast.day, price: forecast.price, forecast: true });
  const prices = pts.map((p) => p.price);
  const min = Math.min(...prices) * 0.9;
  const max = Math.max(...prices) * 1.08;
  const pad = { l: 38, r: 10, t: 10, b: 22 };
  const d0 = pts[0].day;
  const d1 = Math.max(pts.at(-1).day, d0 + 1);
  const X = (d) => pad.l + ((d - d0) / (d1 - d0)) * (W - pad.l - pad.r);
  const Y = (p) => pad.t + (1 - (p - min) / (max - min || 1)) * (H - pad.t - pad.b);
  ctx.strokeStyle = '#e4d2ae';
  ctx.fillStyle = '#7a5e48';
  ctx.font = '11px Nunito, sans-serif';
  ctx.lineWidth = 1;
  for (let i = 0; i <= 3; i++) {
    const p = min + ((max - min) * i) / 3;
    ctx.beginPath();
    ctx.moveTo(pad.l, Y(p));
    ctx.lineTo(W - pad.r, Y(p));
    ctx.stroke();
    ctx.fillText(p.toFixed(2), 4, Y(p) + 4);
  }
  // słupki: dni targowe (sprzedane jajka)
  for (const p of pts) {
    if (p.sold) {
      ctx.fillStyle = 'rgba(106,168,78,0.25)';
      ctx.fillRect(X(p.day) - 5, H - pad.b - 14, 10, 14);
    }
  }
  const real = pts.filter((p) => !p.forecast);
  ctx.strokeStyle = '#a0602e';
  ctx.lineWidth = 2.5;
  ctx.beginPath();
  real.forEach((p, i) => (i ? ctx.lineTo(X(p.day), Y(p.price)) : ctx.moveTo(X(p.day), Y(p.price))));
  ctx.stroke();
  if (forecast) {
    ctx.setLineDash([5, 4]);
    ctx.strokeStyle = '#5b88b5';
    ctx.beginPath();
    ctx.moveTo(X(today.day), Y(today.price));
    ctx.lineTo(X(forecast.day), Y(forecast.price));
    ctx.stroke();
    ctx.setLineDash([]);
  }
  for (const p of pts) {
    ctx.fillStyle = p.forecast ? '#5b88b5' : p.today ? '#c0573f' : '#a0602e';
    ctx.beginPath();
    ctx.arc(X(p.day), Y(p.price), p.today || p.forecast ? 4.5 : 3, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.fillStyle = '#7a5e48';
  ctx.fillText(`dzień ${d0}`, pad.l, H - 6);
  ctx.textAlign = 'right';
  ctx.fillText(forecast ? `prognoza: dzień ${forecast.day}` : `dziś: dzień ${today.day}`, W - pad.r, H - 6);
  ctx.textAlign = 'left';
}

export function marketPanel(game) {
  const lockedNote = el('div', { class: 'note warn' });
  const status = el('div', { class: 'market-status' });
  const price = el('div', { class: 'big-price' });
  const trend = el('span', { class: 'trend' });
  const canvas = el('canvas', { class: 'chart' });
  const forecastNote = el('div', { class: 'note' });
  const stallInfo = el('div');
  const priceInput = el('input', { type: 'number', step: '0.05', min: '0.05', class: 'price-input' });
  const useMarket = el('input', { type: 'checkbox', id: 'useMarketPrice' });
  const applyPrice = () => {
    const v = useMarket.checked ? null : Number(priceInput.value);
    game.dispatch({ type: 'marketSetPrice', price: v });
  };
  priceInput.addEventListener('change', applyPrice);
  useMarket.addEventListener('change', () => {
    priceInput.disabled = useMarket.checked;
    applyPrice();
  });
  const nudge = (d) => {
    useMarket.checked = false;
    priceInput.disabled = false;
    priceInput.value = Math.max(0.05, Number(priceInput.value) + d).toFixed(2);
    applyPrice();
  };
  const list5 = btn('Wystaw 5', () => game.listEggs(5));
  const list10 = btn('Wystaw 10', () => game.listEggs(10));
  const listAll = btn('Wystaw wszystkie', () => game.listEggs(game.player.inventory.egg), 'btn-primary');
  const withdraw = btn('Zabierz ze straganu', () => game.dispatch({ type: 'marketWithdraw' }));
  const others = el('ul', { class: 'stalls' });
  const produce = el('div');
  const priceRow = el('div', { class: 'row price-row' },
    el('label', {}, 'Twoja cena za jajko: '),
    btn('−', () => nudge(-0.05), 'btn-tiny'), priceInput, btn('+', () => nudge(0.05), 'btn-tiny'),
    el('label', { class: 'check' }, useMarket, ' cena rynkowa'));
  let chartSig = '';

  const body = el('div', {},
    lockedNote,
    status,
    section('📈 Cena jajek', el('div', { class: 'row' }, price, trend), canvas, forecastNote),
    section('🧺 Twój stragan', stallInfo, priceRow, el('div', { class: 'row buttons' }, list5, list10, listAll, withdraw),
      el('p', { class: 'note' }, 'Kupujący wybierają tańsze stragany (trochę wolą gospodarzy z dobrą reputacją). Sprzedaż ponad dzisiejszy popyt zbija cenę, a mocne zaniżanie psuje reputację.')),
    section('🥔 Warzywa i dynie', produce),
    section('👀 Stragany sąsiadów', others),
  );

  return {
    kind: 'market',
    title: '🧺 Targ we wsi',
    className: 'market-window',
    body,
    onOpen() {
      const f = game.player;
      useMarket.checked = f.stall.price === null;
      priceInput.disabled = useMarket.checked;
      priceInput.value = stallAsk(game.sim.state, game.data, f).toFixed(2);
    },
    refresh({ state, data, minute }) {
      const farm = game.player;
      const unlocked = isUnlocked(data, farm, 'market');
      lockedNote.replaceChildren(unlocked ? '' : el('span', {}, 'Na targu możesz handlować ', lockNote(unlockHint(data, 'market')), '. Na razie możesz tylko popatrzeć.'));
      lockedNote.style.display = unlocked ? 'none' : '';
      const open = isMarketOpen(state);
      const cal = calendarOf(minute, data);
      const md = nextMarketDay(state, data);
      const mdCal = md ? calendarOf((md - 1) * data.balance.time.minutesPerDay, data) : null;
      setText(status, open ? `Targ czynny! ${state.market.session.festival ? 'Festyn – tłumy kupujących. ' : ''}Do ${String(Math.floor(state.market.session.closeMinute / 60)).padStart(2, '0')}:00. Dziś sprzedano ${nEggs(state.market.items.egg.soldToday)}.` : md ? `Targ zamknięty. Najbliższy: ${md === cal.day ? 'dziś' : mdCal.weekdayName.toLowerCase()} od 6:00 (czynny w środy i soboty 6:00–13:00).` : 'Targ zamknięty.');
      status.classList.toggle('open', open);
      const P = marketPrice(state, data, 'egg');
      const mine = getPrice(state, data, 'market', 'egg', farm.id);
      setText(price, `${zl(P)} / szt.` + (mine !== P ? ` (dla ciebie ${zl(mine)})` : ''));
      const hist = state.market.items.egg.history;
      const prev = hist.at(-1)?.price ?? P;
      const diff = P - prev;
      setText(trend, Math.abs(diff) < 0.01 ? '→ bez zmian' : diff > 0 ? `▲ +${zl(diff)}` : `▼ ${zl(diff)}`);
      trend.className = `trend ${diff > 0.01 ? 'up' : diff < -0.01 ? 'down' : ''}`;
      const showForecast = param(data, farm, 'marketForecast', 0) >= 1;
      const fc = showForecast ? forecastPrice(state, data, 'egg') : null;
      const sig = `${hist.length}|${hist.at(-1)?.day}|${P}|${fc?.price}`;
      if (sig !== chartSig && canvas.isConnected) {
        chartSig = sig;
        drawChart(canvas, hist, { day: cal.day, price: P }, fc && fc.day > cal.day ? fc : null);
      }
      setText(forecastNote, fc ? `🔮 Prognoza na ${fc.day === cal.day ? 'dziś' : `dzień ${fc.day}`}: ok. ${zl(fc.price)}.` : `Prognozę pokaże umiejętność „Czytanie rynku” (drzewko Kupca). ${cal.holiday ? `Dziś ${cal.holiday.name} – jajka droższe!` : ''}`);
      // stragan gracza
      setText(stallInfo, `Na straganie: ${nEggs(farm.stall.egg)}, w spiżarni: ${nEggs(farm.inventory.egg)}. Cena: ${zl(stallAsk(state, data, farm))}${farm.stall.price === null ? ' (rynkowa)' : ''}.`);
      const canList = unlocked && open;
      list5.disabled = !canList || farm.inventory.egg < 5;
      list10.disabled = !canList || farm.inventory.egg < 10;
      listAll.disabled = !canList || farm.inventory.egg < 1;
      withdraw.disabled = farm.stall.egg <= 0;
      priceRow.classList.toggle('disabled', !unlocked);
      if (document.activeElement !== priceInput && farm.stall.price === null) priceInput.value = P.toFixed(2);
      // warzywa: sprzedaż od ręki po cenie targowej (ponad popyt cena spada)
      const psig = data.balance.market.produce.map((it) => `${farm.inventory[it]}|${state.market.items[it]?.soldToday}|${marketPrice(state, data, it)}`).join() + open;
      if (produce.dataset.sig !== psig) {
        produce.dataset.sig = psig;
        produce.replaceChildren(...data.balance.market.produce.map((it) => {
          const m = state.market.items[it];
          const have = Math.floor(farm.inventory[it] ?? 0);
          const room = m ? Math.max(0, Math.ceil(m.demandToday - m.soldToday)) : 0;
          return el('div', { class: 'upgrade-row' },
            el('div', { class: 'upgrade-text' }, el('b', {}, itemLabel(data, it)), el('div', { class: 'note' }, `${zl(marketPrice(state, data, it))}/${unitOf(it)} · masz ${have} · dziś kupujący wezmą jeszcze ok. ${room}`)),
            canList ? qtyButton('Sprzedaj', have, (n) => game.dispatch({ type: 'sell', item: it, qty: Math.min(n, have), place: 'market' }), { value: Math.min(have, Math.max(1, room)) }) : el('span', { class: 'note' }, 'targ zamknięty'));
        }), el('p', { class: 'note' }, 'Najcięższą dynię warto zostawić na dożynki – jest konkurs!'));
      }
      // sąsiedzi
      const sig2 = state.farms.map((f) => `${f.stall.egg}|${f.stall.price}`).join(',') + P;
      if (others.dataset.sig !== sig2) {
        others.dataset.sig = sig2;
        others.replaceChildren(...state.farms.filter((f) => f.id !== farm.id).map((f) => el('li', {},
          el('span', { class: 'hen-dot', style: `background:${f.color}` }),
          el('b', {}, f.owner),
          el('span', {}, f.bankrupt ? ' – zbankrutował' : f.stall.egg ? `: ${nEggs(f.stall.egg)} po ${zl(stallAsk(state, data, f))}` : ': pusty stragan'))));
      }
    },
  };
}
