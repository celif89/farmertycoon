extends TestCase
## Sterowanie myszą (środkowy przycisk obraca, lewy przesuwa, zgubione puszczenie nie „przykleja” mapy),
## rząd „dobytek” na górnym pasku i strażnik płynności.

const Estate := preload("res://ui/estate.gd")


func _button(b: int, pressed: bool, pos: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = pressed
	e.position = pos
	return e


func _motion(pos: Vector2, mask: int) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.button_mask = mask
	return e


func _camera() -> CameraRig:
	var c := CameraRig.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(c)
	return c


func test_middle_button_rotates() -> void:
	for b in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
		var c := _camera()
		var yaw := c.yaw_goal
		var target := c.target_goal
		c._unhandled_input(_button(b, true, Vector2(300, 300)))
		c._input(_motion(Vector2(400, 330), MOUSE_BUTTON_MASK_MIDDLE if b == MOUSE_BUTTON_MIDDLE else MOUSE_BUTTON_MASK_RIGHT))
		check(absf(c.yaw_goal - yaw) > 0.3, "obrót")
		check(c.tilt_goal > 0.05, "pochylenie")
		check_eq(c.target_goal, target, "mapa się nie przesuwa")
		var after := c.yaw_goal
		c._input(_button(b, false, Vector2(400, 330)))
		c._input(_motion(Vector2(500, 330), 0))
		check_eq(c.yaw_goal, after, "po puszczeniu już nie obraca")
		c.free()


func test_left_drag_pans_and_lost_release_does_not_stick() -> void:
	var c := _camera()
	c._drag = {"pos": Vector2(300, 300), "ground": null, "moved": true} # wciśnięcie i ruch (bez ekranu – ustawione wprost)
	# przycisk puszczony poza oknem przeglądarki – następny ruch przychodzi już bez przycisku
	c._input(_motion(Vector2(100, 100), 0))
	check(c._drag.is_empty(), "mapa się nie przykleja")
	c.free()


func test_tilt_has_limits() -> void:
	var c := _camera()
	c.tilt = 9.0
	check(c.pitch_for(50.0) <= CameraRig.PITCH_MAX)
	c.tilt = -9.0
	check(c.pitch_for(50.0) >= CameraRig.PITCH_MIN)
	c.free()


func _ids(list: Array) -> Array:
	return list.map(func(e: Dictionary) -> String: return e.id)


func test_estate_shows_everything_owned() -> void:
	var sim := TestUtil.new_sim({"seed": 3.0})
	var farm := TestUtil.player(sim)
	var ids := _ids(Estate.entries(sim.data, farm))
	for id in ["hens", "eggs", "feed"]:
		check(ids.has(id), id)
	check(not ids.has("item_wheat"), "czego nie ma, tego nie widać")
	farm.inventory["wheat"] = 40.0
	farm.inventory["carrot"] = 12.5
	farm.inventory["honeyLime"] = 2.0
	farm.inventory["honeyMulti"] = 3.0
	farm.inventory["milk"] = 8.0
	var list: Array = Estate.entries(sim.data, farm)
	var by := {}
	for e in list:
		by[e.id] = e
	check_eq(by.item_wheat.value, "40")
	check_eq(by.item_wheat.unit, "pszenica", "ten sam znak 🌾 co pasza → nazwa przy liczbie")
	check_eq(by.item_carrot.value, "12,5")
	check_eq(by.honey.value, "5", "miody razem")
	check(by.has("milk"))
	farm.inventory["wheat"] = 0.0
	check(not _ids(Estate.entries(sim.data, farm)).has("item_wheat"), "skończyło się – znika")


func test_fps_guard_lowers_and_reverts_when_useless() -> void:
	var dn: Node = load("res://view/world/day_night.gd").new()
	if not dn.has_method("_watch"):
		check(false, "brak strażnika")
		return
	(Engine.get_main_loop() as SceneTree).root.add_child(dn)
	if dn.has_method("setup") and dn.get("sun") == null:
		dn.call("setup")
	var feed := func(fps: float, seconds: float) -> void:
		for i in int(fps * seconds):
			dn.call("_watch", 1.0 / fps)
	feed.call(60.0, 6.0)
	check_eq(dn.relief, 0, "płynnie – bez zmian")
	feed.call(30.0, 4.5)
	check_eq(dn.relief, 1, "wolno – stopień w dół")
	feed.call(30.0, 9.0)
	check_eq(dn.relief, 0, "nic nie dało – wracamy do ładnej grafiki")
	check(dn._relief_done)
	dn.free()
