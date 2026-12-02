// Okno kurnika: gniazdo (zbiór, owoskop, wylęg), karmnik, zwierzęta (wiek, stan, rosół), rozbudowa.
import { el, setText } from '../dom.js';
import { section, btn, lockNote } from '../windows.js';
import { nEggs, nBags, nDays, plural, zl, VARIANT_COLORS, ACTIVITY_NAMES, ageText, variantName } from '../texts.js';
import {
  findCoop, coopLevelDef, coopOccupancy, isHenSad, isDaytimeForHens, feederCapacity, dailyFeedNeed, hasRooster, isCoopSick,
  ageLayFactor, isOld, getPrice, buildPrice, isUnlocked, unlockLevel, calendarOf,
} from '../../sim/index.js';

export function animalStatus(a, data, coop, minute) {
  const daytime = isDaytimeForHens(minute, data);
  if (a.activity === 'roof') return { text: '⛪ na dachu kościoła!', cls: 'bad' };
  if (a.brood) return { text: a.brood.eggs.length ? `🥚 wysiaduje ${nEggs(a.brood.eggs.length)}` : '🪺 kwoka – czeka na jajka', cls: 'good' };
  if (isHenSad(a, data)) return { text: `😢 smutna – głodna od ${nDays(a.hungryDays)}`, cls: 'bad' };
  if (coop && isCoopSick(coop, minute)) return { text: '🤒 chora', cls: 'warn' };
  if (a.fedToday) return { text: `😊 najedzona, ${ACTIVITY_NAMES[a.activity] ?? ''}`, cls: 'good' };
  if (a.hungryDays > 0) return { text: `😟 głodna od ${nDays(a.hungryDays)}`, cls: 'warn' };
  if (!daytime) return { text: '💤 śpi', cls: '' };
  if (coop && coop.feeder < 0.5) return { text: '🍽️ czeka na paszę', cls: 'warn' };
  return { text: '🙂 zaraz coś zje', cls: '' };
}

export function coopPanel(coopId, game) {
  const fid = () => game.playerId;
  const title = el('span');
  const statusLine = el('div', { class: 'note' });
  const nestCount = el('b');
  const nestNote = el('div', { class: 'note' });
  const eggsRow = el('div', { class: 'egg-row' });
  const collectBtn = btn('🥚 Zbierz jajka', () => game.dispatch({ type: 'collectEggs', coopId }), 'btn-primary');
  const candleBtn = btn('🔦 Prześwietl jajka', () => game.candle(coopId));
  const broodBtn = btn('🐔 Pod kwokę', () => game.dispatch({ type: 'setForHatching', coopId, target: 'broody' }));
  const incBtn = btn('🌡️ Do inkubatora', () => game.dispatch({ type: 'setForHatching', coopId, target: 'incubator' }));
  const hatchNote = el('div', { class: 'note' });
  const feederText = el('div');
  const feederFill = el('div', { class: 'meter-fill' });
  const feederNote = el('div', { class: 'note' });
  const fillOne = btn('🌾 Nasyp 1 worek', () => game.dispatch({ type: 'fillFeeder', coopId, bags: 1 }), 'btn-primary');
  const fillAll = btn('Nasyp do pełna', () => game.dispatch({ type: 'fillFeeder', coopId }));
  const animalsTitle = el('h3');
  const list = el('ul', { class: 'hen-list' });
  const rows = new Map();
  const upgradeInfo = el('div');
  const upgradeBtn = btn('🔨 Rozbuduj', () => game.dispatch({ type: 'upgradeCoop', coopId }), 'btn-primary');
  const insulateBtn = btn('🧶 Ociepl kurnik', () => game.dispatch({ type: 'buyUpgrade', item: 'insulation', coopId }));
  const roosterBtn = btn('🐓 Kup koguta', () => game.dispatch({ type: 'buyRooster', coopId }));

  const body = el('div', {},
    statusLine,
    section('Gniazdo', el('div', { class: 'row' }, el('div', {}, 'W gnieździe: ', nestCount), collectBtn), eggsRow, nestNote,
      el('div', { class: 'row buttons' }, candleBtn, broodBtn, incBtn), hatchNote),
    section('Karmnik', feederText, el('div', { class: 'meter' }, feederFill), el('div', { class: 'row buttons' }, fillOne, fillAll), feederNote),
    el('section', { class: 'panel-section' }, animalsTitle, list, el('div', { class: 'row buttons' }, roosterBtn)),
    section('Rozbudowa', upgradeInfo, el('div', { class: 'row buttons' }, upgradeBtn, insulateBtn)),
  );

  return {
    kind: `coop:${coopId}`,
    title: el('span', {}, '🐔 ', title),
    className: 'coop-window',
    body,
    refresh({ state, data, minute }) {
      const farm = state.farms.find((f) => f.id === fid());
      const coop = findCoop(farm, coopId);
      if (!coop) return;
      const lvl = coopLevelDef(data, coop);
      setText(title, `${lvl.name} (poziom ${coop.level})`);
      const notes = [];
      if (isCoopSick(coop, minute)) notes.push('🤒 Kury chorują – nie niosą się.');
      if (coop.frostUntil > minute) notes.push('🥶 Po mroźnej nocy kury niosą się słabiej.');
      if (coop.insulated) notes.push('🧶 Kurnik ocieplony.');
      if (hasRooster(farm, coop.id)) notes.push('🐓 Jest kogut – część jajek będzie zapłodniona.');
      setText(statusLine, notes.join(' '));
      statusLine.style.display = notes.length ? '' : 'none';

      const n = coop.nest.length;
      setText(nestCount, nEggs(n));
      collectBtn.disabled = n === 0;
      const sig = coop.nest.map((e) => (e.candled ? (e.fertile ? 'F' : 'x') : '?')).join('');
      if (eggsRow.dataset.sig !== sig) {
        eggsRow.dataset.sig = sig;
        eggsRow.replaceChildren(...coop.nest.slice(0, 30).map((e) => el('span', { class: `mini-egg ${e.candled ? (e.fertile ? 'fertile' : 'blind') : ''}`, title: e.candled ? (e.fertile ? 'zapłodnione' : 'niezapłodnione') : 'nieprześwietlone' })));
      }
      const spoilMin = data.balance.eggs.spoilAfterDays * data.balance.time.minutesPerDay;
      if (n > 0) {
        const oldest = Math.min(...coop.nest.map((e) => e.laidAt));
        const hours = Math.ceil(Math.max(0, spoilMin - (state.time.minute - oldest)) / 60);
        setText(nestNote, hours <= 12 ? `⚠️ Najstarsze jajko zepsuje się za ok. ${hours} h – zbierz je!` : `Niezebrane jajka psują się po ${nDays(data.balance.eggs.spoilAfterDays)}.`);
        nestNote.classList.toggle('warn', hours <= 12);
      } else {
        setText(nestNote, 'Kury chodzą do gniazda głównie rano (ok. 7:00–11:00).');
        nestNote.classList.remove('warn');
      }
      // owoskop i wylęg
      const candlerLvl = unlockLevel(data, 'candler');
      candleBtn.disabled = !farm.upgrades.candler || n === 0;
      candleBtn.title = farm.upgrades.candler ? 'Pokaże, które jajka są zapłodnione' : farm.level >= candlerLvl ? 'Kup owoskop w sklepie' : `Owoskop od poziomu ${candlerLvl}`;
      const candled = coop.nest.filter((e) => e.candled);
      const fertileKnown = candled.filter((e) => e.fertile).length;
      broodBtn.disabled = n === 0 || (candled.length > 0 && fertileKnown === 0);
      incBtn.style.display = farm.upgrades.incubator ? '' : 'none';
      incBtn.disabled = n === 0 || farm.incubator.eggs.length >= data.balance.hatching.incubatorCapacity;
      const hn = [];
      if (!hasRooster(farm, coop.id)) hn.push('Bez koguta żadne jajko nie wykluje się w pisklę.');
      else if (candled.length) hn.push(`Prześwietlone: ${fertileKnown} z ${candled.length} zapłodnionych – do wylęgu pójdą tylko one.`);
      else hn.push('Jajka nieprześwietlone idą do wylęgu „w ciemno” – część się nie wykluje.');
      if (farm.incubator.eggs.length) {
        const h = Math.max(0, Math.ceil((farm.incubator.hatchAt - minute) / 60));
        hn.push(`Inkubator: ${nEggs(farm.incubator.eggs.length)}, wylęg za ok. ${h} h.`);
      }
      setText(hatchNote, hn.join(' '));

      // karmnik
      const cap = feederCapacity(data, farm, coop);
      const cal = calendarOf(minute, data);
      const animals = farm.animals.filter((a) => a.coopId === coop.id);
      const perDay = animals.reduce((s, a) => s + dailyFeedNeed(data, farm, a, cal.season), 0) || 1;
      setText(feederText, `Pasza w karmniku: ${Math.round(coop.feeder)} / ${cap} ${plural(cap, 'porcja', 'porcje', 'porcji')}` + (coop.feeder < 0.5 ? ' – karmnik jest pusty!' : ` – wystarczy na ok. ${nDays(Math.floor(coop.feeder / perDay))}`));
      feederFill.style.width = `${Math.min(100, (100 * coop.feeder) / cap)}%`;
      feederFill.classList.toggle('low', coop.feeder < perDay * 2);
      const perBag = data.balance.feed.portionsPerBag;
      const fits = Math.floor((cap - coop.feeder) / perBag + 1e-9);
      const bags = farm.inventory.feed;
      fillOne.disabled = fits <= 0 || bags <= 0;
      fillAll.disabled = fits <= 1 || bags <= 1;
      setText(feederNote, bags > 0 ? `Masz ${nBags(bags)} paszy (1 worek = ${perBag} porcji). ${cal.season.feedFactor > 1 ? `${cal.season.name}: kury jedzą więcej.` : 'Kura zjada ok. 1 porcję dziennie.'}` : 'Nie masz paszy – kup worki w sklepie we wsi.');
      feederNote.classList.toggle('warn', bags === 0);

      // zwierzęta
      setText(animalsTitle, `Zwierzęta (${coopOccupancy(farm, coop.id)}/${lvl.capacity} miejsc${animals.some((a) => a.stage === 'chick') ? ', pisklęta się nie liczą' : ''})`);
      const ids = new Set(animals.map((a) => a.id));
      for (const [id, row] of rows) if (!ids.has(id)) { row.remove(); rows.delete(id); }
      for (const a of animals) {
        if (!rows.has(a.id)) {
          const status = el('span', { class: 'hen-status' });
          const age = el('span', { class: 'hen-variant' });
          const sellBtn = el('button', { class: 'btn btn-tiny', title: 'Sprzedaj w sklepie', onclick: () => game.sellAnimal(a.id) }, '');
          const row = el('li', {}, el('span', { class: 'hen-dot', style: `background:${a.stage === 'chick' ? '#f7d34a' : VARIANT_COLORS[a.variant] ?? '#c4592e'}` }),
            el('b', { class: 'hen-name' }), age, status, sellBtn);
          rows.set(a.id, row);
          list.append(row);
        }
        const row = rows.get(a.id);
        const icon = a.stage === 'chick' ? '🐥' : a.sex === 'rooster' ? '🐓' : '';
        setText(row.querySelector('.hen-name'), `${icon} ${a.name}`.trim());
        setText(row.querySelector('.hen-variant'), ` ${a.stage === 'chick' ? `(${nDays(a.ageDays)})` : `(${variantName(a)}, ${ageText(a.ageDays)}${isOld(data, a) ? `, nieśność ${Math.round(ageLayFactor(data, a) * 100)}%` : ''})`}`);
        const st = animalStatus(a, data, coop, minute);
        const status = row.querySelector('.hen-status');
        setText(status, st.text);
        status.className = `hen-status ${st.cls}`;
        const sell = row.querySelector('.btn-tiny');
        const item = a.stage === 'chick' ? 'chick' : a.sex === 'rooster' ? 'rooster' : 'oldHen';
        setText(sell, `${item === 'oldHen' ? '🍲 na rosół' : 'sprzedaj'} ${zl(getPrice(state, data, 'shop', item, farm.id, 'sell'))}`);
        sell.disabled = !!a.brood || a.activity === 'roof';
      }
      const roosterLvl = unlockLevel(data, 'rooster');
      roosterBtn.style.display = hasRooster(farm, coop.id) ? 'none' : '';
      roosterBtn.disabled = !isUnlocked(data, farm, 'rooster') || farm.cash < getPrice(state, data, 'shop', 'rooster', farm.id, 'buy');
      setText(roosterBtn, isUnlocked(data, farm, 'rooster') ? `🐓 Kup koguta (${zl(getPrice(state, data, 'shop', 'rooster', farm.id, 'buy'))})` : `🐓 Kogut – od poziomu ${roosterLvl}`);

      // rozbudowa
      const next = data.buildings.coop.levels[coop.level];
      if (next) {
        const price = buildPrice(data, farm, next.cost);
        const unlocked = isUnlocked(data, farm, next.unlock);
        upgradeInfo.replaceChildren(el('span', {}, `Następny poziom: ${next.name} – ${next.capacity} miejsc, karmnik ${next.feederCapacityPortions} porcji. Koszt: ${zl(price)}. `), unlocked ? null : lockNote(unlockLevel(data, next.unlock)));
        upgradeBtn.style.display = '';
        upgradeBtn.disabled = !unlocked || farm.cash < price;
        setText(upgradeBtn, `🔨 Rozbuduj (${zl(price)})`);
      } else {
        upgradeInfo.replaceChildren(el('span', {}, 'To już największy kurnik. Kolejny możesz postawić w oknie Budowy.'));
        upgradeBtn.style.display = 'none';
      }
      const insLvl = unlockLevel(data, 'insulation');
      insulateBtn.style.display = coop.insulated ? 'none' : '';
      insulateBtn.disabled = !isUnlocked(data, farm, 'insulation') || farm.cash < getPrice(state, data, 'shop', 'insulation', farm.id, 'buy');
      setText(insulateBtn, isUnlocked(data, farm, 'insulation') ? `🧶 Ociepl (${zl(getPrice(state, data, 'shop', 'insulation', farm.id, 'buy'))})` : `🧶 Ocieplenie – od poziomu ${insLvl}`);
    },
  };
}
