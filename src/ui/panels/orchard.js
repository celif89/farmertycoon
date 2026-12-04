// Okno sadu (etap 5): drzewa owocowe, lipy i akacje gracza – wiek, kwitnienie, owoce, dojrzewanie, przymrozek,
// zbiór, przycinanie i sadzenie nowych drzewek (miejsce wybiera się samo: obok sadu albo w wolnym kącie działki).
import { el, setText } from '../dom.js';
import { section, btn, lockNote } from '../windows.js';
import { zl } from '../texts.js';
import { itemLabel } from '../farmText.js';
import { bar, seasonOf, kg } from '../branchText.js';
import { treeKind, isRipe, isBlooming, treePotential, calendarOf, isUnlocked, unlockHint, canPlace, farmPlots, findFreeSpot } from '../../sim/index.js';

/** Wolne miejsce na drzewko: najpierw obok istniejących drzew (sad rośnie w jednym miejscu), potem dowolne. */
export function findTreeSpot(state, data, farm) {
  const step = 3;
  const plots = new Set(farmPlots(state, farm));
  for (const t of farm.trees ?? []) {
    if (!plots.has(t.plotId)) continue;
    for (const [dx, dz] of [[step, 0], [-step, 0], [0, step], [0, -step], [step, step], [-step, step], [step, -step], [-step, -step]]) {
      const x = t.x + dx;
      const z = t.z + dz;
      if (canPlace(state, data, farm, { plotId: t.plotId, x, z, kind: 'tree' }).ok) return { plotId: t.plotId, x, z };
    }
  }
  const s = findFreeSpot(state, data, farm, 1, 'tree');
  return s ? { plotId: s.plotId, x: s.x, z: s.z } : null;
}

function treeStatus(state, data, farm, t, season, year) {
  const K = treeKind(data, t.kind);
  if (!K) return '';
  if (t.age < K.matureDays) return `🌱 młode drzewko – ${K.yieldKg ? 'owocuje' : 'kwitnie'} za ok. ${Math.ceil(K.matureDays - t.age)} dni`;
  const bits = [];
  if (isBlooming(data, t, season)) bits.push(`🌸 kwitnie${K.yieldKg ? '' : ' – pszczoły zbierają nektar'}`);
  if (K.yieldKg) {
    if (isRipe(t)) bits.push(`🧺 dojrzałe: ok. ${kg(t.fruit)} – zbierz, zanim spadną!`);
    else if (t.fruit > 0) bits.push(`🍏 dojrzewa ${Math.round(t.ripe * 100)}% (ok. ${kg(t.fruit)})`);
    else if (t.picked) bits.push('✔ zebrane w tym roku');
    else bits.push(`czeka na owoce (${seasonOf(data, K.ripenFrom).name.toLowerCase()}), ok. ${kg(treePotential(data, farm, t, year))}`);
    if (t.frost > 0) bits.push(`🥶 przymrozek zniszczył ${Math.round(t.frost * 100)}% kwiatów`);
    bits.push(t.pruned === year ? '✂️ przycięte' : 'nie przycięte');
  }
  return bits.join(' · ');
}

export function orchardPanel(game, { treeId = null } = {}) {
  const head = el('div', { class: 'note' });
  const list = el('div');
  const actions = el('div');
  const plant = el('div');
  let sig = '';
  const body = el('div', {}, head, section('🌳 Twoje drzewa', list), section('Prace w sadzie', actions), section('🌱 Posadź drzewko', plant));
  return {
    kind: 'orchard',
    title: '🍎 Sad',
    className: 'orchard-window branch-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const cal = calendarOf(state.time.minute, data);
      const season = cal.season.id;
      const trees = farm.trees ?? [];
      const s = JSON.stringify([trees, Math.floor(farm.cash), cal.day, season, farm.pollination, farm.development?.owned]);
      if (s === sig) return;
      sig = s;
      const O = data.orchard;
      setText(head, `${cal.season.icon} ${cal.season.name}. ${season === 'winter' || season === 'spring' ? 'Pora przycinania – przycięte drzewo da w tym roku więcej owoców. ' : ''}${farm.pollination > 0 ? `🐝 Pszczoły zapylają sad: +${Math.round(data.bees.pollinationBonus * farm.pollination * 100)}% owoców.` : 'Ule w pobliżu podniosą plony (zapylanie).'}`);

      const sorted = [...trees].sort((a, b) => (b.id === treeId) - (a.id === treeId) || (isRipe(b) - isRipe(a)));
      list.replaceChildren(...(sorted.length ? sorted.map((t) => {
        const K = treeKind(data, t.kind);
        const ripe = isRipe(t);
        const pick = btn('🧺 Zbierz', () => pickTrees(game, [t.id]), 'btn-small btn-primary');
        pick.disabled = !ripe;
        const prune = btn('✂️ Przytnij', () => game.dispatch({ type: 'pruneTrees', treeIds: [t.id] }), 'btn-small');
        prune.disabled = !K?.yieldKg || t.pruned === cal.year || !O.pruneSeasons.includes(season);
        return el('div', { class: `upgrade-row tree-row ${t.id === treeId ? 'focus' : ''}` },
          el('div', { class: 'upgrade-text' },
            el('b', {}, `${K?.icon ?? '🌳'} ${K?.name ?? t.kind}${t.old ? ' (stare drzewo)' : ''}`),
            el('div', { class: 'note' }, treeStatus(state, data, farm, t, season, cal.year)),
            K?.yieldKg && t.fruit > 0 && !ripe ? bar('dojrzewanie', t.ripe, '') : ''),
          el('div', { class: 'col' }, K?.yieldKg ? pick : '', K?.yieldKg ? prune : '', btn('👀', () => { game.windows.close(); game.view.focusOn(t.id, 16); }, 'btn-small')));
      }) : [el('div', { class: 'note' }, 'Nie masz jeszcze drzew. Posadź pierwsze niżej (wiosną albo jesienią).')]));

      const ripe = trees.filter((t) => isRipe(t));
      const prunable = trees.filter((t) => treeKind(data, t.kind)?.yieldKg && t.pruned !== cal.year);
      const pickAll = btn(`🧺 Zbierz wszystkie dojrzałe (${ripe.length})`, () => pickTrees(game, null), 'btn-primary');
      pickAll.disabled = !ripe.length;
      const pruneAll = btn(`✂️ Przytnij wszystkie (${prunable.length})`, () => {
        const r = game.dispatch({ type: 'pruneTrees' });
        if (r.ok) game.toasts.show(`✂️ Przycięto ${r.events[0].count} drzew – w tym roku będzie więcej owoców.`, 'good');
      });
      pruneAll.disabled = !prunable.length || !O.pruneSeasons.includes(season);
      actions.replaceChildren(el('div', { class: 'row buttons' }, pickAll, pruneAll),
        el('div', { class: 'note' }, `Przycinanie: zimą i wiosną (+${Math.round(O.pruneBonus * 100)}% plonu). Przejrzałe owoce spadają po ok. ${O.overripeDays} dniach.`));

      // ---- sadzenie ----
      const canSeason = ['spring', 'autumn'].includes(season);
      plant.replaceChildren(
        el('div', { class: `note ${canSeason ? '' : 'warn'}` }, canSeason ? 'Drzewko stanie obok twojego sadu (albo w wolnym miejscu na działce).' : 'Drzewa sadzi się wiosną albo jesienią.'),
        ...Object.entries(O.kinds).map(([kind, K]) => {
          const ok = isUnlocked(data, farm, K.unlock);
          const b = btn(`🌱 Posadź (${zl(K.sapling)})`, () => {
            const spot = findTreeSpot(game.sim.state, data, farm);
            if (!spot) return game.toasts.show('⚠️ Brak wolnego miejsca na drzewo na twoich działkach.', 'error');
            const r = game.dispatch({ type: 'plantTree', kind, ...spot });
            if (r.ok) game.toasts.show(`🌱 Posadzono: ${K.name}. Owocuje za ok. ${K.matureDays} dni.`, 'good');
          }, 'btn-small btn-primary');
          b.disabled = !ok || !canSeason || farm.cash < K.sapling;
          const what = K.yieldKg ? `${itemLabel(data, K.item)} – do ${K.yieldKg} kg z drzewa, owocuje po ${K.matureDays} dniach` : `kwitnie ${seasonOf(data, K.bloom).name.toLowerCase()} – miód ${K.bloom === 'summer' ? 'lipowy' : 'akacjowy'} dla pszczół`;
          return el('div', { class: `upgrade-row ${ok ? '' : 'locked'}` }, el('div', { class: 'upgrade-text' }, el('b', {}, `${K.icon} ${K.name}`), el('div', { class: 'note' }, what), ok ? '' : lockNote(unlockHint(data, K.unlock))), b);
        }));
    },
  };
}

function pickTrees(game, treeIds) {
  const r = game.dispatch({ type: 'pickFruit', treeIds });
  if (r.ok) {
    const parts = Object.entries(r.events[0].items).map(([item, q]) => `${itemLabel(game.data, item)} ${q} kg`);
    game.toasts.show(`🧺 Zebrano: ${parts.join(', ') || 'trochę owoców'}.`, 'good', 3500);
  }
}
