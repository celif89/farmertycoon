extends UIPanel
## Statystyki gospodarstwa (klawisz I; stats.js): zakładki z stats.json odkrywają się razem z postępem gry.
## Dane liczy symulacja (godot/sim/stats.gd) – tu tylko je pokazujemy: tabele, wykresy, karty kur i zwierząt.
## Ogólne: majątek, ranking i „Rutyna i decyzje” (etap 5.1). Etap 5: Ogród, Króliki, Pasieka, Sad.
## args: {tab} – zakładka na start (np. "finance" z 💰 na pasku).

const W := preload("res://ui/panels/p4_widgets.gd")
const BEAST_REASONS := {"sold": "sprzedane", "slaughter": "do rzeźni", "order": "oddane w zamówieniu", "old": "odeszło ze starości", "bankrupt": "bankructwo", "sick": "choroba"}
const REASONS := {"sold": "sprzedana", "fox": "porwał ją lis", "order": "oddana w zamówieniu", "collector": "sprzedana kolekcjonerowi", "soup": "na rosół", "old": "odeszła ze starości", "bankrupt": "bankructwo"}

var tabs: VBoxContainer
var bodies := {}
var show_gone := false
## zapamiętane sortowanie tabel (tabela jest budowana od nowa co pół godziny gry)
var sorts := {}
var tables := {}


func title() -> String:
	return "📊 Statystyki"


func kind() -> String:
	return "stats"


func width() -> float:
	return 860.0


func build(b: VBoxContainer) -> void:
	var list: Array = []
	for c in data.stats.categories:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		bodies[c.id] = v
		list.append({"id": c.id, "label": "%s %s" % [c.icon, c.name], "body": v})
	var initial: String = str(args.get("tab")) if args.get("tab") is String else ""
	tabs = UIKit.tabs(list, func(_id: String) -> void: refresh(), initial)
	b.add_child(tabs)


func refresh() -> void:
	var farm := player
	if farm.is_empty() or tabs == null:
		return
	var st := state
	# etap 5: zakładki gałęzi widać też wtedy, gdy gracz już coś ma (np. start z pasieką)
	var has := {
		"garden": farm.get("beds", []).any(func(x: Dictionary) -> bool: return J.truthy(x.get("garden"))),
		"rabbits": farm.get("buildings", []).any(func(x: Dictionary) -> bool: return data.buildings.get(x.type, {}).get("species") == "rabbit"),
		"apiary": J.nz(farm.get("hives"), []).size() > 0,
		"orchard": J.nz(farm.get("trees"), []).size() > 0,
	}
	# zakładka wskazana przy otwarciu (np. 💰 → Finanse) jest widoczna zawsze – jak w JS
	for c in data.stats.categories:
		tabs.call("set_tab_visible", c.id, Stats.category_revealed(st, data, c.id) or has.get(c.id, false) or c.id == args.get("tab"))
	var id: String = tabs.get("current")
	var btn: Variant = (tabs.get("_buttons") as Dictionary).get(id)
	if btn != null and not (btn as Button).visible:
		tabs.call("select", "general")
		return
	var ps: Dictionary = st.playerStats
	if not changed("tab", [id, ps.daily.size(), floorf(float(st.time.minute) / 30.0), show_gone]):
		return
	var box: VBoxContainer = bodies[id]
	# zapamiętaj sortowanie tabel przed przebudową
	for k in tables:
		var t: Variant = tables[k]
		if is_instance_valid(t):
			sorts[k] = [t.get("sort_col"), t.get("sort_desc")]
	tables.clear()
	UIKit.clear(box)
	_render(box, st, farm, id)


# ---------- klocki ----------

func _value_of(farm: Dictionary, def: Dictionary) -> String:
	var v: Variant = state.playerStats.counters.get(def.id)
	if v == null:
		v = farm.stats.get(def.id)
	if v == null:
		v = 0.0
	return UITexts.zl(v) if def.get("type") == "sum" else J.str(v)


func _defs(id: String) -> Array:
	return data.stats.stats.filter(func(s: Dictionary) -> bool: return s.category == id)


func _h4(parent: Control, text: String) -> void:
	var l := UIKit.label(text, "Heading")
	l.add_theme_font_size_override("font_size", 15)
	parent.add_child(l)


func _chart(parent: Control, opts: Dictionary) -> Control:
	var c := W.Chart.new()
	c.set_data(opts)
	parent.add_child(c)
	return c


static func _day_labels(daily: Array) -> Array:
	return daily.map(func(d: Dictionary) -> String: return "d" + J.str(d.day))


static func _col(daily: Array, key: String) -> Array:
	return daily.map(func(d: Dictionary) -> float: return float(J.nz(d.get(key), 0.0)))


## Tabela z sortowaniem (UIKit.table) – zachowuje kolumnę sortowania między przebudowami.
func _table(parent: Control, key: String, columns: Array, rows: Array, cell: Callable, sort_col: String = "", desc: bool = false) -> void:
	var t: Control = UIKit.table(columns, {"row_height": 32.0 if not W.is_touch() else 42.0})
	var s: Variant = sorts.get(key)
	if s is Array:
		t.set("sort_col", s[0])
		t.set("sort_desc", s[1])
	else:
		t.set("sort_col", sort_col)
		t.set("sort_desc", desc)
	var frame := W.framed(parent, Color("#fffaf0"), Color("#ead9b6"), 10, 1, Vector4(2, 2, 2, 2))
	frame.add_child(t)
	t.call("set_rows", rows, cell)
	tables[key] = t


## Komórka: tekst (przygaszony dla „odeszłych”).
static func _txt(text: Variant, gone: bool = false, bold: bool = false) -> Label:
	var l := UIKit.label(str(text), "Bold" if bold else "")
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if gone:
		l.modulate = Color(1, 1, 1, 0.5)
	return l


func _link(text: String, gone: bool, panel: String, a: Dictionary) -> Button:
	var b := W.link(text, func() -> void: ui.open_panel(panel, a), "Otwórz")
	if gone:
		b.modulate = Color(1, 1, 1, 0.55)
	return b


## Kropka koloru rzadkości + nazwa rasy.
static func _breed_cell(color: Color, text: String, gone: bool) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	var dot := UIKit.label("●")
	dot.add_theme_color_override("font_color", color)
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(dot)
	var l := _txt(text, gone)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	if gone:
		dot.modulate = Color(1, 1, 1, 0.5)
	return h


func _gone_toggle(parent: Control, text: String) -> void:
	var cb := CheckBox.new()
	cb.text = text
	cb.focus_mode = Control.FOCUS_NONE
	cb.button_pressed = show_gone
	cb.add_theme_font_size_override("font_size", 13)
	cb.toggled.connect(func(on: bool) -> void:
		show_gone = on
		refresh.call_deferred())
	parent.add_child(cb)


# ---------- zakładki ----------

func _render(box: VBoxContainer, st: Dictionary, farm: Dictionary, id: String) -> void:
	var ps: Dictionary = st.playerStats
	var defs := _defs(id)
	var daily: Array = ps.daily
	var labels := _day_labels(daily)
	match id:
		"general":
			_general(box, st, farm, daily, labels)
		"hens":
			_hens(box, st)
		"eggs":
			W.kv_table(box, defs.map(func(d: Dictionary) -> Array: return [d.name, _value_of(farm, d)]))
			if daily.size() > 1:
				_h4(box, "Jajka dziennie")
				_chart(box, {"labels": labels, "series": [{"name": "Jajka", "color": "#e0a830", "values": _col(daily, "eggs"), "bars": true}], "y_unit": "szt.", "integer": true})
		"finance":
			_finance(box, farm, ps, daily, labels)
		"breeding":
			var c: Dictionary = ps.counters
			var rate := func(a: float, b: float) -> String: return ("%s%%" % J.str(J.round(100.0 * a / b))) if b != 0.0 else "–"
			var cols := UIKit.columns(box, 330.0)
			W.kv_table(cols, defs.map(func(d: Dictionary) -> Array: return [d.name, _value_of(farm, d)]))
			W.kv_table(cols, [
				["Skuteczność kwok", rate.call(float(J.nz(c.get("broodyChicks"), 0.0)), float(J.nz(c.get("broodyEggs"), 0.0)))],
				["Skuteczność inkubatora", rate.call(float(J.nz(c.get("incubatorChicks"), 0.0)), float(J.nz(c.get("incubatorEggs"), 0.0)))],
				["Zapłodnione przy prześwietlaniu", rate.call(float(J.nz(c.get("eggsFertileFound"), 0.0)), float(J.nz(c.get("eggsCandled"), 0.0)))],
			])
		"village":
			W.kv_table(box, defs.map(func(d: Dictionary) -> Array: return [d.name, _value_of(farm, d)]))
		"field":
			var cols := UIKit.columns(box, 330.0)
			W.kv_table(cols, defs.map(func(d: Dictionary) -> Array: return [d.name, _value_of(farm, d)]))
			var inv: Dictionary = farm.inventory
			var stock: Array = []
			for i in ["wheat", "barley", "potato", "cabbage", "pumpkin", "silage", "hay"]:
				if float(J.nz(inv.get(i), 0.0)) >= 1.0:
					stock.append("%s %s" % [data.items[i].icon, J.str(floorf(inv[i]))])
			W.kv_table(cols, [["Zagony", J.str(farm.beds.size())], ["Łąki", J.str(farm.meadows.size())], ["W magazynach", "  ".join(stock) if not stock.is_empty() else "–"]])
		"barn":
			W.kv_table(box, defs.map(func(d: Dictionary) -> Array: return [d.name, _value_of(farm, d)]))
			_herd_table(box, st)
		"records":
			_records(box, farm, ps, defs)
		"garden":
			_garden(box, farm, defs)
		"rabbits":
			_rabbits(box, farm, defs)
		"apiary":
			_apiary(box, st, farm, defs)
		"orchard":
			_orchard(box, farm, defs)


func _general(box: VBoxContainer, st: Dictionary, farm: Dictionary, daily: Array, labels: Array) -> void:
	var rows := Ranking.ranking(st, data)
	var me: Dictionary = {}
	for r in rows:
		if r.farm.id == farm.id:
			me = r
	var cal := GameTime.calendar_of(st.time.minute, data)
	var adult_hens := 0
	var roosters := 0
	var chicks := 0
	for a in farm.animals:
		if a.stage == "adult" and a.sex == "hen":
			adult_hens += 1
		if a.sex == "rooster" and a.stage == "adult":
			roosters += 1
		if a.stage == "chick":
			chicks += 1
	var cols := UIKit.columns(box, 330.0)
	var left := VBoxContainer.new()
	cols.add_child(left)
	var known: int = data.breeds.breeds.keys().filter(func(k: String) -> bool: return J.nz(farm.get("book"), {}).has(k)).size() # tylko kury (księga ma też króliki i krowy)
	W.kv_table(left, [
		["Dzień gry", "%s (rok %s, %s)" % [J.str(cal.day), J.str(cal.year), str(cal.season.name).to_lower()]],
		["Majątek", UITexts.zl(me.get("wealth", 0.0))], ["Miejsce w rankingu", "%s z %d" % [J.str(me.get("position", 0.0)), rows.size()]],
		["Poziom", J.str(farm.level)], ["Reputacja", J.str(J.round(farm.reputation))],
		["Kury dorosłe", str(adult_hens)],
		["Koguty / pisklęta", "%d / %d" % [roosters, chicks]],
		["Rasy w księdze", "%d/%d" % [known, data.breeds.breeds.size()]],
	])
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	var routine_rows := _routine_block(right, farm)
	if daily.size() > 1:
		_h4(box, "Majątek i gotówka (ostatnie dni)")
		_chart(box, {"labels": labels, "series": [{"name": "Majątek", "color": "#4f8fc0", "values": _col(daily, "wealth")}, {"name": "Gotówka", "color": "#e0a830", "values": _col(daily, "cash")}], "y_unit": "zł", "height": 150.0, "zero": false})
		var c2 := UIKit.columns(box, 330.0)
		var l2 := VBoxContainer.new()
		c2.add_child(l2)
		_h4(l2, "Miejsce w rankingu")
		_chart(l2, {"labels": labels, "series": [{"name": "Miejsce", "color": "#9a6bd0", "values": _col(daily, "rank")}], "height": 120.0, "invert": true, "integer": true})
		if routine_rows.size() > 1:
			var r2 := VBoxContainer.new()
			c2.add_child(r2)
			_h4(r2, "Rutyna i decyzje dziennie")
			_routine_chart(r2, routine_rows)
	else:
		note(box, "Wykresy pojawią się po kilku dniach gry.")
		if routine_rows.size() > 1:
			_routine_chart(box, routine_rows)


## Etap 5.1: ile z Twoich kliknięć to rutyna (zbieranie, pojenie, sprzątanie…), a ile decyzje (sprzedaż, budowa, siew…).
## Akcje pomocników, automatów i obchodu (jako całość – jedna akcja) liczone są osobno, więc rutyna maleje,
## gdy gospodarstwo się automatyzuje. Zwraca wiersze do wykresu (ostatnie 20 dni).
func _routine_block(parent: Control, farm: Dictionary) -> Array:
	var a: Variant = farm.get("actions")
	if not (a is Dictionary):
		return []
	var last7 := Automation.routine_share(farm, float(a.day) - 6.0, a.day)
	var kv: Array = [["Ostatnie 7 dni", "%s%% rutyny (%s rutynowych, %s decyzji)" % [J.str(J.round(last7.share * 100.0)), J.str(last7.routine), J.str(last7.decision)]]]
	var by_year: Dictionary = J.nz(a.get("byYear"), {})
	for y in by_year:
		var v: Dictionary = by_year[y]
		var tot := maxf(1.0, float(v.routine) + float(v.decision))
		kv.append(["Rok %s" % str(y), "%s%% rutyny · decyzji dziennie: %s" % [J.str(J.round(float(v.routine) / tot * 100.0)), J.to_fixed(float(v.decision) / maxf(1.0, float(J.nz(v.get("days"), 0.0))), 1).replace(".0", "").replace(".", ",")]])
	_h4(parent, "Rutyna i decyzje")
	# pasek udziału rutyny (cel: < 30% w 2. roku)
	var share := float(last7.share)
	var m := UIKit.meter(share, "MeterLow" if share > 0.6 else "" if share > 0.3 else "MeterGreen", 12.0)
	m.tooltip_text = "Udział rutyny w ostatnich 7 dniach"
	parent.add_child(m)
	W.kv_table(parent, kv)
	note(parent, "Rutynę zdejmą z Ciebie: automaty w budynkach (⚙️), pomocnik z rewirem i 🚶 Obchód gospodarza.")
	var rows: Array = (a.log as Array).duplicate()
	rows.append({"day": a.day, "routine": a.routine, "decision": a.decision})
	return rows.slice(maxi(0, rows.size() - 20))


func _routine_chart(parent: Control, rows: Array) -> void:
	_chart(parent, {"labels": rows.map(func(r: Dictionary) -> String: return "d" + J.str(r.day)),
		"series": [{"name": "Rutyna", "color": "#c99a5a", "values": rows.map(func(r: Dictionary) -> float: return float(r.routine)), "bars": true},
			{"name": "Decyzje", "color": "#4f8fc0", "values": rows.map(func(r: Dictionary) -> float: return float(r.decision)), "bars": true}],
		"height": 120.0, "integer": true})


func _hens(box: VBoxContainer, st: Dictionary) -> void:
	var ps: Dictionary = st.playerStats
	var hom_id: Variant = ps.get("henOfMonth")
	var hom: Variant = ps.hens.get(hom_id) if hom_id != null else null
	if hom is Dictionary:
		var f := W.framed(box, Color("#fff3c8"), UITheme.GOLD, 10, 2, Vector4(6, 2, 6, 2))
		var hid: String = hom.id
		var l := W.link("🏅 Kura miesiąca: %s (%s) – %s jajek w tym tygodniu" % [hom.name, UITexts.breed_name(data, hom.breed), J.str(hom.get("weekEggs", 0.0))], func() -> void: ui.open_panel("hen", {"id": hid}))
		f.add_child(l)
	_gone_toggle(box, "pokaż też kury, których już nie ma")
	var cards: Array = []
	for h in ps.hens.values():
		if show_gone or h.get("endDay") == null:
			cards.append(h)
	if cards.is_empty():
		note(box, "Brak kur.")
		return
	cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.eggs) > float(b.eggs))
	cards = cards.slice(0, 120)
	var cols := [
		{"id": "name", "title": "Imię", "width": 170.0, "sort": func(r: Dictionary) -> String: return str(r.name).to_lower()},
		{"id": "breed", "title": "Rasa", "width": 160.0, "sort": func(r: Dictionary) -> String: return UITexts.breed_name(data, r.breed)},
		{"id": "eggs", "title": "Jajka", "width": 70.0, "align": "right", "desc_first": true, "sort": func(r: Dictionary) -> float: return float(r.eggs)},
		{"id": "bestWeek", "title": "Najl. tydzień", "width": 104.0, "align": "right", "desc_first": true, "sort": func(r: Dictionary) -> float: return float(r.bestWeek)},
		{"id": "offspring", "title": "Potomstwo", "width": 92.0, "align": "right", "desc_first": true, "sort": func(r: Dictionary) -> float: return float(r.offspring)},
		{"id": "day", "title": "Od dnia", "width": 74.0, "align": "right", "sort": func(r: Dictionary) -> float: return float(r.day)},
		{"id": "fate", "title": "Los", "width": 170.0, "sort": func(r: Dictionary) -> String: return _fate(r)},
	]
	_table(box, "hens", cols, cards, _hen_cell, "eggs", true)


func _hen_cell(h: Dictionary, c: String) -> Variant:
	var gone: bool = h.get("endDay") != null
	match c:
		"name":
			var pre := "🐓 " if h.get("sex") == "rooster" else "🐥 " if h.get("stage") == "chick" else ""
			return _link(pre + str(h.name), gone, "hen", {"id": h.id})
		"breed":
			var r := UITexts.rarity_info(data, h.breed)
			return _breed_cell(Color(r.get("color", "#b8a890")), UITexts.breed_name(data, h.breed), gone)
		"fate":
			return _txt(_fate(h), gone)
		_:
			var l := _txt(J.str(J.nz(h.get(c), 0.0)), gone)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			return l


func _fate(h: Dictionary) -> String:
	if h.get("endDay") == null:
		return "w stadzie"
	return REASONS.get(h.get("endReason"), str(h.get("endReason")))


## Karty krów i świń (jak karty kur).
func _herd_table(box: VBoxContainer, st: Dictionary) -> void:
	var all: Array = J.nz(st.playerStats.get("herd"), {}).values()
	var cards: Array = all.filter(func(h: Dictionary) -> bool: return show_gone or h.get("endDay") == null)
	if cards.is_empty() and all.is_empty():
		note(box, "Karty zwierząt pojawią się po zakupie krów lub świń.")
		return
	_gone_toggle(box, "pokaż też zwierzęta, których już nie ma")
	cards = cards.slice(0, 120)
	var cols := [
		{"id": "name", "title": "Imię", "width": 170.0, "sort": func(r: Dictionary) -> String: return str(r.name).to_lower()},
		{"id": "breed", "title": "Rasa", "width": 170.0, "sort": func(r: Dictionary) -> String: return _lb_name(r.breed)},
		{"id": "prod", "title": "Mleko / waga", "width": 110.0, "align": "right", "desc_first": true, "sort": func(r: Dictionary) -> float: return _prod(r)},
		{"id": "calves", "title": "Młode", "width": 70.0, "align": "right", "desc_first": true, "sort": func(r: Dictionary) -> float: return float(J.nz(r.get("calves"), 0.0))},
		{"id": "day", "title": "Od dnia", "width": 74.0, "align": "right", "sort": func(r: Dictionary) -> float: return float(r.day)},
		{"id": "fate", "title": "Los", "width": 170.0},
	]
	_table(box, "herd", cols, cards, _herd_cell)


func _herd_cell(h: Dictionary, c: String) -> Variant:
	var gone: bool = h.get("endDay") != null
	match c:
		"name":
			return _link("%s %s" % [UITexts.species_icon(h.species), h.name], gone, "beast", {"id": h.id})
		"breed":
			return _txt(_lb_name(h.breed), gone)
		"prod":
			var l := _txt(("%s l" % J.str(J.round(_prod(h)))) if h.species == "cow" else ("%s kg" % J.str(J.round(_prod(h)))), gone)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			return l
		"calves", "day":
			var l2 := _txt(J.str(J.nz(h.get(c), 0.0)), gone)
			l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			return l2
		_:
			return _txt(BEAST_REASONS.get(h.get("endReason"), str(h.get("endReason"))) if gone else "w gospodarstwie", gone)


func _lb_name(breed: Variant) -> String:
	var b: Variant = data.livestock.breeds.get(breed)
	if b == null:
		b = J.nz(data.breeds.get("rabbits"), {}).get(breed) # króliki też mają karty w playerStats.herd
	return b.name if b != null else str(breed)


static func _prod(h: Dictionary) -> float:
	if h.get("species") == "cow":
		return float(J.nz(h.get("milk"), 0.0))
	return float(J.nz(h.get("weight"), J.nz(h.get("startWeight"), 0.0)))


func _finance(box: VBoxContainer, farm: Dictionary, ps: Dictionary, daily: Array, labels: Array) -> void:
	var fc: Dictionary = data.stats.financeCategories
	var inc: Dictionary = J.nz(farm.stats.get("income"), {})
	var exp: Dictionary = J.nz(farm.stats.get("expense"), {})
	var earned := float(farm.stats.moneyEarned)
	var spent := float(farm.stats.moneySpent)
	# trzy kafelki: przychody, wydatki, bilans
	var tiles := HFlowContainer.new()
	tiles.add_theme_constant_override("h_separation", 8)
	tiles.add_theme_constant_override("v_separation", 8)
	box.add_child(tiles)
	for t in [["Przychody razem", earned, Color("#6fae4f")], ["Wydatki razem", spent, Color("#d0604a")], ["Bilans", earned - spent, UITheme.WOOD_DARK]]:
		var f := W.framed(tiles, Color("#fffaf0"), Color(t[2], 0.5), 12, 2, Vector4(14, 6, 14, 8))
		f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		f.custom_minimum_size.x = 160
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		f.add_child(v)
		v.add_child(UIKit.label(t[0], "Small"))
		var val := UIKit.label(UITexts.zl(t[1]), "Bold")
		val.add_theme_font_size_override("font_size", 19)
		val.add_theme_color_override("font_color", (t[2] as Color).darkened(0.15))
		v.add_child(val)
	var cols := UIKit.columns(box, 330.0)
	var l := VBoxContainer.new()
	cols.add_child(l)
	_h4(l, "Skąd pieniądze")
	_money_rows(l, fc.income, inc, Color("#6fae4f"))
	var r := VBoxContainer.new()
	cols.add_child(r)
	_h4(r, "Na co wydane")
	_money_rows(r, fc.expense, exp, Color("#d0604a"))
	if daily.size() > 1:
		_h4(box, "Przychody i wydatki dziennie")
		_chart(box, {"labels": labels, "series": [{"name": "Przychody", "color": "#6fae4f", "values": _col(daily, "income"), "bars": true}, {"name": "Wydatki", "color": "#d0604a", "values": _col(daily, "expense"), "bars": true}], "y_unit": "zł", "height": 160.0})
	var seasons: Array = ps.get("seasons", [])
	if not seasons.is_empty():
		_h4(box, "Wcześniejsze pory roku")
		var rows: Array = seasons.slice(maxi(0, seasons.size() - 12))
		var cols2 := [
			{"id": "season", "title": "Pora", "width": 170.0, "sortable": false},
			{"id": "eggs", "title": "Jajka", "width": 80.0, "align": "right", "sortable": false},
			{"id": "income", "title": "Przychody", "width": 120.0, "align": "right", "sortable": false},
			{"id": "expense", "title": "Wydatki", "width": 120.0, "align": "right", "sortable": false},
			{"id": "wealthEnd", "title": "Majątek na koniec", "width": 150.0, "align": "right", "sortable": false},
		]
		_table(box, "seasons", cols2, rows, func(s: Dictionary, c: String) -> Variant:
			if c == "season":
				return "%s, rok %s" % [s.season, J.str(s.year)]
			var lb := _txt(J.str(s.eggs) if c == "eggs" else UITexts.zl(s.get(c, 0.0)))
			lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			return lb)


## Wiersze „kategoria … kwota” z paskiem udziału (ładniej niż sama tabelka).
func _money_rows(parent: Control, names: Dictionary, values: Dictionary, color: Color) -> void:
	var rows: Array = []
	var total := 0.0
	for k in names:
		if J.truthy(values.get(k)):
			rows.append([names[k], float(values[k])])
			total += float(values[k])
	if rows.is_empty():
		note(parent, "–")
		return
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var outer := W.framed(parent, Color("#fffaf0"), Color("#ead9b6"), 10, 1, Vector4(8, 6, 8, 6))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	outer.add_child(v)
	for r in rows:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		v.add_child(h)
		var k := UIKit.label(r[0])
		k.custom_minimum_size.x = 130
		k.clip_text = true
		k.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.add_child(k)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.step = 0.0
		bar.value = float(r[1]) / maxf(total, 0.01)
		bar.custom_minimum_size = Vector2(40, 10)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := UITheme.box(color, 5, 0, Color.TRANSPARENT, Vector4.ZERO)
		bar.add_theme_stylebox_override("fill", fill)
		bar.add_theme_stylebox_override("background", UITheme.box(Color("#efe3c8"), 5, 0, Color.TRANSPARENT, Vector4.ZERO))
		h.add_child(bar)
		var val := UIKit.label(UITexts.zl(r[1]), "Bold")
		val.custom_minimum_size.x = 100
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(val)


func _records(box: VBoxContainer, farm: Dictionary, ps: Dictionary, defs: Array) -> void:
	var rows: Array = []
	for d in defs:
		var r: Variant = ps.records.get(d.id)
		var txt := "–"
		if r is Dictionary:
			txt = "%s%s – dzień %s" % [UITexts.zl(r.value) if d.get("unit") == "zł" else J.str(r.value), (" (%s)" % r.label) if J.truthy(r.get("label")) else "", J.str(r.day)]
		rows.append(["🏆 " + str(d.name), txt])
	# etap 5: „największa rodzina królików” liczona na bieżąco (symulacja nie zapisuje jej jako rekordu)
	var fam := _biggest_family(farm)
	if not fam.is_empty():
		rows.append(["🐇 Największa rodzina królików (teraz)", "%d w jednych klatkach" % fam.n])
	W.kv_table(box, rows)


## Najwięcej królików w jednych klatkach (teraz).
static func _biggest_family(farm: Dictionary) -> Dictionary:
	var best := {}
	for b in J.nz(farm.get("buildings"), []):
		var n := 0
		for a in J.nz(farm.get("livestock"), []):
			if a.species == "rabbit" and a.get("buildingId") == b.id:
				n += 1
		if n > 0 and (best.is_empty() or n > best.n):
			best = {"n": n, "buildingId": b.id}
	return best


func _garden(box: VBoxContainer, farm: Dictionary, defs: Array) -> void:
	var garden: Array = farm.beds.filter(func(b: Dictionary) -> bool: return J.truthy(b.get("garden")) and not J.truthy(b.get("patch")))
	var counts := {}
	for b in garden:
		if not J.truthy(b.get("crop")):
			continue
		var c: Variant = Fields.crop_def(data, b.crop)
		if c == null:
			continue
		var k := "%s %s" % [c.icon, c.name]
		counts[k] = int(counts.get(k, 0)) + 1
	var goods: Array = []
	for i in ["radish", "lettuce", "carrot", "parsley", "strawberry", "cabbage", "potato"]:
		if float(J.nz(farm.inventory.get(i), 0.0)) >= 1.0 and data.items.has(i):
			goods.append("%s %s" % [data.items[i].icon, J.str(floorf(farm.inventory[i]))])
	var covered := garden.filter(func(b: Dictionary) -> bool: return J.truthy(b.get("cover"))).size()
	var ready := garden.filter(func(b: Dictionary) -> bool: return Fields.is_ready(b)).size()
	var grow: Array = []
	for k in counts:
		grow.append("%s ×%d" % [k, counts[k]])
	var cols := UIKit.columns(box, 330.0)
	W.kv_table(cols, defs.map(func(d: Dictionary) -> Array: return [d.name, "%s %s" % [_value_of(farm, d), d.get("unit", "")]]))
	W.kv_table(cols, [
		["Grządki", "%s/%s%s" % [J.str(FarmCommands.garden_bed_count(farm)), J.str(FarmCommands.garden_bed_limit(data, farm)), (" (pod folią: %d)" % covered) if covered > 0 else ""]],
		["Gotowe do zbioru", str(ready)],
		["Rośnie", ", ".join(grow) if not grow.is_empty() else "–"],
		["W magazynie", "  ".join(goods) if not goods.is_empty() else "–"],
	])
	buttons(box).add_child(button("🥕 Otwórz ogródek", func() -> void: ui.open_panel("garden"), "small"))


func _rabbits(box: VBoxContainer, farm: Dictionary, defs: Array) -> void:
	var hutches: Array = farm.buildings.filter(func(b: Dictionary) -> bool: return data.buildings.get(b.type, {}).get("species") == "rabbit")
	var fam := _biggest_family(farm)
	var cols := UIKit.columns(box, 330.0)
	W.kv_table(cols, defs.map(func(d: Dictionary) -> Array: return [d.name, _value_of(farm, d)]))
	if not fam.is_empty():
		W.kv_table(cols, [["Największa rodzina (teraz)", "%d królików" % fam.n]])
	if hutches.is_empty():
		note(box, "Nie masz jeszcze klatek dla królików.")
		return
	var rows: Array = []
	for i in hutches.size():
		var b: Dictionary = hutches[i]
		var rs := Rabbits.rabbits_in(farm, b.id)
		var lvl: Dictionary = data.buildings[b.type].levels[int(b.level) - 1]
		var n := func(role: String) -> int: return rs.filter(func(a: Dictionary) -> bool: return a.role == role).size()
		rows.append({"id": b.id, "name": "%d. %s" % [i + 1, lvl.name], "count": "%d/%s" % [rs.size(), J.str(lvl.capacity)],
			"roles": "%d / %d / %d" % [n.call("doe"), n.call("buck"), n.call("kit")], "hay": J.str(J.round(float(J.nz(b.get("trough"), 0.0))))})
	_table(box, "hutches", [
		{"id": "name", "title": "Klatki", "width": 190.0, "sortable": false},
		{"id": "count", "title": "Króliki", "width": 90.0, "align": "right", "sortable": false},
		{"id": "roles", "title": "♀ / ♂ / młode", "width": 120.0, "align": "right", "sortable": false},
		{"id": "hay", "title": "Siano", "width": 80.0, "align": "right", "sortable": false},
	], rows, func(r: Dictionary, c: String) -> Variant:
		if c == "name":
			return _link(r.name, false, "building", {"id": r.id})
		var l := _txt(r[c])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		return l)


func _apiary(box: VBoxContainer, st: Dictionary, farm: Dictionary, defs: Array) -> void:
	var hives: Array = J.nz(farm.get("hives"), [])
	var now: float = st.time.minute
	var pc := func(v: Variant) -> String: return "%s%%" % J.str(J.round(float(J.nz(v, 0.0)) * 100.0))
	var cols := UIKit.columns(box, 330.0)
	W.kv_table(cols, defs.map(func(d: Dictionary) -> Array: return [d.name, _value_of(farm, d)]))
	W.kv_table(cols, [["Rodziny pszczele", str(hives.size())], ["Rodzaje miodu w Księdze", "%d/%d" % [J.nz(farm.get("honeyTypes"), {}).size(), data.bees.honeyTypes.size()]]])
	if hives.is_empty():
		note(box, "Nie masz jeszcze uli.")
		return
	_h4(box, "Ule")
	var rows: Array = []
	for i in hives.size():
		var h: Dictionary = hives[i]
		var q: Variant = h.get("queen")
		var qd: Variant = J.nz(data.breeds.get("queens"), {}).get(q.get("breed")) if q is Dictionary else null
		rows.append({"id": h.id, "name": "🐝 %d" % (i + 1), "queen": qd.name if qd != null else "–", "strength": pc.call(h.get("strength")), "mood": pc.call(J.nz(h.get("mood"), 0.8)),
			"stores": "%s kg" % J.str(J.round(float(J.nz(h.get("stores"), 0.0)) * 10.0) / 10.0), "honey": "%s kg" % J.str(J.round(Apiary.hive_honey(h) * 10.0) / 10.0),
			"total": "%s kg" % J.str(J.round(float(J.nz(h.get("honeyTotal"), 0.0)) * 10.0) / 10.0),
			"state": "🤒 chore" if float(J.nz(h.get("sickUntil"), 0.0)) > now else "⚠️ rójka" if J.truthy(h.get("swarmAt")) else "zdrowe"})
	_table(box, "hives", [
		{"id": "name", "title": "Ul", "width": 70.0, "sortable": false},
		{"id": "queen", "title": "Matka", "width": 120.0, "sortable": false},
		{"id": "strength", "title": "Siła", "width": 64.0, "align": "right", "sortable": false},
		{"id": "mood", "title": "Nastrój", "width": 74.0, "align": "right", "sortable": false},
		{"id": "stores", "title": "Zapas", "width": 80.0, "align": "right", "sortable": false},
		{"id": "honey", "title": "Miód w ulu", "width": 96.0, "align": "right", "sortable": false},
		{"id": "total", "title": "Miód razem", "width": 100.0, "align": "right", "sortable": false},
		{"id": "state", "title": "Stan", "width": 100.0, "sortable": false},
	], rows, func(r: Dictionary, c: String) -> Variant:
		if c == "name":
			return _link(r.name, false, "apiary", {"hiveId": r.id})
		var l := _txt(r[c])
		if c in ["strength", "mood", "stores", "honey", "total"]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		return l)


func _orchard(box: VBoxContainer, farm: Dictionary, defs: Array) -> void:
	var trees: Array = J.nz(farm.get("trees"), [])
	W.kv_table(box, defs.map(func(d: Dictionary) -> Array: return [d.name, "%s %s" % [_value_of(farm, d), d.get("unit", "")]]))
	if trees.is_empty():
		note(box, "Nie masz jeszcze drzew.")
		return
	var rows: Array = []
	for t in trees:
		var K: Variant = Orchard.tree_kind(data, t.kind)
		var fruit := float(J.nz(t.get("fruit"), 0.0))
		rows.append({"id": t.id, "name": "%s %s%s" % [K.icon if K != null else "🌳", K.name if K != null else str(t.kind), " (stare)" if J.truthy(t.get("old")) else ""],
			"age": "%s dni" % J.str(floorf(float(t.age))), "fruit": ("%s kg" % J.str(J.round(fruit))) if fruit > 0.0 else "–",
			"state": "🧺 dojrzałe" if J.truthy(Orchard.is_ripe(t)) else ("dojrzewa %s%%" % J.str(J.round(float(J.nz(t.get("ripe"), 0.0)) * 100.0))) if fruit > 0.0 else "zebrane" if J.truthy(t.get("picked")) else "–"})
	_table(box, "trees", [
		{"id": "name", "title": "Drzewo", "width": 190.0, "sortable": false},
		{"id": "age", "title": "Wiek", "width": 80.0, "align": "right", "sortable": false},
		{"id": "fruit", "title": "Owoce", "width": 80.0, "align": "right", "sortable": false},
		{"id": "state", "title": "Stan", "width": 140.0, "sortable": false},
	], rows, func(r: Dictionary, c: String) -> Variant:
		if c == "name":
			return _link(r.name, false, "orchard", {"treeId": r.id})
		var l := _txt(r[c])
		if c in ["age", "fruit"]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		return l)
