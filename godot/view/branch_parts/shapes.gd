extends RefCounted
## Bryły etapu 5, których nie ma w Geo (odpowiedniki geometrii Three.js z src/view/models/stage5.js):
## ośmiościan, torus (także łuk), koło / wycinek koła, walec z wycinkiem, płaski wielokąt (staw),
## oraz łączenie wielu brył w jedną siatkę (mergeGeometries + placed z JS) – z kolorem „wypieczonym” w wierzchołki.
## Trójkąty podajemy w kolejności z Three.js (przód przeciwnie do wskazówek zegara) – Geo.from_triangles sam je odwraca.

static var _cache := {}


## Przekształcenie jak placed() w JS: przesunięcie, obrót (Euler XYZ jak w Three.js) i skala.
static func xf(x: float = 0.0, y: float = 0.0, z: float = 0.0, sx: float = 1.0, sy: float = 1.0, sz: float = 1.0, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> Transform3D:
	var b := Basis.from_euler(Vector3(rx, ry, rz), EULER_ORDER_XYZ) * Basis.from_scale(Vector3(sx, sy, sz))
	return Transform3D(b, Vector3(x, y, z))


## Ośmiościan (OctahedronGeometry(r, 0)).
static func octa(r: float) -> ArrayMesh:
	var key := "octa|%s" % r
	if _cache.has(key):
		return _cache[key]
	var v := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	var f := [[0, 2, 4], [0, 4, 3], [0, 3, 5], [0, 5, 2], [1, 2, 5], [1, 5, 3], [1, 3, 4], [1, 4, 2]]
	var pts := PackedVector3Array()
	for face in f:
		for i in face:
			pts.append(v[i] * r)
	_cache[key] = _tris(pts)
	return _cache[key]


## Torus jak TorusGeometry(radius, tube, radialSegments, tubularSegments, arc) – w płaszczyźnie XY (oś Z).
static func torus(radius: float, tube: float, radial: int, tubular: int, arc: float = TAU, double: bool = false) -> ArrayMesh:
	var key := "torus|%s|%s|%d|%d|%s|%s" % [radius, tube, radial, tubular, arc, double]
	if _cache.has(key):
		return _cache[key]
	var verts: Array = []
	for j in radial + 1:
		for i in tubular + 1:
			var u := float(i) / tubular * arc
			var v := float(j) / radial * TAU
			verts.append(Vector3((radius + tube * cos(v)) * cos(u), (radius + tube * cos(v)) * sin(u), tube * sin(v)))
	var pts := PackedVector3Array()
	for j in range(1, radial + 1):
		for i in range(1, tubular + 1):
			var a := (tubular + 1) * j + i - 1
			var b := (tubular + 1) * (j - 1) + i - 1
			var c := (tubular + 1) * (j - 1) + i
			var d := (tubular + 1) * j + i
			_tri(pts, verts[a], verts[b], verts[d], double)
			_tri(pts, verts[b], verts[c], verts[d], double)
	_cache[key] = _tris(pts)
	return _cache[key]


## Koło albo wycinek koła (CircleGeometry(r, seg, start, length)) w płaszczyźnie XY, przodem do +Z.
static func circle(r: float, seg: int, start: float = 0.0, length: float = TAU, double: bool = false) -> ArrayMesh:
	var key := "circle|%s|%d|%s|%s|%s" % [r, seg, start, length, double]
	if _cache.has(key):
		return _cache[key]
	var pts := PackedVector3Array()
	for s in seg:
		var a0 := start + float(s) / seg * length
		var a1 := start + float(s + 1) / seg * length
		_tri(pts, Vector3(r * cos(a0), r * sin(a0), 0), Vector3(r * cos(a1), r * sin(a1), 0), Vector3.ZERO, double)
	_cache[key] = _tris(pts)
	return _cache[key]


## Walec z wycinkiem (CylinderGeometry(rTop, rBottom, h, seg, 1, openEnded, thetaStart, thetaLength)).
static func cyl_arc(r_top: float, r_bottom: float, h: float, seg: int, open_ended: bool, start: float, length: float, double: bool = false) -> ArrayMesh:
	var key := "cylarc|%s|%s|%s|%d|%s|%s|%s|%s" % [r_top, r_bottom, h, seg, open_ended, start, length, double]
	if _cache.has(key):
		return _cache[key]
	var hh := h / 2.0
	var top: Array = []
	var bottom: Array = []
	for x in seg + 1:
		var th := start + float(x) / seg * length
		top.append(Vector3(r_top * sin(th), hh, r_top * cos(th)))
		bottom.append(Vector3(r_bottom * sin(th), -hh, r_bottom * cos(th)))
	var pts := PackedVector3Array()
	for x in seg:
		var a: Vector3 = top[x]
		var b: Vector3 = bottom[x]
		var c: Vector3 = bottom[x + 1]
		var d: Vector3 = top[x + 1]
		_tri(pts, a, b, d, double)
		_tri(pts, b, c, d, double)
	if not open_ended:
		for x in seg:
			_tri(pts, top[x], top[x + 1], Vector3(0, hh, 0), double)
			_tri(pts, bottom[x + 1], bottom[x], Vector3(0, -hh, 0), double)
	_cache[key] = _tris(pts)
	return _cache[key]


## Płaski wielokąt w płaszczyźnie XZ (normalna w górę) – punkty (x, z). Np. obrys stawu.
static func flat_poly(points: PackedVector2Array, y: float = 0.0) -> ArrayMesh:
	var idx := Geometry2D.triangulate_polygon(points)
	var pts := PackedVector3Array()
	for i in range(0, idx.size(), 3):
		var a := Vector3(points[idx[i]].x, y, points[idx[i]].y)
		var b := Vector3(points[idx[i + 1]].x, y, points[idx[i + 1]].y)
		var c := Vector3(points[idx[i + 2]].x, y, points[idx[i + 2]].y)
		# kolejność jak w Three.js: przód przeciwnie do wskazówek, patrząc z góry (normalna +Y)
		if (b - a).cross(c - a).y < 0.0:
			pts.append_array([a, c, b])
		else:
			pts.append_array([a, b, c])
	return _tris(pts)


## Łączy bryły w jedną siatkę: items = [[Mesh, Transform3D, Color], ...] (kolor do wierzchołków – materiał Mat.baked
## albo Mat.of(kolor) przy białych). Lustrzane odbicie (ujemna skala) – poprawiona kolejność wierzchołków.
static func merge(items: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for it in items:
		var m: Mesh = it[0]
		var t: Transform3D = it[1]
		var col: Color = it[2] if it.size() > 2 else Color.WHITE
		var arrays := m.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		var order: PackedInt32Array
		if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
			order = idx
		else:
			order = PackedInt32Array(range(verts.size()))
		var nb := t.basis.inverse().transposed()
		var flip := t.basis.determinant() < 0.0
		for k in range(0, order.size() - 2, 3):
			var tri := [order[k], order[k + 2], order[k + 1]] if flip else [order[k], order[k + 1], order[k + 2]]
			for i in tri:
				st.set_color(col)
				st.set_uv(Vector2.ZERO)
				st.set_normal((nb * normals[i]).normalized())
				st.add_vertex(t * verts[i])
	return st.commit()


## Jedna bryła z przekształceniem (np. folia tunelu: obrót, potem rozciągnięcie) – w pamięci podręcznej.
static func transformed(key: String, m: Mesh, t: Transform3D) -> ArrayMesh:
	if not _cache.has(key):
		_cache[key] = merge([[m, t, Color.WHITE]])
	return _cache[key]


## Siatka z trójkątów w kolejności Three.js (odwracamy dla Godota), płaskie normalne, biały kolor i UV = 0
## (UV zawsze obecne – MeshKit.merge_static nie lubi mieszania siatek z UV i bez).
static func _tris(verts: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in range(0, verts.size() - 2, 3):
		for k in [0, 2, 1]:
			st.set_color(Color.WHITE)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(verts[i + k])
	st.generate_normals()
	return st.commit()


static func _tri(pts: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, double: bool) -> void:
	pts.append_array([a, b, c])
	if double:
		pts.append_array([a, c, b])
