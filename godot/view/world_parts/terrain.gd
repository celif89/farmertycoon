extends RefCounted
## Teren dioramy (odpowiednik src/view/terrain.js): pofalowana łąka z kolorami „patchworku”, boki dioramy
## (warstwy ziemi), drogi z koleinami i pasem trawy, staw z wodą (własny shader), liliami, trzciną, kamieniami i pomostem.
## Wysokość terenu: ViewLayout.height_at (co do bitu jak w JS).

const RoadField := preload("res://view/world_parts/road_field.gd")
const GROUND_SHADER := preload("res://view/world_parts/ground.gdshader")
const ROAD_SHADER := preload("res://view/world_parts/road.gdshader")
## Kolor łąki (przed plamami z shadera) – ten sam mają kępki trawy.
const GRASS := Color(0.525, 0.665, 0.385)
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

## Gładka siatka: kolor wierzchołka = podłoże, alfa = ile trawy. Plamy, źdźbła i śnieg dorysowuje ground.gdshader.
static func build_ground() -> MeshInstance3D:
	var seg := 150
	var size := ViewLayout.size()
	var half := size / 2.0
	var step := size / seg
	var foot := _footprints()
	var n := (seg + 1) * (seg + 1)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(n)
	normals.resize(n)
	cols.resize(n)
	for iz in seg + 1:
		for ix in seg + 1:
			var x := -half + ix * step
			var z := -half + iz * step
			verts[iz * (seg + 1) + ix] = Vector3(x, ViewLayout.height_at(x, z), z)
	for iz in seg + 1:
		for ix in seg + 1:
			var i := iz * (seg + 1) + ix
			var x0 := i - 1 if ix > 0 else i
			var x1 := i + 1 if ix < seg else i
			var z0 := i - seg - 1 if iz > 0 else i
			var z1 := i + seg + 1 if iz < seg else i
			normals[i] = (verts[z1] - verts[z0]).cross(verts[x1] - verts[x0]).normalized()
			cols[i] = ground_color(verts[i].x, verts[i].z, foot)
	var idx := PackedInt32Array()
	for iz in seg:
		for ix in seg:
			var a := iz * (seg + 1) + ix
			var b := a + seg + 1
			idx.append_array([a, a + 1, b, a + 1, b + 1, b])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := _mi(m, Mat.shader(GROUND_SHADER))
	mi.name = "Ground"
	return mi


## Kolor podłoża w punkcie; alfa = ile tu trawy (0 – ziemia, piasek).
static func ground_color(x: float, z: float, foot: Array) -> Color:
	var pond: Dictionary = ViewLayout.POND
	var col := GRASS
	var grass := 1.0
	# przy budynkach trawa wydeptana i w cieniu (miękkie „przyklejenie” domów do ziemi)
	var fd := _foot_dist(foot, x, z)
	if fd < 2.2:
		var k := VRand.smoothstep(2.2, 0.0, fd)
		col = col.lerp(Pal.col(0x8d8a55), 0.6 * k).darkened(0.16 * k)
		grass = 1.0 - 0.45 * k
	# brzeg stawu – piasek, dno – ziemia
	var dp := Vector2(x - pond.x, z - pond.z).length()
	if dp < pond.r + 2.4:
		var k := VRand.smoothstep(pond.r + 2.4, pond.r + 0.5, dp)
		col = col.lerp(Pal.c("sand"), k)
		grass *= 1.0 - k
	if dp < pond.r - 0.5:
		col = Pal.c("soilLight").lerp(Pal.c("soil"), VRand.smoothstep(pond.r - 0.5, pond.r - 4.0, dp) * 0.6)
	# pobocza drogi trochę bardziej wydeptane
	var dr: float = RoadField.dist(x, z)
	if dr < ViewLayout.ROAD_WIDTH * 1.2:
		var k := VRand.smoothstep(ViewLayout.ROAD_WIDTH * 1.2, ViewLayout.ROAD_WIDTH * 0.4, dr)
		col = col.lerp(Pal.col(0xb3ae6a), 0.5 * k)
		grass *= 1.0 - 0.3 * k
	col.a = grass
	return col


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

## Drogi z grafu (te same łuki, po których jadą pojazdy): wstęgi z miękkim brzegiem wtopionym w łąkę.
## Koleiny, pas trawy i postrzępione krawędzie rysuje road.gdshader (UV.x – w poprzek, UV.y – wzdłuż).
static func build_roads() -> Node3D:
	var g := Node3D.new()
	g.name = "Roads"
	var widths: Dictionary = ViewLayout.map().roads.get("width", {})
	var samples := ViewLayout.road_samples()
	var kinds := ViewLayout.road_kinds()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in samples.size():
		var kind: String = kinds[i]
		var w: float = float(widths.get(kind, ViewLayout.ROAD_WIDTH if i == 0 else ViewLayout.ROAD_WIDTH * 0.75))
		var base := Pal.col(0xb99468) if kind == "field" else Pal.col(0xcfb184)
		_road_ribbon(st, samples[i], w * 1.22, 0.055 + 0.003 * (i % 4), base)
	var m := st.commit()
	var mi := _mi(m, Mat.shader(ROAD_SHADER))
	mi.sorting_offset = -50.0 # najpierw drogi, potem dym, woda i cienie chmur
	g.add_child(mi)
	return g


static func _road_ribbon(st: SurfaceTool, pts: PackedVector2Array, width: float, lift: float, base: Color) -> void:
	var across := [-1.0, -0.6, -0.2, 0.2, 0.6, 1.0]
	var rows: Array = []
	var along := 0.0
	var edge := ViewLayout.half() - 1.0
	for k in pts.size():
		var p := pts[k]
		if k > 0:
			along += p.distance_to(pts[k - 1])
		var dir := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var side := Vector2(-dir.y, dir.x) * width / 2.0
		# koniec drogi rozpływa się w trawie (na brzegu mapy – nie)
		var c := base
		if (k == 0 or k == pts.size() - 1) and maxf(absf(p.x), absf(p.y)) < edge:
			c.a = 0.0
		var row: Array = []
		for u in across:
			var q: Vector2 = p + side * u
			row.append([Vector3(q.x, ViewLayout.height_at(q.x, q.y) + lift, q.y), Vector2(u, along), c])
		rows.append(row)
	for k in rows.size() - 1:
		for j in across.size() - 1:
			var a: Array = rows[k][j]
			var b: Array = rows[k][j + 1]
			var c: Array = rows[k + 1][j + 1]
			var d: Array = rows[k + 1][j]
			for v in [a, d, b, b, d, c]:
				st.set_color(v[2])
				st.set_uv(v[1])
				st.set_normal(Vector3.UP)
				st.add_vertex(v[0])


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
