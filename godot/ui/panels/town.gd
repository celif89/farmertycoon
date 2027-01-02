extends UIPanel
## Miasteczko gminne (src/ui/panels/town.js): skup (kupuje każdy towar i każde zwierzę – zawsze, tabela handlu),
## zaopatrzenie (paliwo, nawóz, siano, słoma), sklep z maszynami i mechanik. Sklepy czynne 7–17, w niedzielę zamknięte.

const Why := preload("res://ui/why.gd")
const Bank := preload("res://sim/bank.gd")
const C := preload("res://ui/panels/p2_common.gd")
## Wspólna tabela handlu (targ i skup) – pisze ją autor okna targu.
const TRADE := "res://ui/panels/p1_trade.gd"

var status: Label
var skup: Control
var buy_box: VBoxContainer
var mach_box: VBoxContainer


func title() -> String:
	return "🏘️ %s" % str(J.nz(data.town.get("name"), "Miasteczko"))


func kind() -> String:
	return "town"


func wide() -> bool:
	return true


func build(b: VBoxContainer) -> void:
	b.add_theme_constant_override("separation", 6)
	var head := UIKit.boxed(b, "Inset")
	status = UIKit.para("", "Small")
	var head_row := VBoxContainer.new()
	head_row.add_theme_constant_override("separation", 5)
	head.add_child(head_row)
	head_row.add_child(status)
	if Bank.is_open(data, player): # etap 6.3
		buttons(head_row).add_child(button("🏦 Idź do banku", func() -> void: ui.open_panel("bank"), "soft small"))
	var sell_box := VBoxContainer.new()
	sell_box.add_theme_constant_override("separation", 6)
	if ResourceLoader.exists(TRADE):
		var scr: Variant = load(TRADE)
		if scr != null:
			skup = (scr as Script).call("create", self, "skup")
	if skup != null:
		sell_box.add_child(skup)
	else:
		note(sell_box, "Tabela skupu jeszcze w budowie.")
	buy_box = VBoxContainer.new()
	buy_box.add_theme_constant_override("separation", 6)
	mach_box = VBoxContainer.new()
	mach_box.add_theme_constant_override("separation", 6)
	b.add_child(UIKit.tabs([
		{"id": "sell", "label": "💰 Skup", "body": sell_box},
		{"id": "buy", "label": "🛒 Zaopatrzenie", "body": buy_box},
		{"id": "machines", "label": "🚜 Maszyny", "body": mach_box},
	], Callable(), str(args.get("tab", ""))))


func refresh() -> void:
	var st := state
	var d := data
	var farm := player
	if farm.is_empty():
		return
	if skup != null and skup.has_method("refresh"):
		skup.call("refresh")
	var open := Town.is_town_open(st, d)
	var hours: Array = d.town.openHours
	UIKit.set_text(status, "💰 Skup czynny zawsze. %s Zlewnia płaci %s/l – wóz sam zabiera mleko rano." % [
		("✅ Sklepy i mechanik otwarte do %s:00." % J.str(hours[1])) if open else ("🔒 Sklepy i mechanik zamknięte (czynne %s:00–%s:00, w niedzielę nieczynne)." % [J.str(hours[0]), J.str(hours[1])]),
		UITexts.zl(Town.dairy_price(st, d))])
	var cash := floorf(float(farm.cash))
	part("buy", buy_box, [farm.inventory, cash, open], _render_buy.bind(d, farm, open))
	part("machines", mach_box, [farm.machines, farm.inventory.get("fuel"), cash, farm.level, open, floorf(float(st.time.minute) / 60.0), farm.get("development", {}).get("owned")],
		_render_machines.bind(st, d, farm, open))


# ---------- zaopatrzenie ----------

func _render_buy(d: Dictionary, farm: Dictionary, open: bool) -> void:
	UIKit.clear(buy_box)
	note(buy_box, "Paliwo do ciągnika, nawóz, siano i słoma dla krów. Paszę dla kur kupisz też u Krysi.")
	var grid := UIKit.columns(buy_box, 330.0)
	for e in J.entries(d.town.sells):
		var item: String = e[0]
		var price := float(e[1])
		var mx := floorf(maxf(0.0, float(farm.cash)) / price)
		var right: Control
		if open:
			var val := 20.0 if item == "fuel" else (10.0 if item == "hay" else 5.0)
			right = UIKit.qty_button("Kup", mx, func(n: int) -> void: dispatch({"type": "buy", "item": item, "qty": float(n), "place": "town"}),
				{"value": val, "clamp": false, "style": "primary small"})
		else:
			right = UIKit.label("zamknięte", "Note")
		C.row_card(grid, UITexts.item_name(d, item), "%s/%s · masz %s" % [UITexts.zl(price), UITexts.unit_of(item), UITexts.qty_text(item, float(farm.inventory.get(item, 0.0)))],
			[right], [], UITexts.item_icon(d, item))


# ---------- maszyny ----------

func _render_machines(st: Dictionary, d: Dictionary, farm: Dictionary, open: bool) -> void:
	UIKit.clear(mach_box)
	var M: Dictionary = d.machines
	var tr: Variant = farm.machines.get("tractor")
	var cash := float(farm.cash)
	var s1 := section("Ciągniki", mach_box)
	for e in J.entries(M.tractors):
		var model: String = e[0]
		var def: Dictionary = e[1]
		var item := "tractor" if model == "old" else "newTractor"
		var ok := Progression.is_unlocked(d, farm, def.get("unlock"))
		var owned: bool = tr != null and tr.get("model") == model
		var price := float(def.price) - (J.round(float(M.tractors.old.price) * 0.4) if tr != null and model == "new" else 0.0)
		var bt := action("Masz" if owned else "Kup (%s)" % UITexts.zl(price), {"type": "buyMachine", "item": item}, "primary small")
		UIKit.gate(bt, [Why.when(model == "old" and tr != null, "Masz już lepszy ciągnik."), Why.unlock(d, farm, def.get("unlock")), Why.cash(farm, price), Why.when(not open, UITexts.error_text("townClosed"))] if not owned else ["Już to masz."])
		var extras: Array = []
		if not ok:
			extras.append(UIKit.lock_for(d, def.get("unlock")))
		C.row_card(s1, "🚜 " + str(def.name), "szybkość ×%s, awaryjność %s%%%s" % [J.str(def.speed), J.str(J.round(float(def.breakChance) * 1000.0) / 10.0),
			" · stary ciągnik w rozliczeniu" if model == "new" and tr != null and tr.get("model") == "old" else ""], [bt], extras)
	var s2 := section("Narzędzia i urządzenia", mach_box)
	var grid := UIKit.columns(s2, 330.0)
	for e in J.entries(M.tools):
		var id: String = e[0]
		var def: Dictionary = e[1]
		var ok := Progression.is_unlocked(d, farm, def.get("unlock"))
		var owned := Machines.has_tool(farm, id)
		var bt := action("Masz" if owned else "Kup (%s)" % UITexts.zl(def.price), {"type": "buyMachine", "item": id}, "small")
		UIKit.gate(bt, ["Już to masz."] if owned else [Why.unlock(d, farm, def.get("unlock")), Why.cash(farm, def.price), Why.when(not open, UITexts.error_text("townClosed"))])
		var extras: Array = []
		if not ok:
			extras.append(UIKit.lock_for(d, def.get("unlock")))
		C.row_card(grid, str(def.name), str(J.nz(def.get("desc"), "")), [bt], extras, "", "ChipGood" if owned else "Inset")
	var s3 := section("Mechanik", mach_box)
	if tr == null:
		note(s3, "Nie masz ciągnika.")
		return
	var broken := J.truthy(tr.get("broken"))
	var repairing := not broken and float(J.nz(tr.get("brokenUntil"), 0.0)) > float(st.time.minute)
	note(s3, "Twój %s: stan %s%%%s · paliwo %s" % [str(M.tractors[tr.model].name).to_lower(), J.str(J.round(float(tr.condition) * 100.0)),
		" · 🔧 ZEPSUTY" if broken else (" · w naprawie" if repairing else ""), UITexts.qty_text("fuel", float(farm.inventory.get("fuel", 0.0)))],
		"NoteWarn" if broken else "Note")
	s3.add_child(C.meter(float(tr.condition), "low" if float(tr.condition) < 0.4 else "clean", 9.0))
	var row := buttons(s3)
	var service := action("🔧 Przegląd (%s)" % UITexts.zl(M.service.price), {"type": "repairTractor", "mode": "service"}, "small")
	UIKit.gate(service, [Why.when(broken, "Ciągnik jest zepsuty, najpierw go napraw."), Why.when(not broken and float(tr.condition) >= float(M.service.condition), "Ciągnik jest w dobrym stanie, przegląd niepotrzebny."), Why.cash(farm, M.service.price)])
	var fast := action("⚡ Naprawa ekspresowa (%s, %s h)" % [UITexts.zl(M.repair.fast.price), J.str(M.repair.fast.hours)], {"type": "repairTractor", "mode": "fast"}, "small")
	var slow := action("🐢 Naprawa tania (%s, %s h)" % [UITexts.zl(M.repair.slow.price), J.str(M.repair.slow.hours)], {"type": "repairTractor", "mode": "slow"}, "small")
	UIKit.gate(fast, ["Ciągnik działa, nie ma czego naprawiać."] if not broken else [Why.cash(farm, M.repair.fast.price)])
	UIKit.gate(slow, ["Ciągnik działa, nie ma czego naprawiać."] if not broken else [Why.cash(farm, M.repair.slow.price)])
	row.add_child(service)
	row.add_child(fast)
	row.add_child(slow)
