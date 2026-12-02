// Okna w stylu drewnianej tablicy ogłoszeń + wspólne klocki do budowy paneli.
// Każde okno buduje elementy raz, a potem tylko je odświeża (refresh) – przyciski nie „uciekają”.
import { el } from './dom.js';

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
    const node = el(
      'div',
      { class: 'window-wrap' },
      el('div', { class: `window ${panel.className ?? ''}`, role: 'dialog' },
        el('div', { class: 'window-nails' }),
        el('div', { class: 'window-header' }, el('h2', {}, panel.title), closeBtn),
        el('div', { class: 'window-paper' }, panel.body),
      ),
    );
    node.addEventListener('pointerdown', (e) => {
      if (e.target === node && !panel.modal) this.close();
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
