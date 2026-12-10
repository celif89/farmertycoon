extends UIPanel
## Wspólne klocki okien zarządzania i wiedzy (P4): pomocnicy, statystyki, księga, rozwój, umiejętności, gospodarstwo.
## To „okno” tylko formalnie – test rejestru wymaga, by każdy plik w ui/panels dziedziczył po UIPanel.
## Używane przez preload: const W := preload("res://ui/panels/p4_widgets.gd"), potem W.chip(...), W.Chart.new()…
##
## Zawiera:
##   chip(tekst, aktywny, on_press, podpowiedź)  – przełącznik-pigułka (.chip / .chip.active z CSS)
##   kv_table(rodzic, [[klucz, wartość], …])     – tabelka „klucz … wartość” w paski (.stats-table.kv)
##   sub_heading(rodzic, tekst)                  – mały nagłówek kapitalikami (h4 w oknie pomocników)
##   link(tekst, on_press)                       – płaski przycisk-odnośnik (komórka tabeli, „Matka: …”)
##   framed(rodzic, tło, ramka, promień, grubość) – PanelContainer z własnym tłem
##   glow(węzeł)                                  – łagodne pulsowanie (dostępny szczebel / umiejętność)
##   Chart – wykres liniowy/słupkowy z wypełnieniem pod linią, zaokrąglonymi słupkami, legendą i dymkiem
##   Pic   – kółko-„zdjęcie” rasy w Księdze (kolor sierści + cień od spodu + emoji)


# ---------- drobne klocki ----------

static func is_touch() -> bool:
	return UIRoot.instance != null and bool(UIRoot.instance.get("touch"))


## Przełącznik-pigułka: zielony, gdy aktywny (godziny, szablony, rewir…).
static func chip(text: String, active: bool, on_press: Callable = Callable(), tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if tip != "":
		b.tooltip_text = tip
	style_chip(b, active)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	if is_touch():
		b.custom_minimum_size.y = 40
	return b


static func style_chip(b: Button, active: bool) -> void:
	var bg := UITheme.GREEN if active else Color("#fffaf0")
	var edge := UITheme.GREEN_DARK if active else Color("#d8c39c")
	var fg := Color("#fffdf6") if active else UITheme.INK
	var n := UITheme.box(bg, 14, 2, edge, Vector4(10, 3, 10, 4))
	n.border_width_bottom = 3
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = bg.lightened(0.08) if active else Color("#fff3d6")
	h.border_color = edge if active else UITheme.WOOD_LIGHT
	var p := n.duplicate() as StyleBoxFlat
	p.bg_color = bg.darkened(0.06)
	p.border_width_bottom = 2
	p.border_width_top = 3
	var d := n.duplicate() as StyleBoxFlat
	d.bg_color = Color(bg, 0.5)
	for k in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb: StyleBox = {"normal": n, "hover": h, "pressed": p, "hover_pressed": p, "disabled": d}[k]
		b.add_theme_stylebox_override(k, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fg)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.5))
	b.add_theme_font_override("font", UITheme.font("bold"))
	b.add_theme_font_size_override("font_size", 13)


## Mały nagłówek (h4): kapitaliki, brązowy.
static func sub_heading(parent: Control, text: String) -> Label:
	var l := UIKit.label(text.to_upper(), "Small")
	l.add_theme_color_override("font_color", UITheme.WOOD_DARK)
	l.add_theme_font_override("font", UITheme.font("black"))
	l.add_theme_constant_override("outline_size", 0)
	var wrap := MarginContainer.new()
	wrap.add_theme_constant_override("margin_top", 6)
	wrap.add_child(l)
	if parent != null:
		parent.add_child(wrap)
	return l


## Panel z własnym tłem i ramką (kafelki, karty pomocników, kolumny drzewka).
static func framed(parent: Control, bg: Color, border: Color = Color.TRANSPARENT, radius: int = 12, width: int = 0, pad: Vector4 = Vector4(10, 8, 10, 8)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(bg, radius, width, border, pad))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(p)
	return p


## Tabelka „klucz … wartość” w paski (kvTable z stats.js).
static func kv_table(parent: Control, rows: Array) -> VBoxContainer:
	var outer := framed(parent, Color("#fffaf0"), Color("#ead9b6"), 10, 1, Vector4(2, 2, 2, 2))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	outer.add_child(v)
	for i in rows.size():
		var r: Array = rows[i]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UITheme.box(Color("#f6ead2") if i % 2 == 1 else Color(1, 1, 1, 0), 7, 0, Color.TRANSPARENT, Vector4(8, 3, 8, 3)))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		p.add_child(h)
		var k := UIKit.para(str(r[0]))
		k.size_flags_stretch_ratio = 1.0
		h.add_child(k)
		var val := UIKit.para(str(r[1]) if r.size() > 1 and r[1] != null else "–", "Bold")
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val.size_flags_stretch_ratio = 1.15
		h.add_child(val)
		v.add_child(p)
	return v


## Płaski przycisk-odnośnik (do komórek tabeli i list).
static func link(text: String, on_press: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if tip != "":
		b.tooltip_text = tip
	var e := StyleBoxEmpty.new()
	var hv := UITheme.box(Color(UITheme.WOOD, 0.12), 6, 0, Color.TRANSPARENT, Vector4(2, 0, 2, 0))
	for k in ["normal", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, e)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("hover_pressed", hv)
	b.add_theme_color_override("font_color", Color("#8a4f22"))
	b.add_theme_color_override("font_hover_color", Color("#6a3812"))
	b.add_theme_color_override("font_pressed_color", Color("#6a3812"))
	b.add_theme_font_override("font", UITheme.font("extrabold"))
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


## Łagodne pulsowanie jasności (jak animacja „glow” w CSS) – startuje, gdy węzeł trafi do drzewa sceny.
static func glow(node: CanvasItem) -> void:
	stop_glow(node)
	node.set_meta("glow_on", true)
	var go := func() -> void:
		if not is_instance_valid(node) or not node.is_inside_tree() or not node.get_meta("glow_on", false) or node.has_meta("glow"):
			return
		var tw := node.create_tween().set_loops()
		tw.tween_property(node, "self_modulate", Color(1.08, 1.05, 0.88), 0.7).set_trans(Tween.TRANS_SINE)
		tw.tween_property(node, "self_modulate", Color.WHITE, 0.7).set_trans(Tween.TRANS_SINE)
		node.set_meta("glow", tw)
	if node.is_inside_tree():
		go.call()
	else:
		node.tree_entered.connect(go, CONNECT_ONE_SHOT)


static func stop_glow(node: CanvasItem) -> void:
	node.set_meta("glow_on", false)
	if node.has_meta("glow"):
		var tw: Variant = node.get_meta("glow")
		if tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).kill()
		node.remove_meta("glow")
	node.self_modulate = Color.WHITE


# ---------- wykres ----------

## Wykres liniowy / słupkowy (charts.js → chart), ładniejszy niż w przeglądarce:
## wypełnienie pod linią, zaokrąglone słupki, legenda u góry, kropki i dymek z wartościami pod kursorem/palcem.
## set_data({labels, series: [{name, color, values, bars?}], y_unit, height, format: Callable, invert: bool (1 na górze – miejsce w rankingu),
##   integer: bool (podziałka co 1), zero: bool (oś od zera; domyślnie tak)})
class Chart extends Control:
	var labels: Array = []
	var series: Array = []
	var y_unit := ""
	var fmt: Callable
	var invert := false
	var integer := false
	var _hover := -1
	var _min := 0.0
	var _max := 1.0
	var _ticks: Array = []
	var PAD_L := 50.0
	const PAD_R := 14.0
	const PAD_B := 24.0
	const LEGEND_H := 22.0

	func _init() -> void:
		custom_minimum_size = Vector2(220, 160)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_PASS

	func set_data(opts: Dictionary) -> void:
		labels = opts.get("labels", [])
		series = opts.get("series", [])
		y_unit = opts.get("y_unit", "")
		fmt = opts.get("format", Callable())
		invert = opts.get("invert", false)
		integer = opts.get("integer", false)
		custom_minimum_size.y = float(opts.get("height", 150.0)) + _pad_t() + PAD_B
		var lo := INF
		var hi := -INF
		for s in series:
			for v in s.get("values", []):
				lo = minf(lo, float(v))
				hi = maxf(hi, float(v))
		if lo == INF:
			lo = 0.0
			hi = 1.0
		if invert:
			_min = 1.0
			_max = maxf(hi, 2.0)
		elif opts.get("zero", true):
			_min = minf(0.0, lo)
			_max = maxf(hi, _min + (1.0 if integer else 0.0001))
			if _max - _min < 0.001:
				_max = _min + 1.0
		else:
			# bez zera na osi (majątek, gotówka) – widać zmiany, a nie płaską linię
			var pad := (hi - lo) * 0.15
			if pad <= 0.0:
				pad = maxf(1.0, absf(hi) * 0.05)
			_min = lo - pad
			_max = hi + pad
			if lo >= 0.0:
				_min = maxf(0.0, _min)
		_ticks = _nice_ticks(_min, _max)
		if not invert:
			_min = minf(_min, _ticks[0])
			_max = maxf(_max, _ticks[_ticks.size() - 1])
		# lewy margines na najdłuższy podpis osi Y
		var f := UITheme.font("regular")
		var w := 24.0
		for t in _ticks:
			w = maxf(w, f.get_string_size(_format(float(t)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
		PAD_L = w + 16.0
		queue_redraw()

	func _nice_ticks(lo: float, hi: float) -> Array:
		var span := hi - lo
		if span <= 0.0:
			span = 1.0
		var raw := span / 4.0
		var p := pow(10.0, floorf(log(raw) / log(10.0)))
		var n := raw / p
		var step := (1.0 if n <= 1.0 else 2.0 if n <= 2.0 else 2.5 if n <= 2.5 else 5.0 if n <= 5.0 else 10.0) * p
		if integer or invert:
			step = maxf(1.0, ceilf(step))
		var out: Array = []
		var t := floorf(lo / step) * step if not invert else lo
		out.append(t)
		while t < hi - step * 0.001 and out.size() < 12:
			t += step
			out.append(t)
		if out.size() < 2:
			out.append(t + step)
		return out

	func _pad_t() -> float:
		return 12.0 + (LEGEND_H if series.size() > 1 or y_unit != "" else 0.0)

	func _plot_h() -> float:
		return maxf(10.0, size.y - _pad_t() - PAD_B)

	func _has_bars() -> bool:
		for s in series:
			if s.get("bars", false):
				return true
		return false

	## Słupki potrzebują pół „przegródki” marginesu z obu stron.
	func _x(i: int) -> float:
		var n := maxi(1, labels.size())
		var w := size.x - PAD_L - PAD_R
		if _has_bars():
			return PAD_L + (float(i) + 0.5) * w / float(n)
		return PAD_L + (w / 2.0 if n == 1 else float(i) * w / float(n - 1))

	func _y(v: float) -> float:
		var h := _plot_h()
		var t := (v - _min) / (_max - _min if _max > _min else 1.0)
		if invert:
			t = 1.0 - t
		return _pad_t() + h - t * h

	func _format(v: float) -> String:
		if fmt.is_valid():
			return str(fmt.call(v))
		var a := absf(v)
		if a >= 10000.0:
			return J.str(J.round(v / 100.0) / 10.0).replace(".", ",") + " tys."
		if a < 10.0 and absf(v - J.round(v)) > 0.001:
			return J.str(J.round(v * 10.0) / 10.0).replace(".", ",")
		return J.str(J.round(v))

	func _gui_input(event: InputEvent) -> void:
		var p := Vector2(-1, -1)
		if event is InputEventMouseMotion:
			p = (event as InputEventMouseMotion).position
		elif event is InputEventScreenDrag:
			p = (event as InputEventScreenDrag).position
		elif event is InputEventScreenTouch:
			p = (event as InputEventScreenTouch).position
		elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			p = (event as InputEventMouseButton).position
		if p.x >= 0.0 and labels.size() > 0:
			var best := 0
			var bd := INF
			for i in labels.size():
				var d := absf(_x(i) - p.x)
				if d < bd:
					bd = d
					best = i
			if best != _hover:
				_hover = best
				queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT:
			_hover = -1
			queue_redraw()
		elif what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var f := UITheme.font("regular")
		var fb := UITheme.font("extrabold")
		var fs := 11
		var ink := UITheme.INK_SOFT
		var bg := UITheme.box(Color("#fffaf0"), 12, 1, Color("#ead9b6"))
		draw_style_box(bg, Rect2(Vector2.ZERO, size))
		var top := _pad_t()
		var bottom := top + _plot_h()
		# legenda (u góry, kropki) i jednostka
		var lx := PAD_L
		if y_unit != "":
			draw_string(fb, Vector2(10, 18), y_unit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
		if series.size() > 1:
			for s in series:
				var col := Color(s.get("color", "#a0602e"))
				var nm: String = s.get("name", "")
				if s.get("bars", false):
					draw_style_box(UITheme.box(col, 3, 0), Rect2(lx, 8, 11, 11))
				else:
					draw_line(Vector2(lx - 1, 13.5), Vector2(lx + 12, 13.5), col, 3.0, true)
					draw_circle(Vector2(lx + 5.5, 13.5), 3.2, col)
				draw_string(fb, Vector2(lx + 16, 18), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.INK)
				lx += 30.0 + fb.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		# siatka i podziałka osi Y
		for v in _ticks:
			var y := _y(float(v))
			if y < top - 1.0 or y > bottom + 1.0:
				continue
			var x := PAD_L
			while x < size.x - PAD_R:
				draw_line(Vector2(x, y), Vector2(minf(x + 4.0, size.x - PAD_R), y), Color("#e6d3ae"), 1.0)
				x += 7.0
			draw_string(f, Vector2(4, y + 4), _format(float(v)), HORIZONTAL_ALIGNMENT_RIGHT, PAD_L - 12, fs, ink)
		# zero (gdy są ujemne wartości)
		if _min < 0.0 and not invert:
			draw_line(Vector2(PAD_L, _y(0.0)), Vector2(size.x - PAD_R, _y(0.0)), Color("#c9a978"), 1.5)
		# etykiety osi X (najwyżej ~8)
		var n := labels.size()
		var step := maxi(1, ceili(n / 8.0))
		for i in n:
			if i % step != 0 and i != n - 1:
				continue
			if i != n - 1 and n - 1 - i < step and i % step == 0 and i != 0:
				continue
			draw_string(f, Vector2(_x(i) - 30, bottom + 16), str(labels[i]), HORIZONTAL_ALIGNMENT_CENTER, 60, fs, ink)
		# podświetlenie kolumny pod kursorem
		if _hover >= 0 and _hover < n:
			var hx := _x(_hover)
			var cw := (size.x - PAD_L - PAD_R) / maxf(1.0, n if _has_bars() else maxf(1.0, n - 1.0))
			draw_rect(Rect2(hx - maxf(cw, 6.0) / 2.0, top, maxf(cw, 6.0), bottom - top), Color(UITheme.GOLD, 0.14))
		# słupki (zaokrąglone u góry)
		var bar_series: Array = series.filter(func(s: Dictionary) -> bool: return s.get("bars", false))
		var w := size.x - PAD_L - PAD_R
		var slot := w / maxf(1.0, n)
		var bw := clampf(slot * 0.74 / maxf(1.0, bar_series.size()), 2.0, 22.0)
		var zero_y := _y(maxf(0.0, _min))
		for si in bar_series.size():
			var s: Dictionary = bar_series[si]
			var col := Color(s.get("color", "#a0602e"))
			var vals: Array = s.get("values", [])
			for i in vals.size():
				var v := float(vals[i])
				if v == 0.0:
					continue
				var x0 := _x(i) - bw * bar_series.size() / 2.0 + si * bw
				var yv := _y(v)
				var r := Rect2(x0 + 0.5, minf(yv, zero_y), bw - 1.0, maxf(1.0, absf(yv - zero_y)))
				var sb := UITheme.box(col if i == _hover or _hover < 0 else col.lerp(Color("#fffaf0"), 0.25), mini(4, int(bw / 2.0)), 0)
				sb.corner_radius_bottom_left = 0
				sb.corner_radius_bottom_right = 0
				if v < 0.0:
					sb.corner_radius_top_left = 0
					sb.corner_radius_top_right = 0
				draw_style_box(sb, r)
		# linie z wypełnieniem
		var filled := false
		for s in series:
			if s.get("bars", false):
				continue
			var col := Color(s.get("color", "#a0602e"))
			var vals: Array = s.get("values", [])
			var pts := PackedVector2Array()
			for i in vals.size():
				pts.append(Vector2(_x(i), _y(float(vals[i]))))
			if pts.size() >= 2:
				var poly := PackedVector2Array(pts)
				poly.append(Vector2(pts[pts.size() - 1].x, bottom))
				poly.append(Vector2(pts[0].x, bottom))
				var cols := PackedColorArray()
				for i in pts.size():
					cols.append(Color(col, 0.22 if not invert else 0.12))
				cols.append(Color(col, 0.02))
				cols.append(Color(col, 0.02))
				if not filled:
					draw_polygon(poly, cols)
					filled = true
				draw_polyline(pts, Color(col.darkened(0.05)), 2.6, true)
				var last := pts[pts.size() - 1]
				draw_circle(last, 4.6, Color("#fffaf0"))
				draw_circle(last, 3.2, col)
			elif pts.size() == 1:
				draw_circle(pts[0], 4.0, col)
			if _hover >= 0 and _hover < pts.size():
				draw_circle(pts[_hover], 5.5, Color("#fffaf0"))
				draw_circle(pts[_hover], 4.0, col)
		# dymek z wartościami
		if _hover >= 0 and _hover < n:
			var x := _x(_hover)
			var lines: Array = [str(labels[_hover])]
			for s in series:
				var vals: Array = s.get("values", [])
				lines.append("%s: %s" % [s.get("name", ""), _format(float(vals[_hover]) if _hover < vals.size() else 0.0)])
			var tw := 0.0
			for l in lines:
				tw = maxf(tw, fb.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 1).x)
			var bx := x + 12.0
			if bx + tw + 18.0 > size.x:
				bx = x - tw - 30.0
			bx = clampf(bx, 2.0, maxf(2.0, size.x - tw - 18.0))
			var rect := Rect2(bx, top + 2.0, tw + 16.0, 10.0 + 16.0 * lines.size())
			draw_style_box(UITheme._shadow(UITheme.box(UITheme.PAPER, 9, 2, UITheme.WOOD_LIGHT), 6, Vector2(0, 2)), rect)
			for li in lines.size():
				var c := UITheme.INK if li == 0 else Color(series[li - 1].get("color", "#a0602e")).darkened(0.25)
				draw_string(fb if li > 0 else f, Vector2(bx + 8, top + 19.0 + li * 16), lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 1, c)


# ---------- obrazek rasy (Księga) ----------

## Kółko z kolorem sierści/upierzenia i cieniem od spodu (book-pic): emoji w środku; nieodkryte – szare „?”.
class Pic extends Control:
	var body := Color("#e8dcc6")
	var shade := Color("#d8c8ac")
	var emoji := "?"
	var known := false
	var ring := Color("#d8c39c")

	func _init() -> void:
		custom_minimum_size = Vector2(54, 54)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func setup(p_known: bool, p_body: Variant, p_shade: Variant, p_emoji: String, p_ring: Color) -> void:
		known = p_known
		if known:
			body = _col(p_body, body)
			shade = _col(p_shade, body.darkened(0.15))
		emoji = p_emoji if known else "?"
		ring = p_ring
		queue_redraw()

	static func _col(v: Variant, fb: Color) -> Color:
		if v is Color:
			return v
		if v is String and (v as String).begins_with("#"):
			return Color(v)
		return fb

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 2.0
		draw_circle(c + Vector2(0, 2), r, Color(0.3, 0.18, 0.08, 0.18))
		draw_circle(c, r, ring)
		draw_circle(c, r - 2.5, body)
		# „cień od spodu” – dolny pas w drugim kolorze (jak inset box-shadow w CSS)
		var pts := PackedVector2Array()
		var rr := r - 2.5
		for i in 25:
			var a := lerpf(0.35, PI - 0.35, i / 24.0)
			pts.append(c + Vector2(cos(a), sin(a)) * rr)
		draw_colored_polygon(pts, shade)
		draw_circle(c + Vector2(-rr * 0.32, -rr * 0.35), rr * 0.28, Color(1, 1, 1, 0.22))
		var f := UITheme.font("black")
		var fs := int(r * (0.95 if known else 1.0))
		var txt := emoji
		if txt == "":
			return
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var col := Color.WHITE if known else Color("#9a8a78")
		draw_string(f, c + Vector2(-w.x / 2.0, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
