class_name SimState
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/state.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

const SAVE_VERSION = null # TODO: export const SAVE_VERSION

## JS: nextId(state, prefix)
static func next_id(state: Dictionary, prefix) -> Variant:
	push_error("TODO: SimState.next_id")
	return null

## JS: findFarm(state, farmId)
static func find_farm(state: Dictionary, farm_id) -> Variant:
	push_error("TODO: SimState.find_farm")
	return null

## JS: playerFarm(state)
static func player_farm(state: Dictionary) -> Variant:
	push_error("TODO: SimState.player_farm")
	return null

## JS: findCoop(farm, coopId)
static func find_coop(farm, coop_id) -> Variant:
	push_error("TODO: SimState.find_coop")
	return null

## JS: locateCoop(state, coopId)
static func locate_coop(state: Dictionary, coop_id) -> Variant:
	push_error("TODO: SimState.locate_coop")
	return null

## JS: findAnimal(farm, animalId)
static func find_animal(farm, animal_id) -> Variant:
	push_error("TODO: SimState.find_animal")
	return null

## JS: coopAnimals(farm, coopId)
static func coop_animals(farm, coop_id) -> Variant:
	push_error("TODO: SimState.coop_animals")
	return null

## JS: adultHens(farm, coopId)
static func adult_hens(farm, coop_id) -> Variant:
	push_error("TODO: SimState.adult_hens")
	return null

## JS: coopLevelDef(data, coop)
static func coop_level_def(data: Dictionary, coop) -> Variant:
	push_error("TODO: SimState.coop_level_def")
	return null

## JS: coopOccupancy(farm, coopId)
static func coop_occupancy(farm, coop_id) -> Variant:
	push_error("TODO: SimState.coop_occupancy")
	return null

## JS: coopHasRoom(farm, coop, data)
static func coop_has_room(farm, coop, data: Dictionary) -> Variant:
	push_error("TODO: SimState.coop_has_room")
	return null

## JS: totalCapacity(farm, data)
static func total_capacity(farm, data: Dictionary) -> Variant:
	push_error("TODO: SimState.total_capacity")
	return null

## JS: roostersIn(farm, coopId)
static func roosters_in(farm, coop_id) -> Variant:
	push_error("TODO: SimState.roosters_in")
	return null

## JS: createAnimal(state, data, farm, coopId, { sex = 'hen', stage = 'adult', ageDays = data.balance.hens.boughtAgeDays, motherId = null, fatherId = null, breed = null, origin = 'shop' } = {})
static func create_animal(state: Dictionary, data: Dictionary, farm, coop_id, opts: Dictionary = {}) -> Variant:
	push_error("TODO: SimState.create_animal")
	return null

## JS: countLoss(farm, reason)
static func count_loss(farm, reason) -> Variant:
	push_error("TODO: SimState.count_loss")
	return null

## JS: removeAnimal(state, data, farm, animal, reason, price = 0)
static func remove_animal(state: Dictionary, data: Dictionary, farm, animal, reason, price = 0.0) -> Variant:
	push_error("TODO: SimState.remove_animal")
	return null

## JS: growUpChick(state, data, farm, chick)
static func grow_up_chick(state: Dictionary, data: Dictionary, farm, chick) -> Variant:
	push_error("TODO: SimState.grow_up_chick")
	return null

## JS: createCoop(state, plotId, x, z, rot = 0, level = 1)
static func create_coop(state: Dictionary, plot_id, x, z, rot = 0.0, level = 1.0) -> Variant:
	push_error("TODO: SimState.create_coop")
	return null

## JS: emptyInventory()
static func empty_inventory() -> Variant:
	push_error("TODO: SimState.empty_inventory")
	return null

## JS: farmingFields()
static func farming_fields() -> Variant:
	push_error("TODO: SimState.farming_fields")
	return null

## JS: stage5FarmFields()
static func stage5_farm_fields() -> Variant:
	push_error("TODO: SimState.stage5_farm_fields")
	return null

## JS: stage51FarmFields()
static func stage51_farm_fields() -> Variant:
	push_error("TODO: SimState.stage51_farm_fields")
	return null

## JS: stage51StateFields()
static func stage51_state_fields() -> Variant:
	push_error("TODO: SimState.stage51_state_fields")
	return null

## JS: stage5StateFields()
static func stage5_state_fields() -> Variant:
	push_error("TODO: SimState.stage5_state_fields")
	return null

## JS: createFarm(state, data, { id, name, owner, ownerShort, ownerType, profile = null, color, plotId, cash, feed = 3 })
static func create_farm(state: Dictionary, data: Dictionary, opts: Dictionary) -> Variant:
	push_error("TODO: SimState.create_farm")
	return null

## JS: scheduleLayTime(state, data, hen, season)
static func schedule_lay_time(state: Dictionary, data: Dictionary, hen, season) -> Variant:
	push_error("TODO: SimState.schedule_lay_time")
	return null

## JS: createNewGame(data, options = {})
static func create_new_game(data: Dictionary, options = {}) -> Variant:
	push_error("TODO: SimState.create_new_game")
	return null
