class_name FarmCommands
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/farming/commands.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: gardenBedCount(farm)
static func garden_bed_count(farm) -> Variant:
	push_error("TODO: FarmCommands.garden_bed_count")
	return null

## JS: gardenBedLimit(data, farm)
static func garden_bed_limit(data: Dictionary, farm) -> Variant:
	push_error("TODO: FarmCommands.garden_bed_limit")
	return null

## JS: noteSold(data, farm, item, qty)
static func note_sold(data: Dictionary, farm, item, qty) -> Variant:
	push_error("TODO: FarmCommands.note_sold")
	return null

## JS: incomeCategory(data, item)
static func income_category(data: Dictionary, item) -> Variant:
	push_error("TODO: FarmCommands.income_category")
	return null

## JS: sellProduce(state, data, farm, { place, item, qty })
static func sell_produce(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	push_error("TODO: FarmCommands.sell_produce")
	return null

## JS: buySupplies(state, data, farm, { item, qty, place = 'shop' })
static func buy_supplies(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	push_error("TODO: FarmCommands.buy_supplies")
	return null

## JS: takeMilkForOrder(farm, liters)
static func take_milk_for_order(farm, liters) -> Variant:
	push_error("TODO: FarmCommands.take_milk_for_order")
	return null

## JS: export const farmingHandlers = { buildBed, layoutField, removeBed, fieldWork, cancelWork, setMeadow, mow, build, upgradeBuilding, buyLivestock, sellLivestock, moveLivestock, feedTrough, waterBuilding, cleanBuilding, milk, breedAnimal, setDairyReserve, vetLivestock, millFeed, buyMachine, repairTractor, rentCombine, hireHelper, fireHelper, setHelperTasks, setHelperWage, buyInsurance }
static func handlers() -> Dictionary:
	return {}
