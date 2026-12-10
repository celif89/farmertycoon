extends RefCounted
## Modele etapu 4 (proceduralne, low-poly) – odpowiednik src/view/models/farm.js (+ busik `van` z buildings.js):
## obora, chlewik, stodoła, spichlerz, piwniczka, krowa, świnia, ciągnik, przyczepa, bańki na mleko, wóz ze zlewni,
## drogowskaz do miasteczka, kostka siana.
## Podmiana na .glb: Models.register("cow", fabryka) w jednym miejscu (glb_animals.gd) – reszta kodu bez zmian.
##
## Meta modeli (zamiast userData z JS):
##   budynki: "size" {w, d, h}, "door" Vector3 (lokalnie)
##   krowa/świnia: "parts" {body, head, tail, legs: [4], bell}
##   ciągnik: "parts" {wheels: [4 Node3D], driver, tool, body}; przyczepa: "parts" {wheels: [2], load}
##   bańki: "cans" [3 Node3D]

const Shapes := preload("res://view/farm_parts/shapes.gd")


static func register_all() -> void:
	Models.register("cowshed", make_cowshed)
	Models.register("pigsty", make_pigsty)
	Models.register("barn", make_barn)
	Models.register("granary", make_granary)
	Models.register("cellar", make_cellar)
	# krowa z brył; glb_animals.gd (wczytywany później) podmienia ją na model z pliku krowa.glb
	Models.register("cow", make_cow)
	Models.register("pig", make_pig)
	Models.register("tractor", make_tractor)
	Models.register("milkCans", make_milk_cans)
	Models.register("dairyTruck", make_dairy_truck)
	Models.register("trailer", make_trailer)
	Models.register("townSign", make_town_sign)
	Models.register("hayBale", make_hay_bale)
	Models.register("van", make_van)


# ---------- wymiary budynków (z danych – z nich liczone są też drzwi i wybiegi w symulacji) ----------

## Bryła budynku dla poziomu: {w, d, h}. Nieznany typ/poziom – rozsądne wymiary zamiast błędu.
static func body_of(type: String, level: float = 1.0) -> Dictionary:
	var bd: Dictionary = SimData.game_data().get("buildings", {})
	var def: Variant = bd.get(type)
	if not (def is Dictionary) or not def.has("levels"):
		return {"w": 3.0, "d": 3.0, "h": 2.0}
	var levels: Array = def.levels
	if levels.is_empty():
		return {"w": 3.0, "d": 3.0, "h": 2.0}
	var i := clampi(int(level), 1, levels.size()) - 1
	var b: Variant = levels[i].get("body")
	return b if b is Dictionary else {"w": 3.0, "d": 3.0, "h": 2.0}


static func _hex(v: Variant) -> Color:
	if v is String:
		return Color(v)
	return Pal.any(v)


static func _lvl(o: Dictionary) -> int:
	return int(o.get("level", 1))


# ---------- budynki ----------

static func _barn_door(g: Node3D, w: float, h: float, z: float, color: int = 0x8a4a32) -> void:
	Parts.box(g, w, h, 0.12, color, 0, h / 2.0, z)
	# ukośne listwy „Z” na wrotach
	var diag := Geo.box(0.12, Vector2(w / 2.0, h).length() * 0.95, 0.06)
	for side in [-1.0, 1.0]:
		var m := Parts.mesh(g, diag, Pal.P.white, side * w / 4.0, h / 2.0, z + 0.08)
		m.rotation.z = side * atan2(w / 2.0, h)
	Parts.box(g, w + 0.2, 0.12, 0.16, Pal.P.white, 0, h, z)


## Obora: murowana, biała z czerwonym dachem, wrota od frontu, małe okienka.
static func make_cowshed(o: Dictionary = {}) -> Node3D:
	var level := _lvl(o)
	var g := Node3D.new()
	var b := body_of("cowshed", level)
	var w: float = b.w
	var d: float = b.d
	var h: float = b.h
	Parts.box(g, w + 0.3, 0.3, d + 0.3, Pal.P.stone, 0, 0.15, 0)
	Parts.box(g, w, h, d, 0xe8dcc6 if level == 1 else 0xf3e6d0, 0, 0.3 + h / 2.0, 0)
	# ceglane narożniki
	for c in [[-w / 2, -d / 2], [w / 2, -d / 2], [-w / 2, d / 2], [w / 2, d / 2]]:
		Parts.box(g, 0.3, h, 0.3, 0xb5584a, c[0], 0.3 + h / 2.0, c[1])
	# cokół z cegły na dole ścian (lepiej widać „murowanie” niż w JS)
	Parts.box(g, w + 0.06, 0.35, d + 0.06, 0xc98a6a, 0, 0.3 + 0.17, 0)
	var rh := d * 0.38
	Parts.gable(g, w, d, rh, 0xe8dcc6, 0, 0.3 + h, 0)
	var roof := Parts.gable_roof(w, d, rh, 0x8f5a46 if level == 3 else 0xb5543d, {"overhang": 0.35, "thickness": 0.18})
	roof.position.y = 0.3 + h
	g.add_child(roof)
	_barn_door(g, 2.2, 2.1, d / 2.0 + 0.05)
	# okienka po bokach frontu (świecą nocą, gdy krowy są w środku – grupa okien 1)
	for i in level + 1:
		for side in [-1.0, 1.0]:
			Parts.box(g, 0.7, 0.5, 0.1, 0x9fc6d8, side * (1.8 + i * 1.5), 0.3 + h * 0.65, d / 2.0 + 0.04, Mat.window_mat(1))
			Parts.box(g, 0.84, 0.08, 0.14, Pal.P.white, side * (1.8 + i * 1.5), 0.3 + h * 0.65 - 0.29, d / 2.0 + 0.06)
	# okienka na bokach budynku
	for side in [-1.0, 1.0]:
		for i in level + 1:
			var zz := -d / 2.0 + (i + 1) * d / (level + 2)
			Parts.box(g, 0.1, 0.45, 0.6, 0x9fc6d8, side * (w / 2.0 + 0.04), 0.3 + h * 0.65, zz, Mat.window_mat(1))
	if level >= 2:
		# wywietrzniki na kalenicy
		for i in [-1.0, 1.0]:
			Parts.box(g, 0.6, 0.5, 0.6, Pal.P.white, i * w * 0.25, 0.3 + h + rh + 0.15, 0)
			var cap := Parts.cone(g, 0.5, 0.35, 0x8f5a46, i * w * 0.25, 0.3 + h + rh + 0.55, 0, 4)
			cap.rotation.y = PI / 4.0
	if level == 3:
		# silos z boku
		Parts.cyl(g, 0.85, 0.85, 5, 0xd8d0c0, -w / 2.0 - 0.35, 2.5, -d / 4.0, 10)
		for k in 4:
			Parts.cyl(g, 0.87, 0.87, 0.08, 0xb8b0a0, -w / 2.0 - 0.35, 0.8 + k * 1.2, -d / 4.0, 10)
		Parts.mesh(g, Shapes.with_uv(Shapes.hemisphere(0.85, 10, 6)), 0x8a9aa8, -w / 2.0 - 0.35, 5, -d / 4.0)
	g.set_meta("size", {"w": w, "d": d, "h": h + rh + 0.3})
	g.set_meta("door", Vector3(0, 0, d / 2.0 + 0.6))
	return g


## Chlewik: niski, z drewnianym dachem i okienkami; przy nim błotko na wybiegu.
static func make_pigsty(o: Dictionary = {}) -> Node3D:
	var level := _lvl(o)
	var g := Node3D.new()
	var b := body_of("pigsty", level)
	var w: float = b.w
	var d: float = b.d
	var h: float = b.h
	Parts.box(g, w + 0.2, 0.25, d + 0.2, Pal.P.stoneDark, 0, 0.12, 0)
	Parts.box(g, w, h, d, 0xd9b48a if level == 1 else 0xe8cfae, 0, 0.25 + h / 2.0, 0)
	for i in roundi(h / 0.35):
		Parts.box(g, w + 0.02, 0.05, d + 0.02, 0xc09870, 0, 0.45 + i * 0.35, 0)
	var rh := d * 0.32
	Parts.gable(g, w, d, rh, 0xd9b48a, 0, 0.25 + h, 0)
	var roof := Parts.gable_roof(w, d, rh, 0x8a7a68 if level == 1 else 0xa8473a, {"overhang": 0.3, "thickness": 0.14})
	roof.position.y = 0.25 + h
	g.add_child(roof)
	Parts.box(g, 1.2, 1.3, 0.12, 0x7d5236, 0, 0.25 + 0.65, d / 2.0 + 0.04)
	Parts.box(g, 1.36, 0.1, 0.16, 0x5f3f2a, 0, 0.25 + 1.33, d / 2.0 + 0.06)
	for side in [-1.0, 1.0]:
		Parts.box(g, 0.5, 0.35, 0.1, 0x9fc6d8, side * (w / 2.0 - 1.0), 0.25 + h * 0.7, d / 2.0 + 0.04, Mat.window_mat(2))
	g.set_meta("size", {"w": w, "d": d, "h": h + rh + 0.25})
	g.set_meta("door", Vector3(0, 0, d / 2.0 + 0.6))
	return g


## Stodoła: duża, drewniana (poziom 2 – murowana podmurówka), z wrotami i sianem w środku.
static func make_barn(o: Dictionary = {}) -> Node3D:
	var level := _lvl(o)
	var g := Node3D.new()
	var b := body_of("barn", level)
	var w: float = b.w
	var d: float = b.d
	var h: float = b.h
	if level == 2:
		Parts.box(g, w + 0.2, 0.8, d + 0.2, Pal.P.stone, 0, 0.4, 0)
	var base := 0.8 if level == 2 else 0.1
	Parts.box(g, w, h, d, 0xa8644a, 0, base + h / 2.0, 0)
	var x := -w / 2.0 + 0.5
	while x < w / 2.0:
		Parts.box(g, 0.08, h, d + 0.04, 0x8f5238, x, base + h / 2.0, 0)
		x += 0.7
	var rh := d * 0.55
	Parts.gable(g, w, d, rh, 0xa8644a, 0, base + h, 0)
	var roof := Parts.gable_roof(w, d, rh, 0x8a6a4a if level == 1 else 0x5f7f8f, {"overhang": 0.4, "thickness": 0.18})
	roof.position.y = base + h
	g.add_child(roof)
	# okienko w szczycie (strych z sianem)
	Parts.box(g, 0.7, 0.7, 0.1, 0xe8c86a, 0, base + h + rh * 0.4, d / 2.0 + 0.02)
	Parts.box(g, 0.85, 0.1, 0.14, Pal.P.white, 0, base + h + rh * 0.4 - 0.4, d / 2.0 + 0.04)
	# wrota uchylone – widać siano
	Parts.box(g, 2.6, 2.6, 0.04, 0x4a3426, 0, base + 1.3, d / 2.0 + 0.01)
	# siano w środku (widać przez otwarte wrota)
	for i in 3:
		Parts.box(g, 0.8, 0.45, 0.22, Pal.P.straw, -0.85 + i * 0.85, base + 0.23, d / 2.0 + 0.12)
	Parts.box(g, 1.6, 0.45, 0.22, 0xe8c86a, -0.4, base + 0.68, d / 2.0 + 0.12)
	Parts.box(g, 0.8, 0.45, 0.22, 0xd9b45a, 0.1, base + 1.13, d / 2.0 + 0.12)
	for side in [-1.0, 1.0]:
		var door := Parts.group(g, side * 1.3, base, d / 2.0 + 0.05)
		# skrzydło na zawiasie przy krawędzi otworu, otwarte na zewnątrz
		Parts.box(door, 1.4, 2.7, 0.12, 0x8a4a32, -side * 0.7, 1.35, 0)
		var diag := Parts.box(door, 0.1, 2.9, 0.05, Pal.P.white, -side * 0.7, 1.35, 0.08)
		diag.rotation.z = side * 0.48
		# białe ramy wrót
		Parts.box(door, 1.4, 0.1, 0.05, Pal.P.white, -side * 0.7, 2.65, 0.08)
		Parts.box(door, 1.4, 0.1, 0.05, Pal.P.white, -side * 0.7, 0.08, 0.08)
		Parts.box(door, 0.1, 2.7, 0.05, Pal.P.white, -side * 1.35, 1.35, 0.08)
		door.rotation.y = side * 1.05
	g.set_meta("size", {"w": w, "d": d, "h": base + h + rh})
	g.set_meta("door", Vector3(0, 0, d / 2.0 + 0.8))
	return g


## Spichlerz: na kamiennych słupkach (żeby myszy nie weszły), z podcieniem.
static func make_granary(o: Dictionary = {}) -> Node3D:
	var level := _lvl(o)
	var g := Node3D.new()
	var b := body_of("granary", level)
	var w: float = b.w
	var d: float = b.d
	var h: float = b.h
	var legs := 0.6
	for c in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		Parts.cyl(g, 0.22, 0.28, legs, Pal.P.stone, c[0] * (w / 2.0 - 0.3), legs / 2.0, c[1] * (d / 2.0 - 0.3), 6)
		Parts.cyl(g, 0.35, 0.3, 0.1, Pal.P.stoneDark, c[0] * (w / 2.0 - 0.3), legs, c[1] * (d / 2.0 - 0.3), 6)
	Parts.box(g, w, h, d, 0xc99a6a, 0, legs + 0.05 + h / 2.0, 0)
	for i in roundi(h / 0.3):
		Parts.box(g, w + 0.02, 0.04, d + 0.02, 0xa8744c, 0, legs + 0.2 + i * 0.3, 0)
	var rh := d * 0.5
	var roof := Parts.gable_roof(w, d, rh, 0x8a6a4a if level == 1 else 0xb5543d, {"overhang": 0.6, "thickness": 0.16})
	roof.position.y = legs + h
	g.add_child(roof)
	Parts.gable(g, w, d, rh, 0xc99a6a, 0, legs + h, 0)
	Parts.box(g, 0.9, 1.4, 0.1, 0x7d5236, 0, legs + 0.75, d / 2.0 + 0.03)
	# schodki
	for i in 3:
		Parts.box(g, 1, 0.12, 0.35, Pal.P.woodLight, 0, 0.12 + i * 0.2, d / 2.0 + 0.9 - i * 0.3)
	# worki ze zbożem pod podcieniem
	for i in 2:
		var sack := Parts.mesh(g, Shapes.with_uv(Geo.ico(0.28, 0)), 0xe6d6b0, w / 2.0 - 0.55 - i * 0.5, 0.28, d / 2.0 + 0.45)
		sack.scale = Vector3(1, 1.25, 0.9)
	g.set_meta("size", {"w": w, "d": d, "h": legs + h + rh})
	g.set_meta("door", Vector3(0, 0, d / 2.0 + 1.2))
	return g


## Piwniczka (ziemianka): zielony kopczyk z kamiennym portalem i drzwiami.
static func make_cellar(o: Dictionary = {}) -> Node3D:
	var level := _lvl(o)
	var g := Node3D.new()
	var b := body_of("cellar", level)
	var w: float = b.w
	var d: float = b.d
	var h: float = b.h
	var mound := Parts.mesh(g, Shapes.with_uv(Shapes.hemisphere(1.0, 10, 6)), 0x7db85a, 0, 0, 0, Mat.of(0x7db85a, {"snow": 1.0, "ground": 1.0}))
	mound.scale = Vector3(w / 2.0, h * 1.3, d / 2.0)
	Parts.box(g, 1.8, 1.6, 0.5, Pal.P.stone, 0, 0.8, d / 2.0 - 0.2)
	Parts.box(g, 1, 1.3, 0.1, 0x7d5236, 0, 0.65, d / 2.0 + 0.08)
	Parts.box(g, 2, 0.2, 0.6, Pal.P.stoneDark, 0, 1.65, d / 2.0 - 0.2)
	# kępki trawy na kopczyku
	for i in 5:
		var a := i * 1.3 + 0.4
		Parts.cone(g, 0.12, 0.3, 0x6faa52, cos(a) * w * 0.25, h * 1.15, -absf(sin(a)) * d * 0.2, 4)
	if level == 2:
		Parts.cyl(g, 0.12, 0.12, 0.8, Pal.P.stoneDark, w * 0.2, h * 1.3, -d * 0.1, 6)
	g.set_meta("size", {"w": w, "d": d, "h": h * 1.3})
	g.set_meta("door", Vector3(0, 0, d / 2.0 + 0.7))
	return g


# ---------- zwierzęta ----------

static func _part(m: Mesh, color: Variant, parent: Node3D, x: float = 0.0, y: float = 0.0, z: float = 0.0) -> MeshInstance3D:
	return Parts.mesh(parent, m, color, x, y, z, Mat.plain(color))


static func _merge_parts(groups: Array) -> void:
	for gr in groups:
		MeshKit.merge_static(gr)


static func _breed_colors(breed: String, fallback: String) -> Dictionary:
	var breeds: Dictionary = SimData.game_data().livestock.breeds
	var b: Variant = breeds.get(breed)
	if not (b is Dictionary) or not b.has("colors"):
		b = breeds[fallback]
	return b.colors


## Krowa (patrzy w +Z). parts: body, head, tail, legs[4], bell.
static func make_cow(o: Dictionary = {}) -> Node3D:
	var look := _breed_colors(str(o.get("breed", "holstein")), "holstein")
	var calf: bool = o.get("calf", false)
	var bull: bool = o.get("bull", false)
	var body := _hex(look.body)
	var spots: Variant = look.get("spots")
	var root := Node3D.new()
	root.rotation_order = EULER_ORDER_XYZ
	var s := 0.6 if calf else (1.12 if bull else 1.0)
	var leg_h := 0.62
	var torso := Parts.group(root, 0, leg_h + 0.32, 0)
	_part(Geo.box(0.75, 0.68, 1.45), body, torso)
	if spots != null:
		_part(Geo.box(0.77, 0.4, 0.45), _hex(spots), torso, 0, 0.1, 0.25)
		_part(Geo.box(0.5, 0.3, 0.4), _hex(spots), torso, 0.14, 0.2, -0.4)
	if look.get("back") != null:
		_part(Geo.box(0.4, 0.06, 1.4), _hex(look.back), torso, 0, 0.35, 0)
	# wymię
	if not bull and not calf:
		_part(Geo.box(0.34, 0.16, 0.34), 0xf0b8b0, torso, 0, -0.38, -0.35)
	var head := Parts.group(root, 0, leg_h + 0.55, 0.78)
	_part(Geo.box(0.42, 0.42, 0.5), body, head, 0, 0, 0.12)
	_part(Geo.box(0.36, 0.24, 0.16), _hex(look.nose), head, 0, -0.1, 0.42)
	for side in [-1.0, 1.0]:
		_part(Geo.box(0.2, 0.08, 0.1), body, head, side * 0.3, 0.12, 0.02)
		_part(Geo.sphere(0.035, 5, 4), Pal.P.eye, head, side * 0.16, 0.08, 0.36)
		if not calf:
			var horn := _part(Geo.cone(0.04, 0.22 if bull else 0.14, 5), 0xf3e3c3, head, side * 0.16, 0.26, 0.02)
			horn.rotation.z = side * -0.5
	# dzwonek
	var bell := Parts.group(head, 0, -0.32, 0.18)
	if not calf:
		var strap := _part(Shapes.with_uv(Shapes.torus(0.16, 0.02, 4, 10, PI)), 0x7d5236, bell, 0, 0.12, 0)
		strap.rotation.z = PI
		_part(Geo.cyl(0.05, 0.08, 0.12, 6), 0xe0b040, bell, 0, -0.04, 0)
	var legs: Array = []
	for c in [[-0.24, 0.5], [0.24, 0.5], [-0.24, -0.5], [0.24, -0.5]]:
		var leg := Parts.group(root, c[0], leg_h, c[1])
		_part(Geo.box(0.15, leg_h, 0.15), body, leg, 0, -leg_h / 2.0, 0)
		_part(Geo.box(0.16, 0.1, 0.17), 0x5a4a40, leg, 0, -leg_h + 0.05, 0)
		legs.append(leg)
	var tail := Parts.group(root, 0, leg_h + 0.55, -0.73)
	_part(Geo.box(0.05, 0.6, 0.05), body, tail, 0, -0.3, 0)
	_part(Geo.box(0.1, 0.14, 0.1), _hex(spots) if spots != null else Pal.col(0x4a3a30), tail, 0, -0.62, 0)
	root.scale = Vector3.ONE * s
	_merge_parts([torso, head, tail] + legs)
	root.set_meta("parts", {"body": torso, "head": head, "tail": tail, "legs": legs, "bell": bell})
	return root


## Świnia (patrzy w +Z). parts: body, head, tail, legs[4].
static func make_pig(o: Dictionary = {}) -> Node3D:
	var look := _breed_colors(str(o.get("breed", "whitePig")), "whitePig")
	var piglet: bool = o.get("piglet", false)
	var body := _hex(look.body)
	var spots: Variant = look.get("spots")
	var root := Node3D.new()
	root.rotation_order = EULER_ORDER_XYZ
	var leg_h := 0.24
	var torso := Parts.group(root, 0, leg_h + 0.25, 0)
	var t := _part(Shapes.with_uv(Geo.ico(0.4, 1)), body, torso)
	t.scale = Vector3(0.95, 0.85, 1.4)
	if spots != null:
		var sp := _part(Geo.sphere(0.2, 6, 5), _hex(spots), torso, 0.2, 0.15, -0.2)
		sp.scale = Vector3(1, 0.7, 1.2)
		_part(Geo.sphere(0.16, 6, 5), _hex(spots), torso, -0.22, 0.12, 0.25)
	var head := Parts.group(root, 0, leg_h + 0.3, 0.55)
	_part(Shapes.with_uv(Geo.ico(0.24, 1)), body, head)
	var snout := _part(Geo.cyl(0.11, 0.12, 0.12, 8), 0xe89a98, head, 0, -0.03, 0.24)
	snout.rotation.x = PI / 2.0
	_part(Geo.box(0.03, 0.04, 0.02), 0xb86a6a, head, -0.04, -0.03, 0.305)
	_part(Geo.box(0.03, 0.04, 0.02), 0xb86a6a, head, 0.04, -0.03, 0.305)
	for side in [-1.0, 1.0]:
		var ear := _part(Geo.cone(0.08, 0.16, 4), body, head, side * 0.14, 0.2, 0.02)
		ear.rotation.z = side * -0.5
		_part(Geo.sphere(0.025, 5, 4), Pal.P.eye, head, side * 0.09, 0.07, 0.2)
	var legs: Array = []
	for c in [[-0.18, 0.3], [0.18, 0.3], [-0.18, -0.3], [0.18, -0.3]]:
		var leg := Parts.group(root, c[0], leg_h, c[1])
		_part(Geo.box(0.1, leg_h, 0.1), body, leg, 0, -leg_h / 2.0, 0)
		legs.append(leg)
	var tail := Parts.group(root, 0, leg_h + 0.32, -0.55)
	_part(Shapes.with_uv(Shapes.torus(0.05, 0.015, 4, 8)), body, tail)
	root.scale = Vector3.ONE * (0.5 if piglet else 1.0)
	_merge_parts([torso, head, tail] + legs)
	root.set_meta("parts", {"body": torso, "head": head, "tail": tail, "legs": legs})
	return root


# ---------- maszyny i pojazdy ----------

## Ciągnik (patrzy w +Z): stary – czerwony „Ursus”-podobny bez kabiny, nowy – zielony z kabiną.
## opts: {"model": "old"|"new"}. parts: wheels (koła – obracaj rotation.x), driver, tool (narzędzie z tyłu), body.
static func make_tractor(o: Dictionary = {}) -> Node3D:
	var model: String = str(o.get("model", "old"))
	var g := Node3D.new()
	var color := 0xc9573f if model == "old" else 0x5f9a4a
	var body := Parts.group(g)
	Parts.box(body, 0.9, 0.7, 1.6, color, 0, 0.95, 0.35)
	Parts.box(body, 0.92, 0.12, 1.62, 0x4a4550, 0, 0.62, 0.35)
	# kratka chłodnicy i reflektory
	Parts.box(body, 0.7, 0.5, 0.06, 0x5a5560, 0, 0.98, 1.17)
	for side in [-1.0, 1.0]:
		Parts.box(body, 0.16, 0.12, 0.06, 0xfff0c0, side * 0.32, 1.22, 1.17, Mat.plain(0xfff0c0, {"emission": Pal.col(0xffe0a0), "energy": 0.4}))
	Parts.cyl(body, 0.08, 0.08, 0.7, 0x4a4550, 0.25, 1.6, 0.8, 6)
	Parts.box(body, 0.7, 0.12, 0.6, 0x4a4550, 0, 0.95, -0.55)
	Parts.box(body, 0.4, 0.5, 0.12, 0x4a4550, 0, 1.25, -0.8)
	# błotniki nad tylnymi kołami
	for side in [-1.0, 1.0]:
		Parts.box(body, 0.36, 0.08, 1.0, color, side * 0.6, 1.3, -0.55)
	if model == "new":
		Parts.box(body, 1.1, 1.1, 1, 0x9fc6d8, 0, 1.75, -0.45, Mat.plain(0x9fc6d8, {"specular": 0.6, "roughness": 0.25}))
		for c in [[-0.53, -0.93], [0.53, -0.93], [-0.53, 0.03], [0.53, 0.03]]:
			Parts.box(body, 0.06, 1.1, 0.06, color, c[0], 1.75, c[1])
		Parts.box(body, 1.2, 0.1, 1.1, color, 0, 2.35, -0.45)
	var wheels: Array = []
	for c in [[-0.6, -0.55, 0.62], [0.6, -0.55, 0.62], [-0.5, 0.85, 0.35], [0.5, 0.85, 0.35]]:
		var r: float = c[2]
		var wh := Parts.group(g, c[0], r, c[1])
		var tyre := Parts.mesh(wh, Geo.cyl(r, r, 0.3, 12), 0x3f3a40, 0, 0, 0, Mat.plain(0x3f3a40))
		tyre.rotation.z = PI / 2.0
		var hub := Parts.mesh(wh, Geo.cyl(r * 0.5, r * 0.5, 0.32, 8), 0xe8c060, 0, 0, 0, Mat.plain(0xe8c060))
		hub.rotation.z = PI / 2.0
		# bieżnik (klocki na oponie – widać obracanie się koła)
		for k in 6:
			var a := k * TAU / 6.0
			var lug := Parts.mesh(wh, Geo.box(0.32, 0.08, r * 0.35), 0x2f2a30, 0, sin(a) * r, cos(a) * r, Mat.plain(0x34303a))
			lug.rotation.x = -a
		wh.set_meta("keep", true)
		wheels.append(wh)
	# kierowca
	var driver := Parts.group(g, 0, 1.25, -0.45)
	Parts.box(driver, 0.34, 0.45, 0.26, 0x5b88b5, 0, 0.22, 0, Mat.plain(0x5b88b5))
	Parts.mesh(driver, Geo.sphere(0.14, 8, 6), 0xf2c9a0, 0, 0.58, 0, Mat.plain(0xf2c9a0))
	Parts.box(driver, 0.32, 0.08, 0.32, 0x6a4a32, 0, 0.7, 0, Mat.plain(0x6a4a32))
	driver.visible = false
	driver.set_meta("keep", true)
	# narzędzie z tyłu (pług / siewnik / kosiarka) – widoczne przy pracy
	var tool := Parts.group(g, 0, 0.3, -1.4)
	Parts.box(tool, 1.6, 0.18, 0.4, 0x8a8f96, 0, 0, 0)
	for i in [-1.0, 0.0, 1.0]:
		Parts.box(tool, 0.1, 0.4, 0.3, 0x6a6f76, i * 0.5, -0.15, 0.1)
	tool.visible = false
	tool.set_meta("keep", true)
	MeshKit.merge_static(body)
	for wh in wheels:
		MeshKit.merge_static(wh)
	MeshKit.merge_static(driver)
	MeshKit.merge_static(tool)
	g.set_meta("parts", {"wheels": wheels, "driver": driver, "tool": tool, "body": body})
	return g


## Przyczepa za ciągnikiem (przodem do +Z, zaczep na z = +1.9 od osi). Ładunek (parts.load): nawóz albo plony.
static func make_trailer(_o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var frame := Parts.group(g)
	Parts.box(frame, 1.6, 0.12, 2.4, 0x8a4a32, 0, 0.62, 0)
	for x in [-0.78, 0.78]:
		Parts.box(frame, 0.08, 0.42, 2.4, 0xa05a3c, x, 0.88, 0)
	for z in [-1.18, 1.18]:
		Parts.box(frame, 1.6, 0.42, 0.08, 0xa05a3c, 0, 0.88, z)
	Parts.box(frame, 0.1, 0.08, 1.3, 0x4a4550, 0, 0.5, 1.75)
	var load := Parts.group(g)
	Parts.box(load, 1.4, 0.36, 2.2, 0xd8b463, 0, 0.86, 0)
	load.visible = false
	load.set_meta("keep", true)
	var wheels: Array = []
	for x in [-0.92, 0.92]:
		var hub := Parts.group(g, x, 0.36, 0)
		var wh := Parts.mesh(hub, Geo.cyl(0.36, 0.36, 0.22, 10), 0x3e3a40, 0, 0, 0)
		wh.rotation.z = PI / 2.0
		var rim := Parts.mesh(hub, Geo.cyl(0.18, 0.18, 0.24, 8), 0xd8b040, 0, 0, 0)
		rim.rotation.z = PI / 2.0
		hub.set_meta("keep", true)
		wheels.append(hub)
	MeshKit.merge_static(frame)
	MeshKit.merge_static(load)
	for h in wheels:
		MeshKit.merge_static(h)
	g.set_meta("parts", {"wheels": wheels, "load": load})
	return g


## Wóz ze zlewni (mała ciężarówka z cysterną), patrzy w +X.
static func make_dairy_truck(_o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	Parts.box(g, 1.4, 1.2, 1.5, 0x5b88b5, 1.6, 1.05, 0)
	Parts.box(g, 0.1, 0.5, 1.2, 0x9fc6d8, 2.31, 1.3, 0, Mat.plain(0x9fc6d8, {"specular": 0.6, "roughness": 0.25}))
	Parts.box(g, 3.4, 0.25, 1.4, 0x4a4550, -0.3, 0.5, 0)
	var tank := Parts.cyl(g, 0.65, 0.65, 2.8, 0xe8ecef, -0.5, 1.3, 0, 12)
	tank.rotation.z = PI / 2.0
	for x in [-1.6, 0.6]:
		var band := Parts.cyl(g, 0.67, 0.67, 0.08, 0x5b88b5, x, 1.3, 0, 12)
		band.rotation.z = PI / 2.0
	for side in [-1.0, 1.0]:
		var label := Parts.sign_label(g, "MLEKO", -0.5, 1.3, side * 0.67, 72, Pal.col(0x5b88b5))
		label.outline_modulate = Pal.col(0xe8ecef)
		if side < 0:
			label.rotation.y = PI
	for x in [-1.4, 0.2, 1.7]:
		for z in [-0.72, 0.72]:
			var w := Parts.mesh(g, Geo.cyl(0.32, 0.32, 0.22, 10), 0x3f3a40, x, 0.32, z, Mat.plain(0x3f3a40))
			w.rotation.x = PI / 2.0
	return g


## Busik kolekcjonera z miasta (z src/view/models/buildings.js – makeVan), przodem do +Z.
static func make_van(_o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	Parts.box(g, 1.9, 1.5, 3.8, 0x6f8fa8, 0, 1.05, 0)
	Parts.box(g, 1.92, 0.5, 3.82, Pal.P.white, 0, 1.55, 0)
	var glass := Mat.plain(0x9fc6d8, {"specular": 0.6, "roughness": 0.25})
	Parts.box(g, 1.7, 0.6, 0.06, 0x9fc6d8, 0, 1.45, 1.92, glass)
	Parts.box(g, 0.06, 0.5, 1.2, 0x9fc6d8, 0.97, 1.5, 0.9, glass)
	Parts.box(g, 0.06, 0.5, 1.2, 0x9fc6d8, -0.97, 1.5, 0.9, glass)
	Parts.box(g, 2.0, 0.25, 0.15, 0x5a5048, 0, 0.45, 1.95)
	for side in [-1.0, 1.0]:
		Parts.box(g, 0.3, 0.16, 0.05, 0xfff0c0, side * 0.7, 0.75, 1.92, Mat.plain(0xfff0c0, {"emission": Pal.col(0xffe0a0), "energy": 0.4}))
	for c in [[-0.95, 1.2], [0.95, 1.2], [-0.95, -1.2], [0.95, -1.2]]:
		var w := Parts.cyl(g, 0.38, 0.38, 0.25, 0x3d3944, c[0], 0.38, c[1], 10)
		w.rotation.z = PI / 2.0
	var sign := Parts.sign_label(g, "KOLEKCJONER", 0.98, 1.1, -0.5, 64, Pal.col(0x4a5a8a))
	sign.rotation.y = PI / 2.0
	var sign2 := Parts.sign_label(g, "KOLEKCJONER", -0.98, 1.1, -0.5, 64, Pal.col(0x4a5a8a))
	sign2.rotation.y = -PI / 2.0
	return g


## Bańki na mleko na drewnianym podeście przy drodze. meta "cans": 3 bańki (widok pokazuje tyle, ile mleka).
static func make_milk_cans(_o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	Parts.box(g, 1.6, 0.6, 0.9, Pal.P.woodLight, 0, 0.3, 0)
	for x in [-0.7, 0.7]:
		Parts.box(g, 0.12, 0.62, 0.8, Pal.P.wood, x, 0.31, 0)
	var cans: Array = []
	for i in 3:
		var can := Parts.group(g, -0.5 + i * 0.5, 0.6, 0)
		Parts.cyl(can, 0.18, 0.22, 0.55, 0xd8dde2, 0, 0.28, 0, 10, Mat.of(0xd8dde2, {"specular": 0.5, "roughness": 0.35}))
		Parts.cyl(can, 0.1, 0.18, 0.12, 0xd8dde2, 0, 0.62, 0, 10, Mat.of(0xd8dde2, {"specular": 0.5, "roughness": 0.35}))
		Parts.cyl(can, 0.12, 0.12, 0.06, 0x8a8f96, 0, 0.7, 0, 10)
		can.set_meta("keep", true)
		cans.append(can)
	MeshKit.merge_static(g)
	for c in cans:
		MeshKit.merge_static(c)
	g.set_meta("cans", cans)
	return g


## Drogowskaz „Do miasteczka” z kilkoma dachami w tle (miasteczko „za horyzontem”).
static func make_town_sign(_o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	Parts.cyl(g, 0.1, 0.12, 2.6, Pal.P.wood, 0, 1.3, 0, 6)
	Parts.box(g, 2.6, 0.6, 0.08, 0xf7ecd6, 0.9, 2.2, 0)
	Parts.box(g, 2.7, 0.08, 0.1, Pal.P.woodDark, 0.9, 2.52, 0)
	Parts.box(g, 2.7, 0.08, 0.1, Pal.P.woodDark, 0.9, 1.88, 0)
	var l1 := Parts.sign_label(g, "Miasteczko →", 0.9, 2.2, 0.05, 56)
	l1.outline_size = 0
	var l2 := Parts.sign_label(g, "← Miasteczko", 0.9, 2.2, -0.05, 56)
	l2.outline_size = 0
	l2.rotation.y = PI
	var roofs := [[3.0, 4.0, 0xc9573f], [6.0, 2.0, 0x8f5a46], [8.5, 5.0, 0xb5543d], [5.0, 7.0, 0x5f7f8f]]
	var walls := [0xf3dcb0, 0xf7ecd6, 0xe9cfa6, 0xf0d0c0]
	for i in roofs.size():
		var rr: Array = roofs[i]
		Parts.box(g, 2.4, 2, 2, walls[i], rr[0], 1, rr[1])
		Parts.box(g, 0.5, 0.5, 0.05, 0x9fc6d8, rr[0] - 0.5, 1.2, rr[1] + 1.01, Mat.window_mat(i))
		Parts.box(g, 0.5, 0.5, 0.05, 0x9fc6d8, rr[0] + 0.5, 1.2, rr[1] + 1.01, Mat.window_mat(i + 1))
		var r := Parts.gable_roof(2.4, 2, 0.9, rr[2], {"overhang": 0.2, "thickness": 0.12})
		r.position = Vector3(rr[0], 2, rr[1])
		g.add_child(r)
		Parts.gable(g, 2.4, 2, 0.9, walls[i], rr[0], 2, rr[1])
	# wieża ratusza
	Parts.box(g, 1.4, 4.5, 1.4, 0xe9cfa6, 9, 2.25, 1)
	Parts.box(g, 0.6, 0.6, 0.05, 0xf7f1e6, 9, 3.6, 1.71)
	var spire := Parts.cone(g, 1.1, 1.8, 0x6e8f5a, 9, 5.4, 1, 4)
	spire.rotation.y = PI / 4.0
	return g


## Kostka siana.
static func make_hay_bale(_o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	Parts.box(g, 0.9, 0.45, 0.5, Pal.P.straw, 0, 0.22, 0)
	Parts.box(g, 0.92, 0.47, 0.04, 0xc9a24a, 0, 0.22, 0.1)
	Parts.box(g, 0.92, 0.47, 0.04, 0xc9a24a, 0, 0.22, -0.1)
	return g
