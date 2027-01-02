extends UIPanel
## Okno stoiska przy drodze (src/ui/panels/stand.js, etap 5): co leży na ladzie, po ile, co można dołożyć z magazynu
## i ile już zarobiło. Przechodnie kupują sami co godzinę (8–19) – szansa rośnie z reputacją. Akcje: stockStand / unstockStand.

const Why := preload("res://ui/why.gd")
const P3 := preload("res://ui/panels/p3_common.gd")

var head_card: PanelContainer
var head: Label
var shelf: VBoxContainer
var stock: VBoxContainer
var money: VBoxContainer


func title() -> String:
	return "🧺 Stoisko przy drodze"


func kind() -> String:
	return "stand"


func object_id() -> String:
	for b in player.get("buildings", []):
		if b.type == "roadStand":
			return str(b.id)
	return ""


func width() -> float:
	return 520.0


func build(b: VBoxContainer) -> void:
	head_card = P3.card(b, "")
	head = UIKit.para("", "Note")
	head_card.add_child(head)
	shelf = P3.stack(section("🧺 Na ladzie"), 5)
	stock = P3.stack(section("➕ Dołóż z magazynu"), 5)
	money = section("💰 Utarg")


func refresh() -> void:
	var farm := player
	var st := state
	var d := data
	var S: Dictionary = d.balance.stand
	var stand: Variant = null
	for x in farm.get("buildings", []):
		if x.type == "roadStand":
			stand = x
			break
	var fst: Dictionary = farm.get("stand", {}) if farm.get("stand") is Dictionary else {}
	var items: Dictionary = fst.get("items", {}) if fst.get("items") is Dictionary else {}
	var goods: Array = Goods.market_goods(d).filter(func(it: String) -> bool: return not J.truthy(Goods.animal_good(d, it)))
	var inv: Dictionary = farm.inventory
	var inv_sig: Array = goods.map(func(i: String) -> float: return float(inv.get(i, 0.0)))
	var hour := floorf(GameTime.minute_of_day(float(st.time.minute), d) / 60.0)
	var open := hour >= float(S.hours[0]) and hour < float(S.hours[1])
	if not changed("all", [stand != null, items, inv_sig, fst.get("earned"), farm.get("reputation"), open]):
		return
	P3.wipe(shelf)
	P3.wipe(stock)
	P3.wipe(money)
	if stand == null:
		UIKit.set_text(head, "Nie masz jeszcze stoiska. Postaw je w menu Budowa 🔨 (gałąź Pasieka w Rozwoju).")
		buttons(stock).add_child(button("🔨 Postaw stoisko", func() -> void: P3.place_building(ui, "roadStand"), "primary"))
		return
	var slots := float(d.buildings.roadStand.levels[0].slots)
	var used: Array = []
	for it in items:
		if float(items[it]) > 0.0:
			used.append([it, float(items[it])])
	UIKit.set_text(head, "%s – przechodnie kupują od %s:00 do %s:00. Miejsca na ladzie: %d/%s (po %s szt.). Im lepsza reputacja, tym więcej klientów." % [
		"🟢 Otwarte" if open else "🌙 Zamknięte", J.str(S.hours[0]), J.str(S.hours[1]), used.size(), J.str(slots), J.str(S.maxPerSlot)])

	# ---- lada ----
	if used.is_empty():
		note(shelf, "Lada jest pusta – dołóż coś z magazynu niżej.")
	for u in used:
		var item: String = u[0]
		var parts := P3.upgrade_row(shelf, "good")
		(parts[0] as Control).add_child(UIKit.label(UITexts.item_label(d, item), "Bold"))
		(parts[0] as Control).add_child(UIKit.para("%s po %s" % [UITexts.qty_text(item, u[1]), UITexts.zl(Village.stand_price(st, d, farm, item))], "Note"))
		(parts[1] as Control).add_child(UIKit.action("↩️ Zdejmij", {"type": "unstockStand", "item": item}, "small"))

	# ---- dołóż ----
	var have: Array = goods.filter(func(i: String) -> bool: return float(inv.get(i, 0.0)) >= 1.0)
	var full := float(used.size()) >= slots
	if have.is_empty():
		note(stock, "Nie masz nic do wystawienia: jajka, warzywa z ogródka, owoce z sadu, miód, wosk.")
	for item in have:
		var n := floorf(float(inv.get(item, 0.0)))
		var on_shelf := float(items.get(item, 0.0))
		var room := float(S.maxPerSlot) - on_shelf
		var blocked := room <= 0.0 or (full and not on_shelf > 0.0)
		var it: String = item
		var put := func(q: float) -> void:
			dispatch({"type": "stockStand", "item": it, "qty": maxf(1.0, minf(q, minf(n, room)))})
		var parts := P3.upgrade_row(stock, "locked" if blocked else "")
		(parts[0] as Control).add_child(UIKit.label(UITexts.item_label(d, item), "Bold"))
		(parts[0] as Control).add_child(UIKit.para("w magazynie: %s · na stoisku po %s" % [UITexts.qty_text(item, n), UITexts.zl(Village.stand_price(st, d, farm, item))], "Note"))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		(parts[1] as Control).add_child(row)
		var b5 := button("+5", func() -> void: put.call(5.0), "small")
		var ball := button("+%s" % J.str(maxf(1.0, minf(n, room))), func() -> void: put.call(n), "primary small")
		var why := [Why.when(room <= 0.0, "Więcej tego towaru nie zmieści się na ladzie."), Why.when(room > 0.0 and blocked, "Cała lada jest zajęta. Zdejmij coś, żeby zrobić miejsce.")]
		UIKit.gate(b5, why)
		UIKit.gate(ball, why)
		row.add_child(b5)
		row.add_child(ball)

	# ---- utarg ----
	var earned := float(J.nz(fst.get("earned"), 0.0))
	var mc := P3.card(money, "gold")
	var h := HBoxContainer.new()
	mc.add_child(h)
	h.add_child(UIKit.para("Stoisko zarobiło razem"))
	var v := UIKit.label(UITexts.zl(earned), "Bold")
	v.add_theme_font_size_override("font_size", 17)
	h.add_child(v)
