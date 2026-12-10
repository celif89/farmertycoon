extends RefCounted
## Plakietki nad kurnikami („jajka ×N”, „Woda!”, „Brudno!”, „Chore!”, „Pusto!”) i smutna chmurka nad głodną kurą.
## Odpowiednik makeBadgeSprite / makeSadSprite z src/view/sprites.js: zamiast rysowania na canvas –
## dymek wygenerowany raz do tekstury (Image), napis jako Label3D, a chmurka jako mała bryła 3D (lepiej pasuje do dioramy).

const PX := 0.00625 # 256 px tekstury = 1,6 m (jak skala duszka w JS)

## kind → [tło, obwódka i napis, tekst]
const LOOKS := {
	"sick": ["#e4f5d8", "#5a9a3a", "Chore!"],
	"frost": ["#e0f0ff", "#4a7ab0", "Mróz!"],
	"water": ["#dff2ff", "#3a8ac0", "Woda!"],
	"dirt": ["#f3e6d2", "#8a5a2a", "Brudno!"],
	"feed": ["#ffe9c8", "#c0573f", "Pusto!"],
	"eggs": ["#fff8ec", "#8a5a3c", ""],
}

static var _tex := {}


## Dymek (zaokrąglony prostokąt z obwódką) – tekstura 256×128 w pamięci podręcznej.
static func bubble_texture(kind: String) -> Texture2D:
	if _tex.has(kind):
		return _tex[kind]
	var look: Array = LOOKS.get(kind, LOOKS.eggs)
	var fill := Color(look[0])
	var stroke := Color(look[1])
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var r := float(h) / 2.0 - 6.0
	var bw := 6.0
	for y in h:
		for x in w:
			# odległość od brzegu zaokrąglonego prostokąta (ujemna w środku)
			var px := absf(float(x) + 0.5 - w / 2.0) - (w / 2.0 - 4.0 - r)
			var py := absf(float(y) + 0.5 - h / 2.0) - (h / 2.0 - 4.0 - r)
			var q := Vector2(maxf(px, 0.0), maxf(py, 0.0))
			var dist := q.length() + minf(maxf(px, py), 0.0) - r
			var a := clampf(0.5 - dist, 0.0, 1.0)
			if a <= 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var c := stroke if dist > -bw else fill
			if dist > -bw - 1.0 and dist <= -bw:
				c = fill.lerp(stroke, dist + bw + 1.0)
			# lekki cień u dołu dymka – bardziej „wypukły”
			if dist <= -bw and y > h * 0.62:
				c = c.darkened(0.04)
			c.a = a
			img.set_pixel(x, y, c)
	if kind == "eggs":
		_draw_egg(img, 70.0, 62.0, 34.0)
	var t := ImageTexture.create_from_image(img)
	_tex[kind] = t
	return t


## Jajko na plakietce (elipsa z obwódką i błyskiem).
static func _draw_egg(img: Image, cx: float, cy: float, s: float) -> void:
	var rx := s * 0.72
	var ry := s
	var fill := Color("#f5e2c4")
	var stroke := Color("#b88a62")
	for y in range(int(cy - ry - 3), int(cy + ry + 3)):
		for x in range(int(cx - rx - 3), int(cx + rx + 3)):
			var dx := (float(x) + 0.5 - cx) / rx
			var dy := (float(y) + 0.5 - cy) / ry
			var e := sqrt(dx * dx + dy * dy)
			var dist := (e - 1.0) * minf(rx, ry)
			if dist > 2.5:
				continue
			var c := stroke if dist > -1.5 else fill
			# błysk
			var hx := (float(x) - (cx - s * 0.25)) / (s * 0.15)
			var hy := (float(y) - (cy - s * 0.35)) / (s * 0.25)
			if hx * hx + hy * hy < 1.0:
				c = c.lerp(Color.WHITE, 0.7)
			var base := img.get_pixel(x, y)
			var a := clampf(2.5 - dist, 0.0, 1.0)
			img.set_pixel(x, y, base.lerp(c, a))


## Plakietka: węzeł z dymkiem (Sprite3D) i napisem (Label3D), zawsze przodem do kamery i na wierzchu.
## Napis zmienia się przez set_badge_text (np. liczba jajek).
static func make_badge(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = "badge_" + kind
	var spr := Sprite3D.new()
	spr.texture = bubble_texture(kind)
	spr.pixel_size = PX
	spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	spr.no_depth_test = true
	spr.shaded = false
	spr.render_priority = 10
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(spr)
	var look: Array = LOOKS.get(kind, LOOKS.eggs)
	var l := Label3D.new()
	l.name = "text"
	l.pixel_size = PX
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.shaded = false
	l.render_priority = 11
	l.outline_render_priority = 10
	l.modulate = Color(look[1]) if kind != "eggs" else Color("#7d4a2a")
	l.outline_size = 0
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind == "eggs":
		l.font_size = 64
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.offset = Vector2(112.0 - 128.0, 0)
	else:
		l.font_size = 52 if kind != "feed" else 54
		l.text = look[2]
	l.font = _bold_font()
	root.add_child(l)
	root.set_meta("label", l)
	return root


static func set_badge_text(badge: Node3D, text: String) -> void:
	var l: Label3D = badge.get_meta("label")
	l.text = text


static var _font: Font = null


static func _bold_font() -> Font:
	if _font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Nunito", "Trebuchet MS", "DejaVu Sans", "Sans-Serif"])
		f.font_weight = 800
		_font = f
	return _font


## Smutna chmurka nad głodną kurą: trzy kłębki, oczka, smutna minka i krople deszczu (0,5 m szerokości).
static func make_sad_cloud() -> Node3D:
	var root := Node3D.new()
	root.name = "sad"
	var g := Parts.group(root)
	var cloud := Mat.plain(0x9fb4d8)
	for p in [[-0.1, 0.0, 0.1], [0.0, 0.05, 0.12], [0.1, 0.0, 0.1], [0.0, -0.02, 0.09]]:
		var m := Parts.mesh(g, Geo.ico(p[2], 1), null, p[0], p[1], 0, cloud)
		m.scale = Vector3(1, 0.8, 0.8)
	var face := Mat.plain(0x3a4060)
	for s in [-1.0, 1.0]:
		Parts.mesh(g, Geo.ico(0.014, 0), null, s * 0.045, 0.03, 0.095, face)
	var mouth := Parts.mesh(g, Geo.box(0.06, 0.012, 0.01), null, 0, -0.025, 0.1, face)
	mouth.rotation.z = 0.0
	for s in [-1.0, 1.0]:
		Parts.mesh(g, Geo.box(0.02, 0.012, 0.01), null, s * 0.035, -0.035, 0.1, face).rotation.z = s * 0.6
	var drops := Parts.group(root, 0, 0, 0, "drops")
	drops.set_meta("keep", true)
	var drop := Mat.plain(0x6fa3e0)
	for p in [[-0.07, -0.14], [0.0, -0.2], [0.07, -0.14]]:
		var d := Parts.mesh(drops, Geo.ico(0.018, 0), null, p[0], p[1], 0, drop)
		d.scale = Vector3(0.8, 1.4, 0.8)
	var mu: GDScript = load("res://view/hens_parts/mesh_util.gd")
	mu.strip_uv(root)
	MeshKit.merge_static(g, false, false)
	MeshKit.merge_static(drops, false, false)
	return root
