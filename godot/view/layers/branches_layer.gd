extends ViewLayer
## Widok gałęzi etapu 5 (odpowiednik src/view/branchesView.js): króliki w klatkach i na wybiegu (kicają, strzygą uszami,
## „słupkują”), pszczoły nad ulami (jedna chmurka – MultiMesh – na całą wieś), rój na gałęzi, drzewa owocowe (kwitną wiosną,
## owocują latem/jesienią, jesienią rdzewieją i gubią liście, zimą gołe), cechy działki (staw, łąka kwietna, stary sad,
## ruina stodoły, skraj lasu) i wiadra z resztkami przy domach sąsiadów (dla świnki gracza).
## Tylko CZYTA stan symulacji. Ruchy zwierząt i pszczół – losowość widoku (VRand.fx), układ kwiatów i drzew – stałe ziarno,
## więc nic tu nie wpływa na wynik gry. Budynki gałęzi (klatki, ule, zagroda, tunel, stragan) i grządki rysuje warstwa
## gospodarstwa (farm) – tu tylko ich wnętrza (wybiegi, wylotki) liczone z tych samych modeli (stage5.gd).
## Wydajność: pszczoły i kwiaty łąki to MultiMesh, przebudowa tylko po zmianie „podpisu”; króliki z daleka nie są
## animowane, w jednej klatce widać najwyżej MAX_RABBITS sztuk.

const Flora := preload("res://view/branch_parts/flora.gd")

const MAX_RABBITS := 18 # na klatkę – reszta „siedzi w budce”
const BEE_CAP := 1200
const BEE_SEASON := {"spring": 0.8, "summer": 1.0, "autumn": 0.45, "winter": 0.0}
const NO_FLY := ["rain", "storm", "snow"]
## Króliki trochę większe niż w naturze (jak ule ×1,2) – na zabawkowej makiecie inaczej giną w trawie.
const RABBIT_SCALE := 1.4
const BEE_YELLOW := Color(0.91, 0.72, 0.19)
const BEE_BROWN := Color(0.35, 0.23, 0.12)

var time := 0.0
var rabbits := {} # id → aktor (Dictionary)
var trees := {} # id → {model, key, farm_id}
var features := {} # id → {group, kind, farm_id, pos}
var scraps := {} # houseId → {group, badge, label, pos, top, phase}
var swarms := {} # farmId → {model, key, cluster, anchor}

var _root: Node3D
var _buildings := {} # id → {"b": budynek ze stanu, "farm_id"}
var _templates := {} # "typ|poziom" → {compartments, run, entrances}
var _scraps_sig := ""
var _flower_sig := ""
var _flower_stems: MultiMeshInstance3D
var _flower_heads: MultiMeshInstance3D
var _bees: MultiMeshInstance3D
var _bee_param := PackedFloat32Array() # na pszczołę 8 liczb: kotwica x,y,z, cel x,z / kąt, promień, prędkość, faza, rodzaj
var _bee_buf := PackedFloat32Array()
var _bee_count := 0
var _bee_sig := ""
var _bee_clock := 0.0
var _small_shadows := true
var _player_id := "farm1"


func setup() -> void:
	_root = Node3D.new()
	_root.name = "Objects"
	add_child(_root)
	# kwiaty łąki kwietnej: łodyżki (zielone) i kwiatki (kolorowe) – osobne MultiMesh z tymi samymi położeniami
	var wind := {"wind": [0.12, 0.8], "snow": 0.8}
	_flower_stems = _make_mm(Flora.flower_stems(), Mat.baked(wind))
	_flower_heads = _make_mm(Flora.flower_heads(), Mat.baked(wind))
	# pszczoły: jedna MultiMesh na całą wieś, położenia liczone co klatkę
	_bees = _make_mm(Flora.bee_mesh(), Mat.baked({"snow": 0.0, "roughness": 0.5}))
	var mm := _bees.multimesh
	mm.instance_count = BEE_CAP
	mm.visible_instance_count = 0
	_bee_param.resize(BEE_CAP * 8)
	_bee_buf.resize(BEE_CAP * 16)
	for i in BEE_CAP:
		var o := i * 16
		_bee_buf[o] = 1.0
		_bee_buf[o + 5] = 1.0
		_bee_buf[o + 10] = 1.0
		var c := BEE_BROWN if i % 3 == 0 else BEE_YELLOW
		_bee_buf[o + 12] = c.r
		_bee_buf[o + 13] = c.g
		_bee_buf[o + 14] = c.b
		_bee_buf[o + 15] = 1.0
	mm.buffer = _bee_buf
	_bees.visible = false
	# pszczoły latają daleko od kotwicy – bez obcinania po AABB siatki
	_bees.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 80, 400))


func _make_mm(mesh: Mesh, material: Material) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


func reset(_state: Dictionary) -> void:
	clear_children(_root)
	rabbits.clear()
	trees.clear()
	features.clear()
	scraps.clear()
	swarms.clear()
	_buildings.clear()
	_scraps_sig = ""
	_flower_sig = ""
	_flower_stems.multimesh.instance_count = 0
	_flower_heads.multimesh.instance_count = 0
	_bee_sig = ""
	_bee_count = 0
	_bees.multimesh.visible_instance_count = 0
	_bees.visible = false
	_player_id = view.player_id


# =====================================================================================
# pozycje (strzałki samouczka, „pokaż”, ikony uwagi)
# =====================================================================================

## id drzewa, id cechy działki, id królika, id rodziny pszczelej, "hive" (pierwszy ul gracza),
## "scraps" (pierwsze wiadro z resztkami), "scraps:h3", "swarm".
func world_pos(what: String) -> Variant:
	if trees.has(what):
		var m: Node3D = trees[what].model
		var sz: Dictionary = m.get_meta("size", {"h": 3.0})
		return m.position + Vector3(0, float(sz.get("h", 3.0)) * 0.7, 0)
	if features.has(what):
		return (features[what].pos as Vector3) + Vector3(0, 1.5, 0)
	if rabbits.has(what):
		var r: Dictionary = rabbits[what]
		if (r.model as Node3D).visible:
			return (r.model as Node3D).position + Vector3(0, 0.6, 0)
		return null
	if what == "scraps" or what.begins_with("scraps:"):
		var s: Variant = null
		if what == "scraps":
			s = scraps.values()[0] if not scraps.is_empty() else null
		else:
			s = scraps.get(what.substr(7))
		return (s.pos as Vector3) + Vector3(0, 1, 0) if s != null else null
	if what == "swarm":
		var sw: Variant = swarms.get(_player_id)
		return sw.anchor if sw != null and (sw.model as Node3D).visible else null
	if Game.sim == null:
		return null
	var st: Dictionary = Game.sim.state
	if what == "hive":
		for farm in st.farms:
			if farm.id != _player_id:
				continue
			for b in farm.get("buildings", []):
				if b.type == "hive" or b.type == "beePavilion":
					return _building_pos(b)
		return null
	# id rodziny pszczelej → jej ul
	for farm in st.farms:
		for h in farm.get("hives", []):
			if h.id == what:
				var ref: Variant = _buildings.get(h.get("buildingId"))
				return _building_pos(ref.b) if ref != null else null
	return null


## Pozycja budynku jak w warstwie gospodarstwa (pytamy ją najpierw; zapas – ze stanu).
func _building_pos(b: Dictionary) -> Variant:
	var farm_layer: ViewLayer = view.layer("farm")
	if farm_layer != null:
		var p: Variant = farm_layer.world_pos(str(b.id))
		if p != null:
			return p
	return ViewLayout.ground(float(b.x), float(b.z), 1.2)


# =====================================================================================
# synchronizacja ze stanem (co ~0,25 s; przebudowa tylko po zmianie)
# =====================================================================================

func sync(state: Dictionary) -> void:
	var cal: Dictionary = GameTime.calendar_of(float(state.time.minute), data)
	var season: String = cal.get("season", {}).get("id", "spring")
	_buildings.clear()
	for farm in state.farms:
		for b in farm.get("buildings", []):
			_buildings[b.id] = {"b": b, "farm_id": farm.id}
	_sync_rabbits(state)
	_sync_trees(state, season)
	_sync_features(state, season)
	_sync_scraps(state)
	_sync_swarms(state)
	_sync_bees(state, season)


# ---------- króliki ----------
func _sync_rabbits(state: Dictionary) -> void:
	var seen := {}
	var breeds: Dictionary = data.get("breeds", {}).get("rabbits", {})
	for farm in state.farms:
		var per_hutch := {}
		for a in farm.get("livestock", []):
			if a.get("species") != "rabbit":
				continue
			seen[a.id] = true
			var bid: Variant = a.get("buildingId")
			var n: int = per_hutch.get(bid, 0)
			per_hutch[bid] = n + 1
			var key := "%s|%s" % ["kit" if a.get("role") == "kit" else "adult", a.get("breed")]
			var actor: Variant = rabbits.get(a.id)
			if actor == null or actor.key != key:
				var br: Dictionary = breeds.get(a.get("breed"), {})
				var cols: Dictionary = br.get("colors", {})
				var model := Models.create("rabbit", {"body": cols.get("body"), "belly": cols.get("belly"), "lop": bool(br.get("lop", false)),
					"giant": bool(br.get("giant", false)), "kit": a.get("role") == "kit"})
				model.visible = false
				model.scale *= RABBIT_SCALE
				_root.add_child(model)
				view.add_pick(model, {"type": "beast", "id": a.id, "farmId": farm.id}, AABB(Vector3(-0.2, 0, -0.32), Vector3(0.4, 0.5, 0.75)), 1)
				if not _small_shadows:
					_set_shadow(model, false)
				if actor != null:
					(actor.model as Node3D).queue_free()
				else:
					actor = {"lx": 0.0, "lz": 0.0, "heading": VRand.fx.next() * 6.0, "state": "sit", "timer": VRand.fx.range_f(0.5, 3.0),
						"tx": 0.0, "tz": 0.0, "hop": 0.0, "up": 0.0, "graze": 0.0, "twitch": 0.0, "placed": false, "building_id": null, "area_key": ""}
				actor["key"] = key
				actor["model"] = model
				actor["parts"] = model.get_meta("parts", {})
				actor["farm_id"] = farm.id
				actor["size"] = model.scale.x / RABBIT_SCALE
				rabbits[a.id] = actor
			if actor.building_id != bid:
				actor["placed"] = false
			actor["building_id"] = bid
			actor["slot"] = n
	for id in rabbits.keys():
		if not seen.has(id):
			(rabbits[id].model as Node3D).queue_free()
			rabbits.erase(id)


## Wnętrze budynku z modelu (przegródki klatek, wybieg, wylotki uli) – liczone raz na typ i poziom.
func _template(kind: String, level: Variant) -> Dictionary:
	var key := "%s|%s" % [kind, level]
	if _templates.has(key):
		return _templates[key]
	var out := {}
	if Models.has(kind):
		var m := Models.create(kind, {"level": level, "seed": 0.0, "pen": false})
		for k in ["compartments", "run", "door", "size"]:
			if m.has_meta(k):
				out[k] = m.get_meta(k)
		if m.has_meta("entrances"):
			out["entrances"] = m.get_meta("entrances")
		elif m.has_meta("entrance"):
			out["entrances"] = [m.get_meta("entrance")]
		m.free()
	_templates[key] = out
	return out


## Prostokąt (lokalnie w klatce), po którym kica królik: przegródka klatki albo wybieg.
func _rabbit_area(tpl: Dictionary, slot: int) -> Dictionary:
	var comps: Array = tpl.get("compartments", [])
	if not comps.is_empty():
		var c: Dictionary = comps[slot % comps.size()]
		return {"x0": c.x - c.w / 2.0 + 0.12, "x1": c.x + c.w / 2.0 - 0.12, "z0": c.z - c.d / 2.0 + 0.1, "z1": c.z + c.d / 2.0 - 0.1, "y": float(c.y), "cage": true}
	if tpl.has("run"):
		var r: Dictionary = tpl.run
		return {"x0": r.minX + 0.2, "x1": r.maxX - 0.2, "z0": r.minZ + 0.25, "z1": r.maxZ - 0.2, "y": float(r.get("y", 0.0)), "cage": false}
	return {"x0": -0.8, "x1": 0.8, "z0": 0.5, "z1": 1.5, "y": 0.0, "cage": false}


## Punkt w układzie budynku → świat (obrót rot × 90°, jak model w warstwie gospodarstwa).
static func _to_world(b: Dictionary, lx: float, ly: float, lz: float) -> Vector3:
	var a := float(b.get("rot", 0.0)) * PI / 2.0
	var c := cos(a)
	var s := sin(a)
	var bx := float(b.x)
	var bz := float(b.z)
	return Vector3(bx + lx * c + lz * s, ViewLayout.height_at(bx, bz) + ly, bz - lx * s + lz * c)


# ---------- drzewa owocowe ----------
func _sync_trees(state: Dictionary, season: String) -> void:
	var seen := {}
	var kinds: Dictionary = data.get("orchard", {}).get("kinds", {})
	for farm in state.farms:
		for t in farm.get("trees", []):
			seen[t.id] = true
			var K: Dictionary = kinds.get(t.kind, {})
			var age := roundf(clampf(float(t.age) / maxf(1.0, float(K.get("fullDays", 60.0))), 0.0, 1.0) * 6.0) / 6.0
			var unripe: bool = float(t.get("fruit", 0.0)) > 0.0 and float(t.get("ripe", 0.0)) < 1.0
			var key := "%s|%s|%s|%s|%s|%s" % [t.kind, age, unripe, t.x, t.z, bool(t.get("old", false))]
			var cur: Variant = trees.get(t.id)
			if cur == null or cur.key != key:
				var seed_v: int = int(float(t.seed)) if t.get("seed") != null else _hash(str(t.id))
				var model := Models.create("fruitTree", {"kind": t.kind, "age": age, "seed": seed_v, "unripe": unripe, "leafColor": 0x5f9a48 if bool(t.get("old", false)) else null})
				model.position = Vector3(float(t.x), ViewLayout.height_at(float(t.x), float(t.z)) - 0.03, float(t.z))
				model.rotation.y = float(seed_v % 628) / 100.0
				_root.add_child(model)
				view.add_pick(model, {"type": "tree", "id": t.id, "farmId": farm.id}, _local_aabb(model).grow(0.1), 2)
				if cur != null:
					(cur.model as Node3D).queue_free()
				cur = {"model": model, "key": key, "farm_id": farm.id}
				trees[t.id] = cur
			# pora roku: zimą gołe gałęzie, wiosną kwiaty, owoce gdy wiszą na drzewie (lipa „owocuje” kwiatami latem)
			var m: Node3D = cur.model
			var winter := season == "winter"
			var bloom := J.truthy(Orchard.is_blooming(data, t, season))
			(m.get_meta("leaves") as Node3D).visible = not winter
			(m.get_meta("bare") as Node3D).visible = winter
			(m.get_meta("blossom") as Node3D).visible = bloom and t.kind != "lime"
			(m.get_meta("litter") as Node3D).visible = season == "autumn"
			var fruit_vis: bool
			if t.kind == "lime":
				fruit_vis = bloom
			elif t.kind == "acacia":
				fruit_vis = false
			else:
				fruit_vis = not winter and float(t.get("fruit", 0.0)) > 0.0
			(m.get_meta("fruit") as Node3D).visible = fruit_vis
	for id in trees.keys():
		if not seen.has(id):
			(trees[id].model as Node3D).queue_free()
			trees.erase(id)


# ---------- cechy działki ----------
func _sync_features(state: Dictionary, season: String) -> void:
	var seen := {}
	for farm in state.farms:
		for f in farm.get("features", []):
			seen[f.id] = true
			if features.has(f.id):
				continue
			var ref: Variant = _build_feature(farm, f)
			if ref != null:
				features[f.id] = ref
	for id in features.keys():
		if not seen.has(id):
			(features[id].group as Node3D).queue_free()
			features.erase(id)
	# kwiaty łąki kwietnej: przebudowa tylko po zmianie pory roku albo listy łąk
	var meadows: Array = []
	var ids := PackedStringArray()
	for farm in state.farms:
		for f in farm.get("features", []):
			if f.type == "flowerMeadow" and f.get("x") != null:
				meadows.append(f)
				ids.append(str(f.id))
	var sig := "%s|%s" % [season, ",".join(ids)]
	if sig != _flower_sig:
		_flower_sig = sig
		_build_flowers(meadows, season)


func _build_feature(farm: Dictionary, f: Dictionary) -> Variant:
	var pick := {"type": "feature", "id": f.id, "farmId": farm.id, "kind": f.type}
	var seed_v := _hash(str(f.id))
	if f.type == "forestEdge" or f.get("edge") != null:
		return _build_forest_edge(farm, f, pick)
	if f.get("x") == null:
		return null
	var fx := float(f.x)
	var fz := float(f.z)
	var fw := float(f.get("w", 0.0)) if f.get("w") != null else 0.0
	var fd := float(f.get("d", 0.0)) if f.get("d") != null else 0.0
	var pos := Vector3(fx, ViewLayout.height_at(fx, fz), fz)
	var group := Node3D.new()
	group.position = pos
	_root.add_child(group)
	# pole do kliknięcia: trochę wyższe niż w JS (od -0,3 m), żeby wygrywało z płaską „działką” pod spodem
	var hit := func(w: float, h: float, d: float) -> void:
		view.add_pick(group, pick, AABB(Vector3(-w / 2.0, -0.3, -d / 2.0), Vector3(w, h + 0.6, d)), 2)
	if f.type == "pond":
		var w := fw if fw > 0.0 else 7.0
		var d := fd if fd > 0.0 else 5.0
		group.add_child(Models.create("pond", {"w": w, "d": d, "seed": seed_v}))
		group.position.y += 0.02
		hit.call(w * 0.9, 0.3, d * 0.9)
	elif f.type == "ruinedBarn":
		var m := Models.create("ruinedBarn", {"w": maxf(4.0, (fw if fw > 0.0 else 9.0) - 2.0), "d": maxf(3.0, (fd if fd > 0.0 else 7.0) - 2.0), "seed": seed_v})
		MeshKit.merge_static(m)
		group.add_child(m)
		view.add_pick(m, pick, _local_aabb(m), 2)
	elif f.type == "flowerMeadow":
		hit.call(fw if fw > 0.0 else 9.0, 0.35, fd if fd > 0.0 else 6.0)
	elif f.type == "oldOrchard":
		# sam obszar sadu (drzewa to farm.trees) – płaskie pole do kliknięcia pod drzewami
		hit.call(fw if fw > 0.0 else 10.0, 0.12, fd if fd > 0.0 else 8.0)
	else:
		hit.call(fw if fw > 0.0 else 4.0, 0.3, fd if fd > 0.0 else 4.0)
	return {"group": group, "kind": f.type, "farm_id": farm.id, "pos": pos}


## Skraj lasu: rząd sosen i brzóz tuż za tylnym płotem działki (z daleka od dróg).
func _build_forest_edge(farm: Dictionary, f: Dictionary, pick: Dictionary) -> Variant:
	var plot: Dictionary = ViewLayout.plots().get(f.get("plotId") if f.get("plotId") != null else farm.get("plotId"), {})
	if plot.is_empty():
		return null
	var rc: Array = plot.rect
	var x0 := float(rc[0])
	var z0 := float(rc[1])
	var x1 := float(rc[2])
	var z1 := float(rc[3])
	var gs: Dictionary = NavSites.gate_side(plot)
	var ix := float(gs.ix)
	var iz := float(gs.iz)
	var rnd := VRand.new(_hash(str(f.id)))
	var group := Node3D.new()
	_root.add_child(group)
	var along: Array = [z0 + 1.0, z1 - 1.0] if ix != 0.0 else [x0 + 1.0, x1 - 1.0]
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var has_tree_model := Models.has("tree")
	var s: float = along[0]
	while s <= float(along[1]):
		for row in 2:
			var out := 2.0 + row * 2.6 + rnd.range_f(-0.6, 0.6)
			# tył działki: strona przeciwna do bramy
			var x := (x1 + out if ix > 0.0 else x0 - out) if ix != 0.0 else s + rnd.range_f(-0.6, 0.6)
			var z := (z1 + out if iz > 0.0 else z0 - out) if iz != 0.0 else s + rnd.range_f(-0.6, 0.6)
			if _near_road(x, z):
				continue
			var pine := rnd.next() < 0.75
			var col: Color = Pal.c("pine", int(floor(rnd.next() * 3.0))) if pine else Pal.c("leaf", int(floor(rnd.next() * 5.0)))
			var t: Node3D
			if has_tree_model:
				t = Models.create("tree", {"type": "pine" if pine else "birch", "color": col})
			else:
				t = Flora.fallback_tree(pine, col)
			var sc := rnd.range_f(0.75, 1.15)
			t.scale = Vector3(sc, sc, sc)
			var y := ViewLayout.height_at(x, z) - 0.05
			t.position = Vector3(x, y, z)
			t.rotation.y = rnd.next() * 6.0
			group.add_child(t)
			lo = Vector3(minf(lo.x, x - 1.5), minf(lo.y, y), minf(lo.z, z - 1.5))
			hi = Vector3(maxf(hi.x, x + 1.5), maxf(hi.y, y + 7.0 * sc), maxf(hi.z, z + 1.5))
		s += rnd.range_f(2.2, 3.4)
	# cały rząd drzew rysuje się kilkoma wywołaniami (drzewa skraju lasu się nie zmieniają)
	MeshKit.merge_static(group)
	if lo.x < INF:
		view.add_pick(group, pick, AABB(lo, hi - lo), 2)
	var cx := (x1 + 3.0 if ix > 0.0 else x0 - 3.0) if ix != 0.0 else (x0 + x1) / 2.0
	var cz := (z1 + 3.0 if iz > 0.0 else z0 - 3.0) if iz != 0.0 else (z0 + z1) / 2.0
	return {"group": group, "kind": f.type, "farm_id": farm.id, "pos": Vector3(cx, ViewLayout.height_at(cx, cz) + 2.0, cz)}


func _near_road(x: float, z: float) -> bool:
	for c in ViewLayout.road_draw():
		var pts: Array = c.pts
		for i in pts.size() - 1:
			var p: Dictionary = pts[i]
			var q: Dictionary = pts[i + 1]
			var dx := float(q.x) - float(p.x)
			var dz := float(q.z) - float(p.z)
			var l2 := dx * dx + dz * dz
			if l2 == 0.0:
				l2 = 1.0
			var u := clampf(((x - float(p.x)) * dx + (z - float(p.z)) * dz) / l2, 0.0, 1.0)
			if Vector2(x - (float(p.x) + dx * u), z - (float(p.z) + dz * u)).length() < 3.6:
				return true
	return false


## Kępki kwiatów na łące kwietnej (kolor zależny od pory roku; zimą pod śniegiem nic nie widać).
func _build_flowers(meadows: Array, season: String) -> void:
	var stems: Array = [] # [Transform3D, Color]
	var heads: Array = []
	var dry := Pal.col(0xc9b070)
	if season != "winter":
		for f in meadows:
			var rnd := VRand.new(_hash(str(f.id)))
			var w := float(f.get("w", 9.0)) if f.get("w") != null else 9.0
			var d := float(f.get("d", 6.0)) if f.get("d") != null else 6.0
			var step := 0.75
			var x := -w / 2.0 + 0.4
			while x <= w / 2.0 - 0.4:
				var z := -d / 2.0 + 0.4
				while z <= d / 2.0 - 0.4:
					var px := float(f.x) + x + rnd.range_f(-0.3, 0.3)
					var pz := float(f.z) + z + rnd.range_f(-0.3, 0.3)
					var green := rnd.next() < (0.35 if season == "spring" else (0.15 if season == "summer" else 0.5))
					var col: Color = Pal.c("bush", int(floor(rnd.next() * 3.0))) if green else Pal.c("flower", int(floor(rnd.next() * 6.0)))
					if season == "autumn":
						col = col.lerp(dry, 0.55)
					var s := rnd.range_f(0.55, 1.0) * (0.75 if season == "autumn" else 1.0)
					var rot := rnd.next() * 6.0
					var t := Transform3D(Basis(Vector3.UP, rot) * Basis.from_scale(Vector3(s * 0.7, s * (0.5 if green else 0.75), s * 0.7)), Vector3(px, ViewLayout.height_at(px, pz), pz))
					# łodyżki zawsze zielone (jesienią przyschnięte), kwiatki w kolorze kępki
					var stem_col: Color = col if green else Pal.c("bush", int(floor(px * 7.0 + pz * 3.0)) % 3)
					if season == "autumn" and not green:
						stem_col = stem_col.lerp(dry, 0.55)
					stems.append([t, stem_col])
					if not green:
						heads.append([t, col])
					z += step
				x += step
	_fill_mm(_flower_stems.multimesh, stems)
	_fill_mm(_flower_heads.multimesh, heads)


static func _fill_mm(mm: MultiMesh, items: Array) -> void:
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0])
		mm.set_instance_color(i, items[i][1])


# ---------- resztki dla świnki ----------
func _clear_scraps() -> void:
	for s in scraps.values():
		(s.group as Node3D).queue_free()
		(s.badge as Node3D).queue_free()
	scraps.clear()
	_scraps_sig = ""


func _sync_scraps(state: Dictionary) -> void:
	var pf: Dictionary = {}
	for f in state.farms:
		if f.id == _player_id:
			pf = f
	var sc: Variant = pf.get("scraps")
	var houses: Array = []
	if sc is Dictionary and float(sc.get("buckets", 0.0)) > 0.0:
		houses = sc.get("houses", []) if sc.get("houses") != null else []
	var counts := {}
	var order: Array = []
	for h in houses:
		if not counts.has(h):
			order.append(h)
		counts[h] = int(counts.get(h, 0)) + 1
	var parts := PackedStringArray()
	for h in order:
		parts.append("%s:%d" % [h, counts[h]])
	var sig := "|".join(parts)
	if sig == _scraps_sig:
		return
	_clear_scraps()
	_scraps_sig = sig
	var spots: Array = data.get("worldgen", {}).get("village", {}).get("houses", [])
	for house_id in order:
		var n: int = counts[house_id]
		var idx := -1
		for i in spots.size():
			if spots[i].id == house_id:
				idx = i
				break
		if idx < 0:
			continue
		var spot: Dictionary = spots[idx]
		# dom z dekoracji wsi (ten sam punkt) – stąd obrót i front domu
		var house: Dictionary = {}
		for hh in ViewLayout.HOUSES:
			if absf(float(hh.x) - float(spot.x)) < 0.5 and absf(float(hh.z) - float(spot.z)) < 0.5:
				house = hh
				break
		if house.is_empty():
			house = ViewLayout.HOUSES[idx] if idx < ViewLayout.HOUSES.size() else {"x": float(spot.x), "z": float(spot.z), "rot": 0.0, "w": 5.6, "d": 4.4}
		var lx := float(house.w) * 0.28
		var lz := float(house.d) / 2.0 + 0.9
		var c := cos(float(house.rot))
		var s := sin(float(house.rot))
		var x := float(house.x) + lx * c + lz * s
		var z := float(house.z) - lx * s + lz * c
		var pos := Vector3(x, ViewLayout.height_at(x, z), z)
		var pick := {"type": "scraps", "houseId": house_id, "farmId": _player_id}
		var group := Node3D.new()
		var k := mini(3, n)
		for i in k:
			var bucket := Models.create("scrapsBucket")
			bucket.scale = Vector3(1.8, 1.8, 1.8)
			bucket.position = Vector3((i - (k - 1) / 2.0) * 0.6, 0, 0)
			bucket.rotation.y = i * 1.3
			group.add_child(bucket)
		MeshKit.merge_static(group)
		group.position = pos
		group.rotation.y = float(house.rot)
		_root.add_child(group)
		view.add_pick(group, pick, AABB(Vector3(-0.8, 0, -0.8), Vector3(1.6, 1.4, 1.6)), 2)
		# dymek nad domem: „Resztki ×N”
		var top := Vector3(float(house.x), ViewLayout.height_at(float(house.x), float(house.z)) + 6.6, float(house.z)).lerp(pos, 0.35)
		var badge := Node3D.new()
		badge.position = top
		_root.add_child(badge)
		var spr := Sprite3D.new()
		spr.texture = Flora.scraps_badge_texture()
		spr.pixel_size = 1.6 / 256.0
		spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spr.no_depth_test = true
		spr.shaded = false
		spr.render_priority = 10
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		badge.add_child(spr)
		var lbl := Label3D.new()
		lbl.text = "Resztki ×%d" % n if n > 1 else "Resztki!"
		lbl.font = UITheme.font("extrabold")
		lbl.font_size = 32 if n > 1 else 40
		lbl.pixel_size = 1.6 / 256.0
		lbl.offset = Vector2(36 if n > 1 else 30, 0)
		lbl.modulate = Color("#c0577a")
		lbl.outline_size = 0
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.shaded = false
		lbl.render_priority = 11
		lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		badge.add_child(lbl)
		# dymek rysuje się na wierzchu – wygrywa z dachem domu pod nim
		view.add_pick(badge, pick, AABB(Vector3(-0.8, -0.4, -0.8), Vector3(1.6, 0.8, 1.6)), 1)
		scraps[house_id] = {"group": group, "badge": badge, "pos": pos, "top": top, "phase": float(idx)}


# ---------- rój ----------
func _sync_swarms(state: Dictionary) -> void:
	var now := float(state.time.minute)
	var seen := {}
	for farm in state.farms:
		var s: Variant = farm.get("swarm")
		if not (s is Dictionary) or now < float(s.get("at", 0.0)) or now >= float(s.get("until", 0.0)):
			continue
		seen[farm.id] = true
		var key := "%s|%s" % [s.get("hiveId"), s.get("at")]
		var cur: Variant = swarms.get(farm.id)
		if cur != null and cur.key == key:
			continue
		if cur != null:
			(cur.model as Node3D).queue_free()
		swarms[farm.id] = _build_swarm(farm, s, key)
	for id in swarms.keys():
		if not seen.has(id):
			(swarms[id].model as Node3D).queue_free()
			swarms.erase(id)


func _build_swarm(farm: Dictionary, s: Dictionary, key: String) -> Dictionary:
	var from := Vector3.ZERO
	var found := false
	for h in farm.get("hives", []):
		if h.id == s.get("hiveId"):
			var ref: Variant = _buildings.get(h.get("buildingId"))
			if ref != null:
				from = Vector3(float(ref.b.x), 0, float(ref.b.z))
				found = true
	if not found:
		var plot: Dictionary = ViewLayout.plots().get(farm.get("plotId"), {})
		if not plot.is_empty():
			from = Vector3(float(plot.rect[0]) + 4.0, 0, float(plot.rect[1]) + 4.0)
	# najbliższe drzewo gospodarstwa (w promieniu 30 m) – rój siada na jego konarze
	var best: Node3D = null
	var best_d := 30.0
	for t in farm.get("trees", []):
		if not trees.has(t.id):
			continue
		var d := Vector2(float(t.x) - from.x, float(t.z) - from.z).length()
		if d < best_d:
			best = trees[t.id].model
			best_d = d
	var model: Node3D
	if best != null:
		# pod brzegiem korony, od strony domyślnej kamery (południowy wschód), żeby korona go nie zasłaniała
		var p := best.position
		var cr: Dictionary = best.get_meta("crown", {"y": 2.0, "r": 1.4, "ry": 1.2})
		var dir := PI / 4.0
		var out := float(cr.r) * 0.95
		model = Models.create("swarm", {"seed": _hash(key), "branch": out * 0.9})
		model.position = Vector3(p.x + sin(dir) * out, p.y + float(cr.y) - float(cr.ry) * 0.42, p.z + cos(dir) * out)
		model.rotation.y = dir - PI / 2.0
	else:
		model = Models.create("swarm", {"seed": _hash(key), "post": true})
		var x := from.x + 3.0
		var z := from.z + 1.5
		model.position = Vector3(x, ViewLayout.height_at(x, z), z)
	MeshKit.merge_static(model)
	_root.add_child(model)
	var top: Vector3 = model.get_meta("top", Vector3.ZERO)
	# większe pole do kliknięcia wokół roju
	view.add_pick(model, {"type": "swarm", "farmId": farm.id}, AABB(top + Vector3(-0.6, -1.1, -0.6), Vector3(1.2, 1.4, 1.2)), 1)
	var anchor := model.transform * Vector3(top.x, top.y - 0.3, top.z)
	return {"model": model, "key": key, "cluster": model.get_meta("cluster", null), "anchor": anchor, "farm_id": farm.id}


# ---------- pszczoły ----------
## Ile pszczół i skąd lata (przebudowa listy tylko, gdy zmieni się siła rodzin, pora dnia/roku albo pogoda).
func _sync_bees(state: Dictionary, season: String) -> void:
	var mpd := float(data.balance.time.minutesPerDay)
	var hour := fmod(float(state.time.minute), mpd) / 60.0
	var weather: Variant = null
	var wt: Variant = state.get("weather", {}).get("today") if state.get("weather") is Dictionary else null
	if wt is Dictionary:
		weather = wt.get("type")
	var season_k: float = BEE_SEASON.get(season, 0.0)
	# lot tylko w dzień (od rana do wieczora), bez deszczu i śniegu
	var day := clampf(minf(hour - 7.5, 19.5 - hour) / 1.5, 0.25, 1.0) if hour >= 7.5 and hour < 19.5 else 0.0
	var act := 0.0 if NO_FLY.has(weather) else season_k * day
	var anchors: Array = []
	for farm in state.farms:
		# cel lotu zbieraczek: łąka kwietna, kwitnące drzewa gospodarstwa
		var targets: Array = []
		for f in farm.get("features", []):
			if f.type == "flowerMeadow" and f.get("x") != null:
				targets.append(Vector2(float(f.x), float(f.z)))
		for t in farm.get("trees", []):
			if J.truthy(Orchard.is_blooming(data, t, season)):
				targets.append(Vector2(float(t.x), float(t.z)))
		for h in farm.get("hives", []):
			var ref: Variant = _buildings.get(h.get("buildingId"))
			if ref == null:
				continue
			var tpl := _template(str(ref.b.type), 1.0)
			var ents: Array = tpl.get("entrances", [])
			if ents.is_empty():
				continue
			var slot := int(float(h.get("slot", 0.0))) if h.get("slot") != null else 0
			var e: Vector3 = ents[slot] if slot >= 0 and slot < ents.size() else ents[0]
			var ent := _to_world(ref.b, e.x, e.y, e.z)
			var n := int(roundf((6.0 + 24.0 * clampf(float(h.get("strength", 0.5)), 0.0, 1.0)) * act))
			if n > 0:
				anchors.append({"ent": ent, "n": n, "targets": targets, "id": str(h.id), "swarm": false})
		var sw: Variant = swarms.get(farm.id)
		if sw != null:
			anchors.append({"ent": sw.anchor, "n": 34, "swarm": true, "targets": [], "id": "swarm-%s" % farm.id})
	var parts := PackedStringArray()
	for a in anchors:
		parts.append("%s:%d:%d" % [a.id, a.n, (a.targets as Array).size()])
	var sig := "|".join(parts)
	if sig == _bee_sig:
		return
	_bee_sig = sig
	var P := _bee_param
	var k := 0
	for a in anchors:
		var rnd := VRand.new(_hash(a.id))
		var ent: Vector3 = a.ent
		var tg_list: Array = a.targets
		var i := 0
		while i < int(a.n) and k < BEE_CAP:
			var o := k * 8
			P[o] = ent.x
			P[o + 1] = ent.y
			P[o + 2] = ent.z
			var forager: bool = not a.swarm and rnd.next() < 0.4
			if forager:
				# zbieraczka: leci do kwiatów (albo w losowym kierunku) i wraca
				var tg: Variant = tg_list[int(floor(rnd.next() * tg_list.size()))] if not tg_list.is_empty() else null
				var ang := rnd.next() * TAU
				var dist := 5.0 + rnd.next() * 9.0
				P[o + 3] = tg.x + rnd.range_f(-3, 3) if tg != null else ent.x + cos(ang) * dist
				P[o + 4] = tg.y + rnd.range_f(-2, 2) if tg != null else ent.z + sin(ang) * dist
				P[o + 5] = rnd.range_f(0.05, 0.09) # okrążeń na sekundę
				P[o + 7] = -1.0
			else:
				# przy wylotku (albo wokół roju): ósemki w powietrzu
				P[o + 3] = rnd.next() * TAU
				P[o + 4] = rnd.range_f(0.4, 1.1 if a.swarm else 1.6)
				P[o + 5] = rnd.range_f(0.6, 1.3) * (1.6 if a.swarm else 1.0)
				P[o + 7] = 1.0
			P[o + 6] = rnd.next() * 10.0
			i += 1
			k += 1
	_bee_count = k
	_bees.multimesh.visible_instance_count = k
	_bees.visible = k > 0


func _update_bees(dt: float, speed: float) -> void:
	if _bee_count == 0:
		return
	_bee_clock += dt * minf(3.0, maxf(0.0, speed))
	var t := _bee_clock
	var P := _bee_param
	var B := _bee_buf
	for i in _bee_count:
		var o := i * 8
		var ax := P[o]
		var ay := P[o + 1]
		var az := P[o + 2]
		var ph := P[o + 6]
		var x: float
		var y: float
		var z: float
		if P[o + 7] < 0.0:
			# tam i z powrotem: u 0→1, lot po łuku w górę, kołysanie na boki
			var u := fposmod(t * P[o + 5] + ph, 1.0)
			var f := sin(PI * u)
			var sway := sin(t * 5.0 + ph * 3.0) * 0.35
			x = ax + (P[o + 3] - ax) * f + sway
			y = ay + 0.2 + f * 2.2 + sin(t * 7.0 + ph) * 0.12
			z = az + (P[o + 4] - az) * f + cos(t * 4.3 + ph * 2.0) * 0.35
		else:
			var a := t * P[o + 5] * 2.0 + ph
			var r := P[o + 4]
			var s := sin(a)
			var lx := r * s
			var lz := r * s * cos(a) * 0.9
			var c := cos(P[o + 3])
			var sn := sin(P[o + 3])
			x = ax + lx * c - lz * sn
			y = ay + 0.25 + r * 0.35 * (1.0 + sin(a * 1.7 + ph))
			z = az + lx * sn + lz * c
		var b := i * 16
		B[b + 3] = x
		B[b + 7] = y
		B[b + 11] = z
	_bees.multimesh.buffer = B


# =====================================================================================
# klatka
# =====================================================================================

func update(ctx: Dictionary) -> void:
	var dt: float = ctx.dt
	time += dt
	var speed: float = ctx.speed
	var move_dt := dt * minf(4.0, speed)
	var cam_d: float = ctx.cam_distance
	var far_r2 := pow(cam_d * 1.6 + 25.0, 2.0)
	var hour: float = ctx.hour
	var night := hour < 6.5 or hour >= 20.5
	var st: Dictionary = ctx.state
	var wet := false
	if st.get("weather") is Dictionary and st.weather.get("today") is Dictionary:
		wet = NO_FLY.has(st.weather.today.get("type"))
	# z daleka cienie królików są niewidoczne – oszczędzamy kartę graficzną
	var small := cam_d < 70.0
	if small != _small_shadows:
		_small_shadows = small
		for a in rabbits.values():
			_set_shadow(a.model, small)
	_update_rabbits(dt, move_dt, ctx.focus, far_r2, night or wet)
	_update_bees(dt, speed)
	# rój lekko się kołysze
	for s in swarms.values():
		if s.cluster != null:
			(s.cluster as Node3D).rotation.z = sin(time * 1.3) * 0.06
	# dymki „resztki dla świnki” podskakują nad domami
	var k := clampf(cam_d * 0.035, 0.35, 1.6)
	for s in scraps.values():
		var b: Node3D = s.badge
		b.scale = Vector3(k, k, k)
		b.position = (s.top as Vector3) + Vector3(0, sin(time * 2.5 + float(s.phase)) * 0.15, 0)


func _update_rabbits(dt: float, move_dt: float, focus: Vector3, far_r2: float, hide_in_run: bool) -> void:
	for a in rabbits.values():
		var model: Node3D = a.model
		var ref: Variant = _buildings.get(a.building_id)
		if ref == null or int(a.slot) >= MAX_RABBITS:
			model.visible = false
			continue
		var b: Dictionary = ref.b
		# obszar i obrót klatki liczone raz (bez nowych obiektów w każdej klatce)
		var area_key := "%s|%s|%s|%s|%s|%s|%d" % [b.type, b.level, b.x, b.z, b.get("rot", 0), a.building_id, a.slot]
		if a.area_key != area_key:
			a["area"] = _rabbit_area(_template(str(b.type), b.level), int(a.slot))
			var ang := float(b.get("rot", 0.0)) * PI / 2.0
			a["rot"] = Vector3(cos(ang), sin(ang), ang)
			a["area_key"] = area_key
			a["placed"] = false
		var area: Dictionary = a.area
		# na wybiegu tylko za dnia i bez deszczu – w nocy siedzą w domku (w klatkach widać je zawsze)
		if not area.cage and hide_in_run:
			model.visible = false
			a["placed"] = false
			continue
		var rv: Vector3 = a.rot
		if not a.placed:
			a["lx"] = VRand.fx.range_f(area.x0, area.x1)
			a["lz"] = VRand.fx.range_f(area.z0, area.z1)
			a["state"] = "sit"
			a["timer"] = VRand.fx.range_f(0.5, 3.0)
			a["placed"] = true
		model.visible = true
		var bx := float(b.x)
		var bz := float(b.z)
		var wx: float = bx + a.lx * rv.x + a.lz * rv.y
		var wz: float = bz - a.lx * rv.y + a.lz * rv.x
		var gy: float = (ViewLayout.height_at(bx, bz) if area.cage else ViewLayout.height_at(wx, wz)) + float(area.y)
		var far := Vector2(wx - focus.x, wz - focus.z).length_squared() > far_r2
		var hop_y := 0.0
		if not far and move_dt > 0.0:
			hop_y = _animate_rabbit(a, area, dt, move_dt)
			wx = bx + a.lx * rv.x + a.lz * rv.y
			wz = bz - a.lx * rv.y + a.lz * rv.x
		model.position = Vector3(wx, gy + hop_y, wz)
		model.rotation.y = float(a.heading) + rv.z


## Jeden królik: siedzi (strzyże uszami), kica do celu, staje „słupka”, skubie trawę. Zwraca wysokość skoku.
func _animate_rabbit(a: Dictionary, area: Dictionary, dt: float, move_dt: float) -> float:
	var p: Dictionary = a.parts
	if p.is_empty():
		return 0.0
	var pivot: Node3D = p.pivot
	var head: Node3D = p.head
	a["timer"] = float(a.timer) - move_dt
	var hop_y := 0.0
	var want_up := 0.0
	var want_graze := 0.0
	var size: float = a.size
	if a.state == "hop":
		var tx: float = a.tx - a.lx
		var tz: float = a.tz - a.lz
		var d := Vector2(tx, tz).length()
		var sp := (0.6 if area.cage else 1.1) * size
		a["heading"] = VRand.angle_damp(a.heading, atan2(tx, tz), 10.0, dt)
		a["hop"] = float(a.hop) + move_dt * 2.8 # skoki na sekundę
		if d < 0.03 or float(a.timer) <= 0.0:
			a["state"] = "sit"
			a["timer"] = VRand.fx.range_f(1.5, 5.0)
			a["hop"] = 0.0
		else:
			var step := minf(d, sp * move_dt)
			a["lx"] = float(a.lx) + (tx / d) * step
			a["lz"] = float(a.lz) + (tz / d) * step
			var ph := fposmod(float(a.hop), 1.0)
			hop_y = sin(PI * ph) * 0.13 * size
			pivot.rotation.x = -sin(TAU * ph) * 0.22
	elif a.state == "up":
		want_up = 1.0
		head.rotation.y = sin(time * 1.6 + float(a.lx) * 9.0) * 0.6
		if float(a.timer) <= 0.0:
			_next_rabbit_state(a, area)
	elif a.state == "graze":
		want_graze = 1.0
		if float(a.timer) <= 0.0:
			_next_rabbit_state(a, area)
	elif float(a.timer) <= 0.0:
		_next_rabbit_state(a, area)
	if a.state != "hop":
		a["up"] = VRand.damp(a.up, want_up, 6.0, dt)
		pivot.rotation.x = -0.62 * float(a.up)
		if want_up == 0.0:
			head.rotation.y = VRand.damp(head.rotation.y, 0.0, 4.0, dt)
	a["graze"] = VRand.damp(a.graze, want_graze, 5.0, dt)
	head.rotation.x = 0.45 * float(a.graze) + (sin(time * 9.0) * 0.04 if want_graze > 0.0 else sin(time * 3.0 + float(a.lz) * 7.0) * 0.02)
	# strzyżenie uszami: krótkie drgnięcie co jakiś czas (raz jedno, raz oba)
	a["twitch"] = float(a.twitch) - dt
	if float(a.twitch) < -VRand.fx.range_f(1.5, 6.0):
		a["twitch"] = 0.35
	var tw := sin((0.35 - float(a.twitch)) * 30.0) * 0.35 if float(a.twitch) > 0.0 else 0.0
	(p.earL as Node3D).rotation.x = tw
	(p.earR as Node3D).rotation.x = tw if float(a.twitch) > 0.0 and int(a.slot) % 2 == 1 else 0.0
	(p.tail as Node3D).rotation.x = 0.3 if a.state == "hop" else 0.0
	return hop_y


func _next_rabbit_state(a: Dictionary, area: Dictionary) -> void:
	var r := VRand.fx.next()
	if r < 0.45:
		a["state"] = "hop"
		a["tx"] = clampf(float(a.lx) + VRand.fx.range_f(-1.6, 1.6), area.x0, area.x1)
		a["tz"] = clampf(float(a.lz) + VRand.fx.range_f(-1.4, 1.4), area.z0, area.z1)
		a["timer"] = 4.0
		a["hop"] = 0.0
	elif r < 0.62:
		a["state"] = "up"
		a["timer"] = VRand.fx.range_f(1.5, 3.5)
	elif r < 0.85 and not area.cage:
		a["state"] = "graze"
		a["timer"] = VRand.fx.range_f(2.0, 5.0)
	else:
		a["state"] = "sit"
		a["timer"] = VRand.fx.range_f(1.5, 4.0)


# =====================================================================================
# pomocnicze
# =====================================================================================

## Skrót tekstu (FNV-1a, jak hash() w branchesView.js) – stałe ziarno dla drzew, stawu, kwiatów.
static func _hash(s: String) -> int:
	var h := 2166136261
	for ch in s.to_utf8_buffer():
		h = J.imul(h ^ ch, 16777619)
	return J.u32(h)


## AABB wszystkich brył modelu w jego własnym układzie (bez jego przesunięcia, obrotu i skali).
static func _local_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var node: Node = it[0]
		var t: Transform3D = it[1]
		for c in node.get_children():
			if not (c is Node3D):
				continue
			var ct: Transform3D = t * (c as Node3D).transform
			if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
				var bb: AABB = ct * (c as MeshInstance3D).mesh.get_aabb()
				out = bb if first else out.merge(bb)
				first = false
			stack.append([c, ct])
	return out


static func _set_shadow(node: Node, on: bool) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_set_shadow(c, on)
