extends UIPanel
## Rozwój gospodarstwa (klawisz R albo 🌳 na pasku; development.js): gałęzie ze szczeblami.
## Każdy poziom gospodarza daje punkt rozwoju; szczebel kosztuje punkt + złotówki i odblokowuje funkcje.
## args: {branch} – gałąź do wyróżnienia (np. z okna awansu albo kłódki „🔒 w Rozwoju: …”).

const W := preload("res://ui/panels/p4_widgets.gd")

var points: Label
var cash: Label
var cards: Array = []


func title() -> String:
	return "🌳 Rozwój gospodarstwa"


func kind() -> String:
	return "development"


func wide() -> bool:
	return true


## Opis warunku szczebla po polsku (np. „łąka albo 10 kostek siana”).
static func requirement_text(d: Dictionary, req: Dictionary) -> String:
	if req.get("rung") != null:
		for br in d.development.branches:
			for r in br.rungs:
				if r.id == req.rung:
					return "%s %s: %s" % [br.icon, br.name, r.name]
		return str(req.rung)
	if req.get("anyOf") != null:
		var parts: Array = []
		for q in req.anyOf:
			parts.append(requirement_text(d, q))
		return " albo ".join(parts)
	if req.get("item") != null:
		var it: Variant = d.items.get(req.item)
		return "%s × %s w magazynie" % [J.str(J.nz(req.get("qty"), 1.0)), it.name if it != null else str(req.item)]
	return ""


func build(b: VBoxContainer) -> void:
	var head := W.framed(b, Color("#fff6dc"), UITheme.GOLD, 12, 2, Vector4(12, 6, 12, 6))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	head.add_child(hv)
	var hr := HFlowContainer.new()
	hr.add_theme_constant_override("h_separation", 6)
	hv.add_child(hr)
	hr.add_child(UIKit.label("🌳 Punkty rozwoju:"))
	points = UIKit.label("0", "Bold")
	points.add_theme_font_size_override("font_size", 18)
	points.add_theme_color_override("font_color", UITheme.WOOD_DARK)
	hr.add_child(points)
	hr.add_child(UIKit.label("·  💰 gotówka:"))
	cash = UIKit.label("", "Bold")
	hr.add_child(cash)
	UIKit.note(hv, "Każdy nowy poziom gospodarza daje 1 punkt. Gałęzie rozwijasz w dowolnej kolejności, szczeble w gałęzi – po kolei.")
	var focus: Variant = args.get("branch")
	var cols := UIKit.columns(b, 146.0)
	cols.set("h_gap", 10.0)
	cols.set("v_gap", 12.0)
	for br in data.development.branches:
		var color := Color(br.color)
		var col := W.framed(cols, Color("#fbf4e4"), color, 14, 0, Vector4(6, 6, 6, 8))
		var sb := col.get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_width_top = 6
		sb.border_color = color
		if br.id == focus:
			sb.border_width_left = 3
			sb.border_width_right = 3
			sb.border_width_bottom = 3
			UITheme._shadow(sb, 10, Vector2.ZERO, Color(color, 0.55))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		col.add_child(v)
		var h := UIKit.para("%s %s" % [br.icon, br.name], "Heading")
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_theme_color_override("font_color", color.darkened(0.3))
		v.add_child(h)
		v.add_child(UIKit.spacer(4))
		var rungs: Array = br.rungs
		for i in rungs.size():
			var r: Dictionary = rungs[i]
			var link: ColorRect = null
			if i > 0:
				link = ColorRect.new()
				link.custom_minimum_size = Vector2(4, 10)
				link.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				link.color = Color("#d8c39c")
				link.mouse_filter = Control.MOUSE_FILTER_IGNORE
				v.add_child(link)
			var card := _rung_card(v, br, r, i, color, link)
			card.prev = rungs[i - 1].id if i > 0 else ""
			cards.append(card)
	var row := buttons(b)
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_child(button("⭐ Umiejętności gospodarza (K)", func() -> void: ui.open_panel("skills")))


func _rung_card(parent: VBoxContainer, br: Dictionary, r: Dictionary, i: int, color: Color, link: ColorRect) -> Dictionary:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	card.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	var step := PanelContainer.new()
	var ssb := UITheme.box(color, 11, 0, Color.TRANSPARENT, Vector4(0, 0, 0, 0))
	step.add_theme_stylebox_override("panel", ssb)
	step.custom_minimum_size = Vector2(22, 22)
	step.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var sl := UIKit.label(str(i + 1), "Bold")
	sl.add_theme_color_override("font_color", Color("#fffaf0"))
	sl.add_theme_font_size_override("font_size", 12)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	step.add_child(sl)
	head.add_child(step)
	var nm := UIKit.para(r.name, "Bold")
	nm.add_theme_font_size_override("font_size", 13)
	nm.custom_minimum_size.x = 74 # najdłuższe słowo („nasadzenia”); siedem gałęzi ma się zmieścić obok siebie
	head.add_child(nm)
	var st := UIKit.label("", "Bold")
	st.add_theme_color_override("font_color", UITheme.GREEN_DARK)
	st.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(st)
	var desc := UIKit.para(r.desc, "Note")
	desc.add_theme_font_size_override("font_size", 12)
	v.add_child(desc)
	var reqs: Array = []
	for q in J.nz(r.get("requires"), []):
		reqs.append(requirement_text(data, q))
	if not reqs.is_empty():
		var rq := UIKit.para("Warunek: " + "; ".join(reqs), "Note")
		rq.add_theme_font_override("font", UITheme.font("bold"))
		rq.add_theme_font_size_override("font_size", 11)
		v.add_child(rq)
	var un := UIKit.para("🔓 " + ", ".join(Progression.rung_unlock_names(data, r.id)), "Note")
	un.add_theme_font_size_override("font_size", 11)
	v.add_child(un)
	var rid: String = r.id
	var buy := button("", func() -> void: _buy(br, rid), "small")
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.clip_text = true
	buy.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(buy)
	return {"r": r, "card": card, "buy": buy, "state": st, "link": link, "cls": "", "prev": ""}


func _buy(br: Dictionary, rung_id: String) -> void:
	var res := dispatch({"type": "buyRung", "rungId": rung_id})
	if res.get("ok", false):
		var r: Variant = Progression.rung_def(data, rung_id)
		toast("%s %s – odblokowane: %s" % [br.icon, r.name if r != null else rung_id, ", ".join(Progression.rung_unlock_names(data, rung_id))], "good", 4000)


func _style(c: Dictionary, cls: String) -> void:
	var bg := Color("#f6ecd6")
	var edge := Color("#d8c39c")
	match cls:
		"owned":
			bg = Color("#dff0d0")
			edge = UITheme.GREEN
		"available":
			bg = Color("#fff3c8")
			edge = UITheme.GOLD
	var sb := UITheme.box(bg, 12, 3, edge, Vector4(7, 6, 7, 7))
	if cls == "available":
		UITheme._shadow(sb, 8, Vector2.ZERO, Color(UITheme.GOLD, 0.5))
	var card: PanelContainer = c.card
	card.add_theme_stylebox_override("panel", sb)
	card.modulate = Color(1, 1, 1, 0.5) if cls == "locked" else Color.WHITE
	if cls == "available":
		W.glow(card)
	else:
		W.stop_glow(card)


func refresh() -> void:
	var farm := player
	if farm.is_empty():
		return
	var dev: Dictionary = farm.get("development", {})
	UIKit.set_text(points, J.str(J.nz(dev.get("points"), 0.0)))
	UIKit.set_text(cash, UITexts.zl(farm.cash))
	var owned_list: Array = dev.get("owned", [])
	for c in cards:
		var r: Dictionary = c.r
		var owned := owned_list.has(r.id)
		var can := Progression.can_buy_rung(data, farm, r.id)
		var waiting: bool = not owned and not can.get("ok", false) and can.get("reason") in ["noDevPoints", "notEnoughCash", "rungRequires"]
		var cls := "owned" if owned else "available" if can.get("ok", false) else "waiting" if waiting else "locked"
		if c.cls != cls:
			c.cls = cls
			_style(c, cls)
		UIKit.set_text(c.state, "✔" if owned else "")
		var buy: Button = c.buy
		UIKit.set_visible(buy, not owned)
		buy.disabled = not can.get("ok", false)
		var cost := "Rozwiń: 1 pkt%s" % ((" + " + UITexts.zl(r.cash)) if J.truthy(r.get("cash")) else "")
		UIKit.set_text(buy, cost if can.get("ok", false) or waiting else "🔒 najpierw poprzedni szczebel")
		buy.tooltip_text = "" if can.get("ok", false) else UITexts.error_text(can.get("reason"))
		buy.theme_type_variation = UIKit.btn_variation("primary small" if can.get("ok", false) else "small")
		if c.link != null:
			(c.link as ColorRect).color = UITheme.GREEN if owned_list.has(c.prev) else Color("#d8c39c")
