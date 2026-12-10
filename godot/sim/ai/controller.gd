class_name AiController
extends RefCounted
## Mózg gospodarstw komputerowych (i automatycznego gracza w npm run sim) – odpowiednik src/sim/ai/controller.js.
## Bot NIE zmienia stanu sam – wysyła polecenia przez ten sam dispatch co gracz (`exec`).
## Parametry strategii: src/data/ai.json → profiles.


static func profile_of(data: Dictionary, farm, override = null) -> Variant:
	var profiles: Dictionary = data.ai.profiles
	var key: Variant = override if override != null else farm.get("profile")
	var pr: Variant = profiles.get(key) if key != null else null
	return pr if pr != null else profiles.careful


## Wioskowy konkurs (festyn, dożynki…), na który gospodarstwo jeszcze się nie zgłosiło.
static func _open_contest(a: Dictionary, fid: Variant) -> bool:
	return a.has("farmId") and a.farmId == null and J.includes(a.get("choices"), "enter") and not J.includes(a.get("entrants"), fid)


## Które fazy decyzji przypadają na tę minutę doby.
static func ai_phases_at(state: Dictionary, data: Dictionary, farm, mod, profile) -> Variant:
	var phases: Array = []
	var session: Dictionary = state.market.session
	var today: float = GameTime.day_of(state.time.minute, data)
	if J.truthy(profile.get("earlyShop")) and mod == 6.0 * 60.0 + 5.0:
		phases.append("earlyShop")
	if mod == J.round(profile.dailyHour * 60.0):
		phases.append("daily")
	# dojenie rano i wieczorem (gdy są krowy)
	var livestock: Variant = farm.get("livestock")
	if (mod == 6.0 * 60.0 + 30.0 or mod == 17.0 * 60.0 + 30.0) and livestock != null and livestock.any(func(a): return J.eq(a.get("role"), "cow")):
		phases.append("milk")
	if profile.collectTimes >= 3.0 and mod == 9.0 * 60.0 + 15.0:
		phases.append("morning")
	if profile.collectTimes >= 2.0 and mod == 18.0 * 60.0:
		phases.append("evening")
	if J.truthy(session.get("open")) and J.eq(session.get("day"), today):
		if mod == session.openMinute + 2.0:
			phases.append("marketOpen")
		if mod == session.openMinute + 180.0:
			phases.append("marketCheck")
	var fid: Variant = farm.id
	if J.truthy(profile.get("contest")) and mod == 11.0 * 60.0 and state.events.active.any(func(a): return _open_contest(a, fid)):
		phases.append("contest")
	# etap 5: rój trzeba złapać w kilka godzin, resztki stoją do wieczora
	var scraps: Variant = farm.get("scraps")
	if (mod == 12.0 * 60.0 + 30.0 or mod == 16.0 * 60.0) and (J.truthy(farm.get("swarm")) or (scraps != null and J.truthy(scraps.get("buckets")))):
		phases.append("noon")
	if mod == 9.0 * 60.0 + 30.0 and state.events.active.any(func(a): return J.eq(a.get("defId"), "collector")):
		phases.append("collector")
	var a: Variant = state.land.get("auction")
	if a != null and mod == J.round(data.balance.land.auctionHour * 60.0) - 30.0 and GameTime.day_of(a.endsAt, data) == today:
		phases.append("auction")
	return phases


static func _feed_status(data: Dictionary, farm: Dictionary, season) -> Dictionary:
	var per_day := 0.0
	for a in farm.animals:
		per_day += Animals.daily_feed_need(data, farm, a, season)
	var feeders := 0.0
	for c in farm.coops:
		feeders += c.feeder
	var portions: float = farm.inventory.feed * data.balance.feed.portionsPerBag + feeders
	return {"perDay": per_day, "portions": portions, "days": portions / per_day if per_day > 0.0 else 99.0}


## Jajka zarezerwowane na przyjęte zamówienia.
static func _reserved(state: Dictionary, farm: Dictionary, item: String = "egg") -> float:
	var s := 0.0
	for o in state.orders.active:
		if J.eq(o.get("takenBy"), farm.id) and J.eq(o.get("item"), item):
			s += o.qty
	return s


static func _roll(state: Dictionary, chance: float) -> bool:
	return SimRng.random(state) < chance


static func _collect(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable) -> void:
	# etap 5.1: z obchodem jajka zbiera jedno polecenie (razem z resztą prostych czynności)
	if J.truthy(AiAutomation.can_round(data, farm, p)):
		AiAutomation.ai_round(state, data, farm, exec, p) # tylko gdy coś wymaga uwagi (np. pełne gniazda)
		return
	for c in farm.coops:
		if c.nest.size() > 0:
			exec.call({"type": "collectEggs", "farmId": farm.id, "coopId": c.id})


static func _care(state: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable) -> void:
	for c in farm.coops:
		if c.water < 0.5 and _roll(state, p.careChance):
			exec.call({"type": "refillWater", "farmId": farm.id, "coopId": c.id})
		if c.dirt > 0.6 and _roll(state, p.careChance):
			exec.call({"type": "cleanCoop", "farmId": farm.id, "coopId": c.id})


# hodowla (PRZED zbieraniem – jajka do wylęgu bierzemy prosto z gniazda)
static func _breed(data: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable, cal: Dictionary) -> void:
	var fid: Variant = farm.id
	var pedigree := J.truthy(p.get("pedigreeFocus"))
	if pedigree:
		_arrange_breeding(data, farm, exec)
	if J.truthy(p.get("breeding")):
		for c in farm.coops:
			if c.nest.size() == 0 or not J.truthy(Animals.has_rooster(farm, c.id)):
				continue
			if J.truthy(farm.upgrades.get("candler")):
				exec.call({"type": "candleEggs", "farmId": fid, "coopId": c.id})
			# hodowca nastawiony na rasy podkłada jajka nawet przy 1 wolnym miejscu (nadmiar zwykłych kur i tak sprzeda)
			if Animals.nursery_room(data, farm, c) < (1.0 if pedigree else 2.0):
				continue
			if J.truthy(farm.upgrades.get("incubator")) and farm.incubator.eggs.size() == 0:
				exec.call({"type": "setForHatching", "farmId": fid, "coopId": c.id, "target": "incubator"})
			else:
				var broods := 0.0
				for a in farm.animals:
					if J.eq(a.get("coopId"), c.id) and J.truthy(a.get("brood")):
						broods += 1.0
				if broods < 1.0 + (1.0 if pedigree else 0.0) and cal.season.id != "winter":
					exec.call({"type": "setForHatching", "farmId": fid, "coopId": c.id, "target": "broody"})


static func _available(state: Dictionary, farm: Dictionary, item: String = "egg") -> float:
	return maxf(0.0, J.nz(farm.inventory.get(item), 0.0) - _reserved(state, farm, item))


static func _shop_share_now(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, cal: Dictionary) -> float:
	if not J.truthy(Progression.is_unlocked(data, farm, "market")):
		return 1.0
	var md: Variant = Market.next_market_day(state, data)
	if md == null or md - cal.day > 3.0:
		return 1.0
	var better: bool = Market.market_price(state, data, "egg") * minf(1.0, p.marketPriceFactor) > Economy.get_price(state, data, "shop", "egg", farm.id, "sell") * 1.1
	return p.shopShareBeforeMarket if better else 1.0


static func _sell_to_shop(state: Dictionary, data: Dictionary, farm: Dictionary, exec: Callable, share: float) -> void:
	var room: float = Market.shop_egg_room(state, data, farm)
	var qty := minf(room, floorf(_available(state, farm) * share))
	if qty > 0.0:
		exec.call({"type": "sell", "farmId": farm.id, "place": "shop", "item": "egg", "qty": qty})


static func _dev_points(farm: Dictionary) -> float:
	var dev: Variant = farm.get("development")
	var pts: Variant = dev.get("points") if dev != null else null
	return pts if pts != null else 0.0


static func _len_of(v: Variant) -> float:
	return float(v.size()) if v != null else 0.0


static func run_ai_phase(state: Dictionary, data: Dictionary, farm, phase, exec, profile_override) -> Variant:
	var p: Dictionary = profile_of(data, farm, profile_override)
	var A: float = Params.difficulty_param(state, "aiAggression")
	var cal: Dictionary = GameTime.calendar_of(state.time.minute, data)
	var fid: Variant = farm.id

	if phase == "earlyShop":
		_collect(state, data, farm, p, exec)
		_sell_to_shop(state, data, farm, exec, p.shopShare * _shop_share_now(state, data, farm, p, cal))
		return null
	# obchód przed południem (gracz, który częściej zagląda do kurnika)
	if phase == "morning":
		_breed(data, farm, p, exec, cal)
		# etap 5.1: obchód jednym poleceniem (gdy odblokowany i coś wymaga uwagi) zamiast pojedynczych kliknięć
		if not J.truthy(AiAutomation.ai_round(state, data, farm, exec, p)):
			_care(state, farm, p, exec)
			_collect(state, data, farm, p, exec)
		return null
	if phase == "evening":
		if not J.truthy(AiAutomation.ai_round(state, data, farm, exec, p)):
			_collect(state, data, farm, p, exec)
			_care(state, farm, p, exec)
		_do_orders(state, data, farm, p, exec)
		return null
	if phase == "contest":
		# festyn, dożynki, święto miodu: gracz-bot zgłasza się sam (boty-sąsiedzi są zapisywani przy ogłoszeniu)
		for act in state.events.active:
			if _open_contest(act, fid):
				exec.call({"type": "eventChoice", "farmId": fid, "eventId": act.id, "choice": "enter"})
		return null
	if phase == "noon":
		AiBranches.ai_branches_noon(state, data, farm, p, exec)
		return null
	if phase == "marketOpen" or phase == "marketCheck":
		if not J.truthy(Progression.is_unlocked(data, farm, "market")) or not J.truthy(Market.is_market_open(state)):
			return null
		if phase == "marketOpen":
			AiBranches.ai_branches_sell(state, data, farm, p, exec, true)
		var P: float = Market.market_price(state, data, "egg")
		var depressed: bool = p.avoidDumpFactor > 0.0 and state.market.items.egg.factor < p.avoidDumpFactor
		if phase == "marketOpen":
			_collect(state, data, farm, p, exec)
			if depressed:
				return null
			var f: float = 1.0 - (1.0 - p.marketPriceFactor) * A if p.marketPriceFactor < 1.0 else p.marketPriceFactor
			var qty := floorf(_available(state, farm) * p.marketShare)
			if qty > 0.0:
				exec.call({"type": "marketList", "farmId": fid, "qty": qty, "price": maxf(0.05, J.round(P * f * 100.0) / 100.0)})
			return null
		# etap 5.1: odpowiedź na ceny gracza – dla każdego towaru, który bot ma na straganie
		if phase == "marketCheck":
			_follow_player_prices(state, data, farm, p, exec, A)
		if Goods.stall_qty(farm, "egg") <= 0.0:
			return null
		if depressed:
			exec.call({"type": "marketWithdraw", "farmId": fid, "item": "egg"})
			_sell_to_shop(state, data, farm, exec, 1.0)
		return null
	if phase == "collector":
		_do_collector(state, data, farm, p, exec)
		return null
	if phase == "milk":
		if not J.truthy(AiAutomation.ai_round(state, data, farm, exec, p)):
			AiFarming.ai_milking(state, data, farm, exec)
		return null
	if phase == "auction":
		_do_auction(state, data, farm, p, exec, true)
		return null

	# ---------- codzienny obchód ----------
	# etap 5: rozwój gospodarstwa – szczeble w kolejności z profilu (ai.json → development)
	var saving_for_invest: bool = J.truthy(p.get("rungsAfterInvest")) and _dev_points(farm) > 0.0 and J.truthy(AiFarming.invest_saving(state, data, farm, p))
	var rungs: Array = [] if saving_for_invest else AiBranches.rung_order(state, data, farm, p)
	for id in rungs:
		if _dev_points(farm) <= 0.0:
			break
		if J.includes(farm.development.owned, id):
			continue
		var r: Variant = Progression.rung_def(data, id)
		var r_cash: Variant = r.get("cash") if r != null else null
		if farm.cash - (r_cash if r_cash != null else 0.0) < J.nz(p.get("cashBuffer"), 0.0) + Scenarios.debt_reserve(state, data, farm):
			break # czeka na pieniądze, nie przeskakuje kolejki
		var can: Dictionary = Progression.can_buy_rung(data, farm, id)
		if J.truthy(can.get("ok")):
			exec.call({"type": "buyRung", "farmId": fid, "rungId": id})
		elif (r != null and J.truthy(r.get("requires"))) or J.eq(can.get("reason"), "rungLocked"):
			continue # warunek (np. siano) albo brak poprzedniego szczebla – dalej w kolejce
		else:
			break
	for id in p.skillPriority:
		if farm.skillPoints <= 0.0:
			break
		if J.truthy(Progression.can_learn_skill(data, farm, id).get("ok")):
			exec.call({"type": "learnSkill", "farmId": fid, "skillId": id})
	_breed(data, farm, p, exec, cal)
	if not J.truthy(AiAutomation.ai_round(state, data, farm, exec, p)):
		_care(state, farm, p, exec)
		_collect(state, data, farm, p, exec)

	# pasza
	var fs := _feed_status(data, farm, cal.season)
	var per_bag: float = data.balance.feed.portionsPerBag
	if not _roll(state, p.skipFeedChance) and fs.days < p.feedReserveDays:
		var bags := ceilf((p.feedReserveDays * fs.perDay - fs.portions) / per_bag)
		var price: float = Economy.get_price(state, data, "shop", "feed", fid, "buy")
		var affordable := floorf((farm.cash - data.balance.shop.creditLimit * 0.5) / price)
		var n := maxf(0.0, minf(bags, affordable))
		if n > 0.0:
			exec.call({"type": "buy", "farmId": fid, "item": "feed", "qty": n})
	for c in farm.coops:
		if farm.inventory.feed <= 0.0:
			break
		var need := 0.0
		for a in farm.animals:
			if J.eq(a.get("coopId"), c.id):
				need += Animals.daily_feed_need(data, farm, a, cal.season)
		if J.truthy(p.get("feedOnlyWhenEmpty")) and c.feeder >= need:
			continue
		if not J.truthy(AiAutomation.can_round(data, farm, p)) and Animals.feeder_capacity(data, farm, c) - c.feeder >= per_bag:
			var cmd := {"type": "fillFeeder", "farmId": fid, "coopId": c.id}
			if J.truthy(p.get("feedOnlyWhenEmpty")):
				cmd["bags"] = 1.0
			exec.call(cmd)

	_do_orders(state, data, farm, p, exec)
	_sell_to_shop(state, data, farm, exec, _shop_share_now(state, data, farm, p, cal))
	for cls in ["eggPremium", "eggGolden"]:
		var q := floorf(_available(state, farm, cls) * (0.5 if J.truthy(p.get("pedigreeFocus")) else 1.0))
		if q > 0.0 and cls == "eggGolden":
			exec.call({"type": "sell", "farmId": fid, "place": "shop", "item": cls, "qty": q})
		elif q > 0.0:
			exec.call({"type": "sell", "farmId": fid, "place": "shop", "item": cls, "qty": q})

	# stare kury, zbędne koguty, nadmiar piskląt
	for a in farm.animals.duplicate():
		if J.truthy(p.get("sellOld")) and J.eq(a.get("sex"), "hen") and J.truthy(Animals.is_old(data, a)) and Animals.age_lay_factor(data, a) < 0.5 and not J.truthy(a.get("brood")) and not J.eq(a.get("activity"), "roof") and Breeds.rarity_rank(data, a.breed) == 0.0:
			exec.call({"type": "sellAnimal", "farmId": fid, "animalId": a.id})
	# przepełniony kurnik: sprzedajemy najmniej cenne kury (zwykłe, najstarsze)
	for c in farm.coops:
		var over: float = SimState.coop_occupancy(farm, c.id) - SimState.coop_level_def(data, c).capacity
		var cheap: Array = farm.animals.filter(func(a): return J.eq(a.get("coopId"), c.id) and J.eq(a.get("sex"), "hen") and J.eq(a.get("stage"), "adult") and not J.truthy(a.get("brood")) and not J.eq(a.get("activity"), "roof"))
		J.sort(cheap, func(x, y):
			var d: float = Breeds.rarity_rank(data, x.breed) - Breeds.rarity_rank(data, y.breed)
			return d if J.truthy(d) else y.ageDays - x.ageDays)
		for a in cheap:
			var o := over
			over -= 1.0
			if o <= 0.0:
				break
			exec.call({"type": "sellAnimal", "farmId": fid, "animalId": a.id})
	for c in farm.coops:
		var roosters: Array = SimState.roosters_in(farm, c.id)
		J.sort(roosters, func(x, y): return Breeds.rarity_rank(data, y.breed) - Breeds.rarity_rank(data, x.breed))
		var keep := 1 if J.truthy(p.get("rooster")) or J.truthy(p.get("breeding")) else 0
		for r in roosters.slice(keep):
			if not J.truthy(p.get("pedigreeFocus")) or Breeds.rarity_rank(data, r.breed) == 0.0:
				exec.call({"type": "sellAnimal", "farmId": fid, "animalId": r.id})

	# inwestycje
	var reserve: float = p.cashBuffer + maxf(0.0, (p.feedReserveDays * fs.perDay) / per_bag) * Economy.get_price(state, data, "shop", "feed", fid, "buy") \
		+ Scenarios.debt_reserve(state, data, farm) # scenariusz „Spadek”: pieniądze na ratę
	var free := func() -> float: return farm.cash - reserve
	if (J.truthy(p.get("rooster")) or J.truthy(p.get("breeding"))) and J.truthy(Progression.is_unlocked(data, farm, "rooster")):
		for c in farm.coops:
			if not J.truthy(Animals.has_rooster(farm, c.id)) and free.call() >= Economy.get_price(state, data, "shop", "rooster", fid, "buy"):
				exec.call({"type": "buyRooster", "farmId": fid, "coopId": c.id})
	var hen_price: float = Economy.get_price(state, data, "shop", "hen", fid, "buy")
	var adults := 0.0
	var chicks := 0.0
	for a in farm.animals:
		if J.eq(a.get("stage"), "adult") and J.eq(a.get("sex"), "hen"):
			adults += 1.0
		if J.eq(a.get("stage"), "chick"):
			chicks += 1.0
	# hodowca zostawia wolne miejsca na pisklęta dopiero, gdy ma większy kurnik (breedFromCapacity)
	var share: float = 1.0 if SimState.total_capacity(farm, data) < J.nz(p.get("breedFromCapacity"), 0.0) else p.henTargetShare
	var target := floorf(SimState.total_capacity(farm, data) * share)
	var wanted: float = target - adults - J.round(chicks * (1.0 - data.balance.hens.roosterShare))
	var guard := 0
	while wanted > 0.0 and free.call() >= hen_price:
		var g := guard
		guard += 1
		if not (g < 30):
			break
		var before: int = farm.animals.size()
		exec.call({"type": "buyHen", "farmId": fid})
		if farm.animals.size() == before:
			break
		wanted -= 1.0
	# pomocnicy: pierwszy przy dużym stadzie kur, kolejni przy oborze i polu
	var helpers: Array = J.nz(farm.get("helpers"), [])
	var grown := 0.0
	for a in farm.animals:
		if J.eq(a.get("stage"), "adult"):
			grown += 1.0
	var busy: bool = J.truthy(p.get("helperEarly")) or grown >= 18.0 or _len_of(farm.get("livestock")) >= 4.0 or _len_of(farm.get("beds")) >= 8.0
	var want_helpers := minf(minf(Helpers.helper_slots(data, farm), J.nz(p.get("maxHelpers"), 1.0)), (1.0 + (1.0 if _len_of(farm.get("livestock")) >= 6.0 else 0.0)) if busy else 0.0)
	if J.truthy(p.get("helper")) and float(helpers.size()) < want_helpers and Helpers.helper_candidates(state, data).size() > 0 and free.call() > J.nz(p.get("helperCashMin"), 100.0):
		exec.call({"type": "hireHelper", "farmId": fid})
	if helpers.size() > 0 and farm.cash < 0.0:
		exec.call({"type": "fireHelper", "farmId": fid, "name": helpers[helpers.size() - 1].name})
	# przydział (etap 5.1): pierwszy pomocnik – złota rączka (wszystko), drugi – ogrodnik przy polu albo oborowy
	var hlist: Array = J.nz(farm.get("helpers"), [])
	var hn := hlist.size() # forEach: zakres ustalony przed pierwszym wywołaniem
	var hi := 0
	while hi < hn and hi < hlist.size():
		var h: Dictionary = hlist[hi]
		var has_barn := _len_of(farm.get("livestock")) > 0.0
		var has_field: bool = (J.nz(farm.get("beds"), []) as Array).any(func(b): return not J.truthy(b.get("garden")))
		var template: String = "zlota" if hi == 0 else ("ogrodnik" if has_field else ("oborowy" if has_barn else "drobiarz"))
		var plan: Dictionary = Helpers.template_plan(data, farm, template)
		if not J.eq(h.get("template"), template) or not J.eq(h.get("hours"), "day") or (plan.rewir as Array).any(func(id): return not J.includes(h.get("rewir"), id)):
			exec.call({"type": "setHelperTasks", "farmId": fid, "name": h.name, "template": template, "hours": "day"})
		if h.wage < Helpers.expected_wage(data, h) * 0.95 and farm.cash > 50.0:
			exec.call({"type": "setHelperWage", "farmId": fid, "name": h.name, "wage": ceilf(Helpers.expected_wage(data, h) * 100.0) / 100.0})
		hi += 1

	# etap 4: najpierw pole i obora – gdy bot odkłada na budynek albo maszynę, kurniki czekają
	AiAutomation.ai_buy_devices(data, farm, exec, free, p) # etap 5.1: sprzęt automatyzujący
	var farming: Variant = AiFarming.ai_farming_daily(state, data, farm, p, exec, free) if J.truthy(AiFarming.farming_active(data, farm, p)) else "none"
	# etap 5: ogródek, króliki, świnka na resztkach, pasieka, sad, stoisko
	AiBranches.ai_branches_daily(state, data, farm, p, exec, free)
	# scenariusz z długiem: nadwyżkę spłacamy od razu (zimą dochody są małe)
	var scenario: Variant = state.get("scenario")
	var debt: Variant = (scenario.get("debt") if scenario != null else null) if J.eq(farm.get("ownerType"), "player") else null
	var spare: float = free.call() + Scenarios.debt_reserve(state, data, farm) # odłożone na ratę też można wpłacić od razu
	var debt_open: bool = debt != null and debt.get("left") != null and debt.left > 0.0
	var soon := false
	if debt_open:
		var inst: Variant = Scenarios.next_installment(state, data)
		var inst_day: Variant = inst.get("day") if inst != null else null
		soon = (inst_day if inst_day != null else 1e9) - GameTime.day_of(state.time.minute, data) <= 10.0
	if debt_open and (spare > 150.0 or (soon and spare > 25.0)):
		exec.call({"type": "payDebt", "farmId": fid, "amount": minf(debt.left, floorf(spare - (10.0 if soon else 40.0)))})
	var full: bool = adults >= maxf(1.0, minf(target, SimState.total_capacity(farm, data) * 0.85))
	var upgrades: Array = [] if J.eq(farming, "saving") else p.upgradePriority
	for item in upgrades:
		var r: String = _try_invest(state, data, farm, item, free.call(), exec, full, cal)
		if r != "skip":
			break
	_do_auction(state, data, farm, p, exec, false)
	return null


## Świadome kojarzenie: najrzadszy kogut dostaje „swój” kurnik, a do niego trafiają kury tej samej rasy
## (zwykłe kury i zwykłe koguty są wyprowadzane do innych kurników). Para tej samej rasy = większa szansa na rzadsze pisklę.
static func _arrange_breeding(data: Dictionary, farm: Dictionary, exec: Callable) -> void:
	if farm.coops.size() < 2:
		return
	var fid: Variant = farm.id
	var tops: Array = farm.animals.filter(func(a): return J.eq(a.get("sex"), "rooster") and J.eq(a.get("stage"), "adult") and not J.truthy(a.get("brood")))
	J.sort(tops, func(x, y): return Breeds.rarity_rank(data, y.breed) - Breeds.rarity_rank(data, x.breed))
	var top: Variant = J.at(tops, 0)
	if top == null or Breeds.rarity_rank(data, top.breed) < 1.0:
		return
	var target: Variant = top.coopId
	var others := func() -> Array: return farm.coops.filter(func(c): return not J.eq(c.id, target))
	# zwykły kogut w kurniku hodowlanym rozcieńcza krew – wyprowadzamy go
	for r in SimState.roosters_in(farm, target):
		if J.eq(r.id, top.id) or Breeds.rarity_rank(data, r.breed) >= Breeds.rarity_rank(data, top.breed):
			continue
		var dest: Variant = J.find(others.call(), func(c): return SimState.roosters_in(farm, c.id).size() < data.balance.hens.maxRoostersPerCoop)
		if dest != null:
			exec.call({"type": "moveAnimal", "farmId": fid, "animalId": r.id, "coopId": dest.id})
	var mates: Array = farm.animals.filter(func(a): return J.eq(a.get("sex"), "hen") and J.eq(a.get("stage"), "adult") and J.eq(a.get("breed"), top.get("breed")) and not J.eq(a.get("coopId"), target) and not J.truthy(a.get("brood")) and not J.eq(a.get("activity"), "roof"))
	var guard := 0
	for h in mates:
		var g := guard
		guard += 1
		if g > 30:
			break
		var target_coop: Variant = J.find(farm.coops, func(c): return J.eq(c.id, target))
		if SimState.coop_occupancy(farm, target) >= SimState.coop_level_def(data, target_coop).capacity:
			var out: Variant = J.find(farm.animals, func(a): return J.eq(a.get("coopId"), target) and J.eq(a.get("sex"), "hen") and J.eq(a.get("stage"), "adult") and not J.eq(a.get("breed"), top.get("breed")) and not J.truthy(a.get("brood")) and not J.eq(a.get("activity"), "roof"))
			var dest: Variant = J.find(others.call(), func(c): return SimState.coop_occupancy(farm, c.id) < SimState.coop_level_def(data, c).capacity)
			if out == null or dest == null:
				break
			exec.call({"type": "moveAnimal", "farmId": fid, "animalId": out.id, "coopId": dest.id})
		exec.call({"type": "moveAnimal", "farmId": fid, "animalId": h.id, "coopId": target})


## Zamówienia: realizuj, co się da; przyjmuj te, które da się zrobić przed terminem.
static func _do_orders(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable) -> void:
	var fid: Variant = farm.id
	var farming: Variant = p.get("farming")
	var milk_orders: Variant = farming.get("milkOrders") if farming != null else null
	for o in state.orders.active.duplicate():
		if J.eq(o.get("notFor"), fid) or (J.truthy(o.get("takenBy")) and not J.eq(o.get("takenBy"), fid)):
			continue
		if not J.truthy(o.get("takenBy")) and J.truthy(AiFarming.ai_accept_farm_order(state, data, farm, p, o)) and _roll(state, milk_orders if milk_orders != null else p.orders):
			exec.call({"type": "acceptOrder", "farmId": fid, "orderId": o.id})
			continue
		if J.truthy(o.get("subscription")) or J.truthy(o.get("service")):
			continue
		if J.truthy(Orders.can_fulfill(data, farm, o)) and _spare_for_order(data, farm, o, p):
			# jajka na zamówienie opłacają się, gdy płacą więcej niż Krysia
			if J.eq(o.get("takenBy"), fid) or _roll(state, p.orders):
				exec.call({"type": "fulfillOrder", "farmId": fid, "orderId": o.id})
			continue
		if J.truthy(o.get("takenBy")) or not J.eq(o.get("item"), "egg") or not _roll(state, p.orders * 0.6):
			continue
		var days_left: float = (o.deadline - state.time.minute) / data.balance.time.minutesPerDay
		var hens := 0.0
		for a in farm.animals:
			if J.eq(a.get("stage"), "adult") and J.eq(a.get("sex"), "hen"):
				hens += 1.0
		var per_day := hens * 0.6
		if farm.inventory.egg + per_day * days_left >= o.qty * 1.3:
			exec.call({"type": "acceptOrder", "farmId": fid, "orderId": o.id})


## Czy bot może oddać zwierzęta z zamówienia, nie psując sobie gospodarstwa:
## nie oddaje ostatniego koguta w kurniku, rasowych zwierząt (chyba że zamówienie ich chce
## i ma nadmiar), a „na rosół” tylko stare albo nadmiarowe kury.
static func _spare_for_order(data: Dictionary, farm: Dictionary, o: Dictionary, p: Dictionary) -> bool:
	if J.includes(["egg", "eggPremium", "eggGolden"], o.get("item")):
		return true
	var list: Array = (Orders.animals_for_order(data, farm, o) as Array).slice(0, int(o.qty))
	for a in list:
		var rank: float = Breeds.rarity_rank(data, a.breed)
		if rank >= 1.0:
			var same := 0
			for b in farm.animals:
				if J.eq(b.get("breed"), a.get("breed")) and J.eq(b.get("sex"), a.get("sex")) and J.eq(b.get("stage"), "adult"):
					same += 1
			if not (J.truthy(o.get("breed")) and same > 2):
				return false
		if J.eq(a.get("sex"), "rooster") and J.eq(a.get("stage"), "adult"):
			var left := 0
			for r in SimState.roosters_in(farm, a.coopId):
				if not J.includes(list, r):
					left += 1
			if left < (1 if J.truthy(p.get("rooster")) or J.truthy(p.get("breeding")) else 0):
				return false
		if J.eq(o.get("item"), "oldHen") and not J.truthy(Animals.is_old(data, a)) and not J.truthy(p.get("sellOld")):
			return false
	return true


static func _do_collector(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable) -> void:
	var act: Variant = J.find(state.events.active, func(a): return J.eq(a.get("defId"), "collector"))
	if act == null:
		return
	var fid: Variant = farm.id
	var cfg: Dictionary = data.balance.collector
	var pedigree := J.truthy(p.get("pedigreeFocus"))
	for cls in ["eggPremium", "eggGolden"]:
		var q := floorf(J.nz(farm.inventory.get(cls), 0.0) * (0.6 if pedigree else 1.0))
		if q > 0.0:
			exec.call({"type": "collectorTrade", "farmId": fid, "eventId": act.id, "action": "sellEggs", "item": cls, "qty": q})
	# sprzedaż nadmiarowych rasowych kogutów; kury rasowe sprzedaje tylko bot nienastawiony na hodowlę
	for a in farm.animals.duplicate():
		if not J.eq(a.get("stage"), "adult") or J.truthy(a.get("brood")) or Breeds.rarity_rank(data, a.breed) < 1.0:
			continue
		var by_sex: Variant = cfg.buys.get(a.sex)
		var price: Variant = by_sex.get(Breeds.rarity_of(data, a.breed)) if by_sex != null else null
		if not J.truthy(price):
			continue
		var spare_rooster: bool = J.eq(a.get("sex"), "rooster") and SimState.roosters_in(farm, a.coopId).size() > 1
		if (not pedigree and Breeds.rarity_rank(data, a.breed) >= 1.0) or spare_rooster or (pedigree and Breeds.rarity_rank(data, a.breed) >= 3.0):
			exec.call({"type": "collectorTrade", "farmId": fid, "eventId": act.id, "action": "sellAnimal", "animalId": a.id})
	if not J.truthy(p.get("collectorBuy")):
		return
	# przed rozbudową kurnika kupujemy tylko rasowego koguta (nie zajmuje miejsca, a „uszlachetnia” pisklęta)
	# i tylko wtedy, gdy zostanie zapas na rozbudowę
	var early: bool = J.truthy(p.get("collectorAfterUpgrade")) and not farm.coops.any(func(c): return c.level >= 2.0)
	for o in act.offers:
		if J.truthy(o.get("sold")) or farm.cash - o.price < p.cashBuffer or (early and farm.cash - o.price < 40.0):
			continue
		if J.eq(o.get("sex"), "rooster") and farm.animals.any(func(a): return J.eq(a.get("sex"), "rooster") and J.eq(a.get("breed"), o.get("breed"))):
			continue
		exec.call({"type": "collectorTrade", "farmId": fid, "eventId": act.id, "action": "buy", "offerId": o.id})


## Działki: gdy na własnych działkach brakuje miejsca, kupujemy albo licytujemy.
static func _do_auction(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable, final_call: bool) -> void:
	if not J.truthy(p.get("expand")) or not J.truthy(Progression.is_unlocked(data, farm, "land")):
		return
	var need_land: bool = J.truthy(Progression.is_unlocked(data, farm, data.buildings.coop.get("unlock"))) and not J.truthy(Land.find_free_spot(state, data, farm, 1.0)) and farm.coops.all(func(c): return c.level >= 2.0)
	if not need_land:
		return
	var a: Variant = state.land.get("auction")
	if a != null:
		var cap: float = Land.plot_price(data, a.plotId) * p.landBidFactor
		var mn: float = Land.auction_min_bid(state, data)
		var mine: float = J.nz(a.bids.get(farm.id), 0.0)
		var top: float = J.max_of([0.0] + J.values(a.bids))
		if mine < top or mine == 0.0:
			if mn <= cap and farm.cash - mn >= p.cashBuffer:
				exec.call({"type": "placeBid", "farmId": farm.id, "plotId": a.plotId, "amount": mn + (5.0 if final_call else 0.0)})
		return
	if final_call:
		return
	var plots: Array = Land.plots_for_sale(state, data)
	J.sort(plots, func(x, y): return Land.plot_price(data, x) - Land.plot_price(data, y))
	var cheapest: Variant = J.at(plots, 0)
	if J.truthy(cheapest) and farm.cash - Land.plot_price(data, cheapest) >= p.cashBuffer + 150.0:
		exec.call({"type": "buyPlot", "farmId": farm.id, "plotId": cheapest})


static func _try_invest(state: Dictionary, data: Dictionary, farm: Dictionary, item: Variant, money: float, exec: Callable, full: bool, cal: Dictionary) -> String:
	var fid: Variant = farm.id
	var levels: Array = data.buildings.coop.levels
	if item == "coopLevel2" or item == "coopLevel3":
		var lvl := 2.0 if item == "coopLevel2" else 3.0
		var coop: Variant = J.find(farm.coops, func(c):
			if c.level != lvl - 1.0:
				return false
			var opts := {"plotId": c.get("plotId"), "x": c.get("x"), "z": c.get("z")}
			if c.get("rot") != null:
				opts["rot"] = c.rot
			opts["level"] = lvl
			opts["ignoreCoopId"] = c.id
			return J.truthy(Land.can_place(state, data, farm, opts).get("ok")))
		var lv: Dictionary = levels[int(lvl) - 1]
		if coop == null or not J.truthy(Progression.is_unlocked(data, farm, lv.get("unlock"))):
			return "skip"
		if not full:
			return "skip"
		if money < Economy.build_price(data, farm, lv.cost):
			return "wait"
		exec.call({"type": "upgradeCoop", "farmId": fid, "coopId": coop.id})
		return "done"
	if item == "secondCoop":
		if not full or not J.truthy(Progression.is_unlocked(data, farm, data.buildings.coop.get("unlock"))):
			return "skip"
		if farm.coops.any(func(c): return c.level < 2.0):
			return "skip"
		var spot: Variant = Land.find_free_spot(state, data, farm, 1.0)
		if not J.truthy(spot):
			return "skip"
		if money < Economy.build_price(data, farm, data.buildings.coop.buildCost):
			return "wait"
		exec.call(J.merged({"type": "buildCoop", "farmId": fid}, spot))
		return "done"
	var def: Variant = data.items.get(item)
	if def == null or not J.truthy(def.get("kind")) or not J.truthy(Progression.is_unlocked(data, farm, def.get("unlock"))):
		return "skip"
	var price: float = Economy.get_price(state, data, "shop", item, fid, "buy")
	var coop: Variant = null
	if J.eq(def.kind, "farmUpgrade") and J.truthy(farm.upgrades.get(item)):
		return "skip"
	if item == "vaccination" and J.nz(farm.get("vaccinatedUntil"), 0.0) > state.time.minute + data.balance.time.minutesPerDay * 2.0:
		return "skip"
	if item == "insulation":
		if cal.season.id != "autumn" and cal.season.id != "winter":
			return "skip"
		coop = J.find(farm.coops, func(c): return not J.truthy(c.get("insulated")))
		if coop == null:
			return "skip"
	if money < price:
		return "wait"
	var cmd := {"type": "buyUpgrade", "farmId": fid, "item": item}
	if coop != null:
		cmd["coopId"] = coop.id
	exec.call(cmd)
	return "done"


static func ai_event_decision(state: Dictionary, data: Dictionary, farm, act) -> Variant:
	var p: Dictionary = profile_of(data, farm)
	if J.eq(act.get("defId"), "disease"):
		return "vet" if J.truthy(p.get("vet")) and farm.cash > data.balance.shop.vetPrice + p.cashBuffer else "wait"
	return act.choices[act.choices.size() - 1]


## Bot podcina cenę gracza (profil followPlayer): dla każdego towaru, który obaj mają na straganie,
## a gracz sprzedaje taniej – schodzi poniżej jego ceny, ale nie niżej niż minPriceFactor × cena rynkowa.
static func _follow_player_prices(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable, A: float) -> void:
	var player: Variant = SimState.player_farm(state)
	if not J.truthy(p.get("followPlayer")) or J.eq(player.id, farm.id):
		return
	for item in Goods.market_goods(data):
		if Goods.stall_qty(farm, item) <= 0.0 or Goods.stall_qty(player, item) <= 0.0:
			continue
		var P: float = Market.market_price(state, data, item)
		var mine: float = Market.stall_ask(state, data, farm, item)
		var theirs: float = Market.stall_ask(state, data, player, item)
		if theirs < mine:
			exec.call({"type": "marketSetPrice", "farmId": farm.id, "item": item, "price": J.round(maxf(P * p.minPriceFactor, theirs - p.undercutStep * P * A) * 100.0) / 100.0})
