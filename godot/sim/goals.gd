class_name Goals
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/goals.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: goalList(data, farm)
static func goal_list(data: Dictionary, farm) -> Variant:
	push_error("TODO: Goals.goal_list")
	return null

## JS: currentGoal(farm, data)
static func current_goal(farm, data: Dictionary) -> Variant:
	push_error("TODO: Goals.current_goal")
	return null

## JS: goalValue(state, data, farm, goal)
static func goal_value(state: Dictionary, data: Dictionary, farm, goal) -> Variant:
	push_error("TODO: Goals.goal_value")
	return null

## JS: goalProgress(state, data, farm, goal = currentGoal(farm, data))
static func goal_progress(state: Dictionary, data: Dictionary, farm, goal = null) -> Variant:
	push_error("TODO: Goals.goal_progress")
	return null

## JS: updateGoals(state, data)
static func update_goals(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Goals.update_goals")
	return null
