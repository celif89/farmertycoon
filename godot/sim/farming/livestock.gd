class_name Livestock
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/farming/livestock.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: beastBreed(data, breed)
static func beast_breed(data: Dictionary, breed) -> Variant:
	push_error("TODO: Livestock.beast_breed")
	return null

## JS: rarityRankOf(data, breed)
static func rarity_rank_of(data: Dictionary, breed) -> Variant:
	push_error("TODO: Livestock.rarity_rank_of")
	return null

## JS: buildingDef(data, b)
static func building_def(data: Dictionary, b) -> Variant:
	push_error("TODO: Livestock.building_def")
	return null

## JS: findBuilding(farm, id)
static func find_building(farm, id) -> Variant:
	push_error("TODO: Livestock.find_building")
	return null

## JS: findBeast(farm, id)
static func find_beast(farm, id) -> Variant:
	push_error("TODO: Livestock.find_beast")
	return null

## JS: beastsIn(farm, buildingId)
static func beasts_in(farm, building_id) -> Variant:
	push_error("TODO: Livestock.beasts_in")
	return null

## JS: occupancy(farm, buildingId)
static func occupancy(farm, building_id) -> Variant:
	push_error("TODO: Livestock.occupancy")
	return null

## JS: hasRoom(data, farm, b)
static func has_room(data: Dictionary, farm, b) -> Variant:
	push_error("TODO: Livestock.has_room")
	return null

## JS: speciesOf(data, type)
static func species_of(data: Dictionary, type) -> Variant:
	push_error("TODO: Livestock.species_of")
	return null

## JS: feedsOf(data, species)
static func feeds_of(data: Dictionary, species) -> Variant:
	push_error("TODO: Livestock.feeds_of")
	return null

## JS: shedFor(data, farm, species)
static func shed_for(data: Dictionary, farm, species) -> Variant:
	push_error("TODO: Livestock.shed_for")
	return null

## JS: isLactating(a)
static func is_lactating(a) -> Variant:
	push_error("TODO: Livestock.is_lactating")
	return null

## JS: isBeastSick(state, a)
static func is_beast_sick(state: Dictionary, a) -> Variant:
	push_error("TODO: Livestock.is_beast_sick")
	return null

## JS: createBeast(state, data, farm, buildingId, { species, role, breed, ageDays = 0, weight = null, origin = 'town', motherId = null, sex = null })
static func create_beast(state: Dictionary, data: Dictionary, farm, building_id, opts: Dictionary) -> Variant:
	push_error("TODO: Livestock.create_beast")
	return null

## JS: recordBeastInBook(state, data, farm, breed)
static func record_beast_in_book(state: Dictionary, data: Dictionary, farm, breed) -> Variant:
	push_error("TODO: Livestock.record_beast_in_book")
	return null

## JS: removeBeast(state, data, farm, a, reason, price = 0)
static func remove_beast(state: Dictionary, data: Dictionary, farm, a, reason, price = 0.0) -> Variant:
	push_error("TODO: Livestock.remove_beast")
	return null

## JS: addToTrough(data, b, species, item, qty)
static func add_to_trough(data: Dictionary, b, species, item, qty) -> Variant:
	push_error("TODO: Livestock.add_to_trough")
	return null

## JS: troughCapacity(data, b)
static func trough_capacity(data: Dictionary, b) -> Variant:
	push_error("TODO: Livestock.trough_capacity")
	return null

## JS: dailyNeed(data, farm, b)
static func daily_need(data: Dictionary, farm, b) -> Variant:
	push_error("TODO: Livestock.daily_need")
	return null

## JS: livestockMidnight(state, data, farm, events)
static func livestock_midnight(state: Dictionary, data: Dictionary, farm, events) -> Variant:
	push_error("TODO: Livestock.livestock_midnight")
	return null

## JS: milkingWindow(state, data, minute = state.time.minute)
static func milking_window(state: Dictionary, data: Dictionary, minute = null) -> Variant:
	push_error("TODO: Livestock.milking_window")
	return null

## JS: milkBuilding(state, data, farm, b)
static func milk_building(state: Dictionary, data: Dictionary, farm, b) -> Variant:
	push_error("TODO: Livestock.milk_building")
	return null

## JS: addMilk(state, farm, liters, q = 1)
static func add_milk(state: Dictionary, farm, liters, q = 1.0) -> Variant:
	push_error("TODO: Livestock.add_milk")
	return null

## JS: takeMilk(farm, liters)
static func take_milk(farm, liters) -> Variant:
	push_error("TODO: Livestock.take_milk")
	return null

## JS: spoilMilk(state, data, farm)
static func spoil_milk(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Livestock.spoil_milk")
	return null

## JS: beastValue(data, a, state = null)
static func beast_value(data: Dictionary, a, state = null) -> Variant:
	push_error("TODO: Livestock.beast_value")
	return null

## JS: beastSalePrice(state, data, a)
static func beast_sale_price(state: Dictionary, data: Dictionary, a) -> Variant:
	push_error("TODO: Livestock.beast_sale_price")
	return null

## JS: breedingPaused(farm, b, events)
static func breeding_paused(farm, b, events) -> Variant:
	push_error("TODO: Livestock.breeding_paused")
	return null
