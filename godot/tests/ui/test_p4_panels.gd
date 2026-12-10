extends TestCase
## Okna zarządzania i wiedzy (część P4): pomocnicy, statystyki, Księga zwierząt, rozwój, umiejętności, gospodarstwo.
## Każde okno otwierane na prawdziwym stanie gry (all_branches + big_farm, kilka dni gry, zatrudniony pomocnik),
## odświeżane, z przełączeniem każdej zakładki i naciśnięciem głównych przycisków – bez błędów skryptu.
## Interfejs (UIRoot) udawany, bez widoku 3D; gra nie jest zapisywana (Game.started = false).


## Zbiera błędy skryptów zgłaszane w trakcie testu.
class ErrCatcher extends Logger:
	var errors: Array = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		errors.append("%s @ %s:%d (%s)" % [rationale if rationale != "" else code, file.get_file(), line, function])

	func _log_message(_message: String, _error: bool) -> void:
		pass


class FakeWindows extends RefCounted:
	var closed := 0

	func close(_replacing: bool = false) -> void:
		closed += 1

	func refresh(_force: bool = false) -> void:
		pass

	func is_open(_k: String) -> bool:
		return false


class FakeUI extends Node:
	var windows := FakeWindows.new()
	var view: Node = null
	var touch := false
	var toasts: Array = []
	var errors: Array = []
	var opened: Array = []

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


var ui: FakeUI
var catcher: ErrCatcher
var panels: Array = []


func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root


func _start(days: int = 0) -> void:
	if Game.data.is_empty():
		Game.data = SimData.game_data()
	Game.new_game({"start": "kurnik", "seed": 7.0})
	Game.started = false
	Game.set_speed(0.0)
	DebugTools.all_branches(Game)
	DebugTools.big_farm(Game)
	DebugTools.skip_time(Game, 4 * 60 + days * int(Game.data.balance.time.minutesPerDay))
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
	p.body.custom_minimum_size.x = 900
	_root().add_child(p.body)
	panels.append(p)
	check(p.title() != "", "%s: pusty tytuł" % name)
	p.build(p.body)
	p.on_open()
	p.refresh()
	p.refresh()
	return p


## Widoczny w oknie (węzły nie muszą być w drzewie sceny – w run_tests dodawanie do root jest odroczone).
static func _shown(c: Node) -> bool:
	var n: Node = c
	while n != null:
		if n is CanvasItem and not (n as CanvasItem).visible:
			return false
		n = n.get_parent()
	return true


func _find(node: Node, part: String) -> Button:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Button and (c as Button).text.contains(part) and _shown(c):
			return c
		var r := _find(c, part)
		if r != null:
			return r
	return null


func _find_type(node: Node, script_path: String) -> Node:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		var s: Script = c.get_script()
		if s != null and s.resource_path == script_path:
			return c
		var r := _find_type(c, script_path)
		if r != null:
			return r
	return null


func _press(p: UIPanel, part: String, must: bool = false) -> bool:
	var b := _find(p.body, part)
	if must:
		check(b != null, "%s: brak przycisku „%s”" % [p.panel_name, part])
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	p.refresh()
	return true


## Przełącza każdą zakładkę okna (tabs = pole okna) i odświeża.
func _all_tabs(p: UIPanel) -> int:
	var t: Variant = p.get("tabs")
	var n := 0
	for id in (t.get("_buttons") as Dictionary).keys():
		t.call("select", id)
		p.refresh()
		p.refresh()
		n += 1
	return n


func test_helper_panel() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	farm["helpers"] = []
	var p := _open("helper")
	if p != null:
		_press(p, "Zatrudnij", true)
		check_eq(farm.helpers.size(), 1, "zatrudniony pomocnik")
		var h: Dictionary = farm.helpers[0]
		# szablon, godziny, zadania (przeciąganie = sygnał moved listy), rewir, handel, dniówka
		_press(p, "Drobiarz", true)
		check_eq(h.template, "drobiarz", "szablon Drobiarz")
		_press(p, "Rano", true)
		check_eq(h.hours, "morning", "godziny rano")
		var tasks: Array = h.tasks.duplicate()
		var sl := _find_type(p.body, "res://ui/widgets/sortable_list.gd")
		check(sl != null, "lista zadań z przeciąganiem")
		if sl != null and tasks.size() >= 2:
			sl.emit_signal("moved", 0, 1)
			p.refresh()
			check_eq(h.tasks[0], tasks[1], "kolejność zadań po przeciągnięciu")
			check_eq(h.tasks[1], tasks[0])
		var before: int = h.tasks.size()
		_press(p, "＋ ", true)
		check_eq(h.tasks.size(), before + 1, "dodane zadanie")
		_press(p, "✕", true)
		check_eq(h.tasks.size(), before, "usunięte zadanie")
		var rw: int = h.rewir.size()
		_press(p, "✓ ")
		check(h.rewir.size() <= rw, "rewir: przełącznik")
		_press(p, "Ustaw", true)
		var cb: CheckBox = null
		for c in p.body.find_children("*", "CheckBox", true, false):
			cb = c
			break
		if check(cb != null, "przełącznik handlu"):
			cb.button_pressed = not cb.button_pressed
			p.refresh()
			check_eq(h.trade, cb.button_pressed, "handel przełączony")
		_press(p, "Zasady w skupie", true)
		check(ui.opened.any(func(o: Array) -> bool: return o[0] == "town"), "otwiera miasteczko")
		# kolejny pomocnik, potem zwolnienie
		DebugTools.skip_time(Game, 60)
		p.refresh()
		_press(p, "Zwolnij", true)
		check(farm.helpers.size() == 0, "zwolniony")
		check(ui.errors.is_empty(), "polecenia bez błędów: %s" % str(ui.errors))
	_stop()


func test_stats_panel() -> void:
	_start(3)
	var farm: Dictionary = Game.sim.player()
	# kura miesiąca i odeszła kura – żeby pokazać wszystko
	var ps: Dictionary = Game.sim.state.playerStats
	if ps.henOfMonth == null and not ps.hens.is_empty():
		ps.henOfMonth = ps.hens.keys()[0]
	for cid in ["general", "hens", "finance", "records", "garden", "rabbits", "apiary", "orchard", "barn"]:
		var p := _open("stats", {"tab": cid})
		if p == null:
			continue
		check_eq(p.get("tabs").current, cid, "zakładka na start: %s" % cid)
	var p2 := _open("stats")
	if p2 != null:
		check(_all_tabs(p2) >= 10, "wszystkie zakładki")
		p2.get("tabs").call("select", "hens")
		p2.refresh()
		p2.set("show_gone", true)
		p2.refresh()
		p2.get("tabs").call("select", "general")
		p2.refresh()
		check(farm.get("actions") is Dictionary, "pomiar rutyny")
		var charts := p2.body.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c.has_method("set_data"))
		check(charts.size() >= 2, "wykresy w zakładce Ogólne (%d)" % charts.size())
	_stop()


func test_book_panel() -> void:
	_start()
	for tab in ["hens", "beasts", "rabbits", "queens", "honey"]:
		var p := _open("book", {"tab": tab})
		if p != null:
			check_eq(p.get("tabs").current, tab, "zakładka %s" % tab)
	var p2 := _open("book")
	if p2 != null:
		check_eq(_all_tabs(p2), 5)
	_stop()


func test_development_panel() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	farm.development.owned = ["poultry1"]
	farm.development.points = 3.0
	farm.cash = 5000.0
	var p := _open("development", {"branch": "garden"})
	if p != null:
		var n: int = farm.development.owned.size()
		_press(p, "Rozwiń", true)
		check_eq(farm.development.owned.size(), n + 1, "kupiony szczebel")
		check(ui.toasts.size() > 0 and str(ui.toasts[0]).contains("odblokowane"), "komunikat o odblokowaniu")
		_press(p, "Umiejętności gospodarza", true)
		check(ui.opened.any(func(o: Array) -> bool: return o[0] == "skills"), "przejście do umiejętności")
	_stop()


func test_skills_panel() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	farm.skills = []
	farm.skillPoints = 2.0
	var p := _open("skills")
	if p != null:
		var tree: Variant = (p.get("trees") as Array)[0]
		var first: String = ""
		for n in Game.data.skills.nodes:
			if n.requires.is_empty() and n.branch == Game.data.skills.branches[0].id:
				first = n.id
				break
		var b: Button = tree.buttons[first]
		check(not b.disabled, "pierwszy węzeł dostępny")
		b.pressed.emit()
		p.refresh()
		check(farm.skills.has(first), "wykupiona umiejętność")
		check(b.disabled, "wykupiony węzeł nieaktywny")
		check_eq(tree.states[first], "owned")
	_stop()


func test_farm_panel() -> void:
	_start(1)
	var farm: Dictionary = Game.sim.player()
	farm.machines.tools["mill"] = true
	farm.inventory["barley"] = 200.0
	var p := _open("farm", {"tab": "weather"})
	if p != null:
		check_eq(p.get("tabs").current, "weather")
		check_eq(_all_tabs(p), 4)
		p.get("tabs").call("select", "store")
		p.refresh()
		var bags: float = float(farm.inventory.get("feed", 0.0))
		_press(p, "Zmiel na paszę", true)
		check(float(farm.inventory.get("feed", 0.0)) > float(bags), "zmielona pasza")
		p.get("tabs").call("select", "milk")
		p.refresh()
		_press(p, "Ustaw", true)
		p.get("tabs").call("select", "weather")
		p.refresh()
		_press(p, "Ubezpiecz")
		p.get("tabs").call("select", "buildings")
		p.refresh()
		_press(p, "Otwórz", true)
		check(ui.opened.any(func(o: Array) -> bool: return o[0] == "building"), "otwiera budynek")
	_stop()
