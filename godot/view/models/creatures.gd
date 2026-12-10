extends RefCounted
## Kury, koguty, pisklęta i lis – modele z ruchomymi częściami (odpowiednik src/view/models/creatures.js,
## bez mieszkańca – ten jest w people.gd).
##
## Każdy model ma meta "parts": słownik części do animacji:
##   kura/kogut/pisklę: body, head, tail, wingL, wingR, legL, legR (Node3D) i bodyY (float)
##   lis: body, head, tail, legs (tablica 4 nóg)
## Patrzą w +Z. Gotowy model danej rasy jest budowany raz (wzór w pamięci podręcznej), a każda sztuka
## to jego kopia (duplicate) – siatki są wspólne, więc nowa kura kosztuje mało.
## Rzadkie rasy: poświata pod nogami w kolorze rzadkości (meta "ring"), Złotopióra – złote iskierki (meta "glow").

const PART_NAMES := ["body", "head", "tail", "wingL", "wingR", "legL", "legR"]
const MeshUtil := preload("res://view/hens_parts/mesh_util.gd")

static var _templates := {}
static var _ring_cache := {}
static var _torus_cache := {}


static func register_all() -> void:
	# odwołania do funkcji statycznych, nie lambdy (lambda w statycznym słowniku wywraca Godota przy zamykaniu)
	Models.register("hen", make_hen)
	Models.register("rooster", make_rooster)
	Models.register("chick", make_chick)
	Models.register("fox", make_fox)


# ---------- pomocnicze ----------

## Kolor z "#rrggbb", 0xRRGGBB albo Color.
static func _col(v: Variant) -> Color:
	if v is String:
		return Color(v as String)
	return Pal.any(v)


## Bryła w kolorze (bez śniegu – zwierzęta nie „siwieją” zimą).
static func _p(parent: Node3D, m: Mesh, color: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0) -> MeshInstance3D:
	return Parts.mesh(parent, m, null, x, y, z, Mat.plain(_col(color)))


static func _pivot(parent: Node3D, part_name: String, x: float, y: float, z: float) -> Node3D:
	var g := Parts.group(parent, x, y, z, part_name)
	# ruchoma część – nie scalamy jej z rodzicem i nie usuwamy, nawet pustej
	g.set_meta("keep", true)
	return g


## Wygląd rasy (kolory z breeds.json).
static func breed_look(breed: Variant, sex: String) -> Dictionary:
	var breeds: Dictionary = Game.data.get("breeds", {}).get("breeds", {})
	var b: Dictionary = breeds.get(str(breed) if breed != null else "white", breeds.get("white", {}))
	var c: Dictionary = b.get("rooster" if sex == "rooster" else "hen", {})
	var body: Variant = c.get("body", "#faf4e8")
	return {
		"body": body, "wing": c.get("wing", body), "tail": c.get("tail", body), "neck": c.get("neck", body),
		"legs": b.get("legs", "#f0a83a"), "crest": b.get("crest", false), "glow": b.get("glow", false),
		"spots": b.get("spots", false), "rarity": b.get("rarity", "common"),
	}


## Pierścień (płaski, w płaszczyźnie XZ).
static func _ring_mesh(r0: float, r1: float, seg: int) -> ArrayMesh:
	var key := "%s|%s|%d" % [r0, r1, seg]
	if _ring_cache.has(key):
		return _ring_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	st.set_normal(Vector3.UP)
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var p0 := Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var p1 := Vector3(cos(a0) * r1, 0, sin(a0) * r1)
		var p2 := Vector3(cos(a1) * r1, 0, sin(a1) * r1)
		var p3 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		for v in [p0, p1, p2, p0, p2, p3]:
			st.add_vertex(v)
	_ring_cache[key] = st.commit()
	return _ring_cache[key]


## Torus (jak TorusGeometry(r, tube) obrócony o 90° wokół X – w Godocie leży w płaszczyźnie XZ).
static func _torus(r: float, tube: float) -> ArrayMesh:
	var key := "%s|%s" % [r, tube]
	if not _torus_cache.has(key):
		var t := TorusMesh.new()
		t.inner_radius = r - tube
		t.outer_radius = r + tube
		t.rings = 10
		t.ring_segments = 4
		_torus_cache[key] = Geo.flatten(t)
	return _torus_cache[key]


## Delikatna poświata pod rzadką kurą (kolor rzadkości).
static func _rarity_ring(root: Node3D, rarity: Variant, scale: float = 1.0) -> void:
	var rarities: Array = Game.data.get("breeds", {}).get("rarities", [])
	var r: Dictionary = {}
	for x in rarities:
		if x.get("id") == rarity:
			r = x
	if r.is_empty() or float(r.get("rank", 0)) == 0.0:
		return
	var ring := Parts.mesh(root, _ring_mesh(0.2 * scale, 0.3 * scale, 20), null, 0, 0.02, 0,
		Mat.of(_col(r.color), {"alpha": 0.55, "unshaded": true, "double": true}))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.name = "rarityRing"
	ring.set_meta("keep", true)
	root.set_meta("ring", ring)


## Złota poświata Złotopiórej (błyszczące iskierki wokół, kręcą się w widoku).
static func _add_glow(root: Node3D) -> void:
	var g := Parts.group(root, 0, 0, 0, "glow")
	var m := Mat.of(0xfff2a8, {"alpha": 0.85, "unshaded": true})
	for i in 6:
		var s := Parts.mesh(g, Geo.sphere(0.025, 4, 2), null, cos(float(i)) * 0.25, 0.25 + float(i % 3) * 0.1, sin(float(i)) * 0.25, m)
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.set_meta("keep", true)


## Scala drobne bryły w każdej ruchomej części (mniej wywołań rysowania).
static func _compact(root: Node3D, parts: Dictionary) -> void:
	MeshUtil.strip_uv(root)
	MeshKit.merge_static(root, true)
	for k in parts:
		if parts[k] is Node3D:
			MeshKit.merge_static(parts[k], true)


static func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own(c, owner_node)


## Wzór modelu w pamięci podręcznej → kopia z rozwiązanymi częściami.
static func _instance(key: String, build: Callable) -> Node3D:
	if not _templates.has(key):
		var t: Node3D = build.call()
		var paths := {}
		var parts: Dictionary = t.get_meta("parts")
		for k in parts:
			if parts[k] is Node3D:
				paths[k] = t.get_path_to(parts[k])
		# wzór jako PackedScene (zasób, sam się zwalnia – węzeł w zmiennej statycznej zostałby „wyciekiem” przy zamykaniu)
		_own(t, t)
		var scene := PackedScene.new()
		scene.pack(t)
		t.free()
		_templates[key] = {"scene": scene, "paths": paths, "bodyY": parts.get("bodyY", 0.0)}
	var tpl: Dictionary = _templates[key]
	var inst: Node3D = (tpl.scene as PackedScene).instantiate()
	var out := {"bodyY": tpl.bodyY}
	for k in tpl.paths:
		out[k] = inst.get_node(tpl.paths[k])
	inst.set_meta("parts", out)
	var ring := inst.get_node_or_null("rarityRing")
	if ring != null:
		inst.set_meta("ring", ring)
	var glow := inst.get_node_or_null("glow")
	if glow != null:
		inst.set_meta("glow", glow)
	return inst


# ---------- kura ----------

## Kura (patrzy w +Z). opts: breed, ribbon (kolor gospodarstwa – wstążka u kur botów).
static func make_hen(opts: Dictionary = {}) -> Node3D:
	var breed: Variant = opts.get("breed", "white")
	var ribbon: Variant = opts.get("ribbon")
	var key := "hen|%s|%s" % [breed, ribbon]
	return _instance(key, func() -> Node3D: return _build_hen(breed, ribbon))


static func _build_hen(breed: Variant, ribbon: Variant) -> Node3D:
	var look := breed_look(breed, "hen")
	var root := Node3D.new()
	var leg_h := 0.17
	var body := _pivot(root, "body", 0, leg_h + 0.12, 0)
	_p(body, Geo.ico(0.16, 1), look.body).scale = Vector3(0.95, 0.85, 1.25)
	# pierś wysunięta do przodu
	_p(body, Geo.ico(0.11, 0), look.body, 0, 0.03, 0.12).scale = Vector3(1, 1, 0.9)
	# ogon z dwóch stożków
	var tail := _pivot(body, "tail", 0, 0.06, -0.16)
	_p(tail, Geo.cone(0.075, 0.24, 5), look.tail, 0, 0.09, -0.02).rotation.x = -0.55
	_p(tail, Geo.cone(0.055, 0.2, 5), look.tail, 0, 0.05, -0.07).rotation.x = -1.0
	# skrzydła (oś obrotu u góry)
	var wings: Array = []
	for s in [-1.0, 1.0]:
		var pivot := _pivot(body, "wingL" if s < 0.0 else "wingR", s * 0.135, 0.06, 0)
		_p(pivot, Geo.ico(0.1, 0), look.wing, s * 0.01, -0.05, -0.02).scale = Vector3(0.35, 0.75, 1.25)
		wings.append(pivot)
	if look.crest:
		# czubek na głowie (kokoszka ozdobna)
		for i in 5:
			var f := _p(body, Geo.cone(0.03, 0.12, 4), look.body, cos(i * 1.3) * 0.03, 0.28, 0.14 + sin(i * 1.3) * 0.03)
			f.rotation = Vector3(-0.3 + sin(float(i)) * 0.3, 0, cos(i * 1.3) * 0.4)
	if look.spots:
		for i in 9:
			var a := i * 2.4
			_p(body, Geo.ico(0.028, 0), 0x5a5650, cos(a) * 0.14, sin(i * 1.3) * 0.08, sin(a) * 0.17)
	# głowa
	var head := _pivot(body, "head", 0, 0.13, 0.15)
	_p(head, Geo.ico(0.08, 1), look.body, 0, 0.04, 0.02)
	_p(head, Geo.cone(0.032, 0.08, 4), Pal.c("beak"), 0, 0.03, 0.12).rotation.x = PI / 2.0
	for i in 3:
		_p(head, Geo.box(0.022, 0.05 + (0.02 if i == 1 else 0.0), 0.04), Pal.c("comb"), 0, 0.12 + (0.01 if i == 1 else 0.0), -0.02 + i * 0.04)
	_p(head, Geo.ico(0.025, 0), Pal.c("comb"), 0, -0.03, 0.09).scale = Vector3(0.8, 1.4, 0.8)
	for s in [-1.0, 1.0]:
		_p(head, Geo.ico(0.016, 0), Pal.c("eye"), s * 0.062, 0.06, 0.07)
	# wstążka w kolorze gospodarstwa
	if ribbon != null and str(ribbon) != "":
		_p(body, _torus(0.075, 0.018), _col(ribbon), 0, 0.1, 0.13).rotation.x = 0.5
	# nóżki (oś obrotu w biodrze)
	var legs: Array = []
	for s in [-1.0, 1.0]:
		var pivot := _pivot(root, "legL" if s < 0.0 else "legR", s * 0.06, leg_h + 0.02, 0)
		_p(pivot, Geo.cyl(0.014, 0.014, leg_h, 4), look.legs, 0, -leg_h / 2.0, 0)
		_p(pivot, Geo.box(0.06, 0.015, 0.08), look.legs, 0, -leg_h, 0.02)
		legs.append(pivot)
	var parts := {"body": body, "head": head, "tail": tail, "wingL": wings[0], "wingR": wings[1], "legL": legs[0], "legR": legs[1], "bodyY": body.position.y}
	root.set_meta("parts", parts)
	_compact(root, parts)
	_rarity_ring(root, look.rarity)
	if look.glow:
		_add_glow(root)
	return root


# ---------- kogut ----------

## Kogut: większy, wyższy grzebień, długi, kolorowy ogon.
static func make_rooster(opts: Dictionary = {}) -> Node3D:
	var breed: Variant = opts.get("breed", "brown")
	var ribbon: Variant = opts.get("ribbon")
	var key := "rooster|%s|%s" % [breed, ribbon]
	return _instance(key, func() -> Node3D: return _build_rooster(breed, ribbon))


static func _build_rooster(breed: Variant, ribbon: Variant) -> Node3D:
	var look := breed_look(breed, "rooster")
	var root := Node3D.new()
	var leg_h := 0.24
	var body := _pivot(root, "body", 0, leg_h + 0.14, 0)
	_p(body, Geo.ico(0.18, 1), look.body).scale = Vector3(0.95, 0.9, 1.25)
	_p(body, Geo.ico(0.12, 0), look.neck, 0, 0.1, 0.13).scale = Vector3(1, 1.3, 0.9)
	var tail := _pivot(body, "tail", 0, 0.08, -0.17)
	var feathers := [[-0.6, 0.32, 0x24402f], [-0.95, 0.3, look.tail], [-0.3, 0.28, 0x6a3a6a]]
	for i in feathers.size():
		var f: Array = feathers[i]
		_p(tail, Geo.cone(0.05, f[1], 4), f[2], (i - 1) * 0.04, 0.12, -0.05).rotation.x = f[0]
	var wings: Array = []
	for s in [-1.0, 1.0]:
		var pivot := _pivot(body, "wingL" if s < 0.0 else "wingR", s * 0.15, 0.06, 0)
		_p(pivot, Geo.ico(0.11, 0), look.wing, s * 0.01, -0.05, -0.02).scale = Vector3(0.35, 0.75, 1.3)
		wings.append(pivot)
	var head := _pivot(body, "head", 0, 0.2, 0.17)
	_p(head, Geo.ico(0.085, 1), look.neck, 0, 0.04, 0.02)
	_p(head, Geo.cone(0.035, 0.09, 4), Pal.c("beak"), 0, 0.03, 0.13).rotation.x = PI / 2.0
	for i in 4:
		_p(head, Geo.box(0.028, 0.08 + (i % 2) * 0.03, 0.04), Pal.c("comb"), 0, 0.14, -0.04 + i * 0.04)
	_p(head, Geo.ico(0.035, 0), Pal.c("comb"), 0, -0.04, 0.09).scale = Vector3(0.8, 1.6, 0.8)
	for s in [-1.0, 1.0]:
		_p(head, Geo.ico(0.017, 0), Pal.c("eye"), s * 0.065, 0.06, 0.07)
	if ribbon != null and str(ribbon) != "":
		_p(body, _torus(0.085, 0.02), _col(ribbon), 0, 0.14, 0.15).rotation.x = 0.6
	var legs: Array = []
	for s in [-1.0, 1.0]:
		var pivot := _pivot(root, "legL" if s < 0.0 else "legR", s * 0.07, leg_h + 0.02, 0)
		_p(pivot, Geo.cyl(0.017, 0.017, leg_h, 4), look.legs, 0, -leg_h / 2.0, 0)
		_p(pivot, Geo.box(0.07, 0.015, 0.1), look.legs, 0, -leg_h, 0.02)
		legs.append(pivot)
	var parts := {"body": body, "head": head, "tail": tail, "wingL": wings[0], "wingR": wings[1], "legL": legs[0], "legR": legs[1], "bodyY": body.position.y}
	root.set_meta("parts", parts)
	_compact(root, parts)
	_rarity_ring(root, look.rarity, 1.2)
	if look.glow:
		_add_glow(root)
	return root


# ---------- pisklę ----------

## Pisklę – żółta kuleczka (rzadkie mają poświatę).
static func make_chick(opts: Dictionary = {}) -> Node3D:
	var breed: Variant = opts.get("breed", "white")
	return _instance("chick|%s" % breed, func() -> Node3D: return _build_chick(breed))


static func _build_chick(breed: Variant) -> Node3D:
	var root := Node3D.new()
	var body := _pivot(root, "body", 0, 0.07, 0)
	_p(body, Geo.ico(0.06, 1), 0xf7d34a).scale = Vector3(1, 0.95, 1.1)
	var head := _pivot(body, "head", 0, 0.06, 0.04)
	_p(head, Geo.ico(0.04, 1), 0xf9dc5c)
	_p(head, Geo.cone(0.012, 0.03, 4), Pal.c("beak"), 0, 0, 0.045).rotation.x = PI / 2.0
	for s in [-1.0, 1.0]:
		_p(head, Geo.ico(0.008, 0), Pal.c("eye"), s * 0.024, 0.012, 0.03)
	var wings: Array = []
	for s in [-1.0, 1.0]:
		var pivot := _pivot(body, "wingL" if s < 0.0 else "wingR", s * 0.055, 0.01, 0)
		_p(pivot, Geo.ico(0.025, 0), 0xf0c840).scale = Vector3(0.4, 0.8, 1.2)
		wings.append(pivot)
	var legs: Array = []
	for s in [-1.0, 1.0]:
		var pivot := _pivot(root, "legL" if s < 0.0 else "legR", s * 0.02, 0.03, 0)
		_p(pivot, Geo.cyl(0.006, 0.006, 0.03, 3), Pal.c("legs"), 0, -0.015, 0)
		legs.append(pivot)
	var tail := _pivot(body, "tail", 0, 0, 0)
	var parts := {"body": body, "head": head, "tail": tail, "wingL": wings[0], "wingR": wings[1], "legL": legs[0], "legR": legs[1], "bodyY": body.position.y}
	root.set_meta("parts", parts)
	_compact(root, parts)
	_rarity_ring(root, breed_look(breed, "hen").rarity, 0.5)
	return root


# ---------- lis ----------

## Lis – przemyka nocą (zdarzenie). parts: body, head, tail, legs (4).
static func make_fox(_opts: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	var fur := 0xd8743a
	var body := _pivot(root, "body", 0, 0.28, 0)
	_p(body, Geo.ico(0.2, 1), fur).scale = Vector3(0.7, 0.65, 1.5)
	# jasny brzuszek (drobny dodatek względem JS)
	_p(body, Geo.ico(0.12, 1), 0xf3e3c3, 0, -0.06, 0.12).scale = Vector3(0.8, 0.6, 1.4)
	var head := _pivot(body, "head", 0, 0.1, 0.32)
	_p(head, Geo.ico(0.11, 1), fur)
	_p(head, Geo.cone(0.06, 0.16, 4), 0xf3e3c3, 0, -0.02, 0.12).rotation.x = PI / 2.0
	_p(head, Geo.ico(0.018, 0), 0x3a2a22, 0, -0.02, 0.2)
	for s in [-1.0, 1.0]:
		_p(head, Geo.cone(0.04, 0.1, 4), 0x9a4a24, s * 0.06, 0.11, -0.01)
		_p(head, Geo.ico(0.014, 0), Pal.c("eye"), s * 0.05, 0.03, 0.08)
	var tail := _pivot(body, "tail", 0, 0.02, -0.3)
	_p(tail, Geo.cone(0.08, 0.4, 5), fur, 0, 0, -0.18).rotation.x = -PI / 2.0 - 0.3
	_p(tail, Geo.ico(0.05, 0), 0xf7f1e6, 0, -0.1, -0.38)
	var legs: Array = []
	var k := 0
	for sz in [1.0, -1.0]:
		for sx in [-1.0, 1.0]:
			var pivot := _pivot(root, "leg%d" % k, sx * 0.07, 0.22, sz * 0.16)
			_p(pivot, Geo.box(0.05, 0.22, 0.05), 0x5a3020, 0, -0.11, 0)
			legs.append(pivot)
			k += 1
	var parts := {"body": body, "head": head, "tail": tail}
	root.set_meta("parts", parts)
	_compact(root, parts)
	for l in legs:
		MeshUtil.strip_uv(l)
		MeshKit.merge_static(l, true)
	parts["legs"] = legs
	root.set_meta("parts", parts)
	return root
