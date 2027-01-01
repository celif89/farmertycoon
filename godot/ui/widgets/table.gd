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
## Właśnie usuwamy wiersze (znikające pole tekstowe traci fokus – to nie gracz).
var dropping := false
var _cell: Callable
var _sig: Callable
var _headers: Array[Button] = []
var _rows := {} # id → {row, sig, cells}
var _order: Array = []
var _todo: Array = [] # wiersze czekające na zbudowanie (po kilka w klatce)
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
## sig.call(row) – „podpis” wiersza (wszystko, co w nim widać): wtedy przebudowują się tylko zmienione wiersze, po kilka w klatce.
## Nazwa wiersza to pole opts.key (domyślnie "id").
func set_rows(p_rows: Array, cell: Callable, sig: Callable = Callable()) -> void:
	rows = p_rows
	_cell = cell
	_sig = sig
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


func _header_text(c: Dictionary) -> String:
	return str(c.get("title", "")) + ((" ▾" if sort_desc else " ▴") if sort_col == c.id else "")


func _header(c: Dictionary) -> Button:
	var b := Button.new()
	b.text = _header_text(c)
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


func _wrap(content: Variant, c: Dictionary, first: bool) -> Control:
	var p := PanelContainer.new()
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


## Nagłówki zostają, zmienia się tylko strzałka sortowania. Wiersze: bez `sig` – wszystkie od nowa; z `sig` – tylko zmienione.
func _render() -> void:
	if columns.is_empty():
		return
	if _headers.is_empty():
		for i in columns.size():
			var b := _header(columns[i])
			_headers.append(b)
			(_left if i == 0 else _right).add_child(b)
	else:
		for i in columns.size():
			UIKit.set_text(_headers[i], _header_text(columns[i]))
	_order = []
	_todo = []
	var seen := {}
	var list := _sorted()
	for ri in list.size():
		var r: Variant = list[ri]
		var id: String = str(r[opts.get("key", "id")]) if _sig.is_valid() else str(ri)
		var s: String = var_to_str(_sig.call(r)) if _sig.is_valid() else ""
		seen[id] = true
		_order.append(id)
		if _sig.is_valid() and _rows.has(id) and _rows[id].sig == s and not _rows[id].cells.is_empty():
			_rows[id].row = r
			continue
		if not _rows.has(id):
			_rows[id] = {"cells": []}
		_rows[id].sig = s
		_rows[id].row = r
		_todo.append(id)
	for id in _rows.keys():
		if not seen.has(id):
			_drop(_rows[id].cells)
			_rows.erase(id)
	# miejsce na wszystkie wiersze od razu – okno nie skacze, gdy się dobudowują
	_left.custom_minimum_size.y = _row_h() * (list.size() + 1)
	if _sig.is_valid():
		_work()
	else:
		while not _todo.is_empty():
			_build_row(_todo.pop_front())
		_arrange()


func _work() -> void:
	while not _todo.is_empty() and UIKit.may_work():
		UIKit.work(_build_row.bind(_todo.pop_front()))
	_arrange()
	set_process(not _todo.is_empty())


func _process(_dt: float) -> void:
	_work()


func _build_row(id: String) -> void:
	var e: Dictionary = _rows[id]
	_drop(e.cells)
	e.cells = []
	for ci in columns.size():
		var c: Dictionary = columns[ci]
		var w := _wrap(_cell.call(e.row, c.id) if _cell.is_valid() else "", c, ci == 0)
		e.cells.append(w)
		(_left if ci == 0 else _right).add_child(w)
	e.even = false


func _drop(cells: Array) -> void:
	dropping = true
	for c in cells:
		(c as Node).get_parent().remove_child(c)
		(c as Node).queue_free()
	dropping = false


## Kolejność wierszy i paski co drugi wiersz.
func _arrange() -> void:
	var at := 0
	var n := columns.size() - 1
	for i in _order.size():
		var cells: Array = _rows[_order[i]].cells
		if cells.is_empty():
			continue # jeszcze niezbudowany
		at += 1
		var style := "TableRowAlt" if i % 2 == 1 and opts.get("zebra", true) else ""
		for ci in cells.size():
			var c: Control = cells[ci]
			var idx := at if ci == 0 else at * n + ci - 1
			if c.get_index() != idx:
				c.get_parent().move_child(c, idx)
			var v := style if style != "" else ("Sticky" if ci == 0 else "TableRow")
			if c.theme_type_variation != v:
				c.theme_type_variation = v
		if not _rows[_order[i]].even:
			_rows[_order[i]].even = true
			_even(cells)


## Nazwa i reszta wiersza są w osobnych siatkach – muszą mieć tę samą wysokość, inaczej się rozjeżdżają
## (liczone po nadaniu stylu, bo styl dodaje marginesy).
func _even(cells: Array) -> void:
	var h := 0.0
	for c: Control in cells:
		h = maxf(h, c.get_combined_minimum_size().y)
	for c: Control in cells:
		c.custom_minimum_size.y = h
