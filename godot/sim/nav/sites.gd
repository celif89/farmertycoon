class_name NavSites
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/nav/sites.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

const WORK_ROW = null # TODO: export const WORK_ROW

## JS: buildingLevel(data, b)
static func building_level(data: Dictionary, b) -> Variant:
	push_error("TODO: NavSites.building_level")
	return null

## JS: shedSite(data, b)
static func shed_site(data: Dictionary, b) -> Variant:
	push_error("TODO: NavSites.shed_site")
	return null

## JS: gateSide(plot)
static func gate_side(plot) -> Variant:
	push_error("TODO: NavSites.gate_side")
	return null

## JS: plotGate(data, plotId)
static func plot_gate(data: Dictionary, plot_id) -> Variant:
	push_error("TODO: NavSites.plot_gate")
	return null

## JS: plotFence(data, plotId)
static func plot_fence(data: Dictionary, plot_id) -> Variant:
	push_error("TODO: NavSites.plot_fence")
	return null

## JS: freeSpotNearGate(state, data, plotId, clearance = 1.6, prefer = { x: 4.5, along: 4 })
static func free_spot_near_gate(state: Dictionary, data: Dictionary, plot_id, clearance = 1.6, prefer = null) -> Variant:
	push_error("TODO: NavSites.free_spot_near_gate")
	return null

## JS: parkSpot(state, data, farm)
static func park_spot(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: NavSites.park_spot")
	return null

## JS: workArea(data, owner, task)
static func work_area(data: Dictionary, owner, task) -> Variant:
	push_error("TODO: NavSites.work_area")
	return null

## JS: serpentinePath(area)
static func serpentine_path(area) -> Variant:
	push_error("TODO: NavSites.serpentine_path")
	return null

## JS: meadowSpot(data, plotId, i = 0, n = 1)
static func meadow_spot(data: Dictionary, plot_id, i = 0.0, n = 1.0) -> Variant:
	push_error("TODO: NavSites.meadow_spot")
	return null
