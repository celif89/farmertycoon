class_name Automation
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/automation.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: deviceDef(data, id)
static func device_def(data: Dictionary, id) -> Variant:
	push_error("TODO: Automation.device_def")
	return null

## JS: placeKind(data, place)
static func place_kind(data: Dictionary, place) -> Variant:
	push_error("TODO: Automation.place_kind")
	return null

## JS: devicesFor(data, kind)
static func devices_for(data: Dictionary, kind) -> Variant:
	push_error("TODO: Automation.devices_for")
	return null

## JS: devicesOf(farm, place)
static func devices_of(farm, place) -> Variant:
	push_error("TODO: Automation.devices_of")
	return null

## JS: hasDevice(farm, place, id)
static func has_device(farm, place, id) -> Variant:
	push_error("TODO: Automation.has_device")
	return null

## JS: autoFactor(data, auto, key)
static func auto_factor(data: Dictionary, auto, key) -> Variant:
	push_error("TODO: Automation.auto_factor")
	return null

## JS: autoMoisture(data, auto)
static func auto_moisture(data: Dictionary, auto) -> Variant:
	push_error("TODO: Automation.auto_moisture")
	return null

## JS: deviceFor(data, farm, place, task)
static func device_for(data: Dictionary, farm, place, task) -> Variant:
	push_error("TODO: Automation.device_for")
	return null

## JS: workPlaces(data, farm)
static func work_places(data: Dictionary, farm) -> Variant:
	push_error("TODO: Automation.work_places")
	return null

## JS: findWorkPlace(data, farm, id)
static func find_work_place(data: Dictionary, farm, id) -> Variant:
	push_error("TODO: Automation.find_work_place")
	return null

## JS: automationHourly(state, data, farm)
static func automation_hourly(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Automation.automation_hourly")
	return null

## JS: automationMidnight(state, data, farm, events)
static func automation_midnight(state: Dictionary, data: Dictionary, farm, events) -> Variant:
	push_error("TODO: Automation.automation_midnight")
	return null

## JS: fillDays(data, b)
static func fill_days(data: Dictionary, b) -> Variant:
	push_error("TODO: Automation.fill_days")
	return null

## JS: deviceCommands(state, data, farm, mod, planFeed)
static func device_commands(state: Dictionary, data: Dictionary, farm, mod, plan_feed) -> Variant:
	push_error("TODO: Automation.device_commands")
	return null

## JS: helperCoveredPlaces(farm)
static func helper_covered_places(farm) -> Variant:
	push_error("TODO: Automation.helper_covered_places")
	return null

## JS: roundCommands(state, data, farm, planFeed, { skip = helperCoveredPlaces(farm) } = {})
static func round_commands(state: Dictionary, data: Dictionary, farm, plan_feed, opts: Dictionary = {}) -> Variant:
	push_error("TODO: Automation.round_commands")
	return null

## JS: needsRound(state, data, farm)
static func needs_round(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Automation.needs_round")
	return null

## JS: runFarmRound(state, data, farm, apply, planFeed)
static func run_farm_round(state: Dictionary, data: Dictionary, farm, apply, plan_feed) -> Variant:
	push_error("TODO: Automation.run_farm_round")
	return null

## JS: attentionList(state, data, farm)
static func attention_list(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Automation.attention_list")
	return null

## JS: actionKind(data, cmd)
static func action_kind(data: Dictionary, cmd) -> Variant:
	push_error("TODO: Automation.action_kind")
	return null

## JS: countAction(state, data, farm, cmd)
static func count_action(state: Dictionary, data: Dictionary, farm, cmd) -> Variant:
	push_error("TODO: Automation.count_action")
	return null

## JS: routineShare(farm, fromDay = -Infinity, toDay = Infinity)
static func routine_share(farm, from_day = null, to_day = null) -> Variant:
	push_error("TODO: Automation.routine_share")
	return null

## JS: export const automationHandlers = { buyDevice }
static func handlers() -> Dictionary:
	return {}
