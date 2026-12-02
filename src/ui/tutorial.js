// Krótki samouczek: 4 dymki prowadzące przez podstawową pętlę gry.
// Każdy krok kończy się, gdy w symulacji zajdzie odpowiednie zdarzenie.
import { el } from './dom.js';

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

export class Tutorial {
  constructor(root, { screenPos, focus, onFinish }) {
    this.root = root;
    this.screenPos = screenPos;
    this.focus = focus;
    this.onFinish = onFinish;
    this.step = 0;
    this.node = null;
  }

  get active() {
    return this.step < TUTORIAL_STEPS.length;
  }

  setStep(step) {
    this.step = step;
    this.render();
  }

  skip() {
    this.setStep(TUTORIAL_STEPS.length);
  }

  handleEvent(e, playerId) {
    if (!this.active) return;
    if (e.farmId && e.farmId !== playerId) return; // zdarzenia sąsiadów nie przesuwają samouczka
    if (TUTORIAL_STEPS[this.step].doneOn === e.type) {
      this.step += 1;
      this.render();
      if (!this.active) this.onFinish?.();
    }
  }

  render() {
    this.node?.remove();
    this.node = null;
    if (!this.active) return;
    const s = TUTORIAL_STEPS[this.step];
    this.node = el(
      'div',
      { class: 'tutorial' },
      el('div', { class: 'tutorial-step' }, `Samouczek ${this.step + 1}/${TUTORIAL_STEPS.length}`),
      el('h4', {}, s.title),
      el('p', {}, s.text),
      el('div', { class: 'tutorial-buttons' },
        el('button', { class: 'btn btn-small', onclick: () => this.focus(s.anchor) }, '👀 Pokaż'),
        el('button', { class: 'btn btn-small btn-ghost', onclick: () => this.skip() }, 'Pomiń samouczek'),
      ),
    );
    this.root.append(this.node);
  }

  /** Dymek „przyklejony” do obiektu w świecie 3D. */
  update(hideForWindow) {
    if (!this.node) return;
    const s = TUTORIAL_STEPS[this.step];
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
      this.node.style.transform = `translate(16px, ${window.innerHeight - h - 16}px)`;
      this.node.classList.remove('anchored');
    }
  }
}
