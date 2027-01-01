extends RefCounted
## Etap 6.3 (tylko Godot): bank w miasteczku – konto, kredyt w ratach i wpłaty na wspólny cel z fabuły. Dane: bank.json.
## Stan: farm.bank = { account, told, score (zaufanie banku 0–100), loan, bill, taken, repaid, interest }.
## Kredyt: { amount, left (ile kapitału zostało), part (kapitał w racie), rate, n (rat razem), k (zapłacone), ok (w terminie), due (dzień raty), late }.
## Cel: { title, total, paid } – bez odsetek i bez terminu.
##
## Zasada: bank pomaga, a nie karze. Rata pobiera się sama i nigdy nie robi debetu: gdy brakuje pieniędzy, bank czeka
## graceDays dni, potem przesuwa ratę o następny okres z małą opłatą. Kredytem nie da się zbankrutować.
##
## Polecenia: openAccount, takeLoan { amount, plan }, repayLoan { amount }, payBill { amount }.
## Zdarzenia: bankOpen, accountOpened, loanTaken, loanRemind, loanPaid, loanLate, loanExtended, loanDone, billPaid, billDone, bankTier.


static func handlers() -> Dictionary:
	return {"openAccount": cmd_open_account, "takeLoan": cmd_take_loan, "repayLoan": cmd_repay, "payBill": cmd_pay_bill}


static func _fail(error: Variant) -> Dictionary:
	return {"ok": false, "error": error}


static func ensure(farm: Dictionary) -> void:
	if not farm.get("bank") is Dictionary:
		farm["bank"] = {"account": false, "told": false, "score": 0.0, "loan": null, "bill": null, "taken": 0.0, "repaid": 0.0, "interest": 0.0}


## Bank gospodarstwa albo null (wersja wzorcowa, scenariusze, boty).
static func of(farm: Variant) -> Variant:
	var b: Variant = farm.get("bank") if farm is Dictionary else null
	return b if b is Dictionary else null


static func is_open(data: Dictionary, farm: Variant) -> bool:
	return of(farm) != null and (J.truthy(farm.get("unlockAll")) or float(farm.level) >= float(data.bank.openLevel))


# ---------- zaufanie banku ----------

static func tier_index(data: Dictionary, farm: Dictionary) -> int:
	var out := 0
	for i in data.bank.tiers.size():
		if float(farm.bank.score) + 1e-6 >= float(data.bank.tiers[i].min):
			out = i
	return out


static func tier(data: Dictionary, farm: Dictionary) -> Dictionary:
	return data.bank.tiers[tier_index(data, farm)]


static func add_score(data: Dictionary, farm: Dictionary, n: float, events: Array) -> void:
	var before := tier_index(data, farm)
	farm.bank.score = clampf(float(farm.bank.score) + n, 0.0, 100.0)
	var now := tier_index(data, farm)
	if now > before:
		events.append({"type": "bankTier", "farmId": farm.id, "tier": now, "name": data.bank.tiers[now].name})


# ---------- kredyt ----------

## Najwyższa kwota kredytu (0 = za mało, żeby bank się fatygował).
static func limit(state: Dictionary, data: Dictionary, farm: Dictionary) -> float:
	var A: Dictionary = data.bank.amount
	var v := float(A.base) + maxf(0.0, Ranking.farm_wealth(data, farm, state)) * float(tier(data, farm).share)
	v = floorf(v / float(A.step)) * float(A.step)
	return v if v >= float(A.min) else 0.0


## Odsetki od jednej raty: ułamek kwoty, która jeszcze została.
static func rate(data: Dictionary, farm: Dictionary) -> float:
	return Params.param(data, farm, "loanRate", float(tier(data, farm).rate))


## Warunki kredytu przed podpisem: { amount, n, part, rate, first, last, interest (razem), total }.
static func terms(data: Dictionary, farm: Dictionary, amount: float, plan: String) -> Dictionary:
	var n := float(data.bank.plans[plan].n)
	var r := rate(data, farm)
	var loan := {"left": amount, "part": Economy.round_money(amount / n), "rate": r}
	var first := 0.0
	var last := 0.0
	var interest := 0.0
	while loan.left > 0.0:
		var p := next_payment(loan)
		if first == 0.0:
			first = p.sum
		last = p.sum
		interest += p.interest
		loan.left = Economy.round_money(loan.left - p.part)
	interest = Economy.round_money(interest)
	return {"amount": amount, "n": n, "part": loan.part, "rate": r, "first": first, "last": last, "interest": interest, "total": Economy.round_money(amount + interest)}


## Najbliższa rata: { part, interest, sum }. Grosze z zaokrągleń idą do ostatniej raty.
static func next_payment(loan: Dictionary) -> Dictionary:
	var part := float(loan.part)
	if float(loan.left) - part < 1.0:
		part = float(loan.left)
	var interest := Economy.round_money(float(loan.left) * float(loan.rate))
	return {"part": part, "interest": interest, "sum": Economy.round_money(part + interest)}


static func _is_amount(v: Variant) -> bool:
	return J.is_number(v) and is_finite(float(v)) and float(v) > 0.0


static func cmd_open_account(_state: Dictionary, data: Dictionary, farm: Dictionary, _cmd: Dictionary) -> Dictionary:
	if not is_open(data, farm):
		return _fail("bankClosed")
	if J.truthy(farm.bank.account):
		return _fail("hasAccount")
	var events: Array = [{"type": "accountOpened", "farmId": farm.id}]
	farm.bank.account = true
	add_score(data, farm, float(data.bank.score.account), events)
	return {"ok": true, "events": events}


static func cmd_take_loan(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	if not is_open(data, farm):
		return _fail("bankClosed")
	if not J.truthy(farm.bank.account):
		return _fail("noAccount")
	if farm.bank.loan != null:
		return _fail("hasLoan")
	var plan := str(cmd.get("plan"))
	var amount: Variant = cmd.get("amount")
	if not data.bank.plans.order.has(plan) or not _is_amount(amount) or float(amount) < float(data.bank.amount.min):
		return _fail("badAmount")
	if float(amount) > limit(state, data, farm):
		return _fail("loanTooBig")
	var sum := Economy.round_money(float(amount))
	var t := terms(data, farm, sum, plan)
	farm.bank.loan = {"amount": sum, "left": sum, "part": t.part, "rate": t.rate, "n": t.n, "k": 0.0, "ok": 0.0,
		"due": GameTime.day_of(state.time.minute, data) + float(data.bank.every), "late": false}
	farm.bank.taken += 1.0
	# pożyczone pieniądze to nie zarobek – nie trafiają do przychodów w statystykach
	Economy.add_cash(farm, sum)
	return {"ok": true, "events": [{"type": "loanTaken", "farmId": farm.id, "amount": sum, "first": t.first, "due": farm.bank.loan.due}]}


## Spłata kapitału; po ostatniej złotówce kredyt znika i rośnie zaufanie (tyle, ile rat naprawdę spłacono w terminie).
static func _pay_capital(data: Dictionary, farm: Dictionary, amount: float, events: Array) -> void:
	var L: Dictionary = farm.bank.loan
	Economy.add_cash(farm, -amount)
	L.left = Economy.round_money(float(L.left) - amount)
	farm.bank.repaid = Economy.round_money(float(farm.bank.repaid) + amount)
	if float(L.left) > 0.0:
		return
	farm.bank.loan = null
	events.append({"type": "loanDone", "farmId": farm.id, "amount": L.amount})
	add_score(data, farm, float(data.bank.score.done) * minf(1.0, float(L.ok) / float(L.n)), events)


static func cmd_repay(_state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	if of(farm) == null or farm.bank.loan == null:
		return _fail("noLoan")
	if not _is_amount(cmd.get("amount")):
		return _fail("badAmount")
	var amount := Economy.round_money(minf(float(cmd.amount), float(farm.bank.loan.left)))
	if not Economy.can_spend(data, farm, amount):
		return _fail("notEnoughCash")
	var events: Array = [{"type": "loanRepaid", "farmId": farm.id, "amount": amount}]
	_pay_capital(data, farm, amount, events)
	return {"ok": true, "events": events}


# ---------- wspólny cel (fabuła) ----------

static func set_bill(farm: Dictionary, title: String, total: float) -> void:
	farm.bank.bill = {"title": title, "total": total, "paid": 0.0}


static func cmd_pay_bill(_state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	if of(farm) == null or farm.bank.bill == null or float(farm.bank.bill.paid) >= float(farm.bank.bill.total):
		return _fail("noBill")
	if not _is_amount(cmd.get("amount")):
		return _fail("badAmount")
	var B: Dictionary = farm.bank.bill
	var amount := Economy.round_money(minf(float(cmd.amount), float(B.total) - float(B.paid)))
	if not Economy.can_spend(data, farm, amount):
		return _fail("notEnoughCash")
	Economy.spend(farm, amount, "other")
	B.paid = Economy.round_money(float(B.paid) + amount)
	var events: Array = [{"type": "billPaid", "farmId": farm.id, "amount": amount, "left": Economy.round_money(float(B.total) - float(B.paid))}]
	if float(B.paid) >= float(B.total):
		events.append({"type": "billDone", "farmId": farm.id, "title": B.title})
	return {"ok": true, "events": events}


# ---------- czas ----------

## Co minutę (z rules.gd): rano przypomnienie, po południu rata.
static func bank_minute(state: Dictionary, data: Dictionary, events: Array, mod: float) -> void:
	var B: Dictionary = data.bank
	if mod != float(B.remindHour) * 60.0 and mod != float(B.dueHour) * 60.0:
		return
	var day := GameTime.day_of(state.time.minute, data)
	for farm in state.farms:
		var b: Variant = of(farm)
		if b == null or J.truthy(farm.get("bankrupt")):
			continue
		if not J.truthy(b.told) and is_open(data, farm):
			b.told = true
			events.append({"type": "bankOpen", "farmId": farm.id})
		if b.loan == null:
			continue
		var p := next_payment(b.loan)
		if mod == float(B.remindHour) * 60.0:
			if day >= float(b.loan.due) - 1.0:
				events.append({"type": "loanRemind", "farmId": farm.id, "sum": p.sum, "today": day >= float(b.loan.due), "enough": float(farm.cash) >= p.sum})
		elif day >= float(b.loan.due):
			_collect(data, farm, p, day, events)


static func _collect(data: Dictionary, farm: Dictionary, p: Dictionary, day: float, events: Array) -> void:
	var B: Dictionary = data.bank
	var L: Dictionary = farm.bank.loan
	if float(farm.cash) + 1e-9 >= p.sum:
		if p.interest > 0.0:
			Economy.spend(farm, p.interest, "bank")
			farm.bank.interest = Economy.round_money(float(farm.bank.interest) + p.interest)
		L.k += 1.0
		L.ok += 1.0
		L.late = false
		L.due = day + float(B.every)
		add_score(data, farm, float(B.score.onTime), events)
		events.append({"type": "loanPaid", "farmId": farm.id, "sum": p.sum, "left": Economy.round_money(float(L.left) - p.part), "due": L.due})
		_pay_capital(data, farm, p.part, events)
	elif not J.truthy(L.late):
		L.late = true
		L.due = day + float(B.graceDays)
		events.append({"type": "loanLate", "farmId": farm.id, "sum": p.sum, "due": L.due})
	else:
		# nadal brakuje: rata przesuwa się o cały okres, mała opłata dolicza się do kredytu
		var fee := Economy.round_money(p.sum * float(B.lateFee))
		L.late = false
		L.n += 1.0
		L.due = day + float(B.every)
		L.left = Economy.round_money(float(L.left) + fee)
		add_score(data, farm, float(B.score.extended), events)
		events.append({"type": "loanExtended", "farmId": farm.id, "fee": fee, "due": L.due})
