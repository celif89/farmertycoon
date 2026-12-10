class_name Work
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/farming/work.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: createWorkState()
static func create_work_state() -> Variant:
	push_error("TODO: Work.create_work_state")
	return null

## JS: machineTool(data, action, bed)
static func machine_tool(data: Dictionary, action, bed) -> Variant:
	push_error("TODO: Work.machine_tool")
	return null

## JS: workDuration(state, data, farm, action, method, target)
static func work_duration(state: Dictionary, data: Dictionary, farm, action, method, target) -> Variant:
	push_error("TODO: Work.work_duration")
	return null

## JS: bedTask(farm, bedId)
static func bed_task(farm, bed_id) -> Variant:
	push_error("TODO: Work.bed_task")
	return null

## JS: checkBedAction(state, data, bed, action, { crop } = {})
static func check_bed_action(state: Dictionary, data: Dictionary, bed, action, opts: Dictionary = {}) -> Variant:
	push_error("TODO: Work.check_bed_action")
	return null

## JS: workersNow(state, data, farm)
static func workers_now(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Work.workers_now")
	return null

## JS: workMinute(state, data, farm, events)
static func work_minute(state: Dictionary, data: Dictionary, farm, events) -> Variant:
	push_error("TODO: Work.work_minute")
	return null

## JS: finishTask(state, data, farm, t, w, events)
static func finish_task(state: Dictionary, data: Dictionary, farm, t, w, events) -> Variant:
	push_error("TODO: Work.finish_task")
	return null

## JS: enqueueTask(state, data, farm, { action, method, bedId = null, plotId = null, crop = null, fert = null, targetFarmId = null, area = 0, bed = null, service = null, paid = 0 })
static func enqueue_task(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	push_error("TODO: Work.enqueue_task")
	return null

## JS: driveSpeed(data, farm)
static func drive_speed(data: Dictionary, farm) -> Variant:
	push_error("TODO: Work.drive_speed")
	return null

## JS: tractorAt(state, data, farm)
static func tractor_at(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Work.tractor_at")
	return null

## JS: driveRoute(state, data, farm, t, from = t.from)
static func drive_route(state: Dictionary, data: Dictionary, farm, t, from = null) -> Variant:
	push_error("TODO: Work.drive_route")
	return null
