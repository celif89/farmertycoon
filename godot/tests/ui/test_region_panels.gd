extends TestCase
## Okna etapu 6.1: okolica (mapa, pakowanie, kurs, stały kurs), rozmowa i zeszyt dziadka, koniec opowieści od pierwszego
## do ostatniego rozdziału przez same przyciski – bez błędów skryptu. Interfejs udawany, gra nie jest zapisywana.

const Region := preload("res://sim/region.gd")
const Story := preload("res://sim/story.gd")
const Agromax := preload("res://sim/agromax.gd")
const League := preload("res://sim/league.gd")
const Glory := preload("res://sim/glory.gd")
const Manager := preload("res://sim/manager.gd")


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
	var p: Dictionary = Game.sim.player()
	p.level = 8.0
	p.cash = 3000.0
	J.assign(p.inventory, {"egg": 60.0, "carrot": 30.0})
	while Game.sim.state.time.minute < 7 * 60 + days * 1440:
		Game.sim.step()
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


## Wpisanie liczby (poza drzewem sceny SpinBox sam nie wysyła sygnału).
func _type(p: UIPanel, item: String, n: float) -> void:
	var sb: SpinBox = p.rows[item].spin
	sb.set_value_no_signal(n)
	sb.value_changed.emit(n)


func test_region_panel_sends_goods() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	var p := _open("region", {"village": "malowanki"})
	if p != null:
		check_eq(p.village, "malowanki")
		_press(p, "Zapakuj najlepsze", true)
		check(float(p.cargo.get("egg", 0.0)) > 0.0, "jajka spakowane (Malowanki płacą za nie więcej)")
		check(Region.load_kg(Game.data, p.cargo) <= 15.0 + 1e-6, "rower nie jest przeładowany")
		_press(p, "W drogę!", true)
		check_eq(farm.region.trips.size(), 1, "rower wyjechał: %s" % str(ui.errors))
		check_eq(p.trip_rows.size(), 1, "pasek kursu")
		check(p.send_btn.disabled, "rower w drodze – nie da się wysłać drugi raz")
		# inna wieś i zakup wozu (pytanie ui.confirm – tu od razu polecenie)
		p.call("_pick_village", "mlynary")
		check_eq(p.buy_rows.keys(), Game.data.region.villages.mlynary.sells.keys(), "zakupy w Młynarach")
		check(Game.dispatch({"type": "buyVehicle", "farmId": farm.id, "vehicle": "cart"}).ok, "kupiony wóz")
		p.call("_pick_vehicle", "cart")
		check_eq(p.vehicle, "cart")
		# stały kurs: zaznaczony towar + dni
		_type(p, "carrot", 5.0)
		_press(p, "Ustaw stały kurs", true)
		check(farm.region.routes.has("cart"), "stały kurs ustawiony: %s" % str(ui.errors))
		_press(p, "Odwołaj", true)
		check(not farm.region.routes.has("cart"), "stały kurs odwołany")
	_stop()


## Etap 6.2: propozycja → wybór wielkości → podpis → pakowanie na umowę → zerwanie.
func test_contract_by_buttons() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	farm.region.trust["mlynary"] = 45.0
	farm.region.offers["mlynary"] = {"item": "egg", "qty": 20.0, "times": 3.0, "every": 5.0, "price": 0.9, "until": 5.0, "story": false}
	var p := _open("region", {"village": "mlynary"})
	if p != null:
		check_eq(p.size_cards.size(), 3)
		check(str(p.trust_name.text).contains("45"))
		p.size_cards.small.pressed.emit()
		check_eq(p.size, "small")
		_press(p, "Podpisz umowę", true)
		check_eq(farm.region.contracts.mlynary.qty, 12.0, "ostrożnie = 60%")
		check(str(p.deal_text.text).contains("12 szt."))
		_press(p, "Zapakuj na umowę", true)
		check_eq(p.cargo, {"egg": 12.0})
		check(str(p.summary.text).contains("umowa"), p.summary.text)
		p.cargo.clear()
		p.call("_set_route")
		check(farm.region.routes.has("bike"), "stały kurs tylko na umowę: %s" % str(ui.errors))
		p.refresh()
		check(_find(p.body, "Zerwij umowę") != null)
		check(ui.errors.is_empty(), str(ui.errors))
		# bez towaru i kur fabuła mówi, na co czeka
		farm.region.contracts.clear()
		farm.story.chapter = "podpis"
		farm.story.phase = "goal"
		p.refresh()
		check(p.deal_box.get_child_count() == 1, "wyjaśnienie, kiedy będzie propozycja")
	_stop()


func test_region_panel_warns() -> void:
	_start()
	var p := _open("region")
	if p != null:
		check(p.send_btn.disabled, "pusty pojazd nie pojedzie")
		_type(p, "carrot", 1000.0)
		p.refresh()
		check(p.send_btn.disabled, "za ciężko")
		check(str(p.summary.text).contains("ciężko"), "napis mówi, co jest nie tak")
	_stop()


## Cała opowieść klikana przyciskami: rozmowa → cel → rozmowa → kartka.
func test_whole_story_by_buttons() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	for ch in Game.data.story.chapters:
		farm.story.since = -1e6
		farm.cash = 3000.0
		if GameTime.hour_of(Game.sim.state.time.minute, Game.data) >= 15.0:
			Game.sim.advance(1440 - 7 * 60) # rozmowy zaczynają się w dzień
		Game.sim.advance(60)
		if not check_eq([farm.story.chapter, farm.story.phase], [ch.id, "intro"], "rozdział %s się zaczyna" % ch.id):
			break
		var talk := _open("story_talk")
		check(talk.title().contains(ch.title))
		_press(talk, "Pokaż całość", ch.intro.size() > 1)
		if ch.has("choice"):
			talk.call("_choose", ch.choice.options[0])
		check_eq(farm.story.phase, "goal", "%s: cel" % ch.id)
		var bank: bool = ["account", "bill"].has(ch.goal.type)
		# etap 7.1: bez warsztatu cel prowadzi do budowy, z warsztatem – do jego okna
		var shop: bool = ["workshop", "make", "makeKinds"].has(ch.goal.type)
		var built: bool = farm.buildings.any(func(x: Dictionary) -> bool: return x.type == "kitchen")
		# etap 7.2: cele o AGROMAX-ie prowadzą do jego okna (pusty autobus – na mapę wsi, do której jedzie)
		var agro: bool = ["agroOwn", "agroTasting", "agroFest"].has(ch.goal.type) or (ch.goal.type == "agroStop" and farm.region.agro.bus == null)
		if agro:
			_press(talk, "Zobacz AGROMAX", true)
			check_eq(ui.opened.back()[0], "agromax", ch.id)
			farm.story.phase = "outro"
			_press(_open("story_talk"), "Schowaj kartkę", true) if Story.lines(Game.data, farm.story, ch.outro).size() <= 1 else _finish_talk()
			check(farm.story.done.has(ch.id), "%s: kartka w zeszycie" % ch.id)
			continue
		# etap 7.3: plebiscyt i zarządca
		if ["leagueJoin", "leaguePoints", "leagueWin", "glorySteps", "managerDays"].has(ch.goal.type):
			_press(talk, "Idź do zarządcy" if ch.goal.type == "managerDays" else "Zobacz plebiscyt", true)
			check_eq(ui.opened.back()[0], "manager" if ch.goal.type == "managerDays" else "league", ch.id)
			check(_open("story").now_box.get_child_count() > 0)
			farm.story.phase = "outro"
			_finish_talk()
			check(farm.story.done.has(ch.id), "%s: kartka w zeszycie" % ch.id)
			continue
		_press(talk, "Idź do banku" if bank else (("Idź do warsztatu" if built else "Postaw warsztat") if shop else "Pokaż na mapie"), true)
		check_eq(ui.opened.back()[0], "bank" if bank else (("workshop" if built else "build") if shop else "region"), ch.id)
		if ch.goal.type == "workshop":
			farm.buildings.append({"id": "kuchnia", "type": "kitchen", "plotId": farm.plotId, "x": 30.0, "z": 30.0, "rot": 0.0, "level": 1.0})
		check(_open("story").now_box.get_child_count() > 0, "zeszyt pokazuje cel")
		farm.story.phase = "outro"
		var end := _open("story_talk")
		_press(end, "Pokaż całość", Story.lines(Game.data, farm.story, ch.outro).size() > 1)
		_press(end, "Schowaj kartkę", true)
		check(farm.story.done.has(ch.id), "%s: kartka w zeszycie" % ch.id)
	check_eq(farm.story.phase, "end")
	_open("story")
	check(ui.errors.is_empty(), str(ui.errors))
	_stop()


func _finish_talk() -> void:
	var end := _open("story_talk")
	_press(end, "Pokaż całość", true)
	_press(end, "Schowaj kartkę", true)


## Etap 7.2: okno AGROMAX-u – degustacja, plakaty, festyn, Krysia, przejście do mapy; w oknie okolicy znaczek promocji.
func test_agromax_by_buttons() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	check(_open("agromax").village_rows.is_empty(), "przed otwarciem tylko wyjaśnienie")
	var ev := []
	Agromax.open_store(Game.sim.state, Game.data, farm, ev)
	Agromax.start_promo(Game.sim.state, Game.data, farm, ev)
	Agromax.start_bus(Game.sim.state, Game.data, farm, ev)
	var A: Dictionary = farm.region.agro
	var p := _open("agromax")
	check_eq(p.village_rows.size(), Game.data.region.order.size())
	check(p.news_box.get_child_count() == 2, "gazetka i autobus")
	var v: String = Game.data.region.order[0]
	var r: Dictionary = p.village_rows[v]
	check(r.taste.disabled and p.fest_btn.disabled, "bez wyrobów nie ma czym częstować")
	farm.inventory["mayo"] = 40.0
	p.refresh()
	check(not r.taste.disabled and not p.fest_btn.disabled)
	var was: float = A.share[v]
	r.taste.pressed.emit()
	check(A.share[v] < was, "degustacja odciąga klientów")
	check(r.taste.disabled, "następna dopiero za kilka dni")
	r.post.pressed.emit()
	check(r.post.disabled and str(r.text.text).contains("Plakaty"), str(r.text.text))
	p.fest_btn.pressed.emit()
	check(p.fest_btn.disabled and str(p.fest_text.text).contains("odespać"), str(p.fest_text.text))
	p.watch_box.button_pressed = true
	check(A.watch.on, "Krysia pilnuje")
	p.watch_keep.get_line_edit().text = "7"
	_press(p, "Ustaw", true)
	check_eq(A.watch.keep, 7.0)
	_press(p, "Wyślij towar", true)
	check_eq(ui.opened.back()[0], "region")
	A.promo = {"i": 0.0, "cat": Goods.trade_def(Game.data, "egg").cat, "from": 1.0, "until": 99.0}
	A.share[v] = 70.0
	var reg := _open("region", {"village": v})
	check(str(reg.rows.egg.price.text).contains("promocja"), str(reg.rows.egg.price.text))
	check(str(reg.agro_text.text).contains("70 na 100"), str(reg.agro_text.text))
	check(ui.errors.is_empty(), str(ui.errors))
	_stop()


## Etap 7.3: zgłoszenie do plebiscytu, tabela, drogi; zatrudnienie zarządcy, obowiązki, granice, zwolnienie; okna wyników.
func test_potega_by_buttons() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	check(_open("league").tabs == null and _open("manager").status == null, "przed otwarciem tylko wyjaśnienie")
	var ev := []
	Manager.open(Game.data, farm, ev)
	Glory.open(Game.sim.state, Game.data, farm, ev)
	var p := _open("league")
	check(p.join_row.visible)
	_press(p, "Zgłaszam gospodarstwo", true)
	check(farm.league.joined and not p.join_row.visible, str(ui.errors))
	check(str(p.head.text).contains("Komisja przyjedzie"), p.head.text)
	check_eq(p.cats.size(), 6)
	check(str(p.cats.trust.text.text).contains("Średnio 0"), p.cats.trust.text.text)
	farm.glory.steps["wealth1"] = 1.0
	p.refresh()
	check_eq([p.road_rows.wealth1.icon.text, p.road_rows.wealth2.icon.text], ["✅", "⬜"])
	var m := _open("manager")
	_press(m, "Zatrudnij", true)
	check_eq(farm.manager.person, "zenon", str(ui.errors))
	m = _open("manager") # okno przebudowuje się po zatrudnieniu
	check_eq(m.duty_boxes.size(), 7)
	check(m.duty_boxes.round.button_pressed and not m.duty_boxes.sell.button_pressed)
	m.duty_boxes.sell.button_pressed = true
	check(farm.manager.duties.sell, str(ui.errors))
	m.limit_box.item_selected.emit(3)
	check_eq(farm.manager.limit, 250.0, str(ui.errors))
	m.keep_box.item_selected.emit(0)
	check_eq(farm.manager.keep, 0.0)
	m.reserve_box.item_selected.emit(4)
	check_eq(farm.manager.reserve, 500.0)
	farm.manager.report = {"day": GameTime.day_of(Game.sim.state.time.minute, Game.data), "done": {"round": 3.0}, "bought": 12.0, "spent": 12.0, "earned": 40.0, "notes": ["limit"]}
	m.refresh()
	check(str(m.today.text).contains("Obchód: 3 sprawy") and str(m.today.text).contains("limit"), m.today.text)
	_press(m, "Zwolnij", true)
	check_eq(farm.manager.person, null)
	var rows := League.table(Game.sim.state, Game.data, farm)
	for e in [{"type": "leagueReview", "place": 1.0, "prize": Game.data.potega.league.prizes[0], "rows": rows}, {"type": "leagueReview", "place": 6.0, "prize": null, "rows": rows},
			{"type": "leagueYear", "place": 1.0, "first": true, "rows": rows}, {"type": "leagueYear", "place": 2.0, "first": false, "rows": rows}]:
		_press(_open("league_review", {"e": e}), "Zobacz tabelę", true)
		check_eq(ui.opened.back()[0], "league")
	for r in Game.data.potega.glory.roads:
		_press(_open("glory_won", {"road": r.id, "all": r.id == "brand"}), "Zobacz drogi" if r.id == "brand" else "Pozostałe drogi", true)
	check(ui.errors.is_empty(), str(ui.errors))
	_stop()


## Etap 7.1: warsztat od budowy do odbioru – stanowisko, przepisy, powtarzanie, przerwanie, słoiki, zapas.
func test_workshop_by_buttons() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	var none := _open("workshop")
	_press(none, "Postaw warsztat", true)
	check_eq(ui.opened.back()[0], "build")
	check(_find(_open("build", {"tab": "workshops"}).body, "Postaw (") != null)
	var spot: Dictionary = Land.find_free_spot(Game.sim.state, Game.data, farm, 3.0, "kitchen", {})
	farm.buildings.append(J.merged({"id": "kuchnia", "type": "kitchen", "level": 1.0}, spot))
	J.assign(farm.inventory, {"egg": 40.0, "jar": 0.0})
	var p := _open("workshop")
	check(p.title().contains("Letnia kuchnia"), p.title())
	check(p.recipe_rows.mayo.qty.get_meta("button").disabled, "bez słoików nie ma majonezu")
	_press(p, "Kup 10 słoików", true)
	check_eq(farm.inventory.jar, 10.0)
	p.refresh()
	check(not p.recipe_rows.mayo.qty.get_meta("button").disabled)
	p.repeat.button_pressed = true
	p.recipe_rows.mayo.qty.get_meta("button").pressed.emit()
	p.refresh()
	var s: Dictionary = farm.buildings.back().slots[0]
	check_eq([s.job.recipe, s.job.n, s.plan.recipe], ["mayo", 2.0, "mayo"], str(ui.errors))
	check(str(p.slot_rows[0].text.text).begins_with("Zostało"))
	_press(p, "Przerwij", true)
	check_eq([s.job, farm.inventory.egg, farm.inventory.jar], [null, 40.0, 10.0], "składniki wróciły")
	p.recipe_rows.mayo.qty.get_meta("button").pressed.emit()
	Game.sim.advance(60 * 5)
	p.refresh()
	check_eq(p.slot_rows[0].text.text, "Gotowe!")
	_press(p, "Odbierz gotowe", true)
	check_eq(farm.inventory.mayo, 8.0)
	check(s.job == null and s.plan != null, "powtarzanie czeka na słoiki")
	_press(p, "Nie powtarzaj", true)
	check(s.plan == null)
	p.keep.get_line_edit().text = "12"
	_press(p, "Ustaw", true)
	check_eq(farm.buildings.back().keep, 12.0)
	_press(p, "Rozbuduj", true)
	check_eq(farm.buildings.back().level, 2.0)
	check(ui.errors.is_empty(), str(ui.errors))
	_stop()


## Etap 6.3: konto → kredyt → oddanie części i reszty → wpłata na cel.
func test_bank_by_buttons() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	farm.cash = 400.0
	var p := _open("bank")
	if p != null:
		check(_find(p.body, "Weź kredyt") == null, "bez konta nie ma kredytu")
		_press(p, "Załóż konto", true)
		check(farm.bank.account)
		check_eq(p.plan_cards.size(), 3)
		p.slider.value_changed.emit(100.0)
		check_eq([p.amount, p.spin.value], [100.0, 100.0], "suwak i pole razem")
		p.plan_cards.short.pressed.emit()
		check_eq(p.plan, "short")
		check(str(p.summary.text).contains("Dostajesz"), p.summary.text)
		_press(p, "Weź kredyt", true)
		check_eq(farm.bank.loan.amount, 100.0, str(ui.errors))
		check_eq(farm.cash, 500.0)
		check(str(p.loan_text.text).contains("Najbliższa rata"), p.loan_text.text)
		_press(p, "Oddaj zł", true)
		check_eq(farm.bank.loan.left, 50.0)
		_press(p, "Oddaj wszystko", true)
		check(farm.bank.loan == null)
		check(_find(p.body, "Weź kredyt") != null, "można wziąć następny")
		farm.bank.bill = {"title": "Dług za most", "total": 250.0, "paid": 0.0}
		p.refresh()
		_press(p, "Wpłać zł", true)
		check_eq(farm.bank.bill.paid, 50.0)
		_press(p, "Wpłać resztę", true)
		check_eq(farm.bank.bill.paid, 250.0)
		check(_find(p.body, "Wpłać resztę") == null, "zapłacone znika")
		check(ui.errors.is_empty(), str(ui.errors))
		farm.erase("bank")
		_open("bank") # scenariusz – bez banku, samo wyjaśnienie
	_stop()


func test_story_switch() -> void:
	_start()
	var farm: Dictionary = Game.sim.player()
	var p := _open("story")
	Game.dispatch({"type": "setStory", "farmId": farm.id, "on": false})
	p.refresh()
	check(_find(p.body, "Włącz fabułę") != null, "przycisk włączenia")
	check(Story.running(farm) == null)
	_stop()
