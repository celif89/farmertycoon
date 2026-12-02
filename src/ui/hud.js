// Górny pasek: gotówka, jajka, pasza, kury, kalendarz, prędkość, menu.
// Pod spodem: cel, reputacja, poziom gospodarza z paskiem PD i przyciski (umiejętności, budowa, tablica).
import { el, setText } from './dom.js';
import { zl, plural } from './texts.js';
import { calendarOf, formatClock, totalCapacity, goalProgress, levelProgress, isMarketOpen, nextMarketDay } from '../sim/index.js';

export class Hud {
  constructor(root, { onSpeed, onMenu, onSkills, onBuild, onBoard, onEvents }) {
    const item = (id, icon, title) =>
      el('div', { class: 'hud-item', id, title }, el('span', { class: 'hud-icon' }, icon), el('span', { class: 'hud-value' }, '–'), el('span', { class: 'hud-unit' }, ''));
    this.cash = item('hud-cash', '💰', 'Gotówka');
    this.eggs = item('hud-eggs', '🥚', 'Jajka w spiżarni');
    this.feed = item('hud-feed', '🌾', 'Worki paszy');
    this.hens = item('hud-hens', '🐔', 'Dorosłe kury i koguty / miejsca w kurnikach');
    this.clock = item('hud-time', '☀️', 'Kalendarz');
    this.speedButtons = [
      { speed: 0, label: '❚❚', title: 'Pauza (Spacja)' },
      { speed: 1, label: '▶', title: 'Prędkość ×1 (klawisz 1)' },
      { speed: 2, label: '▶▶', title: 'Prędkość ×2 (klawisz 2)' },
      { speed: 4, label: '▶▶▶', title: 'Prędkość ×4 (klawisz 3)' },
    ].map((b) => el('button', { class: 'speed-btn', title: b.title, 'data-speed': b.speed, onclick: () => onSpeed(b.speed) }, b.label));
    this.debugSpeed = el('span', { class: 'debug-speed' });
    const bar = el('div', { class: 'hud-bar' }, this.cash, this.eggs, this.feed, this.hens, this.clock,
      el('div', { class: 'hud-speed' }, this.speedButtons, this.debugSpeed),
      el('button', { class: 'hud-menu', title: 'Menu (Esc)', onclick: onMenu }, '☰ Menu'));

    // pasek gospodarza (lewa strona)
    this.levelNum = el('b');
    this.xpFill = el('div', { class: 'xp-fill' });
    this.xpText = el('span', { class: 'xp-text' });
    this.rep = el('b');
    this.skillBtn = el('button', { class: 'side-btn', title: 'Drzewko umiejętności (K)', onclick: onSkills }, '🌳 Umiejętności');
    this.buildBtn = el('button', { class: 'side-btn', title: 'Budowa i rozbudowa (B)', onclick: onBuild }, '🔨 Budowa');
    this.boardBtn = el('button', { class: 'side-btn', title: 'Tablica ogłoszeń – ranking', onclick: onBoard }, '📋 Ranking');
    this.eventsBtn = el('button', { class: 'side-btn events-btn', title: 'Sprawy do załatwienia', onclick: onEvents }, '🔔');
    this.eventsBtn.style.display = 'none';
    const farmer = el('div', { class: 'farmer-card' },
      el('div', { class: 'farmer-row' },
        el('span', { class: 'level-badge', title: 'Poziom gospodarza' }, 'Poz. ', this.levelNum),
        el('div', { class: 'xp-bar', title: 'Doświadczenie (PD)' }, this.xpFill, this.xpText),
        el('span', { class: 'rep', title: 'Reputacja (0–100): Krysia i jury konkursów wolą dobrych gospodarzy' }, '⭐ ', this.rep)),
      el('div', { class: 'farmer-buttons' }, this.skillBtn, this.buildBtn, this.boardBtn, this.eventsBtn));

    this.goalTitle = el('span', { class: 'goal-title' });
    this.goalCount = el('span', { class: 'goal-count' });
    this.goalFill = el('div', { class: 'goal-fill' });
    this.goal = el('div', { class: 'goal' }, el('span', { class: 'goal-icon' }, '🎯'), el('div', { class: 'goal-body' }, el('div', { class: 'goal-row' }, this.goalTitle, this.goalCount), el('div', { class: 'goal-bar' }, this.goalFill)));
    this.marketTag = el('div', { class: 'market-tag' });
    const left = el('div', { class: 'hud-left' }, farmer, this.goal, this.marketTag);
    root.append(bar, left);
    this.last = {};
  }

  bump(which) {
    const node = { cash: this.cash, eggs: this.eggs, feed: this.feed, hens: this.hens, level: this.levelNum.parentElement }[which];
    if (!node) return;
    node.classList.remove('bump');
    void node.offsetWidth;
    node.classList.add('bump');
  }

  anchor(which) {
    const node = { cash: this.cash, eggs: this.eggs, feed: this.feed, hens: this.hens, level: this.levelNum.parentElement }[which];
    const r = node.getBoundingClientRect();
    return { x: r.left + 22, y: r.top + r.height / 2 };
  }

  update(state, data, farm, minute, speed, { holdEggs = 0, holdCash = 0, pendingEvents = 0 } = {}) {
    setText(this.cash.querySelector('.hud-value'), zl(farm.cash - holdCash));
    this.cash.classList.toggle('negative', farm.cash < 0);
    const eggs = farm.inventory.egg - holdEggs;
    setText(this.eggs.querySelector('.hud-value'), eggs + (farm.stall.egg ? ` (+${farm.stall.egg})` : ''));
    setText(this.eggs.querySelector('.hud-unit'), plural(eggs, 'jajko', 'jajka', 'jajek'));
    setText(this.feed.querySelector('.hud-value'), farm.inventory.feed);
    setText(this.feed.querySelector('.hud-unit'), plural(farm.inventory.feed, 'worek', 'worki', 'worków'));
    const adults = farm.animals.filter((a) => a.stage === 'adult').length;
    const chicks = farm.animals.length - adults;
    setText(this.hens.querySelector('.hud-value'), `${adults}/${totalCapacity(farm, data)}`);
    setText(this.hens.querySelector('.hud-unit'), chicks ? `+${chicks} 🐥` : plural(adults, 'kura', 'kury', 'kur'));
    const cal = calendarOf(minute, data);
    const night = cal.hour < cal.season.sunrise || cal.hour >= cal.season.sunset + 0.5;
    setText(this.clock.querySelector('.hud-icon'), night ? '🌙' : cal.season.icon);
    setText(this.clock.querySelector('.hud-value'), `${data.balance.time.weekdaysShort[cal.weekday]}, ${cal.season.name} ${cal.dayInSeason}/7`);
    setText(this.clock.querySelector('.hud-unit'), `rok ${cal.year} · ${formatClock(minute, data)}`);
    this.clock.title = `${cal.weekdayName}, dzień ${cal.day}${cal.holiday ? ` – ${cal.holiday.name}!` : ''}`;
    if (this.last.speed !== speed) {
      this.speedButtons.forEach((b) => b.classList.toggle('active', Number(b.dataset.speed) === speed));
      setText(this.debugSpeed, speed > 4 ? `×${speed}` : '');
      this.last.speed = speed;
    }
    const lp = levelProgress(data, farm);
    setText(this.levelNum, lp.level);
    this.xpFill.style.width = `${Math.min(100, (100 * lp.into) / lp.need)}%`;
    setText(this.xpText, `${lp.into}/${lp.need} PD`);
    setText(this.rep, Math.round(farm.reputation));
    setText(this.skillBtn, farm.skillPoints > 0 ? `🌳 Umiejętności (${farm.skillPoints})` : '🌳 Umiejętności');
    this.skillBtn.classList.toggle('glow', farm.skillPoints > 0);
    this.eventsBtn.style.display = pendingEvents ? '' : 'none';
    setText(this.eventsBtn, `🔔 ${pendingEvents}`);

    const g = goalProgress(state, data, farm);
    if (g) {
      setText(this.goalTitle, `Cel: ${g.goal.title}`);
      setText(this.goalCount, g.target > 1 ? `${g.value}/${g.target}` : g.done ? '✔' : '…');
      this.goalFill.style.width = `${(100 * g.value) / g.target}%`;
    } else {
      setText(this.goalTitle, 'Wszystkie cele osiągnięte! Brawo!');
      setText(this.goalCount, '✔');
      this.goalFill.style.width = '100%';
    }
    // informacja o targu
    let tag = '';
    if (isMarketOpen(state)) tag = state.market.session.festival ? '🎪 Festyn – targ czynny!' : '🧺 Dziś targ – czynny do 13:00';
    else {
      const md = nextMarketDay(state, data);
      if (md) tag = md === cal.day ? '🧺 Dziś targ od 6:00' : md === cal.day + 1 ? '🧺 Jutro targ' : '';
    }
    setText(this.marketTag, tag);
    this.marketTag.style.display = tag ? '' : 'none';
  }
}
