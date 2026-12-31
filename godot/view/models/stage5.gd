extends RefCounted
## Modele etapu 5 (proceduralne, low-poly) – odpowiednik src/view/models/stage5.js: króliki i króliczarnie, ule,
## pawilon pszczeli, miodarka, przydrożny stragan, drzewa owocowe, szklarnia foliowa (tunel), grządka, konewka,
## stara stodoła do odbudowy, staw, wiadro z resztkami, zagroda dla świnki, rój na gałęzi i słoik miodu.
## Wszystko przez Models.register(nazwa, fabryka) – podmiana na .glb w jednym miejscu.
## Bez losowości gry: drobne różnice (drzewa, staw, ruina) liczone z opcji "seed" (VRand – jak makeRandom w JS).
##
## Dane dla widoku (odpowiedniki userData z JS) są w meta węzła:
##   "size" {w, d, h}, "door", "run" / "compartments" (króliczarnia), "entrance" / "entrances" (ule – stąd latają pszczoły),
##   "goods" (stragan: nazwa → węzeł), "parts" (królik), "leaves"/"blossom"/"fruit"/"bare"/"trunk"/"crown" (drzewo),
##   "cluster"/"top" (rój), "water" (staw), "spinner" (miodarka), "inside" (tunel), "inner" (grządka).
## Węzły z meta "keep" = true nie są scalane (MeshKit.merge_static) – ruchome albo przełączane części.

const S := preload("res://view/branch_parts/shapes.gd")

## Kolory malowanych uli (niebieski, żółty, zielony, biały, czerwony, jasny fiolet).
const HIVE_COLORS := ["#5b8fc9", "#e8c34a", "#6aa36a", "#f3efe6", "#c9573f", "#b59cd6"]

## Drzewa: wys. pnia, promień korony, spłaszczenie (y), liście, kwiaty, owoce, promień owocu, wydłużenie owocu.
const TREE_KINDS := {
	"apple": {"trunk": 1.2, "crown": 1.45, "sy": 0.85, "leaf": 0x6fae4f, "blossom": 0xf7dfe4, "fruit": [0xd8473a, 0xd8473a, 0xb9c94e], "fr": 0.1, "fsy": 1.0},
	"pear": {"trunk": 1.3, "crown": 1.15, "sy": 1.35, "leaf": 0x79b04a, "blossom": 0xfaf4ea, "fruit": [0xc9cf5a], "fr": 0.09, "fsy": 1.35},
	"plum": {"trunk": 1.2, "crown": 1.25, "sy": 0.9, "leaf": 0x5d9e48, "blossom": 0xf7f1e6, "fruit": [0x5e3f78], "fr": 0.075, "fsy": 1.15},
	"cherry": {"trunk": 1.25, "crown": 1.4, "sy": 0.8, "leaf": 0x83bd58, "blossom": 0xfbe6ea, "fruit": [0xc8333a], "fr": 0.065, "fsy": 1.0},
	"lime": {"trunk": 1.8, "crown": 2.0, "sy": 1.15, "leaf": 0x6aa84e, "blossom": null, "fruit": [0xeee6a0], "fr": 0.15, "fsy": 0.7},
	# akacja (robinia): ażurowa, jasna korona, białe grona kwiatów wiosną, bez owoców do zbioru
	"acacia": {"trunk": 1.6, "crown": 1.6, "sy": 0.95, "leaf": 0x9cc95e, "blossom": 0xf7f1e6, "fruit": [0x9a7a4a], "fr": 0.07, "fsy": 2.2},
}
const UNRIPE := 0x9cbf4a

static var _rabbit_tpl := {}
static var _water_mat: ShaderMaterial


static func register_all() -> void:
	Models.register("rabbit", func(o: Dictionary) -> Node3D: return make_rabbit_shared(o))
	Models.register("hutch", func(o: Dictionary) -> Node3D: return make_hutch(o))
	# ul: kolor z HIVE_COLORS wg ziarna (id budynku), trochę większy niż w naturze – żeby było go widać z daleka
	Models.register("hive", func(o: Dictionary) -> Node3D: return make_hive_wrapped(o))
	Models.register("greenhouse", func(o: Dictionary) -> Node3D:
		var body: Dictionary = _level_def("greenhouse", o.get("level", 1)).get("body", {})
		return make_polytunnel({"w": body.get("w", 4.4), "d": body.get("d", 8.4), "h": body.get("h", 2.4)}))
	Models.register("pigPen", func(o: Dictionary) -> Node3D: return make_pig_pen(o))
	Models.register("swarm", func(o: Dictionary) -> Node3D: return make_swarm(o))
	Models.register("beePavilion", func(o: Dictionary) -> Node3D: return make_bee_pavilion(o))
	Models.register("honeyExtractor", func(o: Dictionary) -> Node3D: return make_honey_extractor(o))
	Models.register("roadStand", func(o: Dictionary) -> Node3D: return make_road_stand(o))
	Models.register("fruitTree", func(o: Dictionary) -> Node3D: return make_fruit_tree(o))
	Models.register("polytunnel", func(o: Dictionary) -> Node3D: return make_polytunnel(o))
	Models.register("gardenBed", func(o: Dictionary) -> Node3D: return make_garden_bed(o))
	Models.register("wateringCan", func(o: Dictionary) -> Node3D: return make_watering_can(o))
	Models.register("ruinedBarn", func(o: Dictionary) -> Node3D: return make_ruined_barn(o))
	Models.register("pond", func(o: Dictionary) -> Node3D: return make_pond(o))
	Models.register("scrapsBucket", func(o: Dictionary) -> Node3D: return make_scraps_bucket(o))
	Models.register("jar", func(o: Dictionary) -> Node3D: return make_jar(o))


# ---------------------------------------------------------------------------
# drobne pomocnicze
# ---------------------------------------------------------------------------

## Kolor z liczby 0xRRGGBB, tekstu "#rrggbb" albo Color.
static func hex(v: Variant) -> Color:
	if v is Color:
		return v
	if v is String:
		return Color.html(v)
	return Pal.col(int(v))


## Kolor rozjaśniony w stronę kremowej bieli (bez czystej bieli).
static func lighten(c: Variant, t: float) -> Color:
	return hex(c).lerp(Pal.c("white"), t)


## Kolor przyciemniony (bez czystej czerni – mieszamy z ciepłym brązem).
static func darken(c: Variant, t: float) -> Color:
	return hex(c).lerp(Pal.col(0x3a2a22), t)


## Generator z ziarnem (ta sama opcja seed → ten sam model) – jak seeded() w JS.
static func seeded(seed_value: Variant, salt: int = 0) -> VRand:
	var s := int(float(seed_value)) if seed_value != null else 1
	return VRand.new(J.u32(J.imul(J.i32(s + 0x9e37 + salt * 7919), 2654435761)))


static func _plain(c: Variant) -> Material:
	return Mat.plain(hex(c))


static func _box(p: Node3D, w: float, h: float, d: float, c: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0, m: Material = null) -> MeshInstance3D:
	return Parts.box(p, w, h, d, hex(c), x, y, z, m)


static func _cyl(p: Node3D, rt: float, rb: float, h: float, c: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0, seg: int = 6, m: Material = null) -> MeshInstance3D:
	return Parts.cyl(p, rt, rb, h, hex(c), x, y, z, seg, m)


static func _mesh(p: Node3D, m: Mesh, material: Material, x: float = 0.0, y: float = 0.0, z: float = 0.0) -> MeshInstance3D:
	return Parts.mesh(p, m, null, x, y, z, material)


static func _no_shadow(mi: GeometryInstance3D) -> GeometryInstance3D:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Dwuspadowy dach z Parts (y = 0 to okap) dodany do rodzica.
static func _roof(p: Node3D, w: float, d: float, rh: float, c: Variant, opts: Dictionary, y: float, z: float = 0.0) -> Node3D:
	var r := Parts.gable_roof(w, d, rh, hex(c), opts)
	r.position = Vector3(0, y, z)
	p.add_child(r)
	return r


## Materiał kołyszący się na wietrze (korony drzew, owoce, kwiaty, trzcina) – jak swayMat w JS.
static func sway_mat(c: Variant, amount: float, max_h: float, extra: Dictionary = {}) -> Material:
	var o := {"wind": [amount, snappedf(max_h, 0.01)], "snow": 0.0}
	o.merge(extra, true)
	return Mat.of(hex(c), o)


static func _wire_mat() -> Material:
	return Mat.of(Pal.col(0xb8bec4), {"alpha": 0.32, "double": true})


static func _foil_mat() -> Material:
	return Mat.of(Pal.col(0xf4f6f0), {"alpha": 0.45, "double": true})


static func _level_def(kind: String, level: Variant) -> Dictionary:
	var b: Dictionary = SimData.game_data().get("buildings", {}).get(kind, {})
	var lv: Array = b.get("levels", [])
	if lv.is_empty():
		return {}
	var i := clampi(int(float(level if level != null else 1)), 1, lv.size()) - 1
	return lv[i]


# ---------------------------------------------------------------------------
# KRÓLIK
# ---------------------------------------------------------------------------

## Królik (patrzy w +Z). meta "parts": pivot, body, head, earL, earR, tail.
## pivot leży przy tylnych łapach: pivot.rotation.x = -0.6 → królik „słupkuje”; uszy obracamy wokół X (strzyżenie).
static func make_rabbit(o: Dictionary) -> Node3D:
	var fur := hex(o.get("body", "#9a8f86") if o.get("body") != null else "#9a8f86")
	var light := hex(o.belly) if o.get("belly") != null else lighten(fur, 0.45)
	var lop: bool = bool(o.get("lop", false))
	var root := Node3D.new()
	var mf := _plain(fur)
	var ml := _plain(light)
	# tylne łapy i uda zostają na ziemi (nie obracają się z tułowiem)
	for s in [-1.0, 1.0]:
		Parts.ico(root, 0.075, fur, s * 0.075, 0.08, -0.09, 0, mf).scale = Vector3(0.6, 0.95, 1.25)
		Parts.box(root, 0.045, 0.025, 0.13, light, s * 0.07, 0.0125, -0.04, ml)
	var pivot := Parts.group(root, 0, 0.09, -0.11, "pivot")
	# tułów (z przednimi łapkami)
	var body := Parts.group(pivot, 0, 0.04, 0.1, "body")
	Parts.ico(body, 0.12, fur, 0, 0, 0, 1, mf).scale = Vector3(0.9, 0.85, 1.3)
	Parts.ico(body, 0.09, light, 0, -0.045, 0.04, 0, ml).scale = Vector3(0.85, 0.6, 1.25)
	for s in [-1.0, 1.0]:
		Parts.box(body, 0.035, 0.08, 0.045, light, s * 0.05, -0.09, 0.11, ml)
	# ogonek – biały pompon
	var tail := Parts.group(pivot, 0, 0.08, -0.075, "tail")
	Parts.ico(tail, 0.035, lighten(light, 0.5), 0, 0, 0, 0, _plain(lighten(light, 0.5)))
	# głowa
	var head := Parts.group(pivot, 0, 0.12, 0.27, "head")
	Parts.ico(head, 0.072, fur, 0, 0, 0, 1, mf).scale = Vector3(0.95, 0.9, 1.12)
	Parts.ico(head, 0.04, light, 0, -0.025, 0.06, 0, ml).scale = Vector3(1.1, 0.8, 0.9)
	Parts.ico(head, 0.012, 0xe8a0a0, 0, -0.005, 0.098, 0, _plain(0xe8a0a0))
	for s in [-1.0, 1.0]:
		Parts.ico(head, 0.014, Pal.c("eye"), s * 0.05, 0.018, 0.045, 0, _plain(Pal.c("eye")))
	# uszy: earL/earR to oś obrotu (u nasady), w środku „orient” – ucho stojące albo opadające (baran francuski)
	var orients: Array = []
	var ears: Array = []
	for s in [1.0, -1.0]:
		var ear := Parts.group(head, s * (0.05 if lop else 0.028), 0.045 if lop else 0.05, -0.015, "earL" if s > 0.0 else "earR")
		var orient := Parts.group(ear)
		orient.rotation = Vector3(0.15, 0, -s * 2.55) if lop else Vector3(-0.18, 0, -s * 0.16)
		var ln := 0.075 if lop else 0.065
		Parts.ico(orient, 0.03, fur, 0, ln, 0, 0, mf).scale = Vector3(0.75, ln / 0.03, 0.38)
		Parts.ico(orient, 0.022, 0xe8b4a8, 0, ln * 0.95, 0.008, 0, _plain(0xe8b4a8)).scale = Vector3(0.6, (ln * 0.85) / 0.022, 0.3)
		orients.append(orient)
		ears.append(ear)
	var k := (1.6 if bool(o.get("giant", false)) else 1.0) * (0.5 if bool(o.get("kit", false)) else 1.0)
	root.scale = Vector3(k, k, k)
	# każda ruchoma część scalona osobno (mniej wywołań rysowania)
	for g in [root, body, head, tail] + orients:
		_compact(g)
	root.set_meta("parts", {"pivot": pivot, "body": body, "head": head, "earL": ears[0], "earR": ears[1], "tail": tail})
	return root


## Scala bezpośrednie bryły grupy w jedną siatkę z kolorami w wierzchołkach (jak mergeStatic(g, {shallow}) w JS).
static func _compact(g: Node3D) -> void:
	var items: Array = []
	for c in g.get_children():
		if c is MeshInstance3D:
			var mi: MeshInstance3D = c
			var col: Color = mi.material_override.get_meta("plain_color", Color.WHITE) if mi.material_override != null else Color.WHITE
			items.append([mi.mesh, mi.transform, col])
			g.remove_child(mi)
			mi.queue_free()
	if items.is_empty():
		return
	var m := MeshInstance3D.new()
	m.name = "merged"
	m.mesh = S.merge(items)
	m.material_override = Mat.baked({"snow": 0.0})
	g.add_child(m)


## Królik do sceny: kopia wspólnego wzoru danej odmiany (kolor, baran, olbrzym, młode) – siatki i materiały
## są wspólne dla wszystkich kopii (pamięć karty graficznej nie rośnie z liczbą królików).
static func make_rabbit_shared(o: Dictionary) -> Node3D:
	var key := JSON.stringify([o.get("body"), o.get("belly"), bool(o.get("lop", false)), bool(o.get("giant", false)), bool(o.get("kit", false))])
	if not _rabbit_tpl.has(key):
		var t := make_rabbit(o)
		t.remove_meta("parts")
		_rabbit_tpl[key] = t
	var tpl: Node3D = _rabbit_tpl[key]
	var r: Node3D = tpl.duplicate()
	var pivot: Node3D = r.get_node("pivot")
	var head: Node3D = pivot.get_node("head")
	r.set_meta("parts", {"pivot": pivot, "body": pivot.get_node("body"), "head": head, "earL": head.get_node("earL"), "earR": head.get_node("earR"), "tail": pivot.get_node("tail")})
	return r


# ---------------------------------------------------------------------------
# KRÓLICZARNIA (klatki / zagroda z wybiegiem / duża króliczarnia)
# ---------------------------------------------------------------------------

## Siatka druciana: przezroczysta płaszczyzna + kilka prętów. Płaszczyzna w XY, patrzy w +Z.
static func _wire_panel(parent: Node3D, w: float, h: float, x: float, y: float, z: float, rot_y: float = 0.0, bars: bool = true) -> Node3D:
	var g := Parts.group(parent, x, y, z)
	g.rotation.y = rot_y
	var plane := _mesh(g, Geo.plane(w, h), _wire_mat())
	plane.rotation.x = PI / 2.0
	plane.set_meta("keep", true)
	_no_shadow(plane)
	if bars:
		var n := maxi(2, int(round(w / 0.16)))
		for i in range(1, n):
			_box(g, 0.012, h, 0.012, 0xa9b0b6, -w / 2.0 + (i * w) / n, 0, 0)
	return g


## Drewniany domek dla królików: deski, dach dwuspadowy, otwór z rampką od frontu (+Z).
static func _rabbit_house(g: Node3D, w: float, d: float, h: float, zc: float, wall: int, roof: int, color: Variant, windows: int) -> Dictionary:
	var base := 0.18
	for p in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		_box(g, 0.3, base, 0.3, Pal.c("stoneDark"), p[0] * (w / 2.0 - 0.2), base / 2.0, zc + p[1] * (d / 2.0 - 0.2))
	_box(g, w, h, d, Pal.planks(wall), 0, base + h / 2.0, zc)
	var boards := int(round(h / 0.3))
	for i in boards:
		_box(g, w + 0.02, 0.04, d + 0.02, darken(wall, 0.18), 0, base + 0.25 + i * 0.3, zc)
	for p in [[-w / 2.0, -d / 2.0], [w / 2.0, -d / 2.0], [-w / 2.0, d / 2.0], [w / 2.0, d / 2.0]]:
		_box(g, 0.12, h, 0.12, Pal.c("white"), p[0], base + h / 2.0, zc + p[1])
	var rh := d * 0.4
	Parts.gable(g, w, d, rh, Pal.planks(wall), 0, base + h, zc)
	_roof(g, w, d, rh, roof, {"overhang": 0.22, "thickness": 0.12}, base + h, zc)
	# otwór (wyjście na wybieg) z rampką
	var front := zc + d / 2.0
	_box(g, 0.42, 0.36, 0.04, 0x4a3426, 0, base + 0.2, front + 0.01)
	_box(g, 0.42, 0.04, 0.55, Pal.c("plank"), 0, base / 2.0 + 0.03, front + 0.25).rotation.x = 0.32
	# drzwiczki dla gospodarza i okienka
	_box(g, 0.8, h * 0.75, 0.06, Pal.c("woodDark"), -w / 2.0 + 0.7, base + h * 0.4, front + 0.03)
	for i in windows:
		var wx := w / 2.0 - 0.6 - i * 1.1
		_box(g, 0.5, 0.36, 0.05, Pal.c("white"), wx, base + h * 0.65, front + 0.02)
		Parts.box(g, 0.4, 0.28, 0.06, null, wx, base + h * 0.65, front + 0.03, Mat.window_mat(i))
	if color != null:
		_box(g, 0.4, 0.24, 0.05, hex(color), 0, base + h * 0.7, front + 0.03)
	return {"front": front, "top": base + h + rh}


## Niski płot z siatką wokół wybiegu (bok od domku jest zamknięty ścianą domku).
static func _run_fence(g: Node3D, x0: float, x1: float, z0: float, z1: float, house_w: float, height: float = 0.7) -> void:
	var side := func(ax: float, az: float, bx: float, bz: float, gate_at: float) -> void:
		var ln := Vector2(bx - ax, bz - az).length()
		var n := maxi(1, int(round(ln / 1.2)))
		var ang := atan2(bz - az, bx - ax)
		for k in n + 1:
			_box(g, 0.1, height + 0.1, 0.1, Pal.c("woodDark"), ax + (bx - ax) * k / n, (height + 0.1) / 2.0, az + (bz - az) * k / n)
		var mx := (ax + bx) / 2.0
		var mz := (az + bz) / 2.0
		for ry in [0.08, height - 0.04]:
			_box(g, ln, 0.06, 0.05, Pal.c("woodLight"), mx, ry, mz).rotation.y = -ang
		_wire_panel(g, ln, height - 0.1, mx, height / 2.0, mz, -ang, false)
		if gate_at >= 0.0:
			# furtka – rama z deskami na ukos
			var gate := Parts.group(g, ax + (bx - ax) * gate_at, 0, az + (bz - az) * gate_at + 0.04)
			gate.rotation.y = -ang
			_box(gate, 0.9, 0.07, 0.06, Pal.c("wood"), 0, 0.12, 0)
			_box(gate, 0.9, 0.07, 0.06, Pal.c("wood"), 0, height - 0.06, 0)
			for s in [-0.42, 0.42]:
				_box(gate, 0.07, height - 0.1, 0.06, Pal.c("wood"), s, height / 2.0, 0)
			_box(gate, 0.06, Vector2(0.84, height - 0.2).length(), 0.05, Pal.c("wood"), 0, height / 2.0, 0.01).rotation.z = atan2(0.84, height - 0.2)
	side.call(x0, z1, x1, z1, 0.5) # front z furtką
	side.call(x0, z0, x0, z1, -1.0)
	side.call(x1, z0, x1, z1, -1.0)
	# tył wybiegu poza szerokością domku
	if house_w < x1 - x0 - 0.2:
		side.call(x0, z0, -house_w / 2.0, z0, -1.0)
		side.call(house_w / 2.0, z0, x1, z0, -1.0)


## Kryjówka na wybiegu: skrzynka z okrągłym wejściem i płaskim daszkiem.
static func _hide_box(g: Node3D, x: float, z: float, rot_y: float = 0.0, s: float = 1.0) -> void:
	var b := Parts.group(g, x, 0, z)
	b.rotation.y = rot_y
	_box(b, 0.7 * s, 0.38 * s, 0.45 * s, Pal.c("woodLight"), 0, 0.19 * s, 0)
	_box(b, 0.8 * s, 0.05 * s, 0.55 * s, Pal.c("woodDark"), 0, 0.41 * s, 0)
	_mesh(b, S.circle(0.11 * s, 8), _plain(0x4a3426), 0, 0.15 * s, 0.226 * s)


## Miska z wodą i paśnik z sianem.
static func _bowl_and_hay(g: Node3D, x: float, z: float) -> void:
	_cyl(g, 0.16, 0.13, 0.08, 0x8a8f96, x, 0.04, z, 8)
	_cyl(g, 0.13, 0.13, 0.01, Pal.c("water"), x, 0.075, z, 8)
	_box(g, 0.6, 0.25, 0.3, Pal.c("woodLight"), x + 0.6, 0.18, z)
	_box(g, 0.52, 0.12, 0.24, Pal.c("straw"), x + 0.6, 0.32, z)


## Króliczarnia. Poziom 1 – klatki na nóżkach, 2 – domek z wybiegiem, 3 – duża króliczarnia.
## meta "run" = {x, z, w, d, minX, maxX, minZ, maxZ, y} – wnętrze wybiegu; "compartments" – przegródki klatek (poziom 1);
## "door" = {x, z} – miejsce, z którego króliki wychodzą; "size" = {w, d, h}.
static func make_hutch(o: Dictionary) -> Node3D:
	var level := int(float(o.get("level", 1)))
	var color: Variant = o.get("color")
	var g := Node3D.new()
	if level <= 1:
		# --- klatki na nóżkach: 2 przegródki, siatka z przodu, daszek pulpitowy ---
		var cw: float = o.get("w", 2.4) if o.get("w") != null else 2.4
		var cd: float = o.get("d", 1.2) if o.get("d") != null else 1.2
		var ch: float = o.get("h", 1.3) if o.get("h") != null else 1.3
		var legs := 0.5
		var cage_h := ch - legs - 0.22
		var floor_y := legs + 0.05
		for x in [-cw / 2.0 + 0.08, 0.0, cw / 2.0 - 0.08]:
			for z in [-cd / 2.0 + 0.08, cd / 2.0 - 0.08]:
				_box(g, 0.1, legs, 0.1, Pal.c("woodDark"), x, legs / 2.0, z)
		_box(g, cw, 0.08, cd, Pal.c("woodDark"), 0, legs + 0.01, 0)
		_box(g, cw, cage_h, 0.06, Pal.c("wood"), 0, floor_y + cage_h / 2.0, -cd / 2.0 + 0.03)
		for x in [-cw / 2.0 + 0.03, 0.0, cw / 2.0 - 0.03]:
			_box(g, 0.06, cage_h, cd, Pal.c("wood"), x, floor_y + cage_h / 2.0, 0)
		# ściółka
		_box(g, cw - 0.1, 0.04, cd - 0.1, Pal.c("straw"), 0, floor_y + 0.02, 0)
		# fronty z siatką i ramą (dwie przegródki)
		for s in [-1.0, 1.0]:
			var fx: float = (s * cw) / 4.0
			_wire_panel(g, cw / 2.0 - 0.16, cage_h - 0.12, fx, floor_y + cage_h / 2.0, cd / 2.0 - 0.02)
			_box(g, cw / 2.0 - 0.06, 0.06, 0.06, Pal.c("woodLight"), fx, floor_y + 0.03, cd / 2.0)
			_box(g, cw / 2.0 - 0.06, 0.06, 0.06, Pal.c("woodLight"), fx, floor_y + cage_h - 0.03, cd / 2.0)
			for e in [-1.0, 1.0]:
				_box(g, 0.06, cage_h, 0.06, Pal.c("woodLight"), fx + (e * (cw / 2.0 - 0.12)) / 2.0, floor_y + cage_h / 2.0, cd / 2.0)
			_box(g, 0.04, 0.08, 0.03, 0xe8c060, fx + cw / 4.0 - 0.12, floor_y + cage_h / 2.0, cd / 2.0 + 0.04)
			# miska w każdej przegródce
			_cyl(g, 0.09, 0.07, 0.05, 0x8a8f96, fx - 0.25, floor_y + 0.06, -0.15, 8)
		# daszek pulpitowy (wyżej z tyłu), z okapem
		_box(g, cw + 0.3, 0.07, cd + 0.35, hex(color if color != null else 0x8f5a46), 0, floor_y + cage_h + 0.12, 0.05).rotation.x = 0.16
		_box(g, cw, 0.12, 0.06, Pal.c("wood"), 0, floor_y + cage_h + 0.06, -cd / 2.0 + 0.03)
		# kostka siana obok
		_box(g, 0.5, 0.35, 0.45, Pal.c("straw"), cw / 2.0 + 0.35, 0.18, 0.1)
		_box(g, 0.52, 0.37, 0.03, 0xc9a24a, cw / 2.0 + 0.35, 0.18, 0.2)
		g.set_meta("run", {"x": 0.0, "z": 0.0, "w": cw - 0.2, "d": cd - 0.2, "minX": -cw / 2.0 + 0.1, "maxX": cw / 2.0 - 0.1, "minZ": -cd / 2.0 + 0.1, "maxZ": cd / 2.0 - 0.1, "y": floor_y + 0.04})
		var comps: Array = []
		for s in [-1.0, 1.0]:
			comps.append({"x": (s * cw) / 4.0, "z": 0.0, "w": cw / 2.0 - 0.15, "d": cd - 0.2, "y": floor_y + 0.04})
		g.set_meta("compartments", comps)
		g.set_meta("door", {"x": 0.0, "z": cd / 2.0 + 0.45})
		g.set_meta("size", {"w": cw + 0.9, "d": cd, "h": floor_y + cage_h + 0.25})
		return g

	# --- poziom 2 i 3: domek z tyłu, wybieg z przodu (+Z) ---
	var big := level >= 3
	var hw: float = o.get("w") if o.get("w") != null else (4.5 if big else 3.0)
	var hd: float = o.get("d") if o.get("d") != null else (2.2 if big else 1.6)
	var hh: float = o.get("h") if o.get("h") != null else (1.9 if big else 1.5)
	var run_w := 8.0 if big else 6.0
	var run_d := 5.5 if big else 4.0
	var total := hd + run_d
	var back := -total / 2.0
	var zc := back + hd / 2.0
	var house := _rabbit_house(g, hw, hd, hh, zc, 0xc99a6a if big else 0xd4a676, 0xa8473a if big else 0xb5543d, color, 2 if big else 1)
	var front: float = house.front
	var x0 := -run_w / 2.0
	var x1 := run_w / 2.0
	var z1 := front + run_d
	_run_fence(g, x0, x1, front, z1, hw)
	_hide_box(g, x1 - 0.8, z1 - 0.7, -0.4)
	_bowl_and_hay(g, x0 + 0.6, front + 0.7)
	if big:
		_hide_box(g, x0 + 1.0, z1 - 0.9, 0.5, 1.2)
		# tunel do zabawy (pół rury)
		var tube := _mesh(g, S.cyl_arc(0.22, 0.22, 1.2, 8, true, 0.0, PI, true), Mat.of(Pal.col(0xd9a441)), 0.8, 0, front + 2.6)
		tube.rotation = Vector3(0, 0.3, PI / 2.0)
	# trawa na wybiegu (płaska łata) – żeby wybieg odróżniał się od podwórka
	var patch := _mesh(g, Geo.plane(run_w - 0.15, run_d - 0.15), Mat.of(Pal.col(0x86bd5e), {"snow": 1.0, "ground": 1.0}), 0, 0.015, front + run_d / 2.0)
	_no_shadow(patch)
	var m := 0.12
	g.set_meta("run", {"x": 0.0, "z": front + run_d / 2.0, "w": run_w - 2.0 * m, "d": run_d - 2.0 * m, "minX": x0 + m, "maxX": x1 - m, "minZ": front + m, "maxZ": z1 - m, "y": 0.0})
	g.set_meta("door", {"x": 0.0, "z": front + 0.6})
	g.set_meta("size", {"w": run_w, "d": total, "h": house.top})
	return g


# ---------------------------------------------------------------------------
# ULE I PASIEKA
# ---------------------------------------------------------------------------

## Malowany ul (na nóżkach), wylotek z daszkiem i półką od frontu (+Z).
## roof: "gable" (domyślnie) | "flat" | kolor daszku; level 1..3 – liczba korpusów (nadstawek).
## meta "entrance" – lokalna pozycja wylotka (stąd wylatują pszczoły).
static func make_hive(o: Dictionary) -> Node3D:
	var g := Node3D.new()
	var c := hex(o.get("color", "#5b8fc9") if o.get("color") != null else "#5b8fc9")
	var trim := lighten(c, 0.55)
	var roof: Variant = o.get("roof")
	var flat: bool = roof is String and roof == "flat"
	var rc: Color
	if o.get("roofColor") != null:
		rc = hex(o.roofColor)
	elif roof != null and not (roof is String and (roof == "flat" or roof == "gable")):
		rc = hex(roof)
	else:
		rc = Pal.col(0xa9b0b6) if flat else Pal.col(0xa8473a)
	var W := 0.52
	var D := 0.5
	var legs := 0.2
	for p in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		_box(g, 0.05, legs, 0.05, Pal.c("woodDark"), p[0] * 0.24, legs / 2.0, p[1] * 0.22)
	_box(g, 0.6, 0.04, 0.58, Pal.c("wood"), 0, legs + 0.02, 0.02)
	var y := legs + 0.04
	# dennica z wylotkiem
	_box(g, W, 0.05, D, darken(c, 0.15), 0, y + 0.025, 0)
	y += 0.05
	var entrance_y := y + 0.02
	# korpusy: najniższy wyższy (gniazdo), wyżej niższe nadstawki
	var level := clampi(int(float(o.get("level", 1) if o.get("level") != null else 1)), 1, 3)
	for i in level:
		var bh := 0.38 if i == 0 else 0.2
		_box(g, W, bh, D, c, 0, y + bh / 2.0, 0)
		_box(g, W + 0.02, 0.025, D + 0.02, trim, 0, y + bh - 0.012, 0)
		# uchwyty po bokach
		for s in [-1.0, 1.0]:
			_box(g, 0.03, 0.04, 0.16, darken(c, 0.25), s * (W / 2.0 + 0.012), y + bh * 0.62, 0)
		if i == 0:
			# ludowy motyw na froncie: romb i dwie kropki
			_box(g, 0.1, 0.1, 0.012, trim, 0, y + bh * 0.62, D / 2.0 + 0.006).rotation.z = PI / 4.0
			for s in [-1.0, 1.0]:
				_box(g, 0.035, 0.035, 0.012, trim, s * 0.12, y + bh * 0.62, D / 2.0 + 0.006)
		y += bh
	# wylotek (ciemna szczelina) + półka do lądowania
	_box(g, 0.26, 0.025, 0.02, 0x4a3426, 0, entrance_y, D / 2.0 + 0.002)
	_box(g, 0.32, 0.018, 0.12, lighten(Pal.c("wood"), 0.2), 0, entrance_y - 0.02, D / 2.0 + 0.05).rotation.x = 0.18
	# daszek
	if flat:
		_box(g, W + 0.1, 0.06, D + 0.1, rc, 0, y + 0.03, 0)
		y += 0.06
	else:
		_box(g, W + 0.04, 0.04, D + 0.04, trim, 0, y + 0.02, 0)
		_roof(g, W, D, 0.13, rc, {"overhang": 0.05, "thickness": 0.035}, y + 0.03)
		Parts.gable(g, W, D, 0.13, c, 0, y + 0.03, 0)
		y += 0.2
	g.set_meta("entrance", Vector3(0, entrance_y, D / 2.0 + 0.06))
	g.set_meta("size", {"w": 0.6, "d": 0.6, "h": y})
	return g


## Ul w opakowaniu ze skalą (rejestr "hive"): kolor z ziarna, skala 1.2.
static func make_hive_wrapped(o: Dictionary) -> Node3D:
	var oo := o.duplicate()
	if oo.get("color") == null:
		oo["color"] = HIVE_COLORS[absi(int(float(o.get("seed", 0) if o.get("seed") != null else 0))) % HIVE_COLORS.size()]
	var g := make_hive(oo)
	var s: float = float(o.get("scale", 1.2)) if o.get("scale") != null else 1.2
	var wrap := Node3D.new()
	g.scale = Vector3(s, s, s)
	wrap.add_child(g)
	var sz: Dictionary = g.get_meta("size")
	wrap.set_meta("entrance", (g.get_meta("entrance") as Vector3) * s)
	wrap.set_meta("size", {"w": sz.w * s, "d": sz.d * s, "h": sz.h * s})
	return wrap


## Pawilon pszczeli na kołach: drewniana budka z rzędem kolorowych wylotków po długim boku (+Z).
## meta "entrances" – lokalne pozycje wylotków.
static func make_bee_pavilion(o: Dictionary) -> Node3D:
	var g := Node3D.new()
	var wall := hex(o.get("color", 0xc4925e) if o.get("color") != null else 0xc4925e)
	var roof := hex(o.get("roof", 0x6e8f5a) if o.get("roof") != null else 0x6e8f5a)
	var hives := int(float(o.get("hives", 8) if o.get("hives") != null else 8))
	var W := 4.4
	var D := 2.0
	var fl := 0.62
	var H := 1.2
	# podwozie i koła
	_box(g, W - 0.3, 0.12, D - 0.3, Pal.c("woodDark"), 0, fl - 0.08, 0)
	for x in [-W / 2.0 + 0.8, W / 2.0 - 0.8]:
		_box(g, 0.08, 0.08, D - 0.1, 0x5a5048, x, 0.34, 0)
		for s in [-1.0, 1.0]:
			_cyl(g, 0.34, 0.34, 0.12, 0x8a5a3c, x, 0.34, s * (D / 2.0 - 0.02), 10).rotation.x = PI / 2.0
			_cyl(g, 0.08, 0.08, 0.14, 0x5a5048, x, 0.34, s * (D / 2.0 - 0.02), 6).rotation.x = PI / 2.0
	# dyszel
	_box(g, 1.1, 0.07, 0.07, Pal.c("woodDark"), -W / 2.0 - 0.45, 0.42, 0).rotation.z = -0.25
	# ściany z deskami
	_box(g, W, H, D, Pal.planks(wall), 0, fl + H / 2.0, 0)
	for i in int(round(H / 0.25)):
		_box(g, W + 0.02, 0.035, D + 0.02, darken(wall, 0.15), 0, fl + 0.12 + i * 0.25, 0)
	for p in [[-W / 2.0, -D / 2.0], [W / 2.0, -D / 2.0], [-W / 2.0, D / 2.0], [W / 2.0, D / 2.0]]:
		_box(g, 0.1, H, 0.1, Pal.c("white"), p[0], fl + H / 2.0, p[1])
	var rh := 0.55
	Parts.gable(g, W, D, rh, Pal.planks(wall), 0, fl + H, 0)
	_roof(g, W, D, rh, roof, {"overhang": 0.2, "thickness": 0.1}, fl + H)
	# drzwi na końcu (+X) ze schodkiem i okienko (-X)
	_box(g, 0.06, 1.05, 0.7, Pal.c("woodDark"), W / 2.0 + 0.03, fl + 0.55, 0)
	_box(g, 0.3, 0.1, 0.6, Pal.c("woodLight"), W / 2.0 + 0.25, fl - 0.25, 0)
	_box(g, 0.05, 0.4, 0.5, Pal.c("white"), -W / 2.0 - 0.02, fl + 0.75, 0)
	Parts.box(g, 0.06, 0.32, 0.42, null, -W / 2.0 - 0.03, fl + 0.75, 0, Mat.window_mat(1))
	# rząd kolorowych „drzwiczek” uli z wylotkami
	var entrances: Array = []
	var step := (W - 0.5) / hives
	for i in hives:
		var x := -W / 2.0 + 0.25 + step * (i + 0.5)
		var c := hex(HIVE_COLORS[i % HIVE_COLORS.size()])
		_box(g, step - 0.08, 0.5, 0.04, c, x, fl + 0.42, D / 2.0 + 0.02)
		_box(g, 0.08, 0.08, 0.01, lighten(c, 0.55), x, fl + 0.52, D / 2.0 + 0.045).rotation.z = PI / 4.0
		var ey := fl + 0.24
		_box(g, 0.2, 0.025, 0.02, 0x4a3426, x, ey, D / 2.0 + 0.045)
		_box(g, 0.24, 0.018, 0.1, lighten(Pal.c("wood"), 0.2), x, ey - 0.02, D / 2.0 + 0.09).rotation.x = 0.18
		entrances.append(Vector3(x, ey, D / 2.0 + 0.12))
	g.set_meta("entrances", entrances)
	g.set_meta("door", Vector3(W / 2.0 + 0.6, 0, 0))
	g.set_meta("size", {"w": W + 0.5, "d": D + 0.4, "h": fl + H + rh + 0.15})
	return g


## Miodarka: stalowa beczka na nóżkach, korba na górze, kranik z przodu. meta "spinner" – obracać wokół Y.
static func make_honey_extractor(_o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var steel := 0xc9cdd2
	var legs := 0.2
	for i in 3:
		var a := (i / 3.0) * TAU + PI / 6.0
		_cyl(g, 0.02, 0.025, legs + 0.05, 0x8a8f96, sin(a) * 0.24, (legs + 0.05) / 2.0, cos(a) * 0.24, 5, _plain(0x8a8f96))
	_cyl(g, 0.3, 0.22, 0.1, steel, 0, legs + 0.05, 0, 12, _plain(steel))
	_cyl(g, 0.3, 0.3, 0.58, steel, 0, legs + 0.39, 0, 12, _plain(steel))
	_mesh(g, S.torus(0.3, 0.018, 4, 12), _plain(0xdde1e5), 0, legs + 0.68, 0).rotation.x = PI / 2.0
	# obręcze
	for y in [legs + 0.22, legs + 0.5]:
		_mesh(g, S.torus(0.302, 0.012, 3, 12), _plain(0xa9b0b6), 0, y, 0).rotation.x = PI / 2.0
	# pokrywa i belka z przekładnią
	_cyl(g, 0.29, 0.29, 0.02, 0xdde1e5, 0, legs + 0.69, 0, 12, _plain(0xdde1e5))
	_box(g, 0.66, 0.04, 0.08, 0x8a8f96, 0, legs + 0.72, 0, _plain(0x8a8f96))
	_cyl(g, 0.06, 0.07, 0.08, 0x5f7f8f, 0, legs + 0.78, 0, 8, _plain(0x5f7f8f))
	# kranik z przodu (+Z) przy dnie
	_cyl(g, 0.025, 0.025, 0.12, steel, 0, legs + 0.14, 0.34, 6, _plain(0xa9b0b6)).rotation.x = PI / 2.0
	_cyl(g, 0.02, 0.025, 0.05, 0xa9b0b6, 0, legs + 0.11, 0.39, 6, _plain(0xa9b0b6))
	_box(g, 0.08, 0.015, 0.02, 0xc9573f, 0, legs + 0.18, 0.37, _plain(0xc9573f))
	# korba (obraca się)
	var spinner := Parts.group(g, 0, legs + 0.82, 0, "spinner")
	_cyl(spinner, 0.015, 0.015, 0.06, 0x8a8f96, 0, 0.01, 0, 5, _plain(0x8a8f96))
	_box(spinner, 0.2, 0.025, 0.03, 0x8a8f96, 0.1, 0.04, 0, _plain(0x8a8f96))
	_cyl(spinner, 0.02, 0.02, 0.1, 0x8a5a3c, 0.19, 0.1, 0, 6, _plain(0x8a5a3c))
	spinner.set_meta("keep", true)
	g.set_meta("spinner", spinner)
	g.set_meta("size", {"w": 0.66, "d": 0.7, "h": legs + 0.97})
	return g


## Słoik miodu (≈ 12 cm): bursztynowy miód, zakrętka (czerwona).
static func make_jar(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var honey := hex(o.get("honey", 0xe0a030) if o.get("honey") != null else 0xe0a030)
	var lid := hex(o.get("lid", 0xc9573f) if o.get("lid") != null else 0xc9573f)
	_cyl(g, 0.045, 0.045, 0.085, honey, 0, 0.0425, 0, 8, Mat.plain(honey, {"specular": 0.6, "roughness": 0.35}))
	_cyl(g, 0.038, 0.045, 0.012, lighten(honey, 0.3), 0, 0.091, 0, 8, _plain(lighten(honey, 0.3)))
	_cyl(g, 0.048, 0.048, 0.022, lid, 0, 0.108, 0, 8, _plain(lid))
	_box(g, 0.07, 0.03, 0.002, Pal.c("cream"), 0, 0.045, 0.045, _plain(Pal.c("cream")))
	g.set_meta("size", {"w": 0.096, "d": 0.096, "h": 0.12})
	return g


# ---------------------------------------------------------------------------
# PRZYDROŻNY STRAGAN
# ---------------------------------------------------------------------------

## Drewniany stragan przy drodze: daszek, stół ze słoikami miodu i skrzynką jabłek, szyld (≈ 2 × 1.2 × 2 m).
## meta "goods" – grupy towarów (honey, fruit, pear, veg); widok pokazuje tylko to, co leży na stoisku.
static func make_road_stand(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var roof := hex(o.get("roof", 0xb5543d) if o.get("roof") != null else 0xb5543d)
	var rnd := seeded(o.get("seed", 1), 3)
	var W := 2.0
	var D := 1.1
	# słupki (tylne wyższe – daszek pulpitowy)
	for p in [[-W / 2.0 + 0.06, -D / 2.0 + 0.06, 2.0], [W / 2.0 - 0.06, -D / 2.0 + 0.06, 2.0], [-W / 2.0 + 0.06, D / 2.0 - 0.06, 1.75], [W / 2.0 - 0.06, D / 2.0 - 0.06, 1.75]]:
		_box(g, 0.09, p[2], 0.09, Pal.c("woodDark"), p[0], p[2] / 2.0, p[1])
	_box(g, W + 0.3, 0.06, D + 0.35, roof, 0, 1.92, 0.05).rotation.x = 0.22
	# falbanka pod daszkiem
	for i in 6:
		_box(g, 0.34, 0.14, 0.03, Pal.c("white") if i % 2 == 1 else roof, -W / 2.0 + 0.17 + i * 0.37, 1.7, D / 2.0 + 0.17).rotation.x = 0.1
	# stół i deski z przodu
	_box(g, W, 0.06, D, Pal.c("woodLight"), 0, 0.85, 0)
	_box(g, W, 0.75, 0.05, Pal.c("plank"), 0, 0.45, D / 2.0 - 0.02)
	for i in 4:
		_box(g, 0.035, 0.75, 0.06, Pal.c("wood"), -W / 2.0 + 0.25 + i * 0.5, 0.45, D / 2.0)
	# szyld nad stołem (od frontu): kremowa deska z napisem
	_box(g, 1.5, 0.36, 0.04, Pal.c("cream"), 0, 1.42, D / 2.0 - 0.02)
	var lbl := Parts.sign_label(g, "MIÓD · JABŁKA", 0, 1.42, D / 2.0 + 0.005, 60, Color("#7d4a2a"))
	lbl.pixel_size = 0.0022
	lbl.outline_size = 0
	lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lbl.set_meta("keep", true)
	# towary w osobnych grupach – widok pokazuje tylko to, co leży na stoisku
	var goods := {}
	var group := func(gname: String) -> Node3D:
		var gg := Parts.group(g, 0, 0, 0, "goods-" + gname)
		goods[gname] = gg
		return gg
	# słoiki miodu
	var honey: Node3D = group.call("honey")
	for i in 7:
		var jar := make_jar({"lid": 0x6aa36a if i % 3 == 0 else 0xc9573f})
		jar.position = Vector3(-0.85 + (i % 4) * 0.15, 0.88, 0.25 - floorf(i / 4.0) * 0.16)
		honey.add_child(jar)
	# skrzynka z jabłkami (też śliwki i wiśnie – owoce z sadu)
	var fruit: Node3D = group.call("fruit")
	_box(fruit, 0.5, 0.14, 0.36, Pal.c("woodLight"), 0.45, 0.95, 0.12)
	for i in 8:
		var red := rnd.next() < 0.7
		var yy := 1.05 + (rnd.next() - 0.5) * 0.02
		Parts.ico(fruit, 0.045, null, 0.3 + (i % 4) * 0.1, yy, 0.04 + floorf(i / 4.0) * 0.14, 0, _plain(0xd8473a if red else 0xb9c94e))
	# koszyk z gruszkami
	var pears: Node3D = group.call("pear")
	_cyl(pears, 0.16, 0.12, 0.12, 0xc99a6a, 0.0, 0.94, -0.25, 8)
	for i in 4:
		Parts.ico(pears, 0.04, null, -0.05 + (i % 2) * 0.1, 1.02, -0.3 + floorf(i / 2.0) * 0.1, 0, _plain(0xc9cf5a)).scale = Vector3(1, 1.3, 1)
	# skrzynka z warzywami (marchew, rzodkiewka, sałata)
	var veg: Node3D = group.call("veg")
	_box(veg, 0.42, 0.12, 0.3, Pal.c("woodLight"), -0.55, 0.94, -0.28)
	for i in 6:
		var c: int = [0xe8913a, 0xd8476a, 0x9ccc6c][i % 3]
		var v := Parts.ico(veg, 0.05, null, -0.68 + (i % 3) * 0.13, 1.02, -0.34 + floorf(i / 3.0) * 0.12, 0, _plain(c))
		v.scale = Vector3(1, 0.6 if i % 3 == 0 else 1.0, 2.0 if i % 3 == 0 else 1.0)
	_box(g, 0.2, 0.14, 0.02, Pal.c("cream"), 0.8, 0.97, 0.38).rotation.x = -0.3
	# każda grupa scalona osobno i nietykana przez scalanie całego modelu (keep) – da się ją chować
	for gname in goods:
		var gg: Node3D = goods[gname]
		MeshKit.merge_static(gg, false, false)
		gg.set_meta("keep", true)
	g.set_meta("goods", goods)
	g.set_meta("size", {"w": W + 0.3, "d": D + 0.35, "h": 2.05})
	return g


# ---------------------------------------------------------------------------
# DRZEWA OWOCOWE
# ---------------------------------------------------------------------------

## Drzewo owocowe (jabłoń, grusza, śliwa, wiśnia), lipa albo akacja.
## age 0..1 – młode (0.4 wielkości) → dojrzałe; unripe – owoce jeszcze zielone (widok przebudowuje drzewo, gdy dojrzeją).
## meta: trunk, leaves (korona), blossom (kwiaty – wiosna), fruit (owoce; u lipy – kwiaty lipy), bare (gałązki bez liści),
## litter (liście na ziemi – jesień; dodatek Godota), crown {y, r, ry} (w skali drzewa), size.
static func make_fruit_tree(o: Dictionary) -> Node3D:
	var kind: String = str(o.get("kind", "apple")) if o.get("kind") != null else "apple"
	var k: Dictionary = TREE_KINDS.get(kind, TREE_KINDS.apple)
	var rnd := seeded(o.get("seed", 1), kind.length())
	var g := Node3D.new()
	var R: float = k.crown
	var ksy: float = k.sy
	var trunk_h: float = k.trunk
	var cy := trunk_h + R * ksy * 0.75
	var top := cy + R * ksy
	var max_h := top + (0.6 if kind == "lime" else 0.2)
	var wind := 0.03

	# pień z trzema konarami
	var items: Array = [[Geo.cyl(0.1 * (R / 1.4), 0.17 * (R / 1.4), trunk_h + 0.4, 5, true), S.xf(0, (trunk_h + 0.4) / 2.0, 0)]]
	for i in 3:
		var a := (i / 3.0) * TAU + rnd.next() * 0.8
		var ln := R * 0.7
		items.append([Geo.cyl(0.035 * (R / 1.4), 0.07 * (R / 1.4), ln, 4, true),
			S.xf(cos(a) * ln * 0.3, trunk_h + 0.2 + ln * 0.4, sin(a) * ln * 0.3, 1, 1, 1, sin(a) * 0.7, 0, -cos(a) * 0.7)])
	var trunk := _mesh(g, S.merge(items), sway_mat(Pal.c("trunk"), 0.01, max_h))
	trunk.name = "trunk"

	# korona: duża bryła + 3 mniejsze wokół (ziarno przesuwa je trochę)
	var blobs: Array = [{"x": 0.0, "y": cy, "z": 0.0, "r": R, "sy": ksy}]
	for i in 3:
		var a := (i / 3.0) * TAU + rnd.next() * 1.2
		var r := R * (0.55 + rnd.next() * 0.15)
		var by := cy + (rnd.next() - 0.6) * R * 0.5
		blobs.append({"x": cos(a) * R * 0.6, "y": by, "z": sin(a) * R * 0.6, "r": r, "sy": ksy * 0.9})
	if kind == "lime":
		blobs.append({"x": 0.0, "y": cy + R * ksy * 0.55, "z": 0.0, "r": R * 0.6, "sy": 1.0})
	var leaf_items: Array = []
	for b in blobs:
		leaf_items.append([Geo.ico(b.r, 0), S.xf(b.x, b.y, b.z, 1, b.sy, 1, 0, rnd.next() * PI)])
	var leaf_col: Variant = o.get("leafColor") if o.get("leafColor") != null else k.leaf
	var leaves := _mesh(g, S.merge(leaf_items), sway_mat(leaf_col, wind, max_h, {"foliage": 1.0, "snow": 0.9}))
	leaves.name = "leaves"
	leaves.set_meta("keep", true)

	# punkt na powierzchni korony (lekko na zewnątrz), raczej z boku i z góry
	var surface := func(out: float) -> Vector3:
		var b: Dictionary = blobs[0] if rnd.next() < 0.55 else blobs[1 + int(floor(rnd.next() * 3.0))]
		var a := rnd.next() * TAU
		var v := -0.45 + rnd.next() * 1.2
		var hh := sqrt(maxf(0.0, 1.0 - minf(1.0, v * v)))
		return Vector3(b.x + cos(a) * hh * b.r * out, b.y + v * b.r * b.sy * out, b.z + sin(a) * hh * b.r * out)

	# kwiaty (wiosna) – gęste białe/różowe kępki: korona „obsypana” kwiatami
	var blossom: Node3D
	if k.blossom != null:
		var bi: Array = []
		for i in 64:
			var p: Vector3 = surface.call(0.99)
			var sz := R * (0.065 + rnd.next() * 0.045)
			var ry := rnd.next() * PI
			var rx := rnd.next() * 0.6
			bi.append([S.octa(sz), S.xf(p.x, p.y, p.z, 1, 0.75, 1, rx, ry, 0)])
		blossom = _no_shadow(_mesh(g, S.merge(bi), sway_mat(k.blossom, wind, max_h, {"specular": 0.3})))
	else:
		blossom = Parts.group(g)
	blossom.name = "blossom"
	blossom.set_meta("keep", true)

	# owoce (u lipy – jasnożółte kwiaty)
	var fruits: Array = k.fruit
	var ripe_color: int = fruits[int(floor(rnd.next() * fruits.size()))]
	var fruit_color := Pal.col(UNRIPE).lerp(Pal.col(ripe_color), 0.25) if bool(o.get("unripe", false)) and kind != "lime" else Pal.col(ripe_color)
	var fi: Array = []
	var count := 12 if kind == "lime" else (10 if kind == "cherry" else 14)
	# owoce trochę większe niż w JS – na makiecie widać je z daleka
	var fr: float = float(k.fr) * 1.45
	for i in count:
		var p: Vector3 = surface.call(0.97)
		var ry := rnd.next() * PI
		var rx := (rnd.next() - 0.5) * 0.4
		fi.append([S.octa(fr), S.xf(p.x, p.y, p.z, 1, k.fsy, 1, rx, ry, 0)])
		if kind == "cherry" and i % 2 == 0:
			fi.append([S.octa(fr), S.xf(p.x + 0.08, p.y - 0.04, p.z + 0.03)])
	var fruit := _no_shadow(_mesh(g, S.merge(fi), sway_mat(fruit_color, wind, max_h, {"specular": 0.45, "roughness": 0.5})))
	fruit.name = "fruit"
	fruit.set_meta("keep", true)

	# gałązki bez liści (zima) – widok pokazuje je, gdy chowa koronę; śnieg osiada na gałęziach
	var ti: Array = []
	for i in 5:
		var a := (i / 5.0) * TAU + rnd.next() * 0.6
		var ln := R * (0.8 + rnd.next() * 0.3)
		ti.append([Geo.cyl(0.015, 0.04, ln, 3, true), S.xf(cos(a) * ln * 0.35, cy - R * 0.1 + ln * 0.3, sin(a) * ln * 0.35, 1, 1, 1, sin(a) * 0.8, 0, -cos(a) * 0.8)])
	var bare := _mesh(g, S.merge(ti), sway_mat(Pal.c("trunk"), wind, max_h, {"snow": 0.6}))
	bare.name = "bare"
	bare.visible = false
	bare.set_meta("keep", true)

	# dodatek Godota: więcej drobnych gałązek (zimą korona nie wygląda na „patyk z pięcioma rózgami”)
	var extra := seeded(o.get("seed", 1), 17)
	var ti2: Array = []
	for i in 7:
		var a := (i / 7.0) * TAU + extra.next() * 0.8
		var ln := R * (0.45 + extra.next() * 0.25)
		var r0 := R * (0.25 + extra.next() * 0.25)
		ti2.append([Geo.cyl(0.008, 0.022, ln, 3, true), S.xf(cos(a) * r0, cy + R * 0.1 + extra.next() * R * 0.3, sin(a) * r0, 1, 1, 1, sin(a) * 1.0, 0, -cos(a) * 1.0)])
	var bare2 := MeshInstance3D.new()
	bare2.mesh = S.merge(ti2)
	bare2.material_override = sway_mat(Pal.c("trunk"), wind, max_h, {"snow": 0.6})
	bare.add_child(bare2)

	# dodatek Godota: opadłe liście pod drzewem (jesień) – drobne płatki w odcieniach rdzy, złota i czerwieni
	var lc := [Pal.col(0xd98a32), Pal.col(0xc9573f), Pal.col(0xe8b84a), Pal.col(0xb5703a)]
	var li: Array = []
	for i in 46:
		var a := extra.next() * TAU
		var rr := R * sqrt(extra.next()) * 1.05
		li.append([Geo.box(0.16, 0.012, 0.1), S.xf(cos(a) * rr, 0.02 + extra.next() * 0.02, sin(a) * rr, 1, 1, 1, 0, extra.next() * PI, 0), lc[i % lc.size()]])
	var litter := _no_shadow(_mesh(g, S.merge(li), Mat.baked({"snow": 1.0})))
	litter.name = "litter"
	litter.visible = false
	litter.set_meta("keep", true)

	var s := 0.4 + 0.6 * clampf(float(o.get("age", 1.0) if o.get("age") != null else 1.0), 0.0, 1.0)
	g.scale = Vector3(s, s, s)
	g.set_meta("trunk", trunk)
	g.set_meta("leaves", leaves)
	g.set_meta("blossom", blossom)
	g.set_meta("fruit", fruit)
	g.set_meta("bare", bare)
	g.set_meta("litter", litter)
	g.set_meta("kind", kind)
	# środek i promień korony (już w skali drzewa) – np. żeby powiesić rój pod konarem
	g.set_meta("crown", {"y": cy * s, "r": R * s, "ry": R * ksy * s})
	g.set_meta("size", {"w": 2.0 * R * 1.6 * s, "d": 2.0 * R * 1.6 * s, "h": max_h * s})
	return g


# ---------------------------------------------------------------------------
# OGRÓD: SZKLARNIA FOLIOWA, GRZĄDKA, KONEWKA
# ---------------------------------------------------------------------------

## Tunel foliowy: łuki wzdłuż długości (Z), mleczna folia, drzwi od frontu (+Z). Środek pusty.
static func make_polytunnel(o: Dictionary = {}) -> Node3D:
	var w: float = float(o.get("w", 4.4))
	var d: float = float(o.get("d", 8.4))
	var h: float = float(o.get("h", 2.4))
	var g := Node3D.new()
	var r := w / 2.0
	var sy := h / r
	# folia: połowa walca (oś wzdłuż Z), rozciągnięta do wysokości h
	var foil_t := Transform3D(Basis.from_scale(Vector3(1, sy, 1)) * Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO)
	var foil := _mesh(g, S.transformed("foil|%s|%s|%s" % [w, d, h], S.cyl_arc(r, r, d, 14, true, PI / 2.0, PI, true), foil_t), _foil_mat())
	foil.set_meta("keep", true)
	foil.sorting_offset = 1.0
	_no_shadow(foil)
	# ściany szczytowe (półkola)
	var end_mesh := S.transformed("foilEnd|%s|%s" % [r, sy], S.circle(r, 14, 0.0, PI, true), Transform3D(Basis.from_scale(Vector3(1, sy, 1)), Vector3.ZERO))
	for s in [-1.0, 1.0]:
		var e := _mesh(g, end_mesh, _foil_mat(), 0, 0, s * d / 2.0)
		e.set_meta("keep", true)
		_no_shadow(e)
	# łuki (rurki) co ok. 1.4 m
	var n := maxi(2, int(round(d / 1.4)))
	var hoop := S.transformed("hoop|%s|%s" % [r, sy], S.torus(r, 0.035, 3, 12, PI), Transform3D(Basis.from_scale(Vector3(1, sy, 1)), Vector3.ZERO))
	for i in n + 1:
		_mesh(g, hoop, Mat.of(Pal.col(0xdde1e5)), 0, 0, -d / 2.0 + (i * d) / n)
	# rurka w kalenicy i deski u dołu
	_box(g, 0.05, 0.05, d, 0xdde1e5, 0, h, 0)
	for s in [-1.0, 1.0]:
		_box(g, 0.06, 0.18, d + 0.06, Pal.c("wood"), s * (r - 0.02), 0.09, 0)
	# drzwi od frontu: drewniana rama
	var dz := d / 2.0 + 0.02
	var dh := minf(1.95, h - 0.25)
	for s in [-1.0, 1.0]:
		_box(g, 0.08, dh, 0.08, Pal.c("woodLight"), s * 0.5, dh / 2.0, dz)
	_box(g, 1.08, 0.08, 0.08, Pal.c("woodLight"), 0, dh, dz)
	_box(g, 1.0, 0.06, 0.05, Pal.c("woodLight"), 0, dh * 0.5, dz + 0.02)
	_box(g, 0.05, Vector2(0.92, dh * 0.5).length(), 0.04, Pal.c("woodLight"), 0, dh * 0.25, dz + 0.03).rotation.z = atan2(0.92, dh * 0.5)
	g.set_meta("door", Vector3(0, 0, d / 2.0 + 0.5))
	g.set_meta("inside", {"x": 0.0, "z": 0.0, "w": w - 0.4, "d": d - 0.4})
	g.set_meta("size", {"w": w, "d": d, "h": h})
	return g


## Podniesiona grządka: rama z desek wokół kwadratu size × size (bez ziemi – ziemię rysuje widok).
static func make_garden_bed(o: Dictionary = {}) -> Node3D:
	var size: float = float(o.get("size", 2.0))
	var height: float = float(o.get("height", 0.15))
	var c := hex(o.get("color", Pal.c("plank")) if o.get("color") != null else Pal.c("plank"))
	var g := Node3D.new()
	var t := 0.06
	var half := size / 2.0 + t / 2.0
	_box(g, size + 2.0 * t, height, t, c, 0, height / 2.0, half)
	_box(g, size + 2.0 * t, height, t, c, 0, height / 2.0, -half)
	_box(g, t, height, size, c, half, height / 2.0, 0)
	_box(g, t, height, size, c, -half, height / 2.0, 0)
	for p in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		_box(g, t + 0.02, height + 0.05, t + 0.02, Pal.c("woodDark"), p[0] * half, (height + 0.05) / 2.0, p[1] * half)
	g.set_meta("size", {"w": size + 2.0 * t, "d": size + 2.0 * t, "h": height})
	g.set_meta("inner", {"x": 0.0, "z": 0.0, "w": size, "d": size})
	return g


## Konewka (≈ 0.35 m): zielona albo ocynkowana (color: "#b8bec4"). Dzióbek w stronę +Z.
static func make_watering_can(o: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	var g := Parts.group(root)
	g.scale = Vector3(0.75, 0.75, 0.75)
	var c := hex(o.get("color", "#6aa36a") if o.get("color") != null else "#6aa36a")
	var m := _plain(c)
	var dark := _plain(darken(c, 0.2))
	_cyl(g, 0.09, 0.1, 0.2, c, 0, 0.1, 0, 10, m)
	_cyl(g, 0.06, 0.09, 0.04, c, 0, 0.22, -0.01, 10, m)
	_cyl(g, 0.045, 0.045, 0.02, c, 0, 0.245, -0.02, 8, dark)
	# dzióbek
	_cyl(g, 0.012, 0.022, 0.26, c, 0, 0.16, 0.17, 6, m).rotation.x = 0.95
	_cyl(g, 0.035, 0.015, 0.04, c, 0, 0.245, 0.285, 8, dark).rotation.x = 0.95
	# pałąk u góry i uchwyt z tyłu
	_mesh(g, S.torus(0.08, 0.01, 3, 8, PI), m, 0, 0.23, -0.02).rotation.y = PI / 2.0
	_mesh(g, S.torus(0.05, 0.01, 3, 6, PI), m, 0, 0.12, -0.1).rotation = Vector3(0, PI / 2.0, -PI / 2.0)
	root.set_meta("size", {"w": 0.15, "d": 0.36, "h": 0.24})
	return root


# ---------------------------------------------------------------------------
# STARA STODOŁA (RUINA)
# ---------------------------------------------------------------------------

## Zrujnowana stodoła (≈ 7 × 5 × 4 m): brakujące deski, zapadnięty dach z dziurami, szare drewno, deska na ziemi.
static func make_ruined_barn(o: Dictionary = {}) -> Node3D:
	var w: float = float(o.get("w", 7.0))
	var d: float = float(o.get("d", 5.0))
	var g := Node3D.new()
	var rnd := seeded(o.get("seed", 7), 11)
	var greys := [0x9a948a, 0x8a847a, 0xa39d92, 0x7f786e]
	var grey := func() -> int: return greys[int(floor(rnd.next() * greys.size()))]
	var H := 2.5
	var base := 0.25
	var rh := 1.25
	# podmurówka z kamieni
	for s in [-1.0, 1.0]:
		_box(g, w + 0.2, base, 0.3, Pal.c("stoneDark"), 0, base / 2.0, s * d / 2.0)
		_box(g, 0.3, base, d, Pal.c("stoneDark"), s * w / 2.0, base / 2.0, 0)
	# klepisko w środku
	_no_shadow(_mesh(g, Geo.plane(w - 0.2, d - 0.2), Mat.of(Pal.col(0x8a7a62)), 0, 0.02, 0))
	# narożne słupy i belka oczepowa (jedna lekko przekrzywiona)
	for p in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		_box(g, 0.2, H, 0.2, 0x6f6a64, (p[0] * w) / 2.0, base + H / 2.0, (p[1] * d) / 2.0)
	for s in [-1.0, 1.0]:
		var beam := _box(g, w, 0.16, 0.16, 0x6f6a64, 0, base + H, (s * d) / 2.0)
		if s < 0.0:
			beam.rotation.z = 0.02
	# deski pionowe – co któraś brakuje albo jest ułamana
	var plank_w := 0.32
	var wall_planks := func(ln: float, fixed: float, along_x: bool, side_sign: float, door_half: float) -> void:
		var n := int(floor(ln / plank_w))
		for i in n:
			var t := -ln / 2.0 + plank_w * (i + 0.5)
			if absf(t) < door_half:
				continue
			var r := rnd.next()
			if r < 0.16:
				continue # brak deski
			var hh := H * (0.35 + rnd.next() * 0.4) if r < 0.3 else H
			var x := t if along_x else fixed
			var z := fixed if along_x else t
			var p := _box(g, plank_w - 0.03 if along_x else 0.05, hh, 0.05 if along_x else plank_w - 0.03, grey.call(), x, base + hh / 2.0, z)
			if r > 0.92:
				var tilt := (rnd.next() - 0.5) * 0.12
				if along_x:
					p.rotation.z = tilt
				else:
					p.rotation.x = tilt
			if along_x:
				p.position.z += side_sign * 0.02
			else:
				p.position.x += side_sign * 0.02
	wall_planks.call(w, -d / 2.0, true, -1.0, 0.0)
	wall_planks.call(w, d / 2.0, true, 1.0, 1.4) # od frontu otwór po wrotach
	wall_planks.call(d, -w / 2.0, false, -1.0, 0.0)
	wall_planks.call(d, w / 2.0, false, 1.0, 0.0)
	# szczyty – cienkie trójkąty (jeden z dziurą)
	for s in [-1.0, 1.0]:
		Parts.gable(g, 0.06, d, rh, Pal.col(grey.call()), (s * w) / 2.0, base + H, 0)
	_box(g, 0.08, 0.4, 0.6, 0x4a3f36, w / 2.0 + 0.01, base + H + 0.45, 0.3)
	# dach: deski wzdłuż spadku, w środku zapadnięty, część brakuje
	var half := d / 2.0
	var theta := atan2(rh, half)
	var slope := Vector2(half, rh).length()
	var over := 0.3
	var strip_w := 0.5
	var n_strips := int(round((w + 0.4) / strip_w))
	var roof_greys := [0x6f6a64, 0x7a746c, 0x666a5a, 0x7f8a6a]
	for s in [1.0, -1.0]:
		for i in n_strips:
			var x := -(w + 0.4) / 2.0 + strip_w * (i + 0.5)
			var u := x / (w / 2.0)
			var r := rnd.next()
			# dziury: na froncie większa w środku, z tyłu pojedyncze
			if (s > 0.0 and absf(u + 0.15) < 0.22 and r < 0.85) or r < 0.1:
				continue
			var sag := 0.16 * maxf(0.0, 1.0 - u * u)
			var th := theta + sag
			var ln := (0.55 + rnd.next() * 0.3 if r < 0.25 else 1.0) * (slope + over)
			var col: int = roof_greys[int(floor(rnd.next() * roof_greys.size()))]
			# górny koniec deski przy kalenicy; deska opada w stronę okapu
			var ridge_y := base + H + rh - sag * 1.2
			var strip := _box(g, strip_w - 0.04, 0.08, ln, col, x, ridge_y - sin(th) * (ln / 2.0) + 0.06, s * cos(th) * (ln / 2.0))
			strip.rotation.x = s * th
		# krokwie (widać je przez dziury)
		for i in 6:
			var x := -w / 2.0 + 0.3 + (i * (w - 0.6)) / 5.0
			var u := x / (w / 2.0)
			var sag := 0.16 * maxf(0.0, 1.0 - u * u)
			var th := theta + sag
			_box(g, 0.1, 0.12, slope, 0x5f5a54, x, base + H + rh - sag * 1.2 - sin(th) * (slope / 2.0) - 0.02, s * cos(th) * (slope / 2.0)).rotation.x = s * th
	# kalenica (przegięta w środku)
	for sd in [-1.0, 1.0]:
		_box(g, w / 2.0, 0.14, 0.18, 0x5f5a54, (sd * w) / 4.0, base + H + rh - 0.1, 0).rotation.z = sd * 0.06
	# jedno skrzydło wrót wisi krzywo, drugie leży na ziemi
	var wing := Parts.group(g, -1.4, base, d / 2.0 + 0.06)
	wing.rotation = Vector3(0, 0.7, -0.06)
	_box(wing, 1.3, 2.2, 0.08, grey.call(), 0.65, 1.1, 0)
	_box(g, 1.3, 0.08, 2.0, grey.call(), 1.7, 0.05, d / 2.0 + 0.75).rotation.y = 0.35
	# deska oparta o ścianę i kilka na ziemi
	_box(g, 0.28, 2.4, 0.05, grey.call(), -w / 2.0 - 0.35, 1.1, -0.8).rotation.z = -0.3
	for i in 3:
		var pw := 1.4 + rnd.next() * 0.6
		var col: int = grey.call()
		var px := -1.0 + i * 1.3 + rnd.next() * 0.3
		var pz := -d / 2.0 - 0.35 - rnd.next() * 0.2
		_box(g, pw, 0.05, 0.25, col, px, 0.03 + i * 0.02, pz).rotation.y = (rnd.next() - 0.5) * 0.8
	# pokrzywy i chwasty pod ścianami
	for i in 7:
		var a := rnd.next() * TAU
		var wr := 0.25 + rnd.next() * 0.2
		var wc := 0x6a9a4a if rnd.next() < 0.5 else 0x7fa856
		var weed := Parts.ico(g, wr, null, 0, 0.15, 0, 0, Mat.of(Pal.col(wc), {"snow": 1.0, "foliage": 0.8}))
		weed.scale = Vector3(1, 0.8, 1)
		var on_x := rnd.next() < 0.5
		weed.position = Vector3((w / 2.0 + 0.3) * signf(cos(a)) if on_x else cos(a) * w * 0.45, 0.15, sin(a) * d * 0.45 if on_x else (d / 2.0 + 0.3) * signf(sin(a)))
	g.set_meta("door", Vector3(0, 0, d / 2.0 + 0.8))
	g.set_meta("size", {"w": w, "d": d, "h": base + H + rh})
	return g


# ---------------------------------------------------------------------------
# STAW
# ---------------------------------------------------------------------------

## Woda stawu: przezroczysta, z drobnymi falami (światło migocze) – zimą zamarza (jaśniejsza, matowa).
static func water_mat() -> ShaderMaterial:
	if _water_mat != null:
		return _water_mat
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
global uniform float snow_amount;
uniform vec4 water_color : source_color = vec4(0.435, 0.765, 0.847, 1.0);
uniform vec4 ice_color : source_color = vec4(0.86, 0.93, 0.96, 1.0);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float ice = clamp(snow_amount * 1.4, 0.0, 1.0);
	vec3 n = normalize(vec3(sin(wpos.x * 2.3 + TIME * 1.1) * 0.05 + sin(wpos.z * 3.7 - TIME * 0.7) * 0.03, 1.0,
		cos(wpos.z * 2.1 + TIME * 0.9) * 0.05 + cos(wpos.x * 3.3 + TIME * 1.3) * 0.03));
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), ice));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(water_color.rgb, ice_color.rgb, ice);
	ROUGHNESS = mix(0.12, 0.6, ice);
	SPECULAR = 0.6;
	ALPHA = mix(0.8, 0.95, ice);
	RIM = 0.25;
}
"""
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = sh
	_water_mat.set_shader_parameter("water_color", Pal.c("water"))
	return _water_mat


## Mały, nieregularny staw (płaski): woda na y≈0.02, błotnisty brzeg, kamienie, trzcina i pałki. meta "water" – tafla.
static func make_pond(o: Dictionary = {}) -> Node3D:
	var w: float = float(o.get("w", 7.0))
	var d: float = float(o.get("d", 5.0))
	var g := Node3D.new()
	var rnd := seeded(o.get("seed", 3), 5)
	var N := 16
	var rad: Array = []
	for i in N:
		rad.append(0.86 + rnd.next() * 0.14)
	var outline := func(k: float) -> ArrayMesh:
		var pts := PackedVector2Array()
		for i in N:
			var a := (float(i) / N) * TAU
			var r: float = rad[i] * k
			# ShapeGeometry w XY obrócona o -90° wokół X: (x, y) → (x, -y) na ziemi
			pts.append(Vector2(cos(a) * (w / 2.0) * r, -sin(a) * (d / 2.0) * r))
		return S.flat_poly(pts)
	_no_shadow(_mesh(g, outline.call(1.0), Mat.of(Pal.col(0x8a6a4a), {"snow": 1.0}), 0, 0.008, 0))
	_no_shadow(_mesh(g, outline.call(0.55), Mat.of(Pal.c("waterDeep"), {"snow": 0.0}), 0, 0.012, 0))
	var water := _no_shadow(_mesh(g, outline.call(0.86), water_mat(), 0, 0.02, 0))
	water.set_meta("keep", true)
	# kamienie na brzegu
	for i in 11:
		var t := rnd.next()
		var a := t * TAU
		var idx := int(floor(t * N)) % N
		var r: float = rad[idx] * (0.9 + rnd.next() * 0.08)
		var s := 0.18 + rnd.next() * 0.18
		var c := Pal.c("stone") if rnd.next() < 0.5 else Pal.c("stoneDark")
		var st := Parts.ico(g, s, null, cos(a) * (w / 2.0) * r, s * 0.15, sin(a) * (d / 2.0) * r, 0, Mat.of(c, {"snow": 1.0}))
		st.scale = Vector3(1.2, 0.45, 1)
		st.rotation.y = rnd.next() * PI
	# trzcina i pałki – dwie kępy na brzegu (kołyszą się)
	var reeds: Array = []
	var cats: Array = []
	var c1 := 0.6 + rnd.next() * 0.5
	var c2 := 3.4 + rnd.next() * 0.6
	for ca in [c1, c2]:
		var idx := int(floor((ca / TAU) * N)) % N
		var cx: float = cos(ca) * (w / 2.0) * rad[idx] * 0.88
		var cz: float = sin(ca) * (d / 2.0) * rad[idx] * 0.88
		for i in 7:
			var x := cx + (rnd.next() - 0.5) * 0.8
			var z := cz + (rnd.next() - 0.5) * 0.6
			var h := 0.9 + rnd.next() * 0.6
			var rx := (rnd.next() - 0.5) * 0.25
			var rz := (rnd.next() - 0.5) * 0.25
			reeds.append([Geo.cone(0.03, h, 3), S.xf(x, h / 2.0, z, 1, 1, 1, rx, 0, rz)])
			if i % 2 == 0:
				cats.append([Geo.cyl(0.035, 0.035, 0.18, 5), S.xf(x, h * 0.82, z)])
	var max_h := 1.6
	_no_shadow(_mesh(g, S.merge(reeds), sway_mat(0x6f9a4a, 0.08, max_h, {"foliage": 0.8, "snow": 0.5})))
	_no_shadow(_mesh(g, S.merge(cats), sway_mat(0x7d5236, 0.08, max_h)))
	# liście grzybieni
	for i in 3:
		var a := rnd.next() * TAU
		var pad := _no_shadow(_mesh(g, S.cyl_arc(0.22, 0.22, 0.01, 7, false, 0.3, PI * 1.8), _plain(0x5d9e48), cos(a) * w * 0.22, 0.026, sin(a) * d * 0.22))
		pad.rotation.y = rnd.next() * PI
		pad.set_meta("keep", true)
	g.set_meta("water", water)
	g.set_meta("size", {"w": w, "d": d, "h": max_h})
	return g


# ---------------------------------------------------------------------------
# WIADRO Z RESZTKAMI
# ---------------------------------------------------------------------------

## Wiadro z resztkami z kuchni (obierki, liście kapusty, ogryzki) – „resztki dla świnki”.
static func make_scraps_bucket(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var c := hex(o.get("color", 0xb8bec4) if o.get("color") != null else 0xb8bec4)
	_cyl(g, 0.14, 0.11, 0.26, c, 0, 0.13, 0, 10, Mat.plain(c, {"specular": 0.5, "roughness": 0.45}))
	_mesh(g, S.torus(0.14, 0.012, 3, 10), _plain(lighten(c, 0.2)), 0, 0.26, 0).rotation.x = PI / 2.0
	_cyl(g, 0.13, 0.13, 0.02, 0x9a7a52, 0, 0.25, 0, 10, _plain(0x9a7a52))
	# obierki i resztki
	var bits := [
		[0xe8913a, 0.05, 0.28, 0.02, 0.6], [0xe8913a, -0.04, 0.29, -0.05, -0.4], [0xe0c27a, -0.06, 0.28, 0.05, 1.2],
		[0xe0c27a, 0.02, 0.3, -0.02, 0.2], [0x8cc265, 0.0, 0.3, 0.06, 0.9], [0x9ccc6c, -0.07, 0.29, -0.01, 2.1],
		[0xd8473a, 0.06, 0.3, -0.05, 0.0], [0xc99a6a, 0.04, 0.31, 0.03, 1.7],
	]
	for i in bits.size():
		var bt: Array = bits[i]
		var geo: Mesh = Geo.box(0.09, 0.015, 0.025) if i < 4 else (S.octa(0.05) if i < 6 else Geo.ico(0.03, 0))
		var b := _mesh(g, geo, _plain(bt[0]), bt[1], bt[2], bt[3])
		var rot: float = bt[4]
		b.rotation = Vector3(rot * 0.3, rot, rot * 0.2)
		if i >= 4 and i < 6:
			b.scale = Vector3(1, 0.35, 1)
	# pałąk
	_mesh(g, S.torus(0.14, 0.008, 3, 10, PI), _plain(0x8a8f96), 0, 0.26, 0).rotation.y = 0.4
	g.set_meta("size", {"w": 0.28, "d": 0.28, "h": 0.4})
	return g


# ---------------------------------------------------------------------------
# ZAGRODA DLA ŚWINKI
# ---------------------------------------------------------------------------

## Zagroda dla świnki: mała budka z desek (wymiary z buildings.json → pigPen.body), dach pulpitowy kryty słomą,
## wejście od frontu (+Z). Z opcją pen (domyślnie) – też niski płot z żerdzi, błotko i korytko (podgląd budowy).
## W gospodarstwie płot z bramą, koryto i poidło rysuje warstwa gospodarstwa (pen: false), jak przy chlewiku.
static func make_pig_pen(o: Dictionary = {}) -> Node3D:
	var def := _level_def("pigPen", o.get("level", 1))
	var body: Dictionary = def.get("body", {"w": 2.6, "d": 2.0, "h": 1.4})
	var w: float = body.w
	var d: float = body.d
	var h: float = body.h
	var pen: bool = bool(o.get("pen", true)) if o.get("pen") != null else true
	var g := Node3D.new()
	var wall := 0xc99a6a
	var base := 0.12
	_box(g, w + 0.12, base, d + 0.12, Pal.c("stoneDark"), 0, base / 2.0, 0)
	_box(g, w, h, d, wall, 0, base + h / 2.0, 0)
	# pionowe deski (listwy) na froncie i bokach
	var x := -w / 2.0 + 0.2
	while x < w / 2.0:
		_box(g, 0.05, h, d + 0.03, darken(wall, 0.2), x, base + h / 2.0, 0)
		x += 0.32
	var z := -d / 2.0 + 0.2
	while z < d / 2.0:
		_box(g, w + 0.03, h, 0.05, darken(wall, 0.2), 0, base + h / 2.0, z)
		z += 0.32
	for p in [[-w / 2.0, -d / 2.0], [w / 2.0, -d / 2.0], [-w / 2.0, d / 2.0], [w / 2.0, d / 2.0]]:
		_box(g, 0.12, h + 0.05, 0.12, Pal.c("woodDark"), p[0], base + h / 2.0, p[1])
	# tył wyżej: deska pod dachem i trójkąty po bokach (dach pulpitowy opada do przodu)
	var tilt := 0.24
	var rise := tan(tilt) * d
	_box(g, w, rise, 0.08, wall, 0, base + h + rise / 2.0, -d / 2.0 + 0.04)
	var tri := Geo.extrude(PackedVector2Array([Vector2(-d / 2.0, 0), Vector2(d / 2.0, 0), Vector2(d / 2.0, rise)]), 0.06)
	for s in [-1.0, 1.0]:
		_mesh(g, tri, Mat.of(Pal.col(wall)), (s * w) / 2.0 - (0.06 if s > 0.0 else 0.0), base + h, 0).rotation.y = PI / 2.0
	# strzecha: gruba słomiana płyta + ciemniejszy brzeg
	var roof_y := base + h + rise / 2.0 + 0.1
	_box(g, w + 0.5, 0.16, d / cos(tilt) + 0.5, Pal.c("straw"), 0, roof_y, 0.05).rotation.x = tilt
	_box(g, w + 0.52, 0.08, 0.14, 0xc9a24a, 0, roof_y - sin(tilt) * (d / 2.0 + 0.3) - 0.05, d / 2.0 + 0.33).rotation.x = tilt
	# wejście dla świnki + wysypana słoma
	_box(g, 0.85, 0.75, 0.04, 0x4a3426, -w * 0.18, base + 0.38, d / 2.0 + 0.01)
	_box(g, 0.95, 0.06, 0.08, Pal.c("woodDark"), -w * 0.18, base + 0.78, d / 2.0 + 0.03)
	_box(g, 0.9, 0.04, 0.45, Pal.c("straw"), -w * 0.18, 0.04, d / 2.0 + 0.25)
	# tabliczka z serduszkiem (zabawkowo)
	_box(g, 0.42, 0.26, 0.04, Pal.c("cream"), w * 0.25, base + h * 0.62, d / 2.0 + 0.03)
	_box(g, 0.1, 0.1, 0.02, 0xe07a8a, w * 0.25, base + h * 0.62, d / 2.0 + 0.06).rotation.z = PI / 4.0
	if pen:
		# wybieg jak w symulacji: od frontu budki do końca footprintu
		var fp: Array = def.get("footprint", [-2.6, -1.2, 2.6, 4.0])
		var x0: float = fp[0] + 0.4
		var x1: float = fp[2] - 0.4
		var z0 := d / 2.0 + 0.3
		var z1: float = fp[3] - 0.4
		var rails := func(ax: float, az: float, bx: float, bz: float) -> void:
			var ln := Vector2(bx - ax, bz - az).length()
			var n := maxi(1, int(round(ln / 1.1)))
			for k in n + 1:
				_box(g, 0.1, 0.85, 0.1, Pal.c("woodDark"), ax + (bx - ax) * k / n, 0.42, az + (bz - az) * k / n)
			for yy in [0.3, 0.68]:
				_box(g, ln, 0.07, 0.06, Pal.c("woodLight"), (ax + bx) / 2.0, yy, (az + bz) / 2.0).rotation.y = -atan2(bz - az, bx - ax)
		rails.call(x0, z0, x0, z1)
		rails.call(x1, z0, x1, z1)
		rails.call(x0, z1, -0.9, z1)
		rails.call(0.9, z1, x1, z1)
		rails.call(x0, z0, -w / 2.0, z0)
		rails.call(w / 2.0, z0, x1, z0)
		# błotko
		var mud := _no_shadow(_mesh(g, S.circle(1.0, 12), Mat.of(Pal.col(0x7a5238), {"snow": 0.6}), 0.7, 0.03, (z0 + z1) / 2.0 + 0.3))
		mud.rotation.x = -PI / 2.0
		mud.scale = Vector3(1.1, 0.75, 1)
		# korytko z paszą
		_box(g, 1.0, 0.22, 0.42, Pal.c("woodDark"), x0 + 0.8, 0.11, z0 + 0.5)
		_box(g, 0.9, 0.06, 0.3, Pal.c("feed"), x0 + 0.8, 0.2, z0 + 0.5)
	g.set_meta("size", {"w": w, "d": d, "h": base + h + rise + 0.2})
	g.set_meta("door", Vector3(0, 0, d / 2.0 + 0.6))
	return g


# ---------------------------------------------------------------------------
# RÓJ NA GAŁĘZI
# ---------------------------------------------------------------------------

## Rój: „winogrono” pszczół zwisające z gałęzi (początek = miejsce zaczepienia, rój wisi w dół ok. 0,6 m).
## post: true – z suchą tyczką i bocznym konarem (gdy w pobliżu nie ma drzewa); wtedy początek = ziemia.
## branch – długość konara w stronę −X (do pnia drzewa). meta "cluster" – grupa roju (widok nią kołysze), "top" – punkt zaczepienia.
static func make_swarm(o: Dictionary = {}) -> Node3D:
	var post: bool = bool(o.get("post", false))
	var branch: float = float(o.get("branch", 0.0))
	var g := Node3D.new()
	var rnd := seeded(o.get("seed", 5), 13)
	var cluster := Parts.group(null, 0, 0, 0, "cluster")
	var items: Array = []
	var dark := Pal.col(0x6a4a24)
	var amber := Pal.col(0xd9a030)
	for i in 46:
		var v := rnd.next()
		var y := -0.05 - v * 0.6
		# kształt kropli: najszerszy w 1/3 wysokości
		var r := 0.26 * sin(PI * minf(1.0, v * 1.15 + 0.08)) * (0.75 + rnd.next() * 0.3)
		var a := rnd.next() * TAU
		var s := 0.05 + rnd.next() * 0.035
		var ry := rnd.next() * 3.0
		items.append([Geo.ico(s, 0), S.xf(cos(a) * r, y, sin(a) * r, 1, 0.8, 1, 0, ry), amber if i % 3 == 0 else dark])
	_mesh(cluster, S.merge(items), Mat.baked({"snow": 0.0, "specular": 0.4, "roughness": 0.55}))
	var top := Vector3.ZERO
	if post:
		# sucha tyczka z bocznym konarem; rój wisi na końcu konara
		_cyl(g, 0.05, 0.08, 2.4, Pal.c("trunk"), 0, 1.2, 0, 5).rotation.z = 0.04
		_cyl(g, 0.03, 0.05, 0.9, Pal.c("trunk"), 0.4, 2.05, 0, 5).rotation.z = PI / 2.0 - 0.25
		_cyl(g, 0.015, 0.025, 0.35, Pal.c("trunk"), 0.7, 2.25, 0.05, 4).rotation.z = -0.5
		top = Vector3(0.78, 1.98, 0)
	# kawałek gałązki, na której wisi rój
	_cyl(cluster, 0.02, 0.03, 0.5, Pal.c("trunk"), 0, 0.02, 0, 4).rotation.z = PI / 2.0
	if branch > 0.0:
		# konar od pnia: opada lekko ku końcowi, na którym wisi rój
		var ln := Vector2(branch, branch * 0.25).length()
		_cyl(g, 0.035, 0.07, ln, Pal.c("trunk"), -branch / 2.0, branch * 0.125 + 0.02, 0, 5).rotation.z = PI / 2.0 - atan2(branch * 0.25, branch)
	cluster.position = top
	cluster.set_meta("keep", true)
	g.add_child(cluster)
	g.set_meta("cluster", cluster)
	g.set_meta("top", top)
	g.set_meta("size", {"w": 0.6, "d": 0.6, "h": 2.4 if post else 0.7})
	return g
