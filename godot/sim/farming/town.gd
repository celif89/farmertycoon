class_name Town
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/farming/town.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: createTownState(data)
static func create_town_state(data: Dictionary) -> Variant:
	push_error("TODO: Town.create_town_state")
	return null

## JS: isTownOpen(state, data, minute = state.time.minute)
static func is_town_open(state: Dictionary, data: Dictionary, minute = null) -> Variant:
	push_error("TODO: Town.is_town_open")
	return null

## JS: grainPrice(state, data, item, minute = state.time.minute)
static func grain_price(state: Dictionary, data: Dictionary, item, minute = null) -> Variant:
	push_error("TODO: Town.grain_price")
	return null

## JS: sellGrain(state, data, farm, item, qty)
static func sell_grain(state: Dictionary, data: Dictionary, farm, item, qty) -> Variant:
	push_error("TODO: Town.sell_grain")
	return null

## JS: townMidnight(state, data)
static func town_midnight(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Town.town_midnight")
	return null

## JS: dairyPrice(state, data)
static func dairy_price(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Town.dairy_price")
	return null

## JS: dairyTruck(state, data, events)
static func dairy_truck(state: Dictionary, data: Dictionary, events) -> Variant:
	push_error("TODO: Town.dairy_truck")
	return null
