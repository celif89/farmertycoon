class_name Storage
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/farming/storage.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

const STORE_ITEMS = null # TODO: export const STORE_ITEMS

## JS: storeGroupOf(data, item)
static func store_group_of(data: Dictionary, item) -> Variant:
	push_error("TODO: Storage.store_group_of")
	return null

## JS: unitSize(data, item)
static func unit_size(data: Dictionary, item) -> Variant:
	push_error("TODO: Storage.unit_size")
	return null

## JS: storeCapacity(data, farm, group)
static func store_capacity(data: Dictionary, farm, group) -> Variant:
	push_error("TODO: Storage.store_capacity")
	return null

## JS: storeUsed(data, farm, group)
static func store_used(data: Dictionary, farm, group) -> Variant:
	push_error("TODO: Storage.store_used")
	return null

## JS: storeRoom(data, farm, item)
static func store_room(data: Dictionary, farm, item) -> Variant:
	push_error("TODO: Storage.store_room")
	return null

## JS: hasBuilding(farm, type)
static func has_building(farm, type) -> Variant:
	push_error("TODO: Storage.has_building")
	return null

## JS: quickSalePrice(state, data, item)
static func quick_sale_price(state: Dictionary, data: Dictionary, item) -> Variant:
	push_error("TODO: Storage.quick_sale_price")
	return null

## JS: addPumpkins(farm, weights)
static func add_pumpkins(farm, weights) -> Variant:
	push_error("TODO: Storage.add_pumpkins")
	return null

## JS: takePumpkins(farm, n)
static func take_pumpkins(farm, n) -> Variant:
	push_error("TODO: Storage.take_pumpkins")
	return null

## JS: takeItem(farm, item, qty)
static func take_item(farm, item, qty) -> Variant:
	push_error("TODO: Storage.take_item")
	return null

## JS: storeHarvest(state, data, farm, item, qty, extra = {})
static func store_harvest(state: Dictionary, data: Dictionary, farm, item, qty, extra = {}) -> Variant:
	push_error("TODO: Storage.store_harvest")
	return null

## JS: storageMidnight(state, data, farm, { rainy })
static func storage_midnight(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	push_error("TODO: Storage.storage_midnight")
	return null

## JS: millableBags(data, farm)
static func millable_bags(data: Dictionary, farm) -> Variant:
	push_error("TODO: Storage.millable_bags")
	return null
