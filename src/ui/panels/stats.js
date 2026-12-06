// Statystyki gospodarstwa (klawisz I): zakładki odkrywają się razem z postępem gry.
// Dane liczy symulacja (src/sim/stats.js) – tu tylko je pokazujemy: tabele, wykresy SVG, karta kury.
import { speciesIcon } from '../farmText.js';
import { el, setText } from '../dom.js';
import { tabs, btn } from '../windows.js';
import { zl, ageText, breedName, rarityInfo, ORIGIN_NAMES, animalColor } from '../texts.js';
import { chart } from '../charts.js';
import { categoryRevealed, ranking, calendarOf, findAnimal, hiveHoney, treeKind, isRipe, rabbitsIn, gardenBedCount, gardenBedLimit, isReady, cropDef, routineShare } from '../../sim/index.js';

const BEAST_REASONS = { sold: 'sprzedane', slaughter: 'do rzeźni', order: 'oddane w zamówieniu', old: 'odeszło ze starości', bankrupt: 'bankructwo', sick: 'choroba' };
const REASONS = { sold: 'sprzedana', fox: 'porwał ją lis', order: 'oddana w zamówieniu', collector: 'sprzedana kolekcjonerowi', soup: 'na rosół', old: 'odeszła ze starości', bankrupt: 'bankructwo' };

function valueOf(state, farm, def) {
  const v = state.playerStats.counters[def.id] ?? farm.stats[def.id] ?? 0;
  return def.type === 'sum' ? zl(v) : v;
}

/** replaceChildren bez „null” (replaceChildren zamienia null na tekst „null”). */
function fill(node, ...children) {
  node.replaceChildren(...children.filter((c) => c !== null && c !== undefined && c !== false));
}

function kvTable(rows) {
  return el('table', { class: 'stats-table kv' }, ...rows.map(([k, v]) => el('tr', {}, el('td', {}, k), el('td', {}, String(v)))));
}

/**
 * Etap 5.1: ile z Twoich kliknięć to rutyna (zbieranie, pojenie, sprzątanie…), a ile decyzje (sprzedaż, budowa, siew…).
 * Akcje pomocników, automatów i obchodu (jako całość – jedna akcja) liczone są osobno, więc rutyna maleje,
 * gdy gospodarstwo się automatyzuje.
 */
function routineBlock(farm) {
  const a = farm.actions;
  if (!a) return [];
  const last7 = routineShare(farm, a.day - 6, a.day);
  const years = Object.entries(a.byYear ?? {});
  const rows = [...a.log, { day: a.day, routine: a.routine, decision: a.decision }].slice(-20);
  return [
    el('h4', {}, 'Rutyna i decyzje'),
    kvTable([
      ['Ostatnie 7 dni', `${Math.round(last7.share * 100)}% rutyny (${last7.routine} rutynowych, ${last7.decision} decyzji)`],
      ...years.map(([y, v]) => [`Rok ${y}`, `${Math.round((v.routine / Math.max(1, v.routine + v.decision)) * 100)}% rutyny · decyzji dziennie: ${(v.decision / Math.max(1, v.days)).toFixed(1)}`]),
    ]),
    rows.length > 1 ? chart({ labels: rows.map((r) => `d${r.day}`), series: [{ name: 'Rutyna', color: '#c99a5a', values: rows.map((r) => r.routine), bars: true }, { name: 'Decyzje', color: '#4f8fc0', values: rows.map((r) => r.decision), bars: true }], height: 120 }) : null,
    el('p', { class: 'note' }, 'Rutynę zdejmą z Ciebie: automaty w budynkach (⚙️), pomocnik z rewirem i 🚶 Obchód gospodarza.'),
  ];
}

/** Etykieta dnia na osi: „d12”. */
const dayLabel = (d) => `d${d.day}`;

export function statsPanel(game, initialTab) {
  const data = game.data;
  const bodies = {};
  for (const c of data.stats.categories) bodies[c.id] = el('div');
  let sig = '';
  const t = tabs(data.stats.categories.map((c) => ({ id: c.id, label: `${c.icon} ${c.name}`, body: bodies[c.id] })), { initial: initialTab, onChange: () => { sig = ''; } });
  let sortKey = 'eggs';
  let showGone = false;

  function hensTab(state, farm) {
    const ps = state.playerStats;
    const cards = Object.values(ps.hens).filter((h) => showGone || h.endDay === null);
    const sorters = {
      name: (a, b) => a.name.localeCompare(b.name, 'pl'),
      eggs: (a, b) => b.eggs - a.eggs,
      bestWeek: (a, b) => b.bestWeek - a.bestWeek,
      offspring: (a, b) => b.offspring - a.offspring,
      day: (a, b) => a.day - b.day,
    };
    cards.sort(sorters[sortKey]);
    const th = (key, label) => el('th', { class: `sortable ${sortKey === key ? 'active' : ''}`, onclick: () => { sortKey = key; sig = ''; } }, label);
    const hom = ps.henOfMonth ? ps.hens[ps.henOfMonth] : null;
    return [
      hom ? el('div', { class: 'hen-of-month', onclick: () => game.openHenCard(hom.id) }, `🏅 Kura miesiąca: ${hom.name} (${breedName(data, hom.breed)}) – ${hom.weekEggs} jajek w tym tygodniu`) : null,
      el('label', { class: 'note' }, el('input', { type: 'checkbox', checked: showGone || null, onchange: (e) => { showGone = e.target.checked; sig = ''; } }), ' pokaż też kury, których już nie ma'),
      el('table', { class: 'stats-table' },
        el('tr', {}, th('name', 'Imię'), el('th', {}, 'Rasa'), th('eggs', 'Jajka'), th('bestWeek', 'Najl. tydzień'), th('offspring', 'Potomstwo'), th('day', 'Od dnia'), el('th', {}, 'Los')),
        ...cards.slice(0, 120).map((h) => {
          const r = rarityInfo(data, h.breed);
          return el('tr', { class: `clickable ${h.endDay !== null ? 'gone' : ''}`, onclick: () => game.openHenCard(h.id) },
            el('td', {}, `${h.sex === 'rooster' ? '🐓 ' : h.stage === 'chick' ? '🐥 ' : ''}${h.name}`),
            el('td', {}, el('span', { class: 'rarity-dot', style: `background:${r.color}` }), ` ${breedName(data, h.breed)}`),
            el('td', {}, h.eggs), el('td', {}, h.bestWeek), el('td', {}, h.offspring), el('td', {}, h.day),
            el('td', {}, h.endDay !== null ? REASONS[h.endReason] ?? h.endReason : 'w stadzie'));
        })),
    ];
  }

  /** Karty krów i świń (jak karty kur). */
  function herdTable(state) {
    const cards = Object.values(state.playerStats.herd ?? {}).filter((h) => showGone || h.endDay === null);
    if (!cards.length) return [el('p', { class: 'note' }, 'Karty zwierząt pojawią się po zakupie krów lub świń.')];
    return [
      el('label', { class: 'note' }, el('input', { type: 'checkbox', checked: showGone || null, onchange: (e) => { showGone = e.target.checked; sig = ''; } }), ' pokaż też zwierzęta, których już nie ma'),
      el('table', { class: 'stats-table' },
        el('tr', {}, el('th', {}, 'Imię'), el('th', {}, 'Rasa'), el('th', {}, 'Mleko / waga'), el('th', {}, 'Młode'), el('th', {}, 'Od dnia'), el('th', {}, 'Los')),
        ...cards.slice(0, 120).map((h) => el('tr', { class: `clickable ${h.endDay !== null ? 'gone' : ''}`, onclick: () => game.openBeastCard(h.id) },
          el('td', {}, `${speciesIcon(h.species)} ${h.name}`),
          el('td', {}, data.livestock.breeds[h.breed]?.name ?? h.breed),
          el('td', {}, h.species === 'cow' ? `${Math.round(h.milk ?? 0)} l` : `${Math.round(h.weight ?? h.startWeight ?? 0)} kg`),
          el('td', {}, h.calves ?? 0), el('td', {}, h.day),
          el('td', {}, h.endDay !== null ? BEAST_REASONS[h.endReason] ?? h.endReason : 'w gospodarstwie')))),
    ];
  }

  function render(state, farm, id) {
    const ps = state.playerStats;
    const defs = data.stats.stats.filter((s) => s.category === id);
    const daily = ps.daily;
    const labels = daily.map(dayLabel);
    switch (id) {
      case 'general': {
        const rows = ranking(state, data);
        const me = rows.find((r) => r.farm.id === farm.id);
        const cal = calendarOf(state.time.minute, data);
        return [
          kvTable([
            ['Dzień gry', `${cal.day} (rok ${cal.year}, ${cal.season.name.toLowerCase()})`],
            ['Majątek', zl(me.wealth)], ['Miejsce w rankingu', `${me.position} z ${rows.length}`],
            ['Poziom', farm.level], ['Reputacja', Math.round(farm.reputation)],
            ['Kury dorosłe', farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length],
            ['Koguty / pisklęta', `${farm.animals.filter((a) => a.sex === 'rooster' && a.stage === 'adult').length} / ${farm.animals.filter((a) => a.stage === 'chick').length}`],
            ['Rasy w księdze', `${Object.keys(farm.book).length}/${Object.keys(data.breeds.breeds).length}`],
          ]),
          daily.length > 1 ? el('h4', {}, 'Majątek i gotówka (ostatnie dni)') : el('p', { class: 'note' }, 'Wykresy pojawią się po kilku dniach gry.'),
          daily.length > 1 ? chart({ labels, series: [{ name: 'Majątek', color: '#4f8fc0', values: daily.map((d) => d.wealth) }, { name: 'Gotówka', color: '#e0a830', values: daily.map((d) => d.cash) }], yUnit: 'zł' }) : null,
          daily.length > 1 ? el('h4', {}, 'Miejsce w rankingu') : null,
          daily.length > 1 ? chart({ labels, series: [{ name: 'Miejsce', color: '#9a6bd0', values: daily.map((d) => d.rank) }], height: 110 }) : null,
          ...routineBlock(farm),
        ];
      }
      case 'hens':
        return hensTab(state, farm);
      case 'eggs':
        return [
          kvTable(defs.map((d) => [d.name, valueOf(state, farm, d)])),
          daily.length > 1 ? el('h4', {}, 'Jajka dziennie') : null,
          daily.length > 1 ? chart({ labels, series: [{ name: 'Jajka', color: '#e0a830', values: daily.map((d) => d.eggs), bars: true }], yUnit: 'szt.' }) : null,
        ];
      case 'finance': {
        const fc = data.stats.financeCategories;
        const inc = farm.stats.income ?? {};
        const exp = farm.stats.expense ?? {};
        return [
          kvTable([['Przychody razem', zl(farm.stats.moneyEarned)], ['Wydatki razem', zl(farm.stats.moneySpent)], ['Bilans', zl(farm.stats.moneyEarned - farm.stats.moneySpent)]]),
          el('div', { class: 'two-col' },
            el('div', {}, el('h4', {}, 'Skąd pieniądze'), kvTable(Object.entries(fc.income).filter(([k]) => inc[k]).map(([k, n]) => [n, zl(inc[k])]))),
            el('div', {}, el('h4', {}, 'Na co wydane'), kvTable(Object.entries(fc.expense).filter(([k]) => exp[k]).map(([k, n]) => [n, zl(exp[k])])))),
          daily.length > 1 ? el('h4', {}, 'Przychody i wydatki dziennie') : null,
          daily.length > 1 ? chart({ labels, series: [{ name: 'Przychody', color: '#6fae4f', values: daily.map((d) => d.income), bars: true }, { name: 'Wydatki', color: '#d0604a', values: daily.map((d) => d.expense), bars: true }], yUnit: 'zł' }) : null,
          ps.seasons.length ? el('h4', {}, 'Wcześniejsze pory roku') : null,
          ps.seasons.length ? el('table', { class: 'stats-table' }, el('tr', {}, el('th', {}, 'Pora'), el('th', {}, 'Jajka'), el('th', {}, 'Przychody'), el('th', {}, 'Wydatki'), el('th', {}, 'Majątek na koniec')),
            ...ps.seasons.slice(-12).map((s) => el('tr', {}, el('td', {}, `${s.season}, rok ${s.year}`), el('td', {}, s.eggs), el('td', {}, zl(s.income)), el('td', {}, zl(s.expense)), el('td', {}, zl(s.wealthEnd))))) : null,
        ];
      }
      case 'breeding': {
        const c = ps.counters;
        const rate = (a, b) => (b ? `${Math.round((100 * a) / b)}%` : '–');
        return [
          kvTable(defs.map((d) => [d.name, valueOf(state, farm, d)])),
          kvTable([['Skuteczność kwok', rate(c.broodyChicks ?? 0, c.broodyEggs ?? 0)], ['Skuteczność inkubatora', rate(c.incubatorChicks ?? 0, c.incubatorEggs ?? 0)], ['Zapłodnione przy prześwietlaniu', rate(c.eggsFertileFound ?? 0, c.eggsCandled ?? 0)]]),
        ];
      }
      case 'village':
        return [kvTable(defs.map((d) => [d.name, valueOf(state, farm, d)]))];
      case 'field':
        return [
          kvTable(defs.map((d) => [d.name, valueOf(state, farm, d)])),
          kvTable([['Zagony', farm.beds.length], ['Łąki', farm.meadows.length], ['W magazynach', ['wheat', 'barley', 'potato', 'cabbage', 'pumpkin', 'silage', 'hay'].filter((i) => farm.inventory[i] >= 1).map((i) => `${data.items[i].icon} ${Math.floor(farm.inventory[i])}`).join('  ') || '–']]),
        ];
      case 'barn':
        return [kvTable(defs.map((d) => [d.name, valueOf(state, farm, d)])), ...herdTable(state)];
      case 'records': {
        // etap 5: „największa rodzina królików” liczona na bieżąco (symulacja nie zapisuje jej jako rekordu)
        const family = biggestFamily(farm);
        return [el('table', { class: 'stats-table kv' }, ...defs.map((d) => {
          const r = ps.records[d.id];
          return el('tr', {}, el('td', {}, `🏆 ${d.name}`), el('td', {}, r ? `${d.unit === 'zł' ? zl(r.value) : r.value}${r.label ? ` (${r.label})` : ''} – dzień ${r.day}` : '–'));
        }), family ? el('tr', {}, el('td', {}, '🐇 Największa rodzina królików (teraz)'), el('td', {}, `${family.n} w jednych klatkach`)) : null)];
      }
      // ---- etap 5 ----
      case 'garden': {
        const garden = farm.beds.filter((b) => b.garden && !b.patch);
        const growing = garden.filter((b) => b.crop).map((b) => cropDef(data, b.crop)).filter(Boolean);
        const counts = {};
        for (const c of growing) counts[`${c.icon} ${c.name}`] = (counts[`${c.icon} ${c.name}`] ?? 0) + 1;
        const goods = ['radish', 'lettuce', 'carrot', 'parsley', 'strawberry', 'cabbage', 'potato'].filter((i) => farm.inventory[i] >= 1 && data.items[i]);
        return [
          kvTable(defs.map((d) => [d.name, `${valueOf(state, farm, d)} ${d.unit}`])),
          kvTable([
            ['Grządki', `${gardenBedCount(farm)}/${gardenBedLimit(data, farm)}${garden.some((b) => b.cover) ? ` (pod folią: ${garden.filter((b) => b.cover).length})` : ''}`],
            ['Gotowe do zbioru', garden.filter((b) => isReady(b)).length],
            ['Rośnie', Object.entries(counts).map(([k, n]) => `${k} ×${n}`).join(', ') || '–'],
            ['W magazynie', goods.map((i) => `${data.items[i].icon} ${Math.floor(farm.inventory[i])}`).join('  ') || '–'],
          ]),
          el('div', { class: 'row buttons' }, btn('🥕 Otwórz ogródek', () => game.openGarden(), 'btn-small')),
        ];
      }
      case 'rabbits': {
        const hutches = farm.buildings.filter((b) => data.buildings[b.type]?.species === 'rabbit');
        const family = biggestFamily(farm);
        return [
          kvTable(defs.map((d) => [d.name, valueOf(state, farm, d)])),
          family ? kvTable([['Największa rodzina (teraz)', `${family.n} królików`]]) : null,
          hutches.length ? el('table', { class: 'stats-table' },
            el('tr', {}, el('th', {}, 'Klatki'), el('th', {}, 'Króliki'), el('th', {}, '♀ / ♂ / młode'), el('th', {}, 'Siano')),
            ...hutches.map((b, i) => {
              const rs = rabbitsIn(farm, b.id);
              const lvl = data.buildings[b.type].levels[b.level - 1];
              const n = (role) => rs.filter((a) => a.role === role).length;
              return el('tr', { class: 'clickable', onclick: () => game.openBuilding(b.id) },
                el('td', {}, `${i + 1}. ${lvl.name}`), el('td', {}, `${rs.length}/${lvl.capacity}`), el('td', {}, `${n('doe')} / ${n('buck')} / ${n('kit')}`), el('td', {}, Math.round(b.trough ?? 0)));
            })) : el('p', { class: 'note' }, 'Nie masz jeszcze klatek dla królików.'),
        ];
      }
      case 'apiary': {
        const hives = farm.hives ?? [];
        const now = state.time.minute;
        const pc = (v) => `${Math.round((v ?? 0) * 100)}%`;
        return [
          kvTable(defs.map((d) => [d.name, valueOf(state, farm, d)])),
          kvTable([['Rodziny pszczele', hives.length], ['Rodzaje miodu w Księdze', `${Object.keys(farm.honeyTypes ?? {}).length}/${Object.keys(data.bees.honeyTypes).length}`]]),
          hives.length ? el('h4', {}, 'Ule') : null,
          hives.length ? el('table', { class: 'stats-table hive-table' },
            el('tr', {}, el('th', {}, 'Ul'), el('th', {}, 'Matka'), el('th', {}, 'Siła'), el('th', {}, 'Nastrój'), el('th', {}, 'Zapas'), el('th', {}, 'Miód w ulu'), el('th', {}, 'Miód razem'), el('th', {}, 'Stan')),
            ...hives.map((h, i) => el('tr', { class: 'clickable', onclick: () => game.openApiary({ hiveId: h.id }) },
              el('td', {}, `🐝 ${i + 1}`), el('td', {}, data.breeds.queens?.[h.queen?.breed]?.name ?? '–'), el('td', {}, pc(h.strength)), el('td', {}, pc(h.mood ?? 0.8)),
              el('td', {}, `${Math.round(h.stores * 10) / 10} kg`), el('td', {}, `${Math.round(hiveHoney(h) * 10) / 10} kg`), el('td', {}, `${Math.round((h.honeyTotal ?? 0) * 10) / 10} kg`),
              el('td', {}, h.sickUntil > now ? '🤒 chore' : h.swarmAt ? '⚠️ rójka' : 'zdrowe')))) : el('p', { class: 'note' }, 'Nie masz jeszcze uli.'),
        ];
      }
      case 'orchard': {
        const trees = farm.trees ?? [];
        return [
          kvTable(defs.map((d) => [d.name, `${valueOf(state, farm, d)} ${d.unit}`])),
          trees.length ? el('table', { class: 'stats-table' },
            el('tr', {}, el('th', {}, 'Drzewo'), el('th', {}, 'Wiek'), el('th', {}, 'Owoce'), el('th', {}, 'Stan')),
            ...trees.map((t) => {
              const K = treeKind(data, t.kind);
              return el('tr', { class: 'clickable', onclick: () => game.openOrchard({ treeId: t.id }) },
                el('td', {}, `${K?.icon ?? '🌳'} ${K?.name ?? t.kind}${t.old ? ' (stare)' : ''}`), el('td', {}, `${Math.floor(t.age)} dni`),
                el('td', {}, t.fruit > 0 ? `${Math.round(t.fruit)} kg` : '–'), el('td', {}, isRipe(t) ? '🧺 dojrzałe' : t.fruit > 0 ? `dojrzewa ${Math.round(t.ripe * 100)}%` : t.picked ? 'zebrane' : '–'));
            })) : el('p', { class: 'note' }, 'Nie masz jeszcze drzew.'),
        ];
      }
      default:
        return [];
    }
  }

  return {
    kind: 'stats',
    title: '📊 Statystyki',
    className: 'stats-window',
    body: t.node,
    select: (id) => t.select(id),
    refresh({ state }) {
      const farm = game.player;
      // etap 5: zakładki gałęzi widać też wtedy, gdy gracz już coś ma (np. start z pasieką)
      const has = { garden: farm.beds.some((b) => b.garden), rabbits: farm.buildings.some((b) => data.buildings[b.type]?.species === 'rabbit'), apiary: (farm.hives ?? []).length > 0, orchard: (farm.trees ?? []).length > 0 };
      for (const c of data.stats.categories) t.setVisible(c.id, categoryRevealed(state, data, c.id) || Boolean(has[c.id]));
      const id = t.current;
      const ps = state.playerStats;
      const s = `${id}|${ps.daily.length}|${Math.floor(state.time.minute / 30)}|${sortKey}|${showGone}`;
      if (s === sig) return;
      sig = s;
      bodies[id].replaceChildren(...render(state, farm, id).filter(Boolean));
    },
  };
}

/** Najwięcej królików w jednych klatkach (teraz). */
function biggestFamily(farm) {
  let best = null;
  for (const b of farm.buildings ?? []) {
    const n = (farm.livestock ?? []).filter((a) => a.species === 'rabbit' && a.buildingId === b.id).length;
    if (n && (!best || n > best.n)) best = { n, buildingId: b.id };
  }
  return best;
}

/** Karta kury: biografia, rodzice, najlepszy tydzień, nagrody. */
export function henCardPanel(game, animalId) {
  const data = game.data;
  const body = el('div');
  let sig = '';
  return {
    kind: `hen:${animalId}`,
    title: '🐔 Karta kury',
    className: 'hen-card-window',
    body,
    refresh({ state }) {
      const farm = game.player;
      const card = state.playerStats.hens[animalId];
      const live = findAnimal(farm, animalId);
      const s = JSON.stringify(card) + (live ? `${live.ageDays}${live.coopId}` : '');
      if (s === sig) return;
      sig = s;
      if (!card) return body.replaceChildren(el('p', {}, 'Brak karty tej kury.'));
      const r = rarityInfo(data, card.breed);
      const parent = (id) => {
        if (!id) return '–';
        const p = state.playerStats.hens[id];
        return p ? el('a', { href: '#', onclick: (e) => { e.preventDefault(); game.openHenCard(id); } }, `${p.name} (${breedName(data, p.breed)})`) : 'nieznany';
      };
      const kids = Object.values(state.playerStats.hens).filter((h) => h.motherId === animalId || h.fatherId === animalId);
      fill(body,
        el('div', { class: 'hen-card-head' },
          el('span', { class: 'hen-dot big', style: `background:${animalColor(data, live ?? card)}` }),
          el('div', {}, el('h3', {}, card.name), el('span', { class: 'rarity-tag', style: `background:${r.color}` }, r.name), ` ${breedName(data, card.breed)}${card.sex === 'rooster' ? ' – kogut' : ''}`)),
        kvTable([
          ['Pochodzenie', `${ORIGIN_NAMES[card.origin] ?? card.origin}, dzień ${card.day}`],
          ['Wiek', live ? ageText(live.ageDays, data.balance.time.daysPerSeason) : card.endAge !== undefined ? `${ageText(card.endAge, data.balance.time.daysPerSeason)} (w chwili odejścia)` : '–'],
          ['Zniesione jajka', card.eggs], ['Najlepszy tydzień', `${card.bestWeek} jajek`], ['Potomstwo', card.offspring],
          ['Los', card.endDay !== null ? `${REASONS[card.endReason] ?? card.endReason}, dzień ${card.endDay}${card.soldFor ? ` (${zl(card.soldFor)})` : ''}` : 'w stadzie'],
        ]),
        el('h4', {}, 'Rodzice'), el('div', {}, 'Matka: ', parent(card.motherId)), el('div', {}, 'Ojciec: ', parent(card.fatherId)),
        kids.length ? el('h4', {}, `Dzieci (${kids.length})`) : null,
        kids.length ? el('div', { class: 'note' }, ...kids.slice(0, 20).flatMap((k, i) => [i ? ', ' : '', el('a', { href: '#', onclick: (e) => { e.preventDefault(); game.openHenCard(k.id); } }, k.name)])) : null,
        card.awards.length ? el('h4', {}, 'Wyróżnienia') : null,
        ...card.awards.map((a) => el('div', {}, `🏅 ${a.text} (dzień ${a.day})`)),
        live ? el('div', { class: 'row buttons' }, btn('👀 Pokaż na mapie', () => { game.windows.close(); game.view.focusOn(animalId, 14); })) : null,
      );
    },
  };
}

/** Karta krowy lub świni: pochodzenie, mleko / waga, młode, nagrody. */
export function beastCardPanel(game, animalId) {
  const data = game.data;
  const body = el('div');
  let sig = '';
  return {
    kind: `beast:${animalId}`,
    title: '🐄 Karta zwierzęcia',
    className: 'hen-card-window',
    body,
    refresh({ state }) {
      const farm = game.player;
      const card = state.playerStats.herd?.[animalId];
      const live = farm.livestock.find((a) => a.id === animalId);
      const s = JSON.stringify(card) + JSON.stringify(live ?? null);
      if (s === sig) return;
      sig = s;
      if (!card) return body.replaceChildren(el('p', {}, 'Brak karty tego zwierzęcia.'));
      const br = data.livestock.breeds[card.breed];
      const r = data.breeds.rarities.find((x) => x.id === br?.rarity);
      const mother = card.motherId ? state.playerStats.herd?.[card.motherId] : null;
      const kids = Object.values(state.playerStats.herd ?? {}).filter((h) => h.motherId === animalId);
      fill(body,
        el('div', { class: 'hen-card-head' },
          el('span', { class: 'hen-dot big', style: `background:${br?.colors?.body ?? '#ddd'}` }),
          el('div', {}, el('h3', {}, `${speciesIcon(card.species)} ${card.name}`), r ? el('span', { class: 'rarity-tag', style: `background:${r.color}` }, r.name) : null, ` ${br?.name ?? card.breed}`)),
        kvTable([
          ['Pochodzenie', `${card.origin === 'born' ? 'urodzone w gospodarstwie' : 'kupione w miasteczku'}, dzień ${card.day}`],
          ['Wiek', live ? ageText(live.ageDays, data.balance.time.daysPerSeason) : '–'],
          card.species === 'cow' ? ['Udojone mleko', `${Math.round((card.milk ?? 0) * 10) / 10} l`] : ['Waga', `${Math.round(live?.weight ?? card.weight ?? card.startWeight ?? 0)} kg`],
          ['Młode', card.calves ?? 0],
          ['Los', card.endDay !== null ? `${BEAST_REASONS[card.endReason] ?? card.endReason}, dzień ${card.endDay}${card.soldFor ? ` (${zl(card.soldFor)})` : ''}` : 'w gospodarstwie'],
        ]),
        mother ? el('div', {}, 'Matka: ', el('a', { href: '#', onclick: (e) => { e.preventDefault(); game.openBeastCard(mother.id); } }, mother.name)) : null,
        kids.length ? el('div', { class: 'note' }, `Młode: ${kids.map((k) => k.name).join(', ')}`) : null,
        ...(card.awards ?? []).map((a) => el('div', {}, `🏅 ${a.text} (dzień ${a.day})`)),
        live ? el('div', { class: 'row buttons' }, btn('🏠 Otwórz budynek', () => game.openBuilding(live.buildingId))) : null,
      );
    },
  };
}
