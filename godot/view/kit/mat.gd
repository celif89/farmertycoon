class_name Mat
extends RefCounted
## Wspólne materiały (pamięć podręczna po kolorze i opcjach) – mniej obiektów, szybsze rysowanie.
## Odpowiednik src/view/materials.js. Domyślnie materiał przyjmuje śnieg zimą (dachy, płoty);
## zwierzęta, ludzie i okna – nie (Mat.plain).
##
## Opcje (słownik, wszystkie nieobowiązkowe):
##   "snow": 0..1 (domyślnie 0.85), "foliage": 0..1, "ground": 0..1,
##   "wind": [siła, wysokość] (np. [0.06, 3.0]),
##   "emission": Color, "energy": float (świecenie), "roughness", "specular",
##   "alpha": 0..1 (przezroczystość), "unshaded": true, "double": true (dwie strony)

const SHADER := preload("res://view/kit/toy.gdshader")

## Szum dla shaderów (plamy, ziarno, źdźbła) – scripts/noise-texture.py. Wczytywany z bajtów, żeby nie zależał od importu w edytorze.
const NOISE_PATH := "res://assets/textures/noise.png"

static var _noise: ImageTexture = null
static var _cache := {}
static var _windows: Array = []


static func noise() -> ImageTexture:
	if _noise == null:
		var img := Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(NOISE_PATH)) != OK:
			img = Image.create(4, 4, false, Image.FORMAT_RGB8)
			img.fill(Color(0.5, 0.5, 0.5))
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	return _noise


## Materiał z własnym shaderem widoku (łąka, drogi, trawa) – od razu z teksturą szumu.
static func shader(sh: Shader, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("noise_tex", noise())
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## Matowy materiał low-poly w danym kolorze (0xRRGGBB albo Color).
static func of(color: Variant, opts: Dictionary = {}) -> Material:
	var col := Pal.any(color)
	var key := col.to_html() + "|" + _opts_key(opts)
	if _cache.has(key):
		return _cache[key]
	var m := _make(col, opts)
	# kolor „do wypieczenia” w wierzchołki przy scalaniu brył (MeshKit.merge_static)
	if _bakeable(opts):
		m.set_meta("plain_color", col)
		m.set_meta("opts_key", _opts_key(opts))
		m.set_meta("opts", opts)
	_cache[key] = m
	return m


## Materiał bez śniegu (kury, ludziki, okna).
static func plain(color: Variant, opts: Dictionary = {}) -> Material:
	var o := opts.duplicate()
	o["snow"] = 0.0
	return of(color, o)


## Materiał z kolorem z wierzchołków (scalone bryły) – te same opcje, kolor biały.
static func baked(opts: Dictionary = {}) -> Material:
	var key := "baked|" + _opts_key(opts)
	if _cache.has(key):
		return _cache[key]
	var m := _make(Color.WHITE, opts)
	_cache[key] = m
	return m


## Materiał okna – w nocy świeci. Trzy grupy okien zapalają się o różnych porach (DayNight).
static func window_mat(i: int) -> ShaderMaterial:
	if _windows.is_empty():
		for k in 3:
			var m := _make(Pal.col(0x9fc6d8), {"snow": 0.0, "emission": Pal.col(0xffc25a), "energy": 0.0, "specular": 0.5, "roughness": 0.3})
			m.resource_name = "window%d" % k
			_windows.append(m)
	return _windows[posmod(i, 3)]


static func windows() -> Array:
	window_mat(0)
	return _windows


static func _bakeable(opts: Dictionary) -> bool:
	return not opts.has("emission") and not opts.has("alpha") and not opts.get("unshaded", false)


static func _opts_key(opts: Dictionary) -> String:
	var ks := opts.keys()
	ks.sort()
	var parts := PackedStringArray()
	for k in ks:
		parts.append("%s=%s" % [k, str(opts[k])])
	return ",".join(parts)


static func _make(col: Color, opts: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if opts.get("alpha", 1.0) < 1.0 or opts.get("unshaded", false):
		# przezroczyste i nieoświetlone – zwykły StandardMaterial3D (prościej i taniej)
		return _standard(col, opts)
	m.shader = SHADER
	m.set_shader_parameter("noise_tex", noise())
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("snow", float(opts.get("snow", 0.85)))
	m.set_shader_parameter("foliage", float(opts.get("foliage", 0.0)))
	m.set_shader_parameter("ground", float(opts.get("ground", 0.0)))
	var wind: Variant = opts.get("wind")
	if wind is Array and wind.size() >= 2:
		m.set_shader_parameter("wind_amount", float(wind[0]))
		m.set_shader_parameter("wind_max_h", float(wind[1]))
	if opts.has("emission"):
		m.set_shader_parameter("emission_color", Pal.any(opts.emission))
		m.set_shader_parameter("emission_energy", float(opts.get("energy", 1.0)))
	if opts.has("roughness"):
		m.set_shader_parameter("roughness", float(opts.roughness))
	if opts.has("specular"):
		m.set_shader_parameter("specular", float(opts.specular))
	return m


static func _standard(col: Color, opts: Dictionary) -> ShaderMaterial:
	# ShaderMaterial z prostym shaderem – jeden typ materiału w całym widoku
	var m := ShaderMaterial.new()
	var unshaded: bool = opts.get("unshaded", false)
	var code := "shader_type spatial;\nrender_mode %s%s;\nuniform vec4 albedo : source_color;\nvoid fragment(){ ALBEDO = albedo.rgb * COLOR.rgb; ALPHA = albedo.a; ROUGHNESS = 0.8; }\n" % [
		"unshaded, " if unshaded else "", "cull_disabled, depth_draw_opaque" if opts.get("double", false) else "depth_draw_opaque"]
	var key := "shader|" + code
	if not _cache.has(key):
		var sh := Shader.new()
		sh.code = code
		_cache[key] = sh
	m.shader = _cache[key]
	var c := col
	c.a = float(opts.get("alpha", 1.0))
	m.set_shader_parameter("albedo", c)
	return m
