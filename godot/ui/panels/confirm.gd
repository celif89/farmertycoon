extends UIPanel
## Pytanie Tak/Nie (windows.js → confirmPanel). args: {title, text, on_yes: Callable, yes = "Tak", no = "Nie", back: Callable (po „Nie”)}

func title() -> String:
	return str(args.get("title", "Na pewno?"))


func kind() -> String:
	return "confirm"


func width() -> float:
	return 420.0


func build(b: VBoxContainer) -> void:
	b.add_theme_constant_override("separation", 10)
	var p := UIKit.para(str(args.get("text", "")))
	p.add_theme_font_size_override("font_size", 15)
	b.add_child(p)
	var row := UIKit.buttons(b, true)
	var yes := func() -> void:
		close()
		var cb: Variant = args.get("on_yes")
		if cb is Callable and (cb as Callable).is_valid():
			(cb as Callable).call()
	var no := func() -> void:
		close()
		var cb: Variant = args.get("back")
		if cb is Callable and (cb as Callable).is_valid():
			(cb as Callable).call()
	row.add_child(button(str(args.get("yes", "Tak")), yes, "danger"))
	row.add_child(button(str(args.get("no", "Nie")), no))
