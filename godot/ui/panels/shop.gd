extends UIPanel
## Sklep spożywczy „U Krysi” (src/ui/panels/shop.js): skup jajek (stała cena, dzienny limit), pasza („na zeszyt”),
## kury i koguty, narzędzia i ulepszenia (owoskop, wyższy płot, szczepienie, inkubator).

const Why := preload("res://ui/why.gd")
const K := preload("res://ui/panels/p1_kit.gd")
const UPGRADES := ["candler", "fenceUpgrade", "vaccination", "incubator"]

var gossip: Label
var cash: Label
var egg_info: Label
var limit_info: Label
var sell1: Button
var sell5: Button
var sell_max: Button
var special_info: Label
var special_row: HFlowContainer
var sell_premium: Button
var sell_golden: Button
var feed_info: Label
var buy1: Button
var buy5: Button
var credit_note: Label
var hen_info: Label
var buy_hen: Button
var buy_rooster: Button
var upgrade_rows: Array = []


func title() -> String:
	return "🏪 Sklep spożywczy „U Krysi”"


func width() -> float:
	return 700.0


func build(b: VBoxContainer) -> void:
	var gb := UIKit.boxed(b, "Gossip")
	gossip = UIKit.para("", "")
	gossip.add_theme_font_override("font", UITheme.font("italic"))
	gb.add_child(gossip)
	var wallet := UIKit.row(b, 6)
	wallet.alignment = BoxContainer.ALIGNMENT_CENTER
	wallet.add_child(UIKit.label("💰 Twoja gotówka:"))
	cash = UIKit.label("", "Bold")
	cash.add_theme_font_size_override("font_size", 18)
	wallet.add_child(cash)

	var cols := UIKit.columns(b, 300.0)
	var s1 := section("🥚 Skup jajek", cols)
	egg_info = UIKit.para("")
	s1.add_child(egg_info)
	limit_info = note(s1, "")
	var r1 := buttons(s1)
	sell1 = K.act(self, "Sprzedaj 1", {"type": "sell", "place": "shop", "item": "egg", "qty": 1.0})
	sell5 = K.act(self, "Sprzedaj 5", {"type": "sell", "place": "shop", "item": "egg", "qty": 5.0})
	sell_max = button("Sprzedaj ile weźmie", func() -> void:
		var f: Dictionary = player
		dispatch({"type": "sell", "place": "shop", "item": "egg", "qty": maxf(1.0, minf(float(f.inventory.egg), Market.shop_egg_room(state, data, f)))}), "primary")
	r1.add_child(sell1)
	r1.add_child(sell5)
	r1.add_child(sell_max)
	special_info = note(s1, "")
	special_row = buttons(s1)
	sell_premium = button("", func() -> void:
		var f: Dictionary = player
		var left: float = float(data.balance.shop.premiumEggDailyLimit) - float(J.nz(state.market.shop.get("premiumByFarm", {}).get(f.id), 0.0))
		dispatch({"type": "sell", "place": "shop", "item": "eggPremium", "qty": maxf(1.0, minf(float(f.inventory.get("eggPremium", 0.0)), left))}))
	sell_golden = K.act(self, "", {"type": "sell", "place": "shop", "item": "eggGolden", "qty": 1.0})
	special_row.add_child(sell_premium)
	special_row.add_child(sell_golden)

	var s2 := section("🌾 Pasza dla kur", cols)
	feed_info = UIKit.para("")
	s2.add_child(feed_info)
	var r2 := buttons(s2)
	buy1 = K.act(self, "Kup 1 worek", {"type": "buy", "item": "feed", "qty": 1.0}, "primary")
	buy5 = K.act(self, "Kup 5 worków", {"type": "buy", "item": "feed", "qty": 5.0})
	r2.add_child(buy1)
	r2.add_child(buy5)
	credit_note = note(s2, "")

	var s3 := section("🐔 Kury i koguty", cols)
	hen_info = UIKit.para("")
	s3.add_child(hen_info)
	var r3 := buttons(s3)
	buy_hen = K.act(self, "🐣 Kup kurę", {"type": "buyHen"}, "primary")
	buy_rooster = K.act(self, "🐓 Kup koguta", {"type": "buyRooster"})
	r3.add_child(buy_hen)
	r3.add_child(buy_rooster)

	var s4 := section("🧰 Narzędzia i ulepszenia", cols)
	s4.add_theme_constant_override("separation", 6)
	for item in UPGRADES:
		var r := K.card_row(s4, "Inset")
		var txt := VBoxContainer.new()
		txt.add_theme_constant_override("separation", 0)
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(txt)
		var nm := UIKit.para("", "Bold")
		txt.add_child(nm)
		var desc := UIKit.para("", "Note")
		txt.add_child(desc)
		var bt := K.act(self, "", {"type": "buyUpgrade", "item": item}, "small")
		bt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(bt)
		upgrade_rows.append({"item": item, "card": r.get_parent(), "name": nm, "desc": desc, "b": bt})
	note(b, "Stare kury („na rosół”), zbędne koguty i pisklęta sprzedasz w oknie kurnika. Kury rasowe najlepiej sprzedać kolekcjonerowi.")


func refresh() -> void:
	var farm: Dictionary = player
	var minute: float = state.time.minute
	var lines: Array = state.get("gossip", {}).get("lines", []) if state.get("gossip") != null else []
	UIKit.set_text(gossip, ("„%s” – pani Krysia" % " ".join(lines)) if lines.size() > 0 else "„Dzień dobry, sąsiedzie! Co dziś podać?” – pani Krysia")
	UIKit.set_text(cash, UITexts.zl(farm.cash))
	cash.add_theme_color_override("font_color", UITheme.RED if float(farm.cash) < 0.0 else UITheme.INK)
	var egg_price := Economy.get_price(state, data, "shop", "egg", farm.id, "sell")
	var eggs: float = farm.inventory.get("egg", 0.0)
	var room := Market.shop_egg_room(state, data, farm)
	UIKit.set_text(egg_info, "Krysia płaci %s za jajko (sama sprzedaje je po %s). Masz: %s." % [UITexts.zl(egg_price), UITexts.zl(data.balance.shop.villagerEggPrice), UITexts.n_eggs(eggs)])
	var global_left: float = float(data.balance.shop.eggDailyLimit) - float(state.market.shop.eggsBoughtToday)
	UIKit.set_text(limit_info, ("Dziś weźmie od ciebie jeszcze %s (twój limit: %s/dzień, we wsi zostało %s). Kto pierwszy, ten lepszy!" % [UITexts.n_eggs(room), J.str(Market.shop_farm_limit(data, farm)), J.str(global_left)])
		if room > 0.0 else "Krysia ma już dość jajek na dziś. Wróć jutro rano albo idź na targ.")
	limit_info.theme_type_variation = "NoteWarn" if room == 0.0 else "Note"
	for x in [[sell1, 1.0], [sell5, 5.0], [sell_max, 1.0]]:
		UIKit.gate(x[0], [Why.item(farm, "egg", x[1]), Why.when(room < x[1], "Krysia weźmie dziś jeszcze tylko %s." % UITexts.n_eggs(room) if room > 0.0 else "Krysia ma już dość jajek na dziś. Wróć jutro albo idź na targ.")])
	var n := minf(eggs, room)
	UIKit.set_text(sell_max, ("Sprzedaj %s → %s" % [J.str(n), UITexts.zl(n * egg_price)]) if room > 0.0 and eggs > 0.0 else "Sprzedaj ile weźmie")
	var prem: float = farm.inventory.get("eggPremium", 0.0)
	var gold: float = farm.inventory.get("eggGolden", 0.0)
	var prem_left: float = float(data.balance.shop.premiumEggDailyLimit) - float(J.nz(state.market.shop.get("premiumByFarm", {}).get(farm.id), 0.0))
	var p_price := Economy.get_price(state, data, "shop", "eggPremium", farm.id, "sell")
	var g_price := Economy.get_price(state, data, "shop", "eggGolden", farm.id, "sell")
	var any_special := prem > 0.0 or gold > 0.0
	UIKit.set_text(special_info, ("Jajka rasowe ✨: %s szt. po %s (dziś jeszcze %s). Złote 🌟: %s szt. po %s." % [J.str(prem), UITexts.zl(p_price), J.str(maxf(0.0, prem_left)), J.str(gold), UITexts.zl(g_price)]) if any_special else "")
	UIKit.set_visible(special_info, any_special)
	UIKit.set_visible(special_row, any_special)
	UIKit.set_visible(sell_premium, prem > 0.0)
	UIKit.gate(sell_premium, [Why.when(prem_left <= 0.0, "Krysia ma dziś dość rasowych jajek.")])
	UIKit.set_text(sell_premium, "✨ Sprzedaj rasowe (%s)" % J.str(minf(prem, maxf(0.0, prem_left))))
	UIKit.set_visible(sell_golden, gold > 0.0)
	UIKit.set_text(sell_golden, "🌟 Sprzedaj złote (%s)" % UITexts.zl(g_price))
	var feed_price := Economy.get_price(state, data, "shop", "feed", farm.id, "buy")
	UIKit.set_text(feed_info, "Worek paszy: %s (%s porcji). Masz: %s." % [UITexts.zl(feed_price), J.str(data.balance.feed.portionsPerBag), UITexts.n_bags(float(farm.inventory.get("feed", 0.0)))])
	var credit: float = data.balance.shop.creditLimit
	UIKit.gate(buy1, [Why.when(float(farm.cash) - feed_price < credit, "Krysia nie da więcej na zeszyt. Najpierw sprzedaj coś i oddaj dług.")])
	UIKit.gate(buy5, [Why.when(float(farm.cash) - feed_price * 5.0 < credit, "Tyle Krysia nie da na zeszyt.")])
	UIKit.set_text(credit_note, ("📒 Kupujesz „na zeszyt” – jesteś winien Krysi %s. Długo na minusie = ryzyko bankructwa!" % UITexts.zl(-float(farm.cash))) if float(farm.cash) < 0.0
		else "Paszę można wziąć „na zeszyt” (do %s długu)." % UITexts.zl(-credit))
	credit_note.theme_type_variation = "NoteWarn" if float(farm.cash) < 0.0 else "Note"
	var hen_price := Economy.get_price(state, data, "shop", "hen", farm.id, "buy")
	var cap := SimState.total_capacity(farm, data)
	var adults := 0
	for a in farm.animals:
		if a.get("stage") == "adult" and a.get("sex") == "hen":
			adults += 1
	var full := true
	for c in farm.coops:
		if SimState.coop_has_room(farm, c, data):
			full = false
	UIKit.set_text(hen_info, "Młoda kura nioska: %s. W kurnikach: %d/%s.%s" % [UITexts.zl(hen_price), adults, J.str(cap), " Brak miejsca – rozbuduj kurnik!" if full else ""])
	UIKit.gate(buy_hen, [Why.when(full, "W kurnikach nie ma miejsca. Rozbuduj kurnik albo sprzedaj starą kurę."), Why.cash(farm, hen_price)])
	var r_price := Economy.get_price(state, data, "shop", "rooster", farm.id, "buy")
	var r_ok := Progression.is_unlocked(data, farm, "rooster")
	UIKit.gate(buy_rooster, [Why.unlock(data, farm, "rooster"), Why.cash(farm, r_price)])
	UIKit.set_text(buy_rooster, ("🐓 Kup koguta (%s)" % UITexts.zl(r_price)) if r_ok else "🔒 Kogut %s" % Progression.unlock_hint(data, "rooster"))
	for u in upgrade_rows:
		var def: Dictionary = data.items[u.item]
		var price := Economy.get_price(state, data, "shop", u.item, farm.id, "buy")
		var unlocked := Progression.is_unlocked(data, farm, def.get("unlock"))
		var owned: bool = float(J.nz(farm.get("vaccinatedUntil"), 0.0)) > minute if u.item == "vaccination" else J.truthy(farm.upgrades.get(u.item))
		UIKit.set_text(u.name, "%s %s" % [def.get("icon", ""), def.get("name", u.item)])
		var extra := (" Ważne jeszcze %s dni." % J.str(ceilf((float(farm.vaccinatedUntil) - minute) / 1440.0))) if u.item == "vaccination" and owned else ""
		UIKit.set_text(u.desc, str(def.get("desc", "")) + extra)
		(u.card as Control).modulate.a = 1.0 if unlocked else 0.6
		UIKit.gate(u.b, ["Już to masz."] if owned else [Why.unlock(data, farm, def.get("unlock")), Why.cash(farm, price)])
		UIKit.set_text(u.b, "✔ masz" if owned else (("Kup (%s)" % UITexts.zl(price)) if unlocked else "🔒 %s" % Progression.unlock_hint(data, def.get("unlock"))))
		(u.b as Button).theme_type_variation = UIKit.btn_variation("primary small" if unlocked and not owned and float(farm.cash) >= price else "small")
