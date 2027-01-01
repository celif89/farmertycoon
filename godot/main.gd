extends Node
## Główna scena gry (etap 6b): świat 3D (GameView3D) + interfejs (warstwa CanvasLayer).
## Interfejs: res://ui/ui_root.gd (HUD, okna, menu). Dopóki go nie ma – prosty pasek awaryjny.

const UISettings := preload("res://ui/settings.gd")

var view: GameView3D
var ui: CanvasLayer


func _ready() -> void:
	# gra: zapis z poprzedniego uruchomienia (przed interfejsem – UIRoot pokaże „Wczytano…” albo ekran nowej gry)
	# (najpierw ostatnio grany slot: zwykła gra albo piaskownica – user://ui.json → "slot")
	if Game.sim == null:
		var first: String = UISettings.get_value("slot", "main")
		for s in [first, "sandbox" if first == "main" else "main"]:
			if Game.has_save(Game.slot_path(s)):
				var err := Game.load_game(Game.slot_path(s))
				if err == "":
					break
				push_warning("Nie udało się wczytać zapisu: " + err)
	view = GameView3D.new()
	view.name = "World"
	add_child(view)
	ui = CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	if ResourceLoader.exists("res://ui/ui_root.gd"):
		var root: Control = load("res://ui/ui_root.gd").new()
		root.name = "UIRoot"
		root.set("view", view)
		ui.add_child(root)
		root.call("preload_panels")
	else:
		_fallback_bar()
		if Game.sim == null:
			Game.new_game({"start": "kurnik"})


func _fallback_bar() -> void:
	var l := Label.new()
	l.name = "Fallback"
	l.position = Vector2(12, 8)
	l.add_theme_color_override("font_color", Color("#4a3020"))
	l.add_theme_color_override("font_outline_color", Color("#f7ecd6"))
	l.add_theme_constant_override("outline_size", 6)
	ui.add_child(l)
	var t := Timer.new()
	t.wait_time = 0.25
	t.autostart = true
	t.timeout.connect(func() -> void:
		if Game.sim != null:
			l.text = "%s · %s · %s zł  (1–4: prędkość)" % [Game.sim.calendar().get("weekdayName", ""), Game.sim.clock(), J.to_fixed(Game.sim.player().cash, 2)])
	add_child(t)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or ui.get_node_or_null("UIRoot") != null:
		return
	match k.keycode:
		KEY_1: Game.set_speed(0.0)
		KEY_2: Game.set_speed(1.0)
		KEY_3: Game.set_speed(4.0)
		KEY_4: Game.set_speed(8.0)
