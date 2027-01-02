extends UIPanel
## Okno scenariusza (src/ui/panels/scenario.js → scenarioPanel; stuknięcie w żeton w HUD): cele z paskami, dni,
## kłosy, raty długu (Spadek po dziadku: spłata raty, całości albo innej kwoty – payDebt), zaufanie wsi (Z miasta na wieś),
## zasady (konkursy, dozwolone gałęzie), opis. Stan czyta Scenarios.scenario_status().

const Why := preload("res://ui/why.gd")
const P3 := preload("res://ui/panels/p3_common.gd")
const WorldText := preload("res://ui/world_text.gd")

var def: Dictionary
var head_days: Label
var head_note: Label
var goals: VBoxContainer
var stars: VBoxContainer
var debt_info: VBoxContainer
var pay_next: Button
var pay_all: Button
var pay_spin: SpinBox
var trust_box: VBoxContainer
var end_btn: Button
var debt_next := 0.0
var debt_left := 0.0


func title() -> String:
	var s: Variant = state.get("scenario")
	var d: Variant = Scenarios.scenario_def(data, s.id) if s is Dictionary else null
	return "%s %s" % [d.icon, d.name] if d != null else "📖 Scenariusz"


func kind() -> String:
	return "scenario"


func width() -> float:
	return 540.0


func build(b: VBoxContainer) -> void:
	var s: Variant = state.get("scenario")
	if not (s is Dictionary):
		note(b, "Ta gra nie jest scenariuszem.")
		return
	def = Scenarios.scenario_def(data, s.id)
	var d := data
	# nagłówek: ile dni zostało (duży napis) + pora roku i dzień końca
	var hc := P3.card(b, "gold")
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 2)
	hc.add_child(hv)
	head_days = UIKit.label("", "Bold")
	head_days.add_theme_font_size_override("font_size", 20)
	head_days.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(head_days)
	head_note = UIKit.para("", "Note")
	head_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(head_note)

	goals = P3.stack(section("🎯 Cele"), 5)

	# dług (Spadek po dziadku): rata, termin, spłata wcześniej
	if def.get("debt") is Dictionary:
		var ds := section("💳 Dług dziadka")
		debt_info = P3.stack(ds, 4)
		var br := buttons(ds)
		pay_next = button("", func() -> void: _pay(debt_next), "primary small")
		pay_all = button("", func() -> void: _pay(debt_left), "small")
		br.add_child(pay_next)
		br.add_child(pay_all)
		var own := UIKit.row(ds, 6)
		own.add_child(UIKit.label("Inna kwota:"))
		pay_spin = SpinBox.new()
		pay_spin.min_value = 1
		pay_spin.max_value = 1000000
		pay_spin.step = 1
		pay_spin.custom_arrow_step = 10
		pay_spin.value = 10
		pay_spin.suffix = "zł"
		pay_spin.select_all_on_focus = true
		pay_spin.custom_minimum_size.x = 120
		pay_spin.alignment = HORIZONTAL_ALIGNMENT_CENTER
		own.add_child(pay_spin)
		own.add_child(button("💳 Spłać wcześniej", func() -> void:
			pay_spin.apply()
			if pay_spin.value > 0.0:
				_pay(float(pay_spin.value)), "small"))
		note(ds, "Bank sam pobiera ratę z konta o %s:00 w dniu terminu. Jak nie będzie pieniędzy – przegrywasz. Nadwyżkę możesz wpłacić wcześniej." % J.str(def.debt.dueHour))

	# zaufanie wsi (Z miasta na wieś)
	var rules: Dictionary = def.get("rules", {}) if def.get("rules") is Dictionary else {}
	if rules.get("trust") is Dictionary:
		var ts := section("🤝 Zaufanie wsi")
		trust_box = P3.stack(ts, 4)
		note(ts, "Zaufanie zdobywasz pracą: festyny, pomoc sąsiadom, zamówienia na czas, uczciwe ceny.")

	# inne reguły: konkursy, dozwolone gałęzie
	var lines: Array = []
	for f in rules.get("festivals", []):
		var season: Variant = null
		for x in d.balance.time.seasons:
			if x.id == f.season:
				season = x
		var ev: Variant = d.events.defs.get(f.event)
		lines.append("🎪 %s – co roku: %s, dzień %s" % [ev.title if ev != null else f.event, str(season.name).to_lower() if season != null else "", J.str(f.day)])
	if rules.get("allowedBranches") is Array:
		var names: Array = []
		for bid in rules.allowedBranches:
			var nm: String = bid
			for x in d.development.branches:
				if x.id == bid:
					nm = x.name
			names.append(nm)
		lines.append("🌳 Tylko gałęzie: %s" % ", ".join(names))
	if not lines.is_empty():
		var rs := section("📜 Zasady")
		for l in lines:
			rs.add_child(UIKit.para(l))

	stars = VBoxContainer.new()
	stars.add_theme_constant_override("separation", 4)
	section("🌾 Ocena").add_child(stars)

	# „O scenariuszu” – zwijany opis (details/summary)
	var story := UIKit.para(def.desc)
	story.visible = false
	var tog := button("📖 O scenariuszu ▾", Callable(), "ghost small")
	tog.pressed.connect(func() -> void:
		story.visible = not story.visible
		tog.text = "📖 O scenariuszu ▴" if story.visible else "📖 O scenariuszu ▾")
	var sr := buttons(b)
	sr.add_child(tog)
	b.add_child(story)

	var row := UIKit.buttons(b, true)
	end_btn = button("🏁 Podsumowanie", func() -> void: ui.open_scenario_end())
	end_btn.visible = s.get("result") != null
	row.add_child(end_btn)
	row.add_child(button("💬 Rozmowa od nowa", func() -> void: ui.open_scenario_intro()))
	row.add_child(button("Wróć do gry", close, "primary"))


func _pay(v: float) -> void:
	var r := dispatch({"type": "payDebt", "amount": v})
	if r.get("ok", false):
		var e: Dictionary = r.events[0]
		toast("💳 Wpłacono %s. Do spłaty zostało %s." % [UITexts.zl(e.amount), UITexts.zl(e.left)], "good", 3500)


func refresh() -> void:
	if def.is_empty():
		return
	var st := state
	var d := data
	var status: Variant = Scenarios.scenario_status(st, d)
	if status == null:
		return
	var farm := player
	var rep := floorf(float(farm.reputation))
	if not changed("all", [status.daysLeft, status.goals, status.debt, rep, status.result, floorf(float(st.time.minute) / 60.0)]):
		return
	var res: Variant = status.result
	var dl := float(status.daysLeft)
	UIKit.set_text(head_days, ("🏆 Wygrana!" if res == "win" else "❌ Przegrana") if res != null else "⏳ Zostało %s %s" % [J.str(dl), "dzień" if dl == 1.0 else "dni"])
	UIKit.set_text(head_note, "Teraz: %s · koniec: %s" % [str(status.season).to_lower(), P3.day_label(d, st, float(st.scenario.endDay))])
	UIKit.set_visible(end_btn, res != null)

	P3.wipe(goals)
	for g in status.goals:
		P3.goal_row(goals, g)
	if def.goals.any(func(g: Dictionary) -> bool: return g.type == "rank"):
		note(goals, "Twoje miejsce w rankingu: %s" % J.str(Ranking.rank_of(st, d, farm.id)))

	P3.wipe(stars)
	if res == "win":
		var sn := WorldText.stars_node(float(status.stars), 3, 30)
		sn.alignment = BoxContainer.ALIGNMENT_CENTER
		stars.add_child(sn)
	P3.star_criteria(stars, def, st.scenario.get("starsDone") if res == "win" else null)

	if debt_info != null and status.debt is Dictionary:
		var next: Variant = status.debt.next
		debt_left = float(status.debt.left)
		debt_next = float(next.amount) if next != null else 0.0
		var total := float(def.debt.total)
		P3.wipe(debt_info)
		P3.progress_row(debt_info, "Spłacono %s z %s" % [UITexts.zl(total - debt_left), UITexts.zl(total)],
			("zostało %s" % UITexts.zl(debt_left)) if debt_left > 0.0 else "✅ spłacony!", (total - debt_left) / maxf(1.0, total), debt_left <= 0.0)
		if next != null:
			debt_info.add_child(UIKit.rich("📅 Najbliższa rata: [b]%s[/b] – %s, o %s:00" % [UITexts.bb(UITexts.zl(next.amount)), UITexts.bb(P3.day_label(d, st, float(next.day))), J.str(def.debt.dueHour)]))
		else:
			debt_info.add_child(UIKit.para("🎉 Wszystkie raty spłacone."))
		UIKit.set_text(pay_next, ("Spłać ratę (%s)" % UITexts.zl(next.amount)) if next != null else "Rata spłacona")
		UIKit.gate(pay_next, [Why.when(next == null, "Wszystkie raty są spłacone.")])
		UIKit.set_text(pay_all, ("Spłać wszystko (%s)" % UITexts.zl(debt_left)) if debt_left > 0.0 else "Nic do spłaty")
		UIKit.gate(pay_all, [Why.when(debt_left <= 0.0, "Cały dług jest spłacony.")])

	if trust_box != null:
		var trust: Dictionary = def.rules.trust
		var below := float(trust.below)
		var ok := rep >= below
		P3.wipe(trust_box)
		P3.progress_row(trust_box, "Reputacja %s/%s" % [J.str(rep), J.str(below)], "✅ wieś ci ufa" if ok else "😒 nieufni", minf(1.0, rep / maxf(1.0, below)), ok)
		trust_box.add_child(UIKit.para("Ceny i ruch przy stoisku już normalne." if ok else "Dopóki reputacja < %s: %s." % [J.str(below), P3.mods_text(trust.mods)], "Note" if ok else "NoteWarn"))
