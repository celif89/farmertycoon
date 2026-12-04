// Budowa: kurniki (rozbudowa, nowy kurnik stawiany na siatce z podglądem), budynki gospodarskie (etap 4) i działki.
import { el, setText } from '../dom.js';
import { section, btn, lockNote, tabs } from '../windows.js';
import { zl } from '../texts.js';
import { coopLevelDef, buildPrice, isUnlocked, unlockLevel, unlockHint, coopOccupancy, farmPlots, plotDef, plotArea, plotsForSale, plotPrice } from '../../sim/index.js';

const FARM_KINDS = ['cowshed', 'pigsty', 'barn', 'granary', 'cellar'];

export function buildPanel(game) {
  const list = el('div');
  const newInfo = el('div');
  const newBtn = btn('📐 Postaw nowy kurnik', () => game.enterBuildMode(), 'btn-primary');
  const plotsList = el('div');
  const saleList = el('div');
  const farmList = el('div');
  const t = tabs([
    { id: 'coops', label: '🏚️ Kurniki', body: el('div', {}, list, section('➕ Nowy kurnik', newInfo, el('div', { class: 'row buttons' }, newBtn))) },
    { id: 'farm', label: '🐄 Gospodarstwo', body: farmList },
    { id: 'plots', label: '🗺️ Działki', body: el('div', {}, section('Twoje działki', plotsList), section('Na sprzedaż', saleList)) },
  ]);
  let sig = '';
  return {
    kind: 'build',
    title: '🔨 Budowa',
    body: t.node,
    refresh({ state, data }) {
      const farm = game.player;
      const s = JSON.stringify(farm.coops.map((c) => [c.level, c.insulated, coopOccupancy(farm, c.id)])) + Math.floor(farm.cash) + farm.level + JSON.stringify(state.land.owners) + (state.land.auction?.plotId ?? '') + JSON.stringify(farm.buildings);
      if (s === sig) return;
      sig = s;
      list.replaceChildren(...farm.coops.map((c, i) => {
        const lvl = coopLevelDef(data, c);
        const next = data.buildings.coop.levels[c.level];
        const price = next ? buildPrice(data, farm, next.cost) : 0;
        const ok = next && isUnlocked(data, farm, next.unlock);
        const up = btn(next ? `Rozbuduj (${zl(price)})` : 'Maks. poziom', () => game.dispatch({ type: 'upgradeCoop', coopId: c.id }), 'btn-small btn-primary');
        up.disabled = !ok || farm.cash < price;
        return el('div', { class: 'upgrade-row' },
          el('div', { class: 'upgrade-text' }, el('b', {}, `Kurnik ${i + 1}: ${lvl.name}`), el('div', { class: 'note' }, `${coopOccupancy(farm, c.id)}/${lvl.capacity} kur${c.insulated ? ' · ocieplony' : ''}`), next && !ok ? lockNote(unlockHint(data, next.unlock)) : null),
          el('div', { class: 'col' }, up, btn('👀 Pokaż', () => { game.windows.close(); game.view.focusOn(c.id, 22); }, 'btn-small')));
      }));
      const price = buildPrice(data, farm, data.buildings.coop.buildCost);
      const ok = isUnlocked(data, farm, data.buildings.coop.unlock);
      newInfo.replaceChildren(el('span', {}, `Mały kurnik: ${zl(price)}. Wybierasz miejsce na swojej działce – zielony podgląd = można stawiać, R obraca, Esc anuluje. `), ok ? '' : lockNote(unlockHint(data, data.buildings.coop.unlock)));
      newBtn.disabled = !ok || farm.cash < price;

      // etap 4: obora, chlewik, stodoła, spichlerz, piwniczka – stawiane na siatce jak kurnik
      farmList.replaceChildren(
        el('p', { class: 'note' }, 'Budynki stawiasz na swojej działce (podgląd: zielony = można, R – obrót, Esc – anuluj). Obora i chlewik mają przy sobie wybieg.'),
        ...FARM_KINDS.map((kind) => {
          const def = data.buildings[kind];
          const lvl = def.levels[0];
          const price = buildPrice(data, farm, lvl.cost);
          const ok = isUnlocked(data, farm, lvl.unlock);
          const own = farm.buildings.filter((b) => b.type === kind);
          const b = btn(`📐 Postaw (${zl(price)})`, () => game.enterBuildMode(kind), 'btn-small btn-primary');
          b.disabled = !ok || farm.cash < price;
          const what = kind === 'cowshed' || kind === 'pigsty' ? `${lvl.capacity} miejsc` : `pojemność ${lvl.capacity}`;
          return el('div', { class: 'upgrade-row' },
            el('div', { class: 'upgrade-text' }, el('b', {}, `${def.icon} ${def.name}`), el('div', { class: 'note' }, `${lvl.name}: ${what}${own.length ? ` · masz: ${own.length}` : ''}`), ok ? '' : lockNote(unlockHint(data, lvl.unlock))),
            el('div', { class: 'col' }, b, ...own.map((x) => btn('Otwórz', () => game.openBuilding(x.id), 'btn-tiny'))));
        }));

      const mine = farmPlots(state, farm);
      plotsList.replaceChildren(...mine.map((id) => {
        const p = plotDef(data, id);
        return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, el('b', {}, p.name), el('div', { class: 'note' }, `${Math.round(plotArea(data, id))} m²${p.home ? ' · siedlisko' : ''}`)), btn('👀', () => { game.windows.close(); game.view.focusOn(`plot:${id}`, 50); }, 'btn-small'));
      }));
      const landOk = isUnlocked(data, farm, 'land');
      const sale = plotsForSale(state, data);
      saleList.replaceChildren(
        landOk ? null : lockNote(unlockHint(data, 'land')),
        ...(sale.length ? sale.map((id) => {
          const p = plotDef(data, id);
          const auction = state.land.auction?.plotId === id;
          return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, el('b', {}, `${auction ? '🔨 ' : ''}${p.name}`), el('div', { class: 'note' }, `${Math.round(plotArea(data, id))} m², ${p.terrain}${p.roadside ? ', przy drodze' : ''} – ${auction ? 'licytacja!' : zl(plotPrice(data, id))}`)),
            btn('Szczegóły', () => game.openPlot(id), 'btn-small'));
        }) : [el('div', { class: 'note' }, 'Wszystkie działki mają już właścicieli.')]));
    },
  };
}
