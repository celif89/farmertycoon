extends UIPanel
## Zwycięstwo: gracz przeszedł całą drogę do potęgi (etap 7.3). Gra toczy się dalej. args: {road, all}

const P3 := preload("res://ui/panels/p3_common.gd")
const Glory := preload("res://sim/glory.gd")
const Processing := preload("res://sim/processing.gd")


func title() -> String:
	return "🏆 Zwycięstwo!"


func kind() -> String:
	return "gloryWon"


func width() -> float:
	return 580.0


func build(b: VBoxContainer) -> void:
	var r: Dictionary = Glory.road_def(data, args.road)
	var A: Dictionary = data.potega.glory.all
	var all := J.truthy(args.get("all"))
	var farm := player
	b.add_theme_constant_override("separation", 10)
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UITheme._shadow(UITheme.box(Color("#fff3d0"), 16, 3, Color("#e0b04a"), Vector4(14, 12, 14, 12)), 8, Vector2(0, 4), Color(0.24, 0.14, 0.08, 0.22)))
	b.add_child(banner)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	banner.add_child(v)
	for x in [[r.icon, 44], [A.title if all else r.title, 24], [A.text if all else r.text, 15]]:
		var l := UIKit.para(str(x[0]), "Bold" if x[1] == 24 else "")
		l.add_theme_font_size_override("font_size", x[1])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	if float(r.cash) > 0.0:
		UIKit.boxed(b, "ChipGood").add_child(UIKit.para("🎁 Nagroda od gminy: %s%s" % [UITexts.zl(r.cash), ", reputacja +%s" % J.str(r.rep) if J.truthy(r.get("rep")) else ""], "Bold"))
	var s := section("📊 Twoje gospodarstwo")
	kv(s, "📅 Dni gry", J.str(GameTime.day_of(state.time.minute, data)))
	kv(s, "💰 Majątek", UITexts.zl(Ranking.farm_wealth(data, farm, state)))
	kv(s, "📈 Zarobione od początku", UITexts.zl(J.nz(farm.stats.get("moneyEarned"), 0.0)))
	kv(s, "🥧 Własne wyroby", "%s szt." % J.str(Processing.made_total(farm)))
	kv(s, "🐾 Zwierzęta", J.str(float(farm.animals.size() + farm.get("livestock", []).size() + farm.get("hives", []).size())))
	kv(s, "🛤️ Drogi do potęgi", "%d z %d" % [farm.glory.roads.size(), data.potega.glory.roads.size()])
	note(b, "Pomnik na placu przy targu właśnie urósł. To nie koniec, gospodarstwo żyje dalej." if not all else "Pomnik na placu jest już cały złoty. To nie koniec, gospodarstwo żyje dalej.")
	var row := UIKit.buttons(b, true)
	row.add_child(button("Gram dalej", close, "primary"))
	row.add_child(button("🛤️ Pozostałe drogi" if not all else "🛤️ Zobacz drogi", func() -> void: ui.open_panel("league", {"tab": "roads"})))


func on_open() -> void:
	if ui.get("fx") != null:
		ui.fx.call("confetti", 220)
