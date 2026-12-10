class_name Village
extends RefCounted
## Drobne mechaniki etapu 5 związane z wsią i ogródkiem – odpowiednik src/sim/branches/village.js:
## - resztki od sąsiadów dla świnki (rano wiadra przy domach, odbiór = darmowa pasza + reputacja),
## - stoisko przy drodze (przechodnie kupują wystawione towary),
## - ślimaki po deszczu na grządkach (granulat chroni przez kilka dni).


static func _mpd(data: Dictionary) -> float:
	return data.balance.time.minutesPerDay


## Czy gospodarstwo ma świnie w jakimś budynku dla świń.
static func _has_pigs(data: Dictionary, farm: Dictionary) -> bool:
	for a in J.nz(farm.get("livestock"), []):
		if J.eq(a.get("species"), "pig"):
			return true
	return false


# ---------- resztki ----------
static func scraps_minute(state: Dictionary, data: Dictionary, farm, events) -> Variant:
	var S: Dictionary = data.livestock.scraps
	var mod := GameTime.minute_of_day(state.time.minute, data)
	var today := floorf(state.time.minute / _mpd(data))
	var lunch: Variant = S.get("lunchHour")
	var scraps: Variant = farm.get("scraps")
	var scraps_day: Variant = scraps.get("day") if scraps != null else null
	# poranne wiadra: od readyHour do obiadu, raz dziennie (gra startuje o 7:00 – pierwszego dnia też są resztki)
	if mod >= S.readyHour * 60.0 and lunch != null and mod < lunch * 60.0 and not J.eq(scraps_day, today):
		if not Progression.is_unlocked(data, farm, "scraps") or not _has_pigs(data, farm):
			return null
		var n := SimRng.random_int(state, S.buckets[0], S.buckets[1])
		farm["scraps"] = {"buckets": n, "day": today, "houses": _pick_houses(state, _scraps_houses(state, S), n)}
		events.append({"type": "scrapsReady", "farmId": farm.id, "buckets": n, "houses": farm.scraps.houses})
	elif J.truthy(lunch) and mod == lunch * 60.0:
		# resztki z obiadu
		if not Progression.is_unlocked(data, farm, "scraps") or not _has_pigs(data, farm):
			return null
		var n := SimRng.random_int(state, S.lunchBuckets[0], S.lunchBuckets[1])
		var s: Variant = scraps if scraps != null else {"buckets": 0.0, "day": floorf(state.time.minute / _mpd(data)), "houses": []}
		s.buckets += n
		s.houses = s.houses + _pick_houses(state, _scraps_houses(state, S), n) # jedno wiadro = jeden wpis (dom może się powtórzyć)
		farm["scraps"] = s
		events.append({"type": "scrapsReady", "farmId": farm.id, "buckets": s.buckets, "houses": s.houses, "lunch": true})
	elif mod == S.goneHour * 60.0 and scraps != null and J.truthy(scraps.get("buckets")):
		events.append({"type": "scrapsGone", "farmId": farm.id, "buckets": scraps.buckets})
		farm["scraps"] = null
	return null


## Domy, które oddają resztki: z wylosowanej wsi albo stała lista z danych.
static func _scraps_houses(state: Dictionary, S: Dictionary) -> Array:
	var world: Variant = state.get("world")
	var village: Variant = world.get("village") if world != null else null
	var list: Variant = village.get("scrapsHouses") if village != null else null
	return list if list != null and list.size() > 0 else S.houses


static func _pick_houses(state: Dictionary, houses: Array, n: float) -> Array:
	var list := houses.duplicate()
	var out: Array = []
	while float(out.size()) < n and list.size() > 0:
		out.append(J.splice(list, int(floorf(SimRng.random(state) * float(list.size()))), 1)[0])
	return out


# ---------- stoisko przy drodze ----------
static func stand_price(state: Dictionary, data: Dictionary, farm, item) -> Variant:
	var def: Variant = Goods.market_def(data, item)
	var base: Variant = def.get("basePrice") if def != null else null
	if base == null:
		base = J.nz(data.balance.shop.buys.get(item), 0.0)
	var pname := "honeyPrice" if String(item).begins_with("honey") else "standPrice"
	return Economy.round_money(base * data.balance.stand.priceFactor * Params.param(data, farm, pname, 1.0))


static func stand_minute(state: Dictionary, data: Dictionary, farm, events) -> Variant:
	var St: Dictionary = data.balance.stand
	if not J.truthy(farm.get("stand")):
		return null
	var mod := GameTime.minute_of_day(state.time.minute, data)
	if fmod(mod, 60.0) != 30.0:
		return null
	var h := floorf(mod / 60.0)
	if h < St.hours[0] or h >= St.hours[1]:
		return null
	var stocked: Array = []
	for e in J.entries(J.nz(farm.stand.get("items"), {})):
		if e[1] > 0.0:
			stocked.append(e)
	if stocked.size() == 0:
		return null
	var chance: float = Params.param(data, farm, "standTraffic", St.chancePerHour + St.repBonus * (farm.reputation - 50.0))
	if SimRng.random(state) >= chance:
		return null
	var picked: Array = stocked[int(floorf(SimRng.random(state) * float(stocked.size())))]
	var item: String = picked[0]
	var qty: float = picked[1]
	var n := minf(qty, 1.0 + floorf(SimRng.random(state) * St.maxPerVisit))
	var total := Economy.round_money(n * stand_price(state, data, farm, item))
	farm.stand.items[item] -= n
	Economy.earn(farm, total, FarmCommands.income_category(data, item))
	farm.stand["earned"] = Economy.round_money(J.nz(farm.stand.get("earned"), 0.0) + total)
	FarmCommands.note_sold(data, farm, item, n)
	Stats.record_stat(state, data, farm, "standRevenue", total)
	events.append({"type": "standSale", "farmId": farm.id, "item": item, "qty": n, "total": total})
	return null


# ---------- ślimaki ----------
static func slugs_midnight(state: Dictionary, data: Dictionary, farm, yesterday, events) -> Variant:
	var G: Dictionary = data.crops.garden.slugs
	if not J.truthy(Weather.is_rainy(data, yesterday.get("type") if yesterday != null else null)):
		return null
	if J.nz(farm.get("slugGuardUntil"), 0.0) > state.time.minute:
		return null
	var prone := func(b) -> bool:
		if not J.truthy(b.get("garden")) or J.truthy(b.get("cover")) or not J.truthy(b.get("crop")):
			return false
		var cd: Variant = Fields.crop_def(data, b.crop)
		return cd != null and J.truthy(cd.get("slugs"))
	var any := false
	for b in J.nz(farm.get("beds"), []):
		if prone.call(b):
			any = true
			break
	if not any:
		return null
	if SimRng.random(state) >= G.chance:
		return null
	var r: Dictionary = Fields.damage_beds(state, data, farm, G.damage, prone)
	if r.beds.size() > 0:
		events.append({"type": "slugs", "farmId": farm.id, "beds": r.beds, "lost": r.lost})
	return null


## Granulat na ślimaki: chroni grządki przez pelletDays dni.
static func use_slug_pellets(state: Dictionary, data: Dictionary, farm) -> Variant:
	if J.nz(farm.inventory.get("slugPellets"), 0.0) < 1.0:
		return {"error": "noSlugPellets"}
	farm.inventory.slugPellets -= 1.0
	farm["slugGuardUntil"] = state.time.minute + data.crops.garden.slugs.pelletDays * _mpd(data)
	return {"until": farm.slugGuardUntil}
