extends Control
## Podgląd symulacji (etap 6a, tymczasowy): mapa z działkami i budynkami, zwierzęta, pojazdy,
## pasek z datą, gotówką i prędkością czasu, ranking gospodarstw, dziennik zdarzeń, wybór startu.
## Pełny widok 3D i interfejs gry – etap 6b.

var date_label: Label
var cash_label: Label
var ranking_box: RichTextLabel
var log_box: RichTextLabel
var speed_buttons: Dictionary = {}
var new_game_panel: PanelContainer
var import_dialog: FileDialog
var status_label: Label
var difficulty_pick: OptionButton
var code_edit: LineEdit
var _refresh_timer := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#f3e3b5")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	root.add_child(_top_bar())
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var map := preload("res://view/debug/map_view.gd").new()
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.custom_minimum_size = Vector2(500, 400)
	body.add_child(map)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(340, 0)
	body.add_child(side)
	side.add_child(_title("🏆 Gospodarstwa"))
	ranking_box = _rich(170)
	side.add_child(ranking_box)
	side.add_child(_title("📜 Dziennik zdarzeń"))
	log_box = _rich(0)
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.scroll_following = true
	side.add_child(log_box)
	status_label = Label.new()
	status_label.add_theme_color_override("font_color", Color("#6b4a2b"))
	side.add_child(status_label)
	_build_new_game_panel()
	_build_import_dialog()
	Game.game_loaded.connect(_refresh)
	Game.speed_changed.connect(func(_s: float) -> void: _refresh_speed())
	# zapis z poprzedniego uruchomienia → wczytaj; inaczej okno nowej gry
	if Game.has_save() and Game.load_game() == "":
		_status("Wczytano zapis.")
	else:
		new_game_panel.show()
	_refresh()


func _top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	date_label = Label.new()
	date_label.custom_minimum_size = Vector2(330, 0)
	date_label.add_theme_color_override("font_color", Color("#4a3020"))
	bar.add_child(date_label)
	cash_label = Label.new()
	cash_label.custom_minimum_size = Vector2(140, 0)
	cash_label.add_theme_color_override("font_color", Color("#4a3020"))
	bar.add_child(cash_label)
	for s in [[0.0, "⏸"], [1.0, "×1"], [4.0, "×4"], [8.0, "×8"]]:
		var b := Button.new()
		b.text = s[1]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(44, 36)
		var sp: float = s[0]
		b.pressed.connect(func() -> void: Game.set_speed(sp))
		speed_buttons[sp] = b
		bar.add_child(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	for item in [["🌱 Nowa gra", func() -> void: new_game_panel.show()],
			["💾 Zapisz", func() -> void: _status("Zapisano grę." if Game.save_game() else "Nie udało się zapisać.")],
			["📂 Wczytaj", func() -> void: _load_result(Game.load_game())],
			["⬇ Import z przeglądarki", func() -> void: import_dialog.popup_centered_ratio(0.7)]]:
		var b := Button.new()
		b.text = item[0]
		b.custom_minimum_size = Vector2(0, 36)
		b.pressed.connect(item[1])
		bar.add_child(b)
	return bar


func _title(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color("#4a3020"))
	return l


func _rich(h: float) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = h == 0.0
	r.custom_minimum_size = Vector2(0, h)
	r.add_theme_color_override("default_color", Color("#4a3020"))
	return r


func _build_new_game_panel() -> void:
	new_game_panel = PanelContainer.new()
	new_game_panel.set_anchors_preset(Control.PRESET_CENTER)
	new_game_panel.custom_minimum_size = Vector2(520, 0)
	add_child(new_game_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	new_game_panel.add_child(box)
	box.add_child(_title("Nowa gra – wybierz start"))
	var data := SimData.game_data()
	difficulty_pick = OptionButton.new()
	for l in data.difficulty.levels:
		difficulty_pick.add_item("%s %s" % [l.icon, l.name])
		difficulty_pick.set_item_metadata(difficulty_pick.item_count - 1, l.id)
		if l.id == data.difficulty.default:
			difficulty_pick.select(difficulty_pick.item_count - 1)
	box.add_child(difficulty_pick)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "Kod wsi (puste = losowy)"
	box.add_child(code_edit)
	for id in data.starts.order:
		var st: Dictionary = data.starts.starts[id]
		var b := Button.new()
		b.text = "%s %s" % [st.get("icon", ""), st.name]
		b.tooltip_text = st.get("desc", "")
		b.custom_minimum_size = Vector2(0, 44)
		var sid: String = id
		b.pressed.connect(func() -> void: _start(sid))
		box.add_child(b)
	var cancel := Button.new()
	cancel.text = "Anuluj"
	cancel.pressed.connect(func() -> void: new_game_panel.hide())
	box.add_child(cancel)
	new_game_panel.hide()
	new_game_panel.resized.connect(func() -> void: new_game_panel.position = (size - new_game_panel.size) / 2.0)


func _start(start_id: String) -> void:
	var opts := {"start": start_id, "difficulty": difficulty_pick.get_item_metadata(difficulty_pick.selected)}
	var code := code_edit.text.strip_edges()
	if code != "":
		opts["code"] = code
	Game.new_game(opts)
	new_game_panel.hide()
	Game.set_speed(1.0)
	_status("Nowa gra: %s." % SimData.game_data().starts.starts[start_id].name)


func _build_import_dialog() -> void:
	import_dialog = FileDialog.new()
	import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	import_dialog.filters = PackedStringArray(["*.json ; Zapis Kokoszkowa"])
	import_dialog.title = "Zapis wyeksportowany z wersji przeglądarkowej"
	import_dialog.file_selected.connect(func(path: String) -> void: _load_result(Game.load_game(path)))
	add_child(import_dialog)


func _load_result(err: String) -> void:
	_status("Wczytano zapis." if err == "" else "Błąd: " + err)


func _status(t: String) -> void:
	status_label.text = t


func _process(delta: float) -> void:
	_refresh_timer += delta
	if _refresh_timer >= 0.25:
		_refresh_timer = 0.0
		_refresh()


func _refresh() -> void:
	_refresh_speed()
	if Game.sim == null:
		date_label.text = "Brak gry"
		return
	var sim := Game.sim
	var cal := sim.calendar()
	var hol: String = (" · " + cal.holiday.name) if cal.holiday != null else ""
	date_label.text = "📅 Rok %s · %s %s · dzień %s · %s %s%s" % [J.str(cal.year), cal.season.icon, cal.season.name, J.str(cal.dayInSeason), cal.weekdayName, sim.clock(), hol]
	cash_label.text = "💰 %s zł" % J.to_fixed(sim.player().cash, 2).replace(".", ",")
	var rows: Array = Ranking.ranking(sim.state, Game.data)
	var txt := ""
	for r in rows:
		var f: Dictionary = r.farm
		var who: String = "[color=#2f6b1f]★ %s[/color]" % f.name if f.ownerType == "player" else f.name
		txt += "%s. %s\n    majątek %s zł · gotówka %s zł\n" % [J.str(r.get("position", 0)), who, J.to_fixed(r.wealth, 0), J.to_fixed(f.cash, 0)]
	ranking_box.text = txt
	var lines := PackedStringArray()
	var ev: Array = Game.event_log
	for i in range(maxi(0, ev.size() - 60), ev.size()):
		var e: Dictionary = ev[i]
		lines.append("[color=#8a6a4a]d%s %s[/color] %s" % [J.str(e.day), e.clock, e.text])
	log_box.text = "\n".join(lines)


func _refresh_speed() -> void:
	for sp in speed_buttons.keys():
		speed_buttons[sp].button_pressed = is_equal_approx(sp, Game.speed)
