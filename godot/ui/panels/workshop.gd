extends UIPanel
## Warsztat gracza (etap 7.1, tylko Godot): kuchnia przetworów, piekarnia, serowarnia. Logika: sim/processing.gd.
## Góra: przełącznik warsztatów i stanowiska (co się robi, ile zostało, „Powtarzaj”, odbiór), niżej przepisy ze składnikami
## (mam / trzeba), zapas składników, automatyka i rozbudowa. args: {id} – bez id otwiera warsztat, w którym coś czeka.

const Why := preload("res://ui/why.gd")
const C := preload("res://ui/panels/p2_common.gd")
const Processing := preload("res://sim/processing.gd")

var bid := ""
var slots_box: VBoxContainer
var slot_rows: Array = [] # [{bar, text}] – paski i czas zmieniamy bez przebudowy
var recipe_rows := {} # przepis → {need, info, qty, btn}
var repeat: CheckBox
var busy_note: Label
var upgrade_box: VBoxContainer
var keep: SpinBox
var jars: Label
var reserve_now: Label
var dev: Control


func title() -> String:
	var b: Variant = _b()
	if b == null:
		return "🍲 Warsztat"
	return "%s %s" % [data.buildings[b.type].icon, Processing.level_def(data, b).name]


func kind() -> String:
	return "workshop"


func object_id() -> String:
	return bid


func width() -> float:
	return 760.0


func _b() -> Variant:
	var b: Variant = Livestock.find_building(player, bid)
	return b if Processing.is_workshop(data, b) else null


func _pick_id() -> String:
	var all := Processing.workshops(data, player)
	for b in all:
		if b.id == args.get("id"):
			return b.id
	for b in all:
		if not Processing.ready_slots(state, data, b).is_empty():
			return b.id
	return str(all[0].id) if all.size() > 0 else ""


func build(b: VBoxContainer) -> void:
	_sigs.clear()
	slot_rows.clear()
	recipe_rows.clear()
	jars = null
	reserve_now = null
	dev = null
	b.add_theme_constant_override("separation", 6)
	bid = _pick_id()
	var w: Variant = _b()
	if w == null:
		note(b, "Nie masz jeszcze warsztatu. Kuchnia robi dżemy i majonez, piekarnia chleb, a serowarnia sery. Wyroby są warte więcej niż to, z czego powstały.")
		buttons(b).add_child(button("🔨 Postaw warsztat", func() -> void: ui.open_panel("build", {"tab": "workshops"}), "primary"))
		return
	var all := Processing.workshops(data, player)
	if all.size() > 1:
		var bar := buttons(b)
		for x in all:
			var xid: String = x.id
			bar.add_child(button("%s %s" % [data.buildings[x.type].icon, data.buildings[x.type].name], func() -> void:
				args["id"] = xid
				rebuild(), "primary small" if xid == bid else "small"))
	note(b, data.buildings[w.type].desc)
	slots_box = section("🔥 Stanowiska")
	_build_recipes(w)
	_build_stock(w)
	dev = C.device_section(self, b, bid)
	upgrade_box = section("🔨 Rozbudowa")


# ---------- przepisy ----------

func _build_recipes(w: Dictionary) -> void:
	var s := section("📜 Przepisy")
	repeat = CheckBox.new()
	repeat.text = "Powtarzaj (po odbiorze nastaw to samo od nowa)"
	repeat.focus_mode = Control.FOCUS_NONE
	repeat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.add_child(repeat)
	busy_note = UIKit.para("Wszystkie stanowiska są zajęte. Następny przepis nastawisz, gdy coś odbierzesz albo przerwiesz.", "Note")
	s.add_child(busy_note)
	var cols := UIKit.columns(s, 330.0)
	for id in Processing.recipes_for(data, w.type):
		_recipe_card(cols, w, id)


func _recipe_card(parent: Control, w: Dictionary, id: String) -> void:
	var r: Dictionary = data.processing.recipes[id]
	var item := Processing.output_of(data, id)
	var it: Dictionary = data.items[item]
	var card := UIKit.boxed(parent, "Inset")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	card.add_child(v)
	v.add_child(UIKit.para("%s %s" % [it.icon, it.name], "Bold"))
	var need := UIKit.para("")
	v.add_child(need)
	var info := UIKit.para("", "Note")
	v.add_child(info)
	if float(r.level) > float(w.level):
		v.add_child(UIKit.chip("🔒 po rozbudowie: %s" % data.buildings[w.type].levels[int(r.level) - 1].name))
		recipe_rows[id] = {"need": need, "info": info, "qty": null}
		return
	# pole od razu z największą liczbą porcji, na jaką pozwala warsztat
	var q := UIKit.qty_button("Nastaw", float(Processing.level_def(data, w).size), func(n: int) -> void: _start(id, n), {"style": "primary small"})
	(q.get_meta("spin") as SpinBox).suffix = "×"
	v.add_child(q)
	recipe_rows[id] = {"need": need, "info": info, "qty": q}


func _start(id: String, n: int) -> void:
	# tyle porcji, na ile starczy składników – wpisana liczba może być większa
	var w: Variant = _b()
	if w == null:
		return
	var can := Processing.max_batches(data, player, w, id)
	var r := dispatch({"type": "startBatch", "buildingId": bid, "recipe": id, "n": clampf(float(n), 1.0, maxf(1.0, can)), "repeat": repeat.button_pressed})
	if r.get("ok", false):
		var it: Dictionary = data.items[Processing.output_of(data, id)]
		toast("%s %s: gotowe za %s." % [it.icon, it.name, UITexts.minutes_text(Processing.minutes(data, w, id))], "good", 2500)


func _refresh_recipes(w: Dictionary) -> void:
	var hour := floorf(float(state.time.minute) / 60.0)
	var inp := {}
	for id in recipe_rows:
		for item in data.processing.recipes[id]["in"]:
			inp[item] = floorf(Processing.stock(player, item))
	var busy: bool = Processing.slots_of(data, w).all(func(s: Dictionary) -> bool: return s.job != null)
	if not changed("recipes", [w.level, inp, hour, busy]):
		return
	UIKit.set_visible(busy_note, busy)
	for id in recipe_rows:
		var row: Dictionary = recipe_rows[id]
		var r: Dictionary = data.processing.recipes[id]
		var parts: Array = []
		for item in r["in"]:
			var it: Dictionary = data.items[item]
			var have: float = inp[item]
			var ok := have >= float(r["in"][item])
			parts.append("%s%s %s ×%s (masz %s)" % ["" if ok else "❗", it.icon, str(it.name).to_lower(), J.str(r["in"][item]), J.str(have)])
		UIKit.set_text(row.need, "Porcja: " + ", ".join(parts))
		var item_out := Processing.output_of(data, id)
		var worth := Processing.worth(state, data, player, id)
		UIKit.set_text(row.info, "%s szt. za %s · składniki %s → wyrób %s" % [J.str(r.out[item_out]), UITexts.minutes_text(Processing.minutes(data, w, id)), UITexts.zl(worth.cost), UITexts.zl(worth.value)])
		if row.qty != null:
			var bt: Button = row.qty.get_meta("button")
			var miss: Array = [] # czego brakuje na jedną porcję
			for item in r["in"]:
				if inp[item] < float(r["in"][item]):
					miss.append("%s (potrzeba %s, masz %s)" % [str(data.items[item].name).to_lower(), J.str(r["in"][item]), J.str(inp[item])])
			UIKit.gate(bt, ["Wszystkie stanowiska są zajęte. Poczekaj, aż coś będzie gotowe."] if busy else [Why.when(not miss.is_empty(), "📦 Brakuje: %s." % ", ".join(miss)),
				Why.when(miss.is_empty() and Processing.max_batches(data, player, w, id) < 1.0, "Brakuje składników.")])


# ---------- stanowiska ----------

func _refresh_slots(w: Dictionary) -> void:
	var list := Processing.slots_of(data, w)
	var timer := Processing.has_timer(data, player, w)
	var sig: Array = [timer]
	for s in list:
		sig.append([s.job.recipe, s.job.n, s.job.done, Processing.is_ready(state, s)] if s.job != null else null)
		sig.append(s.plan)
	if changed("slots", sig):
		_build_slots(w, list, timer)
	for i in slot_rows.size():
		var s: Dictionary = list[i]
		if slot_rows[i] != null and s.job != null:
			var left := maxf(0.0, float(s.job.done) - float(state.time.minute))
			UIKit.set_meter(slot_rows[i].bar, 1.0 - left / maxf(1.0, float(s.job.done) - float(s.job.at)))
			UIKit.set_text(slot_rows[i].text, "Zostało %s" % UITexts.minutes_text(left) if left > 0.0 else "Gotowe!")


func _build_slots(_w: Dictionary, list: Array, timer: bool) -> void:
	UIKit.clear(slots_box)
	slot_rows.clear()
	var any_ready := false
	for i in list.size():
		var s: Dictionary = list[i]
		var slot := float(i)
		if s.job == null:
			slot_rows.append(null)
			if s.plan != null:
				var it: Dictionary = data.items[Processing.output_of(data, s.plan.recipe)]
				C.row_card(slots_box, "%s: czeka na składniki" % it.name, "Ruszy przy odbiorze albo w czasie obchodu, gdy będzie z czego.",
					[action("Nie powtarzaj", {"type": "setBatchPlan", "buildingId": bid, "slot": slot, "repeat": false}, "small")], [], it.icon)
			else:
				C.row_card(slots_box, "Wolne stanowisko", "Wybierz przepis poniżej.", [], [], "🪑")
			continue
		var out := Processing.output_of(data, s.job.recipe)
		var item: Dictionary = data.items[out]
		var ready := Processing.is_ready(state, s)
		any_ready = any_ready or ready
		var bar := UIKit.meter(0.0, "MeterGreen", 10.0)
		var text := UIKit.para("", "Small")
		var again := CheckBox.new()
		again.text = "Powtarzaj"
		again.focus_mode = Control.FOCUS_NONE
		again.button_pressed = s.plan != null
		again.toggled.connect(func(on: bool) -> void: dispatch({"type": "setBatchPlan", "buildingId": bid, "slot": slot, "repeat": on}))
		var right: Array = []
		if not ready:
			right.append(action("Przerwij", {"type": "cancelBatch", "buildingId": bid, "slot": slot}, "small", Callable(), "Składniki wrócą do spiżarni"))
		C.row_card(slots_box, "%s: %s szt." % [item.name, J.str(float(data.processing.recipes[s.job.recipe].out[out]) * float(s.job.n))], "", right, [bar, text, again], item.icon, "ChipGood" if ready else "Inset")
		slot_rows.append({"bar": bar, "text": text})
	if any_ready:
		slots_box.add_child(action("🧺 Odbierz gotowe", {"type": "collectBatch", "buildingId": bid}, "primary"))
	if timer:
		slots_box.add_child(UIKit.para("⏰ Budzik i wózek pilnują odbioru za ciebie.", "Note"))


# ---------- spiżarnia ----------

func _build_stock(w: Dictionary) -> void:
	var s := section("🏺 Spiżarnia")
	note(s, "Przy powtarzaniu warsztat zostawi w spiżarni tyle sztuk każdego składnika (na zamówienia i na sprzedaż):")
	var r := buttons(s)
	keep = _spin(float(J.nz(w.get("keep"), 0.0)), 9999.0, "szt.")
	r.add_child(keep)
	r.add_child(button("Ustaw", func() -> void:
		keep.apply()
		if dispatch({"type": "setBatchPlan", "buildingId": bid, "keep": keep.value}).get("ok", false):
			toast("🏺 Zostanie co najmniej %s szt. każdego składnika." % J.str(keep.value), "good", 2500), "small"))
	if Processing.recipes_for(data, w.type).any(func(id: String) -> bool: return data.processing.recipes[id]["in"].has("jar")):
		jars = UIKit.para("")
		s.add_child(jars)
		var price := float(data.balance.shop.sells.jar)
		var jb := buttons(s)
		for n in [10.0, 50.0]:
			jb.add_child(action("Kup %s słoików (%s)" % [J.str(n), UITexts.zl(price * n)], {"type": "buy", "place": "shop", "item": "jar", "qty": n}, "small"))
	if Processing.recipes_for(data, w.type).any(func(id: String) -> bool: return data.processing.recipes[id]["in"].has("milk")):
		note(s, "Mleko codziennie zabiera wóz ze zlewni. Ile litrów ma zostawić dla serowarni?")
		var mb := buttons(s)
		var res := _spin(float(J.nz(player.get("dairyReserve"), 0.0)), 500.0, "l")
		mb.add_child(res)
		mb.add_child(button("Zostaw", func() -> void:
			res.apply()
			dispatch({"type": "setDairyReserve", "liters": maxf(0.0, floorf(res.value))}), "small"))
		reserve_now = UIKit.label("", "Note")
		mb.add_child(reserve_now)


func _spin(value: float, top: float, unit: String) -> SpinBox:
	var sb := SpinBox.new()
	sb.max_value = top
	sb.step = 1
	sb.suffix = unit
	sb.custom_minimum_size.x = 110
	sb.select_all_on_focus = true
	sb.value = value
	return sb


func refresh() -> void:
	var w: Variant = _b()
	if w == null:
		if bid != "":
			rebuild.call_deferred() # warsztat rozebrany – pokaż następny albo zachętę
			bid = ""
		return
	if changed("level", w.level) and slots_box.get_child_count() > 0:
		rebuild.call_deferred()
		return
	_refresh_slots(w)
	_refresh_recipes(w)
	C.refresh_devices(dev)
	if jars != null:
		UIKit.set_text(jars, "🫙 Puste słoiki: %s" % J.str(Processing.stock(player, "jar")))
	if reserve_now != null:
		UIKit.set_text(reserve_now, "teraz: %s l" % J.str(J.nz(player.get("dairyReserve"), 0.0)))
	if changed("upgrade", [w.level, floorf(float(player.cash)), player.level]):
		UIKit.clear(upgrade_box)
		C.upgrade_row(self, upgrade_box, data, player, w)
