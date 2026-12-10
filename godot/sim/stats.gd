class_name Stats
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/stats.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: createStatsState()
static func create_stats_state() -> Variant:
	push_error("TODO: Stats.create_stats_state")
	return null

## JS: recordStat(state, data, farm, id, amount = 1)
static func record_stat(state: Dictionary, data: Dictionary, farm, id, amount = 1.0) -> Variant:
	push_error("TODO: Stats.record_stat")
	return null

## JS: recordBest(state, data, farm, id, value, label = '')
static func record_best(state: Dictionary, data: Dictionary, farm, id, value, label = "") -> Variant:
	push_error("TODO: Stats.record_best")
	return null

## JS: registerAnimal(state, data, farm, a)
static func register_animal(state: Dictionary, data: Dictionary, farm, a) -> Variant:
	push_error("TODO: Stats.register_animal")
	return null

## JS: updateAnimalCard(state, farm, a)
static func update_animal_card(state: Dictionary, farm, a) -> Variant:
	push_error("TODO: Stats.update_animal_card")
	return null

## JS: animalLaidEgg(state, data, farm, hen)
static func animal_laid_egg(state: Dictionary, data: Dictionary, farm, hen) -> Variant:
	push_error("TODO: Stats.animal_laid_egg")
	return null

## JS: animalOffspring(state, farm, parentId)
static func animal_offspring(state: Dictionary, farm, parent_id) -> Variant:
	push_error("TODO: Stats.animal_offspring")
	return null

## JS: animalAward(state, data, farm, animalId, text)
static func animal_award(state: Dictionary, data: Dictionary, farm, animal_id, text) -> Variant:
	push_error("TODO: Stats.animal_award")
	return null

## JS: animalGone(state, data, farm, a, reason, price = 0)
static func animal_gone(state: Dictionary, data: Dictionary, farm, a, reason, price = 0.0) -> Variant:
	push_error("TODO: Stats.animal_gone")
	return null

## JS: dailySnapshot(state, data, farm, { wealth, rank })
static func daily_snapshot(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	push_error("TODO: Stats.daily_snapshot")
	return null

## JS: categoryRevealed(state, data, categoryId)
static func category_revealed(state: Dictionary, data: Dictionary, category_id) -> Variant:
	push_error("TODO: Stats.category_revealed")
	return null
