extends UIPanel
## Okno 🏆 Gospodarz Roku (etap 7.3, tylko Godot): tabela plebiscytu, moje kategorie z podpowiedziami, poprzednie przeglądy,
## a w drugiej zakładce drogi do potęgi. Logika: sim/league.gd i sim/glory.gd, liczby: potega.json.
## args: {tab: "table" | "roads"}

const C := preload("res://ui/panels/p2_common.gd")
const League := preload("res://sim/league.gd")
const Glory := preload("res://sim/glory.gd")
const MEDALS := ["🥇", "🥈", "🥉"]

var tabs: VBoxContainer
var head: Label
var join_row: Control
var table: Control
var cats := {} # kategoria → {meter, value, text, card}
var hist_box: VBoxContainer
var road_rows := {} # krok → {icon, text, value, meter}
var road_heads := {}


func title() -> String:
	return "🏆 Gospodarz Roku"


func width() -> float:
	return 780.0


func build(b: VBoxContainer) -> void:
	_sigs.clear()
	cats.clear()
	road_rows.clear()
	road_heads.clear()
	tabs = null
	if League.of(player) == null:
		note(b, "Gmina jeszcze nie ogłosiła plebiscytu. Więcej dowiesz się z zeszytu dziadka.")
		return
	var t1 := VBoxContainer.new()
	t1.add_theme_constant_override("separation", 6)
	var t2 := VBoxContainer.new()
	t2.add_theme_constant_override("separation", 6)
	_build_table(t1)
	_build_roads(t2)
	tabs = UIKit.tabs([{"id": "table", "label": "🏆 Plebiscyt", "body": t1}, {"id": "roads", "label": "🛤️ Drogi do potęgi", "body": t2}], Callable(), str(args.get("tab", "")))
	b.add_child(tabs)


func _build_table(b: VBoxContainer) -> void:
	var P: Dictionary = data.potega.league
	head = UIKit.para("", "Bold")
	b.add_child(head)
	join_row = UIKit.boxed(b, "ChipGold")
	var jv := VBoxContainer.new()
	join_row.add_child(jv)
	jv.add_child(UIKit.para("Komisja odwiedza tylko zgłoszone gospodarstwa. Udział nic nie kosztuje, a za słaby wynik nie ma żadnej kary."))
	buttons(jv).add_child(action("📝 Zgłaszam gospodarstwo", {"type": "joinLeague"}, "primary", _after))
	var touch: bool = ui != null and ui.get("touch") == true
	var cols: Array = [{"id": "name", "title": "Gospodarz", "width": 210.0, "sortable": false}, {"id": "total", "title": "Razem", "width": 62.0, "align": "right", "sortable": false}]
	for c in P.cats:
		cols.append({"id": c.id, "title": c.icon, "width": 56.0, "align": "right", "sortable": false})
	cols.append({"id": "where", "title": "Skąd", "width": 130.0, "sortable": false})
	var s := section("📋 Tabela na dziś", b)
	table = UIKit.table(cols, {"row_height": 42.0 if touch else 32.0})
	s.add_child(table)
	note(s, "%s. Razem do zdobycia 100 punktów." % ", ".join(P.cats.map(func(c: Dictionary) -> String: return "%s %s (do %s)" % [c.icon, str(c.name).to_lower(), J.str(c.max)])))
	var m := section("🔎 Twoje punkty", b)
	var grid := UIKit.columns(m, 300.0)
	for c in P.cats:
		var card := UIKit.boxed(grid, "Inset")
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 3)
		card.add_child(box)
		var r := UIKit.row(box)
		var nm := UIKit.para("%s %s" % [c.icon, c.name], "Bold")
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(nm)
		var val := UIKit.label("", "Bold")
		r.add_child(val)
		var me := UIKit.meter(0.0, "MeterGreen", 10.0)
		box.add_child(me)
		var text := UIKit.para("", "Note")
		box.add_child(text)
		cats[c.id] = {"meter": me, "value": val, "text": text}
	var two := UIKit.columns(b, 300.0)
	var ps := section("🎁 Nagrody", two)
	for i in P.prizes.size():
		kv(ps, "%s %d. miejsce" % [MEDALS[i], i + 1], "%s, reputacja +%s" % [UITexts.zl(P.prizes[i].cash), J.str(P.prizes[i].rep)])
	note(ps, "Po zimie komisja sumuje przeglądy z całego roku. Najlepszy dostaje tytuł Gospodarza Roku i %s, a wsie już zawsze płacą mu więcej." % UITexts.zl(P.year.cash))
	hist_box = section("🗂️ Poprzednie przeglądy", two)


func _build_roads(b: VBoxContainer) -> void:
	note(b, "Cztery drogi, na każdej cztery kroki. Przejdź całą, a wygrywasz. Kroki zaliczają się same, w dowolnej kolejności, i zostają na zawsze. Nie ma terminu, a po zwycięstwie gra toczy się dalej.")
	var grid := UIKit.columns(b, 330.0)
	for r in data.potega.glory.roads:
		var card := UIKit.boxed(grid, "Inset")
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		card.add_child(box)
		var h := UIKit.para("%s %s" % [r.icon, r.name], "Bold")
		h.add_theme_font_size_override("font_size", 16)
		box.add_child(h)
		box.add_child(UIKit.para(r.desc, "Note"))
		road_heads[r.id] = h
		for s in r.steps:
			var line := UIKit.row(box)
			var ic := UIKit.label("⬜")
			ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			line.add_child(ic)
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", 1)
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(v)
			v.add_child(UIKit.para(s.text))
			var m := UIKit.meter(0.0, "", 8.0)
			v.add_child(m)
			var val := UIKit.para("", "Note")
			v.add_child(val)
			road_rows[s.id] = {"icon": ic, "meter": m, "value": val}


# ---------- odświeżanie ----------

func _after(_r: Dictionary) -> void:
	refresh()


func _value_text(id: String, v: Dictionary) -> String:
	match id:
		"wealth":
			return "Masz %s." % UITexts.zl(v.wealth)
		"trust":
			return "Średnio %d na 100." % floori(float(v.get("trust", 0.0)))
		"made":
			return "Ostatnio %s szt." % J.str(v.get("made", 0.0))
		"variety":
			return "Masz %s z 9." % J.str(v.variety)
		"order":
			return "Czysto w %d%%." % roundi(float(v.order) * 100.0)
		"rep":
			return "Masz %d na 100." % roundi(float(v.rep))
	return ""


static func place_text(n: float, of_all: int) -> String:
	return "%s%d. miejsce na %d" % [MEDALS[int(n) - 1] + " " if n >= 1.0 and n <= 3.0 else "", int(n), of_all]


func refresh() -> void:
	var farm := player
	var L: Variant = League.of(farm)
	if tabs == null:
		if L != null:
			rebuild()
		return
	var rows := League.table(state, data, farm)
	var me := League.my_row(rows)
	var left := League.days_left(state, data)
	UIKit.set_text(head, "%s, %s na 100 punktów. %s" % [place_text(me.place, rows.size()), UITexts.dec(me.total),
		"Komisja przyjedzie %s o %s:00." % [UITexts.due_text(left), J.str(data.potega.league.hour)] if J.truthy(L.joined) else "Na razie nieoficjalnie."])
	UIKit.set_visible(join_row, not J.truthy(L.joined))
	if changed("table", rows.map(func(r: Dictionary) -> Array: return [r.id, r.pts])):
		table.call("set_rows", rows, _cell, func(r: Dictionary) -> Array: return [r.place, r.pts, r.total])
	var v := League.values(state, data, farm)
	var weak: String = League.weakest(data, me.pts).id
	for c in data.potega.league.cats:
		var r: Dictionary = cats[c.id]
		UIKit.set_text(r.value, "%s z %s" % [UITexts.dec(me.pts[c.id]), J.str(c.max)])
		UIKit.set_meter(r.meter, float(me.pts[c.id]) / float(c.max), "MeterLow" if c.id == weak and float(me.pts[c.id]) < float(c.max) else "MeterGreen")
		UIKit.set_text(r.text, "%s %s%s" % [_value_text(c.id, v), c.hint, " 👈 Tu brakuje najwięcej punktów." if c.id == weak and float(me.pts[c.id]) < float(c.max) else ""])
	if changed("hist", [L.history.size(), L.titles]):
		UIKit.clear(hist_box)
		if L.history.is_empty():
			hist_box.add_child(UIKit.para("Jeszcze żadnego. Ciasto czeka w zamrażarce sołtysa.", "Small"))
		for y in L.titles:
			hist_box.add_child(UIKit.para("👑 Gospodarz Roku, rok %s" % J.str(y), "Bold"))
		for i in range(L.history.size() - 1, -1, -1):
			var h: Dictionary = L.history[i]
			var sd: Dictionary = J.find(data.balance.time.seasons, func(x: Dictionary) -> bool: return x.id == h.season)
			kv(hist_box, "%s %s, rok %s" % [sd.icon, sd.name, J.str(h.year)], "%s%d. miejsce, %s pkt" % [MEDALS[int(h.place) - 1] + " " if h.place <= 3.0 else "", int(h.place), UITexts.dec(h.total)])
	_refresh_roads(farm)


func _refresh_roads(farm: Dictionary) -> void:
	if Glory.of(farm) == null:
		return
	for r in Glory.progress(state, data, farm):
		UIKit.set_text(road_heads[r.def.id], "%s %s · %s" % [r.def.icon, r.def.name, "🏆 zwycięstwo!" if r.won else "%d z %d" % [r.done, r.steps.size()]])
		for s in r.steps:
			var w: Dictionary = road_rows[s.def.id]
			var goal := float(s.def.goal)
			UIKit.set_text(w.icon, "✅" if s.done else "⬜")
			UIKit.set_visible(w.meter, not s.done)
			UIKit.set_visible(w.value, not s.done)
			UIKit.set_meter(w.meter, float(s.value) / goal, "")
			var money: bool = ["wealth", "sold"].has(s.def.metric)
			UIKit.set_text(w.value, "%s z %s" % [UITexts.zl(s.value) if money else J.str(floorf(float(s.value))), UITexts.zl(goal) if money else J.str(goal)])


func _cell(r: Dictionary, col: String) -> Variant:
	if col == "name":
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		var medal := UIKit.label(MEDALS[int(r.place) - 1] if r.place <= 3.0 else "%d." % int(r.place), "Bold")
		medal.custom_minimum_size.x = 26
		medal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_child(medal)
		var n := UIKit.label("%s %s" % [r.icon, "Ty" if r.me else r.name], "Bold")
		if r.me:
			n.add_theme_color_override("font_color", UITheme.GREEN_DARK)
		n.clip_text = true
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if str(r.desc) != "":
			n.tooltip_text = r.desc
			n.mouse_filter = Control.MOUSE_FILTER_STOP
		h.add_child(n)
		return h
	if col == "where":
		return str(r.where)
	var l := UIKit.label(UITexts.dec(r.total if col == "total" else r.pts[col]), "Bold" if r.me or col == "total" else "")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if r.me:
		l.add_theme_color_override("font_color", UITheme.GREEN_DARK)
	return l
