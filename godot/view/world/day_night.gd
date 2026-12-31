class_name DayNight
extends Node3D
## Dzień i noc, niebo, światło, mgła i „makietowy” wygląd obrazu (odpowiednik src/view/dayNight.js).
## Słońce wędruje po niebie, barwa światła zmienia się (ciepła rano i wieczorem, chłodna niebieska w nocy),
## w oknach zapalają się światła, latarnie świecą. Długość dnia zależy od pory roku.
## Ponad wersję przeglądarkową: niebo z gradientem i chmurami (ProceduralSky), miękkie cienie, okluzja otoczenia (SSAO
## na komputerze), poświata okien nocą (glow), mgła oddalenia i rozmycie „makiety” (tilt-shift) na brzegach kadru.

# Klatki kluczowe wg godziny (te same kolory co w JS): niebo, słońce, światło otoczenia, mgła.
const KEYS := [
	{"h": 0.0, "sky": 0x1f2a4f, "sun": 0x8fa8ff, "sunI": 0.0, "hemiSky": 0x3a4f8a, "hemiGround": 0x2a2a3a, "hemiI": 1.05, "fog": 0x1f2a4f},
	{"h": 4.5, "sky": 0x2a3060, "sun": 0x8fa8ff, "sunI": 0.0, "hemiSky": 0x3f4f8a, "hemiGround": 0x2a2a3a, "hemiI": 1.05, "fog": 0x2a3060},
	{"h": 5.6, "sky": 0xb88aa8, "sun": 0xff9a6a, "sunI": 0.5, "hemiSky": 0xc09ab0, "hemiGround": 0x5a4a4a, "hemiI": 1.1, "fog": 0xc89aa8},
	{"h": 6.8, "sky": 0xf6d2b0, "sun": 0xffd2a8, "sunI": 2.1, "hemiSky": 0xfff0dc, "hemiGround": 0x8a7a5a, "hemiI": 1.4, "fog": 0xf6dcc0},
	{"h": 9.0, "sky": 0xbfe3f0, "sun": 0xfff2dc, "sunI": 2.6, "hemiSky": 0xdff0ff, "hemiGround": 0x8a7a5a, "hemiI": 1.35, "fog": 0xcfe8f0},
	{"h": 13.0, "sky": 0xaedcf2, "sun": 0xfffaf0, "sunI": 2.9, "hemiSky": 0xe8f4ff, "hemiGround": 0x8a7a5a, "hemiI": 1.4, "fog": 0xc0e4f2},
	{"h": 17.0, "sky": 0xc4e0ea, "sun": 0xffe8c4, "sunI": 2.6, "hemiSky": 0xfff0dc, "hemiGround": 0x8a7050, "hemiI": 1.3, "fog": 0xd4e6ea},
	{"h": 19.2, "sky": 0xf5c09a, "sun": 0xffc08a, "sunI": 2.0, "hemiSky": 0xffe6d0, "hemiGround": 0x8a7058, "hemiI": 1.3, "fog": 0xf5c8a8},
	{"h": 20.3, "sky": 0x9a7aa8, "sun": 0xff9a7a, "sunI": 0.5, "hemiSky": 0xb09ac0, "hemiGround": 0x4a3a48, "hemiI": 1.15, "fog": 0x9a7aa8},
	{"h": 21.5, "sky": 0x2c3462, "sun": 0x8fa8ff, "sunI": 0.0, "hemiSky": 0x44538e, "hemiGround": 0x2a2a3a, "hemiI": 1.05, "fog": 0x2c3462},
	{"h": 24.0, "sky": 0x1f2a4f, "sun": 0x8fa8ff, "sunI": 0.0, "hemiSky": 0x3a4f8a, "hemiGround": 0x2a2a3a, "hemiI": 1.05, "fog": 0x1f2a4f},
]
# Godziny okien: [zapal wieczorem, zgaś, zapal rano, zgaś rano] dla trzech grup
const WINDOW_SCHEDULES := [[19.4, 23.2, 5.0, 6.6], [19.8, 22.4, 5.4, 6.9], [20.2, 24.5, 4.6, 6.2]]

## Jakość: 0 niska (tablet słabszy), 1 średnia, 2 wysoka (komputer).
var quality := 2
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var cam_attr: CameraAttributesPractical
## 0 w dzień, 1 w głęboką noc (dla innych warstw: latarnie, świetliki, ludzie wracają do domów).
var night_factor := 0.0
var canonical_hour := 12.0
## Mnożniki siły światła (zależą od sposobu rysowania).
var _sun_k := 0.92
var _ambient_k := 0.42
var _night_k := 1.0 # rozjaśnienie nocy
var _lamp_k := 1.0 # okna i latarnie
## Ile śniegu leży (0..1, ustawia warstwa pór roku) – białe pola odbijają światło, więc słońce świeci słabiej.
var snow := 0.0
var _lamps: Array = [] # materiały latarni (świecą nocą)
var _lamp_lights: Array = []


func _ready() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.12
	sky_mat.ground_curve = 0.05
	sky_mat.sun_angle_max = 20.0
	sky_mat.sky_energy_multiplier = 1.0
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	# poświata okien i latarni nocą
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# mgła oddalenia – głębia i „powietrze” nad wsią
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 260.0
	env.fog_depth_end = 620.0
	env.fog_sky_affect = 0.0
	# kolory jak na malowanej makiecie
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.06
	# przeglądarka i stary sprzęt (Compatibility): światła dodają się tam w innym miejscu i obraz wychodzi jaśniejszy
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_sun_k = 0.44
		_ambient_k = 0.38
		_night_k = 1.45
		_lamp_k = 0.42
		env.adjustment_saturation = 1.0
	world_env = WorldEnvironment.new()
	world_env.environment = env
	cam_attr = CameraAttributesPractical.new()
	world_env.camera_attributes = cam_attr
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.light_angular_distance = 0.0 # miękkość daje shadow_blur – półcień z odległości ziarnił na płotach
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Pal.col(0x9fb4ff)
	moon.light_energy = 0.0
	moon.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(-40.0), 0.0)
	add_child(moon)
	apply_quality(quality)


## Jakość obrazu: cienie, SSAO, rozmycie makiety (Menu → Grafika). Na Mobile/Compatibility część efektów nie działa – Godot je pomija.
func apply_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	relief = 0
	_relief_done = false
	_slow_s = 0
	var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	env.ssao_enabled = forward_plus and quality >= 1
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.ssao_power = 1.3
	env.ssil_enabled = forward_plus and quality >= 2
	env.ssil_intensity = 0.6
	sun.shadow_enabled = true
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 4096][quality], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][quality])
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if quality == 0 or (quality == 1 and OS.has_feature("web")) else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if OS.has_feature("web"):
		_web_resolution()
	cam_attr.dof_blur_far_enabled = quality >= 1
	cam_attr.dof_blur_near_enabled = quality >= 1
	cam_attr.dof_blur_amount = 0.06
	env.glow_enabled = quality >= 1


## Przeglądarka: ekrany Retina (Mac, iPad) mają 2–3 piksele na punkt – świat 3D liczymy w mniejszej rozdzielczości i z tańszym
## wygładzaniem krawędzi, interfejs zostaje ostry.
func _web_resolution() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var dpr := maxf(1.0, DisplayServer.screen_get_scale())
	vp.scaling_3d_scale = clampf([1.0, 1.25, 1.5][quality] * RELIEF[relief].scale / dpr, 0.4, 1.0)
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality] if relief == 0 else (Viewport.MSAA_2X if relief == 1 and quality > 0 else Viewport.MSAA_DISABLED)


# ---------- strażnik płynności (przeglądarka) ----------
## Gdy karta graficzna nie nadąża (poniżej 50 kl./s przez 3 s), stopniowo zmniejszamy rozdzielczość świata, wygładzanie
## i cienie – interfejs zostaje ostry. Jeśli stopień niżej nic nie dał (np. Mac na baterii ogranicza przeglądarkę do 30 kl./s),
## wracamy do poprzedniego wyglądu i więcej nie próbujemy. Zmiana jakości w menu zaczyna od nowa.
const RELIEF := [{"scale": 1.0}, {"scale": 0.85}, {"scale": 0.7}, {"scale": 0.6}]
const RELIEF_FPS := 50.0
var relief := 0
var _relief_done := false
var _fps_before := 0.0
var _slow_s := 0
var _fps_t := 0.0
var _fps_n := 0


func _set_relief(level: int) -> void:
	relief = level
	_slow_s = 0
	_web_resolution()
	RenderingServer.directional_shadow_atlas_set_size(2048 if relief >= 2 or quality == 0 else 4096, true)


## Co klatkę (GameView3D): dt – czas klatki.
func watch_fps(dt: float) -> void:
	if OS.has_feature("web"):
		_watch(dt)


func _watch(dt: float) -> void:
	if _relief_done or dt > 0.4: # karta w tle, wczytywanie
		return
	_fps_t += dt
	_fps_n += 1
	if _fps_t < 1.0:
		return
	var fps := _fps_n / _fps_t
	_fps_t = 0.0
	_fps_n = 0
	_slow_s = _slow_s + 1 if fps < RELIEF_FPS else 0
	if _slow_s < 3:
		return
	if relief > 0 and fps < _fps_before * 1.05:
		_relief_done = true
		_set_relief(relief - 1)
	elif relief < RELIEF.size() - 1:
		_fps_before = fps
		_set_relief(relief + 1)
	else:
		_relief_done = true


func add_lantern(lamp_material: Material, pos: Vector3) -> void:
	_lamps.append(lamp_material)
	if _lamp_lights.size() < 4:
		var l := OmniLight3D.new()
		l.light_color = Pal.col(0xffb85a)
		l.omni_range = 11.0
		l.omni_attenuation = 1.6
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.position = pos
		add_child(l)
		_lamp_lights.append(l)


## Godzina rzeczywista → wzorcowa (dzień 5:30–20:30), dla której ustawione są kolory nieba.
static func canonical(h: float, sunrise: float, sunset: float) -> float:
	var s0 := 5.5
	var s1 := 20.5
	if h >= sunrise and h <= sunset:
		return s0 + ((h - sunrise) / (sunset - sunrise)) * (s1 - s0)
	var night_len := 24.0 - (sunset - sunrise)
	var since := fposmod(h - sunset + 24.0, 24.0)
	return fposmod(s1 + (since / night_len) * (24.0 - (s1 - s0)), 24.0)


func _sample(hour: float) -> Array:
	var i := 0
	while i < KEYS.size() - 2 and float(KEYS[i + 1].h) <= hour:
		i += 1
	var a: Dictionary = KEYS[i]
	var b: Dictionary = KEYS[i + 1]
	var t := clampf((hour - a.h) / (b.h - a.h), 0.0, 1.0)
	return [a, b, t * t * (3.0 - 2.0 * t)]


static func _mix(a: int, b: int, t: float) -> Color:
	return Pal.col(a).lerp(Pal.col(b), t)


## hour – godzina z ułamkiem; focus – punkt, na który patrzy kamera; view_size – promień obszaru z cieniami;
## season – {"sunrise", "sunset"} (z kalendarza) albo pusty; cam_distance – odległość kamery (rozmycie makiety).
func update_sky(real_hour: float, focus: Vector3, view_size: float, season: Dictionary, cam_distance: float) -> void:
	var hour := real_hour
	if season.has("sunrise"):
		hour = canonical(real_hour, float(season.sunrise), float(season.sunset))
	canonical_hour = hour
	var s := _sample(hour)
	var a: Dictionary = s[0]
	var b: Dictionary = s[1]
	var t: float = s[2]
	var sky_c := _mix(a.sky, b.sky, t)
	var fog_c := _mix(a.fog, b.fog, t)
	sky_mat.sky_top_color = sky_c.darkened(0.18)
	sky_mat.sky_horizon_color = fog_c.lightened(0.08)
	sky_mat.ground_horizon_color = fog_c
	# za krawędzią mapy – jasna mgiełka, makieta „unosi się” na niebie
	sky_mat.ground_bottom_color = fog_c.lerp(sky_c, 0.6)
	env.fog_light_color = fog_c
	sun.light_color = _mix(a.sun, b.sun, t)
	sun.light_energy = lerpf(a.sunI, b.sunI, t) * _sun_k * (1.0 - 0.38 * snow)
	var hemi_sky := _mix(a.hemiSky, b.hemiSky, t)
	var hemi_ground := _mix(a.hemiGround, b.hemiGround, t)
	# na śniegu cienie są niebieskawe, a słońce cieplejsze
	env.ambient_light_color = hemi_sky.lerp(hemi_ground, 0.35 * (1.0 - snow)).lerp(Color(0.62, 0.74, 1.0), 0.55 * snow)
	sun.light_color = sun.light_color.lerp(Color(1.0, 0.88, 0.7), 0.5 * snow)
	env.ambient_light_energy = lerpf(a.hemiI, b.hemiI, t) * _ambient_k * (1.0 - 0.12 * snow)

	# słońce: wschód ok. 5:30 na wschodzie, zachód ok. 20:30 na zachodzie (jak w JS)
	var day_t := (hour - 5.5) / 15.0
	var elev := sin(PI * clampf(day_t, 0.0, 1.0))
	var az := PI * clampf(day_t, -0.1, 1.1)
	var elev_angle := deg_to_rad(20.0 + elev * 45.0)
	var dir := Vector3(cos(az) * cos(elev_angle), sin(elev_angle), 0.35 + sin(az) * 0.45).normalized()
	# światło świeci OD słońca do punktu – węzeł patrzy w kierunku -dir
	sun.look_at_from_position(focus + dir * 150.0, focus, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	sun.directional_shadow_max_distance = clampf(view_size * 2.6, 40.0, 320.0)
	sky_mat.sun_curve = 0.15

	# noc: 0 w dzień, 1 w głęboką noc
	var night := 1.0 - VRand.smoothstep(5.2, 6.8, hour) + VRand.smoothstep(19.6, 21.2, hour)
	night_factor = clampf(night, 0.0, 1.0)
	moon.light_energy = night_factor * 0.35
	env.ambient_light_energy *= lerpf(1.0, _night_k, night_factor)
	sun.shadow_enabled = night_factor < 0.95

	# okna: różne grupy zapalają/gaszą się o różnych porach
	var wins := Mat.windows()
	for i in 3:
		var sch: Array = WINDOW_SCHEDULES[i]
		var v := VRand.smoothstep(sch[0], sch[0] + 0.6, hour) * (1.0 - VRand.smoothstep(sch[1], sch[1] + 0.4, hour))
		v = maxf(v, VRand.smoothstep(sch[2], sch[2] + 0.3, hour) * (1.0 - VRand.smoothstep(sch[3], sch[3] + 0.3, hour)))
		if i == 2 and hour < 0.6:
			v = 1.0 - VRand.smoothstep(0.3, 0.6, hour)
		var m: ShaderMaterial = wins[i]
		m.set_shader_parameter("emission_energy", v * 2.2 * _lamp_k)
		m.set_shader_parameter("albedo", Pal.col(0x9fc6d8).lerp(Pal.col(0x5a6a8a), night_factor * (1.0 - v)))
	for lm in _lamps:
		if lm is ShaderMaterial:
			(lm as ShaderMaterial).set_shader_parameter("emission_energy", night_factor * 2.5 * _lamp_k)
	for l in _lamp_lights:
		(l as OmniLight3D).light_energy = night_factor * 1.6

	# rozmycie „makiety”: ostre to, na co patrzymy; daleko i bardzo blisko lekko rozmyte (z bliska mocniej)
	cam_attr.dof_blur_far_distance = cam_distance * 1.25
	cam_attr.dof_blur_far_transition = cam_distance * 1.6
	cam_attr.dof_blur_near_distance = cam_distance * 0.45
	cam_attr.dof_blur_near_transition = cam_distance * 0.3
	cam_attr.dof_blur_amount = lerpf(0.09, 0.03, VRand.smoothstep(10.0, 120.0, cam_distance))
