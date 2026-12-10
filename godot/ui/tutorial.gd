extends Control
## Krótki samouczek (src/ui/tutorial.js): dymki prowadzące przez podstawową pętlę gry.
## Każdy start ma własne kroki (starts.json → starts[start].tutorial). Krok kończy się, gdy w symulacji
## (albo w interfejsie – np. "panelOpened") zajdzie zdarzenie `doneOn`; doneIf – pola zdarzenia, które muszą się zgadzać.
## Dymek „przyklejony” do obiektu w świecie (strzałka w dół), bez kotwicy – w lewym dolnym rogu. Przy otwartym oknie przygasa.

## Kroki zapasowe (start „Kurnik”) – gdy dane startu nie mają samouczka.
const TUTORIAL_STEPS := [
	{"anchor": "playerCoop", "title": "Witaj w Kokoszkowie!", "text": "Masz dwie kury i mały kurnik (z niebieską tabliczką). Kury zniosły już jajka – kliknij kurnik i zbierz je.", "doneOn": "eggsCollected"},
	{"anchor": "playerCoop", "title": "Nakarm kury", "text": "Karmnik jest pusty! Głodne kury nie znoszą jajek. W oknie kurnika wsyp worek paszy do karmnika.", "doneOn": "feederFilled"},
	{"anchor": "shop", "title": "Do sklepu!", "text": "Zanieś jajka do sklepu „U Krysi” we wsi (ten z koszykiem nad dachem) i sprzedaj je.", "doneOn": "sold"},
	{"anchor": "shop", "title": "Więcej kur = więcej jajek", "text": "Za uzbierane pieniądze kup w sklepie nową kurę. Twój cel: 6 kur! Potem odblokujesz targ, koguta i dużo więcej.", "doneOn": "henBought"},
]

var ui: Node
var steps: Array = TUTORIAL_STEPS
var step := 0
var bubble: PanelContainer
var _arrow_x := -1.0
var _arrow: Polygon2D
var _built_step := -1


func _ready() -> void:
	ui = get_parent()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow = Polygon2D.new()
	_arrow.polygon = PackedVector2Array([Vector2(-11, 0), Vector2(11, 0), Vector2(0, 12)])
	_arrow.color = UITheme.GREEN
	_arrow.visible = false
	add_child(_arrow)


func active() -> bool:
	return step < steps.size()


func set_steps(list: Array) -> void:
	steps = list if list.size() > 0 else TUTORIAL_STEPS


func set_step(s: int) -> void:
	step = s
	_render()


func skip() -> void:
	set_step(steps.size())


## Następny krok ręcznie („Dalej”) – gdy gracz już to umie albo zdarzenie nie nadchodzi.
func next() -> void:
	step += 1
	_render()
	if not active():
		_on_finish()


## Czy zdarzenie spełnia dodatkowe warunki kroku (doneIf). Teksty porównujemy luźno (np. panel "hive" ~ "hive:12").
static func matches(e: Dictionary, done_if: Variant) -> bool:
	if not (done_if is Dictionary):
		return true
	for k in done_if:
		var v: Variant = done_if[k]
		var ev: Variant = e.get(k)
		if J.eq(ev, v):
			continue
		if ev is String and v is String and (ev as String).to_lower().contains((v as String).to_lower()):
			continue
		return false
	return true


func handle_event(e: Dictionary, player_id: String) -> void:
	if not active():
		return
	if e.get("farmId") != null and e.farmId != player_id:
		return # zdarzenia sąsiadów nie przesuwają samouczka
	var s: Dictionary = steps[step]
	if s.get("doneOn") == e.get("type") and matches(e, s.get("doneIf")):
		next()


func _on_finish() -> void:
	if Game.sim == null:
		return
	var d: Dictionary = Game.data
	var p: Dictionary = Game.sim.player()
	var dev: Variant = p.get("development")
	var start: String = dev.get("start", d.starts.default) if dev is Dictionary and dev.get("start") != null else d.starts.default
	if start == "kurnik":
		ui.toast("🎓 Samouczek ukończony! Cel: 6 kur. Potem czeka targ, kogut, zamówienia i sąsiedzi do wyprzedzenia.", "good", 5000)
		return
	var g: Variant = Goals.current_goal(p, d)
	ui.toast("🎓 Samouczek ukończony!%s Cele i sprawy na dziś są w panelu „Na dziś”." % ((" Następny cel: %s." % g.title) if g != null and ui.mode() == "free" else ""), "good", 5000)


func _render() -> void:
	if bubble != null:
		bubble.queue_free()
		bubble = null
	if _arrow != null:
		_arrow.visible = false
	_built_step = -1
	if not active():
		return
	var s: Dictionary = steps[step]
	bubble = PanelContainer.new()
	bubble.theme_type_variation = "TutorialBubble"
	bubble.mouse_filter = Control.MOUSE_FILTER_STOP
	bubble.custom_minimum_size.x = 290
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	bubble.add_child(v)
	var st := UIKit.label("SAMOUCZEK %d/%d" % [step + 1, steps.size()], "Small")
	st.add_theme_font_override("font", UITheme.font("extrabold"))
	v.add_child(st)
	var h := UIKit.label(str(s.get("title", "")), "Heading")
	h.add_theme_color_override("font_color", UITheme.GREEN_DARK)
	v.add_child(h)
	var p := UIKit.para(str(s.get("text", "")))
	p.add_theme_font_size_override("font_size", 14)
	v.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var anchor: Variant = s.get("anchor")
	row.add_child(UIKit.button("👀 Pokaż", func() -> void: _focus(anchor), "small"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	row.add_child(UIKit.button("Dalej ▸", next, "ghost small", "Już to umiem – następny dymek"))
	row.add_child(UIKit.button("Pomiń", skip, "ghost small"))
	v.add_child(row)
	add_child(bubble)
	bubble.pivot_offset = Vector2(145, 60)
	bubble.scale = Vector2(0.8, 0.8)
	bubble.modulate.a = 0.0
	var tw := bubble.create_tween().set_parallel(true)
	tw.tween_property(bubble, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(bubble, "modulate:a", 1.0, 0.25)
	_built_step = step


func _focus(anchor: Variant) -> void:
	var v: Node = ui.view
	if v != null and v.has_method("focus_on"):
		v.call("focus_on", ui.resolve_anchor(anchor), 26.0)


func _process(_dt: float) -> void:
	if bubble == null or Game.sim == null:
		return
	var faded: bool = not ui.windows.current.is_empty()
	var target_a := 0.25 if faded else 1.0
	if bubble.get_meta("faded", false) != faded and bubble.modulate.a > 0.2:
		bubble.set_meta("faded", faded)
		bubble.create_tween().tween_property(bubble, "modulate:a", target_a, 0.2)
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE if faded else Control.MOUSE_FILTER_STOP
	_set_mouse(bubble, not faded)
	var w := minf(290.0, size.x - 24.0) if size.x >= 500.0 else 240.0
	bubble.custom_minimum_size.x = w
	bubble.size = Vector2(w, 0)
	var bs := bubble.get_combined_minimum_size()
	bubble.size = bs
	var s: Dictionary = steps[step]
	var p: Variant = ui.screen_pos(ui.resolve_anchor(s.get("anchor")))
	var top: float = ui.hud.call("bottom") + 8.0
	var ax := -1.0
	if p is Dictionary and p.visible:
		var x := clampf(p.pos.x - bs.x / 2.0, 8.0, size.x - bs.x - 8.0)
		var y := clampf(p.pos.y - bs.y - 26.0, maxf(90.0, top), size.y - bs.y - 8.0)
		bubble.position = Vector2(x, y).round()
		ax = clampf(p.pos.x - x, 16.0, bs.x - 16.0)
	else:
		# na tablecie w lewym dolnym rogu są przyciski kamery – dymek obok nich
		var y := size.y - bs.y - 16.0
		var side: Control = ui.hud.get("side")
		if size.x < 721.0 and side != null and side.visible:
			y = minf(y, side.position.y - bs.y - 8.0)
		bubble.position = Vector2(72.0 if ui.touch else 16.0, maxf(8.0, y))
	_arrow_x = ax
	_arrow.visible = ax >= 0.0
	_arrow.position = bubble.position + Vector2(ax, bubble.size.y - 3.0)
	_arrow.modulate.a = bubble.modulate.a


func _set_mouse(n: Node, on: bool) -> void:
	for c in n.get_children():
		if c is BaseButton:
			(c as BaseButton).mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
		_set_mouse(c, on)
