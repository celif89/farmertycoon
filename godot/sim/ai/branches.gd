class_name AiBranches
extends RefCounted
## Boty w nowych gałęziach (etap 5): ogródek, króliki, świnka na resztkach, pasieka, sad, stoisko.
## Te same polecenia co gracz – tylko przez exec (dispatch). Wspólne dla botów-sąsiadów i gracza-bota z npm run sim.
## Kolejność szczebli drzewka: najpierw z danych startu (starts.json → starts.*.aiRungs), potem z profilu (ai.json).
## Odpowiednik src/sim/ai/branches.js. `exec` i `free` to Callable: exec.call(cmd) → wynik dispatch, free.call() → gotówka do wydania.

const HONEY := ["honeyRapeseed", "honeyLime", "honeyBuckwheat", "honeyAcacia", "honeyMulti", "honeyDew"]


## Kolejność kupowania szczebli: start → profil (profil wszechstronny: profil → start).
static func rung_order(state: Dictionary, data: Dictionary, farm, p) -> Array:
	var start: Variant = null
	var starts_data: Variant = data.get("starts")
	var starts: Variant = starts_data.get("starts") if starts_data != null else null
	if starts != null:
		var dev: Variant = farm.get("development")
		start = starts.get(dev.get("start") if dev != null else null)
	var ai_rungs: Variant = start.get("aiRungs") if start != null else null
	var lists: Array = [p.get("development"), ai_rungs] if J.truthy(p.get("developmentFirst")) else [ai_rungs, p.get("development")]
	var ids: Array = []
	for l in lists:
		if l == null:
			continue
		for id in l:
			if not J.includes(ids, id):
				ids.append(id)
	# scenariusz może zabraniać gałęzi (gracz-bot ich nie próbuje)
	var out: Array = []
	for id in ids:
		var forbidden := false
		if J.eq(farm.get("ownerType"), "player"):
			var r: Variant = Progression.rung_def(data, id)
			var br: Variant = r.get("branch") if r != null else null
			var br_id: Variant = br.get("id") if br != null else null
			forbidden = J.truthy(Scenarios.scenario_forbids_branch(state, data, br_id))
		if not forbidden:
			out.append(id)
	return out


## Rośliny ogródka (bez upraw tylko polowych). JS: export { gardenCrops }.
static func garden_crops(data: Dictionary) -> Array:
	var out: Array = []
	for e in J.entries(data.crops.crops):
		if not J.truthy(e[1].get("fieldOnly")):
			out.append(e[0])
	return out


## Najlepsza roślina na grządkę teraz: szybka i dobrze płatna (wartość plonu na dzień).
static func _best_garden_crop(state: Dictionary, data: Dictionary, farm, bed) -> Variant:
	var best: Variant = null
	var best_score := 0.0
	for id in garden_crops(data):
		var c: Variant = Fields.crop_def(data, id)
		if not J.truthy(Fields.can_sow(state, data, id, state.time.minute, bed)):
			continue
		if J.truthy(bed.get("patch")) and id != "potato":
			continue
		var it: Variant = J.nz(c.get("item"), id)
		var md: Variant = Goods.market_def(data, it)
		var price: Variant = md.get("basePrice") if md != null else null
		if price == null:
			price = data.balance.shop.buys.get(it)
		if price == null:
			price = 0.2
		# dynia jest na dożynki (wielka sztuka), nie na co dzień
		var score: float = 0.0 if id == "pumpkin" else (c.yield * price) / maxf(1.0, J.nz(c.get("growDays"), 6.0))
		if score > best_score:
			best = id
			best_score = score
	return best


## Grządki ogródka spoza kolejki prac, spełniające warunek → lista id.
static func _beds_by(farm, queued: Dictionary, pred: Callable) -> Array:
	var out: Array = []
	for b in J.nz(farm.get("beds"), []):
		if J.truthy(b.get("garden")) and not queued.has(J.str(b.id)) and pred.call(b):
			out.append(b.id)
	return out


static func _has_crop(farm, crop: String) -> bool:
	for b in J.nz(farm.get("beds"), []):
		if J.eq(b.get("crop"), crop):
			return true
	return false


static func _garden(state: Dictionary, data: Dictionary, farm, p, exec: Callable, free: Callable) -> void:
	var fid: Variant = farm.id
	var beds: Array = []
	for b in J.nz(farm.get("beds"), []):
		if J.truthy(b.get("garden")):
			beds.append(b)
	if beds.size() == 0 and not J.truthy(Progression.is_unlocked(data, farm, "garden")):
		return
	if beds.size() > 0 and not J.truthy(farm.upgrades.get("wateringCan")) and free.call() > data.balance.shop.sells.wateringCan + 20.0:
		exec.call({"type": "buyUpgrade", "farmId": fid, "item": "wateringCan"})
	# nowe grządki, póki jest miejsce i pieniądze
	# profil może ograniczyć ogródek (ai.json → gardenBedsMax), żeby pieniądze szły w pole albo oborę
	var max_beds: float = minf(FarmCommands.garden_bed_limit(data, farm), J.nz(p.get("gardenBedsMax"), INF))
	if J.truthy(Progression.is_unlocked(data, farm, "garden")) and FarmCommands.garden_bed_count(farm) < max_beds and free.call() > 25.0:
		var spot: Variant = Land.find_garden_spot(state, data, farm)
		if J.truthy(spot):
			var cmd := J.merged({"type": "buildBed", "farmId": fid}, spot)
			cmd["garden"] = true
			exec.call(cmd)
	if max_beds > 0.0 and J.truthy(Progression.is_unlocked(data, farm, "greenhouse")):
		var has_gh := false
		for b in farm.buildings:
			if b.type == "greenhouse":
				has_gh = true
				break
		if not has_gh and free.call() > data.buildings.greenhouse.levels[0].cost + 40.0:
			var spot: Variant = Land.find_free_spot(state, data, farm, 1.0, "greenhouse")
			if J.truthy(spot):
				exec.call(J.merged({"type": "build", "farmId": fid, "kind": "greenhouse"}, spot))
	var queued := {}
	var w: Variant = farm.get("work")
	var q: Variant = w.get("queue") if w != null else null
	for t in (q if q != null else []):
		queued[J.str(t.get("bedId"))] = true
	var ready := _beds_by(farm, queued, func(b): return J.truthy(b.get("crop")) and b.growth >= 1.0)
	if ready.size() > 0:
		exec.call({"type": "fieldWork", "farmId": fid, "bedIds": ready, "action": "harvest"})
	var dry := _beds_by(farm, queued, func(b): return J.truthy(b.get("crop")) and b.growth < 1.0 and b.moisture < 0.45)
	if dry.size() > 0:
		exec.call({"type": "fieldWork", "farmId": fid, "bedIds": dry, "action": "water", "method": "hand"})
	var weedy := _beds_by(farm, queued, func(b): return J.truthy(b.get("crop")) and b.weeds > 0.3)
	if weedy.size() > 0:
		exec.call({"type": "fieldWork", "farmId": fid, "bedIds": weedy, "action": "weed"})
	var to_plow := _beds_by(farm, queued, func(b): return not J.truthy(b.get("crop")) and not J.eq(b.get("soil"), "plowed"))
	if to_plow.size() > 0:
		exec.call({"type": "fieldWork", "farmId": fid, "bedIds": to_plow, "action": "plow"})
	# dynia na dożynkowy konkurs (siana wczesną wiosną, gotowa na dożynki): jedna grządka, gdy bot startuje w konkursach
	var want_pumpkin: bool = J.truthy(p.get("contest")) and J.nz(farm.get("pumpkins"), []).size() == 0 and not _has_crop(farm, "pumpkin")
	var to_sow: Array = []
	for x in J.nz(farm.get("beds"), []):
		if J.truthy(x.get("garden")) and not J.truthy(x.get("crop")) and J.eq(x.get("soil"), "plowed") and not queued.has(J.str(x.id)):
			to_sow.append(x)
	for b in to_sow:
		var crop: Variant = _best_garden_crop(state, data, farm, b)
		if want_pumpkin and not J.truthy(b.get("patch")) and J.truthy(Fields.can_sow(state, data, "pumpkin", state.time.minute, b)) and not _has_crop(farm, "pumpkin"):
			crop = "pumpkin"
		if J.truthy(crop) and free.call() > 3.0:
			exec.call({"type": "fieldWork", "farmId": fid, "bedIds": [b.id], "action": "sow", "crop": crop})
	# ślimaki: granulat po deszczu, jeśli jest sałata/kapusta
	var slug_crop := false
	for b in J.nz(farm.get("beds"), []):
		if J.truthy(b.get("garden")) and J.truthy(b.get("crop")):
			var cd: Variant = Fields.crop_def(data, b.crop)
			if cd != null and J.truthy(cd.get("slugs")):
				slug_crop = true
				break
	if slug_crop and J.nz(farm.get("slugGuardUntil"), 0.0) < state.time.minute:
		var weather: Variant = state.get("weather")
		var today: Variant = weather.get("today") if weather != null else null
		if today != null and J.eq(today.get("type"), "rain"):
			if J.nz(farm.inventory.get("slugPellets"), 0.0) < 1.0 and free.call() > 10.0:
				exec.call({"type": "buy", "farmId": fid, "item": "slugPellets", "qty": 1.0})
			exec.call({"type": "useSlugPellets", "farmId": fid})


static func _rabbits(state: Dictionary, data: Dictionary, farm, p, exec: Callable, free: Callable) -> void:
	var fid: Variant = farm.id
	var hutches: Array = []
	for b in farm.buildings:
		if J.truthy(Rabbits.is_rabbit_hutch(data, b)):
			hutches.append(b)
	if hutches.size() == 0:
		if J.truthy(Progression.is_unlocked(data, farm, "rabbits")) and not J.eq(p.get("rabbits"), false) and free.call() > data.buildings.hutch.levels[0].cost + 40.0:
			var spot: Variant = Land.find_free_spot(state, data, farm, 1.0, "hutch")
			if J.truthy(spot):
				exec.call(J.merged({"type": "build", "farmId": fid, "kind": "hutch"}, spot))
		return
	var all: Array = Rabbits.all_rabbits(farm)
	# para do rozrodu
	var has_doe := false
	var has_buck := false
	for a in all:
		if a.role == "doe":
			has_doe = true
		if a.role == "buck":
			has_buck = true
	if not has_doe and free.call() > 30.0:
		exec.call({"type": "buyRabbit", "farmId": fid, "sex": "f"})
	if not has_buck and free.call() > 30.0:
		exec.call({"type": "buyRabbit", "farmId": fid, "sex": "m"})
	# siano na zapas (karmienie robi wspólna obsługa budynków)
	if J.nz(farm.inventory.get("hay"), 0.0) < 3.0 and free.call() > 10.0:
		exec.call({"type": "buy", "farmId": fid, "item": "hay", "qty": 4.0})
	# rozbudowa klatek
	for h in hutches:
		var levels: Array = data.buildings[h.type].levels
		var next: Variant = J.at(levels, int(h.level))
		if next != null and J.truthy(Progression.is_unlocked(data, farm, next.get("unlock"))) and free.call() > next.cost + 50.0 and float(Rabbits.rabbits_in(farm, h.id).size()) >= levels[int(h.level - 1.0)].capacity * 0.8:
			exec.call({"type": "upgradeBuilding", "farmId": fid, "buildingId": h.id})
	# sprzedaż młodych (skup w miasteczku – czynny zawsze): trzymamy stado rozrodcze, reszta idzie, zanim zrobi się ciasno
	# (w dzień targowy część młodych bot wystawia na targu – aiBranchesSell)
	var cap := 0.0
	for h in hutches:
		cap = cap + data.buildings[h.type].levels[int(h.level - 1.0)].capacity
	var keep_does := maxf(2.0, floorf(cap / 6.0))
	var does: Array = []
	for a in all:
		if a.role == "doe":
			does.append(a)
	var sellable: Array = []
	for a in all:
		if (a.role == "kit" and a.ageDays >= data.rabbits.shop.kitSellAgeDays) or (a.role == "doe" and float(J.index_of(does, a)) >= keep_does):
			sellable.append(a)
	var over: float = float(all.size()) - floorf(cap * 0.7)
	var adult_like := 0.0
	for a in sellable:
		if a.role != "kit" or a.ageDays >= data.rabbits.adultDays - 1.0:
			adult_like += 1.0
	var n := maxf(over, adult_like)
	J.sort(sellable, func(x, y): return y.ageDays - x.ageDays)
	var sell: Array = []
	for a in sellable.slice(0, int(maxf(0.0, n))):
		sell.append(a.id)
	if sell.size() > 0:
		exec.call({"type": "sellRabbits", "farmId": fid, "animalIds": sell, "place": "town"})


static func _pigs(state: Dictionary, data: Dictionary, farm, p, exec: Callable, free: Callable) -> void:
	var fid: Variant = farm.id
	var pen: Variant = null
	for b in farm.buildings:
		if b.type == "pigPen":
			pen = b
			break
	if pen == null:
		# zagroda dla świnki: resztki od sąsiadów to darmowa pasza
		var cost: float = data.buildings.pigPen.levels[0].cost + data.livestock.shop.piglet.whitePig
		if J.truthy(Progression.is_unlocked(data, farm, "pigPen")) and not J.eq(p.get("pigs"), false):
			var has_pig_building := false
			for b in farm.buildings:
				var bd: Variant = data.buildings.get(b.type)
				if bd != null and J.eq(bd.get("species"), "pig"):
					has_pig_building = true
					break
			if not has_pig_building and free.call() > cost + 40.0:
				var spot: Variant = Land.find_free_spot(state, data, farm, 1.0, "pigPen")
				if J.truthy(spot):
					exec.call(J.merged({"type": "build", "farmId": fid, "kind": "pigPen"}, spot))
		return
	var herd: Array = []
	for a in farm.livestock:
		if J.eq(a.get("buildingId"), pen.id):
			herd.append(a)
	if J.truthy(Town.is_town_open(state, data)):
		for a in herd:
			if a.role == "fattener" and a.weight >= data.livestock.pig.targetWeight * 0.95:
				exec.call({"type": "sellLivestock", "farmId": fid, "animalId": a.id})
		var left := 0.0
		for a in farm.livestock:
			if J.eq(a.get("buildingId"), pen.id):
				left += 1.0
		var cap: float = data.buildings.pigPen.levels[int(pen.level - 1.0)].capacity
		var price: float = data.livestock.shop.piglet.whitePig
		var i := left
		while i < cap and free.call() > price + 20.0:
			var r: Variant = exec.call({"type": "buyLivestock", "farmId": fid, "kind": "piglet", "buildingId": pen.id})
			if r == null or not J.truthy(r.get("ok")):
				break
			i += 1.0


## Pierwszy klucz po sortowaniu wpisów malejąco wg wartości (JS: Object.entries(o).sort((a, b) => b[1] - a[1])[0]?.[0]).
static func _top_key(o) -> Variant:
	var entries := J.entries(o if o != null else {})
	J.sort(entries, func(a, b): return b[1] - a[1])
	var first: Variant = J.at(entries, 0)
	return first[0] if first != null else null


static func _bees(state: Dictionary, data: Dictionary, farm, p, exec: Callable, free: Callable) -> void:
	var fid: Variant = farm.id
	if not J.truthy(Progression.is_unlocked(data, farm, "bees")):
		return
	var B: Dictionary = data.bees
	var season: Variant = GameTime.calendar_of(state.time.minute, data).season.id
	if not J.truthy(farm.upgrades.get("beeSuit")) and free.call() > data.balance.shop.sells.beeSuit + 20.0:
		exec.call({"type": "buyUpgrade", "farmId": fid, "item": "beeSuit"})
	# nowe ule i rodziny (wiosną i latem): zawsze jeden pusty ul w zapasie na rój, potem pakiety pszczele
	var want := minf(Apiary.max_colonies(data, farm), J.nz(p.get("hives"), 6.0))
	if J.includes(["spring", "summer"], season) and float(farm.hives.size()) < want:
		var hive_cost: float = data.buildings.hive.levels[0].cost
		if not J.truthy(Apiary.free_hive_slot(data, farm)) and free.call() > hive_cost + 10.0:
			var spot: Variant = Land.find_free_spot(state, data, farm, 1.0, "hive")
			if J.truthy(spot):
				exec.call(J.merged({"type": "build", "farmId": fid, "kind": "hive"}, spot))
		if J.truthy(Apiary.free_hive_slot(data, farm)) and free.call() > B.prices.colony + 20.0:
			exec.call({"type": "buyColony", "farmId": fid})
	if farm.hives.size() == 0:
		return
	# poidło i przegląd uli (co 2 dni każdy ul, w sezonie rójek częściej – świeży przegląd mniej rójek)
	if J.nz(farm.get("beeWater"), 1.0) < 0.6 and not AiAutomation.can_round(data, farm, p):
		exec.call({"type": "waterBees", "farmId": fid})
	var today := floorf(state.time.minute / data.balance.time.minutesPerDay) + 1.0
	if J.includes(B.inspect.seasons, season) and J.truthy(farm.upgrades.get("beeSuit")):
		# siatka antyrojowa (etap 5.1) – rójki rzadsze, więc przegląd wystarczy co 3 dni także w sezonie rójek
		var every := 1.0 if (J.includes(B.swarm.seasons, season) and not Automation.has_device(farm, "apiary", "swarmNet")) else 3.0
		for h in farm.hives:
			if today - J.nz(h.get("inspectedDay"), -99.0) >= every:
				exec.call({"type": "inspectHive", "farmId": fid, "hiveId": h.id})
	# miodobranie: gdy w nadstawkach dość miodu (słoiki dokupujemy)
	if J.includes(B.harvest.seasons, season) and J.truthy(farm.upgrades.get("beeSuit")):
		# każdy ul osobno: odbieramy, gdy w okolicy zaczyna kwitnąć coś innego niż to, z czego jest miód w nadstawce
		# (wtedy miód ma czysty rodzaj – rzepakowy, akacjowy, lipowy…), albo gdy nadstawka jest pełna
		var src: Variant = Apiary.forage_sources(state, data, farm, season, GameTime.calendar_of(state.time.minute, data).dayInSeason)
		var top: Variant = _top_key(src)
		var ready: Array = []
		for h in farm.hives:
			var kg: float = Apiary.hive_honey(h)
			if kg < B.harvest.minKg:
				continue
			var main: Variant = _top_key(h.get("honey"))
			if not J.eq(main, top) or kg >= B.harvest.minKg * 4.0 or season == "autumn":
				ready.append(h)
		if ready.size() > 0:
			var kg := 0.0
			for h in ready:
				kg = kg + Apiary.hive_honey(h)
			var jars: float = ceilf(kg) - J.nz(farm.inventory.get("jar"), 0.0)
			if jars > 0.0 and free.call() > jars * B.prices.jar:
				exec.call({"type": "buy", "farmId": fid, "item": "jar", "qty": jars})
			for h in ready:
				exec.call({"type": "harvestHoney", "farmId": fid, "hiveId": h.id})
	if J.includes(B.feeding.seasons, season):
		for h in farm.hives:
			if h.stores < B.feeding.winterNeed and free.call() > B.feeding.syrupCost and Automation.device_for(data, farm, "apiary", "feedBees") == null:
				exec.call({"type": "feedBees", "farmId": fid, "hiveId": h.id, "portions": ceilf((B.feeding.winterNeed - h.stores) / B.feeding.storesPerPortion)})
	if J.includes(B.threats.miceSeasons, season):
		for h in farm.hives:
			if not J.truthy(h.get("entranceReduced")):
				exec.call({"type": "setEntrance", "farmId": fid, "hiveId": h.id, "reduced": true})
	for h in farm.hives:
		if h.sickUntil > state.time.minute and free.call() > B.threats.treatCost:
			exec.call({"type": "treatBees", "farmId": fid, "hiveId": h.id})
	if J.truthy(farm.get("swarm")):
		exec.call({"type": "catchSwarm", "farmId": fid})


static func _orchard(state: Dictionary, data: Dictionary, farm, p, exec: Callable, free: Callable) -> void:
	var fid: Variant = farm.id
	var trees: Variant = farm.get("trees")
	if trees != null:
		for t in trees:
			if J.truthy(Orchard.is_ripe(t)):
				exec.call({"type": "pickFruit", "farmId": fid})
				break
	var season: Variant = GameTime.calendar_of(state.time.minute, data).season.id
	if J.includes(data.orchard.pruneSeasons, season) and farm.get("trees") != null:
		var prune := false
		for t in farm.trees:
			var k: Variant = Orchard.tree_kind(data, t.kind)
			if k != null and J.truthy(k.get("yieldKg")) and not J.eq(t.get("pruned"), GameTime.calendar_of(state.time.minute, data).year):
				prune = true
				break
		if prune:
			exec.call({"type": "pruneTrees", "farmId": fid})
	var hives: Variant = farm.get("hives")
	var n_hives: float = float(hives.size()) if hives != null else 0.0
	var bees_first: bool = J.truthy(Progression.is_unlocked(data, farm, "bees")) and n_hives < minf(Apiary.max_colonies(data, farm), 4.0)
	var n_trees: float = float(farm.trees.size()) if farm.get("trees") != null else 0.0
	if J.truthy(Progression.is_unlocked(data, farm, "orchard")) and not bees_first and J.includes(["spring", "autumn"], season) and n_trees < J.nz(p.get("trees"), 6.0):
		var kind := "lime" if (n_hives > 0.0 and J.truthy(Progression.is_unlocked(data, farm, "saplings"))) else "apple"
		var K: Variant = Orchard.tree_kind(data, kind)
		if free.call() > K.sapling + 40.0:
			var spot: Variant = Land.find_free_spot(state, data, farm, 1.0, "tree")
			if J.truthy(spot):
				exec.call(J.merged({"type": "plantTree", "farmId": fid, "kind": kind}, spot))


static func _reserved_for(state: Dictionary, fid, item) -> float:
	var s := 0.0
	for o in state.orders.active:
		if J.eq(o.get("takenBy"), fid) and J.eq(o.get("item"), item):
			s = s + o.qty
	return s


## Sprzedaż płodów nowych gałęzi: targ (gdy otwarty), miasteczko, sklep; stoisko przy drodze.
static func ai_branches_sell(state: Dictionary, data: Dictionary, farm, p, exec, at_market = false) -> void:
	var fid: Variant = farm.id
	var rabbit_food := ["carrot", "lettuce", "parsley", "radish"]
	var cal := GameTime.calendar_of(state.time.minute, data)
	var contest_honey: Variant = null # Święto miodu jest latem
	if J.truthy(p.get("contest")) and J.includes(["spring", "summer"], cal.season.id):
		for i in HONEY:
			if J.nz(farm.inventory.get(i), 0.0) > 0.0:
				contest_honey = i
				break
	var before_dozynki: bool = cal.season.id != "winter" and not (cal.season.id == "autumn" and cal.dayInSeason > 3.0)
	var produce: Array = []
	for id in garden_crops(data):
		produce.append(J.nz(Fields.crop_def(data, id).get("item"), id))
	for k in J.values(data.orchard.kinds):
		if J.truthy(k.get("item")):
			produce.append(k.item)
	produce.append_array(HONEY)
	produce.append("wax")
	produce.append("pollen")
	var price_factor: float = J.nz(p.get("marketPriceFactor"), 1.0)
	var unique: Array = []
	for item in produce:
		if not J.includes(unique, item):
			unique.append(item)
	for item in unique:
		# keep(item): zamówienia + karma dla królików + ziemniaki dla świń + dynia na dożynki + słoik na Święto miodu
		var keep: float = _reserved_for(state, fid, item)
		keep += 4.0 if (J.includes(rabbit_food, item) and Rabbits.all_rabbits(farm).size() > 0) else 0.0
		var has_pig := false
		if item == "potato":
			for a in farm.livestock:
				if J.eq(a.get("species"), "pig"):
					has_pig = true
					break
		keep += 30.0 if has_pig else 0.0
		keep += 1.0 if (item == "pumpkin" and J.truthy(p.get("contest")) and before_dozynki) else 0.0
		keep += 1.0 if J.eq(item, contest_honey) else 0.0 # jeden słoik na Święto miodu
		var qty := floorf(J.nz(farm.inventory.get(item), 0.0) - keep)
		if qty <= 0.0:
			continue
		if J.truthy(at_market) and J.truthy(Market.is_market_open(state)) and J.truthy(Goods.market_def(data, item)):
			# etap 5.1: towar na stragan (jak jajka); nie zbijamy ceny – najwyżej tyle, ile dziś kupią
			var m: Variant = state.market.items.get(item)
			var demand: float = J.nz(m.get("demandToday"), qty) if m != null else qty
			var sold: float = J.nz(m.get("soldToday"), 0.0) if m != null else 0.0
			var n := maxf(1.0, minf(qty, ceilf(demand - sold)))
			var P: float = Market.market_price(state, data, item)
			if P > 0.0:
				exec.call({"type": "marketList", "farmId": fid, "item": item, "qty": n, "price": maxf(0.05, J.round(P * price_factor * 100.0) / 100.0)})
			continue
		# miód trzyma się długo – czekamy na targ; warzywa i owoce psują się, więc sprzedajemy od ręki – tam, gdzie płacą więcej
		if J.includes(HONEY, item) or item == "wax":
			continue
		var shop: float = J.nz(data.balance.shop.buys.get(item), 0.0)
		if Trade.skup_price(state, data, farm, item) >= shop:
			exec.call({"type": "skupSell", "farmId": fid, "item": item, "qty": qty})
		else:
			exec.call({"type": "sell", "farmId": fid, "place": "shop", "item": item, "qty": qty})
	# młode króliki: część na targ (dzieci kupują żywe), reszta czeka na skup
	if J.truthy(at_market) and J.truthy(Market.is_market_open(state)):
		var kits := 0.0
		for a in Trade.animals_for_sale(data, farm, "rabbit"):
			if a.role == "kit":
				kits += 1.0
		var m: Variant = state.market.items.get("rabbit")
		var demand: float = J.nz(m.get("demandToday"), 0.0) if m != null else 0.0
		var sold: float = J.nz(m.get("soldToday"), 0.0) if m != null else 0.0
		var n := minf(floorf(kits / 2.0), maxf(0.0, ceilf(demand / 3.0 - sold)))
		if n > 0.0:
			exec.call({"type": "marketList", "farmId": fid, "item": "rabbit", "qty": n, "price": J.round(Market.market_price(state, data, "rabbit") * price_factor * 100.0) / 100.0})
	# stoisko przy drodze: wystawiamy miód
	var stand: Variant = null
	for b in farm.buildings:
		if b.type == "roadStand":
			stand = b
			break
	if stand != null:
		for item in HONEY:
			if J.nz(farm.inventory.get(item), 0.0) > 2.0:
				exec.call({"type": "stockStand", "farmId": fid, "item": item, "qty": floorf(farm.inventory[item] / 2.0)})


## Codzienny obchód nowych gałęzi.
static func ai_branches_daily(state: Dictionary, data: Dictionary, farm, p, exec, free) -> void:
	# najpierw resztki od sąsiadów (darmowa pasza), dopiero potem dosypujemy do koryta
	var pen: Variant = null
	for b in farm.buildings:
		if b.type == "pigPen":
			pen = b
			break
	if pen != null:
		_collect_scraps_by_house(farm, pen, exec)
	# zagroda świnki i klatki królików: woda, sprzątanie, pasza (u rolników robi to obchód pola)
	if not J.truthy(AiFarming.farming_active(data, farm, p)):
		AiFarming.care_livestock(state, data, farm, p, exec)
	_garden(state, data, farm, p, exec, free)
	_rabbits(state, data, farm, p, exec, free)
	_pigs(state, data, farm, p, exec, free)
	_bees(state, data, farm, p, exec, free)
	_orchard(state, data, farm, p, exec, free)
	if J.truthy(Progression.is_unlocked(data, farm, "roadStand")):
		var has_stand := false
		for b in farm.buildings:
			if b.type == "roadStand":
				has_stand = true
				break
		if not has_stand and J.keys(J.nz(farm.get("honeyTypes"), {})).size() > 0 and free.call() > data.buildings.roadStand.levels[0].cost + 50.0:
			var spot: Variant = Land.find_free_spot(state, data, farm, 1.0, "roadStand")
			if J.truthy(spot):
				exec.call(J.merged({"type": "build", "farmId": farm.id, "kind": "roadStand"}, spot))
	# ruina stodoły – tani remont
	var ruin: Variant = null
	for f in J.nz(farm.get("features"), []):
		if J.eq(f.get("type"), "ruinedBarn") and J.truthy(f.get("rect")):
			ruin = f
			break
	if ruin != null and free.call() > 120.0:
		exec.call({"type": "repairRuin", "farmId": farm.id, "featureId": ruin.id})
	ai_branches_sell(state, data, farm, p, exec, false)


## Południowy obchód: rój (trzeba złapać w kilka godzin), resztki, podlewanie w upał.
static func ai_branches_noon(state: Dictionary, data: Dictionary, farm, p, exec) -> void:
	if J.truthy(farm.get("swarm")):
		exec.call({"type": "catchSwarm", "farmId": farm.id})
	var pen: Variant = null
	for b in farm.buildings:
		var bd: Variant = data.buildings.get(b.type)
		if b.type == "pigPen" or (bd != null and J.eq(bd.get("species"), "pig")):
			pen = b
			break
	var sc: Variant = farm.get("scraps")
	if pen != null and sc != null and J.truthy(sc.get("buckets")) and AiAutomation.can_round(data, farm, p):
		exec.call({"type": "farmRound", "farmId": farm.id}) # etap 5.1: obchód zbiera resztki ze wszystkich domów
	elif pen != null:
		_collect_scraps_by_house(farm, pen, exec)


## Resztki dom po domu – jak gracz stukający w dymki nad domami.
static func _collect_scraps_by_house(farm, pen, exec) -> void:
	var sc: Variant = farm.get("scraps")
	var houses: Variant = sc.get("houses") if sc != null else null
	var unique: Array = []
	for id in (houses if houses != null else []):
		if not J.includes(unique, id):
			unique.append(id)
	for house_id in unique:
		var r: Variant = exec.call({"type": "collectScraps", "farmId": farm.id, "buildingId": pen.id, "houseId": house_id})
		if r == null or not J.truthy(r.get("ok")):
			break
