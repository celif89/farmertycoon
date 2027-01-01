extends RefCounted
## Pomnik Gospodarza (etap 7.3, tylko Godot): opts {level: 0–4} – ile dróg do potęgi wygranych.
## 0 – sam cokół z tabliczką, 1 – kura z brązu, 2 – kwiaty, 3 – latarnie, 4 – kura ze złota i w wieńcu.

const STONE := 0xcfc4b2
const STONE_DARK := 0xb3a794
const BRONZE := 0x9a6b3f
const GOLD := 0xf2bd3a


static func register_all() -> void:
	Models.register("monument", make)


static func make(o: Dictionary = {}) -> Node3D:
	var level := int(o.get("level", 0))
	var g := Node3D.new()
	Parts.cyl(g, 1.7, 1.8, 0.18, STONE_DARK, 0, 0.09, 0, 16)
	Parts.cyl(g, 1.3, 1.36, 0.2, STONE, 0, 0.27, 0, 16)
	Parts.box(g, 1.3, 0.16, 1.3, STONE_DARK, 0, 0.45, 0)
	Parts.box(g, 1.1, 1.0, 1.1, STONE, 0, 1.0, 0)
	Parts.box(g, 1.34, 0.16, 1.34, STONE_DARK, 0, 1.56, 0)
	# tabliczka od strony drogi
	Parts.box(g, 0.86, 0.5, 0.05, BRONZE, 0, 1.02, 0.57)
	var l := Label3D.new()
	l.text = "GOSPODARZ" if level > 0 else "MIEJSCE\nNA POMNIK"
	l.font = UITheme.font("black")
	l.font_size = 44
	l.pixel_size = 0.003
	l.modulate = Color("#ffe9b8")
	l.outline_size = 0
	l.position = Vector3(0, 1.02, 0.605)
	g.add_child(l)
	if level >= 1:
		_hen(g, GOLD if level >= 4 else BRONZE)
	if level >= 2:
		for i in 20:
			var a := TAU * i / 20.0
			var r := 1.5
			Parts.ico(g, 0.15, 0x6f9a4a, cos(a) * r, 0.24, sin(a) * r)
			Parts.ico(g, 0.085, [0xe8654f, 0xf7c948, 0xffffff, 0xd98bc0][i % 4], cos(a) * r, 0.38, sin(a) * r)
	if level >= 3:
		for p in [[-1.95, -0.4], [1.95, -0.4]]:
			Parts.cyl(g, 0.05, 0.08, 1.9, 0x54463c, p[0], 0.95, p[1], 8)
			Parts.box(g, 0.26, 0.32, 0.26, Pal.c("white"), p[0], 2.02, p[1], Mat.window_mat(0))
			Parts.cone(g, 0.26, 0.2, 0x54463c, p[0], 2.28, p[1], 8)
	if level >= 4:
		for i in 14: # wieniec ze złotych liści na cokole
			var a := TAU * i / 14.0
			Parts.ico(g, 0.1, GOLD, cos(a) * 0.56, 1.68, sin(a) * 0.56)
	return g


## Kura-pomnik, dumnie patrzy na drogę.
static func _hen(g: Node3D, c: int) -> void:
	var h := Parts.group(g, 0, 1.64, 0)
	for s in [-0.14, 0.14]:
		Parts.cyl(h, 0.045, 0.055, 0.4, c, s, 0.2, 0, 8)
		Parts.box(h, 0.14, 0.05, 0.24, c, s, 0.03, 0.06)
	var b := Parts.sphere(h, 0.5, c, 0, 0.78, -0.04, 14, 10)
	b.scale = Vector3(0.86, 0.84, 1.08)
	var chest := Parts.sphere(h, 0.34, c, 0, 0.92, 0.28, 12, 9)
	chest.scale = Vector3(0.9, 1.05, 0.9)
	Parts.cyl(h, 0.17, 0.27, 0.42, c, 0, 1.22, 0.32, 10)
	Parts.sphere(h, 0.22, c, 0, 1.48, 0.36, 12, 9)
	var beak := Parts.cone(h, 0.08, 0.2, c, 0, 1.46, 0.63, 6)
	beak.rotation.x = PI / 2.0
	for i in 3:
		Parts.sphere(h, 0.085 - absf(i - 1.0) * 0.015, c, 0, 1.7 - absf(i - 1.0) * 0.03, 0.26 + i * 0.11, 8, 6)
	Parts.sphere(h, 0.07, c, 0, 1.33, 0.56, 8, 6)
	for s in [-1.0, 1.0]:
		var w := Parts.sphere(h, 0.34, c, s * 0.37, 0.8, -0.08, 10, 8)
		w.scale = Vector3(0.34, 0.72, 1.1)
		w.rotation.x = 0.18
	for i in 5:
		var t := Parts.sphere(h, 0.2, c, (i - 2.0) * 0.09, 1.12 + 0.07 * (2.0 - absf(i - 2.0)), -0.56, 8, 6)
		t.scale = Vector3(0.38, 1.5, 0.75)
		t.rotation.x = -0.42
