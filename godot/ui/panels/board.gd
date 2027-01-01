extends UIPanel
## Tablica ogłoszeń (src/ui/panels/board.js): ranking gospodarstw (majątek), kury, poziom, rasy w Księdze, udział w targu
## w tym tygodniu; plotki od Krysi i wieści ze wsi. W piaskownicy bez rankingu.

const K := preload("res://ui/panels/p1_kit.gd")
const MEDALS := ["🥇", "🥈", "🥉"]

var rank_box: Control
var table: Control
var gossip: Label
var news: VBoxContainer


func title() -> String:
	return "📋 Tablica ogłoszeń"


func width() -> float:
	return 640.0


func build(b: VBoxContainer) -> void:
	var rk := section("🏆 Ranking gospodarstw")
	rank_box = rk.get_parent()
	var touch: bool = ui != null and ui.get("touch") == true
	table = UIKit.table([
		{"id": "farm", "title": "Gospodarstwo", "width": 170.0, "sortable": false},
		{"id": "wealth", "title": "Majątek", "width": 118.0, "align": "right", "sortable": false},
		{"id": "hens", "title": "Kury", "width": 56.0, "align": "right", "sortable": false},
		{"id": "level", "title": "Poz.", "width": 52.0, "align": "right", "sortable": false},
		{"id": "breeds", "title": "Rasy", "width": 64.0, "align": "right", "sortable": false},
		{"id": "share", "title": "Targ (tydz.)", "width": 96.0, "align": "right", "sortable": false},
	], {"row_height": 42.0 if touch else 32.0})
	rk.add_child(table)
	if preload("res://sim/league.gd").of(player) != null:
		buttons(rk).add_child(button("🏆 Plebiscyt gminy", func() -> void: ui.open_panel("league"), "small primary"))
	note(rk, "Majątek = gotówka + zwierzęta + budynki + zapasy. Udział w targu liczony od poniedziałku.")
	# piaskownica (etap 5): bez rankingu – tylko plotki i wieści
	if state.get("mode") is Dictionary and state.mode.get("type") == "sandbox":
		rank_box.visible = false
	var sg := section("🗣️ Plotki od Krysi")
	var gb := UIKit.boxed(sg, "Gossip")
	gossip = UIKit.para("")
	gossip.add_theme_font_override("font", UITheme.font("italic"))
	gb.add_child(gossip)
	news = section("📰 Co słychać we wsi")
	news.add_theme_constant_override("separation", 3)


func refresh() -> void:
	var rows: Array = Ranking.ranking(state, data)
	var sig := JSON.stringify(rows.map(func(r: Dictionary) -> Array: return [r.wealth, r.hens, r.marketShare, r.farm.level, r.breeds]))
	sig += "|%d|%s" % [state.events.log.size(), str(state.get("gossip", {}).get("day", 0) if state.get("gossip") != null else 0)]
	if not changed("all", sig):
		return
	table.call("set_rows", rows, _cell)
	var lines: Array = state.get("gossip", {}).get("lines", []) if state.get("gossip") != null else []
	UIKit.set_text(gossip, " ".join(lines.map(func(l: Variant) -> String: return "„%s”" % str(l))) if lines.size() > 0 else "Krysia jeszcze nic nie słyszała.")
	UIKit.clear(news)
	var entries: Array = state.events.log.duplicate()
	entries.reverse()
	if entries.is_empty():
		news.add_child(UIKit.para("Spokojnie jak to na wsi."))
	for i in mini(8, entries.size()):
		var l: Dictionary = entries[i]
		news.add_child(UIKit.rich("• [b]Dzień %s:[/b] %s" % [J.str(l.get("day", 0.0)), UITexts.bb(l.get("text", ""))]))


func _cell(r: Dictionary, col: String) -> Variant:
	var f: Dictionary = r.farm
	var me: bool = f.get("ownerType") == "player"
	match col:
		"farm":
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 6)
			var pos := int(r.position)
			var medal := UIKit.label(MEDALS[pos - 1] if pos <= 3 else "%d." % pos, "Bold")
			medal.custom_minimum_size.x = 24
			medal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			h.add_child(medal)
			h.add_child(K.Dot.new(Color(str(f.get("color", "#c4592e"))), 12.0))
			var n := UIKit.label("%s%s" % ["Ty" if me else str(f.owner), " ☠️" if J.truthy(f.get("bankrupt")) else ""], "Bold")
			if me:
				n.add_theme_color_override("font_color", UITheme.GREEN_DARK)
			h.add_child(n)
			return h
		"wealth":
			return _num(UITexts.zl(r.wealth), me)
		"hens":
			return _num(J.str(r.hens), me)
		"level":
			return _num(J.str(f.level), me)
		"breeds":
			var l := _num("📖 %s" % J.str(J.nz(r.get("breeds"), 0.0)), me)
			l.tooltip_text = "Rasy w Księdze kur"
			l.mouse_filter = Control.MOUSE_FILTER_STOP
			return l
		"share":
			return _num("%s%%" % J.str(J.round(float(r.marketShare) * 100.0)), me)
	return ""


func _num(t: String, me: bool) -> Label:
	var l := UIKit.label(t, "Bold" if me else "")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if me:
		l.add_theme_color_override("font_color", UITheme.GREEN_DARK)
	return l
