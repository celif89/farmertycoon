class_name BranchEvents
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/events/branches.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

const BRANCH_EVENTS = null # TODO: export const BRANCH_EVENTS

## JS: branchRequirement(state, data, def, farm)
static func branch_requirement(state: Dictionary, data: Dictionary, def, farm) -> Variant:
	push_error("TODO: BranchEvents.branch_requirement")
	return null

## JS: branchChance(state, data, defId, farm, c)
static func branch_chance(state: Dictionary, data: Dictionary, def_id, farm, c) -> Variant:
	push_error("TODO: BranchEvents.branch_chance")
	return null

## JS: fireBranch(state, data, item, events, ctx)
static func fire_branch(state: Dictionary, data: Dictionary, item, events, ctx) -> Variant:
	push_error("TODO: BranchEvents.fire_branch")
	return null

## JS: branchMinute(state, data, act, events, log)
static func branch_minute(state: Dictionary, data: Dictionary, act, events, log) -> Variant:
	push_error("TODO: BranchEvents.branch_minute")
	return null

## JS: expireBranch(state, data, act, events, farm)
static func expire_branch(state: Dictionary, data: Dictionary, act, events, farm) -> Variant:
	push_error("TODO: BranchEvents.expire_branch")
	return null

## JS: resolveBranch(state, data, farm, act, choice, events)
static func resolve_branch(state: Dictionary, data: Dictionary, farm, act, choice, events) -> Variant:
	push_error("TODO: BranchEvents.resolve_branch")
	return null
