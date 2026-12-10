class_name Herd
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/farming/herd.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: herdMeadow(farm)
static func herd_meadow(farm) -> Variant:
	push_error("TODO: Herd.herd_meadow")
	return null

## JS: herdHours(state, data, minute = state.time.minute)
static func herd_hours(state: Dictionary, data: Dictionary, minute = null) -> Variant:
	push_error("TODO: Herd.herd_hours")
	return null

## JS: wantedPlace(state, data, farm, a, { tripHours = 0, motherPlace = null } = {})
static func wanted_place(state: Dictionary, data: Dictionary, farm, a, opts: Dictionary = {}) -> Variant:
	push_error("TODO: Herd.wanted_place")
	return null

## JS: tripMinutes(state, data, farm, a, from, to, meadow, slot)
static func trip_minutes(state: Dictionary, data: Dictionary, farm, a, from, to, meadow, slot) -> Variant:
	push_error("TODO: Herd.trip_minutes")
	return null

## JS: resetPlace(a)
static func reset_place(a) -> Variant:
	push_error("TODO: Herd.reset_place")
	return null

## JS: herdMinute(state, data, farm, events)
static func herd_minute(state: Dictionary, data: Dictionary, farm, events) -> Variant:
	push_error("TODO: Herd.herd_minute")
	return null

## JS: herdCounts(farm, buildingId)
static func herd_counts(farm, building_id) -> Variant:
	push_error("TODO: Herd.herd_counts")
	return null
