class_name Holding
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/holding.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: holdingSpecies(entry)
static func holding_species(entry) -> Variant:
	push_error("TODO: Holding.holding_species")
	return null

## JS: holdingPrice(state, data, farm, entry)
static func holding_price(state: Dictionary, data: Dictionary, farm, entry) -> Variant:
	push_error("TODO: Holding.holding_price")
	return null

## JS: export const holdingHandlers = { holdingSell, holdingPlace, setBreeding }
static func handlers() -> Dictionary:
	return {}
