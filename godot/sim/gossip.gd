class_name Gossip
extends RefCounted
## Plotki Krysi (raz dziennie rano) – oparte na prawdziwym stanie symulacji – odpowiednik src/sim/gossip.js.
## Teksty w data/events.json → gossip.


static func _feed_days(data: Dictionary, farm, season) -> float:
	var need := 0.0
	for a in farm.animals:
		need = need + Animals.daily_feed_need(data, farm, a, season)
	if need == 0.0 or is_nan(need):
		need = 1.0 # JS: ... || 1
	var feeders := 0.0
	for c in farm.coops:
		feeders = feeders + c.feeder
	var portions: float = farm.inventory.feed * data.balance.feed.portionsPerBag + feeders
	return portions / need


static func _find_profile(state: Dictionary, profile: String) -> Variant:
	for f in state.farms:
		if J.eq(f.get("profile"), profile):
			return f
	return null


## Lista możliwych plotek (od najciekawszych).
static func gossip_candidates(state: Dictionary, data: Dictionary) -> Array:
	var g: Dictionary = data.events.gossip
	var cal := GameTime.calendar_of(state.time.minute, data)
	var lines: Array = []
	var md: Variant = Market.next_market_day(state, data)
	var day_name: String
	if J.truthy(md):
		if J.eq(md, cal.day):
			day_name = "dzisiaj"
		else:
			var wn := String(GameTime.calendar_of((md - 1.0) * data.balance.time.minutesPerDay, data).weekdayName).to_lower()
			day_name = J.replace_first(J.replace_first(wn, "środa", "środę"), "sobota", "sobotę")
	else:
		day_name = "sobotę"
	var ev: Variant = state.get("events")
	var rumors: Variant = ev.get("rumors") if ev != null else null
	for r in J.nz(rumors, []):
		lines.append(r.text)
	var heniek: Variant = _find_profile(state, "heniek")
	var grazyna: Variant = _find_profile(state, "grazyna")
	if heniek != null and not J.truthy(heniek.get("bankrupt")):
		var sick := false
		for c in heniek.coops:
			if J.truthy(Animals.is_coop_sick(c, state.time.minute)):
				sick = true
				break
		if sick:
			lines.append(g.henekSick)
		elif _feed_days(data, heniek, cal.season) < 1.0:
			lines.append(J.fill_text(g.henekHungry, {"day": day_name}))
		elif heniek.inventory.get("egg") != null and heniek.inventory.egg > 25.0:
			lines.append(g.henekMany)
	if grazyna != null and not J.truthy(grazyna.get("bankrupt")):
		var f: float = state.market.items.egg.factor
		if f < 0.85:
			lines.append(g.grazynaWaiting)
		elif grazyna.inventory.get("egg") != null and grazyna.inventory.egg > 12.0:
			lines.append(J.fill_text(g.grazynaMany, {"day": day_name}))
	var land: Variant = state.get("land")
	var a: Variant = land.get("auction") if land != null else null
	if J.truthy(a):
		var end_cal := GameTime.calendar_of(a.endsAt, data)
		lines.append(J.fill_text(g.auction, {"day": "dziś" if J.eq(end_cal.day, cal.day) else String(end_cal.weekdayName).to_lower(), "plot": data.map.plots[a.plotId].name}))
	if grazyna != null and J.keys(J.nz(grazyna.get("book"), {})).size() >= 5:
		lines.append(J.fill_text(g.grazynaBreeds, {"n": J.str(float(J.keys(grazyna.book).size()))}))
	var factor: float = state.market.items.egg.factor
	if factor < 0.75:
		lines.append(g.priceLow)
	elif factor > 1.08:
		lines.append(g.priceHigh)
	# etap 5.1: plotki o innych towarach – najpierw te, które gracz ma w magazynie (najbardziej odbiegające od normy)
	var player: Variant = SimState.player_farm(state)
	var others: Array = []
	for it in Goods.market_goods(data):
		if J.eq(it, "egg") or not J.truthy(state.market.items.get(it)):
			continue
		var x := {"it": it, "f": state.market.items[it].factor, "mine": Trade.stock_of(data, player, it) > 0.0}
		if x.f < 0.8 or x.f > 1.06:
			others.append(x)
	J.sort(others, func(p, q):
		var d := (1.0 if q.mine else 0.0) - (1.0 if p.mine else 0.0)
		return d if d != 0.0 and not is_nan(d) else absf(1.0 - q.f) - absf(1.0 - p.f))
	for x in others.slice(0, 2):
		lines.append(J.fill_text(g.goodLow if x.f < 1.0 else g.goodHigh, {"item": String(data.items[x.it].name).to_lower()}))
	# „Czytanie rynku”: prognoza dla towaru gracza, który na najbliższym targu podrożeje
	if Params.param(data, player, "marketForecast", 0.0) >= 1.0:
		var cands: Array = []
		for it in Goods.market_goods(data):
			if not (Trade.stock_of(data, player, it) > 0.0):
				continue
			var x := {"it": it, "fc": Market.forecast_price(state, data, it), "now": Market.market_price(state, data, it)}
			if J.truthy(x.fc) and x.fc.price > x.now * 1.05:
				cands.append(x)
		J.sort(cands, func(p, q): return q.fc.price / q.now - p.fc.price / p.now)
		var up: Variant = J.at(cands, 0)
		if up != null:
			lines.append(J.fill_text(g.goodForecastUp, {"item": String(data.items[up.it].name).to_lower(), "price": J.replace_first(J.to_fixed(up.fc.price, 2), ".", ",") + " zł"}))
	var d: float = cal.day
	while d <= cal.day + 3.0:
		var c := GameTime.calendar_of((d - 1.0) * data.balance.time.minutesPerDay, data)
		if c.holiday != null:
			lines.append(J.fill_text(g.holiday, {"holiday": c.holiday.name}))
			break
		d += 1.0
	if J.eq(cal.season.id, "autumn") and cal.dayInSeason >= 5.0:
		lines.append(g.winterComing)
	# charakter roku ze świata (worldgen.json → years): podpowiedź, nie wprost
	var year_lines: Array = []
	if J.truthy(state.get("world")):
		var yd: Variant = data.worldgen.years.get(J.str(state.world.get("year")))
		var gl: Variant = yd.get("gossip") if yd != null else null
		if gl != null:
			year_lines = gl
	if year_lines.size() > 0 and fmod(cal.day, 3.0) == 1.0:
		lines.append(year_lines[int(fmod(floorf(cal.day / 3.0), float(year_lines.size())))])
	if lines.is_empty():
		lines.append(g.nothing)
	return lines


## Plotki na dziś dla gracza (umiejętność „Ucho do plotek” daje więcej).
static func update_gossip(state: Dictionary, data: Dictionary) -> Dictionary:
	var all := gossip_candidates(state, data)
	var farm: Variant = SimState.player_farm(state)
	var count := maxf(1.0, J.round(Params.param(data, farm, "gossipCount", 1.0)))
	state.gossip = {"day": GameTime.day_of(state.time.minute, data), "lines": all.slice(0, int(count)), "price": Market.market_price(state, data, "egg")}
	return state.gossip
