// Tablica ogłoszeń: ranking gospodarstw (majątek), kury, udział w targu w tym tygodniu, wieści i plotki.
import { el } from '../dom.js';
import { section } from '../windows.js';
import { zl } from '../texts.js';
import { ranking } from '../../sim/index.js';

export function boardPanel(game) {
  const table = el('table', { class: 'ranking' });
  const news = el('ul', { class: 'news' });
  const gossip = el('div', { class: 'gossip' });
  const rankBox = section('🏆 Ranking gospodarstw', table, el('p', { class: 'note' }, 'Majątek = gotówka + zwierzęta + budynki + zapasy. Udział w targu liczony od poniedziałku.'));
  // piaskownica (etap 5): bez rankingu – tylko plotki i wieści
  if (game.sim.state.mode?.type === 'sandbox') rankBox.style.display = 'none';
  const body = el('div', {},
    rankBox,
    section('🗣️ Plotki od Krysi', gossip),
    section('📰 Co słychać we wsi', news));
  let sig = '';
  return {
    kind: 'board',
    title: '📋 Tablica ogłoszeń',
    className: 'board-window',
    body,
    refresh({ state, data }) {
      const rows = ranking(state, data);
      const s = JSON.stringify(rows.map((r) => [r.wealth, r.hens, r.marketShare, r.farm.level, r.breeds])) + state.events.log.length + (state.gossip?.day ?? 0);
      if (s === sig) return;
      sig = s;
      table.replaceChildren(
        el('tr', {}, el('th', {}, '#'), el('th', {}, 'Gospodarstwo'), el('th', {}, 'Majątek'), el('th', {}, 'Kury'), el('th', {}, 'Poz.'), el('th', {}, 'Rasy'), el('th', {}, 'Targ (tydz.)')),
        ...rows.map((r) => el('tr', { class: r.farm.ownerType === 'player' ? 'me' : '' },
          el('td', {}, r.position === 1 ? '🥇' : r.position === 2 ? '🥈' : '🥉'),
          el('td', {}, el('span', { class: 'hen-dot', style: `background:${r.farm.color}` }), ` ${r.farm.ownerType === 'player' ? 'Ty' : r.farm.owner}${r.farm.bankrupt ? ' ☠️' : ''}`),
          el('td', {}, zl(r.wealth)),
          el('td', {}, r.hens),
          el('td', {}, r.farm.level),
          el('td', { title: 'Rasy w Księdze kur' }, `📖 ${r.breeds ?? 0}`),
          el('td', {}, `${Math.round(r.marketShare * 100)}%`))),
      );
      const lines = state.gossip?.lines ?? [];
      gossip.textContent = lines.length ? lines.map((l) => `„${l}”`).join(' ') : 'Krysia jeszcze nic nie słyszała.';
      const log = [...state.events.log].reverse().slice(0, 8);
      news.replaceChildren(...(log.length ? log.map((l) => el('li', {}, el('b', {}, `Dzień ${l.day}: `), l.text)) : [el('li', {}, 'Spokojnie jak to na wsi.')]));
    },
  };
}
