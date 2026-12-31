extends RefCounted
## Cała roślinność wsi (odpowiednik createNature z src/view/models/nature.js): drzewa w kępach i pojedynczo,
## krzaki, kępy trawy, kwiatki w gromadkach, kamienie. Każdy rodzaj to jeden MultiMeshInstance3D (kilka wywołań rysowania).
## Kolejność losowania jak w JS (VRand(1234)) – wieś wygląda tak samo jak w przeglądarce.

const Nature := preload("res://view/models/nature.gd")
const Terrain := preload("res://view/world_parts/terrain.gd")
const GRASS_SHADER := preload("res://view/world_parts/grass.gdshader")

var root: Node3D
## Pozycje drzew [{"x", "z", "s"}] – spadające liście jesienią.
var tree_positions: Array = []
var flowers: MultiMeshInstance3D
var flower_mat: ShaderMaterial
var tuft_mat: ShaderMaterial

var _rnd: VRand
var _is_free: Callable


## is_free(x, z, margin, grass_only) → bool – czy w tym miejscu można coś posadzić.
func build(is_free: Callable, half: float = 97.0) -> Node3D:
	_rnd = VRand.new(1234)
	_is_free = is_free
	root = Node3D.new()
	root.name = "Nature"

	# --- drzewa: kępy przy brzegach mapy + pojedyncze w środku ---
	var trees := {"oak": [], "pine": [], "birch": []}
	var clusters: Array = []
	for i in 30:
		var a := _rnd.next() * TAU
		var r := 40.0 + _rnd.next() * 55.0
		clusters.append(Vector2(cos(a) * r, sin(a) * r))
	# las na skraju i kępy przy działkach „skraj lasu”
	for i in 10:
		clusters.append(Vector2(-92 + _rnd.next() * 6, -90 + i * 18))
		clusters.append(Vector2(92 - _rnd.next() * 6, -90 + i * 18))
		clusters.append(Vector2(-90 + i * 18, -93 + _rnd.next() * 5))
		clusters.append(Vector2(-90 + i * 18, 93 - _rnd.next() * 5))
	for p in [[-48, 40], [48, 40], [-50, 42], [30, 48], [-15, -42], [45, -38], [5, 45], [-50, -12]]:
		clusters.append(Vector2(p[0], p[1]))
	for c in clusters:
		var n := 4 + int(floor(_rnd.next() * 6))
		for i in n * 2:
			_try_tree(trees, c.x + (_rnd.next() - 0.5) * 14, c.y + (_rnd.next() - 0.5) * 14, half)
	for i in 70:
		_try_tree(trees, (_rnd.next() - 0.5) * 2 * half, (_rnd.next() - 0.5) * 2 * half, half)
	# drzewa przy domach i obejściach
	for p in [[-30, 22], [-40, 30], [20, 40], [-10, -22], [30, -25], [-46, 20], [18, 8], [40, 14], [-27, -8], [-2, 14]]:
		_try_tree(trees, p[0], p[1], half)

	for type in ["oak", "pine", "birch"]:
		var list: Array = trees[type]
		if list.is_empty():
			continue
		var xfs: Array = []
		for t in list:
			xfs.append(_place(t.x, t.z, t.s))
		var trunk_color: Color = Pal.c("birch") if type == "birch" else Pal.c("trunk")
		var crown_palette: Array = Pal.P.pine if type == "pine" else Pal.P.leaf
		var trunk_cols: Array = []
		for t in list:
			trunk_cols.append(_col(trunk_color))
		var crown_cols: Array = []
		for t in list:
			crown_cols.append(_col(Pal.col(_rnd.pick(crown_palette)), 0.08))
		_instanced_chunks(type + "Trunk", Nature.geo(type + "Trunk"), Mat.baked(Nature.TRUNK_OPTS), xfs, trunk_cols, 4, 0.0, true)
		_instanced_chunks(type + "Crown", Nature.geo(type + "Crown"), Mat.baked(Nature.PINE_OPTS if type == "pine" else Nature.CROWN_OPTS), xfs, crown_cols, 4, 0.0, true)
		tree_positions.append_array(list)

	# --- krzaki ---
	var bushes: Array = []
	var i := 0
	while i < 900 and bushes.size() < 160:
		i += 1
		var x := (_rnd.next() - 0.5) * 2 * half
		var z := (_rnd.next() - 0.5) * 2 * half
		if _is_free.call(x, z, 1.2, false):
			var s := 0.7 + _rnd.next() * 0.7
			bushes.append(_place(x, z, s, 0.6 + _rnd.next() * 0.6))
	var bush_cols: Array = []
	for b in bushes:
		bush_cols.append(_col(Pal.col(_rnd.pick(Pal.P.bush)), 0.08))
	_instanced_chunks("Bushes", Nature.geo("bush"), Mat.baked(Nature.BUSH_OPTS), bushes, bush_cols, 4, 0.0, true)

	_build_tufts(half)

	# --- kwiatki (w gromadkach) ---
	var fl: Array = []
	var fl_cols: Array = []
	for c in 130:
		var cx := (_rnd.next() - 0.5) * 2 * half
		var cz := (_rnd.next() - 0.5) * 2 * half
		var color := Pal.col(_rnd.pick(Pal.P.flower))
		for k in 14:
			var x := cx + (_rnd.next() - 0.5) * 4
			var z := cz + (_rnd.next() - 0.5) * 4
			if not _is_free.call(x, z, 0.3, true):
				continue
			fl.append(_place(x, z, 0.8 + _rnd.next() * 0.6))
			fl_cols.append(_col(color, 0.06))
	flower_mat = Mat.shader(GRASS_SHADER, {"meadow": 0.0, "snow": 0.9, "wind_amount": 0.0675, "wind_max_h": 0.45, "stem_h": 0.31})
	flowers = _instanced("Flowers", Nature.geo("flower"), flower_mat, fl, fl_cols, false)

	# --- kamienie ---
	var rocks: Array = []
	i = 0
	while i < 600 and rocks.size() < 70:
		i += 1
		var x := (_rnd.next() - 0.5) * 2 * half
		var z := (_rnd.next() - 0.5) * 2 * half
		if _is_free.call(x, z, 1.0, false):
			var s := 0.4 + _rnd.next() * 0.6
			rocks.append(_place(x, z, s, 0.3 + _rnd.next() * 0.3, -1.0, 0.1))
	var rock_cols: Array = []
	for r in rocks:
		rock_cols.append(_col(Pal.c("stone"), 0.1))
	_instanced("Rocks", Nature.geo("rock"), Mat.baked(Nature.ROCK_OPTS), rocks, rock_cols, true)
	return root


## Kępy trawy: gęściej tam, gdzie łąka ma ciemniejsze plamy, z własnym ziarnem (nie zmienia rozmieszczenia reszty).
func _build_tufts(half: float) -> void:
	var saved := _rnd
	_rnd = VRand.new(4321)
	var tufts: Array = []
	var cols: Array = []
	var web := OS.has_feature("web")
	var clumps := 1500 if web else 2600
	var i := 0
	while i < clumps * 3 and i < 9000 and tufts.size() < clumps * 6:
		i += 1
		var cx := (_rnd.next() - 0.5) * 2 * half
		var cz := (_rnd.next() - 0.5) * 2 * half
		for k in 1 + int(_rnd.next() * 8.0):
			var x := cx + (_rnd.next() - 0.5) * 2.6
			var z := cz + (_rnd.next() - 0.5) * 2.6
			if absf(x) < half and absf(z) < half and _is_free.call(x, z, 0.3, true):
				tufts.append(_place(x, z, 0.75 + _rnd.next() * 0.6, 0.6 + _rnd.next() * 0.8, -1.0, 0.02))
				cols.append(_col(Terrain.GRASS, 0.08))
	tuft_mat = Mat.shader(GRASS_SHADER, {"wind_amount": 0.072, "wind_max_h": 0.5})
	_instanced_chunks("Tufts", Nature.geo("tuft"), tuft_mat, tufts, cols, 7, 80.0)
	_rnd = saved


func _try_tree(trees: Dictionary, x: float, z: float, half: float) -> void:
	if absf(x) > half or absf(z) > half:
		return
	if not _is_free.call(x, z, 2.2, false):
		return
	for type in trees:
		for t in trees[type]:
			if Vector2(t.x - x, t.z - z).length() < 2.6:
				return
	var k := _rnd.next()
	var type := "oak" if k < 0.5 else ("pine" if k < 0.8 else "birch")
	trees[type].append({"x": x, "z": z, "s": 0.75 + _rnd.next() * 0.55})


## Położenie sztuki na ziemi (rot_y < 0 – losowy obrót, jak domyślny argument w JS).
func _place(x: float, z: float, s: float, sy: float = -1.0, rot_y: float = -1.0, sink: float = 0.05) -> Transform3D:
	if sy < 0.0:
		sy = s
	if rot_y < 0.0:
		rot_y = _rnd.next() * TAU
	var b := Basis(Vector3.UP, rot_y).scaled_local(Vector3(s, sy, s))
	return Transform3D(b, Vector3(x, ViewLayout.height_at(x, z) - sink, z))


## Kolor z drobnym rozrzutem odcienia i jasności (offsetHSL z JS).
func _col(c: Color, jitter: float = 0.04) -> Color:
	var dh := (_rnd.next() - 0.5) * 0.02
	var dl := (_rnd.next() - 0.5) * jitter
	var out := Color.from_hsv(fposmod(c.h + dh, 1.0), c.s, c.v)
	return out.lightened(dl * 2.0) if dl > 0.0 else out.darkened(-dl * 2.0)


## Jak _instanced, ale w siatce chunks×chunks kawałków: kamera pomija kawałki poza kadrem,
## a dalej niż `far` metrów (0 = bez limitu) kępki znikają (z daleka i tak ich nie widać) – mniej trójkątów na tablecie.
func _instanced_chunks(node_name: String, mesh: Mesh, mat: Material, xfs: Array, cols: Array, chunks: int, far: float, shadow: bool = false) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	root.add_child(holder)
	var half := ViewLayout.half()
	var groups := {}
	for k in xfs.size():
		var o: Vector3 = (xfs[k] as Transform3D).origin
		var cx := clampi(int((o.x + half) / (2.0 * half) * chunks), 0, chunks - 1)
		var cz := clampi(int((o.z + half) / (2.0 * half) * chunks), 0, chunks - 1)
		var key := cx * chunks + cz
		if not groups.has(key):
			groups[key] = [[], []]
		groups[key][0].append(xfs[k])
		groups[key][1].append(cols[k])
	var saved := root
	root = holder
	for key in groups:
		var mmi := _instanced("%s%d" % [node_name, key], mesh, mat, groups[key][0], groups[key][1], shadow)
		if far <= 0.0:
			continue
		mmi.visibility_range_end = far
		mmi.visibility_range_end_margin = 10.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	root = saved
	return holder


func _instanced(node_name: String, mesh: Mesh, mat: Material, xfs: Array, cols: Array, shadow: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for k in xfs.size():
		mm.set_instance_transform(k, xfs[k])
		mm.set_instance_color(k, cols[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	return mmi
