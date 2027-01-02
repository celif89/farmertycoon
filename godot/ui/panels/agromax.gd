extends UIPanel
## Okno 🏬 AGROMAX (etap 7.2, tylko Godot): gazetka i darmowy autobus, klienci czterech wsi, degustacje, plakaty, festyn
## i „Krysia pilnuje”. Logika: sim/agromax.gd, liczby: agromax.json.

const Why := preload("res://ui/why.gd")
const C := preload("res://ui/panels/p2_common.gd")
const Agromax := preload("res://sim/agromax.gd")
const Region := preload("res://sim/region.gd")

var news_box: Container
var village_rows := {} # wieś → {card, tier, meter, text, taste, post}
var stock_text: Label
var fest_btn: Button
var fest_text: Label
var watch_box: CheckBox
var watch_keep: SpinBox
var _quiet := false


func title() -> String:
	return "🏬 AGROMAX"


func kind() -> String:
	return "agromax"


func width() -> float:
	return 780.0


func build(b: VBoxContainer) -> void:
	_sigs.clear()
	village_rows.clear()
	b.add_theme_constant_override("separation", 6)
	if Agromax.of(player) == null:
		note(b, "AGROMAX jeszcze nie walczy o klientów. Na razie kusi balonami i drzwiami, które same się otwierają. Więcej dowiesz się z zeszytu dziadka.")
		return
	note(b, "Wielki sklep przy skrzyżowaniu podbiera klientów czterem wsiom. Im więcej ludzi tam jeździ, tym mniej wieś płaci za zwykłe towary. Twoich wyrobów i cen z umów to nie dotyczy, a targ i skup działają po staremu.")
	news_box = UIKit.columns(b, 330.0)
	var s := section("🏘️ Kto gdzie kupuje")
	stock_text = UIKit.para("", "Small")
	s.add_child(stock_text)
	var grid := UIKit.columns(s, 330.0)
	for v in data.region.order:
		_village_card(grid, v)
	note(s, "Klienci wracają, gdy przyjeżdżasz z towarem (wyroby przekonują najbardziej), gdy dowozisz umowy i gdy częstujesz. Zaufanie wsi spowalnia AGROMAX.")
	var cols := UIKit.columns(b, 330.0)
	_build_fest(section("🎪 Festyn Pięciu Wsi", cols))
	_build_watch(section("👵 Krysia pilnuje", cols))


func _village_card(parent: Control, v: String) -> void:
	var def: Dictionary = data.region.villages[v]
	var card := UIKit.boxed(parent, "Inset")
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)
	box.add_child(UIKit.para("%s %s" % [def.icon, def.name], "Bold"))
	var tier := UIKit.para("", "Small")
	box.add_child(tier)
	var m := UIKit.meter(0.0, "MeterGreen", 10.0)
	box.add_child(m)
	var text := UIKit.para("", "Note")
	box.add_child(text)
	var bar := buttons(box)
	var taste := action("🥄 Degustacja", {"type": "agroTasting", "village": v}, "small primary", _after, "Koło Gospodyń wystawia stół: %s dowolnych wyrobów ze spiżarni. Wraca %s klientów ze 100, zaufanie +%s." % [
		J.str(data.agromax.tasting.pieces), J.str(data.agromax.tasting.cut), J.str(data.agromax.tasting.trust)])
	bar.add_child(taste)
	var post := action("📌 Plakaty %s" % UITexts.zl(data.agromax.posters.cost), {"type": "agroPosters", "village": v}, "small", _after, "Przez %s AGROMAX przyciąga tu klientów dużo wolniej." % UITexts.n_days(data.agromax.posters.days))
	bar.add_child(post)
	bar.add_child(button("🗺️ Wyślij towar", func() -> void: ui.open_panel("region", {"village": v}), "small ghost"))
	village_rows[v] = {"tier": tier, "meter": m, "text": text, "taste": taste, "post": post}


func _build_fest(s: VBoxContainer) -> void:
	var F: Dictionary = data.agromax.fest
	s.add_child(UIKit.para("Orkiestra, stoły i rzut kaloszem. W każdej wsi wraca %s klientów ze 100, zaufanie rośnie o %s, a reputacja o %s." % [J.str(F.cut), J.str(F.trust), J.str(F.rep)]))
	fest_text = UIKit.para("", "Note")
	s.add_child(fest_text)
	fest_btn = action("🎪 Urządź festyn (%s)" % UITexts.zl(F.cost), {"type": "agroFest"}, "primary", _after)
	buttons(s).add_child(fest_btn)


func _build_watch(s: VBoxContainer) -> void:
	watch_box = CheckBox.new()
	watch_box.text = "Niech Krysia sama robi degustacje"
	watch_box.focus_mode = Control.FOCUS_NONE
	watch_box.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	watch_box.toggled.connect(func(on: bool) -> void:
		if not _quiet:
			dispatch({"type": "setAgroWatch", "on": on}))
	s.add_child(watch_box)
	s.add_child(UIKit.para("Codziennie o %s:00 wybierze wieś, w której AGROMAX ma najwięcej klientów. Tyle wyrobów zostanie w spiżarni:" % J.str(data.agromax.watch.hour), "Note"))
	var r := buttons(s)
	watch_keep = SpinBox.new()
	watch_keep.max_value = 9999
	watch_keep.step = 1
	watch_keep.suffix = "szt."
	watch_keep.value = float(Agromax.of(player).watch.keep)
	watch_keep.custom_minimum_size.x = 110
	watch_keep.select_all_on_focus = true
	r.add_child(watch_keep)
	r.add_child(button("Ustaw", func() -> void:
		watch_keep.apply()
		if dispatch({"type": "setAgroWatch", "keep": watch_keep.value}).get("ok", false):
			toast("👵 „Dobrze, %s sztuk zostawiam. Liczyłam dwa razy”." % J.str(watch_keep.value), "good", 2500), "small"))


# ---------- odświeżanie ----------

static func percent(f: float) -> String:
	var p := roundi((f - 1.0) * 100.0)
	return "płaci o %d%% więcej" % p if p > 0 else ("płaci o %d%% mniej" % -p if p < 0 else "płaci normalnie")


func _refresh_news(A: Dictionary, day: float) -> void:
	if not changed("news", [A.promo, A.bus, day]):
		return
	UIKit.clear(news_box)
	if A.promo == null:
		C.row_card(news_box, "Gazetka", "Na razie bez promocji. Nową zapowiadają zawsze dzień wcześniej.", [], [], "📰")
	else:
		var def := Agromax.promo_def(data, A.promo)
		var cat := UITexts.category_name(data, A.promo.cat)
		var when := "od jutra" if day < float(A.promo.from) else "jeszcze %s" % UITexts.n_days(float(A.promo.until) - day + 1.0)
		C.row_card(news_box, "„%s”" % def.title, "%s Promocja na: %s, %s. Wsie zapłacą za to o %d%% mniej, oprócz tych, które kupują u swoich. Warto wozić teraz coś innego." % [
			def.text, cat, when, roundi((1.0 - float(data.agromax.promo.factor)) * 100.0)], [], [], "📰", "ChipGold")
	if A.bus == null:
		C.row_card(news_box, "Darmowy autobus", "Stoi na parkingu. Kierowca rozwiązuje krzyżówkę.", [], [], "🚌")
	else:
		var v: String = A.bus.village
		var def: Dictionary = data.region.villages[v]
		C.row_card(news_box, "Autobus jedzie %s" % def.to, "Przyjedzie %s. Jeśli wcześniej dotrze tam twój towar za co najmniej %s, odjedzie pusty. Inaczej zabierze %s klientów ze 100." % [
			UITexts.due_text(float(A.bus.until) - day), UITexts.zl(data.agromax.bus.minValue), J.str(data.agromax.bus.gain)],
			[button("🗺️ Wyślij towar", func() -> void: ui.open_panel("region", {"village": v}), "small primary")], [], "🚌", "ChipGold")


func _after(_r: Dictionary) -> void:
	refresh()


func refresh() -> void:
	var farm := player
	var A: Variant = Agromax.of(farm)
	if A == null or news_box == null:
		if A != null:
			rebuild() # otwarcie przy otwartym oknie
		return
	var day := GameTime.day_of(state.time.minute, data)
	_refresh_news(A, day)
	var made := Agromax.made_count(data, farm)
	var P: Dictionary = data.agromax
	var no_made := "📦 Potrzeba %s własnych wyrobów (masz %s). Zrobisz je w warsztacie (🍲)."
	UIKit.set_text(stock_text, "🏺 Wyroby w spiżarni: %s. Jedna degustacja to %s sztuk." % [J.str(made), J.str(P.tasting.pieces)])
	for v in village_rows:
		var r: Dictionary = village_rows[v]
		var i := Agromax.tier_index(data, farm, v)
		var t: Dictionary = P.tiers[i]
		var s := Agromax.share(data, farm, v)
		UIKit.set_text(r.tier, "%s %s · %s" % [t.icon, t.name, percent(float(t.price))])
		UIKit.set_meter(r.meter, s / 100.0, "MeterGreen" if i == 0 else ("MeterLow" if i >= 2 else ""))
		var g := Agromax.growth(state, data, farm, v)
		var next := ""
		if i > 0:
			next = " Poniżej %s: „%s”." % [J.str(P.tiers[i].min), P.tiers[i - 1].name]
		var left := Agromax.posters_left(state, data, farm, v)
		UIKit.set_text(r.text, "Do AGROMAX-u jeździ %d na 100 osób, co dzień o ok. %s więcej.%s%s" % [roundi(s), J.str(J.round(g * 10.0) / 10.0).replace(".", ","), next,
			" 📌 Plakaty jeszcze %s." % UITexts.n_days(left) if left > 0.0 else ""])
		var wait := Agromax.tasting_wait(state, data, farm, v)
		UIKit.gate(r.taste, [Why.when(wait > 0.0, "Następna degustacja w tej wsi za %s." % UITexts.n_days(wait)), Why.when(made < float(P.tasting.pieces), no_made % [J.str(P.tasting.pieces), J.str(made)])])
		UIKit.gate(r.post, [Why.when(left > 0.0, UITexts.error_text("agroPosted")), Why.cash(farm, P.posters.cost)])
	var fw := Agromax.fest_wait(state, data, farm)
	UIKit.set_text(fest_text, "Następny festyn za %s. Orkiestra musi odespać." % UITexts.n_days(fw) if fw > 0.0 else "Na stoły potrzeba %s własnych wyrobów (masz %s)." % [J.str(P.fest.pieces), J.str(made)])
	UIKit.gate(fest_btn, [Why.when(fw > 0.0, UITexts.error_text("agroWait")), Why.when(made < float(P.fest.pieces), no_made % [J.str(P.fest.pieces), J.str(made)]), Why.cash(farm, P.fest.cost)])
	if watch_box.button_pressed != J.truthy(A.watch.on):
		_quiet = true
		watch_box.button_pressed = J.truthy(A.watch.on)
		_quiet = false
