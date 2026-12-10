class_name Orchard
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/branches/orchard.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: treeKind(data, kind)
static func tree_kind(data: Dictionary, kind) -> Variant:
	push_error("TODO: Orchard.tree_kind")
	return null

## JS: findTree(farm, id)
static func find_tree(farm, id) -> Variant:
	push_error("TODO: Orchard.find_tree")
	return null

## JS: createTree(state, data, farm, { kind, plotId, x, z, age = 0, old = false })
static func create_tree(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	push_error("TODO: Orchard.create_tree")
	return null

## JS: treePotential(data, farm, t, year)
static func tree_potential(data: Dictionary, farm, t, year) -> Variant:
	push_error("TODO: Orchard.tree_potential")
	return null

## JS: isBlooming(data, t, season)
static func is_blooming(data: Dictionary, t, season) -> Variant:
	push_error("TODO: Orchard.is_blooming")
	return null

## JS: isRipe(t)
static func is_ripe(t) -> Variant:
	push_error("TODO: Orchard.is_ripe")
	return null

## JS: orchardMidnight(state, data, farm, events)
static func orchard_midnight(state: Dictionary, data: Dictionary, farm, events) -> Variant:
	push_error("TODO: Orchard.orchard_midnight")
	return null

## JS: blossomFrost(state, data, farm, loss)
static func blossom_frost(state: Dictionary, data: Dictionary, farm, loss) -> Variant:
	push_error("TODO: Orchard.blossom_frost")
	return null

## JS: pickFruit(state, data, farm, trees)
static func pick_fruit(state: Dictionary, data: Dictionary, farm, trees) -> Variant:
	push_error("TODO: Orchard.pick_fruit")
	return null
