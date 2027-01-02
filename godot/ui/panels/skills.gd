extends UIPanel
## Drzewko umiejętności gospodarza (klawisz K; skills.js): gałęzie z skills.json, węzły na siatce 3 kolumn
## połączone liniami (zielone od wykupionego węzła), wymagania i koszt w punktach. Kliknięcie = learnSkill.

const Why := preload("res://ui/why.gd")
const W := preload("res://ui/panels/p4_widgets.gd")

var points: Label
var trees: Array = []


func title() -> String:
	return "🌳 Drzewko umiejętności"


func kind() -> String:
	return "skills"


func wide() -> bool:
	return true


func build(b: VBoxContainer) -> void:
	var head := W.framed(b, Color("#fff6dc"), UITheme.GOLD, 12, 2, Vector4(12, 6, 12, 6))
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", 8)
	head.add_child(hr)
	hr.add_child(UIKit.label("⭐ Punkty umiejętności do wydania:"))
	points = UIKit.label("0", "Bold")
	points.add_theme_font_size_override("font_size", 18)
	points.add_theme_color_override("font_color", UITheme.WOOD_DARK)
	hr.add_child(points)
	var n := UIKit.para("(1 punkt za każdy poziom gospodarza)", "Note")
	hr.add_child(n)
	var cols := UIKit.columns(b, 290.0)
	(cols as Container).set("v_gap", 12.0)
	for br in data.skills.branches:
		var defs: Array = data.skills.nodes.filter(func(x: Dictionary) -> bool: return x.branch == br.id)
		var col := Color(br.color)
		var card := W.framed(cols, Color("#fbf4e4"), col, 14, 0, Vector4(8, 6, 8, 8))
		var sb := card.get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_width_top = 6
		sb.border_color = col
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		card.add_child(v)
		var h := UIKit.label("%s %s" % [br.icon, br.name], "Heading")
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_theme_color_override("font_color", col.darkened(0.25))
		v.add_child(h)
		var tree := SkillTree.new()
		tree.setup(defs, func(id: String) -> void: _learn(id))
		v.add_child(tree)
		trees.append(tree)
	note(b, "Najedź na umiejętność (albo przytrzymaj palec), aby zobaczyć opis. Złota ramka = możesz ją wykupić teraz.")


func _learn(id: String) -> void:
	var r := dispatch({"type": "learnSkill", "skillId": id})
	if r.get("ok", false):
		var def: Variant = Progression.skill_node(data, id)
		if def != null:
			toast("⭐ Nowa umiejętność: %s" % def.name, "good")


func refresh() -> void:
	var farm := player
	if farm.is_empty():
		return
	UIKit.set_text(points, J.str(farm.get("skillPoints", 0.0)))
	for t in trees:
		(t as SkillTree).update_state(data, farm)


## Siatka węzłów jednej gałęzi z liniami wymagań (odpowiednik .skill-grid + SVG z liniami).
## W rzędzie nigdy nie ma sąsiadów z kolumn 0 i 1 (albo 1 i 2), więc kafelek zajmuje pół szerokości, a nie jedną trzecią.
## Wysokość rzędu wynika z najdłuższego tekstu – napisy zawsze mieszczą się w kafelku.
class SkillTree extends Control:
	const MIN_ROW_H := 84.0
	const GAP_X := 4.0 # odstęp kafelka od brzegu komórki
	const GAP_Y := 9.0
	const PAD := 9.0 # od brzegu kafelka do napisu (z ramką)
	var defs: Array = []
	var buttons := {}
	var owned := {}
	var states := {}
	var rows := 1
	var share := 0.5 # jaką część szerokości zajmuje komórka
	var row_y: Array[float] = [] # góra każdego rzędu + koniec ostatniego
	var _on_learn: Callable

	func setup(p_defs: Array, on_learn: Callable) -> void:
		defs = p_defs
		_on_learn = on_learn
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_PASS
		rows = 1
		for n in defs:
			rows = maxi(rows, int(n.row) + 1)
		for a in defs:
			for b in defs:
				if a.row == b.row and absf(float(a.col) - float(b.col)) == 1.0:
					share = 1.0 / 3.0
		for r in rows + 1:
			row_y.append(r * MIN_ROW_H)
		custom_minimum_size = Vector2(220, rows * MIN_ROW_H)
		for n in defs:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = "%s\n%s%s" % [n.name, n.desc, ("\nKoszt: %s pkt" % J.str(n.cost)) if float(n.get("cost", 1.0)) != 1.0 else ""]
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var id: String = n.id
			b.pressed.connect(func() -> void: _on_learn.call(id))
			var v := VBoxContainer.new()
			v.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.alignment = BoxContainer.ALIGNMENT_CENTER
			v.add_theme_constant_override("separation", 2)
			v.set_anchors_preset(Control.PRESET_FULL_RECT)
			v.offset_left = PAD
			v.offset_right = -PAD
			v.offset_top = PAD
			v.offset_bottom = -PAD
			b.add_child(v)
			var nm := UIKit.para(n.name, "Bold")
			nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nm.add_theme_font_size_override("font_size", 13)
			nm.custom_minimum_size.x = 0
			nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(nm)
			var ds := UIKit.para(n.desc, "Note")
			ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ds.add_theme_font_size_override("font_size", 11)
			ds.custom_minimum_size.x = 0
			ds.add_theme_constant_override("line_spacing", -1)
			ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(ds)
			add_child(b)
			buttons[id] = b
			_style(b, "locked")

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED or what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_READY:
			_layout()

	func _cell(n: Dictionary) -> Rect2:
		var cw := size.x * share
		var x := float(n.col) * (size.x - cw) / 2.0
		var r := int(n.row)
		return Rect2(x, row_y[r], cw, row_y[r + 1] - row_y[r])

	## Wysokość napisu zawiniętego do podanej szerokości.
	func _text_h(l: Label, w: float) -> float:
		var font := l.get_theme_font("font")
		var fs := l.get_theme_font_size("font_size")
		var lines := maxf(1.0, roundf(font.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, w, fs).y / font.get_height(fs)))
		return lines * (font.get_height(fs) + maxf(0.0, l.get_theme_constant("line_spacing")))

	func _measure() -> void:
		var w := size.x * share - (GAP_X + PAD) * 2.0
		if w < 20.0 or not is_inside_tree():
			return
		var hs: Array[float] = []
		hs.resize(rows)
		hs.fill(MIN_ROW_H)
		for n in defs:
			var h := 6.0 + (GAP_Y + PAD) * 2.0
			for l in (buttons[n.id] as Button).get_child(0).get_children():
				h += _text_h(l, w)
			hs[int(n.row)] = maxf(hs[int(n.row)], ceilf(h))
		row_y = [0.0]
		for h in hs:
			row_y.append(row_y[-1] + h)
		custom_minimum_size.y = row_y[-1]

	func _layout() -> void:
		_measure()
		for n in defs:
			var b: Button = buttons[n.id]
			var r := _cell(n).grow_individual(-GAP_X, -GAP_Y, -GAP_X, -GAP_Y)
			b.position = r.position
			b.size = r.size
		queue_redraw()

	func _draw() -> void:
		for n in defs:
			for req in n.requires:
				var p: Variant = null
				for x in defs:
					if x.id == req:
						p = x
				if p == null:
					continue
				var a := _cell(p).get_center()
				var c := _cell(n).get_center()
				var on: bool = owned.get(req, false)
				var col := UITheme.GREEN if on else Color("#d8c39c")
				draw_line(a, c, col, 5.0, true)
				draw_circle(a, 2.5, col)
				draw_circle(c, 2.5, col)

	## Stany węzłów (owned / available / waiting / locked) i kolory linii.
	func update_state(data: Dictionary, farm: Dictionary) -> void:
		var skills: Array = farm.get("skills", [])
		var lines_changed := false
		for n in defs:
			var id: String = n.id
			var own := skills.has(id)
			if owned.get(id, false) != own:
				owned[id] = own
				lines_changed = true
			var can: Dictionary = Progression.can_learn_skill(data, farm, id)
			var req_ok := true
			for r in n.requires:
				if not skills.has(r):
					req_ok = false
			var st := "owned" if own else "available" if can.get("ok", false) else "waiting" if req_ok else "locked"
			var b: Button = buttons[id]
			UIKit.gate(b, [] if can.get("ok", false) else ["✔ Ta umiejętność już działa." if own else Why.skill_text.bind(id)])
			if states.get(id, "") != st:
				states[id] = st
				_style(b, st)
		if lines_changed:
			queue_redraw()

	func _style(b: Button, st: String) -> void:
		var bg := Color("#fffaf0") if st == "waiting" else Color("#f5eedf")
		var edge := Color("#e4d2ae") if st == "waiting" else Color("#e8dcc4")
		match st:
			"owned":
				bg = Color("#dff0d0")
				edge = UITheme.GREEN
			"available":
				bg = Color("#fff3c8")
				edge = UITheme.GOLD
		var n := UITheme.box(bg, 12, 3, edge, Vector4(4, 4, 4, 4))
		if st == "available":
			UITheme._shadow(n, 8, Vector2.ZERO, Color(UITheme.GOLD, 0.55))
		var h := n.duplicate() as StyleBoxFlat
		h.bg_color = bg.lightened(0.3)
		var p := n.duplicate() as StyleBoxFlat
		p.bg_color = bg.darkened(0.05)
		for k in ["normal", "disabled", "focus"]:
			b.add_theme_stylebox_override(k, n)
		b.add_theme_stylebox_override("hover", h if st == "available" else n)
		b.add_theme_stylebox_override("pressed", p)
		b.add_theme_stylebox_override("hover_pressed", p)
		# tło zostaje kryjące (linie nie prześwitują), przygasza się tylko treść węzła
		var content: Control = b.get_child(0)
		content.modulate = Color(1, 1, 1, 1.0 if st in ["owned", "available"] else 0.8 if st == "waiting" else 0.5)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if st == "available" else Control.CURSOR_ARROW
		if st == "available":
			W.glow(b)
		else:
			W.stop_glow(b)
