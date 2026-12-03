// Okna w stylu drewnianej tablicy ogłoszeń + wspólne klocki do budowy paneli.
// Każde okno buduje elementy raz, a potem tylko je odświeża (refresh) – przyciski nie „uciekają”.
// Etap 3: okna są mniejsze, można je przeciągać za nagłówek (pozycja zapamiętana dla rodzaju okna),
// Esc zamyka, a większe okna mają zakładki (tabs()).
import { el } from './dom.js';

const positions = new Map();

export class WindowManager {
  constructor(root) {
    this.root = root;
    this.current = null;
    this.onAnyClose = null;
    window.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && this.current && !this.current.panel.modal) {
        e.stopImmediatePropagation();
        this.close();
      }
    }, true);
  }

  open(panel) {
    this.close(true);
    const closeBtn = panel.modal ? null : el('button', { class: 'window-close', title: 'Zamknij (Esc)', onclick: () => this.close() }, '×');
    const header = el('div', { class: 'window-header' }, el('h2', {}, panel.title), closeBtn);
    const win = el('div', { class: `window ${panel.className ?? ''} ${panel.modal ? 'modal' : ''}`, role: 'dialog' },
      el('div', { class: 'window-nails' }),
      header,
      el('div', { class: 'window-paper' }, panel.body),
    );
    const node = el('div', { class: `window-wrap ${panel.modal ? 'modal' : ''}` }, win);
    // przeciąganie za nagłówek
    const key = (panel.kind ?? '').split(':')[0];
    const pos = positions.get(key) ?? { x: 0, y: 0 };
    win.style.translate = `${pos.x}px ${pos.y}px`;
    header.addEventListener('pointerdown', (e) => {
      if (e.target.closest('button') || panel.modal) return;
      e.preventDefault();
      const sx = e.clientX - pos.x;
      const sy = e.clientY - pos.y;
      const move = (ev) => {
        pos.x = Math.max(-innerWidth / 2 + 80, Math.min(innerWidth / 2 - 80, ev.clientX - sx));
        pos.y = Math.max(-innerHeight / 2 + 40, Math.min(innerHeight / 2 - 60, ev.clientY - sy));
        win.style.translate = `${pos.x}px ${pos.y}px`;
      };
      const up = () => {
        positions.set(key, pos);
        window.removeEventListener('pointermove', move);
        window.removeEventListener('pointerup', up);
      };
      window.addEventListener('pointermove', move);
      window.addEventListener('pointerup', up);
    });
    this.root.append(node);
    requestAnimationFrame(() => node.classList.add('open'));
    this.current = { panel, node };
    panel.onOpen?.();
  }

  close(replacing = false) {
    if (!this.current) return;
    const { node, panel } = this.current;
    node.classList.remove('open');
    setTimeout(() => node.remove(), 200);
    this.current = null;
    panel.onClose?.();
    if (!replacing) this.onAnyClose?.();
  }

  isOpen(kind) {
    return this.current?.panel.kind === kind;
  }

  refresh(ctx) {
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
export function lockNote(level) {
  return el('span', { class: 'lock' }, `🔒 od poziomu ${level}`);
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
