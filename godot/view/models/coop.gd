extends RefCounted
## Kurnik i karmnik (odpowiednik makeCoop, makeFeeder i makeInsulation z src/view/models/buildings.js)
## oraz płot wybiegu (makeFence – kopia lokalna, żeby kurniki nie zależały od innych plików modeli).
##
## Kurnik na nóżkach z rampą (wejście w +Z) i skrzynką lęgową z boku (+X).
## Poziom 1 – mały, 2 – średni z okienkiem, 3 – duży z dwiema nogami więcej i wywietrznikiem.
## Meta modelu kurnika:
##   "nest" (Node3D – skrzynka lęgowa, tu widok dokłada jajka), "egg_slots" (Array[Vector3] w skrzynce),
##   "nest_seats" (miejsca kur w skrzynce), "ramp_bottom", "ramp_top" (Vector3 lokalnie),
##   "size" ({w, d, h}), "frost" (Node3D – szron i sople, domyślnie ukryte), "ramp_len".
## Meta karmnika: "fill" (Node3D – pasza, skalowana w pionie wg zapasu).

const MeshUtil := preload("res://view/hens_parts/mesh_util.gd")


static func register_all() -> void:
	# odwołania do funkcji statycznych, nie lambdy: lambda w statycznym słowniku Models przeżywa skrypt
	# i przy zamykaniu gry Godot 4.7 wywraca się („corrupted size vs. prev_size”)
	Models.register("coop", make_coop)
	Models.register("feeder", make_feeder)
	Models.register("coopInsulation", make_insulation_model)


static func make_insulation_model(o: Dictionary = {}) -> Node3D:
	return make_insulation(o.get("size", {"w": 2.6, "d": 2.2}))


static func _col(v: Variant) -> Color:
	if v is String:
		return Color(v as String)
	return Pal.any(v)


## Okno z ramą (patrzy w +Z) – jak windowPart w buildings.js.
static func window_part(parent: Node3D, x: float, y: float, z: float, rot_y: float, w: float = 0.62, h: float = 0.72, light: int = 0) -> Node3D:
	var g := Parts.group(parent, x, y, z)
	var white := Pal.c("white")
	Parts.box(g, w + 0.16, h + 0.16, 0.08, white)
	Parts.box(g, w, h, 0.1, null, 0, 0, 0.02, Mat.window_mat(light))
	Parts.box(g, w + 0.05, 0.05, 0.12, white, 0, 0, 0.03)
	Parts.box(g, 0.05, h + 0.05, 0.12, white, 0, 0, 0.03)
	Parts.box(g, w + 0.3, 0.08, 0.16, white, 0, -h / 2.0 - 0.1, 0.04)
	g.rotation.y = rot_y
	return g


## Kurnik. opts: level (1..3), color (kolor gospodarstwa – tabliczka przy drzwiach).
static func make_coop(opts: Dictionary = {}) -> Node3D:
	var level: int = clampi(int(opts.get("level", 1)), 1, 3)
	var color: Variant = opts.get("color")
	var g := Node3D.new()
	var dims: Dictionary = [
		{"w": 2.6, "d": 2.2, "h": 1.5, "legs": 0.55, "wall": 0xd88a5a, "roof": 0xb5543d},
		{"w": 3.6, "d": 2.8, "h": 1.8, "legs": 0.6, "wall": 0xd99a62, "roof": 0xa8473a},
		{"w": 5.0, "d": 3.4, "h": 2.1, "legs": 0.65, "wall": 0xc98a5a, "roof": 0x8f5a46},
	][level - 1]
	var w: float = dims.w
	var d: float = dims.d
	var h: float = dims.h
	var legs: float = dims.legs
	var hx := w / 2.0 - 0.2
	var hz := d / 2.0 - 0.2
	var leg_pts := [[-hx, -hz], [hx, -hz], [-hx, hz], [hx, hz]]
	if level == 3:
		leg_pts.append_array([[0.0, -hz], [0.0, hz]])
	for p in leg_pts:
		Parts.box(g, 0.16, legs, 0.16, Pal.c("woodDark"), p[0], legs / 2.0, p[1])
		# kamień pod nóżką (nowy detal – kurnik „stoi” na ziemi)
		Parts.box(g, 0.3, 0.1, 0.3, Pal.c("stone"), p[0], 0.03, p[1])
	Parts.box(g, w + 0.15, 0.12, d + 0.15, Pal.c("woodDark"), 0, legs, 0)
	Parts.box(g, w, h, d, dims.wall, 0, legs + h / 2.0, 0)
	var boards := roundi(h / 0.32)
	for i in boards:
		Parts.box(g, w + 0.02, 0.05, d + 0.02, 0xc07648, 0, legs + 0.3 + i * 0.32, 0)
	for p in [[-w / 2.0, -d / 2.0], [w / 2.0, -d / 2.0], [-w / 2.0, d / 2.0], [w / 2.0, d / 2.0]]:
		Parts.box(g, 0.14, h, 0.14, Pal.c("white"), p[0], legs + h / 2.0, p[1])
	var rh := d * 0.42
	Parts.gable(g, w, d, rh, dims.wall, 0, legs + h, 0)
	var roof := Parts.gable_roof(w, d, rh, dims.roof, {"overhang": 0.25, "thickness": 0.15, "ridge": _col(dims.roof).darkened(0.18)})
	roof.position.y = legs + h
	g.add_child(roof)
	# szron na dachu (pokazywany przez widok, gdy kurnik ma mróz) – biała warstwa i sople na okapie
	var frost := Parts.gable_roof(w + 0.04, d, rh, 0xeef5fb, {"overhang": 0.27, "thickness": 0.2})
	frost.name = "frost"
	frost.position.y = legs + h + 0.01
	var eave := d / 2.0 + 0.22
	var n_ice := roundi(w * 2.2)
	for s in [1.0, -1.0]:
		for i in n_ice:
			var ic := Parts.cone(frost, 0.05, 0.18 + float((i * 7) % 5) * 0.05, 0xd6ebf7, -w / 2.0 + 0.1 + (i + 0.5) * (w - 0.2) / float(n_ice), -0.12, s * eave, 4)
			ic.rotation.x = PI
	MeshUtil.strip_uv(frost)
	MeshKit.merge_static(frost)
	frost.visible = false
	frost.set_meta("keep", true)
	g.add_child(frost)
	g.set_meta("frost", frost)
	if level == 3:
		# wywietrznik na dachu
		Parts.box(g, 0.6, 0.5, 0.6, Pal.c("white"), 0, legs + h + rh + 0.2, 0)
		Parts.cone(g, 0.55, 0.4, dims.roof, 0, legs + h + rh + 0.6, 0, 4).rotation.y = PI / 4.0
	elif level == 2:
		# wiatrowskaz z kogutem na kalenicy (nowy detal)
		_weathervane(g, w / 2.0 - 0.5, legs + h + rh + 0.15)
	# otwór wejściowy i rampa
	var door_x := -w / 2.0 + 0.8
	Parts.box(g, 0.55, 0.65, 0.06, 0x4a3426, door_x, legs + 0.38, d / 2.0 + 0.01)
	# daszek nad wejściem
	Parts.box(g, 0.75, 0.06, 0.28, dims.roof, door_x, legs + 0.78, d / 2.0 + 0.12).rotation.x = 0.25
	var ramp_len := legs / 0.38
	var ramp := Parts.group(g)
	Parts.box(ramp, 0.5, 0.06, ramp_len, Pal.c("plank"), 0, 0, 0)
	var slats := floori(ramp_len / 0.28)
	for i in slats:
		Parts.box(ramp, 0.5, 0.05, 0.05, Pal.c("woodDark"), 0, 0.05, -ramp_len / 2.0 + 0.15 + i * 0.28)
	var ramp_angle := asin((legs + 0.05) / ramp_len)
	ramp.rotation.x = ramp_angle
	ramp.position = Vector3(door_x, (legs + 0.05) / 2.0, d / 2.0 + (cos(ramp_angle) * ramp_len) / 2.0)
	# okienka
	window_part(g, w / 2.0 - 0.7, legs + h * 0.6, d / 2.0 + 0.02, 0, 0.45, 0.4, 0)
	if level >= 2:
		window_part(g, 0.2, legs + h * 0.6, d / 2.0 + 0.02, 0, 0.45, 0.4, 1)
	# tabliczka w kolorze gospodarstwa
	if color != null and str(color) != "":
		Parts.box(g, 0.5, 0.3, 0.05, _col(color), door_x, legs + 0.95, d / 2.0 + 0.05)
	# kępki słomy pod rampą (nowy detal)
	for i in 3:
		var sx := door_x + (float(i) - 1.0) * 0.35
		Parts.box(g, 0.28, 0.05, 0.2, Pal.c("straw"), sx, 0.025, d / 2.0 + cos(ramp_angle) * ramp_len + 0.15 + float(i % 2) * 0.12).rotation.y = float(i) * 0.7
	# skrzynka lęgowa – otwarta od góry, z sianem; tu pojawiają się jajka i siada kura
	var nest := Parts.group(g, 0, 0, 0, "nest")
	var nw := 0.9
	var nd := minf(d - 0.4, 1.4 + float(level - 1) * 0.6)
	Parts.box(nest, nw, 0.08, nd, Pal.c("woodDark"), 0, 0, 0)
	Parts.box(nest, nw, 0.45, 0.08, 0xc07648, 0, 0.22, nd / 2.0)
	Parts.box(nest, nw, 0.45, 0.08, 0xc07648, 0, 0.22, -nd / 2.0)
	Parts.box(nest, 0.08, 0.35, nd, 0xc07648, nw / 2.0, 0.17, 0)
	Parts.box(nest, nw - 0.1, 0.16, nd - 0.1, Pal.c("straw"), 0, 0.1, 0)
	# źdźbła wystające ze skrzynki
	for i in 5:
		Parts.box(nest, 0.03, 0.03, 0.22, Pal.c("straw").lightened(0.1), -0.3 + i * 0.15, 0.2, -nd / 2.0 + 0.15 + float(i % 3) * nd * 0.3).rotation.y = float(i) * 1.1
	var lid := Parts.box(nest, nw + 0.1, 0.07, nd + 0.1, dims.roof, 0, 0, 0)
	lid.position = Vector3(-0.15, 0.62, 0)
	lid.rotation.z = 1.0
	nest.position = Vector3(w / 2.0 + nw / 2.0, legs + 0.25, 0)
	MeshUtil.strip_uv(nest)
	MeshKit.merge_static(nest)
	nest.set_meta("keep", true)
	var rows := maxi(3, floori((nd - 0.2) / 0.25))
	var egg_slots: Array = []
	for r in rows:
		for c in 3:
			egg_slots.append(Vector3(-0.25 + c * 0.25, 0.25, -nd / 2.0 + 0.2 + r * 0.25 + (c % 2) * 0.05))
	# miejsca, w których siadają kury w gnieździe (lokalnie w skrzynce)
	var seats: Array = []
	for r in maxi(2, floori(nd / 0.45)):
		seats.append(Vector3(0, 0.18, -nd / 2.0 + 0.25 + r * 0.45))
	g.set_meta("nest", nest)
	g.set_meta("egg_slots", egg_slots)
	g.set_meta("nest_seats", seats)
	g.set_meta("ramp_bottom", Vector3(door_x, 0, d / 2.0 + cos(ramp_angle) * ramp_len + 0.25))
	g.set_meta("ramp_top", Vector3(door_x, legs + 0.08, d / 2.0 + 0.05))
	g.set_meta("ramp_len", cos(ramp_angle) * ramp_len)
	g.set_meta("size", {"w": w, "d": d, "h": legs + h + rh})
	MeshUtil.strip_uv(g)
	return g


## Wiatrowskaz: słupek, strzałka i kogucik z blachy.
static func _weathervane(g: Node3D, x: float, y: float) -> void:
	var metal := 0x5f6a72
	Parts.cyl(g, 0.025, 0.025, 0.7, metal, x, y + 0.35, 0, 5)
	Parts.box(g, 0.5, 0.03, 0.03, metal, x, y + 0.55, 0)
	Parts.cone(g, 0.05, 0.1, metal, x + 0.27, y + 0.55, 0, 4).rotation.z = -PI / 2.0
	Parts.box(g, 0.03, 0.03, 0.3, metal, x, y + 0.45, 0)
	var rooster := Parts.group(g, x, y + 0.75, 0)
	Parts.box(rooster, 0.22, 0.12, 0.03, 0xc9573f, 0, 0, 0)
	Parts.box(rooster, 0.07, 0.12, 0.03, 0xc9573f, 0.1, 0.09, 0)
	Parts.box(rooster, 0.1, 0.14, 0.03, 0xc9573f, -0.12, 0.07, 0).rotation.z = 0.4


## Ocieplenie kurnika: snopki słomy pod ścianami (size: {w, d} kurnika).
static func make_insulation(size: Dictionary) -> Node3D:
	var g := Node3D.new()
	var w: float = size.get("w", 2.6)
	var d: float = size.get("d", 2.2)
	var n := roundi(w / 0.8)
	var twine := Pal.c("straw").darkened(0.35)
	for i in n:
		for s in [-1.0, 1.0]:
			var x := -w / 2.0 + 0.4 + i * 0.8
			var z: float = s * (d / 2.0 + 0.35)
			Parts.box(g, 0.7, 0.45, 0.45, Pal.c("straw"), x, 0.22, z)
			# sznurki na snopku
			for k in [-0.18, 0.18]:
				Parts.box(g, 0.04, 0.47, 0.47, twine, x + k, 0.22, z)
	MeshUtil.strip_uv(g)
	return g


## Karmnik (koryto). meta "fill" – pasza, którą skalujemy wg zapasu.
static func make_feeder(_opts: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var w := 1.8
	var d := 0.5
	Parts.box(g, w, 0.08, d, Pal.c("woodDark"), 0, 0.18, 0)
	Parts.box(g, w, 0.28, 0.07, Pal.c("wood"), 0, 0.3, d / 2.0)
	Parts.box(g, w, 0.28, 0.07, Pal.c("wood"), 0, 0.3, -d / 2.0)
	Parts.box(g, 0.07, 0.28, d, Pal.c("wood"), w / 2.0, 0.3, 0)
	Parts.box(g, 0.07, 0.28, d, Pal.c("wood"), -w / 2.0, 0.3, 0)
	for x in [-0.75, 0.75]:
		Parts.box(g, 0.12, 0.2, 0.6, Pal.c("woodDark"), x, 0.08, 0)
	# pasza: węzeł u dołu koryta – skala w pionie = zapas
	var fill := Parts.group(g, 0, 0.21, 0, "fill")
	Parts.box(fill, w - 0.14, 0.22, d - 0.1, Pal.c("feed"), 0, 0.11, 0)
	for i in 14:
		Parts.ico(fill, 0.035, 0xe8c86a if i % 3 != 0 else 0xc9963a, -0.75 + (float(i) / 14.0) * 1.5, 0.22, float(i % 3 - 1) * 0.1)
	MeshUtil.strip_uv(fill)
	MeshKit.merge_static(fill, false, false)
	fill.set_meta("keep", true)
	g.set_meta("fill", fill)
	MeshUtil.strip_uv(g)
	return g


## Płot wzdłuż listy punktów [[x, z], ...] (jak makeFence). opts: color, postColor, spacing, height, closed, gaps [{x, z, width}].
## Wysokość terenu z ViewLayout.height_at. Zwraca grupę (do scalenia MeshKit.merge_static).
static func make_fence(points: Array, opts: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var color: Variant = opts.get("color", Pal.c("woodLight"))
	var post_color: Variant = opts.get("postColor", Pal.c("wood"))
	var spacing: float = opts.get("spacing", 1.6)
	var height: float = opts.get("height", 0.95)
	var gaps: Array = opts.get("gaps", [])
	var pts := points.duplicate()
	if opts.get("closed", false):
		pts.append(points[0])
	var post_h := height + 0.15
	var in_gap := func(x: float, z: float) -> bool:
		for gp in gaps:
			if Vector2(float(gp.x) - x, float(gp.z) - z).length() < float(gp.width) / 2.0:
				return true
		return false
	for i in pts.size() - 1:
		var x0: float = pts[i][0]
		var z0: float = pts[i][1]
		var x1: float = pts[i + 1][0]
		var z1: float = pts[i + 1][1]
		var length := Vector2(x1 - x0, z1 - z0).length()
		var n := maxi(1, roundi(length / spacing))
		for k in n:
			var t0 := float(k) / n
			var t1 := float(k + 1) / n
			var ax := x0 + (x1 - x0) * t0
			var az := z0 + (z1 - z0) * t0
			var bx := x0 + (x1 - x0) * t1
			var bz := z0 + (z1 - z0) * t1
			if in_gap.call(ax, az) or in_gap.call((ax + bx) / 2.0, (az + bz) / 2.0):
				continue
			Parts.box(g, 0.14, post_h, 0.14, post_color, ax, ViewLayout.height_at(ax, az) - 0.05 + post_h / 2.0, az)
			var seg_len := Vector2(bx - ax, bz - az).length()
			var ang := atan2(bz - az, bx - ax)
			var hy := (ViewLayout.height_at(ax, az) + ViewLayout.height_at(bx, bz)) / 2.0
			for ry in [height * 0.4, height * 0.82]:
				var rail := Parts.box(g, seg_len, 0.09, 0.06, color, (ax + bx) / 2.0, hy + ry, (az + bz) / 2.0)
				rail.rotation.y = -ang
			if k == n - 1 and not in_gap.call(bx, bz):
				Parts.box(g, 0.14, post_h, 0.14, post_color, bx, ViewLayout.height_at(bx, bz) - 0.05 + post_h / 2.0, bz)
	MeshUtil.strip_uv(g)
	return g
