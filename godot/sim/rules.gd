class_name Rules
extends RefCounted
## Jeden krok symulacji = 1 minuta gry – odpowiednik src/sim/rules.js. Tu spotykają się wszystkie systemy:
## kury (animals.gd), rynek (market.gd), zdarzenia (events/), zamówienia, działki, pomocnicy, statystyki,
## a od etapu 4 pole, łąka, pogoda, obora, chlewik i miasteczko (farming/tick.gd).

const Region := preload("res://sim/region.gd")
const Contracts := preload("res://sim/contracts.gd")
const Agromax := preload("res://sim/agromax.gd")
const Bank := preload("res://sim/bank.gd")
const Processing := preload("res://sim/processing.gd")
const Story := preload("res://sim/story.gd")
const Glory := preload("res://sim/glory.gd")
const Manager := preload("res://sim/manager.gd")


## Sprzedaż na targu (każdy towar) – rozliczenie w trade.gd.
static func _on_market_sale(state: Dictionary, data: Dictionary, events: Array) -> Callable:
	return func(farm, item, rec): return Trade.settle_market_sale(state, data, farm, item, rec, events)


static func _midnight(state: Dictionary, data: Dictionary, cal: Dictionary, events: Array) -> void:
	# statystyki gracza za miniony dzień (przed zmianami nowego dnia)
	var player: Variant = J.find(state.farms, func(f): return J.eq(f.get("ownerType"), "player"))
	if player != null and J.truthy(state.get("playerStats")):
		var rows: Array = Ranking.ranking(state, data)
		var row: Variant = J.find(rows, func(r): return is_same(r.farm, player))
		var wealth: Variant = row.get("wealth") if row != null else null
		var rank: Variant = row.get("position") if row != null else null
		Stats.daily_snapshot(state, data, player, {"wealth": J.nz(wealth, player.cash), "rank": J.nz(rank, 1.0)})
	Market.market_midnight(state, data)
	var ctx := {"minute": state.time.minute, "season": cal.season}
	for farm in state.farms:
		Animals.farm_midnight(state, data, farm, ctx, events)
		if J.truthy(farm.get("bankrupt")):
			continue
		Helpers.helper_midnight(state, data, farm, events, func(f, amount): Economy.spend(f, amount, "helper"))
		Automation.automation_midnight(state, data, farm, events) # etap 5.1: opłaty za prąd/wodę/paliwo urządzeń
		farm.negativeDays = farm.negativeDays + 1.0 if farm.cash < 0.0 else 0.0
		var limit: Variant = Params.difficulty_param(state, "bankruptcyDays")
		if limit != null and limit > 0.0 and farm.negativeDays >= limit:
			farm.bankrupt = true
			Market.return_stall(farm, events)
			farm.helpers = []
			if J.truthy(farm.get("work")):
				farm.work.queue = []
			events.append({"type": "farmBankrupt", "farmId": farm.id})
	if cal.weekday == 0.0:
		var minute: float = state.time.minute
		for farm in state.farms:
			var sick := false
			for c in farm.coops:
				if Animals.is_coop_sick(c, minute):
					sick = true
					break
			var sad := false
			if not sick:
				for a in farm.animals:
					if Animals.is_hen_sad(a, data):
						sad = true
						break
			var healthy := not sick and not sad
			if healthy:
				farm.reputation = minf(100.0, farm.reputation + data.balance.reputation.healthyWeek)
			farm.stats.weekMarketSold = 0.0
	FarmTick.farming_midnight(state, data, events)
	Events.events_midnight(state, data, events)
	Land.land_midnight(state, data, events)
	events.append({"type": "dayStarted", "day": cal.day, "weekday": cal.weekday, "season": cal.season.id, "seasonChanged": cal.dayInSeason == 1.0})


## Jeden krok = 1 minuta gry. Zwraca listę zdarzeń.
static func step_minute(state: Dictionary, data: Dictionary, ai_decide) -> Array:
	var events: Array = []
	state.time.minute += 1.0
	var minute: float = state.time.minute
	var mod := GameTime.minute_of_day(minute, data)
	var cal := GameTime.calendar_of(minute, data)
	if mod == 0.0:
		_midnight(state, data, cal, events)

	var ctx := {"minute": minute, "mod": mod, "season": cal.season, "daytime": GameTime.is_daytime_for_hens(minute, data)}
	for farm in state.farms:
		Animals.farm_minute(state, data, farm, ctx, events)

	Market.market_clock(state, data, events, {"onSale": _on_market_sale(state, data, events)})
	Events.events_minute(state, data, events, ai_decide)
	FarmTick.farming_minute(state, data, events, mod)
	# siatka bezpieczeństwa pojemności (etap 5.1): po wszystkich porodach i wylęgach doby – nadwyżka do kojca
	if mod == 0.0:
		for farm in state.farms:
			Capacity.enforce_capacity(state, data, farm, events)
	if fmod(mod, 60.0) == 30.0:
		for farm in state.farms:
			Capacity.crowd_warnings(data, farm, events)
	if fmod(mod, 60.0) == 10.0:
		for farm in state.farms:
			if not J.truthy(farm.get("bankrupt")):
				Automation.automation_hourly(state, data, farm) # poidła z zaworem, kroplówka
	Scenarios.scenario_tick(state, data, events)
	Orders.orders_tick(state, data, events, mod)
	if fmod(mod, 15.0) == 0.0:
		Trade.auto_sell_tick(state, data, events, mod) # etap 5.1: automatyczna sprzedaż nadwyżek
	Region.region_minute(state, data, events, mod) # etap 6.1: tylko gdy region jest włączony
	Contracts.contracts_minute(state, data, events, mod) # etap 6.2: umowy na dostawy
	Agromax.agro_minute(state, data, events, mod) # etap 7.2: AGROMAX
	Bank.bank_minute(state, data, events, mod) # etap 6.3: raty kredytu
	Processing.processing_minute(state, data, events) # etap 7.1: warsztaty
	Manager.manager_minute(state, data, events, mod) # etap 7.3: zarządca (dniówka, raport)
	Glory.glory_minute(state, data, events, mod) # etap 7.3: plebiscyt i drogi do potęgi
	Story.story_minute(state, data, events)
	Land.land_minute(state, data, events, func(farm, amount): Economy.spend(farm, amount, "land"))

	if mod == 6.0 * 60.0:
		events.append(J.merged({"type": "gossip"}, Gossip.update_gossip(state, data)))
	if mod == J.round((cal.season.sunrise + 0.2) * 60.0):
		for farm in state.farms:
			for c in farm.coops:
				if Animals.has_rooster(farm, c.id):
					events.append({"type": "roosterCrow", "farmId": farm.id, "coopId": c.id})
	return events
