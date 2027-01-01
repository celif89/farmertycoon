extends RefCounted
## Modele etapu 7.1: warsztaty (kuchnia przetworów, piekarnia, serowarnia) i tablica AGROMAX-u przy skrzyżowaniu.
## Front patrzy w +Z. Meta: size {w, d, h}, door, chimney (skąd leci dym, gdy trwa robota – farm_layer.gd).

const FarmModels := preload("res://view/models/farm.gd")
const Buildings := preload("res://view/models/buildings.gd")
const Shapes := preload("res://view/farm_parts/shapes.gd")


static func register_all() -> void:
	Models.register("kitchen", make_kitchen)
	Models.register("bakery", make_bakery)
	Models.register("dairyHouse", make_dairy_house)
	Models.register("agromaxBoard", make_agromax_board)


## Domek warsztatu: podmurówka, ściany, dach, komin, drzwi i okna. Zwraca słownik z wymiarami.
static func _house(g: Node3D, type: String, o: Dictionary, wall: Color, roof_col: int, door_col: int, shutters: int) -> Dictionary:
	var level := int(o.get("level", 1))
	var b := FarmModels.body_of(type, level)
	var w: float = b.w
	var d: float = b.d
	var h: float = b.h
	var base := 0.25
	Parts.box(g, w + 0.25, base, d + 0.25, Pal.P.stone, 0, base / 2.0, 0)
	Parts.box(g, w, h, d, wall, 0, base + h / 2.0, 0)
	var rh := d * 0.42
	Parts.gable(g, w, d, rh, wall, 0, base + h, 0)
	var roof := Parts.gable_roof(w, d, rh, roof_col, {"overhang": 0.4, "thickness": 0.18})
	roof.position.y = base + h
	g.add_child(roof)
	# komin z czapką
	var ch := Vector3(w * 0.3, base + h + rh + 0.55, -d * 0.12)
	Parts.box(g, 0.55, 1.5, 0.55, Pal.brick(0xb5584a), ch.x, ch.y - 0.6, ch.z)
	Parts.box(g, 0.7, 0.14, 0.7, Pal.P.stoneDark, ch.x, ch.y + 0.16, ch.z)
	# drzwi pośrodku, okna po bokach (świecą wieczorem)
	Buildings.door(g, 0, base, d / 2.0 + 0.03, 0.0, door_col, 0.95, 1.6)
	Parts.box(g, 1.4, 0.16, 0.6, Pal.P.stoneDark, 0, 0.08, d / 2.0 + 0.4)
	var n := 1 if w < 6.0 else 2
	for side in [-1.0, 1.0]:
		for i in n:
			Buildings.window_part(g, side * (w / 2.0 - 0.75 - i * 1.35), base + h * 0.58, d / 2.0 + 0.02, 0.0, {"w": 0.5, "h": 0.6, "light": i, "shutters": shutters})
		Buildings.window_part(g, side * (w / 2.0 + 0.02), base + h * 0.58, 0, side * PI / 2.0, {"w": 0.5, "h": 0.6, "light": 2})
	g.set_meta("size", {"w": w, "d": d, "h": base + h + rh})
	g.set_meta("door", Vector3(0, 0, d / 2.0 + 0.8))
	g.set_meta("chimney", ch + Vector3(0, 0.5, 0))
	return {"w": w, "d": d, "h": h, "rh": rh, "base": base, "level": level}


## Szyld na brzegu dachu, nad drzwiami (wyżej niż okap – inaczej chowa się pod dachówkami).
static func _sign(g: Node3D, text: String, y: float, z: float, width: float) -> void:
	Parts.box(g, width, 0.42, 0.08, 0xf7ecd6, 0, y, z)
	Parts.box(g, width + 0.1, 0.07, 0.1, Pal.P.woodDark, 0, y + 0.24, z)
	Parts.box(g, width + 0.1, 0.07, 0.1, Pal.P.woodDark, 0, y - 0.24, z)
	Parts.sign_label(g, text, 0, y, z + 0.05, 44).outline_size = 0


static func _jar(g: Node3D, color: int, x: float, y: float, z: float) -> void:
	Parts.cyl(g, 0.1, 0.11, 0.24, color, x, y + 0.12, z, 8)
	Parts.cyl(g, 0.1, 0.1, 0.06, 0xf3e6d0, x, y + 0.27, z, 8)


## Kuchnia przetworów: bielony domek, zielone okiennice, ławka pełna słoików, drewno na opał.
static func make_kitchen(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var m := _house(g, "kitchen", o, Pal.plaster(0xf7ecd6), 0xb5543d, 0x5f8a4e, 0x6f9a58)
	var z: float = m.d / 2.0 + 0.45
	var x: float = -m.w / 2.0 + 0.75
	Parts.box(g, 1.3, 0.08, 0.4, Pal.P.woodLight, x, 0.5, z)
	for s in [-0.5, 0.5]:
		Parts.box(g, 0.1, 0.5, 0.34, Pal.P.woodDark, x + s, 0.25, z)
	var cols := [0xc43a3a, 0xe0913a, 0x7a3f7a, 0xd9c04a]
	for i in 4:
		_jar(g, cols[i], x - 0.42 + i * 0.28, 0.54, z)
	# stos drewna
	for i in 3:
		for k in 3 - i:
			var log_part := Parts.cyl(g, 0.12, 0.12, 0.8, Pal.P.wood, m.w / 2.0 - 0.9 + k * 0.25 + i * 0.125, 0.12 + i * 0.21, z + 0.05, 7)
			log_part.rotation.x = PI / 2.0
	if m.level >= 2:
		# skrzynki z owocami
		for i in 2:
			Parts.box(g, 0.6, 0.3, 0.4, Pal.boards(0xc99a6a), m.w / 2.0 + 0.5, 0.15 + i * 0.32, 0.5)
		for i in 4:
			Parts.ico(g, 0.1, 0xd0453a, m.w / 2.0 + 0.3 + i * 0.13, 0.66, 0.45 + (i % 2) * 0.12)
	if m.level >= 3:
		_sign(g, "PRZETWORY", m.base + m.h + 0.4, m.d / 2.0 + 0.32, 2.2)
	return g


## Piekarnia: ceglany dół, kopulasty piec przy ścianie z kominem, worki z mąką i szyld.
static func make_bakery(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var m := _house(g, "bakery", o, Pal.plaster(0xf0d6a8), 0x8f5a46, 0x7d5236, 0xa8644a)
	Parts.box(g, m.w + 0.06, 0.5, m.d + 0.06, Pal.brick(0xc98a6a), 0, m.base + 0.25, 0)
	# piec chlebowy
	var px: float = -m.w / 2.0 - 0.35
	Parts.box(g, 1.3, 0.7, 1.5, Pal.brick(0xb5584a), px, 0.35, -0.2)
	var dome := Parts.mesh(g, Shapes.with_uv(Shapes.hemisphere(1.0, 10, 6)), 0xe2b98f, px, 0.7, -0.2)
	dome.scale = Vector3(0.65, 0.65, 0.72)
	Parts.box(g, 0.5, 0.42, 0.12, 0x3f332e, px - 0.05, 0.92, 0.48)
	Parts.box(g, 0.3, 0.2, 0.13, 0xffa040, px - 0.05, 0.84, 0.49, Mat.plain(0xffa040, {"emission": Pal.col(0xff7a20), "energy": 1.2}))
	# worki z mąką i bochenki na desce
	for i in 2:
		var bx: float = m.w / 2.0 - 0.6 - i * 0.55
		Parts.cyl(g, 0.2, 0.27, 0.5, 0xe6d6b0, bx, 0.25, m.d / 2.0 + 0.5, 9)
		Parts.cyl(g, 0.08, 0.2, 0.1, 0xe6d6b0, bx, 0.55, m.d / 2.0 + 0.5, 9)
		Parts.cyl(g, 0.14, 0.07, 0.12, 0xf3ead6, bx, 0.65, m.d / 2.0 + 0.5, 9)
	Parts.box(g, 1.1, 0.06, 0.4, Pal.P.woodLight, -m.w / 2.0 + 0.8, 0.62, m.d / 2.0 + 0.45)
	for s in [-0.4, 0.4]:
		Parts.box(g, 0.08, 0.6, 0.3, Pal.P.woodDark, -m.w / 2.0 + 0.8 + s, 0.3, m.d / 2.0 + 0.45)
	for i in 3:
		var loaf := Parts.ico(g, 0.17, 0xb9773a, -m.w / 2.0 + 0.47 + i * 0.33, 0.74, m.d / 2.0 + 0.45, 1)
		loaf.scale = Vector3(0.9, 0.7, 1.15)
	if m.level >= 2:
		_sign(g, "PIEKARNIA" if m.level == 2 else "PIEKARNIA · CIASTA", m.base + m.h + 0.4, m.d / 2.0 + 0.32, 2.0 if m.level == 2 else 3.0)
	return g


## Serowarnia: biało-niebieska, bańki przed drzwiami i kręgi sera na półce.
static func make_dairy_house(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var m := _house(g, "dairyHouse", o, Pal.plaster(0xf3efe6), 0x5f7f8f, 0x4f7a94, 0x6f9db5)
	Parts.box(g, m.w + 0.05, 0.3, m.d + 0.05, 0x8fb4c6, 0, m.base + 0.15, 0)
	var z: float = m.d / 2.0 + 0.5
	for i in 1 + int(m.level):
		var x: float = m.w / 2.0 - 0.5 - i * 0.45
		Parts.cyl(g, 0.17, 0.19, 0.5, 0xc4ccd2, x, 0.25, z, 9)
		Parts.cyl(g, 0.1, 0.17, 0.14, 0xb2bcc4, x, 0.57, z, 9)
		Parts.cyl(g, 0.12, 0.12, 0.07, 0xd4dbe0, x, 0.67, z, 9)
	# półka z serami
	var sx: float = -m.w / 2.0 + 0.8
	for y in [0.35, 0.85]:
		Parts.box(g, 1.2, 0.06, 0.42, Pal.P.woodLight, sx, y, z - 0.1)
		for i in 3:
			Parts.cyl(g, 0.16, 0.16, 0.16, 0xf0c64a if (i + int(y * 10.0)) % 2 == 0 else 0xe3a93a, sx - 0.38 + i * 0.38, y + 0.11, z - 0.1, 10)
	for s in [-0.6, 0.6]:
		Parts.box(g, 0.08, 1.25, 0.4, Pal.P.woodDark, sx + s, 0.62, z - 0.1)
	if m.level >= 2:
		_sign(g, "SERY", m.base + m.h + 0.4, m.d / 2.0 + 0.32, 1.3)
	return g


## Wielka tablica AGROMAX-u (fabuła 7.1): stalowe nogi, zimne kolory – ma nie pasować do wsi.
## open: true – sklep już działa („czynne całą dobę”), inaczej „Otwarcie wkrótce”.
static func make_agromax_board(o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	for s in [-2.2, 2.2]:
		Parts.cyl(g, 0.13, 0.15, 4.4, 0x8b949c, s, 2.2, -0.12, 8)
		Parts.box(g, 0.7, 0.18, 0.7, Pal.P.stoneDark, s, 0.09, -0.12)
	Parts.box(g, 6.0, 2.5, 0.16, 0x1f6fb0, 0, 3.6, 0)
	Parts.box(g, 6.16, 0.12, 0.22, 0xe8edf0, 0, 4.88, 0)
	Parts.box(g, 6.16, 0.12, 0.22, 0xe8edf0, 0, 2.32, 0)
	Parts.box(g, 6.0, 0.62, 0.18, 0xf2c230, 0, 2.72, 0)
	var opened: bool = o.get("open", false)
	for back in [false, true]:
		var z := -0.1 if back else 0.1
		var l1 := Parts.sign_label(g, "AGROMAX", 0, 3.95, z, 190, Color("#ffffff"))
		var l2 := Parts.sign_label(g, "czynne całą dobę" if opened else "Otwarcie wkrótce", 0, 2.73, z, 84, Color("#22435c"))
		for l in [l1, l2]:
			l.outline_size = 0
			if back:
				l.rotation.y = PI
	g.set_meta("size", {"w": 6.0, "d": 0.6, "h": 5.0})
	return g
