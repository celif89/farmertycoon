extends UIPanel
## Okno 🗝️ Zarządca (etap 7.3, tylko Godot): kandydaci, obowiązki, granice wydatków, raport dnia i sprawy, które zostają graczowi.
## Logika: sim/manager.gd, liczby: potega.json → manager.

const C := preload("res://ui/panels/p2_common.gd")
const Manager := preload("res://sim/manager.gd")

var duty_boxes := {} # obowiązek → CheckBox
var limit_box: OptionButton
var reserve_box: OptionButton
var keep_box: OptionButton
var status: Label
var today: Label
var last_box: VBoxContainer
var advice_box: VBoxContainer
var _shown: Variant = null
var _quiet := false


func title() -> String:
	return "🗝️ Zarządca"


func width() -> float:
	return 740.0


func build(b: VBoxContainer) -> void:
	_sigs.clear()
	duty_boxes.clear()
	var S: Variant = Manager.of(player)
	_shown = [S != null, S.person if S != null else null]
	if S == null:
		note(b, "Na zarządcę jeszcze za wcześnie. Więcej dowiesz się z zeszytu dziadka.")
		return
	if Manager.person(data, player) != null:
		_build_work(b)
	else:
		note(b, "Zarządca robi to, co i tak robisz codziennie, a ty decydujesz, co będzie dalej. Dostaje dniówkę o północy i nigdy nie wydaje więcej, niż pozwolisz. Możesz się z nim pożegnać w każdej chwili.")
	_build_people(section("🧑‍🤝‍🧑 Kandydaci" if S.person == null else "🧑‍🤝‍🧑 Zmiana zarządcy", b))


func _build_people(s: VBoxContainer) -> void:
	var now: Variant = player.manager.person
	for p in Manager.people(data, player):
		if J.eq(p.id, now):
			continue
		C.row_card(s, "%s, %s dziennie" % [p.name, UITexts.zl(p.wage)], "%s\n⭐ %s." % [p.desc, p.perk],
			[action("🤝 Zatrudnij" if now == null else "🔁 Zamień", {"type": "hireManager", "person": p.id}, "small primary" if now == null else "small", _after)], [], p.icon)


func _build_work(b: VBoxContainer) -> void:
	var p: Dictionary = Manager.person(data, player)
	var M: Dictionary = data.potega.manager
	status = UIKit.para("", "Note")
	C.row_card(b, "%s, %s dziennie" % [p.name, UITexts.zl(p.wage)], "⭐ %s." % p.perk, [action("👋 Zwolnij", {"type": "fireManager"}, "small ghost", _after)], [status], p.icon, "ChipGood")
	var cols := UIKit.columns(b, 330.0)
	var ds := section("📋 Obowiązki", cols)
	for d in M.duties:
		var id: String = d.id
		var cb := CheckBox.new()
		cb.text = "%s %s" % [d.icon, d.name]
		cb.focus_mode = Control.FOCUS_NONE
		cb.toggled.connect(func(on: bool) -> void:
			if not _quiet:
				dispatch({"type": "setManager", "duties": {id: on}}))
		ds.add_child(cb)
		ds.add_child(UIKit.para(d.desc, "Note"))
		duty_boxes[id] = cb
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var rs := section("📒 Raport", right)
	today = UIKit.para("")
	rs.add_child(today)
	last_box = VBoxContainer.new()
	last_box.add_theme_constant_override("separation", 2)
	rs.add_child(last_box)
	var ls := section("💰 Granice", right)
	limit_box = _choice(ls, "Na zakupy dziennie najwyżej", "limit")
	reserve_box = _choice(ls, "Poniżej tej gotówki nic nie kupuje", "reserve")
	keep_box = _choice(ls, "Tyle sztuk każdego towaru zostaje w domu", "keep")
	advice_box = section("✋ To zostawia tobie", right)


func _choice(parent: Control, text: String, key: String) -> OptionButton:
	parent.add_child(UIKit.para(text, "Small"))
	var ob := C.select_box(func(v: String) -> void: dispatch({"type": "setManager", key: float(v)}))
	parent.add_child(ob)
	return ob


func _options(ob: OptionButton, list: Array, now: float, money: bool) -> void:
	var vals: Array = list.map(func(x: Variant) -> float: return float(x))
	if not vals.has(now):
		vals.append(now)
		vals.sort()
	C.set_options(ob, vals.map(func(x: float) -> Array: return [J.str(x), UITexts.zl(x) if money else "%s szt." % J.str(x)]), J.str(now))


func _after(_r: Dictionary) -> void:
	rebuild()


## Raport w jednym zdaniu na linijkę.
static func report_lines(data: Dictionary, r: Dictionary) -> Array:
	var out: Array = []
	for d in data.potega.manager.duties:
		var n := float(J.nz(r.done.get(d.id), 0.0))
		if n > 0.0:
			out.append("%s %s: %s %s" % [d.icon, d.name, J.str(n), UITexts.plural(n, "sprawa", "sprawy", "spraw")])
	if float(r.earned) > 0.0:
		out.append("📈 Zarobione: %s" % UITexts.zl(r.earned))
	if float(r.spent) > 0.0:
		out.append("📉 Wydane: %s" % UITexts.zl(r.spent))
	if r.notes.has("limit"):
		out.append("✋ Skończył się limit na zakupy albo gotówka. Można go podnieść niżej.")
	if r.notes.has("noFeed"):
		out.append("🌾 Zabrakło paszy.")
	if r.notes.has("noIngredients"):
		out.append("🍲 Warsztat czekał na składniki.")
	return out


func refresh() -> void:
	var S: Variant = Manager.of(player)
	if _shown != [S != null, S.person if S != null else null]:
		rebuild()
		return
	if S == null or S.person == null:
		return
	var M: Dictionary = data.potega.manager
	UIKit.set_text(status, "Dziś nie pracuje, bo zabrakło na dniówkę. Wróci, gdy o północy będzie z czego zapłacić." if J.truthy(S.idle) else "Dni w pracy: %s. Raport dnia o %s:00." % [J.str(S.days), J.str(M.reportHour)])
	_quiet = true
	for id in duty_boxes:
		if duty_boxes[id].button_pressed != J.truthy(S.duties[id]):
			duty_boxes[id].button_pressed = J.truthy(S.duties[id])
	_quiet = false
	_options(limit_box, M.limits, float(S.limit), true)
	_options(reserve_box, M.reserves, float(S.reserve), true)
	_options(keep_box, M.keeps, float(S.keep), false)
	var r: Variant = S.report
	var lines: Array = report_lines(data, r) if r is Dictionary and J.eq(r.day, GameTime.day_of(state.time.minute, data)) else []
	UIKit.set_text(today, "Dziś:\n%s" % "\n".join(lines) if not lines.is_empty() else "Dziś jeszcze nic do zapisania.")
	if changed("last", S.lastReport):
		UIKit.clear(last_box)
		if S.lastReport != null:
			var ll := report_lines(data, S.lastReport)
			last_box.add_child(UIKit.para("Ostatni raport (dzień %s)" % J.str(S.lastReport.day), "Small"))
			last_box.add_child(UIKit.para("\n".join(ll) if not ll.is_empty() else "Spokojny dzień, nic się nie działo.", "Note"))
	var adv := Manager.advice(state, data, player)
	if changed("advice", adv):
		UIKit.clear(advice_box)
		if adv.is_empty():
			advice_box.add_child(UIKit.para("Na razie nic. Można usiąść na ławce.", "Small"))
		for a in adv:
			C.row_card(advice_box, "", a.text, [button("Zobacz", _go.bind(a), "small")], [], a.icon)


func _go(a: Dictionary) -> void:
	if a.panel == "building": # okno zależy od rodzaju budynku, jak po kliknięciu na mapie
		var id: String = a.args.id
		ui.events.call("world_click", {"type": "coop" if player.coops.any(func(c: Dictionary) -> bool: return c.id == id) else "building", "id": id, "farmId": player.id})
	else:
		ui.open_panel(a.panel, a.args)
