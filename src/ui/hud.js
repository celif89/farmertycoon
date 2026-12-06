// Kompaktowy górny pasek (ikony z liczbami – opisy w podpowiedziach) i zwijany panel boczny:
// cel, targ, zamówienia, pomocnik, licytacja.
import { el, setText } from './dom.js';
import { zl } from './texts.js';
import { calendarOf, formatClock, totalCapacity, goalProgress, levelProgress, isMarketOpen, nextMarketDay, plotDef, isUnlocked, todayWeather, forecastFor, isTownOpen, isReady, isRipe, scenarioStatus, dayOf, stallQty } from '../sim/index.js';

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
    // etap 4: pogoda dziś (kliknij – prognoza) i mleko
    this.weather = item('hud-weather', '⛅', 'Pogoda – kliknij, aby zobaczyć prognozę', () => h.onFarm('weather'));
    this.milk = item('hud-milk', '🥛', 'Mleko w bańkach (litry)', () => h.onFarm('milk'));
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
    this.fieldBtn = el('button', { class: 'hud-btn', title: 'Pole – zagony, łąki, kolejka prac (P)', onclick: h.onField }, '🌾');
    this.farmBtn = el('button', { class: 'hud-btn', title: 'Gospodarstwo – magazyny, mleko, pogoda, budynki (G)', onclick: () => h.onFarm() }, '🏡');
    this.townBtn = el('button', { class: 'hud-btn', title: 'Miasteczko – skup, paliwo, maszyny (M)', onclick: h.onTown }, '🏘️');
    this.helperBtn = el('button', { class: 'hud-btn', title: 'Pomocnicy', onclick: h.onHelper }, '👨‍🌾');
    // etap 5.1: obchód gospodarza (proste czynności jednym kliknięciem) i filtr „co wymaga uwagi”
    this.roundBtn = el('button', { class: 'hud-btn round-btn', title: 'Obchód – zbierz, nakarm, napój, posprzątaj tam, gdzie nie ma pomocnika', onclick: () => h.onRound?.(), style: 'display:none' }, '🚶');
    this.attnBtn = el('button', { class: 'hud-btn attn-btn', title: 'Co wymaga uwagi – przyciemnia mapę, zostają ikony „!” (stuknij ikonę = akcja)', onclick: () => h.onAttention?.() }, '❗');
    // etap 5: szybkie przyciski gałęzi – widoczne tylko, gdy gracz ma ogródek, króliki, świnkę, ule, sad, stoisko
    this.branchBtns = [
      ['garden', '🥕', 'Ogródek – grządki, podlewanie, zbiór'],
      ['rabbits', '🐇', 'Króliki – klatki, karmienie, sprzedaż'],
      ['pigPen', '🐷', 'Świnka – zagroda i resztki od sąsiadów'],
      ['apiary', '🐝', 'Pasieka – ule, miodobranie, rój'],
      ['orchard', '🍎', 'Sad – drzewa, zbiór owoców, przycinanie'],
      ['stand', '🧺', 'Stoisko przy drodze'],
      // etap 5.1: tymczasowy kojec – zwierzęta, które nie zmieściły się w budynkach
      ['holding', '🚧', 'Tymczasowy kojec – zwierzęta bez miejsca (sprzedaj albo przenieś)'],
    ].map(([kind, icon, title]) => ({ kind, node: el('button', { class: 'hud-btn branch-btn', title, onclick: () => h.onBranch?.(kind), style: 'display:none' }, icon) }));
    // etap 5: żeton trybu – scenariusz (dni, cele, rata; stuknij – okno celów) albo „Piaskownica”
    this.modeChip = el('button', { class: 'hud-btn mode-chip', title: 'Scenariusz – cele i postęp', onclick: () => h.onScenario?.() });
    this.modeChip.style.display = 'none';
    const bar = el('div', { class: 'hud-bar compact' }, this.modeChip, this.cash, this.eggs, this.feed, this.hens, this.milk, this.level, this.rep, this.clock, this.weather,
      el('div', { class: 'hud-speed' }, this.speedButtons, this.debugSpeed),
      el('div', { class: 'skip-wrap' }, skipBtn, this.skipMenu),
      el('button', { class: 'hud-btn', title: 'Zamówienia mieszkańców (O)', onclick: h.onOrders }, '📜'),
      this.devBtn = el('button', { class: 'hud-btn', title: 'Rozwój gospodarstwa – gałęzie i szczeble (R)', onclick: () => h.onDevelopment() }, '🌳'),
      this.roundBtn, this.attnBtn, this.fieldBtn, this.farmBtn, this.townBtn, this.helperBtn, ...this.branchBtns.map((b) => b.node),
      el('button', { class: 'hud-btn', title: 'Księga zwierząt', onclick: h.onBook }, '📖'),
      el('button', { class: 'hud-btn', title: 'Statystyki (I)', onclick: () => h.onStats() }, '📊'),
      el('button', { class: 'hud-btn', title: 'Budowa (B)', onclick: h.onBuild }, '🔨'),
      this.boardBtn = el('button', { class: 'hud-btn', title: 'Tablica ogłoszeń – ranking', onclick: h.onBoard }, '📋'),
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
        this.goalBlock = el('div', { class: 'side-block side-goal' }, this.goalHead = el('h5', {}, 'Cel'), this.goalTitle, el('div', { class: 'goal-bar' }, this.goalFill)),
        this.eventsLine,
        el('div', { class: 'side-block' }, el('h5', {}, 'Targ'), this.marketLine),
        el('div', { class: 'side-block' }, el('h5', {}, 'Zamówienia'), this.ordersList),
        this.auctionLine,
        this.helperLine));
    root.append(bar, this.side);
    // wysokość paska (na wąskim ekranie / tablecie zawija się w 2 rzędy) → zmienna CSS --hud-h,
    // żeby panel „Na dziś” i okna zaczynały się pod paskiem, a nie na nim
    const syncHeight = () => {
      const scale = Number(getComputedStyle(document.documentElement).getPropertyValue('--ui-scale')) || 1;
      const h = bar.getBoundingClientRect().bottom / scale;
      document.documentElement.style.setProperty('--hud-h', `${Math.round(h)}px`);
    };
    if (typeof ResizeObserver === 'function') new ResizeObserver(syncHeight).observe(bar);
    window.addEventListener('resize', syncHeight);
    requestAnimationFrame(syncHeight);
    this.last = {};
  }

  /**
   * Etap 5: żeton trybu w pasku i cel w panelu „Na dziś”. Scenariusz: dni do końca, cele, najbliższa rata
   * (liczone najwyżej co 0,4 s – ranking jest kosztowny). Piaskownica: plakietka, bez celu i bez rankingu.
   */
  updateMode(state, data, mode) {
    if (this.last.mode !== mode) {
      this.last.mode = mode;
      this.modeChip.style.display = mode === 'free' ? 'none' : '';
      this.modeChip.classList.toggle('sandbox', mode === 'sandbox');
      this.goalBlock.style.display = mode === 'sandbox' ? 'none' : '';
      this.goalBlock.style.cursor = mode === 'scenario' ? 'pointer' : '';
      this.goalBlock.onclick = mode === 'scenario' ? () => this.h.onScenario?.() : null;
      this.boardBtn.title = mode === 'sandbox' ? 'Tablica ogłoszeń – plotki i wieści' : 'Tablica ogłoszeń – ranking';
      if (mode === 'sandbox') {
        setText(this.modeChip, '🏖️ Piaskownica');
        this.modeChip.title = 'Piaskownica: wszystko odblokowane, bez rankingu i celów. Osobny zapis.';
      }
    }
    if (mode !== 'scenario' || !state.scenario) return;
    const now = performance.now();
    if (now - (this.last.scenAt ?? 0) < 400) return;
    this.last.scenAt = now;
    const st = scenarioStatus(state, data);
    const done = st.goals.filter((g) => g.value >= g.target).length;
    let text = `${st.icon} ${st.result ? (st.result === 'win' ? '🏆' : '❌') : `⏳${st.daysLeft} d`} · 🎯${done}/${st.goals.length}`;
    let title = `${st.name}: zostało ${st.daysLeft} dni, cele ${done}/${st.goals.length}. Stuknij – szczegóły.`;
    if (st.debt?.next) {
      const inDays = st.debt.next.day - dayOf(state.time.minute, data);
      text += ` · 💳${zl(st.debt.next.amount)} ${inDays <= 0 ? 'dziś' : `${inDays} d`}`;
      title += ` Najbliższa rata: ${zl(st.debt.next.amount)} ${inDays <= 0 ? 'dziś o 18:00' : `za ${inDays} dni`}.`;
    }
    setText(this.modeChip, text);
    this.modeChip.title = title;
    this.modeChip.classList.toggle('urgent', Boolean(st.debt?.next && st.debt.next.day - dayOf(state.time.minute, data) <= 2) || (!st.result && st.daysLeft <= 3));
    const g = st.goals.find((x) => x.value < x.target) ?? st.goals[0];
    setText(this.goalHead, `${st.icon} Scenariusz – ${st.daysLeft} dni`);
    setText(this.goalTitle, st.result ? (st.result === 'win' ? '🏆 Scenariusz wygrany!' : '❌ Scenariusz przegrany') : `${g.title}${g.target > 1 ? ` – ${g.value}/${g.target}` : ''}`);
    this.goalFill.style.width = `${st.result ? 100 : (100 * g.value) / g.target}%`;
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

  /** Etap 5: które przyciski gałęzi pokazać i czy coś czeka (kropka jak przy dzwonku). */
  updateBranches(state, data, farm) {
    const types = new Set((farm.buildings ?? []).map((b) => b.type));
    const species = new Set((farm.buildings ?? []).map((b) => data.buildings[b.type]?.species));
    const garden = (farm.beds ?? []).filter((b) => b.garden);
    const show = {
      garden: garden.length > 0 || isUnlocked(data, farm, 'garden'),
      rabbits: species.has('rabbit'),
      pigPen: types.has('pigPen'),
      apiary: (farm.hives ?? []).length > 0 || types.has('hive') || types.has('beePavilion'),
      orchard: (farm.trees ?? []).length > 0,
      stand: types.has('roadStand'),
      holding: (farm.holding ?? []).length > 0,
    };
    const alert = {
      garden: garden.some((b) => isReady(b)),
      rabbits: (farm.livestock ?? []).some((a) => a.species === 'rabbit' && (a.escaped || a.sickUntil > state.time.minute)),
      pigPen: (farm.scraps?.buckets ?? 0) > 0,
      apiary: Boolean(farm.swarm) || (farm.beeWater ?? 1) < 0.15,
      orchard: (farm.trees ?? []).some((t) => isRipe(t)),
      stand: false,
      holding: true,
    };
    for (const b of this.branchBtns) {
      b.node.style.display = show[b.kind] ? '' : 'none';
      b.node.classList.toggle('has-new', Boolean(show[b.kind] && alert[b.kind]));
    }
  }

  update(state, data, farm, minute, speed, { holdEggs = 0, holdCash = 0, pendingEvents = 0, unread = 0, attention = 0, attnFilter = false } = {}) {
    // etap 5.1: obchód (od poziomu z progression.json) i licznik spraw wymagających uwagi
    const roundOn = isUnlocked(data, farm, data.automation.round.unlock);
    if (this.roundBtn.style.display !== (roundOn ? '' : 'none')) this.roundBtn.style.display = roundOn ? '' : 'none';
    const attnText = attention ? `❗${attention}` : '❗';
    if (this.attnBtn.textContent !== attnText) this.attnBtn.textContent = attnText;
    this.attnBtn.classList.toggle('active', attnFilter);
    this.roundBtn.classList.toggle('pulse', roundOn && attention > 0);
    setText(this.cash.querySelector('.hud-value'), zl(farm.cash - holdCash));
    this.cash.classList.toggle('negative', farm.cash < 0);
    const eggs = farm.inventory.egg - holdEggs;
    const extra = (farm.inventory.eggPremium ? ` ✨${farm.inventory.eggPremium}` : '') + (farm.inventory.eggGolden ? ` 🌟${farm.inventory.eggGolden}` : '');
    setText(this.eggs.querySelector('.hud-value'), `${eggs}${stallQty(farm, 'egg') ? `+${stallQty(farm, 'egg')}` : ''}${extra}`);
    setText(this.feed.querySelector('.hud-value'), farm.inventory.feed);
    const adults = farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length;
    const chicks = farm.animals.filter((a) => a.stage === 'chick').length;
    setText(this.hens.querySelector('.hud-value'), `${adults}/${totalCapacity(farm, data)}`);
    setText(this.hens.querySelector('.hud-unit'), chicks ? `+${chicks}🐥` : '');
    // starty bez kurnika (ogródek, świnka, pasieka): jajka i kury pojawiają się dopiero z pierwszym kurnikiem
    const poultry = farm.coops.length > 0 || farm.animals.length > 0 || eggs > 0;
    this.eggs.style.display = poultry ? '' : 'none';
    this.hens.style.display = poultry ? '' : 'none';
    const lp = levelProgress(data, farm);
    setText(this.level.querySelector('.hud-value'), lp.level);
    this.xpBar.style.width = `${Math.max(0, Math.min(100, (100 * lp.into) / lp.need))}%`;
    this.level.title = `Poziom ${lp.level}: ${lp.into}/${lp.need} PD${farm.skillPoints ? ` · ${farm.skillPoints} pkt umiejętności do wydania (K)` : ''}`;
    this.level.classList.toggle('glow', farm.skillPoints > 0);
    this.devBtn.classList.toggle('glow', (farm.development?.points ?? 0) > 0);
    this.devBtn.title = `Rozwój gospodarstwa (R)${farm.development?.points ? ` · ${farm.development.points} pkt rozwoju do wydania` : ''}`;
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
    // etap 4: pogoda, mleko, przyciski widoczne po odblokowaniu
    const w = todayWeather(state);
    const wd = data.weather.types[w.type];
    setText(this.weather.querySelector('.hud-icon'), wd?.icon ?? '⛅');
    setText(this.weather.querySelector('.hud-value'), w.hail ? '⚠️' : '');
    if (this.last.wDay !== w.day) {
      this.last.wDay = w.day;
      const fc = forecastFor(state, data, farm);
      this.weather.title = `Dziś: ${wd?.name ?? ''}${w.hail ? ' (grad!)' : ''}. Prognoza: ${fc.map((f) => `${data.weather.types[f.type]?.icon} ${data.weather.types[f.type]?.name}`).join(', ')}. Kliknij – szczegóły.`;
    }
    const fieldOn = isUnlocked(data, farm, 'field');
    const barnOn = (farm.livestock ?? []).some((a) => a.species === 'cow') || (farm.inventory.milk ?? 0) > 0;
    this.weather.style.display = fieldOn ? '' : 'none';
    this.milk.style.display = barnOn ? '' : 'none';
    setText(this.milk.querySelector('.hud-value'), Math.round(farm.inventory.milk ?? 0));
    this.fieldBtn.style.display = fieldOn ? '' : 'none';
    this.farmBtn.style.display = fieldOn || farm.buildings?.length ? '' : 'none';
    this.townBtn.style.display = fieldOn ? '' : 'none';
    this.townBtn.classList.toggle('dim', !isTownOpen(state, data));
    this.helperBtn.style.display = farm.helpers?.length || isUnlocked(data, farm, 'helper') ? '' : 'none';
    this.bellBtn.classList.toggle('has-new', unread > 0);
    this.updateBranches(state, data, farm);

    // ---- tryb gry (etap 5): scenariusz / piaskownica ----
    const mode = state.mode?.type ?? 'free';
    this.updateMode(state, data, mode);

    // ---- panel boczny ----
    if (mode === 'free') {
      const g = goalProgress(state, data, farm);
      setText(this.goalHead, 'Cel');
      setText(this.goalTitle, g ? `${g.goal.title}${g.target > 1 ? ` – ${g.value}/${g.target}` : ''}` : 'Wszystkie cele osiągnięte! 🎉');
      this.goalFill.style.width = `${g ? (100 * g.value) / g.target : 100}%`;
    }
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
    const hsig = (farm.helpers ?? []).map((x) => `${x.name}${x.absentToday}${x.hours}${x.template}${x.tasks?.join()}${Object.keys(x.report?.missed ?? {}).length}`).join() + (farm.work?.queue.length ?? 0) + Math.floor(minute / 30);
    if (this.helperLine.dataset.sig !== hsig) {
      this.helperLine.dataset.sig = hsig;
      // etap 5.1: szablon/zadania i godziny; ⚠️ gdy coś dziś pominął
      const H = data.balance.helper;
      const lines = (farm.helpers ?? []).map((x) => el('div', {}, x.absentToday ? `😴 ${x.name} – dziś nie przyszedł`
        : `👨‍🌾 ${x.name}: ${x.template ? H.templates[x.template]?.name : (x.tasks ?? []).map((t) => H.taskDefs[t]?.icon).join('')} · ${H.hours[x.hours]?.name.toLowerCase() ?? ''}${Object.keys(x.report?.missed ?? {}).length ? ' ⚠️' : ''}`));
      const q = farm.work?.queue ?? [];
      if (q.length) lines.push(el('div', { onclick: (e) => { e.stopPropagation(); this.h.onField(); } }, `🌾 Prace w polu: ${q.length} w kolejce${q.some((t) => t.status === 'running') ? ' (trwa praca)' : ''}`));
      this.helperLine.replaceChildren(lines.length ? el('div', { class: 'side-block', style: 'cursor:pointer', onclick: this.h.onHelper }, el('h5', {}, 'Ludzie i praca'), ...lines) : '');
    }
    this.eventsLine.replaceChildren(pendingEvents ? el('button', { class: 'btn btn-small events-btn', onclick: this.h.onEvents }, `🔔 Sprawy do załatwienia: ${pendingEvents}`) : '');
  }
}


export function itemShort(o) {
  return { egg: 'jaj.', eggPremium: 'jaj. rasowych', eggGolden: 'złotych jaj', chick: 'piskl.', rooster: 'kogut', hen: 'kura', oldHen: 'kura na rosół', milk: 'l mleka', potato: 'kg ziemn.', cabbage: 'kapust', pumpkin: 'dyń', hay: 'bel siana', wheat: 'kg pszen.', barley: 'kg jęczm.', 'service:plow': 'orka',
    // etap 5
    radish: 'pęcz. rzodkiewki', carrot: 'kg marchwi', lettuce: 'sałat', parsley: 'pęcz. pietruszki', strawberry: 'kg truskawek',
    apple: 'kg jabłek', pear: 'kg gruszek', plum: 'kg śliwek', cherry: 'kg wiśni', wax: 'kg wosku', rabbitManure: 'wiad. obornika',
    rabbit: 'królik', fattener: 'tucznik', honeyRapeseed: 'sł. miodu rzepak.', honeyLime: 'sł. miodu lipowego', honeyBuckwheat: 'sł. miodu gryczan.',
    honeyAcacia: 'sł. miodu akacj.', honeyMulti: 'sł. miodu wielokw.', honeyDew: 'sł. miodu spadz.' }[o.item] ?? o.item;
}

