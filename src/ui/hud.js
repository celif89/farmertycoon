// Kompaktowy górny pasek (ikony z liczbami – opisy w podpowiedziach) i zwijany panel boczny:
// cel, targ, zamówienia, pomocnik, licytacja.
import { el, setText } from './dom.js';
import { zl } from './texts.js';
import { calendarOf, formatClock, totalCapacity, goalProgress, levelProgress, isMarketOpen, nextMarketDay, plotDef } from '../sim/index.js';

export class Hud {
  constructor(root, h) {
    this.h = h;
    const item = (id, icon, title, onclick) =>
      el('div', { class: 'hud-item', id, title, onclick, style: onclick ? 'cursor:pointer' : null }, el('span', { class: 'hud-icon' }, icon), el('span', { class: 'hud-value' }, '–'), el('span', { class: 'hud-unit' }, ''));
    this.cash = item('hud-cash', '💰', 'Gotówka', () => h.onStats('finance'));
    this.eggs = item('hud-eggs', '🥚', 'Jajka w spiżarni (zwykłe / rasowe / złote)', () => h.onStats('eggs'));
    this.feed = item('hud-feed', '🌾', 'Worki paszy');
    this.hens = item('hud-hens', '🐔', 'Kury / miejsca w kurnikach (+ pisklęta)', () => h.onStats('hens'));
    this.level = item('hud-level', '⭐', 'Poziom gospodarza i doświadczenie (PD). Kliknij – umiejętności (K)', h.onSkills);
    this.xpBar = el('div', {});
    this.level.append(el('div', { class: 'mini-xp' }, this.xpBar));
    this.rep = item('hud-rep', '🤝', 'Reputacja (0–100)');
    this.clock = item('hud-time', '☀️', 'Kalendarz');
    this.speedButtons = [
      { speed: 0, label: '❚❚', title: 'Pauza (Spacja)' },
      { speed: 1, label: '▶', title: '×1 (klawisz 1)' },
      { speed: 2, label: '▶▶', title: '×2 (klawisz 2)' },
      { speed: 4, label: '×4', title: '×4 (klawisz 3)' },
      { speed: 8, label: '×8', title: '×8 (klawisz 4)' },
    ].map((b) => el('button', { class: 'speed-btn', title: b.title, 'data-speed': b.speed, onclick: () => h.onSpeed(b.speed) }, b.label));
    this.skipMenu = el('div', { class: 'skip-menu' },
      el('button', { class: 'btn', onclick: () => this.skip('morning') }, '🌅 Do rana (6:00)'),
      el('button', { class: 'btn', onclick: () => this.skip('market') }, '🧺 Do najbliższego targu'),
      el('button', { class: 'btn', onclick: () => this.skip('hatch') }, '🐣 Do końca wylęgu'),
      el('div', { class: 'note' }, 'Przewijanie zatrzyma się samo, gdy wydarzy się coś ważnego.'));
    const skipBtn = el('button', { class: 'hud-btn', title: 'Przewiń do… (rano / targ / wylęg)', onclick: (e) => { e.stopPropagation(); this.skipMenu.classList.toggle('open'); } }, '⏭');
    window.addEventListener('pointerdown', (e) => { if (!this.skipMenu.contains(e.target) && e.target !== skipBtn) this.skipMenu.classList.remove('open'); });
    this.bellBtn = el('button', { class: 'hud-btn', title: 'Powiadomienia', onclick: h.onBell }, '🔔');
    this.debugSpeed = el('span', { class: 'debug-speed' });
    const bar = el('div', { class: 'hud-bar compact' }, this.cash, this.eggs, this.feed, this.hens, this.level, this.rep, this.clock,
      el('div', { class: 'hud-speed' }, this.speedButtons, this.debugSpeed),
      el('div', { class: 'skip-wrap' }, skipBtn, this.skipMenu),
      el('button', { class: 'hud-btn', title: 'Zamówienia mieszkańców (O)', onclick: h.onOrders }, '📜'),
      el('button', { class: 'hud-btn', title: 'Księga kur', onclick: h.onBook }, '📖'),
      el('button', { class: 'hud-btn', title: 'Statystyki (I)', onclick: () => h.onStats() }, '📊'),
      el('button', { class: 'hud-btn', title: 'Budowa (B)', onclick: h.onBuild }, '🔨'),
      el('button', { class: 'hud-btn', title: 'Tablica ogłoszeń – ranking', onclick: h.onBoard }, '📋'),
      this.bellBtn,
      el('button', { class: 'hud-btn', title: 'Menu (Esc)', onclick: h.onMenu }, '☰'));

    // panel boczny
    this.goalTitle = el('div', { class: 'goal-title' });
    this.goalFill = el('div', { class: 'goal-fill' });
    this.marketLine = el('div');
    this.ordersList = el('div');
    this.helperLine = el('div');
    this.auctionLine = el('div');
    this.eventsLine = el('div');
    let collapsed = false;
    try { collapsed = localStorage.getItem('kokoszkowo.side') === '1'; } catch { /* brak */ }
    this.sideToggle = el('span', {}, collapsed ? '▸' : '▾');
    this.side = el('div', { class: `side-panel ${collapsed ? 'collapsed' : ''}` },
      el('div', { class: 'side-head', onclick: () => this.toggleSide() }, el('span', {}, '📌 Na dziś'), this.sideToggle),
      el('div', { class: 'side-body' },
        el('div', { class: 'side-block side-goal' }, el('h5', {}, 'Cel'), this.goalTitle, el('div', { class: 'goal-bar' }, this.goalFill)),
        this.eventsLine,
        el('div', { class: 'side-block' }, el('h5', {}, 'Targ'), this.marketLine),
        el('div', { class: 'side-block' }, el('h5', {}, 'Zamówienia'), this.ordersList),
        this.auctionLine,
        this.helperLine));
    root.append(bar, this.side);
    this.last = {};
  }

  skip(kind) {
    this.skipMenu.classList.remove('open');
    this.h.onSkip(kind);
  }

  toggleSide() {
    const c = this.side.classList.toggle('collapsed');
    setText(this.sideToggle, c ? '▸' : '▾');
    try { localStorage.setItem('kokoszkowo.side', c ? '1' : '0'); } catch { /* brak */ }
  }

  bump(which) {
    const node = { cash: this.cash, eggs: this.eggs, feed: this.feed, hens: this.hens, level: this.level }[which];
    if (!node) return;
    node.classList.remove('bump');
    void node.offsetWidth;
    node.classList.add('bump');
  }

  anchor(which) {
    const node = { cash: this.cash, eggs: this.eggs, feed: this.feed, hens: this.hens, level: this.level }[which] ?? this.cash;
    const r = node.getBoundingClientRect();
    return { x: r.left + 16, y: r.top + r.height / 2 };
  }

  update(state, data, farm, minute, speed, { holdEggs = 0, holdCash = 0, pendingEvents = 0, unread = 0 } = {}) {
    setText(this.cash.querySelector('.hud-value'), zl(farm.cash - holdCash));
    this.cash.classList.toggle('negative', farm.cash < 0);
    const eggs = farm.inventory.egg - holdEggs;
    const extra = (farm.inventory.eggPremium ? ` ✨${farm.inventory.eggPremium}` : '') + (farm.inventory.eggGolden ? ` 🌟${farm.inventory.eggGolden}` : '');
    setText(this.eggs.querySelector('.hud-value'), `${eggs}${farm.stall.egg ? `+${farm.stall.egg}` : ''}${extra}`);
    setText(this.feed.querySelector('.hud-value'), farm.inventory.feed);
    const adults = farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length;
    const chicks = farm.animals.filter((a) => a.stage === 'chick').length;
    setText(this.hens.querySelector('.hud-value'), `${adults}/${totalCapacity(farm, data)}`);
    setText(this.hens.querySelector('.hud-unit'), chicks ? `+${chicks}🐥` : '');
    const lp = levelProgress(data, farm);
    setText(this.level.querySelector('.hud-value'), lp.level);
    this.xpBar.style.width = `${Math.max(0, Math.min(100, (100 * lp.into) / lp.need))}%`;
    this.level.title = `Poziom ${lp.level}: ${lp.into}/${lp.need} PD${farm.skillPoints ? ` · ${farm.skillPoints} pkt umiejętności do wydania (K)` : ''}`;
    this.level.classList.toggle('glow', farm.skillPoints > 0);
    setText(this.rep.querySelector('.hud-value'), Math.round(farm.reputation));
    const cal = calendarOf(minute, data);
    const night = cal.hour < cal.season.sunrise || cal.hour >= cal.season.sunset + 0.5;
    setText(this.clock.querySelector('.hud-icon'), night ? '🌙' : cal.season.icon);
    setText(this.clock.querySelector('.hud-value'), `${data.balance.time.weekdaysShort[cal.weekday]} ${formatClock(minute, data)}`);
    setText(this.clock.querySelector('.hud-unit'), `${cal.dayInSeason}/${data.balance.time.daysPerSeason}`);
    this.clock.title = `${cal.weekdayName}, ${cal.season.name} – dzień ${cal.dayInSeason}/${data.balance.time.daysPerSeason}, rok ${cal.year} (dzień gry ${cal.day})${cal.holiday ? ` – ${cal.holiday.name}!` : ''}`;
    if (this.last.speed !== speed) {
      this.speedButtons.forEach((b) => b.classList.toggle('active', Number(b.dataset.speed) === speed));
      setText(this.debugSpeed, speed === 99 ? '⏩' : speed > 8 ? `×${speed}` : '');
      this.last.speed = speed;
    }
    setText(this.bellBtn, unread ? `🔔${unread}` : '🔔');
    this.bellBtn.classList.toggle('has-new', unread > 0);

    // ---- panel boczny ----
    const g = goalProgress(state, data, farm);
    setText(this.goalTitle, g ? `${g.goal.title}${g.target > 1 ? ` – ${g.value}/${g.target}` : ''}` : 'Wszystkie cele osiągnięte! 🎉');
    this.goalFill.style.width = `${g ? (100 * g.value) / g.target : 100}%`;
    let mk;
    if (isMarketOpen(state)) mk = state.market.session.festival ? '🎪 Festyn – targ czynny!' : `🧺 Targ czynny do ${String(Math.floor(state.market.session.closeMinute / 60)).padStart(2, '0')}:00`;
    else {
      const md = nextMarketDay(state, data);
      const c = md ? calendarOf((md - 1) * data.balance.time.minutesPerDay, data) : null;
      mk = md ? (md === cal.day ? '🧺 Dziś targ od 6:00' : md === cal.day + 1 ? '🧺 Jutro targ' : `🧺 Targ: ${c.weekdayName.toLowerCase()}`) : '—';
    }
    setText(this.marketLine, mk);
    const sig = state.orders.active.map((o) => `${o.id}${o.takenBy}`).join(',') + Math.floor(minute / 60);
    if (this.ordersList.dataset.sig !== sig) {
      this.ordersList.dataset.sig = sig;
      const list = state.orders.active.filter((o) => o.notFor !== farm.id && (!o.takenBy || o.takenBy === farm.id)).sort((a, b) => (b.takenBy === farm.id) - (a.takenBy === farm.id) || a.deadline - b.deadline).slice(0, 4);
      this.ordersList.replaceChildren(...(list.length ? list.map((o) => {
        const hours = Math.max(0, Math.round((o.deadline - minute) / 60));
        return el('div', { class: `side-order ${o.takenBy === farm.id ? 'mine' : ''} ${o.urgent ? 'urgent' : ''}`, onclick: () => this.h.onOrders(o.id), title: `${o.client} ${o.text}` },
          el('span', { class: 'o-icon' }, o.icon), el('span', { class: 'o-text' }, `${o.client}: ${o.qty}× ${itemShort(o)} – ${zl(o.total)}`), el('span', { class: 'o-time' }, hours > 48 ? `${Math.round(hours / 24)} d` : `${hours} h`));
      }) : [el('div', { class: 'note' }, 'Brak zamówień – nowe pojawiają się rano.')]));
    }
    const a = state.land.auction;
    if (a) {
      const endCal = calendarOf(a.endsAt, data);
      const top = Math.max(0, ...Object.values(a.bids));
      this.auctionLine.replaceChildren(el('div', { class: 'side-block', style: 'cursor:pointer', onclick: () => this.h.onPlot(a.plotId) }, el('h5', {}, 'Licytacja'), `🔨 ${plotDef(data, a.plotId).name} – ${endCal.weekdayName.toLowerCase()} ${data.balance.land.auctionHour}:00${top ? `, najwyższa: ${zl(top)}${a.bids[farm.id] === top ? ' (Twoja!)' : ''}` : ''}`));
    } else this.auctionLine.replaceChildren();
    if (farm.helper) {
      this.helperLine.replaceChildren(el('div', { class: 'side-block', style: 'cursor:pointer', onclick: this.h.onHelper }, el('h5', {}, 'Pomocnik'), farm.helper.absentToday ? `😴 ${farm.helper.name} dziś nie przyszedł (${farm.helper.absentReason})` : `👨‍🌾 ${farm.helper.name} pracuje (umiejętność ${Math.round(farm.helper.skill * 100)}%)`));
    } else this.helperLine.replaceChildren();
    this.eventsLine.replaceChildren(pendingEvents ? el('button', { class: 'btn btn-small events-btn', onclick: this.h.onEvents }, `🔔 Sprawy do załatwienia: ${pendingEvents}`) : '');
  }
}

export function itemShort(o) {
  return { egg: 'jaj.', eggPremium: 'jaj. rasowych', eggGolden: 'złotych jaj', chick: 'piskl.', rooster: 'kogut', hen: 'kura', oldHen: 'kura na rosół' }[o.item] ?? o.item;
}

