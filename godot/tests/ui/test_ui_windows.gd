extends TestCase
## Menedżer okien: jedno okno naraz, jedna kolejka, pomijanie nieaktualnych wieści, blokada w trybie budowy,
## is_open po nazwie i rodzaju, modalne okno blokuje grę. (Bez drzewa sceny – open/close podmienione na proste.)


class FakeWindows extends UIWindows:
	var opened: Array = []

	func open(panel: UIPanel) -> void:
		current = {"panel": panel, "frame": null, "key": panel.layout_key()}
		opened.append(panel.kind())

	func close(_replacing: bool = false) -> void:
		current = {}


class ModalPanel extends UIPanel:
	func modal() -> bool:
		return true


func _panel(name: String, args: Dictionary = {}, modal := false) -> UIPanel:
	var p: UIPanel = ModalPanel.new() if modal else UIPanel.new()
	p.panel_name = name
	p.args = args
	return p


func _factory(name: String, args: Dictionary = {}) -> Callable:
	return func() -> Variant: return _panel(name, args)


func test_queue_waits_for_current_window() -> void:
	var w := FakeWindows.new()
	w.open(_panel("menu"))
	w.enqueue(_factory("levelup"))
	w.enqueue(_factory("message"))
	check_eq(w.opened, ["menu"], "kolejka czeka, gdy okno jest otwarte")
	check_eq(w.queue.size(), 2)
	w.close()
	check(w.show_next(), "po zamknięciu otwiera się następne")
	check_eq(w.opened, ["menu", "levelup"])
	check(not w.show_next(), "drugie czeka na zamknięcie pierwszego")
	w.close()
	w.show_next()
	check_eq(w.opened, ["menu", "levelup", "message"])
	check_eq(w.queue.size(), 0)
	w.free()


func test_enqueue_opens_at_once_when_free() -> void:
	var w := FakeWindows.new()
	w.enqueue(_factory("event", {"id": "e1"}))
	check_eq(w.opened, ["event:e1"])
	w.free()


func test_stale_items_are_skipped() -> void:
	var w := FakeWindows.new()
	w.open(_panel("menu"))
	w.enqueue(_factory("old"), func() -> bool: return false)
	w.enqueue(_factory("fresh"), func() -> bool: return true)
	w.close()
	w.show_next()
	check_eq(w.opened, ["menu", "fresh"], "nieaktualne okno przepada")
	w.free()


func test_build_mode_blocks_queue() -> void:
	var w := FakeWindows.new()
	var building := [true]
	w.can_show_queued = func() -> bool: return not building[0]
	w.enqueue(_factory("levelup"))
	check_eq(w.opened, [], "w trybie budowy kolejka czeka")
	building[0] = false
	w.show_next()
	check_eq(w.opened, ["levelup"])
	w.free()


func test_is_open_and_blocking() -> void:
	var w := FakeWindows.new()
	check(not w.is_open("coop"))
	check(not w.blocking)
	w.open(_panel("coop", {"id": "coop1"}))
	check(w.is_open("coop"), "po nazwie")
	check(w.is_open("coop:coop1"), "po rodzaju")
	check(not w.is_open("coop:coop2"))
	check(not w.blocking, "zwykłe okno nie blokuje gry")
	w.open(_panel("bankrupt", {}, true))
	check(w.blocking, "okno modalne blokuje")
	w.free()


func test_panel_registry_files_are_panels() -> void:
	# każde okno w res://ui/panels to UIPanel z tytułem (registry dla ui.open_panel)
	# pliki pomocnicze okien (p1_…, p2_… – klocki wspólne dla kilku okien, automation_section) nie są oknami
	var helper := RegEx.create_from_string("^p\\d+_")
	for f in DirAccess.get_files_at("res://ui/panels"):
		if not f.ends_with(".gd") or helper.search(f) != null or f == "automation_section.gd":
			continue
		var s: GDScript = load("res://ui/panels/" + f)
		check(s != null and s.can_instantiate(), "okno %s się nie wczytuje" % f)
		var p: Variant = s.new()
		check(p is UIPanel, "%s nie dziedziczy po UIPanel" % f)
		if p is Node:
			(p as Node).free()
