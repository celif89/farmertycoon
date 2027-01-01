extends UIPanel
## Okno 🏦 Bank (etap 6.3): konto, zaufanie banku, kredyt w ratach, wcześniejsza spłata i wpłaty na cel z fabuły.
## Polecenia: openAccount, takeLoan, repayLoan, payBill (sim/bank.gd).

const K := preload("res://ui/panels/p1_kit.gd")
const Bank := preload("res://sim/bank.gd")
const Card := preload("res://ui/widgets/card.gd")

var plan := "normal"
var amount := 0.0       # wybrana kwota kredytu (0 = jeszcze nie wybrana)
var main_box: VBoxContainer
var tier_name: Label
var tier_meter: ProgressBar
var tier_text: Label
var quote: Label
var spin: SpinBox
var slider: HSlider
var limit_text: Label
var summary: Label
var take_btn: Button
var plan_cards := {}
var loan_meter: ProgressBar
var loan_text: Label
var loan_note: Label
var repay: HBoxContainer
var repay_all: Button
var bill_meter: ProgressBar
var bill_text: Label
var bill_pay: HBoxContainer
var bill_all: Button
var _quiet := false


func title() -> String:
	return "🏦 Bank"


func kind() -> String:
	return "bank"


func build(b: VBoxContainer) -> void:
	if Bank.of(player) == null:
		note(b, "W scenariuszach bank ma zamknięte okienko. Zagraj w swobodną grę albo piaskownicę.")
		return
	b.add_theme_constant_override("separation", 8)
	var p: Dictionary = data.story.people.ignacy
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	UIKit.boxed(b, "Inset").add_child(head)
	head.add_child(UIKit.para("%s %s, %s" % [p.icon, p.name, p.role], "Bold"))
	quote = UIKit.para("")
	head.add_child(quote)
	tier_name = UIKit.para("", "Bold")
	head.add_child(tier_name)
	tier_meter = UIKit.meter(0.0, "MeterGreen", 9.0)
	head.add_child(tier_meter)
	tier_text = UIKit.para("", "Note")
	head.add_child(tier_text)
	main_box = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 8)
	b.add_child(main_box)


func _percent(r: float) -> String:
	return ("%s%%" % J.str(J.round(r * 1000.0) / 10.0)).replace(".", ",")


func _rates(n: float) -> String:
	return "%s %s" % [J.str(n), UITexts.plural(n, "rata", "raty", "rat")]


func refresh() -> void:
	if main_box == null or Bank.of(player) == null:
		return
	var B: Dictionary = player.bank
	var open := Bank.is_open(data, player)
	var tiers: Array = data.bank.tiers
	var i := Bank.tier_index(data, player)
	UIKit.set_text(quote, "„%s”" % tiers[i].quote)
	UIKit.set_text(tier_name, "%s %s · zaufanie banku %d" % [tiers[i].icon, tiers[i].name, floori(B.score)])
	UIKit.set_meter(tier_meter, float(B.score) / 100.0)
	UIKit.set_text(tier_text, "Rośnie, gdy spłacasz raty w terminie. %s" % ("Od %s: większe kredyty i niższe odsetki." % J.str(tiers[i + 1].min) if i + 1 < tiers.size() else "Lepszych warunków już nie ma."))
	var bill: Variant = B.bill if B.bill is Dictionary and float(B.bill.paid) < float(B.bill.total) else null
	if changed("main", [open, B.account, B.loan != null, bill.title if bill != null else ""]):
		_render(B, bill, open)
	_refresh_bill(bill)
	_refresh_loan(B.loan)
	_refresh_offer()


func _render(B: Dictionary, bill: Variant, open: bool) -> void:
	UIKit.clear(main_box)
	plan_cards.clear()
	spin = null
	loan_text = null
	bill_text = null
	if not open:
		main_box.add_child(UIKit.para("🔒 Bank obsługuje gospodarstwa od %s. poziomu." % J.str(data.bank.openLevel), "NoteWarn"))
		return
	if bill != null:
		_render_bill(bill)
	if not J.truthy(B.account):
		var s := section("Konto", main_box)
		s.add_child(UIKit.para("Konto jest darmowe i do niczego nie zobowiązuje. Dzięki niemu możesz wziąć kredyt na kurnik, wóz albo maszynę i oddawać go po trochu."))
		buttons(s).add_child(button("✍️ Załóż konto", func() -> void:
			dispatch({"type": "openAccount"})
			refresh(), "primary"))
	elif B.loan != null:
		_render_loan()
	else:
		_render_offer()


# ---------- wspólny cel z fabuły ----------

func _pay_row(parent: Control, text: String, cmd: String, left: float) -> Array:
	var row := buttons(parent)
	var q := UIKit.qty_button(text, minf(ceilf(left), float(player.cash)), func(n: int) -> void:
		dispatch({"type": cmd, "amount": float(n)})
		refresh(), {"value": 50.0, "style": "primary small", "step": 1})
	row.add_child(q)
	var all := button("", func() -> void: pass, "soft small")
	row.add_child(all)
	return [q, all]


func _render_bill(bill: Dictionary) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	UIKit.boxed(main_box, "ChipGold").add_child(v)
	v.add_child(UIKit.para("📓 %s" % bill.title, "Bold"))
	bill_meter = UIKit.meter(0.0, "MeterGreen", 10.0)
	v.add_child(bill_meter)
	bill_text = UIKit.para("")
	v.add_child(bill_text)
	v.add_child(UIKit.para("Bez odsetek i bez terminu. Wpłacasz, ile chcesz i kiedy chcesz.", "Note"))
	var r := _pay_row(v, "Wpłać zł", "payBill", float(bill.total) - float(bill.paid))
	bill_pay = r[0]
	bill_all = r[1]
	bill_all.pressed.connect(func() -> void:
		dispatch({"type": "payBill", "amount": float(player.bank.bill.total)})
		refresh())


func _refresh_bill(bill: Variant) -> void:
	if bill == null or bill_text == null:
		return
	var left := Economy.round_money(float(bill.total) - float(bill.paid))
	UIKit.set_meter(bill_meter, float(bill.paid) / float(bill.total))
	UIKit.set_text(bill_text, "Wpłacone %s z %s." % [UITexts.zl(bill.paid), UITexts.zl(bill.total)])
	UIKit.qty_update(bill_pay, minf(ceilf(left), float(player.cash)))
	UIKit.set_text(bill_all, "Wpłać resztę: %s" % UITexts.zl(left))
	UIKit.set_enabled(bill_all, float(player.cash) >= left, UITexts.error_text("notEnoughCash"))


# ---------- trwający kredyt ----------

func _render_loan() -> void:
	var s := section("Twój kredyt", main_box)
	loan_meter = UIKit.meter(0.0, "MeterGreen", 10.0)
	s.add_child(loan_meter)
	loan_text = UIKit.para("")
	s.add_child(loan_text)
	loan_note = UIKit.para("", "Note")
	s.add_child(loan_note)
	s.add_child(UIKit.para("Możesz oddać wcześniej, za darmo. Odsetki liczą się tylko od tego, co zostało.", "Note"))
	var r := _pay_row(s, "Oddaj zł", "repayLoan", float(player.bank.loan.left))
	repay = r[0]
	repay_all = r[1]
	repay_all.pressed.connect(func() -> void:
		dispatch({"type": "repayLoan", "amount": float(player.bank.loan.left)})
		refresh())


func _refresh_loan(L: Variant) -> void:
	if L == null or loan_text == null:
		return
	var p := Bank.next_payment(L)
	var day := GameTime.day_of(state.time.minute, data)
	UIKit.set_meter(loan_meter, 1.0 - float(L.left) / maxf(1.0, float(L.amount)))
	UIKit.set_text(loan_text, "Do oddania zostało %s z %s. Najbliższa rata: %s (w tym odsetki %s), termin: %s." % [UITexts.zl(L.left), UITexts.zl(L.amount), UITexts.zl(p.sum), UITexts.zl(p.interest), UITexts.due_text(float(L.due) - day)])
	UIKit.set_text(loan_note, ("⏳ Ostatnio zabrakło pieniędzy. Jeśli w terminie znów ich nie będzie, rata przesunie się o %s z małą opłatą." % UITexts.n_days(data.bank.every)) if J.truthy(L.late)
		else "Rata pobierze się sama o %s:00. Jeśli zabraknie pieniędzy, bank najpierw poczeka %s." % [J.str(data.bank.dueHour), UITexts.n_days(data.bank.graceDays)])
	UIKit.qty_update(repay, minf(ceilf(L.left), float(player.cash)))
	UIKit.set_text(repay_all, "Oddaj wszystko: %s" % UITexts.zl(L.left))
	UIKit.set_enabled(repay_all, float(player.cash) >= float(L.left), UITexts.error_text("notEnoughCash"))


# ---------- nowy kredyt ----------

func _render_offer() -> void:
	var s := section("Weź kredyt", main_box)
	limit_text = UIKit.para("")
	s.add_child(limit_text)
	var mx := Bank.limit(state, data, player)
	var A: Dictionary = data.bank.amount
	if amount <= 0.0:
		amount = clampf(floorf(mx / 2.0 / float(A.step)) * float(A.step), float(A.min), maxf(float(A.min), mx))
	slider = HSlider.new()
	slider.custom_minimum_size = Vector2(120, 34)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin = SpinBox.new()
	spin.custom_minimum_size.x = 104
	spin.suffix = "zł"
	spin.select_all_on_focus = true
	spin.alignment = HORIZONTAL_ALIGNMENT_CENTER
	for r: Range in [slider, spin]:
		r.min_value = float(A.min)
		r.max_value = maxf(float(A.min), mx)
		r.step = float(A.step)
		r.value = amount
		r.value_changed.connect(_set_amount)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(slider)
	row.add_child(spin)
	s.add_child(row)
	s.add_child(UIKit.para("Jak szybko chcesz oddawać?", "Bold"))
	var grid := UIKit.columns(s, 126.0)
	grid.set("h_gap", 8.0)
	grid.set("v_gap", 8.0)
	for id in data.bank.plans.order:
		var pid: String = id
		var P: Dictionary = data.bank.plans[id]
		var c: Button = Card.new()
		c.pressed.connect(func() -> void:
			plan = pid
			refresh())
		grid.add_child(c)
		c.add_line("%s %s" % [P.icon, P.name], "Bold")
		c.add_line("%s, co %s" % [_rates(P.n), UITexts.n_days(data.bank.every)], "Small", 12)
		c.set_meta("first", c.add_line("", "Small", 12))
		c.set_meta("cost", c.add_line("", "Note", 12))
		plan_cards[id] = c
	summary = UIKit.para("", "Bold")
	s.add_child(summary)
	take_btn = button("✍️ Weź kredyt", _take, "primary")
	buttons(s).add_child(take_btn)
	s.add_child(UIKit.para("Raty pobierają się same o %s:00. Gdy zabraknie pieniędzy, bank poczeka %s, a potem przesunie ratę o %s z małą opłatą. Przez kredyt nie zbankrutujesz." % [
		J.str(data.bank.dueHour), UITexts.n_days(data.bank.graceDays), UITexts.n_days(data.bank.every)], "Note"))


func _set_amount(v: float) -> void:
	if _quiet:
		return
	_quiet = true
	amount = v
	slider.value = v
	spin.value = v
	_quiet = false
	refresh()


func _refresh_offer() -> void:
	if spin == null or player.bank.loan != null:
		return
	var mx := Bank.limit(state, data, player)
	UIKit.set_text(limit_text, "Bank pożyczy ci do %s. Im większe gospodarstwo i zaufanie, tym więcej. Odsetki: %s od reszty długu przy każdej racie." % [UITexts.zl(mx), _percent(Bank.rate(data, player))])
	var top := maxf(float(data.bank.amount.min), mx)
	if spin.max_value != top:
		_quiet = true
		slider.max_value = top
		spin.max_value = top
		amount = spin.value
		_quiet = false
	for id in plan_cards:
		var t := Bank.terms(data, player, amount, id)
		var c: Button = plan_cards[id]
		c.call("set_selected", id == plan)
		UIKit.set_text(c.get_meta("first"), "rata %s–%s zł" % [J.str(J.round(t.last)), J.str(J.round(t.first))])
		UIKit.set_text(c.get_meta("cost"), "odsetki %s" % UITexts.zl(t.interest))
	var s := Bank.terms(data, player, amount, plan)
	UIKit.set_text(summary, "Dostajesz %s, oddajesz %s." % [UITexts.zl(amount), UITexts.zl(s.total)])


func _take() -> void:
	spin.apply()
	dispatch({"type": "takeLoan", "amount": amount, "plan": plan})
	refresh()
