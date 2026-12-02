// Główny obiekt symulacji. Czysta logika – bez Three.js i bez DOM,
// więc działa tak samo w przeglądarce, w testach i w Node (npm run sim).
//
// Użycie:
//   const sim = Simulation.newGame();
//   sim.on('eggLaid', (e) => ...);
//   sim.dispatch({ type: 'collectEggs', coopId: 'coop1' });
//   sim.advance(60); // 60 minut gry
import { gameData } from './data.js';
import { createNewGame } from './state.js';
import { stepMinute } from './rules.js';
import { applyCommand } from './commands.js';
import { updateGoals } from './goals.js';
import { dayOf, hourOf, formatClock } from './time.js';
import { serializeSave, deserializeSave } from './save.js';

export class Simulation {
  constructor(state, data = gameData) {
    this.state = state;
    this.data = data;
    this.listeners = new Map(); // typ zdarzenia → Set funkcji; '*' = wszystkie
  }

  static newGame(options = {}, data = gameData) {
    return new Simulation(createNewGame(data, options), data);
  }

  static fromSave(text, data = gameData) {
    const save = deserializeSave(text);
    const sim = new Simulation(save.state, data);
    return { sim, save };
  }

  toSave(extra) {
    return serializeSave(this.state, extra);
  }

  // ---- zdarzenia ----
  on(type, fn) {
    if (!this.listeners.has(type)) this.listeners.set(type, new Set());
    this.listeners.get(type).add(fn);
    return () => this.listeners.get(type).delete(fn);
  }

  emit(events) {
    for (const e of events) {
      this.listeners.get(e.type)?.forEach((fn) => fn(e, this));
      this.listeners.get('*')?.forEach((fn) => fn(e, this));
    }
  }

  // ---- polecenia ----
  /** Jedyne wejście dla akcji gracza (i w przyszłości botów/sieci). */
  dispatch(command) {
    const result = applyCommand(this.state, this.data, command);
    if (result.ok) {
      const events = [...result.events, ...updateGoals(this.state, this.data)];
      result.events = events;
      this.emit(events);
    }
    return result;
  }

  // ---- czas ----
  /** Jeden stały krok = 1 minuta gry. */
  step() {
    const events = stepMinute(this.state, this.data);
    events.push(...updateGoals(this.state, this.data));
    this.emit(events);
    return events;
  }

  /** Przesuwa czas o `minutes` kroków. */
  advance(minutes) {
    for (let i = 0; i < minutes; i++) this.step();
  }

  get day() {
    return dayOf(this.state.time.minute, this.data);
  }

  get hour() {
    return hourOf(this.state.time.minute, this.data);
  }

  get clock() {
    return formatClock(this.state.time.minute, this.data);
  }
}
