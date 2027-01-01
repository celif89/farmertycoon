extends Control
## Górny pasek (src/ui/hud.js): pigułki z liczbami (gotówka, poziom, reputacja, data, pogoda), drugi rząd – „dobytek”
## (zwierzęta i wszystkie zapasy, ui/estate.gd),
## prędkość czasu, „Przewiń do…”, przyciski okien (każdy skrót klawiszowy ma przycisk) i panel „📌 Na dziś”
## (cel, sprawy, targ, zamówienia, licytacja, pomocnicy). Na dotyku – przyciski kamery w lewym dolnym rogu.
## Pasek zawija się na wąskim ekranie (tablet w pionie, telefon); okna zaczynają się pod nim (bottom()).

const UISettings := preload("res://ui/settings.gd")
const Estate := preload("res://ui/estate.gd")
const Region := preload("res://sim/region.gd")
const Story := preload("res://sim/story.gd")
const Bank := preload("res://sim/bank.gd")
const Deals := preload("res://sim/deals.gd")
const Processing := preload("res://sim/processing.gd")
const Agromax := preload("res://sim/agromax.gd")
const League := preload("res://sim/league.gd")
const Manager := preload("res://sim/manager.gd")

var ui: Node
var bar: PanelContainer
var flow: HFlowContainer
## Drugi rząd paska: dobytek. Co się nie mieści w dozwolonych linijkach, chowa się pod „+N” (okno magazynów).
var estate: HFlowContainer
var estate_more: Button
var _estate_ids: Array = []
var _estate_hidden: Array = []
## Rzeczy z dobytku, które na coś czekają (rójka, dojrzałe owoce, resztki, kojec) – licznik świeci na złoto.
var _alert := {}
var pills := {}
var btns := {}
var branch_btns := {}
var speed_btns := {}
var xp_bar: ProgressBar
var debug_speed: Label
var skip_menu: PanelContainer
var bell: PanelContainer
var bell_list: VBoxContainer
var side: PanelContainer
var side_body: VBoxContainer
var side_toggle: Label
var goal_head: Label
var goal_title: Label
var goal_bar: ProgressBar
var goal_block: VBoxContainer
var story_block: VBoxContainer
var story_line: Label
var deals_block: VBoxContainer
var deals_list: VBoxContainer
var events_line: VBoxContainer
var market_line: Label
var orders_list: VBoxContainer
var auction_line: VBoxContainer
var helper_line: VBoxContainer
var cam_box: VBoxContainer
var cam_touch: Array = []

var _sig := {}
var _timer := 0.0
var _t := 0.0
var _collapsed := false
## Na telefonie panel „Na dziś” jest domyślnie zwinięty (dopóki gracz go sam nie rozwinie).
var _user_toggled := false


func _ready() -> void:
	ui = get_parent()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_collapsed = UISettings.get_value("side_collapsed", false) == true
	_build_bar()
	_build_side()
	_build_popups()
	_build_camera()


func reset() -> void:
	_sig.clear()
	_timer = 0.0


# ---------- budowa ----------

func _pill(id: String, icon: String, tip: String, on_click: Callable = Callable(), parent: Control = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "HudPill"
	p.tooltip_text = tip
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var ic := UIKit.label(icon, "HudIcon")
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(ic)
	var v := UIKit.label("–", "HudValue")
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(v)
	var u := UIKit.label("", "HudUnit")
	u.mouse_filter = Control.MOUSE_FILTER_IGNORE
	u.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	u.visible = false
	h.add_child(u)
	p.set_meta("icon", ic)
	p.set_meta("value", v)
	p.set_meta("unit", u)
	if on_click.is_valid():
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		p.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				on_click.call())
	pills[id] = p
	(parent if parent != null else flow).add_child(p)
	return p


func _btn(id: String, text: String, tip: String, on_press: Callable, variation: String = "HudButton") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(on_press)
	b.set_meta("base", variation)
	btns[id] = b
	flow.add_child(b)
	return b


func _build_bar() -> void:
	bar = PanelContainer.new()
	bar.name = "Bar"
	bar.theme_type_variation = "HudBar"
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bar)
	flow = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 6)
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(rows)
	rows.add_child(flow)
	estate = HFlowContainer.new()
	estate.add_theme_constant_override("h_separation", 4)
	estate.add_theme_constant_override("v_separation", 4)
	estate.alignment = FlowContainer.ALIGNMENT_CENTER
	rows.add_child(estate)
	estate_more = Button.new()
	estate_more.theme_type_variation = "HudButton"
	estate_more.focus_mode = Control.FOCUS_NONE
	estate_more.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	estate_more.visible = false
	estate_more.pressed.connect(func() -> void: ui.open_panel("farm", {"tab": "store"}))
	estate.add_child(estate_more)
	_btn("mode", "", "Scenariusz – cele i postęp", func() -> void: ui.open_scenario(), "HudChip").visible = false
	_pill("cash", "💰", "Gotówka", func() -> void: ui.open_panel("stats", {"tab": "finance"}))
	var lv := _pill("level", "⭐", "Poziom gospodarza i doświadczenie (PD). Kliknij – umiejętności (K)", func() -> void: ui.toggle_panel("skills"))
	xp_bar = UIKit.meter(0.0, "", 7.0)
	xp_bar.custom_minimum_size = Vector2(38, 7)
	xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(lv.get_child(0) as HBoxContainer).add_child(xp_bar)
	_pill("rep", "🤝", "Reputacja (0–100)")
	_pill("clock", "☀️", "Kalendarz")
	_pill("weather", "⛅", "Pogoda – kliknij, aby zobaczyć prognozę", func() -> void: ui.open_panel("farm", {"tab": "weather"}))
	# prędkość czasu
	var sp := PanelContainer.new()
	var sp_box := UITheme.box(UITheme.WOOD_DARK, 10, 0, Color.TRANSPARENT, Vector4(3, 3, 3, 3))
	sp.add_theme_stylebox_override("panel", sp_box)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 3)
	sp.add_child(sh)
	for s in [[0.0, "❚❚", "Pauza (Spacja)"], [1.0, "▶", "×1 (klawisz 1)"], [2.0, "▶▶", "×2 (klawisz 2)"], [4.0, "×4", "×4 (klawisz 3)"], [8.0, "×8", "×8 (klawisz 4)"]]:
		var b := Button.new()
		b.text = s[1]
		b.tooltip_text = s[2]
		b.theme_type_variation = "SpeedButton"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.x = 36
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var spd: float = s[0]
		b.pressed.connect(func() -> void: Game.set_speed(spd))
		sh.add_child(b)
		speed_btns[spd] = b
	debug_speed = UIKit.label("", "Bold")
	debug_speed.add_theme_color_override("font_color", Color.WHITE)
	debug_speed.visible = false
	sh.add_child(debug_speed)
	flow.add_child(sp)
	_btn("skip", "⏭", "Przewiń do… (rano / targ / wylęg)", func() -> void: _toggle_popup(skip_menu, btns.skip))
	_btn("orders", "📜", "Zamówienia mieszkańców (O)", func() -> void: ui.toggle_panel("orders"))
	_btn("dev", "🌳", "Rozwój gospodarstwa – gałęzie i szczeble (R)", func() -> void: ui.toggle_panel("development"))
	_btn("round", "🚶", "Obchód – zbierz, nakarm, napój, posprzątaj tam, gdzie nie ma pomocnika", func() -> void: ui.do_round()).visible = false
	_btn("attn", "❗", "Co wymaga uwagi – przyciemnia mapę, zostają ikony „!” (stuknij ikonę = akcja)", func() -> void: ui.attention_layer.call("set_filter", not ui.attention_layer.get("filter")))
	_btn("field", "🌾", "Pole – zagony, łąki, kolejka prac (P)", func() -> void: ui.toggle_panel("field"))
	_btn("farm", "🏡", "Gospodarstwo – magazyny, mleko, pogoda, budynki (G)", func() -> void: ui.toggle_panel("farm"))
	_btn("town", "🏘️", "Miasteczko – skup, paliwo, maszyny (M)", func() -> void: ui.toggle_panel("town"))
	_btn("region", "🗺️", "Okolica – sąsiednie wsie, ceny i wysyłka towaru (N)", func() -> void: ui.toggle_panel("region"))
	_btn("bank", "🏦", "Bank – konto, kredyt i raty (X)", func() -> void: ui.toggle_panel("bank"))
	_btn("story", "📓", "Zeszyt dziadka – fabuła (Z)", func() -> void: ui.events.call("open_story"))
	_btn("helper", "👨‍🌾", "Pomocnicy", func() -> void: ui.toggle_panel("helper"))
	# króliki, świnka, pasieka, sad i kojec otwierają się z rzędu „dobytek” (te same znaki – bez podwójnych przycisków)
	for bb in [["garden", "🥕", "Ogródek – grządki, podlewanie, zbiór"], ["workshop", "🍲", "Warsztaty – własne wyroby"], ["agromax", "🏬", "AGROMAX – kto gdzie kupuje, gazetka, degustacje"], ["league", "🏆", "Gospodarz Roku – plebiscyt i drogi do potęgi (V)"], ["manager", "🗝️", "Zarządca – obowiązki, granice, raport"], ["stand", "🧺", "Stoisko przy drodze"]]:
		var kind: String = bb[0]
		var b := _btn("branch_" + kind, bb[1], bb[2], func() -> void: ui.events.call("open_branch", kind))
		b.visible = false
		branch_btns[kind] = b
	_btn("book", "📖", "Księga zwierząt", func() -> void: ui.toggle_panel("book"))
	_btn("stats", "📊", "Statystyki (I)", func() -> void: ui.toggle_panel("stats"))
	_btn("build", "🔨", "Budowa (B)", func() -> void: ui.toggle_panel("build"))
	_btn("board", "📋", "Tablica ogłoszeń – ranking", func() -> void: ui.toggle_panel("board"))
	_btn("bell", "🔔", "Powiadomienia", func() -> void: _toggle_bell())
	_btn("menu", "☰", "Menu (Esc)", func() -> void: ui.toggle_panel("menu"))


func _side_block(parent: Control, title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	var h := UIKit.label(title.to_upper(), "Small")
	h.name = "Head"
	h.add_theme_font_override("font", UITheme.font("black"))
	h.add_theme_font_size_override("font_size", 10)
	v.add_child(h)
	parent.add_child(v)
	return v


func _build_side() -> void:
	side = PanelContainer.new()
	side.name = "Today"
	side.theme_type_variation = "SideCard"
	side.mouse_filter = Control.MOUSE_FILTER_STOP
	side.custom_minimum_size.x = 250
	add_child(side)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	side.add_child(v)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var ht := UIKit.label("📌 Na dziś", "Bold")
	ht.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ht.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(ht)
	side_toggle = UIKit.label("▸" if _collapsed else "▾", "Bold")
	side_toggle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(side_toggle)
	head.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_toggle_side())
	v.add_child(head)
	side_body = VBoxContainer.new()
	side_body.add_theme_constant_override("separation", 6)
	side_body.visible = not _collapsed
	v.add_child(side_body)
	goal_block = _side_block(side_body, "Cel")
	goal_head = goal_block.get_node("Head")
	goal_title = UIKit.para("", "")
	goal_title.add_theme_font_size_override("font_size", 13)
	goal_block.add_child(goal_title)
	goal_bar = UIKit.meter(0.0, "MeterGreen", 8.0)
	goal_block.add_child(goal_bar)
	goal_block.mouse_filter = Control.MOUSE_FILTER_STOP
	goal_block.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and ui.mode() == "scenario":
			ui.open_scenario())
	deals_block = _side_block(side_body, "Umowy i sprawy")
	deals_list = VBoxContainer.new()
	deals_list.add_theme_constant_override("separation", 3)
	deals_block.add_child(deals_list)
	story_block = _side_block(side_body, "Zeszyt dziadka")
	story_line = UIKit.para("", "")
	story_line.add_theme_font_size_override("font_size", 13)
	story_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	story_block.add_child(story_line)
	story_block.mouse_filter = Control.MOUSE_FILTER_STOP
	story_block.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	story_block.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			ui.events.call("open_story"))
	events_line = VBoxContainer.new()
	side_body.add_child(events_line)
	var mk := _side_block(side_body, "Targ")
	market_line = UIKit.label("", "")
	market_line.add_theme_font_size_override("font_size", 13)
	mk.add_child(market_line)
	var ob := _side_block(side_body, "Zamówienia")
	orders_list = VBoxContainer.new()
	orders_list.add_theme_constant_override("separation", 2)
	ob.add_child(orders_list)
	auction_line = VBoxContainer.new()
	side_body.add_child(auction_line)
	helper_line = VBoxContainer.new()
	side_body.add_child(helper_line)


func _build_popups() -> void:
	skip_menu = PanelContainer.new()
	skip_menu.theme_type_variation = "Menu"
	skip_menu.visible = false
	skip_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	skip_menu.add_child(v)
	for s in [["morning", "🌅 Do rana (6:00)"], ["market", "🧺 Do najbliższego targu"], ["hatch", "🐣 Do końca wylęgu"]]:
		var kind: String = s[0]
		var b := UIKit.button(s[1], func() -> void:
			skip_menu.visible = false
			ui.start_skip(kind), "soft")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(b)
	var n := UIKit.para("Przewijanie zatrzyma się samo, gdy wydarzy się coś ważnego.", "Note")
	n.custom_minimum_size.x = 200
	v.add_child(n)
	add_child(skip_menu)
	bell = PanelContainer.new()
	bell.theme_type_variation = "BellPanel"
	bell.visible = false
	bell.mouse_filter = Control.MOUSE_FILTER_STOP
	bell.custom_minimum_size = Vector2(320, 0)
	var bv := VBoxContainer.new()
	bell.add_child(bv)
	var bh := HBoxContainer.new()
	var bt := UIKit.label("🔔 Ostatnie wieści", "Bold")
	bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(bt)
	var bx := Button.new()
	bx.text = "×"
	bx.theme_type_variation = "WinClose"
	bx.custom_minimum_size = Vector2(28, 28)
	bx.focus_mode = Control.FOCUS_NONE
	bx.pressed.connect(func() -> void: bell.visible = false)
	bh.add_child(bx)
	bv.add_child(bh)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE # nie AUTO – patrz window_frame.gd
	sc.custom_minimum_size.y = 120
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bv.add_child(sc)
	bell_list = VBoxContainer.new()
	bell_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(bell_list)
	add_child(bell)


func _build_camera() -> void:
	cam_box = VBoxContainer.new()
	cam_box.name = "Camera"
	cam_box.add_theme_constant_override("separation", 6)
	cam_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cam_box)
	var cam := func(label: String, tip: String, fn: Callable, touch_only: bool) -> void:
		var b := Button.new()
		b.text = label
		b.tooltip_text = tip
		b.theme_type_variation = "CamButton"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(48, 48)
		b.pressed.connect(fn)
		cam_box.add_child(b)
		if touch_only:
			cam_touch.append(b)
	cam.call("+", "Przybliż", func() -> void: _camera("zoom_by", 0.7), true)
	cam.call("−", "Oddal", func() -> void: _camera("zoom_by", 1.4), true)
	cam.call("↺", "Obróć w lewo (Q)", func() -> void: _camera("rotate_by", -1), true)
	cam.call("↻", "Obróć w prawo (E)", func() -> void: _camera("rotate_by", 1), true)
	cam.call("🏠", "Do mojego gospodarstwa", func() -> void: ui.focus_home(), true)
	if ui.can_fullscreen():
		cam.call("⛶", "Pełny ekran", func() -> void: ui.toggle_fullscreen(), true)
	if ui.debug:
		cam.call("🛠️", "Panel testowy (F9)", func() -> void: ui.toggle_panel("debug"), false)


func _camera(method: String, arg: Variant) -> void:
	var v: Node = ui.view
	if v == null or v.get("camera") == null:
		return
	var c: Object = v.get("camera")
	if c.has_method(method):
		c.call(method, arg)


# ---------- popupy ----------

func _toggle_popup(p: Control, anchor: Control) -> void:
	p.visible = not p.visible
	if p.visible:
		_place_popup(p, anchor)


func _place_popup(p: Control, anchor: Control) -> void:
	p.reset_size()
	var r := anchor.get_global_rect()
	var x := clampf(r.end.x - p.size.x, 6.0, size.x - p.size.x - 6.0)
	p.position = Vector2(x, r.end.y + 6.0)


func _toggle_bell() -> void:
	bell.visible = not bell.visible
	if bell.visible:
		ui.toasts.call("mark_read")
		_render_bell()
		bell.size.y = minf(size.y * 0.6, 460.0)
		_place_popup(bell, btns.bell)
		bell.size.y = minf(size.y * 0.6, 460.0)


func _render_bell() -> void:
	UIKit.clear(bell_list)
	var hist: Array = ui.toasts.get("history")
	if hist.is_empty():
		bell_list.add_child(UIKit.para("Na razie cisza.", "Note"))
		return
	for h in hist:
		var r := UIKit.rich("[color=#7a5e48][font_size=10]%s[/font_size][/color]  %s" % [UITexts.bb(h.when), UITexts.bb(h.text)])
		var col: Variant = {"error": UITheme.RED, "good": UITheme.GREEN_DARK}.get(h.kind)
		if col != null:
			r.add_theme_color_override("default_color", col)
		r.add_theme_font_size_override("normal_font_size", 12)
		bell_list.add_child(r)
		var sep := UIKit.hsep()
		sep.custom_minimum_size.y = 4
		bell_list.add_child(sep)


## Esc: zamyka rozwinięte menu przewijania albo dzwonek. true = coś zamknięto.
func close_popups() -> bool:
	var any := skip_menu.visible or bell.visible
	skip_menu.visible = false
	bell.visible = false
	return any


func _toggle_side() -> void:
	_user_toggled = true
	_collapsed = side_body.visible
	side_body.visible = not _collapsed
	side_toggle.text = "▸" if _collapsed else "▾"
	UISettings.set_value("side_collapsed", _collapsed)


func _unhandled_input(event: InputEvent) -> void:
	# klik poza menu przewijania chowa je
	if (event is InputEventMouseButton and event.pressed) and skip_menu.visible and not skip_menu.get_global_rect().has_point(event.position):
		skip_menu.visible = false


# ---------- dla innych ----------

## Dolna krawędź paska (okna i panel „Na dziś” zaczynają się pod nim).
func bottom() -> float:
	return bar.position.y + bar.size.y if bar != null else 60.0


## Podskok licznika (gdy doleci jajko / moneta): "cash" | "eggs" | "feed" | "hens" | "level".
func bump(which: String) -> void:
	var p: Control = pills.get(which)
	if p == null or not p.visible:
		return
	p.pivot_offset = p.size / 2.0
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector2(1.18, 1.18), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	p.theme_type_variation = "HudPillBump"
	get_tree().create_timer(0.3).timeout.connect(func() -> void: p.theme_type_variation = "HudPill")


## Punkt docelowy lecących monet/jajek (środek ikony licznika).
func anchor(which: String) -> Vector2:
	var p: Control = pills.get(which, pills.cash)
	if not p.visible:
		p = pills.cash
	var r := p.get_global_rect()
	return Vector2(r.position.x + 16.0, r.position.y + r.size.y / 2.0) - get_global_rect().position


# ---------- odświeżanie ----------

func _process(dt: float) -> void:
	_layout()
	_t += dt
	if Game.sim == null:
		return
	# pulsowanie obchodu i dzwonka
	var rb: Button = btns.round
	if rb.get_meta("pulse", false):
		var k := 0.5 + 0.5 * sin(_t * 3.5)
		rb.self_modulate = Color(1.0, 1.0 - 0.18 * k, 1.0 - 0.35 * k)
		rb.pivot_offset = rb.size / 2.0
		rb.scale = Vector2.ONE * (1.0 + 0.06 * k)
	elif rb.scale != Vector2.ONE:
		rb.scale = Vector2.ONE
		rb.self_modulate = Color.WHITE
	_timer -= dt
	if _timer > 0.0:
		return
	_timer = 0.2
	_update()


func _layout() -> void:
	var vp := size
	var narrow := vp.x < 721.0
	var top := 6.0 if narrow else 10.0
	var max_w := vp.x - (12.0 if narrow else 20.0)
	var natural := 0.0
	var n := 0
	for c in flow.get_children():
		if (c as Control).visible:
			natural += (c as Control).get_combined_minimum_size().x
			n += 1
	natural = maxf(natural + 4.0 * maxf(0, n - 1), _estate_width()) + bar.get_theme_stylebox("panel").get_minimum_size().x + 2.0
	_estate_room = max_w - bar.get_theme_stylebox("panel").get_minimum_size().x - 2.0
	var w := minf(natural, max_w)
	bar.size = Vector2(w, 0)
	bar.size = Vector2(w, bar.get_combined_minimum_size().y)
	bar.position = Vector2(roundf((vp.x - w) / 2.0), top)
	# panel „Na dziś”: pod paskiem po prawej; na wąskim ekranie – w prawym dolnym rogu
	var sw := 220.0 if vp.x < 900.0 else 250.0
	var phone := vp.x < 500.0
	var want_collapsed := _collapsed or (phone and not _user_toggled)
	if side_body.visible == want_collapsed:
		side_body.visible = not want_collapsed
		side_toggle.text = "▸" if want_collapsed else "▾"
	side.custom_minimum_size.x = sw
	side.size = Vector2(sw, 0)
	var sh := side.get_combined_minimum_size().y
	side.size.y = sh
	if narrow:
		side.position = Vector2(vp.x - sw - 8.0, vp.y - sh - 8.0)
	else:
		side.position = Vector2(vp.x - sw - 8.0, bottom() + 6.0)
	# przyciski kamery: lewy dolny róg
	for b in cam_touch:
		(b as Control).visible = ui.touch
	cam_box.size = cam_box.get_combined_minimum_size()
	cam_box.position = Vector2(10.0, vp.y - cam_box.size.y - 10.0)
	if skip_menu.visible:
		_place_popup(skip_menu, btns.skip)
	if bell.visible:
		var bh := minf(vp.y * 0.6, 460.0)
		bell.size = Vector2(minf(320.0, vp.x - 12.0), bh)
		var r: Rect2 = (btns.bell as Control).get_global_rect()
		bell.position = Vector2(clampf(r.end.x - bell.size.x, 6.0, vp.x - bell.size.x - 6.0), r.end.y + 6.0)


func _set_pill(id: String, value: String, unit: String = "", icon: String = "") -> void:
	var p: Control = pills[id]
	UIKit.set_text(p.get_meta("value"), value)
	var u: Label = p.get_meta("unit")
	UIKit.set_text(u, unit)
	u.visible = unit != ""
	if icon != "":
		UIKit.set_text(p.get_meta("icon"), icon)


func _show(node: CanvasItem, on: bool) -> void:
	if node.visible != on:
		node.visible = on


func _variation(b: Button, v: String) -> void:
	if b.theme_type_variation != v:
		b.theme_type_variation = v


func _update() -> void:
	var st: Dictionary = Game.sim.state
	var d: Dictionary = Game.data
	var farm: Dictionary = Game.sim.player()
	var minute: float = float(st.time.minute) + clampf(Game.acc, 0.0, 1.0)
	var speed := Game.speed
	# etap 5.1: obchód i licznik spraw wymagających uwagi
	var round_on := Progression.is_unlocked(d, farm, d.automation.round.unlock)
	_show(btns.round, round_on)
	var attn: int = ui.attention_layer.call("count")
	UIKit.set_text(btns.attn, "❗%d" % attn if attn > 0 else "❗")
	_variation(btns.attn, "HudButtonActive" if ui.attention_layer.get("filter") else "HudButton")
	(btns.round as Button).set_meta("pulse", round_on and attn > 0)
	# gotówka (minus monety jeszcze w locie)
	var cash: float = float(farm.cash) - float(ui.hold.cash)
	# od 10 000 zł bez groszy (dokładna kwota w podpowiedzi) – miejsce na pasku jest cenne
	_set_pill("cash", UITexts.zl(floorf(cash)).replace(",00", "") if cash >= 10000.0 else UITexts.zl(cash))
	pills.cash.tooltip_text = "Gotówka: %s" % UITexts.zl(cash)
	(pills.cash.get_meta("value") as Label).add_theme_color_override("font_color", UITheme.RED if float(farm.cash) < 0.0 else UITheme.INK)
	_update_estate(d, farm)
	var lp := Progression.level_progress(d, farm)
	_set_pill("level", J.str(lp.level))
	xp_bar.value = clampf(float(lp.into) / maxf(1.0, float(lp.need)), 0.0, 1.0)
	var sp: float = float(farm.get("skillPoints", 0.0))
	pills.level.tooltip_text = "Poziom %s: %s/%s PD%s" % [J.str(lp.level), J.str(lp.into), J.str(lp.need), (" · %s pkt umiejętności do wydania (K)" % J.str(sp)) if sp > 0.0 else ""]
	pills.level.theme_type_variation = "HudPill"
	pills.level.self_modulate = Color(1.0, 0.93 + 0.07 * sin(_t * 4.0), 0.7 + 0.3 * sin(_t * 4.0)) if sp > 0.0 else Color.WHITE
	var dev: Variant = farm.get("development")
	var dev_pts: float = float(dev.get("points", 0.0)) if dev is Dictionary else 0.0
	_variation(btns.dev, "HudButtonGlow" if dev_pts > 0.0 else "HudButton")
	btns.dev.tooltip_text = "Rozwój gospodarstwa (R)%s" % ((" · %s pkt rozwoju do wydania" % J.str(dev_pts)) if dev_pts > 0.0 else "")
	_set_pill("rep", J.str(J.round(float(farm.reputation))))
	var cal: Dictionary = GameTime.calendar_of(minute, d)
	var season: Dictionary = cal.season
	var night: bool = cal.hour < season.sunrise or cal.hour >= float(season.sunset) + 0.5
	_set_pill("clock", "%s %s" % [d.balance.time.weekdaysShort[int(cal.weekday)], GameTime.format_clock(minute, d)], "%s/%s" % [J.str(cal.dayInSeason), J.str(d.balance.time.daysPerSeason)], "🌙" if night else season.icon)
	var hol: Variant = cal.get("holiday")
	pills.clock.tooltip_text = "%s, %s – dzień %s/%s, rok %s (dzień gry %s)%s" % [cal.weekdayName, season.name, J.str(cal.dayInSeason), J.str(d.balance.time.daysPerSeason),
		J.str(cal.year), J.str(cal.day), (" – %s!" % hol.name) if hol is Dictionary else ""]
	# prędkość
	if _sig.get("speed") != speed or _sig.get("skip") != Game.skip.is_empty():
		_sig["speed"] = speed
		_sig["skip"] = Game.skip.is_empty()
		for s in speed_btns:
			_variation(speed_btns[s], "SpeedButtonActive" if s == speed and Game.skip.is_empty() else "SpeedButton")
		debug_speed.text = "⏩" if not Game.skip.is_empty() else ("×%s" % J.str(speed) if speed > 8.0 else "")
		debug_speed.visible = debug_speed.text != ""
	var unread: int = ui.toasts.get("unread")
	UIKit.set_text(btns.bell, "🔔%d" % unread if unread > 0 else "🔔")
	_variation(btns.bell, "HudButtonAlert" if unread > 0 else "HudButton")
	# etap 4: pogoda, mleko, przyciski po odblokowaniu
	var w: Dictionary = Weather.today_weather(st)
	var wd: Variant = d.weather.types.get(w.get("type", ""))
	_set_pill("weather", "⚠️" if J.truthy(w.get("hail")) else "", "", wd.icon if wd != null else "⛅")
	if _sig.get("wday") != w.get("day"):
		_sig["wday"] = w.get("day")
		var fc: Array = Weather.forecast_for(st, d, farm)
		var parts: Array = []
		for f in fc:
			var t: Variant = d.weather.types.get(f.type)
			if t != null:
				parts.append("%s %s" % [t.icon, t.name])
		pills.weather.tooltip_text = "Dziś: %s%s. Prognoza: %s. Kliknij – szczegóły." % [wd.name if wd != null else "", " (grad!)" if J.truthy(w.get("hail")) else "", ", ".join(parts)]
	var field_on := Progression.is_unlocked(d, farm, "field")
	_show(pills.weather, field_on)
	_show(btns.field, field_on)
	_show(btns.farm, field_on or farm.get("buildings", []).size() > 0)
	_show(btns.town, field_on)
	_variation(btns.town, "HudButton" if Town.is_town_open(st, d) else "HudButtonDim")
	_show(btns.helper, farm.get("helpers", []).size() > 0 or Progression.is_unlocked(d, farm, "helper"))
	_update_branches(st, d, farm)
	_update_story(st, d, farm)
	_update_deals(st, d, farm)
	# tryb gry (etap 5): scenariusz / piaskownica
	var m: String = ui.mode()
	_update_mode(st, d, m)
	_update_side(st, d, farm, minute, cal, m)


# ---------- dobytek (drugi rząd) ----------

var _estate_room := 800.0


func _estate_width() -> float:
	var w := 0.0
	var n := 0
	for c in estate.get_children():
		if (c as Control).visible:
			w += (c as Control).get_combined_minimum_size().x
			n += 1
	return w + 4.0 * maxf(0, n - 1)


func _update_estate(d: Dictionary, farm: Dictionary) -> void:
	var list: Array = Estate.entries(d, farm, float(ui.hold.eggs))
	var ids: Array = []
	for e in list:
		ids.append(e.id)
		if not pills.has(e.id):
			var open: Array = e.open
			_pill(e.id, e.icon, e.tip, (func() -> void: ui.events.call("open_branch", open[1])) if open[0] == "branch" else (func() -> void: ui.open_panel(open[0], open[1])), estate)
			pills[e.id].set_meta("estate", true)
		_set_pill(e.id, e.value, e.unit, e.icon)
		var p: Control = pills[e.id]
		if p.tooltip_text != e.tip:
			p.tooltip_text = e.tip
		(p.get_meta("value") as Label).add_theme_color_override("font_color", UITheme.RED if e.low else UITheme.INK)
		p.self_modulate = Color(1.0, 0.93, 0.62) if _alert.get(e.id, false) else Color.WHITE
	# kolejność i znikanie tego, co się skończyło
	if ids != _estate_ids:
		_estate_ids = ids
		for id in pills.keys():
			if pills[id].has_meta("estate") and not ids.has(id):
				_show(pills[id], false)
		for i in ids.size():
			estate.move_child(pills[ids[i]], i)
		estate.move_child(estate_more, -1)
	# ile się mieści: na dużym ekranie dwie linijki, na małym jedna – reszta pod „+N”
	var lines := 1 if size.x < 900.0 else 2
	var line := 1
	var x := 0.0
	var more_w := 52.0
	_estate_hidden.clear()
	for i in list.size():
		var p: Control = pills[ids[i]]
		var pw := p.get_combined_minimum_size().x
		if _estate_hidden.is_empty():
			var last := i == list.size() - 1
			if x > 0.0 and x + pw + (0.0 if line < lines or last else more_w) > _estate_room:
				if line < lines:
					line += 1
					x = 0.0
				else:
					_estate_hidden.append(list[i])
			x += pw + 4.0
		else:
			_estate_hidden.append(list[i])
		_show(p, _estate_hidden.is_empty())
	_show(estate_more, not _estate_hidden.is_empty())
	if not _estate_hidden.is_empty():
		UIKit.set_text(estate_more, "+%d" % _estate_hidden.size())
		var tip: String = "Pokaż wszystko w magazynach:\n" + "\n".join(_estate_hidden.map(func(e: Dictionary) -> String: return "%s %s – %s" % [e.icon, e.name, e.value]))
		if estate_more.tooltip_text != tip:
			estate_more.tooltip_text = tip


func _update_branches(st: Dictionary, d: Dictionary, farm: Dictionary) -> void:
	var types := {}
	for b in farm.get("buildings", []):
		types[b.type] = true
	var garden: Array = farm.get("beds", []).filter(func(b: Dictionary) -> bool: return b.get("garden", false))
	var now: float = st.time.minute
	var scraps: Variant = farm.get("scraps")
	var show := {
		"garden": garden.size() > 0 or Progression.is_unlocked(d, farm, "garden"),
		"stand": types.has("roadStand"),
		"workshop": Processing.active(farm) and not Processing.workshops(d, farm).is_empty(),
		"agromax": Agromax.of(farm) != null,
		"league": League.of(farm) != null,
		"manager": Manager.of(farm) != null,
	}
	_alert = {
		"rabbits": farm.get("livestock", []).any(func(a: Dictionary) -> bool: return a.species == "rabbit" and (J.truthy(a.get("escaped")) or float(J.nz(a.get("sickUntil"), 0.0)) > now)),
		"pigs": scraps is Dictionary and float(scraps.get("buckets", 0.0)) > 0.0,
		"hives": J.truthy(farm.get("swarm")) or float(J.nz(farm.get("beeWater"), 1.0)) < 0.15,
		"trees": farm.get("trees", []).any(func(t: Dictionary) -> bool: return Orchard.is_ripe(t)),
		"held": true,
	}
	var ready: bool = garden.any(func(b: Dictionary) -> bool: return Fields.is_ready(b))
	var made: bool = show.workshop and not Processing.attention(st, d, farm).is_empty()
	for k in branch_btns:
		var b: Button = branch_btns[k]
		_show(b, show[k])
		_variation(b, "HudButtonGlow" if (k == "garden" and ready) or (k == "workshop" and made) or (k == "agromax" and show.agromax and farm.region.agro.bus != null) or (k == "league" and show.league and not J.truthy(farm.league.joined)) else ("HudButtonActive" if k == "manager" and Manager.working(farm) else "HudButton"))


## Etap 6.1: okolica (🗺️) i fabuła (📓 świeci, gdy ktoś czeka na rozmowę; w „Na dziś” – cel z zeszytu).
func _update_story(st: Dictionary, d: Dictionary, farm: Dictionary) -> void:
	_show(btns.region, Region.is_open(st, d, farm))
	_show(btns.bank, Bank.is_open(d, farm))
	_variation(btns.bank, "HudButtonActive" if Bank.of(farm) != null and farm.bank.loan != null else "HudButton")
	_variation(btns.region, "HudButtonActive" if farm.get("region") is Dictionary and farm.region.trips.size() > 0 else "HudButton")
	var S: Variant = Story.running(farm)
	var talk: bool = S != null and ["intro", "outro"].has(S.phase)
	_show(btns.story, S != null and (S.phase != "wait" or S.done.size() > 0))
	_variation(btns.story, "HudButtonGlow" if talk else "HudButton")
	var g: Variant = Story.goal_progress(d, farm)
	_show(story_block, talk or g is Dictionary)
	if talk:
		UIKit.set_text(story_line, "💬 Ktoś chce z tobą porozmawiać")
	elif g is Dictionary:
		UIKit.set_text(story_line, "%s%s" % [g.text, " (%s)" % UITexts.goal_text(g) if not ["trip", "contract", "account", "workshop", "agroFest", "leagueJoin"].has(g.type) else ""])


## Etap 6.2–6.3: rata kredytu, umowy i propozycje sąsiednich wsi – stuknięcie otwiera bank albo kartę wsi.
func _update_deals(st: Dictionary, d: Dictionary, farm: Dictionary) -> void:
	var lines: Array = []
	if Region.is_open(st, d, farm):
		var day := GameTime.day_of(st.time.minute, d)
		if Bank.of(farm) != null and farm.bank.loan != null:
			var L: Dictionary = farm.bank.loan
			lines.append(["", "🏦 Rata %s, %s%s" % [UITexts.zl(Bank.next_payment(L).sum), UITexts.due_text(float(L.due) - day), " ❗" if J.truthy(L.late) else ""]])
		for id in d.region.order:
			var c: Variant = Deals.contract_of(farm, id)
			var v: String = d.region.villages[id].name
			if c is Dictionary:
				lines.append([id, "📜 %s: %s %s, %s%s" % [v, UITexts.item_icon(d, c.item), UITexts.qty_text(c.item, Deals.left_now(c)), UITexts.due_text(c.due - day), " ❗" if c.late or c.due - day <= 0.0 else ""]])
			elif farm.region.offers.has(id):
				lines.append([id, "✍️ %s: propozycja umowy" % v])
		var A: Variant = Agromax.of(farm)
		if A != null and A.bus != null:
			lines.append([A.bus.village, "🚌 Autobus AGROMAX-u: %s, %s" % [d.region.villages[A.bus.village].name, UITexts.due_text(float(A.bus.until) - day)]])
		if A != null and A.promo != null:
			lines.append(["agromax", "📰 Promocja AGROMAX-u: %s%s" % [UITexts.category_name(d, A.promo.cat), ", od jutra" if day < float(A.promo.from) else ""]])
		# etap 7.3: przegląd komisji w ciągu trzech dni
		var L2: Variant = League.of(farm)
		if L2 != null and J.truthy(L2.joined) and League.days_left(st, d) <= 3.0:
			lines.append(["league", "🏆 Komisja %s: %d. miejsce, %s pkt" % [UITexts.due_text(League.days_left(st, d)), int(L2.place), UITexts.dec(L2.points)]])
		if Manager.of(farm) != null and J.truthy(farm.manager.idle):
			lines.append(["manager", "🗝️ Zarządca czeka na dniówkę ❗"])
	if _sig.get("deals") == str(lines):
		return
	_sig["deals"] = str(lines)
	UIKit.clear(deals_list)
	_show(deals_block, lines.size() > 0)
	for l in lines:
		var vid: String = l[0]
		var b := Button.new()
		b.theme_type_variation = "BtnGhostTiny"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.text = l[1]
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_color_override("font_color", UITheme.INK)
		b.pressed.connect(func() -> void:
			if vid == "":
				ui.open_panel("bank")
			elif ["agromax", "league", "manager"].has(vid):
				ui.open_panel(vid)
			else:
				ui.open_panel("region", {"village": vid}))
		deals_list.add_child(b)


func _update_mode(st: Dictionary, d: Dictionary, m: String) -> void:
	var chip: Button = btns.mode
	if _sig.get("mode") != m:
		_sig["mode"] = m
		_show(chip, m != "free")
		_show(goal_block, m != "sandbox")
		goal_block.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if m == "scenario" else Control.CURSOR_ARROW
		btns.board.tooltip_text = "Tablica ogłoszeń – plotki i wieści" if m == "sandbox" else "Tablica ogłoszeń – ranking"
		if m == "sandbox":
			chip.text = "🏖️ Piaskownica"
			chip.tooltip_text = "Piaskownica: wszystko odblokowane, bez rankingu i celów. Osobny zapis."
			_variation(chip, "HudChipSandbox")
	if m != "scenario" or st.get("scenario") == null:
		return
	var sst: Variant = Scenarios.scenario_status(st, d)
	if sst == null:
		return
	var done := 0
	for g in sst.goals:
		if float(g.value) >= float(g.target):
			done += 1
	var res: Variant = sst.result
	var text := "%s %s · 🎯%d/%d" % [sst.icon, ("🏆" if res == "win" else "❌") if res != null else "⏳%s d" % J.str(sst.daysLeft), done, sst.goals.size()]
	var tip := "%s: zostało %s dni, cele %d/%d. Stuknij – szczegóły." % [sst.name, J.str(sst.daysLeft), done, sst.goals.size()]
	var urgent: bool = res == null and float(sst.daysLeft) <= 3.0
	var debt: Variant = sst.get("debt")
	if debt is Dictionary and debt.get("next") != null:
		var nx: Dictionary = debt.next
		var in_days: float = float(nx.day) - GameTime.day_of(st.time.minute, d)
		text += " · 💳%s %s" % [UITexts.zl(nx.amount), "dziś" if in_days <= 0.0 else "%s d" % J.str(in_days)]
		tip += " Najbliższa rata: %s %s." % [UITexts.zl(nx.amount), "dziś o 18:00" if in_days <= 0.0 else "za %s dni" % J.str(in_days)]
		urgent = urgent or in_days <= 2.0
	UIKit.set_text(chip, text)
	chip.tooltip_text = tip
	_variation(chip, "HudChipUrgent" if urgent else "HudChip")
	var g0: Dictionary = sst.goals[0] if sst.goals.size() > 0 else {"title": "", "value": 0, "target": 1}
	for g in sst.goals:
		if float(g.value) < float(g.target):
			g0 = g
			break
	UIKit.set_text(goal_head, ("%s SCENARIUSZ – %s DNI" % [sst.icon, J.str(sst.daysLeft)]))
	UIKit.set_text(goal_title, ("🏆 Scenariusz wygrany!" if res == "win" else "❌ Scenariusz przegrany") if res != null
		else "%s%s" % [g0.title, (" – %s/%s" % [J.str(g0.value), J.str(g0.target)]) if float(g0.target) > 1.0 else ""])
	UIKit.set_meter(goal_bar, 1.0 if res != null else float(g0.value) / maxf(1.0, float(g0.target)))


func _update_side(st: Dictionary, d: Dictionary, farm: Dictionary, minute: float, cal: Dictionary, m: String) -> void:
	if m == "free":
		var g: Variant = Goals.goal_progress(st, d, farm)
		UIKit.set_text(goal_head, "CEL")
		UIKit.set_text(goal_title, ("%s%s" % [g.goal.title, (" – %s/%s" % [J.str(g.value), J.str(g.target)]) if float(g.target) > 1.0 else ""]) if g != null else "Wszystkie cele osiągnięte! 🎉")
		UIKit.set_meter(goal_bar, (float(g.value) / maxf(1.0, float(g.target))) if g != null else 1.0)
	# sprawy do załatwienia
	var pending: int = ui.events.call("pending_events").size()
	if _sig.get("pending") != pending:
		_sig["pending"] = pending
		UIKit.clear(events_line)
		if pending > 0:
			var b := UIKit.button("🔔 Sprawy do załatwienia: %d" % pending, func() -> void: ui.events.call("open_pending_event"), "small soft")
			events_line.add_child(b)
	# targ
	var mk := "—"
	if Market.is_market_open(st):
		var sess: Dictionary = st.market.session
		mk = "🎪 Festyn – targ czynny!" if J.truthy(sess.get("festival")) else "🧺 Targ czynny do %s:00" % UITexts.pad2(floorf(float(sess.closeMinute) / 60.0))
	else:
		var md: Variant = Market.next_market_day(st, d)
		if md != null and J.truthy(md):
			var c2: Dictionary = GameTime.calendar_of((float(md) - 1.0) * float(d.balance.time.minutesPerDay), d)
			mk = "🧺 Dziś targ od 6:00" if float(md) == float(cal.day) else ("🧺 Jutro targ" if float(md) == float(cal.day) + 1.0 else "🧺 Targ: %s" % str(c2.weekdayName).to_lower())
	UIKit.set_text(market_line, mk)
	# zamówienia
	var osig := ""
	for o in st.orders.active:
		osig += "%s%s," % [o.id, str(o.get("takenBy"))]
	osig += str(floorf(minute / 60.0))
	if _sig.get("orders") != osig:
		_sig["orders"] = osig
		UIKit.clear(orders_list)
		var list: Array = st.orders.active.filter(func(o: Dictionary) -> bool: return o.get("notFor") != farm.id and (o.get("takenBy") == null or o.get("takenBy") == farm.id))
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ma: bool = a.get("takenBy") == farm.id
			var mb: bool = b.get("takenBy") == farm.id
			if ma != mb:
				return ma
			return float(a.deadline) < float(b.deadline))
		if list.is_empty():
			orders_list.add_child(UIKit.para("Brak zamówień – nowe pojawiają się rano.", "Note"))
		for o in list.slice(0, 4):
			var hours := maxf(0.0, J.round((float(o.deadline) - minute) / 60.0))
			var b := Button.new()
			b.theme_type_variation = "BtnGhostTiny" if o.get("takenBy") != farm.id else "BtnSoftTiny"
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.focus_mode = Control.FOCUS_NONE
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			b.text = "%s %s: %s× %s – %s · %s%s" % [o.get("icon", "📜"), o.client, J.str(o.qty), UITexts.item_short(o), UITexts.zl(o.total),
				("%s d" % J.str(J.round(hours / 24.0))) if hours > 48.0 else "%s h" % J.str(hours), " ❗" if J.truthy(o.get("urgent")) else ""]
			b.tooltip_text = "%s %s" % [o.client, o.get("text", "")]
			b.add_theme_color_override("font_color", UITheme.INK)
			var oid: String = o.id
			b.pressed.connect(func() -> void: ui.open_panel("orders", {"id": oid}))
			orders_list.add_child(b)
	# licytacja
	var a: Variant = st.land.get("auction")
	var asig := "" if a == null else "%s%s" % [a.plotId, var_to_str(a.get("bids", {}))]
	if _sig.get("auction") != asig:
		_sig["auction"] = asig
		UIKit.clear(auction_line)
		if a is Dictionary:
			var end_cal: Dictionary = GameTime.calendar_of(a.endsAt, d)
			var bids: Array = J.values(a.get("bids", {}))
			var top: float = maxf(0.0, J.max_of(bids)) if bids.size() > 0 else 0.0
			var blk := _side_block(auction_line, "Licytacja")
			var mine: bool = a.get("bids", {}).get(farm.id) != null and float(a.bids[farm.id]) == top
			var b := Button.new()
			b.theme_type_variation = "BtnGhostTiny"
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.text = "🔨 %s – %s %s:00%s" % [Land.plot_def(d, a.plotId).name, str(end_cal.weekdayName).to_lower(), J.str(d.balance.land.auctionHour),
				(", najwyższa: %s%s" % [UITexts.zl(top), " (Twoja!)" if mine else ""]) if top > 0.0 else ""]
			b.add_theme_color_override("font_color", UITheme.INK)
			var pid: String = a.plotId
			b.pressed.connect(func() -> void: ui.open_panel("plot", {"id": pid}))
			blk.add_child(b)
	# ludzie i praca
	var H: Dictionary = d.balance.helper
	var hsig := ""
	for x in farm.get("helpers", []):
		hsig += "%s%s%s%s%s%d;" % [x.name, str(x.get("absentToday")), str(x.get("hours")), str(x.get("template")), str(x.get("tasks")), x.get("report", {}).get("missed", {}).size() if x.get("report") is Dictionary else 0]
	var q: Array = farm.get("work", {}).get("queue", []) if farm.get("work") is Dictionary else []
	hsig += "%d%s" % [q.size(), str(floorf(minute / 30.0))]
	if _sig.get("helpers") != hsig:
		_sig["helpers"] = hsig
		UIKit.clear(helper_line)
		var lines: Array = []
		for x in farm.get("helpers", []):
			if J.truthy(x.get("absentToday")):
				lines.append("😴 %s – dziś nie przyszedł" % x.name)
			else:
				var what := ""
				if x.get("template") != null and H.templates.has(x.template):
					what = H.templates[x.template].name
				else:
					for t in x.get("tasks", []):
						what += str(H.taskDefs.get(t, {}).get("icon", ""))
				var missed: bool = x.get("report") is Dictionary and x.report.get("missed", {}).size() > 0
				lines.append("👨‍🌾 %s: %s · %s%s" % [x.name, what, str(H.hours.get(x.get("hours", ""), {}).get("name", "")).to_lower(), " ⚠️" if missed else ""])
		if q.size() > 0:
			lines.append("🌾 Prace w polu: %d w kolejce%s" % [q.size(), " (trwa praca)" if q.any(func(t: Dictionary) -> bool: return t.get("status") == "running") else ""])
		if lines.size() > 0:
			var blk := _side_block(helper_line, "Ludzie i praca")
			for l in lines:
				var b := Button.new()
				b.theme_type_variation = "BtnGhostTiny"
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				b.text = l
				b.add_theme_color_override("font_color", UITheme.INK)
				var to_field: bool = (l as String).begins_with("🌾")
				b.pressed.connect(func() -> void: ui.toggle_panel("field" if to_field else "helper"))
				blk.add_child(b)
