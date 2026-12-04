// Okno cechy działki (etap 5): staw, łąka kwietna, stary sad, skraj lasu, zrujnowana stodoła.
// Ruina: koszt remontu i przycisk (repairRuin). Stary sad: przejście do okna sadu.
import { el } from '../dom.js';
import { section, btn } from '../windows.js';
import { zl } from '../texts.js';
import { featureInfo } from '../branchText.js';
import { ruinRepairPrice } from '../../sim/index.js';
import { repairRuin } from '../branchActions.js';

export function featurePanel(game, featureId) {
  const body = el('div');
  let sig = '';
  const cap = (s) => s.charAt(0).toUpperCase() + s.slice(1);
  const first = (game.player.features ?? []).find((f) => f.id === featureId);
  const info0 = featureInfo(game.data, first?.type);
  return {
    kind: `feature:${featureId}`,
    title: `${info0.icon} ${cap(info0.name)}`,
    className: 'feature-window branch-window',
    body,
    refresh({ data }) {
      const farm = game.player;
      const f = (farm.features ?? []).find((x) => x.id === featureId);
      const s = JSON.stringify([Boolean(f), Math.floor(farm.cash), (farm.trees ?? []).length]);
      if (s === sig) return;
      sig = s;
      if (!f) {
        body.replaceChildren(el('div', { class: 'note' }, 'Tego miejsca już nie ma (np. stodoła została wyremontowana).'));
        return;
      }
      const info = featureInfo(data, f.type);
      const parts = [el('p', {}, info.desc)];
      if (f.type === 'ruinedBarn') {
        const def = data.worldgen.features.defs.ruinedBarn;
        const price = ruinRepairPrice(data, f);
        const full = data.buildings[def.building]?.levels?.[0]?.cost ?? 0;
        const b = btn(`🔨 Wyremontuj (${zl(price)})`, () => { if (repairRuin(game, f.id).ok) game.windows.close(); }, 'btn-primary');
        b.disabled = farm.cash < price;
        parts.push(section('Remont', el('div', { class: 'note' }, `Remont kosztuje ${zl(price)} – nowa stodoła to ${zl(full)}. Po remoncie stoi tu zwykła stodoła na siano i słomę.`), el('div', { class: 'row buttons' }, b)));
      } else if (f.type === 'oldOrchard') {
        parts.push(el('div', { class: 'row buttons' }, btn('🍎 Otwórz sad', () => game.openOrchard(), 'btn-primary')));
      } else if (f.type === 'flowerMeadow' || f.type === 'forestEdge') {
        parts.push(el('div', { class: 'note' }, 'Pszczoły z twoich uli korzystają z tego miejsca same – wystarczy pasieka w pobliżu.'),
          el('div', { class: 'row buttons' }, btn('🐝 Pasieka', () => game.openApiary(), '')));
      }
      body.replaceChildren(...parts);
    },
  };
}
