class_name Scenarios
extends RefCounted
## Scenariusze i piaskownica (etap 5) – odpowiednik src/sim/scenarios.js. Dane: src/data/scenarios.json.
## Scenariusz = zwykła gra z ustalonym startem, kodem wsi, regułami, celami i warunkami porażki.
## Stan: state.scenario { id, startDay, endDay, debt, result, stars, ... } (zwykły JSON – zapis gry).
## Postęp scenariuszy (wygrane, kłosy, odblokowania) trzyma UI osobno (localStorage) – tu tylko czyste funkcje.


static func _mpd(data: Dictionary) -> float:
	return data.balance.time.minutesPerDay


static func scenario_def(data: Dictionary, id) -> Variant:
	if id == null:
		return null
	return data.scenarios.scenarios.get(id)


## Nadpisania świata ze scenariusza (cechy działki, okolica, charakter roku) – przed położeniem cech na działce.
static func apply_scenario_world(data: Dictionary, world, def) -> Variant:
	var W: Dictionary = J.nz(def.get("world"), {})
	if J.truthy(W.get("features")):
		world.features = W.features.duplicate()
	if J.truthy(W.get("year")):
		world.year = W.year
	if J.truthy(W.get("surroundings")):
		world.surroundings = W.surroundings.duplicate()
		world.forage = {}
		for s in W.surroundings:
			for e in J.entries(data.worldgen.surroundings.defs[s].forage):
				world.forage[e[0]] = J.merged(J.nz(world.forage.get(e[0]), {}), e[1])
	return world


## Stan scenariusza po utworzeniu gospodarstw.
static func create_scenario_state(state: Dictionary, data: Dictionary, id, farm) -> Variant:
	var def: Dictionary = scenario_def(data, id)
	var start_day := GameTime.day_of(state.time.minute, data)
	var debt: Variant = null
	if J.truthy(def.get("debt")):
		var D: Dictionary = def.debt
		# raty: lista z danych (dues: [{ day, amount }] – dzień scenariusza) albo równe co everyDays
		var dues: Array = []
		if J.truthy(D.get("dues")):
			for d in D.dues:
				dues.append({"day": start_day + d.day - 1.0, "amount": d.amount})
		else:
			var i := 0.0
			while i < D.installments:
				dues.append({
					"day": start_day + D.firstDueDay - 1.0 + i * D.everyDays,
					"amount": Economy.round_money(D.total / D.installments),
				})
				i += 1.0
		debt = {"total": D.total, "left": D.total, "dues": dues, "paid": 0.0, "paidOffDay": null}
	if def.has("reputation"):
		farm.reputation = def.reputation
	return {
		"id": id, "startDay": start_day, "endDay": start_day + def.days, "debt": debt,
		"animalsLostAtStart": J.nz(farm.stats.get("animalsLost"), 0.0),
		"result": null, "stars": 0.0, "endedDay": null, "goalsDone": [],
	}


## Czy reguła scenariusza blokuje gałąź drzewka (np. „Pszczelarz z pasją”: tylko pasieka i sad).
static func scenario_forbids_branch(state: Dictionary, data: Dictionary, branch_id) -> Variant:
	var s: Variant = state.get("scenario")
	if not J.truthy(s):
		return false
	var def: Variant = scenario_def(data, s.id)
	var rules: Variant = def.get("rules") if def != null else null
	var allowed: Variant = rules.get("allowedBranches") if rules != null else null
	return J.truthy(allowed) and not J.includes(allowed, branch_id)


static func _debt_of(state: Dictionary) -> Variant:
	var s: Variant = state.get("scenario")
	return s.get("debt") if s != null else null


## Ile jeszcze trzeba zapłacić do dziś (zaległe raty).
static func debt_due(state: Dictionary, data: Dictionary) -> Variant:
	var d: Variant = _debt_of(state)
	if not J.truthy(d):
		return 0.0
	var today := GameTime.day_of(state.time.minute, data)
	var due := 0.0
	for x in d.dues:
		if x.day <= today:
			due += x.amount
	return Economy.round_money(maxf(0.0, due - d.paid))


## Najbliższa rata: { day, amount } (amount = ile brakuje do spłaty tej raty).
static func next_installment(state: Dictionary, data: Dictionary) -> Variant:
	var d: Variant = _debt_of(state)
	if not J.truthy(d) or d.left <= 0.0:
		return null
	var sum := 0.0
	for x in d.dues:
		sum += x.amount
		if sum > d.paid + 0.001:
			return {"day": x.day, "amount": Economy.round_money(sum - d.paid)}
	return null


## Spłata długu (polecenie payDebt albo automatycznie przy racie).
static func pay_debt(state: Dictionary, data: Dictionary, farm, amount) -> Variant:
	var d: Variant = _debt_of(state)
	if not J.truthy(d) or d.left <= 0.0:
		return {"error": "noDebt"}
	var pay := Economy.round_money(minf(J.num(amount), d.left))
	if not (pay > 0.0):
		return {"error": "badQty"}
	if not Economy.can_spend(data, farm, pay) or farm.cash < pay:
		return {"error": "notEnoughCash"}
	Economy.spend(farm, pay, "other")
	d.paid = Economy.round_money(d.paid + pay)
	d.left = Economy.round_money(d.total - d.paid)
	if d.left <= 0.0:
		d.paidOffDay = GameTime.day_of(state.time.minute, data)
	return {"paid": pay, "left": d.left}


## Ile gotówki gracz-bot odkłada na najbliższą ratę (pełna kwota na 8 dni przed terminem, wcześniej część).
static func debt_reserve(state: Dictionary, data: Dictionary, farm) -> Variant:
	if not J.eq(farm.ownerType, "player"):
		return 0.0
	var n: Variant = next_installment(state, data)
	if n == null:
		return 0.0
	var days: float = n.day - GameTime.day_of(state.time.minute, data)
	if days <= 8.0:
		return n.amount
	return n.amount * 0.5 if days <= 14.0 else 0.0


## Wartość celu scenariusza (cele HUD + własne typy scenariuszy).
static func scenario_goal_value(state: Dictionary, data: Dictionary, farm, goal) -> Variant:
	var s: Variant = state.get("scenario")
	match goal.type:
		"debtPaid":
			return 1.0 if J.truthy(s.get("debt")) and s.debt.left <= 0.0 else 0.0
		"reputation":
			return floorf(farm.reputation)
		"rank":
			return 1.0 if J.eq(Ranking.rank_of(state, data, farm.id), 1.0) else 0.0
		"statSum":
			var sum := 0.0
			for k in goal.stats:
				sum += J.nz(farm.stats.get(k), 0.0)
			return sum
		"survive":
			return 1.0 if GameTime.day_of(state.time.minute, data) >= s.endDay else 0.0
	return Goals.goal_value(state, data, farm, goal)


static func _animal_count(farm: Dictionary) -> float:
	return float(farm.animals.size() + J.nz(farm.get("livestock"), []).size() + J.nz(farm.get("hives"), []).size())


static func _star_met(state: Dictionary, data: Dictionary, farm: Dictionary, st: Dictionary) -> bool:
	var s: Dictionary = state.scenario
	var today := GameTime.day_of(state.time.minute, data)
	match st.type:
		"cashAtEnd":
			return farm.cash >= st.min
		"debtPaidBy":
			var debt: Variant = s.get("debt")
			return debt != null and debt.get("paidOffDay") != null and debt.paidOffDay - s.startDay + 1.0 <= st.day
		"daysLeft":
			return s.endDay - today >= st.min
		"animalsAtEnd":
			return _animal_count(farm) >= st.min
		"hivesAtEnd":
			return float(J.nz(farm.get("hives"), []).size()) >= st.min
		"statAtEnd":
			return J.nz(farm.stats.get(st.stat), 0.0) >= st.min
	return false


static func _lost(state: Dictionary, data: Dictionary, farm: Dictionary, def: Dictionary, end_of_time: bool) -> Variant:
	var s: Dictionary = state.scenario
	for l in J.nz(def.get("lose"), []):
		if J.eq(l.type, "bankrupt") and J.truthy(farm.get("bankrupt")):
			return "bankrupt"
		if J.eq(l.type, "animalLost") and J.nz(farm.stats.get("animalsLost"), 0.0) > s.animalsLostAtStart:
			return "animalLost"
		if J.eq(l.type, "negativeCash") and end_of_time and farm.cash < 0.0:
			return "negativeCash"
		if J.eq(l.type, "timeUp") and end_of_time:
			return "timeUp"
	return null


static func _finish(state: Dictionary, data: Dictionary, farm: Dictionary, def: Dictionary, result: Variant, reason: Variant, events: Array) -> void:
	var s: Dictionary = state.scenario
	s.result = result
	s["reason"] = reason
	s.endedDay = GameTime.day_of(state.time.minute, data)
	var stars: Array = J.nz(def.get("stars"), [])
	if J.eq(result, "win"):
		var met := 0.0
		for st in stars:
			if _star_met(state, data, farm, st):
				met += 1.0
		s.stars = 1.0 + met
	else:
		s.stars = 0.0
	var done: Array = []
	if J.eq(result, "win"):
		for st in stars:
			done.append(_star_met(state, data, farm, st))
	s["starsDone"] = done
	events.append({"type": "scenarioEnded", "farmId": farm.id, "scenarioId": s.id, "result": result, "reason": reason, "stars": s.stars, "title": def.name})


static func _player(state: Dictionary) -> Variant:
	for f in state.farms:
		if J.eq(f.ownerType, "player"):
			return f
	return null


## Sprawdzenie scenariusza – co minutę (raty o dueHour) i przy każdej zmianie dnia.
static func scenario_tick(state: Dictionary, data: Dictionary, events) -> Variant:
	var s: Variant = state.get("scenario")
	if not J.truthy(s) or J.truthy(s.get("result")):
		return null
	var def: Dictionary = scenario_def(data, s.id)
	var farm: Dictionary = _player(state)
	var now: float = state.time.minute
	var mod := GameTime.minute_of_day(now, data)
	var today := GameTime.day_of(now, data)
	var def_debt: Variant = def.get("debt")
	# raty: o godzinie dueHour bank pobiera zaległą kwotę z konta; jak nie ma – przegrana
	if J.truthy(s.get("debt")) and J.truthy(def_debt) and mod == def_debt.dueHour * 60.0:
		var due: float = debt_due(state, data)
		if due > 0.0:
			if farm.cash >= due:
				pay_debt(state, data, farm, due)
				events.append({"type": "debtInstallment", "farmId": farm.id, "amount": due, "left": s.debt.left})
			else:
				var missed := false
				for l in J.nz(def.get("lose"), []):
					if J.eq(l.type, "missedInstallment"):
						missed = true
						break
				if missed:
					_finish(state, data, farm, def, "lose", "missedInstallment", events)
					return null
	var rules: Variant = def.get("rules")
	# scenariusz z konkursami: festyn i święto miodu na pewno w każdym roku (rules.festivals: [{ event, season, day }])
	if mod == 6.0 * 60.0:
		var cal: Dictionary = GameTime.calendar_of(now, data)
		var festivals: Array = J.nz(rules.get("festivals"), []) if rules != null else []
		for f in festivals:
			if J.eq(f.season, cal.season.id) and J.eq(f.day, cal.dayInSeason):
				var active := false
				for a in state.events.active:
					if J.eq(a.defId, f.event):
						active = true
						break
				if not active:
					events.append_array(Events.force_event(state, data, f.event, null, []))
	# pełne sprawdzenie raz na dobę (i po racie)
	if mod != 0.0 and not (def_debt != null and mod == def_debt.dueHour * 60.0 + 1.0):
		return null
	# reguła zaufania („Z miasta na wieś”): gorsze ceny, dopóki reputacja jest niska
	var trust: Variant = rules.get("trust") if rules != null else null
	if J.truthy(trust):
		var has := false
		for m in farm.mods:
			if J.eq(m.get("source"), "trust"):
				has = true
				break
		if farm.reputation < trust.below and not has:
			for m in trust.mods:
				farm.mods.append(J.merged(m, {"source": "trust"}))
		if farm.reputation >= trust.below and has:
			var kept: Array = []
			for m in farm.mods:
				if not J.eq(m.get("source"), "trust"):
					kept.append(m)
			farm.mods = kept
	var end_of_time: bool = today >= s.endDay
	var goals_done: Array = []
	for g in def.goals:
		goals_done.append(scenario_goal_value(state, data, farm, g) >= g.target)
	s.goalsDone = goals_done
	var reason: Variant = _lost(state, data, farm, def, false)
	if J.truthy(reason):
		_finish(state, data, farm, def, "lose", reason, events)
		return null
	var all_done := true
	for x in goals_done:
		if not x:
			all_done = false
			break
	if all_done:
		_finish(state, data, farm, def, "win", null, events)
		return null
	if end_of_time:
		var r: Variant = J.nz(_lost(state, data, farm, def, true), "timeUp")
		_finish(state, data, farm, def, "lose", r, events)
	return null


## Panel F9: wygraj / przegraj scenariusz od ręki.
static func force_scenario_end(state: Dictionary, data: Dictionary, result) -> Variant:
	var s: Variant = state.get("scenario")
	if not J.truthy(s) or J.truthy(s.get("result")):
		return []
	var events: Array = []
	var farm: Dictionary = _player(state)
	_finish(state, data, farm, scenario_def(data, s.id), result, "debug" if J.eq(result, "lose") else null, events)
	return events


## Opis postępu scenariusza dla HUD: cele z wartościami, dni do końca, dług.
static func scenario_status(state: Dictionary, data: Dictionary) -> Variant:
	var s: Variant = state.get("scenario")
	if not J.truthy(s):
		return null
	var def: Dictionary = scenario_def(data, s.id)
	var farm: Variant = _player(state)
	var today := GameTime.day_of(state.time.minute, data)
	var goals: Array = []
	for g in def.goals:
		goals.append({"title": g.title, "value": minf(g.target, scenario_goal_value(state, data, farm, g)), "target": g.target})
	return {
		"id": s.id, "name": def.name, "icon": def.icon, "result": s.result, "stars": s.stars,
		"daysLeft": maxf(0.0, s.endDay - today),
		"goals": goals,
		"debt": {"left": s.debt.left, "next": next_installment(state, data)} if J.truthy(s.get("debt")) else null,
		"season": GameTime.calendar_of(state.time.minute, data).season.name,
	}


## Postęp scenariuszy (osobny zapis w UI): które są odblokowane. Pierwsze dwa od razu, kolejne po wygraniu poprzedniego.
static func unlocked_scenarios(data: Dictionary, progress = {}) -> Variant:
	var prog: Dictionary = progress if progress != null else {}
	var order: Array = data.scenarios.order
	var out: Array = []
	for i in order.size():
		var id: Variant = order[i]
		var ok: bool = J.truthy(scenario_def(data, id).get("unlocked"))
		if not ok and i > 0:
			var p: Variant = prog.get(order[i - 1])
			var stars: Variant = p.get("stars") if p != null else null
			ok = J.nz(stars, 0.0) > 0.0
		if ok:
			out.append(id)
	return out
