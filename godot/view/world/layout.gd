class_name ViewLayout
extends RefCounted
## Układ wsi dla widoku (odpowiednik src/view/layout.js + funkcji wysokości z src/view/terrain.js).
## Mapa w metrach, środek w (0, 0). X: zachód → wschód, Z: północ → południe (jak w JS – te same liczby).
## Działki, sklep i targ są w data/map.json (symulacja też ich używa); tu „dekoracja” wsi.

const ROAD_WIDTH := 3.4
const POND := {"x": -30.0, "z": 27.0, "r": 7.5}
const CHURCH := {"x": -20.0, "z": -14.0, "rot": 0.0}
const WELL := {"x": -9.0, "z": -4.0}
const SHRINE := {"x": 8.5, "z": -1.5}
## Pomnik Gospodarza (etap 7.3): plac między targiem a drogą.
const MONUMENT := Vector2(-13.6, -3.0)
const WATER_LEVEL := -0.4

## Domy sąsiadów: x, z, obrót (front w stronę drogi), wymiary, styl.
const HOUSES := [
	{"x": -42.0, "z": 1.0, "rot": 0.0, "w": 6.0, "d": 4.6, "style": 0},
	{"x": -32.0, "z": -4.5, "rot": 0.0, "w": 5.4, "d": 4.4, "style": 1},
	{"x": -36.0, "z": 16.0, "rot": PI, "w": 5.8, "d": 4.5, "style": 2},
	{"x": -24.0, "z": 10.0, "rot": PI, "w": 5.0, "d": 4.2, "style": 3},
	{"x": -12.0, "z": 10.5, "rot": PI, "w": 6.4, "d": 4.8, "style": 4},
	{"x": 14.0, "z": -8.0, "rot": 0.0, "w": 5.6, "d": 4.5, "style": 6},
	{"x": 24.0, "z": -12.0, "rot": 0.15, "w": 6.0, "d": 4.6, "style": 7},
	{"x": 36.0, "z": -15.0, "rot": 0.2, "w": 5.2, "d": 4.3, "style": 1},
	{"x": 42.0, "z": 3.0, "rot": PI - 0.1, "w": 5.8, "d": 4.5, "style": 3},
	{"x": 16.0, "z": -26.0, "rot": 0.0, "w": 5.2, "d": 4.4, "style": 5},
]

static var _built := false
static var _map: Dictionary
static var _road_samples: Array = [] # [PackedVector2Array] – środki dróg co 0,8 m
static var _road_kinds: Array = []
static var _road_draw: Array = []
static var _keep_clear: Array = []


static func map() -> Dictionary:
	_build()
	return _map


static func size() -> float:
	return float(map().get("size", 200.0))


static func half() -> float:
	return size() / 2.0


static func camera_limit() -> float:
	return half() - 8.0


static func plots() -> Dictionary:
	return map().plots


static func places() -> Dictionary:
	return map().places


static func shop() -> Dictionary:
	return places().shop


static func market() -> Dictionary:
	return places().market


## Wszystkie drogi do rysowania: [{"kind": "main"|..., "pts": [{"x","z"}...]}] – główna w całości + łańcuchy.
static func road_draw() -> Array:
	_build()
	return _road_draw


## Środki dróg próbkowane co 0,8 m (z łukami na zakrętach – te same, po których jadą pojazdy).
static func road_samples() -> Array:
	_build()
	return _road_samples


static func road_kinds() -> Array:
	_build()
	return _road_kinds


## Obszary bez drzew i krzaków: [minX, minZ, maxX, maxZ].
static func keep_clear_rects() -> Array:
	_build()
	return _keep_clear


static func home_plot_ids() -> Array:
	var out: Array = []
	for id in plots():
		if plots()[id].get("home", false):
			out.append(id)
	return out


## Wysokość terenu w punkcie (x, z) – identyczna z heightAt w JS.
static func height_at(x: float, z: float) -> float:
	var n := sin(x * 0.08) * cos(z * 0.07) * 0.6 + sin(x * 0.17 + 1.3) * sin(z * 0.13 + 0.7) * 0.3 + sin((x + z) * 0.05 + 2.0) * 0.4
	var edge := maxf(absf(x), absf(z))
	var amp := 0.25 + 1.2 * VRand.smoothstep(40.0, 70.0, edge) + 1.4 * VRand.smoothstep(85.0, 100.0, edge)
	var h := n * amp
	var dp := Vector2(x - POND.x, z - POND.z).length()
	if dp < POND.r + 3.0:
		h = lerpf(h, -1.3, VRand.smoothstep(POND.r + 3.0, POND.r - 1.5, dp))
	return h


## Punkt na ziemi.
static func ground(x: float, z: float, lift: float = 0.0) -> Vector3:
	return Vector3(x, height_at(x, z) + lift, z)


## Odległość od środka najbliższej drogi (w metrach).
static func dist_to_road(x: float, z: float) -> float:
	_build()
	var best := INF
	var p := Vector2(x, z)
	for pts in _road_samples:
		for q in (pts as PackedVector2Array):
			var d := p.distance_squared_to(q)
			if d < best:
				best = d
	return sqrt(best)


## Punkty środka drogi (na ziemi) – mieszkańcy po nich spacerują.
static func road_path(which: int = 0) -> PackedVector3Array:
	_build()
	var out := PackedVector3Array()
	for q in (_road_samples[which] as PackedVector2Array):
		out.append(Vector3(q.x, height_at(q.x, q.y), q.y))
	return out


static func _build() -> void:
	if _built:
		return
	_built = true
	var data := SimData.game_data()
	_map = data.map
	var nav_data := {"map": _map}
	var roads: Dictionary = _map.roads
	var main_ids: Array = NavRoads.road_path(nav_data, roads.west, roads.town)
	var main_pts: Array = []
	for id in main_ids:
		var n: Array = roads.nodes[id]
		main_pts.append({"x": n[0], "z": n[1]})
	_road_draw = [{"kind": "main", "pts": main_pts}]
	for c in NavRoads.road_chains(nav_data):
		if c.kind != "main":
			_road_draw.append(c)
	var radius: float = roads.get("curveRadius", 3.0)
	for r in _road_draw:
		var m: Dictionary = NavGeom.measure(NavGeom.smooth_corners(r.pts, radius))
		var count := maxi(2, int(ceil(m.length / 0.8)))
		var pts := PackedVector2Array()
		for i in count + 1:
			var p: Dictionary = NavGeom.point_at_distance(m, (float(i) / count) * m.length)
			pts.append(Vector2(p.x, p.z))
		_road_samples.append(pts)
		_road_kinds.append(r.kind)
	for id in _map.plots:
		var rc: Array = _map.plots[id].rect
		_keep_clear.append([rc[0] - 1.5, rc[1] - 1.5, rc[2] + 1.5, rc[3] + 1.5])
	var s: Dictionary = shop()
	_keep_clear.append([s.x - 6.0, s.z - 5.0, s.x + 6.0, s.z + 5.0])
	_keep_clear.append([CHURCH.x - 7.0, CHURCH.z - 10.0, CHURCH.x + 7.0, CHURCH.z + 10.0])
	_keep_clear.append([WELL.x - 3.0, WELL.z - 3.0, WELL.x + 3.0, WELL.z + 3.0])
	var mr: Array = market().rect
	_keep_clear.append([mr[0] - 1.0, mr[1] - 1.0, mr[2] + 1.0, mr[3] + 1.0])
