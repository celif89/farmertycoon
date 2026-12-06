// Okno kurnika – zakładki: Opieka (gniazdo, karmnik, woda, czystość), Zwierzęta, Hodowla, Rozbudowa.
import { el, setText } from '../dom.js';
import { section, btn, lockNote, tabs } from '../windows.js';
import { nEggs, nBags, nDays, plural, zl, ACTIVITY_NAMES, ageText, animalKind, animalColor, rarityInfo } from '../texts.js';
import {
  findCoop, coopLevelDef, coopOccupancy, isHenSad, isDaytimeForHens, feederCapacity, dailyFeedNeed, hasRooster, isCoopSick,
  ageLayFactor, isOld, getPrice, buildPrice, isUnlocked, unlockLevel, unlockHint, calendarOf, isCoopDirty, isCoopClean, roostersIn,
  maxBroodEggs, canPlace, rarityRank,
} from '../../sim/index.js';
import { deviceSection } from './automation.js';

export function animalStatus(a, data, coop, minute) {
  const daytime = isDaytimeForHens(minute, data);
  if (a.activity === 'roof') return { text: '⛪ na dachu kościoła!', cls: 'bad' };
  if (a.brood) return { text: a.brood.eggs.length ? `🥚 wysiaduje ${nEggs(a.brood.eggs.length)}` : '🪺 kwoka – czeka na jajka', cls: 'good' };
  if (isHenSad(a, data)) return { text: `😢 głodna od ${nDays(a.hungryDays)}`, cls: 'bad' };
  if (coop && isCoopSick(coop, minute)) return { text: '🤒 chora', cls: 'warn' };
  if (a.fedToday) return { text: `😊 ${ACTIVITY_NAMES[a.activity] ?? 'najedzona'}`, cls: 'good' };
  if (a.hungryDays > 0) return { text: `😟 głodna od ${nDays(a.hungryDays)}`, cls: 'warn' };
  if (!daytime) return { text: '💤 śpi', cls: '' };
  if (coop && coop.feeder < 0.5) return { text: '🍽️ czeka na paszę', cls: 'warn' };
  return { text: '🙂 zaraz coś zje', cls: '' };
}

/** Pasek z opisem (woda / czystość / karmnik). */
function meterRow(icon, label) {
  const text = el('span', { class: 'care-text' });
  const fill = el('div', { class: 'meter-fill' });
  const button = el('span');
  const row = el('div', { class: 'care-row' }, el('span', { class: 'care-icon', title: label }, icon), el('div', { class: 'care-mid' }, text, el('div', { class: 'meter' }, fill)), button);
  return { row, text, fill, button };
}

export function coopPanel(coopId, game, initialTab) {
  const title = el('span');
  const statusLine = el('div', { class: 'note' });

  // ---------- Opieka ----------
  const nestCount = el('b');
  const nestNote = el('div', { class: 'note' });
  const eggsRow = el('div', { class: 'egg-row' });
  const collectBtn = btn('🥚 Zbierz', () => game.dispatch({ type: 'collectEggs', coopId }), 'btn-primary');
  const feed = meterRow('🌾', 'Karmnik');
  const fillOne = btn('+1 worek', () => game.dispatch({ type: 'fillFeeder', coopId, bags: 1 }), 'btn-small btn-primary');
  const fillAll = btn('do pełna', () => game.dispatch({ type: 'fillFeeder', coopId }), 'btn-small');
  feed.button.append(fillOne, fillAll);
  const water = meterRow('💧', 'Poidło');
  const waterBtn = btn('Nalej', () => game.dispatch({ type: 'refillWater', coopId }), 'btn-small btn-primary');
  water.button.append(waterBtn);
  const clean = meterRow('🧹', 'Czystość');
  const cleanBtn = btn('Posprzątaj', () => game.cleanCoop(coopId), 'btn-small btn-primary');
  clean.button.append(cleanBtn);
  const careNote = el('div', { class: 'note' });
  const dev = deviceSection(game, coopId); // etap 5.1: sprzęt automatyzujący
  // etap 5.1: na szerokim oknie opieka i automatyka stoją obok siebie (.split)
  const careBody = el('div', { class: 'split' },
    el('div', {},
      el('div', { class: 'row' }, el('div', {}, '🪺 W gnieździe: ', nestCount), collectBtn), eggsRow, nestNote,
      el('div', { class: 'care-list' }, feed.row, water.row, clean.row), careNote),
    dev.node);

  // ---------- Zwierzęta ----------
  const animalsTitle = el('div', { class: 'note' });
  const list = el('ul', { class: 'hen-list' });
  const rows = new Map();
  const animalsBody = el('div', {}, animalsTitle, list);

  // ---------- Hodowla ----------
  const breedInfo = el('div', { class: 'note' });
  const candleBtn = btn('🔦 Prześwietl', () => game.candle(coopId));
  const broodBtn = btn('🐔 Pod kwokę', () => game.dispatch({ type: 'setForHatching', coopId, target: 'broody' }), 'btn-primary');
  const incBtn = btn('🌡️ Do inkubatora', () => game.dispatch({ type: 'setForHatching', coopId, target: 'incubator' }));
  const hatchNote = el('div', { class: 'note' });
  const roosterInfo = el('div');
  const roosterBtn = btn('🐓 Kup koguta', () => game.dispatch({ type: 'buyRooster', coopId }));
  const breedBody = el('div', {},
    section('Koguty', roosterInfo, el('div', { class: 'row buttons' }, roosterBtn)),
    section('Wylęg', breedInfo, el('div', { class: 'row buttons' }, candleBtn, broodBtn, incBtn), hatchNote));

  // ---------- Rozbudowa ----------
  const upgradeInfo = el('div');
  const upgradeBtn = btn('🔨 Rozbuduj', () => game.dispatch({ type: 'upgradeCoop', coopId }), 'btn-primary');
  const insulateBtn = btn('🧶 Ociepl kurnik', () => game.dispatch({ type: 'buyUpgrade', item: 'insulation', coopId }));
  const showBtn = btn('👀 Pokaż na mapie', () => { game.windows.close(); game.view.focusOn(coopId, 22); });
  const buildBody = el('div', {}, upgradeInfo, el('div', { class: 'row buttons' }, upgradeBtn, insulateBtn, showBtn));

  const t = tabs([
    { id: 'care', label: '🧺 Opieka', body: careBody },
    { id: 'animals', label: '🐔 Zwierzęta', body: animalsBody },
    { id: 'breed', label: '🐣 Hodowla', body: breedBody },
    { id: 'build', label: '🔨 Rozbudowa', body: buildBody },
  ], { initial: initialTab });

  const body = el('div', {}, statusLine, t.node);

  return {
    kind: `coop:${coopId}`,
    title: el('span', {}, '🐔 ', title),
    className: 'coop-window',
    body,
    refresh({ state, data, minute }) {
      const farm = game.player;
      const coop = findCoop(farm, coopId);
      if (!coop) return;
      dev.refresh({ data });
      const lvl = coopLevelDef(data, coop);
      const idx = farm.coops.indexOf(coop);
      setText(title, `${farm.coops.length > 1 ? `Kurnik ${idx + 1}: ` : ''}${lvl.name}`);
      const notes = [];
      if (isCoopSick(coop, minute)) notes.push('🤒 Kury chorują – nie niosą się.');
      if (coop.frostUntil > minute) notes.push('🥶 Po mroźnej nocy niosą się słabiej.');
      if (coop.insulated) notes.push('🧶 Ocieplony.');
      setText(statusLine, notes.join(' '));
      statusLine.style.display = notes.length ? '' : 'none';
      const animals = farm.animals.filter((a) => a.coopId === coop.id);

      // gniazdo
      const n = coop.nest.length;
      setText(nestCount, nEggs(n));
      collectBtn.disabled = n === 0;
      const sig = coop.nest.map((e) => (e.candled ? (e.fertile ? 'F' : 'x') : '?') + (rarityRank(data, e.breed) > 0 ? 'r' : '')).join('');
      if (eggsRow.dataset.sig !== sig) {
        eggsRow.dataset.sig = sig;
        eggsRow.replaceChildren(...coop.nest.slice(0, 30).map((e) => {
          const rare = data.breeds.breeds[e.breed]?.eggClass;
          return el('span', { class: `mini-egg ${e.candled ? (e.fertile ? 'fertile' : 'blind') : ''} ${rare === 'eggGolden' ? 'golden' : rare === 'eggPremium' ? 'premium' : ''}`, title: e.candled ? (e.fertile ? 'zapłodnione' : 'niezapłodnione') : 'nieprześwietlone' });
        }));
      }
      const spoilMin = data.balance.eggs.spoilAfterDays * data.balance.time.minutesPerDay;
      if (n > 0) {
        const oldest = Math.min(...coop.nest.map((e) => e.laidAt));
        const hours = Math.ceil(Math.max(0, spoilMin - (state.time.minute - oldest)) / 60);
        setText(nestNote, hours <= 12 ? `⚠️ Najstarsze jajko zepsuje się za ok. ${hours} h!` : '');
        nestNote.classList.toggle('warn', hours <= 12);
      } else setText(nestNote, 'Kury chodzą do gniazda głównie rano.');

      // karmnik
      const cap = feederCapacity(data, farm, coop);
      const cal = calendarOf(minute, data);
      const perDay = animals.reduce((s, a) => s + dailyFeedNeed(data, farm, a, cal.season), 0) || 1;
      setText(feed.text, coop.feeder < 0.5 ? 'Karmnik pusty!' : `Pasza: ${Math.round(coop.feeder)}/${cap} porcji (≈ ${nDays(Math.floor(coop.feeder / perDay))})`);
      feed.fill.style.width = `${Math.min(100, (100 * coop.feeder) / cap)}%`;
      feed.fill.classList.toggle('bad', coop.feeder < perDay * 1.5);
      const perBag = data.balance.feed.portionsPerBag;
      const fits = Math.floor((cap - coop.feeder) / perBag + 1e-9);
      const bags = farm.inventory.feed;
      fillOne.disabled = fits <= 0 || bags <= 0;
      fillAll.disabled = fits <= 1 || bags <= 1;
      // woda
      setText(water.text, coop.water <= 0.01 ? 'Poidło puste – kury niosą się gorzej!' : `Woda: ${Math.round(coop.water * 100)}%`);
      water.fill.style.width = `${coop.water * 100}%`;
      water.fill.className = `meter-fill water ${coop.water < 0.25 ? 'bad' : ''}`;
      waterBtn.disabled = coop.water >= 0.95;
      // czystość
      const dirty = isCoopDirty(data, coop);
      const tidy = isCoopClean(data, coop);
      setText(clean.text, dirty ? 'Brudno – rośnie ryzyko chorób!' : tidy ? 'Czysto – kury niosą się trochę lepiej' : 'Trochę nabałaganione');
      clean.fill.style.width = `${(1 - coop.dirt) * 100}%`;
      clean.fill.className = `meter-fill clean ${dirty ? 'bad' : ''}`;
      cleanBtn.disabled = coop.dirt < 0.15;
      setText(careNote, bags > 0 ? `Masz ${nBags(bags)} paszy (worek = ${perBag} porcji).` : '⚠️ Nie masz paszy – kup worki u Krysi.');
      careNote.classList.toggle('warn', bags === 0);

      // zwierzęta
      const adults = coopOccupancy(farm, coop.id);
      setText(animalsTitle, `Kury: ${adults}/${lvl.capacity} miejsc. Koguty i pisklęta nie zajmują miejsc.${farm.coops.length > 1 ? ' ➡️ przenosi do innego kurnika – rasowe kury z rasowym kogutem dają rzadsze pisklęta.' : ''}`);
      t.setLabel('animals', `🐔 Zwierzęta (${animals.length})`);
      const ids = new Set(animals.map((a) => a.id));
      for (const [id, row] of rows) if (!ids.has(id)) { row.remove(); rows.delete(id); }
      for (const a of animals) {
        if (!rows.has(a.id)) {
          const sellBtn = el('button', { class: 'btn btn-tiny sell-btn', onclick: (e) => { e.stopPropagation(); game.sellAnimal(a.id); } }, '');
          // przenoszenie do następnego kurnika – np. żeby rasowa kura była z rasowym kogutem
          const moveBtn = el('button', { class: 'btn btn-tiny move-btn', title: 'Przenieś do innego kurnika', onclick: (e) => {
            e.stopPropagation();
            const f = game.player;
            const i = f.coops.findIndex((c) => c.id === coopId);
            const dest = f.coops[(i + 1) % f.coops.length];
            if (dest && dest.id !== coopId) game.dispatch({ type: 'moveAnimal', animalId: a.id, coopId: dest.id });
          } }, '➡️');
          const row = el('li', { class: 'clickable', title: 'Kliknij – karta kury', onclick: () => game.openHenCard(a.id) },
            el('span', { class: 'hen-dot' }), el('b', { class: 'hen-name' }), el('span', { class: 'rarity-tag' }), el('span', { class: 'hen-variant' }), el('span', { class: 'hen-status' }), moveBtn, sellBtn);
          rows.set(a.id, row);
          list.append(row);
        }
        const row = rows.get(a.id);
        row.querySelector('.hen-dot').style.background = animalColor(data, a);
        const icon = a.stage === 'chick' ? '🐥' : a.sex === 'rooster' ? '🐓' : '';
        setText(row.querySelector('.hen-name'), `${icon} ${a.name}`.trim());
        const r = rarityInfo(data, a.breed);
        const tag = row.querySelector('.rarity-tag');
        setText(tag, r.rank > 0 ? r.name : '');
        tag.style.background = r.rank > 0 ? r.color : 'transparent';
        setText(row.querySelector('.hen-variant'), ` ${animalKind(data, a)}, ${ageText(a.ageDays, data.balance.time.daysPerSeason)}${isOld(data, a) ? `, nieśność ${Math.round(ageLayFactor(data, a) * 100)}%` : ''}`);
        const st = animalStatus(a, data, coop, minute);
        const status = row.querySelector('.hen-status');
        setText(status, st.text);
        status.className = `hen-status ${st.cls}`;
        const move = row.querySelector('.move-btn');
        move.style.display = farm.coops.length > 1 && a.stage === 'adult' ? '' : 'none';
        const nextIdx = (farm.coops.indexOf(coop) + 1) % farm.coops.length;
        move.title = `Przenieś do kurnika ${nextIdx + 1}`;
        move.disabled = !!a.brood || a.activity === 'roof';
        const sell = row.querySelector('.sell-btn');
        const item = a.stage === 'chick' ? 'chick' : a.sex === 'rooster' ? 'rooster' : 'oldHen';
        const price = rarityRank(data, a.breed) > 0 && a.stage === 'adult' ? null : getPrice(state, data, 'shop', item, farm.id, 'sell');
        setText(sell, price === null ? 'dla kolekcjonera' : `${item === 'oldHen' ? '🍲' : 'sprzedaj'} ${zl(price)}`);
        sell.disabled = price === null || !!a.brood || a.activity === 'roof';
      }

      // hodowla
      const roosters = roostersIn(farm, coop.id);
      const maxR = data.balance.hens.maxRoostersPerCoop;
      const rPrice = getPrice(state, data, 'shop', 'rooster', farm.id, 'buy');
      setText(roosterInfo, roosters.length ? `🐓 ${roosters.map((r) => `${r.name} (${data.breeds.breeds[r.breed]?.name})`).join(', ')} – część jajek jest zapłodniona. Kogut nie zajmuje miejsca kury.` : 'Brak koguta – żadne jajko się nie wykluje.');
      roosterBtn.style.display = roosters.length >= maxR ? 'none' : '';
      roosterBtn.disabled = !isUnlocked(data, farm, 'rooster') || farm.cash < rPrice;
      setText(roosterBtn, isUnlocked(data, farm, 'rooster') ? `🐓 Kup koguta (${zl(rPrice)})` : `🐓 Kogut – ${unlockHint(data, 'rooster')}`);
      candleBtn.disabled = !farm.upgrades.candler || n === 0;
      candleBtn.title = farm.upgrades.candler ? 'Pokaże, które jajka są zapłodnione' : isUnlocked(data, farm, 'candler') ? 'Kup owoskop w sklepie' : `Owoskop – ${unlockHint(data, 'candler')}`;
      const candled = coop.nest.filter((e) => e.candled);
      const fertileKnown = candled.filter((e) => e.fertile).length;
      broodBtn.disabled = n === 0 || (candled.length > 0 && fertileKnown === 0);
      incBtn.style.display = farm.upgrades.incubator ? '' : 'none';
      incBtn.disabled = n === 0 || farm.incubator.eggs.length >= data.balance.hatching.incubatorCapacity;
      const mothers = animals.filter((a) => a.sex === 'hen' && a.stage === 'adult' && rarityRank(data, a.breed) > 0).length;
      const rareR = roosters.filter((r) => rarityRank(data, r.breed) > 0).length;
      setText(breedInfo, `Pisklę dziedziczy rasę po rodzicach. Dwoje rodziców tej samej rasy rasowej = większa szansa na lepsze pisklę. Tu: ${mothers} rasowych kur, ${rareR} rasowych kogutów. Kwoka wysiaduje do ${maxBroodEggs(data, farm)} jajek.`);
      const hn = [];
      if (!roosters.length) hn.push('Bez koguta żadne jajko się nie wykluje.');
      else if (candled.length) hn.push(`Prześwietlone: ${fertileKnown} z ${candled.length} zapłodnionych.`);
      else hn.push('Nieprześwietlone jajka idą „w ciemno”.');
      const broody = animals.filter((a) => a.brood);
      for (const b of broody) if (b.brood.eggs.length) hn.push(`${b.name}: wylęg za ok. ${Math.max(0, Math.ceil((b.brood.hatchAt - minute) / 60))} h.`);
      if (farm.incubator.eggs.length) hn.push(`Inkubator: ${nEggs(farm.incubator.eggs.length)}, za ok. ${Math.max(0, Math.ceil((farm.incubator.hatchAt - minute) / 60))} h.`);
      setText(hatchNote, hn.join(' '));

      // rozbudowa
      const next = data.buildings.coop.levels[coop.level];
      if (next) {
        const price = buildPrice(data, farm, next.cost);
        const unlocked = isUnlocked(data, farm, next.unlock);
        const room = canPlace(state, data, farm, { plotId: coop.plotId, x: coop.x, z: coop.z, rot: coop.rot, level: coop.level + 1, ignoreCoopId: coop.id }).ok;
        upgradeInfo.replaceChildren(el('div', {}, `Teraz: ${lvl.capacity} miejsc, karmnik ${lvl.feederCapacityPortions} porcji.`),
          el('div', {}, `Następny: ${next.name} – ${next.capacity} miejsc, karmnik ${next.feederCapacityPortions} porcji. Koszt: ${zl(price)}.`),
          unlocked ? null : lockNote(unlockHint(data, next.unlock)),
          room ? null : el('div', { class: 'note warn' }, 'Większy kurnik się tu nie zmieści – coś stoi obok.'));
        upgradeBtn.style.display = '';
        upgradeBtn.disabled = !unlocked || !room || farm.cash < price;
        setText(upgradeBtn, `🔨 Rozbuduj (${zl(price)})`);
      } else {
        upgradeInfo.replaceChildren(el('span', {}, 'To już największy kurnik. Kolejny postawisz w oknie Budowy (B).'));
        upgradeBtn.style.display = 'none';
      }
      insulateBtn.style.display = coop.insulated ? 'none' : '';
      insulateBtn.disabled = !isUnlocked(data, farm, 'insulation') || farm.cash < getPrice(state, data, 'shop', 'insulation', farm.id, 'buy');
      setText(insulateBtn, isUnlocked(data, farm, 'insulation') ? `🧶 Ociepl (${zl(getPrice(state, data, 'shop', 'insulation', farm.id, 'buy'))})` : `🧶 Ocieplenie – ${unlockHint(data, 'insulation')}`);
      t.setLabel('care', `🧺 Opieka${n ? ` (${n}🥚)` : ''}${coop.water < 0.25 || coop.feeder < 0.5 || dirty ? ' ⚠️' : ''}`);
    },
  };
}
