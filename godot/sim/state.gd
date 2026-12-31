class_name SimState
extends RefCounted
## Tworzenie stanu gry – odpowiednik src/sim/state.js. Stan to zwykły słownik JSON (bez klas i funkcji).
##
## state = {
##   version, seed, rng, time: { minute }, nextId,
##   settings: { difficulty },
##   farms: [ farm ],      // gracz + boty – identyczna struktura
##   market, events, gossip,
##   land: { owners, auction },   // działki (land.gd)
##   orders: { active, nextId },  // zamówienia mieszkańców (orders.gd)
##   playerStats: { ... },        // statystyki gracza (stats.gd)
##   weather: { today, ahead, ... }, // pogoda i prognoza (farming/weather.gd)
##   town: { grain, pigPrice, ... }, // miasteczko: skup zboża i żywca (farming/town.gd)
## }

const SAVE_VERSION := 8.0


static func next_id(state: Dictionary, prefix) -> String:
	var id := J.str(prefix) + J.str(state.nextId)
	state.nextId += 1.0
	return id


# ---------- wyszukiwanie ----------
static func find_farm(state: Dictionary, farm_id) -> Variant:
	return J.find(state.farms, func(f): return J.eq(f.id, farm_id))


static func player_farm(state: Dictionary) -> Variant:
	var f: Variant = J.find(state.farms, func(x): return J.eq(x.get("ownerType"), "player"))
	return f if f != null else J.at(state.farms, 0)


static func find_coop(farm, coop_id) -> Variant:
	if farm == null:
		return null
	return J.find(farm.coops, func(c): return J.eq(c.id, coop_id))


static func locate_coop(state: Dictionary, coop_id) -> Dictionary:
	for farm in state.farms:
		var coop: Variant = find_coop(farm, coop_id)
		if coop != null:
			return {"farm": farm, "coop": coop}
	return {"farm": null, "coop": null}


static func find_animal(farm, animal_id) -> Variant:
	if farm == null:
		return null
	return J.find(farm.animals, func(a): return J.eq(a.id, animal_id))


static func coop_animals(farm, coop_id) -> Array:
	return farm.animals.filter(func(a): return J.eq(a.get("coopId"), coop_id))


## Dorosłe kury (bez kogutów i piskląt).
static func adult_hens(farm, coop_id) -> Array:
	return farm.animals.filter(func(a): return a.get("stage") == "adult" and a.get("sex") == "hen" and (not J.truthy(coop_id) or J.eq(a.get("coopId"), coop_id)))


static func coop_level_def(data: Dictionary, coop) -> Variant:
	return J.at(data.buildings.coop.levels, int(coop.level) - 1) if coop.level >= 1.0 else null


## Miejsca w kurniku: dorosłe kury i pisklęta (etap 5.1 – pisklę kiedyś dorośnie, więc jego miejsce jest zajęte;
## dawniej sklep sprzedawał kury „na miejsca piskląt” i kurnik się przepełniał). Kogut ma własną grzędę.
static func coop_occupancy(farm, coop_id) -> float:
	var n := 0.0
	for a in farm.animals:
		if J.eq(a.get("coopId"), coop_id) and (a.get("stage") == "chick" or (a.get("stage") == "adult" and a.get("sex") == "hen")):
			n += 1.0
	return n


static func coop_has_room(farm, coop, data: Dictionary) -> bool:
	return coop_occupancy(farm, coop.id) < coop_level_def(data, coop).capacity


static func total_capacity(farm, data: Dictionary) -> float:
	var s := 0.0
	for c in farm.coops:
		s += coop_level_def(data, c).capacity
	return s


static func roosters_in(farm, coop_id) -> Array:
	return farm.animals.filter(func(a): return J.eq(a.get("coopId"), coop_id) and a.get("sex") == "rooster" and a.get("stage") == "adult")


# ---------- tworzenie ----------
static func _random_name(state: Dictionary, data: Dictionary, farm, sex) -> String:
	var kind: Dictionary = data.animals.rooster if sex == "rooster" else data.animals.hen
	var used := {}
	for h in farm.animals:
		used[J.str(h.get("name"))] = true
	var free: Array = kind.names.filter(func(n): return not used.has(n))
	if free.size() > 0:
		return SimRng.pick(state, free)
	return J.str(SimRng.pick(state, kind.names)) + " " + J.str(state.nextId)


## Opcja z obiektu rozkładanego w JS: brak (albo null) → wartość domyślna.
static func _opt(opts: Variant, key: String, def: Variant) -> Variant:
	if opts == null:
		return def
	var v: Variant = opts.get(key)
	return def if v == null else v


## Kura, kogut albo pisklę.
## origin – skąd: 'start' | 'shop' | 'hatch' | 'collector' | 'order' | 'gift' (fabuła, tylko Godot)
static func create_animal(state: Dictionary, data: Dictionary, farm, coop_id, opts: Dictionary = {}) -> Dictionary:
	var sex: Variant = _opt(opts, "sex", "hen")
	var stage: Variant = _opt(opts, "stage", "adult")
	var age_days: Variant = _opt(opts, "ageDays", data.balance.hens.boughtAgeDays)
	var mother_id: Variant = opts.get("motherId")
	var father_id: Variant = opts.get("fatherId")
	var breed: Variant = opts.get("breed")
	var origin: Variant = _opt(opts, "origin", "shop")
	var pool: Array = data.animals.rooster.variants if sex == "rooster" else data.animals.hen.variants
	# kolejność jak w JS: id, potem imię (losowanie), potem rasa (losowanie)
	var id := next_id(state, "chick" if stage == "chick" else ("rooster" if sex == "rooster" else "hen"))
	var name: String = "Pisklę" if stage == "chick" else _random_name(state, data, farm, sex)
	var animal := {
		"id": id,
		"name": name,
		"coopId": coop_id,
		"sex": sex,
		"stage": stage,
		"ageDays": age_days,
		"breed": breed if breed != null else SimRng.pick(state, pool),
		"homegrown": origin == "hatch",
		"origin": origin,
		"motherId": mother_id,
		"fatherId": father_id,
		"fedToday": false,
		"hungryDays": 0.0,
		"layAt": null, # minuta doby, o której kura zniesie dziś jajko (null = dziś nie)
		"activity": "out", # out | toNest | nesting | sleeping | brooding | roof
		"brood": null, # { eggs: [{ fertile, breed, sire }], since, hatchAt } – kwoka
	}
	farm.animals.append(animal)
	if stage != "chick":
		Breeds.record_in_book(state, data, farm, animal.breed)
	Stats.register_animal(state, data, farm, animal)
	return animal


## Usuwa zwierzę ze stada (sprzedaż, lis, zamówienie...) i porządkuje odwołania.
const LOSS_REASONS := ["fox", "marten", "disease", "hunger", "age", "escaped", "died", "cold", "old", "sick", "winter", "weak"]


## Licznik strat zwierząt (scenariusz „Zima stulecia”, statystyki): sprzedaż się nie liczy.
static func count_loss(farm, reason) -> void:
	if J.includes(LOSS_REASONS, reason):
		farm.stats["animalsLost"] = J.nz(farm.stats.get("animalsLost"), 0.0) + 1.0


static func remove_animal(state: Dictionary, data: Dictionary, farm, animal, reason, price = 0.0) -> void:
	count_loss(farm, reason)
	farm.animals = farm.animals.filter(func(x): return not is_same(x, animal))
	for x in farm.animals:
		if J.eq(x.get("motherId"), animal.id):
			x["motherId"] = null
	Stats.animal_gone(state, data, farm, animal, reason, price)


## Dorosłe pisklę: płeć i imię (rasa jest od wyklucia).
static func grow_up_chick(state: Dictionary, data: Dictionary, farm, chick) -> Dictionary:
	var rooster: bool = SimRng.random(state) < data.balance.hens.roosterShare
	chick["sex"] = "rooster" if rooster else "hen"
	chick["stage"] = "adult"
	chick["name"] = _random_name(state, data, farm, chick.sex)
	var is_new: Variant = Breeds.record_in_book(state, data, farm, chick.get("breed"))
	return {"chick": chick, "isNew": is_new}


## Kurnik stoi na działce w punkcie (x, z) z obrotem rot (0..3 × 90°).
static func create_coop(state: Dictionary, plot_id, x, z, rot = 0.0, level = 1.0) -> Dictionary:
	return {
		"id": next_id(state, "coop"),
		"plotId": plot_id,
		"x": x,
		"z": z,
		"rot": rot,
		"level": level,
		"nest": [], # jajka w gnieździe: { laidAt, fertile, candled, breed, sire }
		"feeder": 0.0, # porcje paszy
		"water": 1.0, # poidło 0..1
		"dirt": 0.0, # brud 0..1
		"insulated": false,
		"sickUntil": 0.0,
		"frostUntil": 0.0,
	}


## Magazyn gospodarstwa: jajka, pasza i (od etapu 4) płody, mleko, nawozy, paliwo.
static func empty_inventory() -> Dictionary:
	return {
		"egg": 0.0, "eggPremium": 0.0, "eggGolden": 0.0, "feed": 0.0,
		"wheat": 0.0, "barley": 0.0, "potato": 0.0, "cabbage": 0.0, "pumpkin": 0.0, "silage": 0.0, "hay": 0.0, "straw": 0.0,
		"milk": 0.0, "manure": 0.0, "fertilizer": 0.0, "fuel": 0.0,
	}


## Pola etapu 4 (pole, obora, maszyny, pomocnicy) – też dla migracji starych zapisów.
static func farming_fields() -> Dictionary:
	return {
		"helpers": [], # pomocnicy ze wsi (helpers.gd)
		"beds": [], # zagony (farming/fields.gd)
		"meadows": [], # łąki: { plotId, grass, cuts, year }
		"buildings": [], # obory, chlewiki, stodoły, spichlerze, piwniczki
		"livestock": [], # krowy, byki, cielęta, świnie (farming/livestock.gd)
		"machines": Machines.create_machines_state(),
		"work": Work.create_work_state(), # kolejka prac polowych
		"milk": [], # partie mleka { l, q, at }
		"pumpkins": [], # wagi dyń w magazynie
		"spoilAcc": {},
		"dairyReserve": 0.0,
		"insurance": null,
		"grazeShare": 0.0,
		"fliesUntil": 0.0,
	}


## Pola gospodarstwa z etapu 5 (ogródek, króliki, pasieka, sad) – też dla migracji starych zapisów.
static func stage5_farm_fields() -> Dictionary:
	return {
		"trees": [], # sad (branches/orchard.gd)
		"hives": [], # rodziny pszczele (branches/apiary.gd)
		"features": [], # cechy działki ze świata: staw, stary sad, skraj lasu, kwietna łąka, ruina stodoły
		"honeyTypes": {}, # zebrane rodzaje miodu → słoiki (Księga miodów)
		"pollination": 0.0,
		"swarm": null,
		"scraps": null, # resztki od sąsiadów (start Świnka)
		"stand": null, # stoisko przy drodze { items, earned }
		"slugGuardUntil": 0.0,
	}


## Pola gospodarstwa z etapu 5.1 (zapis v7–v8). Nowe pola etapu 5.1 dopisuj TU – migracje v6→v7 i v7→v8 (save.gd)
## i nowa gra biorą je stąd (istniejące pola zapisu mają pierwszeństwo).
static func stage51_farm_fields() -> Dictionary:
	return {
		"holding": [], # tymczasowy kojec (capacity.gd, holding.gd) – zwierzęta, które nie zmieściły się w budynkach
		"autoSell": {}, # automatyczna sprzedaż nadwyżek (trade.gd): { towar: { keep, to: 'skup' | 'market' } }
		"auto": {}, # sprzęt automatyzujący ogródka / pola / pasieki (automation.gd): { garden: { dripLine: true } }; kurniki i budynki mają własne .auto
		"actions": null, # pomiar rutyny (automation.gd → countAction)
	}


## Pola całej gry z etapu 5.1 (zapis v7) – jak wyżej.
static func stage51_state_fields() -> Dictionary:
	return {}


## Pola całej gry z etapu 5 (świat z ziarna, tryb, scenariusz).
static func stage5_state_fields() -> Dictionary:
	return {
		"scenario": null, # scenariusz (scenarios.gd) albo null
		"world": null, # świat z kodu wsi (worldgen.gd); null = klasyczne Kokoszkowo (stare zapisy, testy)
		"mode": {"type": "free", "scenario": null}, # free | scenario | sandbox
	}


static func _empty_stats() -> Dictionary:
	return {
		"eggsLaid": 0.0, "eggsCollected": 0.0, "eggsSpoiled": 0.0, "eggsSoldShop": 0.0, "eggsSoldMarket": 0.0, "eggsSoldWholesale": 0.0,
		"feedBought": 0.0, "feedUsedPortions": 0.0, "hensBought": 0.0, "hensLost": 0.0, "chicksHatched": 0.0, "animalsSold": 0.0,
		"moneyEarned": 0.0, "moneySpent": 0.0, "weekMarketSold": 0.0, "ordersDone": 0.0, "ordersFailed": 0.0, "rareHatched": 0.0, "careTasks": 0.0,
	}


static func create_farm(state: Dictionary, data: Dictionary, opts: Dictionary) -> Dictionary:
	var owner: Variant = opts.get("owner")
	var feed: Variant = _opt(opts, "feed", 3.0)
	var farm := {
		"id": opts.get("id"), "name": opts.get("name"), "owner": owner, "ownerShort": J.nz(opts.get("ownerShort"), owner),
		"ownerType": opts.get("ownerType"), # 'player' | 'ai' (w etapie 6: 'remote')
		"profile": opts.get("profile"), "color": opts.get("color"), "plotId": opts.get("plotId"), "cash": opts.get("cash"),
		"inventory": J.merged(empty_inventory(), {"feed": feed}),
		"coops": [],
		"animals": [],
		"upgrades": {"candler": false, "fenceUpgrade": false, "incubator": false},
		"vaccinatedUntil": 0.0,
		"incubator": {"eggs": [], "hatchAt": 0.0},
		"stall": Goods.empty_stall(), # etap 5.1: { goods: { towar: ilość }, prices: { towar: cena|null }, animals: { towar: [id] } }
		"book": {}, # Księga zwierząt: breedId → { firstDay, count } (kury, krowy, świnie)
	}
	J.assign(farm, farming_fields())
	J.assign(farm, stage5_farm_fields())
	J.assign(farm, stage51_farm_fields())
	J.assign(farm, {
		"reputation": data.balance.reputation.start,
		"xp": 0.0, "level": 1.0, "skillPoints": 0.0, "skills": [], "firsts": [],
		# etap 5: drzewko rozwoju (development.json) – start, punkty rozwoju i kupione szczeble
		"development": {"start": "kurnik", "points": 0.0, "owned": ["poultry1"]},
		"mods": [], # modyfikatory parametrów ze startu, scenariusza i świata: { param, op, value }
		"goals": {"completed": []},
		"negativeDays": 0.0,
		"bankrupt": false,
		"stats": _empty_stats(),
	})
	state.farms.append(farm)
	return farm


## Ustawia losowe jajko dla kury na dzisiaj (woła to animals.gd o północy).
static func schedule_lay_time(state: Dictionary, data: Dictionary, hen, season) -> void:
	var b: Dictionary = data.balance.hens
	var start := maxf(b.layWindowStartHour * 60.0, J.round(season.henWake * 60.0) + b.nestWalkMinutes + 10.0)
	var end := maxf(start + 60.0, b.layWindowEndHour * 60.0)
	hen["layAt"] = start + floorf(SimRng.random(state) * (end - start))


## Nowa gra. Opcje etapu 5: start (kurnik | ogrodek | swinka | pasieka), code – kod wsi (świat z generatora;
## bez kodu klasyczne Kokoszkowo bez cech działki), rivals: 'legacy' (boty z kurnikiem – testy), 'classic'
## (Heniek i Grażyna ze startem wg charakteru) albo 'random' (losowi sąsiedzi z puli starts.json → rivals.pool).
## (Brak opcji albo null → wartość domyślna, jak przy rozkładaniu obiektu w JS.)
static func create_new_game(data: Dictionary, options = {}) -> Dictionary:
	if options == null:
		options = {}
	var scen_id: Variant = options.get("scenario")
	var scen: Variant = data.scenarios.scenarios.get(scen_id) if J.truthy(scen_id) else null
	var opts: Dictionary = options
	if scen != null:
		opts = J.merged(options, {"start": scen.get("start"), "code": scen.get("code"), "rivals": J.nz(options.get("rivals"), "classic"), "mode": "scenario"})
	var seed: Variant = opts.get("seed")
	var difficulty: Variant = _opt(opts, "difficulty", data.difficulty.default)
	var custom_difficulty: Variant = opts.get("customDifficulty")
	var start: Variant = _opt(opts, "start", data.starts.default)
	var code: Variant = opts.get("code")
	var rivals: Variant = _opt(opts, "rivals", "legacy")
	var mode: Variant = _opt(opts, "mode", "free")
	var sandbox_cash: Variant = opts.get("sandboxCash")
	var b: Dictionary = data.balance
	var real_seed: float = float(Worldgen.code_to_seed(data, code)) if J.truthy(code) else float(SimRng.seed_to_uint32(J.nz(seed, b.start.seed)))
	var diff: Dictionary = Params.resolve_difficulty(data, difficulty, custom_difficulty)
	var play_seed: Variant = opts.get("playSeed")
	var state := {
		"version": SAVE_VERSION,
		"seed": real_seed,
		# playSeed: ta sama wieś (kod), ale inny przebieg losowości (np. kolejna próba scenariusza, symulacja)
		"rng": float(SimRng.seed_to_uint32("gra:" + J.str(real_seed) + ":" + J.str(play_seed))) if J.truthy(code) and play_seed != null else real_seed,
		"time": {"minute": b.time.startHour * 60.0},
		"nextId": 1.0,
		"villageId": "kokoszkowo",
		"settings": {"difficulty": diff},
		"farms": [],
		"market": Market.create_market_state(data),
		"events": {"scheduled": [], "active": [], "log": [], "nextEventId": 1.0},
		"gossip": {"day": 0.0, "lines": []},
		"land": Land.create_land_state(),
		"orders": {"active": [], "nextId": 1.0},
		"playerStats": Stats.create_stats_state(),
		"weather": Weather.create_weather_state(),
		"town": Town.create_town_state(data),
	}
	J.assign(state, stage5_state_fields())
	J.assign(state, stage51_state_fields())
	state["mode"] = {"type": mode, "scenario": options.get("scenario") if scen != null else null}
	if scen != null and J.truthy(scen.get("startDay")):
		state.time.minute = (scen.startDay - 1.0) * b.time.minutesPerDay + b.time.startHour * 60.0
	if J.truthy(code):
		state["world"] = Worldgen.generate_world(data, code, {"start": start})
	if scen != null and J.truthy(state.world):
		Scenarios.apply_scenario_world(data, state.world, scen)
	var player := create_farm(state, data, {
		"id": "farm1", "name": b.start.playerName, "owner": "Ty", "ownerShort": "Ty", "ownerType": "player",
		"color": b.start.playerColor, "plotId": b.start.playerPlotId, "cash": diff.params.startCash, "feed": b.start.inventory.feed,
	})
	state.land.owners[player.plotId] = player.id
	if start == "kurnik" and not J.truthy(code):
		_setup_starting_coop(state, data, player, b.start.hens, b.start.eggsInNest)
	else:
		Starts.apply_start(state, data, player, start, {"eggsInNest": b.start.eggsInNest})
	if scen != null:
		Starts.apply_scenario_setup(state, data, player, scen)
	if J.truthy(state.world):
		Starts.apply_world_to_farm(state, data, player, state.world)
	if scen != null:
		state["scenario"] = Scenarios.create_scenario_state(state, data, options.get("scenario"), player)
	if mode == "sandbox":
		player["unlockAll"] = true
		var owned: Array = []
		for br in data.development.branches:
			for r in br.rungs:
				owned.append(r.id)
		player.development.owned = owned
		player.cash = J.nz(sandbox_cash, data.scenarios.sandbox.cash.default)
	var pool: Variant = _shuffled_pool(state, data) if rivals == "random" else null
	var ai_farms: Array = data.ai.farms
	for i in ai_farms.size():
		var f: Dictionary = ai_farms[i]
		var who: Dictionary = J.merged(f, J.at(pool, i)) if pool != null else f
		var farm := create_farm(state, data, J.merged(who, {"ownerType": "ai", "cash": f.get("startCash"), "feed": f.get("startFeed")}))
		state.land.owners[farm.plotId] = farm.id
		if pool != null:
			farm["trait"] = pool[i].get("trait")
		var start_options: Array
		if rivals == "legacy":
			start_options = ["kurnik"]
		elif pool != null:
			start_options = data.starts.order
		else:
			start_options = J.nz(data.starts.rivals.classicStarts.get(f.id), ["kurnik"])
		var rival_start: Variant = SimRng.pick(state, start_options) if start_options.size() > 1 else start_options[0]
		if rival_start == "kurnik" and rivals == "legacy":
			_setup_starting_coop(state, data, farm, f.startHens, SimRng.random_int(state, 0.0, 2.0))
		else:
			Starts.apply_start(state, data, farm, rival_start, {"hens": f.get("startHens"), "eggsInNest": SimRng.random_int(state, 0.0, 2.0)})
		if farm.coops.size() > 0:
			farm.coops[0].feeder = 10.0
	Weather.ensure_weather(state, data)
	return state


## Losowi sąsiedzi: dwie osoby z puli (imię, kolor, charakter = profil bota).
static func _shuffled_pool(state: Dictionary, data: Dictionary) -> Array:
	var list: Array = data.starts.rivals.pool.duplicate()
	var out: Array = []
	while out.size() < data.ai.farms.size() and list.size() > 0:
		out.append(J.splice(list, int(floorf(SimRng.random(state) * list.size())), 1)[0])
	return out


static func _setup_starting_coop(state: Dictionary, data: Dictionary, farm, hens, eggs_in_nest) -> void:
	var slot: Dictionary = data.map.plots[farm.plotId].slots[0]
	var coop := create_coop(state, farm.plotId, slot.x, slot.z, 0.0)
	coop.feeder = data.balance.start.feederPortions
	farm.coops.append(coop)
	var i := 0.0
	while i < hens:
		var hen := create_animal(state, data, farm, coop.id, {"ageDays": data.balance.hens.boughtAgeDays + SimRng.random_int(state, 0.0, 10.0), "origin": "start"})
		hen.fedToday = data.balance.start.hensAlreadyFed
		if SimRng.random(state) < data.balance.hens.eggChancePerDay:
			schedule_lay_time(state, data, hen, data.balance.time.seasons[0])
			if hen.layAt - data.balance.hens.nestWalkMinutes <= fmod(state.time.minute, data.balance.time.minutesPerDay):
				hen.layAt = null
		i += 1.0
	var mother: Variant = J.find(farm.animals, func(a): return J.eq(a.get("coopId"), coop.id))
	var j := 0.0
	while j < eggs_in_nest:
		var mbreed: Variant = mother.get("breed") if mother != null else null
		coop.nest.append({"laidAt": state.time.minute - 60.0, "fertile": false, "candled": false, "breed": J.nz(mbreed, "white"), "sire": null})
		j += 1.0
