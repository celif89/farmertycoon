extends UIPanel
## Okno 🗺️ Okolica (etap 6.1): mapa sąsiednich wsi, ceny, pakowanie pojazdu, zakupy w drodze powrotnej, kursy w trasie
## i stały kurs z woźnicą. Polecenia: sendTrip, buyVehicle, setRoute (sim/region.gd). Etap 6.2: zaufanie wsi i umowy na dostawy
## (signContract, declineOffer, cancelContract – sim/contracts.gd, rozliczanie sim/deals.gd).
## args: {village: id – wieś wybrana na początku}

const K := preload("res://ui/panels/p1_kit.gd")
const Region := preload("res://sim/region.gd")
const Deals := preload("res://sim/deals.gd")
const Agromax := preload("res://sim/agromax.gd")
const Contracts := preload("res://sim/contracts.gd")
const Story := preload("res://sim/story.gd")
const RegionMap := preload("res://ui/widgets/region_map.gd")
const Card := preload("res://ui/widgets/card.gd")
const DAYS := ["Pn", "Wt", "Śr", "Cz", "Pt", "So", "Nd"]

var village := ""
var vehicle := "bike"
var cargo := {}  # towar → ile (wybór gracza)
var buy := {}
var map: Control
var info: VBoxContainer
var deal_box: VBoxContainer
var deal_meter: ProgressBar
var deal_text: Label
var size_cards := {}
var size := "normal"    # wybrany wariant umowy
var trust_name: Label
var trust_meter: ProgressBar
var trust_text: Label
var agro_text: Label # etap 7.2: kto tu wygrywa – my czy AGROMAX
var trips_box: VBoxContainer
var veh_box: Container
var goods_box: VBoxContainer
var buy_box: VBoxContainer
var route_box: VBoxContainer
var load_meter: ProgressBar
var load_text: Label
var summary: Label
var send_btn: Button
var closed_note: Label
var send_head: Label
var veh_cards := {}
var rows := {}      # towar → {price, spin, sum}
var buy_rows := {}
var route_days := {}  # dzień → true
var route_keep: SpinBox
var trip_rows := []
var _quiet := false


func title() -> String:
	return "🗺️ Okolica"


func kind() -> String:
	return "region"


func wide() -> bool:
	return true


func build(b: VBoxContainer) -> void:
	if not Region.active(state, player):
		note(b, "W scenariuszach nie ma wyjazdów do sąsiednich wsi. Zagraj w swobodną grę albo piaskownicę.")
		return
	b.add_theme_constant_override("separation", 8)
	village = str(args.get("village", ""))
	if Region.village_def(data, village) == null:
		var g: Variant = Story.goal_progress(data, player)
		village = g.village if g is Dictionary and g.village != "" else data.region.order[0]
	for id in data.region.vehicles.order:
		if Region.owns(player, id) and Region.trip_of(player, id) == null:
			vehicle = id
	for d in 7:
		route_days[d] = d in [0, 3]
	closed_note = UIKit.para("🔒 Wyjazdy do sąsiednich wsi zaczynają się od %s. poziomu. Na razie możesz obejrzeć ceny." % J.str(data.region.openLevel), "NoteWarn")
	b.add_child(closed_note)
	var top := UIKit.columns(b, 420.0)
	map = RegionMap.new()
	map.custom_minimum_size = Vector2(300, 330)
	map.connect("village_picked", _pick_village)
	top.add_child(map)
	info = VBoxContainer.new()
	info.add_theme_constant_override("separation", 6)
	top.add_child(info)
	deal_box = VBoxContainer.new()
	b.add_child(deal_box)
	trips_box = VBoxContainer.new()
	trips_box.add_theme_constant_override("separation", 4)
	b.add_child(trips_box)

	var s := section("Wyślij towar", b)
	send_head = UIKit.section_heading(s)
	veh_box = UIKit.columns(s, 200.0)
	veh_box.set("h_gap", 8.0)
	veh_box.set("v_gap", 8.0)
	for id in data.region.vehicles.order:
		var vid: String = id
		var c: Button = Card.new()
		c.pressed.connect(func() -> void: _pick_vehicle(vid))
		veh_box.add_child(c)
		var def: Dictionary = data.region.vehicles[id]
		c.add_line("%s %s" % [def.icon, def.name], "Bold")
		c.add_line("do %s kg · %s min na km" % [J.str(def.capacity), J.str(def.minPerKm)], "Small", 12)
		c.set_meta("state", c.add_line("", "Note", 12))
		c.tooltip_text = def.desc
		veh_cards[id] = c
	var pack := buttons(s)
	pack.add_child(button("📦 Zapakuj najlepsze", _pack_best, "soft small", "Pakuje towary, za które w tej wsi zapłacą więcej niż u nas."))
	pack.add_child(button("Opróżnij", func() -> void:
		cargo.clear()
		buy.clear()
		_render_goods(), "ghost small"))
	goods_box = VBoxContainer.new()
	s.add_child(goods_box)
	buy_box = VBoxContainer.new()
	buy_box.add_theme_constant_override("separation", 4)
	s.add_child(buy_box)
	var foot := VBoxContainer.new()
	foot.add_theme_constant_override("separation", 5)
	UIKit.boxed(s, "Inset").add_child(foot)
	load_text = UIKit.para("", "Small")
	foot.add_child(load_text)
	load_meter = UIKit.meter(0.0, "MeterGreen", 10.0)
	foot.add_child(load_meter)
	summary = UIKit.para("", "Bold")
	foot.add_child(summary)
	send_btn = button("🚲 W drogę!", _send, "primary")
	buttons(foot).add_child(send_btn)
	route_box = section("Stały kurs", b)
	_render_info()
	_render_goods()


# ---------- wybór ----------

func _pick_village(id: String) -> void:
	if id == village:
		return
	village = id
	buy.clear()
	_render_info()
	_render_goods()
	refresh()


func _pick_vehicle(id: String) -> void:
	if Region.owns(player, id):
		vehicle = id
		_sigs.erase("route")
		refresh()
		return
	var def: Dictionary = data.region.vehicles[id]
	if not J.truthy(player.get("unlockAll")) and float(player.level) < float(def.level):
		toast("🔒 %s kupisz od poziomu %s." % [def.name, J.str(def.level)], "warn")
		return
	var again := {"village": village}
	ui.confirm("%s %s" % [def.icon, def.name], "%s Udźwignie do %s kg. Kupić za %s?" % [def.desc, J.str(def.capacity), UITexts.zl(Region.vehicle_price(data, player, id))],
		func() -> void:
			ui.dispatch({"type": "buyVehicle", "vehicle": id})
			ui.open_panel("region", again),
		"Kup", "Nie teraz", func() -> void: ui.open_panel("region", again))


# ---------- karta wsi ----------

func _render_info() -> void:
	UIKit.clear(info)
	var v: Dictionary = data.region.villages[village]
	var p: Dictionary = data.story.people[v.person]
	var h := UIKit.label("%s %s" % [v.icon, v.name], "Bold")
	h.add_theme_font_size_override("font_size", 18)
	info.add_child(h)
	info.add_child(UIKit.para(v.desc))
	info.add_child(UIKit.para("%s %s, %s" % [p.icon, p.name, p.role], "Small"))
	trust_name = UIKit.label("", "Bold")
	info.add_child(trust_name)
	trust_meter = UIKit.meter(0.0, "MeterGreen", 9.0)
	info.add_child(trust_meter)
	trust_text = UIKit.para("", "Note")
	info.add_child(trust_text)
	agro_text = UIKit.para("", "Small")
	info.add_child(agro_text)
	var likes: Array = []
	for key in v.likes:
		var name: String = data.items[key].name if data.items.has(key) else ""
		for c in data.balance.trade.categories:
			if c.id == key:
				name = "%s %s" % [c.icon, c.name]
		likes.append([float(v.likes[key]), name])
	likes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var chips := UIKit.buttons(info)
	for l in likes:
		var pct := int(round((l[0] - 1.0) * 100.0))
		chips.add_child(UIKit.chip("%s %s%d%%" % [l[1], "+" if pct > 0 else "−", absi(pct)], "ChipGood" if pct > 0 else "Chip"))
	info.add_child(UIKit.para("Tyle więcej niż na targu w Kokoszkowie (za mleko i zboże: niż w skupie).", "Note"))
	var need := UIKit.boxed(info, "ChipGold")
	need.name = "Need"
	need.add_child(UIKit.para(""))
	var known := UIKit.para("", "Small")
	known.name = "Known"
	info.add_child(known)


func _refresh_info() -> void:
	var need: Variant = state.region.villages[village].need
	var box: PanelContainer = info.get_node_or_null("Need")
	if box == null:
		return
	UIKit.set_visible(box, need is Dictionary)
	if need is Dictionary:
		var left := maxf(1.0, float(need.until) - GameTime.day_of(state.time.minute, data) + 1.0)
		UIKit.set_text(box.get_child(0), "%s Brakuje: %s! Płacą o %d%% więcej jeszcze przez %s." % [data.items[need.item].icon, str(data.items[need.item].name).to_lower(),
			int(round((float(data.region.need.factor) - 1.0) * 100.0)), UITexts.n_days(left)])
	var n: float = player.region.visits.get(village, 0.0)
	UIKit.set_text(info.get_node("Known"), "Jeszcze tu nie handlujesz." if n <= 0.0 else "Kursów: %s, sprzedane razem za %s." % [J.str(n), UITexts.zl(player.region.sold.get(village, 0.0))])


func _tier_perks(t: Dictionary) -> String:
	var out: Array = []
	if float(t.price) > 1.0:
		out.append("płacą o %d%% więcej" % roundi((float(t.price) - 1.0) * 100.0))
	if float(t.buy) < 1.0:
		out.append("zakupy tańsze o %d%%" % roundi((1.0 - float(t.buy)) * 100.0))
	if out.is_empty() and float(t.value) > 0.0:
		out.append("proponują umowy")
	return ", ".join(out)


func _refresh_trust() -> void:
	var tiers: Array = data.region.trust.tiers
	var i := Deals.tier_index(data, player, village)
	var n := Deals.trust(player, village)
	UIKit.set_text(trust_name, "%s %s · zaufanie %d" % [tiers[i].icon, tiers[i].name, floori(n)])
	UIKit.set_meter(trust_meter, n / 100.0)
	var now := _tier_perks(tiers[i])
	var txt := "Teraz: %s." % now if now != "" else "Zaufanie rośnie z każdym kursem z towarem."
	if i + 1 < tiers.size():
		txt += " Od %s: %s." % [J.str(tiers[i + 1].min), _tier_perks(tiers[i + 1])]
	UIKit.set_text(trust_text, txt)
	var A: Variant = Agromax.of(player)
	UIKit.set_visible(agro_text, A != null)
	if A != null:
		var t := Agromax.tier(data, player, village)
		var s := "🏬 %s %s: %d na 100 osób jeździ do AGROMAX-u." % [t.icon, t.name, roundi(Agromax.share(data, player, village))]
		if A.bus != null and A.bus.village == village:
			s += " 🚌 Autobus będzie tu %s." % UITexts.due_text(float(A.bus.until) - GameTime.day_of(state.time.minute, data))
		UIKit.set_text(agro_text, s)


# ---------- umowa ----------

func _days_left(day: float) -> float:
	return day - GameTime.day_of(state.time.minute, data)


## Kropka na końcu zdania, ale nie druga po skrócie („szt.”).
func _dot(text: String) -> String:
	return text if text.ends_with(".") else text + "."


func _deal_quote(item: String) -> String:
	var t: Dictionary = data.region.contract.texts[village]
	return t.get(item, t.get(str(data.items[item].trade.cat), t.other))


## Propozycja albo trwająca umowa z wybraną wsią; przebudowa tylko po zmianie.
func _refresh_deal() -> void:
	var c: Variant = Deals.contract_of(player, village)
	var o: Variant = player.region.offers.get(village)
	var g: Variant = Story.goal_progress(data, player)
	var waiting: bool = g is Dictionary and g.type == "contract" and g.village == village and c == null and o == null
	if changed("deal", [village, c, o, waiting, floorf(float(state.time.minute) / 1440.0)]):
		UIKit.clear(deal_box)
		size_cards.clear()
		deal_text = null
		if c is Dictionary:
			_render_contract(c)
		elif o is Dictionary:
			_render_offer(o)
		elif waiting:
			note(deal_box, "✍️ Propozycja umowy przyjdzie za dnia, gdy w magazynie będzie trochę towaru albo w kurniku kilka kur.")
	if c is Dictionary and deal_text != null:
		var left := Deals.left_now(c)
		var have := floorf(float(J.nz(player.inventory.get(c.item), 0.0)))
		UIKit.set_text(deal_text, "Do najbliższej dostawy brakuje: %s Termin: %s%s. W magazynie masz %s." % [_dot(UITexts.qty_text(c.item, left)), UITexts.due_text(_days_left(c.due)),
			", to ostatnia szansa" if c.late else "", J.str(have)])
	for id in size_cards:
		size_cards[id].call("set_selected", id == size)


func _deal_card(heading: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	UIKit.boxed(deal_box, "ChipGold").add_child(v)
	v.add_child(UIKit.para(heading, "Bold"))
	return v


func _render_offer(o: Dictionary) -> void:
	var v: Dictionary = data.region.villages[village]
	var p: Dictionary = data.story.people[v.person]
	var box := _deal_card("✍️ Propozycja umowy: %s %s" % [UITexts.item_icon(data, o.item), UITexts.item_name(data, o.item)])
	box.add_child(UIKit.para("%s %s: „%s”" % [p.icon, p.name, _deal_quote(o.item)]))
	box.add_child(UIKit.para("Dostaw: %s, co %s. Cena jest stała, nawet gdy we wsi stanieje.%s" % [J.str(o.times), UITexts.n_days(o.every),
		"" if J.truthy(o.story) else " Propozycja ważna %s." % ("tylko dziś" if _days_left(o.until) <= 0.0 else "jeszcze %s" % UITexts.n_days(_days_left(o.until) + 1.0))], "Small"))
	var grid := UIKit.columns(box, 190.0)
	grid.set("h_gap", 8.0)
	grid.set("v_gap", 8.0)
	for id in data.region.contract.sizes.order:
		var sid: String = id
		var s: Dictionary = data.region.contract.sizes[id]
		var t := Contracts.terms(data, player, o, id)
		var card: Button = Card.new()
		card.pressed.connect(func() -> void:
			size = sid
			refresh())
		grid.add_child(card)
		card.add_line("%s %s" % [s.icon, s.name], "Bold")
		card.add_line("%s × %s" % [J.str(o.times), UITexts.qty_text(o.item, t.qty)], "Small", 13)
		card.add_line("po %s, razem %s" % [UITexts.zl(t.price), UITexts.zl(t.total)], "Small", 12)
		card.add_line("premia na koniec %s" % UITexts.zl(t.bonus), "NoteGood", 12)
		size_cards[id] = card
	var row := buttons(box)
	row.add_child(button("✍️ Podpisz umowę", _sign, "primary"))
	if not J.truthy(o.story):
		row.add_child(button("Nie tym razem", func() -> void:
			dispatch({"type": "declineOffer", "village": village})
			refresh(), "ghost small", "Nic się nie stanie. Za jakiś czas przyjdzie nowa propozycja."))


func _sign() -> void:
	dispatch({"type": "signContract", "village": village, "size": size})
	refresh()


func _render_contract(c: Dictionary) -> void:
	var box := _deal_card("📜 Umowa: %s %s, dostawa %s z %s" % [UITexts.item_icon(data, c.item), UITexts.item_name(data, c.item), J.str(c.k + 1.0), J.str(c.times)])
	deal_meter = UIKit.meter(float(c.delivered) / (float(c.qty) * float(c.times)), "MeterGreen", 10.0)
	box.add_child(deal_meter)
	deal_text = UIKit.para("")
	box.add_child(deal_text)
	box.add_child(UIKit.para("Stała cena %s, premia na koniec %s. Możesz dowieźć więcej naraz, zaliczy się na następne dostawy. Stały kurs pakuje umowę w pierwszej kolejności." % [UITexts.zl(c.price), UITexts.zl(c.bonus)], "Note"))
	var row := buttons(box)
	row.add_child(button("📦 Zapakuj na umowę", _pack_deal, "primary small"))
	var again := {"village": village}
	row.add_child(button("Zerwij umowę", func() -> void:
		ui.confirm("📜 Zerwać umowę?", "Zaufanie wsi spadnie o %d. Za dostarczony towar pieniądze zostają u ciebie, przepada tylko premia." % absi(int(data.region.trust.broken)),
			func() -> void:
				ui.dispatch({"type": "cancelContract", "village": again.village})
				ui.open_panel("region", again),
			"Zerwij", "Zostaw", func() -> void: ui.open_panel("region", again)), "ghost small"))


## Ile towaru do najbliższej dostawy da się teraz zapakować.
func _deal_need() -> float:
	var c: Variant = Deals.contract_of(player, village)
	if c == null or not rows.has(c.item):
		return 0.0
	return minf(minf(Deals.left_now(c), floorf(float(J.nz(player.inventory.get(c.item), 0.0)))), floorf(_capacity() / Region.weight(data, c.item) + 1e-6))


## Pakuje towar na umowę: tyle, ile brakuje do najbliższej dostawy (albo ile jest i ile wejdzie). Reszta ładunku zostaje, jeśli się zmieści.
func _pack_deal() -> void:
	var c: Variant = Deals.contract_of(player, village)
	if c == null:
		return
	var n := _deal_need()
	if n <= 0.0:
		toast("Nie masz teraz tego towaru w magazynie.", "warn")
		return
	_set_cargo(c.item, n)
	if Region.load_kg(data, cargo) > _capacity() + 1e-6:
		for i in rows:
			if i != c.item:
				_set_cargo(i, 0.0)
	refresh()
	K.scroll_to(send_btn)


# ---------- pakowanie ----------

func _have() -> Array:
	return Region.goods(data).filter(func(i: String) -> bool: return float(J.nz(player.inventory.get(i), 0.0)) >= 1.0)


func _spin(value: float, on_change: Callable) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = 0
	sb.max_value = 99999
	sb.value = value
	sb.custom_minimum_size.x = 92
	sb.select_all_on_focus = true
	sb.alignment = HORIZONTAL_ALIGNMENT_CENTER
	sb.value_changed.connect(func(v: float) -> void:
		if not _quiet:
			on_change.call(v)
			refresh())
	return sb


## Wiersz towaru: nazwa i cena po lewej, ilość po prawej.
func _goods_row(parent: Control, item: String, spin: SpinBox, extra: Button) -> Dictionary:
	var r := K.card_row(parent, "Inset", 8)
	r.add_child(K.big_icon(UITexts.item_icon(data, item), 20, 28.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(col)
	var nm := UIKit.para(UITexts.item_name(data, item), "Bold")
	col.add_child(nm)
	var price := UIKit.para("", "Small")
	col.add_child(price)
	spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(spin)
	if extra != null:
		extra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(extra)
	return {"name": nm, "price": price, "spin": spin}


func _render_goods() -> void:
	UIKit.clear(goods_box)
	UIKit.clear(buy_box)
	rows.clear()
	buy_rows.clear()
	var have := _have()
	_sigs["have"] = var_to_str(have)
	for i in cargo.keys():
		if not have.has(i):
			cargo.erase(i)
	if have.is_empty():
		goods_box.add_child(UIKit.para("Magazyn jest pusty. Zbierz jajka albo plony i wróć tu z towarem.", "Note"))
	have.sort_custom(func(a: String, b: String) -> bool: return Region.price(state, data, player, village, a) / Region.weight(data, a) > Region.price(state, data, player, village, b) / Region.weight(data, b))
	var grid := UIKit.columns(goods_box, 340.0)
	grid.set("h_gap", 8.0)
	for item in have:
		var it: String = item
		var sb := _spin(float(cargo.get(it, 0.0)), func(v: float) -> void: cargo[it] = v)
		rows[it] = _goods_row(grid, it, sb, button("Ile wejdzie", func() -> void: _fill(it), "ghost small", "Dołóż tyle, ile masz i ile uniesie pojazd"))
	var v: Dictionary = data.region.villages[village]
	if v.sells.size() > 0:
		buy_box.add_child(UIKit.label("Przywieź z powrotem (płacisz przy wyjeździe)", "Bold"))
		var bg := UIKit.columns(buy_box, 340.0)
		bg.set("h_gap", 8.0)
		for item in v.sells:
			var it: String = item
			var sb := _spin(float(buy.get(it, 0.0)), func(x: float) -> void: buy[it] = x)
			buy_rows[it] = _goods_row(bg, it, sb, null)


func _capacity() -> float:
	return float(data.region.vehicles[vehicle].capacity)


## Dokłada towar do pełna.
func _fill(item: String) -> void:
	cargo[item] = 0.0
	var room := floorf((_capacity() - Region.load_kg(data, cargo)) / Region.weight(data, item) + 1e-6)
	_set_cargo(item, clampf(room, 0.0, floorf(float(player.inventory.get(item, 0.0)))))
	refresh()


func _set_cargo(item: String, n: float) -> void:
	cargo[item] = n
	_quiet = true
	(rows[item].spin as SpinBox).value = n
	_quiet = false


## Tylko towary, za które we wsi płacą więcej niż u nas – od największego zysku na kilogramie.
func _pack_best() -> void:
	var gain := {}
	for i in rows:
		gain[i] = (Region.price(state, data, player, village, i) - Trade.reference_price(state, data, player, i)) / Region.weight(data, i)
	var list: Array = rows.keys().filter(func(i: String) -> bool: return gain[i] > 0.0)
	list.sort_custom(func(x: String, y: String) -> bool: return gain[x] > gain[y])
	for i in rows:
		_set_cargo(i, 0.0)
	# najbliższa dostawa z umowy jedzie na pewno
	var deal := _deal_need()
	if deal > 0.0:
		_set_cargo(Deals.contract_of(player, village).item, deal)
	for i in list:
		var room := floorf((_capacity() - Region.load_kg(data, cargo)) / Region.weight(data, i) + 1e-6)
		_set_cargo(i, clampf(float(cargo.get(i, 0.0)) + room, 0.0, floorf(float(player.inventory.get(i, 0.0)))))
	if list.is_empty() and deal <= 0.0:
		toast("Za żaden twój towar nie zapłacą tu więcej niż u nas. Zajrzyj do innej wsi.")
	refresh()


func _send() -> void:
	for r in rows.values() + buy_rows.values():
		(r.spin as SpinBox).apply()
	var r := dispatch({"type": "sendTrip", "village": village, "vehicle": vehicle, "cargo": cargo.duplicate(), "buy": buy.duplicate()})
	if r.get("ok", false):
		cargo.clear()
		buy.clear()
		_render_goods()
		refresh()


# ---------- odświeżanie ----------

func refresh() -> void:
	if map == null or player.is_empty() or not Region.active(state, player):
		return
	var farm := player
	var open := Region.is_open(state, data, farm)
	UIKit.set_visible(closed_note, not open)
	var goal: Variant = Story.goal_progress(data, farm)
	map.call("set_state", village, goal.village if goal is Dictionary else "")
	if changed("map", [state.region.villages, farm.region.trust, farm.region.offers.keys(), farm.region.contracts.keys(), _agro_sig(farm), floorf(float(state.time.minute) / 1440.0)]):
		map.queue_redraw()
	_refresh_info()
	_refresh_trust()
	_refresh_deal()
	_refresh_trips(farm)
	for id in veh_cards:
		var c: Button = veh_cards[id]
		c.call("set_selected", id == vehicle)
		var def: Dictionary = data.region.vehicles[id]
		var t := "wolny"
		if not Region.owns(farm, id):
			t = "🔒 od poziomu %s" % J.str(def.level) if not J.truthy(farm.get("unlockAll")) and float(farm.level) < float(def.level) else "Kup za %s" % UITexts.zl(Region.vehicle_price(data, farm, id))
		elif Region.trip_of(farm, id) != null:
			t = "w drodze"
		UIKit.set_text(c.get_meta("state"), t)
	# nowy towar w magazynie (albo coś się skończyło) – lista od nowa, ale nie pod palcem piszącego gracza
	if _sigs.get("have") != var_to_str(_have()) and not _typing():
		_render_goods()
	for item in rows:
		var r: Dictionary = rows[item]
		var here := Region.price(state, data, farm, village, item)
		var ref := Trade.reference_price(state, data, farm, item)
		var pct := roundi((here / maxf(0.01, ref) - 1.0) * 100.0)
		UIKit.set_text(r.name, "%s · masz %s" % [UITexts.item_name(data, item), J.str(floorf(float(farm.inventory.get(item, 0.0))))])
		var c: Variant = Deals.contract_of(farm, village)
		UIKit.set_text(r.price, "%s · u nas %s%s" % [UITexts.zl(here), UITexts.zl(ref), " · z umowy %s" % UITexts.zl(c.price) if c != null and c.item == item else (" · 📰 promocja" if Agromax.in_promo(state, data, farm, village, item) else "")])
		(r.price as Label).add_theme_color_override("font_color", UITheme.GREEN_DARK if pct > 0 else UITheme.RED_DARK)
	for item in buy_rows:
		UIKit.set_text(buy_rows[item].price, "%s za sztukę · masz %s" % [UITexts.zl(Region.buy_price(data, farm, village, item)), J.str(floorf(float(J.nz(farm.inventory.get(item), 0.0))))])
	_refresh_summary(farm, open)
	_render_route(farm)


func _agro_sig(farm: Dictionary) -> Variant:
	var A: Variant = Agromax.of(farm)
	return null if A == null else [A.share, A.bus]


func _typing() -> bool:
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return f is LineEdit and body.is_ancestor_of(f)


func _refresh_summary(farm: Dictionary, open: bool) -> void:
	var v: Dictionary = data.region.villages[village]
	var def: Dictionary = data.region.vehicles[vehicle]
	UIKit.set_text(send_head, "Wyślij towar %s" % v.to)
	var kg := Region.load_kg(data, cargo)
	var back := Region.load_kg(data, buy)
	var cap := _capacity()
	UIKit.set_text(load_text, "Ładunek: %s z %s kg%s" % [J.str(J.round(kg * 10.0) / 10.0).replace(".", ","), J.str(cap), " · z powrotem %s kg" % J.str(J.round(back * 10.0) / 10.0).replace(".", ",") if back > 0.0 else ""])
	UIKit.set_meter(load_meter, maxf(kg, back) / cap, "MeterLow" if maxf(kg, back) > cap + 1e-6 else "MeterGreen")
	var q := Region.quote(state, data, farm, village, cargo)
	var total: float = q.total
	var cost := Region.trip_cost(data, village, vehicle)
	var shopping := 0.0
	for i in buy:
		shopping += float(buy[i]) * Region.buy_price(data, farm, village, i)
	var mins := Region.travel_minutes(data, village, vehicle) * 2.0
	var parts: Array = ["Dostaniesz ok. %s" % UITexts.zl(total)] if total > 0.0 else []
	if q.deal != null:
		parts.append("w tym umowa %s" % UITexts.zl(q.deal.value))
	if cost > 0.0:
		parts.append("przejazd %s" % UITexts.zl(cost))
	if shopping > 0.0:
		parts.append("zakupy %s" % UITexts.zl(shopping))
	parts.append("powrót o %s" % GameTime.format_clock(float(state.time.minute) + mins, data))
	UIKit.set_text(summary, " · ".join(parts))
	send_btn.text = "%s W drogę!" % def.icon
	var why := ""
	if not open:
		why = UITexts.error_text("regionClosed")
	elif not Region.owns(farm, vehicle):
		why = UITexts.error_text("noVehicle")
	elif Region.trip_of(farm, vehicle) != null:
		why = UITexts.error_text("vehicleBusy")
	elif not Region.hours_ok(state, data):
		why = UITexts.error_text("regionNight")
	elif maxf(kg, back) > cap + 1e-6:
		why = UITexts.error_text("tripTooHeavy")
	elif kg <= 0.0 and back <= 0.0:
		why = UITexts.error_text("tripEmpty")
	UIKit.set_enabled(send_btn, why == "", why)
	if why != "" and kg + back > 0.0:
		UIKit.set_text(summary, "⚠️ " + why)


# ---------- w drodze ----------

func _refresh_trips(farm: Dictionary) -> void:
	var trips: Array = farm.region.trips
	if changed("trips", trips.map(func(t: Dictionary) -> Array: return [t.id, t.arrived])):
		UIKit.clear(trips_box)
		trip_rows.clear()
		for t in trips:
			var v: Dictionary = data.region.villages[t.village]
			var r := K.card_row(trips_box, "ChipGold", 10)
			r.add_child(K.big_icon(data.region.vehicles[t.vehicle].icon, 20, 28.0))
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r.add_child(col)
			var what: Array = []
			for i in t.cargo:
				what.append("%s %s" % [data.items[i].icon, J.str(t.cargo[i])])
			var txt := "Wraca z pieniędzmi: %s." % UITexts.zl(t.total) if t.arrived and t.total > 0.0 else ("Wraca z zakupami." if t.arrived else "Jedzie %s: %s." % [v.to, ", ".join(what) if what.size() > 0 else "po zakupy"])
			col.add_child(UIKit.para(txt + " W domu o %s." % GameTime.format_clock(t.end, data), "Bold"))
			var m := UIKit.meter(0.0, "MeterBlue", 7.0)
			col.add_child(m)
			trip_rows.append([m, t.start, t.end])
	for r in trip_rows:
		(r[0] as ProgressBar).value = clampf((float(state.time.minute) - r[1]) / maxf(1.0, r[2] - r[1]), 0.0, 1.0)


# ---------- stały kurs ----------

func _render_route(farm: Dictionary) -> void:
	if not changed("route", [farm.region.routes, vehicle, farm.region.vehicles]):
		return
	UIKit.clear(route_box)
	var routes: Dictionary = farm.region.routes
	for id in routes:
		var r: Dictionary = routes[id]
		var names: Array = r.days.map(func(d: float) -> String: return DAYS[int(d)])
		var goods: Array = r.keep.keys().map(func(i: String) -> String: return str(data.items[i].name).to_lower())
		K.offer_row(route_box, "[b]%s %s[/b]: %s o %s:00\n%s" % [data.region.vehicles[id].icon, data.region.villages[r.village].name, ", ".join(names), J.str(data.region.route.hour),
			"Wozi: %s (w domu zostaje po %s)." % [", ".join(goods), J.str(J.values(r.keep)[0])] if goods.size() > 0 else "Wozi tylko dostawy z umowy."], K.act(self, "Odwołaj", {"type": "setRoute", "vehicle": id, "route": null}, "small"))
	note(route_box, "Woźnica sam zapakuje nadwyżki i pojedzie w wybrane dni. Bierze %s za kurs. Ustaw wyżej wieś, pojazd i ilości towarów, a tu dni. Jeśli masz umowę z tą wsią, najpierw pakuje dostawę z umowy, także z domowego zapasu." % UITexts.zl(data.region.route.driverFee))
	var line := UIKit.buttons(route_box)
	for d in 7:
		var day := d
		var b := button(DAYS[d], func() -> void: pass, "small")
		b.toggle_mode = true
		b.button_pressed = route_days[d]
		b.theme_type_variation = UIKit.btn_variation("primary small" if route_days[d] else "small")
		b.pressed.connect(func() -> void:
			route_days[day] = b.button_pressed
			b.theme_type_variation = UIKit.btn_variation("primary small" if b.button_pressed else "small"))
		line.add_child(b)
	var keep_row := UIKit.buttons(route_box)
	keep_row.add_child(UIKit.label("W domu zostaw po"))
	route_keep = _spin(10.0, func(_v: float) -> void: pass)
	keep_row.add_child(route_keep)
	keep_row.add_child(UIKit.label("sztuk"))
	keep_row.add_child(button("🔁 Ustaw stały kurs: %s" % data.region.vehicles[vehicle].name, _set_route, "soft small"))


func _set_route() -> void:
	route_keep.apply()
	var keep := {}
	for i in cargo:
		if float(cargo[i]) > 0.0:
			keep[i] = route_keep.value
	var days: Array = []
	for d in route_days:
		if route_days[d]:
			days.append(float(d))
	var r := dispatch({"type": "setRoute", "vehicle": vehicle, "route": {"village": village, "days": days, "keep": keep}})
	if r.get("ok", false):
		toast("🔁 Stały kurs ustawiony: %s, %s." % [data.region.vehicles[vehicle].name, data.region.villages[village].name], "good")
