// Rozwój gospodarstwa (etap 5, klawisz R albo 🌳 na pasku): gałęzie ze szczeblami.
// Każdy poziom gospodarza daje punkt rozwoju; szczebel kosztuje punkt + złotówki i odblokowuje funkcje.
import { el, setText } from '../dom.js';
import { btn } from '../windows.js';
import { zl } from '../texts.js';
import { canBuyRung, rungUnlockNames } from '../../sim/index.js';

/** Opis warunku szczebla po polsku (np. „łąka albo 10 kostek siana”). */
function requirementText(data, req) {
  if (req.rung) {
    for (const br of data.development.branches) {
      const r = br.rungs.find((x) => x.id === req.rung);
      if (r) return `${br.icon} ${br.name}: ${r.name}`;
    }
    return req.rung;
  }
  if (req.anyOf) return req.anyOf.map((q) => requirementText(data, q)).join(' albo ');
  if (req.item) return `${req.qty ?? 1} × ${data.items[req.item]?.name ?? req.item} w magazynie`;
  return '';
}

export function developmentPanel(game, { branch: focus = null } = {}) {
  const data = game.data;
  const points = el('b');
  const cash = el('b');
  const cards = [];
  const cols = data.development.branches.map((br) => {
    const rungs = br.rungs.map((r, i) => {
      const state = el('span', { class: 'rung-state' });
      const buy = btn('', () => {
        const res = game.dispatch({ type: 'buyRung', rungId: r.id });
        if (res.ok) game.toasts.show(`${br.icon} ${r.name} – odblokowane: ${rungUnlockNames(data, r.id).join(', ')}`, 'good', 4000);
      }, 'btn-small');
      const req = (r.requires ?? []).map((q) => requirementText(data, q)).join('; ');
      const card = el('div', { class: 'rung' },
        el('div', { class: 'rung-head' }, el('span', { class: 'rung-step' }, String(i + 1)), el('b', {}, r.name), state),
        el('div', { class: 'rung-desc' }, r.desc),
        req ? el('div', { class: 'note rung-req' }, `Warunek: ${req}`) : null,
        el('div', { class: 'note rung-unlocks' }, '🔓 ', rungUnlockNames(data, r.id).join(', ')),
        buy);
      cards.push({ r, card, buy, state });
      return card;
    });
    const col = el('div', { class: 'dev-col', style: `--branch:${br.color}` },
      el('h3', {}, `${br.icon} ${br.name}`), ...rungs);
    if (br.id === focus) col.classList.add('focus');
    return col;
  });
  const body = el('div', { class: 'development' },
    el('p', { class: 'skills-points' }, 'Punkty rozwoju: ', points, ' · gotówka: ', cash,
      el('span', { class: 'note' }, ' – każdy nowy poziom gospodarza daje 1 punkt. Gałęzie rozwijasz w dowolnej kolejności, szczeble w gałęzi – po kolei.')),
    el('div', { class: 'dev-cols' }, ...cols),
    el('div', { class: 'row buttons center' }, btn('⭐ Umiejętności gospodarza (K)', () => game.openSkills())));
  return {
    kind: 'development',
    title: '🌳 Rozwój gospodarstwa',
    className: 'development-window',
    body,
    refresh() {
      const farm = game.player;
      setText(points, farm.development.points);
      setText(cash, zl(farm.cash));
      for (const { r, card, buy, state } of cards) {
        const owned = farm.development.owned.includes(r.id);
        const can = canBuyRung(data, farm, r.id);
        const waiting = !owned && !can.ok && ['noDevPoints', 'notEnoughCash', 'rungRequires'].includes(can.reason);
        card.className = `rung ${owned ? 'owned' : can.ok ? 'available' : waiting ? 'waiting' : 'locked'}`;
        setText(state, owned ? '✔' : '');
        buy.style.display = owned ? 'none' : '';
        buy.disabled = !can.ok;
        setText(buy, can.ok || waiting ? `Rozwiń: 1 pkt${r.cash ? ` + ${zl(r.cash)}` : ''}` : '🔒 najpierw poprzedni szczebel');
      }
    },
  };
}
