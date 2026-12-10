class_name Scenarios
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/scenarios.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: scenarioDef(data, id)
static func scenario_def(data: Dictionary, id) -> Variant:
	push_error("TODO: Scenarios.scenario_def")
	return null

## JS: applyScenarioWorld(data, world, def)
static func apply_scenario_world(data: Dictionary, world, def) -> Variant:
	push_error("TODO: Scenarios.apply_scenario_world")
	return null

## JS: createScenarioState(state, data, id, farm)
static func create_scenario_state(state: Dictionary, data: Dictionary, id, farm) -> Variant:
	push_error("TODO: Scenarios.create_scenario_state")
	return null

## JS: scenarioForbidsBranch(state, data, branchId)
static func scenario_forbids_branch(state: Dictionary, data: Dictionary, branch_id) -> Variant:
	push_error("TODO: Scenarios.scenario_forbids_branch")
	return null

## JS: debtDue(state, data)
static func debt_due(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Scenarios.debt_due")
	return null

## JS: nextInstallment(state, data)
static func next_installment(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Scenarios.next_installment")
	return null

## JS: payDebt(state, data, farm, amount)
static func pay_debt(state: Dictionary, data: Dictionary, farm, amount) -> Variant:
	push_error("TODO: Scenarios.pay_debt")
	return null

## JS: debtReserve(state, data, farm)
static func debt_reserve(state: Dictionary, data: Dictionary, farm) -> Variant:
	push_error("TODO: Scenarios.debt_reserve")
	return null

## JS: scenarioGoalValue(state, data, farm, goal)
static func scenario_goal_value(state: Dictionary, data: Dictionary, farm, goal) -> Variant:
	push_error("TODO: Scenarios.scenario_goal_value")
	return null

## JS: scenarioTick(state, data, events)
static func scenario_tick(state: Dictionary, data: Dictionary, events) -> Variant:
	push_error("TODO: Scenarios.scenario_tick")
	return null

## JS: forceScenarioEnd(state, data, result)
static func force_scenario_end(state: Dictionary, data: Dictionary, result) -> Variant:
	push_error("TODO: Scenarios.force_scenario_end")
	return null

## JS: scenarioStatus(state, data)
static func scenario_status(state: Dictionary, data: Dictionary) -> Variant:
	push_error("TODO: Scenarios.scenario_status")
	return null

## JS: unlockedScenarios(data, progress = {})
static func unlocked_scenarios(data: Dictionary, progress = {}) -> Variant:
	push_error("TODO: Scenarios.unlocked_scenarios")
	return null
