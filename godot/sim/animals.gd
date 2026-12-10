class_name Animals
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/animals.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: isHenSad(animal, data)
static func is_hen_sad(animal, data: Dictionary) -> Variant:
	push_error("TODO: Animals.is_hen_sad")
	return null

## JS: isCoopSick(coop, minute)
static func is_coop_sick(coop, minute) -> Variant:
	push_error("TODO: Animals.is_coop_sick")
	return null

## JS: hasRooster(farm, coopId)
static func has_rooster(farm, coop_id) -> Variant:
	push_error("TODO: Animals.has_rooster")
	return null

## JS: dailyFeedNeed(data, farm, animal, season)
static func daily_feed_need(data: Dictionary, farm, animal, season) -> Variant:
	push_error("TODO: Animals.daily_feed_need")
	return null

## JS: feederCapacity(data, farm, coop)
static func feeder_capacity(data: Dictionary, farm, coop) -> Variant:
	push_error("TODO: Animals.feeder_capacity")
	return null

## JS: ageLayFactor(data, animal)
static func age_lay_factor(data: Dictionary, animal) -> Variant:
	push_error("TODO: Animals.age_lay_factor")
	return null

## JS: isOld(data, animal)
static func is_old(data: Dictionary, animal) -> Variant:
	push_error("TODO: Animals.is_old")
	return null

## JS: isCoopDirty(data, coop)
static func is_coop_dirty(data: Dictionary, coop) -> Variant:
	push_error("TODO: Animals.is_coop_dirty")
	return null

## JS: isCoopClean(data, coop)
static func is_coop_clean(data: Dictionary, coop) -> Variant:
	push_error("TODO: Animals.is_coop_clean")
	return null

## JS: layChance(state, data, farm, hen, season)
static func lay_chance(state: Dictionary, data: Dictionary, farm, hen, season) -> Variant:
	push_error("TODO: Animals.lay_chance")
	return null

## JS: farmMinute(state, data, farm, ctx, events)
static func farm_minute(state: Dictionary, data: Dictionary, farm, ctx, events) -> Variant:
	push_error("TODO: Animals.farm_minute")
	return null

## JS: hatchEggs(state, data, farm, eggs, baseRate, coopId, followMotherId, events, source = 'broody')
static func hatch_eggs(state: Dictionary, data: Dictionary, farm, eggs, base_rate, coop_id, follow_mother_id, events, source = "broody") -> Variant:
	push_error("TODO: Animals.hatch_eggs")
	return null

## JS: nurseryRoom(data, farm, coop)
static func nursery_room(data: Dictionary, farm, coop) -> Variant:
	push_error("TODO: Animals.nursery_room")
	return null

## JS: takeEggsForBrooding(coop, max, { onlyFertileIfCandled = true } = {})
static func take_eggs_for_brooding(coop, max_v, opts: Dictionary = {}) -> Variant:
	push_error("TODO: Animals.take_eggs_for_brooding")
	return null

## JS: maxBroodEggs(data, farm)
static func max_brood_eggs(data: Dictionary, farm) -> Variant:
	push_error("TODO: Animals.max_brood_eggs")
	return null

## JS: startBrood(state, data, hen, eggs)
static func start_brood(state: Dictionary, data: Dictionary, hen, eggs) -> Variant:
	push_error("TODO: Animals.start_brood")
	return null

## JS: farmMidnight(state, data, farm, ctx, events)
static func farm_midnight(state: Dictionary, data: Dictionary, farm, ctx, events) -> Variant:
	push_error("TODO: Animals.farm_midnight")
	return null
