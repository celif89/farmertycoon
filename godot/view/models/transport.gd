extends RefCounted
## Pojazdy do sąsiednich wsi (etap 6.1): rower dziadka z koszem, wóz z konikiem, busik dostawczy. Przód = +Z.
## meta "parts": {wheels: [Node3D], legs: [Node3D] – nogi konika (poruszają się w ruchu), load: Node3D – towar (widoczny, gdy coś wieziemy)}.


static func register_all() -> void:
	Models.register("tripBike", make_bike)
	Models.register("tripCart", make_cart)
	Models.register("tripVan", make_van)


## Koło ze szprychami w płaszczyźnie YZ (oś obrotu X).
static func _wheel(g: Node3D, r: float, w: float, x: float, z: float, color: int, spokes: int) -> Node3D:
	var pivot := Parts.group(g, x, r, z)
	pivot.set_meta("keep", true)
	if spokes == 0:
		Parts.cyl(pivot, r, r, w, 0x3d3944, 0, 0, 0, 12).rotation.z = PI / 2.0
		Parts.cyl(pivot, r * 0.5, r * 0.5, w + 0.02, 0xb8bcc0, 0, 0, 0, 8).rotation.z = PI / 2.0
	else:
		var n := 12
		for i in n:
			var a := TAU * i / n
			var rim := Parts.box(pivot, w, r * 0.09 + 0.02, TAU * r / n * 1.08, color, 0, cos(a) * r * 0.95, sin(a) * r * 0.95)
			rim.rotation.x = a
		for i in spokes:
			var a := PI * i / spokes
			Parts.box(pivot, w * 0.5, r * 1.85, w * 0.5, color, 0, 0, 0).rotation.x = a
		Parts.cyl(pivot, w * 0.8, w * 0.8, w * 1.8, color, 0, 0, 0, 6).rotation.z = PI / 2.0
	MeshKit.merge_static(pivot)
	return pivot


static func _rod(g: Node3D, a: Vector3, b: Vector3, r: float, color: int) -> void:
	var m := Parts.cyl(g, r, r, a.distance_to(b), color, 0, 0, 0, 5)
	m.position = (a + b) / 2.0
	var d := (b - a).normalized()
	m.quaternion = Quaternion(Vector3.UP, d) if absf(d.y) < 0.999 else Quaternion.IDENTITY


static func make_bike(_o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var frame := 0x5b7a5a
	var wheels := [_wheel(g, 0.36, 0.05, 0, -0.55, 0x3d3944, 3), _wheel(g, 0.36, 0.05, 0, 0.6, 0x3d3944, 3)]
	var back := Vector3(0, 0.36, -0.55)
	var front := Vector3(0, 0.36, 0.6)
	var pedal := Vector3(0, 0.34, 0.0)
	var seat := Vector3(0, 0.85, -0.2)
	var head := Vector3(0, 0.88, 0.42)
	for p in [[back, pedal], [pedal, seat], [back, seat], [pedal, head], [seat, head], [front, head]]:
		_rod(g, p[0], p[1], 0.028, frame)
	_rod(g, head, head + Vector3(0, 0.14, -0.04), 0.022, 0x8a8f96)
	_rod(g, head + Vector3(-0.26, 0.14, -0.08), head + Vector3(0.26, 0.14, -0.08), 0.02, 0x8a8f96)
	Parts.box(g, 0.16, 0.06, 0.26, 0x7a4a30, 0, 0.9, -0.22)
	# kosz z przodu i skrzynka na bagażniku
	Parts.box(g, 0.36, 0.24, 0.26, 0xc99a5a, 0, 0.88, 0.68)
	Parts.box(g, 0.4, 0.04, 0.3, 0xa8744c, 0, 1.0, 0.68)
	Parts.box(g, 0.34, 0.03, 0.42, 0x8a8f96, 0, 0.76, -0.62)
	Parts.box(g, 0.38, 0.22, 0.4, 0xa8744c, 0, 0.89, -0.64)
	# rowerzysta: nogi do pedałów, tułów, ręce, głowa w kapeluszu
	for s in [-1.0, 1.0]:
		_rod(g, Vector3(s * 0.09, 0.95, -0.18), Vector3(s * 0.13, 0.74, 0.16), 0.075, 0x4a5a7a)
		_rod(g, Vector3(s * 0.13, 0.74, 0.16), Vector3(s * 0.12, 0.34 + s * 0.08, 0.02), 0.06, 0x4a5a7a)
		Parts.box(g, 0.1, 0.07, 0.22, 0x5a4030, s * 0.12, 0.3 + s * 0.08, 0.06)
		_rod(g, Vector3(s * 0.2, 1.4, 0.0), Vector3(s * 0.23, 1.04, 0.34), 0.05, 0x5b88b5)
	_rod(g, Vector3(0, 0.92, -0.2), Vector3(0, 1.46, -0.02), 0.2, 0x5b88b5)
	Parts.ico(g, 0.17, 0xf0c8a0, 0, 1.66, 0.04, 1)
	Parts.cyl(g, 0.32, 0.32, 0.03, 0xe0c070, 0, 1.76, 0.03, 12)
	Parts.cyl(g, 0.14, 0.17, 0.14, 0xe0c070, 0, 1.84, 0.03, 10)
	var load := Parts.group(g)
	load.set_meta("keep", true)
	for i in 5:
		Parts.ico(load, 0.065, [0xfff6e4, 0xf2dcc0, 0xd8a070][i % 3], -0.1 + 0.1 * (i % 3), 1.04, 0.62 + 0.12 * int(i / 3.0), 1)
	Parts.ico(load, 0.13, 0x7fae5a, -0.08, 1.04, -0.68, 0)
	Parts.ico(load, 0.11, 0xd8793a, 0.09, 1.03, -0.6, 0)
	MeshKit.merge_static(load)
	MeshKit.merge_static(g)
	g.set_meta("parts", {"wheels": wheels, "wheel_r": 0.36, "legs": [], "load": load})
	return g


static func make_cart(_o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	# wóz drabiniasty z tyłu, konik z przodu
	var wheels: Array = []
	for c in [[-0.85, -2.3], [0.85, -2.3], [-0.85, -0.7], [0.85, -0.7]]:
		wheels.append(_wheel(g, 0.48, 0.09, c[0], c[1], 0x8a5a38, 4))
	Parts.box(g, 1.3, 0.12, 2.6, Pal.boards(0xb98556), 0, 0.72, -1.5)
	for s in [-1.0, 1.0]:
		for y in [0.95, 1.2]:
			Parts.box(g, 0.06, 0.09, 2.6, 0xa8744c, s * 0.68, y, -1.5)
		for i in 5:
			Parts.box(g, 0.05, 0.6, 0.06, 0x8a5a38, s * 0.66, 1.0, -2.7 + i * 0.6)
		_rod(g, Vector3(s * 0.38, 0.75, -0.2), Vector3(s * 0.38, 0.95, 1.9), 0.035, 0x8a5a38)
	Parts.box(g, 1.3, 0.1, 0.35, 0xa8744c, 0, 1.3, -0.35)
	# konik Siwek
	var coat := 0xd9d2c6
	var mane := 0x8a8278
	Parts.box(g, 0.52, 0.58, 1.25, coat, 0, 1.12, 1.3)
	Parts.ico(g, 0.32, coat, 0, 1.14, 0.78, 1)
	Parts.ico(g, 0.31, coat, 0, 1.16, 1.86, 1)
	_rod(g, Vector3(0, 1.25, 1.85), Vector3(0, 1.78, 2.2), 0.17, coat)
	Parts.box(g, 0.24, 0.26, 0.56, coat, 0, 1.82, 2.4).rotation.x = 0.35
	Parts.box(g, 0.22, 0.18, 0.14, 0xb8a898, 0, 1.72, 2.64).rotation.x = 0.35
	for s in [-1.0, 1.0]:
		Parts.cone(g, 0.05, 0.16, coat, s * 0.08, 2.03, 2.2, 4)
		Parts.ico(g, 0.03, 0x3a3030, s * 0.125, 1.86, 2.4, 0)
	Parts.box(g, 0.07, 0.6, 0.16, mane, 0, 1.68, 1.95).rotation.x = 0.55
	_rod(g, Vector3(0, 1.3, 0.55), Vector3(0, 0.75, 0.42), 0.06, mane)
	Parts.box(g, 0.56, 0.62, 0.1, 0x7a4a30, 0, 1.13, 1.72) # chomąto
	var legs: Array = []
	for c in [[-0.17, 0.82], [0.17, 0.82], [-0.17, 1.76], [0.17, 1.76]]:
		var leg := Parts.group(g, c[0], 0.92, c[1])
		leg.set_meta("keep", true)
		Parts.box(leg, 0.14, 0.8, 0.16, coat, 0, -0.38, 0)
		Parts.box(leg, 0.16, 0.13, 0.19, 0x5a5048, 0, -0.84, 0.01)
		MeshKit.merge_static(leg)
		legs.append(leg)
	# woźnica na ławeczce
	for s in [-1.0, 1.0]:
		_rod(g, Vector3(s * 0.12, 1.4, -0.35), Vector3(s * 0.14, 1.36, 0.05), 0.09, 0x5a5a5a)
		_rod(g, Vector3(s * 0.14, 1.36, 0.05), Vector3(s * 0.14, 0.95, 0.1), 0.07, 0x5a5a5a)
		_rod(g, Vector3(s * 0.22, 1.85, -0.35), Vector3(s * 0.16, 1.6, 0.05), 0.055, 0x9a5a4a)
	Parts.cyl(g, 0.2, 0.23, 0.6, 0x9a5a4a, 0, 1.65, -0.38, 8)
	Parts.ico(g, 0.18, 0xf0c8a0, 0, 2.12, -0.36, 1)
	Parts.cyl(g, 0.19, 0.2, 0.1, 0x5a4a3a, 0, 2.25, -0.36, 10)
	Parts.box(g, 0.2, 0.03, 0.14, 0x5a4a3a, 0, 2.21, -0.18)
	var load := Parts.group(g)
	load.set_meta("keep", true)
	for i in 6:
		var x := -0.36 + 0.36 * (i % 3)
		var z := -2.2 + 0.85 * int(i / 3.0)
		if i % 2 == 0:
			Parts.box(load, 0.34, 0.34, 0.5, Pal.boards(0xc99a5a), x, 0.96, z)
			for k in 3:
				Parts.ico(load, 0.1, [0xd8493a, 0x7fae5a, 0xe8b84a][(i + k) % 3], x, 1.16, z - 0.14 + k * 0.14, 0)
		else:
			Parts.cyl(load, 0.14, 0.2, 0.5, 0xd8c49a, x, 1.03, z, 7)
	MeshKit.merge_static(load)
	MeshKit.merge_static(g)
	g.set_meta("parts", {"wheels": wheels, "wheel_r": 0.48, "legs": legs, "load": load})
	return g


static func make_van(_o: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var green := 0x7fa86a
	Parts.box(g, 1.9, 1.7, 2.5, 0xfaf3e2, 0, 1.3, -0.65)
	Parts.box(g, 1.92, 0.5, 2.52, green, 0, 0.72, -0.65)
	Parts.box(g, 1.8, 1.25, 1.0, 0xfaf3e2, 0, 1.07, 1.05)
	Parts.box(g, 1.82, 0.5, 1.02, green, 0, 0.72, 1.05)
	Parts.box(g, 1.7, 0.5, 0.65, green, 0, 0.72, 1.75)
	var glass := Mat.plain(0x9fc6d8, {"specular": 0.6, "roughness": 0.25})
	var shield := Parts.box(g, 1.6, 0.66, 0.06, 0x9fc6d8, 0, 1.32, 1.6, glass)
	shield.rotation.x = -0.18
	for s in [-1.0, 1.0]:
		Parts.box(g, 0.05, 0.45, 0.62, 0x9fc6d8, s * 0.9, 1.38, 1.08, glass)
		Parts.box(g, 0.3, 0.18, 0.05, 0xfff0c0, s * 0.62, 0.8, 2.08, Mat.plain(0xfff0c0, {"emission": Pal.col(0xffe0a0), "energy": 0.4}))
		Parts.box(g, 0.14, 0.2, 0.05, 0xc0473a, s * 0.8, 0.8, -1.92)
	Parts.box(g, 1.94, 0.18, 0.14, 0x5a5048, 0, 0.46, 2.06)
	Parts.box(g, 1.94, 0.18, 0.14, 0x5a5048, 0, 0.46, -1.92)
	var wheels: Array = []
	for c in [[-0.88, 1.25], [0.88, 1.25], [-0.88, -1.2], [0.88, -1.2]]:
		wheels.append(_wheel(g, 0.38, 0.24, c[0], c[1], 0x3d3944, 0))
	MeshKit.merge_static(g)
	for s in [-1.0, 1.0]:
		var sign := Parts.sign_label(g, "KOKOSZKOWO", s * 0.98, 1.6, -0.65, 60, Pal.col(0x5a7a48))
		sign.rotation.y = s * PI / 2.0
	g.set_meta("parts", {"wheels": wheels, "wheel_r": 0.38, "legs": [], "load": null})
	return g
