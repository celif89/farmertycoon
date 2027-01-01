extends RefCounted
## Etap 7.2: wielki sklep AGROMAX-u przy rozstaju dróg – płaski dach, blacha i szkło, zimne kolory. Ma nie pasować do wsi.
## Front patrzy w +Z (w stronę drogi), przed nim parking. Opcje: promo – napis na banerze („” = bez banera),
## bus: false – autobus w trasie. Meta: size {w, d, h}.

const W := 13.0
const D := 7.0
const H := 4.0
const BLUE := 0x2a76b4
const YELLOW := 0xf2c230
const STEEL := 0x9aa5ad
const WALL := 0xe6eaec


static func register_all() -> void:
	Models.register("agromaxStore", make_store)


static func make_store(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	# bryła: cokół, ściany, niebieski pas pod dachem i attyka
	Parts.box(g, W + 0.3, 0.3, D + 0.3, Pal.P.stoneDark, 0, 0.15, 0)
	Parts.box(g, W, H, D, WALL, 0, 0.2 + H / 2.0, 0)
	Parts.box(g, W + 0.2, 0.9, D + 0.2, BLUE, 0, H - 0.1, 0)
	Parts.box(g, W + 0.22, 0.16, D + 0.22, YELLOW, 0, H - 0.62, 0)
	Parts.box(g, W + 0.4, 0.2, D + 0.4, STEEL, 0, H + 0.42, 0)
	Parts.box(g, W - 0.2, 0.12, D - 0.2, 0xb9c1c6, 0, H + 0.5, 0)
	# pionowe rowki blachy po bokach i z tyłu
	for i in 8:
		var x := -W / 2.0 + 0.8 + i * (W - 1.6) / 7.0
		Parts.box(g, 0.1, H - 1.0, 0.05, 0xcfd6da, x, 0.3 + (H - 1.0) / 2.0, -D / 2.0 - 0.02)
	for s in [-1.0, 1.0]:
		for i in 4:
			Parts.box(g, 0.05, H - 1.0, 0.1, 0xcfd6da, s * (W / 2.0 + 0.02), 0.3 + (H - 1.0) / 2.0, -D / 2.0 + 1.0 + i * (D - 2.0) / 3.0)
	# klimatyzacja na dachu
	for p in [[-4.2, -1.6], [-2.6, -1.6], [4.4, -1.2]]:
		Parts.box(g, 1.1, 0.7, 1.0, STEEL, p[0], H + 0.9, p[1])
		Parts.cyl(g, 0.34, 0.34, 0.1, 0x6f7a82, p[0], H + 1.29, p[1], 12)
	var z := D / 2.0
	# wejście: wysoki ganek z napisem i rozsuwane szyby
	Parts.box(g, 5.6, 5.6, 0.9, BLUE, 0, 2.95, z + 0.25)
	Parts.box(g, 5.76, 0.18, 1.06, YELLOW, 0, 5.8, z + 0.25)
	var white := Pal.c("white")
	for i in 4:
		Parts.box(g, 0.92, 2.3, 0.08, white, -1.44 + i * 0.96, 1.5, z + 0.72, Mat.window_mat(0))
	for i in 5:
		Parts.box(g, 0.08, 2.4, 0.12, 0xdfe4e7, -1.92 + i * 0.96, 1.5, z + 0.73)
	Parts.box(g, 4.1, 0.14, 0.16, 0xdfe4e7, 0, 2.72, z + 0.74)
	Parts.box(g, 4.4, 0.14, 1.5, STEEL, 0, 3.0, z + 1.3)
	Parts.box(g, 3.4, 0.05, 1.0, 0x5d6870, 0, 0.1, z + 1.3)
	_text(g, "AGROMAX", 0, 4.55, z + 0.73, 200, Color("#ffffff"))
	_text(g, "wszystko, nawet to", 0, 3.6, z + 0.73, 62, Color("#ffe08a"))
	# witryny po bokach
	for s in [-1.0, 1.0]:
		Parts.box(g, 2.7, 1.5, 0.06, white, s * 4.55, 1.55, z + 0.03, Mat.window_mat(1))
		for k in 4:
			Parts.box(g, 0.07, 1.6, 0.1, 0xdfe4e7, s * 4.55 - 1.35 + k * 0.9, 1.55, z + 0.05)
		for k in 2:
			Parts.box(g, 2.8, 0.07, 0.1, 0xdfe4e7, s * 4.55, 0.78 + k * 1.54, z + 0.05)
	# napis także z tyłu i z boku – widać go z każdej strony wsi
	var back := _text(g, "AGROMAX", 0, 2.0, -D / 2.0 - 0.06, 170, Color("#2a76b4"))
	back.rotation.y = PI
	for s in [-1.0, 1.0]:
		var side := _text(g, "AGROMAX", s * (W / 2.0 + 0.09), 2.0, 0, 130, Color("#2a76b4"))
		side.rotation.y = s * PI / 2.0
	_parking(g, z)
	if o.get("bus", true):
		_bus(g, Vector3(4.2, 0.12, z + 6.4))
	var promo := str(o.get("promo", ""))
	if promo != "":
		_banner(g, promo, Vector3(-4.4, 0, z + 2.0))
	g.set_meta("size", {"w": W, "d": D, "h": 6.0})
	return g


static func _text(g: Node3D, text: String, x: float, y: float, z: float, px: int, color: Color) -> Label3D:
	var l := Parts.sign_label(g, text, x, y, z, px, color)
	l.outline_size = 0
	return l


## Parking: asfalt, linie, dwa samochody, wiata na wózki, latarnia i balony przy wejściu.
static func _parking(g: Node3D, z: float) -> void:
	Parts.box(g, W + 1.0, 0.16, 7.2, 0x8e8f93, 0, 0.02, z + 3.9)
	for i in 6:
		Parts.box(g, 0.1, 0.02, 2.4, 0xf3f1ea, -5.6 + i * 1.5, 0.11, z + 4.4)
	_car(g, Vector3(-4.85, 0.1, z + 4.5), 0xc4574a)
	_car(g, Vector3(-0.35, 0.1, z + 4.4), 0x6aa27a)
	# wózki pod wiatą
	var c := Vector3(5.6, 0.1, z + 2.3)
	for s in [-0.9, 0.9]:
		Parts.cyl(g, 0.05, 0.05, 1.7, STEEL, c.x + s, c.y + 0.85, c.z, 6)
	Parts.box(g, 2.2, 0.08, 1.3, BLUE, c.x, c.y + 1.72, c.z)
	for i in 4:
		var x := c.x - 0.6 + i * 0.36
		Parts.box(g, 0.3, 0.3, 0.6, 0xd3dade, x, c.y + 0.55, c.z)
		Parts.box(g, 0.32, 0.05, 0.08, YELLOW, x, c.y + 0.78, c.z + 0.34)
		for w in [-0.22, 0.22]:
			Parts.cyl(g, 0.05, 0.05, 0.3, 0x4a5056, x, c.y + 0.2, c.z + w, 6)
	# balony po obu stronach drzwi
	for b in [[-2.5, 0xe2574c], [-2.15, YELLOW], [2.15, 0x5aa9dd], [2.5, 0xe2574c]]:
		var h := 2.1 + absf(b[0]) * 0.12
		Parts.cyl(g, 0.012, 0.012, h, 0xf3f1ea, b[0], h / 2.0 + 0.1, z + 1.9, 4)
		Parts.sphere(g, 0.24, b[1], b[0], h + 0.3, z + 1.9, 10, 8)


static func _car(g: Node3D, at: Vector3, color: int) -> void:
	var c := Parts.group(g, at.x, at.y, at.z)
	Parts.box(c, 1.05, 0.42, 2.1, color, 0, 0.42, 0)
	Parts.box(c, 0.92, 0.4, 1.1, color, 0, 0.8, -0.1)
	Parts.box(c, 0.95, 0.26, 0.95, 0xa9cad8, 0, 0.82, -0.1)
	Parts.box(c, 0.8, 0.28, 1.13, 0xa9cad8, 0, 0.82, -0.1)
	for s in [-1.0, 1.0]:
		for w in [-0.65, 0.65]:
			var t := Parts.cyl(c, 0.2, 0.2, 0.16, 0x4a4643, s * 0.5, 0.2, w, 10)
			t.rotation.z = PI / 2.0
		Parts.box(c, 0.2, 0.1, 0.05, 0xfff0b8, s * 0.35, 0.48, 1.06)


## Darmowy autobus: stoi bokiem do drogi.
static func _bus(g: Node3D, at: Vector3) -> void:
	var b := Parts.group(g, at.x, at.y, at.z)
	Parts.box(b, 4.6, 1.5, 1.5, 0xf4f1e8, 0, 1.15, 0)
	Parts.box(b, 4.64, 0.4, 1.54, BLUE, 0, 0.68, 0)
	Parts.box(b, 4.64, 0.1, 1.54, YELLOW, 0, 0.93, 0)
	Parts.box(b, 4.3, 0.12, 1.3, 0xdcd8cc, 0, 1.95, 0)
	for s in [-1.0, 1.0]:
		for i in 5:
			Parts.box(b, 0.68, 0.55, 0.04, 0xa9cad8, -1.7 + i * 0.84, 1.45, s * 0.76)
		for w in [-1.4, 1.4]:
			var t := Parts.cyl(b, 0.32, 0.32, 0.2, 0x4a4643, w, 0.3, s * 0.68, 12)
			t.rotation.x = PI / 2.0
		var l := _text(b, "AGROMAX · jedź za darmo", 0, 0.68, s * 0.79, 46, Color("#ffffff"))
		l.rotation.y = 0.0 if s > 0.0 else PI
	Parts.box(b, 0.04, 0.7, 1.2, 0xa9cad8, 2.31, 1.4, 0)


## Baner z aktualną promocją, na dwóch rurkach przy parkingu.
static func _banner(g: Node3D, text: String, at: Vector3) -> void:
	for s in [-1.6, 1.6]:
		Parts.cyl(g, 0.06, 0.06, 2.6, STEEL, at.x + s, 1.3, at.z, 8)
	Parts.box(g, 3.5, 1.15, 0.08, YELLOW, at.x, 2.0, at.z)
	Parts.box(g, 3.5, 0.28, 0.1, 0xd9483c, at.x, 2.44, at.z)
	_text(g, "PROMOCJA", at.x, 2.44, at.z + 0.06, 44, Color("#ffffff"))
	var l := _text(g, text, at.x, 1.86, at.z + 0.06, 52, Color("#22435c"))
	l.width = 660.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.line_spacing = -6.0
