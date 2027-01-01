extends ViewLayer
## Gospodarstwo (odpowiednik src/view/farmView.js): zagony z uprawami, grządki, łąki z trawą, siano przy stodole,
## budynki gospodarskie z wybiegami (obora, chlewik, stodoła, spichlerz, piwniczka i budynki etapu 5),
## krowy i świnie chodzące trasami z symulacji (godot/sim/nav), bańki z mlekiem, drogowskaz do miasteczka i pogoda.
## Tylko CZYTA stan symulacji.
## Wydajność: rośliny, trawa, chwasty i siano to MultiMesh (kilka wywołań rysowania na całą wieś),
## przebudowywane tylko, gdy zmieni się „podpis” zagonów; zwierzęta z daleka nie są animowane.
##
## Dla innych warstw (gałęzie, pomocnicy): `buildings` – id budynku → słownik:
##   object (Node3D modelu), group, door (Vector3 w świecie), entrances ([Vector3] – wylotki uli), goods (meta modelu stoiska),
##   pen/site (wybieg obory/chlewika – NavSites.shed_site), height, type, farmId, isPlayer, building (stan).
## `beasts` – id zwierzęcia → aktor (model, pos…); `world_pos("b12" | "bed:<id>" | "<id zagonu>" | "<id zwierzęcia>" | "town")`.

const Batch := preload("res://view/farm_parts/batch.gd")
const Shapes := preload("res://view/farm_parts/shapes.gd")
const Fence := preload("res://view/farm_parts/fence.gd")
const Weather := preload("res://view/farm_parts/weather.gd")
const Plants := preload("res://view/models/plants.gd")
const FarmModels := preload("res://view/models/farm.gd")
const Processing := preload("res://sim/processing.gd")
const Agromax := preload("res://sim/agromax.gd")
const Glory := preload("res://sim/glory.gd")

## Sklep AGROMAX-u stoi na wolnej łące przy rozstaju dróg (miejsce trzyma też world_layer.gd → _spots).
const STORE := Vector2(47.0, -20.0)
const STORE_ROT := 0.0

## Budynki z wybiegiem, po którym zwierzęta chodzą trasami z symulacji (zagroda dla świnki – etap 5).
const SHEDS := ["cowshed", "pigsty", "pigPen"]
const SOIL := {"grass": 0x93c768, "plowed": 0x8a5e40, "sown": 0x9a6b4a, "stubble": 0xcdb474}
const BED_INNER := 7.4
const GARDEN_LIFT := 0.1 # ziemia grządki w ramie z desek jest trochę wyżej niż trawa

## Rodzaje roślin polnych: siatka na zagonie, maks. wysokość, szerokość, kolor (dojrzewanie albo liść).
const VISUALS := {
	"grain": {"grid": 10, "h": 1.0, "w": 1.25, "color": "ripen"},
	"corn": {"grid": 5, "h": 2.3, "w": 1.0, "color": "ripen"},
	"bush": {"grid": 5, "h": 0.75, "w": 1.15, "color": "leaf"},
	"cabbage": {"grid": 5, "h": 0.75, "w": 1.1, "color": "leaf"},
	"pumpkin": {"grid": 4, "h": 0.45, "w": 1.5, "color": "leaf"},
}

var YOUNG := Pal.col(0x7fbf55)
var OVERRIPE := Pal.col(0xa08a5a)
var BROKEN := Pal.col(0x9a8050)

var buildings := {} # id → ref
var beasts := {} # id → aktor
var cans := {} # farmId → {"group", "cans"}
var bed_hits := {} # bedId → Node3D (punkt do klikania)
var meadow_hits := {} # farmId:plotId → Node3D

var _root: Node3D # wszystko, co zależy od gry (czyszczone w reset)
var _crops := {}
var _plants := {}
var _pumpkins: RefCounted
var _weeds: RefCounted
var _grass: RefCounted
var _bales: RefCounted
var _flowers: RefCounted
var _soil: MeshInstance3D
var _frames: Node3D
var _frame_sig := ""
var _bed_sig := ""
var _meadow_sig := ""
var _bale_sig := ""
var _town_sign: Node3D
var _billboard: Node3D # tablica AGROMAX-u (fabuła 7.1)
var _billboard_kind := ""
var _monument: Node3D = null
var _monument_kind := -1
var _store: Node3D # sklep AGROMAX-u (etap 7.2) – od rozdziału „otwarcie” albo gdy konkurent już działa
var _store_kind := ""
var _weather: Node3D
var _time := 0.0
var _soil_mat: Material
var _crop_mat: Material
var _leaf_mat: Material
var _plant_mat: Material
var _grass_mat: Material


func setup() -> void:
	_soil_mat = Mat.baked({"snow": 0.9})
	_crop_mat = Mat.baked({"wind": [0.09, 1.0], "snow": 0.6})
	_leaf_mat = Mat.baked({"snow": 0.5})
	_plant_mat = Mat.baked({"wind": [0.06, 1.0], "snow": 0.6})
	_grass_mat = Mat.baked({"wind": [0.14, 1.0], "snow": 0.9, "ground": 1.0})
	# drogowskaz i miasteczko na wschodnim końcu drogi
	_town_sign = Models.create("townSign")
	MeshKit.merge_static(_town_sign)
	_town_sign.position = ViewLayout.ground(86.0, 2.6)
	add_child(_town_sign)
	view.add_pick(_town_sign, {"type": "town"}, AABB(Vector3(-0.6, 0, -0.6), Vector3(11, 6.5, 9)))
	_weather = Weather.new()
	_weather.name = "Weather"
	add_child(_weather)
	_build_root()


func _build_root() -> void:
	_root = Node3D.new()
	_root.name = "Farms"
	add_child(_root)
	_crops = {
		"grain": Batch.new(_root, _grain_mesh(), _crop_mat),
		"corn": Batch.new(_root, _corn_mesh(), _crop_mat),
		"bush": Batch.new(_root, Shapes.ico_shaped(0.5, 0, Vector3(1, 0.8, 1), 0.4), _leaf_mat),
		"cabbage": Batch.new(_root, Shapes.ico_shaped(0.45, 1, Vector3.ONE, 0.45), _leaf_mat),
		"pumpkin": Batch.new(_root, Shapes.ico_shaped(0.55, 0, Vector3(1, 0.5, 1), 0.27), _leaf_mat),
	}
	_plants = {}
	_pumpkins = Batch.new(_root, Shapes.sphere_shaped(0.42, 8, 6, Vector3(1, 0.8, 1), 0.32), _leaf_mat)
	_weeds = Batch.new(_root, Shapes.ico_shaped(0.2, 0, Vector3.ONE, 0.2), _leaf_mat, false)
	_grass = Batch.new(_root, _grass_mesh(), _grass_mat, false)
	_flowers = Batch.new(_root, Shapes.ico_shaped(0.2, 0, Vector3.ONE, 0.2), _leaf_mat, false)
	_bales = Batch.new(_root, MeshKit.bake_mesh(Models.create("hayBale")), null)
	_soil = null
	_frames = null


## Kępka zboża: pięć cienkich źdźbeł z kłosami, lekko rozchylonych (z daleka łan, z bliska kępka).
func _grain_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	var parts := [[0.0, 0.0, 1.0], [0.2, 0.3, 0.92], [0.22, 1.6, 0.86], [0.2, 2.9, 0.9], [0.18, 4.3, 0.82]]
	for p in parts:
		var a: float = p[1]
		var r: float = p[0]
		var h: float = p[2]
		var tilt := Basis(Vector3(cos(a), 0, -sin(a)), 0.16 if r > 0.0 else 0.0)
		var base := Vector3(sin(a) * r, 0, cos(a) * r)
		st.append_from(Geo.cyl(0.035, 0.06, h * 0.8, 4), 0, Transform3D(tilt, base + tilt * Vector3(0, h * 0.4, 0)))
		# kłos – wrzecionko na czubku
		var ear := tilt * Basis.from_scale(Vector3(1, 2.2, 1))
		st.append_from(Shapes.with_uv(Geo.ico(0.1, 0)), 0, Transform3D(ear, base + tilt * Vector3(0, h * 0.86, 0)))
	# liście u dołu
	for i in 3:
		var a := i * 2.1 + 0.5
		var lb := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.7) * Basis.from_scale(Vector3(0.6, 1, 0.25))
		st.append_from(Geo.cone(0.18, 0.45, 3), 0, Transform3D(lb, lb * Vector3(0, 0.22, 0)))
	return st.commit()


## Kukurydza: łodyga z dwoma liśćmi i kolbą.
func _corn_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.append_from(Geo.cone(0.2, 1.0, 4), 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)))
	for i in 3:
		var a := i * 2.2
		var leaf := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 1.0) * Basis.from_scale(Vector3(0.7, 1, 0.16))
		st.append_from(Geo.cone(0.35, 0.75, 4), 0, Transform3D(leaf, leaf * Vector3(0, 0.37, 0) + Vector3(0, 0.25 + i * 0.2, 0)))
	st.append_from(Geo.box(0.14, 0.22, 0.14), 0, Transform3D(Basis.IDENTITY, Vector3(0.12, 0.62, 0)))
	return st.commit()


## Źdźbło trawy: trzy wąskie listki (kępka) zamiast jednego stożka.
func _grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	for i in 3:
		var a := i * 2.1
		var tilt := 0.0 if i == 0 else 0.28
		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, tilt) * Basis.from_scale(Vector3(1, 1.0 - i * 0.12, 0.45))
		st.append_from(Geo.cone(0.22, 1.0, 3), 0, Transform3D(b, b * Vector3(0, 0.5, 0) + Vector3(sin(a) * 0.12, 0, cos(a) * 0.12)))
	return st.commit()


func reset(_state: Dictionary) -> void:
	_weather.set("_first", true)
	_root.queue_free()
	buildings.clear()
	beasts.clear()
	cans.clear()
	bed_hits.clear()
	meadow_hits.clear()
	_bed_sig = ""
	_meadow_sig = ""
	_bale_sig = ""
	_frame_sig = ""
	_build_root()


## Pozycja obiektu w świecie (strzałki samouczka, „pokaż”, ikony uwagi).
func world_pos(what: String) -> Variant:
	var w := what
	if w.begins_with("bed:"):
		w = w.substr(4)
	if bed_hits.has(w):
		var h: Node3D = bed_hits[w]
		return h.position + Vector3(0, 1, 0)
	if buildings.has(w):
		var r: Dictionary = buildings[w]
		var o: Node3D = r.object
		return o.position + Vector3(0, float(r.height) * 0.6, 0)
	if beasts.has(w):
		var a: Dictionary = beasts[w]
		var m: Node3D = a.model
		if m.visible:
			return m.position + Vector3(0, 1.5, 0)
	if w == "agromax" and _billboard != null:
		return _billboard.position + Vector3(0, 4.0, 0)
	if w == "agromaxStore" and _store != null:
		return _store.position + Vector3(0, 5.0, 0)
	if w == "monument" and _monument != null:
		return _monument.position + Vector3(0, 3.5, 0)
	if w == "town":
		return Vector3(_town_sign.position.x, 3.0, _town_sign.position.z)
	return null


# =====================================================================================
# synchronizacja ze stanem (co chwilę – sama sprawdza, czy coś się zmieniło)
# =====================================================================================
func sync(state: Dictionary) -> void:
	_sync_buildings(state)
	_sync_beds(state)
	_sync_meadows(state)
	_sync_beasts(state)
	_sync_machines(state)
	_sync_billboard(state)


func on_event(e: Dictionary, state: Dictionary) -> void:
	if e.get("type") == "fieldWorkDone":
		sync(state)
		var bed: Variant = e.get("bedId")
		if bed != null and e.get("farmId") == view.player_id and (e.get("action") == "harvest" or e.get("action") == "sow"):
			var p: Variant = world_pos(str(bed))
			if p != null:
				view.fx("burst", [p, Pal.c("straw") if e.action == "harvest" else Pal.c("soilLight"), 14])


static func _hash(s: String) -> int:
	var h := 2166136261
	for i in s.length():
		h = J.imul(h ^ s.unicode_at(i), 16777619)
	return h & 0xffffffff


## Punkt lokalny budynku → świat (zgodnie z obrotem z symulacji).
static func _to_world(b: Dictionary, lx: float, lz: float) -> Vector3:
	var d: Array = Land.rotate_point(lx, lz, b.rot)
	var x: float = float(b.x) + float(d[0])
	var z: float = float(b.z) + float(d[1])
	return Vector3(x, ViewLayout.height_at(x, z), z)


# ---------- budynki ----------

func _hive_supers(farm: Dictionary, building_id: String) -> int:
	for h in farm.get("hives", []):
		if h.get("buildingId") == building_id:
			var s: float = float(h.get("strength", 0.0))
			return 3 if s >= 0.8 else (2 if s >= 0.5 else 1)
	return 1


func _sync_buildings(state: Dictionary) -> void:
	var seen := {}
	for farm in state.farms:
		for b in farm.get("buildings", []):
			var id: String = str(b.id)
			seen[id] = true
			# ul: im silniejsza rodzina, tym więcej nadstawek (korpusów) – widać to z daleka
			var supers := _hive_supers(farm, id) if b.type == "hive" else 0
			var key := "%s|%s|%s|%s|%d" % [b.level, b.x, b.z, b.rot, supers]
			var cur: Variant = buildings.get(id)
			if cur != null and cur.key == key:
				continue
			if cur != null:
				(cur.group as Node3D).queue_free()
			var ref := _build_building(farm, b, farm.get("ownerType") == "player", supers)
			ref["key"] = key
			if cur != null:
				view.fx("sparkle", [(ref.object as Node3D).position + Vector3(0, float(ref.height), 0), 24, Color("#fff2c0")])
			buildings[id] = ref
	for id in buildings.keys():
		if not seen.has(id):
			(buildings[id].group as Node3D).queue_free()
			buildings.erase(id)


## Model budynku: opcje zależne od typu (kolor ula z id, zagroda dla świnki bez płotu – płot rysuje wybieg).
func _create_building_model(b: Dictionary, supers: int) -> Node3D:
	var body := FarmModels.body_of(str(b.type), float(b.level))
	if not Models.has(str(b.type)):
		# nieznany typ (np. z nowszych danych albo model jeszcze nieprzeniesiony) – proste pudełko zamiast błędu
		var g := Node3D.new()
		Parts.box(g, body.w, body.h, body.d, Pal.P.woodLight, 0, float(body.h) / 2.0, 0)
		var roof := Parts.gable_roof(body.w, body.d, float(body.d) * 0.3, 0xb5543d, {"overhang": 0.2, "thickness": 0.12})
		roof.position.y = body.h
		g.add_child(roof)
		g.set_meta("size", {"w": body.w, "d": body.d, "h": float(body.h) + float(body.d) * 0.3})
		return g
	var opts := {"level": b.level, "seed": _hash(str(b.id))}
	if b.type == "pigPen":
		opts["pen"] = false
	if b.type == "hive":
		opts["level"] = supers
	return Models.create(str(b.type), opts)


func _build_building(farm: Dictionary, b: Dictionary, is_player: bool, supers: int) -> Dictionary:
	var group := Node3D.new()
	_root.add_child(group)
	var object := _create_building_model(b, supers)
	object.position = ViewLayout.ground(b.x, b.z)
	object.rotation.y = float(b.rot) * PI / 2.0
	group.add_child(object)
	MeshKit.merge_static(object)
	var body := FarmModels.body_of(str(b.type), float(b.level))
	var size: Dictionary = object.get_meta("size", body)
	var height: float = float(size.get("h", body.get("h", 4.0)))
	var ref := {"group": group, "object": object, "height": height, "type": b.type, "farmId": farm.id, "isPlayer": is_player,
		"building": b, "door": _to_world(b, 0.0, float(body.d) / 2.0 + 0.9)}
	var pick := {"type": "building", "id": b.id, "farmId": farm.id, "kind": b.type}
	var w: float = float(size.get("w", body.w))
	var d: float = float(size.get("d", body.d))
	if b.type == "greenhouse":
		_greenhouse_picks(object, body, pick)
	else:
		view.add_pick(object, pick, AABB(Vector3(-w / 2.0, 0, -d / 2.0), Vector3(w, height, d)))
	# etap 5: wylotki uli (stąd latają pszczoły), towary na stoisku
	var ent: Variant = object.get_meta("entrances") if object.has_meta("entrances") else null
	if ent == null and object.has_meta("entrance"):
		ent = [object.get_meta("entrance")]
	if ent is Array:
		var out: Array = []
		for v in ent:
			if v is Vector3:
				out.append(object.transform * (v as Vector3))
		ref["entrances"] = out
	if object.has_meta("goods"):
		ref["goods"] = object.get_meta("goods")
	var def: Variant = data.buildings.get(b.type)
	if object.has_meta("chimney"):
		ref["chimney"] = object.transform * (object.get_meta("chimney") as Vector3)
		ref["smokeT"] = 0.0
	if SHEDS.has(b.type):
		_build_shed(ref, b, object, body, def, is_player)
	# plakietki (tylko gracz, budynki ze zwierzętami – też klatki królików): puste koryto, brak wody, brudno
	if is_player and def is Dictionary and def.get("species") != null:
		var badges := {}
		for kind in ["feed", "water", "dirt"]:
			badges[kind] = _make_badge(kind)
			group.add_child(badges[kind])
		ref["badges"] = badges
		ref["top"] = object.position + Vector3(0, height + 1.2, 0)
	return ref


## Szklarnia: folia nie łapie kliknięć (żeby grządki pod nią dało się wybrać),
## a budynek wybiera się klikając w szczyty (drzwi) albo w przejście między grządkami.
func _greenhouse_picks(object: Node3D, body: Dictionary, pick: Dictionary) -> void:
	var bw: float = body.w
	var bh: float = body.h
	var bd: float = body.d
	var boxes := [[bw, bh, 0.7, 0.0, bh / 2.0, bd / 2.0 - 0.35], [bw, bh, 0.7, 0.0, bh / 2.0, -bd / 2.0 + 0.35], [bw, 0.4, 1.6, 0.0, 0.2, 0.0]]
	for bx in boxes:
		var hit := Node3D.new()
		hit.position = Vector3(bx[3], bx[4], bx[5])
		object.add_child(hit)
		view.add_pick(hit, pick, AABB(Vector3(-bx[0] / 2.0, -bx[1] / 2.0, -bx[2] / 2.0), Vector3(bx[0], bx[1], bx[2])))


## Wybieg obory/chlewika: płot, brama (otwiera się, gdy zwierzęta przechodzą), latarnia, koryto, balia, błotko, obornik.
## Te same punkty, po których chodzą zwierzęta w symulacji (godot/sim/nav/sites.gd).
func _build_shed(ref: Dictionary, b: Dictionary, object: Node3D, body: Dictionary, def: Variant, is_player: bool) -> void:
	var group: Node3D = ref.group
	var site: Dictionary = NavSites.shed_site(data, b)
	var pen: Array = site.penLocal
	ref["pen"] = pen
	ref["site"] = site
	var pig: bool = def is Dictionary and def.get("species") == "pig"
	var fence_h := 0.8 if pig else 1.1
	var fences := Node3D.new()
	for seg in site.fence.call():
		var f := Fence.make([[seg[0].x, seg[0].z], [seg[1].x, seg[1].z]], {"spacing": 1.6, "height": fence_h})
		fences.add_child(f)
	group.add_child(fences)
	MeshKit.merge_static(fences)
	# skrzydło bramy – otwiera się, gdy zwierzęta przechodzą
	var gw: float = site.gateWidth
	var pivot := Node3D.new()
	pivot.position = _to_world(b, -gw / 2.0, pen[3])
	pivot.rotation.y = float(b.rot) * PI / 2.0
	for y in [fence_h * 0.4, fence_h * 0.82]:
		Parts.box(pivot, gw - 0.1, 0.09, 0.06, Pal.P.woodLight, (gw - 0.1) / 2.0, y, 0)
	var brace := Parts.box(pivot, Vector2(gw, fence_h * 0.42).length() - 0.1, 0.07, 0.05, Pal.P.woodLight, (gw - 0.1) / 2.0, fence_h * 0.61, 0)
	brace.rotation.z = atan2(fence_h * 0.42, gw)
	Parts.box(pivot, 0.12, fence_h + 0.1, 0.12, Pal.P.wood, gw - 0.05, (fence_h + 0.1) / 2.0, 0)
	group.add_child(pivot)
	ref["gateLeaf"] = pivot
	ref["gateOpen"] = 0.0
	# latarnia nad drzwiami – świeci wieczorem, gdy zwierzęta są w środku
	var sbody: Dictionary = site.body
	var lamp_mat := Mat.plain(0xffd27a, {"emission": Pal.col(0xffc25a), "energy": 2.6})
	var lp := _to_world(b, float(sbody.w) * 0.18, float(sbody.d) / 2.0 + 0.12)
	var lamp := Node3D.new()
	lamp.position = Vector3(lp.x, object.position.y + minf(float(sbody.h) * 0.8, 2.1), lp.z)
	lamp.rotation.y = object.rotation.y
	Parts.box(lamp, 0.28, 0.34, 0.2, 0xffd27a, 0, 0, 0, lamp_mat)
	Parts.box(lamp, 0.36, 0.06, 0.28, 0x4a4550, 0, 0.2, 0)
	if is_player:
		var light := OmniLight3D.new()
		light.light_color = Pal.col(0xffb85a)
		light.omni_range = 6.0
		light.light_energy = 1.1
		light.shadow_enabled = false
		light.position = Vector3(0, -0.1, 0.5)
		lamp.add_child(light)
	lamp.visible = false
	group.add_child(lamp)
	ref["lamp"] = lamp
	ref["roofTop"] = object.position + Vector3(0, float(sbody.h) + 0.9, 0)
	# koryto (z paszą) i poidło przy ścianie, na wybiegu
	var local := Node3D.new()
	local.position = object.position
	local.rotation.y = object.rotation.y
	group.add_child(local)
	var trough := Parts.group(local, float(pen[0]) + 1.4, 0, float(pen[1]) + 0.7)
	var tw := minf(3.0, (float(pen[2]) - float(pen[0])) * 0.35)
	for p in [[tw, 0.1, 0.6, 0, 0.1, 0], [tw, 0.35, 0.08, 0, 0.25, 0.27], [tw, 0.35, 0.08, 0, 0.25, -0.27], [0.08, 0.35, 0.6, tw / 2.0, 0.25, 0], [0.08, 0.35, 0.6, -tw / 2.0, 0.25, 0]]:
		Parts.box(trough, p[0], p[1], p[2], Pal.P.woodDark, p[3], p[4], p[5])
	var fill_c: int = Pal.P.feed if pig else Pal.P.straw
	var fill := Parts.mesh(trough, Shapes.box_base(tw - 0.1, 0.25, 0.44), fill_c, 0, 0.14, 0, Mat.plain(fill_c))
	fill.set_meta("keep", true)
	var tub := Parts.group(local, float(pen[2]) - 1.2, 0, float(pen[1]) + 0.8)
	if float(pen[2]) - float(pen[0]) < 5.0:
		tub.scale = Vector3.ONE * 0.7
	Parts.cyl(tub, 0.45, 0.4, 0.45, 0x8a8f96, 0, 0.22, 0, 10)
	Parts.cyl(tub, 0.47, 0.47, 0.05, 0x6a6f76, 0, 0.44, 0, 10)
	# woda na wierzchu balii (im mniej wody, tym mniejsze lustro)
	var water := Parts.mesh(tub, Shapes.disc(0.42, 10), 0x6fc3d8, 0, 0.475, 0, Mat.plain(0x6fc3d8, {"specular": 0.7, "roughness": 0.15}))
	ref["fill"] = fill
	ref["water"] = water
	# błotko dla świń / kupka obornika za budynkiem
	if pig:
		var pw := float(pen[2]) - float(pen[0])
		var pd := float(pen[3]) - float(pen[1])
		# mała zagroda dla świnki: mniejsza kałuża przy płocie z dala od koryta i balii
		var small := pw < 5.0
		var sx := pw * 0.2 if small else minf(2.4, pw * 0.3)
		var sz := pd * 0.17 if small else minf(1.6, pd * 0.3)
		var mx := (float(pen[0]) + float(pen[2])) / 2.0 + (0.9 if small else 1.0)
		var mz := float(pen[3]) - 0.35 - sz if small else (float(pen[1]) + float(pen[3])) / 2.0 + 0.6
		var mud := Parts.mesh(local, Shapes.disc(1.0, 12), 0x7a5238, mx, 0.06, mz, Mat.plain(0x7a5238, {"specular": 0.45, "roughness": 0.35}))
		mud.scale = Vector3(sx, 1, sz)
		mud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ref["mud"] = _to_world(b, mx, mz)
	var heap := Parts.mesh(local, Shapes.cone_base(1.0, 0.8, 7), 0x6a4a30, float(body.w) / 2.0 - 1.0, 0, -float(body.d) / 2.0 - 0.9)
	ref["heap"] = heap
	MeshKit.merge_static(trough, true)


## Plakietka nad budynkiem (dymek z napisem): feed – puste koryto, water – brak wody, dirt – brudno.
func _make_badge(kind: String) -> Label3D:
	var look: Array = {"feed": ["#ffe9c8", "#c0573f", "Pusto!"], "water": ["#dff2ff", "#3a8ac0", "Woda!"], "dirt": ["#f3e6d2", "#8a5a2a", "Brudno!"]}[kind]
	var l := Label3D.new()
	l.text = look[2]
	l.font = UITheme.font("extrabold")
	l.font_size = 56
	l.pixel_size = 0.012
	l.modulate = Color(look[1])
	l.outline_modulate = Color(look[0])
	l.outline_size = 26
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.render_priority = 10
	l.outline_render_priority = 9
	l.shaded = false
	l.visible = false
	return l


# ---------- zagony i grządki ----------

## Bok kwadratu ziemi: zagon 8×8 (z miedzą) albo grządka 2×2 (etap 5, crops.json → garden.size).
func _bed_size(b: Dictionary) -> float:
	if b.get("garden", false):
		return float(data.crops.get("garden", {}).get("size", 2.0))
	return BED_INNER


## Rośliny danego wyglądu z plants.gd (rzodkiewka, marchew, rzepak…) – tworzone przy pierwszym użyciu.
func _plant_batch(visual: String) -> RefCounted:
	if not _plants.has(visual):
		_plants[visual] = Batch.new(_root, Plants.mesh(visual), _plant_mat)
	return _plants[visual]


func _sync_beds(state: Dictionary) -> void:
	var parts := PackedStringArray()
	for farm in state.farms:
		for b in farm.get("beds", []):
			parts.append("%s@%s,%s:%s:%s:%d:%d:%d:%d:%d" % [b.id, b.x, b.z, b.get("soil"), b.get("crop"), roundi(float(b.get("growth", 0)) * 40.0), roundi(float(b.get("weeds", 0)) * 10.0),
				roundi(float(b.get("damage", 0)) * 10.0), roundi(float(b.get("overripe", 0)) * 5.0), roundi(float(b.get("moisture", 0)) * 6.0)])
	var sig := "|".join(parts)
	if sig == _bed_sig:
		return
	_bed_sig = sig
	var crops: Dictionary = data.crops.crops
	for batch in _crops.values():
		batch.begin()
	for batch in _plants.values():
		batch.begin()
	_pumpkins.begin()
	_weeds.begin()
	var seen := {}
	var frames := PackedStringArray()
	var soil := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray()}
	for farm in state.farms:
		for b in farm.get("beds", []):
			var id: String = str(b.id)
			seen[id] = true
			var garden: bool = b.get("garden", false)
			var S := _bed_size(b)
			var lift := GARDEN_LIFT if garden and not b.get("patch", false) else 0.0
			var bx: float = b.x
			var bz: float = b.z
			var y := ViewLayout.height_at(bx, bz)
			var soil_kind := str(b.get("soil", "plowed"))
			var col := Pal.col(SOIL.get(soil_kind, SOIL.plowed))
			var moist: float = float(b.get("moisture", 0.0))
			# mokra ziemia ciemniejsza (na grządkach widać to wyraźniej – podlewanie konewką)
			if soil_kind != "grass" and soil_kind != "stubble":
				var k := (1.14 - moist * 0.42) if garden else (1.08 - moist * 0.22)
				col = Color(col.r * k, col.g * k, col.b * k)
			_bed_soil(soil, b, col, S, lift)
			if garden and not b.get("patch", false):
				frames.append("%s:%s:%s" % [id, bx, bz])
			if not bed_hits.has(id):
				var hit := Node3D.new()
				hit.position = Vector3(bx, y + 0.25, bz)
				_root.add_child(hit)
				var hs := S + (0.2 if garden else 0.0)
				view.add_pick(hit, {"type": "bed", "id": b.id, "farmId": farm.id, "plotId": b.get("plotId")}, AABB(Vector3(-hs / 2.0, -0.25, -hs / 2.0), Vector3(hs, 0.5, hs)))
				bed_hits[id] = hit
			var rnd := VRand.new(_hash(id))
			var half := S / 2.0 - (0.15 if garden else 0.3)
			# chwasty
			var n_weeds := roundi(float(b.get("weeds", 0.0)) * (12.0 if garden else 14.0))
			var ws := 0.4 if garden else 1.0
			var wcol := Pal.col(0x7a9a3a if garden else 0x5f9a4a)
			for i in n_weeds:
				var s := rnd.range_f(0.7, 1.4) * ws
				var wx := bx + rnd.range_f(-half, half)
				var wz := bz + rnd.range_f(-half, half)
				_weeds.add(wx, ViewLayout.height_at(wx, wz) + 0.1 + lift, wz, rnd.next() * 6.0, s, s, s, wcol)
			var crop: Variant = b.get("crop")
			if crop == null or str(crop) == "":
				continue
			var def: Dictionary = crops.get(crop, {})
			var g := clampf(float(b.get("growth", 0.0)), 0.0, 1.0)
			var grow := 0.12 + 0.88 * VRand.smoothstep(0.0, 1.0, g)
			var visual := str(def.get("visual", "grain"))
			var damage: float = float(b.get("damage", 0.0))
			var overripe: float = float(b.get("overripe", 0.0))
			if Plants.VISUALS.has(visual):
				_add_plants(b, def, visual, garden, S, lift, g, grow, damage, overripe, rnd)
				continue
			var vis: Dictionary = VISUALS.get(visual, VISUALS.grain)
			var batch: RefCounted = _crops.get(visual, _crops.grain)
			var ripe := VRand.smoothstep(0.5, 1.0, g) if vis.color == "ripen" else 0.35 + 0.65 * VRand.smoothstep(0.0, 0.6, g)
			# dynia: liście zostają zielone (pomarańczowe są tylko owoce)
			var tmp := Color("#6f9a48") if visual == "pumpkin" else Color(str(def.get("color", "#e8c860")))
			# na grządce 2×2 mniej roślin i niższe (np. zagonek ziemniaków dla świnki)
			var n: int = maxi(2, roundi(float(vis.grid) * S / BED_INNER)) if garden else int(vis.grid)
			var hk := 0.7 if garden else 1.0
			var inner := S - (0.2 if garden else 0.6)
			var step := inner / n
			for i in n:
				for j in n:
					var jx := rnd.range_f(-0.18, 0.18) * step
					var jz := rnd.range_f(-0.18, 0.18) * step
					var px := bx - inner / 2.0 + step * (i + 0.5) + jx
					var pz := bz - inner / 2.0 + step * (j + 0.5) + jz
					var broken := rnd.next() < damage
					var v := rnd.range_f(0.85, 1.12)
					var c := YOUNG.lerp(tmp, ripe)
					if overripe > 0.0:
						c = c.lerp(OVERRIPE, minf(0.8, overripe * 1.5))
					if broken:
						c = c.lerp(BROKEN, 0.6)
					var w := float(vis.w) * grow * v * step * 0.8
					var h := float(vis.h) * hk * grow * v * (0.35 if broken else 1.0)
					var gy := ViewLayout.height_at(px, pz) + 0.12 + lift
					batch.add(px, gy, pz, rnd.next() * 6.0, w, h, w, c)
					# dynie: owoce między liśćmi, gdy dojrzewają
					if visual == "pumpkin" and g > 0.5 and (i + j) % 2 == 0 and not broken:
						var s := (0.3 + 0.9 * VRand.smoothstep(0.5, 1.0, g)) * (0.8 if garden else 1.0)
						var pc := Color(str(def.get("color", "#e08a2e"))).lerp(YOUNG, 1.0 - VRand.smoothstep(0.6, 1.0, g))
						_pumpkins.add(px + 0.3 * hk, gy, pz - 0.3 * hk, rnd.next() * 6.0, s, s, s, pc)
	if _soil != null:
		_soil.queue_free()
		_soil = null
	if not (soil.v as PackedVector3Array).is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = soil.v
		arrays[Mesh.ARRAY_NORMAL] = soil.n
		arrays[Mesh.ARRAY_COLOR] = soil.c
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_soil = MeshInstance3D.new()
		_soil.mesh = am
		_soil.material_override = _soil_mat
		_soil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(_soil)
	for batch in _crops.values():
		batch.end()
	for batch in _plants.values():
		batch.end()
	_pumpkins.end()
	_weeds.end()
	for id in bed_hits.keys():
		if not seen.has(id):
			(bed_hits[id] as Node3D).queue_free()
			bed_hits.erase(id)
	_sync_garden_frames(state, "|".join(frames))


## Rośliny etapu 5 (ogródek, rzepak, gryka): bryła z plants.gd, wielkość w metrach.
func _add_plants(b: Dictionary, def: Dictionary, visual: String, garden: bool, S: float, lift: float, g: float, grow: float, damage: float, overripe: float, rnd: VRand) -> void:
	var plant: Dictionary = Plants.VISUALS[visual]
	var n: int = int(plant.grid) if garden else mini(14, roundi(float(plant.grid) * S / 2.0))
	var step := (S - (0.2 if garden else 0.5)) / n
	var pw := maxf(float(plant.w), 0.0 if garden else step * 0.85)
	var batch: RefCounted = _plant_batch(visual)
	var tmp := Color(str(def.get("color", plant.color)))
	var ripe := 0.35 + 0.65 * VRand.smoothstep(0.0, 0.6, g)
	var berries := visual == "strawberry" and g > 0.7
	var bx: float = b.x
	var bz: float = b.z
	var edge := 0.1 if garden else 0.25
	for i in n:
		for j in n:
			var px := bx - S / 2.0 + edge + step * (i + 0.5) + rnd.range_f(-0.12, 0.12) * step
			var pz := bz - S / 2.0 + edge + step * (j + 0.5) + rnd.range_f(-0.12, 0.12) * step
			var broken := rnd.next() < damage
			var v := rnd.range_f(0.85, 1.12)
			var c := YOUNG.lerp(tmp, ripe)
			if overripe > 0.0:
				c = c.lerp(OVERRIPE, minf(0.8, overripe * 1.5))
			if broken:
				c = c.lerp(BROKEN, 0.6)
			var w := pw * grow * v
			var h := float(plant.h) * grow * v * (0.4 if broken else 1.0)
			var gy := ViewLayout.height_at(px, pz) + 0.1 + lift
			batch.add(px, gy, pz, rnd.next() * 6.0, w, h, w, c)
			# truskawki: czerwone owoce między liśćmi
			if berries and not broken:
				var bc := Pal.col(0xd8333a).lerp(Pal.col(0xf2f0d0), 1.0 - VRand.smoothstep(0.7, 0.95, g))
				for k in 3:
					var a := rnd.next() * 6.28
					_pumpkins.add(px + cos(a) * w * 0.4, gy, pz + sin(a) * w * 0.4, a, 0.11, 0.13, 0.11, bc)


## Ziemia jednego zagonu: siatka 12×12 dopasowana do terenu. Zaorany / obsiany zagon ma bruzdy (fala wzdłuż Z),
## ściernisko i darń są płaskie. Brzeg lekko wpuszczony w ziemię, żeby nie było szpar.
func _bed_soil(out: Dictionary, b: Dictionary, color: Color, size: float, lift: float) -> void:
	var n := 4 if size < 4.0 else 12
	var soil_kind := str(b.get("soil", ""))
	var ridged := soil_kind == "plowed" or soil_kind == "sown"
	var rows := 2.0 if size < 4.0 else 12.0
	var bx: float = b.x
	var bz: float = b.z
	var pts: Array = []
	var cols: Array = []
	for j in n + 1:
		for i in n + 1:
			var lx := -size / 2.0 + size * i / n
			var lz := -size / 2.0 + size * j / n
			var edge := i == 0 or j == 0 or i == n or j == n
			var wave := (sin((lz / size) * PI * rows) * 0.5 + 0.5) if ridged else 0.5
			var x := bx + lx
			var z := bz + lz
			var top := lift + wave * (0.04 if ridged else 0.0) if lift > 0.0 else 0.1 + wave * ((0.05 if size < 4.0 else 0.12) if ridged else 0.0)
			pts.append(Vector3(x, ViewLayout.height_at(x, z) + (0.02 if edge and lift == 0.0 else top), z))
			var k := 0.86 + wave * 0.2 if ridged else 1.0
			cols.append(Color(color.r * k, color.g * k, color.b * k))
	var v: PackedVector3Array = out.v
	var nn: PackedVector3Array = out.n
	var cc: PackedColorArray = out.c
	for j in n:
		for i in n:
			var i00 := j * (n + 1) + i
			var i10 := i00 + 1
			var i01 := i00 + n + 1
			var i11 := i01 + 1
			for tri in [[i00, i01, i10], [i10, i01, i11]]:
				var a: Vector3 = pts[tri[0]]
				var bb: Vector3 = pts[tri[1]]
				var c: Vector3 = pts[tri[2]]
				var nrm := (bb - a).cross(c - a).normalized()
				# Godot: przód zgodnie ze wskazówkami – kolejność a, c, b
				for k in [tri[0], tri[2], tri[1]]:
					v.append(pts[k])
					nn.append(nrm)
					cc.append(cols[k])
	out.v = v
	out.n = nn
	out.c = cc


## Ramy z desek wokół grządek (jedna scalona bryła na całą wieś, przebudowa tylko gdy zmieni się układ grządek).
func _sync_garden_frames(state: Dictionary, sig: String) -> void:
	if sig == _frame_sig:
		return
	_frame_sig = sig
	if _frames != null:
		_frames.queue_free()
		_frames = null
	if sig == "":
		return
	var root := Node3D.new()
	for farm in state.farms:
		for b in farm.get("beds", []):
			if not b.get("garden", false) or b.get("patch", false):
				continue
			var size := _bed_size(b)
			var f: Node3D
			if Models.has("gardenBed"):
				f = Models.create("gardenBed", {"size": size, "height": GARDEN_LIFT + 0.07})
			else:
				f = _garden_frame(size, GARDEN_LIFT + 0.07)
			f.position = ViewLayout.ground(b.x, b.z, -0.02)
			root.add_child(f)
	MeshKit.merge_static(root)
	_frames = root
	_root.add_child(root)


## Zapasowa rama grządki (gdy model gardenBed z etapu 5 jeszcze nie istnieje).
func _garden_frame(size: float, height: float) -> Node3D:
	var g := Node3D.new()
	var t := 0.1
	for s in [-1.0, 1.0]:
		Parts.box(g, size + t * 2.0, height, t, Pal.P.plank, 0, height / 2.0, s * (size / 2.0 + t / 2.0))
		Parts.box(g, t, height, size, Pal.P.plank, s * (size / 2.0 + t / 2.0), height / 2.0, 0)
	return g


# ---------- łąki (trawa rośnie, po koszeniu niska) i siano przy stodole ----------

func _sync_meadows(state: Dictionary) -> void:
	var parts := PackedStringArray()
	for farm in state.farms:
		for m in farm.get("meadows", []):
			parts.append("%s:%s:%d" % [farm.id, m.plotId, roundi(float(m.get("grass", 0.0)) * 12.0)])
		# trawa i siano omijają budynki i zagony – także przestawione
		for o in farm.get("beds", []) + farm.get("buildings", []) + farm.get("coops", []):
			parts.append("%s,%s,%s" % [o.x, o.z, o.get("rot", 0)])
	var sig := "|".join(parts)
	if sig != _meadow_sig:
		_meadow_sig = sig
		_grass.begin()
		_flowers.begin()
		var seen := {}
		var plots := ViewLayout.plots()
		var dry := Pal.col(0xc9c070)
		for farm in state.farms:
			for m in farm.get("meadows", []):
				var key := "%s:%s" % [farm.id, m.plotId]
				seen[key] = true
				var plot: Variant = plots.get(m.plotId)
				if plot == null:
					continue
				var r: Array = plot.rect
				var x0: float = r[0]
				var z0: float = r[1]
				var x1: float = r[2]
				var z1: float = r[3]
				var busy := _occupied(state, str(m.plotId))
				var rnd := VRand.new(_hash(key))
				var grass_v: float = float(m.get("grass", 0.0))
				var h := 0.12 + 0.75 * grass_v
				var x := x0 + 1.0
				while x < x1 - 0.8:
					var z := z0 + 1.0
					while z < z1 - 0.8:
						var px := x + rnd.range_f(-0.5, 0.5)
						var pz := z + rnd.range_f(-0.5, 0.5)
						var s := rnd.range_f(0.7, 1.3)
						var c := rnd.next()
						z += 1.5
						var hit := false
						for rr in busy:
							if px > rr[0] - 0.6 and px < rr[2] + 0.6 and pz > rr[1] - 0.6 and pz < rr[3] + 0.6:
								hit = true
								break
						if hit:
							continue
						var col := Pal.c("grass", int(floor(c * 5.0)))
						if grass_v < 0.3:
							col = col.lerp(dry, 0.4)
						_grass.add(px, ViewLayout.height_at(px, pz), pz, c * 6.0, s, h * s, s, col)
						# kwiatki na wysokiej trawie (lepiej niż w JS – łąka „żyje”)
						if grass_v > 0.6 and rnd.next() < 0.12:
							var fc := Pal.c("flower", int(floor(rnd.next() * 6.0)))
							_flowers.add(px + 0.3, ViewLayout.height_at(px, pz) + h * s * 0.7, pz, 0.0, 0.35, 0.3, 0.35, fc)
					x += 1.5
				if not meadow_hits.has(key):
					var hitn := Node3D.new()
					var cx := (x0 + x1) / 2.0
					var cz := (z0 + z1) / 2.0
					hitn.position = Vector3(cx, ViewLayout.height_at(cx, cz) + 0.1, cz)
					_root.add_child(hitn)
					view.add_pick(hitn, {"type": "meadow", "plotId": m.plotId, "farmId": farm.id}, AABB(Vector3(-(x1 - x0) / 2.0, -0.6, -(z1 - z0) / 2.0), Vector3(x1 - x0, 1.0, z1 - z0)), 3)
					meadow_hits[key] = hitn
		_grass.end()
		_flowers.end()
		for key in meadow_hits.keys():
			if not seen.has(key):
				(meadow_hits[key] as Node3D).queue_free()
				meadow_hits.erase(key)
	# kostki siana przed stodołą (ile – zależy od zapasu)
	var bparts := PackedStringArray()
	for farm in state.farms:
		var barn := _find_building(farm, "barn")
		if not barn.is_empty():
			bparts.append("%s:%s:%d" % [barn.id, barn.level, mini(12, int(floor(float(farm.get("inventory", {}).get("hay", 0.0)) / 15.0)))])
	var bsig := "|".join(bparts)
	if bsig != _bale_sig:
		_bale_sig = bsig
		_bales.begin()
		for farm in state.farms:
			var barn := _find_building(farm, "barn")
			if barn.is_empty():
				continue
			var n := mini(12, int(floor(float(farm.get("inventory", {}).get("hay", 0.0)) / 15.0)))
			var body := FarmModels.body_of("barn", float(barn.level))
			for i in n:
				var layer := floori(i / 4.0)
				var k := i % 4
				var p := _to_world(barn, float(body.w) / 2.0 - 0.8 - (k % 2) * 0.95 - layer * 0.3, float(body.d) / 2.0 + 0.6 + floori(k / 2.0) * 0.55)
				_bales.add(p.x, p.y + layer * 0.45, p.z, float(barn.rot) * PI / 2.0, 1, 1, 1, Color.WHITE)
		_bales.end()


func _find_building(farm: Dictionary, type: String) -> Dictionary:
	for b in farm.get("buildings", []):
		if b.type == type:
			return b
	return {}


func _occupied(state: Dictionary, plot_id: String) -> Array:
	var out: Array = []
	for f in state.farms:
		for c in f.get("coops", []):
			if c.get("plotId") == plot_id:
				out.append(Land.coop_footprint(data, c.level, c.x, c.z, c.rot))
		for b in f.get("buildings", []):
			if b.get("plotId") == plot_id:
				out.append(Land.kind_footprint(data, b.type, b.level, b.x, b.z, b.rot))
		for b in f.get("beds", []):
			if b.get("plotId") != plot_id:
				continue
			var h := _bed_size(b) / 2.0 + 0.1 if b.get("garden", false) else 4.0
			out.append([float(b.x) - h, float(b.z) - h, float(b.x) + h, float(b.z) + h])
	return out


# ---------- krowy i świnie ----------

func _sync_beasts(state: Dictionary) -> void:
	var seen := {}
	for farm in state.farms:
		for a in farm.get("livestock", []):
			# króliki rysuje warstwa gałęzi (przy klatkach); tu tylko krowy i świnie
			if a.species != "cow" and a.species != "pig":
				continue
			var id: String = str(a.id)
			seen[id] = true
			var key := "%s|%s" % [a.get("role"), a.get("breed")]
			var cur: Variant = beasts.get(id)
			if cur != null and cur.key == key:
				continue
			var model: Node3D
			var aabb: AABB
			if a.species == "cow":
				model = Models.create("cow", {"breed": a.get("breed", "holstein"), "calf": a.get("role") == "calf", "bull": a.get("role") == "bull"})
				var sc: float = model.get_meta("scale", 1.0)
				aabb = AABB(Vector3(-0.5, 0, -1.0) * sc, Vector3(1.0, 1.6, 2.0) * sc)
			else:
				model = Models.create("pig", {"breed": a.get("breed", "whitePig"), "piglet": a.get("role") == "piglet"})
				aabb = AABB(Vector3(-0.42, 0, -0.75), Vector3(0.84, 0.85, 1.5))
			model.visible = false
			_root.add_child(model)
			view.add_pick(model, {"type": "beast", "id": a.id, "farmId": farm.id}, aabb, 1)
			var actor: Dictionary = cur if cur != null else {"pos": Vector3.ZERO, "heading": VRand.fx.next() * 6.0, "target": null, "timer": 0.0,
				"phase": VRand.fx.next() * 6.0, "lie": 0.0, "area": null, "tripKey": null, "route": null, "blendFrom": null,
				"hideStart": -1.0, "hideEnd": INF, "wantLie": false, "walkSpeed": 0.0, "mood": null, "moodT": 0.0}
			if cur != null:
				model.visible = (cur.model as Node3D).visible
				(cur.model as Node3D).queue_free()
			actor["key"] = key
			actor["model"] = model
			actor["parts"] = model.get_meta("parts") if model.has_meta("parts") else null
			actor["anim"] = model.get_meta("anim") if model.has_meta("anim") else null
			actor["species"] = a.species
			actor["farmId"] = farm.id
			beasts[id] = actor
	for id in beasts.keys():
		if not seen.has(id):
			(beasts[id].model as Node3D).queue_free()
			beasts.erase(id)


# ---------- bańki z mlekiem ----------

func _sync_machines(state: Dictionary) -> void:
	for farm in state.farms:
		var has_cows := not _find_building(farm, "cowshed").is_empty()
		var c: Variant = cans.get(farm.id)
		if has_cows and c == null:
			var plot: Dictionary = ViewLayout.plots().get(farm.plotId, {})
			if plot.is_empty() or not plot.has("gate"):
				continue
			var group := Models.create("milkCans")
			var gate: Dictionary = plot.gate
			var gx: float = float(gate.x) - float(gate.width) / 2.0 - 1.4
			var gz: float = float(gate.z) + (1.2 if float(gate.z) == float(plot.rect[1]) else -1.2)
			group.position = ViewLayout.ground(gx, gz)
			_root.add_child(group)
			view.add_pick(group, {"type": "milkCans", "farmId": farm.id}, AABB(Vector3(-0.8, 0, -0.45), Vector3(1.6, 1.4, 0.9)))
			cans[farm.id] = {"group": group, "cans": group.get_meta("cans", [])}
		elif not has_cows and c != null:
			(c.group as Node3D).queue_free()
			cans.erase(farm.id)


# =====================================================================================
# klatka
# =====================================================================================
func update(ctx: Dictionary) -> void:
	var dt: float = ctx.dt
	_time += dt
	var state: Dictionary = ctx.state
	var hour: float = ctx.hour
	var speed: float = ctx.speed
	var move_dt := dt * minf(4.0, speed)
	var night := hour < 6.0 or hour >= 20.5
	var season: Dictionary = ctx.season
	var winter: bool = season.get("id") == "winter"
	var cam_d: float = ctx.cam_distance
	var focus: Vector3 = ctx.focus
	var k := clampf(cam_d * 0.035, 0.35, 1.6)
	var bob := sin(_time * 2.5) * 0.12
	var far_r2 := pow(cam_d * 1.6 + 25.0, 2.0)

	# budynki: paśnik, woda, obornik, plakietki, latarnia, para zimą
	for farm in state.farms:
		for b in farm.get("buildings", []):
			var r: Variant = buildings.get(str(b.id))
			if r == null:
				continue
			if r.has("goods"):
				_update_stand_goods(r, farm)
			if r.has("chimney"):
				# warsztat (etap 7.1): dym leci, dopóki coś się robi
				r["smokeT"] = float(r.smokeT) - dt * clampf(speed, 0.0, 3.0)
				if r.smokeT <= 0.0 and (r.chimney as Vector3).distance_squared_to(focus) <= far_r2:
					r["smokeT"] = VRand.fx.range_f(0.7, 1.3)
					if Processing.slots_of(data, b).any(func(s: Dictionary) -> bool: return s.job != null and not Processing.is_ready(state, s)):
						view.fx("puff", [r.chimney])
			if r.has("badges"):
				_update_badges(r, farm, b, night, k, bob)
			if not r.has("pen"):
				continue
			var cap := 1.0
			var lv: Variant = NavSites.building_level(data, b)
			if lv is Dictionary and lv.has("troughCapacity"):
				cap = Livestock.trough_capacity(data, b)
				if cap <= 0.0:
					cap = 1.0
			var trough_v: float = float(b.get("trough", 0.0))
			var fill: Node3D = r.fill
			fill.visible = trough_v > 0.01
			fill.scale.y = clampf(trough_v / cap, 0.1, 1.0)
			var water_v: float = float(b.get("water", 1.0))
			var water: Node3D = r.water
			water.visible = water_v > 0.03
			water.scale = Vector3.ONE * (0.55 + 0.45 * clampf(water_v, 0.0, 1.0))
			var manure: float = float(b.get("manure", 0.0))
			var dirt: float = float(b.get("dirt", 0.0))
			var heap: Node3D = r.heap
			heap.visible = manure > 0.5 or dirt > 0.3
			heap.scale = Vector3.ONE * (0.5 + minf(1.0, manure / 20.0 + dirt * 0.5))
			# w środku są zwierzęta: wieczorem świeci latarnia nad drzwiami, zimą z okienek leci para
			var counts: Dictionary = Herd.herd_counts(farm, b.id)
			var inside: float = float(counts.get("inside", 0.0))
			var evening := hour >= 19.0 or hour < 6.5
			(r.lamp as Node3D).visible = inside > 0.0 and evening and hour < 23.5
			r["steamT"] = float(r.get("steamT", VRand.fx.range_f(0.0, 2.0))) - dt * clampf(speed, 1.0, 4.0)
			var roof_top: Vector3 = r.roofTop
			if winter and inside > 0.0 and r.steamT <= 0.0 and roof_top.distance_squared_to(focus) <= far_r2:
				r["steamT"] = VRand.fx.range_f(1.6, 3.2)
				view.fx("puff", [roof_top + Vector3(VRand.fx.range_f(-1.0, 1.0), 0, VRand.fx.range_f(-0.5, 0.5))])

	_update_beasts(ctx, move_dt, far_r2)

	# bańki z mlekiem
	for farm in state.farms:
		var c: Variant = cans.get(farm.id)
		if c == null:
			continue
		var milk: float = float(farm.get("inventory", {}).get("milk", 0.0))
		var list: Array = c.cans
		for i in list.size():
			(list[i] as Node3D).visible = milk > i * 15.0

	_weather.update_weather(ctx, view)


## Plakietki nad budynkiem ze zwierzętami gracza: puste koryto, brak wody, brudno.
func _update_badges(r: Dictionary, farm: Dictionary, b: Dictionary, night: bool, k: float, bob: float) -> void:
	var anyone := false
	for a in farm.get("livestock", []):
		if a.get("buildingId") == b.id:
			anyone = true
			break
	var show: Array = []
	var badges: Dictionary = r.badges
	if anyone and float(b.get("trough", 1.0)) <= 0.01 and not night:
		show.append(badges.feed)
	if anyone and float(b.get("water", 1.0)) <= 0.05:
		show.append(badges.water)
	if float(b.get("dirt", 0.0)) >= float(data.balance.coopCare.dirtyThreshold):
		show.append(badges.dirt)
	for s in badges.values():
		(s as Node3D).visible = show.has(s)
	var top: Vector3 = r.top
	for i in show.size():
		var s: Node3D = show[i]
		s.scale = Vector3.ONE * k
		s.position = top + Vector3((i - (show.size() - 1) / 2.0) * 1.9 * k, bob, 0)


## Stoisko przy drodze: na stole leży tylko to, co gracz wystawił (miód, owoce, gruszki, warzywa/jajka).
func _update_stand_goods(r: Dictionary, farm: Dictionary) -> void:
	var stand: Variant = farm.get("stand")
	var items: Dictionary = stand.get("items", {}) if stand is Dictionary else {}
	var honey := false
	var fruit := false
	var pear := false
	var veg := false
	for item in items:
		if not (float(items[item]) > 0.0):
			continue
		var it := str(item)
		if it.begins_with("honey") or it == "wax":
			honey = true
		elif it == "pear":
			pear = true
		elif it == "apple" or it == "plum" or it == "cherry":
			fruit = true
		else:
			veg = true
	var g: Variant = r.goods
	if not (g is Dictionary):
		return
	for pair in [["honey", honey], ["fruit", fruit], ["pear", pear], ["veg", veg]]:
		var n: Variant = g.get(pair[0])
		if n is Node3D:
			(n as Node3D).visible = pair[1]


## Zwierzęta: symulacja mówi, gdzie są (w środku / wybieg / łąka) i kiedy przechodzą (a.trip);
## widok idzie dokładnie tą samą trasą (drzwi → wybieg → brama → drogi), a na miejscu tylko się pasie.
func _update_beasts(ctx: Dictionary, move_dt: float, far_r2: float) -> void:
	var dt: float = ctx.dt
	var state: Dictionary = ctx.state
	var now_f: float = ctx.minute
	var focus: Vector3 = ctx.focus
	var by_id := {}
	for farm in state.farms:
		for a in farm.get("livestock", []):
			by_id[str(a.id)] = [a, farm]
	var gate_busy := {}
	var plots := ViewLayout.plots()
	for id in beasts:
		var actor: Dictionary = beasts[id]
		var model: Node3D = actor.model
		var rec: Variant = by_id.get(id)
		var a: Variant = rec[0] if rec != null else null
		var home: Variant = buildings.get(str(a.get("buildingId"))) if a != null else null
		if a == null or home == null or not home.has("site"):
			model.visible = false
			continue
		var farm: Dictionary = rec[1]
		var site: Dictionary = home.site
		var trip: Variant = a.get("trip")
		var pos: Vector3 = actor.pos
		var prev := pos
		var moving := false
		var on_route := false
		if trip is Dictionary and now_f >= float(trip.start):
			var tkey := "%s|%s|%s|%s" % [trip.start, trip.from, trip.to, trip.get("meadow")]
			if actor.tripKey != tkey:
				actor["tripKey"] = tkey
				actor["route"] = NavAnimals.animal_route(state, data, farm, a, trip.from, trip.to, trip.get("meadow"), trip.get("slot"))
				actor["blendFrom"] = pos if model.visible else null
				# w budynku (od miejsca w środku do drzwi) zwierzęcia nie widać
				var route: Variant = actor.route
				var pts: Array = route.pts if route != null else []
				var in_door := Vector2(pts[1].x - pts[0].x, pts[1].z - pts[0].z).length() if pts.size() > 1 else 0.0
				actor["hideStart"] = in_door if trip.from == "inside" else -1.0
				actor["hideEnd"] = float(route.m.length) - in_door if trip.to == "inside" and route != null else INF
			if actor.route != null:
				var f := (now_f - float(trip.start)) / maxf(1.0, float(trip.end) - float(trip.start))
				var p: Dictionary = NavGeom.point_at(actor.route.m, f)
				var x: float = p.x
				var z: float = p.z
				var s: float = p.s
				if actor.blendFrom != null and s < 3.0:
					var bf: Vector3 = actor.blendFrom
					var kk := s / 3.0
					x = bf.x + (x - bf.x) * kk
					z = bf.z + (z - bf.z) * kk
				var dx := x - pos.x
				var dz := z - pos.z
				moving = Vector2(dx, dz).length() > 0.002
				if moving:
					actor["heading"] = VRand.angle_damp(actor.heading, atan2(dx, dz), 8.0, dt)
				pos = Vector3(x, 0, z)
				model.visible = s > float(actor.hideStart) and s < float(actor.hideEnd)
				actor["target"] = null
				actor["timer"] = VRand.fx.range_f(1.0, 5.0)
				actor["wantLie"] = false
				on_route = true
				# brama wybiegu otwarta, gdy ktoś przez nią przechodzi
				if Vector2(x - float(site.gate.x), z - float(site.gate.z)).length() < 3.2:
					gate_busy[str(a.buildingId)] = true
		if not on_route:
			actor["tripKey"] = null
			actor["blendFrom"] = null
			var place: String = str(trip.from) if trip is Dictionary else str(a.get("place", "inside") if a.get("place") != null else "inside")
			if place == "inside":
				model.visible = false
				actor["area"] = null
				actor["pos"] = pos
				continue
			var area := "meadow:%s" % a.get("meadow") if place == "meadow" else "pen:%s" % a.buildingId
			var slot: Variant = trip.get("slot") if trip is Dictionary and trip.get("slot") != null else NavAnimals.slot_of(farm, a)
			var spot: Dictionary = NavAnimals.place_point(data, site, place, slot, a.get("meadow"))
			if not model.visible or actor.area != area:
				# wczytana gra / koniec przejścia: zwierzę stoi na swoim miejscu
				if not model.visible:
					pos = Vector3(spot.x, 0, spot.z)
				model.visible = true
				actor["area"] = area
				actor["target"] = null
				actor["timer"] = VRand.fx.range_f(0.5, 3.0)
			actor["timer"] = float(actor.timer) - move_dt
			if actor.target == null and actor.timer <= 0.0:
				if actor.species == "pig" and home.has("mud") and VRand.fx.next() < 0.35:
					var mud: Vector3 = home.mud
					actor["target"] = mud + Vector3(VRand.fx.range_f(-1.0, 1.0), 0, VRand.fx.range_f(-0.6, 0.6))
					actor["wantLie"] = true
				elif place == "meadow":
					# pasie się w pobliżu „swojego” miejsca na łące
					var mp: Variant = plots.get(a.get("meadow"))
					var tx: float = float(spot.x) + VRand.fx.range_f(-2.5, 2.5)
					var tz: float = float(spot.z) + VRand.fx.range_f(-2.5, 2.5)
					if mp != null:
						var rr: Array = mp.rect
						tx = clampf(tx, float(rr[0]) + 1.0, float(rr[2]) - 1.0)
						tz = clampf(tz, float(rr[1]) + 1.0, float(rr[3]) - 1.0)
					actor["target"] = Vector3(tx, 0, tz)
					actor["wantLie"] = VRand.fx.next() < 0.15
				else:
					actor["target"] = _pen_point(home)
					actor["wantLie"] = false
			if actor.target != null:
				var t: Vector3 = actor.target
				var dx := t.x - pos.x
				var dz := t.z - pos.z
				var d := Vector2(dx, dz).length()
				var sp := (0.8 if actor.species == "cow" else 0.9) * move_dt
				if d <= sp or d < 0.05:
					actor["target"] = null
					actor["timer"] = VRand.fx.range_f(4.0, 14.0)
				elif sp > 0.0:
					pos.x += dx / d * sp
					pos.z += dz / d * sp
					actor["heading"] = VRand.angle_damp(actor.heading, atan2(dx, dz), 5.0, dt)
					moving = true
		var far := pos.distance_squared_to(Vector3(focus.x, pos.y, focus.z)) > far_r2
		pos.y = ViewLayout.height_at(pos.x, pos.z)
		actor["pos"] = pos
		var anim: Variant = actor.anim
		# model z pliku nie ma animacji leżenia – zamiast kłaść się bokiem, po prostu stoi
		actor["lie"] = VRand.damp(actor.lie, 1.0 if (not moving and actor.wantLie and anim == null) else 0.0, 3.0, dt)
		model.position = pos - Vector3(0, float(actor.lie) * 0.18, 0)
		model.rotation = Vector3(0, actor.heading, float(actor.lie) * 1.35)
		if anim != null:
			_animate_glb(actor, moving, Vector2(pos.x - prev.x, pos.z - prev.z).length(), move_dt, far)
			continue
		if far or actor.parts == null:
			continue
		_animate_parts(actor, moving, move_dt, dt)

	# bramy wybiegów: otwarte, gdy zwierzęta przechodzą
	for id in buildings:
		var r: Dictionary = buildings[id]
		if not r.has("gateLeaf"):
			continue
		r["gateOpen"] = VRand.damp(r.gateOpen, 1.0 if gate_busy.has(id) else 0.0, 4.0, dt)
		(r.gateLeaf as Node3D).rotation.y = float(r.building.rot) * PI / 2.0 + float(r.gateOpen) * 1.45


## Animacja modelu z brył: nogi, ogon, głowa (z daleka pomijamy).
func _animate_parts(actor: Dictionary, moving: bool, move_dt: float, dt: float) -> void:
	var p: Dictionary = actor.parts
	var cow: bool = actor.species == "cow"
	actor["phase"] = float(actor.phase) + move_dt * (6.0 if moving else 0.0)
	var ph: float = actor.phase
	var s := sin(ph) * 0.45 if moving else 0.0
	var legs: Array = p.legs
	(legs[0] as Node3D).rotation.x = VRand.damp((legs[0] as Node3D).rotation.x, s, 12.0, dt)
	(legs[3] as Node3D).rotation.x = VRand.damp((legs[3] as Node3D).rotation.x, s, 12.0, dt)
	(legs[1] as Node3D).rotation.x = VRand.damp((legs[1] as Node3D).rotation.x, -s, 12.0, dt)
	(legs[2] as Node3D).rotation.x = VRand.damp((legs[2] as Node3D).rotation.x, -s, 12.0, dt)
	var t := _time + ph
	(p.tail as Node3D).rotation.z = sin(t * (2.2 if cow else 5.0)) * (0.35 if cow else 0.5)
	var graze := not moving and cow and fmod(float(actor.timer), 7.0) < 4.5
	var head: Node3D = p.head
	head.rotation.x = VRand.damp(head.rotation.x, 0.75 if graze else (0.1 if moving else sin(t * 0.7) * 0.15), 4.0, dt)
	head.rotation.y = 0.0 if moving else sin(t * 0.4) * 0.35
	(p.body as Node3D).position.y = (0.94 if cow else 0.49) + (absf(cos(ph)) * 0.04 if moving else sin(t * 1.3) * 0.01)


## Animacja modelu z pliku (krowa): idzie → chód z krokiem dopasowanym do prędkości,
## stoi → na zmianę skubie trawę i stoi. move_dt to czas gry (pauza = 0, ×2/×4 szybciej).
func _animate_glb(actor: Dictionary, moving: bool, moved: float, move_dt: float, far: bool) -> void:
	var anim: RefCounted = actor.anim
	if moving and move_dt > 0.0:
		# skok (np. pojawienie się w drzwiach) to nie chód – nie liczymy go do prędkości
		if moved < 2.0:
			actor["walkSpeed"] = VRand.damp(float(actor.walkSpeed), moved / move_dt, 10.0, move_dt)
		anim.call("set_state", "walk", actor.walkSpeed)
		actor["mood"] = null
	elif move_dt > 0.0:
		actor["moodT"] = float(actor.moodT) - move_dt
		if actor.mood == null or actor.moodT <= 0.0:
			# krowa częściej skubie trawę niż stoi; świeżo zatrzymana zwykle najpierw stoi chwilę
			var fresh: bool = actor.mood == null
			actor["mood"] = "idle" if (fresh and VRand.fx.next() < 0.5) else ("eat" if VRand.fx.next() < 0.65 else "idle")
			actor["moodT"] = VRand.fx.range_f(5.0, 12.0) if actor.mood == "eat" else VRand.fx.range_f(3.0, 7.0)
		anim.call("set_state", actor.mood)
	# z daleka nie liczymy kości (oszczędność) – poza zostaje z ostatniej klatki
	if not far:
		anim.call("update", move_dt)


## Losowy punkt na wybiegu budynku.
func _pen_point(ref: Dictionary, margin: float = 0.8) -> Vector3:
	var p: Array = ref.pen
	return _to_world(ref.building, VRand.fx.range_f(float(p[0]) + margin, float(p[2]) - margin), VRand.fx.range_f(float(p[1]) + margin + 0.6, float(p[3]) - margin))


## Tablica AGROMAX-u przy skrzyżowaniu: stoi od rozdziału „tablica”, po „Wielkim otwarciu” zmienia napis.
func _sync_billboard(state: Dictionary) -> void:
	var want := ""
	for farm in state.farms:
		if farm.get("ownerType") == "player" and farm.get("story") is Dictionary:
			var S: Dictionary = farm.story
			if S.done.has("sloik") and (S.chapter != "otwarcie" or S.phase != "wait"):
				want = "open"
			elif S.done.has("tablica") or (S.chapter == "tablica" and S.phase != "wait"):
				want = "soon"
		if farm.get("ownerType") == "player" and Agromax.of(farm) != null:
			want = "open" # sklep działa także bez fabuły
	_sync_store(state, want == "open")
	_sync_monument(state)
	if want == _billboard_kind:
		return
	_billboard_kind = want
	if _billboard != null:
		_billboard.queue_free()
		_billboard = null
	if want != "":
		_billboard = Models.create("agromaxBoard", {"open": want == "open"})
		MeshKit.merge_static(_billboard)
		_billboard.position = ViewLayout.ground(59.0, 3.0)
		_billboard.rotation.y = -0.25
		add_child(_billboard)
		view.add_pick(_billboard, {"type": "agromax"}, AABB(Vector3(-3.1, 0, -0.5), Vector3(6.2, 5.0, 1.0)))


## Pomnik Gospodarza na placu przy targu (etap 7.3): cokół od początku plebiscytu, a każda wygrana droga coś dodaje.
func _sync_monument(state: Dictionary) -> void:
	var want := -1
	for farm in state.farms:
		if farm.get("ownerType") == "player" and Glory.of(farm) != null:
			want = farm.glory.roads.size()
	if want == _monument_kind:
		return
	_monument_kind = want
	if _monument != null:
		_monument.queue_free()
		_monument = null
	if want >= 0:
		_monument = Models.create("monument", {"level": want})
		MeshKit.merge_static(_monument)
		_monument.position = ViewLayout.ground(ViewLayout.MONUMENT.x, ViewLayout.MONUMENT.y)
		add_child(_monument)
		view.add_pick(_monument, {"type": "monument"}, AABB(Vector3(-1.5, 0, -1.5), Vector3(3.0, 4.2 if want > 0 else 1.6, 3.0)))


## Wielki sklep przy rozstaju dróg. Baner pokazuje promocję z gazetki, a autobus znika z parkingu w dniu, w którym jedzie po klientów.
func _sync_store(state: Dictionary, on: bool) -> void:
	var kind := ""
	var promo := ""
	var bus := true
	if on:
		for farm in state.farms:
			if farm.get("ownerType") != "player" or Agromax.of(farm) == null:
				continue
			var p: Variant = Agromax.promo_now(state, SimData.full_data(), farm)
			if p != null:
				promo = Agromax.promo_def(SimData.full_data(), p).title
			var b: Variant = farm.region.agro.bus
			bus = b == null or GameTime.day_of(state.time.minute, SimData.full_data()) < float(b.until)
		kind = "%s|%s" % [promo, bus]
	if kind == _store_kind:
		return
	_store_kind = kind
	if _store != null:
		_store.queue_free()
		_store = null
	if on:
		_store = Models.create("agromaxStore", {"promo": promo, "bus": bus})
		MeshKit.merge_static(_store)
		_store.position = ViewLayout.ground(STORE.x, STORE.y)
		_store.rotation.y = STORE_ROT
		add_child(_store)
		view.add_pick(_store, {"type": "agromax", "part": "store"}, AABB(Vector3(-6.7, 0, -3.7), Vector3(13.4, 6.2, 14.4)))
