// Okno ogródka (etap 5): grządki 2×2 m przy domu, grządki pod folią w szklarni i zagonek ziemniaków dla świnki.
// Kafelek = grządka: stuknięcie zaznacza/odznacza. Prace (przekopanie, siew, podlewanie konewką, pielenie,
// zbiór, nawożenie) trafiają do tej samej kolejki prac co na polu – robisz je ty albo pomocnik w godzinach pracy.
import { el, setText } from '../dom.js';
import { section, btn, lockNote } from '../windows.js';
import { zl } from '../texts.js';
import { ACTION_NAMES, ACTION_ICONS, SOIL_NAMES, PHASE_NAMES, weatherText, itemLabel } from '../farmText.js';
import { bar } from '../branchText.js';
import {
  isUnlocked, unlockHint, cropDef, bedPhase, isReady, canSow, estimateReadyDay, expectedYield, bedTask, todayWeather, forecastFor,
  calendarOf, seedCostFor, gardenBedCount, gardenBedLimit, findGardenSpot, canWorkFields,
} from '../../sim/index.js';
import { deviceSection } from './automation.js';

const DRY = 0.3; // poniżej – grządka „sucha” (podlej)
const FERTS = ['rabbitManure', 'manure', 'fertilizer'];

/** Grządki ogródka gracza (ogródek, szklarnia, zagonek). */
function gardenBeds(farm) {
  return (farm.beds ?? []).filter((b) => b.garden);
}

export function gardenPanel(game, { bedId = null, coverId = null } = {}) {
  const selected = new Set(bedId ? [bedId] : []);
  if (coverId) for (const b of gardenBeds(game.player)) if (b.cover === coverId) selected.add(b.id);
  let crop = null;
  let fert = null;
  let sig = '';

  const weatherLine = el('div', { class: 'note' });
  const lock = el('div');
  const groups = el('div', { class: 'bed-plots garden-plots' });
  const selInfo = el('div', { class: 'note' });
  const details = el('div', { class: 'bed-details' });
  const cropSelect = el('select', { class: 'crop-select' });
  cropSelect.addEventListener('change', () => { crop = cropSelect.value; sig = ''; });
  const fertSelect = el('select', { class: 'crop-select' });
  fertSelect.addEventListener('change', () => { fert = fertSelect.value; });

  const work = (action, ids, extra = {}) => {
    if (!ids.length) return game.toasts.show('Najpierw zaznacz grządki (stuknij kafelki).', 'info');
    const r = game.dispatch({ type: 'fieldWork', bedIds: ids, action, method: 'hand', ...extra });
    if (r.ok) {
      game.toasts.show(`${ACTION_ICONS[action]} ${ACTION_NAMES[action]}: ${r.queued} ${r.queued === 1 ? 'grządka' : 'grządek'} w kolejce${r.skipped ? ` (pominięto ${r.skipped})` : ''}.`, 'good', 2500);
      selected.clear();
      sig = '';
    }
    return r;
  };
  const sel = () => [...selected];
  const free = (pred) => gardenBeds(game.player).filter((b) => !bedTask(game.player, b.id) && pred(b)).map((b) => b.id);

  const actions = el('div', { class: 'bed-actions' },
    el('div', { class: 'row buttons' },
      btn('⛏️ Przekop', () => work('plow', sel())),
      cropSelect, btn('🌱 Posiej', () => work('sow', sel(), { crop: cropSelect.value }), 'btn-primary')),
    el('div', { class: 'row buttons' },
      btn('🚿 Podlej', () => work('water', sel())),
      btn('🌿 Odchwaść', () => work('weed', sel())),
      btn('🧺 Zbierz', () => work('harvest', sel()), 'btn-primary')),
    el('div', { class: 'row buttons' }, fertSelect, btn('💩 Nawieź', () => work('fertilize', sel(), { fert: fertSelect.value }))));
  const selButtons = el('div', { class: 'row buttons' },
    btn('Wszystkie', () => selectBy(() => true), 'btn-small'),
    btn('Puste', () => selectBy((b) => !b.crop), 'btn-small'),
    btn('Suche', () => selectBy((b) => b.crop && b.moisture < DRY), 'btn-small'),
    btn('Gotowe', () => selectBy((b) => isReady(b)), 'btn-small'),
    btn('Odznacz', () => { selected.clear(); sig = ''; }, 'btn-small'));
  const waterAll = btn('🚿 Podlej wszystko', () => work('water', free((b) => b.crop && b.moisture < 0.9)), 'btn-primary');
  const harvestAll = btn('🧺 Zbierz gotowe', () => work('harvest', free((b) => isReady(b))), 'btn-primary');
  const weedAll = btn('🌿 Odchwaść wszystko', () => work('weed', free((b) => b.weeds >= 0.15)));
  const wholeInfo = el('div', { class: 'note' });
  const slugBox = el('div');
  const newBox = el('div');
  const queueBox = el('div');
  const dev = deviceSection(game, 'garden'); // etap 5.1: linia kroplująca, ściółka

  const body = el('div', { class: 'garden' }, weatherLine, lock,
    section('🥕 Grządki', groups, selButtons, selInfo, details),
    section('Praca na zaznaczonych', actions),
    section('Cały ogródek', el('div', { class: 'row buttons' }, waterAll, harvestAll, weedAll), wholeInfo),
    section('🐌 Ślimaki', slugBox),
    dev.node,
    section('➕ Nowe grządki i szklarnia', newBox),
    queueBox);

  function selectBy(pred) {
    selected.clear();
    for (const b of gardenBeds(game.player)) if (pred(b)) selected.add(b.id);
    sig = '';
  }

  return {
    kind: 'garden',
    title: '🥕 Ogródek',
    className: 'garden-window branch-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      dev.refresh({ data });
      const beds = gardenBeds(farm);
      const now = state.time.minute;
      for (const id of [...selected]) if (!beds.some((b) => b.id === id)) selected.delete(id);
      const queue = (farm.work?.queue ?? []).filter((t) => beds.some((b) => b.id === t.bedId));
      const s = JSON.stringify(beds.map((b) => [b.id, b.soil, b.crop, bedPhase(data, b), Math.round(b.weeds * 10), Math.round(b.moisture * 10), Math.round(b.fertility * 10), Math.round(b.growth * 20), Math.round(b.damage * 10)]))
        + [...selected].join() + crop + queue.map((q) => `${q.id}${q.status}${Math.round(q.left / 5)}`).join() + Math.floor(farm.cash)
        + JSON.stringify([farm.inventory, farm.buildings.length, farm.slugGuardUntil > now, Math.floor(now / 60), farm.development?.owned]);
      if (s === sig) return;
      sig = s;
      const cal = calendarOf(now, data);
      const w = todayWeather(state);
      const fc = forecastFor(state, data, farm).slice(0, 2);
      setText(weatherLine, `Dziś: ${weatherText(data, w)} · potem: ${fc.map((f) => weatherText(data, f)).join(', ')}${canWorkFields(state, data) ? '' : ' · ❄️ ziemia zamarznięta (pracuje się tylko w szklarni)'}`);
      const unlocked = isUnlocked(data, farm, 'garden') || beds.some((b) => b.patch);
      lock.replaceChildren(unlocked ? '' : el('div', { class: 'note warn' }, 'Ogródek odblokujesz ', unlockHint(data, 'garden'), '. ', btn('🌳 Rozwój', () => game.openDevelopment('garden'), 'btn-small')));

      // ---- kafelki grządek: ogródek, szklarnia, zagonek ----
      const parts = [
        { id: 'garden', name: 'Ogródek przy domu', list: beds.filter((b) => !b.cover && !b.patch) },
        { id: 'cover', name: '🫧 Szklarnia (pod folią)', list: beds.filter((b) => b.cover) },
        { id: 'patch', name: '🥔 Zagonek ziemniaków dla świnki', list: beds.filter((b) => b.patch) },
      ].filter((p) => p.list.length);
      groups.replaceChildren(...(parts.length ? parts.map((p) => el('div', { class: 'bed-plot' },
        el('div', { class: 'bed-plot-name' }, `${p.name} · ${p.list.length}`),
        el('div', { class: 'bed-grid garden-grid' }, ...p.list.map((b) => bedTile(state, data, farm, b, selected, () => { sig = ''; }))))) : [el('div', { class: 'note' }, 'Nie masz jeszcze grządek – załóż pierwszą niżej (➕).')]));
      setText(selInfo, selected.size ? `Zaznaczono: ${selected.size} ${selected.size === 1 ? 'grządkę' : 'grządek'}.` : 'Stuknij kafelek, żeby zaznaczyć grządkę (drugie stuknięcie odznacza).');
      const first = beds.find((b) => selected.has(b.id));
      details.replaceChildren(first ? bedDetails(state, data, farm, first) : '');

      // ---- siew: tylko rośliny, które teraz da się posiać na zaznaczonej grządce ----
      const ref = first ?? beds.find((b) => !b.cover && !b.patch) ?? { garden: true };
      const sowable = Object.entries(data.crops.crops).filter(([id, c]) => !c.fieldOnly && canSow(state, data, id, now, ref));
      sowable.sort((a, b) => (b[1].garden ? 1 : 0) - (a[1].garden ? 1 : 0) || a[1].growDays - b[1].growDays);
      cropSelect.replaceChildren(...(sowable.length ? sowable.map(([id, c]) => {
        const ready = ref.cover ? null : estimateReadyDay(state, data, id);
        const when = ref.cover ? `${c.growDays} dni` : ready === null ? 'nie zdąży przed zimą!' : `zbiór ok. dnia ${ready}`;
        return el('option', { value: id }, `${c.icon} ${c.name} – nasiona ${zl(seedCostFor(data, ref, id))}, ${when}`);
      }) : [el('option', { value: '' }, `— ${cal.season.name.toLowerCase()}: nic się teraz nie sieje —`)]));
      if (crop && sowable.some(([id]) => id === crop)) cropSelect.value = crop;
      else crop = cropSelect.value || null;
      const fopts = FERTS.filter((f) => f === 'rabbitManure' || (farm.inventory[f] ?? 0) >= 1);
      if (!fert || !fopts.includes(fert)) fert = fopts.find((f) => (farm.inventory[f] ?? 0) >= 1) ?? 'rabbitManure';
      fertSelect.replaceChildren(...fopts.map((f) => el('option', { value: f }, `${itemLabel(data, f)} (${Math.floor(farm.inventory[f] ?? 0)})`)));
      fertSelect.value = fert;
      actions.querySelectorAll('button').forEach((b) => { b.disabled = !unlocked || !selected.size; });

      // ---- cały ogródek ----
      const thirsty = free((b) => b.crop && b.moisture < 0.9).length;
      const ready = free((b) => isReady(b)).length;
      const weedy = free((b) => b.weeds >= 0.15).length;
      waterAll.disabled = !thirsty;
      setText(waterAll, `🚿 Podlej wszystko${thirsty ? ` (${thirsty})` : ''}`);
      harvestAll.disabled = !ready;
      setText(harvestAll, `🧺 Zbierz gotowe${ready ? ` (${ready})` : ''}`);
      weedAll.disabled = !weedy;
      setText(weedAll, `🌿 Odchwaść${weedy ? ` (${weedy})` : ''}`);
      const dryNow = beds.filter((b) => b.crop && b.moisture < DRY).length;
      setText(wholeInfo, `${dryNow ? `💧 Suchych grządek: ${dryNow} – podlej konewką, zanim rośliny przestaną rosnąć. ` : ''}Pod folią ziemia wysycha szybciej. Prace w godzinach ${data.machines.workHours[0]}:00–${data.machines.workHours[1]}:00.`);
      wholeInfo.classList.toggle('warn', dryNow > 0);

      // ---- ślimaki ----
      const guard = (farm.slugGuardUntil ?? 0) > now;
      const pellets = Math.floor(farm.inventory.slugPellets ?? 0);
      const pPrice = data.balance.shop.sells.slugPellets;
      const use = btn(`🐌 Rozsyp granulat (masz ${pellets})`, () => {
        const r = game.dispatch({ type: 'useSlugPellets' });
        if (r.ok) game.toasts.show(`🛡️ Granulat rozsypany – grządki bezpieczne przez ${data.crops.garden.slugs.pelletDays} dni.`, 'good');
      }, 'btn-primary');
      use.disabled = pellets < 1 || guard;
      const buyP = btn(`🛒 Kup granulat (${zl(pPrice)})`, () => game.dispatch({ type: 'buy', item: 'slugPellets', qty: 1 }));
      buyP.disabled = farm.cash < pPrice;
      const prone = beds.filter((b) => !b.cover && b.crop && cropDef(data, b.crop)?.slugs).length;
      slugBox.replaceChildren(
        el('div', { class: `note ${guard ? 'good' : ''}` }, guard
          ? `🛡️ Granulat chroni grządki jeszcze ${Math.max(1, Math.ceil((farm.slugGuardUntil - now) / data.balance.time.minutesPerDay))} d.`
          : `Po deszczu ślimaki objadają sałatę, kapustę, marchew i truskawki${prone ? ` (zagrożonych grządek: ${prone})` : ''}. W szklarni ich nie ma.`),
        el('div', { class: 'row buttons' }, use, buyP));

      // ---- nowe grządki, szklarnia ----
      const count = gardenBedCount(farm);
      const limit = gardenBedLimit(data, farm);
      const G = data.crops.garden;
      const add = btn(`➕ Nowa grządka (${zl(G.markCost)})`, () => {
        const spot = findGardenSpot(state, data, farm);
        if (!spot) return game.toasts.show('⚠️ Brak wolnego miejsca na grządkę przy domu ani na twoich działkach.', 'error');
        const r = game.dispatch({ type: 'buildBed', ...spot, garden: true });
        if (r.ok) game.toasts.show('🥕 Nowa grządka wytyczona. Przekop ją i posiej!', 'good');
      }, 'btn-primary');
      add.disabled = !isUnlocked(data, farm, 'garden') || count >= limit || farm.cash < G.markCost;
      const gh = farm.buildings.filter((b) => b.type === 'greenhouse');
      const ghDef = data.buildings.greenhouse;
      const ghOk = isUnlocked(data, farm, ghDef.unlock);
      const ghBtn = btn(`🫧 Postaw szklarnię (${zl(ghDef.levels[0].cost)})`, () => game.placeBuilding('greenhouse'));
      ghBtn.disabled = !ghOk || farm.cash < ghDef.levels[0].cost;
      newBox.replaceChildren(
        el('div', { class: 'note' }, `Grządki: ${count}/${limit}. Grządka ma ${G.size}×${G.size} m – szybkie warzywa: rzodkiewka, sałata, marchew, pietruszka, truskawki (wieloletnie).`),
        el('div', { class: 'row buttons' }, add, gh.length ? btn('👀 Pokaż ogródek', () => { game.windows.close(); game.view.focusOn(`plot:${farm.plotId}`, 30); }) : ''),
        count >= limit && isUnlocked(data, farm, 'garden') ? el('div', { class: 'note' }, 'Więcej grządek: ', unlockHint(data, 'garden2')) : '',
        gh.length
          ? el('div', { class: 'note good' }, `🫧 Masz szklarnię: ${G.cover.beds} grządki pod folią – siejesz o każdej porze, wiosną i jesienią rośnie szybciej, zimą wolniej (ale rośnie!).`)
          : el('div', {}, el('div', { class: 'note' }, 'Szklarnia foliowa: 4 grządki pod folią, siew o każdej porze roku, bez ślimaków.'), el('div', { class: 'row buttons' }, ghBtn, ghOk ? '' : lockNote(unlockHint(data, ghDef.unlock)))));

      // ---- kolejka prac w ogródku ----
      queueBox.replaceChildren(queue.length ? section(`⏳ W kolejce (${queue.length})`, ...queue.slice(0, 8).map((t) => {
        const b = beds.find((x) => x.id === t.bedId);
        const n = beds.indexOf(b) + 1;
        return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, `${ACTION_ICONS[t.action]} ${ACTION_NAMES[t.action]}${t.crop ? ` – ${cropDef(data, t.crop).name}` : ''} · grządka ${n} · ${t.status === 'running' ? 'trwa' : 'czeka'}`),
          btn('✖', () => game.dispatch({ type: 'cancelWork', taskId: t.id }), 'btn-small'));
      }), queue.length > 8 ? el('div', { class: 'note' }, `…i jeszcze ${queue.length - 8}.`) : '') : '');
    },
  };
}

function bedTile(state, data, farm, b, selected, changed) {
  const task = bedTask(farm, b.id);
  const phase = bedPhase(data, b);
  const c = b.crop ? cropDef(data, b.crop) : null;
  const dry = b.crop && b.moisture < DRY;
  const cls = `bed-tile soil-${b.soil} ${isReady(b) ? 'ready' : ''} ${selected.has(b.id) ? 'sel' : ''} ${b.weeds > 0.3 ? 'weedy' : ''} ${dry ? 'dry' : ''} ${b.cover ? 'covered' : ''}`;
  const label = task ? ACTION_ICONS[task.action] : c ? (phase >= 3 ? c.icon : ['·', '🌱', '🌿'][phase] ?? '🌱') : b.soil === 'plowed' ? '≡' : '';
  const title = c ? `${c.name}: ${PHASE_NAMES[phase]} (${Math.round(Math.min(1, b.growth) * 100)}%) · wilgoć ${Math.round(b.moisture * 100)}%` : SOIL_NAMES[b.soil];
  const tile = el('button', { class: cls, title, onclick: () => {
    if (selected.has(b.id)) selected.delete(b.id); else selected.add(b.id);
    changed();
  } }, label);
  if (c) tile.style.setProperty('--crop', c.color);
  if (c && !isReady(b)) tile.style.setProperty('--grow', `${Math.round(Math.min(1, b.growth) * 100)}%`);
  return tile;
}

function bedDetails(state, data, farm, b) {
  const c = b.crop ? cropDef(data, b.crop) : null;
  const task = bedTask(farm, b.id);
  const rows = [];
  if (c) {
    const y = expectedYield(state, data, farm, { ...b, growth: 1 });
    rows.push(el('div', {}, el('b', {}, `${c.icon} ${c.name}`), ` – ${PHASE_NAMES[bedPhase(data, b)]}${isReady(b) ? '' : `, wzrost ${Math.round(Math.min(1, b.growth) * 100)}%`}${b.readyDay ? `, zbiór ok. dnia ${b.readyDay}` : ''}${b.cover ? ' · 🫧 pod folią' : ''}`));
    rows.push(el('div', { class: 'note' }, `Spodziewany plon: ok. ${Math.round(y * 10) / 10} (${itemLabel(data, c.item)})${b.damage > 0 ? ` · szkody ${Math.round(b.damage * 100)}%${c.slugs && !b.cover ? ' (ślimaki?)' : ''}` : ''}${c.perennial ? ' · wieloletnie – owocuje co roku' : ''}${c.use ? ` · ${c.use}` : ''}`));
  } else rows.push(el('div', {}, el('b', {}, 'Pusta grządka'), ` – ${SOIL_NAMES[b.soil]}${b.soil === 'plowed' ? '' : ' (przekop ją przed siewem)'}`));
  if (task) rows.push(el('div', { class: 'note' }, `⏳ ${ACTION_NAMES[task.action]} – ${task.status === 'running' ? 'trwa' : 'czeka w kolejce'}`));
  rows.push(el('div', { class: 'bed-meters' },
    bar('💧 wilgoć', b.moisture, b.moisture < DRY ? 'low' : 'water'),
    bar('🌿 chwasty', b.weeds, b.weeds > 0.3 ? 'low' : 'clean'),
    bar('🟫 żyzność', b.fertility / data.crops.bed.maxFertility, b.fertility < 0.6 ? 'low' : '')));
  return el('div', {}, ...rows);
}
