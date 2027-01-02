extends UIPanel
## Okno ogródka (src/ui/panels/garden.js): grządki 2×2 m przy domu, grządki pod folią w szklarni i zagonek ziemniaków dla świnki.
## Kafelek = grządka: stuknięcie zaznacza/odznacza. Prace (przekopanie, siew, podlewanie konewką, pielenie, zbiór, nawożenie)
## trafiają do tej samej kolejki prac co na polu – robisz je ty albo pomocnik w godzinach pracy.
## args: {bedId?, coverId?} – grządka do zaznaczenia albo szklarnia (wszystkie jej grządki).

const Why := preload("res://ui/why.gd")
const C := preload("res://ui/panels/p2_common.gd")
const BuildMode := preload("res://ui/panels/p2_build_mode.gd")

const DRY := 0.3 # poniżej – grządka „sucha” (podlej)
const FERTS := ["rabbitManure", "manure", "fertilizer"]

var selected := {}
var crop: Variant = null
var fert: Variant = null
var sig := ""

var weather_line: Label
var lock_box: VBoxContainer
var groups: HFlowContainer
var sel_info: Label
var details: VBoxContainer
var crop_select: OptionButton
var fert_select: OptionButton
var action_buttons: Array[Button] = []
var water_all: Button
var harvest_all: Button
var weed_all: Button
var whole_info: Label
var slug_box: VBoxContainer
var new_box: VBoxContainer
var queue_box: VBoxContainer
var dev: Control


func title() -> String:
	return "🥕 Ogródek"


func kind() -> String:
	return "garden"


## Przestawianie i usuwanie: jedna zaznaczona grządka albo cała szklarnia.
func object_id() -> String:
	if selected.size() == 1:
		var b: Variant = Fields.find_bed(player, selected.keys()[0])
		if b != null:
			return str(b.cover) if J.truthy(b.get("cover")) else str(b.id)
	return str(J.nz(args.get("coverId"), ""))


func width() -> float:
	return 540.0


## Grządki ogródka gracza (ogródek, szklarnia, zagonek).
static func garden_beds(farm: Dictionary) -> Array:
	return (farm.get("beds", []) as Array).filter(func(b: Dictionary) -> bool: return J.truthy(b.get("garden")))


func build(b: VBoxContainer) -> void:
	if args.get("bedId") != null:
		selected[args.bedId] = true
	if args.get("coverId") != null:
		for x in garden_beds(player):
			if x.get("cover") == args.coverId:
				selected[x.id] = true
	b.add_theme_constant_override("separation", 6)
	weather_line = note(b, "")
	lock_box = VBoxContainer.new()
	b.add_child(lock_box)

	var s1 := section("🥕 Grządki")
	groups = HFlowContainer.new()
	groups.add_theme_constant_override("h_separation", 10)
	groups.add_theme_constant_override("v_separation", 10)
	s1.add_child(groups)
	var sel_row := buttons(s1)
	sel_row.add_child(button("Wszystkie", func() -> void: _select_by(func(_x: Dictionary) -> bool: return true), "small"))
	sel_row.add_child(button("Puste", func() -> void: _select_by(func(x: Dictionary) -> bool: return x.get("crop") == null), "small"))
	sel_row.add_child(button("Suche", func() -> void: _select_by(func(x: Dictionary) -> bool: return x.get("crop") != null and float(x.get("moisture", 0.0)) < DRY), "small"))
	sel_row.add_child(button("Gotowe", func() -> void: _select_by(func(x: Dictionary) -> bool: return Fields.is_ready(x)), "small"))
	sel_row.add_child(button("Odznacz", func() -> void:
		selected.clear()
		_changed(), "small"))
	sel_info = note(s1, "")
	var det_box := UIKit.boxed(s1, "Paper")
	details = VBoxContainer.new()
	details.add_theme_constant_override("separation", 3)
	det_box.add_child(details)

	var s2 := section("Praca na zaznaczonych")
	var r1 := buttons(s2)
	r1.add_child(_work_btn("⛏️ Przekop", "plow", ""))
	crop_select = C.select_box(func(id: String) -> void:
		crop = id
		_changed())
	r1.add_child(crop_select)
	r1.add_child(_work_btn("🌱 Posiej", "sow", "primary"))
	var r2 := buttons(s2)
	r2.add_child(_work_btn("🚿 Podlej", "water", ""))
	r2.add_child(_work_btn("🌿 Odchwaść", "weed", ""))
	r2.add_child(_work_btn("🧺 Zbierz", "harvest", "primary"))
	var r3 := buttons(s2)
	fert_select = C.select_box(func(id: String) -> void: fert = id)
	r3.add_child(fert_select)
	r3.add_child(_work_btn("💩 Nawieź", "fertilize", ""))

	var s3 := section("Cały ogródek")
	var r4 := buttons(s3)
	water_all = button("🚿 Podlej wszystko", func() -> void: _work("water", _free(func(x: Dictionary) -> bool: return x.get("crop") != null and float(x.get("moisture", 0.0)) < 0.9)), "primary")
	harvest_all = button("🧺 Zbierz gotowe", func() -> void: _work("harvest", _free(func(x: Dictionary) -> bool: return Fields.is_ready(x))), "primary")
	weed_all = button("🌿 Odchwaść wszystko", func() -> void: _work("weed", _free(func(x: Dictionary) -> bool: return float(x.get("weeds", 0.0)) >= 0.15)))
	r4.add_child(water_all)
	r4.add_child(harvest_all)
	r4.add_child(weed_all)
	whole_info = note(s3, "")

	slug_box = section("🐌 Ślimaki")
	dev = C.device_section(self, b, "garden") # etap 5.1: linia kroplująca, ściółka
	new_box = section("➕ Nowe grządki i szklarnia")
	queue_box = VBoxContainer.new()
	b.add_child(queue_box)


func _work_btn(text: String, action_id: String, style: String) -> Button:
	var bt := button(text, func() -> void:
		var extra := {}
		if action_id == "sow":
			extra = {"crop": crop}
		elif action_id == "fertilize":
			extra = {"fert": fert}
		_work(action_id, selected.keys(), extra), style)
	action_buttons.append(bt)
	return bt


func _work(action_id: String, ids: Array, extra: Dictionary = {}) -> void:
	if ids.is_empty():
		toast("Najpierw zaznacz grządki (stuknij kafelki).")
		return
	var cmd := {"type": "fieldWork", "bedIds": ids, "action": action_id, "method": "hand"}
	cmd.merge(extra)
	var r := dispatch(cmd)
	if r.get("ok", false):
		var q := float(r.get("queued", 0.0))
		var sk := float(r.get("skipped", 0.0))
		toast("%s %s: %s %s w kolejce%s." % [UITexts.ACTION_ICONS[action_id], UITexts.ACTION_NAMES[action_id], J.str(q), UITexts.plural(q, "grządka", "grządki", "grządek"),
			(" (pominięto %s)" % J.str(sk)) if sk > 0.0 else ""], "good", 2500)
		selected.clear()
		_changed()


## Grządki bez pracy w kolejce, spełniające warunek (do przycisków „cały ogródek”).
func _free(pred: Callable) -> Array:
	var out: Array = []
	for x in garden_beds(player):
		if Work.bed_task(player, x.id) == null and pred.call(x):
			out.append(x.id)
	return out


func _select_by(pred: Callable) -> void:
	selected.clear()
	for x in garden_beds(player):
		if pred.call(x):
			selected[x.id] = true
	_changed()


func _changed() -> void:
	sig = ""
	refresh()


func refresh() -> void:
	var farm := player
	if farm.is_empty():
		return
	C.refresh_devices(dev)
	var st := state
	var d := data
	var beds := garden_beds(farm)
	var now := float(st.time.minute)
	for id in selected.keys():
		if not beds.any(func(x: Dictionary) -> bool: return x.id == id):
			selected.erase(id)
	var queue: Array = (farm.get("work", {}).get("queue", []) as Array).filter(func(t: Dictionary) -> bool: return beds.any(func(x: Dictionary) -> bool: return x.id == t.get("bedId")))
	var parts: Array = []
	for x in beds:
		parts.append([x.id, x.soil, x.get("crop"), Fields.bed_phase(d, x), J.round(float(x.get("weeds", 0.0)) * 10.0), J.round(float(x.get("moisture", 0.0)) * 10.0),
			J.round(float(x.get("fertility", 0.0)) * 10.0), J.round(float(x.get("growth", 0.0)) * 20.0), J.round(float(x.get("damage", 0.0)) * 10.0)])
	var qsig: Array = []
	for q in queue:
		qsig.append("%s%s%s" % [q.id, q.status, J.str(J.round(float(q.left) / 5.0))])
	var s := JSON.stringify([parts, selected.keys(), crop, qsig, floorf(float(farm.cash)), farm.inventory, (farm.buildings as Array).size(),
		float(farm.get("slugGuardUntil", 0.0)) > now, floorf(now / 60.0), farm.get("development", {}).get("owned"), ui.touch])
	if s == sig:
		return
	sig = s
	var cal := GameTime.calendar_of(now, d)
	var w: Variant = Weather.today_weather(st)
	var fc: Array = Weather.forecast_for(st, d, farm).slice(0, 2)
	var fc_txt: Array = []
	for f in fc:
		fc_txt.append(UITexts.weather_text(d, f))
	UIKit.set_text(weather_line, "Dziś: %s · potem: %s%s" % [UITexts.weather_text(d, w), ", ".join(fc_txt),
		"" if Fields.can_work_fields(st, d) else " · ❄️ ziemia zamarznięta (pracuje się tylko w szklarni)"])
	var unlocked := Progression.is_unlocked(d, farm, "garden") or beds.any(func(x: Dictionary) -> bool: return J.truthy(x.get("patch")))
	UIKit.clear(lock_box)
	if not unlocked:
		var lb := UIKit.boxed(lock_box, "Inset")
		var lr := HBoxContainer.new()
		lr.add_theme_constant_override("separation", 8)
		lb.add_child(lr)
		lr.add_child(UIKit.para("🔒 Ogródek odblokujesz %s." % Progression.unlock_hint(d, "garden"), "NoteWarn"))
		lr.add_child(button("🌳 Rozwój", func() -> void: ui.open_panel("development", {"branch": "garden"}), "small"))

	# ---- kafelki grządek: ogródek, szklarnia, zagonek ----
	UIKit.clear(groups)
	var groups_def := [
		["Ogródek przy domu", beds.filter(func(x: Dictionary) -> bool: return not J.truthy(x.get("cover")) and not J.truthy(x.get("patch")))],
		["🫧 Szklarnia (pod folią)", beds.filter(func(x: Dictionary) -> bool: return J.truthy(x.get("cover")))],
		["🥔 Zagonek ziemniaków dla świnki", beds.filter(func(x: Dictionary) -> bool: return J.truthy(x.get("patch")))],
	]
	var tile := 44.0 if ui.touch else 40.0
	var any := false
	for gdef in groups_def:
		var list: Array = gdef[1]
		if list.is_empty():
			continue
		any = true
		var card := UIKit.boxed(groups, "Paper")
		card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)
		v.add_child(UIKit.label("%s · %d" % [gdef[0], list.size()], "Small"))
		var g := GridContainer.new()
		g.columns = mini(6, list.size())
		g.add_theme_constant_override("h_separation", 6)
		g.add_theme_constant_override("v_separation", 6)
		v.add_child(g)
		for x in list:
			g.add_child(_tile(d, farm, x, tile))
	if not any:
		groups.add_child(UIKit.para("Nie masz jeszcze grządek – załóż pierwszą niżej (➕).", "Note"))
	var n := float(selected.size())
	UIKit.set_text(sel_info, ("Zaznaczono: %s %s." % [J.str(n), UITexts.plural(n, "grządkę", "grządki", "grządek")]) if n > 0.0
		else "Stuknij kafelek, żeby zaznaczyć grządkę (drugie stuknięcie odznacza).")
	var first: Variant = null
	for x in beds:
		if selected.has(x.id):
			first = x
			break
	UIKit.clear(details)
	details.get_parent().visible = first != null
	if first != null:
		_bed_details(st, d, farm, first)

	# ---- siew: tylko rośliny, które teraz da się posiać na zaznaczonej grządce ----
	var ref: Variant = first
	if ref == null:
		for x in beds:
			if not J.truthy(x.get("cover")) and not J.truthy(x.get("patch")):
				ref = x
				break
	if ref == null:
		ref = {"garden": true}
	var sowable: Array = []
	for e in J.entries(d.crops.crops):
		if not J.truthy(e[1].get("fieldOnly")) and Fields.can_sow(st, d, e[0], now, ref):
			sowable.append(e)
	sowable = J.sorted(sowable, func(a: Array, b2: Array) -> float:
		var ga := 1.0 if J.truthy(a[1].get("garden")) else 0.0
		var gb := 1.0 if J.truthy(b2[1].get("garden")) else 0.0
		return (gb - ga) if gb != ga else float(a[1].growDays) - float(b2[1].growDays))
	var opts: Array = []
	for e in sowable:
		var c: Dictionary = e[1]
		var when := ""
		if J.truthy(ref.get("cover")):
			when = "%s dni" % J.str(c.growDays)
		else:
			var ready: Variant = Fields.estimate_ready_day(st, d, e[0])
			when = "nie zdąży przed zimą!" if ready == null else "zbiór ok. dnia %s" % J.str(ready)
		opts.append([e[0], "%s %s – nasiona %s, %s" % [c.icon, c.name, UITexts.zl(Fields.seed_cost_for(d, ref, e[0])), when]])
	if opts.is_empty():
		opts.append(["", "— %s: nic się teraz nie sieje —" % str(cal.season.name).to_lower()])
	var picked := C.set_options(crop_select, opts, crop)
	crop = picked if picked != "" else null
	var inv: Dictionary = farm.inventory
	var fopts: Array = FERTS.filter(func(f: String) -> bool: return f == "rabbitManure" or float(inv.get(f, 0.0)) >= 1.0)
	if fert == null or not fopts.has(fert):
		fert = "rabbitManure"
		for f in fopts:
			if float(inv.get(f, 0.0)) >= 1.0:
				fert = f
				break
	var fitems: Array = []
	for f in fopts:
		fitems.append([f, "%s (%s)" % [UITexts.item_label(d, f), J.str(floorf(float(inv.get(f, 0.0))))]])
	fert = C.set_options(fert_select, fitems, fert)
	for bt in action_buttons:
		UIKit.gate(bt, [Why.unlock(d, farm, "garden"), Why.when(unlocked and selected.is_empty(), "Najpierw zaznacz grządki (stuknij kafelek).")])
	crop_select.disabled = not unlocked
	fert_select.disabled = not unlocked

	# ---- cały ogródek ----
	var thirsty := float(_free(func(x: Dictionary) -> bool: return x.get("crop") != null and float(x.get("moisture", 0.0)) < 0.9).size())
	var ready_n := float(_free(func(x: Dictionary) -> bool: return Fields.is_ready(x)).size())
	var weedy := float(_free(func(x: Dictionary) -> bool: return float(x.get("weeds", 0.0)) >= 0.15).size())
	UIKit.gate(water_all, [Why.when(thirsty == 0.0, "Żadna grządka nie potrzebuje teraz wody.")])
	UIKit.set_text(water_all, "🚿 Podlej wszystko%s" % ((" (%s)" % J.str(thirsty)) if thirsty > 0.0 else ""))
	UIKit.gate(harvest_all, [Why.when(ready_n == 0.0, "Nic jeszcze nie dojrzało.")])
	UIKit.set_text(harvest_all, "🧺 Zbierz gotowe%s" % ((" (%s)" % J.str(ready_n)) if ready_n > 0.0 else ""))
	UIKit.gate(weed_all, [Why.when(weedy == 0.0, "Grządki są czyste, nie ma chwastów.")])
	UIKit.set_text(weed_all, "🌿 Odchwaść%s" % ((" (%s)" % J.str(weedy)) if weedy > 0.0 else ""))
	var dry_now := float(beds.filter(func(x: Dictionary) -> bool: return x.get("crop") != null and float(x.get("moisture", 0.0)) < DRY).size())
	var hours: Array = d.machines.workHours
	UIKit.set_text(whole_info, "%sPod folią ziemia wysycha szybciej. Prace w godzinach %s:00–%s:00." % [
		("💧 Suchych grządek: %s – podlej konewką, zanim rośliny przestaną rosnąć. " % J.str(dry_now)) if dry_now > 0.0 else "", J.str(hours[0]), J.str(hours[1])])
	whole_info.theme_type_variation = "NoteWarn" if dry_now > 0.0 else "Note"

	_render_slugs(st, d, farm, beds, now)
	_render_new(st, d, farm)
	_render_queue(d, beds, queue)


func _tile(d: Dictionary, farm: Dictionary, bed: Dictionary, sz: float) -> Button:
	var task: Variant = Work.bed_task(farm, bed.id)
	var phase := Fields.bed_phase(d, bed)
	var c: Variant = Fields.crop_def(d, bed.crop) if bed.get("crop") != null else null
	var dry := c != null and float(bed.get("moisture", 0.0)) < DRY
	var label := ""
	if task != null:
		label = UITexts.ACTION_ICONS.get(task.action, "")
	elif c != null:
		label = c.icon if phase >= 3.0 else ["·", "🌱", "🌿"][int(phase)]
	elif bed.soil == "plowed":
		label = "≡"
	var id: String = bed.id
	var t := C.bed_tile(sz, func() -> void:
		if selected.has(id):
			selected.erase(id)
		else:
			selected[id] = true
		_changed())
	t.call("set_bed", {"soil": bed.soil, "crop_color": Color(str(c.color)) if c != null and c.get("color") != null else null,
		"grow": float(bed.get("growth", 0.0)), "ready": Fields.is_ready(bed), "selected": selected.has(id), "weedy": float(bed.get("weeds", 0.0)) > 0.3,
		"dry": dry, "covered": J.truthy(bed.get("cover")), "label": label})
	t.tooltip_text = ("%s: %s (%s%%) · wilgoć %s%%" % [c.name, UITexts.PHASE_NAMES[int(phase)], J.str(J.round(minf(1.0, float(bed.growth)) * 100.0)),
		J.str(J.round(float(bed.get("moisture", 0.0)) * 100.0))]) if c != null else str(UITexts.SOIL_NAMES.get(bed.soil, bed.soil))
	return t


func _bed_details(st: Dictionary, d: Dictionary, farm: Dictionary, bed: Dictionary) -> void:
	var c: Variant = Fields.crop_def(d, bed.crop) if bed.get("crop") != null else null
	var task: Variant = Work.bed_task(farm, bed.id)
	if c != null:
		var full := bed.duplicate()
		full["growth"] = 1.0
		var y := Fields.expected_yield(st, d, farm, full)
		details.add_child(UIKit.rich("[b]%s %s[/b] – %s%s%s%s" % [c.icon, UITexts.bb(c.name), UITexts.PHASE_NAMES[int(Fields.bed_phase(d, bed))],
			"" if Fields.is_ready(bed) else ", wzrost %s%%" % J.str(J.round(minf(1.0, float(bed.growth)) * 100.0)),
			(", zbiór ok. dnia %s" % J.str(bed.readyDay)) if bed.get("readyDay") != null and not Fields.is_ready(bed) else "", " · 🫧 pod folią" if J.truthy(bed.get("cover")) else ""]))
		var extra := ""
		if float(bed.get("damage", 0.0)) > 0.0:
			extra += " · szkody %s%%%s" % [J.str(J.round(float(bed.damage) * 100.0)), " (ślimaki?)" if J.truthy(c.get("slugs")) and not J.truthy(bed.get("cover")) else ""]
		if J.truthy(c.get("perennial")):
			extra += " · wieloletnie – owocuje co roku"
		if J.truthy(c.get("use")):
			extra += " · " + str(c.use)
		note(details, "Spodziewany plon: ok. %s (%s)%s" % [J.str(J.round(y * 10.0) / 10.0), UITexts.item_label(d, c.item), extra])
	else:
		details.add_child(UIKit.rich("[b]Pusta grządka[/b] – %s%s" % [UITexts.SOIL_NAMES.get(bed.soil, bed.soil), "" if bed.soil == "plowed" else " (przekop ją przed siewem)"]))
	if task != null:
		note(details, "⏳ %s – %s" % [UITexts.ACTION_NAMES.get(task.action, task.action), "trwa" if task.status == "running" else "czeka w kolejce"])
	var moist := float(bed.get("moisture", 0.0))
	var weeds := float(bed.get("weeds", 0.0))
	var fertil := float(bed.get("fertility", 0.0))
	C.meters_row(details, [
		["💧 wilgoć", moist, "low" if moist < DRY else "water"],
		["🌿 chwasty", weeds, "low" if weeds > 0.3 else "clean"],
		["🟫 żyzność", fertil / float(d.crops.bed.maxFertility), "low" if fertil < 0.6 else ""]])


func _render_slugs(_st: Dictionary, d: Dictionary, farm: Dictionary, beds: Array, now: float) -> void:
	UIKit.clear(slug_box)
	var guard := float(farm.get("slugGuardUntil", 0.0)) > now
	var pellets := floorf(float(farm.inventory.get("slugPellets", 0.0)))
	var p_price := float(d.balance.shop.sells.slugPellets)
	var prone := float(beds.filter(func(x: Dictionary) -> bool:
		if J.truthy(x.get("cover")) or x.get("crop") == null:
			return false
		var cd: Variant = Fields.crop_def(d, x.crop)
		return cd != null and J.truthy(cd.get("slugs"))).size())
	if guard:
		note(slug_box, "🛡️ Granulat chroni grządki jeszcze %s d." % J.str(maxf(1.0, ceilf((float(farm.slugGuardUntil) - now) / float(d.balance.time.minutesPerDay)))), "NoteGood")
	else:
		note(slug_box, "Po deszczu ślimaki objadają sałatę, kapustę, marchew i truskawki%s. W szklarni ich nie ma." % ((" (zagrożonych grządek: %s)" % J.str(prone)) if prone > 0.0 else ""))
	var row := buttons(slug_box)
	var days := J.str(d.crops.garden.slugs.pelletDays)
	var use := button("🐌 Rozsyp granulat (masz %s)" % J.str(pellets), func() -> void:
		var r := dispatch({"type": "useSlugPellets"})
		if r.get("ok", false):
			toast("🛡️ Granulat rozsypany – grządki bezpieczne przez %s dni." % days, "good"), "primary")
	UIKit.gate(use, ["Grządki są już zabezpieczone."] if guard else [Why.when(pellets < 1.0, "Nie masz granulatu. Kup go obok.")])
	row.add_child(use)
	var buy := action("🛒 Kup granulat (%s)" % UITexts.zl(p_price), {"type": "buy", "item": "slugPellets", "qty": 1.0})
	UIKit.gate(buy, [Why.cash(farm, p_price)])
	row.add_child(buy)


func _render_new(st: Dictionary, d: Dictionary, farm: Dictionary) -> void:
	UIKit.clear(new_box)
	var count := float(FarmCommands.garden_bed_count(farm))
	var limit := float(FarmCommands.garden_bed_limit(d, farm))
	var G: Dictionary = d.crops.garden
	var garden_ok := Progression.is_unlocked(d, farm, "garden")
	note(new_box, "Grządki: %s/%s. Grządka ma %s×%s m – szybkie warzywa: rzodkiewka, sałata, marchew, pietruszka, truskawki (wieloletnie)." % [J.str(count), J.str(limit), J.str(G.size), J.str(G.size)])
	var row := buttons(new_box)
	var add := button("➕ Nowa grządka (%s)" % UITexts.zl(G.markCost), func() -> void: _add_bed(), "primary")
	UIKit.gate(add, [Why.unlock(d, farm, "garden"), Why.when(garden_ok and count >= limit, "Masz już tyle grządek, ile się zmieści. Więcej daje szczebel „Szklarnia foliowa” w Rozwoju (🌳)."), Why.cash(farm, G.markCost)])
	row.add_child(add)
	var gh: Array = (farm.buildings as Array).filter(func(x: Dictionary) -> bool: return x.type == "greenhouse")
	if gh.size() > 0:
		var home: String = str(farm.get("plotId", ""))
		row.add_child(button("👀 Pokaż ogródek", func() -> void: C.focus(ui, "plot:" + home, 30.0)))
	if count >= limit and garden_ok:
		note(new_box, "Więcej grządek: " + Progression.unlock_hint(d, "garden2"))
	var gh_def: Dictionary = d.buildings.greenhouse
	var gh_cost := float(gh_def.levels[0].cost)
	if gh.size() > 0:
		note(new_box, "🫧 Masz szklarnię: %s grządki pod folią – siejesz o każdej porze, wiosną i jesienią rośnie szybciej, zimą wolniej (ale rośnie!)." % J.str(G.cover.beds), "NoteGood")
	else:
		note(new_box, "Szklarnia foliowa: 4 grządki pod folią, siew o każdej porze roku, bez ślimaków.")
		var gr := buttons(new_box)
		var gh_ok := Progression.is_unlocked(d, farm, gh_def.get("unlock"))
		var gb := button("🫧 Postaw szklarnię (%s)" % UITexts.zl(gh_cost), func() -> void: BuildMode.place_building(ui, "greenhouse"))
		UIKit.gate(gb, [Why.unlock(d, farm, gh_def.get("unlock")), Why.cash(farm, gh_cost)])
		gr.add_child(gb)
		if not gh_ok:
			gr.add_child(UIKit.lock_for(d, gh_def.get("unlock")))


func _add_bed() -> void:
	var spot: Variant = Land.find_garden_spot(state, data, player)
	if spot == null:
		toast("⚠️ Brak wolnego miejsca na grządkę przy domu ani na twoich działkach.", "error")
		return
	var cmd: Dictionary = (spot as Dictionary).duplicate()
	cmd["type"] = "buildBed"
	cmd["garden"] = true
	var r := dispatch(cmd)
	if r.get("ok", false):
		toast("🥕 Nowa grządka wytyczona. Przekop ją i posiej!", "good")


func _render_queue(d: Dictionary, beds: Array, queue: Array) -> void:
	UIKit.clear(queue_box)
	if queue.is_empty():
		return
	var s := section("⏳ W kolejce (%d)" % queue.size(), queue_box)
	for i in mini(8, queue.size()):
		var t: Dictionary = queue[i]
		var n := 0
		for k in beds.size():
			if beds[k].id == t.get("bedId"):
				n = k + 1
		var cname := ""
		if t.get("crop") != null:
			cname = " – " + str(Fields.crop_def(d, t.crop).name)
		var tid: String = t.id
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		var l := UIKit.para("%s %s%s · grządka %d · %s" % [UITexts.ACTION_ICONS.get(t.action, ""), UITexts.ACTION_NAMES.get(t.action, t.action), cname, n, "trwa" if t.status == "running" else "czeka"], "Small")
		r.add_child(l)
		r.add_child(button("✖", func() -> void: dispatch({"type": "cancelWork", "taskId": tid}), "tiny", "Anuluj pracę"))
		s.add_child(r)
	if queue.size() > 8:
		note(s, "…i jeszcze %d." % (queue.size() - 8))
