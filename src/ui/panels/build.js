// Budowa: rozbudowa kurników i stawianie drugiego kurnika (wybór miejsca na działce z podglądem).
import { el, setText } from '../dom.js';
import { section, btn, lockNote } from '../windows.js';
import { zl } from '../texts.js';
import { coopLevelDef, buildPrice, isUnlocked, unlockLevel, coopOccupancy } from '../../sim/index.js';

export function buildPanel(game) {
  const list = el('div');
  const newInfo = el('div');
  const newBtn = btn('📐 Wybierz miejsce na działce', () => game.enterBuildMode(), 'btn-primary');
  const body = el('div', {},
    section('🏚️ Twoje kurniki', list),
    section('➕ Nowy kurnik', newInfo, el('div', { class: 'row buttons' }, newBtn)));
  let sig = '';
  return {
    kind: 'build',
    title: '🔨 Budowa i rozbudowa',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const s = JSON.stringify(farm.coops.map((c) => [c.level, c.insulated, coopOccupancy(farm, c.id)])) + Math.floor(farm.cash) + farm.level;
      if (s !== sig) {
        sig = s;
        list.replaceChildren(...farm.coops.map((c, i) => {
          const lvl = coopLevelDef(data, c);
          const next = data.buildings.coop.levels[c.level];
          const price = next ? buildPrice(data, farm, next.cost) : 0;
          const ok = next && isUnlocked(data, farm, next.unlock);
          const up = btn(next ? `Rozbuduj do poz. ${c.level + 1} (${zl(price)})` : 'Maksymalny poziom', () => game.dispatch({ type: 'upgradeCoop', coopId: c.id }), 'btn-primary');
          up.disabled = !ok || farm.cash < price;
          return el('div', { class: 'upgrade-row' },
            el('div', { class: 'upgrade-text' }, el('b', {}, `Kurnik ${i + 1}: ${lvl.name}`), el('div', { class: 'note' }, `${coopOccupancy(farm, c.id)}/${lvl.capacity} miejsc${c.insulated ? ' · ocieplony' : ''}`), next && !ok ? lockNote(unlockLevel(data, next.unlock)) : null),
            el('div', { class: 'col' }, up, btn('👀 Pokaż', () => { game.windows.close(); game.view.focusOn(c.id, 22); })));
        }));
      }
      const plot = data.map.plots[farm.plotId];
      const free = plot.slots.filter((s) => !farm.coops.some((c) => c.slotId === s.id)).length;
      const price = buildPrice(data, farm, data.buildings.coop.newCoopCost);
      const ok = isUnlocked(data, farm, data.buildings.coop.newCoopUnlock);
      newInfo.replaceChildren(el('span', {}, free ? `Na działce jest ${free === 1 ? '1 wolne miejsce' : `${free} wolne miejsca`}. Nowy mały kurnik: ${zl(price)}. ` : 'Na działce nie ma już miejsca na kolejny kurnik. '), ok ? '' : lockNote(unlockLevel(data, data.buildings.coop.newCoopUnlock)));
      newBtn.disabled = !ok || !free || farm.cash < price;
      setText(newBtn, '📐 Wybierz miejsce na działce');
    },
  };
}
