extends RefCounted
## Ustawienia interfejsu zapisywane w user://ui.json (odpowiednik localStorage `kokoszkowo.*` z wersji przeglądarkowej):
## gęstość okien, wielkość interfejsu, jakość grafiki, układ okien, zwinięty panel „Na dziś”, postęp scenariuszy,
## opisy zapisów w slotach. To tylko wygoda gracza – brak pliku = ustawienia domyślne.
## Użycie: const UISettings := preload("res://ui/settings.gd");  UISettings.get_value("density", "compact")

const PATH := "user://ui.json"

static var _data: Dictionary = {}
static var _loaded := false
## Ścieżka do testów (żeby testy nie psuły ustawień gracza).
static var path := PATH


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {}
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var v: Variant = JSON.parse_string(f.get_as_text())
	if v is Dictionary:
		_data = v


static func get_value(key: String, default: Variant = null) -> Variant:
	_ensure()
	return _data.get(key, default)


static func set_value(key: String, value: Variant) -> void:
	_ensure()
	if value == null:
		_data.erase(key)
	else:
		_data[key] = value
	save()


static func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_data, "\t"))


## Do testów: inny plik i świeży stan.
static func use_path(p: String) -> void:
	path = p
	_loaded = false
	_data = {}


# ---------- postęp scenariuszy: { [id]: { stars, wins, tries } } ----------

static func scenario_progress() -> Dictionary:
	var p: Variant = get_value("scenarios", {})
	return (p as Dictionary).duplicate(true) if p is Dictionary else {}


static func save_scenario_progress(p: Dictionary) -> void:
	set_value("scenarios", p)
