extends UIPanel
## Komunikat z jednym przyciskiem (windows.js → messagePanel).
## args: {title, text, button = "Super!", on_ok: Callable, icon: "🎉" (duża ikona nad tekstem, opcjonalna)}

func title() -> String:
	return str(args.get("title", "Wieści"))


func kind() -> String:
	return "message"


func width() -> float:
	return 420.0


func build(b: VBoxContainer) -> void:
	b.add_theme_constant_override("separation", 10)
	if args.get("icon") != null:
		var ic := UIKit.label(str(args.icon), "Title")
		ic.add_theme_font_size_override("font_size", 48)
		ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(ic)
	var p := UIKit.para(str(args.get("text", "")))
	p.add_theme_font_size_override("font_size", 16)
	b.add_child(p)
	var row := UIKit.buttons(b, true)
	var ok := func() -> void:
		close()
		var cb: Variant = args.get("on_ok")
		if cb is Callable and (cb as Callable).is_valid():
			(cb as Callable).call()
	row.add_child(button(str(args.get("button", "Super!")), ok, "primary"))
