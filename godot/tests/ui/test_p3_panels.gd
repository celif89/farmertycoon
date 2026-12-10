extends TestCase
## Okna etapu 5 (część P3): króliki, pasieka, sad, stoisko, cecha działki, działka, scenariusz (cele, dług, zaufanie,
## zasady), rozmowa na początek i ekran końca. Każde okno otwierane na prawdziwym stanie gry (DebugTools.all_branches,
## starty ogrodek / swinka / pasieka, tryb scenariusza), odświeżane i z naciśniętymi głównymi przyciskami – bez błędów skryptu.
## Interfejs (UIRoot) bez widoku 3D; gra nie jest zapisywana (Game.started = false).

const P3 := preload("res://ui/panels/p3_common.gd")


## Zbiera błędy skryptów zgłaszane w trakcie testu.
class ErrCatcher extends Logger:
	var errors: Array = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		errors.append("%s @ %s:%d (%s)" % [rationale if rationale != "" else code, file.get_file(), line, function])

	func _log_message(_message: String, _error: bool) -> void:
		pass


## Udawany interfejs (UIRoot): polecenia idą do gry, komunikaty i otwierane okna są zapisywane.
## (W run_tests węzły nie dostają _ready – prawdziwy UIRoot nie zbudowałby menedżera okien.)
class FakeWindows extends RefCounted:
	var closed := 0

	func close(_replacing: bool = false) -> void:
		closed += 1

	func refresh(_force: bool = false) -> void:
		pass

	func is_open(_k: String) -> bool:
		return false


class FakeFx extends RefCounted:
	var confetti_n := 0

	func confetti(n: int = 60) -> void:
		confetti_n += n


class FakeUI extends Node:
	var windows := FakeWindows.new()
	var fx := FakeFx.new()
	var view: Node = null
	var touch := false
	var toasts: Array = []
	var errors: Array = []
	var opened: Array = []
	var started: Array = []

	func dispatch(cmd: Dictionary) -> Dictionary:
		var r: Dictionary = Game.dispatch(cmd)
		if not r.get("ok", false):
			errors.append([cmd.type, r.get("error")])
		return r

	func toast(text: String, _kind: String = "info", _ms: int = 3600, _quiet: bool = false) -> void:
		toasts.append(text)

	func open_panel(name: String, args: Dictionary = {}) -> UIPanel:
		opened.append([name, args])
		return null

	func start_new_game(opts: Dictionary) -> void:
		started.append(opts)

	func open_new_game(opts: Dictionary = {}) -> void:
		opened.append(["newgame", opts])

	func open_scenario_end() -> void:
		opened.append(["scenario_end", {}])

	func open_scenario_intro() -> void:
		opened.append(["scenario_intro", {}])


var ui: FakeUI
var catcher: ErrCatcher
var panels: Array = []


func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root


func _start(opts: Dictionary, branches: bool = false) -> void:
	if Game.data.is_empty(): # w run_tests autoload Game nie dostał jeszcze _ready
		Game.data = SimData.game_data()
	Game.new_game(opts)
	Game.started = false # testy nie zapisują gry
	Game.set_speed(0.0)
	if branches:
		DebugTools.all_branches(Game)
	DebugTools.skip_time(Game, 4 * 60)
	catcher = ErrCatcher.new()
	OS.add_logger(catcher)
	ui = FakeUI.new()
	_root().add_child(ui)


func _stop() -> void:
	OS.remove_logger(catcher)
	check(catcher.errors.is_empty(), "błędy skryptu: %s" % str(catcher.errors.slice(0, 5)))
	for p in panels:
		var p2: UIPanel = p
		if is_instance_valid(p2.body):
			p2.body.get_parent().remove_child(p2.body)
			p2.body.free()
		p2.free()
	panels.clear()
	if ui != null:
		if OS.get_environment("P3_DEBUG") != "":
			print("  polecenia z błędem: ", ui.errors, "\n  komunikaty: ", ui.toasts, "\n  okna: ", ui.opened.map(func(o: Array) -> String: return o[0]))
		_root().remove_child(ui)
		ui.free()
		ui = null
	Game.started = false


func _open(name: String, args: Dictionary = {}) -> UIPanel:
	var s: GDScript = load("res://ui/panels/%s.gd" % name)
	if not check(s != null and s.can_instantiate(), "okno %s się nie wczytuje" % name):
		return null
	var p: UIPanel = s.new()
	p.ui = ui
	p.args = args
	p.panel_name = name
	p.body = VBoxContainer.new()
	p.body.custom_minimum_size.x = 560
	_root().add_child(p.body)
	panels.append(p)
	check(p.title() != "", "%s: pusty tytuł" % name)
	p.build(p.body)
	p.on_open()
	p.refresh()
	p.refresh()
	return p


## Przycisk w oknie, którego tekst zawiera `part` (pierwszy widoczny).
func _find(node: Node, part: String) -> Button:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is CanvasItem and not (c as CanvasItem).visible:
			continue # ukryte (np. inna zakładka)
		if c is Button and (c as Button).text.contains(part):
			return c
		var r := _find(c, part)
		if r != null:
			return r
	return null


## Naciska przycisk (jeśli jest i jest aktywny). Zwraca true, gdy nacisnął.
func _press(p: UIPanel, part: String, must: bool = false) -> bool:
	var b := _find(p.body, part)
	if must:
		check(b != null, "%s: brak przycisku „%s”" % [p.panel_name, part])
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	p.refresh()
	return true


func _building(kind: String) -> Dictionary:
	for b in Game.sim.player().buildings:
		if b.type == kind:
			return b
	return {}


func test_rabbits_panel() -> void:
	_start({"start": "kurnik", "seed": 7.0}, true)
	var hutch := _building("hutch")
	check(not hutch.is_empty(), "jest klatka")
	var a: Variant = null
	for x in Game.sim.player().livestock:
		if x.species == "rabbit":
			a = x
	var p := _open("rabbits", {"id": hutch.id, "animalId": a.id if a != null else null})
	if p != null:
		check_eq(p.kind(), "building:%s" % hutch.id)
		check(p.title().contains("🐇"), "tytuł z królikiem")
		var t: Variant = p.get("tabs")
		check_eq(t.current, "rabbits", "z animalId – zakładka Króliki")
		_press(p, "Hodowca")
		_press(p, "Skup")
		t.select("care")
		_press(p, "Nalej wody")
		_press(p, "Posprzątaj")
		_press(p, "Siano ×")
		_press(p, "Oddziel samca", true)
		check(not J.truthy(_building("hutch").get("breeding", true)), "samiec oddzielony")
		_press(p, "Połącz parę", true)
		t.select("buy")
		var before: int = Game.sim.player().livestock.size()
		_press(p, "♀ Samica")
		check(Game.sim.player().livestock.size() >= before, "zakup królika")
		t.select("build")
		_press(p, "Rozbuduj")
		p.refresh()
	_stop()


func test_apiary_panel() -> void:
	_start({"start": "kurnik", "seed": 7.0}, true)
	var p := Game.sim.player()
	p.upgrades["beeSuit"] = true
	p.inventory["jar"] = 50.0
	var hives: Array = p.get("hives", [])
	check(hives.size() > 0, "są rodziny")
	if hives.size() > 0:
		hives[0].honey = {"lime": 3.0, "multiflower": 2.0}
		hives[0]["sickUntil"] = float(Game.sim.state.time.minute) + 600.0
	p["swarm"] = {"hiveId": hives[0].id if hives.size() > 0 else null, "at": float(Game.sim.state.time.minute) - 10.0, "until": float(Game.sim.state.time.minute) + 200.0}
	var w := _open("apiary", {"hiveId": hives[0].id if hives.size() > 0 else null, "buildingId": hives[0].buildingId if hives.size() > 0 else null})
	if w != null:
		check(_find(w.body, "Łap rój") != null, "alarm roju")
		_press(w, "Przegląd")
		_press(w, "Miodobranie (")
		_press(w, "wylotek")
		_press(w, "Lecz")
		_press(w, "Nowa matka")
		var t: Variant = w.get("tabs")
		t.select("apiary")
		_press(w, "Dolej wody")
		_press(w, "słoików")
		_press(w, "Kup rodzinę")
		_press(w, "Dokarm słabe")
		t.select("honey")
		check(_find(w.body, "Księga miodów") != null, "przycisk Księgi miodów")
		_press(w, "Łap rój")
	_stop()


func test_orchard_stand_feature_plot() -> void:
	_start({"start": "kurnik", "seed": 7.0}, true)
	var p := Game.sim.player()
	var trees: Array = p.get("trees", [])
	check(trees.size() > 0, "są drzewa")
	if trees.size() > 0:
		trees[0]["fruit"] = 12.0
		trees[0]["ripe"] = 1.0
	var o := _open("orchard", {"treeId": trees[0].id if trees.size() > 0 else null})
	if o != null:
		_press(o, "Zbierz wszystkie")
		_press(o, "Przytnij wszystkie")
		_press(o, "Posadź")
	# stoisko
	p.inventory["egg"] = 20.0
	var s := _open("stand")
	if s != null:
		_press(s, "+5", true)
		check(float(p.stand.items.get("egg", 0.0)) > 0.0, "jajka na ladzie")
		_press(s, "Zdejmij", true)
	# cechy działki
	for f in p.features:
		var fw := _open("feature", {"id": f.id})
		if fw != null and f.type == "ruinedBarn":
			_press(fw, "Wyremontuj", true)
	# działka – wolna (zakup) i z licytacją
	var free: Array = Land.plots_for_sale(Game.sim.state, Game.data)
	check(free.size() > 0, "są wolne działki")
	if free.size() > 1:
		_open("plot", {"id": free[0]})
		Game.sim.state.land["auction"] = {"plotId": free[1], "endsAt": float(Game.sim.state.time.minute) + 3000.0, "bids": {"ai1": 200.0}}
		var pw := _open("plot", {"id": free[1]})
		if pw != null:
			check(_find(pw.body, "Licytuję") != null, "licytacja")
			_press(pw, "Licytuję")
			_press(pw, "Kup działkę")
		_open("plot", {"id": p.plotId})
	_stop()


func test_branch_starts() -> void:
	for start in ["ogrodek", "swinka", "pasieka"]:
		_start({"start": start, "seed": 11.0})
		_open("stand")
		_open("orchard")
		_open("apiary")
		for b in Game.sim.player().buildings:
			if Game.data.buildings.get(b.type, {}).get("species") == "rabbit":
				_open("rabbits", {"id": b.id})
		for f in Game.sim.player().get("features", []):
			_open("feature", {"id": f.id})
		_stop()


func test_scenario_panels() -> void:
	var done := [false]
	for id in Game.data.scenarios.order:
		_start({"mode": "scenario", "scenario": id, "seed": 5.0})
		var sc := _open("scenario")
		if sc != null:
			check(sc.title().contains(Game.data.scenarios.scenarios[id].name), "tytuł scenariusza")
			_press(sc, "O scenariuszu", true)
			if Game.data.scenarios.scenarios[id].has("debt"):
				Game.sim.player()["cash"] = 2000.0
				var left0 := float(Game.sim.state.scenario.debt.left)
				_press(sc, "Spłać ratę", true)
				check(float(Game.sim.state.scenario.debt.left) < left0, "rata spłacona")
				_press(sc, "Spłać wcześniej", true)
				_press(sc, "Spłać wszystko", true)
				check_eq(float(Game.sim.state.scenario.debt.left), 0.0, "dług spłacony")
		# rozmowa na początek
		done[0] = false
		var intro := _open("scenario_intro", {"on_done": func() -> void: done[0] = true})
		if intro != null:
			check(intro.modal(), "rozmowa jest modalna")
			for i in 12:
				if done[0]:
					break
				if not _press(intro, "Dalej"):
					_press(intro, "Do roboty")
			check(done[0], "„Do roboty!” kończy rozmowę")
		_stop()
		# koniec: wygrana i przegrana
		for res in ["win", "lose"]:
			_start({"mode": "scenario", "scenario": id, "seed": 5.0})
			Scenarios.force_scenario_end(Game.sim.state, Game.data, res)
			var e := _open("scenario_end", {"newBest": res == "win", "nextId": "miasto" if res == "win" else null})
			if e != null:
				check(e.modal(), "ekran końca jest modalny")
				check(_find(e.body, "Spróbuj jeszcze raz") != null, "przycisk ponownej próby")
				check(_find(e.body, "Menu") != null, "przycisk menu")
				if res == "win":
					check(_find(e.body, "Następny") != null, "przycisk następnego scenariusza")
				var sc2 := _open("scenario")
				if sc2 != null:
					check(_find(sc2.body, "Podsumowanie") != null, "po końcu – podsumowanie")
			_stop()


func test_helpers() -> void:
	if Game.data.is_empty():
		Game.data = SimData.game_data()
	var d: Dictionary = Game.data
	check_eq(P3.mods_text([{"param": "marketPrice", "op": "mul", "value": 0.85}, {"param": "x", "op": "add", "value": 2.0}]), "ceny na targu −15%, x +2")
	check(P3.rarity_tag(d, "common") == null, "zwykła rasa bez plakietki")
	var t: Control = P3.rarity_tag(d, "rare")
	check(t != null, "rzadka z plakietką")
	if t != null:
		t.free()
