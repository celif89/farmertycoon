class_name NavRoutes
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/nav/routes.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: profile(data, mode)
static func profile(data: Dictionary, mode) -> Variant:
	push_error("TODO: NavRoutes.profile")
	return null

## JS: planRoute(state, data, fromIn, toIn, { mode = 'vehicle', ignore = [] } = {})
static func plan_route(state: Dictionary, data: Dictionary, from_in, to_in, opts: Dictionary = {}) -> Variant:
	push_error("TODO: NavRoutes.plan_route")
	return null

## JS: measuredRoute(state, data, from, to, opts)
static func measured_route(state: Dictionary, data: Dictionary, from, to, opts) -> Variant:
	push_error("TODO: NavRoutes.measured_route")
	return null

## JS: routeMinutes(m, speed)
static func route_minutes(m, speed) -> Variant:
	push_error("TODO: NavRoutes.route_minutes")
	return null

## JS: locate(data, p)
static func locate(data: Dictionary, p) -> Variant:
	push_error("TODO: NavRoutes.locate")
	return null
