// Okno targu (etap 5.1): status targu, tabela WSZYSTKICH towarów (stragan, własna cena, miniwykres 14 dni,
// duży wykres po kliknięciu, prognoza – umiejętność „Czytanie rynku”) i stragany sąsiadów.
// Ten sam komponent tabeli (trade.js) obsługuje skup w miasteczku.
import { el, setText } from '../dom.js';
import { section, lockNote } from '../windows.js';
import { zl } from '../texts.js';
import { tradeTable } from './trade.js';
import { marketPrice, isMarketOpen, nextMarketDay, isUnlocked, unlockHint, calendarOf, param, marketGoods, stallQty, stallAsk, stallTotal } from '../../sim/index.js';

export function marketPanel(game) {
  const lockedNote = el('div', { class: 'note warn' });
  const status = el('div', { class: 'market-status' });
  const table = tradeTable(game, { place: 'market' });
  const others = el('div', { class: 'stalls' });
  const body = el('div', {},
    lockedNote,
    status,
    table.node,
    section('👀 Stragany sąsiadów', others));

  return {
    kind: 'market',
    title: '🧺 Targ we wsi',
    className: 'market-window wide',
    body,
    refresh(ctx) {
      const { state, data, minute } = ctx;
      const farm = game.player;
      const unlocked = isUnlocked(data, farm, 'market');
      lockedNote.replaceChildren(unlocked ? '' : el('span', {}, 'Na targu możesz handlować ', lockNote(unlockHint(data, 'market')), '. Na razie możesz tylko popatrzeć.'));
      lockedNote.style.display = unlocked ? 'none' : '';
      const open = isMarketOpen(state);
      const cal = calendarOf(minute, data);
      const md = nextMarketDay(state, data);
      const mdCal = md ? calendarOf((md - 1) * data.balance.time.minutesPerDay, data) : null;
      const sold = marketGoods(data).reduce((s, it) => s + (state.market.items[it]?.soldToday ?? 0), 0);
      const forecast = param(data, farm, 'marketForecast', 0) >= 1;
      setText(status, open
        ? `Targ czynny! ${state.market.session.festival ? 'Festyn – tłumy kupujących. ' : ''}Do ${String(Math.floor(state.market.session.closeMinute / 60)).padStart(2, '0')}:00. Dziś sprzedano ${sold} szt. towarów.${cal.holiday ? ` ${cal.holiday.name} – jajka droższe!` : ''}`
        : `${md ? `Targ zamknięty. Najbliższy: ${md === cal.day ? 'dziś' : mdCal.weekdayName.toLowerCase()} od 6:00 (środy i soboty 6:00–13:00).` : 'Targ zamknięty.'} Ceny i trendy możesz oglądać zawsze${forecast ? ', 🔮 prognoza – w kolumnie ceny' : ''}.`);
      status.classList.toggle('open', open);
      table.refresh(ctx);
      // sąsiedzi: co mają na straganach (wszystkie towary)
      const sig = state.farms.map((f) => JSON.stringify(f.stall)).join('|') + Math.round(marketPrice(state, data, 'egg') * 100);
      if (others.dataset.sig !== sig) {
        others.dataset.sig = sig;
        others.replaceChildren(...state.farms.filter((f) => f.id !== farm.id).map((f) => {
          const goods = marketGoods(data).filter((it) => stallQty(f, it) > 0)
            .map((it) => `${data.items[it].icon} ${stallQty(f, it)} po ${zl(stallAsk(state, data, f, it))}`);
          return el('div', { class: 'stall-line' },
            el('span', { class: 'hen-dot', style: `background:${f.color}` }),
            el('b', {}, f.owner),
            el('span', {}, f.bankrupt ? ' – zbankrutował' : stallTotal(f) ? `: ${goods.join(' · ')}` : ': pusty stragan'));
        }));
      }
    },
  };
}
