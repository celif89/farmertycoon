extends UIPanel
## Ekran końca scenariusza (src/ui/panels/scenario.js → scenarioEndPanel): baner wygranej / porażki, kłosy (z „Nowy rekord!”)
## albo powód porażki, rozmowa na koniec, cele, kryteria kłosów, podsumowanie i przyciski: „Spróbuj jeszcze raz”
## (ta sama wieś, nowy playSeed – robi to ui.start_new_game), „Następny scenariusz”, „Menu”, „Zostań we wsi”.
## args: {newBest: bool, nextId: id następnego odblokowanego scenariusza albo null}

const P3 := preload("res://ui/panels/p3_common.gd")
const WorldText := preload("res://ui/world_text.gd")


func title() -> String:
	var s: Variant = state.get("scenario")
	var d: Variant = Scenarios.scenario_def(data, s.id) if s is Dictionary else null
	return "%s %s" % [d.icon, d.name] if d != null else "📖 Scenariusz"


func modal() -> bool:
	return true


func kind() -> String:
	return "scenarioEnd"


func width() -> float:
	return 580.0


func build(b: VBoxContainer) -> void:
	var st := state
	var d := data
	var s: Variant = st.get("scenario")
	if not (s is Dictionary):
		UIKit.buttons(b, true).add_child(button("OK", close, "primary"))
		return
	var def: Dictionary = Scenarios.scenario_def(d, s.id)
	var win: bool = s.get("result") == "win"
	var farm := player
	var status: Dictionary = Scenarios.scenario_status(st, d)
	var ended: float = float(s.endedDay) if s.get("endedDay") != null else GameTime.day_of(float(st.time.minute), d)
	var days := ended - float(s.startDay) + 1.0
	var animals := float(farm.animals.size() + farm.get("livestock", []).size() + farm.get("hives", []).size())
	b.add_theme_constant_override("separation", 10)

	# baner
	var banner := PanelContainer.new()
	var bg := Color("#e9f6dc") if win else Color("#fbe6dc")
	var edge := UITheme.GREEN if win else UITheme.RED
	banner.add_theme_stylebox_override("panel", UITheme._shadow(UITheme.box(bg, 16, 3, edge, Vector4(14, 10, 14, 12)), 8, Vector2(0, 4), Color(0.24, 0.14, 0.08, 0.22)))
	b.add_child(banner)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 4)
	banner.add_child(bv)
	var bl := UIKit.label("🏆 Wygrana!" if win else "❌ Tym razem się nie udało", "Bold")
	bl.add_theme_font_size_override("font_size", 28 if win else 22)
	bl.add_theme_color_override("font_color", UITheme.GREEN_DARK if win else UITheme.RED_DARK)
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(bl)
	if win:
		var sn := WorldText.stars_node(float(s.get("stars", 0)), 3, 44)
		sn.alignment = BoxContainer.ALIGNMENT_CENTER
		sn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bv.add_child(sn)
		# kłosy „wskakują” po kolei
		var k := 0
		for c in sn.get_children():
			if (c as Control).modulate.a < 0.5:
				continue
			var cc: Control = c
			cc.pivot_offset = Vector2(22, 26)
			cc.scale = Vector2(0.2, 0.2)
			var tw := cc.create_tween()
			tw.tween_interval(0.25 + 0.22 * k)
			tw.tween_property(cc, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			k += 1
		if J.truthy(args.get("newBest")):
			var nb := UIKit.label("✨ Nowy rekord!", "Bold")
			nb.add_theme_color_override("font_color", Color("#b8860b"))
			nb.add_theme_font_size_override("font_size", 16)
			nb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bv.add_child(nb)
	else:
		var reason := UIKit.para(P3.LOSE_REASONS.get(str(s.get("reason", "")), ""))
		reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		reason.add_theme_font_size_override("font_size", 15)
		bv.add_child(reason)

	# rozmowa
	var dia: Variant = def.get("dialogues")
	var talk: Array = dia.get("win" if win else "lose", []) if dia is Dictionary else []
	if not talk.is_empty():
		var sl := P3.stack(b, 8)
		for line in talk:
			sl.add_child(P3.speech(line))

	var cols := UIKit.columns(b, 250.0)
	var gs := section("🎯 Cele", cols)
	for g in status.goals:
		P3.goal_row(gs, g)
	if win:
		P3.star_criteria(section("🌾 Kłosy", cols), def, s.get("starsDone"))

	# podsumowanie – kafelki
	var ss := section("📊 Podsumowanie")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ss.add_child(grid)
	var stats: Dictionary = farm.get("stats", {}) if farm.get("stats") is Dictionary else {}
	var tiles := [
		["📅", "Dni gry", "%s z %s" % [J.str(maxf(1.0, days)), J.str(def.days)]],
		["💰", "Gotówka", UITexts.zl(farm.cash)],
		["🤝", "Reputacja", J.str(J.round(float(farm.reputation)))],
		["🐾", "Zwierzęta", J.str(animals)],
		["📈", "Zarobione", UITexts.zl(J.nz(stats.get("moneyEarned"), 0.0))],
		["⭐", "Poziom", J.str(farm.level)],
	]
	for t in tiles:
		var c := P3.card(grid, "")
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		c.add_child(v)
		var ic := UIKit.label(t[0])
		ic.add_theme_font_size_override("font_size", 20)
		ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(ic)
		var k2 := UIKit.label(t[1], "Small")
		k2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(k2)
		var val := UIKit.label(t[2], "Bold")
		val.add_theme_font_size_override("font_size", 15)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(val)

	# przyciski
	var sid: String = s.id
	var next_id: Variant = args.get("nextId")
	var row := UIKit.buttons(b, true)
	row.add_child(button("🔁 Spróbuj jeszcze raz", func() -> void: ui.start_new_game({"mode": "scenario", "scenario": sid}), "" if win else "primary"))
	if next_id != null and str(next_id) != "":
		var nid: String = next_id
		row.add_child(button("▶ Następny: %s" % Scenarios.scenario_def(d, nid).name, func() -> void: ui.start_new_game({"mode": "scenario", "scenario": nid}), "primary"))
	row.add_child(button("📜 Menu", func() -> void: ui.open_new_game({"mode": "scenario"})))
	row.add_child(button("Zostań we wsi", func() -> void:
		close()
		Game.set_speed(1.0), "ghost"))


func on_open() -> void:
	Game.set_speed(0.0)
	var s: Variant = state.get("scenario")
	if s is Dictionary and s.get("result") == "win" and ui.fx != null:
		ui.fx.call("confetti", int(float(s.get("stars", 0)) * 50.0))
