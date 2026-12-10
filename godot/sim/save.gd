class_name SaveGame
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/save.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: serializeSave(state, extra = {})
static func serialize_save(state: Dictionary, extra = {}) -> Variant:
	push_error("TODO: SaveGame.serialize_save")
	return null

## JS: deserializeSave(text, data)
static func deserialize_save(text, data: Dictionary) -> Variant:
	push_error("TODO: SaveGame.deserialize_save")
	return null

## JS: migrateV1toV2(save, data)
static func migrate_v1to_v2(save, data: Dictionary) -> Variant:
	push_error("TODO: SaveGame.migrate_v1to_v2")
	return null

## JS: migrateV2toV3(save, data)
static func migrate_v2to_v3(save, data: Dictionary) -> Variant:
	push_error("TODO: SaveGame.migrate_v2to_v3")
	return null

## JS: migrateV3toV4(save, data)
static func migrate_v3to_v4(save, data: Dictionary) -> Variant:
	push_error("TODO: SaveGame.migrate_v3to_v4")
	return null

## JS: migrateV4toV5(save)
static func migrate_v4to_v5(save) -> Variant:
	push_error("TODO: SaveGame.migrate_v4to_v5")
	return null

## JS: migrateV5toV6(save, data)
static func migrate_v5to_v6(save, data: Dictionary) -> Variant:
	push_error("TODO: SaveGame.migrate_v5to_v6")
	return null

## JS: migrateV6toV7(save)
static func migrate_v6to_v7(save) -> Variant:
	push_error("TODO: SaveGame.migrate_v6to_v7")
	return null

## JS: migrateV7toV8(save, data)
static func migrate_v7to_v8(save, data: Dictionary) -> Variant:
	push_error("TODO: SaveGame.migrate_v7to_v8")
	return null
