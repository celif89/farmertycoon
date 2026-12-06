// Okno klatek dla królików (etap 5): opieka (żłób, woda, czystość, obornik króliczy), lista królików
// (samice, samce, młode, ciąża, choroby, uciekinierzy), sprzedaż (skup, targ, hodowca), zakup ras i rozbudowa.
// Króliki rozmnażają się same, gdy samiec mieszka z samicami – trzeba pilnować liczebności (ścisk = choroby).
import { el } from '../dom.js';
import { section, btn, lockNote, tabs } from '../windows.js';
import { zl, ageText } from '../texts.js';
import { itemLabel, qtyText } from '../farmText.js';
import { RABBIT_ROLES, rarityTag } from '../branchText.js';
import { upgradeRow, careRow } from './barn.js';
import {
  findBuilding, buildingDef, troughCapacity, dailyNeed, rabbitsIn, rabbitBreed, rabbitSalePrice, rabbitKg, isTownOpen, isMarketOpen,
  isUnlocked, unlockHint, freePlaces, isNearlyFull,
} from '../../sim/index.js';
import { deviceSection } from './automation.js';

const PLACES = [
  { id: 'town', icon: '🏘️', name: 'Skup (miasteczko)', note: 'mięso – płaci za wagę, 7:00–17:00' },
  { id: 'market', icon: '🧺', name: 'Targ (żywe)', note: 'dzieci kupują żywe króliki – w dni targowe' },
  { id: 'breeder', icon: '🎩', name: 'Hodowca', note: 'tylko rasowe i rzadkie' },
];

export function rabbitPanel(game, buildingId, { animalId = null } = {}) {
  const care = el('div');
  const dev = deviceSection(game, buildingId); // etap 5.1
  const list = el('div');
  const shop = el('div');
  const upgrade = el('div');
  const t = tabs([
    { id: 'care', label: '🧺 Opieka', body: el('div', { class: 'split' }, care, dev.node) },
    { id: 'rabbits', label: '🐇 Króliki', body: list },
    { id: 'buy', label: '🛒 Zakup', body: shop },
    { id: 'build', label: '🔨 Rozbudowa', body: upgrade },
  ], { initial: animalId ? 'rabbits' : 'care' });
  let place = 'town';
  let sig = '';
  const b0 = findBuilding(game.player, buildingId);

  const sellMany = (ids, what) => {
    if (!ids.length) return;
    const r = game.dispatch({ type: 'sellRabbits', animalIds: ids, place });
    if (r.ok) game.toasts.show(`💰 Sprzedano ${what}: ${r.qty} szt. za ${zl(r.total)}.`, 'good', 3000);
  };

  return {
    kind: `building:${buildingId}`,
    title: `🐇 ${game.data.buildings[b0?.type ?? 'hutch'].name}`,
    className: 'barn-window rabbit-window branch-window',
    body: t.node,
    refresh({ state, data }) {
      const farm = game.player;
      const b = findBuilding(farm, buildingId);
      if (!b) return game.windows.close();
      dev.refresh({ data });
      const herd = rabbitsIn(farm, b.id);
      const now = state.time.minute;
      const townOpen = isTownOpen(state, data);
      const marketOpen = isMarketOpen(state);
      const s = JSON.stringify([b, herd.map((a) => [a.id, a.role, a.ageDays, a.pregnantDays, a.sickUntil > now, a.hungry, a.escaped]), farm.inventory,
        Math.floor(farm.cash), townOpen, marketOpen, place, farm.development?.owned, farm.buildings.length]);
      if (s === sig) return;
      sig = s;
      const def = buildingDef(data, b);
      const R = data.rabbits;
      const adults = herd.filter((a) => a.role !== 'kit');
      const kits = herd.filter((a) => a.role === 'kit');
      // etap 5.1: twardy limit miejsc; „ciasno” od capacityRules.crowdShare (z ciążami w drodze)
      const free = freePlaces(data, farm, b);
      const crowded = isNearlyFull(data, farm, b);

      // ---- opieka ----
      const need = dailyNeed(data, farm, b);
      const cap = troughCapacity(data, b);
      const feeds = Object.entries(R.feeds).filter(([item]) => item === 'hay' || (farm.inventory[item] ?? 0) >= 1);
      const feedButtons = feeds.map(([item, f]) => {
        const have = Math.floor(farm.inventory[item] ?? 0);
        const room = Math.max(0, cap - b.trough);
        const want = Math.max(need * 2 - b.trough, f.value);
        const qty = Math.max(1, Math.min(have, Math.ceil(Math.min(room, want) / f.value)));
        const bt = btn(`${itemLabel(data, item)} ×${qty} (masz ${have})`, () => game.dispatch({ type: 'feedTrough', buildingId: b.id, item, qty }), 'btn-small');
        bt.disabled = have < 1 || room < f.value * 0.5;
        bt.title = `1 szt. = ${f.value} porcji, jakość ${Math.round(f.quality * 100)}%`;
        return bt;
      });
      const hayPrice = data.balance.shop.sells.hay;
      const buyHay = btn(`🛒 Siano ×5 (${zl(hayPrice * 5)})`, () => game.dispatch({ type: 'buy', item: 'hay', qty: 5 }), 'btn-small');
      buyHay.disabled = farm.cash < hayPrice * 5;
      const water = btn('💧 Nalej wody', () => game.dispatch({ type: 'waterBuilding', buildingId: b.id }), 'btn-small');
      water.disabled = b.water >= 0.999;
      const clean = btn(`🧹 Posprzątaj${b.manure >= 1 ? ` (+${Math.floor(b.manure)} 💩)` : ''}`, () => {
        const r = game.dispatch({ type: 'cleanBuilding', buildingId: b.id });
        if (r.ok && r.events[0].manure >= 1) game.toasts.show(`💩 Obornik króliczy: +${Math.floor(r.events[0].manure)} – świetny nawóz do ogródka!`, 'good');
      }, 'btn-small');
      const buck = adults.some((a) => a.role === 'buck');
      const does = adults.filter((a) => a.role === 'doe');
      const pregnant = does.filter((a) => a.pregnantDays !== null && a.pregnantDays !== undefined);
      const paired = b.breeding !== false;
      const pairBtn = btn(paired ? '🚧 Oddziel samca' : '💕 Połącz parę', () => game.dispatch({ type: 'setBreeding', buildingId: b.id, on: !paired }), `btn-small ${paired ? '' : 'btn-primary'}`);
      pairBtn.title = paired ? 'Samiec w osobnej przegrodzie – żadnych nowych ciąż (te w toku się dokończą)' : 'Samiec wraca do samic – młode, gdy jest miejsce na miot';
      const pregText = pregnant.length ? ` W ciąży: ${pregnant.map((a) => `${a.name} (${a.pregnantDays} d)`).join(', ')}.` : '';
      const breeding = !buck
        ? el('div', { class: 'note warn' }, does.length ? 'Brak samca – nie będzie młodych. Kup samca (zakładka Zakup).' : 'Brak samic i samca – kup parę królików.')
        : el('div', {},
          el('div', { class: `note ${paired && free < R.litter[0] ? 'warn' : ''}` }, !paired
            ? `🚧 Samiec oddzielony – nowych ciąż nie będzie.${pregText}`
            : free < R.litter[0]
              ? `🚫 Zagroda pełna – rozród wstrzymany (wolne miejsca: ${Math.max(0, free)}, miot to ${R.litter[0]}–${R.litter[1]}). Sprzedaj młode albo rozbuduj klatki.${pregText}`
              : `💕 Samiec mieszka z samicami – młode pojawiają się same, gdy jest miejsce na miot (ciąża ok. ${R.pregnancyDays} dni, w miocie ${R.litter[0]}–${R.litter[1]}).${pregText}`),
          el('div', { class: 'row buttons' }, pairBtn));
      care.replaceChildren(
        el('div', { class: `note ${crowded ? 'warn' : ''}` }, `Królików: ${herd.length}/${def.capacity} (dorosłe ${adults.length}, młode ${kits.length})${crowded ? ' – CIASNO! Króliki częściej chorują i brudzą. Sprzedaj część albo rozbuduj.' : ''}${def.run ? ' · wybieg: część jedzenia to trawa (wiosna–jesień)' : ''}`),
        el('div', { class: 'care-list' },
          careRow('🍽️', `Żłób: ${Math.round(b.trough * 10) / 10} / ${cap} porcji (dziennie ok. ${Math.round(need * 10) / 10})`, b.trough / Math.max(1, cap), b.trough < need ? 'low' : ''),
          careRow('💧', `Woda: ${Math.round(b.water * 100)}%`, b.water, b.water < 0.3 ? 'low' : 'water', water),
          careRow('🧹', `Czystość: ${Math.round((1 - b.dirt) * 100)}%${b.manure >= 1 ? ` · obornik: ${Math.floor(b.manure)}` : ''}`, 1 - b.dirt, b.dirt > 0.5 ? 'bad' : 'clean', clean)),
        section('Nasyp do żłobu', el('div', { class: 'row buttons' }, ...feedButtons, buyHay),
          el('div', { class: 'note' }, 'Króliki najbardziej lubią marchew, sałatę i pietruszkę z ogródka – sprzedać czy nakarmić? Siano i pasza wystarczą na dłużej.')),
        section('Rozmnażanie', breeding),
        el('div', { class: 'note' }, `💩 Obornik króliczy w magazynie: ${qtyText('rabbitManure', farm.inventory.rabbitManure ?? 0)} – najlepszy nawóz do ogródka (Ogródek → Nawieź).`));

      // ---- lista królików ----
      const placeBtns = PLACES.map((p) => {
        const open = p.id === 'town' ? townOpen : p.id === 'market' ? marketOpen : true;
        const b2 = btn(`${p.icon} ${p.name}`, () => { place = p.id; sig = ''; }, `btn-small ${place === p.id ? 'btn-primary' : ''}`);
        b2.disabled = !open;
        b2.title = `${p.note}${open ? '' : ' – teraz zamknięte'}`;
        return b2;
      });
      if (place === 'town' && !townOpen) place = marketOpen ? 'market' : 'breeder';
      const priceOf = (a) => rabbitSalePrice(state, data, farm, a, place);
      const sellable = (a) => !a.escaped && !(a.role === 'kit' && a.ageDays < data.rabbits.shop.kitSellAgeDays) && priceOf(a) > 0;
      const grownKits = kits.filter(sellable);
      const extraBucks = adults.filter((a) => a.role === 'buck').slice(1).filter(sellable);
      const sum = (arr) => arr.reduce((s2, a) => s2 + priceOf(a), 0);
      const sellKits = btn(`Sprzedaj podrośnięte młode (${grownKits.length}) – ${zl(sum(grownKits))}`, () => sellMany(grownKits.map((a) => a.id), 'młode'), 'btn-small btn-primary');
      sellKits.disabled = !grownKits.length;
      const sellBucks = btn(`Zbędne samce (${extraBucks.length}) – ${zl(sum(extraBucks))}`, () => sellMany(extraBucks.map((a) => a.id), 'samce'), 'btn-small');
      sellBucks.disabled = !extraBucks.length;
      const others = farm.buildings.filter((x) => x.type === b.type && x.id !== b.id);
      const order = { doe: 0, buck: 1, kit: 2 };
      const sorted = [...herd].sort((a, c) => order[a.role] - order[c.role] || c.ageDays - a.ageDays);
      list.replaceChildren(
        section('Sprzedaż', el('div', { class: 'row buttons' }, ...placeBtns),
          el('div', { class: 'note' }, PLACES.find((p) => p.id === place).note + `. Młode – od ${data.rabbits.shop.kitSellAgeDays} dnia życia.`),
          el('div', { class: 'row buttons' }, sellKits, sellBucks)),
        sorted.length ? el('ul', { class: 'hen-list beast-list rabbit-list' }, ...sorted.map((a) => rabbitRow(game, state, data, farm, a, { price: sellable(a) ? priceOf(a) : 0, place, others, focus: a.id === animalId }))) : el('div', { class: 'note' }, 'Pusto. Kup króliki w zakładce „Zakup”.'));

      // ---- zakup ----
      const S = data.rabbits.shop;
      const full = free < 1;
      const breederOk = isUnlocked(data, farm, 'rabbitBreeds');
      shop.replaceChildren(
        full ? el('div', { class: 'note warn' }, 'Klatki są pełne – rozbuduj je albo sprzedaj część królików.') : '',
        ...Object.entries(data.breeds.rabbits).map(([id, br]) => {
          const shopPrice = S.buy[id];
          const price = shopPrice ?? Math.round(br.value * S.breederBuyFactor * 100) / 100;
          const legendary = br.rarity === 'legendary';
          const ok = shopPrice ? true : breederOk && !legendary;
          const mk = (sex, label) => {
            const bt = btn(`${label} (${zl(price)})`, () => game.dispatch({ type: 'buyRabbit', breed: id, sex, buildingId: b.id }), 'btn-small btn-primary');
            bt.disabled = !ok || full || farm.cash < price;
            return bt;
          };
          const what = `${br.kg} kg · zdrowie ${Math.round(br.health * 100)}%${br.litter ? ` · miot ${br.litter > 0 ? '+' : ''}${br.litter}` : ''}${br.lop ? ' · oklapnięte uszy (hit u dzieci!)' : ''}`;
          return el('div', { class: `upgrade-row ${ok ? '' : 'locked'}` },
            el('div', { class: 'upgrade-text' }, el('b', {}, br.name), rarityTag(data, br.rarity),
              el('div', { class: 'note' }, `${shopPrice ? 'U Krysi' : 'U hodowcy'} · ${what}`),
              legendary ? el('div', { class: 'note' }, '✨ Nie do kupienia – czasem rodzi się z rzadkich rodziców.') : !ok ? lockNote(unlockHint(data, 'rabbitBreeds')) : ''),
            legendary ? '' : el('div', { class: 'col' }, mk('f', '♀ Samica'), mk('m', '♂ Samiec')));
        }));

      upgrade.replaceChildren(upgradeRow(game, data, farm, b),
        el('div', { class: 'note' }, data.buildings[b.type].levels.map((l) => `${l.name}: ${l.capacity} miejsc${l.run ? ', wybieg' : ''}`).join(' → ')),
        el('div', { class: 'row buttons' }, btn('👀 Pokaż klatki', () => { game.windows.close(); game.view.focusOn(b.id, 22); }, 'btn-small')));
      t.setLabel('rabbits', `🐇 Króliki (${herd.length})`);
    },
  };
}

function rabbitRow(game, state, data, farm, a, { price, place, others, focus }) {
  const br = rabbitBreed(data, a.breed);
  const sick = a.sickUntil > state.time.minute;
  const bits = [`${ageText(a.ageDays, data.balance.time.daysPerSeason)}`, `${Math.round(rabbitKg(data, a) * 10) / 10} kg`];
  if (a.pregnantDays !== null && a.pregnantDays !== undefined) bits.push(`🤰 młode za ${a.pregnantDays} d`);
  if (a.role === 'kit' && a.ageDays < data.rabbits.adultDays) bits.push(`dorośnie za ${data.rabbits.adultDays - a.ageDays} d`);
  if (sick) bits.push('🤒 chory');
  if (a.hungry > 0) bits.push('😟 głodny');
  if (a.escaped) bits.push('🏃 uciekł do kapusty sąsiada!');
  const btns = [];
  if (a.escaped) btns.push(btn('🥬 Złap go!', () => game.dispatch({ type: 'catchRabbit', animalId: a.id }), 'btn-small btn-primary'));
  if (price > 0) btns.push(btn(`💰 ${zl(price)}`, () => game.dispatch({ type: 'sellRabbits', animalIds: [a.id], place }), 'btn-small'));
  if (sick) btns.push(btn(`💉 Weterynarz (${zl(data.rabbits.vetCost)})`, () => game.dispatch({ type: 'vetLivestock', animalId: a.id }), 'btn-small'));
  for (const o of others) btns.push(btn(`➡️ klatki ${farm.buildings.filter((x) => x.type === o.type).indexOf(o) + 1}`, () => game.dispatch({ type: 'moveLivestock', animalId: a.id, buildingId: o.id }), 'btn-small'));
  return el('li', { class: focus ? 'focus' : '' },
    el('span', { class: 'hen-dot', style: `background:${br?.colors?.body ?? '#ddd'}` }),
    el('span', { class: 'hen-name' }, el('b', {}, a.name), ` – ${RABBIT_ROLES[a.role] ?? a.role}${a.role === 'kit' ? (a.sex === 'm' ? ' ♂' : ' ♀') : ''}, ${br?.name ?? a.breed}`), rarityTag(data, br?.rarity),
    el('span', { class: `hen-status ${sick || a.escaped ? 'bad' : ''}` }, bits.join(' · ')),
    btns.length ? el('span', { class: 'row' }, ...btns) : '');
}

