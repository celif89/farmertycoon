class_name SaveGame
extends RefCounted
## Zapis i wczytanie gry (czysty JSON – o miejsce zapisu dba UI) – odpowiednik src/sim/save.js.
## Każda zmiana struktury stanu = nowa wersja + migracja poniżej.
##
## Różnice względem JS (GDScript nie ma wyjątków, a symulacja nie czyta zegara):
## - Błąd (uszkodzony plik, za nowa wersja…) to słownik {"error": "opis po polsku"} zamiast `throw new Error`.
##   deserialize_save i migrate_v1to_v2 zwracają go zamiast zapisu – sprawdzaj `save.has("error")`.
## - serialize_save nie wpisuje sam daty zapisu: `savedAt` podaje wołający w `extra`
##   (np. Game: `{"savedAt": Time.get_datetime_string_from_system(true) + "Z"}`); trafia wtedy na drugie miejsce,
##   jak w JS. Bez niego pole `savedAt` jest pominięte (gra go nie czyta).

const VARIANT_TO_BREED := {"white": "white", "brown": "brown", "speckled": "speckled", "ginger": "brown", "black": "black", "red": "brown"}


static func _err(msg: String) -> Dictionary:
	return {"error": msg}


## JS: serializeSave(state, extra = {}) → JSON.stringify({ version, savedAt, state, ...extra })
static func serialize_save(state: Dictionary, extra = {}) -> String:
	return J.stringify(save_data(state, extra))


## Zawartość zapisu jako słownik (autozapis w Godocie zamienia go na tekst po kawałku – game/save_job.gd).
static func save_data(state: Dictionary, extra = {}) -> Dictionary:
	var out := {"version": SimState.SAVE_VERSION}
	if extra != null and extra.has("savedAt"):
		out["savedAt"] = extra.savedAt
	out["state"] = state
	if extra != null:
		J.assign(out, extra)
	return out


## Odczytuje zapis (tekst albo słownik) i migruje go do bieżącej wersji.
## Zwraca {"error": "…"} z czytelnym komunikatem, gdy plik jest uszkodzony.
static func deserialize_save(text, data: Dictionary) -> Variant:
	var save: Variant = text
	if typeof(text) == TYPE_STRING:
		save = J.parse_json(text)
		if save == null and text.strip_edges() != "null":
			return _err("Plik zapisu jest uszkodzony (to nie jest poprawny JSON).")
	if save == null or typeof(save) != TYPE_DICTIONARY or not J.truthy(save.get("state")):
		return _err("To nie jest plik zapisu tej gry.")
	if not J.is_number(save.get("version")):
		return _err("Zapis nie ma numeru wersji.")
	if save.version > SimState.SAVE_VERSION:
		return _err("Zapis pochodzi z nowszej wersji gry.")
	if save.version == 1.0:
		save = migrate_v1to_v2(save, data)
		if save.has("error"):
			return save
	if save.version == 2.0:
		save = migrate_v2to_v3(save, data)
	if save.version == 3.0:
		save = migrate_v3to_v4(save, data)
	if save.version == 4.0:
		save = migrate_v4to_v5(save)
	if save.version == 5.0:
		save = migrate_v5to_v6(save, data)
	if save.version == 6.0:
		save = migrate_v6to_v7(save)
	if save.version == 7.0:
		save = migrate_v7to_v8(save, data)
	var s: Dictionary = save.state
	if typeof(s.get("farms")) != TYPE_ARRAY or not J.truthy(s.get("time")) or not J.truthy(s.get("market")):
		return _err("Zapis jest niekompletny.")
	# pojemność to twardy limit (etap 5.1): nadwyżka ze starego zapisu → inny budynek albo tymczasowy kojec;
	# UI pokazuje to graczowi po wczytaniu (farm.holdingNotice)
	for farm in s.farms:
		var held: Variant = Capacity.enforce_capacity(s, data, farm)
		if J.truthy(held):
			farm["holdingNotice"] = held
	return save


## { ...save, version, state, migratedFrom } – nowy słownik (klucze zapisu w tej samej kolejności co w JS).
static func _next(save: Dictionary, version: float, s: Dictionary, migrated_from: Variant) -> Dictionary:
	return J.merged(save, {"version": version, "state": s, "migratedFrom": migrated_from})


## Object.assign(target, { ...defaults, ...target }) – brakujące pola dopisane na końcu, istniejące bez zmian.
static func _add_missing(target: Dictionary, defaults: Dictionary) -> void:
	for k in J.keys(defaults):
		if not target.has(k):
			target[k] = defaults[k]


## Etap 1 → etap 2: jeden gracz (state.player) staje się gospodarstwem farm1,
## a gospodarstwa komputerowe, rynek i zdarzenia dostają świeży stan.
static func migrate_v1to_v2(save, data: Dictionary) -> Variant:
	var old: Dictionary = save.state
	if not J.truthy(old.get("player")) or typeof(old.get("hens")) != TYPE_ARRAY or typeof(old.get("coops")) != TYPE_ARRAY:
		return _err("Zapis z etapu 1 jest niekompletny.")
	var fresh: Dictionary = SimState.create_new_game(data, {"seed": old.get("seed")})
	var farm: Dictionary = J.find(fresh.farms, func(f): return J.eq(f.ownerType, "player"))
	var s := fresh
	s["seed"] = old.get("seed")
	s["rng"] = old.get("rng")
	s["time"] = {"minute": old.time.minute}
	s["nextId"] = maxf(old.nextId, fresh.nextId) + 100.0
	farm["cash"] = old.player.cash
	farm["inventory"] = {"egg": J.nz(old.player.inventory.get("egg"), 0.0), "feed": J.nz(old.player.inventory.get("feed"), 0.0)}
	var slots: Array = data.map.plots[farm.plotId].slots
	var slot: Variant = slots[0].id
	var coops: Array = []
	for i in old.coops.size():
		var c: Dictionary = old.coops[i]
		var sl: Variant = J.at(slots, i)
		var nest: Array = []
		for m in c.nest:
			nest.append({"laidAt": m, "fertile": false, "candled": false})
		coops.append({
			"id": c.id,
			"slotId": sl.id if sl != null else slot,
			"level": 1.0,
			"nest": nest,
			"feeder": c.get("feeder"),
			"insulated": false,
			"sickUntil": 0.0,
			"frostUntil": 0.0,
		})
	farm["coops"] = coops
	var animals: Array = []
	for h in old.hens:
		animals.append({
			"id": h.id, "name": h.get("name"), "coopId": h.get("coopId"), "sex": "hen", "stage": "adult",
			"ageDays": data.balance.hens.boughtAgeDays + floorf(old.time.minute / data.balance.time.minutesPerDay),
			"variant": h.get("variant"), "motherId": null, "fedToday": h.get("fedToday"), "hungryDays": h.get("hungryDays"),
			"layAt": h.get("layAt"), "activity": "out", "brood": null,
		})
	farm["animals"] = animals
	var st: Dictionary = J.nz(old.get("stats"), {})
	J.assign(farm.stats, {
		"eggsLaid": J.nz(st.get("eggsLaid"), 0.0), "eggsCollected": J.nz(st.get("eggsCollected"), 0.0), "eggsSpoiled": J.nz(st.get("eggsSpoiled"), 0.0),
		"eggsSoldShop": J.nz(st.get("eggsSold"), 0.0), "feedBought": J.nz(st.get("feedBought"), 0.0), "hensBought": J.nz(st.get("hensBought"), 0.0),
		"moneyEarned": J.nz(st.get("moneyEarned"), 0.0), "moneySpent": J.nz(st.get("moneySpent"), 0.0),
	})
	# statystyki i Księga kur zbudują się od nowa w migracji do wersji 3
	s.erase("playerStats")
	farm["book"] = {}
	# cele z etapu 1 (6 kur) przechodzą dalej
	var old_goals: Variant = old.get("goals")
	var completed: Variant = old_goals.get("completed") if old_goals != null else null
	farm.goals["completed"] = J.nz(completed, []).duplicate()
	# trochę PD za dotychczasową pracę, żeby weteran nie zaczynał od zera
	Progression.add_xp_raw(data, farm, minf(150.0, J.nz(st.get("eggsCollected"), 0.0) * data.progression.xp.eggCollected), "migration")
	return _next(save, 2.0, s, 1.0)


## Etap 2 → etap 3: kurniki dostają pozycję na siatce, wodę i czystość; kury – rasę;
## dochodzą działki, zamówienia, Księga kur i statystyki gracza.
static func migrate_v2to_v3(save, data: Dictionary) -> Variant:
	var s: Dictionary = save.state
	s["version"] = 3.0
	if s.get("land") == null:
		s["land"] = Land.create_land_state()
	if s.get("orders") == null:
		s["orders"] = {"active": [], "nextId": 1.0}
	var fresh := not J.truthy(s.get("playerStats"))
	if s.get("playerStats") == null:
		s["playerStats"] = Stats.create_stats_state()
	for farm in s.farms:
		s.land.owners[farm.plotId] = farm.id
		farm["inventory"] = J.merged({"egg": 0.0, "eggPremium": 0.0, "eggGolden": 0.0, "feed": 0.0}, farm.inventory)
		if farm.get("helper") == null:
			farm["helper"] = null
		if farm.get("book") == null:
			farm["book"] = {}
		for k in ["ordersDone", "ordersFailed", "rareHatched", "careTasks"]:
			farm.stats[k] = J.nz(farm.stats.get(k), 0.0)
		var plot: Dictionary = data.map.plots[farm.plotId]
		for c in farm.coops:
			if not c.has("x"):
				var slot: Variant = J.find(plot.slots, func(sl): return J.eq(sl.id, c.get("slotId")))
				if slot == null:
					slot = plot.slots[0]
				J.assign(c, {"plotId": farm.plotId, "x": slot.x, "z": slot.z, "rot": 0.0})
			c.erase("slotId")
			c["water"] = J.nz(c.get("water"), 1.0)
			c["dirt"] = J.nz(c.get("dirt"), 0.0)
		for a in farm.animals:
			if not J.truthy(a.get("breed")):
				a["breed"] = J.nz(VARIANT_TO_BREED.get(a.get("variant")), "white")
			a.erase("variant")
			a["origin"] = J.nz(a.get("origin"), "start")
			a["homegrown"] = J.nz(a.get("homegrown"), false)
			a["fatherId"] = J.nz(a.get("fatherId"), null)
			if J.eq(a.get("stage"), "adult"):
				var day := floorf(s.time.minute / data.balance.time.minutesPerDay) + 1.0
				if farm.book.get(a.breed) == null:
					farm.book[a.breed] = {"firstDay": day, "count": 0.0}
				farm.book[a.breed].count += 1.0
			if J.truthy(a.get("brood")):
				var eggs: Array = []
				for e in a.brood.eggs:
					eggs.append(J.merged({"breed": a.breed, "sire": "brown" if J.truthy(e.get("fertile")) else null, "motherId": null, "fatherId": null}, e))
				a.brood["eggs"] = eggs
		for c in farm.coops:
			var mother: Variant = J.find(farm.animals, func(a): return J.eq(a.get("coopId"), c.id) and J.eq(a.get("sex"), "hen"))
			var breed: Variant = mother.get("breed") if mother != null else null
			var nest: Array = []
			for e in c.nest:
				nest.append(J.merged({"breed": J.nz(breed, "white"), "sire": "brown" if J.truthy(e.get("fertile")) else null, "motherId": null, "fatherId": null}, e))
			c["nest"] = nest
		var inc_eggs: Array = []
		for e in farm.incubator.eggs:
			inc_eggs.append(J.merged({"breed": "white", "sire": "brown" if J.truthy(e.get("fertile")) else null}, e))
		farm.incubator["eggs"] = inc_eggs
		if J.eq(farm.get("ownerType"), "player") and fresh:
			for a in farm.animals:
				Stats.register_animal(s, data, farm, a)
	return _next(save, 3.0, s, J.nz(save.get("migratedFrom"), 2.0))


## Etap 3 → etap 4: dochodzą pole, łąki, obory, chlewiki, maszyny, pogoda i miasteczko.
## Jeden pomocnik (farm.helper) staje się listą pomocników z grafikiem.
static func migrate_v3to_v4(save, data: Dictionary) -> Variant:
	var s: Dictionary = save.state
	s["version"] = 4.0
	if s.get("weather") == null:
		s["weather"] = Weather.create_weather_state()
	if s.get("town") == null:
		s["town"] = Town.create_town_state(data)
	for farm in s.farms:
		farm["inventory"] = J.merged(SimState.empty_inventory(), farm.inventory)
		var fresh: Dictionary = SimState.farming_fields()
		for k in J.keys(fresh):
			if not farm.has(k):
				farm[k] = fresh[k]
		var old: Variant = farm.get("helper")
		if J.truthy(old) and farm.helpers.size() == 0:
			var base: float = data.balance.helper.startSkill
			var skill := maxf(base, J.nz(old.get("skill"), base))
			var tasks: Variant = old.get("tasks")
			var buy_feed: Variant = tasks.get("buyFeed") if tasks != null else null
			var h := {
				"name": old.get("name"),
				"skills": {"poultry": skill, "barn": base - 0.1, "field": base - 0.1, "machines": base - 0.15},
				# dawne zadania (karmienie, jajka, woda) = kury rano i po południu
				"schedule": {"morning": "poultry", "afternoon": "poultry"},
				"buyFeed": J.truthy(J.nz(buy_feed, old.get("buyFeed"))),
				"hiredDay": J.nz(old.get("hiredDay"), 1.0),
				"absentToday": J.truthy(old.get("absentToday")),
				"absentReason": J.nz(old.get("absentReason"), ""),
				"daysWorked": J.nz(old.get("daysWorked"), 0.0),
				"satisfaction": data.balance.helper.satisfaction.start,
				"wage": 0.0,
			}
			h["wage"] = Helpers.expected_wage(data, h)
			farm.helpers.append(h)
		farm.erase("helper")
	if not J.truthy(s.weather.get("today")):
		Weather.ensure_weather(s, data)
	return _next(save, 4.0, s, J.nz(save.get("migratedFrom"), 3.0))


## Etap 4 → etap 4.1: zwierzęta gospodarskie wiedzą, gdzie są (budynek / wybieg / łąka) i chodzą
## ścieżkami; ciągnik wie, gdzie stoi, i dojeżdża drogami. Po wczytaniu wszyscy są w budynkach
## (rano sami wyjdą), a ciągnik stoi na podwórku. Rozpoczęte prace maszynowe liczą dojazd od nowa.
static func migrate_v4to_v5(save) -> Variant:
	var s: Dictionary = save.state
	s["version"] = 5.0
	for farm in s.farms:
		for a in J.nz(farm.get("livestock"), []):
			a["place"] = "inside"
			a["trip"] = null
		farm.erase("herdNext")
		var machines: Variant = farm.get("machines")
		var tr: Variant = machines.get("tractor") if machines != null else null
		if J.truthy(tr):
			tr["at"] = null
			tr["trip"] = null
		var work: Variant = farm.get("work")
		var queue: Variant = work.get("queue") if work != null else null
		for t in J.nz(queue, []):
			if not J.eq(t.get("method"), "machine"):
				continue
			t["travel"] = null
			t["travelLeft"] = 0.0
	return _next(save, 5.0, s, J.nz(save.get("migratedFrom"), 4.0))


## Etap 4.x → etap 5: drabina poziomów zamienia się w drzewko rozwoju. Stara gra = start „Kurnik”;
## gospodarz dostaje te szczeble, których funkcje miał już odblokowane na swoim poziomie
## (wg starej drabiny progression.json → legacyUnlocks), razem z poprzednimi szczeblami tej gałęzi.
static func migrate_v5to_v6(save, data: Dictionary) -> Variant:
	var s: Dictionary = save.state
	s["version"] = 6.0
	for farm in s.farms:
		var owned: Variant = Progression.legacy_rungs(data, farm.level)
		farm["development"] = {"start": "kurnik", "points": 0.0, "owned": owned}
		if farm.get("mods") == null:
			farm["mods"] = []
		_add_missing(farm, SimState.stage5_farm_fields())
	_add_missing(s, SimState.stage5_state_fields())
	# nowe towary na targu (warzywa z ogródka, owoce, miody)
	var fresh: Dictionary = Market.create_market_state(data)
	for e in J.entries(fresh.items):
		if not J.truthy(s.market.items.get(e[0])):
			s.market.items[e[0]] = e[1]
	return _next(save, 6.0, s, J.nz(save.get("migratedFrom"), 5.0))


## Etap 5 → etap 5.1: tymczasowy kojec i nowe pola etapu 5.1 (state.js → stage51FarmFields / stage51StateFields).
## Przepełnione budynki naprawia enforceCapacity w deserializeSave (przy każdym wczytaniu).
static func migrate_v6to_v7(save) -> Variant:
	var s: Dictionary = save.state
	s["version"] = 7.0
	for farm in s.farms:
		_add_missing(farm, SimState.stage51_farm_fields())
	_add_missing(s, SimState.stage51_state_fields())
	return _next(save, 7.0, s, J.nz(save.get("migratedFrom"), 6.0))


## Etap 5.1 (część 2) → zapis v8: stragan dla każdego towaru (stall.goods/prices/animals zamiast stall.egg/price),
## automatyczna sprzedaż, nowe towary na targu (zwierzęta) i pozostałe pola etapu 5.1 (stage51FarmFields).
static func migrate_v7to_v8(save, data: Dictionary) -> Variant:
	var s: Dictionary = save.state
	s["version"] = 8.0
	for farm in s.farms:
		var old: Dictionary = J.nz(farm.get("stall"), {})
		if not J.truthy(old.get("goods")):
			var st: Dictionary = Goods.empty_stall()
			if old.get("egg") != null and old.egg > 0.0:
				st.goods["egg"] = old.egg
			if old.get("price") != null:
				st.prices["egg"] = old.price
			farm["stall"] = st
		_add_missing(farm, SimState.stage51_farm_fields())
		# pomocnicy: grafik rano/po południu → godziny, zadania i rewir (helpers.js → normalizeHelper)
		for h in J.nz(farm.get("helpers"), []):
			Helpers.normalize_helper(data, farm, h)
	_add_missing(s, SimState.stage51_state_fields())
	var fresh: Dictionary = Market.create_market_state(data)
	for e in J.entries(fresh.items):
		if not J.truthy(s.market.items.get(e[0])):
			s.market.items[e[0]] = e[1]
	return _next(save, 8.0, s, J.nz(save.get("migratedFrom"), 7.0))
