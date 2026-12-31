extends ViewLayer
## Pory roku w grafice (odpowiednik src/view/seasons.js + wiatr z src/view/wind.js): płynna zmiana odcieni
## (świeża wiosna, pełne lato, złota i rdzawa jesień, biała zima), śnieg na ziemi i dachach (zmienne globalne shaderów),
## padający śnieg, spadające liście, zamarznięty staw, kwiatki wiosną. Pora roku z kalendarza symulacji – tu tylko wygląd.
##
## Zmienne globalne shaderów (toy.gdshader, trawa, woda): snow_amount, foliage_tint, autumn_rust, ground_tint, wind_strength, snow_color.
## Wygląd bieżącej chwili: `look` (ice, flowers, leaves, snowfall, snow…) – przekazywany warstwie świata i efektów.

const SNOW_SHADER := preload("res://view/world_parts/snowfall.gdshader")
const LEAVES_SHADER := preload("res://view/world_parts/leaves.gdshader")

## Wygląd każdej pory (kolejność jak w balance.json: wiosna, lato, jesień, zima) – liczby z JS
## (zima: liście trochę bardziej przygaszone i brunatne niż w JS – zielone korony na śniegu wyglądały sztucznie).
const LOOKS := [
	{"foliage": [0.98, 1.1, 0.85], "ground": [1.0, 1.07, 0.92], "rust": 0.0, "snow": 0.0, "flowers": 1.0, "leaves": 0.0, "snowfall": 0.0, "ice": 0.0},
	{"foliage": [1.05, 1.0, 0.85], "ground": [1.04, 1.0, 0.86], "rust": 0.0, "snow": 0.0, "flowers": 0.8, "leaves": 0.0, "snowfall": 0.0, "ice": 0.0},
	{"foliage": [1.75, 0.98, 0.42], "ground": [1.12, 0.95, 0.74], "rust": 0.85, "snow": 0.0, "flowers": 0.15, "leaves": 1.0, "snowfall": 0.0, "ice": 0.0},
	{"foliage": [0.8, 0.74, 0.64], "ground": [0.92, 0.94, 0.98], "rust": 0.3, "snow": 0.92, "flowers": 0.0, "leaves": 0.0, "snowfall": 1.0, "ice": 1.0},
]
## Siła wiatru wg pogody dnia (w JS stała 1 – tu żywiej: burza szarpie drzewami, w upał cisza).
const WIND_BY_WEATHER := {"sun": 0.8, "cloudy": 1.1, "rain": 1.45, "storm": 2.4, "drought": 0.55, "frost": 0.7, "snow": 1.2}
const SNOW_FLAKES := 1400
const LEAF_COUNT := 220

var look: Dictionary = LOOKS[0]
var _snow: MeshInstance3D
var _snow_mat: ShaderMaterial
var _leaves: MeshInstance3D
var _leaves_mat: ShaderMaterial
var _wind := 1.0
var _snowfall := 0.0


func setup() -> void:
	_build_snow()


func reset(_state: Dictionary) -> void:
	# liście spadają z drzew – pozycje drzew zna warstwa świata (gotowa po jej setup)
	if _leaves == null:
		_build_leaves()


## Wygląd dla danej chwili: płynne przejście w ostatnich ~1,5 dnia pory.
static func season_look(cal: Dictionary, hour: float, days_per_season: float) -> Dictionary:
	var s := int(cal.get("seasonIndex", 0.0)) % 4
	var progress := (float(cal.get("dayInSeason", 1.0)) - 1.0 + hour / 24.0) / maxf(1.0, days_per_season)
	var t := VRand.smoothstep(0.85, 1.0, progress)
	var a: Dictionary = LOOKS[s]
	var b: Dictionary = LOOKS[(s + 1) % 4]
	var out := {}
	for k in a:
		if a[k] is Array:
			var arr: Array = []
			for i in (a[k] as Array).size():
				arr.append(lerpf(a[k][i], b[k][i], t))
			out[k] = arr
		else:
			out[k] = lerpf(a[k], b[k], t)
	return out


func update(ctx: Dictionary) -> void:
	var cal: Dictionary = ctx.get("cal", {})
	if cal.is_empty():
		return
	var dps := float(data.get("balance", {}).get("time", {}).get("daysPerSeason", 10.0))
	var l := season_look(cal, float(ctx.get("hour", 12.0)), dps)
	look = l
	if view != null and view.day_night != null:
		view.day_night.snow = l.snow
	RenderingServer.global_shader_parameter_set("snow_amount", l.snow)
	RenderingServer.global_shader_parameter_set("foliage_tint", Color(l.foliage[0], l.foliage[1], l.foliage[2]))
	RenderingServer.global_shader_parameter_set("ground_tint", Color(l.ground[0], l.ground[1], l.ground[2]))
	RenderingServer.global_shader_parameter_set("autumn_rust", l.rust)
	# śnieg lekko niebieski w nocy, ciepły o zachodzie
	var night := float(ctx.get("night", 0.0))
	RenderingServer.global_shader_parameter_set("snow_color", Color(0.88, 0.91, 0.96).lerp(Color(0.78, 0.84, 0.95), night * 0.5))

	# pogoda dnia: wiatr i siła opadu śniegu
	var wtype := ""
	var state: Dictionary = ctx.get("state", {})
	var w: Variant = state.get("weather")
	if w is Dictionary and w.get("today") is Dictionary:
		wtype = str(w.today.get("type", ""))
	var dt := float(ctx.get("dt", 0.016))
	_wind = VRand.damp(_wind, float(WIND_BY_WEATHER.get(wtype, 1.0)), 0.5, dt)
	RenderingServer.global_shader_parameter_set("wind_strength", _wind)
	var fall: float = l.snowfall
	if wtype == "snow":
		fall = maxf(fall, 1.0)
	elif fall > 0.0 and (wtype == "sun" or wtype == "frost" or wtype == "drought"):
		fall *= 0.4 # pogodny mroźny dzień – tylko pojedyncze płatki
	_snowfall = VRand.damp(_snowfall, fall, 1.5, dt)
	l["snowfall_now"] = _snowfall

	# dla innych warstw: staw, kwiatki (świat), dym i świetliki (efekty)
	var world: Node = view.layer("world")
	if world != null and world.has_method("set_season_look"):
		world.set_season_look(l)
	var fx: Node = view.effects
	if fx != null:
		if fx.has_method("set_season"):
			fx.set_season(l)
		else:
			if "winter" in fx:
				fx.set("winter", l.snow)
			if "autumn" in fx:
				fx.set("autumn", l.leaves)

	# padający śnieg wokół miejsca, na które patrzy kamera
	_snow.visible = _snowfall > 0.05
	if _snow.visible:
		var focus: Vector3 = ctx.get("focus", Vector3.ZERO)
		_snow_mat.set_shader_parameter("focus", focus)
		_snow_mat.set_shader_parameter("amount", _snowfall)
		var sp := 1.0 + minf(3.0, float(ctx.get("speed", 1.0))) * 0.3
		_snow_mat.set_shader_parameter("fall_speed", 1.6 * sp)
		_snow_mat.set_shader_parameter("flake_color", Color(1, 1, 1).lerp(Color(0.72, 0.78, 0.92), night * 0.7))
		_snow.global_position = Vector3.ZERO
	# spadające liście jesienią
	if _leaves != null:
		_leaves.visible = float(l.leaves) > 0.05
		if _leaves.visible:
			_leaves_mat.set_shader_parameter("amount", float(l.leaves))


func _build_snow() -> void:
	var rnd := VRand.new(99)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for i in SNOW_FLAKES:
		var b := Vector3((rnd.next() - 0.5) * 90.0, rnd.next() * 30.0, (rnd.next() - 0.5) * 90.0)
		var c := Color(rnd.next(), rnd.next(), 0, 1)
		var base := verts.size()
		for k in 4:
			verts.append(b)
			uvs.append(corners[k])
			cols.append(c)
		idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_snow_mat = ShaderMaterial.new()
	_snow_mat.shader = SNOW_SHADER
	_snow = MeshInstance3D.new()
	_snow.name = "Snowfall"
	_snow.mesh = m
	_snow.material_override = _snow_mat
	_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# płatki liczy shader – kartę graficzną prosimy, żeby nigdy ich nie pomijała
	_snow.custom_aabb = AABB(Vector3(-1000, -50, -1000), Vector3(2000, 200, 2000))
	_snow.visible = false
	add_child(_snow)


func _build_leaves() -> void:
	var world: Node = view.layer("world")
	var trees: Array = world.get("tree_positions") if world != null and world.get("tree_positions") != null else []
	var palette := [0xe0902a, 0xc9572e, 0xe8b83a, 0xa8471f, 0xd9a441]
	var rnd := VRand.new(31)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var custom := PackedFloat32Array()
	var uv2 := PackedVector2Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	# liść: mały romb (zamiast prostokąta – bardziej jak liść)
	var shape := [Vector3(-0.11, 0, 0), Vector3(0, -0.08, 0), Vector3(0.11, 0, 0), Vector3(0, 0.08, 0)]
	for i in LEAF_COUNT:
		var t: Dictionary = trees[i % trees.size()] if not trees.is_empty() else {"x": 0.0, "z": 0.0}
		var x: float = float(t.x) + (rnd.next() - 0.5) * 3.0
		var z: float = float(t.z) + (rnd.next() - 0.5) * 3.0
		var h := rnd.next() * 4.0
		var phase := rnd.next() * 10.0
		var speed := 0.4 + rnd.next() * 0.4
		var col := Pal.col(palette[i % palette.size()])
		var gy := ViewLayout.height_at(x, z)
		var base := verts.size()
		for k in 4:
			verts.append(shape[k])
			normals.append(Vector3.BACK)
			cols.append(col)
			custom.append_array([x, z, h, phase])
			uv2.append(Vector2(speed, gy))
		idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_CUSTOM0] = custom
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_leaves_mat = ShaderMaterial.new()
	_leaves_mat.shader = LEAVES_SHADER
	_leaves = MeshInstance3D.new()
	_leaves.name = "FallingLeaves"
	_leaves.mesh = m
	_leaves.material_override = _leaves_mat
	_leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_leaves.custom_aabb = AABB(Vector3(-110, -10, -110), Vector3(220, 30, 220))
	_leaves.visible = false
	add_child(_leaves)
