class_name Fields
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/farming/fields.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: cropDef(data, cropId)
static func crop_def(data: Dictionary, crop_id) -> Variant:
	push_error("TODO: Fields.crop_def")
	return null

## JS: bedSize(data, bed)
static func bed_size(data: Dictionary, bed) -> Variant:
	push_error("TODO: Fields.bed_size")
	return null

## JS: bedAreaFactor(data, bed)
static func bed_area_factor(data: Dictionary, bed) -> Variant:
	push_error("TODO: Fields.bed_area_factor")
	return null

## JS: seedCostFor(data, bed, cropId)
static func seed_cost_for(data: Dictionary, bed, crop_id) -> Variant:
	push_error("TODO: Fields.seed_cost_for")
	return null

## JS: bedBlooming(data, bed)
static func bed_blooming(data: Dictionary, bed) -> Variant:
	push_error("TODO: Fields.bed_blooming")
	return null

## JS: createBed(state, data, plotId, x, z, opts = {})
static func create_bed(state: Dictionary, data: Dictionary, plot_id, x, z, opts = {}) -> Variant:
	push_error("TODO: Fields.create_bed")
	return null

## JS: findBed(farm, bedId)
static func find_bed(farm, bed_id) -> Variant:
	push_error("TODO: Fields.find_bed")
	return null

## JS: bedPhase(data, bed)
static func bed_phase(data: Dictionary, bed) -> Variant:
	push_error("TODO: Fields.bed_phase")
	return null

## JS: isReady(bed)
static func is_ready(bed) -> Variant:
	push_error("TODO: Fields.is_ready")
	return null

## JS: canWorkFields(state, data, minute = state.time.minute)
static func can_work_fields(state: Dictionary, data: Dictionary, minute = null) -> Variant:
	push_error("TODO: Fields.can_work_fields")
	return null

## JS: canSow(state, data, cropId, minute = state.time.minute, bed = null)
static func can_sow(state: Dictionary, data: Dictionary, crop_id, minute = null, bed = null) -> Variant:
	push_error("TODO: Fields.can_sow")
	return null

## JS: canWorkBed(state, data, bed, minute = state.time.minute)
static func can_work_bed(state: Dictionary, data: Dictionary, bed, minute = null) -> Variant:
	push_error("TODO: Fields.can_work_bed")
	return null

## JS: estimateReadyDay(state, data, cropId, fromDay = dayOf(state.time.minute, data), growth = 0)
static func estimate_ready_day(state: Dictionary, data: Dictionary, crop_id, from_day = null, growth = 0.0) -> Variant:
	push_error("TODO: Fields.estimate_ready_day")
	return null

## JS: bedsMidnight(state, data, farm, yesterday, events)
static func beds_midnight(state: Dictionary, data: Dictionary, farm, yesterday, events) -> Variant:
	push_error("TODO: Fields.beds_midnight")
	return null

## JS: damageBeds(state, data, farm, range, filter, paramName = null)
static func damage_beds(state: Dictionary, data: Dictionary, farm, range_v, filter, param_name = null) -> Variant:
	push_error("TODO: Fields.damage_beds")
	return null

## JS: expectedYield(state, data, farm, bed)
static func expected_yield(state: Dictionary, data: Dictionary, farm, bed) -> Variant:
	push_error("TODO: Fields.expected_yield")
	return null

## JS: harvestBed(state, data, farm, bed)
static func harvest_bed(state: Dictionary, data: Dictionary, farm, bed) -> Variant:
	push_error("TODO: Fields.harvest_bed")
	return null

## JS: plowBed(bed)
static func plow_bed(bed) -> Variant:
	push_error("TODO: Fields.plow_bed")
	return null

## JS: sowBed(state, data, bed, cropId)
static func sow_bed(state: Dictionary, data: Dictionary, bed, crop_id) -> Variant:
	push_error("TODO: Fields.sow_bed")
	return null

## JS: fertilizeBed(state, data, bed, kind)
static func fertilize_bed(state: Dictionary, data: Dictionary, bed, kind) -> Variant:
	push_error("TODO: Fields.fertilize_bed")
	return null

## JS: weedBed(bed)
static func weed_bed(bed) -> Variant:
	push_error("TODO: Fields.weed_bed")
	return null

## JS: meadowArea(state, data, farm, plotId)
static func meadow_area(state: Dictionary, data: Dictionary, farm, plot_id) -> Variant:
	push_error("TODO: Fields.meadow_area")
	return null

## JS: findMeadow(farm, plotId)
static func find_meadow(farm, plot_id) -> Variant:
	push_error("TODO: Fields.find_meadow")
	return null

## JS: pastureAvailable(state, data, farm)
static func pasture_available(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Fields.pasture_available")
	return null

## JS: meadowsMidnight(state, data, farm)
static func meadows_midnight(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Fields.meadows_midnight")
	return null

## JS: grazeMeadows(state, data, farm, cows)
static func graze_meadows(state: Dictionary, data: Dictionary, farm, cows) -> Variant:
	push_error("TODO: Fields.graze_meadows")
	return null

## JS: mowYield(state, data, farm, meadow)
static func mow_yield(state: Dictionary, data: Dictionary, farm, meadow) -> Variant:
	push_error("TODO: Fields.mow_yield")
	return null

## JS: canMow(state, data, farm, meadow)
static func can_mow(state: Dictionary, data: Dictionary, farm, meadow) -> Variant:
	push_error("TODO: Fields.can_mow")
	return null

## JS: bedLayout(state, data, farm, plotId, canPlaceFn)
static func bed_layout(state: Dictionary, data: Dictionary, farm, plot_id, can_place_fn) -> Variant:
	push_error("TODO: Fields.bed_layout")
	return null
