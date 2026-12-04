// Scenariusze (etap 5): dialog na początek, okno celów (postęp, kłosy, raty długu, zaufanie wsi) i ekran końca
// (dialog wygranej / porażki, podsumowanie, ocena 1–3 kłosy, „Spróbuj jeszcze raz”, „Następny scenariusz”, „Menu”).
// Okna czytają stan przez scenarioStatus(); akcje (spłata długu) idą przez game.dispatch.
import { el, setText } from '../dom.js';
import { section, btn } from '../windows.js';
import { zl } from '../texts.js';
import { scenarioDef, scenarioStatus, calendarOf, dayOf, rankOf } from '../../sim/index.js';
import { starsNode, daysText } from './newgame.js';

const PARAM_NAMES = { marketPrice: 'ceny na targu', standTraffic: 'kupcy przy stoisku', rabbitPrice: 'ceny królików', shopPrice: 'ceny w sklepie' };

const LOSE_REASONS = {
  missedInstallment: 'Rata nie wpłynęła na czas – bank nie czekał.',
  timeUp: 'Czas minął, a nie wszystkie cele zostały osiągnięte.',
  bankrupt: 'Gospodarstwo zbankrutowało.',
  animalLost: 'Zginęło zwierzę – a miało przetrwać wszystko.',
  negativeCash: 'Na koniec zostały długi (gotówka poniżej zera).',
  debug: 'Przegrana z panelu testowego.',
};

/** „jesień, dzień 5 (za 3 dni)” dla dnia gry. */
export function dayLabel(data, state, day) {
  const cal = calendarOf((day - 1) * data.balance.time.minutesPerDay, data);
  const left = day - dayOf(state.time.minute, data);
  const when = left <= 0 ? 'dziś' : left === 1 ? 'jutro' : `za ${left} dni`;
  const year = cal.year !== calendarOf(state.time.minute, data).year ? ` roku ${cal.year}` : '';
  return `${cal.season.name.toLowerCase()}${year}, dzień ${cal.dayInSeason} (${when})`;
}

function modsText(mods) {
  return mods.map((m) => {
    const name = PARAM_NAMES[m.param] ?? m.param;
    if (m.op === 'mul') return `${name} ${m.value < 1 ? '−' : '+'}${Math.round(Math.abs(1 - m.value) * 100)}%`;
    return `${name} ${m.value > 0 ? '+' : ''}${m.value}`;
  }).join(', ');
}

/** Jedna linijka dialogu: awatar (emoji), kto, co mówi. */
function speech(line) {
  return el('div', { class: 'speech-line' },
    el('div', { class: 'speech-avatar', title: line.who }, line.icon ?? '🙂'),
    el('div', { class: 'speech-bubble' }, el('b', {}, line.who), el('p', {}, line.text)));
}

function goalRow(g) {
  const done = g.value >= g.target;
  return el('div', { class: `scen-goal ${done ? 'done' : ''}` },
    el('div', { class: 'scen-goal-head' }, el('span', {}, `${done ? '✅' : '🎯'} ${g.title}`), el('b', {}, g.target > 1 ? `${g.value}/${g.target}` : done ? 'gotowe' : '…')),
    el('div', { class: 'goal-bar' }, el('div', { class: 'goal-fill', style: `width:${Math.round((100 * g.value) / g.target)}%` })));
}

/** Kryteria kłosów: 1 za wygraną + po jednym za każdy dodatkowy warunek. */
function starCriteria(def, done = null) {
  return el('ul', { class: 'star-criteria' },
    el('li', { class: done ? 'ok' : '' }, `🌾 Wygrana – wszystkie cele${done ? ' ✔' : ''}`),
    ...(def.stars ?? []).map((st, i) => el('li', { class: done ? (done[i] ? 'ok' : 'miss') : '' }, `🌾 ${st.title}${done ? (done[i] ? ' ✔' : ' ✖') : ''}`)));
}

/**
 * Dialog na początek scenariusza: kwestie po kolei („Dalej”), na końcu cele i „Do roboty!”.
 * Okno modalne – gra stoi, dopóki gracz nie przeczyta.
 */
export function scenarioIntroPanel(game, { onDone } = {}) {
  const data = game.data;
  const s = game.sim.state.scenario;
  const def = scenarioDef(data, s.id);
  const lines = def.dialogues?.intro ?? [];
  const list = el('div', { class: 'speech-list' });
  const outro = el('div', { class: 'scen-intro-goals' },
    el('p', { class: 'scen-desc-big' }, def.desc),
    section(`Cele – masz ${daysText(data, def.days)}`, ...def.goals.map((g) => el('div', {}, `🎯 ${g.title}`))),
    section('Ocena', starCriteria(def)));
  outro.style.display = 'none';
  let i = 0;
  const nextBtn = btn('Dalej ▸', () => step(), 'btn-primary');
  const skipBtn = btn('Pomiń rozmowę', () => {
    while (i < lines.length) step();
    step(); // od razu cele
  });
  const finish = () => {
    game.windows.close();
    onDone?.();
  };
  function step() {
    if (i < lines.length) {
      list.append(speech(lines[i]));
      i += 1;
      list.lastChild?.scrollIntoView?.({ block: 'nearest' });
      return;
    }
    if (outro.style.display === 'none') {
      outro.style.display = '';
      skipBtn.style.display = 'none';
      setText(nextBtn, '💪 Do roboty!');
      return;
    }
    finish();
  }
  step();
  const body = el('div', { class: 'scen-intro' }, list, outro, el('div', { class: 'row buttons center' }, nextBtn, skipBtn));
  return { kind: 'scenarioIntro', title: `${def.icon} ${def.name}`, className: 'scenario-window', modal: true, body };
}

/** Okno scenariusza (stuknięcie w żeton w HUD): cele z paskami, dni, kłosy, raty długu, zaufanie wsi. */
export function scenarioPanel(game) {
  const data = game.data;
  const state = game.sim.state;
  const def = scenarioDef(data, state.scenario.id);
  const head = el('div', { class: 'scen-status' });
  const goals = el('div', { class: 'scen-goals' });
  const extra = [];

  // dług (Spadek po dziadku): rata, termin, spłata wcześniej
  let debt = null;
  if (def.debt) {
    const info = el('div', { class: 'debt-info' });
    const amount = el('input', { class: 'qty-input debt-input', type: 'number', min: '1', step: '10', inputmode: 'numeric', 'aria-label': 'Kwota' });
    const pay = (v) => {
      const r = game.dispatch({ type: 'payDebt', amount: Number(v) });
      if (r.ok) game.toasts.show(`💳 Wpłacono ${zl(r.events[0].amount)}. Do spłaty zostało ${zl(r.events[0].left)}.`, 'good', 3500);
    };
    const payNext = btn('', () => pay(debt.nextAmount), 'btn-small btn-primary');
    const payAll = btn('', () => pay(debt.left), 'btn-small');
    const payOwn = btn('💳 Spłać wcześniej', () => { if (Number(amount.value) > 0) pay(amount.value); }, 'btn-small');
    debt = { info, payNext, payAll, nextAmount: 0, left: 0 };
    extra.push(section('💳 Dług dziadka', info,
      el('div', { class: 'row buttons debt-buttons' }, payNext, payAll),
      el('div', { class: 'row debt-own' }, el('span', {}, 'Inna kwota:'), amount, el('span', {}, 'zł'), payOwn),
      el('p', { class: 'note' }, `Bank sam pobiera ratę z konta o ${def.debt.dueHour}:00 w dniu terminu. Jak nie będzie pieniędzy – przegrywasz. Nadwyżkę możesz wpłacić wcześniej.`)));
  }

  // zaufanie wsi (Z miasta na wieś)
  const trust = def.rules?.trust;
  let trustLine = null;
  if (trust) {
    trustLine = el('div', { class: 'trust-line' });
    extra.push(section('🤝 Zaufanie wsi', trustLine,
      el('p', { class: 'note' }, 'Zaufanie zdobywasz pracą: festyny, pomoc sąsiadom, zamówienia na czas, uczciwe ceny.')));
  }

  // inne reguły: konkursy, dozwolone gałęzie
  const rules = [];
  for (const f of def.rules?.festivals ?? []) {
    const season = data.balance.time.seasons.find((x) => x.id === f.season);
    rules.push(`🎪 ${data.events.defs[f.event]?.title ?? f.event} – co roku: ${season?.name.toLowerCase()}, dzień ${f.day}`);
  }
  if (def.rules?.allowedBranches) {
    rules.push(`🌳 Tylko gałęzie: ${def.rules.allowedBranches.map((b) => data.development.branches.find((x) => x.id === b)?.name ?? b).join(', ')}`);
  }
  if (rules.length) extra.push(section('📜 Zasady', ...rules.map((r) => el('div', {}, r))));

  const stars = el('div');
  const body = el('div', { class: 'scen-panel' },
    head,
    section('🎯 Cele', goals),
    ...extra,
    section('🌾 Ocena', stars),
    el('details', { class: 'scen-story' }, el('summary', {}, '📖 O scenariuszu ▾'), el('p', {}, def.desc)),
    el('div', { class: 'row buttons center' },
      state.scenario.result ? btn('🏁 Podsumowanie', () => game.openScenarioEnd()) : null,
      btn('💬 Rozmowa od nowa', () => game.openScenarioIntro()),
      btn('Wróć do gry', () => game.windows.close(), 'btn-primary')));

  let sig = '';
  return {
    kind: 'scenario',
    title: `${def.icon} ${def.name}`,
    className: 'scenario-window',
    body,
    refresh({ state: st }) {
      const status = scenarioStatus(st, data);
      if (!status) return;
      const farm = game.player;
      const rep = Math.floor(farm.reputation);
      const s = JSON.stringify([status.daysLeft, status.goals, status.debt, rep, status.result, Math.floor(st.time.minute / 60)]);
      if (s === sig) return;
      sig = s;
      head.replaceChildren(
        el('div', { class: 'scen-days' }, status.result ? (status.result === 'win' ? '🏆 Wygrana!' : '❌ Przegrana') : `⏳ Zostało ${status.daysLeft} ${status.daysLeft === 1 ? 'dzień' : 'dni'}`),
        el('div', { class: 'note' }, `Teraz: ${status.season.toLowerCase()} · koniec: ${dayLabel(data, st, st.scenario.endDay)}`));
      goals.replaceChildren(...status.goals.map(goalRow),
        ...(def.goals.some((g) => g.type === 'rank') ? [el('div', { class: 'note' }, `Twoje miejsce w rankingu: ${rankOf(st, data, farm.id)}`)] : []));
      stars.replaceChildren(...[status.result === 'win' ? starsNode(status.stars, 3, 'big') : null, starCriteria(def, status.result === 'win' ? st.scenario.starsDone : null)].filter(Boolean));
      if (debt && status.debt) {
        const next = status.debt.next;
        debt.left = status.debt.left;
        debt.nextAmount = next?.amount ?? 0;
        const total = def.debt.total;
        debt.info.replaceChildren(
          el('div', { class: 'scen-goal-head' }, el('span', {}, `Spłacono ${zl(total - status.debt.left)} z ${zl(total)}`), el('b', {}, status.debt.left > 0 ? `zostało ${zl(status.debt.left)}` : '✅ spłacony!')),
          el('div', { class: 'goal-bar' }, el('div', { class: 'goal-fill', style: `width:${Math.round((100 * (total - status.debt.left)) / total)}%` })),
          next ? el('div', { class: 'debt-next' }, `📅 Najbliższa rata: `, el('b', {}, zl(next.amount)), ` – ${dayLabel(data, st, next.day)}, o ${def.debt.dueHour}:00`) : el('div', { class: 'debt-next' }, '🎉 Wszystkie raty spłacone.'));
        setText(debt.payNext, next ? `Spłać ratę (${zl(next.amount)})` : 'Rata spłacona');
        debt.payNext.disabled = !next;
        setText(debt.payAll, status.debt.left > 0 ? `Spłać wszystko (${zl(status.debt.left)})` : 'Nic do spłaty');
        debt.payAll.disabled = status.debt.left <= 0;
      }
      if (trustLine) {
        const ok = rep >= trust.below;
        trustLine.replaceChildren(
          el('div', { class: 'scen-goal-head' }, el('span', {}, `Reputacja ${rep}/${trust.below}`), el('b', {}, ok ? '✅ wieś ci ufa' : '😒 nieufni')),
          el('div', { class: 'goal-bar' }, el('div', { class: 'goal-fill', style: `width:${Math.min(100, Math.round((100 * rep) / trust.below))}%` })),
          el('div', { class: ok ? 'note' : 'trust-bad' }, ok ? 'Ceny i ruch przy stoisku już normalne.' : `Dopóki reputacja < ${trust.below}: ${modsText(trust.mods)}.`));
      }
    },
  };
}

/** Ekran końca scenariusza. */
export function scenarioEndPanel(game, { newBest = false, nextId = null } = {}) {
  const data = game.data;
  const state = game.sim.state;
  const s = state.scenario;
  const def = scenarioDef(data, s.id);
  const win = s.result === 'win';
  const farm = game.player;
  const status = scenarioStatus(state, data);
  const days = (s.endedDay ?? dayOf(state.time.minute, data)) - s.startDay + 1;
  const animals = farm.animals.length + (farm.livestock ?? []).length + (farm.hives ?? []).length;
  const summary = el('div', { class: 'end-stats' },
    ...[
      ['📅', 'Dni gry', `${Math.max(1, days)} z ${def.days}`],
      ['💰', 'Gotówka', zl(farm.cash)],
      ['🤝', 'Reputacja', Math.round(farm.reputation)],
      ['🐾', 'Zwierzęta', animals],
      ['📈', 'Zarobione', zl(farm.stats.moneyEarned ?? 0)],
      ['⭐', 'Poziom', farm.level],
    ].map(([i, k, v]) => el('div', { class: 'end-stat' }, el('span', { class: 'end-icon' }, i), el('span', { class: 'note' }, k), el('b', {}, String(v)))));
  const body = el('div', { class: `scen-end ${win ? 'win' : 'lose'}` },
    el('div', { class: 'end-banner' }, win ? '🏆 Wygrana!' : '❌ Tym razem się nie udało'),
    win ? el('div', { class: 'end-stars' }, starsNode(s.stars, 3, 'huge'), newBest ? el('div', { class: 'new-best' }, '✨ Nowy rekord!') : null) : el('p', { class: 'end-reason' }, LOSE_REASONS[s.reason] ?? ''),
    el('div', { class: 'speech-list' }, ...(def.dialogues?.[win ? 'win' : 'lose'] ?? []).map(speech)),
    section('🎯 Cele', ...status.goals.map(goalRow)),
    win ? section('🌾 Kłosy', starCriteria(def, s.starsDone)) : null,
    section('📊 Podsumowanie', summary),
    el('div', { class: 'ng-footer row buttons center end-buttons' },
      btn('🔁 Spróbuj jeszcze raz', () => game.startNewGame({ mode: 'scenario', scenario: s.id }), win ? '' : 'btn-primary'),
      nextId ? btn(`▶ Następny: ${scenarioDef(data, nextId).name}`, () => game.startNewGame({ mode: 'scenario', scenario: nextId }), 'btn-primary') : null,
      btn('📜 Menu', () => game.openNewGame({ mode: 'scenario' })),
      btn('Zostań we wsi', () => { game.windows.close(); game.setSpeed(1); }, 'btn-ghost')));
  return {
    kind: 'scenarioEnd',
    title: `${def.icon} ${def.name}`,
    className: 'scenario-window',
    modal: true,
    body,
    onOpen: () => {
      game.setSpeed(0);
      if (win) game.fly.confetti(s.stars * 50);
    },
  };
}
