// Okno pasieki (etap 5): karty uli (siła rodziny, nastrój, zapasy, matka, miód wg rodzaju, choroba, ryzyko rójki)
// z akcjami (przegląd, miodobranie, dokarmianie, wylotek, leczenie, nowa matka) oraz sprawy całej pasieki:
// rój do złapania, poidło dla pszczół, co kwitnie w okolicy, strój, słoiki, syrop, zakup rodziny.
import { el } from '../dom.js';
import { section, btn, tabs } from '../windows.js';
import { harvestHoney, catchSwarm } from '../branchActions.js';
import { zl } from '../texts.js';
import { itemLabel } from '../farmText.js';
import { BEE_SEASON_TIPS, bar, honeyChip, rarityTag, kg, pct, seasonOf } from '../branchText.js';
import {
  findBuilding, hiveHoney, dominantHoney, forageSources, queenDef, maxColonies, freeHiveSlot, calendarOf, dayOf, formatClock,
  isUnlocked, unlockHint,
} from '../../sim/index.js';
import { deviceSection } from './automation.js';

/** Nazwa ula: „Ul 2” albo „Pawilon, miejsce 3”. */
export function hiveLabel(data, farm, h) {
  const b = findBuilding(farm, h.buildingId);
  if (!b) return 'Ul';
  if ((data.buildings[b.type]?.colonies ?? 1) > 1) {
    const n = farm.buildings.filter((x) => x.type === b.type).indexOf(b) + 1;
    return `${data.buildings[b.type].name}${n > 1 ? ` ${n}` : ''}, miejsce ${h.slot + 1}`;
  }
  return `Ul ${farm.buildings.filter((x) => data.buildings[x.type]?.colonies === 1).indexOf(b) + 1}`;
}

/** Ile słoików da miodobranie (ręcznie albo miodarką). */
function harvestJars(data, h, extractor) {
  const H = data.bees.harvest;
  const total = hiveHoney(h);
  if (total < H.minKg) return 0;
  return Math.round((Math.max(0, total - H.leaveKg) * (extractor ? H.extractorFactor : H.handFactor)) / H.jarKg);
}

export function apiaryPanel(game, { buildingId = null, hiveId = null } = {}) {
  const alert = el('div');
  const hivesBox = el('div', { class: 'hive-list' });
  const apiary = el('div');
  const honey = el('div');
  const dev = deviceSection(game, 'apiary'); // etap 5.1: podkarmiaczki, poidło, siatka antyrojowa
  const t = tabs([
    { id: 'hives', label: '🐝 Ule', body: hivesBox },
    { id: 'apiary', label: '🏡 Pasieka', body: el('div', { class: 'split' }, apiary, dev.node) },
    { id: 'honey', label: '🍯 Miód', body: honey },
  ]);
  const queenPick = {}; // hiveId → wybrana rasa nowej matki
  let colonyQueen = 'carnica';
  let sig = '';
  const focusB = buildingId;
  const b0 = buildingId ? findBuilding(game.player, buildingId) : null;

  return {
    kind: 'apiary',
    title: `🐝 ${b0 ? game.data.buildings[b0.type].name : 'Pasieka'}`,
    className: 'apiary-window branch-window',
    body: el('div', {}, alert, t.node),
    refresh({ state, data }) {
      const farm = game.player;
      dev.refresh({ data });
      const now = state.time.minute;
      const cal = calendarOf(now, data);
      const season = cal.season.id;
      const today = dayOf(now, data);
      const hives = farm.hives ?? [];
      const s = JSON.stringify([hives, farm.swarm, farm.beeWater, farm.inventory, farm.upgrades, Math.floor(farm.cash), Math.floor(now / 60), farm.buildings.length, farm.development?.owned, queenPick, colonyQueen]);
      if (s === sig) return;
      sig = s;
      const B = data.bees;
      const suit = Boolean(farm.upgrades?.beeSuit);
      const extractor = isUnlocked(data, farm, 'extractor');
      const jars = Math.floor(farm.inventory.jar ?? 0);

      // ---- rój! ----
      const sw = farm.swarm;
      if (sw && now >= sw.at && now < sw.until) {
        const catchBtn = btn('🐝 Łap rój do ula!', () => catchSwarm(game), 'btn-primary');
        const slot = freeHiveSlot(data, farm) && hives.length < maxColonies(data, farm);
        catchBtn.disabled = !slot;
        alert.replaceChildren(el('div', { class: 'swarm-alert' },
          el('b', {}, `🌳 Rój wisi na drzewie! Do ${formatClock(sw.until, data)} możesz go złapać.`),
          el('div', { class: 'note' }, slot ? 'Wolny ul czeka – złapany rój to darmowa nowa rodzina.' : 'Nie masz wolnego ula! Postaw ul (Budowa) albo rój odleci.'),
          el('div', { class: 'row buttons' }, catchBtn, slot ? '' : btn('🔨 Postaw ul', () => game.placeBuilding('hive'), 'btn-small'),
            btn('👀 Pokaż rój', () => { game.windows.close(); game.view.focusOn('swarm', 24); }, 'btn-small'))));
      } else if (sw && now < sw.at) {
        alert.replaceChildren(el('div', { class: 'note warn' }, `⚠️ Rodzina w „${hiveLabel(data, farm, hives.find((h) => h.id === sw.hiveId) ?? {})}” szykuje się do rójki – ok. ${formatClock(sw.at, data)} rój wyleci.`));
      } else alert.replaceChildren();

      // ---- karty uli ----
      const own = farm.buildings.filter((b) => data.buildings[b.type]?.colonies);
      const empty = [];
      for (const b of own) {
        const n = data.buildings[b.type].colonies;
        const used = hives.filter((h) => h.buildingId === b.id).length;
        if (used < n) empty.push({ b, free: n - used });
      }
      const sorted = [...hives].sort((a, b) => (b.buildingId === focusB) - (a.buildingId === focusB) || (b.id === hiveId) - (a.id === hiveId));
      hivesBox.replaceChildren(
        el('div', { class: 'note' }, `${seasonOf(data, season).icon} ${BEE_SEASON_TIPS[season]}`),
        suit ? '' : el('div', { class: 'note warn' }, '🥼 Bez stroju pszczelarskiego nie zrobisz przeglądu ani miodobrania. Kup go w zakładce „Pasieka”.'),
        ...(sorted.length ? sorted.map((h) => hiveCard(game, state, data, farm, h, { today, season, suit, extractor, jars, focus: h.id === hiveId || h.buildingId === focusB, queenPick, changed: () => { sig = ''; } }))
          : [el('div', { class: 'note' }, 'Nie masz jeszcze rodzin pszczelich. Kup rodzinę albo złap rój (zakładka „Pasieka”).')]),
        empty.length ? el('div', { class: 'note' }, `Wolne miejsca: ${empty.map((e) => `${data.buildings[e.b.type].name}${e.free > 1 ? ` ×${e.free}` : ''}`).join(', ')} – kup rodzinę albo złap rój.`) : '');
      t.setLabel('hives', `🐝 Ule (${hives.length})`);

      // ---- pasieka: poidło, pożytek, sprzęt, zakup rodziny ----
      const W = B.water;
      const water = farm.beeWater ?? 1;
      const waterBtn = btn('💧 Dolej wody pszczołom', () => {
        const r = game.dispatch({ type: 'waterBees' });
        if (r.ok) game.toasts.show('💧 Poidło pełne – pszczoły piją z kamyków.', 'good', 2000);
      }, 'btn-primary');
      waterBtn.disabled = !hives.length || water >= 0.95;
      const sources = forageSources(state, data, farm);
      const total = Object.values(sources).reduce((a, v) => a + v, 0);
      const need = Math.max(B.forage.minNeed, B.forage.perColonyNeed * hives.length);
      const forage = Object.entries(sources).filter(([, v]) => v > 0.005).sort((a, b) => b[1] - a[1]);
      const harvestAll = btn(`🍯 Miodobranie ze wszystkich (${extractor ? 'miodarka' : 'ręcznie'})`, () => harvestHoney(game, null), 'btn-primary');
      const allJars = hives.reduce((a, h) => a + harvestJars(data, h, extractor), 0);
      harvestAll.disabled = !suit || !B.harvest.seasons.includes(season) || !allJars || jars < 1;
      const feedAll = btn(`🧴 Dokarm słabe rodziny (${zl(B.feeding.syrupCost)}/porcję albo syrop z zapasu)`, () => {
        const r = game.dispatch({ type: 'feedBees' });
        if (r.ok) game.toasts.show(`🧴 Dokarmiono: ${r.events[0].portions} porcji syropu.`, 'good');
      });
      feedAll.disabled = !B.feeding.seasons.includes(season) || !hives.some((h) => h.stores < B.feeding.winterNeed);
      const upgradeBtn = (item) => {
        const d = data.items[item];
        const price = data.balance.shop.sells[item];
        const owned = farm.upgrades?.[item];
        const b2 = btn(owned ? `✔ ${d.icon} ${d.name}` : `${d.icon} ${d.name} (${zl(price)})`, () => game.dispatch({ type: 'buyUpgrade', item }), owned ? 'btn-small' : 'btn-small btn-primary');
        b2.disabled = owned || farm.cash < price || !isUnlocked(data, farm, d.unlock);
        b2.title = d.desc;
        return b2;
      };
      const jarPrice = data.balance.shop.sells.jar;
      const buyJars = (n) => {
        const b2 = btn(`🫙 +${n} słoików (${zl(jarPrice * n)})`, () => game.dispatch({ type: 'buy', item: 'jar', qty: n }), 'btn-small');
        b2.disabled = farm.cash < jarPrice * n;
        return b2;
      };
      const syrupPrice = data.balance.shop.sells.syrup;
      const buySyrup = btn(`🧴 Syrop (${zl(syrupPrice)})`, () => game.dispatch({ type: 'buy', item: 'syrup', qty: 1 }), 'btn-small');
      buySyrup.disabled = farm.cash < syrupPrice;
      // zakup rodziny (pakiet pszczeli z matką)
      const max = maxColonies(data, farm);
      const slot = freeHiveSlot(data, farm);
      const queens = Object.entries(data.breeds.queens).filter(([, q]) => q.rarity !== 'legendary' && (q.shop || isUnlocked(data, farm, 'queens')));
      if (!queens.some(([id]) => id === colonyQueen)) colonyQueen = 'carnica';
      const qSel = el('select', { class: 'crop-select', onchange: (e) => { colonyQueen = e.target.value; sig = ''; } },
        ...queens.map(([id, q]) => el('option', { value: id, selected: id === colonyQueen || null }, `👑 ${q.name}${id === 'carnica' ? '' : ` (+${zl(q.price)})`}`)));
      const colonyPrice = B.prices.colony + (colonyQueen === 'carnica' ? 0 : data.breeds.queens[colonyQueen].price);
      const buyCol = btn(`🛒 Kup rodzinę (${zl(colonyPrice)})`, () => {
        const r = game.dispatch({ type: 'buyColony', queen: colonyQueen });
        if (r.ok) game.toasts.show('🐝 Nowa rodzina zamieszkała w ulu! Bzzz…', 'good');
      }, 'btn-primary');
      buyCol.disabled = !isUnlocked(data, farm, 'bees') || !slot || hives.length >= max || farm.cash < colonyPrice;
      const hiveDef = data.buildings.hive;
      const buildHive = btn(`🔨 Postaw ul (${zl(hiveDef.levels[0].cost)})`, () => game.placeBuilding('hive'), 'btn-small');
      buildHive.disabled = !isUnlocked(data, farm, hiveDef.unlock) || farm.cash < hiveDef.levels[0].cost;
      apiary.replaceChildren(
        section('💧 Poidło dla pszczół', bar('woda', water, water < 0.3 ? 'low' : 'water'),
          el('div', { class: `note ${water <= 0 && W.seasons.includes(season) ? 'warn' : ''}` }, W.seasons.includes(season)
            ? `Pszczoły wypijają ok. ${pct(W.perDay)} poidła dziennie. Puste poidło = mniej miodu i nerwowe rodziny.${farm.features?.some((f) => f.type === 'pond') ? ' Staw obok – woda schodzi wolniej.' : ''}`
            : 'Zimą pszczoły nie piją z poidła.'),
          el('div', { class: 'row buttons' }, waterBtn)),
        section('🌼 Co kwitnie w okolicy', forage.length ? el('div', { class: 'forage-list' }, ...forage.map(([type, v]) => el('div', { class: 'forage-row' }, honeyChip(data, type), bar('', v / Math.max(0.01, B.forage.max), '')))) : el('div', { class: 'note' }, 'Teraz nic nie kwitnie.'),
          el('div', { class: `note ${total < need ? 'warn' : ''}` }, `Pożytek: ${Math.round(total * 100)} na ${hives.length} ${hives.length === 1 ? 'rodzinę' : 'rodzin'} (potrzeba ok. ${Math.round(need * 100)}). Zasiej grykę albo rzepak, posadź lipy i akacje – będzie więcej i droższego miodu.`)),
        section('🧰 Sprzęt i zapasy',
          el('div', { class: 'inv-list' },
            el('span', { class: 'inv-item' }, `${itemLabel(data, 'jar')}: ${jars}`),
            el('span', { class: 'inv-item' }, `${itemLabel(data, 'syrup')}: ${Math.floor(farm.inventory.syrup ?? 0)}`),
            el('span', { class: 'inv-item' }, `🌀 Miodarka: ${extractor ? 'tak' : 'nie'}`)),
          el('div', { class: 'row buttons' }, upgradeBtn('beeSuit'), upgradeBtn('smoker'), buyJars(10), buyJars(24), buySyrup),
          extractor ? '' : el('div', { class: 'note' }, `Bez miodarki wyciskasz ręcznie: ${Math.round(B.harvest.handFactor * 100)}% miodu. Miodarka: `, unlockHint(data, 'extractor'))),
        section('🍯 Cała pasieka', el('div', { class: 'row buttons' }, harvestAll, feedAll),
          el('div', { class: 'note' }, B.harvest.seasons.includes(season) ? `Miodobranie: ok. ${allJars} słoików (masz ${jars} pustych słoików).` : 'Zimą miodu się nie odbiera.')),
        section('🐝 Nowa rodzina', el('div', { class: 'note' }, `Rodziny: ${hives.length}/${max} (więcej: większa pasieka w Rozwoju).${slot ? '' : ' Brak wolnego ula – postaw ul albo pawilon.'}`),
          el('div', { class: 'row buttons' }, qSel, buyCol, buildHive),
          isUnlocked(data, farm, 'queens') ? '' : el('div', { class: 'note' }, 'Rasowe matki (środkowoeuropejska, Buckfast): ', unlockHint(data, 'queens'))));

      // ---- miód w spiżarni ----
      const types = Object.entries(B.honeyTypes);
      honey.replaceChildren(
        el('div', { class: 'honey-shelf' }, ...types.map(([type, d]) => el('div', { class: `honey-jar ${(farm.inventory[d.item] ?? 0) > 0 ? '' : 'empty'}` },
          el('div', { class: 'jar', style: `background:${d.color}` }, d.icon), el('b', {}, d.name), el('span', {}, `${Math.floor(farm.inventory[d.item] ?? 0)} słoików`)))),
        el('div', { class: 'inv-list' }, el('span', { class: 'inv-item' }, `${itemLabel(data, 'wax')}: ${kg(farm.inventory.wax ?? 0)}`), el('span', { class: 'inv-item' }, `${itemLabel(data, 'pollen')}: ${Math.floor(farm.inventory.pollen ?? 0)}`)),
        el('p', { class: 'note' }, 'Miód długo się przechowuje i zimą drożeje. Sprzedasz go na targu, u Krysi, na stoisku przy drodze i w zamówieniach.'),
        el('div', { class: 'row buttons' }, btn('📖 Księga miodów', () => game.openBook('honey'), 'btn-small'),
          farm.buildings.some((b) => b.type === 'roadStand') ? btn('🧺 Stoisko przy drodze', () => game.openStand(), 'btn-small') : ''));
    },
  };
}

function hiveCard(game, state, data, farm, h, { today, season, suit, extractor, jars, focus, queenPick, changed }) {
  const B = data.bees;
  const now = state.time.minute;
  const q = queenDef(data, h.queen.breed);
  const sick = h.sickUntil > now;
  const total = hiveHoney(h);
  const swarmRisk = B.swarm.seasons.includes(season) && h.strength >= B.swarm.minStrength;
  const calm = (h.calmUntil ?? 0) > now;
  const old = h.queen.ageDays > B.queen.weakAfterDays;
  const inspected = h.inspectedDay === today;

  const inspect = btn('🔍 Przegląd', () => {
    const r = game.dispatch({ type: 'inspectHive', hiveId: h.id });
    if (r.ok) {
      const e = r.events[0];
      game.toasts.show(`🔍 ${hiveLabel(data, farm, h)}: siła ${pct(e.strength)}, miodu ok. ${kg(e.honeyKg)}, zapasy ${kg(e.stores)}${e.sick ? ' – CHOROBA!' : ''}${e.swarmRisk ? ' – nastrój rojowy, uważaj!' : ''}`, e.sick ? 'warn' : 'good', 4500);
    }
  }, 'btn-small');
  inspect.disabled = !suit || inspected || !B.inspect.seasons.includes(season);
  inspect.title = inspected ? 'Dziś już przeglądany' : !B.inspect.seasons.includes(season) ? 'Zimą nie otwieramy uli' : 'Przegląd zmniejsza ryzyko rójki na kilka dni';
  const jarsHand = Math.round((Math.max(0, total - B.harvest.leaveKg) * B.harvest.handFactor) / B.harvest.jarKg);
  const jarsMachine = Math.round((Math.max(0, total - B.harvest.leaveKg) * B.harvest.extractorFactor) / B.harvest.jarKg);
  const harvest = btn(`🍯 Miodobranie (${extractor ? jarsMachine : jarsHand} sł.)`, () => harvestHoney(game, h.id), 'btn-small btn-primary');
  harvest.disabled = !suit || !B.harvest.seasons.includes(season) || total < B.harvest.minKg || jars < 1;
  harvest.title = `Ręcznie: ${jarsHand} słoików · miodarką: ${jarsMachine}`;
  const feed = btn('🧴 Dokarm', () => game.dispatch({ type: 'feedBees', hiveId: h.id }), 'btn-small');
  feed.disabled = !B.feeding.seasons.includes(season) || h.stores >= B.colony.maxStores;
  const entrance = btn(h.entranceReduced ? '🚪 Otwórz wylotek' : '🚪 Zwęź wylotek', () => game.dispatch({ type: 'setEntrance', hiveId: h.id, reduced: !h.entranceReduced }), 'btn-small');
  entrance.title = 'Zwężony wylotek chroni przed szerszeniami i myszami, ale latem trochę mniej miodu.';
  const treat = sick ? btn(`💉 Lecz (${zl(B.threats.treatCost)})`, () => game.dispatch({ type: 'treatBees', hiveId: h.id }), 'btn-small btn-danger') : '';
  // nowa matka
  const queens = Object.entries(data.breeds.queens).filter(([, x]) => x.rarity !== 'legendary' && (x.shop || isUnlocked(data, farm, 'queens')));
  const pickId = queenPick[h.id] ?? queens[0]?.[0];
  const qSel = el('select', { class: 'crop-select', onchange: (e) => { queenPick[h.id] = e.target.value; changed(); } },
    ...queens.map(([id, x]) => el('option', { value: id, selected: id === pickId || null }, `${x.name} (${zl(x.price)})`)));
  const replace = btn('👑 Nowa matka', () => {
    const r = game.dispatch({ type: 'replaceQueen', hiveId: h.id, breed: qSel.value });
    if (r.ok) game.toasts.show(`👑 Nowa matka: ${data.breeds.queens[qSel.value].name}${r.events[0].isNew ? ' – nowa rasa w Księdze!' : ''}`, 'good');
  }, 'btn-small');

  const honeyTypes = Object.entries(h.honey ?? {}).filter(([, v]) => v >= 0.05).sort((a, b) => b[1] - a[1]);
  const dom = dominantHoney(data, h);
  const flags = [
    sick ? '🤒 choroba – lecz!' : '',
    swarmRisk && !calm ? '🐝 silna – może się wyroić (zrób przegląd)' : '',
    calm ? '😌 po przeglądzie – spokojna' : '',
    h.stores < B.feeding.winterNeed && ['autumn', 'winter'].includes(season) ? `⚠️ mało zapasów na zimę (potrzeba ${B.feeding.winterNeed} kg)` : '',
    h.entranceReduced ? '🚪 wylotek zwężony' : '',
    old ? '👵 stara matka – rodzina słabnie' : '',
  ].filter(Boolean);
  return el('div', { class: `hive-card ${focus ? 'focus' : ''} ${sick ? 'sick' : ''}` },
    el('div', { class: 'hive-head' },
      el('b', {}, `🐝 ${hiveLabel(data, farm, h)}`),
      el('span', { class: 'note' }, `${h.origin === 'swarm' ? 'z roju · ' : ''}dała już ${kg(h.honeyTotal ?? 0)} miodu`),
      btn('👀', () => { game.windows.close(); game.view.focusOn(h.buildingId, 18); }, 'btn-small')),
    el('div', { class: 'hive-meters' },
      bar('💪 siła', h.strength, h.strength < 0.3 ? 'low' : 'clean'),
      bar('😊 nastrój', h.mood ?? 0.8, (h.mood ?? 0.8) < 0.4 ? 'low' : ''),
      bar(`🍯 zapasy ${kg(h.stores)}`, h.stores / B.colony.maxStores, h.stores < B.feeding.winterNeed ? 'low' : '')),
    el('div', { class: 'hive-queen' }, `👑 Matka: ${q.name}`, rarityTag(data, q.rarity), ` · ${h.queen.ageDays} dni`),
    el('div', { class: 'hive-honey' }, total > 0
      ? [`W nadstawkach ${kg(total)}: `, ...honeyTypes.slice(0, 4).map(([type, v]) => honeyChip(data, type, kg(v))), dom ? el('span', { class: 'note' }, ` → słoiki: ${data.bees.honeyTypes[dom].name.toLowerCase()}`) : '']
      : el('span', { class: 'note' }, 'Miodu w nadstawkach jeszcze nie ma.')),
    flags.length ? el('div', { class: `note ${sick ? 'warn' : ''}` }, flags.join(' · ')) : '',
    el('div', { class: 'note' }, inspected ? '🔍 Przegląd: dziś' : h.inspectedDay ? `🔍 Ostatni przegląd: dzień ${h.inspectedDay}` : '🔍 Jeszcze nie przeglądany'),
    el('div', { class: 'row buttons' }, inspect, harvest, feed, entrance, treat),
    el('div', { class: 'row buttons' }, qSel, replace));
}

