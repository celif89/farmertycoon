extends Control
## Małe powiadomienia w prawym dolnym rogu (src/ui/feedback.js → Toasts). Każde trafia też do historii pod 🔔
## (ostatnie 40), więc nic ważnego nie ginie. Warstwa nie łapie dotyku poza samymi dymkami (stuknięcie = zamknij dymek).

const MAX_VISIBLE := 4
const MAX_HISTORY := 40

## [{text, kind, when}] – najnowsze na początku.
var history: Array = []
var unread := 0
var box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	box = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	box.alignment = BoxContainer.ALIGNMENT_END
	add_child(box)


func _day_label() -> String:
	if Game.sim == null:
		return ""
	var d: Dictionary = Game.data
	var m: float = Game.sim.state.time.minute
	var cal: Dictionary = GameTime.calendar_of(m, d)
	return "%s %s" % [d.balance.time.weekdaysShort[int(cal.weekday)], GameTime.format_clock(m, d)]


## kind: "info" | "good" | "warn" | "error"; quiet – tylko do historii.
func show_toast(text: String, kind: String = "info", ms: int = 3600, quiet: bool = false) -> void:
	history.push_front({"text": text, "kind": kind, "when": _day_label()})
	if history.size() > MAX_HISTORY:
		history.pop_back()
	var hud: Variant = get_parent().get("hud")
	var bell_open: bool = hud != null and hud.get("bell") != null and hud.bell.visible
	if bell_open:
		hud.call("_render_bell")
	else:
		unread += 1
	if quiet:
		return
	var t := PanelContainer.new()
	t.theme_type_variation = {"good": "ToastGood", "error": "ToastError", "warn": "ToastWarn"}.get(kind, "Toast")
	t.mouse_filter = Control.MOUSE_FILTER_STOP
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 220
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(l)
	t.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_dismiss(t))
	box.add_child(t)
	while box.get_child_count() > MAX_VISIBLE:
		var old := box.get_child(0)
		box.remove_child(old)
		old.queue_free()
	t.modulate.a = 0.0
	var tw := t.create_tween()
	tw.tween_property(t, "modulate:a", 1.0, 0.25)
	var id := t.get_instance_id() # dymek mógł już zniknąć (wypchnęły go nowsze)
	get_tree().create_timer(ms / 1000.0).timeout.connect(func() -> void: _dismiss(instance_from_id(id)))


func _dismiss(v: Variant) -> void:
	if not is_instance_valid(v):
		return
	var t: Control = v
	if t.is_queued_for_deletion() or t.get_meta("closing", false):
		return
	t.set_meta("closing", true)
	var tw := t.create_tween()
	tw.tween_property(t, "modulate:a", 0.0, 0.35)
	tw.tween_callback(t.queue_free)


func mark_read() -> void:
	unread = 0


func _process(_dt: float) -> void:
	var w := minf(380.0, size.x - 24.0)
	for c in box.get_children():
		var lab: Label = (c as Control).get_child(0)
		lab.custom_minimum_size.x = w - 28.0
	box.size = Vector2(w, 0)
	box.size = Vector2(w, box.get_combined_minimum_size().y)
	# nad przyciskami kamery i panelem „Na dziś” na wąskim ekranie
	var bottom_gap := 12.0
	var hud: Variant = get_parent().get("hud")
	if size.x < 721.0 and hud != null and hud.get("side") != null and hud.side.visible:
		bottom_gap = size.y - hud.side.position.y + 8.0
	box.position = Vector2(size.x - w - 12.0, size.y - box.size.y - bottom_gap)
