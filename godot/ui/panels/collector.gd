extends UIPanel
## Kolekcjoner z miasta (src/ui/panels/collector.js): przyjeżdża busem (zapowiada go plotka), kupuje rasowe kury,
## koguty i jajka, sprzedaje swoje okazy. Handel: polecenie collectorTrade {eventId, action: buy | sellAnimal | sellEggs}.

const Why := preload("res://ui/why.gd")
const K := preload("res://ui/panels/p1_kit.gd")

var status: Label
var offers: VBoxContainer
var animals: VBoxContainer
var eggs: VBoxContainer


func title() -> String:
	return "🚐 Kolekcjoner z miasta"


func width() -> float:
	return 500.0


func build(b: VBoxContainer) -> void:
	var gb := UIKit.boxed(b, "Gossip")
	var g := UIKit.para("„Szukam porządnych, rasowych ptaków. Zwykłymi nie handluję!” – pan kolekcjoner")
	g.add_theme_font_override("font", UITheme.font("italic"))
	gb.add_child(g)
	status = note(b, "")
	offers = section("🛒 Sprzedaje")
	animals = section("🐔 Kupi od ciebie – zwierzęta")
	eggs = section("🥚 Kupi od ciebie – jajka")
	for box in [offers, animals, eggs]:
		(box as VBoxContainer).add_theme_constant_override("separation", 5)


func _active() -> Variant:
	for a in state.events.active:
		if a.get("defId") == "collector":
			return a
	return null


func refresh() -> void:
	var farm: Dictionary = player
	var act: Variant = _active()
	var inv: Dictionary = farm.inventory
	var sig := "%s|%d|%s|%s|%d" % [JSON.stringify(act.get("offers") if act != null else null), farm.animals.size(), J.str(inv.get("eggPremium", 0.0)),
		J.str(inv.get("eggGolden", 0.0)), int(floorf(float(farm.cash)))]
	if not changed("all", sig):
		return
	UIKit.clear(offers)
	UIKit.clear(animals)
	UIKit.clear(eggs)
	if act == null:
		UIKit.set_text(status, "Kolekcjoner odjechał. Wróci kiedyś – plotki zdradzą kiedy.")
		for box in [offers, animals, eggs]:
			UIKit.set_visible((box as Control).get_parent(), false)
		return
	for box in [offers, animals, eggs]:
		UIKit.set_visible((box as Control).get_parent(), true)
	var cfg: Dictionary = data.balance.collector
	var ev_id: String = act.id
	UIKit.set_text(status, "Stoi na placu do %s:00 (%s)." % [J.str(cfg.closeHour), str(GameTime.calendar_of(float(act.expiresAt), data).weekdayName).to_lower()])
	# oferty kolekcjonera
	for o in act.get("offers", []):
		var r := UITexts.rarity_info(data, o.get("breed"))
		var sold := J.truthy(o.get("sold"))
		var bt := K.act(self, "sprzedane" if sold else "Kup (%s)" % UITexts.zl(o.price), {"type": "collectorTrade", "eventId": ev_id, "action": "buy", "offerId": o.id}, "primary small")
		UIKit.gate(bt, ["Ten okaz jest już sprzedany."] if sold else [Why.cash(farm, o.price)])
		var rr := K.card_row(offers, "Inset")
		rr.add_child(K.big_icon("🐓" if o.get("sex") == "rooster" else "🐔", 22, 30))
		var mid := HFlowContainer.new()
		mid.add_theme_constant_override("h_separation", 6)
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rr.add_child(mid)
		mid.add_child(UIKit.label("%s%s" % [UITexts.breed_name(data, o.get("breed")), " – kogut" if o.get("sex") == "rooster" else ""], "Bold"))
		mid.add_child(K.rarity_tag(str(r.name), Color(r.color)))
		bt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rr.add_child(bt)
		if sold:
			(rr.get_parent() as Control).modulate.a = 0.6
	# zwierzęta gracza, które kupi (tylko rasowe i lepsze)
	var any := false
	for a in farm.animals:
		if a.get("stage") != "adult":
			continue
		var by_sex: Variant = cfg.buys.get(str(a.get("sex")))
		var price := float(by_sex.get(str(Breeds.rarity_of(data, a.get("breed"))), 0.0)) if by_sex is Dictionary else 0.0
		if price <= 0.0:
			continue
		any = true
		var bt := K.act(self, "Sprzedaj (%s)" % UITexts.zl(price), {"type": "collectorTrade", "eventId": ev_id, "action": "sellAnimal", "animalId": a.id}, "small")
		UIKit.gate(bt, [Why.when(a.get("brood") != null, "Ta kura wysiaduje jajka. Poczekaj, aż wyklują się pisklęta."), Why.when(a.get("activity") == "roof", "Ta kura siedzi na dachu kościoła. Kliknij ją na mapie.")])
		var rr := K.card_row(animals, "Inset")
		rr.add_child(K.Dot.new(UITexts.animal_color(data, a), 14.0))
		var l := UIKit.para("%s %s – %s" % ["🐓" if a.get("sex") == "rooster" else "🐔", a.name, UITexts.breed_name(data, a.get("breed"))])
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rr.add_child(l)
		var ri := UITexts.rarity_info(data, a.get("breed"))
		rr.add_child(K.rarity_tag(str(ri.name), Color(ri.color)))
		bt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rr.add_child(bt)
	if not any:
		note(animals, "Nie masz rasowych zwierząt. Kupuje tylko rasowe, rzadkie i legendarne.")
	# jajka rasowe i złote
	var egg_rows := 0
	for it in ["eggPremium", "eggGolden"]:
		var n := float(inv.get(it, 0.0))
		if n <= 0.0:
			continue
		egg_rows += 1
		var each := float(cfg.buys[it])
		var bt := K.act(self, "Sprzedaj wszystkie (%s)" % UITexts.zl(n * each), {"type": "collectorTrade", "eventId": ev_id, "action": "sellEggs", "item": it, "qty": n}, "small")
		K.offer_row(eggs, "%s jajka: [b]%s szt.[/b] po %s" % ["🌟 Złote" if it == "eggGolden" else "✨ Rasowe", J.str(n), UITexts.zl(each)], bt)
	if egg_rows == 0:
		note(eggs, "Zwykłych jajek nie bierze. Rasowe i złote – chętnie.")
