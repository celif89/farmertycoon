// Okno działki: powierzchnia, teren, cena; zakup albo licytacja (oferty sąsiadów widać na bieżąco).
import { el, setText } from '../dom.js';
import { section, btn, lockNote } from '../windows.js';
import { zl } from '../texts.js';
import { plotDef, plotArea, plotPrice, plotOwner, auctionMinBid, isUnlocked, unlockLevel, unlockHint, calendarOf } from '../../sim/index.js';

export function plotPanel(plotId, game) {
  const info = el('div');
  const status = el('div');
  const buyBtn = btn('', () => game.dispatch({ type: 'buyPlot', plotId }), 'btn-primary');
  const bidInput = el('input', { type: 'number', min: 1, step: 5, class: 'bid-input' });
  const bidBtn = btn('🔨 Licytuję', () => game.dispatch({ type: 'placeBid', plotId, amount: Number(bidInput.value) }), 'btn-primary');
  const bidRow = el('div', { class: 'row buttons' }, bidInput, bidBtn);
  const bids = el('ul', { class: 'news' });
  const lock = el('div');
  const body = el('div', {}, info, section('', status, lock, el('div', { class: 'row buttons' }, buyBtn), bidRow, bids),
    el('p', { class: 'note' }, 'Na kupionej działce postawisz kolejne kurniki (Budowa, B). W przyszłości także oborę i pole.'));
  let lastMin = 0;
  return {
    kind: `plot:${plotId}`,
    title: `🗺️ ${plotDef(game.data, plotId).name}`,
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const p = plotDef(data, plotId);
      const owner = plotOwner(state, plotId);
      setText(info, `${Math.round(plotArea(data, plotId))} m² · ${p.terrain ?? 'siedlisko'}${p.roadside ? ' · przy drodze (droższa)' : ''}`);
      const a = state.land.auction?.plotId === plotId ? state.land.auction : null;
      const unlocked = isUnlocked(data, farm, 'land');
      lock.replaceChildren(unlocked ? '' : lockNote(unlockHint(data, 'land')));
      if (owner) {
        const f = state.farms.find((x) => x.id === owner);
        setText(status, owner === farm.id ? '✅ To twoja działka.' : `Właściciel: ${f?.owner ?? '?'}.`);
        buyBtn.style.display = 'none';
        bidRow.style.display = 'none';
        bids.replaceChildren();
        return;
      }
      if (a) {
        const end = calendarOf(a.endsAt, data);
        const min = auctionMinBid(state, data);
        setText(status, `🔨 Licytacja! Koniec: ${end.weekdayName.toLowerCase()} (dzień ${end.day}) o ${data.balance.land.auctionHour}:00. Cena wywoławcza ok. ${zl(min)}. Wygrywa najwyższa oferta – pieniądze pobierane są dopiero na koniec.`);
        buyBtn.style.display = 'none';
        bidRow.style.display = '';
        if (lastMin !== min || !bidInput.value || Number(bidInput.value) < min) bidInput.value = String(min);
        lastMin = min;
        bidBtn.disabled = !unlocked || farm.cash < min;
        const sorted = Object.entries(a.bids).sort((x, y) => y[1] - x[1]);
        bids.replaceChildren(...(sorted.length ? sorted.map(([fid, v]) => el('li', { class: fid === farm.id ? 'me' : '' }, `${fid === farm.id ? 'Ty' : state.farms.find((x) => x.id === fid)?.owner}: ${zl(v)}`)) : [el('li', {}, 'Na razie nikt nie licytował.')]));
      } else {
        const price = plotPrice(data, plotId);
        setText(status, `Na sprzedaż za ${zl(price)}.`);
        buyBtn.style.display = '';
        setText(buyBtn, `Kup działkę (${zl(price)})`);
        buyBtn.disabled = !unlocked || farm.cash < price;
        bidRow.style.display = 'none';
        bids.replaceChildren();
      }
    },
  };
}
