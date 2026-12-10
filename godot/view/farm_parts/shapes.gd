extends RefCounted
## Bryły, których brakuje w Geo (gospodarstwo): półkula, torus (pierścień), krążek, przesunięte kopie brył.
## Wszystko płasko cieniowane, z pamięcią podręczną (ta sama bryła = ta sama siatka – NIE zmieniaj wyniku).
## Trójkąty liczymy w kolejności Three.js i odwracamy dla Godota (przód = zgodnie ze wskazówkami zegara).

static var _cache := {}


## Półkula (jak SphereGeometry(r, wSeg, hSeg, 0, 2π, 0, π/2)) – kopczyk piwniczki, kopuła silosu. Bez dna.
static func hemisphere(r: float, w_seg: int = 10, h_seg: int = 6) -> ArrayMesh:
	var key := "hemi|%s|%d|%d" % [r, w_seg, h_seg]
	if _cache.has(key):
		return _cache[key]
	var tris := PackedVector3Array()
	var pt := func(i: int, j: int) -> Vector3:
		var phi := float(i) / w_seg * TAU
		var th := float(j) / h_seg * PI * 0.5
		return Vector3(-cos(phi) * sin(th), cos(th), sin(phi) * sin(th)) * r
	for j in h_seg:
		for i in w_seg:
			var a: Vector3 = pt.call(i, j)
			var b: Vector3 = pt.call(i + 1, j)
			var c: Vector3 = pt.call(i + 1, j + 1)
			var d: Vector3 = pt.call(i, j + 1)
			if j > 0:
				_tri_out(tris, a, b, c, (a + b + c) / 3.0)
			_tri_out(tris, a, c, d, (a + c + d) / 3.0)
	_cache[key] = _commit(tris)
	return _cache[key]


## Torus (jak TorusGeometry(R, r, radial, tubular, arc)) w płaszczyźnie XY – pasek dzwonka, ogonek świni.
static func torus(big_r: float, tube: float, radial: int = 4, tubular: int = 10, arc: float = TAU) -> ArrayMesh:
	var key := "torus|%s|%s|%d|%d|%s" % [big_r, tube, radial, tubular, arc]
	if _cache.has(key):
		return _cache[key]
	var tris := PackedVector3Array()
	var pt := func(i: int, j: int) -> Array:
		var u := float(i) / tubular * arc
		var v := float(j) / radial * TAU
		var center := Vector3(big_r * cos(u), big_r * sin(u), 0.0)
		var p := Vector3((big_r + tube * cos(v)) * cos(u), (big_r + tube * cos(v)) * sin(u), tube * sin(v))
		return [p, center]
	for i in tubular:
		for j in radial:
			var a: Array = pt.call(i, j)
			var b: Array = pt.call(i + 1, j)
			var c: Array = pt.call(i + 1, j + 1)
			var d: Array = pt.call(i, j + 1)
			var ctr: Vector3 = (a[1] + b[1]) / 2.0
			_tri_out(tris, a[0], b[0], c[0], (a[0] + b[0] + c[0]) / 3.0 - ctr)
			_tri_out(tris, a[0], c[0], d[0], (a[0] + c[0] + d[0]) / 3.0 - ctr)
	_cache[key] = _commit(tris)
	return _cache[key]


## Płaski krążek w płaszczyźnie XZ (normalna w górę) – woda w balii, błotko.
static func disc(r: float, seg: int = 10) -> ArrayMesh:
	var key := "disc|%s|%d" % [r, seg]
	if _cache.has(key):
		return _cache[key]
	var tris := PackedVector3Array()
	for i in seg:
		var a0 := float(i) / seg * TAU
		var a1 := float(i + 1) / seg * TAU
		_tri_out(tris, Vector3.ZERO, Vector3(cos(a0) * r, 0, sin(a0) * r), Vector3(cos(a1) * r, 0, sin(a1) * r), Vector3.UP)
	_cache[key] = _commit(tris)
	return _cache[key]


## Otwarty walec (bez denek) – balia na wodę.
static func tube(r_top: float, r_bottom: float, h: float, seg: int = 10) -> ArrayMesh:
	var key := "tube|%s|%s|%s|%d" % [r_top, r_bottom, h, seg]
	if not _cache.has(key):
		_cache[key] = Geo.cyl(r_top, r_bottom, h, seg, true)
	return _cache[key]


## Kopia bryły z przekształceniem (np. stożek z podstawą w y = 0 zamiast środka) – do MultiMesh.
static func transformed(key: String, src: Mesh, xf: Transform3D) -> ArrayMesh:
	var k := "xf|" + key
	if _cache.has(k):
		return _cache[k]
	var st := SurfaceTool.new()
	st.append_from(src, 0, xf)
	_cache[k] = st.commit()
	return _cache[k]


## Stożek z podstawą na y = 0 (wysokość h).
static func cone_base(r: float, h: float, seg: int) -> ArrayMesh:
	return transformed("cone_base|%s|%s|%d" % [r, h, seg], Geo.cone(r, h, seg), Transform3D(Basis.IDENTITY, Vector3(0, h / 2.0, 0)))


## Dwudziestościan przeskalowany i podniesiony (krzaki, kapusta, dynie).
static func ico_shaped(r: float, detail: int, scale: Vector3, lift: float) -> ArrayMesh:
	return transformed("ico_shaped|%s|%d|%s|%s" % [r, detail, scale, lift], Geo.ico(r, detail), Transform3D(Basis.from_scale(scale), Vector3(0, lift, 0)))


static func sphere_shaped(r: float, w: int, h: int, scale: Vector3, lift: float) -> ArrayMesh:
	return transformed("sphere_shaped|%s|%d|%d|%s|%s" % [r, w, h, scale, lift], Geo.sphere(r, w, h), Transform3D(Basis.from_scale(scale), Vector3(0, lift, 0)))


static func box_base(w: float, h: float, d: float) -> ArrayMesh:
	return transformed("box_base|%s|%s|%s" % [w, h, d], Geo.box(w, h, d), Transform3D(Basis.IDENTITY, Vector3(0, h / 2.0, 0)))


## Kopia bryły z (zerowymi) współrzędnymi tekstury – MeshKit.merge_static nie łączy brył z UV i bez UV
## w jednej grupie (Geo.ico i Geo.from_triangles nie mają UV, Geo.box/cyl/sphere mają).
static func with_uv(src: Mesh) -> ArrayMesh:
	var key := "uv|%d" % src.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	var arrays := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if not (arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array) or (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() != verts.size():
		var uv := PackedVector2Array()
		uv.resize(verts.size())
		arrays[Mesh.ARRAY_TEX_UV] = uv
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cache[key] = out
	return out


## Trójkąt w kolejności przeciwnej do wskazówek (Three.js) tak, by normalna patrzyła w stronę `out`.
static func _tri_out(tris: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	if (b - a).cross(c - a).length_squared() < 1e-12:
		return
	if (b - a).cross(c - a).dot(out) < 0.0:
		var t := b
		b = c
		c = t
	tris.append(a)
	tris.append(b)
	tris.append(c)


static func _commit(tris: PackedVector3Array) -> ArrayMesh:
	return Geo.from_triangles(tris)
