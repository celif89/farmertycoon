// Budowa: kurniki (rozbudowa, nowy kurnik stawiany na siatce z podglądem), budynki gospodarskie (etap 4) i działki.
import { el, setText } from '../dom.js';
import { section, btn, lockNote, tabs } from '../windows.js';
import { zl } from '../texts.js';
import { coopLevelDef, buildPrice, isUnlocked, unlockLevel, unlockHint, coopOccupancy, farmPlots, plotDef, plotArea, plotsForSale, plotPrice, gardenBedCount, gardenBedLimit, findGardenSpot } from '../../sim/index.js';

const FARM_KINDS = ['cowshed', 'pigsty', 'barn', 'granary', 'cellar'];
// etap 5: małe budynki gałęzi (ogródek, króliki, świnka, pasieka, stoisko)
const BRANCH_KINDS = ['hutch', 'pigPen', 'hive', 'beePavilion', 'greenhouse', 'roadStand'];
const BRANCH_NOTES = {
  hutch: (l) => `${l.capacity} królików`,
  pigPen: (l) => `${l.capacity} świnki na resztkach od sąsiadów`,
  hive: () => 'jeden ul (rodzinę pszczół kupisz w oknie pasieki)',
  beePavilion: (l, d) => `${d.colonies} rodzin pod jednym dachem, cieplej zimą`,
  greenhouse: (l) => `${l.beds.length} grządki pod folią – sieje się o każdej porze`,
  roadStand: (l) => `${l.slots} miejsca na ladzie – przechodnie kupują sami`,
};

export function buildPanel(game) {
  const list = el('div');
  const newInfo = el('div');
  const newBtn = btn('📐 Postaw nowy kurnik', () => game.enterBuildMode(), 'btn-primary');
  const plotsList = el('div');
  const saleList = el('div');
  const farmList = el('div');
  const branchList = el('div');
  const t = tabs([
    { id: 'coops', label: '🏚️ Kurniki', body: el('div', {}, list, section('➕ Nowy kurnik', newInfo, el('div', { class: 'row buttons' }, newBtn))) },
    { id: 'farm', label: '🐄 Gospodarstwo', body: farmList },
    { id: 'branches', label: '🌱 Zagroda i ogród', body: branchList },
    { id: 'plots', label: '🗺️ Działki', body: el('div', {}, section('Twoje działki', plotsList), section('Na sprzedaż', saleList)) },
  ]);
  let sig = '';
  return {
    kind: 'build',
    title: '🔨 Budowa',
    className: 'build-window',
    body: t.node,
    refresh({ state, data }) {
      const farm = game.player;
      const s = JSON.stringify(farm.coops.map((c) => [c.level, c.insulated, coopOccupancy(farm, c.id)])) + Math.floor(farm.cash) + farm.level + JSON.stringify(state.land.owners) + (state.land.auction?.plotId ?? '') + JSON.stringify(farm.buildings) + JSON.stringify([farm.development?.owned, (farm.beds ?? []).length, (farm.trees ?? []).length]);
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

      renderBranches(state, data, farm);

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

  /** Etap 5: grządka, drzewko i małe budynki gałęzi. Zamknięte zebrane w jednej linijce. */
  function renderBranches(state, data, farm) {
    const rows = [];
    const locked = [];
    // grządka w ogródku – miejsce wybiera się samo (przy domu albo na działce)
    const G = data.crops.garden;
    if (isUnlocked(data, farm, 'garden')) {
      const count = gardenBedCount(farm);
      const limit = gardenBedLimit(data, farm);
      const b = btn(`➕ Wytycz (${zl(G.markCost)})`, () => {
        const spot = findGardenSpot(game.sim.state, data, farm);
        if (!spot) return game.toasts.show('⚠️ Brak wolnego miejsca na grządkę.', 'error');
        const r = game.dispatch({ type: 'buildBed', ...spot, garden: true });
        if (r.ok) game.toasts.show('🥕 Nowa grządka wytyczona. Przekop ją i posiej!', 'good');
      }, 'btn-small btn-primary');
      b.disabled = count >= limit || farm.cash < G.markCost;
      rows.push(el('div', { class: 'upgrade-row' },
        el('div', { class: 'upgrade-text' }, el('b', {}, '🥕 Grządka'), el('div', { class: 'note' }, `${G.size}×${G.size} m przy domu · masz ${count}/${limit}`)),
        el('div', { class: 'col' }, b, btn('Ogródek', () => game.openGarden(), 'btn-tiny'))));
    } else locked.push(`🥕 grządki (${unlockHint(data, 'garden')})`);
    // drzewka – sadzi się w oknie sadu (wiosną i jesienią)
    if (isUnlocked(data, farm, 'orchard')) {
      const cheapest = Math.min(...Object.values(data.orchard.kinds).map((k) => k.sapling));
      rows.push(el('div', { class: 'upgrade-row' },
        el('div', { class: 'upgrade-text' }, el('b', {}, '🌳 Drzewko'), el('div', { class: 'note' }, `od ${zl(cheapest)} · sadzi się wiosną i jesienią · masz drzew: ${(farm.trees ?? []).length}`)),
        btn('🌱 Wybierz…', () => game.openOrchard(), 'btn-small btn-primary')));
    } else locked.push(`🌳 drzewka (${unlockHint(data, 'orchard')})`);
    for (const kind of BRANCH_KINDS) {
      const def = data.buildings[kind];
      const lvl = def.levels[0];
      const ok = isUnlocked(data, farm, lvl.unlock ?? def.unlock);
      if (!ok) {
        locked.push(`${def.icon} ${def.name.toLowerCase()} (${unlockHint(data, lvl.unlock ?? def.unlock)})`);
        continue;
      }
      const price = buildPrice(data, farm, lvl.cost);
      const own = farm.buildings.filter((b) => b.type === kind);
      const b = btn(`📐 Postaw (${zl(price)})`, () => game.placeBuilding(kind), 'btn-small btn-primary');
      b.disabled = farm.cash < price;
      rows.push(el('div', { class: 'upgrade-row' },
        el('div', { class: 'upgrade-text' }, el('b', {}, `${def.icon} ${def.name}`), el('div', { class: 'note' }, `${BRANCH_NOTES[kind](lvl, def)}${own.length ? ` · masz: ${own.length}` : ''}`)),
        el('div', { class: 'col' }, b, def.colonies
          ? (own.length ? btn('🐝 Pasieka', () => game.openApiary(), 'btn-tiny') : '')
          : own.slice(0, 3).map((x) => btn('Otwórz', () => game.openBuilding(x.id), 'btn-tiny')))));
    }
    branchList.replaceChildren(
      el('p', { class: 'note' }, 'Ogródek, króliki, świnka, pasieka i stoisko. Nowe rzeczy odblokowujesz w Rozwoju 🌳.'),
      ...rows,
      locked.length ? el('div', { class: 'note lock-summary' }, `🔒 Jeszcze zamknięte: ${locked.join(' · ')}`) : '',
      el('div', { class: 'row buttons' }, btn('🌳 Rozwój gospodarstwa', () => game.openDevelopment(), 'btn-small')));
  }
}
