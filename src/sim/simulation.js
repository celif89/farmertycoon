// Główny obiekt symulacji. Czysta logika – bez Three.js i bez DOM.
//
//   const sim = Simulation.newGame({ difficulty: 'normal' });
//   sim.on('eggLaid', (e) => ...);
//   sim.dispatch({ type: 'collectEggs', farmId: sim.playerId, coopId: 'coop2' });
//   sim.advance(60); // 60 minut gry
//
// Boty (gospodarstwa 'ai') co minutę sprawdzają, czy to pora ich decyzji, i wysyłają
// polecenia przez ten sam applyCommand co gracz.
import { gameData } from './data.js';
import { createNewGame, playerFarm, findFarm } from './state.js';
import { stepMinute } from './rules.js';
import { applyCommand } from './commands.js';
import { updateGoals } from './goals.js';
import { dayOf, hourOf, formatClock, minuteOfDay, calendarOf } from './time.js';
import { serializeSave, deserializeSave } from './save.js';
import { aiPhasesAt, runAiPhase, profileOf, aiEventDecision } from './ai/controller.js';
import { forceEvent } from './events/index.js';
import { helperRound, machineRound, feedPlan } from './helpers.js';
import { deviceCommands } from './automation.js';

export class Simulation {
  /**
   * @param options.autopilot { farmId, profile } – sterowanie gospodarstwem gracza przez bota (npm run sim)
   */
  constructor(state, data = gameData, { autopilot = null } = {}) {
    this.state = state;
    this.data = data;
    this.listeners = new Map();
    this.autopilot = autopilot;
  }

  static newGame(options = {}, data = gameData, simOptions = {}) {
    return new Simulation(createNewGame(data, options), data, simOptions);
  }

  static fromSave(text, data = gameData) {
    const save = deserializeSave(text, data);
    return { sim: new Simulation(save.state, data), save };
  }

  toSave(extra) {
    return serializeSave(this.state, extra);
  }

  get playerId() {
    return playerFarm(this.state).id;
  }

  get player() {
    return playerFarm(this.state);
  }

  farm(id) {
    return findFarm(this.state, id);
  }

  // ---- zdarzenia ----
  on(type, fn) {
    if (!this.listeners.has(type)) this.listeners.set(type, new Set());
    this.listeners.get(type).add(fn);
    return () => this.listeners.get(type).delete(fn);
  }

  emit(events) {
    for (const e of events) {
      this.listeners.get(e.type)?.forEach((fn) => this.callListener(fn, e));
      this.listeners.get('*')?.forEach((fn) => this.callListener(fn, e));
    }
  }

  /**
   * Słuchacz zdarzeń (widok, okna) nie może zepsuć minuty gry: gdy gra ustawi `onListenerError`,
   * błąd słuchacza trafia tam, a pozostali słuchacze i reszta kroku działają dalej.
   * Bez `onListenerError` (testy, npm run sim) błąd leci dalej jak dawniej.
   */
  callListener(fn, e) {
    if (!this.onListenerError) return fn(e, this);
    try {
      fn(e, this);
    } catch (err) {
      this.onListenerError(err, e);
    }
  }

  // ---- polecenia ----
  /** Jedyne wejście dla akcji gracza, botów i (w przyszłości) sieci. */
  dispatch(command) {
    const result = applyCommand(this.state, this.data, command);
    if (result.ok) {
      result.events = [...result.events, ...updateGoals(this.state, this.data)];
      this.emit(result.events);
    }
    return result;
  }

  /** Czy gospodarstwem steruje bot (ai albo autopilot gracza). */
  botProfile(farm) {
    if (farm.ownerType === 'ai') return profileOf(this.data, farm);
    if (this.autopilot && this.autopilot.farmId === farm.id) return profileOf(this.data, farm, this.autopilot.profile);
    return null;
  }

  runBots() {
    const mod = minuteOfDay(this.state.time.minute, this.data);
    for (const farm of this.state.farms) {
      if (farm.bankrupt) continue;
      const profile = this.botProfile(farm);
      if (!profile) continue;
      for (const phase of aiPhasesAt(this.state, this.data, farm, mod, profile)) {
        const override = farm.ownerType === 'ai' ? undefined : this.autopilot.profile;
        runAiPhase(this.state, this.data, farm, phase, (cmd) => this.dispatch(cmd), override);
      }
    }
  }

  /** Pomocnicy ze wsi robią obchód o ustalonych godzinach – przez zwykły dispatch. */
  runHelpers() {
    const mod = minuteOfDay(this.state.time.minute, this.data);
    if (!this.data.balance.helper.rounds.some((h) => Math.round(h * 60) === mod)) return;
    for (const farm of this.state.farms) {
      if (farm.bankrupt || !farm.helpers?.length) continue;
      for (const cmd of helperRound(this.state, this.data, farm)) this.dispatch(cmd);
    }
  }

  /** Dojarka: sama doi krowy na początku każdego dojenia (też przez dispatch). */
  runMachines() {
    const mod = minuteOfDay(this.state.time.minute, this.data);
    for (const farm of this.state.farms) {
      if (farm.bankrupt) continue;
      for (const cmd of machineRound(this.state, this.data, farm, mod)) this.dispatch(cmd);
      for (const cmd of deviceCommands(this.state, this.data, farm, mod, feedPlan)) this.dispatch(cmd); // etap 5.1: urządzenia
    }
  }

  // ---- czas ----
  /** Jeden stały krok = 1 minuta gry. */
  step() {
    const aiDecide = (farm, act) => aiEventDecision(this.state, this.data, farm, act);
    const events = stepMinute(this.state, this.data, aiDecide);
    events.push(...updateGoals(this.state, this.data));
    this.emit(events);
    this.runHelpers();
    this.runMachines();
    this.runBots();
    return events;
  }

  advance(minutes) {
    for (let i = 0; i < minutes; i++) this.step();
  }

  /** Panel testowy: wywołaj zdarzenie od razu. */
  forceEvent(defId, farmId) {
    const events = forceEvent(this.state, this.data, defId, farmId);
    this.emit(events);
    return events;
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

  get calendar() {
    return calendarOf(this.state.time.minute, this.data);
  }
}
