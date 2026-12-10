extends TestCase
## Okna części P1 (kurnik, karta kury, sklep, targ, kolekcjoner, tablica, zamówienia, kojec) + sekcja automatyki:
## każde otwiera się na prawdziwym stanie gry (nowa gra, rozbudowane gospodarstwo), buduje, odświeża, a jego przyciski
## wysyłają polecenia – każde kończy się „ok” albo błędem z polskim tekstem (UITexts.ERRORS).


## Udawany interfejs (UIRoot): zapisuje polecenia, komunikaty i otwierane okna.
class FakeWindows extends RefCounted:
	var current := {}

	func close(_replacing: bool = false) -> void:
		pass

	func refresh(_force: bool = false) -> void:
		pass

	func is_open(_k: String) -> bool:
		return false


class FakeUI extends Node:
	var windows := FakeWindows.new()
	var view: Node = null
	var touch := false
	var results: Array = []
	var toasts: Array = []
	var opened: Array = []
	var confirms: Array = []

	func dispatch(cmd: Dictionary) -> Dictionary:
		var r: Dictionary = Game.dispatch(cmd)
		results.append({"cmd": cmd, "r": r})
		if not r.get("ok", false):
			toasts.append("⚠️ " + UITexts.error_text(r.get("error")))
		return r

	func toast(text: String, _kind: String = "info", _ms: int = 3600, _quiet: bool = false) -> void:
		toasts.append(text)

	func open_panel(name: String, args: Dictionary = {}) -> UIPanel:
		opened.append([name, args])
		return null

	func confirm(title_text: String, _text: String, on_yes: Callable, _yes: String = "Tak", _no: String = "Nie", _back: Callable = Callable()) -> void:
		confirms.append(title_text)
		on_yes.call()


var _ui: FakeUI


func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root


func _new_game(start: String = "kurnik") -> void:
	# w testach bez sceny _ready autoloadu Game może jeszcze nie wczytać danych
	if Game.data.is_empty():
		Game.data = SimData.game_data()
	Game.new_game({"start": start, "seed": 7.0, "mode": "free"})
	Game.set_speed(0.0)


func _open(name: String, args: Dictionary = {}) -> UIPanel:
	if _ui == null:
		_ui = FakeUI.new()
		_root().add_child(_ui)
	var s: GDScript = load("res://ui/panels/%s.gd" % name)
	if not check(s != null and s.can_instantiate(), "okno %s się nie wczytuje" % name):
		return null
	var p: UIPanel = s.new()
	p.ui = _ui
	p.args = args
	p.panel_name = name
	p.body = VBoxContainer.new()
	p.body.custom_minimum_size.x = 520
	_root().add_child(p.body)
	check(p.title() != "", "%s: pusty tytuł" % name)
	p.build(p.body)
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


## Widoczny w obrębie okna (bez sprawdzania samego okna-korzenia – w testach bez ekranu nie jest „widoczne”).
func _shown(c: Node, top: Node) -> bool:
	var n: Node = c
	while n != null and n != top:
		if n is CanvasItem and not (n as CanvasItem).visible:
			return false
		n = n.get_parent()
	return n == top


## Naciska po kolei widoczne, włączone przyciski (po każdym – odświeżenie okna i nowa lista, bo okno mogło się przebudować).
## Pomija zakładki, kategorie tabeli handlu i przyciski o tekstach ze `skip`. Zwraca liczbę naciśniętych.
func _press_all(p: UIPanel, skip: Array = [], root: Control = null, refresh: Callable = Callable()) -> int:
	var top: Control = root if root != null else p.body
	var n := 0
	var i := 0
	while i < 80:
		var list: Array = []
		for b in _buttons(top, []):
			var btn: Button = b
			if not _shown(btn, top) or btn.disabled or skip.has(btn.text) or btn.theme_type_variation.begins_with("Tab") or btn.get_parent().name == "Chips":
				continue
			list.append(btn)
		if i >= list.size():
			break
		(list[i] as Button).pressed.emit()
		n += 1
		i += 1
		if refresh.is_valid():
			refresh.call()
		elif p != null:
			p.refresh()
	return n


## Każdy błąd polecenia ma polski tekst.
func _check_results(where: String) -> void:
	for x in _ui.results:
		var r: Dictionary = x.r
		if not r.get("ok", false):
			check(UITexts.ERRORS.has(str(r.get("error"))), "%s: polecenie %s → błąd bez tekstu: %s" % [where, x.cmd.get("type"), r.get("error")])
	_ui.results.clear()


func _ok_count(type: String) -> int:
	if OS.has_environment("P1_DEBUG"):
		print("  wyniki: ", _ui.results.map(func(x: Dictionary) -> String: return "%s=%s" % [x.cmd.get("type"), "ok" if x.r.get("ok", false) else x.r.get("error")]))
	var n := 0
	for x in _ui.results:
		if x.cmd.get("type") == type and x.r.get("ok", false):
			n += 1
	return n


func test_automation_section() -> void:
	_new_game()
	DebugTools.big_farm(Game)
	var host: UIPanel = load("res://ui/panels/p1_kit.gd").new()
	if _ui == null:
		_ui = FakeUI.new()
		_root().add_child(_ui)
	host.ui = _ui
	var box := VBoxContainer.new()
	_root().add_child(box)
	var coop_id: String = Game.sim.player().coops[0].id
	var AS: GDScript = load("res://ui/panels/automation_section.gd")
	var sec: Control = AS.build(host, box, coop_id)
	check(sec != null and sec.has_method("refresh"), "build zwraca sekcję z refresh()")
	check(sec.visible, "kurnik ma sprzęt do kupienia")
	var bought := 0
	for b in _buttons(sec, []):
		if not (b as Button).disabled:
			(b as Button).pressed.emit()
			sec.call("refresh")
	bought = _ok_count("buyDevice")
	check(bought > 0, "kupiono choć jedno urządzenie (big_farm ma poziom 14)")
	_check_results("automatyka")
	# miejsce nieistniejące → sekcja schowana; dynamiczne wywołanie jak w innych oknach
	var sec2: Control = (AS as Script).call("build", host, box, "nieMaTakiego")
	check(not sec2.visible, "brak miejsca → sekcja ukryta")
	box.queue_free()
	host.free()


func test_coop_panel() -> void:
	_new_game()
	DebugTools.skip_time(Game, 8 * 60)
	var coop_id: String = Game.sim.player().coops[0].id
	for tab in ["care", "animals", "breed", "build"]:
		var p := _open("coop", {"id": coop_id, "tab": tab})
		check(p.kind() == "coop:" + coop_id)
		_close(p)
	var p2 := _open("coop", {"id": coop_id})
	var pressed := 0
	for tab in ["care", "animals", "breed", "build"]:
		p2.get("t").call("select", tab)
		pressed += _press_all(p2, ["👀 Pokaż na mapie"])
	check(pressed > 0, "są przyciski do naciśnięcia")
	check(_ok_count("collectEggs") + _ok_count("fillFeeder") + _ok_count("refillWater") + _ok_count("cleanCoop") > 0, "opieka działa")
	_check_results("kurnik")
	_close(p2)
	# duże gospodarstwo: kilka kurników, rasowe kury, owoskop, inkubator
	DebugTools.big_farm(Game)
	DebugTools.skip_time(Game, 20 * 60)
	for c in Game.sim.player().coops:
		var p3 := _open("coop", {"id": c.id, "tab": "animals"})
		for tab in ["animals", "care", "breed", "build"]:
			p3.get("t").call("select", tab)
			_press_all(p3, ["👀 Pokaż na mapie"])
		_check_results("kurnik (duże gospodarstwo)")
		_close(p3)
	# kurnik, którego nie ma – okno nie wywraca się
	var p4 := _open("coop", {"id": "brak"})
	_close(p4)


func test_hen_card() -> void:
	_new_game()
	DebugTools.skip_time(Game, 60)
	var hen: Dictionary = Game.sim.player().animals[0]
	var p := _open("hen", {"id": hen.id})
	check(p.kind() == "hen:" + str(hen.id))
	_press_all(p, ["👀 Pokaż na mapie"])
	_close(p)
	var p2 := _open("hen", {"id": "nieznana"})
	_close(p2)


func test_shop_panel() -> void:
	_new_game()
	DebugTools.skip_time(Game, 8 * 60)
	Game.sim.player().inventory["egg"] = 30.0
	var p := _open("shop")
	_press_all(p)
	check(_ok_count("sell") > 0, "sprzedaż jajek u Krysi")
	check(_ok_count("buy") > 0, "zakup paszy")
	_check_results("sklep")
	_close(p)
	DebugTools.big_farm(Game)
	Game.sim.player().inventory["eggPremium"] = 3.0
	Game.sim.player().inventory["eggGolden"] = 1.0
	var p2 := _open("shop")
	_press_all(p2)
	_check_results("sklep (duże)")
	_close(p2)


func test_market_panel() -> void:
	_new_game()
	DebugTools.big_farm(Game)
	DebugTools.skip_time(Game, 60)
	var p := _open("market")
	_press_all(p)
	_check_results("targ (zamknięty)")
	_close(p)
	# do najbliższego targu (środa/sobota, 6:00–13:00)
	var target: Variant = Game.skip_target("market")
	if target != null:
		var m := float(target) - float(Game.sim.state.time.minute)
		if m > 0.0:
			DebugTools.skip_time(Game, int(m) + 60)
	var p2 := _open("market")
	check(Market.is_market_open(Game.sim.state), "targ czynny")
	_press_all(p2)
	check(_ok_count("marketList") + _ok_count("marketSetPrice") > 0, "wystawianie na stragan")
	_check_results("targ (czynny)")
	_close(p2)


func test_trade_table_skup() -> void:
	_new_game()
	DebugTools.big_farm(Game)
	var T: GDScript = load("res://ui/panels/p1_trade.gd")
	var host: UIPanel = load("res://ui/panels/p1_kit.gd").new()
	if _ui == null:
		_ui = FakeUI.new()
		_root().add_child(_ui)
	host.ui = _ui
	var box := VBoxContainer.new()
	_root().add_child(box)
	var tt: Control = T.create(host, "skup")
	box.add_child(tt)
	tt.call("refresh")
	# kategorie (każda raz), potem z powrotem „Wszystko”
	for b in _buttons(tt.get("chips"), []):
		(b as Button).pressed.emit()
	tt.set("cat", "all")
	tt.set("_sig", "")
	tt.call("refresh")
	var n := _press_all(null, [], tt, func() -> void: tt.call("refresh"))
	check(n > 0, "tabela skupu ma przyciski")
	check(_ok_count("skupSell") > 0, "sprzedaż do skupu")
	_check_results("skup")
	box.queue_free()
	host.free()


func test_collector_board_orders_holding() -> void:
	_new_game()
	DebugTools.big_farm(Game)
	DebugTools.skip_time(Game, 24 * 60)
	for name in ["collector", "board", "orders", "holding"]:
		var p := _open(name)
		_press_all(p)
		_check_results(name)
		_close(p)
	# zamówienie: przyjmij, potem okno z fokusem na nim
	var orders: Array = Game.sim.state.orders.active
	if orders.size() > 0:
		var p2 := _open("orders", {"id": orders[0].id})
		_press_all(p2)
		_check_results("zamówienia (fokus)")
		_close(p2)
	# kolekcjoner na placu (wydarzenie wymuszone jak w F9)
	Game.sim.force_event("collector")
	Game.sim.player().inventory["eggPremium"] = 2.0
	var p3 := _open("collector")
	_press_all(p3)
	check(_ok_count("collectorTrade") > 0, "handel z kolekcjonerem")
	_check_results("kolekcjoner")
	_close(p3)


func test_holding_with_animals() -> void:
	_new_game()
	DebugTools.big_farm(Game)
	var farm: Dictionary = Game.sim.player()
	# przepełniony kurnik → nadwyżka do kojca (jak stary zapis)
	var a: Dictionary = farm.animals[0].duplicate(true)
	farm["holding"] = [{"kind": "hen", "animal": a}]
	farm.animals.remove_at(0)
	var p := _open("holding")
	_press_all(p)
	check(_ok_count("holdingSell") + _ok_count("holdingPlace") > 0, "kojec: sprzedaż albo przeniesienie")
	_check_results("kojec")
	_close(p)
