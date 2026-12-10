class_name Apiary
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/branches/apiary.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

const HONEY_ITEMS = null # TODO: export const HONEY_ITEMS

## JS: queenDef(data, breed)
static func queen_def(data: Dictionary, breed) -> Variant:
	push_error("TODO: Apiary.queen_def")
	return null

## JS: honeyItem(data, type)
static func honey_item(data: Dictionary, type) -> Variant:
	push_error("TODO: Apiary.honey_item")
	return null

## JS: maxColonies(data, farm)
static func max_colonies(data: Dictionary, farm) -> Variant:
	push_error("TODO: Apiary.max_colonies")
	return null

## JS: hiveSlots(data, farm)
static func hive_slots(data: Dictionary, farm) -> Variant:
	push_error("TODO: Apiary.hive_slots")
	return null

## JS: freeHiveSlot(data, farm)
static func free_hive_slot(data: Dictionary, farm) -> Variant:
	push_error("TODO: Apiary.free_hive_slot")
	return null

## JS: findHive(farm, id)
static func find_hive(farm, id) -> Variant:
	push_error("TODO: Apiary.find_hive")
	return null

## JS: createColony(state, data, farm, slot, { strength = data.bees.colony.startStrength, queen = 'carnica', stores = 6, origin = 'bought' } = {})
static func create_colony(state: Dictionary, data: Dictionary, farm, slot, opts: Dictionary = {}) -> Variant:
	push_error("TODO: Apiary.create_colony")
	return null

## JS: recordQueenInBook(state, data, farm, breed)
static func record_queen_in_book(state: Dictionary, data: Dictionary, farm, breed) -> Variant:
	push_error("TODO: Apiary.record_queen_in_book")
	return null

## JS: hiveHoney(h)
static func hive_honey(h) -> Variant:
	push_error("TODO: Apiary.hive_honey")
	return null

## JS: dominantHoney(data, h)
static func dominant_honey(data: Dictionary, h) -> Variant:
	push_error("TODO: Apiary.dominant_honey")
	return null

## JS: bloomValue(v, dayInSeason)
static func bloom_value(v, day_in_season) -> Variant:
	push_error("TODO: Apiary.bloom_value")
	return null

## JS: forageSources(state, data, farm, season = calendarOf(state.time.minute, data).season.id, dayInSeason = calendarOf(state.time.minute - 1, data).dayInSeason)
static func forage_sources(state: Dictionary, data: Dictionary, farm, season = null, day_in_season = null) -> Variant:
	push_error("TODO: Apiary.forage_sources")
	return null

## JS: pollinationOf(data, farm)
static func pollination_of(data: Dictionary, farm) -> Variant:
	push_error("TODO: Apiary.pollination_of")
	return null

## JS: apiaryMidnight(state, data, farm, events, yesterday = null)
static func apiary_midnight(state: Dictionary, data: Dictionary, farm, events, yesterday = null) -> Variant:
	push_error("TODO: Apiary.apiary_midnight")
	return null

## JS: startSwarm(state, data, farm, h, events)
static func start_swarm(state: Dictionary, data: Dictionary, farm, h, events) -> Variant:
	push_error("TODO: Apiary.start_swarm")
	return null

## JS: debugSwarm(state, data, farm)
static func debug_swarm(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Apiary.debug_swarm")
	return null

## JS: apiaryMinute(state, data, farm, events)
static func apiary_minute(state: Dictionary, data: Dictionary, farm, events) -> Variant:
	push_error("TODO: Apiary.apiary_minute")
	return null

## JS: harvestHive(state, data, farm, h, { extractor })
static func harvest_hive(state: Dictionary, data: Dictionary, farm, h, opts: Dictionary) -> Variant:
	push_error("TODO: Apiary.harvest_hive")
	return null

## JS: HONEY_ITEMS(data)
static func honey_items(data: Dictionary) -> Variant:
	push_error("TODO: Apiary.honey_items")
	return null
