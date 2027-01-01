class_name SimData
extends RefCounted
## Dane gry (JSON) zebrane w jednym miejscu – odpowiednik src/sim/data.js.
## Pliki leżą w godot/data/ (kopia src/data/ – jedno źródło prawdy, synchronizuje `npm run sync-data`).
## Symulacja dostaje dane jako parametr – dzięki temu testy mogą podać własne liczby.

const FILES: Array[String] = [
	"balance", "items", "animals", "buildings", "villages", "map", "progression", "skills", "difficulty", "events",
	"ai", "breeds", "orders", "stats", "crops", "weather", "livestock", "machines", "town", "development",
	"rabbits", "bees", "orchard", "starts", "worldgen", "scenarios", "automation",
	"region", "story", "bank", # etap 6 (tylko Godot)
]

static var _game_data: Dictionary = {}


## Wszystkie dane gry (wczytywane raz). Liczby są typu float – jak w JavaScripcie.
static func game_data() -> Dictionary:
	if _game_data.is_empty():
		var out := {}
		for name in FILES:
			var path := "res://data/%s.json" % name
			var f := FileAccess.open(path, FileAccess.READ)
			if f == null:
				push_error("Brak pliku danych: " + path)
				continue
			out[name] = J.parse_json(f.get_as_text())
		_game_data = out
		_game_data.make_read_only()
	return _game_data


## Głęboka kopia danych – przydatne w testach, gdy chcemy coś podmienić.
static func clone_data(data: Dictionary = {}) -> Dictionary:
	var src := data if not data.is_empty() else game_data()
	return src.duplicate(true)
