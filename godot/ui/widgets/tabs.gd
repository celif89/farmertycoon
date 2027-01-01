extends VBoxContainer
## Zakładki (tabs() z windows.js): pasek przycisków + treści. Treść budowana raz; przełączanie tylko chowa/pokazuje.
## list = [{"id", "label", "body": Control}] albo [{"id", "label", "build": Callable(VBoxContainer)}] (budowa przy pierwszym pokazaniu).

signal changed(id: String)

var current := ""
var bar: HFlowContainer
var bodies: VBoxContainer
var _list: Array = []
var _buttons := {}
var _bodies := {}
var _on_change: Callable


func setup(list: Array, on_change: Callable = Callable(), initial: String = "") -> void:
	_list = list
	_on_change = on_change
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	bar = HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 3)
	bar.add_theme_constant_override("v_separation", 3)
	add_child(bar)
	var line := ColorRect.new()
	line.color = Color("#e9d9b8")
	line.custom_minimum_size.y = 2
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	bodies = VBoxContainer.new()
	bodies.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bodies.add_theme_constant_override("separation", 0)
	add_child(bodies)
	var pad := Control.new()
	pad.custom_minimum_size.y = 6
	bodies.add_child(pad)
	for t in list:
		var id: String = t.id
		var b := Button.new()
		b.text = t.label
		b.theme_type_variation = "Tab"
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(select.bind(id))
		bar.add_child(b)
		_buttons[id] = b
		var body: Control = t.get("body")
		if body == null:
			body = VBoxContainer.new()
			body.set_meta("lazy", t.get("build"))
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.visible = false
		bodies.add_child(body)
		_bodies[id] = body
	if not list.is_empty():
		select(initial if initial != "" and _bodies.has(initial) else String(list[0].id))


func select(id: String) -> void:
	if not _bodies.has(id):
		return
	current = id
	for k in _bodies:
		var on: bool = k == id
		var body: Control = _bodies[k]
		if on and body.has_meta("lazy"):
			var f: Variant = body.get_meta("lazy")
			body.remove_meta("lazy")
			if f is Callable and (f as Callable).is_valid():
				(f as Callable).call(body)
		body.visible = on
		(_buttons[k] as Button).theme_type_variation = "TabActive" if on else "Tab"
	changed.emit(id)
	if _on_change.is_valid():
		_on_change.call(id)
	# okno odświeża tylko widoczną zakładkę – nowa ma się zapełnić od razu
	if is_inside_tree() and UIRoot.instance != null:
		UIRoot.instance.windows.refresh.call_deferred(true)


func body_of(id: String) -> Control:
	return _bodies.get(id)


func set_tab_visible(id: String, on: bool) -> void:
	if _buttons.has(id):
		(_buttons[id] as Button).visible = on


func set_label(id: String, text: String) -> void:
	if _buttons.has(id) and (_buttons[id] as Button).text != text:
		(_buttons[id] as Button).text = text
