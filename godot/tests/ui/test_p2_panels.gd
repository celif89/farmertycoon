extends TestCase
## Okna części P2 (pole, ogródek, budynki, karta zwierzęcia, miasteczko, budowa) i tryb budowy:
## każde otwiera się na prawdziwym stanie gry (nowa gra, rozbudowane gospodarstwo, ciągnik, dojrzałe uprawy), buduje,
## odświeża, a jego przyciski wysyłają polecenia – każde kończy się „ok” albo błędem z polskim tekstem (UITexts.ERRORS).

const BuildMode := preload("res://ui/panels/p2_build_mode.gd")


class FakeWindows extends RefCounted:
	var current := {}
	var closed := 0

	func close(_replacing: bool = false) -> void:
		closed += 1

	func refresh(_force: bool = false) -> void:
		pass

	func is_open(_k: String) -> bool:
		return false


## Udawany interfejs (UIRoot): zapisuje polecenia, komunikaty i otwierane okna.
class FakeUI extends Control:
	var windows := FakeWindows.new()
	var view: Node = null
	var touch := false
	var build_mode := false
	var results: Array = []
	var toasts: Array = []
	var opened: Array = []

	func dispatch(cmd: Dictionary) -> Dictionary:
		var r: Dictionary = Game.dispatch(cmd)
		results.append({"cmd": cmd, "r": r})
		if not r.get("ok", false):
			toasts.append("⚠️ " + UITexts.error_text(r.get("error")))
		return r

	func toast(text: String, _kind: String = "info", _ms: int = 3600, _quiet: bool = false) -> void:
		toasts.append(text)

	func confirm(_title: String, _text: String, _on_yes: Callable, _yes: String = "Tak", _no: String = "Nie", _back: Callable = Callable()) -> void:
		pass

	func open_panel(name: String, args: Dictionary = {}) -> UIPanel:
		opened.append([name, args])
		return null

	func focus_home() -> void:
		pass


var _ui: FakeUI


func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root


func _new_game(start: String = "kurnik") -> void:
	if Game.data.is_empty():
		Game.data = SimData.game_data() # w testach autoload nie dostał _ready
	Game.new_game({"start": start, "seed": 7.0, "mode": "free"})
	Game.set_speed(0.0)


func _fake_ui() -> FakeUI:
	if _ui == null:
		_ui = FakeUI.new()
		_root().add_child(_ui)
	return _ui


func _open(name: String, args: Dictionary = {}) -> UIPanel:
	_fake_ui()
	var s: GDScript = load("res://ui/panels/%s.gd" % name)
	if not check(s != null and s.can_instantiate(), "okno %s się nie wczytuje" % name):
		return null
	var p: UIPanel = s.new()
	p.ui = _ui
	p.args = args
	p.panel_name = name
	p.body = VBoxContainer.new()
	p.body.custom_minimum_size.x = 540
	_root().add_child(p.body)
	p.build(p.body)
	check(p.title() != "", "%s: pusty tytuł" % name)
	p.refresh()
	p.refresh()
	return p


func _close(p: UIPanel) -> void:
	if p == null:
		return
	p.body.queue_free()
	p.free()


func _buttons(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is Button:
			out.append(c)
		_buttons(c, out)
	return out


## Naciska każdy widoczny, włączony przycisk (po każdym – odświeżenie okna). Zwraca liczbę naciśniętych.
func _press_all(p: UIPanel, skip: Array = []) -> int:
	var n := 0
	for b in _buttons(p.body, []):
		var btn: Button = b
		if not is_instance_valid(btn) or btn.is_queued_for_deletion() or not _shown(btn, p.body) or btn.disabled:
			continue
		if skip.any(func(t: String) -> bool: return btn.text.begins_with(t)):
			continue
		btn.pressed.emit()
		n += 1
		p.refresh()
	return n


## Czy przycisk jest widoczny w oknie (w teście węzły nie zawsze są w drzewie sceny – sprawdzamy rodziców po kolei).
func _shown(n: Node, top: Node) -> bool:
	var x: Node = n
	while x != null and x != top:
		if x is CanvasItem and not (x as CanvasItem).visible:
			return false
		x = x.get_parent()
	return x == top


## Każdy błąd polecenia ma polski tekst.
func _check_results(where: String) -> void:
	for x in _ui.results:
		var r: Dictionary = x.r
		if not r.get("ok", false):
			check(UITexts.ERRORS.has(str(r.get("error"))), "%s: polecenie %s → błąd bez tekstu: %s" % [where, x.cmd.get("type"), r.get("error")])
	_ui.results.clear()


func _ok_count(type: String) -> int:
	var n := 0
	for x in _ui.results:
		if x.cmd.get("type") == type and x.r.get("ok", false):
			n += 1
	return n


func _types() -> Array:
	var out: Array = []
	for x in _ui.results:
		if not out.has(x.cmd.get("type")):
			out.append(x.cmd.get("type"))
	return out


func test_field_panel() -> void:
	_new_game()
	# bez pola: okno z kłódką i podpowiedzią
	var p0 := _open("field")
	check(p0.kind() == "field")
	_close(p0)
	DebugTools.big_farm(Game)
	DebugTools.give_tractor(Game)
	DebugTools.grow(Game, 1.0)
	var beds: Array = Game.sim.player().beds
	check(beds.size() > 0, "big_farm ma zagony")
	var p := _open("field", {"plotId": beds[0].plotId, "bedId": beds[0].id})
	check(p.get("selected").has(beds[0].id), "zagon z mapy jest zaznaczony")
	# zbiór dojrzałych zagonów ciągnikiem
	p.set("method", "machine")
	p.call("_select_by", func(x: Dictionary) -> bool: return Fields.is_ready(x))
	p.call("_work", "harvest")
	check(_ok_count("fieldWork") == 1, "zbiór trafił do kolejki")
	_press_all(p, ["👀", "🌳"])
	_check_results("pole")
	for tab in ["meadow", "queue"]:
		p.get("tabs").call("select", tab)
		_press_all(p)
		_check_results("pole – " + tab)
	_close(p)


func test_garden_panel() -> void:
	_new_game("ogrodek")
	var p := _open("garden")
	check(p.kind() == "garden")
	var beds: Array = (Game.sim.player().beds as Array).filter(func(b: Dictionary) -> bool: return J.truthy(b.get("garden")))
	check(beds.size() > 0, "start „ogródek” ma grządki")
	p.call("_select_by", func(_x: Dictionary) -> bool: return true)
	p.call("_work", "plow", p.get("selected").keys())
	_press_all(p, ["👀", "🌳", "🫧"])
	check(_ok_count("fieldWork") > 0, "praca w ogródku trafiła do kolejki")
	_check_results("ogródek")
	_close(p)
	# szklarnia (coverId) – wszystkie grządki pod folią zaznaczone
	DebugTools.big_farm(Game)
	DebugTools.all_branches(Game)
	var gh: Variant = null
	for b in Game.sim.player().buildings:
		if b.type == "greenhouse":
			gh = b
	if gh != null:
		var p2 := _open("garden", {"coverId": gh.id})
		check(p2.get("selected").size() > 0, "grządki szklarni zaznaczone")
		_press_all(p2, ["👀", "🌳", "🫧"])
		_check_results("szklarnia")
		_close(p2)


func test_building_panels() -> void:
	_new_game()
	DebugTools.big_farm(Game)
	DebugTools.all_branches(Game)
	DebugTools.unlock_tree(Game)
	Game.sim.player()["cash"] = 50000.0
	for k in ["hutch", "greenhouse", "barn", "pigPen"]:
		BuildMode.place_building(_fake_ui(), k)
	var seen := {}
	var redirected := {}
	for b in Game.sim.player().buildings:
		if seen.has(b.type):
			continue
		seen[b.type] = true
		for tab in ["care", "animals", "buy", "build"]:
			var p := _open("building", {"id": b.id, "tab": tab})
			if p.get("mode") == "redirect":
				redirected[b.type] = true
			_press_all(p, ["👀", "🔎", "🥔"])
			_check_results("budynek %s (%s)" % [b.type, tab])
			_close(p)
	check(seen.has("cowshed") and seen.has("pigsty"), "big_farm ma oborę i chlewik")
	# przekierowania: klatki → króliki, ul → pasieka, szklarnia → ogródek (okno otwiera je zamiast siebie)
	check(redirected.has("hutch"), "klatka otwiera okno królików")
	check(redirected.has("greenhouse"), "szklarnia otwiera ogródek")
	check(not redirected.has("cowshed"), "obora ma własne okno")
	# budynek, którego nie ma
	var p4 := _open("building", {"id": "brak"})
	_close(p4)


func test_milking_and_care() -> void:
	_new_game()
	DebugTools.big_farm(Game)
	var cowshed: Variant = null
	for b in Game.sim.player().buildings:
		if b.type == "cowshed":
			cowshed = b
	if not check(cowshed != null, "jest obora"):
		return
	var p := _open("building", {"id": cowshed.id})
	_press_all(p, ["👀", "🔎", "🐾", "🛒", "🔨"]) # bez przełączania zakładek – zostajemy na „Opiece”
	var t := _types()
	check(t.has("milk") or t.has("waterBuilding") or t.has("feedTrough") or t.has("cleanBuilding"), "opieka w oborze działa: %s" % str(t))
	_check_results("obora – opieka")
	_close(p)


func test_beast_card() -> void:
	_new_game()
	DebugTools.big_farm(Game)
	var a: Dictionary = Game.sim.player().livestock[0]
	var p := _open("beast", {"id": a.id})
	check(p.kind() == "beast:" + str(a.id))
	_press_all(p)
	check(_ui.opened.any(func(o: Array) -> bool: return o[0] == "building"), "karta otwiera budynek")
	_close(p)
	var p2 := _open("beast", {"id": "nieznane"})
	_close(p2)


func test_town_panel() -> void:
	_new_game()
	DebugTools.big_farm(Game)
	var p := _open("town")
	check(p.wide(), "miasteczko jest szerokim oknem")
	_press_all(p, ["Wszystko", "Sprzedaj"])
	_check_results("miasteczko")
	_close(p)
	DebugTools.give_tractor(Game)
	var p2 := _open("town", {"tab": "machines"})
	_press_all(p2, ["Wszystko", "Sprzedaj"])
	_check_results("miasteczko – maszyny")
	_close(p2)


func test_build_panel_and_mode() -> void:
	_new_game()
	DebugTools.big_farm(Game)
	DebugTools.all_branches(Game)
	var p := _open("build")
	check(p.kind() == "build")
	var ui := _fake_ui()
	# „Postaw nowy kurnik” → tryb budowy
	(p.get("new_btn") as Button).disabled = false
	(p.get("new_btn") as Button).pressed.emit()
	check(ui.build_mode, "tryb budowy włączony")
	check(BuildMode.active(ui) != null, "pasek budowy jest")
	BuildMode.exit(ui)
	check(not ui.build_mode, "tryb budowy wyłączony")
	# budynki gałęzi bez widoku 3D stawiają się same w wolnym miejscu
	var before: int = (Game.sim.player().buildings as Array).size()
	BuildMode.place_building(ui, "hutch")
	check((Game.sim.player().buildings as Array).size() == before + 1 or ui.toasts.size() > 0, "klatka postawiona albo komunikat")
	for tab in ["farm", "branches", "plots", "coops"]:
		var p2 := _open("build", {"tab": tab})
		_press_all(p2, ["👀", "📐 Postaw nowy"])
		BuildMode.exit(ui)
		_check_results("budowa – " + tab)
		_close(p2)
	_close(p)
