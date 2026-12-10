extends UIPanel
## Targ we wsi (src/ui/panels/market.js): stan targu, tabela WSZYSTKICH towarów (stragan, własna cena, miniwykres 14 dni,
## duży wykres po kliknięciu, prognoza – umiejętność „Czytanie rynku”) i stragany sąsiadów.
## Ta sama tabela (p1_trade.gd) obsługuje skup w miasteczku.

const K := preload("res://ui/panels/p1_kit.gd")
const TradeKit := preload("res://ui/panels/p1_trade.gd")

var locked_box: PanelContainer
var status_box: PanelContainer
var status: Label
var status_chip: Label
var table: Control
var others: VBoxContainer


func title() -> String:
	return "🧺 Targ we wsi"


func wide() -> bool:
	return true


func width() -> float:
	return 980.0


func build(b: VBoxContainer) -> void:
	b.add_theme_constant_override("separation", 8)
	locked_box = UIKit.boxed(b, "ChipGold")
	var lr := HFlowContainer.new()
	lr.add_theme_constant_override("h_separation", 6)
	locked_box.add_child(lr)
	lr.add_child(UIKit.label("Na targu możesz handlować", "NoteWarn"))
	lr.add_child(UIKit.lock_note(Progression.unlock_hint(data, "market")))
	lr.add_child(UIKit.label("Na razie możesz tylko popatrzeć.", "NoteWarn"))
	status_box = UIKit.boxed(b, "Inset")
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 10)
	status_box.add_child(sr)
	status_chip = UIKit.label("", "Bold")
	status_chip.add_theme_font_size_override("font_size", 22)
	status_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sr.add_child(status_chip)
	status = UIKit.para("")
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sr.add_child(status)
	table = TradeKit.create(self, "market")
	b.add_child(table)
	others = section("👀 Stragany sąsiadów")
	others.add_theme_constant_override("separation", 4)


func refresh() -> void:
	var farm: Dictionary = player
	var minute: float = state.time.minute
	var unlocked := Progression.is_unlocked(data, farm, "market")
	UIKit.set_visible(locked_box, not unlocked)
	var open := Market.is_market_open(state)
	var cal := GameTime.calendar_of(minute, data)
	var md: Variant = Market.next_market_day(state, data)
	var sold := 0.0
	for it in Goods.market_goods(data):
		var m: Variant = state.market.items.get(it)
		if m != null:
			sold += float(m.get("soldToday", 0.0))
	var forecast := float(Params.param(data, farm, "marketForecast", 0.0)) >= 1.0
	var txt := ""
	if open:
		var sess: Dictionary = state.market.session
		var hol: Variant = cal.get("holiday")
		txt = "Targ czynny! %sDo %s:00. Dziś sprzedano %s szt. towarów.%s" % ["Festyn – tłumy kupujących. " if J.truthy(sess.get("festival")) else "",
			UITexts.pad2(floorf(float(sess.closeMinute) / 60.0)), J.str(sold), (" %s – jajka droższe!" % hol.name) if hol != null else ""]
	else:
		var when := "Targ zamknięty."
		if J.truthy(md):
			var md_cal := GameTime.calendar_of((float(md) - 1.0) * float(data.balance.time.minutesPerDay), data)
			when = "Targ zamknięty. Najbliższy: %s od 6:00 (środy i soboty 6:00–13:00)." % ("dziś" if float(md) == float(cal.day) else str(md_cal.weekdayName).to_lower())
		txt = "%s Ceny i trendy możesz oglądać zawsze%s." % [when, ", 🔮 prognoza – w kolumnie ceny" if forecast else ""]
	UIKit.set_text(status, txt)
	UIKit.set_text(status_chip, "🟢" if open else "🕘")
	status_box.theme_type_variation = "ChipGood" if open else "Inset"
	table.call("refresh")
	# sąsiedzi: co mają na straganach (wszystkie towary)
	var sig := ""
	for f in state.farms:
		sig += JSON.stringify(f.get("stall")) + "|"
	sig += str(J.round(Market.market_price(state, data, "egg") * 100.0))
	if not changed("others", sig):
		return
	UIKit.clear(others)
	for f in state.farms:
		if f.id == farm.id:
			continue
		var goods: Array = []
		for it in Goods.market_goods(data):
			var q := Goods.stall_qty(f, it)
			if q > 0.0:
				goods.append("%s %s po %s" % [data.items[it].get("icon", ""), J.str(q), UITexts.zl(Market.stall_ask(state, data, f, it))])
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		others.add_child(r)
		r.add_child(K.Dot.new(Color(str(f.get("color", "#c4592e"))), 14.0))
		var who := UIKit.label(str(f.owner), "Bold")
		who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(who)
		var what := " – zbankrutował" if J.truthy(f.get("bankrupt")) else ((": " + " · ".join(goods)) if Goods.stall_total(f) > 0.0 else ": pusty stragan")
		var l := UIKit.para(what, "" if Goods.stall_total(f) > 0.0 else "Note")
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(l)
