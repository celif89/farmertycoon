extends UIPanel
## Księga zwierząt (book.js): rasy kur, krowy i świnie, króliki, matki pszczele i Księga miodów.
## Nieodkryte pokazane jako „?”. Odkrycie = rasa pojawiła się w twoim gospodarstwie (farm.book).
## args: {tab: hens | beasts | rabbits | queens | honey}

const W := preload("res://ui/panels/p4_widgets.gd")
const TAB_IDS := ["hens", "beasts", "rabbits", "queens", "honey"]

var tabs: VBoxContainer
var summaries := {}
var grids := {}


func title() -> String:
	return "📖 Księga zwierząt"


func kind() -> String:
	return "book"


func width() -> float:
	return 860.0


func build(b: VBoxContainer) -> void:
	var list: Array = []
	var labels := {"hens": "🐔 Kury", "beasts": "🐄 Krowy i świnie", "rabbits": "🐇 Króliki", "queens": "👑 Pszczoły", "honey": "🍯 Miody"}
	for id in TAB_IDS:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		summaries[id] = UIKit.para("", "Note")
		v.add_child(summaries[id])
		var g := UIKit.columns(v, 150.0)
		g.set("h_gap", 8.0)
		g.set("v_gap", 8.0)
		grids[id] = g
		list.append({"id": id, "label": labels[id], "body": v})
	var initial: String = str(args.get("tab")) if args.get("tab") is String else "hens"
	tabs = UIKit.tabs(list, Callable(), initial)
	b.add_child(tabs)


func _rar(id: Variant) -> Dictionary:
	for r in data.breeds.rarities:
		if r.id == id:
			return r
	return data.breeds.rarities[0]


## Kafelek rasy (book-tile): obrazek, nazwa, plakietka rzadkości, opisy. Nieodkryty – „?” i „???”.
func _tile(parent: Control, known: bool, rar: Variant, pic_body: Variant, pic_shade: Variant, emoji: String, name_text: String, notes: Array) -> void:
	var color := Color(rar.color) if rar is Dictionary else Color("#d8c39c")
	var card := W.framed(parent, Color("#fffaf0") if known else Color("#f3ece0"), color if known else Color(color, 0.45), 12, 2, Vector4(6, 8, 6, 8))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	card.add_child(v)
	var pic := W.Pic.new()
	pic.setup(known, pic_body, pic_shade, emoji, color if known else Color("#d8c8ac"))
	v.add_child(pic)
	var nm := UIKit.para(name_text if known else "???", "Bold")
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 13)
	v.add_child(nm)
	if rar is Dictionary:
		var tag := PanelContainer.new()
		tag.add_theme_stylebox_override("panel", UITheme.box(color, 9, 0, Color.TRANSPARENT, Vector4(8, 1, 8, 2)))
		tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var tl := UIKit.label(rar.name, "Bold")
		tl.add_theme_font_size_override("font_size", 11)
		tl.add_theme_color_override("font_color", Color("#fffaf0") if color.get_luminance() < 0.7 else UITheme.INK)
		tag.add_child(tl)
		v.add_child(tag)
	if known:
		for t in notes:
			if t == null or str(t) == "":
				continue
			var n := UIKit.para(str(t), "Note")
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			n.add_theme_font_size_override("font_size", 11)
			v.add_child(n)
	else:
		card.modulate = Color(1, 1, 1, 0.7)


func refresh() -> void:
	var farm := player
	if farm.is_empty() or tabs == null:
		return
	var dev: Variant = farm.get("development")
	if not changed("book", [farm.get("book"), farm.get("honeyTypes"), dev.get("owned") if dev is Dictionary else null]):
		return
	var book: Dictionary = J.nz(farm.get("book"), {})
	_render_hens(book)
	_render_beasts(book)
	_render_branches(farm, book)


func _render_hens(book: Dictionary) -> void:
	var g: Control = grids.hens
	UIKit.clear(g)
	var breeds: Array = J.entries(data.breeds.breeds)
	var known := 0
	for e in breeds:
		if book.has(e[0]):
			known += 1
	UIKit.set_text(summaries.hens, "Odkryte rasy: %d/%d. Rasowe kury dostaniesz od kolekcjonera albo wyhodujesz – pisklę po rasowych rodzicach czasem okazuje się czymś jeszcze rzadszym…" % [known, breeds.size()])
	breeds.sort_custom(func(a: Array, b: Array) -> bool: return _rar(a[1].rarity).rank < _rar(b[1].rarity).rank)
	for e in breeds:
		var b: Dictionary = e[1]
		var entry: Variant = book.get(e[0])
		var emoji := "✨" if J.truthy(b.get("glow")) else "👑" if J.truthy(b.get("crest")) else "🐔"
		var egg := "🌟 złote jajka" if b.eggClass == "eggGolden" else "✨ jajka rasowe (droższe)" if b.eggClass == "eggPremium" else "🥚 zwykłe jajka"
		var notes: Array = ["Nieśność %s%% · zdrowie %s%% · wartość ok. %s" % [J.str(J.round(b.layRate * 100.0)), J.str(J.round(b.health * 100.0)), UITexts.zl(b.value)]]
		if entry != null:
			notes.append("%s · odkryta w dniu %s · w stadzie było: %s" % [egg, J.str(entry.firstDay), J.str(entry.count)])
		_tile(g, entry != null, _rar(b.rarity), b.hen.body, b.hen.wing, emoji, b.name, notes)


func _render_beasts(book: Dictionary) -> void:
	var g: Control = grids.beasts
	UIKit.clear(g)
	var lb: Array = J.entries(data.livestock.breeds)
	var known := 0
	for e in lb:
		if book.has(e[0]):
			known += 1
	UIKit.set_text(summaries.beasts, "Odkryte rasy: %d/%d. Krowy i świnie kupisz w miasteczku, a rzadkie rasy czasem rodzą się z rasowych matek." % [known, lb.size()])
	lb.sort_custom(func(a: Array, b: Array) -> bool:
		if a[1].species != b[1].species:
			return str(a[1].species) < str(b[1].species)
		return _rar(a[1].rarity).rank < _rar(b[1].rarity).rank)
	for e in lb:
		var b: Dictionary = e[1]
		var entry: Variant = book.get(e[0])
		var cow: bool = b.species == "cow"
		var icon := "🐄" if cow else "🐖"
		var stats := ("mleko ×%s · cena mleka ×%s · zdrowie %s%%" % [J.str(b.milk), J.str(b.milkPrice), J.str(J.round(b.health * 100.0))]) if cow \
			else ("przyrost ×%s · cena ×%s · zdrowie %s%%" % [J.str(b.get("gain")), J.str(b.get("price")), J.str(J.round(b.health * 100.0))])
		var notes: Array = [stats, b.get("desc", "")]
		if entry != null:
			notes.append("odkryta w dniu %s · w gospodarstwie było: %s" % [J.str(entry.firstDay), J.str(entry.count)])
		var c: Dictionary = b.get("colors", {})
		_tile(g, entry != null, _rar(b.rarity), c.get("body"), J.nz(c.get("spots"), J.nz(c.get("back"), c.get("body"))), icon, b.name if entry != null else "%s ???" % icon, notes)


## Zakładki etapu 5 – widoczne, gdy gałąź jest rozwinięta albo coś już odkryto.
func _render_branches(farm: Dictionary, book: Dictionary) -> void:
	# króliki
	var rb: Array = J.entries(J.nz(data.breeds.get("rabbits"), {}))
	rb.sort_custom(func(a: Array, b: Array) -> bool: return _rar(a[1].rarity).rank < _rar(b[1].rarity).rank)
	var known_r := 0
	for e in rb:
		if book.has(e[0]):
			known_r += 1
	tabs.call("set_tab_visible", "rabbits", Progression.is_unlocked(data, farm, "rabbits") or known_r > 0)
	UIKit.set_text(summaries.rabbits, "Odkryte rasy królików: %d/%d. Pospolite kupisz u Krysi, rasowe u hodowcy, a rzadkie umaszczenie czasem trafia się w miocie." % [known_r, rb.size()])
	UIKit.clear(grids.rabbits)
	for e in rb:
		var b: Dictionary = e[1]
		var en: Variant = book.get(e[0])
		var c: Dictionary = J.nz(b.get("colors"), {})
		var notes: Array = ["%s kg · wartość ok. %s%s · zdrowie %s%%" % [J.str(b.kg), UITexts.zl(b.value), (" · miot +%s" % J.str(b.litter)) if J.truthy(b.get("litter")) else "", J.str(J.round(float(J.nz(b.get("health"), 1.0)) * 100.0))]]
		if en != null:
			notes.append("odkryta w dniu %s · było: %s" % [J.str(en.firstDay), J.str(en.count)])
		_tile(grids.rabbits, en != null, _rar(b.rarity), c.get("body"), J.nz(c.get("belly"), c.get("body")), "🐇", b.name, notes)
	# matki pszczele
	var qb: Array = J.entries(J.nz(data.breeds.get("queens"), {}))
	qb.sort_custom(func(a: Array, b: Array) -> bool: return _rar(a[1].rarity).rank < _rar(b[1].rarity).rank)
	var known_q := 0
	for e in qb:
		if book.has("queen:" + str(e[0])):
			known_q += 1
	var show_q: bool = Progression.is_unlocked(data, farm, "bees") or known_q > 0
	tabs.call("set_tab_visible", "queens", show_q)
	UIKit.set_text(summaries.queens, "Odkryte matki pszczele: %d/%d. Matka decyduje o charakterze całej rodziny: ile miodu, czy się roi, jak zimuje i czy żądli." % [known_q, qb.size()])
	UIKit.clear(grids.queens)
	for e in qb:
		var q: Dictionary = e[1]
		var en: Variant = book.get("queen:" + str(e[0]))
		var notes: Array = ["miód ×%s · rójka ×%s · zima ×%s · %s%s" % [J.str(q.honey), J.str(q.swarm), J.str(q.winter), "łagodne" if float(q.temper) <= 1.0 else "nerwowe", (" · " + UITexts.zl(q.price)) if J.truthy(q.get("price")) else ""]]
		if en != null:
			notes.append("odkryta w dniu %s · było: %s" % [J.str(en.firstDay), J.str(en.count)])
		var qc := Color(q.color)
		_tile(grids.queens, en != null, _rar(q.rarity), qc, qc.darkened(0.2), "👑", q.name, notes)
	# Księga miodów
	var ht: Array = J.entries(J.nz(data.bees.get("honeyTypes"), {}))
	var mine: Dictionary = J.nz(farm.get("honeyTypes"), {})
	var got := 0
	for e in ht:
		if J.truthy(mine.get(e[0])):
			got += 1
	tabs.call("set_tab_visible", "honey", show_q or not mine.is_empty())
	UIKit.set_text(summaries.honey, "Zebrane rodzaje miodu: %d/%d. Rodzaj miodu zależy od tego, co kwitnie wokół pasieki: rzepak, lipy, gryka, akacje, łąka, las." % [got, ht.size()])
	UIKit.clear(grids.honey)
	for e in ht:
		var h: Dictionary = e[1]
		var n: Variant = mine.get(e[0])
		var known := J.truthy(n)
		var hc := Color(h.color)
		if known:
			var nn := float(n)
			var jars := "słoik" if nn == 1.0 else "słoiki" if nn < 5.0 else "słoików"
			_tile(grids.honey, true, null, hc, hc.darkened(0.15), h.icon, "Miód %s" % str(h.name).to_lower(), [h.desc, "zebrane: %s %s" % [J.str(nn), jars]])
		else:
			# nieodkryty miód: podpowiedź, skąd go wziąć (opis z bees.json)
			_tile(grids.honey, false, null, hc, hc, h.icon, "", [])
			var last: Control = grids.honey.get_child(grids.honey.get_child_count() - 1)
			var hint := UIKit.para("%s %s" % [h.icon, h.desc], "Note")
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hint.add_theme_font_size_override("font_size", 11)
			last.get_child(0).add_child(hint)
	# zakładka schowana → wróć do kur
	var cur: String = tabs.get("current")
	var btn: Variant = (tabs.get("_buttons") as Dictionary).get(cur)
	if btn == null or not (btn as Button).visible:
		tabs.call("select", "hens")
