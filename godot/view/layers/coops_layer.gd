extends ViewLayer
## Kurniki wszystkich gospodarstw (odpowiednik src/view/coopsView.js): model wg poziomu i obrotu, wybieg z płotem,
## karmnik (poziom paszy), poidło (poziom wody), brud na wybiegu, jajka w gnieździe, plakietki, szron i sople zimą
## oraz podgląd stawiania nowego budynku (duch na siatce).
##
## Dla innych warstw:
##   get_ref(coop_id) → słownik kurnika: ramp_bottom, ramp_top, queue_dir, feeder_pos, water_pos, run {min_x…}, nest, object…
##   nest_seat(coop_id, i) → Vector3 (miejsce i-tej kury w skrzynce lęgowej)
##   world_pos: "coop3" (nad kurnikiem), "nest:coop3", "ramp:coop3", "feeder:coop3", "water:coop3"
## Dla interfejsu (tryb budowy):
##   show_ghost(kind, pos, rot, valid) / hide_ghost() – sam duch; update_ghost(point, rot, kind) – duch + sprawdzenie
##   miejsca jak w JS (siatka, działka gracza, Land.can_place) → {pos, plotId, valid, reason}

const Terrain := preload("res://view/world_parts/terrain.gd")
const CoopModels := preload("res://view/models/coop.gd")
const Badges := preload("res://view/hens_parts/badges.gd")
const MeshUtil := preload("res://view/hens_parts/mesh_util.gd")

const Relocate := preload("res://sim/relocate.gd")

const GHOST_OK := 0x9fe08a
const GHOST_BAD := 0xe87a6a

var coops := {} # coop_id → słownik (patrz _build)
var ghost: Dictionary = {}
var _ghost_level := 1
var _time := 0.0
var _bubble_t := 0.0
var _egg_mesh: ArrayMesh
var _mess_meshes: Array = []


func setup() -> void:
	_egg_mesh = Geo.sphere(0.07, 8, 6)
	for i in 3:
		_mess_meshes.append(_blob(0.22 + i * 0.1, 9, i))


func reset(_state: Dictionary) -> void:
	for id in coops:
		var r: Dictionary = coops[id]
		if is_instance_valid(r.group):
			r.group.queue_free()
	coops.clear()
	hide_ghost()


func get_ref(coop_id: String) -> Dictionary:
	return coops.get(coop_id, {})


func sync(state: Dictionary) -> void:
	var seen := {}
	for farm in state.get("farms", []):
		var is_player: bool = farm.get("id") == view.player_id
		for coop in farm.get("coops", []):
			var id: String = str(coop.id)
			seen[id] = true
			var r: Dictionary = coops.get(id, {})
			var key := "%s|%s|%s|%s|%s|%s" % [coop.get("level", 1), coop.get("insulated", false), coop.x, coop.z, coop.get("rot", 0), farm.get("color", "")]
			if not r.is_empty() and r.key == key:
				_sync_counts(r, farm, coop)
				continue
			if not r.is_empty():
				r.group.queue_free()
			var fresh := _build(farm, coop, is_player)
			fresh.key = key
			_sync_counts(fresh, farm, coop)
			if not r.is_empty():
				view.fx("sparkle", [(fresh.object as Node3D).position + Vector3(0, 2.5, 0), 24])
			coops[id] = fresh
	for id in coops.keys():
		if not seen.has(id):
			(coops[id].group as Node3D).queue_free()
			coops.erase(id)


## Rzadko zmieniane dane (co 0,25 s, nie co klatkę): pojemność karmnika, czy w kurniku są zwierzęta.
func _sync_counts(r: Dictionary, farm: Dictionary, coop: Dictionary) -> void:
	r.cap = maxf(1.0, Animals.feeder_capacity(data, farm, coop))
	var any := false
	for a in farm.get("animals", []):
		if a.get("coopId") == coop.id:
			any = true
			break
	r.has_animals = any


func _build(farm: Dictionary, coop: Dictionary, is_player: bool) -> Dictionary:
	var level := int(coop.get("level", 1))
	var level_def: Dictionary = data.buildings.coop.levels[level - 1]
	var rot := float(coop.get("rot", 0))
	var cx0 := float(coop.x)
	var cz0 := float(coop.z)
	var group := Node3D.new()
	group.name = "coop_%s" % coop.id
	add_child(group)
	var object: Node3D = Models.create("coop", {"level": level, "color": farm.get("color")})
	object.position = Vector3(cx0, ViewLayout.height_at(cx0, cz0), cz0)
	object.rotation.y = rot * PI / 2.0
	var size: Dictionary = object.get_meta("size", {"w": 2.6, "d": 2.2, "h": 3.0})
	if coop.get("insulated", false):
		object.add_child(CoopModels.make_insulation(size))
	MeshUtil.strip_uv(object)
	MeshKit.merge_static(object)
	group.add_child(object)
	var ramp_len: float = object.get_meta("ramp_len", 1.5)
	view.add_pick(object, {"type": "coop", "id": coop.id, "farmId": farm.id},
		AABB(Vector3(-size.w / 2.0 - 0.3, 0, -size.d / 2.0 - 0.3), Vector3(size.w + 1.6, size.h + 0.3, size.d + ramp_len + 0.8)))
	var rr: Array = Land.rotate_rect(level_def.run, cx0, cz0, rot)
	var rx0 := float(rr[0])
	var rz0 := float(rr[1])
	var rx1 := float(rr[2])
	var rz1 := float(rr[3])
	var run := {"min_x": rx0, "max_x": rx1, "min_z": rz0, "max_z": rz1}
	var ramp_bottom: Vector3 = object.transform * (object.get_meta("ramp_bottom") as Vector3)
	var ramp_top: Vector3 = object.transform * (object.get_meta("ramp_top") as Vector3)
	# dół rampy dokładnie na ziemi (teren pod rampą bywa wyżej/niżej niż pod środkiem kurnika)
	ramp_bottom.y = ViewLayout.height_at(ramp_bottom.x, ramp_bottom.z)
	# brama wybiegu na tej krawędzi, przy której jest rampa
	var edges := [[rx0, rz0, rx1, rz0], [rx1, rz0, rx1, rz1], [rx1, rz1, rx0, rz1], [rx0, rz1, rx0, rz0]]
	var fence := CoopModels.make_fence([[rx0, rz0], [rx1, rz0], [rx1, rz1], [rx0, rz1]], {
		"closed": true, "color": 0xd8d0c0, "postColor": Pal.c("woodLight"), "height": 0.75, "spacing": 1.25,
		"gaps": [_nearest_edge_point(edges, ramp_top)],
	})
	_run_decor(fence, level_def.run, cx0, cz0, rot, str(coop.id))
	MeshUtil.strip_uv(fence)
	MeshKit.merge_static(fence)
	group.add_child(fence)
	# wydeptana ziemia wybiegu – siatka dopasowana do terenu (w JS płaska płyta)
	var dirt := MeshInstance3D.new()
	dirt.mesh = _dirt_mesh(rx0 + 0.2, rz0 + 0.2, rx1 - 0.2, rz1 - 0.2)
	dirt.material_override = Mat.shader(Terrain.ROAD_SHADER, {"lanes": 0.0})
	dirt.sorting_offset = -50.0
	dirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(dirt)
	# plamy brudu (pokazujemy ich tyle, ile wynosi zabrudzenie)
	var mess: Array = []
	var mess_mat := Mat.plain(0x6e5234, {"roughness": 0.55, "specular": 0.3})
	for i in 14:
		var x := rx0 + 0.6 + fmod(i * 7.31, 1.0) * (rx1 - rx0 - 1.2)
		var z := rz0 + 0.6 + fmod(i * 3.77, 1.0) * (rz1 - rz0 - 1.2)
		var blob := MeshInstance3D.new()
		blob.mesh = _mess_meshes[i % 3]
		blob.material_override = mess_mat
		blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		blob.position = Vector3(x, ViewLayout.height_at(x, z) + 0.06, z)
		blob.rotation.y = i * 0.9
		blob.visible = false
		group.add_child(blob)
		mess.append(blob)
	var local := func(lx: float, lz: float) -> Vector2:
		var p: Array = Land.rotate_point(lx, lz, rot)
		return Vector2(cx0 + float(p[0]), cz0 + float(p[1]))
	var run_l: Array = level_def.run
	var fp: Vector2 = local.call(float(run_l[0]) + 2.2, float(run_l[3]) - 2.6)
	var feeder: Node3D = Models.create("feeder")
	MeshKit.merge_static(feeder)
	feeder.position = Vector3(fp.x, ViewLayout.height_at(fp.x, fp.y), fp.y)
	feeder.rotation.y = object.rotation.y
	group.add_child(feeder)
	view.add_pick(feeder, {"type": "coop", "id": coop.id, "farmId": farm.id, "part": "feeder"}, AABB(Vector3(-1.0, 0, -0.4), Vector3(2.0, 0.6, 0.8)), 1)
	# poidło: miska z wodą (poziom wody = stan poidła)
	var water := Node3D.new()
	Parts.cyl(water, 0.35, 0.3, 0.18, 0x8a8f96, 0, 0.09, 0, 8)
	Parts.cyl(water, 0.37, 0.37, 0.04, 0x9aa0a8, 0, 0.18, 0, 8)
	MeshUtil.strip_uv(water)
	MeshKit.merge_static(water)
	var wtr := MeshInstance3D.new()
	wtr.mesh = _disc(0.3, 8)
	wtr.material_override = Mat.plain(Pal.c("water"), {"roughness": 0.15, "specular": 0.7})
	wtr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wtr.position.y = 0.17
	water.add_child(wtr)
	var wp: Vector2 = local.call(float(run_l[2]) - 1.4, float(run_l[3]) - 1.6)
	water.position = Vector3(wp.x, ViewLayout.height_at(wp.x, wp.y), wp.y)
	group.add_child(water)
	view.add_pick(water, {"type": "coop", "id": coop.id, "farmId": farm.id, "part": "water"}, AABB(Vector3(-0.45, 0, -0.45), Vector3(0.9, 0.4, 0.9)), 1)
	# jajka w skrzynce lęgowej
	var nest: Node3D = object.get_meta("nest")
	var eggs: Array = []
	var slots: Array = object.get_meta("egg_slots", [])
	for i in slots.size():
		var egg := MeshInstance3D.new()
		egg.mesh = _egg_mesh
		egg.material_override = Mat.plain(Pal.c("eggWhite") if i % 3 == 1 else Pal.c("egg"), {"roughness": 0.5, "specular": 0.35})
		egg.rotation_order = EULER_ORDER_XYZ
		egg.position = slots[i]
		egg.rotation = Vector3(0.3 * (i % 2), float(i), 0.2)
		egg.scale = Vector3(1, 1.3, 1)
		egg.visible = false
		egg.set_meta("pop", 1.0)
		nest.add_child(egg)
		eggs.append(egg)
	# plakietki (nad kurnikiem i nad karmnikiem)
	var badges := {}
	for kind in ["eggs", "feed", "sick", "water", "dirt"]:
		var b := Badges.make_badge(kind)
		b.visible = false
		group.add_child(b)
		badges[kind] = b
	# kierunek „od kurnika” przy rampie – do kolejki kur
	var out := Vector3(ramp_bottom.x - ramp_top.x, 0, ramp_bottom.z - ramp_top.z).normalized()
	return {
		"coop_id": str(coop.id), "farm_id": farm.id, "is_player": is_player, "group": group, "object": object, "feeder": feeder,
		"fill": feeder.get_meta("fill"), "nest": nest, "eggs": eggs, "run": run, "mess": mess, "water_mesh": wtr,
		"badges": badges, "frost": object.get_meta("frost", null), "shown_eggs": -1, "badge_count": -1,
		"nest_seats": object.get_meta("nest_seats", [Vector3.ZERO]), "ramp_bottom": ramp_bottom, "ramp_top": ramp_top,
		"queue_dir": out, "feeder_pos": feeder.position, "water_pos": water.position, "cap": 1.0, "has_animals": false,
		"top": object.position + Vector3(0, float(size.h) + 0.9, 0), "key": "",
	}


## Miejsce i-tej kury w skrzynce lęgowej (świat).
func nest_seat(coop_id: String, index: int) -> Variant:
	var r: Dictionary = coops.get(coop_id, {})
	if r.is_empty() or not (r.nest as Node3D).is_inside_tree():
		return null
	var seats: Array = r.nest_seats
	return (r.nest as Node3D).global_transform * (seats[index % seats.size()] as Vector3)


func world_pos(what: String) -> Variant:
	var id := what
	var kind := ""
	var i := what.find(":")
	if i > 0:
		kind = what.substr(0, i)
		id = what.substr(i + 1)
	var r: Dictionary = coops.get(id, {})
	if r.is_empty():
		return null
	match kind:
		"":
			return (r.object as Node3D).position + Vector3(1, 1.5, 0)
		"nest":
			if (r.nest as Node3D).is_inside_tree():
				return (r.nest as Node3D).global_position + Vector3(0, 0.4, 0)
			return (r.object as Node3D).position + Vector3(0, 1.2, 0)
		"ramp":
			return r.ramp_bottom
		"feeder":
			return r.feeder_pos + Vector3(0, 0.4, 0)
		"water":
			return r.water_pos + Vector3(0, 0.3, 0)
	return null


func update(ctx: Dictionary) -> void:
	var dt: float = ctx.dt
	_time += dt
	var state: Dictionary = ctx.state
	var now: float = float(state.time.minute)
	var k := clampf(float(ctx.cam_distance) * 0.035, 0.35, 1.6)
	var right: Vector3 = view.camera.global_transform.basis.x if view.camera != null else Vector3.RIGHT
	right.y = 0.0
	right = right.normalized() if right.length() > 0.01 else Vector3.RIGHT
	var dirty_at: float = data.balance.get("coopCare", {}).get("dirtyThreshold", 0.7)
	var daytime: bool = ctx.daytime
	_bubble_t -= dt
	var bubbles := _bubble_t <= 0.0
	if bubbles:
		_bubble_t = 0.4
	for farm in state.get("farms", []):
		for coop in farm.get("coops", []):
			var r: Dictionary = coops.get(str(coop.id), {})
			if r.is_empty():
				continue
			_update_coop(r, farm, coop, dt, now, k, right, dirty_at, daytime)
			# chore kurniki „bąbelkują”
			if bubbles and Animals.is_coop_sick(coop, now):
				view.fx("bubbles", [(r.top as Vector3) - Vector3(0, 0.7, 0)])
	if not ghost.is_empty() and ghost.node.visible:
		# delikatne pulsowanie ducha
		var s := 1.0 + sin(_time * 4.0) * 0.015
		(ghost.node as Node3D).scale = Vector3(s, s, s)


func _update_coop(r: Dictionary, farm: Dictionary, coop: Dictionary, dt: float, now: float, k: float, right: Vector3, dirty_at: float, daytime: bool) -> void:
	var nest_list: Array = coop.get("nest", [])
	var n := nest_list.size()
	var eggs: Array = r.eggs
	if n != r.shown_eggs:
		for i in eggs.size():
			var egg: MeshInstance3D = eggs[i]
			var show := i < n
			if show and not egg.visible and int(r.shown_eggs) >= 0:
				egg.set_meta("pop", 0.0)
			egg.visible = show
		r.shown_eggs = n
	for egg in eggs:
		var pop: float = egg.get_meta("pop")
		if pop < 1.0:
			pop = minf(1.0, pop + dt * 2.0)
			egg.set_meta("pop", pop)
			var s := 1.0 + sin(pop * PI) * 0.6 - (1.0 - pop) * 0.5
			egg.scale = Vector3(1, 1.3, 1) * maxf(0.01, s)
	var feeder := float(coop.get("feeder", 0))
	var fill: Node3D = r.fill
	fill.visible = feeder > 0.0
	fill.scale.y = clampf(feeder / float(r.cap), 0.08, 1.0)
	# woda i brud
	var water := float(coop.get("water", 1))
	var wm: MeshInstance3D = r.water_mesh
	wm.visible = water > 0.02
	wm.position.y = 0.06 + 0.11 * water
	var mess: Array = r.mess
	var blobs := roundi(float(coop.get("dirt", 0)) * mess.size())
	for i in mess.size():
		(mess[i] as Node3D).visible = i < blobs
	# plakietki: jajka, woda, brud – u gracza; choroba – u wszystkich (mróz widać na dachu)
	var bob := sin(_time * 2.5) * 0.12
	var b: Dictionary = r.badges
	var show: Array = []
	if r.is_player and n > 0:
		if n != r.badge_count:
			Badges.set_badge_text(b.eggs, "×%d" % n)
			r.badge_count = n
		show.append(b.eggs)
	if r.is_player and water <= 0.05 and r.has_animals:
		show.append(b.water)
	if r.is_player and float(coop.get("dirt", 0)) >= dirty_at:
		show.append(b.dirt)
	if Animals.is_coop_sick(coop, now):
		show.append(b.sick)
	# mróz – zamiast plakietki szron i sople na dachu kurnika
	if r.frost != null:
		(r.frost as Node3D).visible = float(coop.get("frostUntil", 0)) > now
	for kind in ["eggs", "sick", "water", "dirt"]:
		(b[kind] as Node3D).visible = show.has(b[kind])
	for i in show.size():
		var node: Node3D = show[i]
		node.scale = Vector3(k, k, k)
		node.position = (r.top as Vector3) + right * ((i - (show.size() - 1) / 2.0) * 1.7 * k) + Vector3(0, bob, 0)
	var fb: Node3D = b.feed
	fb.visible = r.is_player and feeder < 0.5 and daytime and r.has_animals
	if fb.visible:
		fb.scale = Vector3(0.75, 0.75, 0.75) * k
		fb.position = (r.feeder_pos as Vector3) + Vector3(0, 1.3 + bob, 0)


func on_event(e: Dictionary, state: Dictionary) -> void:
	var t: String = e.get("type", "")
	var r: Dictionary = coops.get(str(e.get("coopId", "")), {})
	match t:
		"eggLaid":
			if not r.is_empty() and r.is_player:
				view.fx("sparkle", [world_pos("nest:" + r.coop_id), 8, 0xfff2c0])
		"rareHatched":
			var pos: Vector3 = r.ramp_bottom if not r.is_empty() else view.camera.target
			var legendary: bool = e.get("rarity") == "legendary"
			view.fx("rare_flash", [pos, 0xffd86a if legendary else 0xbfe0ff])
		"coopCleaned":
			if not r.is_empty():
				view.fx("burst", [(r.object as Node3D).position + Vector3(0, 1, 0), Pal.c("straw"), 18])
		"waterRefilled":
			if not r.is_empty():
				view.fx("burst", [(r.water_pos as Vector3) + Vector3(0, 0.4, 0), 0x8fc9f5, 10])
		"eventHappened":
			if e.get("defId") == "fox" and not r.is_empty():
				var plot_id: Variant = null
				for f in state.get("farms", []):
					if f.get("id") == e.get("farmId"):
						plot_id = f.get("plotId")
				var plot: Dictionary = ViewLayout.plots().get(str(plot_id), {})
				if plot.has("rect"):
					var fx0 := float(plot.rect[0]) - 3.0
					var fz0 := float(plot.rect[3]) + 2.0
					view.fx("fox_run", [ViewLayout.ground(fx0, fz0), r.ramp_bottom])


# ---------- podgląd budowy ----------

## Pokazuje ducha budynku `kind` w punkcie pos (Vector3; y liczone z terenu), obrót rot (ćwiartki), kolor wg valid.
func show_ghost(kind: String, pos: Vector3, rot: int, valid: bool) -> void:
	if ghost.is_empty() or ghost.kind != kind or ghost.level != _ghost_level:
		_make_ghost(kind)
	var node: Node3D = ghost.node
	node.visible = true
	node.position = Vector3(pos.x, ViewLayout.height_at(pos.x, pos.z) + 0.05, pos.z)
	node.rotation.y = float(rot) * PI / 2.0
	if ghost.valid != valid:
		ghost.valid = valid
		var m := Mat.of(GHOST_OK if valid else GHOST_BAD, {"alpha": 0.5, "unshaded": true})
		for mi in ghost.meshes:
			(mi as MeshInstance3D).material_override = m


func hide_ghost() -> void:
	if not ghost.is_empty() and is_instance_valid(ghost.node):
		(ghost.node as Node3D).queue_free()
	ghost = {}


## Jak updateGhost w JS: punkt na ziemi → siatka co balance.land.grid, działka gracza, Land.can_place.
## point == null → duch ukryty. Zwraca {pos: {x, z}, plotId, valid, reason}.
## moving – przestawiany obiekt (jego własne miejsce nie przeszkadza, podgląd ma jego poziom).
func update_ghost(point: Variant, rot: int, kind: String = "coop", moving: Variant = null) -> Dictionary:
	if point == null or Game.sim == null:
		if not ghost.is_empty():
			(ghost.node as Node3D).visible = false
		return {"pos": null, "plotId": null, "valid": false, "reason": ""}
	var p: Vector3 = point
	var grid := Relocate.grid_of(data, kind)
	_ghost_level = int(moving.get("level", 1.0)) if moving != null else 1
	var x := roundf(p.x / grid) * grid
	var z := roundf(p.z / grid) * grid
	var state: Dictionary = Game.sim.state
	var farm: Dictionary = Game.sim.player()
	var plot_id: Variant = null
	for pid in Land.farm_plots(state, farm):
		var rect: Array = Land.plot_def(data, pid).rect
		if x >= float(rect[0]) and x <= float(rect[2]) and z >= float(rect[1]) and z <= float(rect[3]):
			plot_id = pid
			break
	var check := {"ok": false, "reason": "notYourPlot"}
	if plot_id != null:
		check = Land.can_place(state, data, farm, {"plotId": plot_id, "x": x, "z": z, "rot": float(rot), "level": float(_ghost_level), "kind": kind,
			"ignoreId": moving.id if moving != null else null})
	var ok: bool = check.get("ok", false)
	show_ghost(kind, Vector3(x, 0, z), rot, ok)
	return {"pos": {"x": x, "z": z}, "plotId": plot_id, "valid": ok, "reason": str(check.get("reason", "")) if check.get("reason") != null else ""}


func _make_ghost(kind: String) -> void:
	hide_ghost()
	var node: Node3D
	if Models.has(kind):
		node = Models.create(kind, {"level": _ghost_level})
	elif kind == "tree":
		node = Models.create("fruitTree", {"kind": "apple", "age": 1.0, "seed": 1})
	else:
		node = Node3D.new() # grządka, zagon – sam prostokąt
	var meshes: Array = []
	var m := Mat.of(GHOST_OK, {"alpha": 0.5, "unshaded": true})
	_collect_meshes(node, meshes)
	var bdef: Dictionary = data.buildings.get(kind, {})
	var levels: Array = bdef.get("levels", [])
	var fp_def: Dictionary = levels[clampi(_ghost_level - 1, 0, levels.size() - 1)] if not levels.is_empty() else bdef
	if fp_def.has("footprint"):
		var fp: Array = fp_def.footprint
		var outline := MeshInstance3D.new()
		outline.mesh = Geo.plane(float(fp[2]) - float(fp[0]), float(fp[3]) - float(fp[1]))
		outline.position = Vector3((float(fp[0]) + float(fp[2])) / 2.0, 0.08, (float(fp[1]) + float(fp[3])) / 2.0)
		node.add_child(outline)
		meshes.append(outline)
	for mi in meshes:
		(mi as MeshInstance3D).material_override = m
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# szron i inne ukryte części modelu – w duchu też ukryte
	node.visible = false
	add_child(node)
	ghost = {"node": node, "kind": kind, "level": _ghost_level, "meshes": meshes, "valid": true}


func _collect_meshes(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			out.append(c)
		_collect_meshes(c, out)


# ---------- pomocnicze ----------

## Punkt przerwy w płocie wybiegu: rzut szczytu rampy na najbliższą krawędź.
static func _nearest_edge_point(edges: Array, top: Vector3) -> Dictionary:
	var best := {}
	for e in edges:
		var x0: float = e[0]
		var z0: float = e[1]
		var dx: float = e[2] - x0
		var dz: float = e[3] - z0
		var len2 := dx * dx + dz * dz
		if len2 == 0.0:
			len2 = 1.0
		var t := clampf(((top.x - x0) * dx + (top.z - z0) * dz) / len2, 0.0, 1.0)
		var px := x0 + dx * t
		var pz := z0 + dz * t
		var d := Vector2(px - top.x, pz - top.z).length()
		if best.is_empty() or d < best.d:
			best = {"x": px, "z": pz, "d": d}
	return {"x": best.x, "z": best.z, "width": 1.8}


## Ozdoby wybiegu (nowe względem JS): pieniek-grzęda, kępki słomy, kępki trawy przy płocie, kamyki.
## Położenie zależy od id kurnika (zawsze to samo); omija karmnik (lewy tył), poidło (prawy tył) i rampę.
static func _run_decor(g: Node3D, run: Array, cx: float, cz: float, rot: float, seed_text: String) -> void:
	var rng := VRand.new(hash(seed_text) & 0x7fffffff)
	var x0: float = run[0]
	var z0: float = run[1]
	var x1: float = run[2]
	var z1: float = run[3]
	var to_world := func(lx: float, lz: float) -> Vector3:
		var p: Array = Land.rotate_point(lx, lz, rot)
		var wx := cx + float(p[0])
		var wz := cz + float(p[1])
		return Vector3(wx, ViewLayout.height_at(wx, wz), wz)
	# pieniek z położoną kłodą – grzęda na wybiegu (prawa strona, w połowie)
	var lp: Vector3 = to_world.call(x1 - 1.3, (z0 + z1) / 2.0 + 0.6)
	Parts.cyl(g, 0.28, 0.32, 0.4, Pal.c("trunk"), lp.x, lp.y + 0.2, lp.z, 7)
	Parts.cyl(g, 0.27, 0.27, 0.03, Pal.c("woodLight"), lp.x, lp.y + 0.41, lp.z, 7)
	var bar := Parts.cyl(g, 0.14, 0.14, 1.4, Pal.c("trunk"), lp.x - 0.2, lp.y + 0.13, lp.z + 0.7, 6)
	bar.rotation = Vector3(0, rot * PI / 2.0 + 0.4, PI / 2.0)
	# kępki słomy (rozsypana ściółka)
	for i in 6:
		var p: Vector3 = to_world.call(rng.range_f(x0 + 1.0, x1 - 2.5), rng.range_f(z0 + 2.0, z1 - 3.5))
		# garść źdźbeł ułożonych w różne strony
		for k in 6:
			var st := Parts.box(g, rng.range_f(0.25, 0.4), 0.025, 0.035, Pal.c("straw") if k % 3 != 0 else Pal.c("straw").darkened(0.15),
				p.x + rng.range_f(-0.15, 0.15), p.y + 0.06 + k * 0.006, p.z + rng.range_f(-0.15, 0.15))
			st.rotation.y = rng.next() * PI
	# kępki trawy przy płocie (kury ich nie wydziobały)
	var grass := [Pal.c("grass", 1), Pal.c("grass", 3), Pal.c("grassDark")]
	for i in 16:
		var side := i % 4
		var t := rng.range_f(0.1, 0.9)
		var lx := lerpf(x0, x1, t)
		var lz := lerpf(z0, z1, t)
		match side:
			0:
				lz = z0 + 0.35
			1:
				lx = x1 - 0.35
			2:
				lz = z1 - 0.35
			3:
				lx = x0 + 0.35
		var p: Vector3 = to_world.call(lx, lz)
		for k in 3:
			var c := Parts.cone(g, 0.05, rng.range_f(0.18, 0.32), grass[(i + k) % 3], p.x + (k - 1) * 0.07, p.y + 0.1, p.z + rng.range_f(-0.05, 0.05), 4)
			c.rotation = Vector3(rng.range_f(-0.3, 0.3), 0, (k - 1) * 0.35)
	# kamyki
	for i in 5:
		var p: Vector3 = to_world.call(rng.range_f(x0 + 0.8, x1 - 0.8), rng.range_f(z0 + 2.0, z1 - 0.8))
		Parts.ico(g, rng.range_f(0.06, 0.12), Pal.c("stone"), p.x, p.y + 0.03, p.z).scale = Vector3(1, 0.6, 1)


## Płaski krążek (plama, woda) w płaszczyźnie XZ.
static func _disc(r: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	st.set_normal(Vector3.UP)
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		# kolejność zgodna z ruchem wskazówek (z góry) – przód w Godocie
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(a0) * r, 0, sin(a0) * r))
		st.add_vertex(Vector3(cos(a1) * r, 0, sin(a1) * r))
	return st.commit()


## Nieregularna plama (brud na wybiegu): krążek z „poszarpanym” brzegiem i drugą, mniejszą plamką obok.
static func _blob(r: float, seg: int, variant: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	st.set_normal(Vector3.UP)
	for part in 2:
		var c := Vector3.ZERO if part == 0 else Vector3(r * 0.95, 0.002, r * 0.35)
		var rr := r if part == 0 else r * 0.45
		for i in seg:
			var a0 := TAU * float(i) / float(seg)
			var a1 := TAU * float(i + 1) / float(seg)
			var j0 := 0.75 + 0.25 * absf(sin(float(i * 7 + variant * 3) * 1.7))
			var j1 := 0.75 + 0.25 * absf(sin(float(((i + 1) % seg) * 7 + variant * 3) * 1.7))
			st.add_vertex(c)
			st.add_vertex(c + Vector3(cos(a0) * rr * j0, 0, sin(a0) * rr * j0))
			st.add_vertex(c + Vector3(cos(a1) * rr * j1, 0, sin(a1) * rr * j1))
	return st.commit()


## Wydeptana ziemia wybiegu: siatka 1 m dopasowana do terenu, z plamami jaśniejszej i ciemniejszej ziemi.
static func _dirt_mesh(x0: float, z0: float, x1: float, z1: float) -> ArrayMesh:
	var nx := maxi(2, ceili(x1 - x0))
	var nz := maxi(2, ceili(z1 - z0))
	var base := Pal.col(0xc7a26e)
	var dark := Pal.col(0xb48c5c)
	var light := Pal.col(0xd4b27e)
	var pts := []
	for j in nz + 1:
		var row := []
		for i in nx + 1:
			var x := lerpf(x0, x1, float(i) / nx)
			var z := lerpf(z0, z1, float(j) / nz)
			var n := sin(x * 1.7 + z * 0.6) * 0.5 + sin(z * 2.3 - x * 0.9) * 0.5
			var c := base.lerp(dark, clampf(n, 0.0, 1.0)).lerp(light, clampf(-n, 0.0, 1.0) * 0.8)
			# brzeg wybiegu rozpływa się w trawie (UV.x = 1 na krawędzi – road.gdshader)
			var edge := minf(minf(i, nx - i), minf(j, nz - j))
			row.append([Vector3(x, ViewLayout.height_at(x, z) + 0.04, z), c, 1.0 if edge == 0 else 0.55 if edge == 1 else 0.0])
		pts.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz:
		for i in nx:
			var a: Array = pts[j][i]
			var b: Array = pts[j][i + 1]
			var c: Array = pts[j + 1][i + 1]
			var d: Array = pts[j + 1][i]
			for v in [a, b, c, a, c, d]:
				st.set_color(v[1])
				st.set_uv(Vector2(v[2], 0.0))
				st.set_normal(Vector3.UP)
				st.add_vertex(v[0])
	return st.commit()
