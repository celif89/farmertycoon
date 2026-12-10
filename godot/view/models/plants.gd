extends RefCounted
## Bryły roślin ogrodowych i polnych (etap 5) do rysowania jako MultiMesh – odpowiednik src/view/models/plants.js.
## Każda bryła: podstawa w (0, 0, 0), wysokość = 1, szerokość (średnica) = 1, kolor wierzchołków biały –
## kolor nadaje widok na sztukę (kolor instancji), wielkość: skala (w, h, w) z VISUALS × wzrost.
##
## Użycie: `const Plants := preload("res://view/models/plants.gd")`, `Plants.mesh("carrot")`, `Plants.VISUALS`.

## Sugerowany wygląd na grządce 2 × 2 m: grid – roślin w rzędzie, w/h – szerokość/wysokość w metrach przy pełnym wzroście.
const VISUALS := {
	"radish": {"grid": 6, "w": 0.22, "h": 0.16, "color": "#7cb556"},
	"carrot": {"grid": 6, "w": 0.24, "h": 0.32, "color": "#6aa84e"},
	"lettuce": {"grid": 3, "w": 0.38, "h": 0.24, "color": "#9ccc6c"},
	"parsley": {"grid": 4, "w": 0.28, "h": 0.3, "color": "#4f9a45"},
	"strawberry": {"grid": 3, "w": 0.4, "h": 0.22, "color": "#5f9e4a"},
	"rapeseed": {"grid": 5, "w": 0.34, "h": 1.25, "color": "#e8cf3a"},
	"buckwheat": {"grid": 5, "w": 0.32, "h": 0.75, "color": "#e6dcc8"},
	"flowers": {"grid": 4, "w": 0.42, "h": 0.45, "color": "#f2a0c0"},
}

const GOLDEN := 2.39996

static var _cache := {}


static func register_all() -> void:
	# rośliny nie są modelami z rejestru (to bryły do MultiMesh) – nic do zarejestrowania
	pass


## Bryła rośliny (wspólna – nie zmieniaj). Nieznana nazwa → kępka kwiatów.
static func mesh(visual: String) -> ArrayMesh:
	var key := visual if VISUALS.has(visual) else "flowers"
	if not _cache.has(key):
		var tris := _build(key)
		_cache[key] = Geo.from_triangles(_normalize(tris))
	return _cache[key]


static func _build(key: String) -> PackedVector3Array:
	match key:
		"radish": return _b_radish()
		"carrot": return _b_carrot()
		"lettuce": return _b_lettuce()
		"parsley": return _b_parsley()
		"strawberry": return _b_strawberry()
		"rapeseed": return _b_rapeseed()
		"buckwheat": return _b_buckwheat()
	return _b_flowers()


# ---------- prymitywy (trójkąty w kolejności Three.js, na zewnątrz bryły) ----------

static func _out(tris: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, center: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.dot((a + b + c) / 3.0 - center) < 0.0:
		tris.append_array([a, c, b])
	else:
		tris.append_array([a, b, c])


static func _octa(r: float) -> PackedVector3Array:
	var v := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	var idx := [0, 2, 4, 0, 4, 3, 0, 3, 5, 0, 5, 2, 1, 2, 5, 1, 5, 3, 1, 3, 4, 1, 4, 2]
	var out := PackedVector3Array()
	for i in range(0, idx.size(), 3):
		_out(out, v[idx[i]] * r, v[idx[i + 1]] * r, v[idx[i + 2]] * r, Vector3.ZERO)
	return out


static func _tetra(r: float) -> PackedVector3Array:
	var v := [Vector3(1, 1, 1), Vector3(-1, -1, 1), Vector3(-1, 1, -1), Vector3(1, -1, -1)]
	var idx := [2, 1, 0, 0, 3, 2, 1, 3, 0, 2, 3, 1]
	var out := PackedVector3Array()
	for i in range(0, idx.size(), 3):
		_out(out, v[idx[i]].normalized() * r, v[idx[i + 1]].normalized() * r, v[idx[i + 2]].normalized() * r, Vector3.ZERO)
	return out


static func _ico(r: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var m := Geo.ico(r, 0)
	var verts: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in range(0, verts.size(), 3):
		_out(out, verts[i], verts[i + 1], verts[i + 2], Vector3.ZERO)
	return out


## Przekształcenie wszystkich wierzchołków.
static func _xf(tris: PackedVector3Array, xf: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(tris.size())
	for i in tris.size():
		out[i] = xf * tris[i]
	return out


## Bryła przesunięta, obrócona (kolejność YXZ – najpierw pochylenie, potem kierunek) i przeskalowana.
static func _put(tris: PackedVector3Array, o: Dictionary) -> PackedVector3Array:
	var basis := Basis.from_euler(Vector3(o.get("rx", 0.0), o.get("ry", 0.0), o.get("rz", 0.0)), EULER_ORDER_YXZ)
	basis = basis * Basis.from_scale(Vector3(o.get("sx", 1.0), o.get("sy", 1.0), o.get("sz", 1.0)))
	return _xf(tris, Transform3D(basis, Vector3(o.get("x", 0.0), o.get("y", 0.0), o.get("z", 0.0))))


## Łodyżka od (x0, y0, z0) do (x, y, z) – otwarty, zwężający się walec.
static func _stem(x: float, y: float, z: float, r: float = 0.02, seg: int = 3, x0: float = 0.0, y0: float = 0.0, z0: float = 0.0) -> PackedVector3Array:
	var dir := Vector3(x - x0, y - y0, z - z0)
	var length := dir.length()
	var out := PackedVector3Array()
	var rt := r * 0.6
	for i in seg:
		var a0 := float(i) / seg * TAU
		var a1 := float(i + 1) / seg * TAU
		var p0 := Vector3(sin(a0) * r, 0, cos(a0) * r)
		var p1 := Vector3(sin(a1) * r, 0, cos(a1) * r)
		var q0 := Vector3(sin(a0) * rt, length, cos(a0) * rt)
		var q1 := Vector3(sin(a1) * rt, length, cos(a1) * rt)
		var mid := Vector3(0, length * 0.5, 0)
		_out(out, p0, p1, q1, mid)
		_out(out, p0, q1, q0, mid)
	var q := Quaternion(Vector3.UP, dir.normalized()) if length > 0.0 else Quaternion.IDENTITY
	return _xf(out, Transform3D(Basis(q), Vector3(x0, y0, z0)))


## Płaski listek (spłaszczony ośmiościan) od podstawy na zewnątrz pod kątem tilt (0 = pionowo).
static func _leaf(length: float, wid: float, angle: float, tilt: float, o: Dictionary = {}) -> PackedVector3Array:
	var thick: float = o.get("thick", 0.25)
	var y0: float = o.get("y0", 0.0)
	var r0: float = o.get("r0", 0.0)
	var t := _xf(_octa(0.5), Transform3D(Basis.from_scale(Vector3(wid, length, wid * thick)), Vector3(0, length / 2.0, 0)))
	t = _xf(t, Transform3D(Basis(Vector3.RIGHT, tilt), Vector3.ZERO))
	t = _xf(t, Transform3D(Basis(Vector3.UP, angle), Vector3(sin(angle) * r0, y0, cos(angle) * r0)))
	return t


## Do wysokości 1 i średnicy 1, podstawa na y = 0, środek w (0, 0).
static func _normalize(tris: PackedVector3Array) -> PackedVector3Array:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for v in tris:
		lo = lo.min(v)
		hi = hi.max(v)
	var span := maxf(hi.x - lo.x, hi.z - lo.z)
	if span <= 0.0:
		span = 1.0
	var h := hi.y - lo.y
	if h <= 0.0:
		h = 1.0
	var off := Vector3(-(hi.x + lo.x) / 2.0, -lo.y, -(hi.z + lo.z) / 2.0)
	var out := PackedVector3Array()
	out.resize(tris.size())
	for i in tris.size():
		var v := tris[i] + off
		out[i] = Vector3(v.x / span, v.y / h, v.z / span)
	return out


# ---------- budowa roślin ----------

## Rzodkiewka: rozetka 5 liści i mała bulwa wystająca z ziemi.
static func _b_radish() -> PackedVector3Array:
	var t := _put(_octa(0.16), {"y": 0.1, "sy": 0.9})
	for i in 5:
		t.append_array(_leaf(0.75, 0.32, i * GOLDEN, 0.55 + (i % 2) * 0.2, {"y0": 0.12}))
	return t

## Marchewka: pierzaste, wąskie naćki w wachlarzu (każda z bocznymi listkami).
static func _b_carrot() -> PackedVector3Array:
	var t := PackedVector3Array()
	for i in 6:
		var a := i * GOLDEN
		var tilt := 0.2 + (i % 3) * 0.18
		var length := 0.85 + (i % 2) * 0.15
		t.append_array(_leaf(length, 0.12, a, tilt, {"thick": 0.5}))
		var tip := Basis.from_euler(Vector3(tilt, a, 0), EULER_ORDER_YXZ) * Vector3(0, length * 0.75, 0)
		t.append_array(_put(_octa(0.12), {"x": tip.x, "y": tip.y, "z": tip.z, "sy": 1.3, "sx": 1.2, "ry": a}))
	return t

## Sałata: okrągła główka i kilka szerokich liści dookoła.
static func _b_lettuce() -> PackedVector3Array:
	var t := _put(_ico(0.5), {"y": 0.42, "sy": 0.85})
	for i in 5:
		t.append_array(_leaf(0.75, 0.75, i * (TAU / 5.0) + 0.3, 1.0, {"y0": 0.05, "r0": 0.1, "thick": 0.18}))
	return t

## Pietruszka: kędzierzawa kępka – łodyżki zakończone kulkami listków.
static func _b_parsley() -> PackedVector3Array:
	var t := PackedVector3Array()
	for i in 9:
		var a := i * GOLDEN
		var r := 0.12 + (i % 3) * 0.12
		var h := 0.55 + ((i * 7) % 4) * 0.1
		var x := sin(a) * r
		var z := cos(a) * r
		t.append_array(_stem(x, h, z, 0.03))
		t.append_array(_put(_octa(0.17), {"x": x, "y": h + 0.05, "z": z, "ry": a, "rx": 0.4}))
	return t

## Truskawka: niska, krzaczasta – liście na ogonkach i kilka owoców pod spodem.
static func _b_strawberry() -> PackedVector3Array:
	var t := PackedVector3Array()
	for i in 7:
		var a := i * (TAU / 7.0)
		var r := 0.32 + (i % 2) * 0.08
		var h := 0.55 + (i % 3) * 0.15
		var x := sin(a) * r
		var z := cos(a) * r
		t.append_array(_stem(x, h, z, 0.03))
		t.append_array(_put(_octa(0.22), {"x": x, "y": h + 0.04, "z": z, "sy": 0.35, "rx": 0.3, "ry": a}))
	for i in 3:
		var a := i * 2.1 + 0.5
		t.append_array(_put(_tetra(0.09), {"x": sin(a) * 0.45, "y": 0.1, "z": cos(a) * 0.45, "sy": 1.3, "rx": PI}))
	return t

## Rzepak: wysoka łodyga, rozgałęziony szczyt z gronami kwiatów, kilka liści u dołu.
static func _b_rapeseed() -> PackedVector3Array:
	var t := _stem(0, 0.75, 0, 0.035, 4)
	var tips: Array = [Vector3(0, 1, 0)]
	for i in 4:
		var a := i * (PI / 2.0) + 0.4
		var x := sin(a) * 0.22
		var z := cos(a) * 0.22
		var y := 0.88 + (i % 2) * 0.06
		t.append_array(_stem(x, y, z, 0.02, 3, 0, 0.6, 0))
		tips.append(Vector3(x, y, z))
	t.append_array(_stem(0, 1, 0, 0.025, 3, 0, 0.74, 0))
	for p in tips:
		t.append_array(_put(_octa(0.1), {"x": p.x, "y": p.y - 0.02, "z": p.z, "sy": 1.4}))
	for i in 3:
		t.append_array(_leaf(0.38, 0.2, i * 2.1, 0.9, {"y0": 0.12 + i * 0.12, "thick": 0.2}))
	return t

## Gryka: krzaczek z kilku łodyg, sercowate liście i kiście drobnych kwiatów na szczytach.
static func _b_buckwheat() -> PackedVector3Array:
	var t := PackedVector3Array()
	for i in 5:
		var a := i * GOLDEN
		var r := 0.0 if i == 0 else 0.28
		var h := 1.0 if i == 0 else 0.7 + (i % 2) * 0.15
		var x := sin(a) * r
		var z := cos(a) * r
		t.append_array(_stem(x, h, z, 0.025))
		t.append_array(_put(_octa(0.11), {"x": x, "y": h, "z": z, "sx": 1.3, "sz": 1.3, "sy": 0.9}))
		t.append_array(_leaf(0.28, 0.24, a + 0.8, 1.1, {"y0": h * 0.45, "r0": r * 0.45, "thick": 0.15}))
	return t

## Kwiaty łąkowe: kępka kilku łodyżek z kwiatkami różnej wysokości i źdźbła trawy.
static func _b_flowers() -> PackedVector3Array:
	var t := PackedVector3Array()
	for i in 6:
		var a := i * GOLDEN
		var r := 0.1 + (i % 3) * 0.14
		var h := 0.55 + ((i * 5) % 4) * 0.15
		var x := sin(a) * r
		var z := cos(a) * r
		t.append_array(_stem(x, h, z, 0.018))
		t.append_array(_put(_octa(0.09), {"x": x, "y": h, "z": z, "sy": 0.55, "ry": a}))
	for i in 4:
		t.append_array(_leaf(0.5, 0.07, i * 1.7 + 0.3, 0.35, {"thick": 0.6}))
	return t
