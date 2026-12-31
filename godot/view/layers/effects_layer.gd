extends ViewLayer
## Efekty „soczyste” i klimatyczne (odpowiednik src/view/effects.js): piórka, iskierki, bąbelki, błysk rzadkiego wylęgu,
## lis, dym z kominów, świetliki nocą, cienie przepływających chmur, motylki w dzień wiosną i latem.
##
## Wywołania z innych warstw: view.fx("nazwa", [argumenty]) – kolory jako 0xRRGGBB albo Color:
##   feathers(pos, count = 12)          – piórka (nowa kura, lis, kura „przeskakuje” do kurnika)
##   sparkle(pos, count = 10, color)    – iskierki (nowe jajko, nowa kura, ulepszenie)
##   burst(pos, color, count = 14)      – słoma przy sprzątaniu, krople przy pojeniu, ziemia przy siewie
##   bubbles(pos, color)                – bąbelki nad chorym kurnikiem
##   rare_flash(pos, color)             – słup światła i złote iskry przy wykluciu rzadkiej kury
##   fox_run(from, to)                  – lis przemyka od skraju działki do kurnika i ucieka
##   puff(pos), set_chimneys([Vector3]) – dym z kominów
## Cząsteczki nie rzucają cieni; przezroczystość przez parametr „fade” sztuki (wspólne materiały, bez kopii) –
## GeometryInstance3D.transparency działa tylko w Forward+, w przeglądarce dym był pełną, białą bryłą.

const MAX_PARTICLES := 420

## Proste shadery efektów (kolor z uniformu; przezroczystość „fade” ustawiana dla sztuki).
const SH_UNSHADED := "shader_type spatial;\nrender_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;\nuniform vec4 albedo : source_color;\nuniform float energy = 1.0;\ninstance uniform float fade = 1.0;\nvoid fragment(){ ALPHA = fade; ALBEDO = albedo.rgb * energy; }\n"
const SH_ADD := "shader_type spatial;\nrender_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;\nuniform vec4 albedo : source_color;\nuniform float energy = 1.0;\ninstance uniform float fade = 1.0;\nvoid fragment(){ ALPHA = fade; ALBEDO = albedo.rgb * energy; }\n"
const SH_LIT := "shader_type spatial;\nrender_mode cull_disabled, diffuse_lambert_wrap, shadows_disabled;\nuniform vec4 albedo : source_color;\ninstance uniform float fade = 1.0;\nvoid fragment(){ ALPHA = fade; ALBEDO = albedo.rgb; ROUGHNESS = 0.9; SPECULAR = 0.1; RIM = 0.2; RIM_TINT = 0.5; }\n"
## Świetlik: kwadrat zawsze przodem do kamery z miękką, okrągłą poświatą (dodawany kolor – świeci w nocy).
const SH_GLOW := "shader_type spatial;\nrender_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;\nuniform vec4 albedo : source_color;\nuniform float energy = 1.0;\nvoid vertex(){ float s = length(MODEL_MATRIX[0].xyz); MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]); }\nvoid fragment(){ float d = clamp(length(UV - 0.5) * 2.0, 0.0, 1.0); float core = smoothstep(0.35, 0.0, d); float halo = pow(1.0 - d, 2.5) * 0.45; ALBEDO = albedo.rgb * energy * (core + halo); }\n"
## Skrzydełka motyli: kolor + jaśniejszy środek (wierzchołki), światło z obu stron.
const SH_WING := "shader_type spatial;\nrender_mode cull_disabled, diffuse_lambert_wrap;\nuniform vec4 albedo : source_color;\nvoid fragment(){ ALBEDO = albedo.rgb * COLOR.rgb; ROUGHNESS = 0.8; }\n"

var particles: Array = [] # słowniki: {n, life, age, k (rodzaj), …}
var chimneys: Array = []
var winter := 0.0
var autumn := 0.0

var _shaders := {}
var _mats := {}
var _feather_mesh: Mesh
var _spark_mesh: Mesh
var _smoke_mesh: Mesh
var _smoke_timer := 0.0
var _time := 0.0
var _fireflies: MultiMeshInstance3D
var _ff_base: Array = []
var _clouds: Array = []
var _butterflies: Array = []
var _rng := VRand.new(4242)


func setup() -> void:
	_feather_mesh = _feather()
	_spark_mesh = _octahedron(0.07)
	_smoke_mesh = Geo.ico(0.35, 0)
	_init_fireflies()
	_init_clouds()
	_init_butterflies()


func reset(_state: Dictionary) -> void:
	for p in particles:
		if is_instance_valid(p.n):
			(p.n as Node).queue_free()
	particles.clear()


# ---------- materiały i bryły ----------

func _mat(kind: String, color: Variant, energy: float = 1.0) -> ShaderMaterial:
	var c := _color(color)
	var key := "%s|%s|%s" % [kind, c.to_html(), energy]
	if _mats.has(key):
		return _mats[key]
	if not _shaders.has(kind):
		var sh := Shader.new()
		sh.code = {"unshaded": SH_UNSHADED, "add": SH_ADD, "lit": SH_LIT, "wing": SH_WING, "glow": SH_GLOW}[kind]
		_shaders[kind] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[kind]
	m.set_shader_parameter("albedo", c)
	if kind == "unshaded" or kind == "add" or kind == "glow":
		m.set_shader_parameter("energy", energy)
	_mats[key] = m
	return m


## Krycie sztuki 0–1 (działa w obu trybach rysowania).
static func _fade(n: Node3D, opacity: float) -> void:
	(n as GeometryInstance3D).set_instance_shader_parameter("fade", clampf(opacity, 0.0, 1.0))


static func _color(v: Variant) -> Color:
	if v is Color:
		return v
	if v is String:
		return Color(v as String)
	if v == null:
		return Pal.col(0xffe27a)
	return Pal.any(v)


## Piórko: wydłużony, lekko wygięty listek (dwie strony).
static func _feather() -> ArrayMesh:
	var w := 0.045
	var h := 0.08
	var v := PackedVector3Array([
		Vector3(0, -h, 0), Vector3(w, -h * 0.2, 0.01), Vector3(0, h, 0.02),
		Vector3(0, -h, 0), Vector3(0, h, 0.02), Vector3(-w, -h * 0.1, 0.01),
	])
	return Geo.from_triangles(v)


static func _octahedron(r: float) -> ArrayMesh:
	var px := Vector3(r, 0, 0)
	var nx := Vector3(-r, 0, 0)
	var py := Vector3(0, r, 0)
	var ny := Vector3(0, -r, 0)
	var pz := Vector3(0, 0, r)
	var nz := Vector3(0, 0, -r)
	var v := PackedVector3Array([px, py, pz, pz, py, nx, nx, py, nz, nz, py, px, pz, ny, px, nx, ny, pz, nz, ny, nx, px, ny, nz])
	return Geo.from_triangles(v)


func _spawn(n: GeometryInstance3D, life: float, k: String, extra: Dictionary = {}) -> Dictionary:
	if particles.size() >= MAX_PARTICLES:
		# za dużo naraz (np. ×8) – najstarsza cząsteczka ustępuje miejsca
		var old: Dictionary = particles.pop_front()
		if is_instance_valid(old.n):
			(old.n as Node).queue_free()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	var p := {"n": n, "life": life, "age": 0.0, "k": k}
	p.merge(extra)
	particles.append(p)
	return p


func _mesh_node(m: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.rotation_order = EULER_ORDER_XYZ
	mi.position = pos
	return mi


static func _v(p: Variant) -> Vector3:
	if p is Vector3:
		return p
	if p is Dictionary:
		return Vector3(float(p.get("x", 0)), float(p.get("y", 0)), float(p.get("z", 0)))
	return Vector3.ZERO


# ---------- efekty (API) ----------

## Piórka rozsypujące się przy pojawieniu się kury.
func feathers(pos: Variant, count: int = 12) -> void:
	var p0 := _v(pos)
	var r := VRand.fx
	var tint := [0xfff8ee, 0xfff8ee, 0xf3e3c3, 0xefe4d0]
	for i in count:
		var mi := _mesh_node(_feather_mesh, _mat("lit", tint[i % tint.size()]), p0)
		_spawn(mi, r.range_f(1.6, 2.6), "feather", {
			"v": Vector3(r.range_f(-1.2, 1.2), r.range_f(1.5, 3.0), r.range_f(-1.2, 1.2)),
			"spin": r.range_f(-6.0, 6.0), "phase": r.next() * 6.0, "ground": ViewLayout.height_at(p0.x, p0.z) + 0.02,
		})


## Iskierki (np. nowe jajko, nowa kura).
func sparkle(pos: Variant, count: int = 10, color: Variant = 0xffe27a) -> void:
	var p0 := _v(pos)
	var mat := _mat("unshaded", color, 1.6)
	for i in count:
		var a := float(i) / count * TAU
		var mi := _mesh_node(_spark_mesh, mat, p0)
		_spawn(mi, 0.8, "spark", {"v": Vector3(cos(a) * 1.4, VRand.fx.range_f(1.0, 2.2), sin(a) * 1.4)})


## Słoma przy sprzątaniu, krople przy pojeniu.
func burst(pos: Variant, color: Variant = 0xe8c86a, count: int = 14) -> void:
	sparkle(pos, count, color)


## Bąbelki nad chorym kurnikiem / pudełkiem.
func bubbles(pos: Variant, color: Variant = 0x9fdf7a) -> void:
	var p0 := _v(pos) + Vector3(VRand.fx.range_f(-0.8, 0.8), 0, VRand.fx.range_f(-0.6, 0.6))
	var mi := _mesh_node(Geo.ico(0.07, 1), _mat("unshaded", color, 1.1), p0)
	_fade(mi, 0.7)
	_spawn(mi, 2.0, "bubble")


## Błysk przy wykluciu rzadkiej kury: słup światła i złote iskry (trzy fale) + piórka.
func rare_flash(pos: Variant, color: Variant = 0xfff2a8) -> void:
	var p0 := _v(pos)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.4
	cyl.bottom_radius = 0.9
	cyl.height = 8.0
	cyl.radial_segments = 10
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	var beam := _mesh_node(cyl, _mat("add", color, 1.4), p0 + Vector3(0, 4, 0))
	_fade(beam, 0.6)
	_spawn(beam, 3.0, "beam")
	for i in 3:
		_spawn(_mesh_node(null, null, p0), float(i) * 0.25, "delay", {"pos": p0 + Vector3(0, 0.5 + i * 0.5, 0), "color": color})
	feathers(p0 + Vector3(0, 0.5, 0), 24)


## Lis przemyka nocą od skraju działki do kurnika i ucieka.
func fox_run(from: Variant, to: Variant) -> void:
	var a := _v(from)
	var b := _v(to)
	if not (is_finite(a.x) and is_finite(a.z) and is_finite(b.x) and is_finite(b.z)):
		return
	var fox: Node3D = Models.create("fox")
	fox.position = a
	# ucieczka zawsze w obrębie mapy
	var lim := ViewLayout.half() - 2.0
	var away := a + Vector3(VRand.fx.range_f(-6.0, 6.0), 0, VRand.fx.range_f(4.0, 8.0))
	away.x = clampf(away.x, -lim, lim)
	away.z = clampf(away.z, -lim, lim)
	if particles.size() >= MAX_PARTICLES:
		var old: Dictionary = particles.pop_front()
		if is_instance_valid(old.n):
			(old.n as Node).queue_free()
	add_child(fox)
	particles.append({"n": fox, "life": 6.0, "age": 0.0, "k": "fox", "from": a, "to": b, "away": away, "phase": 0.0, "feathered": false,
		"legs": fox.get_meta("parts", {}).get("legs", [])})


## Dym z komina.
func puff(pos: Variant) -> void:
	var p0 := _v(pos)
	var r := VRand.fx
	var mi := _mesh_node(_smoke_mesh, _mat("lit", 0xf0ece6), p0)
	mi.rotation = Vector3(r.next() * 3.0, r.next() * 3.0, 0)
	_fade(mi, 0.0)
	_spawn(mi, r.range_f(3.0, 4.5), "smoke", {"drift": Vector3(r.range_f(0.2, 0.5), r.range_f(0.5, 0.8), r.range_f(-0.1, 0.2)), "s0": r.range_f(0.4, 0.6)})


func set_chimneys(list: Array) -> void:
	chimneys = []
	for c in list:
		chimneys.append(_v(c))


# ---------- tło: świetliki, chmury, motyle ----------

## 60 świetlików nad stawem – jedna MultiMesh, świecą (poświata) tylko nocą i nie zimą.
func _init_fireflies() -> void:
	var n := 60
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = n
	var quad := QuadMesh.new()
	quad.size = Vector2(0.45, 0.45)
	mm.mesh = quad
	for i in n:
		var a := _rng.next() * TAU
		var r := float(ViewLayout.POND.r) + _rng.range_f(-2.0, 6.0)
		var x := float(ViewLayout.POND.x) + cos(a) * r
		var z := float(ViewLayout.POND.z) + sin(a) * r
		_ff_base.append([x, ViewLayout.height_at(x, z) + _rng.range_f(0.4, 1.8), z, _rng.next() * 10.0])
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(x, 0, z)))
	_fireflies = MultiMeshInstance3D.new()
	_fireflies.name = "fireflies"
	_fireflies.multimesh = mm
	_fireflies.material_override = _mat("glow", 0xffe05a, 2.4)
	_fireflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fireflies.visible = false
	_fireflies.custom_aabb = AABB(Vector3(ViewLayout.POND.x - 20.0, -5, ViewLayout.POND.z - 20.0), Vector3(40, 12, 40))
	add_child(_fireflies)


## Niewidzialne chmury, które rzucają wędrujące cienie na wieś (tylko cień – SHADOWS_ONLY).
func _init_clouds() -> void:
	for i in 6:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 4 + int(floor(_rng.next() * 4.0))
		for k in n:
			var ico := Geo.ico(_rng.range_f(2.5, 5.0), 1)
			var xf := Transform3D(Basis().scaled(Vector3(1, 0.5, 1)), Vector3(_rng.range_f(-6.0, 6.0), _rng.range_f(-1.0, 1.0), _rng.range_f(-3.0, 3.0)))
			st.append_from(ico, 0, xf)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = Mat.plain(Color.WHITE)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		mi.position = Vector3(_rng.range_f(-90.0, 90.0), 26.0 + _rng.next() * 6.0, _rng.range_f(-70.0, 70.0))
		mi.set_meta("speed", _rng.range_f(1.2, 2.2))
		mi.name = "cloud%d" % i
		add_child(mi)
		_clouds.append(mi)


## Motylki: 8 stadek po kilka (w JS po jednym) w kolorach kwiatów, w dzień wiosną i latem.
func _init_butterflies() -> void:
	var wing := _wing_mesh()
	var colors := [0xf7d24a, 0xffffff, 0xf28fb0, 0x8fc9f5, 0xf2a05a]
	var centers := [[18, 30], [-30, 22], [-12, 14], [6, 10], [30, 8], [-40, -6], [-18, -22], [20, -20]]
	for i in centers.size():
		for j in 2:
			var g := Node3D.new()
			g.name = "butterfly%d_%d" % [i, j]
			var mat := _mat("wing", colors[(i + j * 2) % colors.size()])
			var lp := Node3D.new()
			var rp := Node3D.new()
			var l := MeshInstance3D.new()
			l.mesh = wing
			l.material_override = mat
			l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var r := MeshInstance3D.new()
			r.mesh = wing
			r.material_override = mat
			r.scale.x = -1.0
			r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lp.add_child(l)
			rp.add_child(r)
			g.add_child(lp)
			g.add_child(rp)
			# tułów
			var body := MeshInstance3D.new()
			body.mesh = Geo.box(0.025, 0.025, 0.12)
			body.material_override = _mat("lit", 0x5a4030)
			body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.add_child(body)
			g.set_meta("u", {"cx": float(centers[i][0]) + j * 1.5, "cz": float(centers[i][1]) - j, "lp": lp, "rp": rp,
				"phase": _rng.next() * 10.0, "r": _rng.range_f(2.0, 5.0)})
			g.visible = false
			add_child(g)
			_butterflies.append(g)


## Skrzydło motyla: zaokrąglony wachlarz w płaszczyźnie XZ od osi tułowia w +X (górne większe, dolne mniejsze).
static func _wing_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lobes := [[0.11, 0.05, 0.6], [0.075, -0.045, 0.6]] # promień, przesunięcie w Z, ile koła
	for lb in lobes:
		var rr: float = lb[0]
		var oz: float = lb[1]
		var seg := 6
		var c := Vector3(rr * 0.85, 0, oz)
		for s in seg:
			var a0 := TAU * float(s) / seg
			var a1 := TAU * float(s + 1) / seg
			var p0 := c + Vector3(cos(a0) * rr, 0, sin(a0) * rr * 0.8)
			var p1 := c + Vector3(cos(a1) * rr, 0, sin(a1) * rr * 0.8)
			st.set_normal(Vector3.UP)
			st.set_color(Color(1.0, 1.0, 0.95))
			st.add_vertex(c)
			st.set_color(Color(0.8, 0.78, 0.78))
			st.add_vertex(p0)
			st.add_vertex(p1)
	return st.commit()


# ---------- co klatkę ----------

func update(ctx: Dictionary) -> void:
	var dt: float = ctx.dt
	_time += dt
	var night: float = ctx.night
	_read_season(ctx)
	_update_particles(dt)
	# dym z kominów (gęściej wieczorem i zimą)
	_smoke_timer -= dt
	if _smoke_timer <= 0.0 and not chimneys.is_empty():
		_smoke_timer = 0.35 / (1.0 + winter * 1.5)
		var c: Vector3 = chimneys[int(floor(VRand.fx.next() * chimneys.size()))]
		if VRand.fx.next() < 0.4 + night * 0.4 + winter * 0.3:
			puff(c)
	_update_fireflies(night)
	# chmury (przyspieszają razem z czasem gry, do ×4)
	var scale := minf(float(ctx.speed), 4.0)
	var half := ViewLayout.half()
	for c in _clouds:
		var cl: MeshInstance3D = c
		cl.position.x += float(cl.get_meta("speed")) * dt * (0.5 + scale * 0.5)
		if not (cl.position.x <= half + 40.0):
			cl.position.x = -half - 40.0
	_update_butterflies(night, ctx)


## Zima i jesień: z warstwy pór roku (look.snow / look.leaves), a bez niej – z kalendarza.
func _read_season(ctx: Dictionary) -> void:
	var seasons: Node = view.layer("seasons")
	var look: Variant = seasons.get("look") if seasons != null else null
	if look is Dictionary:
		winter = float(look.get("snow", 0.0))
		autumn = float(look.get("leaves", 0.0))
		return
	var idx := int(ctx.cal.get("seasonIndex", 0))
	winter = 1.0 if idx == 3 else 0.0
	autumn = 1.0 if idx == 2 else 0.0


func _update_particles(dt: float) -> void:
	var i := particles.size() - 1
	while i >= 0:
		var p: Dictionary = particles[i]
		p.age += dt
		if p.age >= p.life or not is_instance_valid(p.n):
			if p.k == "delay":
				sparkle(p.pos, 16, p.color)
			if is_instance_valid(p.n):
				(p.n as Node).queue_free()
			particles.remove_at(i)
			i -= 1
			continue
		_step(p, dt)
		i -= 1


func _step(p: Dictionary, dt: float) -> void:
	var n: Node3D = p.n
	var age: float = p.age
	var life: float = p.life
	match p.k:
		"feather":
			var v: Vector3 = p.v
			v.y = maxf(v.y - 3.2 * dt, -0.5) # piórko opada powoli
			v.x *= 0.98
			v.z *= 0.98
			p.v = v
			var pos := n.position + v * dt
			pos.x += sin(age * 5.0 + p.phase) * dt * 0.6
			pos.y = maxf(pos.y, p.ground)
			n.position = pos
			n.rotation = Vector3(sin(age * 4.0 + p.phase) * 1.2, age * p.spin, cos(age * 3.0) * 0.8)
			_fade(n, minf(1.0, (life - age) * 2.0))
		"spark":
			var v: Vector3 = p.v
			v.y -= 4.0 * dt
			p.v = v
			n.position += v * dt
			n.rotation.y += dt * 8.0
			var s := maxf(0.01, 1.0 - age / life)
			n.scale = Vector3(s, s, s)
			_fade(n, s)
		"bubble":
			n.position.y += dt * 0.6
			n.position.x += sin(age * 4.0) * dt * 0.2
			var s := 1.0 + age
			n.scale = Vector3(s, s, s)
			_fade(n, 0.7 * (1.0 - age / life))
		"beam":
			var t := age / life
			_fade(n, 0.6 * (1.0 - t))
			n.scale = Vector3(1.0 + t, 1.0, 1.0 + t)
			n.rotation.y += 0.05
		"smoke":
			n.position += (p.drift as Vector3) * dt
			var t := age / life
			var s: float = p.s0 + t * 1.4
			n.scale = Vector3(s, s, s)
			_fade(n, 0.55 * (1.0 - t) * minf(1.0, age * 3.0))
			n.rotation.y += dt * 0.3
		"fox":
			_step_fox(p, dt)


func _step_fox(p: Dictionary, dt: float) -> void:
	var fox: Node3D = p.n
	var t: float = p.age / p.life
	var from: Vector3 = p.from
	var to: Vector3 = p.to
	var away: Vector3 = p.away
	var target := to if t < 0.45 else away
	var start := from if t < 0.45 else to
	var k := t / 0.45 if t < 0.45 else (t - 0.55) / 0.45
	if t >= 0.45 and t < 0.55:
		# chwila w kurniku – piórka!
		if not p.feathered:
			p.feathered = true
			feathers(to + Vector3(0, 0.5, 0), 20)
		fox.visible = false
		return
	fox.visible = true
	var pos := start.lerp(target, clampf(k, 0.0, 1.0))
	if not is_finite(pos.x) or not is_finite(pos.z):
		p.age = p.life
		return
	pos.y = ViewLayout.height_at(pos.x, pos.z)
	fox.position = pos
	fox.rotation.y = atan2(target.x - start.x, target.z - start.z)
	p.phase += dt * 22.0
	var legs: Array = p.legs
	for i in legs.size():
		(legs[i] as Node3D).rotation.x = sin(p.phase + (PI if i % 2 == 1 else 0.0)) * 0.7


func _update_fireflies(night: float) -> void:
	var amount := night * (1.0 - winter)
	_fireflies.visible = amount > 0.02
	if not _fireflies.visible:
		return
	var mm := _fireflies.multimesh
	var pulse := 0.7 + sin(_time * 3.0) * 0.1
	for i in _ff_base.size():
		var b: Array = _ff_base[i]
		var ph: float = b[3]
		# każdy świetlik mruga po swojemu
		var blink := clampf(0.55 + sin(_time * 2.3 + ph * 3.0) * 0.6, 0.0, 1.0) * amount * pulse
		var pos := Vector3(b[0] + sin(_time * 0.5 + ph) * 1.2, b[1] + sin(_time * 1.3 + ph * 2.0) * 0.3, b[2] + cos(_time * 0.4 + ph) * 1.2)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * maxf(0.01, blink)), pos))


func _update_butterflies(night: float, ctx: Dictionary) -> void:
	var show := night < 0.5 and winter < 0.1 and autumn < 0.5
	# w deszcz i burzę motyle się chowają (nowe względem JS)
	var weather: Variant = ctx.state.get("weather")
	var today: Variant = weather.get("today") if weather is Dictionary else null
	if today is Dictionary and ["rain", "storm", "hail", "snow"].has(today.get("type", "")):
		show = false
	var focus: Vector3 = ctx.get("focus", Vector3.ZERO)
	for b in _butterflies:
		var g: Node3D = b
		var u: Dictionary = g.get_meta("u")
		# z daleka (poza widokiem) nie liczymy
		g.visible = show and Vector2(u.cx - focus.x, u.cz - focus.z).length() < 90.0
		if not g.visible:
			continue
		var t: float = _time * 0.35 + u.phase
		var x: float = u.cx + sin(t) * u.r + sin(t * 2.3) * 0.8
		var z: float = u.cz + cos(t * 0.8) * u.r
		var y := ViewLayout.height_at(x, z) + 0.9 + sin(t * 3.0) * 0.3
		g.position = Vector3(x, y, z)
		# kierunek lotu (pochodna toru)
		var dir := Vector3(cos(t) * u.r + cos(t * 2.3) * 1.84, 0, -sin(t * 0.8) * u.r * 0.8)
		if dir.length() > 0.001:
			g.rotation.y = atan2(dir.x, dir.z)
		var flap := sin(_time * 22.0 + u.phase) * 0.9
		(u.lp as Node3D).rotation.z = flap
		(u.rp as Node3D).rotation.z = -flap
