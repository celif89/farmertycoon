extends UIPanel
## Okno pola (src/ui/panels/field.js): zagony (zaznaczasz kafelki i zlecasz pracę), łąki (koszenie siana) i kolejka prac.
## Prace trafiają do kolejki – wykonuje je gospodarz albo pomocnik z rewirem „pole”, ręcznie albo ciągnikiem.
## args: {plotId?, bedId?} – działka i zagon do zaznaczenia (klik w zagon na mapie).

const Why := preload("res://ui/why.gd")
const C := preload("res://ui/panels/p2_common.gd")

var selected := {} # id zagonu → true
var method := "hand"
var crop: Variant = null
var fert := "manure"
var focus_plot: Variant = null
var tiles := {} # id zagonu → kafelek

var weather_line: Label
var lock_box: VBoxContainer
var tabs: VBoxContainer
var grid: HFlowContainer
var sel_info: Label
var details: VBoxContainer
var method_hand: Button
var method_machine: Button
var crop_select: OptionButton
var fert_select: OptionButton
var action_buttons: Array[Button] = []
var extras: HFlowContainer
var layout_box: VBoxContainer
var meadows_box: VBoxContainer
var queue_box: VBoxContainer
var dev: Control


func title() -> String:
	return "🌾 Pole"


func kind() -> String:
	return "field"


## Przestawianie i usuwanie: jeden zaznaczony zagon.
func object_id() -> String:
	return str(selected.keys()[0]) if selected.size() == 1 else ""


func width() -> float:
	return 560.0


func build(b: VBoxContainer) -> void:
	focus_plot = args.get("plotId")
	if args.get("bedId") != null:
		selected[args.bedId] = true
	b.add_theme_constant_override("separation", 6)
	weather_line = note(b, "")
	lock_box = VBoxContainer.new()
	b.add_child(lock_box)

	# --- zagony ---
	var beds_body := VBoxContainer.new()
	beds_body.add_theme_constant_override("separation", 6)
	grid = HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	beds_body.add_child(grid)
	var sel_row := buttons(beds_body)
	sel_row.add_child(button("Wszystkie", func() -> void: _select_by(func(_x: Dictionary) -> bool: return true), "tiny"))
	sel_row.add_child(button("Puste", func() -> void: _select_by(func(x: Dictionary) -> bool: return x.get("crop") == null), "tiny"))
	sel_row.add_child(button("Gotowe", func() -> void: _select_by(func(x: Dictionary) -> bool: return Fields.is_ready(x)), "tiny"))
	sel_row.add_child(button("Zachwaszczone", func() -> void: _select_by(func(x: Dictionary) -> bool: return float(x.get("weeds", 0.0)) > 0.3), "tiny"))
	sel_row.add_child(button("Odznacz", func() -> void:
		selected.clear()
		_changed(), "tiny"))
	sel_info = note(beds_body, "")
	var det_box := UIKit.boxed(beds_body, "Paper")
	details = VBoxContainer.new()
	details.add_theme_constant_override("separation", 3)
	det_box.add_child(details)

	var work_sec := section("Praca na zaznaczonych", beds_body)
	var how := buttons(work_sec)
	var how_l := UIKit.label("Jak:", "Note")
	how_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	how.add_child(how_l)
	method_hand = button("✋ Ręcznie", func() -> void:
		method = "hand"
		_changed(), "small")
	method_machine = button("🚜 Ciągnikiem", func() -> void:
		method = "machine"
		_changed(), "small")
	how.add_child(method_hand)
	how.add_child(method_machine)
	var r1 := buttons(work_sec)
	r1.add_child(_work_btn("🪓 Orka", "plow", "small"))
	crop_select = C.select_box(func(id: String) -> void:
		crop = id
		_changed())
	r1.add_child(crop_select)
	r1.add_child(_work_btn("🌱 Siew", "sow", "primary small"))
	var r2 := buttons(work_sec)
	fert_select = C.select_box(func(id: String) -> void: fert = id)
	fert_select.size_flags_horizontal = Control.SIZE_FILL
	r2.add_child(fert_select)
	r2.add_child(_work_btn("💩 Nawożenie", "fertilize", "small"))
	r2.add_child(_work_btn("🌿 Pielenie", "weed", "small"))
	r2.add_child(_work_btn("🧺 Zbiór", "harvest", "primary small"))
	extras = buttons(beds_body)
	layout_box = VBoxContainer.new()
	beds_body.add_child(layout_box)
	dev = C.device_section(self, beds_body, "field") # etap 5.1: deszczownia

	meadows_box = VBoxContainer.new()
	meadows_box.add_theme_constant_override("separation", 6)
	queue_box = VBoxContainer.new()
	queue_box.add_theme_constant_override("separation", 6)
	tabs = UIKit.tabs([
		{"id": "beds", "label": "🌱 Zagony", "body": beds_body},
		{"id": "meadow", "label": "🌿 Łąki", "body": meadows_box},
		{"id": "queue", "label": "📋 Kolejka prac", "body": queue_box},
	])
	b.add_child(tabs)


func _work_btn(text: String, action_id: String, style: String) -> Button:
	var bt := button(text, func() -> void: _work(action_id), style)
	action_buttons.append(bt)
	return bt


func _work(action_id: String) -> void:
	if selected.is_empty():
		toast("Najpierw zaznacz zagony (kliknij kafelki).")
		return
	var cmd := {"type": "fieldWork", "bedIds": selected.keys(), "action": action_id, "method": method}
	if action_id == "sow":
		cmd["crop"] = crop
	elif action_id == "fertilize":
		cmd["fert"] = fert
	var r := dispatch(cmd)
	if r.get("ok", false):
		var q := float(r.get("queued", 0.0))
		var sk := float(r.get("skipped", 0.0))
		toast("%s %s: %s w kolejce%s." % [UITexts.ACTION_ICONS[action_id], UITexts.ACTION_NAMES[action_id], C.n_beds(q),
			(" (pominięto %s)" % J.str(sk)) if sk > 0.0 else ""], "good", 2500)
		selected.clear()
		_changed()


func _select_by(pred: Callable) -> void:
	selected.clear()
	for bed in player.get("beds", []):
		if pred.call(bed):
			selected[bed.id] = true
	_changed()


## Zmiana wyboru w oknie – odśwież od razu (zwykłe odświeżenie czeka, gdy palec jest na oknie).
func _changed() -> void:
	refresh()


func refresh() -> void:
	var farm := player
	if farm.is_empty():
		return
	C.refresh_devices(dev)
	var st := state
	var d := data
	var cal := GameTime.calendar_of(st.time.minute, d)
	var w: Variant = Weather.today_weather(st)
	var fc: Array = Weather.forecast_for(st, d, farm)
	var fc_txt: Array = []
	for f in fc:
		fc_txt.append(UITexts.weather_text(d, f))
	UIKit.set_text(weather_line, "Dziś: %s · prognoza: %s%s%s" % [UITexts.weather_text(d, w), ", ".join(fc_txt),
		"" if Fields.can_work_fields(st, d) else " · ❄️ ziemia zamarznięta", " · 🛡️ ubezpieczone" if FarmTick.is_insured(st, d, farm) else ""])
	var unlocked := Progression.is_unlocked(d, farm, "field")
	var beds: Array = farm.get("beds", [])
	for id in selected.keys():
		var found := false
		for x in beds:
			if x.id == id:
				found = true
		if not found:
			selected.erase(id)

	part("lock", lock_box, unlocked, _render_lock.bind(d, unlocked))
	if shown(grid):
		_refresh_beds(st, d, farm, beds, unlocked, cal)
	var qsig: Array = []
	for q in farm.work.queue:
		qsig.append("%s%s%s%s" % [q.id, q.status, J.str(J.round(float(q.left) / 10.0)), str(q.get("blocked"))])
	var owned: Array = Land.farm_plots(st, farm)
	if shown(meadows_box):
		part("meadows", meadows_box, [farm.get("meadows", []).map(func(m: Dictionary) -> Array: return [m.plotId, m.get("cuts"), m.get("year"), snappedf(float(m.get("grass", 0.0)), 0.02)]), owned, qsig.size(), cal.day,
			farm.get("development", {}).get("owned"), farm.machines.get("tractor") != null, Machines.has_tool(farm, "mower"), beds.size(), farm.buildings.size(), farm.coops.size()], _render_meadows.bind(st, d, farm, owned, cal))
	part("queue", queue_box, qsig, _render_queue.bind(st, d, farm))


func _render_lock(d: Dictionary, unlocked: bool) -> void:
	UIKit.clear(lock_box)
	if unlocked:
		return
	var lb := UIKit.boxed(lock_box, "Inset")
	var lr := HBoxContainer.new()
	lr.add_theme_constant_override("separation", 8)
	lb.add_child(lr)
	lr.add_child(UIKit.para("🔒 Zagony na polu odblokujesz %s." % Progression.unlock_hint(d, "field"), "NoteWarn"))
	lr.add_child(button("🌳 Rozwój gospodarstwa", func() -> void: ui.open_panel("development"), "small"))


## Zakładka „Zagony”: kafelki, zaznaczony zagon, wybór pracy, kombajn, nowe zagony.
func _refresh_beds(st: Dictionary, d: Dictionary, farm: Dictionary, beds: Array, unlocked: bool, cal: Dictionary) -> void:
	part("grid", grid, [beds.map(func(x: Dictionary) -> Array: return [x.id, x.plotId, x.x, x.z]), unlocked], _render_grid.bind(d, beds, unlocked))
	_refresh_tiles(d, farm, beds)
	var n := float(selected.size())
	UIKit.set_text(sel_info, ("Zaznaczono: %s (klik – zaznacz/odznacz)." % C.n_beds(n)) if n > 0.0 else "Kliknij kafelki zagonów, żeby je zaznaczyć.")
	var first: Variant = null
	for x in beds:
		if selected.has(x.id):
			first = x
			break
	details.get_parent().visible = first != null
	if first != null:
		part("details", details, [first.id, first.soil, first.get("crop"), first.get("lastCrop"), first.get("readyDay"), first.get("damage"), first.get("overripe"), snappedf(float(first.get("growth", 0.0)), 0.01),
			snappedf(float(first.get("moisture", 0.0)), 0.05), snappedf(float(first.get("fertility", 0.0)), 0.05), snappedf(float(first.get("weeds", 0.0)), 0.05), cal.day], _bed_details.bind(st, d, farm, first))

	# tryb pracy
	var tractor: Variant = farm.machines.get("tractor")
	if method == "machine" and tractor == null:
		method = "hand"
	method_hand.theme_type_variation = UIKit.btn_variation("primary small" if method == "hand" else "small")
	method_machine.theme_type_variation = UIKit.btn_variation("primary small" if method == "machine" else "small")
	UIKit.gate(method_machine, [Why.when(tractor == null, "Nie masz ciągnika. Kupisz go w miasteczku (🏘️)."), "" if tractor != null else Why.unlock(d, farm, "tractor")])
	method_machine.tooltip_text = ("%sPaliwo: %s l" % ["Zepsuty! " if J.truthy(tractor.get("broken")) else "", J.str(J.round(float(farm.inventory.get("fuel", 0.0)) * 10.0) / 10.0)]) if tractor != null else ""
	for bt in action_buttons:
		UIKit.gate(bt, [Why.unlock(d, farm, "field"), Why.when(unlocked and selected.is_empty(), "Najpierw zaznacz zagony na planie pola.")])
	crop_select.disabled = not unlocked
	fert_select.disabled = not unlocked
	if changed("crops", [cal.day, crop, fert, floorf(float(farm.inventory.get("manure", 0.0))), floorf(float(farm.inventory.get("fertilizer", 0.0)))]):
		_fill_selects(st, d, farm)
	var rental: Variant = farm.machines.get("combineRental")
	var insured := FarmTick.is_insured(st, d, farm)
	var ready_grain := 0.0
	for x in beds:
		if Fields.is_ready(x) and J.truthy(Fields.crop_def(d, x.crop).get("grain")) and Work.bed_task(farm, x.id) == null:
			ready_grain += 1.0
	part("extras", extras, [ready_grain, rental, insured, unlocked, Machines.has_tool(farm, "combine")], _render_extras.bind(d, farm, ready_grain, rental, insured, unlocked))
	part("layout", layout_box, [Land.farm_plots(st, farm), farm.get("meadows", []).size(), unlocked], _render_layout.bind(d, farm, Land.farm_plots(st, farm), unlocked))


## Rośliny do wyboru (tylko te, które można teraz siać) i nawozy.
func _fill_selects(st: Dictionary, d: Dictionary, farm: Dictionary) -> void:
	var opts: Array = []
	for e in J.entries(d.crops.crops):
		if not Fields.can_sow(st, d, e[0]):
			continue
		var c: Dictionary = e[1]
		var ready: Variant = Fields.estimate_ready_day(st, d, e[0])
		var when := "nie zdąży przed zimą!" if ready == null else "zbiór ok. dnia %s" % J.str(ready)
		opts.append([e[0], "%s %s (%s, %s)" % [c.icon, c.name, UITexts.zl(c.seedCost), when]])
	if opts.is_empty():
		opts.append(["", "— nic się teraz nie sieje —"])
	var picked := C.set_options(crop_select, opts, crop)
	crop = picked if picked != "" else null
	fert = C.set_options(fert_select, [
		["manure", "💩 Obornik (%s)" % J.str(floorf(float(farm.inventory.get("manure", 0.0))))],
		["fertilizer", "🧪 Nawóz (%s)" % J.str(floorf(float(farm.inventory.get("fertilizer", 0.0))))]], fert)


## Kombajn i ubezpieczenie.
func _render_extras(d: Dictionary, farm: Dictionary, ready_grain: float, rental: Variant, insured: bool, unlocked: bool) -> void:
	UIKit.clear(extras)
	if not Machines.has_tool(farm, "combine"):
		var cb := button(("🚜 Kombajn zamówiony na dzień %s" % J.str(rental.day)) if rental != null else
			"🚜 Wynajmij kombajn na jutro (%s zag. × %s)" % [J.str(ready_grain), UITexts.zl(d.machines.combineRental.pricePerBed)],
			func() -> void: dispatch({"type": "rentCombine"}), "small")
		UIKit.gate(cb, ["Kombajn jest już zamówiony."] if rental != null else [Why.when(ready_grain == 0.0, "Nie ma teraz dojrzałego zboża do skoszenia.")])
		extras.add_child(cb)
	var ins := button("🛡️ Uprawy ubezpieczone do końca pory roku" if insured else "🛡️ Ubezpiecz uprawy na tę porę roku (%s)" % UITexts.zl(d.weather.insurance.pricePerSeason),
		func() -> void: dispatch({"type": "buyInsurance"}), "small",
		"Wypłaca %s%% strat po gradzie, przymrozku i suszy." % J.str(J.round(float(d.weather.insurance.payout) * 100.0)))
	UIKit.gate(ins, ["Uprawy są już ubezpieczone."] if insured else [Why.unlock(d, farm, "field")])
	extras.add_child(ins)


## Wytyczanie pola na działkach.
func _render_layout(d: Dictionary, farm: Dictionary, owned: Array, unlocked: bool) -> void:
	UIKit.clear(layout_box)
	var ls := section("Nowe zagony", layout_box)
	note(ls, "Zagon ma %s×%s m i kosztuje %s (wytyczenie miedzy). Pole wypełni wolne miejsce na działce." % [J.str(d.crops.bed.size), J.str(d.crops.bed.size), UITexts.zl(d.crops.bed.markCost)])
	var lrow := buttons(ls)
	for pid in owned:
		if Fields.find_meadow(farm, pid) != null:
			continue
		var p: String = pid
		var lb2 := button("📐 Wytycz pole: %s" % Land.plot_def(d, pid).name, func() -> void: dispatch({"type": "layoutField", "plotId": p}), "small")
		UIKit.gate(lb2, [Why.unlock(d, farm, "field")])
		lrow.add_child(lb2)


func _render_grid(d: Dictionary, beds: Array, unlocked: bool) -> void:
	UIKit.clear(grid)
	tiles = {}
	if beds.is_empty():
		var em := UIKit.para("Nie masz jeszcze zagonów. Wytycz pole na swojej działce (niżej)." if unlocked else "Zagony pojawią się po odblokowaniu pola.", "Note")
		grid.add_child(em)
		return
	var plots: Array = []
	for x in beds:
		if not plots.has(x.plotId):
			plots.append(x.plotId)
	if focus_plot != null and not plots.has(focus_plot):
		plots.push_front(focus_plot)
	var tile := 40.0 if ui.touch else 34.0
	for pid in plots:
		var list: Array = beds.filter(func(x: Dictionary) -> bool: return x.plotId == pid)
		list = J.sorted(list, func(a: Dictionary, b2: Dictionary) -> float: return (float(a.z) - float(b2.z)) if a.z != b2.z else (float(a.x) - float(b2.x)))
		var xs := {}
		for x in list:
			xs[J.str(x.x)] = true
		var card := UIKit.boxed(grid, "Paper")
		card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)
		var head := HBoxContainer.new()
		var pname := UIKit.label("%s · %s" % [Land.plot_def(d, pid).name, C.n_beds(float(list.size()))], "Small")
		pname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(pname)
		var p: String = pid
		head.add_child(button("👀", func() -> void: C.focus(ui, "plot:" + p, 40.0), "tiny", "Pokaż na mapie"))
		v.add_child(head)
		var g := GridContainer.new()
		g.columns = maxi(1, mini(8, xs.size()))
		g.add_theme_constant_override("h_separation", 5)
		g.add_theme_constant_override("v_separation", 5)
		v.add_child(g)
		for x in list:
			var id: String = x.id
			var t := C.bed_tile(tile, func() -> void:
				if selected.has(id):
					selected.erase(id)
				else:
					selected[id] = true
				_changed())
			g.add_child(t)
			tiles[id] = t
	_refresh_tiles(d, player, beds)


## Kafelki zostają na miejscu – zmienia się tylko to, co na nich narysowane.
func _refresh_tiles(d: Dictionary, farm: Dictionary, beds: Array) -> void:
	for bed in beds:
		if tiles.has(bed.id):
			_set_tile(tiles[bed.id], d, farm, bed)


func _set_tile(t: Button, d: Dictionary, farm: Dictionary, bed: Dictionary) -> void:
	var task: Variant = Work.bed_task(farm, bed.id)
	var phase := Fields.bed_phase(d, bed)
	var c: Variant = Fields.crop_def(d, bed.crop) if bed.get("crop") != null else null
	var label := ""
	if task != null:
		label = UITexts.ACTION_ICONS.get(task.action, "")
	elif c != null:
		label = c.icon if phase >= 3.0 else (["·", "🌱", "🌿"][int(phase)] if phase < 3.0 else "🌱")
	elif bed.soil == "plowed":
		label = "≡"
	elif bed.soil == "stubble":
		label = "⋰"
	var look := {"soil": bed.soil, "crop_color": Color(str(c.color)) if c != null and c.get("color") != null else null,
		"grow": snappedf(float(bed.get("growth", 0.0)), 0.01), "ready": Fields.is_ready(bed), "selected": selected.has(bed.id), "weedy": float(bed.get("weeds", 0.0)) > 0.3,
		"label": label}
	if t.get_meta("look", {}) != look:
		t.set_meta("look", look)
		t.call("set_bed", look)
	var tip: String = ("%s: %s (%s%%)" % [c.name, UITexts.PHASE_NAMES[int(phase)], J.str(J.round(minf(1.0, float(bed.growth)) * 100.0))]) if c != null else str(UITexts.SOIL_NAMES.get(bed.soil, bed.soil))
	if t.tooltip_text != tip:
		t.tooltip_text = tip


func _bed_details(st: Dictionary, d: Dictionary, farm: Dictionary, bed: Dictionary) -> void:
	UIKit.clear(details)
	var c: Variant = Fields.crop_def(d, bed.crop) if bed.get("crop") != null else null
	if c != null:
		var full := bed.duplicate()
		full["growth"] = 1.0
		var y := Fields.expected_yield(st, d, farm, full)
		var phase := Fields.bed_phase(d, bed)
		details.add_child(UIKit.rich("[b]%s %s[/b] – %s%s%s" % [c.icon, UITexts.bb(c.name), UITexts.PHASE_NAMES[int(phase)],
			"" if Fields.is_ready(bed) else ", wzrost %s%%" % J.str(J.round(float(bed.growth) * 100.0)),
			(", zbiór ok. dnia %s" % J.str(bed.readyDay)) if bed.get("readyDay") != null else ""]))
		var unit := "szt." if c.item == "pumpkin" or c.item == "cabbage" else "kg"
		var extra := ""
		if float(bed.get("damage", 0.0)) > 0.0:
			extra += " · szkody %s%%" % J.str(J.round(float(bed.damage) * 100.0))
		if float(bed.get("overripe", 0.0)) > 0.0:
			extra += " · przejrzałe −%s%%" % J.str(J.round(float(bed.overripe) * 100.0))
		if bed.get("lastCrop") != null and bed.lastCrop == bed.crop:
			extra += " · ⚠️ ta sama roślina co poprzednio (−20%)"
		note(details, "Spodziewany plon: ok. %s %s (%s)%s" % [J.str(J.round(y)), unit, UITexts.item_label(d, c.item), extra])
	else:
		var prev := ""
		if bed.get("lastCrop") != null:
			var lc: Variant = Fields.crop_def(d, bed.lastCrop)
			prev = " · poprzednio: %s" % (lc.name if lc != null else str(bed.lastCrop))
		details.add_child(UIKit.rich("[b]Pusty zagon[/b] – %s%s" % [UITexts.SOIL_NAMES.get(bed.soil, bed.soil), prev]))
	var B: Dictionary = d.crops.bed
	var moist := float(bed.get("moisture", 0.0))
	var fertil := float(bed.get("fertility", 0.0))
	var weeds := float(bed.get("weeds", 0.0))
	C.meters_row(details, [
		["💧 wilgoć", moist, "low" if moist < float(B.dryThreshold) else "water"],
		["🟫 żyzność", fertil / float(B.maxFertility), "low" if fertil < 0.6 else ""],
		["🌿 chwasty", weeds, "low" if weeds > 0.3 else "clean"]])


func _render_meadows(st: Dictionary, d: Dictionary, farm: Dictionary, owned: Array, cal: Dictionary) -> void:
	UIKit.clear(meadows_box)
	note(meadows_box, "Łąka to cała działka pod trawę. Krowy pasą się na niej od wiosny do jesieni (mniej siana w żłobie), a latem kosisz siano (do 2 razy w roku). Siano trzymasz w stodole.")
	var meadow_ok := Progression.is_unlocked(d, farm, "meadow")
	if not meadow_ok:
		meadows_box.add_child(UIKit.lock_for(d, "meadow"))
	var non_home: Array = owned.filter(func(pid: Variant) -> bool: return not J.truthy(Land.plot_def(d, pid).get("home")))
	if non_home.is_empty():
		note(meadows_box, "Na łąkę potrzebna jest osobna działka (nie siedlisko). Kupisz ją w oknie Budowa → Działki.")
		return
	var reasons := {"notMowSeason": "kosi się latem", "mownEnough": "już skoszona 2×", "grassTooShort": "trawa za niska"}
	for pid in non_home:
		var m: Variant = Fields.find_meadow(farm, pid)
		var p: Dictionary = Land.plot_def(d, pid)
		var plot_id: String = pid
		if m == null:
			var has_stuff := false
			for x in farm.get("beds", []):
				has_stuff = has_stuff or x.plotId == pid
			for x in farm.get("buildings", []):
				has_stuff = has_stuff or x.get("plotId") == pid
			for x in farm.get("coops", []):
				has_stuff = has_stuff or x.get("plotId") == pid
			var mb := button("🌿 Zrób tu łąkę", func() -> void: dispatch({"type": "setMeadow", "plotId": plot_id}), "small")
			UIKit.gate(mb, [Why.unlock(d, farm, "meadow"), Why.when(has_stuff, "Na tej działce stoją budynki albo zagony. Łąka zajmuje całą działkę.")])
			C.row_card(meadows_box, p.name, "%s m²%s" % [J.str(J.round(Land.plot_area(d, pid))), " · zajęta (zagony lub budynki)" if has_stuff else ""], [mb], [], "🟩")
			continue
		var can: Dictionary = Fields.can_mow(st, d, farm, m)
		var busy := false
		for q in farm.work.queue:
			busy = busy or q.get("plotId") == pid
		var mow_hand := button("🌾 Koś ręcznie", func() -> void: dispatch({"type": "mow", "plotId": plot_id, "method": "hand"}), "small")
		var mow_machine := button("🚜 Koś kosiarką", func() -> void: dispatch({"type": "mow", "plotId": plot_id, "method": "machine"}), "small")
		var no_mow := ["Koszenie jest już w kolejce prac." if busy else ("" if can.ok else str({"notMowSeason": "Łąkę kosi się latem.", "mownEnough": "Ta łąka jest już w tym roku skoszona dwa razy.", "grassTooShort": "Trawa jest jeszcze za niska."}.get(str(can.get("reason")), "Teraz nie można kosić.")))]
		UIKit.gate(mow_hand, no_mow)
		UIKit.gate(mow_machine, no_mow + [Why.when(farm.machines.get("tractor") == null, "Nie masz ciągnika. Kupisz go w miasteczku (🏘️)."), Why.when(not Machines.has_tool(farm, "mower"), "Nie masz kosiarki. Kupisz ją w miasteczku (🏘️).")])
		var close_m := button("✖ Zlikwiduj łąkę", func() -> void: dispatch({"type": "setMeadow", "plotId": plot_id, "on": false}), "tiny")
		var cuts: float = float(m.cuts) if J.eq(m.get("year"), cal.year) else 0.0
		var txt := "%s m² trawy · koszenia w tym roku: %s/%s · teraz ok. %s bel siana%s%s" % [J.str(J.round(Fields.meadow_area(st, d, farm, pid))), J.str(cuts),
			J.str(d.crops.meadow.cutsPerYear), J.str(Fields.mow_yield(st, d, farm, m)), " · ⏳ koszenie w kolejce" if busy else "",
			"" if can.ok else " · " + str(reasons.get(str(can.get("reason")), ""))]
		C.row_card(meadows_box, "🌿 " + p.name, txt, [mow_hand, mow_machine, close_m], [C.meter(float(m.get("grass", 0.0)), "water")])


func _render_queue(st: Dictionary, d: Dictionary, farm: Dictionary) -> void:
	UIKit.clear(queue_box)
	var hours: Array = d.machines.workHours
	note(queue_box, "Prace idą w godzinach %s:00–%s:00 (nie zimą). Pracujesz ty i pomocnicy z grafikiem „pole”. Ciągnik robi jedną pracę naraz." % [J.str(hours[0]), J.str(hours[1])])
	var q: Array = farm.work.queue
	var beds: Array = farm.get("beds", [])
	if q.is_empty():
		note(queue_box, "Kolejka pusta.")
	for task in q:
		var bed: Variant = null
		if task.get("bedId") != null:
			for x in beds:
				if x.id == task.bedId:
					bed = x
		var where := ""
		if task.get("targetFarmId") != null:
			var owner := ""
			for f in st.farms:
				if f.id == task.targetFarmId:
					owner = str(f.get("owner", ""))
			where = "u sąsiada (%s)" % owner
		elif bed != null:
			where = "zagon %d" % (beds.find(bed) + 1)
		elif task.get("plotId") != null:
			where = Land.plot_def(d, task.plotId).name
		var progress := 1.0 - float(task.left) / maxf(1.0, float(task.duration))
		var worker := "ty" if task.get("worker") == "farmer" else str(task.get("worker"))
		var status := "czeka"
		if task.get("blocked") == "noFuel":
			status = "⛽ brak paliwa!"
		elif task.get("blocked") == "broken":
			status = "🔧 ciągnik zepsuty"
		elif task.status == "running":
			status = "pracuje: " + worker
		var cname := ""
		if task.get("crop") != null:
			cname = " – " + str(Fields.crop_def(d, task.crop).name)
		var right: Array = []
		if not J.truthy(task.get("service")):
			var tid: String = task.id
			right.append(button("✖", func() -> void: dispatch({"type": "cancelWork", "taskId": tid}), "tiny", "Anuluj pracę"))
		C.row_card(queue_box, "%s %s%s %s" % [UITexts.ACTION_ICONS.get(task.action, ""), UITexts.ACTION_NAMES.get(task.action, task.action), cname, "🚜" if task.method == "machine" else "✋"],
			"%s · %s · ok. %s h" % [where, status, J.str(maxf(1.0, J.round(float(task.left) / 60.0 * 10.0) / 10.0))], right, [C.meter(progress, "")])
	tabs.call("set_label", "queue", "📋 Kolejka prac%s" % ((" (%d)" % q.size()) if q.size() > 0 else ""))
