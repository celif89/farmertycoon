// Ekran nowej gry: wybór poziomu trudności albo „Własne ustawienia” (suwaki).
import { el, setText } from '../dom.js';
import { section, btn } from '../windows.js';

export function newGamePanel(game, { first = false } = {}) {
  const data = game.data;
  let chosen = data.difficulty.default;
  const custom = { ...data.difficulty.levels.find((l) => l.id === data.difficulty.default).params };
  const cards = [...data.difficulty.levels, { id: 'custom', icon: '🛠️', name: 'Własne ustawienia', desc: 'Ustaw wszystko po swojemu suwakami poniżej.' }].map((l) =>
    el('button', { class: 'diff-card', 'data-id': l.id, onclick: () => select(l.id) }, el('span', { class: 'diff-icon' }, l.icon), el('b', {}, l.name), el('span', { class: 'note' }, l.desc)));
  const sliders = el('div', { class: 'sliders' });
  for (const [key, def] of Object.entries(data.difficulty.custom)) {
    const val = el('span', { class: 'slider-val' });
    const input = el('input', { type: 'range', min: def.min, max: def.max, step: def.step, value: custom[key] });
    const show = () => setText(val, key === 'bankruptcyDays' && Number(input.value) === 0 ? 'wyłączone' : input.value);
    input.addEventListener('input', () => {
      custom[key] = Number(input.value);
      show();
      select('custom');
    });
    show();
    sliders.append(el('label', { class: 'slider' }, el('span', {}, def.name), input, val));
  }
  const customBox = section('Własne ustawienia', sliders);
  function select(id) {
    chosen = id;
    cards.forEach((c) => c.classList.toggle('selected', c.dataset.id === id));
    customBox.classList.toggle('dim', id !== 'custom');
  }
  select(chosen);
  const start = btn('🐣 Zaczynamy!', () => game.startNewGame(chosen, chosen === 'custom' ? { ...custom } : null), 'btn-primary btn-big');
  const body = el('div', { class: 'newgame' },
    el('p', {}, first ? 'Witaj w Kokoszkowie! Zaczynasz z dwiema kurami i małym kurnikiem. Obok gospodarzą Tani Heniek i pani Grażyna – zobaczymy, kto pierwszy zostanie najważniejszym gospodarzem w okolicy!' : 'Zacznij od nowa. Obecna gra zostanie zastąpiona.'),
    el('div', { class: 'diff-cards' }, ...cards),
    customBox,
    el('p', { class: 'note' }, 'Poziom trudności możesz później obniżyć w menu (podwyższyć tylko przy nowej grze).'),
    el('div', { class: 'row buttons center' }, start, first ? null : btn('Anuluj', () => game.windows.close())));
  return { kind: 'newgame', title: first ? '🐔 Nowe gospodarstwo' : '🆕 Nowa gra', className: 'newgame-window', modal: first, body };
}

/** Okno „Awans na poziom X” z listą odblokowań. */
export function levelUpPanel(game, e) {
  const list = e.unlocks.length
    ? el('ul', { class: 'unlocks' }, ...e.unlocks.map((u) => el('li', {}, '🔓 ', u.name)))
    : null;
  const body = el('div', { class: 'levelup' },
    el('div', { class: 'levelup-badge' }, e.level),
    el('p', {}, `Gospodarz rośnie w siłę! Dostajesz punkt rozwoju gospodarstwa${e.devPoints > 1 ? ` (×${e.devPoints})` : ''} i punkt umiejętności.`),
    list,
    el('div', { class: 'row buttons center' },
      btn('🌳 Rozwój gospodarstwa', () => { game.windows.close(); game.openDevelopment(); }, 'btn-primary'),
      btn('⭐ Umiejętność', () => { game.windows.close(); game.openSkills(); }),
      btn('Super!', () => game.windows.close())));
  return { kind: 'levelup', title: `🎉 Awans na poziom ${e.level}!`, className: 'levelup-window', body };
}

/** Bankructwo. */
export function bankruptPanel(game) {
  const easier = game.data.difficulty.levels.filter((l) => l.rank < game.sim.state.settings.difficulty.rank);
  const body = el('div', { class: 'message' },
    el('div', { class: 'event-icon' }, '📉'),
    el('p', {}, 'Za długo na minusie… Krysia skreśliła zeszyt, a komornik zapukał do bramy. Gospodarstwo zbankrutowało.'),
    el('div', { class: 'row buttons center' },
      btn('🆕 Nowa gra', () => game.openNewGame(), 'btn-primary'),
      ...easier.filter((l) => !l.params.bankruptcyDays).map((l) => btn(`Grać dalej na „${l.name}”`, () => { game.dispatch({ type: 'setDifficulty', level: l.id }); game.windows.close(); }))));
  return { kind: 'bankrupt', title: '☠️ Bankructwo', modal: true, body };
}
