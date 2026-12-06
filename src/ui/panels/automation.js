// Etap 5.1 (4a): sekcja „⚙️ Automatyka” w oknach budynków – sprzęt, który przejmuje codzienną czynność.
// Jedna lista dla miejsca (kurnik, obora, chlewik, króliki, ogródek, pole, pasieka): kupione ✓, do kupienia
// (cena, opłata dzienna), zablokowane (🔒 który szczebel drzewka). Zakup: game.dispatch({ type: 'buyDevice' }).
import { el } from '../dom.js';
import { section, btn, lockNote } from '../windows.js';
import { zl } from '../texts.js';
import { isUnlocked, unlockHint, devicesFor, hasDevice, findWorkPlace } from '../../sim/index.js';

/** placeId – id kurnika/budynku albo 'garden' | 'field' | 'apiary'. */
export function deviceSection(game, placeId) {
  const box = el('div', { class: 'devices' });
  const node = section('⚙️ Automatyka', box);
  let sig = '';
  return {
    node,
    refresh({ data }) {
      const farm = game.player;
      const place = findWorkPlace(data, farm, typeof placeId === 'function' ? placeId() : placeId);
      if (!place) {
        node.style.display = 'none';
        return;
      }
      const list = devicesFor(data, place.kind);
      const s = `${place.id}|${JSON.stringify(place.obj?.auto ?? farm.auto?.[place.id] ?? {})}|${Math.floor(farm.cash / 5)}|${list.map(([, d]) => isUnlocked(data, farm, d.unlock)).join()}`;
      node.style.display = list.length ? '' : 'none';
      if (s === sig) return;
      sig = s;
      box.replaceChildren(...list.map(([id, d]) => {
        const owned = hasDevice(farm, place.obj ?? place.id, id);
        const unlocked = isUnlocked(data, farm, d.unlock);
        const fee = d.fee ? ` · ${zl(d.fee)}/dzień` : '';
        return el('div', { class: `device-row ${owned ? 'owned' : ''}` },
          el('span', { class: 'device-icon' }, d.icon),
          el('div', { class: 'device-text' }, el('b', {}, d.name), el('span', { class: 'note' }, d.desc)),
          owned ? el('span', { class: 'note good' }, `✓ działa${fee}`)
            : !unlocked ? lockNote(unlockHint(data, d.unlock))
              : btn(`${zl(d.cost)}${fee}`, () => game.dispatch({ type: 'buyDevice', placeId: place.id, device: id }), `btn-small ${farm.cash >= d.cost ? 'btn-primary' : ''}`));
      }));
    },
  };
}
