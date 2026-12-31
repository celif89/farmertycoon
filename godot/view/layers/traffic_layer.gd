extends ViewLayer
## Ruch pojazdów po drogach (odpowiednik src/view/trafficView.js): ciągniki (dojazd na pole, praca „wężykiem”, powrót),
## wóz ze zlewni, busik kolekcjonera i busik hurtownika. Trasy liczy ten sam planista co symulacja (godot/sim/nav):
## podwórko → brama → drogi (łuki na zakrętach) → brama → zagon. Widok tylko CZYTA stan.
## Pojazdy jadą prawą stroną drogi (mijają się), a gdy ktoś jedzie przed nimi w tę samą stronę – czekają
## („opóźnienie” lag) i potem nadrabiają. Przyczepa podąża za zaczepem ciągnika.
## Spod kół: kurz na polnych drogach latem, błoto po deszczu, pył przy pracy w polu (własne małe cząsteczki).
##
## Modele: "tractor" (opcja model; meta "parts": driver, tool, wheels), "trailer" (parts: wheels, load),
## "dairyTruck", "van". Brak modelu → zastępcza bryła (żeby dało się testować).
## world_pos: "van" (nad busikiem kolekcjonera), "tractor:<farmId>".

const RIGHT := 0.75 # przesunięcie na prawą stronę drogi (m)
const HITCH := 1.9 # zaczep za osią ciągnika
const TRAILER := 2.4 # od zaczepu do osi przyczepy
const DUST_ROAD := 0xd9c39a
const MUD := 0x6a4a30


## Pojazd: model, pozycja, kierunek, „spóźnienie” w korku, kurz spod kół.
class Vehicle:
	var model: Node3D
	var facing := 0.0 # obrót modelu względem +Z
	var pos := Vector3.ZERO
	var heading := 0.0
	var moving := false
	var moved := 0.0
	var lag := 0.0 # minuty gry spóźnienia przez czekanie w korku
	var on_road := false
	var dust: CPUParticles3D
	var dust_mode := ""
	var dust_hold := 0.0 # jak długo jeszcze sypie (s)
	var lights: Array = [] # reflektory (świecą o zmroku)

	func place(x: float, z: float, h: Variant, dt: float) -> void:
		var dx := x - pos.x
		var dz := z - pos.z
		var m := sqrt(dx * dx + dz * dz)
		# progi jak w JS przy 60 kl./s, ale liczone na sekundę (niezależnie od liczby klatek)
		var f := maxf(dt * 60.0, 0.05)
		moving = m > 0.004 * f
		if m > 0.02 * f:
			heading = VRand.angle_damp(heading, atan2(dx, dz), 9.0, dt)
		elif h != null and m > 0.001 * f:
			heading = VRand.angle_damp(heading, float(h), 6.0, dt)
		pos = Vector3(x, ViewLayout.height_at(x, z), z)
		model.position = pos
		model.rotation.y = heading + facing
		moved = m
		# poza brzegiem dioramy (wjazd z miasteczka) pojazdu nie widać – nie „wisi” nad krawędzią świata
		var lim := ViewLayout.half() - 2.5
		if absf(x) > lim or absf(z) > lim:
			model.visible = false


var _tractors := {} # farmId → {"v", "trailer", "parts", "trailer_parts", "model_name"}
var _truck: Vehicle
var _van: Vehicle
var _van_t := 0.0
var _wholesale: Vehicle
var _wholesale_t := 0.0
var _wholesale_farm := ""
var _routes := {}
var _smoke_t := {}
## Rzeczy, które zmieniają się rzadko, a liczyły się co klatkę (postój ciągnika, najbliższa droga, plan wozu z mlekiem) –
## odświeżane co pół sekundy. Bez tego sam ruch pojazdów zabierał połowę czasu klatki w dużym gospodarstwie.
var _slow := {}
const SLOW_MS := 500


func _slowly(key: String, make: Callable) -> Variant:
	var now := Time.get_ticks_msec()
	var c: Variant = _slow.get(key)
	if c == null or now >= c[0]:
		c = [now + SLOW_MS, make.call()]
		_slow[key] = c
	return c[1]


func setup() -> void:
	_build_fixed()


func _build_fixed() -> void:
	_truck = _vehicle(_model("dairyTruck"), -PI / 2.0)
	_truck.model.visible = false
	_van = _vehicle(_model("van"), 0.0)
	_van.model.visible = false
	_wholesale = _vehicle(_model("van", {"wholesale": true}), 0.0)
	_wholesale.model.visible = false


func reset(_state: Dictionary) -> void:
	for t in _tractors.values():
		_free_tractor(t)
	_tractors.clear()
	_routes.clear()
	_smoke_t.clear()
	_slow.clear()
	_van_t = 0.0
	_wholesale_t = 0.0
	_wholesale_farm = ""
	for v in [_truck, _van, _wholesale]:
		v.model.visible = false
		v.lag = 0.0
		v.dust.emitting = false
	# GameView3D czyści listę klikanych obiektów przed reset – rejestrujemy busik od nowa
	view.add_pick(_van.model, {"type": "collector"}, AABB(Vector3(-1.1, 0.0, -2.3), Vector3(2.2, 2.3, 4.6)))


func _free_tractor(t: Dictionary) -> void:
	for k in ["v", "trailer"]:
		var v: Vehicle = t[k]
		v.model.queue_free()
		v.dust.queue_free()


# ---------- modele ----------

func _model(model_name: String, opts: Dictionary = {}) -> Node3D:
	if Models.has(model_name):
		return Models.create(model_name, opts)
	return _placeholder(model_name)


## Zastępcza bryła, gdy modelu jeszcze nie ma (np. w trakcie przenoszenia modeli) – kształt i części jak w JS.
func _placeholder(model_name: String) -> Node3D:
	var g := Parts.group()
	var wheels: Array = []
	var parts := {}
	match model_name:
		"tractor":
			Parts.box(g, 1.4, 0.9, 2.2, 0xc9573f, 0, 1.0, 0)
			Parts.box(g, 1.1, 1.0, 1.0, 0x9fc6d8, 0, 1.9, -0.4)
			var driver := Parts.box(g, 0.4, 0.6, 0.4, 0x5b88b5, 0, 1.9, -0.4)
			var tool := Parts.box(g, 2.0, 0.3, 0.4, 0x948c80, 0, 0.4, -1.8)
			parts["driver"] = driver
			parts["tool"] = tool
			for p in [[-0.8, 0.6, -0.6, 0.6], [0.8, 0.6, -0.6, 0.6], [-0.75, 0.4, 0.8, 0.4], [0.75, 0.4, 0.8, 0.4]]:
				var w := Parts.cyl(g, p[1], p[1], 0.3, 0x4a4550, p[0], p[1], p[2], 10)
				w.rotation.z = PI / 2.0
				wheels.append(w)
		"trailer":
			Parts.box(g, 1.6, 0.5, 2.4, 0xa8744c, 0, 0.8, 0)
			parts["load"] = Parts.box(g, 1.4, 0.4, 2.2, 0xe8c86a, 0, 1.2, 0)
			for x in [-0.85, 0.85]:
				var w := Parts.cyl(g, 0.4, 0.4, 0.25, 0x4a4550, x, 0.4, 0, 10)
				w.rotation.z = PI / 2.0
				wheels.append(w)
		"dairyTruck":
			Parts.box(g, 3.6, 1.2, 1.7, 0xf7f1e6, -0.3, 1.2, 0)
			Parts.box(g, 1.2, 1.4, 1.7, 0x5b88b5, 2.0, 1.2, 0)
		_:
			Parts.box(g, 1.8, 1.6, 4.0, 0xf3e3c3, 0, 1.2, 0)
			Parts.box(g, 1.82, 0.5, 1.2, 0x9fc6d8, 0, 1.6, 1.3)
	parts["wheels"] = wheels
	g.set_meta("parts", parts)
	return g


func _vehicle(model: Node3D, facing: float) -> Vehicle:
	var v := Vehicle.new()
	v.model = model
	v.facing = facing
	add_child(model)
	v.dust = _make_dust()
	add_child(v.dust)
	_add_headlights(v)
	return v


## Reflektory: dwa małe świecące klocki z przodu modelu (przód = +Z, a dla modelu obróconego o facing – +X).
## Zapalają się o zmroku (lepiej niż w przeglądarce, gdzie pojazdy jeździły nocą po ciemku).
func _add_headlights(v: Vehicle) -> void:
	var box := _local_aabb(v.model, v.model, Transform3D.IDENTITY)
	if box.size == Vector3.ZERO:
		return
	var mat := Mat.of(0xfff2c0, {"emission": 0xffd890, "energy": 2.2, "snow": 0.0})
	var along_x := absf(v.facing) > 0.1
	var y := box.position.y + box.size.y * 0.32
	for s in [-1.0, 1.0]:
		var pos: Vector3
		if along_x:
			var front := box.end.x if v.facing < 0.0 else box.position.x
			pos = Vector3(front + 0.02 * signf(front), y, box.get_center().z + s * box.size.z * 0.32)
		else:
			pos = Vector3(box.get_center().x + s * box.size.x * 0.32, y, box.end.z + 0.02)
		var l := Parts.box(v.model, 0.16, 0.12, 0.16, 0xfff2c0, pos.x, pos.y, pos.z, mat)
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l.visible = false
		v.lights.append(l)


## Prostopadłościan obejmujący bryły modelu (w układzie modelu).
static func _local_aabb(root: Node3D, n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.get_children():
		if not (c is Node3D):
			continue
		var cxf: Transform3D = xf * (c as Node3D).transform
		var b := AABB()
		var has := false
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			b = cxf * (c as MeshInstance3D).mesh.get_aabb()
			has = true
		var sub := _local_aabb(root, c, cxf)
		if sub.size != Vector3.ZERO:
			b = sub if not has else b.merge(sub)
			has = true
		if has:
			out = b if first else out.merge(b)
			first = false
	return out


static func _parts(n: Node3D) -> Dictionary:
	var p: Variant = n.get_meta("parts", {}) if n != null else {}
	return p if p is Dictionary else {}


# ---------- kurz i błoto spod kół ----------

## Małe cząsteczki (CPU – działa też na tablecie): kłęby rosną i znikają, nie rzucają cieni.
func _make_dust() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 18
	p.lifetime = 1.3
	p.local_coords = false
	p.emitting = false
	p.mesh = Geo.ico(0.32, 0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35
	p.direction = Vector3(0, 1, 0)
	p.spread = 55.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0, 0.25, 0)
	p.damping_min = 0.6
	p.damping_max = 1.2
	p.angular_velocity_min = -60.0
	p.angular_velocity_max = 60.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.35))
	c.add_point(Vector2(0.35, 1.0))
	c.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = c
	return p


## Tryb kurzu: "" (nic), "dust" (polna droga latem), "mud" (błoto po deszczu), "soil"/"straw" (praca w polu).
func _set_dust(v: Vehicle, mode: String, at: Vector3, far: bool, dt: float) -> void:
	if mode != "":
		v.dust_hold = 0.25
	else:
		v.dust_hold -= dt
	var on := not far and v.dust_hold > 0.0
	if mode != "" and mode != v.dust_mode:
		v.dust_mode = mode
		var p := v.dust
		match mode:
			"mud":
				p.material_override = Mat.of(MUD, {"alpha": 0.85, "snow": 0.0})
				p.amount = 10
				p.gravity = Vector3(0, -6.0, 0)
				p.initial_velocity_min = 1.2
				p.initial_velocity_max = 2.2
				p.spread = 35.0
				p.scale_amount_min = 0.18
				p.scale_amount_max = 0.35
				p.lifetime = 0.6
			_:
				var col: int = DUST_ROAD
				if mode == "soil":
					col = Pal.P.soilLight
				elif mode == "straw":
					col = Pal.P.straw
				p.material_override = Mat.of(col, {"alpha": 0.5, "snow": 0.0})
				p.amount = 18 if mode == "dust" else 14
				p.gravity = Vector3(0, 0.25, 0)
				p.initial_velocity_min = 0.4
				p.initial_velocity_max = 1.1
				p.spread = 55.0
				p.scale_amount_min = 0.6
				p.scale_amount_max = 1.2
				p.lifetime = 1.3
	v.dust.position = at
	if v.dust.emitting != on:
		v.dust.emitting = on


# ---------- trasy ----------

## Zakres drogi (w metrach od startu), na którym trzymamy się prawej strony.
static func _road_span(route: Dictionary) -> Variant:
	var s := 0.0
	var a: Variant = null
	var b: Variant = null
	for leg in route.get("legs", []):
		var pts: Variant = leg.get("smooth") if leg.get("smooth") != null else leg.get("pts")
		var l: float = float(NavGeom.poly_length(pts if pts != null else []))
		if leg.get("kind") == "road":
			a = s
			b = s + l
		s += l
	return null if a == null else [a, b]


func _route(key: String, make: Callable) -> Variant:
	if _routes.has(key):
		return _routes[key]
	var r: Variant = make.call()
	if r is Dictionary and (r as Dictionary).has("m"):
		r["span"] = _road_span(r)
	else:
		r = null
	if _routes.size() > 200:
		_routes.clear()
	_routes[key] = r
	return r


## Pozycja na trasie dla ułamka czasu f: z przesunięciem na prawą stronę na odcinku drogowym.
static func _route_pos(route: Dictionary, f: float, side: float = 1.0) -> Dictionary:
	var p: Dictionary = NavGeom.point_at(route.m, f)
	var off := 0.0
	var span: Variant = route.get("span")
	if span is Array:
		var a: float = span[0]
		var b: float = span[1]
		off = side * RIGHT * VRand.smoothstep(a, a + 4.0, p.s) * (1.0 - VRand.smoothstep(b - 4.0, b, p.s))
	var h: float = p.heading
	# prawa strona przy kierunku heading (x = sin, z = cos): wektor (-cos, sin)
	return {"x": float(p.x) - cos(h) * off, "z": float(p.z) + sin(h) * off, "heading": h, "s": p.s}


## Czy przed pojazdem (w tę samą stronę) jedzie / stoi inny pojazd na drodze.
func _blocked(v: Vehicle, all: Array) -> bool:
	if not v.on_road or v.lag > 8.0:
		return false
	var fx0 := sin(v.heading)
	var fz0 := cos(v.heading)
	for o in all:
		var ov: Vehicle = o
		if ov == v or not ov.model.visible or not ov.on_road:
			continue
		var dx := ov.pos.x - v.pos.x
		var dz := ov.pos.z - v.pos.z
		var d := sqrt(dx * dx + dz * dz)
		if d > 7.0 or d < 0.01:
			continue
		var ahead := (dx * fx0 + dz * fz0) / d
		var same := sin(ov.heading) * fx0 + cos(ov.heading) * fz0
		if ahead > 0.85 and same > 0.3:
			return true
	return false


# ---------- sync: ciągniki gospodarstw ----------

func sync(state: Dictionary) -> void:
	for farm in state.get("farms", []):
		var machines: Variant = farm.get("machines")
		var tr: Variant = machines.get("tractor") if machines is Dictionary else null
		var cur: Variant = _tractors.get(farm.id)
		if tr == null:
			if cur != null:
				_free_tractor(cur)
				_tractors.erase(farm.id)
			continue
		var model_name: String = str(tr.get("model", ""))
		if cur != null and cur.model_name == model_name:
			continue
		if cur != null:
			_free_tractor(cur)
		var model := _model("tractor", {"model": tr.get("model")})
		var v := _vehicle(model, 0.0)
		view.add_pick(model, {"type": "tractor", "farmId": farm.id}, AABB(Vector3(-1.2, 0.0, -1.9), Vector3(2.4, 2.7, 3.8)))
		var park: Dictionary = NavSites.park_spot(state, data, farm)
		v.pos = Vector3(park.x, ViewLayout.height_at(park.x, park.z), park.z)
		v.heading = PI
		model.position = v.pos
		model.rotation.y = PI
		var trailer := _vehicle(_model("trailer"), 0.0)
		trailer.model.visible = false
		trailer.pos = Vector3(park.x, 0.0, float(park.z) - 4.0)
		_tractors[farm.id] = {"v": v, "trailer": trailer, "parts": _parts(model), "trailer_parts": _parts(trailer.model), "model_name": model_name}


func world_pos(what: String) -> Variant:
	if what == "van" and _van != null and _van.model.visible:
		return _van.pos + Vector3(0, 2.5, 0)
	if what.begins_with("tractor:"):
		var t: Variant = _tractors.get(what.substr(8))
		if t != null:
			return (t.v as Vehicle).pos + Vector3(0, 2.6, 0)
	return null


# ---------- co klatkę ----------

func update(ctx: Dictionary) -> void:
	var state: Dictionary = ctx.state
	var dt: float = ctx.dt
	var now: float = ctx.minute
	var frac := now - floorf(now)
	var game_dt: float = ctx.game_dt
	var focus: Vector3 = ctx.focus
	var far_r := float(ctx.cam_distance) * 1.6 + 25.0
	var all: Array = []
	for t in _tractors.values():
		all.append(t.v)
	all.append_array([_truck, _van, _wholesale])
	var weather: Variant = state.get("weather")
	var today: Variant = weather.get("today", {}).get("type") if weather is Dictionary and weather.get("today") is Dictionary else null
	var yesterday: Variant = weather.get("yesterday", {}).get("type") if weather is Dictionary and weather.get("yesterday") is Dictionary else null
	var wet := Weather.is_rainy(data, today) or Weather.is_rainy(data, yesterday)
	var dusty: bool = not wet and (today == "sun" or today == "drought")
	var lamps: bool = float(ctx.get("night", 0.0)) > 0.35

	# ---------- ciągniki ----------
	for farm in state.get("farms", []):
		var actor: Variant = _tractors.get(farm.id)
		if actor == null:
			continue
		var v: Vehicle = actor.v
		var trailer: Vehicle = actor.trailer
		var parts: Dictionary = actor.parts
		var tr: Dictionary = farm.machines.tractor
		var task: Variant = null
		var work: Variant = farm.get("work")
		if work is Dictionary:
			for t in work.get("queue", []):
				if t.get("status") == "running" and t.get("method") == "machine":
					task = t
					break
		var wait := _blocked(v, all)
		v.lag = maxf(0.0, v.lag + (game_dt if wait else -game_dt * 0.5))
		var target: Variant = null
		var working := false
		v.on_road = false
		var owner: Variant = farm
		if task != null and task.get("targetFarmId") != null:
			owner = _farm_by_id(state, str(task.targetFarmId))
		if task != null and float(J.nz(task.get("travel"), 0.0)) > 0.0:
			if float(J.nz(task.get("travelLeft"), 0.0)) > 0.0:
				var from: Variant = task.get("from")
				var fk := "%s,%s" % [from.get("x") if from is Dictionary else null, from.get("z") if from is Dictionary else null]
				var r: Variant = _route("drive|%s|%s|%s" % [farm.id, task.get("id"), fk], func() -> Variant: return Work.drive_route(state, data, farm, task))
				if r != null:
					var f: float = (float(task.travel) - float(task.travelLeft) + frac - v.lag) / float(task.travel)
					target = _route_pos(r, f)
					v.on_road = r.span is Array and target.s > r.span[0] and target.s < r.span[1]
			else:
				var area: Variant = NavSites.work_area(data, owner, task)
				if area != null:
					var key := "serp|%s|%s" % [area.plotId, ",".join(PackedStringArray((area.rect as Array).map(func(x: Variant) -> String: return str(x))))]
					var m: Variant = _routes.get(key)
					if m == null:
						m = NavGeom.measure(NavGeom.smooth_corners(NavSites.serpentine_path(area), 0.7))
						_routes[key] = m
					var p: Dictionary = NavGeom.point_at(m, 1.0 - float(task.get("left", 0.0)) / maxf(1.0, float(task.get("duration", 1.0))), false)
					target = {"x": p.x, "z": p.z, "heading": p.heading}
					working = true
					v.lag = 0.0
		elif tr.get("trip") != null:
			var trip: Dictionary = tr.trip
			var r: Variant = _route("trip|%s|%s" % [farm.id, trip.get("start")], func() -> Variant: return NavRoutes.measured_route(state, data, trip.from, trip.to, {"mode": "vehicle"}))
			if r != null:
				var f: float = (now - float(trip.start) - v.lag) / maxf(1.0, float(trip.end) - float(trip.start))
				target = _route_pos(r, f)
				v.on_road = r.span is Array and target.s > r.span[0] and target.s < r.span[1]
		if target == null:
			var at: Variant = tr.get("at")
			if at == null:
				at = _slowly("park" + str(farm.id), func() -> Variant: return NavSites.park_spot(state, data, farm))
			target = {"x": at.x, "z": at.z, "heading": null if tr.get("at") != null else PI}
			v.lag = 0.0
		# gładko: pozycja dąży do celu (przy przeskoku trasy nie „teleportuje się”)
		var k := 1.0 - exp(-dt * (10.0 if working else 14.0))
		var tx: float = target.x
		var tz: float = target.z
		if Vector2(tx - v.pos.x, tz - v.pos.z).length() > 25.0:
			k = 1.0
		v.model.visible = true
		v.place(v.pos.x + (tx - v.pos.x) * k, v.pos.z + (tz - v.pos.z) * k, target.heading, dt)
		var broken: bool = J.truthy(tr.get("broken"))
		v.model.rotation = Vector3(0.06 if broken else 0.0, v.heading, 0.08 if broken else 0.0)
		if parts.get("driver") is Node3D:
			(parts.driver as Node3D).visible = v.moving or working
		# narzędzie: przyczepa (nawożenie, zbiór warzyw) albo osprzęt z tyłu
		var tool: Variant = null
		if task != null:
			var bed: Variant = null
			if owner is Dictionary:
				for b in owner.get("beds", []):
					if b.id == task.get("bedId"):
						bed = b
						break
			if data.machines.work.has(str(task.get("action"))):
				tool = Work.machine_tool(data, task.action, bed)
		var use_trailer: bool = tool == "trailer"
		if parts.get("tool") is Node3D:
			(parts.tool as Node3D).visible = task != null and not use_trailer
		trailer.model.visible = use_trailer
		for w in parts.get("wheels", []):
			if w is Node3D:
				(w as Node3D).rotation.x += v.moved * 1.6
		_update_trailer(v, trailer, actor.trailer_parts, use_trailer, task)
		# kurz z polnej drogi latem, błoto po deszczu, pył przy pracy
		var far := v.pos.distance_squared_to(focus) > far_r * far_r
		var mode := ""
		var back := v.pos + Vector3(-sin(v.heading) * 1.6, 0.3, -cos(v.heading) * 1.6)
		if v.moving:
			if working:
				var act: String = str(task.get("action", ""))
				mode = "straw" if act == "harvest" or act == "mow" else "soil"
			elif v.on_road and (dusty or wet):
				var road: Dictionary = _slowly("road" + str(farm.id), func() -> Variant: return NavRoads.nearest_road(data, {"x": v.pos.x, "z": v.pos.z}))
				if road.get("kind") != "main":
					mode = "mud" if wet else "dust"
		_set_dust(v, mode, back, far, dt)
		# zepsuty ciągnik dymi
		if broken:
			var st: float = _smoke_t.get(farm.id, 0.0) - dt
			if st <= 0.0:
				st = 0.6
				view.fx("puff", [v.pos + Vector3(0, 1.6, 0.6)])
			_smoke_t[farm.id] = st

	_update_truck(dt, state, now, game_dt, all, focus, far_r, dusty, wet)
	_update_vans(dt, state, all, float(ctx.speed))
	# reflektory o zmroku (tylko pojazdy w ruchu albo w trasie)
	for v in all:
		var on: bool = lamps and (v as Vehicle).model.visible and ((v as Vehicle).moving or (v as Vehicle).on_road)
		for l in (v as Vehicle).lights:
			(l as Node3D).visible = on


func _farm_by_id(state: Dictionary, id: String) -> Variant:
	for f in state.get("farms", []):
		if f.id == id:
			return f
	return null


## Przyczepa: oś ciągnie się za zaczepem (poprawnie „ścina” zakręty).
func _update_trailer(v: Vehicle, trailer: Vehicle, tparts: Dictionary, use_trailer: bool, task: Variant) -> void:
	var hx := v.pos.x - sin(v.heading) * HITCH
	var hz := v.pos.z - cos(v.heading) * HITCH
	var dx := hx - trailer.pos.x
	var dz := hz - trailer.pos.z
	var d := sqrt(dx * dx + dz * dz)
	if not use_trailer or d > TRAILER * 3.0 or d < 1e-3:
		dx = sin(v.heading)
		dz = cos(v.heading)
		d = 1.0
	var tx := hx - (dx / d) * TRAILER
	var tz := hz - (dz / d) * TRAILER
	var tmoved := Vector2(tx - trailer.pos.x, tz - trailer.pos.z).length()
	trailer.pos = Vector3(tx, ViewLayout.height_at(tx, tz), tz)
	trailer.heading = atan2(dx, dz)
	trailer.model.position = trailer.pos
	trailer.model.rotation.y = trailer.heading
	for w in tparts.get("wheels", []):
		if w is Node3D:
			(w as Node3D).rotation.x += tmoved * 2.2
	if tparts.get("load") is Node3D:
		var load_on := false
		if task != null:
			if task.get("action") == "harvest":
				load_on = 1.0 - float(task.get("left", 0.0)) / maxf(1.0, float(task.get("duration", 1.0))) > 0.3
			else:
				load_on = task.get("action") == "fertilize"
		(tparts.load as Node3D).visible = load_on


## Wóz ze zlewni: z miasteczka (wschód) jedzie drogami pod bramy gospodarstw z krowami,
## staje na chwilę (bańki) i wraca. Pod bramą gracza jest dokładnie o godzinie odbioru mleka.
func _update_truck(dt: float, state: Dictionary, now: float, game_dt: float, all: Array, focus: Vector3, far_r: float, dusty: bool, wet: bool) -> void:
	var D: Dictionary = data.town.get("dairy", {})
	var farms: Array = _slowly("dairy", func() -> Variant:
		return state.get("farms", []).filter(func(f: Dictionary) -> bool:
			return f.get("livestock", []).any(func(a: Dictionary) -> bool: return a.get("species") == "cow")))
	var v := _truck
	if farms.is_empty() or D.is_empty():
		v.model.visible = false
		v.dust.emitting = false
		return
	var g: Dictionary = data.map.roads
	# kolejność postojów: najpierw gracz (o pełnej godzinie), potem pozostali, powrót do miasteczka
	var order: Array = []
	for f in farms:
		if f.get("ownerType") == "player":
			order.append(f.plotId)
	for f in farms:
		if f.get("ownerType") != "player":
			order.append(f.plotId)
	var key := "truck|" + ",".join(PackedStringArray(order))
	var plan: Variant = _routes.get(key)
	if plan == null:
		plan = _truck_plan(g, order)
		_routes[key] = plan
	if plan == null:
		v.model.visible = false
		return
	var m: Dictionary = plan.m
	var spd: float = float(D.get("truckSpeed", 6.0))
	var stop_min: float = float(D.get("truckStopMin", 8.0))
	# oś czasu: [jazda do 1. postoju][postój][jazda][postój]...[powrót]
	var legs: Array = []
	var prev := 0.0
	for s in plan.stopS:
		legs.append({"drive": (float(s) - prev) / spd, "from": prev, "to": float(s), "last": false})
		prev = float(s)
	legs.append({"drive": (float(m.totalCost) - prev) / spd, "from": prev, "to": float(m.totalCost), "last": true})
	var mod := GameTime.minute_of_day(now, data)
	var arrive_first: float = float(D.get("truckHour", 9.5)) * 60.0
	var t: float = mod - (arrive_first - float(legs[0].drive)) - v.lag
	var cost: Variant = null
	for leg in legs:
		if t < 0.0:
			break
		if t <= leg.drive:
			cost = leg.from + (leg.to - leg.from) * (t / maxf(0.01, leg.drive))
			break
		t -= leg.drive
		if leg.last:
			break
		if t <= stop_min:
			cost = leg.to
			break
		t -= stop_min
	v.model.visible = cost != null
	if cost == null:
		v.lag = 0.0
		v.dust.emitting = false
		return
	var p := _route_pos(plan, float(cost) / maxf(0.01, float(m.totalCost)))
	v.on_road = true
	var wait := _blocked(v, all)
	v.lag = maxf(0.0, v.lag + (game_dt if wait else -game_dt * 0.5))
	v.place(p.x, p.z, p.heading, dt)
	# kurz za wozem na polnych drogach
	var mode := ""
	if v.moving and (dusty or wet):
		var road: Dictionary = _slowly("road_truck", func() -> Variant: return NavRoads.nearest_road(data, {"x": v.pos.x, "z": v.pos.z}))
		if road.get("kind") != "main":
			mode = "mud" if wet else "dust"
	var back := v.pos + Vector3(-sin(v.heading) * 2.2, 0.3, -cos(v.heading) * 2.2)
	_set_dust(v, mode, back, v.pos.distance_squared_to(focus) > far_r * far_r, dt)


func _truck_plan(g: Dictionary, order: Array) -> Variant:
	var nodes: Array = [g.town]
	for pid in order:
		var plot: Dictionary = data.map.plots.get(pid, {})
		if plot.has("gate"):
			nodes.append(plot.gate.get("road"))
	nodes.append(g.town)
	var pts: Array = []
	var marks: Array = []
	for i in nodes.size() - 1:
		var ids: Variant = NavRoads.road_path(data, nodes[i], nodes[i + 1])
		if ids is Array:
			for id in ids:
				var p: Dictionary = NavRoads.node_point(data, id)
				if pts.is_empty() or Vector2(pts.back().x - p.x, pts.back().z - p.z).length() > 0.05:
					pts.append(p)
		marks.append(pts.size() - 1)
	if pts.size() < 2:
		return null
	var m: Dictionary = NavGeom.measure(NavGeom.smooth_corners(pts, J.nz(g.get("curveRadius"), 3.0)), {"turnSlow": 0.8})
	# postoje: odległość wzdłuż trasy najbliższa węzłom bram
	var stop_s: Array = []
	for j in marks.size() - 1:
		var target: Dictionary = pts[maxi(0, marks[j])]
		var best := 0.0
		var bd := INF
		var mp: Array = m.pts
		for i in mp.size():
			var dd := Vector2(mp[i].x - target.x, mp[i].z - target.z).length()
			if dd < bd:
				bd = dd
				best = m.cost[i]
		stop_s.append(best)
	return {"m": m, "stopS": stop_s, "span": [0.0, m.length]}


## Busik kolekcjonera (pod sklep) i hurtownika (pod bramę gospodarstwa) – przyjeżdżają z miasteczka drogą.
func _update_vans(dt: float, state: Dictionary, all: Array, speed: float) -> void:
	var g: Dictionary = data.map.roads
	var active: Array = []
	var events: Variant = state.get("events")
	if events is Dictionary:
		active = events.get("active", [])
	var collector := false
	var deal: Variant = null
	for a in active:
		if a.get("defId") == "collector":
			collector = true
		elif a.get("defId") == "wholesaler" and deal == null:
			deal = a
	var shop := ViewLayout.shop()
	# JS: (sklep + 6,5; + 6,2) – tam stoi kapliczka (ViewLayout.SHRINE), busik stawał na niej; tu 3 m bliżej sklepu
	var shop_stop := {"x": float(shop.x) + 3.5, "z": float(shop.z) + 6.2}
	var rc: Variant = _route("van|collector", func() -> Variant: return NavRoutes.measured_route(state, data, {"node": g.town}, shop_stop, {"mode": "vehicle"}))
	_van_t = _drive_van(_van, rc, _van_t, collector, dt, all, speed)
	if deal != null and deal.get("farmId") != null:
		_wholesale_farm = str(deal.farmId)
	var farm: Variant = _farm_by_id(state, _wholesale_farm) if _wholesale_farm != "" else null
	if farm != null:
		var gate: Dictionary = NavSites.plot_gate(data, farm.plotId)
		var stop := {"x": float(gate.at.x) - float(gate.inward.x) * 2.2 + float(gate.inward.z) * 3.0, "z": float(gate.at.z) - float(gate.inward.z) * 2.2 + float(gate.inward.x) * 3.0}
		var rw: Variant = _route("van|wholesale|" + str(farm.id), func() -> Variant: return NavRoutes.measured_route(state, data, {"node": g.town}, stop, {"mode": "vehicle"}))
		_wholesale_t = _drive_van(_wholesale, rw, _wholesale_t, deal != null, dt, all, speed)
	else:
		_wholesale.model.visible = false


## Dojazd / odjazd busika: t 0..1 wzdłuż trasy (w realnych sekundach, szybciej przy przyspieszeniu gry; w pauzie stoi).
func _drive_van(v: Vehicle, route: Variant, t: float, present: bool, dt: float, all: Array, speed: float) -> float:
	if route == null:
		return 0.0
	var len: float = float(route.m.length)
	var rate := (minf(4.0, maxf(1.0, speed)) * 9.0) / maxf(20.0, len) # ok. 9 m/s przy ×1
	if speed <= 0.0:
		rate = 0.0
	v.on_road = true
	var wait := present and t < 1.0 and _blocked(v, all)
	var next := clampf(t + (0.0 if wait else (dt if present else -dt) * rate), 0.0, 1.0)
	v.model.visible = next > 0.0
	if not v.model.visible:
		return next
	# w drodze powrotnej jedzie tą samą trasą do tyłu
	var p := _route_pos(route, next, 1.0 if present else -1.0)
	v.place(p.x, p.z, float(p.heading) if present else float(p.heading) + PI, dt)
	return next
