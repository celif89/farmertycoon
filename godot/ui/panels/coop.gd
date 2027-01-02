extends UIPanel
## Okno kurnika (src/ui/panels/coop.js) – zakładki: Opieka (gniazdo, karmnik, woda, czystość + ⚙️ Automatyka),
## Zwierzęta (lista kur z przeniesieniem i sprzedażą), Hodowla (koguty, prześwietlanie, wylęg), Rozbudowa (poziom, ocieplenie).
## args: {id: id kurnika, tab?: "care" | "animals" | "breed" | "build"}

const Why := preload("res://ui/why.gd")
const K := preload("res://ui/panels/p1_kit.gd")
const AutomationSection := preload("res://ui/panels/automation_section.gd")

var status_line: Label
var t: VBoxContainer
var dev: Control
# opieka
var nest_count: Label
var collect_btn: Button
var eggs_row: HFlowContainer
var nest_note: Label
var feed: Dictionary
var fill_one: Button
var fill_all: Button
var water: Dictionary
var water_btn: Button
var clean: Dictionary
var clean_btn: Button
var care_note: Label
# zwierzęta
var animals_title: Label
var list: VBoxContainer
# hodowla
var rooster_info: Label
var rooster_btn: Button
var breed_info: Label
var candle_btn: Button
var brood_btn: Button
var inc_btn: Button
var hatch_note: Label
# rozbudowa
var upgrade_info: VBoxContainer
var upgrade_btn: Button
var insulate_btn: Button


func _coop() -> Variant:
	return SimState.find_coop(player, args.get("id"))


func title() -> String:
	var c: Variant = _coop()
	if c == null or Game.sim == null:
		return "🐔 Kurnik"
	var lvl: Dictionary = SimState.coop_level_def(data, c)
	var coops: Array = player.coops
	return "🐔 %s%s" % [("Kurnik %d: " % (coops.find(c) + 1)) if coops.size() > 1 else "", lvl.name]


func kind() -> String:
	return "coop:%s" % str(args.get("id"))


func object_id() -> String:
	return str(args.get("id", ""))


func width() -> float:
	return 720.0


## Pasek z opisem (woda / czystość / karmnik): ikona, tekst nad paskiem, przyciski po prawej.
func _meter_row(parent: Control, icon: String, tip: String, variant: String) -> Dictionary:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	parent.add_child(r)
	var ic := K.big_icon(icon, 20, 28)
	ic.tooltip_text = tip
	ic.mouse_filter = Control.MOUSE_FILTER_STOP
	r.add_child(ic)
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 2)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(mid)
	var text := UIKit.para("", "Small")
	mid.add_child(text)
	var bar := UIKit.meter(0.0, variant, 12.0)
	mid.add_child(bar)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 4)
	btns.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(btns)
	return {"text": text, "bar": bar, "btns": btns}


func build(b: VBoxContainer) -> void:
	var id: String = str(args.get("id"))
	status_line = note(b, "", "NoteWarn")
	status_line.visible = false

	# ---------- Opieka ----------
	var care := VBoxContainer.new()
	var cols := UIKit.columns(care, 300.0)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	var nest_row := UIKit.row(left, 8)
	var nl := UIKit.label("🪺 W gnieździe:")
	nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nest_row.add_child(nl)
	nest_count = UIKit.label("", "Bold")
	nest_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nest_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nest_row.add_child(nest_count)
	collect_btn = K.act(self, "🥚 Zbierz", {"type": "collectEggs", "coopId": id}, "primary")
	nest_row.add_child(collect_btn)
	eggs_row = HFlowContainer.new()
	eggs_row.add_theme_constant_override("h_separation", 3)
	eggs_row.add_theme_constant_override("v_separation", 3)
	left.add_child(eggs_row)
	nest_note = note(left, "")
	var box := UIKit.boxed(left, "Inset")
	var care_list := VBoxContainer.new()
	care_list.add_theme_constant_override("separation", 8)
	box.add_child(care_list)
	feed = _meter_row(care_list, "🌾", "Karmnik", "")
	fill_one = K.act(self, "+1 worek", {"type": "fillFeeder", "coopId": id, "bags": 1.0}, "primary small")
	fill_all = K.act(self, "do pełna", {"type": "fillFeeder", "coopId": id}, "small")
	feed.btns.add_child(fill_one)
	feed.btns.add_child(fill_all)
	water = _meter_row(care_list, "💧", "Poidło", "MeterBlue")
	water_btn = K.act(self, "Nalej", {"type": "refillWater", "coopId": id}, "primary small")
	water.btns.add_child(water_btn)
	clean = _meter_row(care_list, "🧹", "Czystość", "MeterGreen")
	clean_btn = K.act(self, "Posprzątaj", {"type": "cleanCoop", "coopId": id}, "primary small")
	clean.btns.add_child(clean_btn)
	care_note = note(left, "")
	# etap 5.1: sprzęt automatyzujący – na szerokim oknie obok opieki
	dev = AutomationSection.build(self, cols, id)

	# ---------- Zwierzęta ----------
	var animals := VBoxContainer.new()
	animals.add_theme_constant_override("separation", 6)
	animals_title = note(animals, "")
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	animals.add_child(list)

	# ---------- Hodowla ----------
	var breed := VBoxContainer.new()
	var s1 := section("🐓 Koguty", breed)
	rooster_info = UIKit.para("")
	s1.add_child(rooster_info)
	rooster_btn = K.act(self, "🐓 Kup koguta", {"type": "buyRooster", "coopId": id})
	buttons(s1).add_child(rooster_btn)
	var s2 := section("🐣 Wylęg", breed)
	breed_info = note(s2, "")
	var row := buttons(s2)
	candle_btn = K.act(self, "🔦 Prześwietl", {"type": "candleEggs", "coopId": id})
	brood_btn = K.act(self, "🐔 Pod kwokę", {"type": "setForHatching", "coopId": id, "target": "broody"}, "primary")
	inc_btn = K.act(self, "🌡️ Do inkubatora", {"type": "setForHatching", "coopId": id, "target": "incubator"})
	row.add_child(candle_btn)
	row.add_child(brood_btn)
	row.add_child(inc_btn)
	hatch_note = note(s2, "")

	# ---------- Rozbudowa ----------
	var build_body := VBoxContainer.new()
	build_body.add_theme_constant_override("separation", 8)
	upgrade_info = VBoxContainer.new()
	upgrade_info.add_theme_constant_override("separation", 4)
	build_body.add_child(upgrade_info)
	var brow := buttons(build_body)
	upgrade_btn = K.act(self, "🔨 Rozbuduj", {"type": "upgradeCoop", "coopId": id}, "primary")
	insulate_btn = K.act(self, "🧶 Ociepl kurnik", {"type": "buyUpgrade", "item": "insulation", "coopId": id})
	brow.add_child(upgrade_btn)
	brow.add_child(insulate_btn)
	brow.add_child(button("👀 Pokaż na mapie", func() -> void:
		close()
		if ui.view != null and ui.view.has_method("focus_on"):
			ui.view.call("focus_on", id, 22.0)))

	t = UIKit.tabs([
		{"id": "care", "label": "🧺 Opieka", "body": care},
		{"id": "animals", "label": "🐔 Zwierzęta", "body": animals},
		{"id": "breed", "label": "🐣 Hodowla", "body": breed},
		{"id": "build", "label": "🔨 Rozbudowa", "body": build_body},
	], Callable(), str(args.get("tab", "")))
	b.add_child(t)


func refresh() -> void:
	var farm: Dictionary = player
	var coop: Variant = _coop()
	if coop == null:
		return
	var minute: float = state.time.minute
	dev.call("refresh")
	var lvl: Dictionary = SimState.coop_level_def(data, coop)
	var notes: Array = []
	if Animals.is_coop_sick(coop, minute):
		notes.append("🤒 Kury chorują – nie niosą się.")
	if float(coop.get("frostUntil", 0.0)) > minute:
		notes.append("🥶 Po mroźnej nocy niosą się słabiej.")
	if J.truthy(coop.get("insulated")):
		notes.append("🧶 Ocieplony.")
	UIKit.set_text(status_line, " ".join(notes))
	UIKit.set_visible(status_line, notes.size() > 0)
	var animals: Array = farm.animals.filter(func(a: Dictionary) -> bool: return a.get("coopId") == coop.id)
	var nest: Array = coop.nest
	var n := nest.size()

	# ---------- gniazdo ----------
	UIKit.set_text(nest_count, UITexts.n_eggs(n))
	UIKit.gate(collect_btn, [Why.when(n == 0, "W gnieździe nie ma teraz jajek. Kury znoszą je głównie rano.")])
	var esig := ""
	for e in nest:
		esig += ("F" if J.truthy(e.get("fertile")) else "x") if J.truthy(e.get("candled")) else "?"
		esig += "r" if Breeds.rarity_rank(data, e.get("breed")) > 0.0 else ""
	if changed("eggs", esig):
		UIKit.clear(eggs_row)
		for i in mini(30, n):
			var e: Dictionary = nest[i]
			var br: Variant = data.breeds.breeds.get(str(e.get("breed")))
			var rare: Variant = br.get("eggClass") if br != null else null
			var candled := J.truthy(e.get("candled"))
			var egg: Control = K.MiniEgg.new(("fertile" if J.truthy(e.get("fertile")) else "blind") if candled else "",
				"golden" if rare == "eggGolden" else ("premium" if rare == "eggPremium" else ""))
			egg.tooltip_text = ("zapłodnione" if J.truthy(e.get("fertile")) else "niezapłodnione") if candled else "nieprześwietlone"
			eggs_row.add_child(egg)
	UIKit.set_visible(eggs_row, n > 0)
	var spoil_min: float = data.balance.eggs.spoilAfterDays * data.balance.time.minutesPerDay
	if n > 0:
		var oldest := INF
		for e in nest:
			oldest = minf(oldest, float(e.laidAt))
		var hours := ceilf(maxf(0.0, spoil_min - (minute - oldest)) / 60.0)
		UIKit.set_text(nest_note, ("⚠️ Najstarsze jajko zepsuje się za ok. %s h!" % J.str(hours)) if hours <= 12.0 else "")
		nest_note.theme_type_variation = "NoteWarn" if hours <= 12.0 else "Note"
		UIKit.set_visible(nest_note, hours <= 12.0)
	else:
		UIKit.set_text(nest_note, "Kury chodzą do gniazda głównie rano.")
		nest_note.theme_type_variation = "Note"
		UIKit.set_visible(nest_note, true)

	# ---------- karmnik ----------
	var cap := Animals.feeder_capacity(data, farm, coop)
	var cal := GameTime.calendar_of(minute, data)
	var per_day := 0.0
	for a in animals:
		per_day += Animals.daily_feed_need(data, farm, a, cal.season)
	if per_day == 0.0:
		per_day = 1.0
	var feeder: float = coop.feeder
	UIKit.set_text(feed.text, "Karmnik pusty!" if feeder < 0.5 else "Pasza: %s/%s porcji (≈ %s)" % [J.str(J.round(feeder)), J.str(cap), UITexts.n_days(floorf(feeder / per_day))])
	UIKit.set_meter(feed.bar, feeder / cap if cap > 0.0 else 0.0, "MeterLow" if feeder < per_day * 1.5 else "")
	var per_bag: float = data.balance.feed.portionsPerBag
	var fits := floorf((cap - feeder) / per_bag + 1e-9)
	var bags: float = farm.inventory.get("feed", 0.0)
	UIKit.gate(fill_one, [Why.when(bags <= 0.0, "Nie masz worków paszy. Kup je u Krysi (🏪)."), Why.when(fits <= 0.0, "Cały worek nie zmieści się teraz w karmniku.")])
	UIKit.gate(fill_all, [Why.when(bags <= 1.0, "Nie masz więcej worków paszy. Kup je u Krysi (🏪)."), Why.when(fits <= 1.0, "W karmniku nie zmieści się więcej niż jeden worek.")])
	# ---------- woda ----------
	var w: float = coop.water
	UIKit.set_text(water.text, "Poidło puste – kury niosą się gorzej!" if w <= 0.01 else "Woda: %s%%" % J.str(J.round(w * 100.0)))
	UIKit.set_meter(water.bar, w, "MeterLow" if w < 0.25 else "MeterBlue")
	UIKit.gate(water_btn, [Why.when(w >= 0.95, "Poidło jest pełne.")])
	# ---------- czystość ----------
	var dirty := Animals.is_coop_dirty(data, coop)
	var tidy := Animals.is_coop_clean(data, coop)
	UIKit.set_text(clean.text, "Brudno – rośnie ryzyko chorób!" if dirty else ("Czysto – kury niosą się trochę lepiej" if tidy else "Trochę nabałaganione"))
	UIKit.set_meter(clean.bar, 1.0 - float(coop.dirt), "MeterLow" if dirty else "MeterGreen")
	UIKit.gate(clean_btn, [Why.when(float(coop.dirt) < 0.15, "W kurniku jest czysto.")])
	UIKit.set_text(care_note, ("Masz %s paszy (worek = %s porcji)." % [UITexts.n_bags(bags), J.str(per_bag)]) if bags > 0.0 else "⚠️ Nie masz paszy – kup worki u Krysi.")
	care_note.theme_type_variation = "NoteWarn" if bags == 0.0 else "Note"

	# ---------- zwierzęta ----------
	var adults := SimState.coop_occupancy(farm, coop.id)
	var coops: Array = farm.coops
	UIKit.set_text(animals_title, "Kury: %s/%s miejsc. Koguty i pisklęta nie zajmują miejsc.%s" % [J.str(adults), J.str(lvl.capacity),
		" ➡️ przenosi do innego kurnika – rasowe kury z rasowym kogutem dają rzadsze pisklęta." if coops.size() > 1 else ""])
	t.call("set_label", "animals", "🐔 Zwierzęta (%d)" % animals.size())
	_refresh_animals(farm, coop, animals, minute)

	# ---------- hodowla ----------
	var roosters: Array = SimState.roosters_in(farm, coop.id)
	var max_r: float = data.balance.hens.maxRoostersPerCoop
	var r_price := Economy.get_price(state, data, "shop", "rooster", farm.id, "buy")
	if roosters.size() > 0:
		var names: Array = roosters.map(func(r: Dictionary) -> String: return "%s (%s)" % [r.name, UITexts.breed_name(data, r.get("breed"))])
		UIKit.set_text(rooster_info, "🐓 %s – część jajek jest zapłodniona. Kogut nie zajmuje miejsca kury." % ", ".join(names))
	else:
		UIKit.set_text(rooster_info, "Brak koguta – żadne jajko się nie wykluje.")
	UIKit.set_visible(rooster_btn, float(roosters.size()) < max_r)
	var r_ok := Progression.is_unlocked(data, farm, "rooster")
	UIKit.gate(rooster_btn, [Why.unlock(data, farm, "rooster"), Why.cash(farm, r_price)])
	UIKit.set_text(rooster_btn, ("🐓 Kup koguta (%s)" % UITexts.zl(r_price)) if r_ok else "🐓 Kogut – %s" % Progression.unlock_hint(data, "rooster"))
	var has_candler := J.truthy(farm.upgrades.get("candler"))
	UIKit.gate(candle_btn, [Why.unlock(data, farm, "candler") if not has_candler else "", Why.when(not has_candler and Progression.is_unlocked(data, farm, "candler"), "Kup owoskop u Krysi (🏪)."),
		Why.when(n == 0, "W gnieździe nie ma jajek.")], "Owoskop pokaże, które jajka są zapłodnione.")
	var candled: Array = nest.filter(func(e: Dictionary) -> bool: return J.truthy(e.get("candled")))
	var fertile_known := candled.filter(func(e: Dictionary) -> bool: return J.truthy(e.get("fertile"))).size()
	UIKit.gate(brood_btn, ["W gnieździe nie ma jajek."] if n == 0 else [Why.when(candled.size() > 0 and fertile_known == 0, "Żadne z prześwietlonych jajek nie jest zapłodnione. Potrzebny jest kogut.")])
	UIKit.set_visible(inc_btn, J.truthy(farm.upgrades.get("incubator")))
	UIKit.gate(inc_btn, [Why.when(n == 0, "W gnieździe nie ma jajek."), Why.when(float(farm.incubator.eggs.size()) >= float(data.balance.hatching.incubatorCapacity), "Inkubator jest pełny.")])
	var mothers := animals.filter(func(a: Dictionary) -> bool: return a.get("sex") == "hen" and a.get("stage") == "adult" and Breeds.rarity_rank(data, a.get("breed")) > 0.0).size()
	var rare_r := roosters.filter(func(r: Dictionary) -> bool: return Breeds.rarity_rank(data, r.get("breed")) > 0.0).size()
	UIKit.set_text(breed_info, "Pisklę dziedziczy rasę po rodzicach. Dwoje rodziców tej samej rasy rasowej = większa szansa na lepsze pisklę. Tu: %d rasowych kur, %d rasowych kogutów. Kwoka wysiaduje do %s jajek." % [mothers, rare_r, J.str(Animals.max_brood_eggs(data, farm))])
	var hn: Array = []
	if roosters.is_empty():
		hn.append("Bez koguta żadne jajko się nie wykluje.")
	elif candled.size() > 0:
		hn.append("Prześwietlone: %d z %d zapłodnionych." % [fertile_known, candled.size()])
	else:
		hn.append("Nieprześwietlone jajka idą „w ciemno”.")
	for a in animals:
		var br: Variant = a.get("brood")
		if br is Dictionary and br.get("eggs", []).size() > 0:
			hn.append("%s: wylęg za ok. %s h." % [a.name, J.str(maxf(0.0, ceilf((float(br.hatchAt) - minute) / 60.0)))])
	if farm.incubator.eggs.size() > 0:
		hn.append("Inkubator: %s, za ok. %s h." % [UITexts.n_eggs(farm.incubator.eggs.size()), J.str(maxf(0.0, ceilf((float(farm.incubator.hatchAt) - minute) / 60.0)))])
	UIKit.set_text(hatch_note, " ".join(hn))

	# ---------- rozbudowa ----------
	var levels: Array = data.buildings.coop.levels
	var lvl_i := int(coop.level)
	var next: Variant = levels[lvl_i] if lvl_i < levels.size() else null
	if next != null:
		var price := Economy.build_price(data, farm, next.cost)
		var unlocked := Progression.is_unlocked(data, farm, next.get("unlock"))
		var room: bool = Land.can_place(state, data, farm, {"plotId": coop.plotId, "x": coop.x, "z": coop.z, "rot": coop.rot, "level": coop.level + 1.0, "ignoreCoopId": coop.id}).ok
		if changed("upgrade", [lvl_i, price, unlocked, room]):
			UIKit.clear(upgrade_info)
			upgrade_info.add_child(UIKit.para("Teraz: %s miejsc, karmnik %s porcji." % [J.str(lvl.capacity), J.str(lvl.feederCapacityPortions)]))
			upgrade_info.add_child(UIKit.para("Następny: %s – %s miejsc, karmnik %s porcji. Koszt: %s." % [next.name, J.str(next.capacity), J.str(next.feederCapacityPortions), UITexts.zl(price)], "Bold"))
			if not unlocked:
				upgrade_info.add_child(UIKit.lock_for(data, next.get("unlock")))
			if not room:
				note(upgrade_info, "Większy kurnik się tu nie zmieści – coś stoi obok.", "NoteWarn")
		UIKit.set_visible(upgrade_btn, true)
		UIKit.gate(upgrade_btn, [Why.unlock(data, farm, next.get("unlock")), Why.when(not room, "Większy kurnik się tu nie zmieści. Przestaw go albo to, co stoi obok."), Why.cash(farm, price)])
		UIKit.set_text(upgrade_btn, "🔨 Rozbuduj (%s)" % UITexts.zl(price))
	else:
		if changed("upgrade", "max"):
			UIKit.clear(upgrade_info)
			upgrade_info.add_child(UIKit.para("To już największy kurnik. Kolejny postawisz w oknie Budowy (B)."))
		UIKit.set_visible(upgrade_btn, false)
	var ins_ok := Progression.is_unlocked(data, farm, "insulation")
	var ins_price := Economy.get_price(state, data, "shop", "insulation", farm.id, "buy")
	UIKit.set_visible(insulate_btn, not J.truthy(coop.get("insulated")))
	UIKit.gate(insulate_btn, [Why.unlock(data, farm, "insulation"), Why.cash(farm, ins_price)])
	UIKit.set_text(insulate_btn, ("🧶 Ociepl (%s)" % UITexts.zl(ins_price)) if ins_ok else "🧶 Ocieplenie – %s" % Progression.unlock_hint(data, "insulation"))
	t.call("set_label", "care", "🧺 Opieka%s%s" % [(" (%d🥚)" % n) if n > 0 else "", " ⚠️" if w < 0.25 or feeder < 0.5 or dirty else ""])


## Lista zwierząt – przebudowa tylko tych wierszy, w których coś się zmieniło (status, wiek, cena…).
func _refresh_animals(farm: Dictionary, coop: Dictionary, animals: Array, minute: float) -> void:
	if not shown(list):
		return
	var coops: Array = farm.coops
	var found: Array = []
	for a in animals:
		var st := UITexts.animal_status(a, data, coop, minute)
		var item := "chick" if a.get("stage") == "chick" else ("rooster" if a.get("sex") == "rooster" else "oldHen")
		var price: Variant = null if Breeds.rarity_rank(data, a.get("breed")) > 0.0 and a.get("stage") == "adult" else Economy.get_price(state, data, "shop", item, farm.id, "sell")
		var old := Animals.is_old(data, a)
		var variant := " %s, %s%s" % [UITexts.animal_kind(data, a), UITexts.age_text(float(a.ageDays), float(data.balance.time.daysPerSeason)),
			(", nieśność %s%%" % J.str(J.round(Animals.age_lay_factor(data, a) * 100.0))) if old else ""]
		var busy: bool = a.get("brood") != null or a.get("activity") == "roof"
		var r := {"a": a, "st": st, "item": item, "price": price, "variant": variant, "busy": busy}
		found.append(r)
	var next_idx := (coops.find(coop) + 1) % coops.size()
	var dest: Dictionary = coops[next_idx]
	var items: Array = []
	if animals.is_empty():
		items.append(["none", "", func() -> Control: return UIKit.para("W tym kurniku nie ma jeszcze zwierząt.", "Note")])
	for i in found.size():
		var r: Dictionary = found[i]
		items.append([r.a.id, "%d:%d:%s:%s:%s:%s:%s:%s" % [i % 2, coops.size(), dest.id, r.a.name, r.st.text, str(r.price), r.variant, str(r.busy)],
			_animal_row.bind(r, i % 2 == 1, coops.size() > 1, dest, next_idx)])
	row_list("animals", list, items)


func _animal_row(r: Dictionary, alt: bool, many: bool, dest: Dictionary, next_idx: int) -> Control:
	var a: Dictionary = r.a
	var p := PanelContainer.new()
	p.theme_type_variation = "TableRowAlt" if alt else "TableRow"
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.tooltip_text = "Kliknij – karta kury"
	var aid: String = a.id
	p.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			ui.open_panel("hen", {"id": aid}))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	h.add_child(K.Dot.new(UITexts.animal_color(data, a), 14.0))
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(mid)
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 4)
	top.mouse_filter = Control.MOUSE_FILTER_PASS
	mid.add_child(top)
	var icon := "🐥" if a.get("stage") == "chick" else ("🐓" if a.get("sex") == "rooster" else "")
	top.add_child(UIKit.label(("%s %s" % [icon, a.name]).strip_edges(), "Bold"))
	var ri := UITexts.rarity_info(data, a.get("breed"))
	if float(ri.rank) > 0.0:
		top.add_child(K.rarity_tag(ri.name, Color(ri.color)))
	top.add_child(UIKit.label(r.variant, "Note"))
	mid.add_child(UIKit.label(r.st.text, K.status_variant(r.st.cls)))
	if many and a.get("stage") == "adult":
		var mv := K.act(self, "➡️", {"type": "moveAnimal", "animalId": aid, "coopId": dest.id}, "tiny", "Przenieś do kurnika %d" % (next_idx + 1))
		UIKit.gate(mv, [Why.when(r.busy, "To zwierzę jest teraz zajęte, spróbuj za chwilę.")])
		mv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(mv)
	var price: Variant = r.price
	var sell_text := "dla kolekcjonera" if price == null else "%s %s" % ["🍲" if r.item == "oldHen" else "sprzedaj", UITexts.zl(price)]
	var sell := UIKit.button(sell_text, _sell.bind(aid), "tiny")
	UIKit.gate(sell, ["Rzadką rasę kupi tylko kolekcjoner. O jego wizycie mówią plotki."] if price == null else [Why.when(r.busy, "To zwierzę jest teraz zajęte, spróbuj za chwilę.")])
	sell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(sell)
	return p


## Sprzedaż (main.js → sellAnimal): młodą, dobrą nioskę „na rosół” tylko po potwierdzeniu.
func _sell(animal_id: String) -> void:
	var a: Variant = SimState.find_animal(player, animal_id)
	if a == null:
		return
	var young: bool = a.get("stage") == "adult" and a.get("sex") == "hen" and float(a.ageDays) < float(data.balance.hens.oldAgeDays)
	var coop_id: Variant = args.get("id")
	var u: Node = ui
	var go := func() -> void:
		var r: Dictionary = u.dispatch({"type": "sellAnimal", "animalId": animal_id})
		if r.get("ok", false) and r.get("events", []).size() > 0:
			var e: Dictionary = r.events[0]
			u.toast("%s Sprzedano: %s (%s)." % ["🍲" if e.get("item") == "oldHen" else "💰", e.get("name", ""), UITexts.zl(e.get("total", 0.0))], "good")
	if young:
		var reopen := func() -> void: u.open_panel("coop", {"id": coop_id, "tab": "animals"})
		u.confirm("🍲 Na rosół?", "%s jest jeszcze młoda (%s) i dobrze się niesie. Na pewno sprzedać ją za grosze na rosół?" % [a.name, UITexts.age_text(float(a.ageDays), float(data.balance.time.daysPerSeason))],
			func() -> void:
				go.call()
				reopen.call(), "Tak", "Nie", reopen)
	else:
		go.call()
