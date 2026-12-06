// Pomocnicy ze wsi (etap 5.1): gracz wskazuje każdemu, CO ma robić.
// - Rewir: miejsca (kurniki, budynki ze zwierzętami, ogródek, pole, pasieka) – przełączniki.
// - Zadania w kolejności ważności – przeciąganie za ☰ (mysz i palec) albo strzałki; szablony jednym kliknięciem.
// - Godziny (rano / po południu / cały dzień) i dniówka; pasek obciążenia (praca w rewirze vs ile daje radę).
// - Raport dnia: co zrobił i czego nie zdążył (z powodem). Zasady handlowe: sprzedaż bez prowizji + reguły skupu/targu.
// Wszystko przez game.dispatch({ type: 'setHelperTasks', ... }).
import { el } from '../dom.js';
import { section, btn, lockNote } from '../windows.js';
import { zl } from '../texts.js';
import { makeSortable, moveItem } from '../sortable.js';
import {
  isUnlocked, unlockHint, helperCandidates, helperSlots, expectedWage, candidateSkills,
  helperLoad, workPlaces, normalizeHelper,
} from '../../sim/index.js';

export function helperPanel(game) {
  const list = el('div', { class: 'helper-list' });
  const hireBox = el('div');
  const body = el('div', {}, list, hireBox,
    el('p', { class: 'note' }, 'Wskaż każdemu pomocnikowi rewir (za co odpowiada) i zadania w kolejności ważności – przeciągnij za ☰ albo użyj strzałek. Czego nie zdąży, zobaczysz w raporcie dnia. Automaty w budynkach zdejmują mu pracę.'));
  let sig = '';
  return {
    kind: 'helper',
    title: '👨‍🌾 Pomocnicy',
    className: 'helper-window wide',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const places = workPlaces(data, farm);
      const s = JSON.stringify(farm.helpers.map((h) => ({ ...h, doing: null }))) + farm.level + Math.floor(farm.cash / 10)
        + helperCandidates(state, data).join() + places.map((p) => p.id).join() + JSON.stringify(farm.autoSell) + (farm.inventory.feed > 0);
      if (s === sig) return;
      sig = s;
      const cfg = data.balance.helper;
      const slots = helperSlots(data, farm);
      list.replaceChildren(...farm.helpers.map((h) => helperCard(game, state, data, farm, h, places)));
      if (!isUnlocked(data, farm, 'helper')) return hireBox.replaceChildren(el('div', { class: 'note' }, 'Pomocnika zatrudnisz ', unlockHint(data, 'helper'), '. '));
      if (farm.helpers.length >= slots) {
        const next = ['helper2', 'helper3'].find((f) => !isUnlocked(data, farm, f));
        return hireBox.replaceChildren(el('div', { class: 'note' }, `Masz komplet (${farm.helpers.length}/${slots}).`), next ? lockNote(unlockHint(data, next)) : '');
      }
      const names = helperCandidates(state, data);
      hireBox.replaceChildren(section(`Chętni do pracy (miejsca: ${farm.helpers.length}/${slots})`, names.length
        ? el('div', { class: 'helper-cands' }, ...names.slice(0, 4).map((n) => {
          const sk = candidateSkills(state, data, n);
          const wage = expectedWage(data, { skills: sk });
          return el('div', { class: 'upgrade-row' },
            el('div', { class: 'upgrade-text' }, el('b', {}, n), el('div', { class: 'note' }, skillsText(cfg, sk), ` · dniówka ok. ${zl(wage)} (cały dzień)`)),
            btn('Zatrudnij', () => game.dispatch({ type: 'hireHelper', name: n }), 'btn-primary btn-small'));
        }))
        : el('div', { class: 'note' }, 'Nikt nie szuka pracy – wszyscy pracują u sąsiadów.')));
    },
  };
}

function skillsText(cfg, sk) {
  return Object.entries(cfg.skillAreas).map(([id, name]) => `${name} ${Math.round((sk[id] ?? 0) * 100)}%`).join(', ');
}

const set = (game, h, patch) => game.dispatch({ type: 'setHelperTasks', name: h.name, ...patch });

function helperCard(game, state, data, farm, h, places) {
  normalizeHelper(data, farm, h);
  const cfg = data.balance.helper;
  const expected = expectedWage(data, h);
  const mood = h.satisfaction > 0.6 ? '😊 zadowolony' : h.satisfaction > 0.3 ? '😐 tak sobie' : '😠 chce odejść!';

  // godziny pracy i dniówka
  const hours = el('div', { class: 'seg' }, ...Object.entries(cfg.hours).map(([id, def]) => el('button', {
    class: `chip ${h.hours === id ? 'active' : ''}`, title: `${def.from}:00–${def.to}:00`, onclick: () => set(game, h, { hours: id }),
  }, def.name)));
  const wage = el('input', { type: 'number', min: 1, max: 50, step: 0.5, class: 'qty-input', value: String(h.wage) });

  // szablony
  const templates = el('div', { class: 'chips' }, ...Object.entries(cfg.templates).map(([id, t]) => el('button', {
    class: `chip ${h.template === id ? 'active' : ''}`, title: `${t.tasks.map((x) => cfg.taskDefs[x].name).join(', ')}`, onclick: () => set(game, h, { template: id }),
  }, `${t.icon} ${t.name}`)));

  // zadania: włączone (w kolejności) + wyłączone (do dodania)
  const taskList = el('ol', { class: 'sort-list' });
  h.tasks.forEach((id, i) => {
    const def = cfg.taskDefs[id];
    taskList.append(el('li', { class: 'sort-item' },
      el('span', { class: 'drag-handle', title: 'Przeciągnij, aby zmienić kolejność' }, '☰'),
      el('span', { class: 'sort-label' }, `${i + 1}. ${def.icon} ${def.name}`),
      el('span', { class: 'sort-btns' },
        btn('↑', () => set(game, h, { tasks: moveItem(h.tasks, i, Math.max(0, i - 1)) }), 'btn-tiny'),
        btn('↓', () => set(game, h, { tasks: moveItem(h.tasks, i, Math.min(h.tasks.length - 1, i + 1)) }), 'btn-tiny'),
        btn('✕', () => set(game, h, { tasks: h.tasks.filter((x) => x !== id) }), 'btn-tiny'))));
  });
  makeSortable(taskList, (from, to) => set(game, h, { tasks: moveItem(h.tasks, from, to) }));
  const off = Object.keys(cfg.taskDefs).filter((id) => !h.tasks.includes(id));
  const addTasks = off.length ? el('div', { class: 'chips' }, el('span', { class: 'note' }, 'Dodaj: '), ...off.map((id) => el('button', {
    class: 'chip', onclick: () => set(game, h, { tasks: [...h.tasks, id] }),
  }, `＋ ${cfg.taskDefs[id].icon} ${cfg.taskDefs[id].name}`))) : null;

  // rewir: przełączniki miejsc
  const rewir = el('div', { class: 'chips' }, ...places.map((p) => {
    const on = h.rewir.includes(p.id);
    return el('button', {
      class: `chip ${on ? 'active' : ''}`,
      onclick: () => set(game, h, { rewir: on ? h.rewir.filter((x) => x !== p.id) : [...h.rewir, p.id] }),
    }, `${on ? '✓ ' : ''}${p.icon} ${p.name}`);
  }));
  const others = farm.helpers.filter((x) => x !== h);
  const taken = places.filter((p) => !h.rewir.includes(p.id) && !others.some((x) => x.rewir?.includes(p.id)));

  // obciążenie
  const load = helperLoad(state, data, farm, h);
  const share = load.capacity ? load.need / load.capacity : 0;
  const loadBar = el('div', { class: 'load' },
    el('div', { class: 'meter' }, el('div', { class: `meter-fill ${share > 1 ? 'low' : share > 0.8 ? 'warn' : 'clean'}`, style: `width:${Math.min(100, Math.round(share * 100))}%` })),
    el('span', { class: `note ${share > 1 ? 'warn' : ''}` }, `Praca w rewirze: ok. ${load.need} min dziennie / daje radę ${load.capacity} min${share > 1 ? ' – za dużo! Zatrudnij kolejną osobę albo kup automat.' : ''}`));

  // raport dnia
  const reportBox = el('div', { class: 'helper-report' }, reportLine(data, places, 'Dziś', h.report), reportLine(data, places, 'Wczoraj', h.lastReport));

  // handel
  const trade = el('input', { type: 'checkbox' });
  trade.checked = h.trade !== false;
  trade.addEventListener('change', () => set(game, h, { trade: trade.checked }));
  const buyFeed = el('input', { type: 'checkbox' });
  buyFeed.checked = !!h.buyFeed;
  buyFeed.addEventListener('change', () => set(game, h, { buyFeed: buyFeed.checked }));
  const rules = Object.entries(farm.autoSell ?? {}).map(([item, r]) => `${data.items[item]?.icon ?? ''} ${data.items[item]?.name ?? item}: ponad ${r.keep} → ${r.to === 'market' ? 'targ' : 'skup'}`);

  return el('section', { class: 'panel-section helper-card' },
    el('h3', {}, `👨‍🌾 ${h.name}`),
    el('div', { class: 'note' }, skillsText(cfg, h.skills), ' · ',
      h.absentToday ? el('span', { class: 'warn' }, `dziś nie przyszedł: ${h.absentReason}`) : el('span', { class: 'good' }, 'dziś w pracy'),
      ` · ${h.daysWorked} dni · ${mood}`),
    el('div', { class: 'helper-grid' },
      el('div', {},
        el('h4', {}, 'Godziny i dniówka'), hours,
        el('div', { class: 'row buttons' }, wage, btn('Ustaw', () => game.dispatch({ type: 'setHelperWage', name: h.name, wage: Number(wage.value) }), 'btn-small'),
          el('span', { class: `note ${h.wage < expected * cfg.satisfaction.lowWage ? 'warn' : ''}` }, `oczekuje ok. ${zl(expected)}`)),
        el('h4', {}, 'Szablon'), templates,
        el('h4', {}, 'Zadania (kolejność = ważność)'), taskList, addTasks),
      el('div', {},
        el('h4', {}, 'Rewir'), rewir,
        taken.length ? el('div', { class: 'note warn' }, `Nikt nie pilnuje: ${taken.map((p) => p.name).join(', ')} – obejdź je sam (🚶 Obchód) albo dodaj do rewiru.`) : null,
        el('h4', {}, 'Obciążenie'), loadBar,
        el('h4', {}, 'Raport dnia'), reportBox,
        el('h4', {}, 'Handel'),
        el('label', { class: 'helper-task' }, trade, ' Zawozi towar do skupu i na targ wg zasad (bez prowizji pośrednika)'),
        el('label', { class: 'helper-task' }, buyFeed, ' Sam dokupuje paszę u Krysi, gdy brakuje'),
        el('div', { class: 'note' }, rules.length ? `Zasady: ${rules.join(' · ')}` : 'Brak zasad sprzedaży.', ' ', btn('⚙️ Zasady w skupie', () => game.openTown(), 'btn-tiny')))),
    el('div', { class: 'row buttons' }, btn('Zwolnij', () => game.dispatch({ type: 'fireHelper', name: h.name }), 'btn-small btn-danger')));
}

function reportLine(data, places, label, rep) {
  if (!rep) return el('div', { class: 'note' }, `${label}: –`);
  const cfg = data.balance.helper;
  const done = Object.entries(rep.done).map(([t, n]) => `${cfg.taskDefs[t]?.icon ?? '✔'}×${n}`).join(' ');
  const missed = Object.values(rep.missed).map((m) => `${cfg.taskDefs[m.task]?.icon ?? ''} ${places.find((p) => p.id === m.placeId)?.name ?? m.placeId} (${cfg.missedReasons[m.reason] ?? m.reason})`);
  return el('div', { class: 'note' },
    el('b', {}, `${label}: `), done ? `zrobił ${done}` : 'nic jeszcze nie zrobił',
    missed.length ? el('div', { class: 'warn' }, `Nie zdążył: ${missed.join(', ')}`) : null);
}
