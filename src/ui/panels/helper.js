// Pomocnik ze wsi: zatrudnienie, dniówka, lista zadań (zaznaczasz, co ma robić), stan i umiejętność.
import { el, setText } from '../dom.js';
import { section, btn, lockNote } from '../windows.js';
import { zl } from '../texts.js';
import { isUnlocked, unlockLevel, helperCandidates, helperWage } from '../../sim/index.js';

export function helperPanel(game) {
  const status = el('div');
  const tasksBox = el('div', { class: 'helper-tasks' });
  const hireBox = el('div');
  const fireBtn = btn('Zwolnij', () => game.dispatch({ type: 'fireHelper' }), 'btn-small btn-danger');
  const body = el('div', {}, status, section('Zadania', tasksBox), hireBox, el('div', { class: 'row buttons' }, fireBtn),
    el('p', { class: 'note' }, 'Pomocnik obchodzi gospodarstwo rano, w południe i wieczorem. Z każdym dniem pracy uczy się i rzadziej coś pomija – ale bywa, że nie przyjdzie (wesele, festyn, „ból głowy”).'));
  let sig = '';
  return {
    kind: 'helper',
    title: '👨‍🌾 Pomocnik',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const h = farm.helper;
      const s = JSON.stringify(h) + farm.level + Math.floor(farm.cash / 10);
      if (s === sig) return;
      sig = s;
      fireBtn.style.display = h ? '' : 'none';
      if (!h) {
        setText(status, 'Nie masz pomocnika. Ktoś ze wsi chętnie dorobi – za dniówkę zbierze jajka, nakarmi i napoi kury, posprząta.');
        tasksBox.replaceChildren(el('div', { class: 'note' }, '—'));
        if (!isUnlocked(data, farm, 'helper')) return hireBox.replaceChildren(lockNote(unlockLevel(data, 'helper')));
        const names = helperCandidates(state, data);
        const wage = helperWage(data, { skill: data.balance.helper.startSkill });
        hireBox.replaceChildren(section(`Chętni (dniówka ok. ${zl(wage)}, rośnie z umiejętnością)`, names.length
          ? el('div', { class: 'row buttons' }, ...names.map((n) => btn(`Zatrudnij: ${n}`, () => game.dispatch({ type: 'hireHelper', name: n }), 'btn-primary btn-small')))
          : el('div', { class: 'note' }, 'Nikt nie szuka pracy – wszyscy pracują u sąsiadów.')));
        return;
      }
      hireBox.replaceChildren();
      status.replaceChildren(
        el('div', {}, el('b', {}, h.name), ` – umiejętność ${Math.round(h.skill * 100)}%, przepracował ${h.daysWorked} dni, dniówka ${zl(helperWage(data, h))}.`),
        h.absentToday ? el('div', { class: 'note warn' }, `Dziś nie przyszedł: ${h.absentReason}`) : el('div', { class: 'note good' }, 'Dziś w pracy.'));
      tasksBox.replaceChildren(...data.balance.helper.tasks.map((t) => {
        const box = el('input', { type: 'checkbox' });
        box.checked = !!h.tasks[t.id];
        box.addEventListener('change', () => game.dispatch({ type: 'setHelperTasks', tasks: { [t.id]: box.checked } }));
        return el('label', { class: 'helper-task' }, box, ` ${t.name}`);
      }));
    },
  };
}
