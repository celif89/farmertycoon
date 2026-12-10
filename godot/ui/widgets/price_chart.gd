extends Control
## Duży wykres ceny (drawPriceChart z charts.js): 14 dni + dziś + prognoza (przerywana niebieska linia),
## słupki = dni targowe ze sprzedażą.

var pts: Array = []
var forecast: Variant = null
var today: Dictionary = {}


func _init() -> void:
	custom_minimum_size = Vector2(200, 130)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_data(history: Array, p_today: Dictionary, p_forecast: Variant = null) -> void:
	today = p_today
	forecast = p_forecast
	pts = []
	for h in history:
		pts.append({"day": float(h.day), "price": float(h.price), "sold": h.get("sold", 0)})
	pts.append({"day": float(today.day), "price": float(today.price), "today": true})
	if forecast != null:
		pts.append({"day": float(forecast.day), "price": float(forecast.price), "forecast": true})
	queue_redraw()


func _draw() -> void:
	if pts.is_empty():
		return
	var f := get_theme_default_font()
	var W := size.x
	var H := size.y
	draw_style_box(UITheme.box(Color("#fffaf0"), 8), Rect2(Vector2.ZERO, size))
	var prices: Array = pts.map(func(p: Dictionary) -> float: return p.price)
	var mn: float = prices.min() * 0.9
	var mx: float = prices.max() * 1.08
	var pl := 38.0
	var pr := 10.0
	var pt := 10.0
	var pb := 22.0
	var d0: float = pts[0].day
	var d1: float = maxf(pts[pts.size() - 1].day, d0 + 1.0)
	var X := func(d: float) -> float: return pl + (d - d0) / (d1 - d0) * (W - pl - pr)
	var Y := func(p: float) -> float: return pt + (1.0 - (p - mn) / (mx - mn if mx > mn else 1.0)) * (H - pt - pb)
	var ink := Color("#7a5e48")
	for i in 4:
		var p := mn + (mx - mn) * i / 3.0
		draw_line(Vector2(pl, Y.call(p)), Vector2(W - pr, Y.call(p)), Color("#e4d2ae"), 1.0)
		draw_string(f, Vector2(4, Y.call(p) + 4), J.to_fixed(p, 2), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
	for p in pts:
		if J.truthy(p.get("sold")):
			draw_rect(Rect2(X.call(p.day) - 5, H - pb - 14, 10, 14), Color(0.42, 0.66, 0.31, 0.25))
	var line := PackedVector2Array()
	for p in pts:
		if not p.get("forecast", false):
			line.append(Vector2(X.call(p.day), Y.call(p.price)))
	if line.size() >= 2:
		draw_polyline(line, Color("#a0602e"), 2.5, true)
	if forecast != null:
		draw_dashed_line(Vector2(X.call(float(today.day)), Y.call(float(today.price))), Vector2(X.call(float(forecast.day)), Y.call(float(forecast.price))), Color("#5b88b5"), 2.0, 5.0)
	for p in pts:
		var c := Color("#5b88b5") if p.get("forecast", false) else (Color("#c0573f") if p.get("today", false) else Color("#a0602e"))
		draw_circle(Vector2(X.call(p.day), Y.call(p.price)), 4.5 if (p.get("today", false) or p.get("forecast", false)) else 3.0, c)
	draw_string(f, Vector2(pl, H - 6), "dzień %s" % J.str(d0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
	var right := ("prognoza: dzień %s" % J.str(float(forecast.day))) if forecast != null else ("dziś: dzień %s" % J.str(float(today.day)))
	draw_string(f, Vector2(W - pr - 200, H - 6), right, HORIZONTAL_ALIGNMENT_RIGHT, 200, 11, ink)
