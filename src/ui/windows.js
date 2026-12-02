// Okna w stylu drewnianej tablicy ogłoszeń: kurnik, sklep, menu.
// Każde okno buduje swoje elementy raz, a potem tylko je odświeża (refresh),
// dzięki czemu przyciski nie „uciekają” spod kursora.
import { el, setText } from './dom.js';
import { zl, nEggs, nBags, nDays, plural, VARIANT_NAMES, VARIANT_COLORS, SHOP_GREETINGS } from './texts.js';
import { getPrice, coopHens, findCoop, isHenSad, isDaytimeForHens } from '../sim/index.js';

export class WindowManager {
  constructor(root) {
    this.root = root;
    this.current = null;
    window.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && this.current) {
        e.stopImmediatePropagation();
        this.close();
      }
    }, true);
  }

  open(panel) {
    this.close();
    const closeBtn = el('button', { class: 'window-close', title: 'Zamknij (Esc)', onclick: () => this.close() }, '×');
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
      if (e.target === node) this.close();
    });
    this.root.append(node);
    requestAnimationFrame(() => node.classList.add('open'));
    this.current = { panel, node };
    panel.onOpen?.();
  }

  close() {
    if (!this.current) return;
    const { node, panel } = this.current;
    node.classList.remove('open');
    setTimeout(() => node.remove(), 200);
    this.current = null;
    panel.onClose?.();
  }

  isOpen(kind) {
    return this.current?.panel.kind === kind;
  }

  refresh(ctx) {
    this.current?.panel.refresh?.(ctx);
  }
}

function section(title, ...children) {
  return el('section', { class: 'panel-section' }, el('h3', {}, title), ...children);
}

function btn(label, onclick, cls = '') {
  return el('button', { class: `btn ${cls}`, onclick }, label);
}

// ---------------- Kurnik ----------------
export function coopPanel(coopId, game) {
  const nestCount = el('b');
  const nestNote = el('div', { class: 'note' });
  const eggsRow = el('div', { class: 'egg-row' });
  const collectBtn = btn('🥚 Zbierz jajka', () => game.dispatch({ type: 'collectEggs', coopId }), 'btn-primary');
  const feederText = el('div');
  const feederFill = el('div', { class: 'meter-fill' });
  const feederNote = el('div', { class: 'note' });
  const fillOne = btn('🌾 Nasyp 1 worek', () => game.dispatch({ type: 'fillFeeder', coopId, bags: 1 }), 'btn-primary');
  const fillAll = btn('Nasyp do pełna', () => game.dispatch({ type: 'fillFeeder', coopId }));
  const henList = el('ul', { class: 'hen-list' });
  const henTitle = el('h3');
  const henRows = new Map();

  const body = el(
    'div',
    {},
    section('Gniazdo', el('div', { class: 'row' }, el('div', {}, 'W gnieździe: ', nestCount), collectBtn), eggsRow, nestNote),
    section('Karmnik', feederText, el('div', { class: 'meter' }, feederFill), el('div', { class: 'row buttons' }, fillOne, fillAll), feederNote),
    el('section', { class: 'panel-section' }, henTitle, henList),
  );

  return {
    kind: `coop:${coopId}`,
    title: '🐔 Kurnik',
    body,
    refresh({ state, data, minute }) {
      const coop = findCoop(state, coopId);
      if (!coop) return;
      const b = data.buildings[coop.type];
      const n = coop.nest.length;
      setText(nestCount, nEggs(n));
      collectBtn.disabled = n === 0;
      if (eggsRow.childElementCount !== Math.min(n, 24)) {
        eggsRow.replaceChildren(...Array.from({ length: Math.min(n, 24) }, () => el('span', { class: 'mini-egg' })));
      }
      const spoilMin = data.balance.eggs.spoilAfterDays * data.balance.time.minutesPerDay;
      if (n > 0) {
        const oldest = Math.min(...coop.nest);
        const left = Math.max(0, spoilMin - (state.time.minute - oldest));
        const hours = Math.ceil(left / 60);
        setText(nestNote, hours <= 12 ? `⚠️ Najstarsze jajko zepsuje się za ok. ${hours} h – zbierz je!` : `Niezebrane jajka psują się po ${nDays(data.balance.eggs.spoilAfterDays)}.`);
        nestNote.classList.toggle('warn', hours <= 12);
      } else {
        setText(nestNote, 'Kury znoszą jajka w ciągu dnia – zajrzyj później.');
        nestNote.classList.remove('warn');
      }

      const cap = b.feederCapacityPortions;
      const hens = coopHens(state, coopId);
      const perDay = data.animals.hen.feedPortionsPerDay * Math.max(1, hens.length);
      setText(feederText, `Pasza w karmniku: ${coop.feeder} / ${cap} ${plural(cap, 'porcja', 'porcje', 'porcji')}` + (coop.feeder <= 0 ? ' – karmnik jest pusty!' : hens.length ? ` – wystarczy na ok. ${nDays(Math.floor(coop.feeder / perDay))}` : ''));
      feederFill.style.width = `${(100 * coop.feeder) / cap}%`;
      feederFill.classList.toggle('low', coop.feeder < perDay * 2);
      const perBag = data.balance.feed.portionsPerBag;
      const fits = Math.floor((cap - coop.feeder) / perBag);
      const bags = state.player.inventory.feed;
      fillOne.disabled = fits <= 0 || bags <= 0;
      fillAll.disabled = fits <= 1 || bags <= 1;
      setText(feederNote, bags > 0 ? `Masz ${nBags(bags)} paszy (1 worek = ${perBag} porcji). Każda kura zjada 1 porcję dziennie.` : 'Nie masz paszy – kup worki w sklepie we wsi.');
      feederNote.classList.toggle('warn', bags === 0);

      setText(henTitle, `Kury (${hens.length}/${b.capacity})`);
      const ids = new Set(hens.map((h) => h.id));
      for (const [id, row] of henRows) if (!ids.has(id)) { row.remove(); henRows.delete(id); }
      const daytime = isDaytimeForHens(minute, data);
      for (const hen of hens) {
        if (!henRows.has(hen.id)) {
          const row = el('li', {}, el('span', { class: 'hen-dot', style: `background:${VARIANT_COLORS[hen.variant]}` }), el('b', {}, hen.name), el('span', { class: 'hen-variant' }, ` (${VARIANT_NAMES[hen.variant]})`), el('span', { class: 'hen-status' }));
          henRows.set(hen.id, row);
          henList.append(row);
        }
        const status = henRows.get(hen.id).querySelector('.hen-status');
        const { text, cls } = henStatus(hen, data, coop, daytime);
        setText(status, text);
        status.className = `hen-status ${cls}`;
      }
    },
  };
}

/** Opis samopoczucia kury. */
export function henStatus(hen, data, coop, daytime) {
  if (isHenSad(hen, data)) return { text: `😢 smutna – głodna od ${nDays(hen.hungryDays)}`, cls: 'bad' };
  if (hen.fedToday) return { text: '😊 najedzona', cls: 'good' };
  if (hen.hungryDays > 0) return { text: `😟 głodna od ${nDays(hen.hungryDays)}`, cls: 'warn' };
  if (!daytime) return { text: '💤 śpi', cls: '' };
  if (coop && coop.feeder <= 0) return { text: '🍽️ czeka na paszę', cls: 'warn' };
  return { text: '🙂 zaraz coś zje', cls: '' };
}

// ---------------- Sklep ----------------
export function shopPanel(villageId, game) {
  const greeting = el('p', { class: 'greeting' }, `„${SHOP_GREETINGS[Math.floor(Math.random() * SHOP_GREETINGS.length)]}” – pani Krysia`);
  const cash = el('b');
  const eggInfo = el('div');
  const sell1 = btn('Sprzedaj 1', () => game.dispatch({ type: 'sell', item: 'egg', qty: 1, villageId }));
  const sell10 = btn('Sprzedaj 10', () => game.dispatch({ type: 'sell', item: 'egg', qty: 10, villageId }));
  const sellAll = btn('Sprzedaj wszystkie', () => game.dispatch({ type: 'sell', item: 'egg', qty: game.sim.state.player.inventory.egg, villageId }), 'btn-primary');
  const feedInfo = el('div');
  const buy1 = btn('Kup 1 worek', () => game.dispatch({ type: 'buy', item: 'feed', qty: 1, villageId }), 'btn-primary');
  const buy5 = btn('Kup 5 worków', () => game.dispatch({ type: 'buy', item: 'feed', qty: 5, villageId }));
  const henInfo = el('div');
  const buyHen = btn('🐣 Kup kurę', () => game.dispatch({ type: 'buyHen', villageId }), 'btn-primary');

  const body = el(
    'div',
    {},
    greeting,
    el('div', { class: 'wallet' }, '💰 Twoja gotówka: ', cash),
    section('🥚 Skup jajek', eggInfo, el('div', { class: 'row buttons' }, sell1, sell10, sellAll)),
    section('🌾 Pasza dla kur', feedInfo, el('div', { class: 'row buttons' }, buy1, buy5)),
    section('🐔 Kury nioski', henInfo, el('div', { class: 'row buttons' }, buyHen)),
  );

  return {
    kind: 'shop',
    title: '🏪 Sklep spożywczy „U Krysi”',
    className: 'shop-window',
    body,
    refresh({ state, data }) {
      setText(cash, zl(state.player.cash));
      const eggPrice = getPrice(state, data, villageId, 'egg');
      const eggs = state.player.inventory.egg;
      setText(eggInfo, `Płacimy ${zl(eggPrice)} za jajko. Masz w magazynie: ${nEggs(eggs)}.`);
      sell1.disabled = eggs < 1;
      sell10.disabled = eggs < 10;
      sellAll.disabled = eggs < 1;
      setText(sellAll, eggs > 0 ? `Sprzedaj wszystkie (${eggs}) → ${zl(eggs * eggPrice)}` : 'Sprzedaj wszystkie');
      const feedPrice = getPrice(state, data, villageId, 'feed');
      setText(feedInfo, `Worek paszy: ${zl(feedPrice)} (${data.balance.feed.portionsPerBag} porcji). Masz: ${nBags(state.player.inventory.feed)}.`);
      buy1.disabled = state.player.cash < feedPrice;
      buy5.disabled = state.player.cash < feedPrice * 5;
      const henPrice = getPrice(state, data, villageId, 'hen');
      const cap = state.coops.reduce((s, c) => s + data.buildings[c.type].capacity, 0);
      const full = state.hens.length >= cap;
      setText(henInfo, `Młoda kura nioska: ${zl(henPrice)}. W kurniku: ${state.hens.length}/${cap}.` + (full ? ' Kurnik jest pełny!' : ''));
      buyHen.disabled = full || state.player.cash < henPrice;
    },
  };
}

// ---------------- Menu ----------------
export function menuPanel(game) {
  const body = el(
    'div',
    { class: 'menu' },
    el('div', { class: 'menu-buttons' },
      btn('▶ Wróć do gry', () => game.windows.close(), 'btn-primary'),
      btn('💾 Zapisz grę', () => game.saveGame(true)),
      btn('📂 Wczytaj grę', () => game.loadGame()),
      btn('🆕 Nowa gra', () => game.confirmNewGame()),
      btn('⬇️ Eksportuj zapis do pliku', () => game.exportSave()),
      btn('⬆️ Importuj zapis z pliku', () => game.importSave()),
      btn('🎓 Samouczek od nowa', () => game.restartTutorial()),
    ),
    section('Sterowanie',
      el('ul', { class: 'controls' },
        el('li', {}, el('b', {}, 'Przeciągnij myszą'), ' lub ', el('b', {}, 'WASD / strzałki'), ' – przesuwanie widoku'),
        el('li', {}, el('b', {}, 'Kółko myszy'), ' – przybliżanie i oddalanie'),
        el('li', {}, el('b', {}, 'Q / E'), ' – obrót kamery o 90°'),
        el('li', {}, el('b', {}, 'Spacja'), ' – pauza, ', el('b', {}, '1 / 2 / 3'), ' – prędkość ×1 / ×2 / ×4'),
        el('li', {}, el('b', {}, 'Kliknij'), ' kurnik lub sklep, by otworzyć okno; kliknij kurę, by ją zaczepić'),
      ),
    ),
    el('p', { class: 'note' }, 'Gra zapisuje się sama co dzień gry i przy zamykaniu strony.'),
  );
  return { kind: 'menu', title: '📜 Menu gry', body };
}

export function confirmPanel(title, text, onYes, game) {
  const body = el('div', {}, el('p', {}, text), el('div', { class: 'row buttons' }, btn('Tak', () => { game.windows.close(); onYes(); }, 'btn-danger'), btn('Nie', () => game.windows.close())));
  return { kind: 'confirm', title, body };
}

export function messagePanel(title, text, buttonLabel = 'Super!') {
  let mgr = null;
  const okBtn = el('button', { class: 'btn btn-primary' }, buttonLabel);
  const body = el('div', { class: 'message' }, el('p', {}, text), el('div', { class: 'row buttons center' }, okBtn));
  return {
    kind: 'message',
    title,
    body,
    bind(windows) {
      mgr = windows;
      okBtn.onclick = () => mgr.close();
      return this;
    },
  };
}

