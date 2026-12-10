extends RefCounted
## Jedna kura / kogut / pisklę na ekranie (odpowiednik klasy AnimalActor z src/view/hensView.js + src/view/henNav.js).
## Widok tylko „gra” to, co postanowiła symulacja (animal.activity):
##   out – chodzi po wybiegu, dziobie, trzepocze, podchodzi do karmnika
##   toNest – idzie do kurnika (kolejka przed rampą), nesting – siedzi w skrzynce lęgowej, brooding (brood) – kwoka w gnieździe
##   sleeping – noc w kurniku, roof – kura na dachu kościoła (zdarzenie)
## Naprawa z JS „kury kręcą się przed kurnikiem”: każda kura ma swój punkt w kolejce, kura idąca do kurnika
## nie jest rozpychana, a gdy przez STUCK_SECONDS nie zbliża się do celu – „przeskakuje” do środka.

const WALK_SPEED := 0.75
const ARRIVE_RADIUS := 0.12
const QUEUE_GAP := 0.42
const STUCK_SECONDS := 2.5

var id := ""
var farm_id := ""
var kind := "hen" # hen | rooster | chick
var breed := ""
var coop_id := ""
var coop: Dictionary # słownik kurnika z warstwy kurników (run, ramp_bottom, ramp_top, queue_dir, feeder_pos, water_pos)
var model: Node3D
var parts: Dictionary
var sad: Node3D
var view: GameView3D

var pos := Vector3.ZERO
var heading := 0.0
var mode := "idle" # idle | walk | peck | eat | inside | nest | roof
var timer := 0.0
var path: Array = [] # [{p: Vector3, ramp: bool}]
var on_arrive := "" # co zrobić po dojściu: idle | eat | water | in_nest | in_home | (puste)
var speed := WALK_SPEED
var phase := 0.0
var peck := 0.0
var flap := 0.0
var hop := 0.0
var look_yaw := 0.0
var look_goal := 0.0
var spawn_scale := 1.0
var spawn_t := 0.0
var personal_delay := 0.0
var heading_in := false
var going_nest := false
var going_home := false
var leave_timer := 0.0
var leaving := false
var crow_t := 0.0
var feeder_side := 1.0
var _watch_best := INF
var _watch_timer := 0.0


static func kind_of(animal: Dictionary) -> String:
	if animal.get("stage") == "chick":
		return "chick"
	return "rooster" if animal.get("sex") == "rooster" else "hen"


func _init(animal: Dictionary, farm: Dictionary, coop_ref: Dictionary, game_view: GameView3D) -> void:
	view = game_view
	id = str(animal.id)
	farm_id = str(farm.id)
	kind = kind_of(animal)
	breed = str(animal.get("breed", "white"))
	coop_id = str(animal.get("coopId", ""))
	coop = coop_ref
	var ribbon: Variant = null if farm.get("ownerType") == "player" else farm.get("color")
	model = Models.create(kind, {"breed": animal.get("breed", "white"), "ribbon": ribbon})
	parts = model.get_meta("parts", {})
	var r := VRand.fx
	heading = r.next() * TAU
	timer = r.range_f(0.5, 2.0)
	phase = r.next() * 10.0
	personal_delay = r.range_f(0.0, 0.6)
	sad = preload("res://view/hens_parts/badges.gd").make_sad_cloud()
	sad.position.y = 0.35 if kind == "chick" else 0.85
	sad.visible = false
	model.add_child(sad)


func pick_aabb() -> AABB:
	if kind == "chick":
		return AABB(Vector3(-0.12, 0, -0.12), Vector3(0.24, 0.22, 0.24))
	if kind == "rooster":
		return AABB(Vector3(-0.25, 0, -0.35), Vector3(0.5, 0.8, 0.7))
	return AABB(Vector3(-0.22, 0, -0.3), Vector3(0.44, 0.65, 0.6))


# ---------- nawigacja (henNav.js) ----------

## Punkt w kolejce przed rampą (index 0 = sam dół rampy).
static func queue_point(bottom: Vector3, dir: Vector3, index: int) -> Vector2:
	var side := 0.0 if index == 0 else (0.18 if index % 2 == 1 else -0.18)
	return Vector2(bottom.x + dir.x * index * QUEUE_GAP - dir.z * side, bottom.z + dir.z * index * QUEUE_GAP + dir.x * side)


func _watch_reset() -> void:
	_watch_best = INF
	_watch_timer = 0.0


## Utknięcie: przez STUCK_SECONDS odległość do celu nie zmalała.
func _watch_update(dist: float, dt: float) -> bool:
	if dt <= 0.0:
		return false
	if dist < _watch_best - 0.05:
		_watch_best = dist
		_watch_timer = 0.0
		return false
	_watch_timer += dt
	return _watch_timer > STUCK_SECONDS


func run_point(near: Variant = null, radius: float = 0.0) -> Vector3:
	var rn: Dictionary = coop.run
	var m := 0.5
	var r := VRand.fx
	var x: float
	var z: float
	if near != null:
		var n: Vector3 = near
		x = clampf(n.x + r.range_f(-radius, radius), rn.min_x + m, rn.max_x - m)
		z = clampf(n.z + r.range_f(-radius, radius), rn.min_z + m + 0.8, rn.max_z - m)
	else:
		x = r.range_f(rn.min_x + m, rn.max_x - m)
		z = r.range_f(rn.min_z + m + 0.8, rn.max_z - m)
	return ViewLayout.ground(x, z)


func place_at(p: Vector3) -> void:
	pos = p
	model.position = p


func walk_to(points: Array, arrive: String, spd: float = WALK_SPEED) -> void:
	_watch_reset()
	path = points.duplicate()
	on_arrive = arrive
	speed = spd * VRand.fx.range_f(0.85, 1.15) * (0.8 if kind == "chick" else 1.0)
	mode = "walk"


func hide() -> void:
	mode = "inside"
	model.visible = false
	path = []
	heading_in = false


func show() -> void:
	model.visible = true


func ramp_path(up: bool, queue_index: int = 0) -> Array:
	var bottom: Vector3 = coop.ramp_bottom
	var top: Vector3 = coop.ramp_top
	if not up:
		return [{"p": bottom, "ramp": true}]
	# kolejka przed rampą: każda kura ma swój punkt, potem dół rampy, potem wejście
	var pts: Array = []
	if queue_index > 0:
		var q := queue_point(bottom, coop.queue_dir, queue_index)
		pts.append({"p": ViewLayout.ground(q.x, q.y), "ramp": false})
	pts.append({"p": bottom, "ramp": true})
	pts.append({"p": top, "ramp": true})
	return pts


func go_inside(arrive: String, spd: float, queue_index: int) -> void:
	heading_in = true
	_watch_reset()
	walk_to(ramp_path(true, queue_index), arrive, spd)


func come_out() -> void:
	show()
	place_at(coop.ramp_top)
	heading = 0.0
	var pts := ramp_path(false)
	pts.append({"p": run_point(), "ramp": false})
	walk_to(pts, "idle")


func go_to_feeder() -> void:
	var f: Vector3 = coop.feeder_pos
	feeder_side = -1.0 if VRand.fx.next() < 0.5 else 1.0
	var x := f.x + VRand.fx.range_f(-0.7, 0.7)
	var z := f.z + feeder_side * 0.55
	walk_to([{"p": ViewLayout.ground(x, z), "ramp": false}], "eat")


func idle() -> void:
	mode = "idle"
	timer = VRand.fx.range_f(0.8, 3.5)
	look_goal = VRand.fx.range_f(-0.8, 0.8)


func start_flap(t: float = 0.9) -> void:
	flap = t


## Co zrobić po dojściu do końca ścieżki.
func _arrived(what: String) -> void:
	match what:
		"idle":
			idle()
		"eat":
			mode = "eat"
			timer = VRand.fx.range_f(4.0, 8.0)
			heading = PI if feeder_side > 0.0 else 0.0
		"water":
			mode = "peck"
			timer = 1.5
		"in_nest":
			heading_in = false
			hide()
			going_nest = false
		"in_home":
			heading_in = false
			hide()
			going_home = false


func _set_pick(pick_type: String) -> void:
	view.add_pick(model, {"type": pick_type, "id": id, "farmId": farm_id}, pick_aabb(), 0)


## Dopasowanie do tego, co mówi symulacja. layer – warstwa kur (miejsca w gnieździe, kolejka).
func follow(animal: Dictionary, ctx: Dictionary, layer: Node) -> bool:
	var act: String = str(animal.get("activity", "out"))
	var want_nest: bool = J.truthy(animal.get("brood")) or act == "nesting"
	# na dachu kościoła
	if act == "roof":
		if mode != "roof":
			mode = "roof"
			show()
			place_at(ctx.roof_pos)
			path = []
			_set_pick("roofHen")
		return true
	if mode == "roof":
		_set_pick("hen")
		come_out()
		return true
	# w gnieździe (znoszenie albo wysiadywanie)
	if want_nest:
		if mode == "nest":
			return true
		var near_top := false
		if mode == "walk" and not path.is_empty() and path.back().ramp:
			near_top = pos.distance_to(coop.ramp_top) < 0.5
		var close := mode == "inside" or near_top
		if close or ctx.get("hurry", false) or mode != "walk" or not going_nest:
			enter_nest(layer)
			return true
		return false
	if mode == "nest":
		# wychodzi z gniazda przez kurnik na wybieg (albo zostaje w środku na noc)
		hide()
		if act == "out":
			come_out()
		return true
	if act == "toNest":
		if mode == "inside" or going_nest:
			return true
		going_nest = true
		show()
		go_inside("in_nest", 1.5, layer.queue_index(self))
		return true
	going_nest = false
	if act == "sleeping":
		if mode == "inside":
			return true
		if going_home:
			return false
		if ctx.late_night:
			hide()
			return true
		going_home = true
		go_inside("in_home", 0.95, layer.queue_index(self))
		return true
	# act == "out"
	going_home = false
	if mode == "inside":
		if not leaving:
			leaving = true
			leave_timer = personal_delay * 6.0
		if leave_timer <= 0.0:
			leaving = false
			come_out()
		return true
	return false


func enter_nest(layer: Node) -> void:
	var seat: Variant = layer.nest_seat_for(self)
	mode = "nest"
	path = []
	show()
	if seat != null:
		place_at(seat)
	heading = -PI / 2.0


## Zwykłe zachowanie na wybiegu.
func think(ctx: Dictionary, mother: Variant) -> void:
	if mode == "walk" or mode == "inside" or mode == "nest" or mode == "roof":
		return
	if mode == "eat" or mode == "peck":
		if timer <= 0.0:
			idle()
		return
	if mode != "idle" or timer > 0.0:
		return
	var r := VRand.fx
	if kind == "chick" and mother != null and mother.model.visible and mother.mode != "nest" and mother.mode != "inside":
		var m: Vector3 = mother.pos
		var a := r.next() * TAU
		var rn: Dictionary = coop.run
		var tx := clampf(m.x + cos(a) * 0.5, rn.min_x + 0.4, rn.max_x - 0.4)
		var tz := clampf(m.z + sin(a) * 0.5, rn.min_z + 0.6, rn.max_z - 0.4)
		var target := ViewLayout.ground(tx, tz)
		if target.distance_to(pos) > 0.3:
			walk_to([{"p": target, "ramp": false}], "idle", 1.2)
		else:
			idle()
		return
	var roll := r.next()
	if ctx.feeder_has_feed and roll < 0.12:
		go_to_feeder()
	elif roll < 0.55:
		var near: Variant = coop.ramp_bottom if kind == "chick" else null
		walk_to([{"p": run_point(near, 2.5), "ramp": false}], "idle")
	elif roll < 0.88:
		mode = "peck"
		timer = r.range_f(1.2, 3.0)
	elif roll < 0.95:
		start_flap()
		idle()
	else:
		var w: Vector3 = coop.water_pos
		walk_to([{"p": Vector3(w.x - 0.5, w.y, w.z), "ramp": false}], "water")


## Klatka: ruch (move_dt – czas gry przemnożony przez prędkość; 0 w pauzie) i animacje.
## others – lista aktorów tego samego kurnika; animate – czy blisko kamery (z daleka bez animacji nóg i skrzydeł).
func update(dt: float, move_dt: float, animal: Dictionary, ctx: Dictionary, others: Array, layer: Node, mother: Variant, animate: bool) -> void:
	timer -= move_dt
	if leaving:
		leave_timer -= move_dt
	follow(animal, ctx, layer)
	if move_dt > 0.0:
		think(ctx, mother)
	var moving := false

	if mode == "walk" and not path.is_empty() and move_dt > 0.0:
		var target: Dictionary = path[0]
		var tp: Vector3 = target.p
		var dx := tp.x - pos.x
		var dz := tp.z - pos.z
		var dist := sqrt(dx * dx + dz * dz)
		var step := speed * move_dt
		var ramp: bool = target.ramp
		# utknięcie: przez dłuższą chwilę nie zbliża się do celu
		if _watch_update(dist, move_dt):
			_watch_reset()
			if heading_in:
				view.fx("feathers", [pos + Vector3(0, 0.3, 0), 3])
				var cb := on_arrive
				on_arrive = ""
				path = []
				_arrived(cb)
				return
			path = []
			idle()
		elif dist <= maxf(step, 0.02 if ramp else ARRIVE_RADIUS):
			_watch_reset()
			pos = tp
			path.pop_front()
			if path.is_empty():
				var cb := on_arrive
				on_arrive = ""
				mode = "idle"
				timer = VRand.fx.range_f(0.5, 2.0)
				_arrived(cb)
		else:
			var k := step / dist
			pos.x += dx * k
			pos.z += dz * k
			if ramp:
				pos.y += (tp.y - pos.y) * k
			else:
				pos.y = ViewLayout.height_at(pos.x, pos.z)
			heading = VRand.angle_damp(heading, atan2(dx, dz), 10.0, dt)
			moving = true

	# rozpychanie się – ale kury idące do kurnika nie są rozpychane i nikogo nie blokują
	var walking_flat: bool = mode == "walk" and not path.is_empty() and not path[0].ramp
	if not heading_in and move_dt > 0.0 and (mode == "idle" or mode == "peck" or mode == "eat" or walking_flat):
		for o in others:
			if o == self or o.heading_in or o.mode == "inside" or o.mode == "nest" or o.mode == "roof":
				continue
			var ddx: float = pos.x - o.pos.x
			var ddz: float = pos.z - o.pos.z
			var d := sqrt(ddx * ddx + ddz * ddz)
			var mn := 0.18 if kind == "chick" or o.kind == "chick" else 0.38
			if d > 0.001 and d < mn:
				var push := (mn - d) * 0.5
				pos.x += (ddx / d) * push
				pos.z += (ddz / d) * push

	var sitting := mode == "nest"
	if animate and not parts.is_empty():
		_animate(dt, move_dt, moving, sitting, float(ctx.time))
	else:
		hop = 0.0
		if flap > 0.0:
			flap -= dt
	if crow_t > 0.0:
		crow_t -= dt

	if spawn_scale < 1.0:
		spawn_t += dt
		var t := minf(1.0, spawn_t / 0.6)
		spawn_scale = 1.0 if t >= 1.0 else 1.0 + sin(t * PI * 2.5) * (1.0 - t) * 0.5 - (1.0 - t) * (1.0 - t) * 0.9
		var s := maxf(0.01, spawn_scale)
		model.scale = Vector3(s, s, s)
	# zabezpieczenie: pozycja zawsze skończona i na mapie
	var half := ViewLayout.half()
	if not is_finite(pos.x) or not is_finite(pos.z):
		var rb: Vector3 = coop.ramp_bottom
		pos = rb
	pos.x = clampf(pos.x, -half, half)
	pos.z = clampf(pos.z, -half, half)
	if not is_finite(pos.y):
		pos.y = 0.0
	if model.has_meta("glow"):
		(model.get_meta("glow") as Node3D).rotation.y += dt * 1.5
	model.position = Vector3(pos.x, pos.y + hop, pos.z)
	model.rotation.y = heading


func _animate(dt: float, move_dt: float, moving: bool, sitting: bool, now: float) -> void:
	var p := parts
	var leg_l: Node3D = p.legL
	var leg_r: Node3D = p.legR
	var body: Node3D = p.body
	var head: Node3D = p.head
	var speed_ratio := speed / WALK_SPEED
	phase += move_dt * ((22.0 if kind == "chick" else 16.0) * speed_ratio if moving else 0.0)
	var swing := sin(phase) * 0.7 if moving else 0.0
	leg_l.rotation.x = VRand.damp(leg_l.rotation.x, swing, 20.0, dt)
	leg_r.rotation.x = VRand.damp(leg_r.rotation.x, -swing, 20.0, dt)
	leg_l.visible = not sitting
	leg_r.visible = not sitting
	var bob := absf(sin(phase)) * (0.02 if kind == "chick" else 0.025) if moving else sin(now * 3.0 + phase) * 0.004
	var pecking := mode == "peck" or mode == "eat"
	peck = peck + dt if pecking else 0.0
	var peck_dip := maxf(0.0, sin(peck * 9.0)) if pecking else 0.0
	body.rotation.x = VRand.damp(body.rotation.x, 0.45 if pecking else (0.08 if moving else 0.0), 8.0, dt)
	head.rotation.x = peck_dip * 1.1 if pecking else (-0.8 if crow_t > 0.0 else 0.0)
	if not moving and not pecking and VRand.fx.next() < dt * 0.5:
		look_goal = VRand.fx.range_f(-0.9, 0.9)
	look_yaw = VRand.damp(look_yaw, 0.0 if moving or pecking else look_goal, 6.0, dt)
	head.rotation.y = look_yaw
	if p.has("tail"):
		(p.tail as Node3D).rotation.x = sin(now * 4.0 + phase) * 0.06
	if mode == "roof" and VRand.fx.next() < dt * 0.3:
		start_flap(0.6)
	var wing_l: Node3D = p.wingL
	var wing_r: Node3D = p.wingR
	if flap > 0.0:
		flap -= dt
		var t := maxf(0.0, flap)
		var w := absf(sin(t * 35.0)) * 1.1
		wing_l.rotation.z = -w
		wing_r.rotation.z = w
		hop = 0.0 if sitting else sin((1.0 - t / 0.9) * PI) * 0.22
	else:
		wing_l.rotation.z = VRand.damp(wing_l.rotation.z, 0.0, 10.0, dt)
		wing_r.rotation.z = VRand.damp(wing_r.rotation.z, 0.0, 10.0, dt)
		hop = 0.0
	# w gnieździe: przysiad i „puszenie się”
	var body_y: float = p.get("bodyY", body.position.y)
	var sit_drop := -body_y + 0.08 if sitting else 0.0
	body.position.y = body_y + bob + sit_drop
	if sitting:
		var s := 1.05 + sin(now * 2.0 + phase) * 0.03
		body.scale = Vector3(s, s, s)
	else:
		body.scale = Vector3.ONE
