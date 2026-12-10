extends UIPanel
## Okno „Gospodarstwo” (klawisz G; farm.js): magazyny i śrutownik, mleko, pogoda z prognozą (radio i Krysia),
## ubezpieczenie upraw oraz lista budynków. args: {tab: store | milk | weather | buildings}.
## Magazyny i mleko budowane raz (pola liczbowe nie znikają pod palcem), pogoda i budynki – po zmianie „podpisu”.

const W := preload("res://ui/panels/p4_widgets.gd")

const GROUPS := [
	{"id": "granary", "icon": "🏛️", "name": "Zboże (spichlerz)"},
	{"id": "cellar", "icon": "🚪", "name": "Warzywa (piwniczka)"},
	{"id": "barn", "icon": "🛖", "name": "Pasza objętościowa (stodoła)"},
]
const OTHER := ["feed", "manure", "fertilizer", "fuel"]
const DAYS := ["Jutro", "Pojutrze", "Za 3 dni"]

var tabs: VBoxContainer
var store_box: VBoxContainer
var milk_box: VBoxContainer
var weather_box: VBoxContainer
var buildings_box: VBoxContainer
# magazyny: grupa → {used: Label, meter, items: {item: Label}}
var groups := {}
var item_labels := {}
var mill_note: Label
var mill_has: VBoxContainer
var mill_info: Label
var mill_qty: HBoxContainer
# mleko
var milk_cans: Label
var milk_cows: Label
var milk_info: Label
var reserve: SpinBox
var reserve_now: Label


func title() -> String:
	return "🏡 Gospodarstwo"


func kind() -> String:
	return "farm"


func width() -> float:
	return 860.0


func build(b: VBoxContainer) -> void:
	store_box = VBoxContainer.new()
	milk_box = VBoxContainer.new()
	weather_box = VBoxContainer.new()
	buildings_box = VBoxContainer.new()
	var initial: String = str(args.get("tab", "store")) if args.get("tab") is String else "store"
	tabs = UIKit.tabs([
		{"id": "store", "label": "📦 Magazyny", "body": store_box},
		{"id": "milk", "label": "🥛 Mleko", "body": milk_box},
		{"id": "weather", "label": "🌦️ Pogoda", "body": weather_box},
		{"id": "buildings", "label": "🏠 Budynki", "body": buildings_box},
	], func(_id: String) -> void: refresh(), initial)
	b.add_child(tabs)
	_build_store()
	_build_milk()


# ---------- magazyny ----------

func _inv_chip(parent: Control, item: String) -> void:
	var p := UIKit.chip("")
	var l: Label = p.get_child(0)
	l.add_theme_font_override("font", UITheme.font("bold"))
	parent.add_child(p)
	item_labels[item] = l


func _build_store() -> void:
	var cols := UIKit.columns(store_box, 300.0)
	for g in GROUPS:
		var s := section("%s %s" % [g.icon, g.name], cols)
		var used := note(s, "")
		var m := UIKit.meter(0.0, "", 14.0)
		s.add_child(m)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 5)
		flow.add_theme_constant_override("v_separation", 5)
		s.add_child(flow)
		for item in data.buildings[g.id].store:
			_inv_chip(flow, item)
		groups[g.id] = {"used": used, "meter": m}
	var so := section("Inne", cols)
	var flow2 := HFlowContainer.new()
	flow2.add_theme_constant_override("h_separation", 5)
	flow2.add_theme_constant_override("v_separation", 5)
	so.add_child(flow2)
	for item in OTHER:
		_inv_chip(flow2, item)
	var sm := section("⚙️ Śrutownik", cols)
	mill_note = note(sm, "Śrutownik (miasteczko → Maszyny) zrobi z twojego zboża tanią paszę dla kur i świń.")
	mill_has = VBoxContainer.new()
	sm.add_child(mill_has)
	mill_info = note(mill_has, "")
	mill_qty = UIKit.qty_button("⚙️ Zmiel na paszę", 0.0, func(n: int) -> void: dispatch({"type": "millFeed", "bags": float(n)}), {"value": 5.0})
	mill_has.add_child(mill_qty)
	note(store_box, "Plon, który się nie zmieści, sprzedajesz od razu taniej. Warzywa w domu psują się szybciej niż w piwniczce.")


func _refresh_store(farm: Dictionary) -> void:
	var inv: Dictionary = farm.get("inventory", {})
	for g in GROUPS:
		var cap := Storage.store_capacity(data, farm, g.id)
		var used := Storage.store_used(data, farm, g.id)
		var has := false
		for bd in farm.get("buildings", []):
			if bd.type == g.id:
				has = true
		var e: Dictionary = groups[g.id]
		UIKit.set_text(e.used, "Zajęte %s / %s%s" % [J.str(J.round(used)), J.str(J.round(cap)), "" if has else " (tylko spiżarnia w domu – postaw budynek, żeby zmieścić więcej)"])
		UIKit.set_meter(e.meter, used / maxf(1.0, cap), "MeterLow" if used > cap * 0.9 else "")
	for item in item_labels:
		UIKit.set_text(item_labels[item], "%s: %s" % [UITexts.item_label(data, item), UITexts.qty_text(item, float(J.nz(inv.get(item), 0.0)))])
	var mill := Machines.has_tool(farm, "mill")
	UIKit.set_visible(mill_note, not mill)
	UIKit.set_visible(mill_has, mill)
	if mill:
		var bags := Storage.millable_bags(data, farm)
		UIKit.set_text(mill_info, "Z %s kg zboża (najpierw jęczmień) robisz worek paszy dla kur albo świń. Możesz zmielić: %s worków." % [J.str(data.buildings.storage.millGrainPerBag), J.str(bags)])
		UIKit.qty_update(mill_qty, bags)


# ---------- mleko ----------

func _build_milk() -> void:
	var top := W.framed(milk_box, Color("#f3f7fb"), Color("#c9d9ea"), 12, 2, Vector4(12, 8, 12, 8))
	var tv := VBoxContainer.new()
	top.add_child(tv)
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 10)
	tv.add_child(tr)
	var icon := UIKit.label("🥛")
	icon.add_theme_font_size_override("font_size", 34)
	tr.add_child(icon)
	var tvv := VBoxContainer.new()
	tvv.add_theme_constant_override("separation", 0)
	tr.add_child(tvv)
	milk_cans = UIKit.label("", "Bold")
	milk_cans.add_theme_font_size_override("font_size", 17)
	tvv.add_child(milk_cans)
	milk_cows = UIKit.label("", "Note")
	tvv.add_child(milk_cows)
	milk_info = note(milk_box, "")
	var s := section("Rezerwa na zamówienia", milk_box)
	note(s, "Tyle litrów wóz zostawi – na zamówienia mieszkańców (np. codzienna dostawa dla pani Zosi).")
	var row := UIKit.row(s, 8)
	reserve = SpinBox.new()
	reserve.min_value = 0
	reserve.max_value = 500
	reserve.step = 1
	reserve.suffix = "l"
	reserve.custom_minimum_size.x = 100
	reserve.select_all_on_focus = true
	reserve.value = float(J.nz(player.get("dairyReserve"), 0.0))
	row.add_child(reserve)
	row.add_child(button("Ustaw", func() -> void:
		reserve.apply()
		dispatch({"type": "setDairyReserve", "liters": maxf(0.0, floorf(reserve.value))}), "small"))
	reserve_now = UIKit.label("", "Note")
	reserve_now.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(reserve_now)


func _refresh_milk(farm: Dictionary) -> void:
	var cows: Array = farm.get("livestock", []).filter(func(a: Dictionary) -> bool: return a.species == "cow" and a.role == "cow")
	var lact := 0
	for c in cows:
		if float(J.nz(c.get("lactation"), 0.0)) > 0.0:
			lact += 1
	UIKit.set_text(milk_cans, "W bańkach: %s" % UITexts.qty_text("milk", float(J.nz(farm.inventory.get("milk"), 0.0))))
	UIKit.set_text(milk_cows, "krów dojnych: %d/%d" % [lact, cows.size()])
	UIKit.set_text(milk_info, "Wóz ze zlewni przyjeżdża codziennie o %s i płaci %s/l (rasowe krowy – drożej). Mleko psuje się po %s h." % [
		UITexts.clock_text(data.town.dairy.truckHour), UITexts.zl(Town.dairy_price(state, data)), J.str(data.livestock.cow.milkSpoilHours)])
	UIKit.set_text(reserve_now, "teraz: %s l" % J.str(J.nz(farm.get("dairyReserve"), 0.0)))


# ---------- pogoda ----------

func _render_weather(farm: Dictionary) -> void:
	UIKit.clear(weather_box)
	var types: Dictionary = data.weather.types
	var w := Weather.today_weather(state)
	var wd: Variant = types.get(w.type)
	var today := W.framed(weather_box, Color("#fff8e6"), Color("#ecd9ae"), 14, 2, Vector4(14, 8, 14, 8))
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 12)
	today.add_child(tr)
	var big := UIKit.label(wd.icon if wd != null else "❔")
	big.add_theme_font_size_override("font_size", 44)
	tr.add_child(big)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tr.add_child(tv)
	var tl := UIKit.label("Dziś: " + UITexts.weather_text(data, w), "Bold")
	tl.add_theme_font_size_override("font_size", 17)
	tv.add_child(tl)
	tv.add_child(UIKit.para(str(wd.get("desc", "")) if wd != null else "", "Note"))
	weather_box.add_child(UIKit.spacer(6))
	var cols := UIKit.columns(weather_box, 330.0)
	var s := section("📻 Prognoza (radio i plotki u Krysi)", cols)
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 6)
	s.add_child(fr)
	var fc := Weather.forecast_for(state, data, farm)
	for i in fc.size():
		var f: Dictionary = fc[i]
		var fd: Variant = types.get(f.type)
		var acc: float = f.accuracy
		var card := W.framed(fr, Color("#fff8e6"), Color("#ecd9ae") if acc >= 0.6 else Color("#e8dcc6"), 12, 2, Vector4(6, 6, 6, 6))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		card.add_child(v)
		var d1 := UIKit.label(DAYS[i] if i < DAYS.size() else "Dzień %s" % J.str(f.day), "Small")
		d1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(d1)
		var ic := UIKit.label(fd.icon if fd != null else "❔")
		ic.add_theme_font_size_override("font_size", 32)
		ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(ic)
		var nm := UIKit.para((fd.name if fd != null else str(f.type)) + (" + grad!" if J.truthy(f.get("hail")) else ""), "Bold")
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 13)
		v.add_child(nm)
		var m := UIKit.meter(acc, "MeterBlue", 6.0)
		v.add_child(m)
		var pc := UIKit.label("pewność %s%%" % J.str(J.round(acc * 100.0)), "Note")
		pc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(pc)
	note(s, "Im dalej, tym mniej pewnie. Umiejętność „Nos do pogody” w drzewku Pole poprawia trafność.")
	var cal := GameTime.calendar_of(state.time.minute, data)
	var si := section("🛡️ Ubezpieczenie upraw", cols)
	var ins: Dictionary = data.weather.insurance
	var insured := FarmTick.is_insured(state, data, farm)
	if insured:
		note(si, "Uprawy ubezpieczone do końca tej pory roku (%s)." % str(cal.season.name).to_lower(), "NoteGood")
	else:
		note(si, "Nie ubezpieczone. Koszt: %s na porę roku – zwraca %s%% strat po gradzie, przymrozku i suszy." % [UITexts.zl(ins.pricePerSeason), J.str(J.round(ins.payout * 100.0))])
	if not insured and Progression.is_unlocked(data, farm, "field"):
		buttons(si).add_child(action("Ubezpiecz", {"type": "buyInsurance"}, "primary small"))


# ---------- budynki ----------

## Krótki opis budynku na liście (etap 5: klatki, ule, szklarnia, stoisko nie mają „pojemności”).
func _building_note(farm: Dictionary, b: Dictionary, def: Dictionary, n: int) -> String:
	var D: Dictionary = data.buildings[b.type]
	if D.get("species") != null:
		return "%d/%s zwierząt" % [n, J.str(def.get("capacity"))]
	if D.get("colonies") != null:
		var k := 0
		for h in farm.get("hives", []):
			if h.get("buildingId") == b.id:
				k += 1
		return "rodzin: %d/%s" % [k, J.str(D.colonies)]
	if def.get("beds") != null:
		return "%d grządki pod folią" % (def.beds as Array).size()
	if def.get("slots") != null:
		return "%s miejsca na ladzie" % J.str(def.slots)
	return ("pojemność %s" % J.str(def.capacity)) if def.get("capacity") != null else ""


func _render_buildings(farm: Dictionary) -> void:
	UIKit.clear(buildings_box)
	var list: Array = farm.get("buildings", [])
	if list.is_empty():
		note(buildings_box, "Nie masz jeszcze budynków gospodarskich. Obora, chlewik, stodoła, spichlerz i piwniczka – w oknie Budowa (B).")
		return
	var cols := UIKit.columns(buildings_box, 330.0)
	cols.set("v_gap", 6.0)
	for b in list:
		var def: Dictionary = Livestock.building_def(data, b)
		var n := Livestock.beasts_in(farm, b.id).size()
		var row := W.framed(cols, Color("#fff8ea"), Color("#ecdcbc"), 12, 1, Vector4(10, 6, 8, 6))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		row.add_child(h)
		var ic := UIKit.label(UITexts.BUILDING_ICONS.get(b.type, "🏠"))
		ic.add_theme_font_size_override("font_size", 26)
		h.add_child(ic)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 0)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(tv)
		tv.add_child(UIKit.para(str(def.get("name", b.type)), "Bold"))
		tv.add_child(UIKit.para(_building_note(farm, b, def, n), "Note"))
		var id: String = b.id
		var bt := button("Otwórz", func() -> void: ui.open_panel("building", {"id": id}), "primary small")
		bt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(bt)
		var look := button("👀", func() -> void:
			ui.windows.close()
			if ui.view != null and ui.view.has_method("focus_on"):
				ui.view.focus_on(id, 26.0), "small", "Pokaż na mapie")
		look.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(look)


func refresh() -> void:
	var farm := player
	if farm.is_empty() or tabs == null:
		return
	match tabs.get("current"):
		"store":
			_refresh_store(farm)
		"milk":
			_refresh_milk(farm)
		"weather":
			var cal := GameTime.calendar_of(state.time.minute, data)
			var w: Dictionary = state.get("weather", {})
			if changed("weather", [w.get("today"), w.get("ahead"), farm.get("insurance"), farm.get("level"), cal.day, J.str(farm.get("development", {}).get("owned"))]):
				_render_weather(farm)
		"buildings":
			var sig: Array = []
			for b in farm.get("buildings", []):
				sig.append([b.id, b.type, b.get("level"), Livestock.beasts_in(farm, b.id).size()])
			if changed("buildings", [sig, farm.get("hives", []).size()]):
				_render_buildings(farm)
