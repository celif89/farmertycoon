extends UIPanel
## Karta kury (src/ui/panels/stats.js → henCardPanel): biografia, rodzice, potomstwo, najlepszy tydzień, wyróżnienia.
## args: {id: id kury (karta w state.playerStats.hens – także kur, których już nie ma)}

const K := preload("res://ui/panels/p1_kit.gd")
const REASONS := {"sold": "sprzedana", "fox": "porwał ją lis", "order": "oddana w zamówieniu", "collector": "sprzedana kolekcjonerowi",
	"soup": "na rosół", "old": "odeszła ze starości", "bankrupt": "bankructwo"}

var box: VBoxContainer


func title() -> String:
	return "🐔 Karta kury"


func kind() -> String:
	return "hen:%s" % str(args.get("id"))


func width() -> float:
	return 440.0


func build(b: VBoxContainer) -> void:
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	b.add_child(box)


func _cards() -> Dictionary:
	var ps: Variant = state.get("playerStats")
	return ps.get("hens", {}) if ps is Dictionary else {}


func refresh() -> void:
	var id: Variant = args.get("id")
	var card: Variant = _cards().get(str(id))
	var live: Variant = SimState.find_animal(player, id)
	var sig := JSON.stringify(card) + (("%s%s" % [J.str(live.ageDays), str(live.get("coopId"))]) if live != null else "")
	if not changed("card", sig):
		return
	UIKit.clear(box)
	if card == null:
		box.add_child(UIKit.para("Brak karty tej kury."))
		return
	var per_season := float(data.balance.time.daysPerSeason)
	var r := UITexts.rarity_info(data, card.get("breed"))
	# nagłówek: kropka, imię, rzadkość, rasa
	var head := K.card_row(box, "Paper", 12)
	head.add_child(K.Dot.new(UITexts.animal_color(data, live if live != null else card), 34.0))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	var name_l := UIKit.label(str(card.get("name", "")), "Heading")
	name_l.add_theme_font_size_override("font_size", 20)
	hv.add_child(name_l)
	var sub := HFlowContainer.new()
	sub.add_theme_constant_override("h_separation", 6)
	hv.add_child(sub)
	sub.add_child(K.rarity_tag(str(r.name), Color(r.color)))
	sub.add_child(UIKit.label("%s%s" % [UITexts.breed_name(data, card.get("breed")), " – kogut" if card.get("sex") == "rooster" else ""], "Small"))
	# tabela faktów
	var facts := UIKit.boxed(box, "Inset")
	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 3)
	facts.add_child(fv)
	var age := "–"
	if live != null:
		age = UITexts.age_text(float(live.ageDays), per_season)
	elif card.get("endAge") != null:
		age = "%s (w chwili odejścia)" % UITexts.age_text(float(card.endAge), per_season)
	var fate := "w stadzie"
	if card.get("endDay") != null:
		fate = "%s, dzień %s%s" % [REASONS.get(card.get("endReason"), str(card.get("endReason"))), J.str(card.endDay),
			(" (%s)" % UITexts.zl(card.soldFor)) if J.truthy(card.get("soldFor")) else ""]
	for kvp in [
		["Pochodzenie", "%s, dzień %s" % [UITexts.ORIGIN_NAMES.get(card.get("origin"), str(card.get("origin"))), J.str(card.get("day", 0.0))]],
		["Wiek", age],
		["Zniesione jajka", J.str(card.get("eggs", 0.0))],
		["Najlepszy tydzień", "%s jajek" % J.str(card.get("bestWeek", 0.0))],
		["Potomstwo", J.str(card.get("offspring", 0.0))],
		["Los", fate],
	]:
		kv(fv, kvp[0], kvp[1])
	# rodzice
	var sp := section("👪 Rodzice", box)
	_parent_line(sp, "Matka:", card.get("motherId"))
	_parent_line(sp, "Ojciec:", card.get("fatherId"))
	# dzieci
	var kids: Array = []
	for h in _cards().values():
		if h.get("motherId") == id or h.get("fatherId") == id:
			kids.append(h)
	if kids.size() > 0:
		var sk := section("🐣 Dzieci (%d)" % kids.size(), box)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		sk.add_child(flow)
		for i in mini(20, kids.size()):
			var kid: Dictionary = kids[i]
			flow.add_child(_link(str(kid.get("name", "")), kid.get("id")))
	var awards: Array = card.get("awards", [])
	if awards.size() > 0:
		var sa := section("🏅 Wyróżnienia", box)
		for a in awards:
			sa.add_child(UIKit.para("🏅 %s (dzień %s)" % [a.get("text", ""), J.str(a.get("day", 0.0))]))
	if live != null:
		var aid: String = str(id)
		buttons(box).add_child(button("👀 Pokaż na mapie", func() -> void:
			close()
			if ui.view != null and ui.view.has_method("focus_on"):
				ui.view.call("focus_on", aid, 14.0)))


func _parent_line(parent: Control, label: String, pid: Variant) -> void:
	var r := UIKit.row(parent, 6)
	var l := UIKit.label(label)
	l.custom_minimum_size.x = 64
	r.add_child(l)
	if not J.truthy(pid):
		r.add_child(UIKit.label("–", "Bold"))
		return
	var p: Variant = _cards().get(str(pid))
	if p == null:
		r.add_child(UIKit.label("nieznany", "Note"))
		return
	r.add_child(_link("%s (%s)" % [p.get("name", ""), UITexts.breed_name(data, p.get("breed"))], pid))


## „Link” do karty innej kury (otwiera ją w miejsce bieżącej).
func _link(text: String, hen_id: Variant) -> Button:
	var hid := str(hen_id)
	var b := button(text, func() -> void: ui.open_panel("hen", {"id": hid}), "soft tiny", "Karta kury")
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b
