extends Button
## Kafelek zagonu albo grządki (.bed-tile z styles.css), rysowany ręcznie: gleba (darń, zaorany, ściernisko),
## roślina rosnąca od dołu w kolorze uprawy, złota ramka i pulsowanie „gotowe”, niebieska obwódka zaznaczenia,
## 🌿 chwasty w rogu, 💧 sucho, przerywana biała ramka pod folią. Ikona (emoji) na środku.
## Ustawienia: set_bed(opts) – {soil, crop_color: Color|null, grow: 0..1, ready, selected, weedy, dry, covered, label}.

var soil := "grass"
var crop_color: Variant = null
var grow := 1.0
var ready_bed := false
var selected := false
var weedy := false
var dry := false
var covered := false
var label_text := ""

var _t := 0.0

const GRASS := Color("#8cc265")
const SOIL := Color("#9a6b4a")
const SOIL_DARK := Color("#8a5d3e")
const STUBBLE := Color("#d9c27a")
const STUBBLE_DARK := Color("#b89a5a")
const SEL := Color("#5b88b5")
const GOLD := Color("#f0c040")
const DRY := Color("#e0a050")


func _init() -> void:
	text = ""
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for s in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(s, StyleBoxEmpty.new())
	button_down.connect(func() -> void:
		pivot_offset = size / 2.0
		scale = Vector2(0.92, 0.92))
	button_up.connect(func() -> void: scale = Vector2.ONE)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func set_bed(o: Dictionary) -> void:
	soil = str(o.get("soil", "grass"))
	crop_color = o.get("crop_color")
	grow = clampf(float(o.get("grow", 1.0)), 0.0, 1.0)
	ready_bed = o.get("ready", false)
	selected = o.get("selected", false)
	weedy = o.get("weedy", false)
	dry = o.get("dry", false)
	covered = o.get("covered", false)
	label_text = str(o.get("label", ""))
	set_process(ready_bed)
	queue_redraw()


func _process(dt: float) -> void:
	_t += dt
	queue_redraw()


func _sb(c: Color, r: int, rect_h: float = -1.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.anti_aliasing = true
	return s


func _draw() -> void:
	var sz := size
	var r := int(clampf(sz.x * 0.18, 4.0, 8.0))
	var rect := Rect2(Vector2.ZERO, sz)
	# zaznaczenie: biała i niebieska obwódka (jak box-shadow 0 0 0 2px #fff, 0 0 0 4px niebieski)
	if selected:
		var o := _sb(SEL, r + 4)
		draw_style_box(o, rect.grow(4.0))
		draw_style_box(_sb(Color.WHITE, r + 2), rect.grow(2.0))
	var base := GRASS
	match soil:
		"plowed", "sown":
			base = SOIL
		"stubble":
			base = STUBBLE
	var bright := 1.0
	if ready_bed:
		bright = 1.0 + 0.12 * (0.5 + 0.5 * sin(_t * TAU / 1.6))
	if is_hovered() and not disabled:
		bright += 0.06
	draw_style_box(_sb(base * Color(bright, bright, bright), r), rect)
	# bruzdy i ściernisko – paski w środku kafelka
	if soil == "plowed" or (soil == "sown" and grow < 1.0):
		var y := 3.0
		var top := sz.y if soil == "plowed" else sz.y * (1.0 - grow)
		while y < top - 2.0:
			draw_rect(Rect2(2.0, y, sz.x - 4.0, minf(3.0, top - y - 1.0)), SOIL_DARK)
			y += 7.0
	elif soil == "stubble":
		var x := 4.0
		while x < sz.x - 3.0:
			draw_rect(Rect2(x, 2.0, 3.0, sz.y - 4.0), STUBBLE_DARK)
			x += 6.0
	# roślina rośnie od dołu (kolor uprawy)
	if crop_color != null:
		var c: Color = crop_color
		var h := sz.y * (grow if not ready_bed else 1.0)
		if h > 0.5:
			var s := _sb(c * Color(bright, bright, bright), r)
			if h < sz.y - 0.5:
				s.corner_radius_top_left = 0
				s.corner_radius_top_right = 0
			draw_style_box(s, Rect2(0.0, sz.y - h, sz.x, h))
	# cień dołu (inset 0 -2px)
	draw_rect(Rect2(r * 0.5, sz.y - 2.0, sz.x - r, 2.0), Color(0.24, 0.16, 0.08, 0.22))
	# gotowe – złota ramka w środku
	if ready_bed:
		var g := _sb(Color.TRANSPARENT, r)
		g.draw_center = false
		g.set_border_width_all(2)
		g.border_color = GOLD
		draw_style_box(g, rect)
	if dry:
		var d := _sb(Color.TRANSPARENT, r)
		d.draw_center = false
		d.set_border_width_all(2)
		d.border_color = DRY
		draw_style_box(d, rect)
	if covered:
		_dashed_rect(rect.grow(-4.0), Color(1, 1, 1, 0.85))
	var font := get_theme_font("font")
	if label_text != "":
		var fs := int(sz.y * 0.44)
		var w := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2((sz.x - w) / 2.0, sz.y / 2.0 + fs * 0.36)
		draw_string(font, pos + Vector2(0, 1), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.24, 0.16, 0.08, 0.35))
		draw_string(font, pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	var small := int(maxf(8.0, sz.y * 0.28))
	if weedy:
		draw_string(font, Vector2(sz.x - small - 1.0, sz.y - 1.0), "🌿", HORIZONTAL_ALIGNMENT_LEFT, -1, small)
	if dry:
		draw_string(font, Vector2(1.0, small + 1.0), "💧", HORIZONTAL_ALIGNMENT_LEFT, -1, small)
	if disabled:
		draw_style_box(_sb(Color(1, 1, 1, 0.35), r), rect)


func _dashed_rect(rc: Rect2, c: Color) -> void:
	var pts := [rc.position, Vector2(rc.end.x, rc.position.y), rc.end, Vector2(rc.position.x, rc.end.y), rc.position]
	for i in 4:
		draw_dashed_line(pts[i], pts[i + 1], c, 1.5, 3.0)
