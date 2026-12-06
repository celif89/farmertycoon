// Strażnik stuknięć (tablet). Błąd zgłoszony po etapie 5: po kilkunastu minutach, gdy wyskoczyło okno,
// „dotyk się zawiesił” – stuknięcia nic nie robiły. Przeglądarka tabletu potrafi zgubić samo kliknięcie
// (click), choć palec dotknął i puścił ekran – np. gdy przycisk pod palcem został akurat przebudowany
// albo Safari uznało pierwsze stuknięcie za „najechanie”. Strażnik działa bez względu na przyczynę:
//
// 1. Każde stuknięcie palcem (krótkie, bez przesuwania) czeka chwilę na kliknięcie. Gdy kliknięcie nie
//    dotrze – strażnik sam „naciska” to, co jest pod palcem: przycisk, pole wyboru albo mapę.
// 2. Gdy kilka stuknięć z rzędu trafia „w nic” (coś niewidzialnego przykryło ekran) – odblokowanie:
//    zapomniane gesty kamery, sprzątanie okien, usunięcie zasłony, komunikat dla gracza.
// 3. Wszystko trafia do dziennika (localStorage `kokoszkowo.touchlog`) – w menu „🩺 Dziennik problemów” (tam też błędy gry: main.js → logError)
//    gracz może go skopiować i przesłać, żeby dało się znaleźć prawdziwą przyczynę.

const LOG_KEY = 'kokoszkowo.touchlog';
const LOG_MAX = 60;
const WAIT_MS = 350; // tyle czekamy na prawdziwe kliknięcie po puszczeniu palca
const TAP_MOVE = 10; // px – dalej to już przesuwanie, nie stuknięcie (kamera: 12 px)
const TAP_TIME = 1500; // ms – dłużej to już nie stuknięcie (przytrzymanie na mapie i tak nie klika: kamera je pomija)
const CLICKABLE = 'button, select, input, textarea, label, summary, a, [role="button"], .tab';

/** Krótki opis elementu do dziennika: znacznik#id.klasa (i rodzic). */
function describe(e) {
  if (!e) return '—';
  const one = (x) => `${x.tagName?.toLowerCase() ?? '?'}${x.id ? `#${x.id}` : ''}${typeof x.className === 'string' && x.className ? `.${x.className.trim().split(/\s+/).slice(0, 2).join('.')}` : ''}`;
  return e.parentElement ? `${one(e)} < ${one(e.parentElement)}` : one(e);
}

export function readTouchLog() {
  try {
    return JSON.parse(localStorage.getItem(LOG_KEY) ?? '[]');
  } catch {
    return [];
  }
}

export function clearTouchLog() {
  try { localStorage.removeItem(LOG_KEY); } catch { /* brak */ }
}

export class TapGuard {
  /**
   * @param game – potrzebne: windows, view.cameraCtl, view.renderer.domElement, toasts, tooltip, sim (dzień w dzienniku)
   */
  constructor(game) {
    this.game = game;
    this.down = new Map(); // pointerId → { x, y, t }
    this.pending = null; // stuknięcie czekające na kliknięcie
    this.suppress = null; // { x, y, until } – spóźnione prawdziwe kliknięcie po naszym zastępczym
    this.lost = []; // czasy stuknięć „w nic”
    this.stats = { taps: 0, rescued: 0, lost: 0, unlocks: 0 };
    window.addEventListener('pointerdown', (e) => this.onDown(e), true);
    window.addEventListener('pointerup', (e) => this.onUp(e), true);
    window.addEventListener('pointercancel', (e) => this.down.delete(e.pointerId), true);
    window.addEventListener('click', (e) => this.onClick(e), true);
  }

  log(kind, extra = {}) {
    try {
      const list = readTouchLog();
      const w = this.game.windows?.current;
      list.push({
        at: new Date().toISOString().slice(0, 19),
        kind,
        day: this.game.sim?.day,
        win: w?.panel.kind ?? null,
        fingers: this.game.view?.cameraCtl?.touches.size ?? 0,
        ...extra,
      });
      localStorage.setItem(LOG_KEY, JSON.stringify(list.slice(-LOG_MAX)));
    } catch { /* pełna pamięć – trudno, dziennik nie jest ważniejszy od gry */ }
  }

  onDown(e) {
    if (e.pointerType !== 'touch') return;
    // pierwszy palec nowego dotyku: stare wpisy to „duchy” (zgubiony pointerup) – jak w kamerze
    if (e.isPrimary) this.down.clear();
    this.down.set(e.pointerId, { x: e.clientX, y: e.clientY, t: e.timeStamp });
  }

  onUp(e) {
    if (e.pointerType !== 'touch') return;
    const d = this.down.get(e.pointerId);
    this.down.delete(e.pointerId);
    // tylko pojedyncze, krótkie stuknięcie bez przesuwania (gesty dwoma palcami i przeciąganie – nie)
    // czas z samych zdarzeń (kiedy palec naprawdę dotknął/puścił), nie z chwili ich obsługi – gdy gra się tnie,
    // obsługa bywa spóźniona i zwykłe stuknięcie wyglądałoby na przytrzymanie
    const now = e.timeStamp;
    for (const [id, x] of this.down) if (now - x.t > 5000) this.down.delete(id); // palec „wiszący” > 5 s
    if (!d || this.down.size || Math.hypot(e.clientX - d.x, e.clientY - d.y) > TAP_MOVE || now - d.t > TAP_TIME) return;
    this.stats.taps += 1;
    clearTimeout(this.pending?.timer);
    const tap = { x: e.clientX, y: e.clientY, clicked: false };
    tap.timer = setTimeout(() => this.noClick(tap), WAIT_MS);
    this.pending = tap;
  }

  onClick(e) {
    // spóźnione prawdziwe kliknięcie w miejsce, które już „nacisnęliśmy” – nie dwa razy
    const s = this.suppress;
    if (e.isTrusted && s && performance.now() < s.until && Math.hypot(e.clientX - s.x, e.clientY - s.y) < 30) {
      e.stopImmediatePropagation();
      e.preventDefault();
      this.suppress = null;
      return;
    }
    if (e.isTrusted && this.pending) {
      const tap = this.pending;
      tap.clicked = true;
      clearTimeout(tap.timer);
      this.pending = null;
      // kliknięcie przyszło, ale w coś nieznanego (np. niewidzialną warstwę nad mapą) – to też „w nic”
      if (this.isUnknown(e.target)) this.lostTap(tap, e.target);
      else this.lost = [];
    }
  }

  /** Element spoza gry: nie mapa, nie przycisk, nie okno/pasek/podpowiedź ani tło bieżącego okna. */
  isUnknown(target) {
    if (!target || target === this.game.view?.renderer?.domElement) return false;
    if (target.closest?.(CLICKABLE)) return false;
    if (target.closest?.('.window, #hud, .side-panel, #bell-panel, .cam-ctl, .tutorial, .place-hint')) return false;
    // tło okna modalnego (bieżącego) – ma blokować mapę, to nie jest zawieszenie
    const wrap = target.closest?.('.window-wrap');
    if (wrap && wrap === this.game.windows?.current?.node) return false;
    return true;
  }

  lostTap(tap, target) {
    this.stats.lost += 1;
    this.log('stuknięcie w nic', { el: describe(target), x: Math.round(tap.x), y: Math.round(tap.y) });
    const now = performance.now();
    this.lost = [...this.lost.filter((t) => now - t < 8000), now];
    if (this.lost.length >= 2) this.unlock(target, this.game.view?.renderer?.domElement);
  }

  /** Puszczony palec, a kliknięcia brak – naciskamy sami to, co jest pod palcem. */
  noClick(tap) {
    if (this.pending !== tap || tap.clicked) return;
    this.pending = null;
    const target = document.elementFromPoint(tap.x, tap.y);
    const canvas = this.game.view?.renderer?.domElement;
    const control = target?.closest?.(CLICKABLE);
    if (control) {
      if (control.disabled) return; // wyłączony przycisk – tak ma być
      this.rescue(tap, control, 'przycisk');
      return;
    }
    if (target && target === canvas) {
      // mapa: kliknięcie zastępcze (kamera wie, że to nie było przeciąganie)
      this.rescue(tap, canvas, 'mapa');
      return;
    }
    // stuknięcie w tekst okna, pasek itp. – normalne; w coś nieznanego – „w nic”
    if (this.isUnknown(target)) this.lostTap(tap, target);
  }

  rescue(tap, node, what) {
    this.stats.rescued += 1;
    this.log(`zgubione kliknięcie – naciśnięto ${what}`, { el: describe(node) });
    this.suppress = { x: tap.x, y: tap.y, until: performance.now() + 700 };
    try {
      if (node.tagName === 'SELECT' || node.tagName === 'INPUT' || node.tagName === 'TEXTAREA') node.focus();
      node.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, view: window, clientX: tap.x, clientY: tap.y }));
    } catch (err) {
      this.game.reportError?.(err);
    }
  }

  /** Odblokowanie dotyku: gesty, okna, podpowiedź i zasłona nad mapą. */
  unlock(cover, canvas) {
    this.stats.unlocks += 1;
    this.lost = [];
    const g = this.game;
    try { g.view?.cameraCtl.resetGestures(); } catch { /* nic */ }
    try { g.windows?.sweep(); } catch { /* nic */ }
    try { g.tooltip?.hide(true); } catch { /* nic */ }
    // element, który przykrywa mapę, a nie jest częścią gry – przestaje łapać dotyk
    if (cover && cover !== canvas && cover !== document.body && cover !== document.documentElement && !cover.closest?.('.window')) {
      cover.style.pointerEvents = 'none';
    }
    this.log('odblokowanie dotyku', { el: describe(cover) });
    g.toasts?.show('👆 Odblokowano dotyk. Jeśli to się powtarza – Menu → 🩺 Dziennik problemów.', 'info', 4000);
  }
}
