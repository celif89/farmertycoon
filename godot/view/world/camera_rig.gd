class_name CameraRig
extends Camera3D
## Kamera „dioramy” (odpowiednik src/view/cameraController.js): patrzy z góry pod kątem ok. 40°, wąski kąt (FOV 30°).
## Mysz: przeciąganie lewym – przesuwanie, kółko – płynny zoom w stronę kursora, przeciąganie z wciśniętym kółkiem
## (albo prawym przyciskiem) – obrót i pochylenie, Q/E – obrót o 90°, WASD/strzałki – ruch.
## Dotyk: jeden palec – przesuwanie (próg 12 px; krótsze dotknięcie = stuknięcie), dwa palce – szczypanie (zoom),
## przesuwanie i skręt (obrót); przytrzymanie palca = podpowiedź (long_pressed).
## Kamera dostaje tylko zdarzenia, których NIE zjadł interfejs (_unhandled_input) – okna i przyciski mają pierwszeństwo.

signal clicked(screen_pos: Vector2)
signal long_pressed(screen_pos: Vector2)
signal hovered(screen_pos: Vector2)
## Kamera „zgubiła się” (NaN) i wróciła do widoku startowego.
signal lost

const MIN_DIST := 4.5
const MAX_DIST := 300.0
const DRAG_THRESHOLD := 6.0
const LONG_PRESS_S := 0.55
## Obrót myszą: tyle radianów na punkt ekranu (cała szerokość okna ≈ pełny obrót).
const SPIN_YAW := 0.006
const SPIN_TILT := 0.004
const PITCH_MIN := 0.30
const PITCH_MAX := 1.35

var target := Vector3(18, 0, 18)
var target_goal := Vector3(18, 0, 18)
var distance := 48.0
var distance_goal := 48.0
var yaw := PI / 4.0
var yaw_goal := PI / 4.0
var home := {"target": Vector3(18, 0, 18), "distance": 48.0}
var enabled := true
## Węzeł, za którym kamera podąża (np. pomocnik); null = nie.
var follow: Node3D = null
## Czym gracz ostatnio dotknął ekranu: "mouse" albo "touch".
var last_pointer := "mouse"
## Przeciąganie palcem podglądu budowy: {"start": Callable(pos)->bool, "move": Callable(pos), "end": Callable()}.
var drag_hook: Dictionary = {}

var _keys := {}
var _drag: Dictionary = {}
## Obrót z wciśniętym kółkiem / prawym przyciskiem: {"button", "pos"} albo {}.
var _spin: Dictionary = {}
## Pochylenie dodane przez gracza (radiany; 0 = zwykłe, zależne od zbliżenia).
var tilt := 0.0
var tilt_goal := 0.0
var _was_drag := false
var _touches := {} # index → Vector2
var _touch_t := {} # index → czas ostatniego ruchu (ms) – do wykrywania „wiszących” palców
## Palec bez żadnego ruchu dłużej niż tyle ms przy nowym dotknięciu uznajemy za „ducha”.
const GHOST_MS := 1500
var _pinch: Dictionary = {}
var _long: Dictionary = {}


func _ready() -> void:
	fov = 30.0
	near = 0.5
	far = 700.0
	current = true
	_apply()


func set_home(t: Vector3, dist: float) -> void:
	home = {"target": t, "distance": dist}
	target = t
	target_goal = t
	distance = dist
	distance_goal = dist
	_apply()


## Kąt nachylenia: ok. 41° z daleka, trochę niżej przy zbliżeniu (ładniej widać kury).
func pitch_for(d: float) -> float:
	return clampf(deg_to_rad(lerpf(24.0, 41.0, VRand.smoothstep(5.0, 55.0, d))) + tilt, PITCH_MIN, PITCH_MAX)


func _apply() -> void:
	var pitch := pitch_for(distance)
	position = Vector3(
		target.x + cos(pitch) * sin(yaw) * distance,
		target.y + sin(pitch) * distance,
		target.z + cos(pitch) * cos(yaw) * distance)
	if position.distance_squared_to(target) > 0.0001:
		look_at(target, Vector3.UP)


## Punkt na płaszczyźnie y = 0 pod pozycją na ekranie (albo null).
func ground_point(screen_pos: Vector2) -> Variant:
	var from := project_ray_origin(screen_pos)
	var dir := project_ray_normal(screen_pos)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(from, dir)
	return hit


func clamp_target(v: Vector3) -> Vector3:
	var lim := ViewLayout.camera_limit()
	return Vector3(clampf(v.x, -lim, lim), v.y, clampf(v.z, -lim, lim))


## Zapomina wszystkie palce i przerwane gesty (błąd z tabletu z etapu 4.2: „wiszący” palec = każde stuknięcie to szczypanie).
func reset_gestures() -> void:
	_touches.clear()
	_touch_t.clear()
	_pinch = {}
	if _drag.get("hook", false) and drag_hook.has("end"):
		drag_hook.end.call()
	_drag = {}
	_spin = {}
	_long = {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_keys.clear()
		reset_gestures()


## Obrót o ćwierć obrotu (przyciski na tablecie, Q/E).
func rotate_by(quarters: int) -> void:
	yaw_goal = round(yaw_goal / (PI / 2.0)) * (PI / 2.0) + quarters * PI / 2.0


func zoom_by(factor: float) -> void:
	distance_goal = clampf(distance_goal * factor, MIN_DIST, MAX_DIST)


## Płynny przelot do punktu.
func fly_to(p: Vector3, dist: float = 0.0) -> void:
	target_goal = clamp_target(Vector3(p.x, maxf(0.0, p.y), p.z))
	if dist > 0.0:
		distance_goal = dist


## Czy ostatnie puszczenie kończyło przeciąganie (wtedy to nie kliknięcie).
func consume_drag() -> bool:
	var d := _was_drag
	_was_drag = false
	return d


## Trwające przeciąganie myszą ma pierwszeństwo przed interfejsem: kursor może przejechać nad paskiem albo oknem
## i tam puścić przycisk – mapa się wtedy nie „przykleja” do kursora.
func _input(event: InputEvent) -> void:
	if (_drag.is_empty() and _spin.is_empty()) or last_pointer != "mouse" or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion:
		var held: int = (event as InputEventMouseMotion).button_mask
		if not _spin.is_empty() and not (held & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT)):
			_spin = {} # puszczenie zginęło (np. poza oknem przeglądarki)
		if not _drag.is_empty() and not (held & MOUSE_BUTTON_MASK_LEFT):
			_was_drag = _drag.moved
			_drag = {}
		if _drag.is_empty() and _spin.is_empty():
			return
		_on_mouse_motion(event)
		_handled()
	elif event is InputEventMouseButton and not event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
		_on_mouse_button(event)
		_handled()


## Czy gracz właśnie przesuwa albo obraca mapę myszą.
func dragging() -> bool:
	return not _spin.is_empty() or bool(_drag.get("moved", false))


func _handled() -> void:
	if get_viewport() != null:
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_touch_drag(event)
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return # dotyk udający mysz – obsłużony wyżej
		_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		last_pointer = "mouse"
		_on_mouse_motion(event)
	elif event is InputEventMagnifyGesture:
		zoom_by(1.0 / maxf(0.2, event.factor))
	elif event is InputEventPanGesture:
		# gładzik na Macu: dwa palce – przesuwanie
		var pg: InputEventPanGesture = event
		var s := distance * 0.02
		target_goal = clamp_target(target_goal + Vector3(pg.delta.x * cos(yaw) + pg.delta.y * sin(yaw), 0.0, -pg.delta.x * sin(yaw) + pg.delta.y * cos(yaw)) * s)
	elif event is InputEventKey:
		_on_key(event)


# ---------- mysz ----------

func _on_mouse_button(e: InputEventMouseButton) -> void:
	last_pointer = "mouse"
	if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if not e.pressed:
			return
		var old := distance_goal
		var step := -1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		distance_goal = clampf(old * exp(step * 0.13 * maxf(1.0, e.factor)), MIN_DIST, MAX_DIST)
		var p: Variant = ground_point(e.position)
		if p != null:
			var k := 1.0 - distance_goal / old
			target_goal = clamp_target(target_goal + ((p as Vector3) - target_goal) * k)
		_handled()
		return
	if e.button_index == MOUSE_BUTTON_MIDDLE or e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed:
			_spin = {"button": e.button_index, "pos": e.position}
			follow = null
		elif _spin.get("button") == e.button_index:
			_spin = {}
		return
	if e.button_index != MOUSE_BUTTON_LEFT:
		return
	if e.pressed:
		var g: Variant = ground_point(e.position)
		_drag = {"pos": e.position, "ground": g, "moved": false, "hook": false}
		_was_drag = false
	else:
		if _drag.is_empty():
			return
		var moved: bool = _drag.moved
		_was_drag = moved
		_drag = {}
		if not moved:
			clicked.emit(e.position)


func _on_mouse_motion(e: InputEventMouseMotion) -> void:
	if not _spin.is_empty():
		var d: Vector2 = e.position - _spin.pos
		_spin.pos = e.position
		yaw_goal -= d.x * SPIN_YAW
		tilt_goal = clampf(tilt_goal + d.y * SPIN_TILT, -0.45, 0.75)
		return
	if _drag.is_empty():
		hovered.emit(e.position)
		return
	_drag_to(e.position, DRAG_THRESHOLD)


func _drag_to(pos: Vector2, threshold: float) -> void:
	if not _drag.moved and pos.distance_to(_drag.pos) > threshold:
		_drag.moved = true
		_long = {}
		if not _drag.hook:
			follow = null
	if _drag.hook:
		if _drag.moved and drag_hook.has("move"):
			drag_hook.move.call(pos)
		return
	if not _drag.moved or _drag.ground == null:
		return
	var p: Variant = ground_point(pos)
	if p == null:
		return
	var delta: Vector3 = (_drag.ground as Vector3) - (p as Vector3)
	delta.y = 0.0
	target = clamp_target(target + delta)
	target_goal = target
	_apply()


# ---------- dotyk ----------

func _on_touch(e: InputEventScreenTouch) -> void:
	last_pointer = "touch"
	if e.pressed:
		# pierwszy palec nowego dotyku – stare wpisy to „duchy”
		# BŁĄD z etapu 4.2 (tablet): system zabrał palec (gest systemowy), puszczenie nie przyszło – palec „wisi”
		# i każde kolejne stuknięcie było szczypaniem. Palce stojące bez ruchu od GHOST_MS – zapominamy.
		var now := Time.get_ticks_msec()
		for k in _touches.keys():
			if k != e.index and now - int(_touch_t.get(k, 0)) > GHOST_MS:
				_touches.erase(k)
				_touch_t.erase(k)
				_pinch = {}
		if _touches.is_empty():
			reset_gestures()
		_touches[e.index] = e.position
		_touch_t[e.index] = now
		if _touches.size() >= 2:
			if _drag.get("hook", false) and drag_hook.has("end"):
				drag_hook.end.call()
			_drag = {}
			_was_drag = true
			_long = {}
			_start_pinch()
			return
		_long = {"pos": e.position, "t": 0.0, "fired": false}
		var hook := false
		if drag_hook.has("start"):
			hook = drag_hook.start.call(e.position)
		_drag = {"pos": e.position, "ground": ground_point(e.position), "moved": false, "hook": hook}
		_was_drag = false
	else:
		var fired: bool = _long.get("fired", false)
		_long = {}
		_touches.erase(e.index)
		if not _pinch.is_empty():
			if _touches.size() < 2:
				_pinch = {}
				_was_drag = true
				if _touches.size() == 1:
					var rest: Vector2 = _touches.values()[0]
					_drag = {"pos": rest, "ground": ground_point(rest), "moved": true, "hook": false}
					return
			else:
				_start_pinch()
			return
		if _drag.is_empty():
			return
		var moved: bool = _drag.moved or fired
		_was_drag = moved
		if _drag.hook and drag_hook.has("end"):
			drag_hook.end.call()
		_drag = {}
		if not moved:
			clicked.emit(e.position)


func _on_touch_drag(e: InputEventScreenDrag) -> void:
	last_pointer = "touch"
	if not _touches.has(e.index):
		return
	_touches[e.index] = e.position
	_touch_t[e.index] = Time.get_ticks_msec()
	if not _pinch.is_empty() and _touches.size() >= 2:
		_move_pinch()
		return
	if _drag.is_empty():
		return
	_drag_to(e.position, DRAG_THRESHOLD * 2.0)


func _pinch_info() -> Dictionary:
	var v := _touches.values()
	var a: Vector2 = v[0]
	var b: Vector2 = v[1]
	return {"dist": maxf(10.0, a.distance_to(b)), "angle": atan2(b.y - a.y, b.x - a.x), "mid": (a + b) / 2.0}


func _start_pinch() -> void:
	var i := _pinch_info()
	_pinch = i
	_pinch["distance"] = distance
	_pinch["yaw"] = yaw
	_pinch["ground"] = ground_point(i.mid)
	follow = null


func _move_pinch() -> void:
	var i := _pinch_info()
	distance = clampf(_pinch.distance * (_pinch.dist / i.dist), MIN_DIST, MAX_DIST)
	distance_goal = distance
	var da: float = i.angle - _pinch.angle
	da = atan2(sin(da), cos(da))
	yaw = _pinch.yaw - da
	yaw_goal = yaw
	_apply()
	if _pinch.ground != null:
		var now: Variant = ground_point(i.mid)
		if now != null:
			var delta: Vector3 = (_pinch.ground as Vector3) - (now as Vector3)
			delta.y = 0.0
			target = clamp_target(target + delta)
			target_goal = target
			_apply()


# ---------- klawiatura ----------

func _on_key(e: InputEventKey) -> void:
	if e.pressed and not e.echo:
		if e.keycode == KEY_Q:
			rotate_by(-1)
		elif e.keycode == KEY_E:
			rotate_by(1)
	if e.keycode in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		if e.pressed:
			_keys[e.keycode] = true
		else:
			_keys.erase(e.keycode)


func _process(dt: float) -> void:
	# przytrzymanie palca = podpowiedź
	if not _long.is_empty() and not _long.fired and _touches.size() == 1:
		_long.t += dt
		if _long.t >= LONG_PRESS_S and not _drag.get("moved", false):
			_long.fired = true
			long_pressed.emit(_long.pos)
	if enabled and not _keys.is_empty():
		var speed := distance * 0.9 * dt
		var fx := 0.0
		var fz := 0.0
		if _keys.has(KEY_W) or _keys.has(KEY_UP):
			fz -= 1.0
		if _keys.has(KEY_S) or _keys.has(KEY_DOWN):
			fz += 1.0
		if _keys.has(KEY_A) or _keys.has(KEY_LEFT):
			fx -= 1.0
		if _keys.has(KEY_D) or _keys.has(KEY_RIGHT):
			fx += 1.0
		target_goal.y = 0.0
		target_goal.x += (fx * cos(yaw) + fz * sin(yaw)) * speed
		target_goal.z += (-fx * sin(yaw) + fz * cos(yaw)) * speed
		target_goal = clamp_target(target_goal)
		follow = null
	if follow != null and is_instance_valid(follow):
		target_goal = Vector3(follow.global_position.x, 0.0, follow.global_position.z)
	distance = VRand.damp(distance, distance_goal, 8.0, dt)
	yaw = VRand.angle_damp(yaw, yaw_goal, 18.0 if not _spin.is_empty() else 7.0, dt) # z ręką na kółku – od razu
	tilt = VRand.damp(tilt, tilt_goal, 18.0 if not _spin.is_empty() else 7.0, dt)
	target.x = VRand.damp(target.x, target_goal.x, 8.0, dt)
	target.z = VRand.damp(target.z, target_goal.z, 8.0, dt)
	target.y = VRand.damp(target.y, target_goal.y, 6.0, dt)
	# bezpiecznik: NaN → wracamy do widoku startowego zamiast pokazywać samo niebo
	for v in [target.x, target.y, target.z, target_goal.x, target_goal.z, distance, distance_goal, yaw, yaw_goal]:
		if is_nan(v) or is_inf(v):
			follow = null
			target = home.target
			target_goal = home.target
			distance = home.distance
			distance_goal = home.distance
			yaw = PI / 4.0
			yaw_goal = yaw
			lost.emit()
			break
	_apply()
