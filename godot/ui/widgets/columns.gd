extends Container
## Kolumny jak CSS grid „repeat(auto-fit, minmax(320px, 1fr))”: dzieci w tylu kolumnach, ile się zmieści,
## każda kolumna ≥ min_column_width; na wąskim ekranie jedna kolumna. Wysokość wiersza = najwyższe dziecko w wierszu.
## Sekcje w kolumnach nie mają przerywanej linii pod spodem (wygląda lepiej obok siebie).

@export var min_column_width := 320.0
@export var h_gap := 18.0
@export var v_gap := 4.0

var _cols := 1


func _ready() -> void:
	resized.connect(_on_resized)


func _on_resized() -> void:
	var c := _columns_for(size.x)
	if c != _cols:
		_cols = c
		update_minimum_size()
	queue_sort()


func _columns_for(w: float) -> int:
	# kolumna nigdy nie węższa niż jej treść – inaczej ostatnia wystaje poza okno
	var need := min_column_width
	for c in _visible_children():
		need = maxf(need, (c as Control).get_combined_minimum_size().x)
	return maxi(1, int(floor((w + h_gap) / (need + h_gap))))


func _visible_children() -> Array:
	var out := []
	for c in get_children():
		if c is Control and (c as Control).visible and not (c as Control).top_level:
			out.append(c)
	return out


func _get_minimum_size() -> Vector2:
	var kids := _visible_children()
	var cols := mini(_cols, maxi(1, kids.size()))
	var h := 0.0
	var w := 0.0
	var i := 0
	while i < kids.size():
		var row_h := 0.0
		for k in cols:
			if i + k >= kids.size():
				break
			var m: Vector2 = (kids[i + k] as Control).get_combined_minimum_size()
			row_h = maxf(row_h, m.y)
			w = maxf(w, m.x)
		h += row_h + (v_gap if i > 0 else 0.0)
		i += cols
	return Vector2(w, h)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		var kids := _visible_children()
		_cols = _columns_for(size.x)
		var cols := mini(_cols, maxi(1, kids.size()))
		var cw := (size.x - h_gap * (cols - 1)) / float(cols)
		var y := 0.0
		var i := 0
		while i < kids.size():
			var row_h := 0.0
			for k in cols:
				if i + k < kids.size():
					row_h = maxf(row_h, (kids[i + k] as Control).get_combined_minimum_size().y)
			for k in cols:
				if i + k < kids.size():
					var c: Control = kids[i + k]
					fit_child_in_rect(c, Rect2(k * (cw + h_gap), y, cw, row_h))
					# w kolumnach bez przerywanej linii pod sekcją (gdy jest więcej niż jedna kolumna)
					var sep: Node = c.get_node_or_null("Sep")
					if sep != null:
						(sep as CanvasItem).modulate.a = 0.0 if cols > 1 else 1.0
			y += row_h + v_gap
			i += cols
		if absf(get_combined_minimum_size().y - y + v_gap) > 1.0:
			update_minimum_size()
