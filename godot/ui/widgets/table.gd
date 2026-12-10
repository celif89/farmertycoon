extends VBoxContainer
## Tabela (np. tabela handlu, statystyki): przyklejona pierwsza kolumna, przewijanie w poziomie na wąskim ekranie,
## sortowanie po kliknięciu nagłówka, wiersze w paski.
##   var t := UIKit.table([{"id": "name", "title": "Towar", "width": 150}, {"id": "price", "title": "Cena", "width": 80, "align": "right",
##       "sort": func(r): return r.price}], {"row_height": 30})
##   t.set_rows(rows, func(row, col_id): return UIKit.zl(row.price) if col_id == "price" else row.name)  # tekst albo Control

signal row_pressed(row: Variant)

var columns: Array = []
var opts: Dictionary = {}
var rows: Array = []
var sort_col := ""
var sort_desc := false
var _cell: Callable
var _left: GridContainer
var _right: GridContainer
var _scroll: ScrollContainer


func setup(p_columns: Array, p_opts: Dictionary = {}) -> void:
	columns = p_columns
	opts = p_opts
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(h)
	_left = GridContainer.new()
	_left.columns = 1
	_left.add_theme_constant_override("h_separation", 0)
	_left.add_theme_constant_override("v_separation", 0)
	h.add_child(_left)
	_scroll = ScrollContainer.new()
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_scroll)
	_right = GridContainer.new()
	_right.columns = maxi(1, columns.size() - 1)
	_right.add_theme_constant_override("h_separation", 0)
	_right.add_theme_constant_override("v_separation", 0)
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_right)


func _row_h() -> float:
	var touch: bool = UIRoot.instance != null and UIRoot.instance.touch
	return float(opts.get("row_height", 40.0 if touch else 28.0))


## Wiersze i funkcja komórki: cell.call(row, col_id) → String albo Control.
func set_rows(p_rows: Array, cell: Callable) -> void:
	rows = p_rows
	_cell = cell
	_render()


func _sorted() -> Array:
	if sort_col == "":
		return rows
	var col: Dictionary = {}
	for c in columns:
		if c.id == sort_col:
			col = c
	var key: Callable = col.get("sort", Callable())
	var out := rows.duplicate()
	var getk := func(r: Variant) -> Variant: return key.call(r) if key.is_valid() else (r.get(sort_col) if r is Dictionary else null)
	var desc := sort_desc
	var cmp := func(a: Variant, b: Variant) -> bool:
		var ka: Variant = getk.call(a)
		var kb: Variant = getk.call(b)
		if typeof(ka) != typeof(kb):
			return str(ka) < str(kb)
		return (ka > kb) if desc else (ka < kb)
	out.sort_custom(cmp)
	return out


func _header(c: Dictionary, idx: int) -> Control:
	var b := Button.new()
	var arrow := ""
	if sort_col == c.id:
		arrow = " ▾" if sort_desc else " ▴"
	b.text = str(c.get("title", "")) + arrow
	b.theme_type_variation = "Tab"
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT if c.get("align", "") == "right" else HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(float(c.get("width", 80.0)), _row_h())
	b.clip_text = true
	if c.get("sortable", true):
		b.pressed.connect(_on_header.bind(c))
	else:
		b.disabled = true
	return b


func _on_header(c: Dictionary) -> void:
	if sort_col == c.id:
		sort_desc = not sort_desc
	else:
		sort_col = c.id
		sort_desc = c.get("desc_first", false)
	_render()


func _wrap(content: Variant, c: Dictionary, alt: bool, first: bool) -> Control:
	var p := PanelContainer.new()
	p.theme_type_variation = "TableRowAlt" if alt else ("Sticky" if first else "TableRow")
	if first and alt:
		p.theme_type_variation = "TableRowAlt"
	p.custom_minimum_size = Vector2(float(c.get("width", 80.0)), _row_h())
	p.clip_contents = true
	var node: Control
	if content is Control:
		node = content
	else:
		var l := Label.new()
		l.text = str(content) if content != null else ""
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if c.get("align", "") == "right":
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if first:
			l.theme_type_variation = "Bold"
		node = l
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(node)
	return p


func _render() -> void:
	UIKit.clear(_left)
	UIKit.clear(_right)
	if columns.is_empty():
		return
	_left.add_child(_header(columns[0], 0))
	for i in range(1, columns.size()):
		_right.add_child(_header(columns[i], i))
	var list := _sorted()
	for ri in list.size():
		var r: Variant = list[ri]
		var alt: bool = ri % 2 == 1 and opts.get("zebra", true)
		for ci in columns.size():
			var c: Dictionary = columns[ci]
			var content: Variant = _cell.call(r, c.id) if _cell.is_valid() else ""
			var w := _wrap(content, c, alt, ci == 0)
			if ci == 0:
				_left.add_child(w)
			else:
				_right.add_child(w)
