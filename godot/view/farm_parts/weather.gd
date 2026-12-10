extends Node3D
## Pogoda na wsi (część warstwy gospodarstwa, jak updateWeather w farmView.js): deszcz, burza z błyskawicami,
## grad, susza (żółta trawa), przymrozek (szron rano). Krople i grad to MultiMesh poruszany w shaderze
## (bez liczenia tysięcy punktów w GDScript), zawsze wokół punktu, na który patrzy kamera.
## Lepiej niż w JS: przy deszczu niebo szarzeje i słońce słabnie, kałuże błyszczą (ziemia ciemnieje).

const RAIN_N := 2600
const HAIL_N := 600
const AREA := 90.0
const TOP := 28.0

const RAIN_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.75, 0.85, 0.92, 0.5);
uniform float fall_t = 0.0;     // przebyta „droga” kropli (czas × prędkość)
uniform float amount = 1.0;     // ile kropli widać (0..1+)
uniform float slant = 0.1;      // ukos kropli (wiatr)
uniform float top = 28.0;
uniform float hail = 0.0;       // 1 – grad: kulki, wolniej
void vertex() {
	// INSTANCE_CUSTOM: x – wysokość startowa, y – prędkość, z – numer 0..1 (do ilości)
	float y = mod(INSTANCE_CUSTOM.x - fall_t * INSTANCE_CUSTOM.y + 30000.0, top);
	float on = step(INSTANCE_CUSTOM.z, amount);
	VERTEX.x += slant * 0.6 * VERTEX.y * (1.0 - hail);
	VERTEX.y += y;
	VERTEX *= on;
}
void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a;
}
"""

var rain: MultiMeshInstance3D
var hail: MultiMeshInstance3D
var flash: DirectionalLight3D
var rain_amount := 0.0
var flash_t := 3.0
var flash_energy := 0.0
var _rain_mat: ShaderMaterial
var _hail_mat: ShaderMaterial
var _fall := 0.0
var _first := true
var _hail_fall := 0.0


func _ready() -> void:
	var rnd := VRand.new(20240607)
	var sh := Shader.new()
	sh.code = RAIN_SHADER
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = sh
	_rain_mat.set_shader_parameter("tint", Color(Pal.col(0xbfd8ea), 0.5))
	_rain_mat.set_shader_parameter("top", TOP)
	rain = _make_mm(Geo.box(0.014, 0.8, 0.014), RAIN_N, rnd, 0.8)
	rain.material_override = _rain_mat
	_hail_mat = _rain_mat.duplicate()
	_hail_mat.set_shader_parameter("tint", Color(Pal.col(0xf4f8ff), 0.95))
	_hail_mat.set_shader_parameter("hail", 1.0)
	hail = _make_mm(Geo.ico(0.08, 0), HAIL_N, rnd, 0.7)
	hail.material_override = _hail_mat
	flash = DirectionalLight3D.new()
	flash.light_color = Pal.col(0xe8f0ff)
	flash.light_energy = 0.0
	flash.shadow_enabled = false
	flash.rotation = Vector3(-PI / 2.0 + 0.3, 0.4, 0.0)
	flash.visible = false
	add_child(flash)


func _make_mm(m: Mesh, n: int, rnd: VRand, spread: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = n
	for i in n:
		var x := (rnd.next() - 0.5) * AREA * spread
		var z := (rnd.next() - 0.5) * AREA * spread
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x, 0, z)))
		mm.set_instance_custom_data(i, Color(rnd.next() * TOP, 0.7 + rnd.next() * 0.6, float(i) / n, 0))
	# krople są „wszędzie” w pionie – pudełko widoczności na całą wysokość
	mm.custom_aabb = AABB(Vector3(-AREA, -5, -AREA), Vector3(AREA * 2.0, TOP + 10.0, AREA * 2.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


## Co klatkę. view – GameView3D (słońce, niebo), ctx – kontekst klatki.
func update_weather(ctx: Dictionary, view: Node) -> void:
	var dt: float = ctx.dt
	var st: Dictionary = ctx.state
	var hour: float = ctx.hour
	var speed: float = ctx.speed
	var focus: Vector3 = ctx.focus
	var wd: Variant = st.get("weather")
	var w: Variant = wd.get("today") if wd is Dictionary else null
	var type: String = str(w.get("type", "")) if w is Dictionary else ""
	var want := 1.0 if type == "rain" else (1.4 if type == "storm" else 0.0)
	# pierwsza klatka po wczytaniu: pogoda od razu taka, jaka jest (bez narastania deszczu)
	rain_amount = want if _first else VRand.damp(rain_amount, want, 0.8, dt)
	_first = false
	var sp := 1.0 + minf(4.0, speed) * 0.15
	var pos := Vector3(focus.x, 0.0, focus.z)
	rain.visible = rain_amount > 0.03
	if rain.visible:
		_fall += dt * 22.0 * sp
		rain.position = pos
		_rain_mat.set_shader_parameter("fall_t", _fall)
		_rain_mat.set_shader_parameter("amount", minf(1.0, rain_amount))
		_rain_mat.set_shader_parameter("slant", 0.35 if type == "storm" else 0.1)
		_rain_mat.set_shader_parameter("tint", Color(Pal.col(0xc8dcec), 0.38 * minf(1.0, rain_amount)))
	# grad – białe kulki przy burzy z gradem
	hail.visible = w is Dictionary and bool(w.get("hail", false)) and (type == "storm" or type == "rain")
	if hail.visible:
		_hail_fall += dt * 16.0 * sp
		hail.position = pos
		_hail_mat.set_shader_parameter("fall_t", _hail_fall)
	# błyskawice
	if type == "storm":
		flash_t -= dt
		if flash_t <= 0.0:
			flash_t = VRand.fx.range_f(3.0, 9.0) / minf(2.0, maxf(1.0, speed))
			flash_energy = 2.2 if (hour > 6.0 and hour < 20.0) else 3.2
	flash_energy = VRand.damp(flash_energy, 0.0, 9.0, dt)
	flash.visible = flash_energy > 0.02
	flash.light_energy = flash_energy * 0.9
	# pochmurno przy deszczu: słabsze słońce, szare niebo i mgła (DayNight ustawia je co klatkę od nowa)
	var cloudy := clampf(rain_amount, 0.0, 1.0)
	if cloudy > 0.01 and view != null and view.get("day_night") != null:
		var dn: Node = view.day_night
		var sun: DirectionalLight3D = dn.get("sun")
		if sun != null:
			sun.light_energy *= 1.0 - 0.55 * cloudy
		var env: Environment = dn.get("env")
		var grey := Pal.col(0x9aa4ac)
		if env != null:
			env.fog_light_color = env.fog_light_color.lerp(grey, 0.5 * cloudy)
		var sky: ProceduralSkyMaterial = dn.get("sky_mat")
		if sky != null:
			sky.sky_top_color = sky.sky_top_color.lerp(Pal.col(0x8a96a2), 0.6 * cloudy)
			sky.sky_horizon_color = sky.sky_horizon_color.lerp(grey, 0.5 * cloudy)
	# susza – żółtawa, spalona trawa; deszcz – ciemniejsza, mokra ziemia; przymrozek – szron rano.
	# Warstwa pór roku ustawia odcienie co klatkę (seasons.look) – mnożymy jej wartości (jak w JS seasonUniforms).
	var seasons: Variant = view.call("layer", "seasons") if view != null else null
	var look: Variant = seasons.get("look") if seasons != null else null
	if not (look is Dictionary) or not look.has("ground"):
		return
	var mul := Color(1, 1, 1)
	if type == "drought":
		mul = Color(1.12, 0.98, 0.7)
	if type == "rain" or type == "storm":
		mul = Color(0.92, 0.92, 0.92)
	if not mul.is_equal_approx(Color(1, 1, 1)):
		var g: Array = look.ground
		RenderingServer.global_shader_parameter_set("ground_tint", Color(float(g[0]) * mul.r, float(g[1]) * mul.g, float(g[2]) * mul.b))
	if type == "frost" and hour < 11.0:
		var frost := 0.4 * (1.0 - VRand.smoothstep(8.0, 11.0, hour))
		if frost > float(look.get("snow", 0.0)):
			RenderingServer.global_shader_parameter_set("snow_amount", frost)
