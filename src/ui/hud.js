// Górny pasek: gotówka, jajka, pasza, kury, dzień i godzina, prędkość czasu, menu.
// Plus licznik celu pod paskiem.
import { el, setText } from './dom.js';
import { zl, plural } from './texts.js';
import { dayOf, formatClock, hourOf, totalCapacity, goalProgress } from '../sim/index.js';

export class Hud {
  constructor(root, { onSpeed, onMenu }) {
    this.onSpeed = onSpeed;
    const item = (id, icon, title) =>
      el('div', { class: 'hud-item', id, title }, el('span', { class: 'hud-icon' }, icon), el('span', { class: 'hud-value' }, '–'), el('span', { class: 'hud-unit' }, ''));
    this.cash = item('hud-cash', '💰', 'Gotówka');
    this.eggs = item('hud-eggs', '🥚', 'Jajka w magazynie');
    this.feed = item('hud-feed', '🌾', 'Worki paszy');
    this.hens = item('hud-hens', '🐔', 'Kury / miejsca w kurniku');
    this.clock = item('hud-time', '☀️', 'Dzień i godzina');
    this.speedButtons = [
      { speed: 0, label: '❚❚', title: 'Pauza (Spacja)' },
      { speed: 1, label: '▶', title: 'Prędkość ×1 (klawisz 1)' },
      { speed: 2, label: '▶▶', title: 'Prędkość ×2 (klawisz 2)' },
      { speed: 4, label: '▶▶▶', title: 'Prędkość ×4 (klawisz 3)' },
    ].map((b) => el('button', { class: 'speed-btn', title: b.title, 'data-speed': b.speed, onclick: () => onSpeed(b.speed) }, b.label));
    const bar = el(
      'div',
      { class: 'hud-bar' },
      this.cash,
      this.eggs,
      this.feed,
      this.hens,
      this.clock,
      el('div', { class: 'hud-speed' }, this.speedButtons),
      el('button', { class: 'hud-menu', title: 'Menu (Esc)', onclick: onMenu }, '☰ Menu'),
    );
    this.goalTitle = el('span', { class: 'goal-title' });
    this.goalCount = el('span', { class: 'goal-count' });
    this.goalFill = el('div', { class: 'goal-fill' });
    this.goal = el('div', { class: 'goal' }, el('span', { class: 'goal-icon' }, '🎯'), el('div', { class: 'goal-body' }, el('div', { class: 'goal-row' }, this.goalTitle, this.goalCount), el('div', { class: 'goal-bar' }, this.goalFill)));
    root.append(bar, this.goal);
    this.last = {};
  }

  /** Krótkie „podskoczenie” licznika (np. gdy dolecą jajka). */
  bump(which) {
    const node = { cash: this.cash, eggs: this.eggs, feed: this.feed, hens: this.hens }[which];
    if (!node) return;
    node.classList.remove('bump');
    void node.offsetWidth;
    node.classList.add('bump');
  }

  anchor(which) {
    const node = { cash: this.cash, eggs: this.eggs, feed: this.feed, hens: this.hens }[which];
    const r = node.getBoundingClientRect();
    return { x: r.left + 22, y: r.top + r.height / 2 };
  }

  update(state, data, minute, speed, { holdEggs = 0, holdCash = 0 } = {}) {
    const p = state.player;
    setText(this.cash.querySelector('.hud-value'), zl(p.cash - holdCash));
    const eggs = p.inventory.egg - holdEggs;
    setText(this.eggs.querySelector('.hud-value'), eggs);
    setText(this.eggs.querySelector('.hud-unit'), plural(eggs, 'jajko', 'jajka', 'jajek'));
    setText(this.feed.querySelector('.hud-value'), p.inventory.feed);
    setText(this.feed.querySelector('.hud-unit'), plural(p.inventory.feed, 'worek', 'worki', 'worków'));
    setText(this.hens.querySelector('.hud-value'), `${state.hens.length}/${totalCapacity(state, data)}`);
    setText(this.hens.querySelector('.hud-unit'), plural(state.hens.length, 'kura', 'kury', 'kur'));
    const h = hourOf(minute, data);
    const night = h < 5.5 || h >= 20.5;
    setText(this.clock.querySelector('.hud-icon'), night ? '🌙' : h < 7.5 || h >= 19 ? '🌅' : '☀️');
    setText(this.clock.querySelector('.hud-value'), `Dzień ${dayOf(minute, data)}`);
    setText(this.clock.querySelector('.hud-unit'), formatClock(minute, data));
    if (this.last.speed !== speed) {
      this.speedButtons.forEach((b) => b.classList.toggle('active', Number(b.dataset.speed) === speed));
      this.last.speed = speed;
    }
    const g = goalProgress(state, data);
    if (g) {
      this.goal.style.display = '';
      setText(this.goalTitle, `Cel: ${g.goal.title}`);
      setText(this.goalCount, `${g.value}/${g.target}`);
      this.goalFill.style.width = `${(100 * g.value) / g.target}%`;
    } else {
      setText(this.goalTitle, 'Cel osiągnięty! Kolejne wyzwania w następnym etapie.');
      setText(this.goalCount, '✔');
      this.goalFill.style.width = '100%';
    }
  }
}
