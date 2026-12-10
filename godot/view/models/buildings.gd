extends RefCounted
## Budynki low-poly wsi (odpowiednik src/view/models/buildings.js): domy, kościółek, sklep, studnia, kapliczka,
## latarnia, ławka, pranie, stragan, tablica ogłoszeń, tabliczki działek i płot.
## (Kurnik, karmnik i busik – w innych plikach modeli.)
##
## Punkty dla innych części widoku zapisujemy w meta węzła (jak userData w JS):
##   "chimney" (Vector3 – komin, dym), "door" (Vector3 – drzwi), "lamp" (materiał lampy), "lamp_pos", "eggs" (grupa jajek),
##   "cloths" (Array – ruchome pranie).
## Płot: make_fence(punkty, opcje) – też jako model Models.create("fence", {"points": [[x, z], ...], ...}).

const COL_GOLD := 0xe8c060


static func register_all() -> void:
	Models.register("house", func(o: Dictionary) -> Node3D: return make_house(o))
	Models.register("church", func(_o: Dictionary) -> Node3D: return make_church())
	Models.register("shop", func(_o: Dictionary) -> Node3D: return make_shop())
	Models.register("well", func(_o: Dictionary) -> Node3D: return make_well())
	Models.register("shrine", func(_o: Dictionary) -> Node3D: return make_shrine())
	Models.register("lantern", func(_o: Dictionary) -> Node3D: return make_lantern())
	Models.register("bench", func(_o: Dictionary) -> Node3D: return make_bench())
	Models.register("laundry", func(_o: Dictionary) -> Node3D: return make_laundry())
	Models.register("stall", func(o: Dictionary) -> Node3D: return make_stall(o))
	Models.register("noticeBoard", func(_o: Dictionary) -> Node3D: return make_notice_board())
	Models.register("farmSign", func(o: Dictionary) -> Node3D: return make_farm_sign(o))
	Models.register("plotSign", func(o: Dictionary) -> Node3D: return make_plot_sign(o))
	Models.register("fence", func(o: Dictionary) -> Node3D: return make_fence(o.get("points", []), o))


## Okno z ramą (i ewentualnie okiennicami). Okno patrzy w +Z.
static func window_part(parent: Node3D, x: float, y: float, z: float, rot_y: float, o: Dictionary = {}) -> Node3D:
	var w: float = o.get("w", 0.62)
	var h: float = o.get("h", 0.72)
	var light: int = o.get("light", 0)
	var shutters: Variant = o.get("shutters")
	var g := Parts.group(parent, x, y, z)
	g.rotation.y = rot_y
	var white := Pal.c("white")
	Parts.box(g, w + 0.16, h + 0.16, 0.08, white)
	Parts.box(g, w, h, 0.1, white, 0, 0, 0.02, Mat.window_mat(light))
	Parts.box(g, w + 0.05, 0.05, 0.12, white, 0, 0, 0.03)
	Parts.box(g, 0.05, h + 0.05, 0.12, white, 0, 0, 0.03)
	Parts.box(g, w + 0.3, 0.08, 0.16, white, 0, -h / 2.0 - 0.1, 0.04)
	if shutters != null:
		Parts.box(g, w * 0.48, h + 0.1, 0.06, shutters, -w * 0.75 - 0.06, 0, 0.02)
		Parts.box(g, w * 0.48, h + 0.1, 0.06, shutters, w * 0.75 + 0.06, 0, 0.02)
		# deseczki na okiennicach – drobny cień, „ręczna robota”
		var dark := Pal.any(shutters).darkened(0.18)
		for s in [-1.0, 1.0]:
			Parts.box(g, w * 0.36, 0.04, 0.07, dark, s * (w * 0.75 + 0.06), h * 0.22, 0.03)
			Parts.box(g, w * 0.36, 0.04, 0.07, dark, s * (w * 0.75 + 0.06), -h * 0.22, 0.03)
	return g


static func door(parent: Node3D, x: float, y: float, z: float, rot_y: float, color: Variant = null, w: float = 0.9, h: float = 1.7) -> Node3D:
	var g := Parts.group(parent, x, y + h / 2.0, z)
	g.rotation.y = rot_y
	var c: Variant = color if color != null else Pal.c("door")
	Parts.box(g, w + 0.18, h + 0.12, 0.08, Pal.c("white"), 0, 0.04, 0)
	Parts.box(g, w, h, 0.12, c, 0, 0, 0.02)
	Parts.box(g, w * 0.8, 0.06, 0.14, Pal.c("woodDark"), 0, h * 0.2, 0.03)
	# płyciny drzwi
	Parts.box(g, w * 0.32, h * 0.3, 0.13, Pal.any(c).darkened(0.12), -w * 0.2, -h * 0.18, 0.025)
	Parts.box(g, w * 0.32, h * 0.3, 0.13, Pal.any(c).darkened(0.12), w * 0.2, -h * 0.18, 0.025)
	Parts.sphere(g, 0.05, COL_GOLD, w * 0.32, 0, 0.1, 6, 4)
	return g


## Dom wiejski. Front (drzwi) w stronę +Z, grzbiet dachu wzdłuż X.
## Opcje: w, d, h, wall, roof, shutters (kolor albo null), light (grupa okien), chimney, porch.
static func make_house(o: Dictionary = {}) -> Node3D:
	var w: float = o.get("w", 5.6)
	var d: float = o.get("d", 4.4)
	var h: float = o.get("h", 2.6)
	var wall: Variant = o.get("wall", Pal.c("walls", 0))
	var roof: Variant = o.get("roof", Pal.c("roofs", 0))
	var shutters: Variant = o.get("shutters")
	var light: int = o.get("light", 0)
	var g := Node3D.new()
	var base := 0.35
	Parts.box(g, w + 0.3, base, d + 0.3, Pal.c("stone"), 0, base / 2.0, 0)
	Parts.box(g, w, h, d, wall, 0, base + h / 2.0, 0)
	# narożniki w kolorze drewna – dom wygląda jak z klocków
	var corner := Pal.any(wall).darkened(0.08)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Parts.box(g, 0.16, h, 0.16, corner, sx * w / 2.0, base + h / 2.0, sz * d / 2.0)
	var rh := d * 0.42
	Parts.gable(g, w, d, rh, wall, 0, base + h, 0)
	var r := Parts.gable_roof(w, d, rh, roof, {"ridge": roof})
	r.position.y = base + h
	g.add_child(r)
	# belka pod dachem
	Parts.box(g, w + 0.1, 0.14, d + 0.1, Pal.c("woodDark"), 0, base + h, 0)

	var wy := base + h * 0.55
	door(g, -w * 0.12, base, d / 2.0 + 0.01, 0.0)
	window_part(g, -w * 0.36, wy, d / 2.0 + 0.02, 0.0, {"light": light, "shutters": shutters})
	window_part(g, w * 0.25, wy, d / 2.0 + 0.02, 0.0, {"light": light + 1, "shutters": shutters})
	window_part(g, -w * 0.25, wy, -d / 2.0 - 0.02, PI, {"light": light + 2})
	window_part(g, w * 0.25, wy, -d / 2.0 - 0.02, PI, {"light": light})
	window_part(g, w / 2.0 + 0.02, wy, 0, PI / 2.0, {"light": light + 1, "w": 0.5})
	window_part(g, -w / 2.0 - 0.02, wy, 0, -PI / 2.0, {"light": light + 2, "w": 0.5})
	# małe okienko na strychu
	window_part(g, w / 2.0 + 0.02, base + h + rh * 0.35, 0, PI / 2.0, {"w": 0.35, "h": 0.4, "light": light + 2})
	# schodek przed drzwiami
	Parts.box(g, 1.3, 0.2, 0.6, Pal.c("stone"), -w * 0.12, 0.1, d / 2.0 + 0.35)

	if o.get("chimney", true):
		var cx := w * 0.28
		var cz := -d * 0.18
		var ch := rh * 0.9 + 0.9
		Parts.box(g, 0.55, ch, 0.55, 0xc07a5a, cx, base + h + ch / 2.0 + 0.1, cz)
		Parts.box(g, 0.7, 0.15, 0.7, 0xa86a50, cx, base + h + ch + 0.15, cz)
		g.set_meta("chimney", Vector3(cx, base + h + ch + 0.3, cz))
	if o.get("porch", false):
		# ławeczka przy domu
		var bench := make_bench()
		bench.position = Vector3(w * 0.05, 0, d / 2.0 + 0.7)
		bench.scale = Vector3.ONE * 0.8
		g.add_child(bench)
	# doniczki z kwiatami pod oknami
	for x in [-w * 0.36, w * 0.25]:
		Parts.box(g, 0.7, 0.18, 0.22, 0xc0704a, x, wy - 0.55, d / 2.0 + 0.16)
		for i in range(-1, 2):
			Parts.ico(g, 0.1, Pal.c("flower", i + 3 + light), x + i * 0.22, wy - 0.4, d / 2.0 + 0.16)
			Parts.ico(g, 0.07, 0x6faa52, x + i * 0.22 + 0.1, wy - 0.44, d / 2.0 + 0.2)
	g.set_meta("door", Vector3(-w * 0.12, 0, d / 2.0 + 0.9))
	return g


static func make_bench() -> Node3D:
	var g := Node3D.new()
	Parts.box(g, 1.6, 0.08, 0.45, Pal.c("woodLight"), 0, 0.45, 0)
	Parts.box(g, 1.6, 0.35, 0.07, Pal.c("woodLight"), 0, 0.7, -0.22)
	for x in [-0.65, 0.65]:
		Parts.box(g, 0.1, 0.45, 0.4, Pal.c("woodDark"), x, 0.22, 0)
	return g


static func make_church() -> Node3D:
	var g := Node3D.new()
	# nawa: dom obrócony tak, by szczyt patrzył w +Z
	var nave_len := 9.0
	var nave_w := 5.4
	var nave := Parts.group(g, 0, 0, -1)
	nave.rotation.y = -PI / 2.0
	var base := 0.4
	var h := 4.0
	Parts.box(nave, nave_len + 0.3, base, nave_w + 0.3, Pal.c("stone"), 0, base / 2.0, 0)
	Parts.box(nave, nave_len, h, nave_w, Pal.c("white"), 0, base + h / 2.0, 0)
	# przypory przy ścianach nawy
	for s in [1.0, -1.0]:
		for x in [-3.9, -1.3, 1.3, 3.9]:
			Parts.box(nave, 0.35, h * 0.7, 0.3, Pal.c("cream"), x, base + h * 0.35, s * (nave_w / 2.0 + 0.12))
	var rh := nave_w * 0.55
	Parts.gable(nave, nave_len, nave_w, rh, Pal.c("white"), 0, base + h, 0)
	var roof := Parts.gable_roof(nave_len, nave_w, rh, 0x6a5a4e, {"overhang": 0.4})
	roof.position.y = base + h
	nave.add_child(roof)
	for s in [1.0, -1.0]:
		for x in [-2.6, 0.0, 2.6]:
			window_part(nave, x, base + h * 0.55, s * (nave_w / 2.0 + 0.02), 0.0 if s > 0 else PI, {"w": 0.6, "h": 1.4, "light": 1})
	# prezbiterium z tyłu
	Parts.box(g, 3.6, 3.2, 3, Pal.c("white"), 0, base + 1.6, -1 - nave_len / 2.0 - 1.3)
	var apse := Parts.cone(g, 2.6, 1.6, 0x6a5a4e, 0, base + 3.2 + 0.8, -1 - nave_len / 2.0 - 1.3, 4)
	apse.rotation.y = PI / 4.0
	# wieża
	var tz := -1 + nave_len / 2.0 + 1.4
	Parts.box(g, 3.2, 0.4, 3.2, Pal.c("stone"), 0, 0.2, tz)
	Parts.box(g, 3, 7.5, 3, Pal.c("cream"), 0, 0.4 + 3.75, tz)
	# gzymsy na wieży
	Parts.box(g, 3.12, 0.14, 3.12, Pal.c("white"), 0, 0.4 + 2.6, tz)
	Parts.box(g, 3.12, 0.14, 3.12, Pal.c("white"), 0, 0.4 + 5.4, tz)
	Parts.box(g, 3.2, 2.2, 3.2, 0x8a6a52, 0, 0.4 + 7.5 + 1.1, tz)
	for i in 4:
		var a := i * PI / 2.0
		var op := Parts.box(g, 0.7, 1.2, 0.1, 0x4a3a30, sin(a) * 1.62, 0.4 + 7.5 + 1.1, tz + cos(a) * 1.62)
		op.rotation.y = a
	var spire := Parts.cone(g, 2.5, 4.6, 0x5f7f6f, 0, 0.4 + 9.7 + 2.3, tz, 4)
	spire.rotation.y = PI / 4.0
	Parts.box(g, 0.12, 1.1, 0.12, COL_GOLD, 0, 0.4 + 9.7 + 4.6 + 0.5, tz)
	Parts.box(g, 0.6, 0.12, 0.12, COL_GOLD, 0, 0.4 + 9.7 + 4.6 + 0.7, tz)
	# zegar na wieży
	var clock := Parts.cyl(g, 0.5, 0.5, 0.1, Pal.c("white"), 0, 6.4, tz + 1.55, 12)
	clock.rotation.x = PI / 2.0
	Parts.box(g, 0.06, 0.4, 0.06, 0x4a3a30, 0, 6.5, tz + 1.62)
	Parts.box(g, 0.3, 0.06, 0.06, 0x4a3a30, 0.12, 6.4, tz + 1.62)
	# okrągłe okienko i drzwi
	door(g, 0, 0.4, tz + 1.51, 0.0, 0x7a4a30, 1.2, 2.3)
	window_part(g, 0, 4.2, tz + 1.52, 0.0, {"w": 0.6, "h": 0.9, "light": 2})
	# schody
	Parts.box(g, 2.2, 0.2, 1, Pal.c("stone"), 0, 0.1, tz + 2)
	g.set_meta("door", Vector3(0, 0, tz + 2.6))
	return g


static func make_shop() -> Node3D:
	var g := make_house({"w": 7.0, "d": 5.0, "h": 3.0, "wall": 0xf5e6a8, "roof": 0xb5543d, "light": 1, "chimney": true})
	# szeroka witryna
	Parts.box(g, 2.4, 1.3, 0.12, 0, 1.6, 0.35 + 1.4, 2.52, Mat.window_mat(0))
	Parts.box(g, 2.6, 0.12, 0.2, Pal.c("white"), 1.6, 0.35 + 0.7, 2.56)
	Parts.box(g, 2.6, 0.12, 0.2, Pal.c("white"), 1.6, 0.35 + 2.1, 2.56)
	Parts.box(g, 0.1, 1.3, 0.16, Pal.c("white"), 1.6, 0.35 + 1.4, 2.56)
	# szyld „SKLEP”: deska, jasne pole z obwódką i napis
	var sy := 0.35 + 3.0 + 0.25
	Parts.box(g, 3.6, 0.85, 0.12, Pal.c("woodDark"), 0, sy, 2.62)
	Parts.box(g, 3.4, 0.68, 0.02, 0xa0402e, 0, sy, 2.69)
	Parts.box(g, 3.25, 0.55, 0.02, 0xf7ecd6, 0, sy, 2.7)
	_label(g, "SKLEP", Vector3(0, sy, 2.72), 96, Color("#a0402e"))
	# markiza w paski (osiem pasów zamiast tekstury)
	var awning := Parts.group(g, 1.6, 0.35 + 2.25, 3.0)
	awning.rotation.x = 0.55
	for i in 8:
		var c: int = 0xe8574a if i % 2 == 0 else 0xfbf3e4
		Parts.box(awning, 0.4, 0.04, 1.2, c, -1.4 + i * 0.4, 0, 0)
		# ząbki na brzegu
		Parts.box(awning, 0.36, 0.16, 0.04, c, -1.4 + i * 0.4, -0.08, 0.6)
	# skrzynki z warzywami
	var crate_colors := [0xe0603a, 0x8cc265, 0xf0c040]
	for i in crate_colors.size():
		var x := 1.0 + i * 0.85
		Parts.box(g, 0.75, 0.45, 0.55, Pal.c("woodLight"), x, 0.23, 3.25)
		Parts.box(g, 0.77, 0.06, 0.57, Pal.c("wood"), x, 0.3, 3.25)
		for k in 4:
			Parts.ico(g, 0.12, crate_colors[i], x - 0.2 + (k % 2) * 0.4, 0.5, 3.12 + floorf(k / 2.0) * 0.25)
	var bench := make_bench()
	bench.position = Vector3(-2.6, 0, 3.1)
	g.add_child(bench)
	return g


static func make_well() -> Node3D:
	var g := Node3D.new()
	# cembrowina: zewnętrzna ściana, wewnętrzna ściana (widoczna od środka), woda w środku, obrzeże
	Parts.mesh(g, Geo.cyl(0.9, 1.0, 0.9, 10, true), Pal.c("stone"), 0, 0.45, 0)
	Parts.mesh(g, _inner_ring(0.82, 0.9, 10), Pal.c("stoneDark"), 0, 0.45, 0)
	Parts.mesh(g, _ring(0.92, 0.12, 10), Pal.c("stoneDark"), 0, 0.9, 0)
	Parts.cyl(g, 0.84, 0.84, 0.04, Pal.c("waterDeep"), 0, 0.4, 0, 10, Mat.plain(Pal.c("waterDeep"), {"roughness": 0.2, "specular": 0.6}))
	for x in [-0.85, 0.85]:
		Parts.box(g, 0.14, 2, 0.14, Pal.c("woodDark"), x, 1, 0)
	Parts.box(g, 1.9, 0.1, 0.1, Pal.c("woodDark"), 0, 1.6, 0)
	# korbka
	Parts.box(g, 0.06, 0.3, 0.06, Pal.c("woodDark"), 1.0, 1.5, 0)
	var roof := Parts.gable_roof(2, 1.4, 0.6, 0xb5543d, {"overhang": 0.15, "thickness": 0.1})
	roof.position.y = 2
	g.add_child(roof)
	Parts.gable(g, 1.8, 1.3, 0.55, Pal.c("woodDark"), 0, 2.0, 0)
	Parts.cyl(g, 0.18, 0.14, 0.26, 0x8a8f96, 0.0, 1.2, 0, 8)
	Parts.box(g, 0.02, 0.4, 0.02, 0xc9c4b8, 0, 1.4, 0)
	return g


## Przydrożna kapliczka – bardzo polski akcent.
static func make_shrine() -> Node3D:
	var g := Node3D.new()
	Parts.box(g, 0.9, 0.3, 0.9, Pal.c("stone"), 0, 0.15, 0)
	Parts.box(g, 0.6, 1.6, 0.6, Pal.c("white"), 0, 1.1, 0)
	Parts.box(g, 0.8, 0.8, 0.8, Pal.c("white"), 0, 2.3, 0)
	Parts.box(g, 0.45, 0.55, 0.1, 0x5b88b5, 0, 2.3, 0.38)
	Parts.box(g, 0.12, 0.3, 0.04, 0xf3e3c3, 0, 2.28, 0.44)
	var roof := Parts.cone(g, 0.75, 0.8, 0x5f7f6f, 0, 3.1, 0, 4)
	roof.rotation.y = PI / 4.0
	Parts.box(g, 0.06, 0.4, 0.06, COL_GOLD, 0, 3.65, 0)
	Parts.box(g, 0.25, 0.06, 0.06, COL_GOLD, 0, 3.7, 0)
	for i in 5:
		Parts.ico(g, 0.12, Pal.c("flower", i), -0.4 + i * 0.2, 0.36, 0.5)
	# znicz przed kapliczką
	Parts.cyl(g, 0.06, 0.07, 0.14, 0xc9573f, 0.25, 0.37, 0.32, 6)
	return g


## Latarnia (świeci nocą – materiał lampy w meta "lamp", punkt światła w "lamp_pos").
static func make_lantern() -> Node3D:
	var g := Node3D.new()
	Parts.cyl(g, 0.06, 0.08, 2.6, 0x5a5048, 0, 1.3, 0, 6)
	Parts.cyl(g, 0.12, 0.14, 0.2, 0x5a5048, 0, 0.1, 0, 6)
	Parts.box(g, 0.6, 0.06, 0.06, 0x5a5048, 0.25, 2.55, 0)
	var lamp_mat := Mat.of(0xfff0c0, {"emission": 0xffc25a, "energy": 0.0, "snow": 0.0})
	var lamp := Parts.box(g, 0.26, 0.34, 0.26, 0xfff0c0, 0.5, 2.35, 0, lamp_mat)
	lamp.set_meta("keep", true)
	var cap := Parts.cone(g, 0.24, 0.18, 0x5a5048, 0.5, 2.6, 0, 4)
	cap.rotation.y = PI / 4.0
	g.set_meta("lamp", lamp_mat)
	g.set_meta("lamp_pos", Vector3(0.5, 2.3, 0))
	return g


## Płot wzdłuż listy punktów ([x, z] albo Vector2). Wysokość terenu z ViewLayout.height_at.
## Opcje: color, postColor, spacing (1.6), height (0.95), closed, gaps: [{"x", "z", "width"}].
static func make_fence(points: Array, o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var color: Variant = o.get("color", Pal.c("woodLight"))
	var post_color: Variant = o.get("postColor", Pal.c("wood"))
	var spacing: float = o.get("spacing", 1.6)
	var height: float = o.get("height", 0.95)
	var gaps: Array = o.get("gaps", [])
	var pts: Array = []
	for p in points:
		pts.append(p if p is Vector2 else Vector2(float(p[0]), float(p[1])))
	if o.get("closed", false) and pts.size() > 0:
		pts.append(pts[0])
	var post_mesh := Geo.box(0.14, height + 0.15, 0.14)
	var post_mat := Mat.of(post_color)
	var rail_mat := Mat.of(color)
	for i in range(pts.size() - 1):
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[i + 1]
		var n := maxi(1, int(round(p0.distance_to(p1) / spacing)))
		for k in n:
			var a := p0.lerp(p1, float(k) / n)
			var b := p0.lerp(p1, float(k + 1) / n)
			if _in_gap(gaps, a) or _in_gap(gaps, (a + b) / 2.0):
				continue
			Parts.mesh(g, post_mesh, post_color, a.x, ViewLayout.height_at(a.x, a.y) - 0.05 + (height + 0.15) / 2.0, a.y, post_mat)
			var seg := a.distance_to(b)
			var ang := atan2(b.y - a.y, b.x - a.x)
			var hy := (ViewLayout.height_at(a.x, a.y) + ViewLayout.height_at(b.x, b.y)) / 2.0
			for ry in [height * 0.4, height * 0.82]:
				var rail := Parts.mesh(g, Geo.box(seg, 0.09, 0.06), color, (a.x + b.x) / 2.0, hy + ry, (a.y + b.y) / 2.0, rail_mat)
				rail.rotation.y = -ang
			if k == n - 1 and not _in_gap(gaps, b):
				Parts.mesh(g, post_mesh, post_color, b.x, ViewLayout.height_at(b.x, b.y) - 0.05 + (height + 0.15) / 2.0, b.y, post_mat)
	return g


static func _in_gap(gaps: Array, p: Vector2) -> bool:
	for gp in gaps:
		if Vector2(float(gp.x), float(gp.z)).distance_to(p) < float(gp.width) / 2.0:
			return true
	return false


## Sznur z praniem – drobny, ale bardzo „wiejski” detal. Ruchome sztuki w meta "cloths".
static func make_laundry() -> Node3D:
	var g := Node3D.new()
	for x in [-2.0, 2.0]:
		Parts.box(g, 0.1, 1.8, 0.1, Pal.c("woodDark"), x, 0.9, 0)
	Parts.box(g, 4, 0.02, 0.02, 0xe0e0e0, 0, 1.7, 0)
	var colors := [0xf7f1e6, 0x8fc9f5, 0xf28fb0, 0xf7d24a, 0xf7f1e6]
	var cloths: Array = []
	for i in colors.size():
		var c := Parts.group(g, -1.5 + i * 0.75, 1.7, 0)
		c.set_meta("keep", true)
		var hh := 0.6 + (i % 2) * 0.15
		Parts.box(c, 0.5, hh, 0.03, colors[i], 0, -hh / 2.0, 0, Mat.plain(colors[i]))
		# klamerki
		Parts.box(c, 0.04, 0.08, 0.05, Pal.c("woodLight"), -0.18, 0.0, 0)
		Parts.box(c, 0.04, 0.08, 0.05, Pal.c("woodLight"), 0.18, 0.0, 0)
		cloths.append(c)
	g.set_meta("cloths", cloths)
	return g


## Stragan na targu: blat, daszek w kolorze gospodarstwa, skrzynki. Meta "eggs" – grupa jajek (widok je pokazuje).
static func make_stall(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var c := _color(o.get("color", "#c9573f"))
	Parts.box(g, 2.4, 0.1, 1.1, Pal.c("woodLight"), 0, 0.9, 0)
	Parts.box(g, 2.4, 0.85, 0.08, Pal.c("wood"), 0, 0.45, 0.5)
	# deski z przodu lady
	for i in 4:
		Parts.box(g, 0.04, 0.8, 0.1, Pal.c("woodDark"), -0.9 + i * 0.6, 0.45, 0.5)
	for xz in [[-1.1, -0.5], [1.1, -0.5], [-1.1, 0.5], [1.1, 0.5]]:
		var tall: bool = xz[1] < 0
		Parts.box(g, 0.1, 2.2 if tall else 1.8, 0.1, Pal.c("woodDark"), xz[0], 1.1 if tall else 0.9, xz[1])
	var awning := Parts.box(g, 2.7, 0.08, 1.5, c, 0, 2.05, 0.05)
	awning.rotation.x = 0.25
	for i in 6:
		var flap := Parts.box(g, 0.42, 0.22, 0.04, Pal.c("white") if i % 2 else c, -1.12 + i * 0.45, 1.78, 0.8)
		flap.rotation.x = 0.25
	var eggs := Parts.group(g, 0, 0.95, 0.05)
	eggs.set_meta("keep", true)
	Parts.box(g, 0.9, 0.12, 0.6, Pal.c("woodLight"), -0.6, 1.0, 0.05)
	g.set_meta("eggs", eggs)
	g.set_meta("color", c)
	return g


## Tablica ogłoszeń przy sklepie (ranking gospodarstw).
static func make_notice_board() -> Node3D:
	var g := Node3D.new()
	for x in [-0.9, 0.9]:
		Parts.box(g, 0.14, 2.2, 0.14, Pal.c("woodDark"), x, 1.1, 0)
	Parts.box(g, 2.1, 1.2, 0.1, Pal.c("wood"), 0, 1.5, 0)
	Parts.box(g, 2.2, 0.08, 0.14, Pal.c("woodDark"), 0, 0.9, 0.02)
	var notes := [0xfbf3e2, 0xf7d24a, 0x9fd0f0, 0xf2b0c0]
	for i in notes.size():
		var note := Parts.box(g, 0.42, 0.5, 0.03, notes[i], -0.7 + i * 0.47, 1.5 + (0.12 if i % 2 else -0.1), 0.07)
		note.rotation.z = (i - 1.5) * 0.06
		Parts.box(note, 0.05, 0.05, 0.03, 0xc9573f, 0, 0.2, 0.01)
	var roof := Parts.gable_roof(2.4, 0.6, 0.3, 0xb5543d, {"overhang": 0.1, "thickness": 0.08})
	roof.position.y = 2.2
	g.add_child(roof)
	return g


## Tabliczka z nazwą gospodarstwa przy bramie.
static func make_farm_sign(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var col := _color(o.get("color", "#4f8fc0"))
	Parts.box(g, 0.12, 1.5, 0.12, Pal.c("woodDark"), 0, 0.75, 0)
	Parts.box(g, 1.9, 0.5, 0.08, Pal.c("woodDark"), 0, 1.45, 0.08)
	Parts.box(g, 1.82, 0.44, 0.02, col, 0, 1.45, 0.125)
	Parts.box(g, 1.7, 0.34, 0.02, 0xfbf3e2, 0, 1.45, 0.13)
	_label(g, str(o.get("text", "Gospodarstwo")), Vector3(0, 1.45, 0.145), 50, col.darkened(0.1))
	return g


## Tabliczka na działce na sprzedaż / licytację: napis (text) i druga linijka (sub).
static func make_plot_sign(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var col := _color(o.get("color", "#a0402e"))
	Parts.box(g, 0.12, 1.6, 0.12, Pal.c("woodDark"), -0.7, 0.8, 0)
	Parts.box(g, 0.12, 1.6, 0.12, Pal.c("woodDark"), 0.7, 0.8, 0)
	Parts.box(g, 1.8, 0.9, 0.08, Pal.c("woodDark"), 0, 1.4, 0)
	Parts.box(g, 1.72, 0.82, 0.02, col, 0, 1.4, 0.045)
	Parts.box(g, 1.6, 0.7, 0.02, 0xfbf3e2, 0, 1.4, 0.05)
	_label(g, str(o.get("text", "NA SPRZEDAŻ")), Vector3(0, 1.55, 0.065), 46, col)
	var sub := str(o.get("sub", ""))
	if sub != "":
		_label(g, sub, Vector3(0, 1.25, 0.065), 42, Color("#4a3426"))
	# z tyłu ten sam napis (tabliczkę widać z obu stron)
	Parts.box(g, 1.6, 0.7, 0.02, 0xfbf3e2, 0, 1.4, -0.05)
	var back := _label(g, str(o.get("text", "NA SPRZEDAŻ")), Vector3(0, 1.45, -0.065), 46, col)
	back.rotation.y = PI
	return g


## Napis na szyldzie (Label3D, cieniowany jak reszta – nocą ciemnieje).
static func _label(parent: Node3D, text: String, pos: Vector3, size_px: int, fg: Color) -> Label3D:
	var l := Parts.sign_label(parent, text, pos.x, pos.y, pos.z, size_px, fg)
	l.pixel_size = 0.0036
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.font = _font()
	return l


static var _font_cache: Font = null


static func _font() -> Font:
	if _font_cache == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Nunito", "Trebuchet MS", "DejaVu Sans", "sans-serif"])
		f.font_weight = 800
		_font_cache = f
	return _font_cache


static func _color(v: Variant) -> Color:
	if v is Color:
		return v
	if v is String:
		return Color.html(v) if Color.html_is_valid(v) else Color("#888888")
	if v is float or v is int:
		return Pal.col(int(v))
	return Color("#888888")


## Obręcz (torus) o promieniu r i grubości tube – płasko cieniowana.
static func _ring(r: float, tube: float, seg: int) -> ArrayMesh:
	var t := TorusMesh.new()
	t.inner_radius = r - tube
	t.outer_radius = r + tube
	t.rings = seg
	t.ring_segments = 4
	return Geo.flatten(t)


## Ściana walca widoczna od środka (wnętrze studni).
static func _inner_ring(r: float, h: float, seg: int) -> ArrayMesh:
	var v := PackedVector3Array()
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := Vector3(cos(a0) * r, -h / 2.0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, -h / 2.0, sin(a1) * r)
		var q0 := p0 + Vector3(0, h, 0)
		var q1 := p1 + Vector3(0, h, 0)
		# kolejność jak w Three.js: przeciwnie do wskazówek, patrząc ze środka
		v.append_array([p0, p1, q0, p1, q1, q0])
	return Geo.from_triangles(v)
