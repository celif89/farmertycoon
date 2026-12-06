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
export {
  xpForNextLevel, totalXpForLevel, levelProgress, isUnlocked, unlockLevel, unlocksAt, canLearnSkill, skillNode,
  unlockHint, rungDef, rungsFor, ownsRung, canBuyRung, rungUnlockNames, setLegacyLevel,
} from './progression.js';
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
// ---- etap 4: pole, łąka, pogoda, magazyny, obora, chlewik, maszyny, miasteczko, pomocnicy ----
export { helperCandidates as helperNames, helperSlots, expectedWage, findHelper, candidateSkills, HELPER_AREAS } from './helpers.js';
// etap 5.1: rewir, zadania, obciążenie, automatyka, obchód, ikony uwagi
export { helperLoad, helperNow, normalizeHelper, templatePlan, helperCapacity, helperHours, helperWorksAt } from './helpers.js';
export { workPlaces, findWorkPlace, attentionList, devicesFor, deviceDef, hasDevice, devicesOf, deviceFor, routineShare, placeKind, needsRound, actionKind } from './automation.js';
export {
  cropDef, findBed, bedPhase, isReady, canWorkFields, canSow, estimateReadyDay, expectedYield, meadowArea, findMeadow, canMow, mowYield,
} from './farming/fields.js';
export { todayWeather, forecastFor, weatherDef, forecastAccuracy, isRainy } from './farming/weather.js';
export { storeGroupOf, storeCapacity, storeUsed, storeRoom, hasBuilding, quickSalePrice, millableBags, STORE_ITEMS } from './farming/storage.js';
export {
  beastBreed, findBuilding, findBeast, beastsIn, occupancy, hasRoom, buildingDef, isLactating, isBeastSick, troughCapacity, dailyNeed,
  milkingWindow, beastValue, beastSalePrice,
} from './farming/livestock.js';
export { hasTractor, hasTool, tractorReady, tractorDef } from './farming/machines.js';
export { bedTask, workersNow, machineTool, workDuration, checkBedAction, driveRoute, driveSpeed } from './farming/work.js';
export { herdCounts, herdMeadow, wantedPlace } from './farming/herd.js';
// etap 4.1: ścieżki (drogi, bramy, drzwi) – wspólne dla symulacji i widoku
export { planRoute, measuredRoute } from './nav/routes.js';
export { shedSite, parkSpot, plotGate } from './nav/sites.js';
export { animalRoute } from './nav/animals.js';
export { isTownOpen, grainPrice, dairyPrice } from './farming/town.js';
export { isInsured, weatherDamage } from './farming/tick.js';
export { kindFootprint, occupiedRects } from './land.js';
export { PRODUCE_ITEMS, canDoService } from './orders.js';
// ---- etap 5: ogródek, króliki, pasieka, sad, stoisko, cechy działki (dla okien UI) ----
export { gardenBedCount, gardenBedLimit, incomeCategory } from './farming/commands.js';
export { seedCostFor, bedSize, bedBlooming } from './farming/fields.js';
export { findGardenSpot } from './land.js';
export {
  allRabbits, rabbitsIn, rabbitBreed, rabbitSalePrice, rabbitKg, rabbitValue, isRabbitHutch, isCrowded, rabbitDailyNeed,
} from './branches/rabbits.js';
export {
  maxColonies, hiveSlots, freeHiveSlot, findHive, hiveHoney, dominantHoney, forageSources, queenDef, honeyItem, pollinationOf,
} from './branches/apiary.js';
export { treeKind, findTree, isRipe, isBlooming, treePotential } from './branches/orchard.js';
export { standPrice } from './branches/village.js';
export { ruinRepairPrice } from './starts.js';
// etap 5: starty, świat z kodu wsi, scenariusze, pomocnicze funkcje panelu testowego (F9)
export { startDef } from './starts.js';
export { normalizeCode, codeFromNumber, generateWorld, describeWorld } from './worldgen.js';
export { scenarioDef, scenarioStatus, unlockedScenarios, forceScenarioEnd, debtDue, nextInstallment } from './scenarios.js';
export { debugSwarm } from './branches/apiary.js';
export { debugKits } from './branches/rabbits.js';
// etap 5.1: pojemność budynków i tymczasowy kojec
export {
  capacityOf, usedPlaces, freePlaces, fillShare, isNearlyFull, animalPlaces, speciesOfPlace, findPlace,
} from './capacity.js';
export { holdingSpecies, holdingPrice } from './holding.js';
// etap 5.1: handel – katalog towarów, skup, stragan każdego towaru, automatyczna sprzedaż
export { tradeDef, marketDef, tradeGoods, marketGoods, animalGood, stallQty, stallTotal, stallPriceOf } from './goods.js';
export { skupPrice, referencePrice, stockOf, animalsForSale, tradeRows } from './trade.js';
