// Pomocnicy ze wsi (etap 4: kilku, limit wg poziomu). Każdy ma umiejętności (drób, obora, pole, maszyny),
// grafik rano / po południu i dniówkę. Za niska dniówka → spada zadowolenie i pomocnik odchodzi (czasem do sąsiada).
import { el } from '../dom.js';
import { section, btn, lockNote } from '../windows.js';
import { zl } from '../texts.js';
import { isUnlocked, unlockLevel, helperCandidates, helperSlots, expectedWage, candidateSkills } from '../../sim/index.js';

export function helperPanel(game) {
  const list = el('div');
  const hireBox = el('div');
  const body = el('div', {}, list, hireBox,
    el('p', { class: 'note' }, 'Pomocnik pracuje wg grafiku: „Kury” – jajka, pasza, woda, sprzątanie; „Obora i chlewik” – dojenie, karmienie, woda, sprzątanie; „Pole” – prace z kolejki pola (ciągnikiem tylko, gdy umie prowadzić maszyny). Z każdym dniem uczy się tego, co robi.'));
  let sig = '';
  return {
    kind: 'helper',
    title: '👨‍🌾 Pomocnicy',
    className: 'helper-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const s = JSON.stringify(farm.helpers) + farm.level + Math.floor(farm.cash / 10) + helperCandidates(state, data).join();
      if (s === sig) return;
      sig = s;
      const cfg = data.balance.helper;
      const slots = helperSlots(data, farm);
      list.replaceChildren(...farm.helpers.map((h) => helperCard(game, data, h)));
      if (!isUnlocked(data, farm, 'helper')) return hireBox.replaceChildren(el('div', { class: 'note' }, 'Pomocnika zatrudnisz od poziomu ', String(unlockLevel(data, 'helper')), '. '), lockNote(unlockLevel(data, 'helper')));
      if (farm.helpers.length >= slots) {
        const next = ['helper2', 'helper3'].find((f) => !isUnlocked(data, farm, f));
        return hireBox.replaceChildren(el('div', { class: 'note' }, `Masz komplet (${farm.helpers.length}/${slots}).`), next ? lockNote(unlockLevel(data, next)) : '');
      }
      const names = helperCandidates(state, data);
      hireBox.replaceChildren(section(`Chętni do pracy (miejsca: ${farm.helpers.length}/${slots})`, names.length
        ? el('div', { class: 'helper-cands' }, ...names.slice(0, 4).map((n) => {
          const sk = candidateSkills(state, data, n);
          const wage = expectedWage(data, { skills: sk });
          return el('div', { class: 'upgrade-row' },
            el('div', { class: 'upgrade-text' }, el('b', {}, n), el('div', { class: 'note' }, skillsText(cfg, sk), ` · dniówka ok. ${zl(wage)}`)),
            btn('Zatrudnij', () => game.dispatch({ type: 'hireHelper', name: n }), 'btn-primary btn-small'));
        }))
        : el('div', { class: 'note' }, 'Nikt nie szuka pracy – wszyscy pracują u sąsiadów.')));
    },
  };
}

function skillsText(cfg, sk) {
  return Object.entries(cfg.skillAreas).map(([id, name]) => `${name} ${Math.round((sk[id] ?? 0) * 100)}%`).join(', ');
}

function helperCard(game, data, h) {
  const cfg = data.balance.helper;
  const expected = expectedWage(data, h);
  const slotSelect = (slot) => {
    const sel = el('select', { class: 'crop-select' }, ...cfg.tasks.map((t) => el('option', { value: t.id }, t.name.split(' (')[0])));
    sel.value = h.schedule[slot];
    sel.addEventListener('change', () => game.dispatch({ type: 'setHelperTasks', name: h.name, [slot]: sel.value }));
    return el('label', { class: 'helper-slot' }, `${cfg.slots[slot].name}: `, sel);
  };
  const wage = el('input', { type: 'number', min: 1, max: 50, step: 0.5, class: 'qty-input', value: String(h.wage) });
  const buyFeed = el('input', { type: 'checkbox' });
  buyFeed.checked = !!h.buyFeed;
  buyFeed.addEventListener('change', () => game.dispatch({ type: 'setHelperTasks', name: h.name, buyFeed: buyFeed.checked }));
  const mood = h.satisfaction > 0.6 ? '😊 zadowolony' : h.satisfaction > 0.3 ? '😐 tak sobie' : '😠 chce odejść!';
  return section(`👨‍🌾 ${h.name}`,
    el('div', { class: 'note' }, skillsText(cfg, h.skills)),
    el('div', {}, h.absentToday ? el('span', { class: 'note warn' }, `Dziś nie przyszedł: ${h.absentReason}. `) : el('span', { class: 'note good' }, 'Dziś w pracy. '), `Przepracował ${h.daysWorked} dni · ${mood}`),
    el('div', { class: 'meter' }, el('div', { class: `meter-fill ${h.satisfaction < 0.3 ? 'low' : 'clean'}`, style: `width:${Math.round(h.satisfaction * 100)}%` })),
    el('div', { class: 'row buttons' }, slotSelect('morning'), slotSelect('afternoon')),
    el('label', { class: 'helper-task' }, buyFeed, ' Sam dokupuje paszę u Krysi, gdy brakuje'),
    el('div', { class: 'row buttons' }, el('span', {}, 'Dniówka: '), wage, btn('Ustaw', () => game.dispatch({ type: 'setHelperWage', name: h.name, wage: Number(wage.value) }), 'btn-small'),
      el('span', { class: `note ${h.wage < expected * cfg.satisfaction.lowWage ? 'warn' : ''}` }, `oczekuje ok. ${zl(expected)}`),
      btn('Zwolnij', () => game.dispatch({ type: 'fireHelper', name: h.name }), 'btn-small btn-danger')));
}
