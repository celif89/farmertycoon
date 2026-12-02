// Komunikaty (toasty), podpowiedź pod kursorem i „soczyste” efekty w HTML:
// jajka lecące do licznika, monety wylatujące ze sklepu.
import { el } from './dom.js';

export class Toasts {
  constructor(root) {
    this.root = root;
  }

  show(text, kind = 'info', ms = 3600) {
    const t = el('div', { class: `toast toast-${kind}` }, text);
    this.root.append(t);
    while (this.root.children.length > 4) this.root.firstChild.remove();
    requestAnimationFrame(() => t.classList.add('show'));
    setTimeout(() => {
      t.classList.remove('show');
      setTimeout(() => t.remove(), 400);
    }, ms);
  }
}

export class Tooltip {
  constructor(root) {
    this.root = root;
    this.root.classList.add('tooltip');
  }

  show(html, x, y) {
    if (!html) return this.hide();
    if (this.root.innerHTML !== html) this.root.innerHTML = html;
    this.root.style.display = 'block';
    const w = this.root.offsetWidth;
    const h = this.root.offsetHeight;
    const left = Math.min(window.innerWidth - w - 8, x + 16);
    const top = Math.min(window.innerHeight - h - 8, y + 18);
    this.root.style.transform = `translate(${left}px, ${top}px)`;
  }

  hide() {
    this.root.style.display = 'none';
  }
}

/** Efekty lecących przedmiotów nad grą. */
export class FlyFx {
  constructor(root) {
    this.root = root;
  }

  /**
   * Wyrzuca `count` elementów z punktu `from` i wysyła je łukiem do `to`.
   * onEach – wołane, gdy każdy element doleci (np. podbij licznik).
   */
  fly(kind, from, to, count, { onEach, onDone, burst = 40 } = {}) {
    const n = Math.max(1, Math.min(count, 14));
    let arrived = 0;
    for (let i = 0; i < n; i++) {
      const node = el('div', { class: `fly fly-${kind}` }, kind === 'coin' ? 'zł' : '');
      this.root.append(node);
      const delay = i * 70;
      const bx = from.x + (Math.random() - 0.5) * burst * 2;
      const by = from.y - Math.random() * burst - 10;
      const start = performance.now() + delay;
      const dur = 700 + Math.random() * 200;
      const step = (now) => {
        const t = Math.min(1, Math.max(0, (now - start) / dur));
        // najpierw „podskok” w bok, potem lot łukiem do licznika
        let x;
        let y;
        if (t < 0.3) {
          const k = t / 0.3;
          const e = 1 - (1 - k) * (1 - k);
          x = from.x + (bx - from.x) * e;
          y = from.y + (by - from.y) * e;
        } else {
          const k = (t - 0.3) / 0.7;
          const e = k * k * (3 - 2 * k);
          x = bx + (to.x - bx) * e;
          y = by + (to.y - by) * e - Math.sin(k * Math.PI) * 60;
        }
        const s = t < 0.15 ? t / 0.15 : 1 - Math.max(0, t - 0.85) * 3;
        node.style.transform = `translate(${x}px, ${y}px) scale(${s}) rotate(${t * 360 * (i % 2 ? 1 : -1)}deg)`;
        if (t < 1) requestAnimationFrame(step);
        else {
          node.remove();
          onEach?.();
          arrived += 1;
          if (arrived === n) onDone?.();
        }
      };
      requestAnimationFrame(step);
    }
  }

  /** Napis „+5 zł” unoszący się w górę. */
  floatText(text, at, kind = '') {
    const node = el('div', { class: `float-text ${kind}` }, text);
    node.style.left = `${at.x}px`;
    node.style.top = `${at.y}px`;
    this.root.append(node);
    setTimeout(() => node.remove(), 1400);
  }

  /** Dymek z tekstem nad punktem (np. „Ko ko!” nad kurą). */
  speech(text, at) {
    const node = el('div', { class: 'speech' }, text);
    node.style.left = `${at.x}px`;
    node.style.top = `${at.y}px`;
    this.root.append(node);
    setTimeout(() => node.remove(), 1300);
  }
}
