extends UIPanel
## Karta zwierzęcia gospodarskiego – krowy, świni (src/ui/panels/stats.js → beastCardPanel): rasa i rzadkość, pochodzenie,
## wiek, mleko albo waga, młode, los, matka (link do jej karty), nagrody, przycisk do budynku.
## args: {id} – id zwierzęcia (karta z state.playerStats.herd).

const C := preload("res://ui/panels/p2_common.gd")

const BEAST_REASONS := {"sold": "sprzedane", "slaughter": "do rzeźni", "order": "oddane w zamówieniu", "old": "odeszło ze starości", "bankrupt": "bankructwo", "sick": "choroba"}

var sig := ""
var box: VBoxContainer


func title() -> String:
	return "🐄 Karta zwierzęcia"


func width() -> float:
	return 430.0


func build(b: VBoxContainer) -> void:
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	b.add_child(box)


func refresh() -> void:
	var st := state
	var d := data
	var farm := player
	var aid: Variant = args.get("id")
	var herd: Dictionary = J.nz(st.get("playerStats", {}).get("herd"), {})
	var card: Variant = herd.get(str(aid))
	var live: Variant = null
	for a in farm.get("livestock", []):
		if a.id == aid:
			live = a
	var s := JSON.stringify([card, live])
	if s == sig:
		return
	sig = s
	UIKit.clear(box)
	if card == null:
		box.add_child(UIKit.para("Brak karty tego zwierzęcia."))
		return
	var br: Variant = d.livestock.breeds.get(str(card.get("breed")))
	var rar: Variant = null
	if br != null:
		for r in d.breeds.rarities:
			if r.id == br.get("rarity"):
				rar = r

	# nagłówek: duża kropka w kolorze rasy, imię, rzadkość, rasa
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(44, 44)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var colors: Variant = br.get("colors") if br != null else null
	var col := Color(str(colors.get("body", "#dddddd"))) if colors is Dictionary else Color("#dddddd")
	var sb := UITheme.box(col, 22, 3, Color(1, 1, 1, 0.9), Vector4.ZERO)
	sb.shadow_color = UITheme.SHADOW
	sb.shadow_size = 4
	dot.add_theme_stylebox_override("panel", sb)
	var ic := UIKit.label(UITexts.species_icon(card.get("species")))
	ic.add_theme_font_size_override("font_size", 22)
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.add_child(ic)
	head.add_child(dot)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	var nm := UIKit.label(str(card.get("name", "")), "Heading")
	nm.add_theme_font_size_override("font_size", 20)
	hv.add_child(nm)
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 6)
	hv.add_child(tags)
	if rar != null:
		var chip := UIKit.chip(str(rar.name))
		var csb := UITheme.box(Color(str(rar.get("color", "#efe5d0"))), 8, 0, Color.TRANSPARENT, Vector4(8, 2, 8, 2))
		chip.add_theme_stylebox_override("panel", csb)
		tags.add_child(chip)
	tags.add_child(UIKit.label(str(br.get("name", card.get("breed"))) if br != null else str(card.get("breed")), "Note"))

	var per_season := float(d.balance.time.daysPerSeason)
	var kvs := UIKit.boxed(box, "Inset")
	var kv_box := VBoxContainer.new()
	kv_box.add_theme_constant_override("separation", 3)
	kvs.add_child(kv_box)
	kv(kv_box, "Pochodzenie", "%s, dzień %s" % ["urodzone w gospodarstwie" if card.get("origin") == "born" else "kupione w miasteczku", J.str(card.get("day", 0.0))])
	kv(kv_box, "Wiek", UITexts.age_text(float(live.ageDays), per_season) if live != null else "–")
	if card.get("species") == "cow":
		kv(kv_box, "Udojone mleko", "%s l" % J.str(J.round(float(J.nz(card.get("milk"), 0.0)) * 10.0) / 10.0))
	else:
		var w: Variant = live.get("weight") if live != null else null
		if w == null:
			w = J.nz(card.get("weight"), J.nz(card.get("startWeight"), 0.0))
		kv(kv_box, "Waga", "%s kg" % J.str(J.round(float(w))))
	kv(kv_box, "Młode", J.str(J.nz(card.get("calves"), 0.0)))
	var fate := "w gospodarstwie"
	if card.get("endDay") != null:
		fate = "%s, dzień %s%s" % [BEAST_REASONS.get(str(card.get("endReason")), str(card.get("endReason"))), J.str(card.endDay),
			(" (%s)" % UITexts.zl(card.soldFor)) if J.truthy(card.get("soldFor")) else ""]
	kv(kv_box, "Los", fate)

	var mother: Variant = herd.get(str(card.get("motherId"))) if card.get("motherId") != null else null
	if mother != null:
		var mr := HBoxContainer.new()
		mr.add_child(UIKit.label("Matka: "))
		var mid: Variant = mother.get("id", card.motherId)
		mr.add_child(button(str(mother.get("name", "")), func() -> void: ui.open_panel("beast", {"id": mid}), "ghost small", "Karta matki"))
		box.add_child(mr)
	var kids: Array = []
	for h in J.values(herd):
		if h is Dictionary and J.eq(h.get("motherId"), aid):
			kids.append(str(h.get("name", "")))
	if not kids.is_empty():
		note(box, "Młode: " + ", ".join(kids))
	for aw in card.get("awards", []):
		box.add_child(UIKit.para("🏅 %s (dzień %s)" % [aw.get("text", ""), J.str(aw.get("day", 0.0))]))
	if live != null:
		var bid: Variant = live.get("buildingId")
		buttons(box).add_child(button("🏠 Otwórz budynek", func() -> void: ui.open_panel("building", {"id": bid}), "primary"))
