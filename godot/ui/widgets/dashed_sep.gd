extends Control
## Przerywana linia oddzielająca sekcje okna (border-bottom: 2px dashed #e4d2ae).

@export var color := Color("#e4d2ae")


func _init() -> void:
	custom_minimum_size = Vector2(10, 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var y := size.y / 2.0
	draw_dashed_line(Vector2(0, y), Vector2(size.x, y), color, 2.0, 6.0, true, true)
