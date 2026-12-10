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
			_add(st, Geo.cyl(0.16, 0.26, 2.2, 5), Vector3(0, 1.1, 0))
		"oakCrown":
			_ico_at(st, 1.5, 0, 3.1, 0, 1, 0.9, 1)
			_ico_at(st, 1.05, 0.9, 2.6, 0.3)
			_ico_at(st, 1.0, -0.8, 2.8, -0.4)
			_ico_at(st, 0.9, 0.1, 4.0, -0.2)
		"pineTrunk":
			_add(st, Geo.cyl(0.12, 0.2, 1.6, 5), Vector3(0, 0.8, 0))
		"pineCrown":
			for v in [[1.5, 1.8, 1.6], [1.15, 1.6, 2.6], [0.8, 1.4, 3.5]]:
				_add(st, Geo.cone(v[0], v[1], 6), Vector3(0, v[2], 0))
		"birchTrunk":
			_add(st, Geo.cyl(0.1, 0.15, 3.2, 5), Vector3(0, 1.6, 0))
		"birchCrown":
			_ico_at(st, 0.9, 0, 3.4, 0, 1, 1.3, 1)
			_ico_at(st, 0.7, 0.4, 2.7, 0.2)
			_ico_at(st, 0.6, -0.4, 3.0, -0.2)
		"bush":
			_ico_at(st, 0.6, 0, 0.45, 0)
			_ico_at(st, 0.45, 0.5, 0.35, 0.1)
			_ico_at(st, 0.42, -0.45, 0.32, -0.15)
		"tuft":
			# cztery źdźbła-stożki, każde lekko odchylone (jak w JS: translate → rotateZ → rotateY → translate)
			for i in 4:
				var h := 0.45 + float(i % 2) * 0.15
				var xf := Transform3D(Basis(), Vector3(0, 0.22, 0))
				xf = Transform3D(Basis(Vector3.BACK, (float(i) - 1.5) * 0.25), Vector3.ZERO) * xf
				xf = Transform3D(Basis(Vector3.UP, float(i) * 1.7), Vector3.ZERO) * xf
				xf = Transform3D(Basis(), Vector3(cos(i * 2.1) * 0.08, 0, sin(i * 2.1) * 0.08)) * xf
				# źdźbło bez dna (otwarty stożek) – dna i tak nie widać, a kępek jest tysiące
				st.append_from(Geo.cyl(0.0, 0.06, h, 3, true), 0, xf)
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
