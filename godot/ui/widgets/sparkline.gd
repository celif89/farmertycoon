extends Control
## Miniwykres (sparkline z charts.js): linia cen, ostatni punkt zaznaczony.

var values: Array = []
var color := Color("#a0602e")


func _init() -> void:
	custom_minimum_size = Vector2(64, 18)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_values(v: Array, c: Color = Color("#a0602e")) -> void:
	values = v.filter(func(x: Variant) -> bool: return (x is float or x is int) and is_finite(float(x)))
	color = c
	queue_redraw()


func _draw() -> void:
	if values.size() < 2:
		return
	var mn: float = values.min()
	var mx: float = values.max()
	var w := size.x
	var h := size.y
	var pts := PackedVector2Array()
	for i in values.size():
		var x := 1.0 + float(i) / float(values.size() - 1) * (w - 4.0)
		var y := h - 2.0 - (float(values[i]) - mn) / (mx - mn if mx > mn else 1.0) * (h - 4.0)
		pts.append(Vector2(x, y))
	draw_polyline(pts, color, 1.6, true)
	draw_circle(pts[pts.size() - 1], 2.4, Color("#c0573f"))
