extends UIPanel
## Wynik przeglądu komisji albo tytuł roku (etap 7.3). args: {e: zdarzenie leagueReview | leagueYear}

const P3 := preload("res://ui/panels/p3_common.gd")
const MEDALS := ["🥇", "🥈", "🥉"]


func _year() -> bool:
	return args.e.type == "leagueYear"


func title() -> String:
	return "👑 Gospodarz Roku" if _year() else "📋 Komisja była"


func kind() -> String:
	return "leagueReview"


func width() -> float:
	return 520.0


func _say(who: String, text: String) -> Dictionary:
	var p: Dictionary = data.story.people[who]
	return {"who": p.name, "icon": p.icon, "text": text}


func build(b: VBoxContainer) -> void:
	var e: Dictionary = args.e
	var P: Dictionary = data.potega.league
	var place := int(e.place)
	b.add_theme_constant_override("separation", 8)
	var h := UIKit.para("%s%d. miejsce" % [MEDALS[place - 1] + " " if place <= 3 else "", place], "Bold")
	h.add_theme_font_size_override("font_size", 26)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(h)
	var s := section("📋 Po całym roku" if _year() else "📋 Wyniki")
	for r in e.rows:
		var v := kv(s, "%s %s %s" % [MEDALS[int(r.place) - 1] if r.place <= 3.0 else "%d." % int(r.place), r.icon, "Ty" if r.me else r.name], "%s pkt" % UITexts.dec(r.total))
		if r.me:
			v.add_theme_color_override("font_color", UITheme.GREEN_DARK)
	var line: Dictionary
	var got := ""
	if _year():
		if place == 1:
			line = _say("waclaw", "Gospodarz Roku, Kokoszkowo! Zamówiłem szarfę. Przyszła z napisem „Miss Plaży”, ale kolor się zgadza.")
			got = "Nagroda: %s, reputacja +%s%s." % [UITexts.zl(P.year.cash), J.str(P.year.rep), ", a wsie od teraz płacą więcej" if e.first else ""]
		else:
			line = _say("waclaw", "Tytuł jedzie w tym roku gdzie indziej. Następny zaczyna się jutro, a jamnik mówi, że na ciebie liczy.")
	elif place == 1:
		line = _say("waclaw", "Komisja jednogłośnie. Jamnik też był za, tylko szczekał w innym kierunku.")
	elif place <= 3:
		line = _say("waclaw", "Podium! Trochę krzywe, bo zbijał je Heniek, ale stoi.")
	else:
		line = _say("krysia", "Za to ciasto zjedli do okruszka. Następnym razem podamy je później, żeby nie zasnęli przed oborą.")
	if not _year() and e.prize != null:
		got = "Nagroda: %s, reputacja +%s." % [UITexts.zl(e.prize.cash), J.str(e.prize.rep)]
	b.add_child(P3.speech(line))
	if got != "":
		UIKit.boxed(b, "ChipGood").add_child(UIKit.para("🎁 " + got, "Bold"))
	var row := UIKit.buttons(b, true)
	row.add_child(button("Gramy dalej", close, "primary"))
	row.add_child(button("🏆 Zobacz tabelę", func() -> void: ui.open_panel("league"), ""))


func on_open() -> void:
	if int(args.e.place) == 1 and ui.get("fx") != null:
		ui.fx.call("confetti", 160 if _year() else 90)
