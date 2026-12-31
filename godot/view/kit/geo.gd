class_name Geo
extends RefCounted
## Bryły low-poly z „płaskim cieniowaniem” (każda ściana ma własną normalną – wygląd zabawki z klocków).
## Odpowiednik geometrii Three.js używanych w modelach (BoxGeometry, CylinderGeometry, ConeGeometry,
## SphereGeometry, IcosahedronGeometry, PlaneGeometry, ExtrudeGeometry). Wynik jest w pamięci podręcznej
## (ta sama bryła = ten sam ArrayMesh) – NIE zmieniaj zwróconych siatek.
##
## Osie jak w Three.js: Y w górę, bryły wyśrodkowane w (0,0,0) (cylinder/stożek: środek wysokości).

static var _cache := {}


static func box(w: float, h: float, d: float) -> ArrayMesh:
	var key := "box|%s|%s|%s" % [w, h, d]
	if not _cache.has(key):
		var m := BoxMesh.new()
		m.size = Vector3(w, h, d)
		_cache[key] = flatten(m)
	return _cache[key]


## Ściana budynku: prostopadłościan ciemniejszy przy ziemi (malowany cień – dom „stoi” na trawie także bez SSAO).
static func wall(w: float, h: float, d: float) -> ArrayMesh:
	var key := "wall|%s|%s|%s" % [w, h, d]
	if not _cache.has(key):
		var arr := box(w, h, d).surface_get_arrays(0)
		var cols := PackedColorArray()
		for v in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			cols.append(Color(0.8, 0.78, 0.8) if v.y < 0.0 else Color.WHITE)
		arr[Mesh.ARRAY_COLOR] = cols
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_cache[key] = m
	return _cache[key]


## Walec (rTop, rBottom jak w Three.js; seg – liczba boków).
static func cyl(r_top: float, r_bottom: float, h: float, seg: int = 6, open_ended: bool = false) -> ArrayMesh:
	var key := "cyl|%s|%s|%s|%d|%s" % [r_top, r_bottom, h, seg, open_ended]
	if not _cache.has(key):
		var m := CylinderMesh.new()
		m.top_radius = r_top
		m.bottom_radius = r_bottom
		m.height = h
		m.radial_segments = seg
		m.rings = 0
		m.cap_top = not open_ended
		m.cap_bottom = not open_ended
		_cache[key] = flatten(m)
	return _cache[key]


static func cone(r: float, h: float, seg: int = 6) -> ArrayMesh:
	return cyl(0.0, r, h, seg)


## Kula: w_seg – podział poziomy (południki), h_seg – pionowy (równoleżniki), jak SphereGeometry.
static func sphere(r: float, w_seg: int = 8, h_seg: int = 6) -> ArrayMesh:
	var key := "sph|%s|%d|%d" % [r, w_seg, h_seg]
	if not _cache.has(key):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = w_seg
		m.rings = maxi(1, h_seg - 1)
		_cache[key] = flatten(m)
	return _cache[key]


## Dwudziestościan (detail 0) albo zaokrąglony (detail 1) – korony drzew, krzaki, kamienie.
static func ico(r: float, detail: int = 0) -> ArrayMesh:
	var key := "ico|%s|%d" % [r, detail]
	if _cache.has(key):
		return _cache[key]
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var f := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var tris: Array = []
	for face in f:
		tris.append([v[face[0]].normalized(), v[face[1]].normalized(), v[face[2]].normalized()])
	for _i in detail:
		var next: Array = []
		for tri in tris:
			var a: Vector3 = tri[0]
			var b: Vector3 = tri[1]
			var c: Vector3 = tri[2]
			var ab := (a + b).normalized()
			var bc := (b + c).normalized()
			var ca := (c + a).normalized()
			next.append_array([[a, ab, ca], [b, bc, ab], [c, ca, bc], [ab, bc, ca]])
		tris = next
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	st.set_color(Color.WHITE)
	for tri in tris:
		# Godot: przednia ściana zgodnie z ruchem wskazówek – odwracamy kolejność
		for p in [tri[0], tri[2], tri[1]]:
			st.add_vertex(p * r)
	st.generate_normals()
	_cache[key] = st.commit()
	return _cache[key]


## Płaski prostokąt w płaszczyźnie XZ (normalna w górę).
static func plane(w: float, d: float) -> ArrayMesh:
	var key := "plane|%s|%s" % [w, d]
	if not _cache.has(key):
		var m := PlaneMesh.new()
		m.size = Vector2(w, d)
		_cache[key] = flatten(m)
	return _cache[key]


## Graniastosłup z wielokąta 2D (punkty w płaszczyźnie XY, wyciągnięty wzdłuż +Z o depth) – jak ExtrudeGeometry bez fazowania.
static func extrude(points: PackedVector2Array, depth: float) -> ArrayMesh:
	var key := "ext|%s|%s" % [var_to_str(points), depth]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	st.set_color(Color.WHITE)
	var pts := points
	if _area(pts) < 0.0:
		pts = _reversed(pts)
	var idx := Geometry2D.triangulate_polygon(pts)
	# przód (z = depth) i tył (z = 0)
	for i in range(0, idx.size(), 3):
		var a := pts[idx[i]]
		var b := pts[idx[i + 1]]
		var c := pts[idx[i + 2]]
		for p in [a, c, b]:
			st.add_vertex(Vector3(p.x, p.y, depth))
		for p in [a, b, c]:
			st.add_vertex(Vector3(p.x, p.y, 0.0))
	# boki
	var n := pts.size()
	for i in n:
		var p := pts[i]
		var q := pts[(i + 1) % n]
		var v0 := Vector3(p.x, p.y, 0.0)
		var v1 := Vector3(q.x, q.y, 0.0)
		var v2 := Vector3(q.x, q.y, depth)
		var v3 := Vector3(p.x, p.y, depth)
		for v in [v0, v2, v1, v0, v3, v2]:
			st.add_vertex(v)
	st.generate_normals()
	_cache[key] = st.commit()
	return _cache[key]


## Dowolna siatka z trójkątów (lista Vector3, po 3 na trójkąt, przód = przeciwnie do wskazówek jak w Three.js).
static func from_triangles(verts: PackedVector3Array, colors: PackedColorArray = PackedColorArray()) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in range(0, verts.size() - 2, 3):
		for k in [0, 2, 1]:
			st.set_color(colors[i + k] if colors.size() > i + k else Color.WHITE)
			st.add_vertex(verts[i + k])
	st.generate_normals()
	return st.commit()


## Siatka prymitywu Godota → płaskie cieniowanie + biały kolor wierzchołków (do wypiekania kolorów).
static func flatten(src: Mesh) -> ArrayMesh:
	var arrays := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	st.set_color(Color.WHITE)
	var order: PackedInt32Array
	if indices is PackedInt32Array and (indices as PackedInt32Array).size() > 0:
		order = indices
	else:
		order = PackedInt32Array(range(verts.size()))
	var has_uv: bool = uvs is PackedVector2Array and (uvs as PackedVector2Array).size() == verts.size()
	for i in order:
		if has_uv:
			st.set_uv(uvs[i])
		st.add_vertex(verts[i])
	st.generate_normals()
	return st.commit()


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		a += p[i].x * q.y - q.x * p[i].y
	return a * 0.5


static func _reversed(p: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(p.size() - 1, -1, -1):
		out.append(p[i])
	return out
