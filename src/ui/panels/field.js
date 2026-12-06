// Okno pola (etap 4): zagony (zaznaczasz kafelki i zlecasz pracę), łąki (koszenie siana) i kolejka prac.
// Prace trafiają do kolejki – wykonuje je gospodarz albo pomocnik z grafikiem „pole”, ręcznie albo ciągnikiem.
import { el, setText } from '../dom.js';
import { section, btn, lockNote, tabs } from '../windows.js';
import { zl } from '../texts.js';
import { ACTION_NAMES, ACTION_ICONS, SOIL_NAMES, PHASE_NAMES, weatherText, meter, itemLabel } from '../farmText.js';
import {
  isUnlocked, unlockLevel, unlockHint, farmPlots, plotDef, plotArea, cropDef, bedPhase, isReady, canWorkFields, canSow, estimateReadyDay,
  expectedYield, findMeadow, canMow, mowYield, meadowArea, bedTask, isInsured, todayWeather, forecastFor, calendarOf, hasTool,
} from '../../sim/index.js';
import { deviceSection } from './automation.js';

export function fieldPanel(game, { plotId: focusPlot = null, bedId = null } = {}) {
  const selected = new Set(bedId ? [bedId] : []);
  let method = 'hand';
  let crop = null;
  let fert = 'manure';

  const weatherLine = el('div', { class: 'note' });
  const lock = el('div');
  // --- zagony ---
  const grid = el('div', { class: 'bed-plots' });
  const selInfo = el('div', { class: 'note' });
  const details = el('div', { class: 'bed-details' });
  const methodHand = btn('✋ Ręcznie', () => { method = 'hand'; sig = ''; }, 'btn-small');
  const methodMachine = btn('🚜 Ciągnikiem', () => { method = 'machine'; sig = ''; }, 'btn-small');
  const cropSelect = el('select', { class: 'crop-select' });
  cropSelect.addEventListener('change', () => { crop = cropSelect.value; sig = ''; });
  const fertSelect = el('select', { class: 'crop-select' });
  fertSelect.addEventListener('change', () => { fert = fertSelect.value; });
  const work = (action, extra = {}) => {
    if (!selected.size) return game.toasts.show('Najpierw zaznacz zagony (kliknij kafelki).', 'info');
    const r = game.dispatch({ type: 'fieldWork', bedIds: [...selected], action, method, ...extra });
    if (r.ok) {
      game.toasts.show(`${ACTION_ICONS[action]} ${ACTION_NAMES[action]}: ${r.queued} ${r.queued === 1 ? 'zagon' : 'zagonów'} w kolejce${r.skipped ? ` (pominięto ${r.skipped})` : ''}.`, 'good', 2500);
      selected.clear();
      sig = '';
    }
  };
  const actions = el('div', { class: 'bed-actions' },
    el('div', { class: 'row buttons' }, el('span', { class: 'note' }, 'Jak:'), methodHand, methodMachine),
    el('div', { class: 'row buttons' },
      btn('🪓 Orka', () => work('plow'), 'btn-small'),
      cropSelect, btn('🌱 Siew', () => work('sow', { crop: cropSelect.value }), 'btn-small btn-primary'),
    ),
    el('div', { class: 'row buttons' },
      fertSelect, btn('💩 Nawożenie', () => work('fertilize', { fert: fertSelect.value }), 'btn-small'),
      btn('🌿 Pielenie', () => work('weed'), 'btn-small'),
      btn('🧺 Zbiór', () => work('harvest'), 'btn-small btn-primary'),
    ));
  const selButtons = el('div', { class: 'row buttons' },
    btn('Wszystkie', () => selectBy(() => true), 'btn-tiny'),
    btn('Puste', () => selectBy((b) => !b.crop), 'btn-tiny'),
    btn('Gotowe', () => selectBy((b) => isReady(b)), 'btn-tiny'),
    btn('Zachwaszczone', () => selectBy((b) => b.weeds > 0.3), 'btn-tiny'),
    btn('Odznacz', () => { selected.clear(); sig = ''; }, 'btn-tiny'));
  const extras = el('div', { class: 'row buttons' });
  const layout = el('div');
  const bedsBody = el('div', {}, grid, selButtons, selInfo, details, section('Praca na zaznaczonych', actions), extras, layout);

  // --- łąki ---
  const meadowsBox = el('div');
  // --- kolejka ---
  const queueBox = el('div');
  const dev = deviceSection(game, 'field'); // etap 5.1: deszczownia

  const t = tabs([
    { id: 'beds', label: '🌱 Zagony', body: bedsBody },
    { id: 'meadow', label: '🌿 Łąki', body: meadowsBox },
    { id: 'queue', label: '📋 Kolejka prac', body: queueBox },
  ]);
  bedsBody.append(dev.node);
  const body = el('div', {}, weatherLine, lock, t.node);

  function selectBy(pred) {
    selected.clear();
    for (const b of game.player.beds) if (pred(b)) selected.add(b.id);
    sig = '';
  }

  let sig = '';
  return {
    kind: 'field',
    title: '🌾 Pole',
    className: 'field-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      dev.refresh({ data });
      const cal = calendarOf(state.time.minute, data);
      const w = todayWeather(state);
      const fc = forecastFor(state, data, farm);
      setText(weatherLine, `Dziś: ${weatherText(data, w)} · prognoza: ${fc.map((f) => weatherText(data, f)).join(', ')}${canWorkFields(state, data) ? '' : ' · ❄️ ziemia zamarznięta'}${isInsured(state, data, farm) ? ' · 🛡️ ubezpieczone' : ''}`);
      const unlocked = isUnlocked(data, farm, 'field');
      lock.replaceChildren(unlocked ? '' : el('div', { class: 'note warn' }, 'Zagony na polu odblokujesz ', unlockHint(data, 'field'), '. ', btn('🌳 Rozwój gospodarstwa', () => game.openDevelopment())));
      for (const id of [...selected]) if (!farm.beds.some((b) => b.id === id)) selected.delete(id);

      const s = JSON.stringify(farm.beds.map((b) => [b.id, b.soil, b.crop, bedPhase(data, b), Math.round(b.weeds * 10), Math.round(b.moisture * 10), Math.round(b.fertility * 10), b.readyDay])) +
        [...selected].join() + method + crop + farm.work.queue.map((q) => `${q.id}${q.status}${Math.round(q.left / 10)}${q.blocked}`).join() +
        Math.floor(farm.cash) + JSON.stringify(farm.meadows) + JSON.stringify(farm.inventory) + cal.seasonIndex + farm.level + farm.insurance + JSON.stringify(farm.machines.combineRental) + JSON.stringify(state.land.owners) + (farm.machines.tractor?.broken ?? '');
      if (s === sig) return;
      sig = s;

      // --- kafelki zagonów (wg działek) ---
      const plots = [...new Set(farm.beds.map((b) => b.plotId))];
      if (focusPlot && !plots.includes(focusPlot) && farm.beds.length) plots.unshift(focusPlot);
      grid.replaceChildren(...(farm.beds.length ? plots.map((pid) => {
        const beds = farm.beds.filter((b) => b.plotId === pid).sort((a, b) => a.z - b.z || a.x - b.x);
        const xs = [...new Set(beds.map((b) => b.x))].sort((a, b) => a - b);
        const tiles = beds.map((b) => {
          const task = bedTask(farm, b.id);
          const phase = bedPhase(data, b);
          const c = b.crop ? cropDef(data, b.crop) : null;
          const cls = `bed-tile soil-${b.soil} ${isReady(b) ? 'ready' : ''} ${selected.has(b.id) ? 'sel' : ''} ${b.weeds > 0.3 ? 'weedy' : ''}`;
          const label = task ? ACTION_ICONS[task.action] : c ? (phase >= 3 ? c.icon : ['·', '🌱', '🌿'][phase] ?? '🌱') : b.soil === 'plowed' ? '≡' : b.soil === 'stubble' ? '⋰' : '';
          const tile = el('button', { class: cls, title: bedTitle(state, data, farm, b), onclick: (e) => {
            if (e.shiftKey || e.ctrlKey || e.metaKey) {
              if (selected.has(b.id)) selected.delete(b.id); else selected.add(b.id);
            } else if (selected.has(b.id) && selected.size === 1) selected.delete(b.id);
            else if (selected.has(b.id)) selected.delete(b.id);
            else selected.add(b.id);
            sig = '';
          } }, label);
          if (c) tile.style.setProperty('--crop', c.color);
          if (c && !isReady(b)) tile.style.setProperty('--grow', `${Math.round(Math.min(1, b.growth) * 100)}%`);
          return tile;
        });
        const g = el('div', { class: 'bed-grid', style: `grid-template-columns: repeat(${Math.max(1, Math.min(8, xs.length))}, 34px)` }, ...tiles);
        return el('div', { class: 'bed-plot' }, el('div', { class: 'bed-plot-name' }, `${plotDef(data, pid).name} · ${beds.length} zagonów`), g,
          btn('👀', () => { game.windows.close(); game.view.focusOn(`plot:${pid}`, 40); }, 'btn-tiny'));
      }) : [el('div', { class: 'note' }, unlocked ? 'Nie masz jeszcze zagonów. Wytycz pole na swojej działce (niżej).' : 'Zagony pojawią się po odblokowaniu pola.')]));

      setText(selInfo, selected.size ? `Zaznaczono: ${selected.size} ${selected.size === 1 ? 'zagon' : 'zagonów'} (klik – zaznacz/odznacz).` : 'Kliknij kafelki zagonów, żeby je zaznaczyć.');
      // szczegóły pierwszego zaznaczonego
      const first = farm.beds.find((b) => selected.has(b.id));
      details.replaceChildren(first ? bedDetails(state, data, farm, first) : '');

      // tryb pracy
      methodHand.classList.toggle('btn-primary', method === 'hand');
      methodMachine.classList.toggle('btn-primary', method === 'machine');
      methodMachine.disabled = !farm.machines.tractor;
      methodMachine.title = farm.machines.tractor ? `${farm.machines.tractor.broken ? 'Zepsuty! ' : ''}Paliwo: ${Math.round((farm.inventory.fuel ?? 0) * 10) / 10} l` : 'Nie masz ciągnika';
      if (method === 'machine' && !farm.machines.tractor) method = 'hand';
      // rośliny do wyboru – tylko te, które można teraz siać
      const sowable = Object.entries(data.crops.crops).filter(([id]) => canSow(state, data, id));
      const opts = sowable.map(([id, c]) => {
        const ready = estimateReadyDay(state, data, id);
        const when = ready === null ? 'nie zdąży przed zimą!' : `zbiór ok. dnia ${ready}`;
        return el('option', { value: id }, `${c.icon} ${c.name} (${zl(c.seedCost)}, ${when})`);
      });
      cropSelect.replaceChildren(...(opts.length ? opts : [el('option', { value: '' }, '— nic się teraz nie sieje —')]));
      if (crop && sowable.some(([id]) => id === crop)) cropSelect.value = crop;
      else crop = cropSelect.value || null;
      fertSelect.replaceChildren(
        el('option', { value: 'manure' }, `💩 Obornik (${Math.floor(farm.inventory.manure ?? 0)})`),
        el('option', { value: 'fertilizer' }, `🧪 Nawóz (${Math.floor(farm.inventory.fertilizer ?? 0)})`));
      fertSelect.value = fert;
      actions.querySelectorAll('button').forEach((b) => { if (b !== methodMachine) b.disabled = !unlocked; });

      // kombajn i ubezpieczenie
      const readyGrain = farm.beds.filter((b) => isReady(b) && cropDef(data, b.crop).grain && !bedTask(farm, b.id));
      const rental = farm.machines.combineRental;
      const combineBtn = btn(rental ? `🚜 Kombajn zamówiony na dzień ${rental.day}` : `🚜 Wynajmij kombajn na jutro (${readyGrain.length} zag. × ${zl(data.machines.combineRental.pricePerBed)})`, () => game.dispatch({ type: 'rentCombine' }), 'btn-small');
      combineBtn.disabled = !!rental || !readyGrain.length || hasTool(farm, 'combine');
      const insBtn = btn(isInsured(state, data, farm) ? '🛡️ Uprawy ubezpieczone do końca pory roku' : `🛡️ Ubezpiecz uprawy na tę porę roku (${zl(data.weather.insurance.pricePerSeason)})`, () => game.dispatch({ type: 'buyInsurance' }), 'btn-small');
      insBtn.disabled = isInsured(state, data, farm) || !unlocked;
      insBtn.title = `Wypłaca ${Math.round(data.weather.insurance.payout * 100)}% strat po gradzie, przymrozku i suszy.`;
      extras.replaceChildren(hasTool(farm, 'combine') ? '' : combineBtn, insBtn);

      // wytyczanie pola na działkach
      const owned = farmPlots(state, farm);
      layout.replaceChildren(section('Nowe zagony', el('div', { class: 'note' }, `Zagon ma ${data.crops.bed.size}×${data.crops.bed.size} m i kosztuje ${zl(data.crops.bed.markCost)} (wytyczenie miedzy). Pole wypełni wolne miejsce na działce.`),
        el('div', { class: 'row buttons' }, ...owned.filter((pid) => !findMeadow(farm, pid)).map((pid) => {
          const b = btn(`📐 Wytycz pole: ${plotDef(data, pid).name}`, () => game.dispatch({ type: 'layoutField', plotId: pid }), 'btn-small');
          b.disabled = !unlocked;
          return b;
        }))));

      // --- łąki ---
      const meadowOk = isUnlocked(data, farm, 'meadow');
      const nonHome = owned.filter((pid) => !plotDef(data, pid).home);
      meadowsBox.replaceChildren(
        el('p', { class: 'note' }, 'Łąka to cała działka pod trawę. Krowy pasą się na niej od wiosny do jesieni (mniej siana w żłobie), a latem kosisz siano (do 2 razy w roku). Siano trzymasz w stodole.'),
        meadowOk ? '' : lockNote(unlockHint(data, 'meadow')),
        ...(nonHome.length ? nonHome.map((pid) => {
          const m = findMeadow(farm, pid);
          const p = plotDef(data, pid);
          if (!m) {
            const hasStuff = farm.beds.some((b) => b.plotId === pid) || farm.buildings.some((b) => b.plotId === pid) || farm.coops.some((c) => c.plotId === pid);
            const b = btn('🌿 Zrób tu łąkę', () => game.dispatch({ type: 'setMeadow', plotId: pid }), 'btn-small');
            b.disabled = !meadowOk || hasStuff;
            return el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, el('b', {}, p.name), el('div', { class: 'note' }, `${Math.round(plotArea(data, pid))} m²${hasStuff ? ' · zajęta (zagony lub budynki)' : ''}`)), b);
          }
          const can = canMow(state, data, farm, m);
          const busy = farm.work.queue.some((q) => q.plotId === pid);
          const mowHand = btn('🌾 Koś ręcznie', () => game.dispatch({ type: 'mow', plotId: pid, method: 'hand' }), 'btn-small');
          const mowMachine = btn('🚜 Koś kosiarką', () => game.dispatch({ type: 'mow', plotId: pid, method: 'machine' }), 'btn-small');
          mowHand.disabled = !can.ok || busy;
          mowMachine.disabled = !can.ok || busy || !farm.machines.tractor || !hasTool(farm, 'mower');
          return el('div', { class: 'upgrade-row' },
            el('div', { class: 'upgrade-text' }, el('b', {}, `🌿 ${p.name}`),
              el('div', { class: 'note' }, `${Math.round(meadowArea(state, data, farm, pid))} m² trawy · koszenia w tym roku: ${m.year === cal.year ? m.cuts : 0}/${data.crops.meadow.cutsPerYear} · teraz ok. ${mowYield(state, data, farm, m)} bel siana${busy ? ' · ⏳ koszenie w kolejce' : ''}${can.ok ? '' : ` · ${{ notMowSeason: 'kosi się latem', mownEnough: 'już skoszona 2×', grassTooShort: 'trawa za niska' }[can.reason] ?? ''}`}`),
              meter(m.grass, 'water')),
            el('div', { class: 'col' }, mowHand, mowMachine, btn('✖ Zlikwiduj łąkę', () => game.dispatch({ type: 'setMeadow', plotId: pid, on: false }), 'btn-tiny')));
        }) : [el('div', { class: 'note' }, 'Na łąkę potrzebna jest osobna działka (nie siedlisko). Kupisz ją w oknie Budowa → Działki.')]));

      // --- kolejka ---
      const q = farm.work.queue;
      const workerName = (id) => (id === 'farmer' ? 'ty' : id);
      queueBox.replaceChildren(
        el('p', { class: 'note' }, `Prace idą w godzinach ${data.machines.workHours[0]}:00–${data.machines.workHours[1]}:00 (nie zimą). Pracujesz ty i pomocnicy z grafikiem „pole”. Ciągnik robi jedną pracę naraz.`),
        ...(q.length ? q.map((task) => {
          const bed = task.bedId ? farm.beds.find((b) => b.id === task.bedId) : null;
          const where = task.targetFarmId ? `u sąsiada (${state.farms.find((f) => f.id === task.targetFarmId)?.owner})` : bed ? `zagon ${farm.beds.indexOf(bed) + 1}` : task.plotId ? plotDef(data, task.plotId).name : '';
          const progress = 1 - task.left / task.duration;
          const status = task.blocked === 'noFuel' ? '⛽ brak paliwa!' : task.blocked === 'broken' ? '🔧 ciągnik zepsuty' : task.status === 'running' ? `pracuje: ${workerName(task.worker)}` : 'czeka';
          return el('div', { class: 'upgrade-row' },
            el('div', { class: 'upgrade-text' }, el('b', {}, `${ACTION_ICONS[task.action]} ${ACTION_NAMES[task.action]}${task.crop ? ` – ${cropDef(data, task.crop).name}` : ''} ${task.method === 'machine' ? '🚜' : '✋'}`),
              el('div', { class: 'note' }, `${where} · ${status} · ok. ${Math.max(1, Math.round(task.left / 60 * 10) / 10)} h`), meter(progress)),
            task.service ? '' : btn('✖', () => game.dispatch({ type: 'cancelWork', taskId: task.id }), 'btn-tiny'));
        }) : [el('div', { class: 'note' }, 'Kolejka pusta.')]));
      t.setLabel('queue', `📋 Kolejka prac${q.length ? ` (${q.length})` : ''}`);
    },
  };
}

function bedTitle(state, data, farm, b) {
  const c = b.crop ? cropDef(data, b.crop) : null;
  return c ? `${c.name}: ${PHASE_NAMES[bedPhase(data, b)]} (${Math.round(Math.min(1, b.growth) * 100)}%)` : SOIL_NAMES[b.soil];
}

function bedDetails(state, data, farm, b) {
  const c = b.crop ? cropDef(data, b.crop) : null;
  const rows = [];
  if (c) {
    const y = expectedYield(state, data, farm, { ...b, growth: 1 });
    rows.push(el('div', {}, el('b', {}, `${c.icon} ${c.name}`), ` – ${PHASE_NAMES[bedPhase(data, b)]}${isReady(b) ? '' : `, wzrost ${Math.round(b.growth * 100)}%`}${b.readyDay ? `, zbiór ok. dnia ${b.readyDay}` : ''}`));
    rows.push(el('div', { class: 'note' }, `Spodziewany plon: ok. ${Math.round(y)} ${c.item === 'pumpkin' ? 'szt.' : c.item === 'cabbage' ? 'szt.' : 'kg'} (${itemLabel(data, c.item)})${b.damage > 0 ? ` · szkody ${Math.round(b.damage * 100)}%` : ''}${b.overripe > 0 ? ` · przejrzałe −${Math.round(b.overripe * 100)}%` : ''}${b.lastCrop === b.crop ? ' · ⚠️ ta sama roślina co poprzednio (−20%)' : ''}`));
  } else rows.push(el('div', {}, el('b', {}, 'Pusty zagon'), ` – ${SOIL_NAMES[b.soil]}${b.lastCrop ? ` · poprzednio: ${cropDef(data, b.lastCrop)?.name}` : ''}`));
  rows.push(el('div', { class: 'bed-meters' },
    el('span', {}, '💧 wilgoć', meter(b.moisture, b.moisture < data.crops.bed.dryThreshold ? 'low' : 'water')),
    el('span', {}, '🟫 żyzność', meter(b.fertility / data.crops.bed.maxFertility, b.fertility < 0.6 ? 'low' : '')),
    el('span', {}, '🌿 chwasty', meter(b.weeds, b.weeds > 0.3 ? 'low' : 'clean'))));
  return el('div', {}, ...rows);
}
