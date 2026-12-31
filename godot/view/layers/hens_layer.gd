extends ViewLayer
## Kury, koguty i pisklęta wszystkich gospodarstw (odpowiednik src/view/hensView.js).
## Ruch przyspiesza razem z czasem gry (×2, ×4…), w pauzie zwierzęta tylko oddychają i się rozglądają.
## Z daleka (poza zasięgiem kamery) kury się przesuwają, ale bez animacji nóg i skrzydeł; cienie kur gasną, gdy kamera jest daleko.
##
## Dla innych: world_pos("<id kury>") – nad kurą; crow(coop_id) – kogut pieje (zwraca pozycję albo null);
## poke(hen_id) – kura trzepocze po stuknięciu (pozycja albo null); actor(id) – aktor (hen_actor.gd).

const HenActor := preload("res://view/hens_parts/hen_actor.gd")

## Odległość (od kamery), poniżej której kury są animowane.
const ANIM_DISTANCE := 70.0
## Odległość kamery od punktu, poniżej której kury rzucają cienie (jak smallShadows w JS).
const SHADOW_DISTANCE := 70.0

var actors := {} # id → HenActor
var _pop_ids := {}
var _shadows := true
var _by_coop := {} # coop_id → [aktorzy] (do rozpychania i kolejki)


func reset(_state: Dictionary) -> void:
	for id in actors:
		var a: HenActor = actors[id]
		if is_instance_valid(a.model):
			a.model.queue_free()
	actors.clear()
	_by_coop.clear()
	_pop_ids.clear()


func actor(id: String) -> HenActor:
	return actors.get(id)


func _coops() -> Node:
	return view.layer("coops")


## Dopasowuje zwierzęta na ekranie do symulacji (nowe z efektem „pop” po zakupie).
func sync(state: Dictionary) -> void:
	var coops := _coops()
	if coops == null:
		return
	var alive := {}
	for farm in state.get("farms", []):
		for a in farm.get("animals", []):
			alive[str(a.id)] = [a, farm]
	var changed_any := false
	for id in actors.keys():
		var ac: HenActor = actors[id]
		var rec: Variant = alive.get(id)
		var ref: Dictionary = coops.get_ref(ac.coop_id)
		var changed := false
		if rec != null:
			var an: Dictionary = rec[0]
			changed = HenActor.kind_of(an) != ac.kind or str(an.get("coopId", "")) != ac.coop_id or str(an.get("breed", "white")) != ac.breed \
				or ref.is_empty() or not is_same(ref, ac.coop)
		if rec == null or changed:
			changed_any = true
			var was_visible := ac.model.visible
			ac.model.queue_free()
			actors.erase(id)
			if rec == null and was_visible:
				view.fx("feathers", [ac.pos + Vector3(0, 0.3, 0), 10])
			if changed:
				var fresh := _create(rec[0], rec[1])
				if fresh != null:
					# kurnik przestawiony daleko – kury przenoszą się z nim (nie idą przez całą wieś)
					fresh.place_at(ac.pos if ac.pos.distance_to(fresh.coop.ramp_bottom) < 14.0 else fresh.run_point())
					fresh.mode = "idle" if ac.mode == "walk" else ac.mode
					fresh.model.visible = was_visible
					if HenActor.kind_of(rec[0]) != ac.kind:
						fresh.spawn_scale = 0.0
						view.fx("sparkle", [ac.pos + Vector3(0, 0.3, 0), 10])
	for id in alive:
		if actors.has(id):
			continue
		var a: Dictionary = alive[id][0]
		var ac := _create(a, alive[id][1])
		if ac == null:
			continue
		changed_any = true
		if _pop_ids.has(id):
			var p := ac.run_point()
			ac.place_at(p)
			ac.spawn_scale = 0.0
			ac.model.scale = Vector3(0.01, 0.01, 0.01)
			ac.start_flap()
			view.fx("feathers", [p + Vector3(0, 0.3, 0), 18])
			view.fx("sparkle", [p + Vector3(0, 0.4, 0)])
		elif a.get("activity") == "out":
			if a.get("motherId") != null:
				ac.place_at(ac.run_point(ac.coop.ramp_bottom, 0.6))
				ac.spawn_scale = 0.0
			else:
				ac.place_at(ac.run_point())
		else:
			ac.hide()
	_pop_ids.clear()
	if changed_any:
		_by_coop.clear()
		for id in actors:
			var ac: HenActor = actors[id]
			if not _by_coop.has(ac.coop_id):
				_by_coop[ac.coop_id] = []
			_by_coop[ac.coop_id].append(ac)


func _create(a: Dictionary, farm: Dictionary) -> HenActor:
	var ref: Dictionary = _coops().get_ref(str(a.get("coopId", "")))
	if ref.is_empty():
		return null
	var ac := HenActor.new(a, farm, ref, view)
	add_child(ac.model)
	ac._set_pick("hen")
	_apply_shadow(ac.model, _shadows)
	actors[ac.id] = ac
	return ac


func on_event(e: Dictionary, _state: Dictionary) -> void:
	match e.get("type", ""):
		"henAte":
			var ac: HenActor = actors.get(str(e.get("henId", "")))
			if ac != null and ac.mode != "inside" and ac.mode != "nest" and ac.mode != "roof" and not ac.going_home and not ac.going_nest:
				ac.go_to_feeder()
		"henBought":
			if e.has("henId"):
				_pop_ids[str(e.henId)] = true


## Kogut pieje: głowa w górę, trzepot. Zwraca pozycję nad kogutem (dla dymka) albo null.
func crow(coop_id: String) -> Variant:
	for id in actors:
		var ac: HenActor = actors[id]
		if ac.kind == "rooster" and ac.coop_id == coop_id and ac.model.visible:
			ac.crow_t = 1.2
			ac.start_flap(1.2)
			return ac.pos + Vector3(0, 0.8, 0)
	return null


## Stuknięcie w kurę: trzepot i kilka piórek. Zwraca pozycję albo null.
func poke(hen_id: String) -> Variant:
	var ac: HenActor = actors.get(hen_id)
	if ac == null or ac.mode == "inside":
		return null
	ac.start_flap()
	view.fx("feathers", [ac.pos + Vector3(0, 0.3, 0), 4])
	return ac.pos + Vector3(0, 0.6, 0)


func world_pos(what: String) -> Variant:
	var ac: HenActor = actors.get(what)
	if ac == null:
		return null
	return ac.pos + Vector3(0, 0.6, 0)


## Dla aktora: miejsce w gnieździe (kolejne wolne – liczba kur już siedzących w tym kurniku).
func nest_seat_for(ac: HenActor) -> Variant:
	var n := 0
	for o in _by_coop.get(ac.coop_id, []):
		if o != ac and o.mode == "nest":
			n += 1
	return _coops().nest_seat(ac.coop_id, n)


## Dla aktora: miejsce w kolejce do rampy (ile kur tego kurnika już idzie do środka).
func queue_index(ac: HenActor) -> int:
	var n := 0
	for o in _by_coop.get(ac.coop_id, []):
		if o.heading_in:
			n += 1
	return n


func update(ctx: Dictionary) -> void:
	var dt: float = ctx.dt
	var move_dt := dt * minf(8.0, float(ctx.speed))
	var state: Dictionary = ctx.state
	var season: Dictionary = ctx.season
	var hour: float = ctx.hour
	var late_night: bool = hour > float(season.get("henSleep", 19)) + 0.6 or hour < float(season.get("henWake", 6)) - 0.2
	var roof: Variant = view.world_pos_of("church")
	var roof_pos: Vector3 = roof if roof is Vector3 else ViewLayout.ground(ViewLayout.CHURCH.x, ViewLayout.CHURCH.z, 7.0)
	var cam_pos: Vector3 = view.camera.global_position if view.camera != null else Vector3.ZERO
	var cam_yaw: float = view.camera.global_rotation.y if view.camera != null else 0.0
	# cienie kur tylko z bliska (oszczędzamy kartę graficzną)
	var shadows := float(ctx.cam_distance) < SHADOW_DISTANCE
	if shadows != _shadows:
		_shadows = shadows
		for id in actors:
			_apply_shadow((actors[id] as HenActor).model, shadows)
	var sad_days: float = data.balance.hens.get("sadAfterHungryDays", 2)
	var actx := {"roof_pos": roof_pos, "late_night": late_night, "time": ctx.time, "feeder_has_feed": false, "hurry": false}
	var sad_bob := sin(float(ctx.time) * 4.0) * 0.05
	for farm in state.get("farms", []):
		var feed_by_coop := {}
		for c in farm.get("coops", []):
			feed_by_coop[str(c.id)] = float(c.get("feeder", 0)) > 0.5
		for animal in farm.get("animals", []):
			var ac: HenActor = actors.get(str(animal.id))
			if ac == null:
				continue
			var is_sad := float(animal.get("hungryDays", 0)) >= sad_days and ac.mode != "inside"
			ac.sad.visible = is_sad
			if is_sad:
				ac.sad.position.y = (0.35 if ac.kind == "chick" else 0.85) + sad_bob
				ac.sad.global_rotation = Vector3(0, cam_yaw, 0)
			actx.feeder_has_feed = feed_by_coop.get(ac.coop_id, false)
			var mother: Variant = actors.get(str(animal.motherId)) if animal.get("motherId") != null else null
			var animate := ac.model.visible and ac.pos.distance_to(cam_pos) < ANIM_DISTANCE + float(ctx.cam_distance) * 0.3
			ac.update(dt, move_dt, animal, actx, _by_coop.get(ac.coop_id, []), self, mother, animate)


static func _apply_shadow(n: Node, on: bool) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			var gi: GeometryInstance3D = c
			# poświaty i iskierki nigdy nie rzucają cieni
			if gi.name == "rarityRing" or (gi.get_parent() != null and gi.get_parent().name == "glow"):
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_apply_shadow(c, on)
