extends UIPanel
## Okno pasieki (src/ui/panels/apiary.js, etap 5): karty uli (siła rodziny, nastrój, zapasy, matka, miód wg rodzaju,
## choroba, ryzyko rójki) z akcjami (przegląd, miodobranie, dokarmianie, wylotek, leczenie, nowa matka) oraz sprawy
## całej pasieki: rój do złapania, poidło dla pszczół, co kwitnie w okolicy, strój, słoiki, syrop, zakup rodziny.
## args: {hiveId: ul do pokazania na górze, buildingId: budynek (ul / pawilon), z którego otwarto okno}

const Why := preload("res://ui/why.gd")
const NO_SUIT := "Potrzebny jest kombinezon pszczelarski (🧰 Sprzęt i zapasy)."
const NO_JARS := "Nie masz pustych słoików. Kupisz je w sekcji 🧰 Sprzęt i zapasy."
const P3 := preload("res://ui/panels/p3_common.gd")
const ObjectTools := preload("res://ui/object_tools.gd")
const BranchActions := preload("res://ui/branch_actions.gd")

var alert: VBoxContainer
var tabs: VBoxContainer
var hives_box: VBoxContainer
var apiary_box: VBoxContainer
var honey_box: VBoxContainer
## Części zakładki „Pasieka”: poidło, pożytek, sprzęt, cała pasieka, nowa rodzina.
var ap_boxes: Array[VBoxContainer] = []
var dev: Variant = null
## hiveId → wybrana rasa nowej matki
var queen_pick := {}
var colony_queen := "carnica"


func title() -> String:
	var bid: Variant = args.get("buildingId")
	var b: Variant = Livestock.find_building(player, bid) if bid != null else null
	return "🐝 %s" % (data.buildings[b.type].name if b != null else "Pasieka")


func kind() -> String:
	return "apiary"


func object_id() -> String:
	if args.get("buildingId") != null:
		return str(args.buildingId)
	var h: Variant = Apiary.find_hive(player, args.get("hiveId")) if args.get("hiveId") != null else null
	return str(h.buildingId) if h != null else ""


func width() -> float:
	return 660.0


func build(b: VBoxContainer) -> void:
	alert = VBoxContainer.new()
	b.add_child(alert)
	hives_box = P3.stack(null, 8)
	apiary_box = VBoxContainer.new()
	for i in 5:
		ap_boxes.append(VBoxContainer.new())
		apiary_box.add_child(ap_boxes[i])
	honey_box = VBoxContainer.new()
	honey_box.add_theme_constant_override("separation", 8)
	var ap_tab := UIKit.columns(null, 420.0) # szerokie przyciski – druga kolumna dopiero w dużym oknie
	ap_tab.add_child(apiary_box)
	dev = P3.device_section(self, ap_tab, "apiary") # etap 5.1: podkarmiaczki, poidło, siatka antyrojowa
	tabs = UIKit.tabs([
		{"id": "hives", "label": "🐝 Ule", "body": hives_box},
		{"id": "apiary", "label": "🏡 Pasieka", "body": ap_tab},
		{"id": "honey", "label": "🍯 Miód", "body": honey_box},
	])
	b.add_child(tabs)


## Ile słoików da miodobranie (ręcznie albo miodarką).
static func harvest_jars(d: Dictionary, h: Dictionary, extractor: bool) -> float:
	var H: Dictionary = d.bees.harvest
	var total := Apiary.hive_honey(h)
	if total < float(H.minKg):
		return 0.0
	return J.round((maxf(0.0, total - float(H.leaveKg)) * float(H.extractorFactor if extractor else H.handFactor)) / float(H.jarKg))


func _queens(d: Dictionary, farm: Dictionary) -> Array:
	var out: Array = []
	for id in d.breeds.queens:
		var q: Dictionary = d.breeds.queens[id]
		if q.rarity != "legendary" and (J.truthy(q.get("shop")) or Progression.is_unlocked(d, farm, "queens")):
			out.append([id, q])
	return out


func refresh() -> void:
	var farm := player
	if dev is Object and (dev as Object).has_method("refresh"):
		dev.call("refresh")
	var st := state
	var d := data
	var now := float(st.time.minute)
	var hives: Array = farm.get("hives", [])
	var cal := GameTime.calendar_of(now, d)
	var season: String = cal.season.id
	var today := GameTime.day_of(now, d)
	var suit := J.truthy((farm.get("upgrades", {}) as Dictionary).get("beeSuit")) if farm.get("upgrades") is Dictionary else false
	var extractor := Progression.is_unlocked(d, farm, "extractor")
	var jars := floorf(float(farm.inventory.get("jar", 0.0)))
	var sw: Variant = farm.get("swarm")
	part("alert", alert, [sw, now >= float(sw.at), now < float(sw.until), Apiary.free_hive_slot(d, farm) != null, hives.size()] if sw is Dictionary else [], _build_alert.bind(d, farm, hives, now))
	tabs.call("set_label", "hives", "🐝 Ule (%d)" % hives.size())
	if shown(hives_box):
		_refresh_hives(st, d, farm, hives, today, season, suit, extractor, jars)
	if shown(apiary_box):
		_refresh_apiary(st, d, farm, hives, season, suit, extractor, jars)
	var stock: Array = d.bees.honeyTypes.values().map(func(t: Dictionary) -> float: return floorf(float(farm.inventory.get(t.item, 0.0))))
	part("honey", honey_box, [stock, farm.inventory.get("wax"), farm.inventory.get("pollen"), farm.buildings.size()], _build_honey.bind(d, farm))


# ---------- rój! ----------

func _build_alert(d: Dictionary, farm: Dictionary, hives: Array, now: float) -> void:
	P3.wipe(alert)
	var sw: Variant = farm.get("swarm")
	if not (sw is Dictionary):
		return
	if now >= float(sw.at) and now < float(sw.until):
		var c := P3.card(alert, "gold")
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		c.add_child(v)
		var slot: bool = Apiary.free_hive_slot(d, farm) != null and float(hives.size()) < Apiary.max_colonies(d, farm)
		var head := UIKit.para("🌳 Rój wisi na drzewie! Do %s możesz go złapać." % GameTime.format_clock(float(sw.until), d), "Bold")
		head.add_theme_font_size_override("font_size", 15)
		v.add_child(head)
		v.add_child(UIKit.para("Wolny ul czeka – złapany rój to darmowa nowa rodzina." if slot else "Nie masz wolnego ula! Postaw ul (Budowa) albo rój odleci.", "Note" if slot else "NoteWarn"))
		var row := buttons(v)
		var cb := button("🐝 Łap rój do ula!", func() -> void: BranchActions.catch_swarm(ui), "primary")
		UIKit.gate(cb, [Why.when(not slot, "Nie masz wolnego ula. Postaw nowy, a rój będzie miał gdzie zamieszkać.")])
		row.add_child(cb)
		if not slot:
			row.add_child(button("🔨 Postaw ul", func() -> void: P3.place_building(ui, "hive"), "small"))
		row.add_child(P3.look_button(ui, "swarm", 24.0, "👀 Pokaż rój"))
		alert.add_child(UIKit.spacer(4))
	elif now < float(sw.at):
		var h: Dictionary = {}
		for x in hives:
			if x.id == sw.get("hiveId"):
				h = x
		note(alert, "⚠️ Rodzina w „%s” szykuje się do rójki – ok. %s rój wyleci." % [P3.hive_label(d, farm, h), GameTime.format_clock(float(sw.at), d)], "NoteWarn")


# ---------- karty uli ----------

func _refresh_hives(st: Dictionary, d: Dictionary, farm: Dictionary, hives: Array, today: float, season: String, suit: bool, extractor: bool, jars: float) -> void:
	var focus_b: Variant = args.get("buildingId")
	var hive_id: Variant = args.get("hiveId")
	var empty: Array = []
	for b in farm.buildings:
		var n := float(d.buildings.get(b.type, {}).get("colonies", 0.0))
		if n <= 0.0:
			continue
		var used := hives.filter(func(h: Dictionary) -> bool: return h.buildingId == b.id).size()
		if float(used) < n:
			empty.append("%s%s" % [d.buildings[b.type].name, (" ×%s" % J.str(n - float(used))) if n - float(used) > 1.0 else ""])
	var sorted := hives.duplicate()
	var rank := func(h: Dictionary) -> int: return (2 if h.buildingId == focus_b else 0) + (1 if h.id == hive_id else 0)
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.call(a) > rank.call(b))
	var items: Array = [["tip", season, func() -> Control:
		var tip := P3.card(null, "")
		tip.add_child(UIKit.para("%s %s" % [UITexts.season_of(d, season).icon, UITexts.BEE_SEASON_TIPS.get(season, "")], "Note"))
		return tip]]
	if not suit:
		items.append(["suit", "", func() -> Control: return UIKit.para("🥼 Bez stroju pszczelarskiego nie zrobisz przeglądu ani miodobrania. Kup go w zakładce „Pasieka”.", "NoteWarn")])
	if sorted.is_empty():
		items.append(["none", "", func() -> Control: return UIKit.para("Nie masz jeszcze rodzin pszczelich. Kup rodzinę albo złap rój (zakładka „Pasieka”).", "Note")])
	var common := [today, season, suit, extractor, jars >= 1.0, _queens(d, farm).size()]
	for h in sorted:
		var focus: bool = h.id == hive_id or h.buildingId == focus_b
		items.append([h.id, [_hive_sig(h, float(st.time.minute)), P3.hive_label(d, farm, h), focus, common], _hive_card.bind(st, d, farm, h, today, season, suit, extractor, jars, focus)])
	if not empty.is_empty():
		var free_text := "Wolne miejsca: %s – kup rodzinę albo złap rój." % ", ".join(empty)
		items.append(["empty", free_text, func() -> Control: return UIKit.para(free_text, "Note")])
	row_list("hives", hives_box, items)


## To, co widać na karcie ula, zaokrąglone tak jak na karcie – karta nie powstaje od nowa bez powodu.
static func _hive_sig(h: Dictionary, now: float) -> Array:
	var honey: Array = []
	if h.get("honey") is Dictionary:
		for t in h.honey:
			honey.append([t, snappedf(float(h.honey[t]), 0.1)])
	return [snappedf(float(h.strength), 0.01), snappedf(float(h.stores), 0.1), snappedf(float(J.nz(h.get("mood"), 0.8)), 0.01), snappedf(float(J.nz(h.get("honeyTotal"), 0.0)), 0.1),
		snappedf(Apiary.hive_honey(h), 0.1), honey, h.queen, h.get("inspectedDay"), h.get("entranceReduced"), h.get("origin"),
		float(J.nz(h.get("sickUntil"), 0.0)) > now, float(J.nz(h.get("calmUntil"), 0.0)) > now]


func _hive_card(st: Dictionary, d: Dictionary, farm: Dictionary, h: Dictionary, today: float, season: String, suit: bool, extractor: bool, jars: float, focus: bool) -> Control:
	var B: Dictionary = d.bees
	var now := float(st.time.minute)
	var q := Apiary.queen_def(d, h.queen.breed)
	var sick := float(J.nz(h.get("sickUntil"), 0.0)) > now
	var total := Apiary.hive_honey(h)
	var strength := float(h.strength)
	var swarm_risk: bool = B.swarm.seasons.has(season) and strength >= float(B.swarm.minStrength)
	var calm := float(J.nz(h.get("calmUntil"), 0.0)) > now
	var old := float(h.queen.ageDays) > float(B.queen.weakAfterDays)
	var inspected := J.eq(h.get("inspectedDay"), today)
	var stores := float(h.stores)
	var mood := float(J.nz(h.get("mood"), 0.8))
	var label := P3.hive_label(d, farm, h)
	var hid: String = h.id

	var c := P3.card(null, "focus" if focus else ("sick" if sick else ""))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	c.add_child(v)
	# nagłówek
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	var hl := UIKit.label("🐝 %s" % label, "Bold")
	hl.add_theme_font_size_override("font_size", 15)
	head.add_child(hl)
	var sub := UIKit.para("%sdała już %s miodu" % ["z roju · " if h.get("origin") == "swarm" else "", UITexts.kg(float(J.nz(h.get("honeyTotal"), 0.0)))], "Small")
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(sub)
	head.add_child(P3.look_button(ui, h.buildingId, 18.0))
	for bt in ObjectTools.buttons(ui, h.buildingId, "tiny", true):
		head.add_child(bt)
	# paski
	var meters := UIKit.columns(v, 200.0)
	var m1 := VBoxContainer.new()
	var m2 := VBoxContainer.new()
	meters.add_child(m1)
	meters.add_child(m2)
	P3.bar(m1, "💪 siła", strength, "low" if strength < 0.3 else "clean", 96.0)
	P3.bar(m1, "😊 nastrój", mood, "low" if mood < 0.4 else "", 96.0)
	P3.bar(m2, "🍯 zapasy %s" % UITexts.kg(stores), stores / float(B.colony.maxStores), "low" if stores < float(B.feeding.winterNeed) else "", 120.0)
	# matka
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 6)
	v.add_child(qrow)
	qrow.add_child(UIKit.label("👑 Matka: %s" % q.get("name", "?")))
	var rt: Control = P3.rarity_tag(d, q.get("rarity"))
	if rt != null:
		qrow.add_child(rt)
	qrow.add_child(UIKit.label("· %s dni" % J.str(h.queen.ageDays), "Small"))
	# miód w nadstawkach
	var hon := HFlowContainer.new()
	hon.add_theme_constant_override("h_separation", 4)
	hon.add_theme_constant_override("v_separation", 3)
	v.add_child(hon)
	if total > 0.0:
		hon.add_child(UIKit.label("W nadstawkach %s: " % UITexts.kg(total)))
		var types: Array = []
		var hh: Dictionary = h.get("honey", {}) if h.get("honey") is Dictionary else {}
		for t in hh:
			if float(hh[t]) >= 0.05:
				types.append([t, float(hh[t])])
		types.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
		for i in mini(4, types.size()):
			hon.add_child(P3.honey_chip(d, types[i][0], UITexts.kg(types[i][1])))
		var dom: Variant = Apiary.dominant_honey(d, h)
		if dom != null:
			hon.add_child(UIKit.label(" → słoiki: %s" % str(d.bees.honeyTypes[dom].name).to_lower(), "Small"))
	else:
		hon.add_child(UIKit.label("Miodu w nadstawkach jeszcze nie ma.", "Note"))
	# flagi
	var flags: Array = []
	if sick:
		flags.append("🤒 choroba – lecz!")
	if swarm_risk and not calm:
		flags.append("🐝 silna – może się wyroić (zrób przegląd)")
	if calm:
		flags.append("😌 po przeglądzie – spokojna")
	if stores < float(B.feeding.winterNeed) and (season == "autumn" or season == "winter"):
		flags.append("⚠️ mało zapasów na zimę (potrzeba %s kg)" % J.str(B.feeding.winterNeed))
	if J.truthy(h.get("entranceReduced")):
		flags.append("🚪 wylotek zwężony")
	if old:
		flags.append("👵 stara matka – rodzina słabnie")
	if not flags.is_empty():
		v.add_child(UIKit.para(" · ".join(flags), "NoteWarn" if sick else "Note"))
	var insp: Variant = h.get("inspectedDay")
	v.add_child(UIKit.para("🔍 Przegląd: dziś" if inspected else (("🔍 Ostatni przegląd: dzień %s" % J.str(insp)) if J.truthy(insp) else "🔍 Jeszcze nie przeglądany"), "Small"))

	# akcje
	var row := buttons(v)
	var inspect := button("🔍 Przegląd", func() -> void:
		var r := dispatch({"type": "inspectHive", "hiveId": hid})
		if r.get("ok", false):
			var e: Dictionary = r.events[0]
			toast("🔍 %s: siła %s, miodu ok. %s, zapasy %s%s%s" % [label, UITexts.pct(float(e.strength)), UITexts.kg(float(e.honeyKg)), UITexts.kg(float(e.stores)),
				" – CHOROBA!" if J.truthy(e.get("sick")) else "", " – nastrój rojowy, uważaj!" if J.truthy(e.get("swarmRisk")) else ""], "warn" if J.truthy(e.get("sick")) else "good", 4500), "small")
	var insp_season: bool = B.inspect.seasons.has(season)
	UIKit.gate(inspect, [Why.when(not suit, NO_SUIT), Why.when(inspected, "Ten ul był już dziś przeglądany."), Why.when(not insp_season, "Zimą nie otwieramy uli.")], "Przegląd zmniejsza ryzyko rójki na kilka dni.")
	row.add_child(inspect)
	var jars_hand := J.round((maxf(0.0, total - float(B.harvest.leaveKg)) * float(B.harvest.handFactor)) / float(B.harvest.jarKg))
	var jars_machine := J.round((maxf(0.0, total - float(B.harvest.leaveKg)) * float(B.harvest.extractorFactor)) / float(B.harvest.jarKg))
	var harvest := button("🍯 Miodobranie (%s sł.)" % J.str(jars_machine if extractor else jars_hand), func() -> void: BranchActions.harvest_honey(ui, hid), "primary small")
	UIKit.gate(harvest, [Why.when(not suit, NO_SUIT), Why.when(not B.harvest.seasons.has(season), "Zimą miodu się nie odbiera."),
		Why.when(total < float(B.harvest.minKg), "Miodu jest jeszcze za mało: %s, potrzeba %s." % [UITexts.kg(total), UITexts.kg(float(B.harvest.minKg))]), Why.when(jars < 1.0, NO_JARS)])
	harvest.tooltip_text = "Ręcznie: %s słoików · miodarką: %s" % [J.str(jars_hand), J.str(jars_machine)]
	row.add_child(harvest)
	var feed := UIKit.action("🧴 Dokarm", {"type": "feedBees", "hiveId": hid}, "small")
	UIKit.gate(feed, [Why.when(not B.feeding.seasons.has(season), "O tej porze roku pszczół się nie dokarmia."), Why.when(stores >= float(B.colony.maxStores), "Ta rodzina ma pełno zapasów.")])
	row.add_child(feed)
	var reduced := J.truthy(h.get("entranceReduced"))
	var ent := UIKit.action("🚪 Otwórz wylotek" if reduced else "🚪 Zwęź wylotek", {"type": "setEntrance", "hiveId": hid, "reduced": not reduced}, "small")
	ent.tooltip_text = "Zwężony wylotek chroni przed szerszeniami i myszami, ale latem trochę mniej miodu."
	row.add_child(ent)
	if sick:
		row.add_child(UIKit.action("💉 Lecz (%s)" % UITexts.zl(B.threats.treatCost), {"type": "treatBees", "hiveId": hid}, "danger small"))
	# nowa matka
	var queens := _queens(d, farm)
	var qrow2 := buttons(v)
	if queens.is_empty():
		return c
	var pick: String = queen_pick.get(hid, queens[0][0])
	var items: Array = queens.map(func(e: Array) -> Array: return [e[0], "%s (%s)" % [e[1].name, UITexts.zl(e[1].price)]])
	qrow2.add_child(P3.select(items, pick, func(id: String) -> void: queen_pick[hid] = id))
	qrow2.add_child(button("👑 Nowa matka", func() -> void:
		var br: String = queen_pick.get(hid, pick)
		var r := dispatch({"type": "replaceQueen", "hiveId": hid, "breed": br})
		if r.get("ok", false):
			toast("👑 Nowa matka: %s%s" % [d.breeds.queens[br].name, " – nowa rasa w Księdze!" if J.truthy(r.events[0].get("isNew")) else ""], "good"), "small"))
	return c


# ---------- pasieka: poidło, pożytek, sprzęt, zakup rodziny ----------

func _refresh_apiary(st: Dictionary, d: Dictionary, farm: Dictionary, hives: Array, season: String, suit: bool, extractor: bool, jars: float) -> void:
	var B: Dictionary = d.bees
	var cash := float(farm.cash)
	var can_pay := func(list: Array) -> Array: return list.map(func(p: Variant) -> bool: return cash >= float(p))
	var sells: Dictionary = d.balance.shop.sells
	part("water", ap_boxes[0], [snappedf(float(J.nz(farm.get("beeWater"), 1.0)), 0.01), season, hives.is_empty(), farm.get("features", []).size()], _build_water.bind(ap_boxes[0], d, farm, hives, season))
	var sources: Dictionary = Apiary.forage_sources(st, d, farm)
	part("forage", ap_boxes[1], [sources.values().map(func(x: Variant) -> float: return snappedf(float(x), 0.01)), sources.keys(), hives.size()], _build_forage.bind(ap_boxes[1], d, sources, hives))
	part("gear", ap_boxes[2], [jars, floorf(float(farm.inventory.get("syrup", 0.0))), extractor, farm.get("upgrades"), farm.get("development"),
		can_pay.call([sells.beeSuit, sells.smoker, float(sells.jar) * 10.0, float(sells.jar) * 24.0, sells.syrup])], _build_gear.bind(ap_boxes[2], d, farm, extractor, jars))
	var all_jars := 0.0
	for h in hives:
		all_jars += harvest_jars(d, h, extractor)
	var hungry := hives.any(func(h: Dictionary) -> bool: return float(h.stores) < float(B.feeding.winterNeed))
	part("whole", ap_boxes[3], [all_jars, hungry, jars, season, suit, extractor], _build_whole.bind(ap_boxes[3], d, season, suit, extractor, jars, all_jars, hungry))
	var queens := _queens(d, farm)
	part("new", ap_boxes[4], [hives.size(), farm.buildings.size(), colony_queen, farm.get("development"), Apiary.free_hive_slot(d, farm) != null,
		can_pay.call([d.buildings.hive.levels[0].cost] + queens.map(func(e: Array) -> float: return float(B.prices.colony) + (0.0 if e[0] == "carnica" else float(e[1].price))))], _build_new.bind(ap_boxes[4], d, farm, hives))


func _build_water(box: Control, d: Dictionary, farm: Dictionary, hives: Array, season: String) -> void:
	UIKit.clear(box)
	var W: Dictionary = d.bees.water
	var water := float(J.nz(farm.get("beeWater"), 1.0))
	var ws := section("💧 Poidło dla pszczół", box)
	P3.bar(ws, "woda", water, "low" if water < 0.3 else "water", 60.0)
	var warm: bool = W.seasons.has(season)
	var pond: bool = farm.get("features", []).any(func(f: Dictionary) -> bool: return f.type == "pond")
	note(ws, ("Pszczoły wypijają ok. %s poidła dziennie. Puste poidło = mniej miodu i nerwowe rodziny.%s" % [UITexts.pct(float(W.perDay)), " Staw obok – woda schodzi wolniej." if pond else ""]) if warm
		else "Zimą pszczoły nie piją z poidła.", "NoteWarn" if water <= 0.0 and warm else "Note")
	var wb := button("💧 Dolej wody pszczołom", func() -> void:
		var r := dispatch({"type": "waterBees"})
		if r.get("ok", false):
			toast("💧 Poidło pełne – pszczoły piją z kamyków.", "good", 2000), "primary")
	UIKit.gate(wb, ["Nie masz jeszcze pszczół."] if hives.is_empty() else [Why.when(water >= 0.95, "Poidło jest pełne.")])
	buttons(ws).add_child(wb)


func _build_forage(box: Control, d: Dictionary, sources: Dictionary, hives: Array) -> void:
	UIKit.clear(box)
	var B: Dictionary = d.bees
	var fs := section("🌼 Co kwitnie w okolicy", box)
	var total := 0.0
	var forage: Array = []
	for k in sources:
		total += float(sources[k])
		if float(sources[k]) > 0.005:
			forage.append([k, float(sources[k])])
	forage.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var need := maxf(float(B.forage.minNeed), float(B.forage.perColonyNeed) * float(hives.size()))
	if forage.is_empty():
		note(fs, "Teraz nic nie kwitnie.")
	for f in forage:
		var r := UIKit.row(fs, 8)
		var chip := P3.honey_chip(d, f[0])
		chip.custom_minimum_size.x = 130
		r.add_child(chip)
		r.add_child(UIKit.meter(f[1] / maxf(0.01, float(B.forage.max)), "", 12.0))
	note(fs, "Pożytek: %s na %d %s (potrzeba ok. %s). Zasiej grykę albo rzepak, posadź lipy i akacje – będzie więcej i droższego miodu." % [J.str(J.round(total * 100.0)), hives.size(),
		"rodzinę" if hives.size() == 1 else "rodzin", J.str(J.round(need * 100.0))], "NoteWarn" if total < need else "Note")


func _build_gear(box: Control, d: Dictionary, farm: Dictionary, extractor: bool, jars: float) -> void:
	UIKit.clear(box)
	var B: Dictionary = d.bees
	var cash := float(farm.cash)
	var es := section("🧰 Sprzęt i zapasy", box)
	var inv := HFlowContainer.new()
	inv.add_theme_constant_override("h_separation", 6)
	inv.add_theme_constant_override("v_separation", 4)
	es.add_child(inv)
	inv.add_child(UIKit.chip("%s: %s" % [UITexts.item_label(d, "jar"), J.str(jars)]))
	inv.add_child(UIKit.chip("%s: %s" % [UITexts.item_label(d, "syrup"), J.str(floorf(float(farm.inventory.get("syrup", 0.0))))]))
	inv.add_child(UIKit.chip("🌀 Miodarka: %s" % ("tak" if extractor else "nie"), "ChipGood" if extractor else "Chip"))
	var er := buttons(es)
	var upgrades: Dictionary = farm.get("upgrades", {}) if farm.get("upgrades") is Dictionary else {}
	for item in ["beeSuit", "smoker"]:
		var it: Dictionary = d.items[item]
		var price := float(d.balance.shop.sells[item])
		var owned := J.truthy(upgrades.get(item))
		var b2 := UIKit.action("✔ %s %s" % [it.icon, it.name] if owned else "%s %s (%s)" % [it.icon, it.name, UITexts.zl(price)], {"type": "buyUpgrade", "item": item}, "small" if owned else "primary small")
		UIKit.gate(b2, ["Już to masz."] if owned else [Why.unlock(d, farm, it.get("unlock")), Why.cash(farm, price)], str(it.get("desc", "")))
		er.add_child(b2)
	var jar_price := float(d.balance.shop.sells.jar)
	for n in [10.0, 24.0]:
		var bj := UIKit.action("🫙 +%s słoików (%s)" % [J.str(n), UITexts.zl(jar_price * n)], {"type": "buy", "item": "jar", "qty": n}, "small")
		UIKit.gate(bj, [Why.cash(farm, jar_price * n)])
		er.add_child(bj)
	var syrup_price := float(d.balance.shop.sells.syrup)
	var bs := UIKit.action("🧴 Syrop (%s)" % UITexts.zl(syrup_price), {"type": "buy", "item": "syrup", "qty": 1.0}, "small")
	UIKit.gate(bs, [Why.cash(farm, syrup_price)])
	er.add_child(bs)
	if not extractor:
		note(es, "Bez miodarki wyciskasz ręcznie: %s%% miodu. Miodarka: %s" % [J.str(J.round(float(B.harvest.handFactor) * 100.0)), Progression.unlock_hint(d, "extractor")])


func _build_whole(box: Control, d: Dictionary, season: String, suit: bool, extractor: bool, jars: float, all_jars: float, hungry: bool) -> void:
	UIKit.clear(box)
	var B: Dictionary = d.bees
	var cs := section("🍯 Cała pasieka", box)
	var cr := buttons(cs)
	var ha := button("🍯 Miodobranie ze wszystkich (%s)" % ("miodarka" if extractor else "ręcznie"), func() -> void: BranchActions.harvest_honey(ui, null), "primary")
	UIKit.gate(ha, [Why.when(not suit, NO_SUIT), Why.when(not B.harvest.seasons.has(season), "Zimą miodu się nie odbiera."), Why.when(all_jars <= 0.0, "W ulach jest jeszcze za mało miodu."), Why.when(jars < 1.0, NO_JARS)])
	cr.add_child(ha)
	var fa := button("🧴 Dokarm słabe rodziny (%s/porcję albo syrop z zapasu)" % UITexts.zl(B.feeding.syrupCost), func() -> void:
		var r := dispatch({"type": "feedBees"})
		if r.get("ok", false):
			toast("🧴 Dokarmiono: %s porcji syropu." % J.str(r.events[0].get("portions", 0.0)), "good"))
	UIKit.gate(fa, ["O tej porze roku pszczół się nie dokarmia."] if not B.feeding.seasons.has(season) else [Why.when(not hungry, "Wszystkie rodziny mają dość zapasów.")])
	cr.add_child(fa)
	note(cs, ("Miodobranie: ok. %s słoików (masz %s pustych słoików)." % [J.str(all_jars), J.str(jars)]) if B.harvest.seasons.has(season) else "Zimą miodu się nie odbiera.")


func _build_new(box: Control, d: Dictionary, farm: Dictionary, hives: Array) -> void:
	UIKit.clear(box)
	var B: Dictionary = d.bees
	var cash := float(farm.cash)
	var ns := section("🐝 Nowa rodzina", box)
	var mx := Apiary.max_colonies(d, farm)
	var slot: Variant = Apiary.free_hive_slot(d, farm)
	note(ns, "Rodziny: %d/%s (więcej: większa pasieka w Rozwoju).%s" % [hives.size(), J.str(mx), "" if slot != null else " Brak wolnego ula – postaw ul albo pawilon."])
	var queens := _queens(d, farm)
	if not queens.any(func(e: Array) -> bool: return e[0] == colony_queen):
		colony_queen = "carnica"
	var nr := buttons(ns)
	var items: Array = queens.map(func(e: Array) -> Array: return [e[0], "👑 %s%s" % [e[1].name, "" if e[0] == "carnica" else " (+%s)" % UITexts.zl(e[1].price)]])
	nr.add_child(P3.select(items, colony_queen, func(id: String) -> void:
		colony_queen = id
		refresh.call_deferred()))
	var cq := colony_queen
	var colony_price := float(B.prices.colony) + (0.0 if cq == "carnica" else float(d.breeds.queens[cq].price))
	var bc := button("🛒 Kup rodzinę (%s)" % UITexts.zl(colony_price), func() -> void:
		var r := dispatch({"type": "buyColony", "queen": cq})
		if r.get("ok", false):
			toast("🐝 Nowa rodzina zamieszkała w ulu! Bzzz…", "good"), "primary")
	UIKit.gate(bc, [Why.unlock(d, farm, "bees"), Why.when(float(hives.size()) >= mx, "Masz już tyle rodzin, na ile pozwala pasieka. Więcej daje Rozwój (🌳)."), Why.when(slot == null, "Nie masz wolnego ula. Najpierw go postaw."), Why.cash(farm, colony_price)])
	nr.add_child(bc)
	var hive_def: Dictionary = d.buildings.hive
	var hive_cost := float(hive_def.levels[0].cost)
	var bh := button("🔨 Postaw ul (%s)" % UITexts.zl(hive_cost), func() -> void: P3.place_building(ui, "hive"), "small")
	UIKit.gate(bh, [Why.unlock(d, farm, hive_def.get("unlock")), Why.cash(farm, hive_cost)])
	nr.add_child(bh)
	if not Progression.is_unlocked(d, farm, "queens"):
		note(ns, "Rasowe matki (środkowoeuropejska, Buckfast): %s" % Progression.unlock_hint(d, "queens"))


# ---------- miód w spiżarni ----------

func _build_honey(d: Dictionary, farm: Dictionary) -> void:
	P3.wipe(honey_box)
	var shelf := HFlowContainer.new()
	shelf.add_theme_constant_override("h_separation", 8)
	shelf.add_theme_constant_override("v_separation", 8)
	shelf.alignment = FlowContainer.ALIGNMENT_CENTER
	honey_box.add_child(shelf)
	var inv: Dictionary = farm.inventory
	for type in d.bees.honeyTypes:
		var t: Dictionary = d.bees.honeyTypes[type]
		var n := floorf(float(inv.get(t.item, 0.0)))
		var c := P3.card(shelf, "" if n > 0.0 else "locked")
		c.custom_minimum_size = Vector2(112, 0)
		c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		c.tooltip_text = str(t.get("desc", ""))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		c.add_child(v)
		# słoik: kolorowy, zaokrąglony, z wieczkiem
		var jar := VBoxContainer.new()
		jar.add_theme_constant_override("separation", 0)
		jar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var lid := Panel.new()
		lid.custom_minimum_size = Vector2(34, 7)
		lid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lid.add_theme_stylebox_override("panel", UITheme.box(Color("#c9a26a"), 3, 0, Color.TRANSPARENT, Vector4.ZERO))
		jar.add_child(lid)
		var body := PanelContainer.new()
		var col := Color(t.get("color", "#e8a830"))
		if n <= 0.0:
			col = col.lerp(Color("#efe6d6"), 0.65)
		body.add_theme_stylebox_override("panel", UITheme._shadow(UITheme.box(col, 10, 2, col.darkened(0.2), Vector4(6, 4, 6, 4)), 3, Vector2(0, 2)))
		body.custom_minimum_size = Vector2(46, 46)
		var ic := UIKit.label(str(t.get("icon", "🍯")))
		ic.add_theme_font_size_override("font_size", 22)
		ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		body.add_child(ic)
		jar.add_child(body)
		v.add_child(jar)
		var nm := UIKit.label(t.name, "Bold")
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nm)
		var cnt := UIKit.label("%s słoików" % J.str(n), "Small")
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(cnt)
	var inv_row := HFlowContainer.new()
	inv_row.add_theme_constant_override("h_separation", 6)
	honey_box.add_child(inv_row)
	inv_row.add_child(UIKit.chip("%s: %s" % [UITexts.item_label(d, "wax"), UITexts.kg(float(inv.get("wax", 0.0)))]))
	inv_row.add_child(UIKit.chip("%s: %s" % [UITexts.item_label(d, "pollen"), J.str(floorf(float(inv.get("pollen", 0.0))))]))
	note(honey_box, "Miód długo się przechowuje i zimą drożeje. Sprzedasz go na targu, u Krysi, na stoisku przy drodze i w zamówieniach.")
	var row := buttons(honey_box)
	row.add_child(button("📖 Księga miodów", func() -> void: ui.open_panel("book", {"tab": "honey"}), "small"))
	if farm.buildings.any(func(b: Dictionary) -> bool: return b.type == "roadStand"):
		row.add_child(button("🧺 Stoisko przy drodze", func() -> void: ui.open_panel("stand"), "small"))
