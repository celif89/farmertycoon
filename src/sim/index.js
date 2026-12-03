// Publiczne API symulacji (jedyne, czego potrzebują view/ui).
export { Simulation } from './simulation.js';
export { gameData, cloneData } from './data.js';
export { getPrice, roundMoney, buildPrice, canSpend } from './economy.js';
export { dayOf, hourOf, minuteOfDay, formatClock, isDaytimeForHens, calendarOf, seasonOf, daysPerYear, dayStartMinute } from './time.js';
export {
  findFarm, playerFarm, findCoop, locateCoop, findAnimal, coopAnimals, adultHens, coopLevelDef, coopOccupancy,
  coopHasRoom, totalCapacity, SAVE_VERSION,
} from './state.js';
export { isHenSad, isCoopSick, hasRooster, feederCapacity, dailyFeedNeed, ageLayFactor, isOld, layChance } from './animals.js';
export { currentGoal, goalProgress } from './goals.js';
export { serializeSave, deserializeSave } from './save.js';
export {
  marketPrice, isMarketDay, marketHours, isMarketOpen, nextMarketDay, forecastPrice, shopEggRoom, shopFarmLimit, stallAsk,
} from './market.js';
export { xpForNextLevel, totalXpForLevel, levelProgress, isUnlocked, unlockLevel, unlocksAt, canLearnSkill, skillNode } from './progression.js';
export { farmWealth, ranking, rankOf } from './ranking.js';
export { param, resolveDifficulty } from './params.js';
export { gossipCandidates } from './gossip.js';
export { profileOf } from './ai/controller.js';
export { breedDef, rarityDef, rarityOf, rarityRank, eggClassOf, breedsOfRarity } from './breeds.js';
export { plotDef, plotArea, plotPrice, plotOwner, farmPlots, plotsForSale, canPlace, coopFootprint, rotateRect, rotatePoint, auctionMinBid, findFreeSpot } from './land.js';
export { canFulfill, animalsForOrder } from './orders.js';
export { helperCandidates, helperWage } from './helpers.js';
export { categoryRevealed } from './stats.js';
export { isCoopDirty, isCoopClean, maxBroodEggs } from './animals.js';
export { roostersIn } from './state.js';
