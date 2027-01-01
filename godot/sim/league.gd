extends RefCounted
## Etap 7.3 (tylko Godot): plebiscyt „Gospodarz Roku”. Dane: potega.json → league.
## Stan: farm.league = { open, joined, smile (czy startuje Farma Uśmiech), reviews, medals: {"1","2","3"}, titles: [rok],
##   swing: {id: wahanie w tej porze roku}, madeLog: [licznik wyrobów z kolejnych dni], history: [{ year, season, rows, place }],
##   year: { year, n, sums: {id: punkty} }, points, place – ostatnio policzone (co godzinę, dla paska i fabuły) }.
##
## Komisja przyjeżdża w ostatni dzień każdej pory roku. Punkty gracza i sąsiadów z Kokoszkowa liczą się z prawdziwego stanu gospodarstwa,
## gospodarze z innych wsi mają punkty z danych i z każdym przeglądem są trochę lepsi. Nie ma kar: najgorszy wynik to dyplom na pamiątkę.
##
## Polecenia: joinLeague. Zdarzenia: leagueOpen, leagueJoined, leagueReview { season, year, rows, place, prize }, leagueYear { year, rows, place }.

const Deals := preload("res://sim/deals.gd")
const Processing := preload("res://sim/processing.gd")


static func handlers() -> Dictionary:
	return {"joinLeague": cmd_join}


static func _fail(error: Variant) -> Dictionary:
	return {"ok": false, "error": error}


static func cfg(data: Dictionary) -> Dictionary:
	return data.potega.league


## Plebiscyt gospodarstwa, jeśli już ogłoszony (inaczej null).
static func of(farm: Variant) -> Variant:
	return farm.league if farm is Dictionary and farm.get("league") is Dictionary else null


static func open(state: Dictionary, data: Dictionary, farm: Dictionary, events: Array) -> void:
	if of(farm) != null:
		return
	farm["league"] = {"joined": false, "smile": false, "reviews": 0.0, "medals": {"1": 0.0, "2": 0.0, "3": 0.0}, "titles": [], "swing": {},
		"madeLog": [0.0], "history": [], "year": null, "points": 0.0, "place": 0.0}
	refresh(state, data, farm)
	events.append({"type": "leagueOpen", "farmId": farm.id})


# ---------- punkty ----------

## Rodzaje hodowli i upraw, które gospodarstwo naprawdę prowadzi.
static func branches(data: Dictionary, farm: Dictionary) -> Array:
	var out := {}
	for a in farm.animals:
		out["hens"] = true
	for a in farm.get("livestock", []):
		out[str(a.species)] = true
	if not J.nz(farm.get("hives"), []).is_empty():
		out["bees"] = true
	if not J.nz(farm.get("trees"), []).is_empty():
		out["orchard"] = true
	for b in J.nz(farm.get("beds"), []):
		if J.truthy(b.get("crop")):
			out["garden" if J.truthy(b.get("garden")) else "field"] = true
	if Processing.active(farm) and not Processing.workshops(data, farm).is_empty():
		out["workshop"] = true
	return out.keys()


## Porządek 0–1: czystość i woda we wszystkich budynkach ze zwierzętami.
static func order(farm: Dictionary) -> float:
	var s := 0.0
	var n := 0.0
	for list in [farm.coops, J.nz(farm.get("buildings"), [])]:
		for b in list:
			if b.has("dirt"):
				s += 0.7 * (1.0 - clampf(float(b.dirt), 0.0, 1.0)) + 0.3 * clampf(float(J.nz(b.get("water"), 1.0)), 0.0, 1.0)
				n += 1.0
	return s / n if n > 0.0 else 0.0


## Wartość kategorii dla gospodarstwa na mapie: { kategoria: liczba }.
static func values(state: Dictionary, data: Dictionary, farm: Dictionary) -> Dictionary:
	var out := {"wealth": maxf(0.0, Ranking.farm_wealth(data, farm, state)), "variety": float(branches(data, farm).size()), "order": order(farm), "rep": float(farm.reputation)}
	if farm.get("region") is Dictionary:
		var t := 0.0
		for v in data.region.order:
			t += Deals.trust(farm, v)
		out["trust"] = t / float(data.region.order.size())
	if of(farm) != null:
		out["made"] = Processing.made_total(farm) - float(farm.league.madeLog[0])
	return out


static func _farm_points(state: Dictionary, data: Dictionary, farm: Dictionary) -> Dictionary:
	var v := values(state, data, farm)
	var out := {}
	for c in cfg(data).cats:
		if v.has(c.id):
			out[c.id] = J.round(float(c.max) * clampf(float(v[c.id]) / float(c.goal), 0.0, 1.0) * 10.0) / 10.0
		else:
			out[c.id] = float(cfg(data).neighbours[c.id])
	return out


static func _champion_points(data: Dictionary, L: Dictionary, c: Dictionary) -> Dictionary:
	var f := minf(float(cfg(data).growMax), 1.0 + float(c.grow) * float(L.reviews)) * (1.0 + float(J.nz(L.swing.get(c.id), 0.0)))
	var out := {}
	for cat in cfg(data).cats:
		out[cat.id] = minf(float(cat.max), J.round(float(c.pts[cat.id]) * f * 10.0) / 10.0)
	return out


static func _sum(pts: Dictionary) -> float:
	var s := 0.0
	for k in pts:
		s += float(pts[k])
	return J.round(s * 10.0) / 10.0


## Tabela plebiscytu: [{ id, name, where, icon, desc, me, pts: {kategoria}, total, place }] od najlepszego (przy remisie gracz jest wyżej).
static func table(state: Dictionary, data: Dictionary, farm: Dictionary) -> Array:
	var L: Dictionary = farm.league
	var rows: Array = []
	for f in state.farms:
		if J.truthy(f.get("bankrupt")):
			continue
		var me: bool = is_same(f, farm)
		rows.append({"id": f.id, "name": f.owner, "where": "Kokoszkowo", "icon": "🏡", "desc": "", "me": me, "pts": _farm_points(state, data, f)})
	var guests: Array = cfg(data).champions.duplicate()
	if J.truthy(L.smile):
		guests.append(cfg(data).guests.smile)
	for c in guests:
		rows.append({"id": c.id, "name": c.name, "where": c.where, "icon": c.icon, "desc": c.desc, "me": false, "pts": _champion_points(data, L, c)})
	for r in rows:
		r["total"] = _sum(r.pts)
	return _ranked(rows)


static func _ranked(rows: Array) -> Array:
	J.sort(rows, func(a: Dictionary, b: Dictionary) -> float:
		var d: float = b.total - a.total
		return d if d != 0.0 else float(int(b.me)) - float(int(a.me)))
	for i in rows.size():
		rows[i]["place"] = float(i + 1)
	return rows


static func my_row(rows: Array) -> Dictionary:
	return J.find(rows, func(r: Dictionary) -> bool: return r.me)


## Kategoria, w której najwięcej brakuje do kompletu – podpowiedź dla gracza i zarządcy.
static func weakest(data: Dictionary, pts: Dictionary) -> Dictionary:
	var best: Dictionary = cfg(data).cats[0]
	for c in cfg(data).cats:
		if float(c.max) - float(pts[c.id]) > float(best.max) - float(pts[best.id]):
			best = c
	return best


static func refresh(state: Dictionary, data: Dictionary, farm: Dictionary) -> void:
	var me := my_row(table(state, data, farm))
	farm.league.points = me.total
	farm.league.place = me.place


# ---------- polecenia i czas ----------

static func cmd_join(state: Dictionary, data: Dictionary, farm: Dictionary, _cmd: Dictionary) -> Dictionary:
	var L: Variant = of(farm)
	if L == null:
		return _fail("leagueClosed")
	if J.truthy(L.joined):
		return _fail("alreadyJoined")
	L.joined = true
	refresh(state, data, farm)
	return {"ok": true, "events": [{"type": "leagueJoined", "farmId": farm.id, "place": L.place}]}


## Ile dni do najbliższego przeglądu (0 = dziś).
static func days_left(state: Dictionary, data: Dictionary) -> float:
	var cal := GameTime.calendar_of(state.time.minute, data)
	var left: float = float(data.balance.time.daysPerSeason) - float(cal.dayInSeason)
	if left == 0.0 and GameTime.minute_of_day(state.time.minute, data) >= float(cfg(data).hour) * 60.0:
		return float(data.balance.time.daysPerSeason)
	return left


static func _review(state: Dictionary, data: Dictionary, farm: Dictionary, cal: Dictionary, events: Array) -> void:
	var L: Dictionary = farm.league
	var rows := table(state, data, farm)
	var me := my_row(rows)
	var place := int(me.place)
	var prize: Variant = cfg(data).prizes[place - 1] if place <= cfg(data).prizes.size() else null
	if prize != null:
		L.medals[str(place)] = float(L.medals[str(place)]) + 1.0
		Economy.earn(farm, float(prize.cash), "prizes")
		farm.reputation = clampf(float(farm.reputation) + float(prize.rep), 0.0, 100.0)
	L.reviews += 1.0
	# sumy roczne
	if L.year == null or not J.eq(L.year.year, cal.year):
		L.year = {"year": cal.year, "n": 0.0, "sums": {}}
	L.year.n += 1.0
	for r in rows:
		L.year.sums[r.id] = J.round((float(J.nz(L.year.sums.get(r.id), 0.0)) + r.total) * 10.0) / 10.0
	var short: Array = rows.map(func(r: Dictionary) -> Dictionary: return {"id": r.id, "name": r.name, "icon": r.icon, "me": r.me, "total": r.total})
	L.history.append({"year": cal.year, "season": cal.season.id, "rows": short, "place": me.place, "total": me.total})
	if L.history.size() > 8:
		L.history.pop_front()
	events.append({"type": "leagueReview", "farmId": farm.id, "season": cal.season.id, "year": cal.year, "rows": rows.duplicate(true), "place": me.place, "prize": prize})
	if cal.season.id == data.balance.time.seasons[-1].id:
		_year_end(data, farm, rows, events)
	# nowa pora roku: rywale mają lepsze i gorsze miesiące
	for c in cfg(data).champions + cfg(data).guests.values():
		L.swing[c.id] = J.round((SimRng.random(state.region) * 2.0 - 1.0) * float(cfg(data).swing) * 1000.0) / 1000.0
	refresh(state, data, farm)


## Koniec zimy: tytuł Gospodarza Roku dla najlepszej sumy punktów z przeglądów.
static func _year_end(data: Dictionary, farm: Dictionary, rows: Array, events: Array) -> void:
	var L: Dictionary = farm.league
	var Y: Dictionary = cfg(data).year
	if float(L.year.n) < float(Y.minReviews):
		return
	var out: Array = rows.map(func(r: Dictionary) -> Dictionary:
		return {"id": r.id, "name": r.name, "icon": r.icon, "where": r.where, "me": r.me, "total": float(L.year.sums[r.id])})
	_ranked(out)
	var me := my_row(out)
	if int(me.place) == 1:
		L.titles.append(L.year.year)
		Economy.earn(farm, float(Y.cash), "prizes")
		farm.reputation = clampf(float(farm.reputation) + float(Y.rep), 0.0, 100.0)
		if L.titles.size() == 1:
			if farm.get("mods") == null:
				farm["mods"] = []
			farm.mods.append_array(Y.mods.duplicate(true))
	events.append({"type": "leagueYear", "farmId": farm.id, "year": L.year.year, "rows": out, "place": me.place, "first": L.titles.size() == 1})


## Co minutę (z glory.gd).
static func league_minute(state: Dictionary, data: Dictionary, farm: Dictionary, events: Array, mod: float) -> void:
	var L: Variant = of(farm)
	if L == null:
		return
	if mod == 0.0:
		L.madeLog.append(Processing.made_total(farm))
		while L.madeLog.size() > int(cfg(data).madeDays):
			L.madeLog.pop_front()
	if fmod(mod, 60.0) == 0.0:
		refresh(state, data, farm)
	if mod == float(cfg(data).hour) * 60.0 and J.truthy(L.joined):
		var cal := GameTime.calendar_of(state.time.minute, data)
		if float(cal.dayInSeason) == float(data.balance.time.daysPerSeason):
			_review(state, data, farm, cal, events)
