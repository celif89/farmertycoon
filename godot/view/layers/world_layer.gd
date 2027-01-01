extends ViewLayer
## Świat: teren, drogi, staw, wieś (domy, kościół, sklep, targ, studnia, kapliczka, latarnie, pranie), działki
## gospodarstw (płot, dom, tabliczka, ogródek), stragany i festyn, przyroda – odpowiednik src/view/world.js + terrain.js.
## Rzeczy niezależne od gry budujemy raz (setup), gospodarstwa – przy nowej grze (reset; boty mogą mieć inne imiona i kolory).
##
## Dla innych warstw (view.layer("world")):
##   house_doors – Vector3 drzwi domów sąsiadów, kościoła i sklepu (mieszkańcy wychodzą i wracają),
##   farm_doors[farmId] – drzwi domu gospodarza, stalls[farmId] = {"node", "eggs", "stand_at"} – stragany na targu,
##   tree_positions – [{"x", "z", "s"}] drzewa (spadające liście), chimneys – kominy, market_center, church_roof,
##   look – wygląd pory roku (ustawia warstwa pór roku).
## world_pos: "church", "well", "shrine", "pond", "house:<nr>", "farmHouse:<farmId>", "door:<farmId>", "stall:<farmId>".

const Terrain := preload("res://view/world_parts/terrain.gd")
const Scatter := preload("res://view/world_parts/nature_scatter.gd")
const RoadField := preload("res://view/world_parts/road_field.gd")
const ShopMarker := preload("res://view/world_parts/shop_marker.gd")
const Buildings := preload("res://view/models/buildings.gd")

var house_doors: Array = []
var farm_doors := {}
var stalls := {}
var chimneys: Array = []
var tree_positions: Array = []
var market_center := Vector3.ZERO
var church_roof := Vector3.ZERO
var look: Dictionary = {}

var _static_root: Node3D
var _farm_root: Node3D
var _static_chimneys: Array = []
var _static_doors: Array = []
var _house_pos: Array = []
var _farm_house_pos := {}
var _water_mat: ShaderMaterial
var _cloths: Array = []
var _festival: Node3D
var _balloons: Array = []
var _gardens := {}
var _shop_marker: Sprite3D
var _nature: RefCounted
var _chimneys_sent := 0
var _egg_mesh: Mesh
var _egg_mats: Array = []
## Stałe obiekty do klikania [węzeł, info, AABB] – GameView3D czyści listę przy nowej grze, więc rejestrujemy je w reset.
var _static_picks: Array = []


func setup() -> void:
	RoadField.build()
	_static_root = Node3D.new()
	_static_root.name = "Static"
	add_child(_static_root)
	_farm_root = Node3D.new()
	_farm_root.name = "Farms"
	add_child(_farm_root)
	# --- teren ---
	_static_root.add_child(Terrain.build_ground())
	_static_root.add_child(Terrain.build_sides())
	_static_root.add_child(Terrain.build_roads())
	var pond: Dictionary = Terrain.build_pond()
	_static_root.add_child(pond.group)
	_water_mat = pond.material
	# --- wieś ---
	_build_village()
	_build_market()
	_build_shop_and_board()
	# --- przyroda ---
	_nature = Scatter.new()
	_static_root.add_child(_nature.build(_is_free))
	tree_positions = _nature.tree_positions
	church_roof = Vector3(ViewLayout.places().churchRoof.x, ViewLayout.places().churchRoof.y, ViewLayout.places().churchRoof.z)
	# jajka na straganach – wspólna bryła i materiały
	var st := SurfaceTool.new()
	st.append_from(Geo.sphere(0.07, 8, 6), 0, Transform3D(Basis.from_scale(Vector3(1, 1.3, 1)), Vector3.ZERO))
	_egg_mesh = st.commit()
	_egg_mats = [Mat.plain(Pal.c("egg")), Mat.plain(Pal.c("eggWhite"))]


# ---------- wieś (stała) ----------

func _build_village() -> void:
	var village := Node3D.new()
	village.name = "Village"
	_static_root.add_child(village)
	var walls: Array = Pal.P.walls
	var roofs: Array = Pal.P.roofs
	var shutters: Array = Pal.P.shutters
	for i in ViewLayout.HOUSES.size():
		var h: Dictionary = ViewLayout.HOUSES[i]
		var style: int = h.style
		var house := Models.create("house", {
			"w": h.w, "d": h.d, "wall": walls[style % walls.size()], "roof": roofs[(style * 3 + 1) % roofs.size()],
			"shutters": null if i % 3 == 0 else shutters[i % shutters.size()], "light": i, "porch": i % 3 == 1,
		})
		_place(house, h.x, h.z, h.rot)
		village.add_child(house)
		if house.has_meta("chimney"):
			_static_chimneys.append(_local_to_world(house, house.get_meta("chimney")))
		_static_doors.append(_local_to_world(house, house.get_meta("door", Vector3.ZERO)))
		_house_pos.append(ViewLayout.ground(h.x, h.z, 2.5))
		_add_hit(h.x, h.z, h.w, 5.0, h.d, h.rot, {"type": "house", "index": i})

	# --- kościółek, studnia, kapliczka, ławki, latarnie, pranie ---
	var church_d: Dictionary = ViewLayout.CHURCH
	var church := _place(Models.create("church"), church_d.x, church_d.z, church_d.rot)
	village.add_child(church)
	_static_doors.append(_local_to_world(church, church.get_meta("door", Vector3.ZERO)))
	var well_d: Dictionary = ViewLayout.WELL
	var shrine_d: Dictionary = ViewLayout.SHRINE
	village.add_child(_place(Models.create("well"), well_d.x, well_d.z, 0.3))
	village.add_child(_place(Models.create("shrine"), shrine_d.x, shrine_d.z, PI * 0.95))
	village.add_child(_place(Models.create("bench"), well_d.x + 2.4, well_d.z + 0.4, -0.4))
	var shop: Dictionary = ViewLayout.shop()
	var mr: Array = ViewLayout.market().rect
	for l in [[shop.x - 4.6, shop.z + 3.6, 0.0], [church_d.x - 2.6, church_d.z + 9.5, PI], [-30.0, 5.5, 0.0], [mr[2] + 0.6, mr[3] - 0.5, 0.0]]:
		var lantern := _place(Models.create("lantern"), l[0], l[1], l[2])
		village.add_child(lantern)
		if lantern.has_meta("lamp") and view != null and view.day_night != null:
			view.day_night.add_lantern(lantern.get_meta("lamp"), _local_to_world(lantern, lantern.get_meta("lamp_pos")))
	var laundry := _place(Models.create("laundry"), -36, 21, 0.2)
	village.add_child(laundry)
	_cloths = laundry.get_meta("cloths", [])
	var white := Pal.c("white")
	for i in [0, 2, 4, 5]:
		var h: Dictionary = ViewLayout.HOUSES[i]
		var s := 1.0 if h.rot == 0.0 else -1.0
		var fz: float = h.z + s * (h.d / 2.0 + 2.2)
		village.add_child(Buildings.make_fence([[h.x - h.w / 2.0 - 1.5, fz], [h.x + h.w / 2.0 + 1.5, fz]],
			{"gaps": [{"x": h.x - h.w * 0.12, "z": fz, "width": 1.6}], "color": white, "postColor": white, "height": 0.7}))
	var cx: float = church_d.x
	var cz: float = church_d.z
	village.add_child(Buildings.make_fence([[cx - 6, cz - 10], [cx + 6, cz - 10], [cx + 6, cz + 9], [cx - 6, cz + 9]], {
		"closed": true, "gaps": [{"x": cx, "z": cz + 9, "width": 2.6}, {"x": cx + 6, "z": cz + 3, "width": 2.4}],
		"color": Pal.c("stone"), "postColor": Pal.c("stoneDark"), "height": 0.6, "spacing": 1.2,
	}))
	# ścieżka z kamieni do kościoła (drobny detal)
	for k in 7:
		var px: float = cx + sin(k * 1.7) * 0.25
		var pz: float = cz + 9.4 - k * 0.55 + 1.6
		var stone := Parts.cyl(village, 0.28, 0.3, 0.06, Pal.c("stone"), px, ViewLayout.height_at(px, pz) + 0.02, pz, 6)
		stone.rotation.y = k * 0.7
	MeshKit.merge_static(village)
	_add_hit(cx, cz - 1, 6, 8, 12, church_d.rot, {"type": "church"})
	_add_hit(cx, cz + 4.9, 3.2, 16, 3.2, church_d.rot, {"type": "church"})
	_add_hit(well_d.x, well_d.z, 2, 2.4, 2, 0, {"type": "well"})
	_add_hit(shrine_d.x, shrine_d.z, 1, 3.6, 1, 0, {"type": "shrine"})
	var pond: Dictionary = ViewLayout.POND
	_add_hit(pond.x, pond.z, pond.r * 2, 0.6, pond.r * 2, 0, {"type": "pond"})


# ---------- targ ----------

func _build_market() -> void:
	var mr: Array = ViewLayout.market().rect
	var mx0: float = mr[0]
	var mz0: float = mr[1]
	var mx1: float = mr[2]
	var mz1: float = mr[3]
	market_center = ViewLayout.ground((mx0 + mx1) / 2.0, (mz0 + mz1) / 2.0)
	# plac z „kocich łbów” – kostki w lekko różnych odcieniach, dopasowane do terenu
	var t := Terrain.Tris.new()
	var cell := 0.5
	var nx := int(round((mx1 - mx0) / cell))
	var nz := int(round((mz1 - mz0) / cell))
	var base := Pal.col(0xd9c9a8)
	var rnd := VRand.new(21)
	for iz in nz:
		for ix in nx:
			var x0 := mx0 + ix * cell
			var z0 := mz0 + iz * cell
			var a := Vector3(x0, ViewLayout.height_at(x0, z0) + 0.05, z0)
			var b := Vector3(x0, ViewLayout.height_at(x0, z0 + cell) + 0.05, z0 + cell)
			var c := Vector3(x0 + cell, ViewLayout.height_at(x0 + cell, z0 + cell) + 0.05, z0 + cell)
			var d := Vector3(x0 + cell, ViewLayout.height_at(x0 + cell, z0) + 0.05, z0)
			var col := Terrain.shade(base, (rnd.next() - 0.5) * 0.05 + (0.01 if (ix + iz) % 2 == 0 else -0.01))
			# brzeg placu – ciemniejszy krawężnik
			if ix == 0 or iz == 0 or ix == nx - 1 or iz == nz - 1:
				col = Pal.c("stone")
			t.add(a, b, d, col)
			t.add(b, c, d, col.darkened(0.02))
	var square := MeshInstance3D.new()
	square.name = "MarketSquare"
	square.mesh = t.mesh()
	square.material_override = Mat.baked({"snow": 0.85})
	square.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_static_root.add_child(square)
	_add_hit((mx0 + mx1) / 2.0, (mz0 + mz1) / 2.0, mx1 - mx0, 0.4, mz1 - mz0, 0, {"type": "market"})

	# girlandy festynowe (widoczne tylko w dzień festynu)
	_festival = Node3D.new()
	_festival.name = "Festival"
	_festival.visible = false
	_static_root.add_child(_festival)
	var flag_colors := [0xe8574a, 0xf7d24a, 0x5b88b5, 0x6aa36a, 0xf2a0c0]
	var gy0 := ViewLayout.height_at(mx0, mz1 - 0.5)
	var deco := Node3D.new()
	_festival.add_child(deco)
	for i in 24:
		var tt := i / 23.0
		var x := mx0 + tt * (mx1 - mx0)
		var flag := Parts.cone(deco, 0.18, 0.4, flag_colors[i % flag_colors.size()], x, gy0 + 3.6 - sin(tt * PI) * 0.6, mz1 - 0.5, 3, Mat.plain(flag_colors[i % flag_colors.size()]))
		flag.rotation.x = PI
	# sznurek między słupami (odcinki po łuku)
	for i in 23:
		var t0 := i / 23.0
		var t1 := (i + 1) / 23.0
		var p0 := Vector3(mx0 + t0 * (mx1 - mx0), gy0 + 3.78 - sin(t0 * PI) * 0.6, mz1 - 0.5)
		var p1 := Vector3(mx0 + t1 * (mx1 - mx0), gy0 + 3.78 - sin(t1 * PI) * 0.6, mz1 - 0.5)
		var seg := Parts.box(deco, p0.distance_to(p1), 0.025, 0.025, 0xf3e3c3, (p0.x + p1.x) / 2.0, (p0.y + p1.y) / 2.0, p0.z)
		seg.rotation.z = atan2(p1.y - p0.y, p1.x - p0.x)
	for x in [mx0, mx1]:
		Parts.cyl(deco, 0.06, 0.08, 4, Pal.c("woodDark"), x, gy0 + 2, mz1 - 0.5, 5)
	MeshKit.merge_static(deco)
	for i in 5:
		var balloon := Parts.ico(_festival, 0.3, flag_colors[i], mx0 + 1 + i * 2.8, gy0 + 4.5 + (i % 2) * 0.5, mz1 - 1, 1, Mat.plain(flag_colors[i], {"roughness": 0.35, "specular": 0.5}))
		balloon.scale = Vector3(1, 1.15, 1)
		_balloons.append(balloon)
		# sznureczek balonika
		Parts.box(balloon, 0.015, 0.6, 0.015, 0xf3e3c3, 0, -0.55, 0)


# ---------- sklep i tablica ----------

func _build_shop_and_board() -> void:
	var s: Dictionary = ViewLayout.shop()
	var shop := Models.create("shop")
	_place(shop, s.x, s.z, 0.0)
	_static_doors.append(_local_to_world(shop, shop.get_meta("door", Vector3.ZERO)))
	if shop.has_meta("chimney"):
		_static_chimneys.append(_local_to_world(shop, shop.get_meta("chimney")))
	MeshKit.merge_static(shop)
	_static_root.add_child(shop)
	_pick(shop, {"type": "shop"}, AABB(Vector3(-3.7, 0, -2.7), Vector3(7.4, 6.5, 6.6)))
	var nb: Dictionary = ViewLayout.places().get("noticeBoard", {})
	if not nb.is_empty():
		var board := Models.create("noticeBoard")
		_place(board, nb.x, nb.z, -0.3)
		MeshKit.merge_static(board)
		_static_root.add_child(board)
		_pick(board, {"type": "board"}, AABB(Vector3(-1.2, 0, -0.4), Vector3(2.4, 2.6, 0.8)))
	# znacznik nad sklepem
	_shop_marker = ShopMarker.make()
	_shop_marker.position = Vector3(s.x, 9.0, s.z)
	_static_root.add_child(_shop_marker)


# ---------- gospodarstwa (przy nowej grze) ----------

func reset(state: Dictionary) -> void:
	for p in _static_picks:
		view.add_pick(p[0], p[1], p[2])
	clear_children(_farm_root)
	farm_doors.clear()
	stalls.clear()
	_gardens.clear()
	_farm_house_pos.clear()
	chimneys = _static_chimneys.duplicate()
	house_doors = _static_doors.duplicate()
	var mr: Array = ViewLayout.market().rect
	var plots := ViewLayout.plots()
	var farms: Array = []
	for f in state.get("farms", []):
		var plot: Dictionary = plots.get(f.get("plotId", ""), {})
		if not plot.is_empty() and plot.get("home", false):
			farms.append(f)
	for fi in farms.size():
		var farm: Dictionary = farms[fi]
		var plot: Dictionary = plots[farm.plotId]
		var group := Node3D.new()
		group.name = str(farm.get("id", "farm"))
		_farm_root.add_child(group)
		var rc: Array = plot.rect
		var gate: Dictionary = plot.gate
		group.add_child(Buildings.make_fence([[rc[0], rc[1]], [rc[2], rc[1]], [rc[2], rc[3]], [rc[0], rc[3]]],
			{"closed": true, "gaps": [{"x": gate.x, "z": gate.z, "width": gate.width}]}))
		var is_player: bool = farm.get("ownerType", "") == "player"
		var pid: String = farm.plotId
		var hd: Dictionary = plot.house
		var house := Models.create("house", {
			"w": 5.0, "d": 4.2,
			"wall": Pal.c("white") if is_player else (Pal.col(0xe0c8a0) if pid == "plot2" else Pal.col(0xf0dce8)),
			"roof": Pal.col(0x8f5a46) if is_player else (Pal.col(0x7d6a50) if pid == "plot2" else Pal.col(0x8a6bb0)),
			"shutters": Pal.c("shutters", 3 if pid == "plot3" else 0), "light": 2, "porch": true,
		})
		_place(house, hd.x, hd.z, hd.rot)
		group.add_child(house)
		if house.has_meta("chimney"):
			chimneys.append(_local_to_world(house, house.get_meta("chimney")))
		farm_doors[farm.id] = _local_to_world(house, house.get_meta("door", Vector3.ZERO))
		_farm_house_pos[farm.id] = ViewLayout.ground(hd.x, hd.z, 2.5)
		var sign := Models.create("farmSign", {"text": _owner_label(farm), "color": farm.get("color", "#4f8fc0")})
		_place(sign, float(gate.x) + float(gate.width) / 2.0 + 0.6, float(gate.z) - 0.6, 0.0)
		group.add_child(sign)
		MeshKit.merge_static(group)
		var garden: Variant = plot.get("garden")
		if garden is Dictionary:
			_gardens[farm.id] = _garden_deco(garden)
			_farm_root.add_child(_gardens[farm.id])
		var hit := Node3D.new()
		hit.position = ViewLayout.ground(hd.x, hd.z)
		hit.rotation.y = hd.rot
		_farm_root.add_child(hit)
		view.add_pick(hit, {"type": "playerHouse" if is_player else "farmHouse", "farmId": farm.id}, AABB(Vector3(-2.5, 0, -2.1), Vector3(5, 5, 4.2)))
		# stragan na targu
		var sx: float = float(mr[0]) + 2.2 + fi * 4.6
		var stall := Models.create("stall", {"color": farm.get("color", "#c9573f")})
		_place(stall, sx, float(mr[1]) + 3.0, 0.0)
		MeshKit.merge_static(stall)
		_farm_root.add_child(stall)
		view.add_pick(stall, {"type": "market"}, AABB(Vector3(-1.4, 0, -0.8), Vector3(2.8, 2.4, 1.8)))
		var eggs: Node3D = stall.get_meta("eggs")
		var egg_nodes: Array = []
		for i in 18:
			var e := MeshInstance3D.new()
			e.mesh = _egg_mesh
			e.material_override = _egg_mats[0] if i % 3 else _egg_mats[1]
			e.position = Vector3(-0.95 + (i % 6) * 0.14, 0.12, -0.2 + floorf(i / 6.0) * 0.14)
			e.rotation.z = 1.2
			e.visible = false
			e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			eggs.add_child(e)
			egg_nodes.append(e)
		stalls[farm.id] = {"node": stall, "eggs": egg_nodes, "stand_at": ViewLayout.ground(sx, float(mr[1]) + 2.0)}
	view.fx("set_chimneys", [chimneys])
	_chimneys_sent = 3


func _owner_label(farm: Dictionary) -> String:
	if farm.get("ownerType", "") == "player":
		return "U Ciebie"
	var short := str(farm.get("ownerShort", farm.get("owner", "?")))
	match short:
		"Heniek":
			return "U Heńka"
		"Grażyna":
			return "U Grażyny"
	return "U " + short


## Ozdobny warzywnik przy domu (znika, gdy gospodarstwo ma własne grządki w tym miejscu).
func _garden_deco(garden: Dictionary) -> Node3D:
	var deco := Node3D.new()
	deco.name = "GardenDeco"
	var gx: float = garden.x
	var gz: float = garden.z
	for r in 4:
		var bz := gz + r * 1.3
		var by := ViewLayout.height_at(gx, bz) + 0.05
		Parts.box(deco, 5, 0.18, 0.7, Pal.c("soil"), gx, by, bz)
		Parts.box(deco, 5.05, 0.06, 0.75, Pal.c("soilDark"), gx, by - 0.07, bz)
		for k in 7:
			var p := Parts.ico(deco, 0.2, 0x7fb556 if r % 2 else 0x9ccc6c, gx - 2.1 + k * 0.7, by + 0.2, bz)
			p.scale.y = 0.7
			p.rotation.y = k * 0.9 + r
	MeshKit.merge_static(deco)
	return deco


# ---------- co 0,25 s ----------

func sync(state: Dictionary) -> void:
	for farm in state.get("farms", []):
		var deco: Node3D = _gardens.get(farm.get("id", ""))
		if deco != null:
			var has_beds := false
			for b in farm.get("beds", []):
				if b.get("garden", false) and not b.get("cover", false) and b.get("plotId") == farm.get("plotId"):
					has_beds = true
					break
			deco.visible = not has_beds
		var st: Variant = stalls.get(farm.get("id", ""))
		if st is Dictionary:
			var on_stall := Goods.stall_total(farm)
			var eggs: Array = st.eggs
			var n := mini(eggs.size(), int(ceil(on_stall / 2.0)) if on_stall > 0.0 else 0)
			for i in eggs.size():
				(eggs[i] as Node3D).visible = i < n


# ---------- co klatkę ----------

func update(ctx: Dictionary) -> void:
	var t: float = ctx.get("time", 0.0)
	# pranie na wietrze
	for c in _cloths:
		(c as Node3D).rotation.x = sin(t * 2.0 + (c as Node3D).position.x) * 0.15
	# woda: lód zimą (wygląd pory roku z warstwy pór roku)
	if _water_mat != null:
		_water_mat.set_shader_parameter("ice", float(look.get("ice", 0.0)))
	# kwiatki: wiosną rosną, jesienią więdną
	if _nature != null and _nature.flowers != null:
		var fl := float(look.get("flowers", 1.0))
		_nature.flowers.visible = fl > 0.05
		_nature.flower_mat.set_shader_parameter("grow", maxf(0.05, fl))
	# znacznik nad sklepem
	if _shop_marker != null:
		_shop_marker.position.y = 9.3 + sin(t * 2.0) * 0.25
		_shop_marker.visible = float(ctx.get("cam_distance", 40.0)) > 12.0
	# festyn
	var state: Dictionary = ctx.get("state", {})
	if _festival != null and not state.is_empty():
		var market: Dictionary = state.get("market", {})
		var session: Dictionary = market.get("session", {})
		var open := Market.is_market_open(state)
		var ev: Variant = state.get("events")
		var fday: Variant = ev.get("festivalDay") if ev is Dictionary else null
		var cal: Dictionary = ctx.get("cal", {})
		var vis: bool = (session.get("festival", false) and open) or (fday != null and float(fday) == float(cal.get("day", -1.0)) and float(ctx.get("hour", 0.0)) < 19.0)
		_festival.visible = vis
		if vis:
			for i in _balloons.size():
				(_balloons[i] as Node3D).position.y = market_center.y + 4.6 + sin(t * 1.5 + i) * 0.25
	# kominy – powtórz kilka razy po nowej grze (warstwa efektów mogła wyczyścić listę w swoim reset)
	if _chimneys_sent > 0:
		_chimneys_sent -= 1
		view.fx("set_chimneys", [chimneys])


## Wygląd pory roku (warstwa pór roku woła co klatkę): ice, flowers, snow, leaves…
func set_season_look(l: Dictionary) -> void:
	look = l


func world_pos(what: String) -> Variant:
	match what:
		"church":
			return church_roof
		"well":
			return ViewLayout.ground(ViewLayout.WELL.x, ViewLayout.WELL.z, 2.0)
		"shrine":
			return ViewLayout.ground(ViewLayout.SHRINE.x, ViewLayout.SHRINE.z, 3.0)
		"pond":
			return Vector3(ViewLayout.POND.x, ViewLayout.WATER_LEVEL + 0.5, ViewLayout.POND.z)
	if what.begins_with("house:"):
		var i := int(what.substr(6))
		return _house_pos[i] if i >= 0 and i < _house_pos.size() else null
	if what.begins_with("farmHouse:"):
		return _farm_house_pos.get(what.substr(10))
	if what.begins_with("door:"):
		return farm_doors.get(what.substr(5))
	if what.begins_with("stall:"):
		var st: Variant = stalls.get(what.substr(6))
		return (st.node as Node3D).position + Vector3(0, 2.4, 0) if st is Dictionary else null
	return null


# ---------- pomocnicze ----------

## Czy w tym miejscu można coś posadzić (drzewo, krzak; grass_only – trawa i kwiatki, ciaśniej).
func _is_free(x: float, z: float, margin: float = 1.0, grass_only: bool = false) -> bool:
	var half := ViewLayout.half()
	if absf(x) > half - 1.0 or absf(z) > half - 1.0:
		return false
	var road_margin := ViewLayout.ROAD_WIDTH / 2.0 + 0.1 if grass_only else ViewLayout.ROAD_WIDTH / 2.0 + margin + 0.6
	if RoadField.dist(x, z) < road_margin:
		return false
	var pond: Dictionary = ViewLayout.POND
	if Vector2(x - pond.x, z - pond.z).length() < float(pond.r) + (0.6 if grass_only else margin + 1.0):
		return false
	for s in _spots():
		if Vector2(x - s[0], z - s[1]).length() < float(s[2]) + (-1.0 if grass_only else margin):
			return false
	var pad := -1.2 if grass_only else margin
	for r in ViewLayout.keep_clear_rects():
		if x > r[0] - pad and x < r[2] + pad and z > r[1] - pad and z < r[3] + pad:
			return false
	return true


var _spots_cache: Array = []


func _spots() -> Array:
	if _spots_cache.is_empty():
		for h in ViewLayout.HOUSES:
			_spots_cache.append([h.x, h.z, maxf(h.w, h.d) / 2.0 + 3.0])
		var s: Dictionary = ViewLayout.shop()
		_spots_cache.append([s.x, s.z, 7.0])
		_spots_cache.append([ViewLayout.SHRINE.x, ViewLayout.SHRINE.z, 2.5])
		_spots_cache.append([-36.0, 21.0, 3.0])
		for s2 in [[47.0, -20.0, 9.0], [42.5, -13.0, 5.5], [51.0, -13.0, 5.5]]: # sklep AGROMAX-u z parkingiem (etap 7.2)
			_spots_cache.append(s2)
		_spots_cache.append([ViewLayout.MONUMENT.x, ViewLayout.MONUMENT.y, 3.2]) # pomnik Gospodarza (etap 7.3, farm_layer.gd)
		_spots_cache.append([59.0, 3.0, 4.0]) # tablica AGROMAX-u (etap 7.1, farm_layer.gd)
		var nb: Dictionary = ViewLayout.places().get("noticeBoard", {})
		if not nb.is_empty():
			_spots_cache.append([nb.x, nb.z, 2.0])
	return _spots_cache


func _place(obj: Node3D, x: float, z: float, rot: float = 0.0, sink: float = 0.05) -> Node3D:
	obj.position = Vector3(x, ViewLayout.height_at(x, z) - sink, z)
	obj.rotation.y = rot
	return obj


func _local_to_world(obj: Node3D, v: Vector3) -> Vector3:
	return obj.transform * v


## Niewidzialne „pudełko trafień” (klikanie i podpowiedzi) – jak addHitBox w JS.
func _add_hit(x: float, z: float, w: float, h: float, d: float, rot: float, info: Dictionary) -> void:
	var n := Node3D.new()
	n.position = ViewLayout.ground(x, z)
	n.rotation.y = rot
	_static_root.add_child(n)
	_pick(n, info, AABB(Vector3(-w / 2.0, 0, -d / 2.0), Vector3(w, h, d)))


func _pick(node: Node3D, info: Dictionary, aabb: AABB) -> void:
	_static_picks.append([node, info, aabb])
	view.add_pick(node, info, aabb)
