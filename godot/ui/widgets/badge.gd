extends Control
## Złota „moneta” z liczbą (awans – .levelup-badge): wyskakuje z lekkim podskokiem.

@export var text := "1"
@export var diameter := 90.0


func _ready() -> void:
	custom_minimum_size = Vector2(diameter, diameter + 8.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	scale = Vector2(0.4, 0.4)
	var go := func() -> void:
		pivot_offset = size / 2.0
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	go.call_deferred()


func _draw() -> void:
	var c := Vector2(size.x / 2.0, diameter / 2.0 + 4.0)
	var r := diameter / 2.0
	draw_circle(c + Vector2(0, 4), r, Color(0.3, 0.18, 0.08, 0.25))
	draw_circle(c, r, Color("#b8860b"))
	draw_circle(c, r - 5.0, Color("#f2c94c"))
	draw_circle(c + Vector2(-r * 0.25, -r * 0.3), r * 0.38, Color("#fff3b0", 0.55))
	var f := UITheme.font("black")
	var fs := int(diameter * 0.46)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	draw_string(f, c + Vector2(-w.x / 2.0, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#7a4a10"))
