extends UIPanel
## Zamówienia mieszkańców (src/ui/panels/orders.js): kilka naraz, z terminem i nagrodą. Kto pierwszy przyjmie, ten realizuje.
## args: {id?: zamówienie do wyróżnienia (np. z „📌 Na dziś”)}

const Why := preload("res://ui/why.gd")
const K := preload("res://ui/panels/p1_kit.gd")
const ITEM_NAMES := {
	"egg": "jajka", "eggPremium": "jajka rasowe", "eggGolden": "złote jajka", "chick": "pisklęta", "rooster": "kogut", "hen": "kura", "oldHen": "kura na rosół",
	"rabbit": "króliki (najpierw podrośnięte młode)", "fattener": "tucznik (min. 90% docelowej wagi)",
}

var head_note: Label
var list: VBoxContainer
var _focus_card: Control


func title() -> String:
	return "📜 Zamówienia mieszkańców"


func kind() -> String:
	return "orders"


func width() -> float:
	return 500.0


func build(b: VBoxContainer) -> void:
	head_note = note(b, "")
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	b.add_child(list)


func _item_name(item: String) -> String:
	if ITEM_NAMES.has(item):
		return ITEM_NAMES[item]
	var d: Variant = data.items.get(item)
	return str(d.get("name", item)).to_lower() if d is Dictionary else item


func _have(farm: Dictionary, o: Dictionary) -> float:
	if farm.inventory.has(o.item):
		return float(farm.inventory[o.item])
	return float(Orders.animals_for_order(data, farm, o).size())


func refresh() -> void:
	var farm: Dictionary = player
	var minute: float = state.time.minute
	var max_taken: float = data.balance.orders.maxTakenPerFarm
	var mine_count := 0
	for o in state.orders.active:
		if o.get("takenBy") == farm.id:
			mine_count += 1
	UIKit.set_text(head_note, "Przyjmij zamówienie, a potem oddaj towar przed terminem. Możesz mieć naraz %s przyjęte (masz %d). Spóźnienie = mała strata reputacji. Sąsiedzi też biorą zamówienia!" % [J.str(max_taken), mine_count])
	var shown: Array = state.orders.active.filter(func(o: Dictionary) -> bool: return o.get("notFor") != farm.id)
	var sig := JSON.stringify(shown.map(func(o: Dictionary) -> Array: return [o.id, o.get("takenBy"), _have(farm, o), J.round((float(o.deadline) - minute) / 60.0)])) + str(mine_count)
	if not changed("list", sig):
		return
	UIKit.clear(list)
	_focus_card = null
	if shown.is_empty():
		list.add_child(UIKit.para("Na razie nikt nic nie zamawia. Nowe zamówienia pojawiają się rano."))
		return
	var fid: Variant = farm.id
	shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var am := 1 if a.get("takenBy") == fid else 0
		var bm := 1 if b.get("takenBy") == fid else 0
		if am != bm:
			return am > bm
		return float(a.deadline) < float(b.deadline))
	for o in shown:
		_card(farm, o, minute, mine_count, max_taken)
	if _focus_card != null:
		K.scroll_to(_focus_card)


func _card(farm: Dictionary, o: Dictionary, minute: float, mine_count: int, max_taken: float) -> void:
	var hours := maxf(0.0, J.round((float(o.deadline) - minute) / 60.0))
	var mine: bool = o.get("takenBy") == farm.id
	var other: Variant = null
	if J.truthy(o.get("takenBy")) and not mine:
		for f in state.farms:
			if f.id == o.takenBy:
				other = f
	var focus: bool = args.get("id") != null and args.get("id") == o.id
	var h := _have(farm, o)
	var variant := "ChipGold" if mine else ("ChipGood" if focus else "Inset")
	var r := K.card_row(list, variant, 10)
	var card: Control = r.get_parent()
	if other != null:
		card.modulate.a = 0.55
	if focus:
		_focus_card = card
	r.add_child(K.big_icon(str(o.get("icon", "📦")), 26, 36))
	var txt := VBoxContainer.new()
	txt.add_theme_constant_override("separation", 1)
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(txt)
	txt.add_child(UIKit.rich("[b]%s[/b] %s" % [UITexts.bb(o.get("client", "")), UITexts.bb(o.get("text", ""))]))
	var breed := ""
	if J.truthy(o.get("breed")):
		breed = " (%s)" % UITexts.breed_name(data, o.breed)
	var when := ("%s dni" % J.str(J.round(hours / 24.0))) if hours > 48.0 else "%s h" % J.str(hours)
	txt.add_child(UIKit.para("%s× %s%s · %s/szt. = %s · +%s PD · termin: %s (%s)%s" % [J.str(o.qty), _item_name(str(o.item)), breed, UITexts.zl(o.unitPrice), UITexts.zl(o.total),
		J.str(o.get("xp", 0.0)), o.get("deadlineText", ""), when, " · ⚡ pilne" if J.truthy(o.get("urgent")) else ""], "Note"))
	if other != null:
		txt.add_child(UIKit.para("Przyjął: %s" % other.owner, "Note"))
	else:
		var hv := UIKit.para("Masz: %s/%s" % [J.str(h), J.str(o.qty)], "NoteGood" if h >= float(o.qty) else "Note")
		txt.add_child(hv)
	var oid: String = str(o.id)
	if mine:
		var b := K.act(self, "✅ Oddaj (%s)" % UITexts.zl(o.total), {"type": "fulfillOrder", "orderId": oid}, "primary small")
		UIKit.gate(b, [Why.when(not Orders.can_fulfill(data, farm, o), "📦 Masz za mało towaru: %s z %s." % [J.str(h), J.str(o.qty)])])
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(b)
	elif other == null:
		var b := K.act(self, "Przyjmuję", {"type": "acceptOrder", "orderId": oid}, "small")
		UIKit.gate(b, [Why.when(float(mine_count) >= max_taken, "Możesz mieć naraz najwyżej %s przyjęte zamówienia. Najpierw oddaj któreś." % J.str(max_taken))])
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(b)
