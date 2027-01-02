extends UIPanel
## Okno zdarzenia losowego (src/ui/panels/events.js): duża ikona, tekst z humorem i przyciski decyzji.
## args: {e: zdarzenie eventHappened / eventForewarned / contestResult / eventExpired}

const Why := preload("res://ui/why.gd")

var _icon: Label


func title() -> String:
	var e: Dictionary = args.e
	return "%s %s" % [e.get("icon", "") if e.get("icon") != null else "", e.get("title", "Wieści ze wsi") if e.get("title") != null else "Wieści ze wsi"]


func kind() -> String:
	var e: Dictionary = args.e
	return "event:%s" % str(e.get("eventId") if e.get("eventId") != null else e.get("type"))


func layout_key() -> String:
	return "event"


func width() -> float:
	return 470.0


func _choose(choice: String) -> void:
	var r := dispatch({"type": "eventChoice", "eventId": args.e.get("eventId"), "choice": choice})
	if r.get("ok", false):
		close()


func _focus(what: String, dist: float) -> void:
	close()
	if ui.view != null and ui.view.has_method("focus_on"):
		ui.view.call("focus_on", what, dist)


func build(b: VBoxContainer) -> void:
	var e: Dictionary = args.e
	b.add_theme_constant_override("separation", 10)
	_icon = UIKit.label(str(e.get("icon", "📯")) if e.get("icon") != null else "📯", "Title")
	_icon.add_theme_font_size_override("font_size", 54)
	_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_icon.pivot_offset = Vector2(0, 40)
	b.add_child(_icon)
	var tw := _icon.create_tween().set_loops()
	tw.tween_property(_icon, "position:y", -6.0, 0.8).set_trans(Tween.TRANS_SINE).as_relative()
	tw.tween_property(_icon, "position:y", 6.0, 0.8).set_trans(Tween.TRANS_SINE).as_relative()
	var p := UIKit.para(str(e.get("text", "")))
	p.add_theme_font_size_override("font_size", 16)
	b.add_child(p)
	if e.get("type") == "eventForewarned":
		note(b, "To tylko zapowiedź – jeszcze możesz się przygotować.")
	var row := UIKit.buttons(b, true)
	var notes := VBoxContainer.new()
	var act: Variant = null
	for a in state.events.active:
		if a.id == e.get("eventId"):
			act = a
	var n := 0
	var add := func(text: String, fn: Callable, style: String = "") -> Button:
		var bt := button(text, fn, style)
		row.add_child(bt)
		return bt
	var ch := func(choice: String) -> Callable: return func() -> void: _choose(choice)
	if e.get("type") == "eventHappened" and act != null:
		var d := data
		match str(e.get("defId", "")):
			"disease":
				add.call("👨‍⚕️ Wezwij weterynarza (%s)" % UITexts.zl(J.nz(e.get("vetPrice"), d.balance.shop.vetPrice)), ch.call("vet"), "primary")
				add.call("Przeczekamy", ch.call("wait"))
			"wholesaler":
				var have := float(player.inventory.get("egg", 0.0))
				var qty := float(J.nz(e.get("qty"), act.get("qty", 0)))
				var enough := have >= qty
				var sell: Button = add.call("🚚 Sprzedaj %s jajek (%s)" % [J.str(qty), UITexts.zl(qty * float(J.nz(e.get("price"), act.get("price", 0))))], ch.call("accept"), "primary")
				UIKit.gate(sell, [Why.item(player, "egg", qty)])
				add.call("Zastanowię się", close)
				add.call("Nie, dziękuję", ch.call("reject"))
				if not enough:
					note(notes, "Masz tylko %s jajek. Oferta ważna do jutra – możesz wrócić (panel „Na dziś”)." % J.str(have), "NoteWarn")
			"festival":
				add.call("🏆 Zgłaszam kurę do konkursu!", ch.call("enter"), "primary")
				add.call("Nie tym razem", ch.call("skip"))
				add.call("🎪 Pokaż festyn", func() -> void: _focus("market", 30.0))
			"collector":
				add.call("🚐 Idę do kolekcjonera", func() -> void:
					close()
					ui.events.call("open_collector"), "primary")
				add.call("Później", close)
			"cowEscape":
				var P: Dictionary = d.events.defs.cowEscape.params
				add.call("💰 Zapłać za szkody (%s)" % UITexts.zl(act.get("fine", 0)), ch.call("pay"), "primary")
				add.call("🥬 Oddaj %s kapusty albo %s kg ziemniaków" % [J.str(P.cropQty), J.str(P.altQty)], ch.call("crop"))
				add.call("🙈 Udaj, że to nie twoja krowa", ch.call("ignore"))
			"drought":
				add.call("🚛 Zamów beczkowóz (%s)" % UITexts.zl(act.get("price", 0)), ch.call("tanker"), "primary")
				add.call("Poczekam na deszcz", ch.call("wait"))
			"harvestBreakdown":
				var R: Dictionary = d.machines.repair
				add.call("⚡ Mechanik od razu (%s)" % UITexts.zl(R.fast.price), ch.call("mechanic"), "primary")
				add.call("🐢 Tania naprawa (%s, 2 dni)" % UITexts.zl(R.slow.price), ch.call("slow"))
				add.call("🚜 Wynajmij kombajn na jutro", ch.call("combine"))
			"flies":
				add.call("🧴 Opryskaj oborę (%s)" % UITexts.zl(d.events.defs.flies.params.sprayPrice), ch.call("spray"), "primary")
				add.call("Przeczekamy", ch.call("wait"))
			"dozynki":
				add.call("🏆 Zgłaszam dynię i krowę do konkursów!", ch.call("enter"), "primary")
				add.call("Tylko popatrzę", ch.call("skip"))
			"hornets":
				var P: Dictionary = d.events.defs.hornets.params
				add.call("🪤 Powieś pułapki (%s)" % UITexts.zl(P.trapPrice), ch.call("trap"), "primary")
				add.call("🚪 Zwęź wylotki", ch.call("reduce"))
				add.call("Przeczekamy", ch.call("wait"))
			"rabbitEscape":
				add.call("🏃 Łapię uciekiniera!", ch.call("catch"), "primary")
				add.call("💰 Zapłać sąsiadowi (%s)" % UITexts.zl(act.get("fine", 0)), ch.call("pay"))
				add.call("🙈 Machnę ręką", ch.call("ignore"))
			"honeyFestival":
				var has := false
				for i in d.events.defs.honeyFestival.params.items:
					if float(player.inventory.get(i, 0.0)) > 0.0:
						has = true
				var enter: Button = add.call("🍯 Zgłaszam miód do konkursu!", ch.call("enter"), "primary")
				UIKit.gate(enter, [Why.when(not has, "Do konkursu potrzebny jest choć jeden słoik miodu, wosk albo pyłek.")])
				add.call("Tylko popatrzę", ch.call("skip"))
				if not has:
					note(notes, "Do konkursu potrzebny jest choć jeden słoik miodu (albo wosk, pyłek) w magazynie.", "NoteWarn")
			"roofHen":
				add.call("⛪ Pokaż kurę na dachu", func() -> void: _focus("church", 26.0), "primary")
	n = row.get_child_count()
	if n == 0:
		add.call("Trudno… 😢" if e.get("defId") == "fox" else "Dobrze", close, "primary")
	if notes.get_child_count() > 0:
		b.add_child(notes)
