// Okna w stylu drewnianej tablicy ogłoszeń + wspólne klocki do budowy paneli.
// Każde okno buduje elementy raz, a potem tylko je odświeża (refresh) – przyciski nie „uciekają”.
// Etap 3: okna są mniejsze, można je przeciągać za nagłówek (pozycja zapamiętana dla rodzaju okna),
// Esc zamyka, a większe okna mają zakładki (tabs()).
// Etap 5.1: okno pamięta położenie i ROZMIAR (localStorage `kokoszkowo.windows`, osobno dla każdego rodzaju okna),
// rozmiar zmienia się przeciągnięciem prawej/dolnej krawędzi albo rogu (mysz i palec); dwuklik w róg = rozmiar domyślny.
import { el } from './dom.js';

const LAYOUT_KEY = 'kokoszkowo.windows';
const MARGIN = 6; // px – okno zawsze w całości na ekranie, z tym odstępem od krawędzi
const MIN_W = 300;
const MIN_H = 180;

/** Zapamiętany układ okien: { [rodzaj]: { x, y, w?, h? } } – tylko wygoda gracza (brak pamięci = układ domyślny). */
const layout = (() => {
  try {
    const v = JSON.parse(localStorage.getItem(LAYOUT_KEY) ?? '{}');
    return v && typeof v === 'object' ? v : {};
  } catch {
    return {};
  }
})();
function saveLayout() {
  try { localStorage.setItem(LAYOUT_KEY, JSON.stringify(layout)); } catch { /* prywatne okno – trudno */ }
}
/** Menu → „Przywróć układ okien”. */
export function resetWindowLayout() {
  for (const k of Object.keys(layout)) delete layout[k];
  saveLayout();
}

/**
 * Centralny menedżer okien (etap 4.2).
 * - Naraz jest otwarte JEDNO okno (`current`). Inne czekają w JEDNEJ kolejce (`enqueue`) i otwierają się po kolei.
 * - Okno zawsze mieści się na ekranie: wysokość ≤ ekran (treść się przewija), przy obrocie tabletu / zmianie
 *   rozmiaru wraca w granice ekranu, nagłówek z przyciskiem × jest zawsze widoczny.
 * - Zamykanie: ×, Esc, a na mapie stuknięcie w puste miejsce (main.js → onWorldClick).
 * - Nie ma licznika „otwartych modali”: blokada wejścia (`blocking`) wynika wprost z otwartego okna.
 * - `sweep()` co chwilę usuwa osierocone warstwy okien (np. po błędzie w trakcie zamykania).
 */
export class WindowManager {
  constructor(root) {
    this.root = root;
    this.current = null;
    this.queue = []; // { factory, isValid }
    this.onAnyClose = null;
    this.canShowQueued = () => true; // np. nie w trybie budowy (ustawia main.js)
    this.onError = null; // (err) → komunikat dla gracza (ustawia main.js)
    window.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && this.current && !this.current.panel.modal) {
        e.stopImmediatePropagation();
        this.close();
      }
    }, true);
    // palec (albo mysz) wciśnięty na oknie: nie przebudowujemy go, bo przycisk pod palcem by zniknął
    // i stuknięcie przepadłoby (refresh czeka do puszczenia + chwila na kliknięcie)
    this.pressedAt = 0;
    this.releasedAt = 0;
    root.addEventListener('pointerdown', () => { this.pressedAt = performance.now(); this.releasedAt = 0; }, true);
    const release = () => { if (this.pressedAt) this.releasedAt = performance.now(); this.pressedAt = 0; };
    window.addEventListener('pointerup', release, true);
    window.addEventListener('pointercancel', release, true);
    window.addEventListener('resize', () => this.fit());
    window.addEventListener('orientationchange', () => setTimeout(() => this.fit(), 300));
  }

  /** Blokada wejścia – liczona z faktycznie otwartego okna (tylko okno modalne blokuje resztę gry). */
  get blocking() {
    return Boolean(this.current?.panel.modal && this.current.node.isConnected);
  }

  /** Okno do kolejki: otworzy się, gdy nic innego nie będzie otwarte. isValid() – czy wciąż aktualne. */
  enqueue(factory, isValid = () => true) {
    this.queue.push({ factory, isValid });
    this.showNext();
  }

  /** Otwiera następne okno z kolejki (jeśli można). true = coś otwarto. */
  showNext() {
    if (this.current || !this.canShowQueued()) return false;
    while (this.queue.length) {
      const item = this.queue.shift();
      try {
        if (!item.isValid()) continue;
        this.open(item.factory());
        return true;
      } catch (err) {
        // zepsute okno nie może zablokować kolejki – pomijamy je i zgłaszamy błąd
        this.onError?.(err);
      }
    }
    return false;
  }

  open(panel) {
    this.close(true);
    const closeBtn = panel.modal ? null : el('button', { class: 'window-close', title: 'Zamknij (Esc)', 'aria-label': 'Zamknij', onclick: () => this.close() }, '×');
    const header = el('div', { class: 'window-header' }, el('h2', {}, panel.title), closeBtn);
    const win = el('div', { class: `window ${panel.className ?? ''} ${panel.modal ? 'modal' : ''}`, role: 'dialog' },
      el('div', { class: 'window-nails' }),
      header,
      el('div', { class: 'window-paper' }, panel.body),
    );
    const node = el('div', { class: `window-wrap ${panel.modal ? 'modal' : ''}` }, win);
    // przeciąganie za nagłówek (myszą i palcem); pointercancel też kończy przeciąganie
    const key = (panel.kind ?? '').split(':')[0];
    const saved = layout[key] ?? {};
    const pos = { x: Number(saved.x) || 0, y: Number(saved.y) || 0 };
    const entry = { panel, node, win, pos, key };
    const remember = () => {
      const size = layout[key] ?? {};
      layout[key] = { ...size, x: Math.round(pos.x), y: Math.round(pos.y) };
      saveLayout();
    };
    win.style.translate = `${pos.x}px ${pos.y}px`;
    if (!panel.modal && saved.w) win.style.width = `${saved.w}px`;
    if (!panel.modal && saved.h) win.style.height = `${saved.h}px`;
    header.addEventListener('pointerdown', (e) => {
      if (e.target.closest('button') || panel.modal) return;
      e.preventDefault();
      const sx = e.clientX - pos.x;
      const sy = e.clientY - pos.y;
      try { header.setPointerCapture(e.pointerId); } catch { /* starsze przeglądarki */ }
      const move = (ev) => {
        if (ev.pointerId !== e.pointerId) return;
        pos.x = ev.clientX - sx;
        pos.y = ev.clientY - sy;
        this.fit(entry);
      };
      const up = (ev) => {
        if (ev.pointerId !== e.pointerId) return;
        remember();
        for (const t of ['pointermove', 'pointerup', 'pointercancel', 'lostpointercapture']) header.removeEventListener(t, t === 'pointermove' ? move : up);
      };
      header.addEventListener('pointermove', move);
      for (const t of ['pointerup', 'pointercancel', 'lostpointercapture']) header.addEventListener(t, up);
    });
    if (!panel.modal) for (const edge of ['r', 'b', 'rb']) win.append(this.resizeHandle(entry, edge, remember));
    this.root.append(node);
    this.current = entry;
    requestAnimationFrame(() => {
      node.classList.add('open');
      this.fit(entry);
    });
    panel.onOpen?.();
  }

  /**
   * Uchwyt zmiany rozmiaru: prawa krawędź (r), dolna (b), róg (rb). Okno jest wyśrodkowane w poziomie,
   * więc przy poszerzaniu przesuwamy je o połowę przyrostu – lewa krawędź stoi w miejscu, rośnie tylko prawa.
   */
  resizeHandle(entry, edge, remember) {
    const { win, pos, key } = entry;
    const h = el('div', { class: `win-resize win-resize-${edge}`, title: 'Przeciągnij, aby zmienić rozmiar (dwuklik w róg – rozmiar domyślny)' });
    h.addEventListener('pointerdown', (e) => {
      e.preventDefault();
      e.stopPropagation();
      try { h.setPointerCapture(e.pointerId); } catch { /* starsze przeglądarki */ }
      const r0 = win.getBoundingClientRect();
      const z = win.offsetWidth ? r0.width / win.offsetWidth || 1 : 1; // powiększenie interfejsu (zoom)
      const w0 = win.offsetWidth;
      const h0 = win.offsetHeight;
      const x0 = pos.x;
      const start = { x: e.clientX, y: e.clientY };
      win.style.maxWidth = '';
      win.classList.add('resizing');
      const move = (ev) => {
        if (ev.pointerId !== e.pointerId) return;
        if (edge.includes('r')) {
          const maxW = (innerWidth - 2 * MARGIN) / z;
          const w = Math.max(MIN_W, Math.min(maxW, w0 + (ev.clientX - start.x) / z));
          win.style.width = `${Math.round(w)}px`;
          pos.x = x0 + (w - w0) / 2;
        }
        if (edge.includes('b')) {
          const hh = Math.max(MIN_H, h0 + (ev.clientY - start.y) / z);
          win.style.height = `${Math.round(hh)}px`;
          win.style.maxHeight = 'none';
        }
        this.fit(entry);
      };
      const up = (ev) => {
        if (ev.pointerId !== e.pointerId) return;
        win.classList.remove('resizing');
        for (const t of ['pointermove', 'pointerup', 'pointercancel', 'lostpointercapture']) h.removeEventListener(t, t === 'pointermove' ? move : up);
        layout[key] = { ...(layout[key] ?? {}), x: Math.round(pos.x), y: Math.round(pos.y) };
        if (edge.includes('r')) layout[key].w = win.offsetWidth;
        if (edge.includes('b')) layout[key].h = win.offsetHeight;
        remember();
      };
      h.addEventListener('pointermove', move);
      for (const t of ['pointerup', 'pointercancel', 'lostpointercapture']) h.addEventListener(t, up);
    });
    h.addEventListener('dblclick', () => {
      win.style.width = '';
      win.style.height = '';
      win.style.maxHeight = '';
      pos.x = 0;
      const l = layout[key] ?? {};
      delete l.w;
      delete l.h;
      remember();
      this.fit(entry);
    });
    return h;
  }

  /**
   * Wpycha okno z powrotem na ekran (po przeciągnięciu, obrocie tabletu, zmianie skali interfejsu).
   * Liczy na prostokątach z ekranu, więc działa też przy powiększeniu interfejsu (zoom).
   */
  fit(entry = this.current) {
    if (!entry?.node.isConnected) return;
    const { win, pos } = entry;
    win.style.translate = `${pos.x}px ${pos.y}px`;
    // ile pikseli ekranu to 1 px okna (powiększenie interfejsu przez CSS zoom) – mierzymy, nie zgadujemy
    const zoomOf = () => {
      const r = win.getBoundingClientRect();
      return win.offsetWidth ? r.width / win.offsetWidth : 1;
    };
    // za duże okno (np. powiększony interfejs) – zwężamy/skracamy, treść i tak się przewija
    let r = win.getBoundingClientRect();
    if (!r.width) return;
    if (r.width > innerWidth - 2 * MARGIN || r.height > innerHeight - 2 * MARGIN) {
      const z = Math.max(0.1, zoomOf() || 1);
      if (r.width > innerWidth - 2 * MARGIN) win.style.maxWidth = `${Math.floor((innerWidth - 2 * MARGIN) / z)}px`;
      if (r.height > innerHeight - 2 * MARGIN) win.style.maxHeight = `${Math.floor((innerHeight - 2 * MARGIN) / z)}px`;
    }
    for (let i = 0; i < 3; i++) {
      r = win.getBoundingClientRect();
      let dx = 0;
      let dy = 0;
      if (r.right > innerWidth - MARGIN) dx = innerWidth - MARGIN - r.right;
      if (r.left + dx < MARGIN) dx = MARGIN - r.left;
      if (r.bottom > innerHeight - MARGIN) dy = innerHeight - MARGIN - r.bottom;
      if (r.top + dy < MARGIN) dy = MARGIN - r.top; // nagłówek (z ×) nigdy nad krawędzią ekranu
      if (Math.abs(dx) < 0.5 && Math.abs(dy) < 0.5) break;
      const z = Math.max(0.1, zoomOf() || 1); // przesunięcie (translate) też jest powiększane
      pos.x += dx / z;
      pos.y += dy / z;
      win.style.translate = `${pos.x}px ${pos.y}px`;
    }
  }

  close(replacing = false) {
    if (!this.current) return;
    const { node, panel } = this.current;
    node.classList.remove('open');
    node.classList.add('closing');
    node.dataset.closedAt = String(performance.now());
    setTimeout(() => node.remove(), 200);
    this.current = null;
    try {
      panel.onClose?.();
    } catch (err) {
      this.onError?.(err);
    }
    if (!replacing) this.onAnyClose?.();
  }

  /** Sprzątanie: usuwa warstwy okien, które nie są bieżącym oknem (osierocone albo „zamykane” zbyt długo). */
  sweep() {
    const now = performance.now();
    for (const node of [...this.root.children]) {
      if (node === this.current?.node) continue;
      const closedAt = Number(node.dataset.closedAt ?? 0);
      if (!node.classList.contains('closing') || now - closedAt > 1000) node.remove();
    }
    this.fit(); // treść okna mogła urosnąć (odświeżenie) – dalej musi się mieścić na ekranie
  }

  isOpen(kind) {
    return this.current?.panel.kind === kind;
  }

  /** Czy palec jest teraz na oknie (albo właśnie z niego zszedł) – wtedy okno się nie przebudowuje. */
  get pressed() {
    const now = performance.now();
    // zgubiony pointerup nie może zatrzymać odświeżania na zawsze – najwyżej 3 s
    return (this.pressedAt && now - this.pressedAt < 3000) || (this.releasedAt && now - this.releasedAt < 400);
  }

  refresh(ctx) {
    if (this.pressed) return;
    this.current?.panel.refresh?.(ctx);
  }
}

/**
 * Zakładki: tabs([{ id, label, body }], { onChange }) → { node, select(id), current }.
 * Ciała zakładek budujemy raz; przełączanie tylko je chowa/pokazuje.
 */
export function tabs(list, { onChange, initial } = {}) {
  const bar = el('div', { class: 'tabs' });
  const bodies = el('div', { class: 'tab-bodies' });
  const api = { node: el('div', { class: 'tabbed' }, bar, bodies), current: null, buttons: new Map() };
  for (const t of list) {
    const b = el('button', { class: 'tab', onclick: () => api.select(t.id) }, t.label);
    api.buttons.set(t.id, b);
    bar.append(b);
    t.body.classList.add('tab-body');
    bodies.append(t.body);
  }
  api.select = (id) => {
    api.current = id;
    for (const t of list) {
      t.body.style.display = t.id === id ? '' : 'none';
      api.buttons.get(t.id).classList.toggle('active', t.id === id);
    }
    onChange?.(id);
  };
  /** Ukrywa/pokazuje zakładkę (np. jeszcze nieodkrytą kategorię). */
  api.setVisible = (id, visible) => {
    api.buttons.get(id).style.display = visible ? '' : 'none';
  };
  api.setLabel = (id, label) => {
    const b = api.buttons.get(id);
    if (b.textContent !== label) b.textContent = label;
  };
  api.select(initial ?? list[0].id);
  return api;
}

export function section(title, ...children) {
  return el('section', { class: 'panel-section' }, title ? el('h3', {}, title) : null, ...children);
}

export function btn(label, onclick, cls = '') {
  return el('button', { class: `btn ${cls}`, onclick }, label);
}

/** Kłódka „od poziomu X”. */
/** Kłódka z podpowiedzią: liczba = „od poziomu N”, tekst = gotowa podpowiedź (np. z unlockHint – „w Rozwoju: …”). */
export function lockNote(hint) {
  if (hint === null || hint === undefined || hint === '') return el('span', { class: 'lock' }, '🔒');
  return el('span', { class: 'lock' }, `🔒 ${typeof hint === 'number' ? `od poziomu ${hint}` : hint}`);
}

/** Prosty komunikat z jednym przyciskiem. */
export function messagePanel(title, text, buttonLabel = 'Super!', { onOk, className, extra } = {}) {
  let mgr = null;
  const okBtn = el('button', { class: 'btn btn-primary' }, buttonLabel);
  const body = el('div', { class: 'message' }, el('p', {}, text), extra ?? null, el('div', { class: 'row buttons center' }, okBtn));
  return {
    kind: 'message',
    title,
    className,
    body,
    bind(windows) {
      mgr = windows;
      okBtn.onclick = () => {
        mgr.close();
        onOk?.();
      };
      return this;
    },
  };
}

export function confirmPanel(title, text, onYes, windows) {
  const body = el('div', {}, el('p', {}, text), el('div', { class: 'row buttons' }, btn('Tak', () => { windows.close(); onYes(); }, 'btn-danger'), btn('Nie', () => windows.close())));
  return { kind: 'confirm', title, body };
}
