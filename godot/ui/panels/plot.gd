extends UIPanel
## Okno działki (src/ui/panels/plot.js): powierzchnia, teren, cena; zakup albo licytacja (oferty sąsiadów widać na bieżąco).
## args: {id: id działki z map.json}

const Why := preload("res://ui/why.gd")
const P3 := preload("res://ui/panels/p3_common.gd")

var info: HFlowContainer
var status: Label
var lock: VBoxContainer
var buy_btn: Button
var bid_row: HBoxContainer
var bid_spin: SpinBox
var bid_btn: Button
var bids: VBoxContainer
var last_min := -1.0


func _pid() -> Variant:
	return args.get("id")


func title() -> String:
	var p: Variant = Land.plot_def(data, _pid())
	return "🗺️ %s" % (p.name if p != null else "Działka")


func kind() -> String:
	return "plot:%s" % J.str(_pid())


func width() -> float:
	return 460.0


func build(b: VBoxContainer) -> void:
	info = HFlowContainer.new()
	info.add_theme_constant_override("h_separation", 6)
	info.add_theme_constant_override("v_separation", 4)
	b.add_child(info)
	var s := section("")
	var card := P3.card(s, "")
	status = UIKit.para("")
	status.add_theme_font_size_override("font_size", 14)
	card.add_child(status)
	lock = VBoxContainer.new()
	s.add_child(lock)
	var pid: Variant = _pid()
	buy_btn = UIKit.action("", {"type": "buyPlot", "plotId": pid}, "primary")
	buttons(s).add_child(buy_btn)
	bid_row = UIKit.row(s, 6)
	bid_spin = SpinBox.new()
	bid_spin.min_value = 1
	bid_spin.max_value = 1000000
	bid_spin.step = 1
	bid_spin.custom_arrow_step = 5
	bid_spin.custom_minimum_size.x = 120
	bid_spin.suffix = "zł"
	bid_spin.select_all_on_focus = true
	bid_spin.alignment = HORIZONTAL_ALIGNMENT_CENTER
	bid_row.add_child(bid_spin)
	bid_btn = button("🔨 Licytuję", func() -> void:
		bid_spin.apply()
		dispatch({"type": "placeBid", "plotId": pid, "amount": float(bid_spin.value)}), "primary")
	bid_row.add_child(bid_btn)
	bids = P3.stack(s, 3)
	note(b, "Na kupionej działce postawisz kolejne kurniki (Budowa, B). W przyszłości także oborę i pole.")


func refresh() -> void:
	var farm := player
	var st := state
	var d := data
	var pid: Variant = _pid()
	var p: Variant = Land.plot_def(d, pid)
	if p == null:
		return
	var owner: Variant = Land.plot_owner(st, pid)
	var auction: Variant = st.land.get("auction")
	var a: Variant = auction if auction is Dictionary and J.eq(auction.get("plotId"), pid) else null
	var unlocked := Progression.is_unlocked(d, farm, "land")
	if changed("info", [pid]):
		P3.wipe(info)
		info.add_child(UIKit.chip("📐 %s m²" % J.str(J.round(Land.plot_area(d, pid)))))
		info.add_child(UIKit.chip("⛰️ %s" % str(J.nz(p.get("terrain"), "siedlisko"))))
		if J.truthy(p.get("roadside")):
			info.add_child(UIKit.chip("🛣️ przy drodze (droższa)", "ChipGold"))
	if changed("lock", unlocked):
		P3.wipe(lock)
		if not unlocked:
			lock.add_child(UIKit.lock_for(d, "land"))
	if owner != null:
		var f: Variant = null
		for x in st.farms:
			if x.id == owner:
				f = x
		UIKit.set_text(status, "✅ To twoja działka." if owner == farm.id else "Właściciel: %s." % (f.owner if f != null else "?"))
		UIKit.set_visible(buy_btn, false)
		UIKit.set_visible(bid_row, false)
		if changed("bids", []):
			P3.wipe(bids)
		return
	if a != null:
		var end := GameTime.calendar_of(float(a.endsAt), d)
		var mn := Land.auction_min_bid(st, d)
		UIKit.set_text(status, "🔨 Licytacja! Koniec: %s (dzień %s) o %s:00. Cena wywoławcza ok. %s. Wygrywa najwyższa oferta – pieniądze pobierane są dopiero na koniec." % [
			str(end.weekdayName).to_lower(), J.str(end.day), J.str(d.balance.land.auctionHour), UITexts.zl(mn)])
		UIKit.set_visible(buy_btn, false)
		UIKit.set_visible(bid_row, true)
		if last_min != mn or bid_spin.value < mn:
			bid_spin.value = mn
		last_min = mn
		UIKit.gate(bid_btn, [Why.unlock(d, farm, "land"), Why.cash(farm, mn)])
		var sorted: Array = J.entries(a.bids)
		sorted.sort_custom(func(x: Array, y: Array) -> bool: return float(x[1]) > float(y[1]))
		if changed("bids", sorted):
			P3.wipe(bids)
			if sorted.is_empty():
				note(bids, "Na razie nikt nie licytował.")
			var first := true
			for e in sorted:
				var me: bool = e[0] == farm.id
				var who: String = "Ty"
				if not me:
					who = "?"
					for x in st.farms:
						if x.id == e[0]:
							who = x.owner
				var c := P3.card(bids, "good" if me else "")
				var h := HBoxContainer.new()
				c.add_child(h)
				h.add_child(UIKit.para("%s%s" % ["🏆 " if first else "", who], "Bold" if me else ""))
				h.add_child(UIKit.label(UITexts.zl(e[1]), "Bold"))
				first = false
	else:
		var price := Land.plot_price(d, pid)
		UIKit.set_text(status, "Na sprzedaż za %s." % UITexts.zl(price))
		UIKit.set_visible(buy_btn, true)
		UIKit.set_text(buy_btn, "Kup działkę (%s)" % UITexts.zl(price))
		UIKit.gate(buy_btn, [Why.unlock(d, farm, "land"), Why.cash(farm, price)])
		UIKit.set_visible(bid_row, false)
		if changed("bids", []):
			P3.wipe(bids)
