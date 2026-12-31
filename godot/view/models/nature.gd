extends RefCounted
## Przyroda: drzewa, krzaki, kępy trawy, kwiatki, kamienie (odpowiednik src/view/models/nature.js).
## Bryły są wspólne (pamięć podręczna) – warstwa świata rysuje z nich setki sztuk jednym MultiMesh
## (res://view/world_parts/nature_scatter.gd). Pojedyncze drzewo: Models.create("tree", {"type": "oak"}).
##
## Wiatr: w JS przesunięcie = amount × maxHeight × h² (h = wysokość / maxHeight); w toy.gdshader – wind_amount × h²,
## więc tu podajemy wind_amount = amount × maxHeight (te same kołysania co w przeglądarce).

static var _geos := {}

## Materiały (opcje Mat) dla części przyrody – te same co windMat() w JS.
const TRUNK_OPTS := {"wind": [0.04, 4.0], "snow": 0.3}
const CROWN_OPTS := {"wind": [0.175, 5.0], "foliage": 1.0, "snow": 0.9}
const PINE_OPTS := {"wind": [0.15, 5.0], "foliage": 0.2, "snow": 0.9}
const BUSH_OPTS := {"wind": [0.036, 1.2], "foliage": 0.9, "snow": 0.9}
const ROCK_OPTS := {"snow": 1.0}


static func register_all() -> void:
	Models.register("tree", func(o: Dictionary) -> Node3D: return make_tree(o))


## Pojedyncze drzewo (np. ozdoba obok budynku). type: oak | pine | birch; color – kolor korony.
static func make_tree(o: Dictionary = {}) -> Node3D:
	var type: String = o.get("type", "oak")
	if not ["oak", "pine", "birch"].has(type):
		type = "oak"
	var g := Node3D.new()
	var trunk_col: Color = Pal.c("birch") if type == "birch" else Pal.c("trunk")
	Parts.mesh(g, geo(type + "Trunk"), trunk_col, 0, 0, 0, Mat.of(trunk_col, TRUNK_OPTS))
	var crown_col: Color = Pal.any(o.get("color", Pal.c("pine", 0) if type == "pine" else Pal.c("leaf", 0)))
	Parts.mesh(g, geo(type + "Crown"), crown_col, 0, 0, 0, Mat.of(crown_col, PINE_OPTS if type == "pine" else CROWN_OPTS))
	return g


## Bryła przyrody po nazwie: oakTrunk, oakCrown, pineTrunk, pineCrown, birchTrunk, birchCrown, bush, tuft, flower, rock.
static func geo(geo_name: String) -> ArrayMesh:
	if _geos.has(geo_name):
		return _geos[geo_name]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match geo_name:
		"oakTrunk":
			_add(st, Geo.cyl(0.15, 0.24, 2.3, 6), Vector3(0, 1.15, 0))
			_add(st, Geo.cyl(0.24, 0.4, 0.35, 6, true), Vector3(0, 0.17, 0)) # korzenie
			st.append_from(Geo.cyl(0.05, 0.1, 1.1, 4, true), 0, Transform3D(Basis(Vector3.BACK, -0.8), Vector3(0.4, 2.1, 0.1)))
			st.append_from(Geo.cyl(0.05, 0.1, 1.0, 4, true), 0, Transform3D(Basis(Vector3.BACK, 0.8), Vector3(-0.38, 2.0, -0.1)))
		"oakCrown":
			# kilka „obłoków” liści: duży środek i mniejsze dookoła
			_crown(st, [[1.45, 0.0, 3.25, 0.0, 0.9, 1], [1.0, 1.05, 2.75, 0.35, 0.85, 1], [0.95, -0.95, 2.9, -0.45, 0.85, 1],
				[0.85, 0.15, 2.65, -1.05, 0.8, 0], [0.8, -0.3, 2.6, 1.05, 0.8, 0], [0.95, 0.15, 4.2, -0.1, 0.85, 1]], 1.7, 5.0)
		"pineTrunk":
			_add(st, Geo.cyl(0.12, 0.2, 1.6, 5), Vector3(0, 0.8, 0))
		"pineCrown":
			# piętra gałęzi z ząbkowanym brzegiem, każde lekko obrócone
			for i in 5:
				_skirt(st, 1.55 - i * 0.28, 1.25 - i * 0.07, 0.85 + i * 0.78, 9, i * 0.5, i / 4.0)
		"birchTrunk":
			_add(st, Geo.cyl(0.09, 0.14, 3.4, 6), Vector3(0, 1.7, 0))
			for i in 6: # czarne kreski na korze
				st.set_color(Color.WHITE)
				_append_tinted(st, Geo.cyl(0.125, 0.128, 0.07, 6, true), Transform3D(Basis(), Vector3(0, 0.5 + i * 0.42, 0)), Color(0.35, 0.32, 0.32))
		"birchCrown":
			_crown(st, [[0.85, 0.0, 3.7, 0.0, 1.25, 1], [0.7, 0.5, 2.95, 0.2, 1.0, 1], [0.65, -0.5, 3.15, -0.2, 1.05, 1],
				[0.6, 0.05, 2.8, -0.5, 0.95, 0], [0.55, -0.05, 4.5, 0.05, 1.1, 0]], 2.1, 5.1)
		"bush":
			_crown(st, [[0.58, 0.0, 0.42, 0.0, 0.85, 1], [0.45, 0.52, 0.32, 0.12, 0.85, 0], [0.42, -0.47, 0.3, -0.15, 0.85, 0], [0.36, 0.05, 0.3, 0.42, 0.8, 0]], 0.0, 0.95)
		"tuft":
			_tuft(st, 9, 0.28, 0.46)
		"flower":
			_add(st, Geo.cyl(0.015, 0.015, 0.35, 3), Vector3(0, 0.17, 0))
			_ico_at(st, 0.085, 0, 0.38, 0)
		"rock":
			_add(st, _dodeca(), Vector3.ZERO)
		_:
			push_error("Brak bryły przyrody: " + geo_name)
	var m := st.commit()
	_geos[geo_name] = m
	return m


## Korona z „obłoków” liści: [promień, x, y, z, spłaszczenie, podział]. Dół i środek ciemniejsze, góra jaśniejsza i cieplejsza
## (malowane światło – drzewo jest puszyste także bez drogich efektów); powierzchnia lekko nierówna.
static func _crown(st: SurfaceTool, lobes: Array, y0: float, y1: float) -> void:
	for l in lobes:
		var c := Vector3(l[1], l[2], l[3])
		var arr := Geo.ico(l[0], l[5]).surface_get_arrays(0)
		var src: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for t in range(0, src.size(), 3):
			var p: Array = []
			for k in 3:
				var v := src[t + k]
				var bump := 1.0 + 0.09 * sin(v.x * 7.0 / l[0] + c.x * 5.0) * cos(v.z * 6.0 / l[0] + c.y * 3.0) + 0.05 * sin(v.y * 9.0 / l[0])
				p.append(Vector3(v.x, v.y * l[4], v.z) * bump + c)
			var n: Vector3 = (p[2] - p[0]).cross(p[1] - p[0]).normalized()
			for q in p:
				var h := clampf((q.y - y0) / (y1 - y0), 0.0, 1.0)
				# miękka normalna: trochę płaska ściana, trochę kula całej korony
				var round_n: Vector3 = (q - Vector3(0, lerpf(y0, y1, 0.4), 0)).normalized()
				st.set_normal((n * 0.45 + round_n * 0.55).normalized())
				st.set_color(_leaf_shade(h * 0.75 + clampf((q.y - c.y) / l[0], -1.0, 1.0) * 0.2 + 0.1))
				st.add_vertex(q)


static func _leaf_shade(h: float) -> Color:
	return Color(0.58, 0.7, 0.62).lerp(Color(0.97, 0.96, 0.86), clampf(h, 0.0, 1.0))


## Piętro świerka: stożek o ząbkowanym brzegu; brzeg jaśniejszy, przy pniu i od spodu ciemno.
static func _skirt(st: SurfaceTool, r: float, h: float, y: float, seg: int, turn: float, level: float) -> void:
	var top := Vector3(0, y + h, 0)
	var under := Vector3(0, y + h * 0.3, 0)
	for i in seg * 2:
		var p: Array = []
		for k in 2:
			var a := turn + PI * (i + k) / seg
			var out := (i + k) % 2 == 0
			p.append(Vector3(cos(a) * r * (1.0 if out else 0.72), y + (0.0 if out else 0.16), sin(a) * r * (1.0 if out else 0.72)))
		var n: Vector3 = (p[1] - top).cross(p[0] - top).normalized()
		if n.y < 0.0:
			n = -n
		for q in [top, p[0], p[1]]:
			st.set_normal((n + Vector3(q.x, 0.3, q.z).normalized() * 0.4).normalized())
			st.set_color(_leaf_shade(0.15 + level * 0.35 + (0.0 if q == top else 0.45)))
			st.add_vertex(q)
		for q in [under, p[1], p[0]]:
			st.set_normal(Vector3.DOWN)
			st.set_color(_leaf_shade(0.0))
			st.add_vertex(q)


## Kępa trawy: wąskie, wygięte źdźbła rozchodzące się na boki (3 trójkąty każde, widoczne z obu stron).
static func _tuft(st: SurfaceTool, blades: int, spread: float, height: float) -> void:
	for i in blades:
		var a := i * 2.4
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x) * 0.032
		var root_p := dir * spread * (0.2 + 0.8 * fmod(i * 0.618, 1.0))
		var h := height * (0.65 + 0.5 * fmod(i * 0.381, 1.0))
		var mid := root_p + dir * 0.05 + Vector3(0, h * 0.55, 0)
		var end := root_p + dir * 0.17 + Vector3(0, h, 0)
		st.set_color(Color.WHITE)
		st.set_normal(Vector3.UP)
		for q in [root_p - side, root_p + side, mid + side * 0.8, root_p - side, mid + side * 0.8, mid - side * 0.8, mid - side * 0.8, mid + side * 0.8, end]:
			st.add_vertex(q)


static func _append_tinted(st: SurfaceTool, m: Mesh, xf: Transform3D, tint: Color) -> void:
	var arr := m.surface_get_arrays(0)
	for k in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
		st.set_color(tint)
		st.set_normal(arr[Mesh.ARRAY_NORMAL][k])
		st.add_vertex(xf * arr[Mesh.ARRAY_VERTEX][k])


static func _add(st: SurfaceTool, m: Mesh, at: Vector3) -> void:
	st.append_from(m, 0, Transform3D(Basis(), at))


static func _ico_at(st: SurfaceTool, r: float, x: float, y: float, z: float, sx: float = 1.0, sy: float = 1.0, sz: float = 1.0) -> void:
	st.append_from(Geo.ico(r, 0), 0, Transform3D(Basis.from_scale(Vector3(sx, sy, sz)), Vector3(x, y, z)))


## Dwunastościan foremny (kamień) o promieniu 0,5 – jak DodecahedronGeometry(0.5, 0).
static func _dodeca() -> ArrayMesh:
	if _geos.has("_dodeca"):
		return _geos["_dodeca"]
	var t := (1.0 + sqrt(5.0)) / 2.0
	var r := 1.0 / t
	var v := [Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, -1), Vector3(-1, 1, 1),
		Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(1, 1, -1), Vector3(1, 1, 1),
		Vector3(0, -r, -t), Vector3(0, -r, t), Vector3(0, r, -t), Vector3(0, r, t),
		Vector3(-r, -t, 0), Vector3(-r, t, 0), Vector3(r, -t, 0), Vector3(r, t, 0),
		Vector3(-t, 0, -r), Vector3(t, 0, -r), Vector3(-t, 0, r), Vector3(t, 0, r)]
	# ściany (trójkąty) jak w DodecahedronGeometry z Three.js
	var idx := [3, 11, 7, 3, 7, 15, 3, 15, 13, 7, 19, 17, 7, 17, 6, 7, 6, 15, 17, 4, 8, 17, 8, 10, 17, 10, 6,
		8, 0, 16, 8, 16, 2, 8, 2, 10, 0, 12, 1, 0, 1, 18, 0, 18, 16, 6, 10, 2, 6, 2, 13, 6, 13, 15,
		2, 16, 18, 2, 18, 3, 2, 3, 13, 18, 1, 9, 18, 9, 11, 18, 11, 3, 4, 14, 12, 4, 12, 0, 4, 0, 8,
		11, 9, 5, 11, 5, 19, 11, 19, 7, 19, 5, 14, 19, 14, 4, 19, 4, 17, 1, 12, 14, 1, 14, 5, 1, 5, 9]
	var verts := PackedVector3Array()
	for i in idx:
		verts.append((v[i] as Vector3).normalized() * 0.5)
	# Geo.from_triangles: kolejność z Three.js (sam ustawi przód) – sprawdzamy jeszcze kierunek normalnych
	var fixed := PackedVector3Array()
	for k in range(0, verts.size(), 3):
		var a := verts[k]
		var b := verts[k + 1]
		var c := verts[k + 2]
		var n := (b - a).cross(c - a)
		if n.dot(a + b + c) < 0.0:
			fixed.append_array([a, c, b])
		else:
			fixed.append_array([a, b, c])
	var m := Geo.from_triangles(fixed)
	_geos["_dodeca"] = m
	return m
