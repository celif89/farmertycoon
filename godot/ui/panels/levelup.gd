extends UIPanel
## Okno „Awans na poziom X” z listą odblokowań (newgame.js → levelUpPanel). args: {e: zdarzenie levelUp}

const Badge := preload("res://ui/widgets/badge.gd")


func title() -> String:
	return "🎉 Awans na poziom %s!" % J.str(args.e.get("level", 1))


func kind() -> String:
	return "levelup"


func width() -> float:
	return 440.0


func build(b: VBoxContainer) -> void:
	var e: Dictionary = args.e
	b.add_theme_constant_override("separation", 10)
	var badge: Control = Badge.new()
	badge.set("text", J.str(e.get("level", 1)))
	b.add_child(badge)
	var dev := float(J.nz(e.get("devPoints"), 1.0))
	var p := UIKit.para("Gospodarz rośnie w siłę! Dostajesz punkt rozwoju gospodarstwa%s i punkt umiejętności." % ((" (×%s)" % J.str(dev)) if dev > 1.0 else ""))
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_theme_font_size_override("font_size", 15)
	b.add_child(p)
	var unlocks: Array = e.get("unlocks", [])
	if unlocks.size() > 0:
		var box := UIKit.boxed(b, "Inset")
		var v := VBoxContainer.new()
		box.add_child(v)
		for u in unlocks:
			v.add_child(UIKit.para("🔓 %s" % (u.get("name", "") if u is Dictionary else str(u))))
	var row := UIKit.buttons(b, true)
	row.add_child(button("🌳 Rozwój gospodarstwa", func() -> void:
		close()
		ui.open_panel("development"), "primary"))
	row.add_child(button("⭐ Umiejętność", func() -> void:
		close()
		ui.open_panel("skills")))
	row.add_child(button("Super!", close))
