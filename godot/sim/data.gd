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
	"processing", "agromax", "potega", # etap 7 (tylko Godot)
]

static var _game_data: Dictionary = {}
static var _full_data: Dictionary = {}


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


## Dane gry w Godocie: wspólne z wersją JS + warsztaty i wyroby z processing.json (etap 7.1). Włącza je Simulation.enable_region,
## więc test zgodności i raport balansu (bez regionu) widzą tylko dane wspólne.
static func full_data() -> Dictionary:
	if _full_data.is_empty():
		_full_data = extend(game_data())
		_full_data.make_read_only()
	return _full_data


## Płytka kopia danych z dołożonymi warsztatami. Oryginał zostaje bez zmian.
static func extend(data: Dictionary) -> Dictionary:
	var P: Dictionary = data.processing
	var d := data.duplicate()
	d["items"] = J.merged(data.items, P.items)
	d["buildings"] = J.merged(data.buildings, P.buildings)
	var trade: Dictionary = data.balance.trade.duplicate()
	var cats: Array = trade.categories.duplicate()
	cats.insert(1, P.category)
	trade["categories"] = cats
	d["balance"] = J.merged(data.balance, {"trade": trade})
	var auto: Dictionary = data.automation.duplicate()
	auto["devices"] = J.merged(auto.devices, P.devices)
	auto["places"] = J.merged(auto.places, {"workshop": P.place})
	auto["routine"] = J.merged(auto.routine, {"commands": auto.routine.commands + P.routineCommands + data.agromax.routineCommands})
	d["automation"] = auto
	var prog: Dictionary = data.progression.duplicate()
	var unlocks: Dictionary = prog.unlocks.duplicate()
	for level in P.unlockLevels:
		unlocks[level] = unlocks.get(level, []) + P.unlockLevels[level]
	prog["unlocks"] = unlocks
	prog["unlockNames"] = J.merged(prog.unlockNames, P.unlockNames)
	prog["firsts"] = J.merged(prog.firsts, P.firsts)
	d["progression"] = prog
	var branches: Array = []
	for br in data.development.branches:
		var rungs: Array = []
		for r in br.rungs:
			var more := {}
			if P.unlockRungs.has(r.id):
				more["unlocks"] = r.unlocks + P.unlockRungs[r.id]
			if P.rungDesc.has(r.id):
				more["desc"] = P.rungDesc[r.id]
			rungs.append(r if more.is_empty() else J.merged(r, more))
		branches.append(J.merged(br, {"rungs": rungs}))
	d["development"] = J.merged(data.development, {"branches": branches})
	var fin: Dictionary = data.stats.financeCategories
	d["stats"] = J.merged(data.stats, {"financeCategories": J.merged(fin, {"income": J.merged(fin.income, P.income)})})
	return d


## Głęboka kopia danych – przydatne w testach, gdy chcemy coś podmienić.
static func clone_data(data: Dictionary = {}) -> Dictionary:
	var src := data if not data.is_empty() else game_data()
	return src.duplicate(true)
