class_name UIRoot
extends Control
## Interfejs gry (odpowiednik części „UI” z src/main.js + src/ui/*): HUD, okna, komunikaty, podpowiedzi,
## ikony uwagi, samouczek, efekty i klawiszologia. Tworzy go main.gd (ustawia `view` przed dodaniem do drzewa).
## Jedyne wejście akcji gracza: dispatch(cmd) → Game.dispatch (błąd = czerwony komunikat po polsku).
## API dla autorów okien: docs/GODOT_UI.md.

const UISettings := preload("res://ui/settings.gd")
const WebBridge := preload("res://game/web_bridge.gd")
const Hud := preload("res://ui/hud.gd")
const Toasts := preload("res://ui/toasts.gd")
const Tooltip := preload("res://ui/tooltip.gd")
const Feedback := preload("res://ui/feedback.gd")
const AttentionLayer := preload("res://ui/attention.gd")
const Tutorial := preload("res://ui/tutorial.gd")
const GameEvents := preload("res://ui/game_events.gd")
const WorldTips := preload("res://ui/world_tips.gd")
const Why := preload("res://ui/why.gd")
const ErrorLogger := preload("res://ui/error_logger.gd")

## Po ilu ms najechania pokazuje się dymek przycisku (wyszarzony i „?” – szybciej) i jak długo trzymać palec.
const TIP_MS := 400
const TIP_FAST_MS := 120
const HOLD_MS := 500

## Jedyny interfejs (dla okien i widżetów, które nie mają referencji).
static var instance: UIRoot = null

## Widok 3D (ustawia main.gd). Może być null w testach.
var view: Node = null
var windows: UIWindows
var hud: Control
var toasts: Control
var tooltip: Control
var fx: Control
var attention_layer: Control
var tutorial: Control
var events: RefCounted

## Ostatnie wejście palcem (większe przyciski, przyciski kamery) – jak body.touch w przeglądarce.
var touch := false
## "compact" | "normal" (Menu → Okna).
var density := "normal"
## Wielkość interfejsu (Menu): 0.8 / 1 / 1.2 / 1.4.
var ui_scale := 1.0
## Jakość grafiki: "auto" | "high" | "balanced" | "fast".
var quality := "auto"
## Kwoty i jajka „w locie” (monety lecą do licznika – licznik rośnie, gdy dolecą).
var hold := {"eggs": 0.0, "cash": 0.0}
## Klucze okien zdarzeń już pokazanych (zapis gry → ui.seenEvents).
var seen_events := {}
## Tryb budowy (ustawia okno budowy – kolejka okien czeka).
var build_mode := false
var debug := false

var _logger: RefCounted
var _theme_dirty := false
var _hover_info: Dictionary = {}
var _press_tip_until := 0
var _tip_raw := 0 # id kontrolki pod kursorem
var _tip_ctrl := 0 # id kontrolki, do której należy dymek
var _tip_since := 0
var _tip_checked := 0
var _tip_on := false
var _tip_dismissed := false
var _hold_at := 0 # palec na interfejsie: od kiedy i gdzie
var _hold_pos := Vector2.ZERO
var _last_error_ms := -100000
var _ui_timer := 0.0
var _panel_scripts: Array = [] # trzyma wczytane okna w pamięci


func _init() -> void:
	instance = self


func _ready() -> void:
	name = "UIRoot"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	debug = OS.is_debug_build()
	touch = OS.has_feature("mobile") or (DisplayServer.is_touchscreen_available() and not OS.has_feature("pc"))
	ui_scale = float(UISettings.get_value("ui_scale", 1.0))
	quality = str(UISettings.get_value("quality", "auto"))
	var d: Variant = UISettings.get_value("density")
	var vp := get_viewport_rect().size
	density = d if d == "compact" or d == "normal" else ("compact" if vp.x >= 1100.0 and not touch else "normal")
	theme = UITheme.build({"dense": density == "compact", "touch": touch})
	_apply_scale()
	get_viewport().size_changed.connect(_apply_scale)

	# warstwy (od spodu): HUD, ikony uwagi, samouczek, okna, komunikaty, podpowiedź, efekty
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	attention_layer = AttentionLayer.new()
	attention_layer.name = "Attention"
	add_child(attention_layer)
	tutorial = Tutorial.new()
	tutorial.name = "Tutorial"
	add_child(tutorial)
	windows = UIWindows.new()
	windows.name = "Windows"
	add_child(windows)
	windows.can_show_queued = func() -> bool: return not build_mode
	windows.on_any_close = func() -> void: get_tree().create_timer(0.25).timeout.connect(func() -> void: windows.show_next())
	toasts = Toasts.new()
	toasts.name = "Toasts"
	add_child(toasts)
	tooltip = Tooltip.new()
	tooltip.name = "Tooltip"
	add_child(tooltip)
	fx = Feedback.new()
	fx.name = "Fx"
	add_child(fx)
	events = GameEvents.new(self)

	_logger = ErrorLogger.new()
	_logger.set("on_error", func(kind: String, text: String) -> void: call_deferred("report_error", kind, text))
	OS.add_logger(_logger)

	if view != null:
		view.connect("picked", func(info: Dictionary, _p: Vector2) -> void: on_world_click(info))
		view.connect("ground_clicked", func(_pos: Vector3, _p: Vector2) -> void: on_world_click({}))
		view.connect("long_pressed", func(info: Dictionary, p: Vector2) -> void: show_press_tip(info, p))
		view.connect("hover_changed", func(info: Dictionary) -> void:
			_hover_info = info
			_update_tooltip())
		_apply_quality()
	Game.game_loaded.connect(_on_game_loaded)
	Game.sim_event.connect(_on_sim_event)
	Game.skip_changed.connect(_on_skip_changed)
	Game.ui_save_provider = func() -> Dictionary:
		var seen := seen_events.keys()
		return {"tutorialStep": tutorial.get("step"), "seenEvents": seen.slice(maxi(0, seen.size() - 50))}

	if Game.sim != null:
		_on_game_loaded()
		toast("📂 Wczytano starszy zapis. Kokoszkowo urosło: nowe gałęzie gospodarstwa w Rozwoju (🌳), króliki, pasieka i sad!" if Game.last_save.get("migratedFrom") != null
			else "📂 Wczytano zapisaną grę%s. Witaj z powrotem!" % (" (piaskownica)" if Game.slot == "sandbox" else ""), "good", 5000)
	else:
		# pierwsze uruchomienie: wieś „w tle” (nie zapisujemy jej) i ekran nowej gry
		Game.new_game({"start": "kurnik"})
		Game.started = false
		Game.set_speed(0.0)
		open_panel("newgame", {"first": true})


## Kod okien wczytany od razu, pod ekranem „Wczytuję wieś…” – inaczej każde okno zacinało grę przy pierwszym otwarciu
## (w przeglądarce 0,1–0,3 s). Wywołuje main.gd; testy i narzędzia wczytują okna dopiero, gdy są potrzebne.
func preload_panels() -> void:
	for f in ResourceLoader.list_directory("res://ui/panels"):
		if f.ends_with(".gd"):
			_panel_scripts.append(load("res://ui/panels/" + f))


func _exit_tree() -> void:
	if _logger != null:
		OS.remove_logger(_logger)
	if instance == self:
		instance = null


# ---------- skala, gęstość, dotyk, jakość ----------

## Skala interfejsu: bazowo rozciąganie Godota (canvas_items, 1280×800), ale na wąskim ekranie (telefon, tablet w pionie)
## krótszy bok ma ~820 px logicznych (a na telefonie ~400 px „jak w przeglądarce”), razy ustawienie gracza.
func _apply_scale() -> void:
	var win := get_window()
	if win == null:
		return
	var phys := Vector2(win.size)
	if phys.x <= 0.0 or phys.y <= 0.0:
		return
	var s0 := minf(phys.x / 1280.0, phys.y / 800.0)
	var dp := 1.0
	if OS.has_feature("mobile"):
		dp = maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	elif OS.has_feature("web"):
		dp = maxf(1.0, DisplayServer.screen_get_scale()) # w przeglądarce to devicePixelRatio
	var short_phys := minf(phys.x, phys.y)
	var target_short := clampf(short_phys / dp, 360.0, 820.0)
	var s := maxf(s0, short_phys / target_short) if short_phys / s0 > 820.0 else s0
	s *= ui_scale
	var f := s / s0
	if absf(win.content_scale_factor - f) > 0.001:
		win.content_scale_factor = f


func set_ui_scale(v: float) -> void:
	ui_scale = v
	UISettings.set_value("ui_scale", v)
	_apply_scale()


func set_density(mode: String, remember: bool = true) -> void:
	density = mode
	if remember:
		UISettings.set_value("density", mode)
	_rebuild_theme()


func _rebuild_theme() -> void:
	theme = UITheme.build({"dense": density == "compact", "touch": touch})
	windows.fit()


## Jakość grafiki (menu): auto = na telefonie/tablecie „balanced”, na komputerze „high”.
func set_quality(q: String) -> void:
	quality = q
	UISettings.set_value("quality", q)
	_apply_quality()


func _apply_quality() -> void:
	if view == null or view.get("day_night") == null:
		return
	var q := quality
	if q == "auto":
		q = "balanced" if OS.has_feature("mobile") or (OS.has_feature("web") and touch) else "high"
	var level: int = {"fast": 0, "balanced": 1, "high": 2}.get(q, 2)
	var dn: Object = view.get("day_night")
	if dn.has_method("apply_quality"):
		dn.call("apply_quality", level)


func toggle_fullscreen() -> void:
	var w := get_window()
	w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN else Window.MODE_FULLSCREEN


func can_fullscreen() -> bool:
	return not OS.has_feature("mobile") and not OS.has_feature("web")


func _input(event: InputEvent) -> void:
	# tablet: większe przyciski po dotknięciu palcem, zwykłe po kliknięciu myszą
	var t := touch
	if event is InputEventScreenTouch:
		t = true
		if (event as InputEventScreenTouch).pressed and _press_tip_until > 0:
			_press_tip_until = 0
			tooltip.call("hide_tip", true)
		_hold_at = 0
		if event.pressed and event.index == 0:
			_touch_tip(event.position)
	elif event is InputEventScreenDrag:
		if _hold_at > 0 and event.position.distance_to(_hold_pos) > 12.0:
			_hold_at = 0
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		t = false
		if event.pressed and not touch:
			var c := instance_from_id(_tip_ctrl) as Control if _tip_ctrl != 0 else null
			if c is BaseButton and (c as BaseButton).disabled:
				_tip_since = 0 # klik w wyszarzony przycisk = od razu powiedz, dlaczego nie działa
			elif c != null and not c.has_meta("help"):
				_tip_dismissed = true
	if t != touch:
		touch = t
		if not _theme_dirty:
			_theme_dirty = true
			_rebuild_theme.call_deferred()
			(func() -> void: _theme_dirty = false).call_deferred()


# ---------- okna ----------

## Czy jest plik okna res://ui/panels/<name>.gd.
func has_panel(panel_name: String) -> bool:
	return ResourceLoader.exists("res://ui/panels/%s.gd" % panel_name)


## Tworzy okno (bez otwierania) albo null, gdy takiego jeszcze nie ma.
func make_panel(panel_name: String, args: Dictionary = {}) -> UIPanel:
	var path := "res://ui/panels/%s.gd" % panel_name
	if not ResourceLoader.exists(path):
		return null
	var scr: Variant = load(path)
	if scr == null or not (scr as Script).can_instantiate():
		report_error("okno", "Nie da się wczytać okna „%s”." % panel_name)
		return null
	var p: Variant = (scr as Script).new()
	if not (p is UIPanel):
		return null
	var panel: UIPanel = p
	panel.ui = self
	panel.args = args
	panel.panel_name = panel_name
	panel.name = "Panel_" + panel_name
	return panel


## Otwiera okno res://ui/panels/<name>.gd z argumentami (np. open_panel("coop", {"id": "coop1"})).
## Brak okna (jeszcze nieprzeniesione) = komunikat zamiast błędu. Zwraca okno albo null.
func open_panel(panel_name: String, args: Dictionary = {}) -> UIPanel:
	var p := make_panel(panel_name, args)
	if p == null:
		toast("🚧 Okno „%s” jest jeszcze w budowie (etap 6b)." % panel_name, "info", 2500)
		return null
	windows.open(p)
	# samouczek: krok „otwórz okno …” (starts.json → doneOn: 'panelOpened', doneIf: { panel })
	var type: Variant = null
	if panel_name == "building" and Game.sim != null:
		for b in Game.sim.player().get("buildings", []):
			if b.id == args.get("id"):
				type = b.type
	tutorial.call("handle_event", {"type": "panelOpened", "panel": type if type != null else panel_name}, Game.sim.player_id() if Game.sim != null else "")
	return p


## Otwiera, a gdy to okno już jest otwarte (bez argumentów) – zamyka (klawisze I, O, K, B…).
func toggle_panel(panel_name: String, args: Dictionary = {}) -> void:
	if windows.is_open(panel_name) and args.is_empty():
		windows.close()
	else:
		open_panel(panel_name, args)


## Okno do kolejki (jak Game.queueEvent): key – pokaż raz (zapamiętane w zapisie); is_valid – czy wciąż aktualne
## (domyślnie: wieści starsze niż pół dnia gry przepadają).
func enqueue_panel(panel_name: String, args: Dictionary = {}, key: String = "", is_valid: Callable = Callable()) -> void:
	if key != "":
		if seen_events.has(key):
			return
		seen_events[key] = true
	var born: float = Game.sim.state.time.minute if Game.sim != null else 0.0
	var valid := is_valid
	if not valid.is_valid():
		valid = func() -> bool: return Game.sim != null and float(Game.sim.state.time.minute) - born < 720.0
	windows.enqueue(func() -> Variant: return make_panel(panel_name, args), valid)


## Komunikat z jednym przyciskem (messagePanel). queue = do kolejki zamiast od razu.
func message(title_text: String, text: String, button: String = "Super!", on_ok: Callable = Callable(), queue: bool = false) -> void:
	var args := {"title": title_text, "text": text, "button": button, "on_ok": on_ok}
	if queue:
		enqueue_panel("message", args)
	else:
		open_panel("message", args)


## Pytanie Tak/Nie (confirmPanel). on_yes woła się po „Tak”.
func confirm(title_text: String, text: String, on_yes: Callable, yes: String = "Tak", no: String = "Nie", back: Callable = Callable()) -> void:
	open_panel("confirm", {"title": title_text, "text": text, "on_yes": on_yes, "yes": yes, "no": no, "back": back})


# ---------- polecenia, komunikaty ----------

## Polecenie gracza (z farmId gracza). Błąd → komunikat po polsku. Okno odświeża się od razu.
func dispatch(cmd: Dictionary) -> Dictionary:
	var r: Dictionary = Game.dispatch(cmd)
	if not r.get("ok", false):
		toast("⚠️ " + UITexts.error_text(r.get("error")), "error")
	windows.refresh(true)
	return r


## Komunikat: kind "info" | "good" | "warn" | "error"; quiet – tylko do historii pod 🔔.
func toast(text: String, kind: String = "info", ms: int = 3600, quiet: bool = false) -> void:
	if toasts != null:
		toasts.call("show_toast", text, kind, ms, quiet)


## Pozycja obiektu na ekranie: {"pos": Vector2, "visible": bool} albo null (gdy widoku brak).
func screen_pos(what: Variant) -> Variant:
	if view == null or not view.has_method("screen_pos"):
		return null
	return view.call("screen_pos", what)


## Ważne zdarzenie: przerwij przewijanie i zwolnij do ×1, żeby gracz to zauważył.
func attention(reason: String) -> void:
	if not Game.skip.is_empty():
		Game.stop_skip(reason)
	elif Game.speed > 1.0:
		Game.set_speed(1.0)
		toast("🐢 Zwalniam do ×1: %s" % reason, "info", 2500, true)


func start_skip(kind: String) -> void:
	var err := Game.start_skip(kind)
	if err != "":
		toast(err, "info")
	else:
		windows.close()


func _on_skip_changed(active: bool, reason: String) -> void:
	if not active and reason != "":
		toast("⏸️ Przewijanie zatrzymane: %s" % reason, "info", 3000)
	if not active and view != null and view.has_method("sync_all"):
		view.call("sync_all")


## Etap 5.1: obchód gospodarza – proste czynności jednym kliknięciem.
func do_round() -> Dictionary:
	var r := dispatch({"type": "farmRound"})
	if not r.get("ok", false):
		return r
	var done: Dictionary = {}
	for e in r.events:
		if e.type == "farmRoundDone":
			done = e
	var notes: Array = []
	for n in done.get("notes", []):
		notes.append(UITexts.error_text(n))
	var cnt := float(done.get("done", 0.0))
	toast("🚶 Obchód: %s %s zrobione%s." % [J.str(cnt), "czynność" if cnt == 1.0 else "czynności", (" · " + ", ".join(notes)) if notes.size() > 0 else ""],
		"warn" if notes.size() > 0 else "good", 3500)
	return r


# ---------- gra: nowa, zapis, wczytanie ----------

func _on_game_loaded() -> void:
	hold = {"eggs": 0.0, "cash": 0.0}
	if Game.started:
		UISettings.set_value("slot", Game.slot)
	windows.queue.clear()
	windows.close(true)
	var ui: Variant = Game.last_save.get("ui")
	seen_events = {}
	if ui is Dictionary:
		for k in ui.get("seenEvents", []):
			seen_events[str(k)] = true
	tutorial.call("set_steps", tutorial_steps())
	tutorial.call("set_step", int(ui.get("tutorialStep", 0)) if ui is Dictionary else 0)
	hud.call("reset")
	attention_layer.call("reset")
	# etap 5.1: stary zapis z przepełnionym budynkiem – nadwyżka czeka w tymczasowym kojcu
	var p: Dictionary = Game.sim.player()
	if p.has("holdingNotice"):
		p.erase("holdingNotice")
		enqueue_panel("holding", {}, "", func() -> bool: return Game.sim.player().get("holding", []).size() > 0)
		toast("🚧 %d zwierząt nie mieściło się w budynkach – czekają w tymczasowym kojcu u sąsiada (przycisk 🚧)." % p.get("holding", []).size(), "warn", 7000)


## Tryb bieżącej gry: "free" | "scenario" | "sandbox".
func mode() -> String:
	if Game.sim == null:
		return "free"
	var m: Variant = Game.sim.state.get("mode")
	return m.get("type", "free") if m is Dictionary else "free"


func tutorial_steps() -> Array:
	var d: Dictionary = Game.data
	var dev: Variant = Game.sim.player().get("development")
	var start: String = dev.get("start", d.starts.default) if dev is Dictionary and dev.get("start") != null else d.starts.default
	var s: Variant = d.starts.starts.get(start)
	return s.get("tutorial", []) if s is Dictionary else []


## Nowa gra (etap 5). opts: {mode: free|scenario|sandbox, start, code, difficulty, customDifficulty, rivals, scenario, sandboxCash, playSeed}.
## Swobodna gra i scenariusz zapisują się w slocie "main", piaskownica w "sandbox".
func start_new_game(opts: Dictionary) -> void:
	var d: Dictionary = Game.data
	var m: String = "scenario" if opts.get("scenario") != null else opts.get("mode", "free")
	var slot := "sandbox" if m == "sandbox" else "main"
	# przejście do drugiego slotu: bieżąca gra zostaje zapisana w swoim
	if Game.sim != null and Game.slot != slot and Game.started:
		Game.save_game()
	Game.clear_save(slot)
	var seed := float(Time.get_ticks_usec() % 1000000007)
	var o := {"seed": seed, "rivals": "classic"}
	o.merge(opts, true)
	o["mode"] = m
	if o.get("code", "") == "" or o.get("code") == null:
		o["code"] = Worldgen.code_from_number(d, seed)
	if o.get("difficulty") == null:
		o.erase("difficulty")
	if o.get("customDifficulty") == null:
		o.erase("customDifficulty")
	if m == "scenario" and not o.has("playSeed"):
		o["playSeed"] = seed
	windows.close(true)
	Game.new_game(o)
	Game.set_speed(1.0)
	var dev: Variant = Game.sim.player().get("development")
	var start: Dictionary = d.starts.starts.get(dev.get("start") if dev is Dictionary and dev.get("start") != null else d.starts.default, d.starts.starts[d.starts.default])
	if m == "scenario":
		# scenariusz: zamiast samouczka – rozmowa na początek i okno celów
		tutorial.call("skip")
		var progress := UISettings.scenario_progress()
		var cur: Dictionary = progress.get(opts.scenario, {"stars": 0, "wins": 0, "tries": 0})
		cur["tries"] = float(cur.get("tries", 0)) + 1.0
		progress[opts.scenario] = cur
		UISettings.save_scenario_progress(progress)
		Game.save_game()
		open_scenario_intro()
		return
	if m == "sandbox":
		tutorial.call("skip")
	Game.save_game()
	toast("🏖️ Piaskownica! Wszystko odblokowane – buduj dla przyjemności (🔨 B, 🌳 R)." if m == "sandbox"
		else "%s Nowa gra: %s! Na początek: %s." % [start.get("icon", ""), start.get("name", ""), start.get("summary", "")], "good", 5000)


## Ekran nowej gry; opts.mode – otwórz od razu na trybie (np. "scenario" z ekranu końca scenariusza).
func open_new_game(opts: Dictionary = {}) -> void:
	open_panel("newgame", opts)


func save_game(notify: bool = false) -> bool:
	var ok := Game.save_game()
	if notify:
		toast("💾 Gra zapisana." if ok else "⚠️ Nie udało się zapisać gry.", "good" if ok else "error")
	return ok


func load_game() -> void:
	if not Game.has_save(Game.slot_path(Game.slot)):
		toast("Brak zapisanej gry.", "warn")
		return
	var err := Game.load_game()
	if err != "":
		toast("⚠️ " + err, "error")
	else:
		toast("📂 Gra wczytana.", "good")


## Przełączenie zwykła gra ⇄ piaskownica (bieżąca zostaje zapisana).
func switch_slot(slot: String) -> void:
	if slot == Game.slot:
		windows.close()
		return
	var path := Game.slot_path(slot)
	if not Game.has_save(path):
		toast("Brak takiej zapisanej gry.", "warn")
		return
	Game.save_game()
	var err := Game.load_game(path)
	if err != "":
		toast("⚠️ " + err, "error")
		return
	Game.save_game()
	toast("🏖️ Wracasz do piaskownicy." if slot == "sandbox" else "🌻 Wracasz do swojej gry.", "good")


## Opis zapisu w drugim slocie (menu): {mode, start, code, day} albo null.
func save_info(slot: String) -> Variant:
	var path := Game.slot_path(slot)
	if not Game.has_save(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var v: Variant = JSON.parse_string(f.get_as_text())
	if not (v is Dictionary) or not (v.get("state") is Dictionary):
		return {}
	var st: Dictionary = v.state
	var p: Variant = null
	for fm in st.get("farms", []):
		if fm.get("ownerType") == "player":
			p = fm
	return {"mode": st.get("mode", {}).get("type", "free") if st.get("mode") is Dictionary else "free",
		"start": p.get("development", {}).get("start") if p is Dictionary and p.get("development") is Dictionary else null,
		"code": st.get("world", {}).get("code") if st.get("world") is Dictionary else null,
		"day": floorf(float(st.get("time", {}).get("minute", 0.0)) / float(Game.data.balance.time.minutesPerDay)) + 1.0}


## Eksport zapisu do pliku (komputer: okno wyboru pliku; telefon: user://).
func export_save() -> void:
	if Game.sim == null:
		return
	var name_hint := "kokoszkowo-zapis-dzien-%s.json" % J.str(Game.sim.day())
	if WebBridge.active():
		WebBridge.download(name_hint, Game.save_text())
		toast("⬇️ Zapis pobrany – szukaj w „Pobrane”.", "good")
		return
	if OS.has_feature("mobile") or DisplayServer.get_name() == "headless":
		var path := "user://" + name_hint
		var ok := Game.save_game(path)
		toast("⬇️ Zapis w pliku: %s" % ProjectSettings.globalize_path(path) if ok else "⚠️ Nie udało się zapisać pliku.", "good" if ok else "error", 6000)
		return
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.use_native_dialog = true
	dlg.filters = PackedStringArray(["*.json ; Zapis gry"])
	dlg.current_file = name_hint
	var on_file := func(path: String) -> void:
		var ok := Game.save_game(path)
		toast("⬇️ Zapis wyeksportowany." if ok else "⚠️ Nie udało się zapisać pliku.", "good" if ok else "error")
		dlg.queue_free()
	dlg.file_selected.connect(on_file)
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(800, 520))


## Import zapisu z pliku (także z gry w przeglądarce: Menu → Eksportuj zapis do pliku).
func import_save() -> void:
	if WebBridge.active():
		WebBridge.pick_text_file(func(text: String) -> void: _import_result(Game.load_text(text)))
		return
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.use_native_dialog = true
	dlg.filters = PackedStringArray(["*.json ; Zapis gry"])
	var on_file := func(path: String) -> void:
		dlg.queue_free()
		_import_result(Game.load_game(path))
	dlg.file_selected.connect(on_file)
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(800, 520))


func _import_result(err: String) -> void:
	if err != "":
		toast("⚠️ " + err, "error")
		return
	Game.save_game()
	toast("⬆️ Zapis zaimportowany.", "good")


func restart_tutorial() -> void:
	windows.close()
	tutorial.call("set_steps", tutorial_steps())
	tutorial.call("set_step", 0)


# ---------- scenariusze (etap 5) ----------

func open_scenario_intro() -> void:
	if Game.sim == null or Game.sim.state.get("scenario") == null or not has_panel("scenario_intro"):
		return
	Game.set_speed(0.0)
	var done := func() -> void:
		Game.set_speed(1.0)
		focus_home()
	open_panel("scenario_intro", {"on_done": done})


func open_scenario() -> void:
	if Game.sim == null or Game.sim.state.get("scenario") == null:
		return
	toggle_panel("scenario")


func open_scenario_end() -> void:
	var s: Variant = Game.sim.state.get("scenario")
	if not (s is Dictionary) or s.get("result") == null:
		return
	open_panel("scenario_end", {"newBest": false, "nextId": next_scenario_id(s.id, UISettings.scenario_progress())})


## Następny scenariusz w kolejności – jeśli odblokowany.
func next_scenario_id(id: String, progress: Dictionary) -> Variant:
	var order: Array = Game.data.scenarios.order
	var i := order.find(id)
	if i < 0 or i + 1 >= order.size():
		return null
	var next: String = order[i + 1]
	return next if Scenarios.unlocked_scenarios(Game.data, progress).has(next) else null


## Koniec scenariusza: zapis postępu (najlepsze kłosy) i ekran końca.
func on_scenario_ended(e: Dictionary) -> void:
	var progress := UISettings.scenario_progress()
	var sid: String = e.scenarioId
	var cur: Dictionary = progress.get(sid, {"stars": 0, "wins": 0, "tries": 1})
	var win: bool = e.result == "win"
	var new_best: bool = win and float(e.get("stars", 0)) > float(cur.get("stars", 0))
	var had_wins := float(cur.get("wins", 0)) > 0.0
	cur["stars"] = maxf(float(cur.get("stars", 0)), float(e.get("stars", 0)) if win else 0.0)
	cur["wins"] = float(cur.get("wins", 0)) + (1.0 if win else 0.0)
	progress[sid] = cur
	UISettings.save_scenario_progress(progress)
	Game.save_game()
	var next_id: Variant = next_scenario_id(sid, progress)
	enqueue_panel("scenario_end", {"newBest": new_best, "nextId": next_id}, "scen:%s:%s" % [sid, e.result], func() -> bool: return true)
	if win and next_id != null and not had_wins:
		toast("🔓 Odblokowano scenariusz: %s!" % Scenarios.scenario_def(Game.data, next_id).name, "good", 5000)


# ---------- kotwice (samouczek, kamera) ----------

## Kotwica dymka samouczka → to, co rozumie widok (id obiektu albo nazwa miejsca).
func resolve_anchor(a: Variant) -> Variant:
	if Game.sim == null or not (a is String):
		return a
	var p: Dictionary = Game.sim.player()
	var first_of := func(types: Array) -> Variant:
		for b in p.get("buildings", []):
			if types.has(b.type):
				return b.id
		return null
	match a:
		"playerCoop":
			return p.coops[0].id if p.coops.size() > 0 else home_anchor()
		"playerGarden":
			for b in p.get("beds", []):
				if b.get("garden", false) and not b.get("patch", false):
					return b.id
			return p.beds[0].id if p.get("beds", []).size() > 0 else home_anchor()
		"playerPatch":
			for b in p.get("beds", []):
				if b.get("patch", false):
					return b.id
			return p.beds[0].id if p.get("beds", []).size() > 0 else home_anchor()
		"playerHutch":
			return J.nz(first_of.call(["hutch"]), home_anchor())
		"playerPigPen":
			return J.nz(first_of.call(["pigPen", "pigsty"]), home_anchor())
		"playerHives":
			return J.nz(first_of.call(["hive", "beePavilion"]), "hive")
	var s: String = a
	if s.begins_with("player") and s.length() > 6 and s[6] == s[6].to_upper() and s[6] != s[6].to_lower():
		var kind := s.substr(6, 1).to_lower() + s.substr(7)
		return J.nz(first_of.call([kind]), home_anchor())
	return a


## „Do mojego gospodarstwa”: kurnik, a bez kurnika – pierwszy budynek albo środek działki.
func home_anchor() -> String:
	var p: Dictionary = Game.sim.player()
	if p.coops.size() > 0:
		return p.coops[0].id
	if p.get("buildings", []).size() > 0:
		return p.buildings[0].id
	return "plot:%s" % p.get("plotId", "plot1")


func focus_home() -> void:
	if view != null and view.has_method("focus_on"):
		view.call("focus_on", home_anchor(), 46.0)


# ---------- świat 3D: klik, podpowiedź, przytrzymanie ----------

## Klik w świecie (info jak userData.pick w JS). Puste info = klik w ziemię → zamknij zwykłe okno.
func on_world_click(info: Dictionary) -> void:
	if Game.sim == null:
		return
	if build_mode:
		return # tryb budowy: klik obsługuje pasek budowy (ui/panels/p2_build_mode.gd – stawia albo przenosi podgląd)
	if info.is_empty():
		if not windows.current.is_empty() and not windows.blocking:
			windows.close()
		return
	if windows.blocking:
		return
	events.call("world_click", info)


func show_press_tip(info: Dictionary, pos: Vector2) -> void:
	if info.is_empty() or Game.sim == null:
		return
	var text: String = WorldTips.tip_for(self, info)
	if text == "":
		return
	_press_tip_until = Time.get_ticks_msec() + 3500
	tooltip.call("show_tip", text, pos - Vector2(0, 60))
	Input.vibrate_handheld(12)


# ---------- dymki przycisków („czego brakuje”, „?”) ----------
# Zamiast podpowiedzi Godota (project.godot → gui/timers/tooltip_delay_sec): ta sama ramka co nad światem, tekst się zawija,
# dymek płynnie jedzie za kursorem, a na tablecie działa po stuknięciu (wyszarzony przycisk, „?”) i przytrzymaniu (reszta).

## Najbliższa kontrolka z dymkiem: ta pod kursorem albo jej rodzic (karta, wiersz). Przycisk bez opisu nie bierze opisu rodzica.
func _with_tip(c: Control) -> Control:
	while c != null and c != self:
		if Why.tip_of(c) != "":
			return c
		if c is BaseButton:
			return null
		c = c.get_parent() as Control
	return null


## Co jest pod punktem ekranu (dla palca – wtedy nie ma „najechania”). Sprawdza najpierw okna, potem pasek.
func control_at(pos: Vector2) -> Control:
	for layer: Node in [windows, hud]:
		var c := _find_at(layer, pos)
		if c != null:
			return c
	return null


func _find_at(node: Node, pos: Vector2) -> Control:
	var c := node as Control
	var inside := false
	if c != null:
		if not c.visible:
			return null
		inside = c.get_global_rect().has_point(pos)
		if c.clip_contents and not inside:
			return null
	for i in range(node.get_child_count() - 1, -1, -1):
		var found := _find_at(node.get_child(i), pos)
		if found != null:
			return found
	return c if inside and c.mouse_filter != Control.MOUSE_FILTER_IGNORE else null


func _touch_tip(pos: Vector2) -> void:
	var c := control_at(pos)
	if c is BaseButton and (c as BaseButton).disabled:
		touch = true
		show_tip_of(c)
	elif c != null:
		_hold_at = Time.get_ticks_msec()
		_hold_pos = pos


## Pokazuje dymek kontrolki od razu (stuknięcie w „?” albo w wyszarzony przycisk). Palcem: znika przy następnym dotknięciu albo po chwili.
func show_tip_of(c: Control) -> void:
	c = _with_tip(c)
	if c == null:
		return
	if not touch:
		_tip_since = 0
		_tip_dismissed = false
		return
	var text := Why.tip_of(c)
	_press_tip_until = Time.get_ticks_msec() + 2500 + text.length() * 60
	var r := c.get_global_rect()
	tooltip.call("show_tip", text, Vector2(r.position.x - 18.0, r.end.y - 14.0), false, 320.0)


func _update_control_tip() -> void:
	var now := Time.get_ticks_msec()
	if _hold_at > 0 and now - _hold_at >= HOLD_MS:
		_hold_at = 0
		var h := _with_tip(control_at(_hold_pos))
		if h != null:
			if h is BaseButton and not (h as BaseButton).disabled: # przytrzymanie tylko czyta opis – puszczenie palca nie naciska
				(h as BaseButton).disabled = true
				(h as BaseButton).disabled = false
			show_tip_of(h)
	if touch:
		_tip_ctrl = 0
		_tip_raw = 0
		_tip_on = false
		return
	var raw := get_viewport().gui_get_hovered_control()
	var raw_id := raw.get_instance_id() if raw != null else 0
	if raw_id != _tip_raw or now - _tip_checked >= 200:
		_tip_raw = raw_id
		_tip_checked = now
		var c := _with_tip(raw)
		var id := c.get_instance_id() if c != null else 0
		if id != _tip_ctrl:
			_tip_ctrl = id
			_tip_since = now
			_tip_dismissed = false
		if _tip_on and (c == null or _tip_dismissed):
			_tip_on = false
			tooltip.call("hide_tip", false)
		elif _tip_on:
			tooltip.call("show_tip", Why.tip_of(c), get_viewport().get_mouse_position(), true, 320.0)
	if _tip_ctrl == 0 or _tip_on or _tip_dismissed:
		if _tip_dismissed and _tip_on:
			_tip_on = false
			tooltip.call("hide_tip", true)
		return
	var t := instance_from_id(_tip_ctrl) as Control
	if t == null:
		return
	var fast: bool = t.has_meta("help") or (t is BaseButton and (t as BaseButton).disabled)
	if now - _tip_since >= (TIP_FAST_MS if fast else TIP_MS):
		_tip_on = true
		tooltip.call("show_tip", Why.tip_of(t), get_viewport().get_mouse_position(), true, 320.0)


func _update_tooltip() -> void:
	if _press_tip_until > Time.get_ticks_msec():
		return
	_press_tip_until = 0
	if _tip_on:
		return # dymek przycisku (_update_control_tip)
	if not windows.current.is_empty() or _hover_info.is_empty() or Game.sim == null or touch:
		tooltip.call("hide_tip", not windows.current.is_empty()) # między obiektami chowa się z małym opóźnieniem (bez migania)
		return
	if get_viewport().gui_get_hovered_control() != null or (view != null and view.camera.dragging()):
		tooltip.call("hide_tip", true) # kursor na pasku / przycisku albo przesuwanie mapy
		return
	var text: String = WorldTips.tip_for(self, _hover_info)
	if text == "":
		tooltip.call("hide_tip", false)
	else:
		tooltip.call("show_tip", text, get_viewport().get_mouse_position(), true)


# ---------- zdarzenia gry ----------

func _on_sim_event(e: Dictionary) -> void:
	tutorial.call("handle_event", e, Game.sim.player_id())
	events.call("handle", e)


# ---------- pętla ----------

func _process(dt: float) -> void:
	if Game.sim == null:
		return
	windows.top_inset = hud.call("bottom")
	windows.tick(dt)
	_update_control_tip()
	_ui_timer -= dt
	if _ui_timer <= 0.0:
		_ui_timer = 0.2
		_update_tooltip()
		windows.show_next()


# ---------- klawiatura (main.js → bindKeys) ----------

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or Game.sim == null:
		return
	var handled := true
	var key := k.keycode
	if key == KEY_F9:
		if debug:
			toggle_panel("debug")
	elif key == KEY_ESCAPE:
		if hud.call("close_popups"):
			pass
		elif not windows.current.is_empty():
			if not windows.blocking:
				windows.close()
		else:
			open_panel("menu")
	elif windows.blocking:
		handled = false
	elif key == KEY_SPACE:
		Game.set_speed(Game.last_speed if Game.speed == 0.0 else 0.0)
	elif key == KEY_1:
		Game.set_speed(1.0)
	elif key == KEY_2:
		Game.set_speed(2.0)
	elif key == KEY_3:
		Game.set_speed(4.0)
	elif key == KEY_4:
		Game.set_speed(8.0)
	elif key == KEY_I:
		toggle_panel("stats")
	elif key == KEY_O:
		toggle_panel("orders")
	elif key == KEY_K:
		toggle_panel("skills")
	elif key == KEY_R and not build_mode:
		toggle_panel("development")
	elif key == KEY_B:
		toggle_panel("build")
	elif key == KEY_P:
		toggle_panel("field")
	elif key == KEY_G:
		toggle_panel("farm")
	elif key == KEY_M:
		toggle_panel("town")
	elif key == KEY_N:
		toggle_panel("region")
	elif key == KEY_V:
		if events.call("has_league"):
			toggle_panel("league")
	elif key == KEY_X:
		toggle_panel("bank")
	elif key == KEY_Z:
		events.call("open_story")
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


# ---------- błędy ----------

## Błąd gry/interfejsu (z dziennika Godota): do dziennika problemów, zapis gry i mały komunikat (najwyżej co 5 s).
func report_error(kind: String, text: String) -> void:
	Game.log_problem(kind, text)
	var now := Time.get_ticks_msec()
	if now - _last_error_ms < 5000:
		return
	_last_error_ms = now
	if view != null and view.get("camera") != null and view.camera.has_method("reset_gestures"):
		view.camera.reset_gestures()
	windows.sweep()
	var saved := Game.save_game()
	toast("⚠️ Coś poszło nie tak – zapisano grę." if saved else "⚠️ Coś poszło nie tak.", "error", 4000)
