// Komunikaty (toasty), podpowiedź pod kursorem i „soczyste” efekty w HTML:
// jajka lecące do licznika, monety wylatujące ze sklepu.
import { el } from './dom.js';

/**
 * Małe powiadomienia w prawym dolnym rogu. Każde trafia też do historii pod dzwonkiem 🔔
 * (ostatnie 40), więc nic ważnego nie ginie, nawet gdy gracz akurat patrzył gdzie indziej.
 */
export class Toasts {
  constructor(root, bellRoot) {
    this.root = root;
    this.history = [];
    this.unread = 0;
    this.bell = bellRoot;
    this.dayLabel = () => '';
  }

  show(text, kind = 'info', ms = 3600, { quiet = false } = {}) {
    this.history.unshift({ text, kind, when: this.dayLabel() });
    if (this.history.length > 40) this.history.pop();
    if (!this.bell?.classList.contains('open')) this.unread += 1;
    else this.renderBell();
    if (quiet) return;
    const t = el('div', { class: `toast toast-${kind}` }, text);
    t.addEventListener('click', () => t.remove());
    this.root.append(t);
    while (this.root.children.length > 4) this.root.firstChild.remove();
    requestAnimationFrame(() => t.classList.add('show'));
    setTimeout(() => {
      t.classList.remove('show');
      setTimeout(() => t.remove(), 400);
    }, ms);
  }

  toggleBell() {
    if (!this.bell) return;
    const open = this.bell.classList.toggle('open');
    if (open) {
      this.unread = 0;
      this.renderBell();
    }
  }

  renderBell() {
    this.bell.replaceChildren(
      el('div', { class: 'bell-head' }, el('b', {}, '🔔 Ostatnie wieści'), el('button', { class: 'window-close', onclick: () => this.bell.classList.remove('open') }, '×')),
      ...(this.history.length ? this.history.map((h) => el('div', { class: `bell-item toast-${h.kind}` }, h.when ? el('span', { class: 'bell-when' }, h.when) : null, h.text)) : [el('div', { class: 'note' }, 'Na razie cisza.')]),
    );
  }
}

/**
 * Dymek podpowiedzi. Pozycja: co klatkę z ostatniego ruchu myszy (transform: translate),
 * treść: tylko gdy zmieni się wskazany obiekt. Delikatne pojawianie się i znikanie.
 */
export class Tooltip {
  constructor(root) {
    this.root = root;
    this.root.classList.add('tooltip');
    this.mouse = { x: 0, y: 0 };
    this.pos = null;
    this.html = '';
    this.visible = false;
    this.hideTimer = null;
    window.addEventListener('pointermove', (e) => {
      this.mouse.x = e.clientX;
      this.mouse.y = e.clientY;
    }, { passive: true });
    const loop = () => {
      this.place();
      requestAnimationFrame(loop);
    };
    requestAnimationFrame(loop);
  }

  place() {
    if (!this.visible && !this.root.classList.contains('show')) return;
    const w = this.root.offsetWidth;
    const h = this.root.offsetHeight;
    let x = this.mouse.x + 18;
    let y = this.mouse.y + 20;
    if (x + w > window.innerWidth - 8) x = this.mouse.x - w - 14;
    if (y + h > window.innerHeight - 8) y = this.mouse.y - h - 14;
    x = Math.max(8, x);
    y = Math.max(8, y);
    this.root.style.transform = `translate3d(${Math.round(x)}px, ${Math.round(y)}px, 0)`;
  }

  /** Ustawia treść (null = ukryj). Ta sama treść = nic się nie dzieje (brak migania). */
  show(html) {
    if (!html) return this.hide();
    clearTimeout(this.hideTimer);
    this.hideTimer = null;
    if (html !== this.html) {
      this.root.innerHTML = html;
      this.html = html;
    }
    if (!this.visible) {
      this.visible = true;
      this.place();
      this.root.classList.add('show');
    }
  }

  /** Krótkie opóźnienie chowania – przejście między częściami budynku nie miga. */
  hide(immediate = false) {
    if (!this.visible) return;
    if (immediate) {
      this.visible = false;
      this.root.classList.remove('show');
      return;
    }
    if (this.hideTimer) return;
    this.hideTimer = setTimeout(() => {
      this.visible = false;
      this.html = '';
      this.root.classList.remove('show');
      this.hideTimer = null;
    }, 90);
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
  speech(text, at, ms = 1300, cls = '') {
    const node = el('div', { class: `speech ${cls}` }, text);
    node.style.left = `${at.x}px`;
    node.style.top = `${at.y}px`;
    node.style.animationDuration = `${ms}ms`;
    this.root.append(node);
    setTimeout(() => node.remove(), ms);
    return node;
  }

  /** Konfetti z piórek (awans). */
  confetti(count = 60) {
    const colors = ['#fff8ee', '#f7d24a', '#f28fb0', '#8fc9f5', '#9ccc6c', '#e8574a'];
    for (let i = 0; i < count; i++) {
      const node = el('div', { class: 'feather' });
      node.style.background = colors[i % colors.length];
      const x = Math.random() * window.innerWidth;
      const drift = (Math.random() - 0.5) * 200;
      const dur = 1800 + Math.random() * 1600;
      const rot = (Math.random() - 0.5) * 720;
      node.animate([
        { transform: `translate(${x}px, -30px) rotate(0deg)`, opacity: 1 },
        { transform: `translate(${x + drift}px, ${window.innerHeight * (0.6 + Math.random() * 0.5)}px) rotate(${rot}deg)`, opacity: 0 },
      ], { duration: dur, easing: 'cubic-bezier(.3,.6,.6,1)', delay: Math.random() * 400, fill: 'forwards' });
      this.root.append(node);
      setTimeout(() => node.remove(), dur + 500);
    }
  }
}
