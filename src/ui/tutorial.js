// Krótki samouczek: kilka dymków prowadzących przez podstawową pętlę gry.
// Etap 5: każdy start ma własne kroki (starts.json → starts[start].tutorial); main.js podaje je przez setSteps().
// Każdy krok kończy się, gdy w symulacji (albo w interfejsie – np. 'panelOpened') zajdzie odpowiednie zdarzenie;
// doneIf – dodatkowe pola zdarzenia, które muszą się zgadzać (np. { action: 'water' }).
import { el } from './dom.js';

/** Kroki zapasowe (start „Kurnik”) – gdy dane startu nie mają samouczka. */
export const TUTORIAL_STEPS = [
  {
    anchor: 'playerCoop',
    title: 'Witaj w Kokoszkowie!',
    text: 'Masz dwie kury i mały kurnik (z niebieską tabliczką). Kury zniosły już jajka – kliknij kurnik i zbierz je.',
    doneOn: 'eggsCollected',
  },
  {
    anchor: 'playerCoop',
    title: 'Nakarm kury',
    text: 'Karmnik jest pusty! Głodne kury nie znoszą jajek. W oknie kurnika wsyp worek paszy do karmnika.',
    doneOn: 'feederFilled',
  },
  {
    anchor: 'shop',
    title: 'Do sklepu!',
    text: 'Zanieś jajka do sklepu „U Krysi” we wsi (ten z koszykiem nad dachem) i sprzedaj je.',
    doneOn: 'sold',
  },
  {
    anchor: 'shop',
    title: 'Więcej kur = więcej jajek',
    text: 'Za uzbierane pieniądze kup w sklepie nową kurę. Twój cel: 6 kur! Potem odblokujesz targ, koguta i dużo więcej.',
    doneOn: 'henBought',
  },
];

/** Czy zdarzenie spełnia dodatkowe warunki kroku (doneIf). Teksty porównujemy luźno (np. panel 'hive' ~ 'hive:12'). */
function matches(e, doneIf) {
  return Object.entries(doneIf ?? {}).every(([k, v]) => {
    if (e[k] === v) return true;
    return typeof e[k] === 'string' && typeof v === 'string' && e[k].toLowerCase().includes(v.toLowerCase());
  });
}

export class Tutorial {
  constructor(root, { screenPos, focus, onFinish }) {
    this.root = root;
    this.screenPos = screenPos;
    this.focus = focus;
    this.onFinish = onFinish;
    this.steps = TUTORIAL_STEPS;
    this.step = 0;
    this.node = null;
  }

  get active() {
    return this.step < this.steps.length;
  }

  /** Kroki samouczka bieżącej gry (zależne od startu). */
  setSteps(steps) {
    this.steps = steps?.length ? steps : TUTORIAL_STEPS;
  }

  setStep(step) {
    this.step = step;
    this.render();
  }

  skip() {
    this.setStep(this.steps.length);
  }

  /** Następny krok ręcznie („Dalej”) – gdy gracz już to umie albo zdarzenie nie nadchodzi. */
  next() {
    this.step += 1;
    this.render();
    if (!this.active) this.onFinish?.();
  }

  handleEvent(e, playerId) {
    if (!this.active) return;
    if (e.farmId && e.farmId !== playerId) return; // zdarzenia sąsiadów nie przesuwają samouczka
    const s = this.steps[this.step];
    if (s.doneOn === e.type && matches(e, s.doneIf)) this.next();
  }

  render() {
    this.node?.remove();
    this.node = null;
    if (!this.active) return;
    const s = this.steps[this.step];
    this.node = el(
      'div',
      { class: 'tutorial' },
      el('div', { class: 'tutorial-step' }, `Samouczek ${this.step + 1}/${this.steps.length}`),
      el('h4', {}, s.title),
      el('p', {}, s.text),
      el('div', { class: 'tutorial-buttons' },
        el('button', { class: 'btn btn-small', onclick: () => this.focus(s.anchor) }, '👀 Pokaż'),
        el('button', { class: 'btn btn-small btn-ghost', title: 'Już to umiem – następny dymek', onclick: () => this.next() }, 'Dalej ▸'),
        el('button', { class: 'btn btn-small btn-ghost', onclick: () => this.skip() }, 'Pomiń'),
      ),
    );
    this.root.append(this.node);
  }

  /** Dymek „przyklejony” do obiektu w świecie 3D. */
  update(hideForWindow) {
    if (!this.node) return;
    const s = this.steps[this.step];
    const p = this.screenPos(s.anchor);
    const w = this.node.offsetWidth;
    const h = this.node.offsetHeight;
    this.node.classList.toggle('faded', hideForWindow);
    if (p && p.visible) {
      const x = Math.max(8, Math.min(window.innerWidth - w - 8, p.x - w / 2));
      const y = Math.max(90, Math.min(window.innerHeight - h - 8, p.y - h - 26));
      this.node.style.transform = `translate(${x}px, ${y}px)`;
      this.node.classList.add('anchored');
      this.node.style.setProperty('--arrow-x', `${Math.max(16, Math.min(w - 16, p.x - x))}px`);
    } else {
      // na tablecie w lewym dolnym rogu są przyciski kamery – dymek obok nich
      const left = document.body.classList.contains('touch') ? 72 : 16;
      this.node.style.transform = `translate(${left}px, ${window.innerHeight - h - 16}px)`;
      this.node.classList.remove('anchored');
    }
  }
}
