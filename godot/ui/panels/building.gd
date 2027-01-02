extends UIPanel
## Okno budynku gracza (src/ui/panels/barn.js):
## - obora / chlewik / zagroda świnki: żłób, woda, czystość, obornik, dojenie, rozród, lista zwierząt, zakup, rozbudowa
##   (+ resztki od sąsiadów dla świnki, + sekcja automatyki);
## - stodoła / spichlerz / piwniczka: zapasy i pojemność;
## - klatki królików, ule i pawilon, szklarnia, stoisko mają własne okna – to okno je otwiera zamiast siebie.
## args: {id} – id budynku.

const Why := preload("res://ui/why.gd")
const C := preload("res://ui/panels/p2_common.gd")

var mode := "" # "shed" | "store" | "plain" | "missing" | "redirect"
var sig := ""
var tabs: VBoxContainer
var care: VBoxContainer
## Części zakładki „Opieka”: żłób i pasza, resztki, rozród, dojenie (każda odświeża się osobno).
var care_boxes := {}
var head: Label
## Żłób, woda, czystość: {"trough"|"water"|"dirt": wiersz z C.care_row} + przyciski.
var bars := {}
var water_btn: Button
var clean_btn: Button
var animals: VBoxContainer
var shop: VBoxContainer
var upgrade: VBoxContainer
var store_box: VBoxContainer
var dev: Control


func _b() -> Variant:
	return Livestock.find_building(player, args.get("id"))


func title() -> String:
	var b: Variant = _b()
	if b == null:
		return "Budynek"
	var def: Dictionary = data.buildings.get(b.type, {})
	if mode == "plain":
		return str(def.get("name", "Budynek"))
	return "%s %s" % [UITexts.BUILDING_ICONS.get(b.type, str(def.get("icon", "🏠"))), def.get("name", "Budynek")]


func help_key() -> String:
	var b: Variant = _b()
	return str(b.type) if b != null else ""


func object_id() -> String:
	return str(args.get("id", ""))


func width() -> float:
	return 780.0 if mode == "shed" else 470.0


func build(body_box: VBoxContainer) -> void:
	body_box.add_theme_constant_override("separation", 6)
	var b: Variant = _b()
	if b == null:
		mode = "missing"
		note(body_box, "Tego budynku już nie ma.")
		return
	var d := data
	var def: Dictionary = d.buildings.get(b.type, {})
	var sp := C.species_of(d, b.type)
	# etap 5: klatki, ule, szklarnia i stoisko mają własne okna
	var target: Array = []
	if sp == "rabbit":
		var ra := args.duplicate()
		ra["id"] = b.id
		target = ["rabbits", ra]
	elif J.truthy(def.get("colonies")):
		var aa := args.duplicate()
		aa.erase("id")
		aa["buildingId"] = b.id
		target = ["apiary", aa]
	elif J.truthy(def.get("workshop")):
		target = ["workshop", {"id": b.id}]
	elif b.type == "greenhouse":
		target = ["garden", {"coverId": b.id}]
	elif b.type == "roadStand":
		target = ["stand", {}]
	if not target.is_empty():
		mode = "redirect"
		note(body_box, "Otwieram…")
		ui.open_panel.call_deferred(target[0], target[1])
		return
	if sp != "":
		mode = "shed"
		_build_shed(body_box, b)
	elif def.get("store") != null:
		mode = "store"
		store_box = VBoxContainer.new()
		store_box.add_theme_constant_override("separation", 6)
		body_box.add_child(store_box)
	else:
		mode = "plain"
		note(body_box, "Ten budynek nie ma nic do ustawienia.")


func _build_shed(body_box: VBoxContainer, b: Dictionary) -> void:
	care = VBoxContainer.new()
	care.add_theme_constant_override("separation", 6)
	care.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_bars(b.id)
	for k in ["feed", "scraps", "bull", "milk"]:
		care_boxes[k] = VBoxContainer.new()
		care_boxes[k].visible = k == "feed" # puste części nie robią dziur w oknie
		care.add_child(care_boxes[k])
	var care_tab := UIKit.columns(null, 300.0)
	care_tab.add_child(care)
	var dev_box := VBoxContainer.new()
	dev_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	care_tab.add_child(dev_box)
	dev = C.device_section(self, dev_box, b.id) # etap 5.1: sprzęt automatyzujący
	animals = VBoxContainer.new()
	animals.add_theme_constant_override("separation", 5)
	shop = VBoxContainer.new()
	shop.add_theme_constant_override("separation", 6)
	upgrade = VBoxContainer.new()
	upgrade.add_theme_constant_override("separation", 6)
	tabs = UIKit.tabs([
		{"id": "care", "label": "🧺 Opieka", "body": care_tab},
		{"id": "animals", "label": "🐾 Zwierzęta", "body": animals},
		{"id": "buy", "label": "🛒 Zakup", "body": shop},
		{"id": "build", "label": "🔨 Rozbudowa", "body": upgrade},
	], Callable(), str(args.get("tab", "")))
	body_box.add_child(tabs)


func refresh() -> void:
	if mode == "missing" or mode == "redirect" or mode == "plain":
		return
	var b: Variant = _b()
	if b == null:
		close()
		return
	if mode == "shed":
		_refresh_shed(b)
	elif mode == "store":
		_refresh_store(b)


# ---------- obora, chlewik, zagroda świnki ----------

func _refresh_shed(b: Dictionary) -> void:
	C.refresh_devices(dev)
	var st := state
	var d := data
	var farm := player
	var sp := C.species_of(d, b.type)
	var L: Dictionary = d.livestock[sp]
	var list: Array = Livestock.beasts_in(farm, b.id)
	var def: Dictionary = Livestock.building_def(d, b)
	var win: Variant = Livestock.milking_window(st, d)
	var cash := floorf(float(farm.cash))
	var owned: Variant = farm.get("development", {}).get("owned")
	if shown(care):
		_refresh_care(st, d, farm, b, sp, L, list, def, win)
	if shown(animals):
		_refresh_animals(st, d, farm, b, list)
	part("shop", shop, [b.level, Livestock.occupancy(farm, b.id), cash, farm.level, owned], _render_shop.bind(d, farm, b, sp, def))
	part("upgrade", upgrade, [b.level, cash, farm.level, owned], _render_upgrade.bind(d, farm, b))


func _render_upgrade(d: Dictionary, farm: Dictionary, b: Dictionary) -> void:
	UIKit.clear(upgrade)
	C.upgrade_row(self, upgrade, d, farm, b)
	var bid: String = b.id
	buttons(upgrade).add_child(button("👀 Pokaż budynek", func() -> void: C.focus(ui, bid, 26.0), "small"))


## Żłób, woda i czystość – zmieniają się co chwilę, więc raz zbudowane tylko dostają nowe liczby.
func _build_bars(bid: String) -> void:
	head = note(care, "")
	var box := UIKit.boxed(care, "Inset")
	var cl := VBoxContainer.new()
	cl.add_theme_constant_override("separation", 6)
	box.add_child(cl)
	water_btn = button("💧 Nalej wody", func() -> void: dispatch({"type": "waterBuilding", "buildingId": bid}), "small")
	clean_btn = button("🧹 Posprzątaj", func() -> void: dispatch({"type": "cleanBuilding", "buildingId": bid}), "small")
	bars["trough"] = C.care_row(cl, "🍽️", "", 0.0)
	bars["water"] = C.care_row(cl, "💧", "", 0.0, "water", water_btn)
	bars["dirt"] = C.care_row(cl, "🧹", "", 0.0, "clean", clean_btn)


func _set_bar(id: String, text: String, value: float, cls: String) -> void:
	var mid: Node = (bars[id] as Node).get_child(1)
	UIKit.set_text(mid.get_child(0), text)
	UIKit.set_meter(mid.get_child(1), value, C.meter_variant(cls))


func _refresh_care(st: Dictionary, d: Dictionary, farm: Dictionary, b: Dictionary, sp: String, L: Dictionary, list: Array, def: Dictionary, win: Variant) -> void:
	var need := Livestock.daily_need(d, farm, b)
	var cap := Livestock.trough_capacity(d, b)
	var trough := float(b.get("trough", 0.0))
	var water_v := float(b.get("water", 0.0))
	var dirt := float(b.get("dirt", 0.0))
	var manure := float(b.get("manure", 0.0))
	var occ := Livestock.occupancy(farm, b.id)
	var capacity := float(def.capacity)
	var reserved := capacity - occ - Capacity.free_places(d, farm, b)
	var crowded := Capacity.is_nearly_full(d, farm, b)
	UIKit.set_text(head, "%s zwierząt · miejsca: %s/%s%s%s" % [J.str(float(list.size())), J.str(occ), J.str(capacity),
		(" (+%s zarezerwowane dla młodych w drodze)" % J.str(reserved)) if reserved > 0.0 else "",
		" – CIASNO: zwierzęta częściej chorują, a młode mogą się nie zmieścić. Sprzedaj część albo rozbuduj." if crowded else ""])
	head.theme_type_variation = "NoteWarn" if crowded else "Note"
	_set_bar("trough", "Żłób: %s / %s porcji (dzienne potrzeby ok. %s)%s" % [J.str(J.round(trough * 10.0) / 10.0), J.str(cap), J.str(J.round(need * 10.0) / 10.0),
		(" · jakość %s%%" % J.str(J.round(float(J.nz(b.get("troughQ"), 1.0)) * 100.0))) if trough > 0.0 else ""], trough / maxf(1.0, cap), "low" if trough < need else "")
	_set_bar("water", "Woda: %s%%" % J.str(J.round(water_v * 100.0)), water_v, "low" if water_v < 0.3 else "water")
	UIKit.gate(water_btn, [Why.when(water_v >= 0.999, "Poidło jest pełne.")])
	_set_bar("dirt", "Czystość: %s%%%s" % [J.str(J.round((1.0 - dirt) * 100.0)), (" · obornik do wywiezienia: %s" % J.str(floorf(manure))) if manure >= 1.0 else ""],
		1.0 - dirt, "bad" if dirt > 0.5 else "clean")
	UIKit.set_text(clean_btn, "🧹 Posprzątaj%s" % ((" (+%s obornika)" % J.str(floorf(manure))) if manure >= 1.0 else ""))

	var feeds: Array = [] # [towar, ile mam, ile nasypać, czy jest miejsce]
	for e in J.entries(L.feeds):
		if e[0] == "scraps":
			continue # resztki od sąsiadów nie leżą w magazynie – odbiera się je osobnym przyciskiem
		var value := float(e[1].value)
		var have := floorf(float(farm.inventory.get(e[0], 0.0)))
		var room := maxf(0.0, cap - trough)
		var want := maxf(need * 1.5 - trough, value)
		feeds.append([e[0], have, maxf(1.0, minf(have, ceilf(minf(room, want) / value))), room >= value * 0.5])
	part("feed", care_boxes.feed, feeds, _render_feed.bind(d, b, sp, L, feeds))
	if sp == "pig":
		care_boxes.scraps.visible = Progression.is_unlocked(d, farm, "scraps")
		part("scraps", care_boxes.scraps, [farm.get("scraps"), (farm.get("beds", []) as Array).size(), farm.get("development", {}).get("owned")], _scraps_section.bind(st, d, farm, b))
	if sp == "cow":
		var bull := list.any(func(a: Dictionary) -> bool: return a.role == "bull")
		care_boxes.bull.visible = bull
		part("bull", care_boxes.bull, [bull, b.get("breeding"), Capacity.free_places(d, farm, b) < 1.0], _bull_section.bind(d, farm, b, bull))
		var n := 0.0
		if win != null:
			n = float(list.filter(func(a: Dictionary) -> bool: return Livestock.is_lactating(a) and not J.truthy((a.get("milked", {}) as Dictionary).get(win.id))).size())
		care_boxes.milk.visible = true
		part("milk", care_boxes.milk, [win != null, n, J.round(float(farm.inventory.get("milk", 0.0)) * 10.0), Machines.has_tool(farm, "milker")], _render_milk.bind(d, farm, b, win != null, n))


func _render_feed(d: Dictionary, b: Dictionary, sp: String, L: Dictionary, feeds: Array) -> void:
	UIKit.clear(care_boxes.feed)
	var bid: String = b.id
	var fs := section("Nasyp do żłobu", care_boxes.feed)
	var frow := buttons(fs)
	for x in feeds:
		var item: String = x[0]
		var qty: float = x[2]
		var f: Dictionary = L.feeds[item]
		var bt := button("%s ×%s (masz %s)" % [UITexts.item_label(d, item), J.str(qty), J.str(x[1])],
			func() -> void: dispatch({"type": "feedTrough", "buildingId": bid, "item": item, "qty": qty}), "tiny",
			"1 %s = %s porcji, jakość %s%%" % ["worek" if item == "feed" else "jednostka", J.str(f.value), J.str(J.round(float(f.quality) * 100.0))])
		UIKit.gate(bt, [Why.when(float(x[1]) < 1.0, "Nie masz tego w magazynie."), Why.when(not x[3], "Żłób jest pełny.")])
		frow.add_child(bt)
	note(fs, "Krowy jedzą siano i kiszonkę (wiosną–jesienią pasą się też na łące). Lepsza pasza = więcej mleka." if sp == "cow"
		else "Świnie jedzą zboże, ziemniaki, kiszonkę i paszę. Im lepsza pasza, tym szybciej przybierają.")


func _render_milk(d: Dictionary, farm: Dictionary, b: Dictionary, open: bool, n: float) -> void:
	UIKit.clear(care_boxes.milk)
	var bid: String = b.id
	var milk_btn := button(("🥛 Wydój (%s %s)" % [J.str(n), "krowa" if n == 1.0 else "krów"]) if open else "🥛 Dojenie: 5–10 i 16–21", func() -> void:
		var r := dispatch({"type": "milk", "buildingId": bid})
		if r.get("ok", false) and not (r.get("events", []) as Array).is_empty():
			var ev: Dictionary = r.events[0]
			toast("🥛 Udój: %s l od %s krów." % [J.str(ev.get("liters", 0.0)), J.str(ev.get("cows", 0.0))], "good", 2500), "primary small")
	UIKit.gate(milk_btn, ["Krowy doi się rano (5–10) i po południu (16–21)."] if not open else [Why.when(n == 0.0, "Wszystkie krowy są już wydojone albo żadna nie daje teraz mleka.")])
	var ms := section("Dojenie", care_boxes.milk)
	buttons(ms).add_child(milk_btn)
	note(ms, "%sMleko: %s l w bańkach – wóz ze zlewni zabiera je codziennie o %s. Mleko psuje się po dobie." % [
		"🤖 Dojarka doi sama pół godziny po rozpoczęciu dojenia. " if Machines.has_tool(farm, "milker") else "",
		J.str(J.round(float(farm.inventory.get("milk", 0.0)) * 10.0) / 10.0), UITexts.clock_text(float(d.town.dairy.truckHour))])


## Etap 5: resztki kuchenne od sąsiadów dla świnki – wiadra przy domach, odbiór jednym przyciskiem.
func _scraps_section(st: Dictionary, d: Dictionary, farm: Dictionary, b: Dictionary) -> void:
	UIKit.clear(care_boxes.scraps)
	if not Progression.is_unlocked(d, farm, "scraps"):
		return
	var S: Dictionary = d.livestock.scraps
	var sc: Variant = farm.get("scraps")
	var n := float(sc.get("buckets", 0.0)) if sc is Dictionary else 0.0
	var bid: String = b.id
	var go := button("🪣 Zbierz wszystkie (%s)" % J.str(n), func() -> void:
		var r := dispatch({"type": "collectScraps", "buildingId": bid})
		if r.get("ok", false) and not (r.get("events", []) as Array).is_empty():
			var ev: Dictionary = r.events[0]
			toast("🪣 Zebrano %s wiader resztek – świnka ma ucztę!%s" % [J.str(ev.get("buckets", 0.0)), " Sąsiedzi zadowoleni (+reputacja)." if J.truthy(ev.get("rep")) else ""], "good"), "primary small")
	UIKit.gate(go, [Why.when(n == 0.0, "Wiadra są puste. Sąsiedzi wystawią nowe resztki jutro.")])
	var per := {}
	var order: Array = []
	if sc is Dictionary:
		for h in sc.get("houses", []):
			var k := J.str(h)
			if not per.has(k):
				order.append(h)
			per[k] = int(per.get(k, 0)) + 1
	var who: Array = []
	for h in order:
		var k: int = per[J.str(h)]
		who.append("%s%s" % [C.house_name(st, h), (" ×%d" % k) if k > 1 else ""])
	var s := section("🪣 Resztki od sąsiadów", care_boxes.scraps)
	if n > 0.0:
		note(s, "Czeka %s %s: %s. Darmowa pasza i lepsza reputacja! (Możesz też stuknąć wiadro przy domu na mapie.)" % [J.str(n), "wiadro" if n == 1.0 else ("wiadra" if n < 5.0 else "wiader"), ", ".join(who)])
	else:
		note(s, "Sąsiedzi wystawiają wiadra z resztkami rano (od %s:00) i po obiedzie (%s:00). Niezabrane do %s:00 przepadają." % [J.str(S.readyHour), J.str(S.lunchHour), J.str(S.goneHour)])
	var row := buttons(s)
	row.add_child(go)
	if (farm.get("beds", []) as Array).any(func(x: Dictionary) -> bool: return J.truthy(x.get("patch"))):
		row.add_child(button("🥔 Zagonek ziemniaków", func() -> void: ui.open_panel("garden"), "small"))


## Etap 5.1: byk w oborze – „Oddziel byka” / „Wpuść byka do krów” (b.breeding), informacja o wstrzymanym rozrodzie.
func _bull_section(d: Dictionary, farm: Dictionary, b: Dictionary, bull: bool) -> void:
	UIKit.clear(care_boxes.bull)
	if not bull:
		return
	var paired: bool = b.get("breeding") != false
	var bid: String = b.id
	var toggle := button("🚧 Oddziel byka" if paired else "💕 Wpuść byka do krów", func() -> void: dispatch({"type": "setBreeding", "buildingId": bid, "on": not paired}),
		"small" if paired else "primary small")
	var full := Capacity.free_places(d, farm, b) < 1.0
	var s := section("Rozród", care_boxes.bull)
	var txt := "💕 Byk chodzi z krowami – krowy cielą się same, gdy jest miejsce na cielę."
	if not paired:
		txt = "🚧 Byk oddzielony – krowy nie zacielą się same (inseminacja dalej działa)."
	elif full:
		txt = "🚫 Obora pełna – rozród wstrzymany: na cielę nie ma miejsca."
	note(s, txt, "NoteWarn" if paired and full else "Note")
	buttons(s).add_child(toggle)


func _refresh_animals(st: Dictionary, d: Dictionary, farm: Dictionary, b: Dictionary, list: Array) -> void:
	var others: Array = (farm.buildings as Array).filter(func(x: Dictionary) -> bool: return x.type == b.type and x.id != b.id)
	var town_open := Town.is_town_open(st, d)
	var ids: Array = others.map(func(x: Dictionary) -> String: return x.id)
	var items: Array = []
	if list.is_empty():
		items.append(["none", "", func() -> Control: return UIKit.para("Pusto. Kup zwierzęta w zakładce „Zakup”.", "Note")])
	for a in list:
		items.append([a.id, [a.role, a.get("name"), J.round(float(J.nz(a.get("weight"), 0.0))), Livestock.is_beast_sick(st, a), a.get("pregnantDays"), a.get("hungry"), a.get("nurseDays"),
			Livestock.is_lactating(a), J.round(float(J.nz(a.get("yieldToday"), 0.0)) * 10.0), J.round(Livestock.beast_sale_price(st, d, a)), town_open, ids], _beast_row.bind(st, d, farm, a, others, town_open)])
	var foot := ("Skup żywca w miasteczku czynny. Cena tucznika: %s/kg." % UITexts.zl(st.town.get("pigPrice", 0.0))) if town_open else "Skup żywca w miasteczku jest teraz zamknięty (7:00–17:00, bez niedziel)."
	items.append(["foot", foot, func() -> Control: return UIKit.para(foot, "Note")])
	row_list("animals", animals, items)


func _beast_row(st: Dictionary, d: Dictionary, farm: Dictionary, a: Dictionary, others: Array, town_open: bool) -> Control:
	var br: Dictionary = J.nz(Livestock.beast_breed(d, a.breed), {})
	var sick := Livestock.is_beast_sick(st, a)
	var bits: Array = []
	if a.species == "cow" and a.role == "cow":
		bits.append(("🥛 ok. %s l/dzień" % J.str(J.round(float(J.nz(a.get("yieldToday"), 0.0)) * 10.0) / 10.0)) if Livestock.is_lactating(a) else "zasuszona")
	if a.species == "pig":
		var wgt := float(J.nz(a.get("weight"), 0.0))
		var target := float(d.livestock.pig.targetWeight)
		if a.role == "fattener":
			bits.append("⚖️ %s / %s kg%s" % [J.str(J.round(wgt)), J.str(target), " – gotowy do sprzedaży!" if wgt >= target else ""])
		else:
			bits.append("⚖️ %s kg" % J.str(J.round(wgt)))
	var preg: Variant = a.get("pregnantDays")
	if preg != null:
		bits.append("🤰 %s (%s d)" % ["cielna" if a.species == "cow" else "prośna", J.str(preg)])
	if a.role == "piglet" and float(J.nz(a.get("nurseDays"), 0.0)) > 0.0:
		bits.append("ssie matkę jeszcze %s d" % J.str(a.nurseDays))
	if sick:
		bits.append("🤒 chora")
	if float(J.nz(a.get("hungry"), 0.0)) > 0.0:
		bits.append("😟 głodna")
	var aid: String = a.id
	var btns: Array = []
	var price := Livestock.beast_sale_price(st, d, a)
	if price > 0.0:
		var sell := button("Sprzedaj (%s)" % UITexts.zl(price), func() -> void: dispatch({"type": "sellLivestock", "animalId": aid}), "tiny",
			"Skup żywca w miasteczku")
		UIKit.gate(sell, [Why.when(not town_open, UITexts.error_text("townClosed"))])
		btns.append(sell)
	if (a.role == "cow" or a.role == "sow") and preg == null:
		var L: Dictionary = d.livestock[a.species]
		var cost := float(J.nz(L.get("inseminationCost") if a.species == "cow" else L.get("boarServiceCost"), 0.0))
		var nm: String = str(a.get("name", ""))
		btns.append(button(("Inseminacja (%s)" % UITexts.zl(cost)) if a.species == "cow" else ("Knur (%s)" % UITexts.zl(cost)), func() -> void:
			var r := dispatch({"type": "breedAnimal", "animalId": aid})
			if r.get("ok", false) and not (r.get("events", []) as Array).is_empty():
				var ev: Dictionary = r.events[0]
				if J.truthy(ev.get("success")):
					toast("💕 %s – udało się! Młode za ok. %s dni." % [nm, J.str(ev.get("days", 0.0))], "good")
				else:
					toast("%s – tym razem się nie udało." % nm, "warn"), "tiny"))
	if sick:
		var vet := float(J.nz(d.livestock[a.species].get("vetPrice"), d.livestock.cow.vetPrice))
		btns.append(button("💉 Weterynarz (%s)" % UITexts.zl(vet), func() -> void: dispatch({"type": "vetLivestock", "animalId": aid}), "tiny"))
	for o in others:
		var oid: String = o.id
		btns.append(button("➡️ do %s %d" % [str(d.buildings[o.type].name).to_lower(), (farm.buildings as Array).find(o) + 1],
			func() -> void: dispatch({"type": "moveLivestock", "animalId": aid, "buildingId": oid}), "tiny"))

	# wiersz: kropka w kolorze rasy, imię, stan, przyciski; 🔎 = karta zwierzęcia
	var card := UIKit.boxed(null, "Inset")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(16, 16)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var colors: Variant = br.get("colors")
	var col := Color(str(colors.get("body", "#dddddd"))) if colors is Dictionary else Color("#dddddd")
	var dsb := UITheme.box(col, 8, 2, Color(0.3, 0.2, 0.1, 0.35), Vector4.ZERO)
	dot.add_theme_stylebox_override("panel", dsb)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)
	var txt := VBoxContainer.new()
	txt.add_theme_constant_override("separation", 0)
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(txt)
	txt.add_child(UIKit.rich("[b]%s[/b] – %s, %s" % [UITexts.bb(a.get("name", "")), UITexts.ROLE_NAMES.get(a.role, a.role), UITexts.bb(br.get("name", ""))]))
	if not bits.is_empty():
		txt.add_child(UIKit.para(" · ".join(bits), "NoteWarn" if sick else "Small"))
	var bf := HFlowContainer.new()
	bf.alignment = FlowContainer.ALIGNMENT_END
	bf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bf.size_flags_stretch_ratio = 0.8
	for x in btns:
		bf.add_child(x)
	row.add_child(bf)
	var card_btn := UIKit.button("🔎", func() -> void: ui.open_panel("beast", {"id": aid}), "ghost tiny", "Karta zwierzęcia")
	card_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(card_btn)
	return card


func _render_shop(d: Dictionary, farm: Dictionary, b: Dictionary, sp: String, def: Dictionary) -> void:
	UIKit.clear(shop)
	var S: Dictionary = d.livestock.shop
	var offers: Array = []
	if sp == "cow":
		for e in J.entries(S.cow):
			offers.append({"kind": "cow", "breed": e[0], "price": e[1], "unlock": "cowshed"})
		offers.append({"kind": "bull", "breed": "holstein", "price": S.bull, "unlock": "bull"})
	else:
		var pig_unlock := "pigsty" if Progression.is_unlocked(d, farm, "pigsty") else "pigPen"
		for e in J.entries(S.piglet):
			offers.append({"kind": "piglet", "breed": e[0], "price": e[1], "unlock": pig_unlock})
		for e in J.entries(S.sow):
			offers.append({"kind": "sow", "breed": e[0], "price": e[1], "unlock": "sow"})
	var full := Livestock.occupancy(farm, b.id) >= float(def.capacity)
	if full:
		note(shop, "Budynek jest pełny – rozbuduj go albo postaw drugi.", "NoteWarn")
	var whats := {"cow": "Krowa mleczna", "bull": "Byk (krowy cielą się bez inseminacji)", "piglet": "Warchlak do tuczu", "sow": "Maciora (prosięta)"}
	var bid: String = b.id
	for o in offers:
		var br: Dictionary = J.nz(Livestock.beast_breed(d, o.breed), {})
		var ok := Progression.is_unlocked(d, farm, o.unlock)
		var cmd := {"type": "buyLivestock", "kind": o.kind, "breed": o.breed, "buildingId": bid}
		var bt := action("Kup (%s)" % UITexts.zl(o.price), cmd, "primary small")
		UIKit.gate(bt, [Why.unlock(d, farm, o.unlock), Why.when(full, "Budynek jest pełny. Rozbuduj go albo postaw drugi."), Why.cash(farm, o.price)])
		var extra := ""
		if sp == "cow" and o.kind == "cow":
			extra = "mleko ×%s, cena mleka ×%s" % [J.str(br.get("milk", 1.0)), J.str(br.get("milkPrice", 1.0))]
		elif sp == "pig":
			extra = "przyrost ×%s, cena ×%s" % [J.str(br.get("gain", 1.0)), J.str(br.get("price", 1.0))]
		var extras: Array = []
		if not ok:
			extras.append(UIKit.lock_for(d, o.unlock))
		C.row_card(shop, "%s: %s" % [whats[o.kind], "byk" if o.kind == "bull" else str(br.get("name", o.breed))], extra, [bt], extras,
			"🐂" if o.kind == "bull" else ("🐄" if sp == "cow" else ("🐷" if o.kind == "piglet" else "🐖")))
	note(shop, "Rzadkie rasy (Białogrzbieta, Krasula Miodowa) rodzą się czasem z cieląt rasowych krów – jak u kur.")


# ---------- stodoła, spichlerz, piwniczka ----------

func _refresh_store(b: Dictionary) -> void:
	var d := data
	var farm := player
	var s := JSON.stringify([b, farm.inventory, floorf(float(farm.cash)), farm.level])
	if s == sig:
		return
	sig = s
	UIKit.clear(store_box)
	var def: Dictionary = d.buildings[b.type]
	var cap := Storage.store_capacity(d, farm, b.type)
	var used := Storage.store_used(d, farm, b.type)
	note(store_box, "Wszystkie %s%s i spiżarnia w domu mają wspólne miejsce. Gdy zabraknie miejsca, nadmiar plonu sprzedajesz od razu – taniej." % [str(def.name).to_lower(), "y" if b.type == "barn" else "e"])
	var box := UIKit.boxed(store_box, "Inset")
	box.add_child(C.care_row(null, "📦", "Zajęte: %s / %s" % [J.str(J.round(used)), J.str(J.round(cap))], used / maxf(1.0, cap), "low" if used > cap * 0.9 else ""))
	var s2 := section("W środku", store_box)
	var grid := UIKit.columns(s2, 180.0)
	for item in def.store:
		var chip := UIKit.boxed(grid, "Paper")
		var r := HBoxContainer.new()
		chip.add_child(r)
		var ic := UIKit.label(UITexts.item_icon(d, item))
		ic.add_theme_font_size_override("font_size", 22)
		r.add_child(ic)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.add_child(UIKit.label(UITexts.item_name(d, item), "Small"))
		v.add_child(UIKit.label(UITexts.qty_text(item, float(farm.inventory.get(item, 0.0))), "Bold"))
		r.add_child(v)
	if b.type == "barn":
		note(store_box, "W deszczowe dni siano w drewnianej stodole trochę gnije – murowana chroni lepiej.")
	elif b.type == "cellar":
		note(store_box, "W piwniczce warzywa psują się dużo wolniej niż w domu.")
	var s3 := section("Rozbudowa", store_box)
	C.upgrade_row(self, s3, d, farm, b)
