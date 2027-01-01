extends TestCase
## Etap 6.3: bank – konto, limit, raty, brak pieniędzy, wcześniejsza spłata, wspólny cel, zapis.

const P := TestUtil.P
const Bank := preload("res://sim/bank.gd")
const Region := preload("res://sim/region.gd")


func _sim(level: float = 5.0, cash: float = 1000.0, account: bool = true) -> Simulation:
	var sim := TestUtil.new_sim({"seed": 5.0})
	sim.enable_region(false)
	var farm := TestUtil.player(sim)
	TestUtil.set_level(farm, level)
	farm.cash = cash
	if account:
		check(_do(sim, {"type": "openAccount"}).ok)
	return sim


func _do(sim: Simulation, cmd: Dictionary) -> Dictionary:
	return sim.dispatch(J.merged(cmd, {"farmId": P}))


func _count(sim: Simulation, type: String) -> Array:
	var out := []
	sim.on(type, func(e, _s) -> void: out.append(e))
	return out


## Szybki upływ dni: tylko bank (bez symulowania całej wsi) – poranne przypomnienie i popołudniowa rata.
func _days(sim: Simulation, n: int) -> Array:
	var events: Array = []
	for i in n:
		var day0 := floorf(sim.state.time.minute / 1440.0) * 1440.0 + 1440.0
		for h in [6.0, 18.0]:
			sim.state.time.minute = day0 + h * 60.0
			Bank.bank_minute(sim.state, sim.data, events, h * 60.0)
	return events


func _of(events: Array, type: String) -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e.type == type)


func test_account_first() -> void:
	var low := _sim(3.0, 500.0, false)
	check_eq(_do(low, {"type": "openAccount"}).error, "bankClosed")
	var sim := _sim(5.0, 500.0, false)
	check_eq(_do(sim, {"type": "takeLoan", "amount": 100.0, "plan": "short"}).error, "noAccount")
	check(_do(sim, {"type": "openAccount"}).ok)
	check_eq(_do(sim, {"type": "openAccount"}).error, "hasAccount")
	check_eq(sim.player().bank.score, sim.data.bank.score.account)


func test_bad_amounts() -> void:
	var sim := _sim()
	for a in [0.0, -50.0, 20.0, NAN, INF, "100", null]:
		check_eq(_do(sim, {"type": "takeLoan", "amount": a, "plan": "short"}).error, "badAmount", str(a))
	check_eq(_do(sim, {"type": "takeLoan", "amount": 100.0, "plan": "wieczny"}).error, "badAmount")
	check_eq(_do(sim, {"type": "takeLoan", "amount": 99999.0, "plan": "short"}).error, "loanTooBig")
	check_eq(_do(sim, {"type": "repayLoan", "amount": 10.0}).error, "noLoan")
	check_eq(_do(sim, {"type": "payBill", "amount": 10.0}).error, "noBill")


func test_terms_match_what_is_paid() -> void:
	for plan in ["short", "normal", "long"]:
		var sim := _sim(5.0, 2000.0)
		var farm := TestUtil.player(sim)
		farm.animals.clear() # żadnych innych wydatków i przychodów
		var t := Bank.terms(sim.data, farm, 370.0, plan)
		check_near(t.total, 370.0 + t.interest, 0.001)
		check(t.first > t.last, "raty maleją")
		var earned: float = farm.stats.moneyEarned
		check(_do(sim, {"type": "takeLoan", "amount": 370.0, "plan": plan}).ok)
		check_eq(farm.stats.moneyEarned, earned, "kredyt to nie zarobek")
		check_eq(_do(sim, {"type": "takeLoan", "amount": 50.0, "plan": plan}).error, "hasLoan")
		var ev := _days(sim, int(t.n) * 5)
		var got := _of(ev, "loanPaid")
		var done := _of(ev, "loanDone")
		check_eq(got.size(), int(t.n), plan)
		check_eq(done.size(), 1)
		check(farm.bank.loan == null)
		var sum := 0.0
		for e in got:
			sum += e.sum
		check_near(sum, t.total, 0.011, "tyle, ile obiecał bank")
		check_near(got[0].sum, t.first, 0.001)
		check_near(got.back().sum, t.last, 0.001)
		check_near(farm.bank.interest, t.interest, 0.011)
		check_near(farm.stats.expense.bank, t.interest, 0.011, "odsetki w statystykach")
		check(farm.bank.score > 20.0)


func test_loan_does_not_make_rich() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var before := Ranking.farm_wealth(sim.data, farm, sim.state)
	check(_do(sim, {"type": "takeLoan", "amount": 300.0, "plan": "normal"}).ok)
	check_near(Ranking.farm_wealth(sim.data, farm, sim.state), before, 0.011, "majątek bez zmian")


func test_no_money_means_waiting_not_bankruptcy() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	check(_do(sim, {"type": "takeLoan", "amount": 200.0, "plan": "short"}).ok)
	farm.cash = 3.0
	var score: float = farm.bank.score
	var ev := _days(sim, 5)
	check_eq(ev.map(func(e: Dictionary) -> String: return e.type), ["bankOpen", "loanRemind", "loanRemind", "loanLate"], "najpierw bank czeka")
	check_eq(farm.bank.score, score, "za samo czekanie nie ma kary")
	ev = _days(sim, 2)
	check_eq(_of(ev, "loanExtended").size(), 1)
	check(farm.bank.loan.left > 200.0 and farm.bank.loan.left < 205.0, "mała opłata")
	_days(sim, 40)
	check_eq(farm.cash, 3.0, "bank nigdy nie robi debetu")
	farm.cash = 2000.0
	_days(sim, 40)
	check(farm.bank.loan == null, "wszystko spłacone, gdy pieniądze wróciły")


func test_late_payment_in_grace_is_fine() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	check(_do(sim, {"type": "takeLoan", "amount": 200.0, "plan": "short"}).ok)
	farm.cash = 3.0
	_days(sim, 5)
	farm.cash = 500.0
	check_eq(_of(_days(sim, 2), "loanPaid").size(), 1)
	check(not farm.bank.loan.late)


func test_early_repayment() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var score: float = farm.bank.score
	check(_do(sim, {"type": "takeLoan", "amount": 200.0, "plan": "long"}).ok)
	check(_do(sim, {"type": "repayLoan", "amount": 80.0}).ok)
	check_eq(farm.bank.loan.left, 120.0)
	var p := Bank.next_payment(farm.bank.loan)
	check_near(p.interest, 120.0 * farm.bank.loan.rate, 0.01, "odsetki tylko od reszty")
	farm.cash = 100.0
	check_eq(_do(sim, {"type": "repayLoan", "amount": 9999.0}).error, "notEnoughCash")
	farm.cash = 500.0
	check(_do(sim, {"type": "repayLoan", "amount": 9999.0}).ok)
	check_eq(farm.cash, 380.0, "tylko tyle, ile zostało")
	check(farm.bank.loan == null)
	check_eq(farm.bank.score, score, "kredyt oddany od ręki nie buduje zaufania za darmo")


func test_better_tier_better_terms() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var l := Bank.limit(sim.state, sim.data, farm)
	var r := Bank.rate(sim.data, farm)
	farm.bank.score = 90.0
	check(Bank.limit(sim.state, sim.data, farm) > l)
	check(Bank.rate(sim.data, farm) < r)
	farm.mods = J.nz(farm.get("mods"), []) + [{"param": "loanRate", "op": "mul", "value": 0.9}]
	check_near(Bank.rate(sim.data, farm), 0.0135, 1e-9)


func test_bill_in_parts() -> void:
	var sim := _sim(5.0, 100.0)
	var farm := TestUtil.player(sim)
	Bank.set_bill(farm, "Dług za most", 250.0)
	check(_do(sim, {"type": "payBill", "amount": 60.0}).ok)
	check_eq(_do(sim, {"type": "payBill", "amount": 60.0}).error, "notEnoughCash")
	farm.cash = 900.0
	var done := _count(sim, "billDone")
	check(_do(sim, {"type": "payBill", "amount": 900.0}).ok)
	check_eq(farm.cash, 710.0)
	check_eq(done.size(), 1)
	check_eq(_do(sim, {"type": "payBill", "amount": 1.0}).error, "noBill")


func test_save_with_loan_and_old_save() -> void:
	var sim := _sim()
	check(_do(sim, {"type": "takeLoan", "amount": 150.0, "plan": "normal"}).ok)
	var two := Simulation.from_save(sim.to_save({})).sim as Simulation
	two.enable_region(false)
	sim.advance(1440 * 6)
	two.advance(1440 * 6)
	check_eq(JSON.stringify(two.player().bank), JSON.stringify(sim.player().bank))
	check_eq(sim.player().bank.loan.k, 1.0)
	# zapis z etapu 6.2 (bez banku)
	sim.player().erase("bank")
	sim.enable_region(false)
	check_eq(sim.player().bank.account, false)


func test_opens_with_one_message() -> void:
	var sim := _sim(4.0, 50.0, false)
	check_eq(_of(_days(sim, 3), "bankOpen").size(), 1)
