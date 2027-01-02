extends UIPanel
## Okno klatek dla królików (src/ui/panels/rabbits.js, etap 5): opieka (żłób, woda, czystość, obornik króliczy),
## lista królików (samice, samce, młode, ciąża, choroby, uciekinierzy), sprzedaż (skup, targ, hodowca), zakup ras i rozbudowa.
## Króliki rozmnażają się same, gdy samiec mieszka z samicami – trzeba pilnować liczebności (ścisk = choroby).
## args: {id: id klatek (budynku), animalId: królik do pokazania (otwiera zakładkę „Króliki”)}

const Why := preload("res://ui/why.gd")
const P3 := preload("res://ui/panels/p3_common.gd")

const PLACES := [
	{"id": "town", "icon": "🏘️", "name": "Skup (miasteczko)", "note": "mięso – płaci za wagę, 7:00–17:00"},
	{"id": "market", "icon": "🧺", "name": "Targ (żywe)", "note": "dzieci kupują żywe króliki – w dni targowe"},
	{"id": "breeder", "icon": "🎩", "name": "Hodowca", "note": "tylko rasowe i rzadkie"},
]
const ROLE_ORDER := {"doe": 0, "buck": 1, "kit": 2}

var tabs: VBoxContainer
var care: VBoxContainer
var dev: Variant = null
var list: VBoxContainer
var shop: VBoxContainer
var upgrade: VBoxContainer
var place := "town"


func _bid() -> String:
	return str(args.get("id", ""))


func title() -> String:
	var b: Variant = Livestock.find_building(player, _bid())
	return "🐇 %s" % data.buildings[b.type if b != null else "hutch"].name


func kind() -> String:
	return "building:%s" % _bid()


func object_id() -> String:
	return _bid()


func width() -> float:
	return 680.0


func build(b: VBoxContainer) -> void:
	care = VBoxContainer.new()
	list = VBoxContainer.new()
	shop = VBoxContainer.new()
	upgrade = VBoxContainer.new()
	for c in [care, list, shop, upgrade]:
		(c as VBoxContainer).add_theme_constant_override("separation", 6)
	var care_tab := UIKit.columns(null, 300.0)
	care_tab.add_child(care)
	dev = P3.device_section(self, care_tab, _bid())
	tabs = UIKit.tabs([
		{"id": "care", "label": "🧺 Opieka", "body": care_tab},
		{"id": "rabbits", "label": "🐇 Króliki", "body": list},
		{"id": "buy", "label": "🛒 Zakup", "body": shop},
		{"id": "build", "label": "🔨 Rozbudowa", "body": upgrade},
	], Callable(), "rabbits" if args.get("animalId") != null else "care")
	b.add_child(tabs)


func _sell_many(ids: Array, what: String) -> void:
	if ids.is_empty():
		return
	var r := dispatch({"type": "sellRabbits", "animalIds": ids, "place": place})
	if r.get("ok", false):
		toast("💰 Sprzedano %s: %s szt. za %s." % [what, J.str(r.qty), UITexts.zl(r.total)], "good", 3000)


func refresh() -> void:
	var farm := player
	var b: Variant = Livestock.find_building(farm, _bid())
	if b == null:
		close()
		return
	if dev is Object and (dev as Object).has_method("refresh"):
		dev.call("refresh")
	var st := state
	var d := data
	var herd: Array = Rabbits.rabbits_in(farm, b.id)
	var now := float(st.time.minute)
	var town_open := Town.is_town_open(st, d)
	var market_open := Market.is_market_open(st)
	if place == "town" and not town_open:
		place = "market" if market_open else "breeder"
	var herd_sig: Array = []
	for a in herd:
		herd_sig.append([a.id, a.role, a.ageDays, a.get("pregnantDays"), float(J.nz(a.get("sickUntil"), 0.0)) > now, a.get("hungry"), a.get("escaped")])
	var dev_sig: Variant = (farm.get("development", {}) as Dictionary).get("owned") if farm.get("development") is Dictionary else null
	if not changed("all", [b, herd_sig, farm.inventory, floorf(float(farm.cash)), town_open, market_open, place, dev_sig, farm.buildings.size()]):
		return
	_build_care(st, d, farm, b, herd)
	_build_list(st, d, farm, b, herd, town_open, market_open)
	_build_shop(d, farm, b)
	_build_upgrade(d, farm, b)
	tabs.call("set_label", "rabbits", "🐇 Króliki (%d)" % herd.size())


# ---------- opieka ----------

func _build_care(_st: Dictionary, d: Dictionary, farm: Dictionary, b: Dictionary, herd: Array) -> void:
	P3.wipe(care)
	var def: Dictionary = Livestock.building_def(d, b)
	var R: Dictionary = d.rabbits
	var adults := herd.filter(func(a: Dictionary) -> bool: return a.role != "kit")
	var kits := herd.filter(func(a: Dictionary) -> bool: return a.role == "kit")
	# etap 5.1: twardy limit miejsc; „ciasno” od capacityRules.crowdShare (z ciążami w drodze)
	var free := Capacity.free_places(d, farm, b)
	var crowded := Capacity.is_nearly_full(d, farm, b)
	var bid: String = b.id
	note(care, "Królików: %d/%s (dorosłe %d, młode %d)%s%s" % [herd.size(), J.str(def.capacity), adults.size(), kits.size(),
		" – CIASNO! Króliki częściej chorują i brudzą. Sprzedaj część albo rozbuduj." if crowded else "",
		" · wybieg: część jedzenia to trawa (wiosna–jesień)" if J.truthy(def.get("run")) else ""], "NoteWarn" if crowded else "Note")

	var need := Livestock.daily_need(d, farm, b)
	var cap := Livestock.trough_capacity(d, b)
	var trough := float(b.trough)
	var water := float(b.water)
	var dirt := float(b.dirt)
	var manure := float(J.nz(b.get("manure"), 0.0))
	var wbtn := UIKit.action("💧 Nalej wody", {"type": "waterBuilding", "buildingId": bid}, "small")
	UIKit.gate(wbtn, [Why.when(water >= 0.999, "Poidło jest pełne.")])
	var cbtn := button("🧹 Posprzątaj%s" % ((" (+%d 💩)" % int(floorf(manure))) if manure >= 1.0 else ""), func() -> void:
		var r := dispatch({"type": "cleanBuilding", "buildingId": bid})
		if r.get("ok", false) and r.events.size() > 0 and float(J.nz(r.events[0].get("manure"), 0.0)) >= 1.0:
			toast("💩 Obornik króliczy: +%d – świetny nawóz do ogródka!" % int(floorf(float(r.events[0].manure))), "good"), "small")
	P3.care_row(care, "🍽️", "Żłób: %s / %s porcji (dziennie ok. %s)" % [J.str(J.round(trough * 10.0) / 10.0), J.str(cap), J.str(J.round(need * 10.0) / 10.0)],
		trough / maxf(1.0, cap), "low" if trough < need else "")
	P3.care_row(care, "💧", "Woda: %s%%" % J.str(J.round(water * 100.0)), water, "low" if water < 0.3 else "water", wbtn)
	P3.care_row(care, "🧹", "Czystość: %s%%%s" % [J.str(J.round((1.0 - dirt) * 100.0)), (" · obornik: %d" % int(floorf(manure))) if manure >= 1.0 else ""],
		1.0 - dirt, "bad" if dirt > 0.5 else "clean", cbtn)

	# nasyp do żłobu
	var fs := section("Nasyp do żłobu", care)
	var row := buttons(fs)
	var inv: Dictionary = farm.inventory
	for item in R.feeds:
		var f: Dictionary = R.feeds[item]
		var have := floorf(float(inv.get(item, 0.0)))
		if item != "hay" and have < 1.0:
			continue
		var room := maxf(0.0, cap - trough)
		var want := maxf(need * 2.0 - trough, float(f.value))
		var qty := maxf(1.0, minf(have, ceilf(minf(room, want) / float(f.value))))
		var it: String = item
		var bt := UIKit.action("%s ×%s (masz %s)" % [UITexts.item_label(d, it), J.str(qty), J.str(have)], {"type": "feedTrough", "buildingId": bid, "item": it, "qty": qty}, "small")
		UIKit.gate(bt, [Why.when(have < 1.0, "Nie masz tego w magazynie."), Why.when(room < float(f.value) * 0.5, "Żłób jest pełny.")])
		bt.tooltip_text = "1 szt. = %s porcji, jakość %s%%" % [J.str(f.value), J.str(J.round(float(f.quality) * 100.0))]
		row.add_child(bt)
	var hay_price := float(d.balance.shop.sells.hay)
	var buy_hay := UIKit.action("🛒 Siano ×5 (%s)" % UITexts.zl(hay_price * 5.0), {"type": "buy", "item": "hay", "qty": 5.0}, "small")
	UIKit.gate(buy_hay, [Why.cash(farm, hay_price * 5.0)])
	row.add_child(buy_hay)
	note(fs, "Króliki najbardziej lubią marchew, sałatę i pietruszkę z ogródka – sprzedać czy nakarmić? Siano i pasza wystarczą na dłużej.")

	# rozmnażanie
	var bs := section("Rozmnażanie", care)
	var buck := adults.any(func(a: Dictionary) -> bool: return a.role == "buck")
	var does := adults.filter(func(a: Dictionary) -> bool: return a.role == "doe")
	var pregnant := does.filter(func(a: Dictionary) -> bool: return a.get("pregnantDays") != null)
	var paired: bool = not J.eq(b.get("breeding"), false)
	var preg_names: Array = []
	for a in pregnant:
		preg_names.append("%s (%s d)" % [a.name, J.str(a.pregnantDays)])
	var preg_text := (" W ciąży: %s." % ", ".join(preg_names)) if not pregnant.is_empty() else ""
	var l0 := float(R.litter[0])
	var l1 := float(R.litter[1])
	if not buck:
		note(bs, "Brak samca – nie będzie młodych. Kup samca (zakładka Zakup)." if not does.is_empty() else "Brak samic i samca – kup parę królików.", "NoteWarn")
	else:
		var full_litter := free < l0
		var t: String
		if not paired:
			t = "🚧 Samiec oddzielony – nowych ciąż nie będzie.%s" % preg_text
		elif full_litter:
			t = "🚫 Zagroda pełna – rozród wstrzymany (wolne miejsca: %s, miot to %s–%s). Sprzedaj młode albo rozbuduj klatki.%s" % [J.str(maxf(0.0, free)), J.str(l0), J.str(l1), preg_text]
		else:
			t = "💕 Samiec mieszka z samicami – młode pojawiają się same, gdy jest miejsce na miot (ciąża ok. %s dni, w miocie %s–%s).%s" % [J.str(R.pregnancyDays), J.str(l0), J.str(l1), preg_text]
		note(bs, t, "NoteWarn" if paired and full_litter else "Note")
		var pb := UIKit.action("🚧 Oddziel samca" if paired else "💕 Połącz parę", {"type": "setBreeding", "buildingId": bid, "on": not paired}, "small" if paired else "primary small")
		pb.tooltip_text = "Samiec w osobnej przegrodzie – żadnych nowych ciąż (te w toku się dokończą)" if paired else "Samiec wraca do samic – młode, gdy jest miejsce na miot"
		buttons(bs).add_child(pb)
	note(care, "💩 Obornik króliczy w magazynie: %s – najlepszy nawóz do ogródka (Ogródek → Nawieź)." % UITexts.qty_text("rabbitManure", float(inv.get("rabbitManure", 0.0))))


# ---------- lista królików ----------

func _build_list(st: Dictionary, d: Dictionary, farm: Dictionary, b: Dictionary, herd: Array, town_open: bool, market_open: bool) -> void:
	P3.wipe(list)
	var ss := section("Sprzedaż", list)
	var prow := buttons(ss)
	var cur_note := ""
	for p in PLACES:
		var open: bool = town_open if p.id == "town" else (market_open if p.id == "market" else true)
		var pid: String = p.id
		var b2 := button("%s %s" % [p.icon, p.name], func() -> void:
			place = pid
			_sigs.erase("all")
			refresh(), "primary small" if place == pid else "small")
		UIKit.gate(b2, [Why.when(not open, UITexts.error_text("marketClosed") if pid == "market" else UITexts.error_text("townClosed"))], str(p.note))
		prow.add_child(b2)
		if pid == place:
			cur_note = p.note
	note(ss, "%s. Młode – od %s dnia życia." % [cur_note, J.str(d.rabbits.shop.kitSellAgeDays)])
	var price_of := func(a: Dictionary) -> float: return Rabbits.rabbit_sale_price(st, d, farm, a, place)
	var kit_age := float(d.rabbits.shop.kitSellAgeDays)
	var sellable := func(a: Dictionary) -> bool:
		return not J.truthy(a.get("escaped")) and not (a.role == "kit" and float(a.ageDays) < kit_age) and float(price_of.call(a)) > 0.0
	var kits := herd.filter(func(a: Dictionary) -> bool: return a.role == "kit")
	var grown := kits.filter(sellable)
	var bucks := herd.filter(func(a: Dictionary) -> bool: return a.role == "buck")
	var extra := bucks.slice(1).filter(sellable)
	var sum := func(arr: Array) -> float:
		var s := 0.0
		for a in arr:
			s += float(price_of.call(a))
		return s
	var srow := buttons(ss)
	var grown_ids: Array = grown.map(func(a: Dictionary) -> String: return a.id)
	var extra_ids: Array = extra.map(func(a: Dictionary) -> String: return a.id)
	var sk := button("Sprzedaj podrośnięte młode (%d) – %s" % [grown.size(), UITexts.zl(sum.call(grown))], func() -> void: _sell_many(grown_ids, "młode"), "primary small")
	UIKit.gate(sk, [Why.when(grown.is_empty(), "Nie ma teraz młodych do sprzedania. Można je sprzedać od %s dnia życia." % J.str(kit_age))])
	srow.add_child(sk)
	var sb := button("Zbędne samce (%d) – %s" % [extra.size(), UITexts.zl(sum.call(extra))], func() -> void: _sell_many(extra_ids, "samce"), "small")
	UIKit.gate(sb, [Why.when(extra.is_empty(), "Nie masz zbędnych samców. Jeden zawsze zostaje, żeby rodziły się młode.")])
	srow.add_child(sb)

	var others: Array = farm.buildings.filter(func(x: Dictionary) -> bool: return x.type == b.type and x.id != b.id)
	var same: Array = farm.buildings.filter(func(x: Dictionary) -> bool: return x.type == b.type)
	var sorted := herd.duplicate()
	sorted.sort_custom(func(a: Dictionary, c: Dictionary) -> bool:
		var ra: int = ROLE_ORDER.get(a.role, 3)
		var rc: int = ROLE_ORDER.get(c.role, 3)
		if ra != rc:
			return ra < rc
		return float(c.ageDays) < float(a.ageDays))
	if sorted.is_empty():
		note(list, "Pusto. Kup króliki w zakładce „Zakup”.")
		return
	var box := P3.stack(list, 5)
	var focus_id: Variant = args.get("animalId")
	for a in sorted:
		var pr: float = price_of.call(a) if sellable.call(a) else 0.0
		_rabbit_row(box, st, d, a, pr, others, same, a.id == focus_id)


func _rabbit_row(parent: Control, st: Dictionary, d: Dictionary, a: Dictionary, price: float, others: Array, same: Array, focus: bool) -> void:
	var br: Variant = Rabbits.rabbit_breed(d, a.breed)
	var sick := float(J.nz(a.get("sickUntil"), 0.0)) > float(st.time.minute)
	var escaped := J.truthy(a.get("escaped"))
	var bits: Array = [UITexts.age_text(float(a.ageDays), float(d.balance.time.daysPerSeason)), "%s kg" % J.str(J.round(Rabbits.rabbit_kg(d, a) * 10.0) / 10.0)]
	if a.get("pregnantDays") != null:
		bits.append("🤰 młode za %s d" % J.str(a.pregnantDays))
	if a.role == "kit" and float(a.ageDays) < float(d.rabbits.adultDays):
		bits.append("dorośnie za %s d" % J.str(float(d.rabbits.adultDays) - float(a.ageDays)))
	if sick:
		bits.append("🤒 chory")
	if float(J.nz(a.get("hungry"), 0.0)) > 0.0:
		bits.append("😟 głodny")
	if escaped:
		bits.append("🏃 uciekł do kapusty sąsiada!")
	var c := P3.card(parent, "focus" if focus else ("sick" if sick or escaped else ""))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	c.add_child(h)
	var col: Color = Color(br.colors.body) if br != null and br.get("colors") is Dictionary else Color("#dddddd")
	h.add_child(P3.dot(col, 18.0))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	h.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	var sex := (" ♂" if a.get("sex") == "m" else " ♀") if a.role == "kit" else ""
	var nm := UIKit.rich("[b]%s[/b] – %s%s, %s" % [UITexts.bb(a.name), UITexts.RABBIT_ROLES.get(a.role, a.role), sex, UITexts.bb(br.name if br != null else a.breed)])
	head.add_child(nm)
	var rt: Control = P3.rarity_tag(d, br.get("rarity") if br != null else null)
	if rt != null:
		head.add_child(rt)
	v.add_child(UIKit.para(" · ".join(bits), "NoteWarn" if sick or escaped else "Small"))
	var row := buttons(v)
	var aid: String = a.id
	if escaped:
		row.add_child(UIKit.action("🥬 Złap go!", {"type": "catchRabbit", "animalId": aid}, "primary small"))
	if price > 0.0:
		row.add_child(UIKit.action("💰 %s" % UITexts.zl(price), {"type": "sellRabbits", "animalIds": [aid], "place": place}, "small"))
	if sick:
		row.add_child(UIKit.action("💉 Weterynarz (%s)" % UITexts.zl(d.rabbits.vetCost), {"type": "vetLivestock", "animalId": aid}, "small"))
	for o in others:
		row.add_child(UIKit.action("➡️ klatki %d" % (same.find(o) + 1), {"type": "moveLivestock", "animalId": aid, "buildingId": o.id}, "small"))
	if row.get_child_count() == 0:
		row.visible = false


# ---------- zakup ----------

func _build_shop(d: Dictionary, farm: Dictionary, b: Dictionary) -> void:
	P3.wipe(shop)
	var S: Dictionary = d.rabbits.shop
	var full := Capacity.free_places(d, farm, b) < 1.0
	var breeder_ok := Progression.is_unlocked(d, farm, "rabbitBreeds")
	if full:
		note(shop, "Klatki są pełne – rozbuduj je albo sprzedaj część królików.", "NoteWarn")
	var box := P3.stack(shop, 5)
	for id in d.breeds.rabbits:
		var br: Dictionary = d.breeds.rabbits[id]
		var shop_price: Variant = S.buy.get(id)
		var price: float = float(shop_price) if shop_price != null else J.round(float(br.value) * float(S.breederBuyFactor) * 100.0) / 100.0
		var legendary: bool = br.rarity == "legendary"
		var ok: bool = true if shop_price != null else (breeder_ok and not legendary)
		var parts := P3.upgrade_row(box, "" if ok else "locked")
		var text: VBoxContainer = parts[0]
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		head.add_child(P3.dot(Color(br.colors.body) if br.get("colors") is Dictionary else Color("#dddddd"), 14.0))
		head.add_child(UIKit.label(br.name, "Bold"))
		var rt: Control = P3.rarity_tag(d, br.rarity)
		if rt != null:
			head.add_child(rt)
		text.add_child(head)
		var lit := float(J.nz(br.get("litter"), 0.0))
		var what := "%s kg · zdrowie %s%%%s%s" % [J.str(br.kg), J.str(J.round(float(br.health) * 100.0)),
			(" · miot %s%s" % ["+" if lit > 0.0 else "", J.str(lit)]) if lit != 0.0 else "", " · oklapnięte uszy (hit u dzieci!)" if J.truthy(br.get("lop")) else ""]
		text.add_child(UIKit.para("%s · %s" % ["U Krysi" if shop_price != null else "U hodowcy", what], "Note"))
		if legendary:
			text.add_child(UIKit.para("✨ Nie do kupienia – czasem rodzi się z rzadkich rodziców.", "Note"))
			continue
		if not ok:
			text.add_child(UIKit.lock_for(d, "rabbitBreeds"))
		var right: VBoxContainer = parts[1]
		var bid: String = b.id
		var bred: String = id
		for sx in [["f", "♀ Samica"], ["m", "♂ Samiec"]]:
			var bt := UIKit.action("%s (%s)" % [sx[1], UITexts.zl(price)], {"type": "buyRabbit", "breed": bred, "sex": sx[0], "buildingId": bid}, "primary small")
			UIKit.gate(bt, ["" if ok else Why.unlock(d, farm, "rabbitBreeds"), Why.when(full, "Klatki są pełne. Sprzedaj kilka królików albo rozbuduj."), Why.cash(farm, price)])
			right.add_child(bt)


# ---------- rozbudowa ----------

func _build_upgrade(d: Dictionary, farm: Dictionary, b: Dictionary) -> void:
	P3.wipe(upgrade)
	P3.building_upgrade(upgrade, d, farm, b)
	var lv: Array = []
	for l in d.buildings[b.type].levels:
		lv.append("%s: %s miejsc%s" % [l.name, J.str(l.capacity), ", wybieg" if J.truthy(l.get("run")) else ""])
	note(upgrade, " → ".join(lv))
	buttons(upgrade).add_child(P3.look_button(ui, b.id, 22.0, "👀 Pokaż klatki"))
