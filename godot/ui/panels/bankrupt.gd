extends UIPanel
## Bankructwo (newgame.js → bankruptPanel): nowa gra albo gra dalej na łatwiejszym poziomie (bez bankructwa).

func title() -> String:
	return "☠️ Bankructwo"


func modal() -> bool:
	return true


func width() -> float:
	return 460.0


func build(b: VBoxContainer) -> void:
	b.add_theme_constant_override("separation", 10)
	var ic := UIKit.label("📉", "Title")
	ic.add_theme_font_size_override("font_size", 54)
	ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(ic)
	var p := UIKit.para("Za długo na minusie… Krysia skreśliła zeszyt, a komornik zapukał do bramy. Gospodarstwo zbankrutowało.")
	p.add_theme_font_size_override("font_size", 16)
	b.add_child(p)
	var row := UIKit.buttons(b, true)
	row.add_child(button("🆕 Nowa gra", func() -> void:
		close()
		ui.open_new_game(), "primary"))
	var rank := float(state.settings.difficulty.get("rank", 0.0))
	for l in data.difficulty.levels:
		if float(l.rank) >= rank or J.truthy(l.params.get("bankruptcyDays")):
			continue
		var id: String = l.id
		row.add_child(button("Grać dalej na „%s”" % l.name, func() -> void:
			dispatch({"type": "setDifficulty", "level": id})
			close()))
