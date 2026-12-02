// Publiczne API symulacji (jedyne, czego potrzebują view/ui).
export { Simulation } from './simulation.js';
export { gameData } from './data.js';
export { getPrice, roundMoney } from './economy.js';
export { dayOf, hourOf, minuteOfDay, formatClock, isDaytimeForHens } from './time.js';
export { findCoop, coopHens, totalCapacity, SAVE_VERSION } from './state.js';
export { isHenSad } from './rules.js';
export { currentGoal, goalProgress } from './goals.js';
export { serializeSave, deserializeSave } from './save.js';
export { basicFarmerStrategy } from './strategies/basicFarmer.js';
