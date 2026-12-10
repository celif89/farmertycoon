extends RefCounted
## Teren dioramy (odpowiednik src/view/terrain.js): pofalowana łąka z kolorami „patchworku”, boki dioramy
## (warstwy ziemi), drogi z koleinami i pasem trawy, staw z wodą (własny shader), liliami, trzciną, kamieniami i pomostem.
## Wysokość terenu: ViewLayout.height_at (co do bitu jak w JS).

const RoadField := preload("res://view/world_parts/road_field.gd")
const WATER_SHADER := preload("res://view/world_parts/water.gdshader")


## Siatka trójkątów z płaskimi normalnymi i kolorem na trójkąt.
class Tris:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()

	## Trójkąt a-b-c zwrócony przodem w stronę `want` (Godot: przód zgodnie z ruchem wskazówek).
	func add(a: Vector3, b: Vector3, cc: Vector3, col: Color, want: Vector3 = Vector3.UP) -> void:
		var nn := (b - a).cross(cc - a)
		if nn.dot(want) < 0.0:
			var t := b
			b = cc
			cc = t
			nn = -nn
		nn = nn.normalized()
		# (a, b, c) jest przeciwnie do wskazówek patrząc od strony normalnej → dla Godota odwracamy
		v.append_array([a, cc, b])
		n.append_array([nn, nn, nn])
		c.append_array([col, col, col])

	func mesh() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		if uv.size() == v.size():
			arr[Mesh.ARRAY_TEX_UV] = uv
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m


static func _mi(m: Mesh, mat: Material, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Przesunięcie jasności (jak offsetHSL(0, 0, l) w Three.js – w przybliżeniu).
static func shade(c: Color, l: float) -> Color:
	return c.lightened(l * 2.0) if l > 0.0 else c.darkened(-l * 2.0)


# ---------- łąka ----------

static func build_ground() -> MeshInstance3D:
	var seg := 150
	var size := ViewLayout.size()
	var half := size / 2.0
	var step := size / seg
	var rnd := VRand.new(7)
	var pond: Dictionary = ViewLayout.POND
	var grass: Array = Pal.P.grass
	var sand := Pal.c("sand")
	var soil := Pal.c("soilLight")
	var shoulder := Pal.col(0xb7c46a)
	var dry := Pal.col(0xc2c46a)
	var calm := Pal.col(0x7aab5e)
	var foot := _footprints()
	# wysokości w węzłach siatki
	var hs := PackedFloat32Array()
	hs.resize((seg + 1) * (seg + 1))
	for iz in seg + 1:
		for ix in seg + 1:
			hs[iz * (seg + 1) + ix] = ViewLayout.height_at(-half + ix * step, -half + iz * step)
	var t := Tris.new()
	for iz in seg:
		for ix in seg:
			var x0 := -half + ix * step
			var z0 := -half + iz * step
			var a := Vector3(x0, hs[iz * (seg + 1) + ix], z0)
			var b := Vector3(x0, hs[(iz + 1) * (seg + 1) + ix], z0 + step)
			var c := Vector3(x0 + step, hs[(iz + 1) * (seg + 1) + ix + 1], z0 + step)
			var d := Vector3(x0 + step, hs[iz * (seg + 1) + ix + 1], z0)
			# przekątna na przemian – łąka mniej „kratkowana”
			var tris := [[a, b, d], [b, c, d]] if (ix + iz) % 2 == 0 else [[a, b, c], [a, c, d]]
			for tri in tris:
				var cx: float = (tri[0].x + tri[1].x + tri[2].x) / 3.0
				var cz: float = (tri[0].z + tri[1].z + tri[2].z) / 3.0
				var patch := sin(cx * 0.11 + cos(cz * 0.09) * 2.0) * 0.5 + 0.5
				var idx := mini(grass.size() - 1, int(floor(patch * grass.size() * 0.999 + rnd.next() * 1.2)))
				var col := Pal.col(grass[idx])
				# rzadkie, większe płaty suchszej trawy – łąka nie jest jednolita
				var dryness := VRand.smoothstep(0.55, 0.95, sin(cx * 0.031 + 1.7) * sin(cz * 0.027 - 0.4))
				col = col.lerp(dry, dryness * 0.25)
				# spokojniejsza, „malowana” zieleń (bez jaskrawych przeskoków między trójkątami)
				col = col.lerp(calm, 0.33).darkened(0.11)
				# przy budynkach trawa wydeptana i w cieniu (miękkie „przyklejenie” domów do ziemi)
				var fd := _foot_dist(foot, cx, cz)
				if fd < 1.6:
					col = col.lerp(Pal.col(0x8a9a52), 0.35 * VRand.smoothstep(1.6, 0.2, fd)).darkened(0.08 * VRand.smoothstep(1.6, 0.0, fd))
				# brzeg stawu – piasek, płycizna – ziemia
				var dp := Vector2(cx - pond.x, cz - pond.z).length()
				if dp < pond.r + 1.4:
					col = col.lerp(sand, VRand.smoothstep(pond.r + 1.4, pond.r + 0.3, dp))
				if dp < pond.r - 0.5:
					col = soil.lerp(Pal.c("soil"), VRand.smoothstep(pond.r - 0.5, pond.r - 4.0, dp) * 0.6)
				# pobocza drogi trochę bardziej wydeptane
				var dr: float = RoadField.dist(cx, cz)
				if dr < ViewLayout.ROAD_WIDTH:
					col = col.lerp(shoulder, 0.35 * VRand.smoothstep(ViewLayout.ROAD_WIDTH, ViewLayout.ROAD_WIDTH * 0.5, dr))
				col = shade(col, (rnd.next() - 0.5) * 0.03)
				t.add(tri[0], tri[1], tri[2], col)
	var mi := _mi(t.mesh(), Mat.baked({"ground": 1.0, "snow": 1.0}))
	mi.name = "Ground"
	return mi


## Prostokąty domów, kościoła i sklepu: [x, z, obrót, pół szerokości, pół głębokości].
static func _footprints() -> Array:
	var out: Array = []
	for h in ViewLayout.HOUSES:
		out.append([h.x, h.z, h.rot, h.w / 2.0 + 0.15, h.d / 2.0 + 0.15])
	for id in ViewLayout.plots():
		var p: Dictionary = ViewLayout.plots()[id]
		if p.get("home", false) and p.get("house") is Dictionary:
			out.append([p.house.x, p.house.z, p.house.rot, 2.65, 2.25])
	var s: Dictionary = ViewLayout.shop()
	out.append([s.x, s.z, 0.0, 3.65, 2.65])
	var c: Dictionary = ViewLayout.CHURCH
	out.append([c.x, c.z - 1.0, c.rot, 2.85, 4.65])
	out.append([c.x, c.z + 4.9, c.rot, 1.6, 1.6])
	return out


## Odległość punktu od najbliższego prostokąta (0 wewnątrz).
static func _foot_dist(foot: Array, x: float, z: float) -> float:
	var best := INF
	for f in foot:
		var dx: float = x - f[0]
		var dz: float = z - f[1]
		if absf(dx) > 12.0 or absf(dz) > 12.0:
			continue
		var ca := cos(-float(f[2]))
		var sa := sin(-float(f[2]))
		var lx := absf(dx * ca + dz * sa) - float(f[3])
		var lz := absf(-dx * sa + dz * ca) - float(f[4])
		var d := Vector2(maxf(lx, 0.0), maxf(lz, 0.0)).length()
		best = minf(best, d)
	return best


# ---------- boki dioramy ----------

static func build_sides() -> Node3D:
	var half := ViewLayout.half()
	var depth := -7.0
	var steps := 80
	var g := Node3D.new()
	g.name = "Sides"
	var layers := [
		{"top": 0.0, "bottom": 0.5, "color": Pal.c("grassDark")},
		{"top": 0.5, "bottom": 2.6, "color": Pal.c("soil")},
		{"top": 2.6, "bottom": 4.6, "color": Pal.c("soilDark")},
		{"top": 4.6, "bottom": -depth, "color": Pal.col(0x6a4a36)},
	]
	var edges := [
		[Vector2(-half, half), Vector2(half, half), Vector3(0, 0, 1)], # południe
		[Vector2(half, half), Vector2(half, -half), Vector3(1, 0, 0)], # wschód
		[Vector2(half, -half), Vector2(-half, -half), Vector3(0, 0, -1)], # północ
		[Vector2(-half, -half), Vector2(-half, half), Vector3(-1, 0, 0)], # zachód
	]
	var t := Tris.new()
	for layer in layers:
		var top: float = layer.top
		var bottom: float = layer.bottom
		for e in edges:
			var out: Vector3 = e[2]
			for i in steps:
				var p0: Vector2 = (e[0] as Vector2).lerp(e[1], float(i) / steps)
				var p1: Vector2 = (e[0] as Vector2).lerp(e[1], float(i + 1) / steps)
				var h0 := ViewLayout.height_at(p0.x, p0.y)
				var h1 := ViewLayout.height_at(p1.x, p1.y)
				var w0 := sin(p0.x * 0.7 + p0.y * 0.9) * 0.15
				var w1 := sin(p1.x * 0.7 + p1.y * 0.9) * 0.15
				var a0 := h0 if top == 0.0 else h0 - top + w0
				var a1 := h1 if top == 0.0 else h1 - top + w1
				var b0 := depth if bottom >= -depth else h0 - bottom + w0
				var b1 := depth if bottom >= -depth else h1 - bottom + w1
				# drobne kamyczki w warstwach ziemi – lekko różne odcienie pasków
				var col := shade(layer.color, sin(p0.x * 1.3 + p0.y * 0.7 + top) * 0.012)
				t.add(Vector3(p0.x, a0, p0.y), Vector3(p0.x, b0, p0.y), Vector3(p1.x, a1, p1.y), col, out)
				t.add(Vector3(p1.x, a1, p1.y), Vector3(p0.x, b0, p0.y), Vector3(p1.x, b1, p1.y), col, out)
	# spód – żeby z bardzo niskiego kąta nic nie prześwitywało
	var bc := Pal.col(0x5a3e2e)
	t.add(Vector3(-half, depth, -half), Vector3(half, depth, -half), Vector3(half, depth, half), bc, Vector3.DOWN)
	t.add(Vector3(-half, depth, -half), Vector3(half, depth, half), Vector3(-half, depth, half), bc, Vector3.DOWN)
	g.add_child(_mi(t.mesh(), Mat.baked({"snow": 0.0})))
	return g


# ---------- drogi ----------

## Drogi z grafu (te same łuki, po których jadą pojazdy): pas ziemi z koleinami, wydeptanymi brzegami i trawą pośrodku.
static func build_roads() -> Node3D:
	var g := Node3D.new()
	g.name = "Roads"
	var widths: Dictionary = ViewLayout.map().roads.get("width", {})
	var samples := ViewLayout.road_samples()
	var kinds := ViewLayout.road_kinds()
	var t := Tris.new()
	for i in samples.size():
		var kind: String = kinds[i]
		var w: float = float(widths.get(kind, ViewLayout.ROAD_WIDTH if i == 0 else ViewLayout.ROAD_WIDTH * 0.75))
		var base := Pal.c("soilLight") if kind == "field" else Pal.c("road")
		_road_ribbon(t, samples[i], w, 0.06 if kind == "main" else 0.055, base, 3 + i)
	g.add_child(_mi(t.mesh(), Mat.baked({"snow": 0.8})))
	return g


static func _road_ribbon(t: Tris, pts: PackedVector2Array, width: float, lift: float, base: Color, seed_value: int) -> void:
	var rnd := VRand.new(seed_value)
	var grass_c := Pal.col(0x9cbf63)
	var rut := base.darkened(0.09)
	var edge := base.lerp(Pal.col(0xd2cc8e), 0.35)
	var crown := base.lightened(0.04)
	var gw := 0.225 # połowa pasa trawy
	# podział w poprzek (ułamki połowy szerokości, od lewej): brzeg, droga, koleina, droga, trawa, droga, koleina, droga, brzeg
	var cols := [edge, base, rut, crown, grass_c, crown, rut, base, edge]
	var widths_l := PackedFloat32Array()
	var ph := float(seed_value) * 1.7
	for k in pts.size():
		# brzeg falisty, ale gładki (fale wzdłuż drogi + drobny rozrzut)
		widths_l.append(width / 2.0 + sin(k * 0.31 + ph) * 0.13 + sin(k * 0.83 + ph * 2.0) * 0.06 + (rnd.next() - 0.5) * 0.08)
	for k in range(pts.size() - 1):
		var p0 := pts[k]
		var p1 := pts[k + 1]
		var dir := (p1 - p0).normalized()
		var side := Vector2(-dir.y, dir.x)
		var hw0 := widths_l[k]
		var hw1 := widths_l[k + 1]
		var off0 := _lanes(hw0, gw)
		var off1 := _lanes(hw1, gw)
		for j in cols.size():
			var la := p0 + side * off0[j]
			var lb := p0 + side * off0[j + 1]
			var ra := p1 + side * off1[j]
			var rb := p1 + side * off1[j + 1]
			var lift_j := lift + (0.012 if j == 4 else 0.0)
			var va := Vector3(la.x, ViewLayout.height_at(la.x, la.y) + lift_j, la.y)
			var vb := Vector3(lb.x, ViewLayout.height_at(lb.x, lb.y) + lift_j, lb.y)
			var vc := Vector3(ra.x, ViewLayout.height_at(ra.x, ra.y) + lift_j, ra.y)
			var vd := Vector3(rb.x, ViewLayout.height_at(rb.x, rb.y) + lift_j, rb.y)
			var col: Color = cols[j]
			# lekka zmienność wzdłuż drogi (kałuże, piasek)
			col = shade(col, sin(p0.x * 0.37 + p0.y * 0.29) * 0.01 + (rnd.next() - 0.5) * 0.012)
			t.add(va, vb, vc, col)
			t.add(vc, vb, vd, col)


static func _lanes(hw: float, gw: float) -> PackedFloat32Array:
	var g := minf(gw, hw * 0.16)
	return PackedFloat32Array([-hw, -hw * 0.84, -hw * 0.6, -hw * 0.42, -g, g, hw * 0.42, hw * 0.6, hw * 0.84, hw])


# ---------- staw ----------

## Staw: {"group": Node3D (scalony brzeg, lilie, trzciny, pomost), "water": MeshInstance3D, "material": ShaderMaterial}.
static func build_pond() -> Dictionary:
	var pond: Dictionary = ViewLayout.POND
	var wl := ViewLayout.WATER_LEVEL
	var group := Node3D.new()
	group.name = "Pond"
	# woda – siatka biegunowa z lekko nieregularnym brzegiem (jak CircleGeometry z JS)
	var rings := 6
	var segs := 48
	var r := float(pond.r) + 0.6
	var t := Tris.new()
	var pts := []
	for ri in rings + 1:
		var row := []
		for si in segs:
			var a := TAU * si / segs
			var k := 1.0 + sin(a * 3.0) * 0.06 + sin(a * 5.0 + 1.0) * 0.04
			var rr := r * float(ri) / rings
			row.append(Vector3(cos(a) * rr * k, 0, sin(a) * rr * k))
		pts.append(row)
	var uvs := PackedVector2Array()
	for ri in rings:
		for si in segs:
			var s2 := (si + 1) % segs
			var a: Vector3 = pts[ri][si]
			var b: Vector3 = pts[ri][s2]
			var c: Vector3 = pts[ri + 1][si]
			var d: Vector3 = pts[ri + 1][s2]
			var u0 := float(ri) / rings
			var u1 := float(ri + 1) / rings
			if ri > 0:
				t.add(a, b, c, Color.WHITE)
				uvs.append_array(_tri_uv(t, u0, u1))
			t.add(b, d, c, Color.WHITE)
			uvs.append_array(_tri_uv(t, u0, u1))
	t.uv = uvs
	var water_mat := ShaderMaterial.new()
	water_mat.shader = WATER_SHADER
	water_mat.set_shader_parameter("shallow", Pal.col(0x74c6d6))
	water_mat.set_shader_parameter("deep", Pal.col(0x2f83a8))
	var water := _mi(t.mesh(), water_mat)
	water.name = "Water"
	water.position = Vector3(pond.x, wl, pond.z)
	group.add_child(water)

	var deco := Node3D.new()
	deco.name = "PondDeco"
	group.add_child(deco)
	# pomost (najpierw – bryły z UV na początku scalania)
	var pier := Parts.group(group, float(pond.x) + 1.5, wl + 0.3, float(pond.z) - float(pond.r) + 0.4)
	pier.rotation.y = -0.15
	for i in 5:
		Parts.box(pier, 1.4, 0.1, 0.42, Pal.c("plank") if i % 2 else Pal.c("woodLight"), 0, 0, i * 0.46)
	for pp in [[-0.6, 0.0], [0.6, 0.0], [-0.6, 1.9], [0.6, 1.9]]:
		Parts.cyl(pier, 0.08, 0.08, 1.2, Pal.c("woodDark"), pp[0], -0.4, pp[1], 5)
	var rnd := VRand.new(11)
	# liście lilii wodnych (z wycięciem) i kwiaty
	var pad := _pad_mesh()
	for i in 9:
		var a := rnd.next() * TAU
		var rr := rnd.next() * (float(pond.r) - 1.5)
		var p := Vector3(pond.x + cos(a) * rr, wl + 0.03, pond.z + sin(a) * rr)
		var m := Parts.mesh(deco, pad, 0x5f9e4a, p.x, p.y, p.z)
		m.rotation.y = rnd.next() * TAU
		m.scale = Vector3.ONE * (0.7 + rnd.next() * 0.6)
		if rnd.next() < 0.4:
			Parts.ico(deco, 0.14, 0xf6c6d8, p.x + 0.1, p.y + 0.08, p.z)
			Parts.ico(deco, 0.06, 0xf7d24a, p.x + 0.1, p.y + 0.17, p.z)
	# trzciny i kamienie na brzegu
	var reed_mat := Mat.of(0x7aa84e, {"wind": [0.1, 1.4], "foliage": 0.6})
	var top_mat := Mat.of(0x8a5a3c, {"wind": [0.1, 1.4]})
	var stem_mesh := _shifted(Geo.cyl(0.03, 0.05, 1.4, 4), 0.7)
	var top_mesh := _shifted(Geo.cyl(0.09, 0.09, 0.35, 5), 1.35)
	for i in 26:
		var a := rnd.next() * TAU
		var rr := float(pond.r) + (rnd.next() - 0.3) * 1.3
		var x := float(pond.x) + cos(a) * rr
		var z := float(pond.z) + sin(a) * rr
		if rnd.next() < 0.65:
			var reed := Parts.group(deco, x, maxf(ViewLayout.height_at(x, z), wl), z)
			for k in 3:
				var sp := Vector3((rnd.next() - 0.5) * 0.4, 0, (rnd.next() - 0.5) * 0.4)
				var stem := Parts.mesh(reed, stem_mesh, 0x7aa84e, sp.x, sp.y, sp.z, reed_mat)
				stem.rotation.z = (rnd.next() - 0.5) * 0.25
				stem.scale.y = 0.7 + rnd.next() * 0.5
				if rnd.next() < 0.6:
					var top := Parts.mesh(reed, top_mesh, 0x8a5a3c, sp.x, sp.y, sp.z, top_mat)
					top.rotation.z = stem.rotation.z
					top.scale.y = stem.scale.y
		else:
			var rock := Parts.mesh(deco, preload("res://view/models/nature.gd").geo("rock"), Pal.c("stone"), x, ViewLayout.height_at(x, z) + 0.05, z, Mat.of(Pal.c("stone"), {"snow": 1.0}))
			rock.scale = Vector3.ONE * (0.3 + rnd.next() * 0.35) * 2.0
			rock.scale.y *= 0.6
			rock.rotation = Vector3(rnd.next(), rnd.next() * 3.0, rnd.next())
	MeshKit.merge_static(deco, false, false)
	MeshKit.merge_static(pier)
	return {"group": group, "water": water, "material": water_mat}


static func _tri_uv(t: Tris, _u0: float, _u1: float) -> PackedVector2Array:
	# UV.x = odległość od środka (0..1) – z promienia wierzchołka
	var out := PackedVector2Array()
	var n := t.v.size()
	for k in range(n - 3, n):
		var p := t.v[k]
		var rr := Vector2(p.x, p.z).length() / (float(ViewLayout.POND.r) + 0.6)
		out.append(Vector2(clampf(rr, 0.0, 1.0), 0.0))
	return out


## Liść lilii: płaski krążek z wycięciem (jak CylinderGeometry z thetaLength = 1,75π).
static func _pad_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var seg := 7
	var r := 0.45
	var h := 0.02
	var a0 := 0.4
	var span := PI * 1.75
	for i in seg:
		var t0 := a0 + span * i / seg
		var t1 := a0 + span * (i + 1) / seg
		var p0 := Vector3(sin(t0) * r, h, cos(t0) * r)
		var p1 := Vector3(sin(t1) * r, h, cos(t1) * r)
		var c := Vector3(0, h, 0)
		v.append_array([c, p0, p1])
		# brzeg
		var q0 := p0 - Vector3(0, 2 * h, 0)
		var q1 := p1 - Vector3(0, 2 * h, 0)
		v.append_array([p0, q0, p1, p1, q0, q1])
	# ustawiamy przód na zewnątrz / w górę
	var fixed := PackedVector3Array()
	for k in range(0, v.size(), 3):
		var a := v[k]
		var b := v[k + 1]
		var c2 := v[k + 2]
		var n := (b - a).cross(c2 - a)
		var center := (a + b + c2) / 3.0
		var want := Vector3.UP if absf(n.normalized().y) > 0.5 else Vector3(center.x, 0, center.z)
		if n.dot(want) < 0.0:
			fixed.append_array([a, c2, b])
		else:
			fixed.append_array([a, b, c2])
	return Geo.from_triangles(fixed)


static var _shift_cache := {}


## Bryła przesunięta w górę o dy (początek u podstawy – łatwe skalowanie wysokości).
static func _shifted(m: ArrayMesh, dy: float) -> ArrayMesh:
	var key := "%d|%s" % [m.get_instance_id(), dy]
	if _shift_cache.has(key):
		return _shift_cache[key]
	var st := SurfaceTool.new()
	st.append_from(m, 0, Transform3D(Basis(), Vector3(0, dy, 0)))
	var out := st.commit()
	_shift_cache[key] = out
	return out
