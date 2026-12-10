extends Control
## Wykres liniowy / słupkowy (charts.js → chart): podpisane osie, siatka, legenda, wartość pod kursorem/palcem.
## set_data({labels: [], series: [{name, color, values: [], bars?: bool}], y_unit: "", height: 150, format: Callable(v) -> String})

var labels: Array = []
var series: Array = []
var y_unit := ""
var fmt: Callable
var _hover := -1
var _min := 0.0
var _max := 1.0
const PAD_L := 44.0
const PAD_R := 8.0
const PAD_T := 10.0
const PAD_B := 22.0
const LEGEND_H := 18.0


func _init() -> void:
	custom_minimum_size = Vector2(200, 150)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS


func set_data(opts: Dictionary) -> void:
	labels = opts.get("labels", [])
	series = opts.get("series", [])
	y_unit = opts.get("y_unit", "")
	fmt = opts.get("format", Callable())
	custom_minimum_size.y = float(opts.get("height", 150.0)) + (LEGEND_H if series.size() > 1 else 0.0)
	var all: Array = []
	for s in series:
		all.append_array(s.get("values", []))
	_min = minf(0.0, all.min() if not all.is_empty() else 0.0)
	_max = _nice_max(maxf(all.max() if not all.is_empty() else 0.0, 0.0) - _min) + _min
	queue_redraw()


func _format(v: float) -> String:
	if fmt.is_valid():
		return str(fmt.call(v))
	return J.str(J.round(v))


static func _nice_max(v: float) -> float:
	if v <= 0.0:
		return 1.0
	var p := pow(10.0, floorf(log(v) / log(10.0)))
	var n := v / p
	return (1.0 if n <= 1.0 else 2.0 if n <= 2.0 else 5.0 if n <= 5.0 else 10.0) * p


func _plot_h() -> float:
	return size.y - PAD_T - PAD_B - (LEGEND_H if series.size() > 1 else 0.0)


func _x(i: int) -> float:
	var n := maxi(1, labels.size())
	var w := size.x - PAD_L - PAD_R
	return PAD_L + (w / 2.0 if n == 1 else float(i) * w / float(n - 1))


func _y(v: float) -> float:
	var h := _plot_h()
	return PAD_T + h - (v - _min) / (_max - _min if _max > _min else 1.0) * h


func _gui_input(event: InputEvent) -> void:
	var p := Vector2(-1, -1)
	if event is InputEventMouseMotion:
		p = event.position
	elif event is InputEventScreenDrag or event is InputEventScreenTouch:
		p = event.position
	if p.x >= 0.0 and labels.size() > 0:
		var n := labels.size()
		var w := size.x - PAD_L - PAD_R
		var i := clampi(int(round((p.x - PAD_L) / maxf(w, 1.0) * (n - 1))), 0, n - 1)
		if i != _hover:
			_hover = i
			queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hover = -1
		queue_redraw()


func _draw() -> void:
	var f := get_theme_default_font()
	var fs := 11
	var ink := Color("#7a5e48")
	draw_style_box(UITheme.box(Color("#fffaf0"), 8), Rect2(Vector2.ZERO, size))
	for k in 5:
		var v := _min + (_max - _min) * k / 4.0
		var y := _y(v)
		draw_line(Vector2(PAD_L, y), Vector2(size.x - PAD_R, y), Color("#ecdcbc"), 1.0)
		draw_string(f, Vector2(2, y + 4), _format(v), HORIZONTAL_ALIGNMENT_RIGHT, PAD_L - 6, fs, ink)
	if y_unit != "":
		draw_string(f, Vector2(4, PAD_T - 1), y_unit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 1, ink)
	var n := labels.size()
	var step := maxi(1, ceili(n / 7.0))
	for i in n:
		if i % step != 0 and i != n - 1:
			continue
		draw_string(f, Vector2(_x(i) - 30, PAD_T + _plot_h() + 16), str(labels[i]), HORIZONTAL_ALIGNMENT_CENTER, 60, fs, ink)
	var bar_series := series.filter(func(s: Dictionary) -> bool: return s.get("bars", false))
	var w := size.x - PAD_L - PAD_R
	var bw := clampf(w / maxf(1, n) * 0.7 / maxf(1, bar_series.size()), 2.0, 14.0)
	for si in bar_series.size():
		var s: Dictionary = bar_series[si]
		var vals: Array = s.get("values", [])
		for i in vals.size():
			var x0 := _x(i) - bw * bar_series.size() / 2.0 + si * bw
			var y0 := minf(_y(float(vals[i])), _y(0.0))
			draw_rect(Rect2(x0, y0, bw - 1.0, absf(_y(float(vals[i])) - _y(0.0))), Color(s.get("color", "#a0602e")))
	for s in series:
		if s.get("bars", false):
			continue
		var vals: Array = s.get("values", [])
		var pts := PackedVector2Array()
		for i in vals.size():
			pts.append(Vector2(_x(i), _y(float(vals[i]))))
		if pts.size() >= 2:
			draw_polyline(pts, Color(s.get("color", "#a0602e")), 2.0, true)
		elif pts.size() == 1:
			draw_circle(pts[0], 3.0, Color(s.get("color", "#a0602e")))
	# legenda
	if series.size() > 1:
		var lx := PAD_L
		var ly := size.y - 5.0
		for s in series:
			draw_rect(Rect2(lx, ly - 9, 10, 10), Color(s.get("color", "#a0602e")))
			var nm: String = s.get("name", "")
			draw_string(f, Vector2(lx + 14, ly), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
			lx += 22.0 + f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	# wartość pod kursorem
	if _hover >= 0 and _hover < n:
		var x := _x(_hover)
		draw_line(Vector2(x, PAD_T), Vector2(x, PAD_T + _plot_h()), Color("#c99a6a"), 1.0)
		var lines: Array = [str(labels[_hover])]
		for s in series:
			var vals: Array = s.get("values", [])
			lines.append("%s: %s" % [s.get("name", ""), _format(float(vals[_hover]) if _hover < vals.size() else 0.0)])
		var tw := 0.0
		for l in lines:
			tw = maxf(tw, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var bx := clampf(x + 8.0, 0.0, size.x - tw - 16.0)
		var rect := Rect2(bx, PAD_T, tw + 14.0, 8.0 + 15.0 * lines.size())
		draw_style_box(UITheme._shadow(UITheme.box(UITheme.PAPER, 8, 2, UITheme.WOOD), 6, Vector2(0, 2)), rect)
		for li in lines.size():
			var col := UITheme.INK if li == 0 else Color(series[li - 1].get("color", "#a0602e")).darkened(0.2)
			draw_string(f, Vector2(bx + 7, PAD_T + 16 + li * 15), lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
