class_name Stats
extends RefCounted
## Statystyki gospodarstwa GRACZA (karta „Statystyki”, klawisz I) – odpowiednik src/sim/stats.js.
## Definicje i kategorie: data/stats.json. Wszystko liczymy w jednym miejscu – tutaj.
## Zapis nie puchnie: historia dzienna ~60 dni, starsza zagregowana per pora roku,
## a z kur, których już nie ma, trzymamy ograniczoną liczbę wpisów.


static func create_stats_state() -> Dictionary:
	return {
		"counters": {},
		"records": {},
		"daily": [], # { day, wealth, cash, rep, rank, eggs, income, expense }
		"seasons": [], # { key, year, season, days, eggs, income, expense, wealthEnd }
		"hens": {}, # id → karta kury
		"today": {"eggs": 0.0, "marketRevenue": 0.0, "income0": 0.0, "expense0": 0.0},
		"henOfMonth": null,
	}


static func _is_player(farm) -> bool:
	return farm != null and J.eq(farm.get("ownerType"), "player")


## Karta kury gracza albo null (JS: isPlayer(farm) ? state.playerStats?.hens[id] : null).
static func _card(state: Dictionary, farm, id) -> Variant:
	if not _is_player(farm):
		return null
	var ps: Variant = state.get("playerStats")
	if ps == null:
		return null
	return ps.hens.get(J.str(id))


## Zwiększa licznik statystyki (tylko u gracza).
static func record_stat(state: Dictionary, data: Dictionary, farm, id, amount = 1.0) -> Variant:
	if not _is_player(farm) or not J.truthy(state.get("playerStats")):
		return null
	var c: Dictionary = state.playerStats.counters
	c[id] = J.round((J.nz(c.get(id), 0.0) + amount) * 100.0) / 100.0
	return null


## Rekord – zapamiętujemy tylko, gdy nowa wartość jest większa.
static func record_best(state: Dictionary, data: Dictionary, farm, id, value, label = "") -> Variant:
	if not _is_player(farm) or not J.truthy(state.get("playerStats")):
		return null
	var r: Dictionary = state.playerStats.records
	if not J.truthy(r.get(id)) or value > r[id].value:
		r[id] = {"value": J.round(value * 100.0) / 100.0, "day": GameTime.day_of(state.time.minute, data), "label": label}
	return null


# ---------- kury ----------
static func register_animal(state: Dictionary, data: Dictionary, farm, a) -> Variant:
	if not _is_player(farm) or not J.truthy(state.get("playerStats")):
		return null
	state.playerStats.hens[J.str(a.id)] = {
		"id": a.id, "name": a.get("name"), "breed": a.get("breed"), "sex": a.get("sex"), "stage": a.get("stage"), "origin": a.get("origin"),
		"day": GameTime.day_of(state.time.minute, data), "ageAtStart": a.get("ageDays"), "motherId": a.get("motherId"), "fatherId": a.get("fatherId"),
		"eggs": 0.0, "offspring": 0.0, "bestWeek": 0.0, "weekStart": GameTime.day_of(state.time.minute, data), "weekEggs": 0.0, "awards": [], "endDay": null, "endReason": null,
	}
	return null


## Aktualizacja karty (np. pisklę dorosło i dostało imię).
static func update_animal_card(state: Dictionary, farm, a) -> Variant:
	var card: Variant = _card(state, farm, a.id)
	if not J.truthy(card):
		return null
	J.assign(card, {"name": a.get("name"), "sex": a.get("sex"), "stage": a.get("stage"), "breed": a.get("breed")})
	return null


static func animal_laid_egg(state: Dictionary, data: Dictionary, farm, hen) -> Variant:
	var card: Variant = _card(state, farm, hen.id)
	if not J.truthy(card):
		return null
	card.eggs += 1.0
	var day := GameTime.day_of(state.time.minute, data)
	if day - card.weekStart >= 7.0:
		card.weekStart = day
		card.weekEggs = 0.0
	card.weekEggs += 1.0
	card.bestWeek = maxf(card.bestWeek, card.weekEggs)
	state.playerStats.today.eggs += 1.0
	return null


static func animal_offspring(state: Dictionary, farm, parent_id) -> Variant:
	var card: Variant = _card(state, farm, parent_id)
	if J.truthy(card):
		card.offspring += 1.0
	return null


static func animal_award(state: Dictionary, data: Dictionary, farm, animal_id, text) -> Variant:
	var card: Variant = _card(state, farm, animal_id)
	if J.truthy(card):
		card.awards.append({"day": GameTime.day_of(state.time.minute, data), "text": text})
	return null


## JS: h.endDay !== null (brak pola to też „odeszła”).
static func _ended(h) -> bool:
	return not (h.has("endDay") and h.endDay == null)


## Kura odeszła ze stada (sprzedana, lis, zamówienie...).
static func animal_gone(state: Dictionary, data: Dictionary, farm, a, reason, price = 0.0) -> Variant:
	var ps: Variant = state.get("playerStats") if _is_player(farm) else null
	var card: Variant = ps.hens.get(J.str(a.id)) if ps != null else null
	if not J.truthy(card):
		return null
	card.endDay = GameTime.day_of(state.time.minute, data)
	card.endReason = reason
	card.endAge = a.get("ageDays")
	card.soldFor = price
	# ograniczamy liczbę wpisów o kurach, których już nie ma
	var gone: Array = []
	for h in J.values(ps.hens):
		if _ended(h):
			gone.append(h)
	J.sort(gone, func(x, y): return x.endDay - y.endDay)
	var max_v: float = data.stats.maxDepartedHens
	for h in gone.slice(0, int(maxf(0.0, float(gone.size()) - max_v))):
		ps.hens.erase(J.str(h.id))
	return null


# ---------- doba ----------
## O północy: wpis do historii dziennej, rekordy, agregacja starszych dni.
static func daily_snapshot(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Variant:
	var wealth: Variant = opts.get("wealth")
	var rank: Variant = opts.get("rank")
	var ps: Variant = state.get("playerStats")
	if not J.truthy(ps) or not _is_player(farm):
		return null
	var day := GameTime.day_of(state.time.minute - 1.0, data)
	var income: float = farm.stats.moneyEarned - ps.today.income0
	var expense: float = farm.stats.moneySpent - ps.today.expense0
	ps.daily.append({"day": day, "wealth": wealth, "cash": farm.cash, "rep": J.round(farm.reputation), "rank": rank, "eggs": ps.today.eggs, "income": J.round(income * 100.0) / 100.0, "expense": J.round(expense * 100.0) / 100.0})
	record_best(state, data, farm, "maxEggsDay", ps.today.eggs)
	if ps.today.marketRevenue > 0.0:
		record_best(state, data, farm, "biggestMarketDay", ps.today.marketRevenue)
	ps.today = {"eggs": 0.0, "marketRevenue": 0.0, "income0": farm.stats.moneyEarned, "expense0": farm.stats.moneySpent}
	while ps.daily.size() > data.stats.historyDays:
		var old: Dictionary = ps.daily.pop_front()
		var cal := GameTime.calendar_of((old.day - 1.0) * data.balance.time.minutesPerDay, data)
		var key := J.str(cal.year) + "-" + J.str(cal.seasonIndex)
		var bucket: Variant = null
		for s in ps.seasons:
			if J.eq(s.get("key"), key):
				bucket = s
				break
		if bucket == null:
			bucket = {"key": key, "year": cal.year, "season": cal.season.name, "days": 0.0, "eggs": 0.0, "income": 0.0, "expense": 0.0, "wealthEnd": 0.0}
			ps.seasons.append(bucket)
		bucket.days += 1.0
		bucket.eggs += old.eggs
		bucket.income = J.round((bucket.income + old.income) * 100.0) / 100.0
		bucket.expense = J.round((bucket.expense + old.expense) * 100.0) / 100.0
		bucket.wealthEnd = old.wealth
	# „Kura miesiąca” – najlepsza nioska ostatniej pory roku (ostatnie 10 dni)
	var alive: Array = []
	for h in J.values(ps.hens):
		if not _ended(h) and J.eq(h.get("sex"), "hen") and J.eq(h.get("stage"), "adult"):
			alive.append(h)
	J.sort(alive, func(x, y):
		var d: float = y.weekEggs - x.weekEggs
		return d if d != 0.0 and not is_nan(d) else y.eggs - x.eggs)
	var best: Variant = J.at(alive, 0)
	ps.henOfMonth = best.id if best != null else null
	return null


## Czy kategoria statystyk ma już dane (karta odkrywa się razem z grą).
static func category_revealed(state: Dictionary, data: Dictionary, category_id) -> bool:
	var cat: Variant = null
	for c in data.stats.categories:
		if J.eq(c.id, category_id):
			cat = c
			break
	if cat == null or not J.truthy(cat.get("reveal")):
		return true
	var player: Variant = null
	for f in state.farms:
		if J.eq(f.get("ownerType"), "player"):
			player = f
			break
	var v: Variant = null
	var ps: Variant = state.get("playerStats")
	if ps != null:
		v = ps.counters.get(cat.reveal)
	if v == null and player != null:
		v = player.stats.get(cat.reveal)
	if v == null:
		v = 0.0
	return v > 0.0
