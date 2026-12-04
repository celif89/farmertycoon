// Ekran nowej gry (etap 5): tryb (swobodna gra / scenariusz / piaskownica), start, kod wsi z opisem świata,
// poziom trudności (karty + „Własne ustawienia” suwakami), konkurenci; w scenariuszach – lista z kłosami i kłódkami.
// Jedno przewijane okno, duże karty pod palec. Grę zaczyna game.startNewGame(opcje).
import { el, setText } from '../dom.js';
import { section, btn } from '../windows.js';
import { zl } from '../texts.js';
import { normalizeCode, codeFromNumber, generateWorld, describeWorld, unlockedScenarios } from '../../sim/index.js';
import { loadScenarioProgress } from '../storage.js';

const MODES = [
  { id: 'free', icon: '🌻', name: 'Swobodna gra', desc: 'Własne gospodarstwo, cele i sąsiedzi do wyprzedzenia.' },
  { id: 'scenario', icon: '📖', name: 'Scenariusz', desc: 'Historia z celem, terminem i oceną w kłosach.' },
  { id: 'sandbox', icon: '🏖️', name: 'Piaskownica', desc: 'Wszystko odblokowane, bez rankingu i celów. Osobny zapis.' },
];

const RIVALS = [
  { id: 'classic', icon: '🧢👒', name: 'Heniek i Grażyna', desc: 'Starzy znajomi: Heniek zaczyna od świnki albo kurnika, Grażyna – od kurnika albo pasieki.' },
  { id: 'random', icon: '🎲', name: 'Losowi sąsiedzi', desc: 'Dwoje gospodarzy z okolicy – losowe imiona, charaktery i starty.' },
];

/** Losowy kod wsi (interfejs może używać Math.random – symulacja dostaje gotowy kod). */
export function randomCode(data) {
  return codeFromNumber(data, Math.floor(Math.random() * 2 ** 31));
}

/** „40 dni (1 rok)”, „10 dni (1 pora roku)”. */
export function daysText(data, days) {
  const perSeason = data.balance.time.daysPerSeason;
  const perYear = perSeason * data.balance.time.seasons.length;
  if (days >= perYear && days % perYear === 0) {
    const y = days / perYear;
    return `${days} dni (${y} ${y === 1 ? 'rok' : 'lata'})`;
  }
  if (days % perSeason === 0) {
    const s = days / perSeason;
    return `${days} dni (${s} ${s === 1 ? 'pora roku' : 'pory roku'})`;
  }
  return `${days} dni`;
}

/** Kłosy 1–3 (zdobyte pełne, brakujące wyblakłe). */
export function starsNode(n, max = 3, cls = '') {
  return el('span', { class: `kloses ${cls}`, title: `${n} z ${max} kłosów` }, ...Array.from({ length: max }, (_, i) => el('span', { class: i < n ? 'klos on' : 'klos' }, '🌾')));
}

/** Opis wsi z kodu (gleba, teren, położenie, cechy działki, okolica, sąsiad, wróżby na rok). */
export function worldLines(data, code, start) {
  const world = generateWorld(data, code, { start });
  return describeLines(data, world);
}

/** Linie opisu gotowego świata (też dla bieżącej gry – menu, statystyki). */
export function describeLines(data, world) {
  const d = describeWorld(data, world);
  // charakteru roku nie zdradzamy wprost – tylko pierwsza plotka (jak we wsi)
  const yearHint = data.worldgen.years[world.year]?.gossip?.[0];
  return [
    ['🌱', 'Gleba', `${d.soil} – ${d.soilDesc}`],
    ['⛰️', 'Działka', `${d.terrain}, ${d.location}`],
    ['✨', 'Cechy działki', d.features.length ? d.features.join(', ') : 'nic szczególnego – czysta karta'],
    ['🌳', 'Okolica', d.surroundings.length ? d.surroundings.join(', ') : 'pola i łąki'],
    ['🏠', 'Najbliższy sąsiad', d.neighbour || '—'],
    ['🌦️', 'Wróżby na rok', yearHint ? `„${yearHint}”` : 'Ludzie nie wróżą nic szczególnego.'],
  ];
}

export function worldDescNode(lines) {
  return lines.map(([icon, k, v]) => el('div', { class: 'world-line' }, el('span', { class: 'wl-icon' }, icon), el('b', {}, `${k}: `), v));
}

/** Kopiowanie do schowka (z zapasowym sposobem dla starszych przeglądarek). */
export async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    const ta = el('textarea', { style: 'position:fixed;left:-9999px;top:0' });
    ta.value = text;
    document.body.append(ta);
    ta.select();
    let ok = false;
    try { ok = document.execCommand('copy'); } catch { ok = false; }
    ta.remove();
    return ok;
  }
}

export function newGamePanel(game, { first = false, mode = 'free', scenario = null } = {}) {
  const data = game.data;
  const progress = loadScenarioProgress();
  const unlocked = unlockedScenarios(data, progress);
  const opt = {
    mode,
    start: data.starts.default,
    code: randomCode(data),
    difficulty: data.difficulty.default,
    rivals: 'classic',
    scenario: scenario && unlocked.includes(scenario) ? scenario : unlocked.find((id) => !progress[id]?.stars) ?? unlocked[0],
    sandboxCash: data.scenarios.sandbox.cash.default,
  };
  const custom = { ...data.difficulty.levels.find((l) => l.id === data.difficulty.default).params };

  // ---- 1. tryb ----
  const modeBtns = MODES.map((m) => el('button', { class: 'mode-card', 'data-id': m.id, onclick: () => setMode(m.id) },
    el('span', { class: 'mode-icon' }, m.icon), el('b', {}, m.name), el('span', { class: 'note' }, m.desc)));

  // ---- 2. start ----
  const startCards = data.starts.order.map((id) => {
    const s = data.starts.starts[id];
    return el('button', { class: 'start-card', 'data-id': id, onclick: () => { opt.start = id; sync(); } },
      el('span', { class: 'start-pic' }, s.icon),
      el('b', { class: 'start-name' }, s.name),
      el('span', { class: 'start-have' }, s.summary),
      el('span', { class: 'start-rhythm' }, s.rhythm),
      el('span', { class: 'start-diff', title: 'Trudność startu' }, 'Trudność: ', '★'.repeat(s.difficulty), el('span', { class: 'off' }, '★'.repeat(Math.max(0, 3 - s.difficulty)))));
  });
  const startBox = section('Od czego zaczynasz?', el('div', { class: 'start-cards' }, ...startCards));

  // ---- 3. wieś (kod) ----
  const codeInput = el('input', { class: 'code-input', type: 'text', maxlength: String(data.worldgen.code.length), autocomplete: 'off', autocapitalize: 'characters', spellcheck: 'false', 'aria-label': 'Kod wsi' });
  codeInput.value = opt.code;
  codeInput.addEventListener('input', () => {
    const norm = normalizeCode(data, codeInput.value);
    if (norm !== codeInput.value) codeInput.value = norm;
    opt.code = norm;
    sync();
  });
  const worldBox = el('div', { class: 'world-desc' });
  const villageBox = section('Twoja wieś',
    el('div', { class: 'code-row' },
      el('label', { class: 'code-label' }, 'Kod wsi'), codeInput,
      btn('🎲 Losuj', () => { opt.code = randomCode(data); codeInput.value = opt.code; sync(); }, 'btn-small'),
      btn('📋 Kopiuj', async () => {
        const ok = await copyText(opt.code);
        game.toasts.show(ok ? `📋 Skopiowano kod wsi: ${opt.code}` : `Kod wsi: ${opt.code} – przepisz go ręcznie.`, ok ? 'good' : 'info');
      }, 'btn-small')),
    worldBox,
    el('p', { class: 'note' }, 'Ten sam kod = ta sama wieś (gleba, cechy działki, sąsiedzi). Podaj go znajomym!'));

  // ---- 4. trudność ----
  const diffCards = [...data.difficulty.levels, { id: 'custom', icon: '🛠️', name: 'Własne ustawienia', desc: 'Ustaw wszystko po swojemu suwakami poniżej.' }].map((l) =>
    el('button', { class: 'diff-card', 'data-id': l.id, onclick: () => { opt.difficulty = l.id; sync(); } }, el('span', { class: 'diff-icon' }, l.icon), el('b', {}, l.name), el('span', { class: 'note' }, l.desc)));
  const sliders = el('div', { class: 'sliders' });
  for (const [key, def] of Object.entries(data.difficulty.custom)) {
    const val = el('span', { class: 'slider-val' });
    const input = el('input', { type: 'range', min: def.min, max: def.max, step: def.step, value: custom[key] });
    const show = () => setText(val, key === 'bankruptcyDays' && Number(input.value) === 0 ? 'wyłączone' : input.value);
    input.addEventListener('input', () => {
      custom[key] = Number(input.value);
      show();
      opt.difficulty = 'custom';
      sync();
    });
    show();
    sliders.append(el('label', { class: 'slider' }, el('span', {}, def.name), input, val));
  }
  const customBox = section('Własne ustawienia', sliders);
  const diffBox = section('Poziom trudności', el('div', { class: 'diff-cards' }, ...diffCards), customBox,
    el('p', { class: 'note' }, 'Poziom trudności możesz później obniżyć w menu (podwyższyć tylko przy nowej grze).'));

  // ---- 5. konkurenci ----
  const rivalCards = RIVALS.map((r) => el('button', { class: 'rival-card', 'data-id': r.id, onclick: () => { opt.rivals = r.id; sync(); } },
    el('span', { class: 'mode-icon' }, r.icon), el('b', {}, r.name), el('span', { class: 'note' }, r.desc)));
  const rivalBox = section('Sąsiedzi do wyprzedzenia', el('div', { class: 'rival-cards' }, ...rivalCards));

  // ---- piaskownica: gotówka ----
  const C = data.scenarios.sandbox.cash;
  const cashVal = el('span', { class: 'slider-val' });
  const cashInput = el('input', { type: 'range', min: C.min, max: C.max, step: C.step, value: opt.sandboxCash });
  cashInput.addEventListener('input', () => { opt.sandboxCash = Number(cashInput.value); sync(); });
  const cashBox = section('Gotówka na start', el('label', { class: 'slider' }, el('span', {}, '💰 Ile pieniędzy?'), cashInput, cashVal),
    el('p', { class: 'note' }, 'W piaskownicy całe drzewko rozwoju jest od razu odblokowane. Nie ma rankingu ani celów – buduj dla przyjemności.'));

  // ---- scenariusze ----
  const scenCards = data.scenarios.order.map((id, i) => {
    const s = data.scenarios.scenarios[id];
    const open = unlocked.includes(id);
    const best = progress[id]?.stars ?? 0;
    const st = data.starts.starts[s.start];
    return el('button', { class: `scen-card ${open ? '' : 'locked'}`, 'data-id': id, disabled: open ? null : true, onclick: () => { opt.scenario = id; sync(); } },
      el('span', { class: 'scen-icon' }, open ? s.icon : '🔒'),
      el('span', { class: 'scen-main' },
        el('span', { class: 'scen-head' }, el('b', {}, `${i + 1}. ${s.name}`), starsNode(best)),
        el('span', { class: 'scen-meta' }, `⏳ ${daysText(data, s.days)} · ${st.icon} ${st.name} · 🗺️ ${s.code}${progress[id]?.wins ? ` · wygrane: ${progress[id].wins}` : ''}`),
        el('span', { class: 'scen-desc' }, open ? s.desc : '🔒 Odblokuj, wygrywając poprzedni scenariusz.')));
  });
  const scenBox = section('Wybierz scenariusz', el('div', { class: 'scen-list' }, ...scenCards),
    el('p', { class: 'note' }, 'Za wygraną dostajesz 1–3 kłosy 🌾. Kolejne scenariusze odblokowują się po kolei. Każda próba to ta sama wieś, ale inny los.'));

  // ---- start ----
  const summary = el('div', { class: 'ng-summary' });
  const warn = el('p', { class: 'note ng-warn' });
  const startBtn = btn('🐣 Zaczynamy!', () => go(), 'btn-primary btn-big');
  const footer = el('div', { class: 'ng-footer' }, summary, el('div', { class: 'row buttons center' }, startBtn, first ? null : btn('Anuluj', () => game.windows.close())), warn);

  function go() {
    const base = { difficulty: opt.difficulty, customDifficulty: opt.difficulty === 'custom' ? { ...custom } : null };
    if (opt.mode === 'scenario') return game.startNewGame({ mode: 'scenario', scenario: opt.scenario });
    if (opt.mode === 'sandbox') return game.startNewGame({ ...base, mode: 'sandbox', start: opt.start, code: opt.code || randomCode(data), sandboxCash: opt.sandboxCash });
    return game.startNewGame({ ...base, mode: 'free', start: opt.start, code: opt.code || randomCode(data), rivals: opt.rivals });
  }

  let worldSig = '';
  function sync() {
    const m = opt.mode;
    modeBtns.forEach((b) => b.classList.toggle('selected', b.dataset.id === m));
    startCards.forEach((c) => c.classList.toggle('selected', c.dataset.id === opt.start));
    diffCards.forEach((c) => c.classList.toggle('selected', c.dataset.id === opt.difficulty));
    rivalCards.forEach((c) => c.classList.toggle('selected', c.dataset.id === opt.rivals));
    scenCards.forEach((c) => c.classList.toggle('selected', c.dataset.id === opt.scenario));
    customBox.classList.toggle('dim', opt.difficulty !== 'custom');
    const show = (node, on) => { node.style.display = on ? '' : 'none'; };
    show(startBox, m !== 'scenario');
    show(villageBox, m !== 'scenario');
    show(diffBox, m !== 'scenario');
    show(rivalBox, m === 'free');
    show(cashBox, m === 'sandbox');
    show(scenBox, m === 'scenario');
    setText(cashVal, zl(opt.sandboxCash));
    // opis świata liczymy tylko, gdy zmienił się kod albo start (świat zależy od startu: generator odrzuca niegrywalne)
    const sig = `${opt.code}|${opt.start}`;
    if (m !== 'scenario' && sig !== worldSig) {
      worldSig = sig;
      const ok = opt.code.length === data.worldgen.code.length;
      worldBox.replaceChildren(...(ok
        ? worldDescNode(worldLines(data, opt.code, opt.start))
        : [el('div', { class: 'note' }, `Kod wsi ma ${data.worldgen.code.length} znaków (litery i cyfry). Wpisz albo wylosuj.`)]));
    }
    const st = data.starts.starts[opt.start];
    const sc = data.scenarios.scenarios[opt.scenario];
    const diffName = opt.difficulty === 'custom' ? 'własne ustawienia' : data.difficulty.levels.find((l) => l.id === opt.difficulty)?.name;
    setText(summary, m === 'scenario'
      ? (sc ? `${sc.icon} ${sc.name} – ${daysText(data, sc.days)}` : 'Wybierz scenariusz.')
      : `${m === 'sandbox' ? '🏖️ Piaskownica' : '🌻 Swobodna gra'} · ${st.icon} ${st.name} · 🗺️ ${opt.code || '—'} · ${diffName}${m === 'sandbox' ? ` · ${zl(opt.sandboxCash)}` : ''}`);
    startBtn.disabled = m === 'scenario' ? !sc : opt.code.length !== data.worldgen.code.length;
    const slotNow = game.slot ?? 'main';
    setText(warn, first ? '' : m === 'sandbox'
      ? (slotNow === 'sandbox' ? 'Obecna piaskownica zostanie zastąpiona. Zwykła gra zostaje w osobnym zapisie.' : 'Piaskownica ma osobny zapis – twoja zwykła gra zostaje i wrócisz do niej z menu.')
      : (slotNow === 'main' ? 'Obecna gra (swobodna albo scenariusz) zostanie zastąpiona. Piaskownica ma osobny zapis.' : 'Zwykła gra zostanie zastąpiona. Twoja piaskownica zostaje w osobnym zapisie.'));
  }

  function setMode(id) {
    opt.mode = id;
    sync();
  }

  const body = el('div', { class: 'newgame' },
    first ? el('p', { class: 'ng-intro' }, 'Witaj w Kokoszkowie! Wybierz, od czego zaczynasz – każda gra jest inna. Obok gospodarzą sąsiedzi – zobaczymy, kto pierwszy zostanie najważniejszym gospodarzem w okolicy!') : null,
    el('div', { class: 'mode-cards' }, ...modeBtns),
    scenBox, startBox, villageBox, cashBox, diffBox, rivalBox, footer);
  sync();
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
