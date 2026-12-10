class_name AiFarming
extends RefCounted
## Boty na polu i w oborze (etap 4) – odpowiednik src/sim/ai/farming.js.
## Te same polecenia co gracz – tylko przez exec (dispatch).
## Strategię opisuje profil w src/data/ai.json → profiles.*.farming:
##   field / meadow – czy uprawia pole / kosi łąkę; crops – co sieje w danej porze roku;
##   cows / pigs / sows – ile zwierząt chce mieć; cowBreed / pigBreed – rasy;
##   grain: 'sellNow' (Heniek – sprzedaje zaraz po żniwach) | 'hold' (czeka na przednówek);
##   machines – kolejność zakupów maszyn; buildings – kolejność budowy; insure – ubezpieczenie upraw.

const SHEDS := {"cowshed": "cow", "pigsty": "pig"}


static func _ok(r: Variant) -> bool:
	return r != null and typeof(r) == TYPE_DICTIONARY and J.truthy(r.get("ok"))


## Czy bot w ogóle zajmuje się gospodarstwem rolnym (pole albo obora odblokowane).
static func farming_active(data: Dictionary, farm, p) -> Variant:
	return J.truthy(p.get("farming")) and (J.truthy(Progression.is_unlocked(data, farm, "field")) or J.truthy(Progression.is_unlocked(data, farm, "cowshed")))


## Dojenie rano i wieczorem (bez dojarki).
static func ai_milking(state: Dictionary, data: Dictionary, farm, exec) -> Variant:
	if J.truthy(Machines.has_tool(farm, "milker")) or not J.truthy(Livestock.milking_window(state, data)):
		return null
	for b in farm.buildings:
		if not J.eq(b.get("type"), "cowshed"):
			continue
		if (Livestock.beasts_in(farm, b.id) as Array).any(func(a): return J.truthy(Livestock.is_lactating(a))):
			exec.call({"type": "milk", "farmId": farm.id, "buildingId": b.id})
	return null


## Codzienna obsługa zwierząt gospodarskich: woda, sprzątanie, karmienie, zakupy paszy.
static func care_livestock(state: Dictionary, data: Dictionary, farm, p, exec) -> Variant:
	var fid: Variant = farm.id
	var round_on := J.truthy(AiAutomation.can_round(data, farm, p)) # etap 5.1: woda, sprzątanie i koryta – obchodem, bot tylko dokupuje paszę
	for b in farm.buildings:
		var bdef: Variant = data.buildings.get(b.type)
		if bdef == null or not J.truthy(bdef.get("species")) or (Livestock.beasts_in(farm, b.id) as Array).size() == 0:
			continue
		if not round_on and b.water < 0.7:
			exec.call({"type": "waterBuilding", "farmId": fid, "buildingId": b.id})
		if not round_on and b.dirt > 0.4:
			exec.call({"type": "cleanBuilding", "farmId": fid, "buildingId": b.id})
		var herd_size := float((Livestock.beasts_in(farm, b.id) as Array).size())
		# zapas siana na ok. 3 dni – kupujemy, kiedy miasteczko otwarte, a nie dopiero gdy żłób pusty
		if b.type == "cowshed" and J.truthy(Town.is_town_open(state, data)) and J.nz(farm.inventory.get("hay"), 0.0) + J.nz(farm.inventory.get("silage"), 0.0) < herd_size * 2.0:
			exec.call({"type": "buy", "farmId": fid, "item": "hay", "qty": herd_size * 6.0, "place": "town"})
		var plan: Array = Helpers.feed_plan(data, farm, b, 1.6)
		# brak własnej paszy, a koryto na mniej niż dzień (np. same resztki od sąsiadów) – dokupujemy
		if plan.size() == 0 and b.trough < maxf(1.0, Livestock.daily_need(data, farm, b) * 0.9):
			# nie ma własnej paszy – kupujemy (siano dla krów w miasteczku, paszę dla świń w sklepie)
			if b.type == "cowshed" and J.truthy(Town.is_town_open(state, data)):
				exec.call({"type": "buy", "farmId": fid, "item": "hay", "qty": maxf(2.0, float((Livestock.beasts_in(farm, b.id) as Array).size()) * 3.0), "place": "town"})
			if J.eq(data.buildings[b.type].get("species"), "pig"):
				exec.call({"type": "buy", "farmId": fid, "item": "feed", "qty": maxf(1.0, ceilf(float((Livestock.beasts_in(farm, b.id) as Array).size()) / 2.0))})
			plan = Helpers.feed_plan(data, farm, b, 1.6)
		if not round_on:
			for it in plan:
				exec.call({"type": "feedTrough", "farmId": fid, "buildingId": b.id, "item": it.item, "qty": it.qty})
	if round_on:
		AiAutomation.ai_round(state, data, farm, exec, p)
	return null


static func _sell_if_open(state: Dictionary, data: Dictionary, farm: Dictionary, place: String, item: String, qty: float, exec: Callable) -> void:
	var n := floorf(qty)
	if n > 0.0:
		exec.call({"type": "sell", "farmId": farm.id, "place": place, "item": item, "qty": n})


static func _count_pigs(farm: Dictionary) -> float:
	var n := 0.0
	for a in farm.livestock:
		if J.eq(a.get("species"), "pig"):
			n += 1.0
	return n


## Ile zboża bot zostawia na paszę (świnie, śrutownik).
static func _grain_reserve(data: Dictionary, farm: Dictionary) -> float:
	var pigs := _count_pigs(farm)
	return pigs * 25.0 + (60.0 if J.truthy(Machines.has_tool(farm, "mill")) else 0.0)


## Sprzedaż płodów: zboże w miasteczku, warzywa na targu (albo „od ręki” w miasteczku), dynie po dożynkach.
static func _sell_produce(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable) -> void:
	var F: Dictionary = p.farming
	var cal: Dictionary = GameTime.calendar_of(state.time.minute, data)
	if J.truthy(Town.is_town_open(state, data)):
		for g in ["wheat", "barley"]:
			var spare: float = J.nz(farm.inventory.get(g), 0.0) - _grain_reserve(data, farm) / 2.0
			if spare < 10.0:
				continue
			var room: float = Storage.store_room(data, farm, g)
			var good_price: bool = Town.grain_price(state, data, g) >= data.town.grain[g].base * J.nz(F.get("grainMinFactor"), 1.0)
			if J.eq(F.get("grain"), "sellNow") or good_price or room < 20.0:
				_sell_if_open(state, data, farm, "town", g, spare, exec)
		if not J.truthy(F.get("marketProduce")) or cal.season.id == "winter":
			for v in ["potato", "cabbage"]:
				var keep: float = _count_pigs(farm) * 30.0 if v == "potato" else 0.0
				if J.nz(farm.inventory.get(v), 0.0) - keep > 40.0:
					_sell_if_open(state, data, farm, "town", v, farm.inventory[v] - keep - 20.0, exec)
	if J.truthy(Market.is_market_open(state)):
		for v in ["potato", "cabbage", "pumpkin"]:
			var m: Variant = state.market.items.get(v)
			if m == null:
				continue
			var keep := 0.0
			if v == "pumpkin":
				keep = 1.0 if cal.season.id == "autumn" and cal.dayInSeason <= 3.0 else 0.0
			elif v == "potato":
				keep = _count_pigs(farm) * 30.0 + 20.0
			else:
				keep = 10.0
			var room := maxf(0.0, ceilf(m.demandToday - m.soldToday))
			var qty := minf(room, J.nz(farm.inventory.get(v), 0.0) - keep)
			if qty > 0.0 and Market.market_price(state, data, v) > 0.0:
				_sell_if_open(state, data, farm, "market", v, qty, exec)


## Zakupy maszyn i budynków (po kolei wg profilu). Zwraca 'done' (kupiono), 'saving' (odkładamy) albo 'none'.
static func _invest(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable, free: Callable) -> String:
	var F: Dictionary = p.farming
	var fid: Variant = farm.id
	var steps: Array = J.nz(F.get("invest"), [])
	for i in steps.size():
		var step: Variant = steps[i]
		if step == "fieldPlot" or step == "meadowPlot":
			var want: float = J.nz(F.get("fieldPlots"), 1.0) if step == "fieldPlot" else J.nz(F.get("meadowPlots"), 0.0)
			var have: float = float(_field_plots(state, data, farm).size()) if step == "fieldPlot" else float(farm.meadows.size())
			var unlock := "field" if step == "fieldPlot" else "meadow"
			if have >= want or not J.truthy(Progression.is_unlocked(data, farm, unlock)):
				continue
			# wolna (nie-domowa) działka bez zagonów i budynków → pod pole albo łąkę
			var free_plot: Variant = J.find(Land.farm_plots(state, farm), func(id):
				return not J.truthy(Land.plot_def(data, id).get("home")) and not J.truthy(Fields.find_meadow(farm, id)) \
					and not farm.beds.any(func(b): return J.eq(b.get("plotId"), id)) \
					and not farm.buildings.any(func(b): return J.eq(b.get("plotId"), id)) \
					and not farm.coops.any(func(c): return J.eq(c.get("plotId"), id)))
			if J.truthy(free_plot):
				exec.call({"type": "layoutField", "farmId": fid, "plotId": free_plot} if step == "fieldPlot" else {"type": "setMeadow", "farmId": fid, "plotId": free_plot})
				return "done"
			if J.truthy(state.land.get("auction")):
				continue
			var plots: Array = Land.plots_for_sale(state, data)
			J.sort(plots, func(x, y): return Land.plot_price(data, x) - Land.plot_price(data, y))
			var cheapest: Variant = J.at(plots, 0)
			if not J.truthy(cheapest):
				continue
			if free.call() < Land.plot_price(data, cheapest) + 20.0:
				return "saving"
			exec.call({"type": "buyPlot", "farmId": fid, "plotId": cheapest})
			return "done"
		if step == "homeField":
			if not J.truthy(Progression.is_unlocked(data, farm, "field")) or farm.beds.any(func(b): return J.eq(b.get("plotId"), farm.plotId) and not J.truthy(b.get("garden"))):
				continue
			# budynek wcześniej w kolejce profilu (np. obora) jeszcze nie stoi – zagony nie mogą zająć mu miejsca na podwórku
			if steps.slice(0, i).any(func(s): return data.buildings.get(s) != null and not farm.buildings.any(func(b): return J.eq(b.get("type"), s))):
				continue
			if free.call() < 20.0:
				return "saving"
			var r: Variant = exec.call({"type": "layoutField", "farmId": fid, "plotId": farm.plotId})
			if _ok(r):
				return "done"
			continue
		if data.buildings.get(step) != null:
			var def: Dictionary = data.buildings[step]
			var counts: Variant = F.get("buildingCount")
			var want_v: Variant = counts.get(step) if counts != null else null
			var want: float = want_v if want_v != null else 1.0
			var own: Array = farm.buildings.filter(func(b): return J.eq(b.get("type"), step))
			if not J.truthy(Progression.is_unlocked(data, farm, def.get("unlock"))):
				continue
			if float(own.size()) >= want:
				# rozbudowa, gdy pełno
				var full: Variant = J.find(own, func(b):
					if not SHEDS.has(b.type):
						return false
					if Livestock.occupancy(farm, b.id) < Livestock.building_def(data, b).capacity:
						return false
					var nxt: Variant = J.at(def.levels, int(b.level))
					return nxt != null and J.truthy(Progression.is_unlocked(data, farm, nxt.get("unlock"))))
				if full == null:
					continue
				var shed: Variant = SHEDS.get(step)
				var cap: float = Livestock.building_def(data, full).capacity if J.eq(shed, "cow") or J.eq(shed, "pig") else 0.0
				if (J.eq(shed, "cow") and J.nz(F.get("cows"), 0.0) <= cap) or (J.eq(shed, "pig") and J.nz(F.get("pigs"), 0.0) + J.nz(F.get("sows"), 0.0) <= cap):
					continue
				if free.call() < def.levels[int(full.level)].cost * 1.05:
					return "saving"
				exec.call({"type": "upgradeBuilding", "farmId": fid, "buildingId": full.id})
				return "done"
			var spot: Variant = Land.find_free_spot(state, data, farm, 1.0, step)
			if not J.truthy(spot):
				continue
			if free.call() < def.levels[0].cost + 20.0:
				return "saving"
			exec.call(J.merged({"type": "build", "farmId": fid, "kind": step}, spot))
			return "done"
		# maszyny
		if step == "tractor" or step == "newTractor":
			var model := "old" if step == "tractor" else "new"
			var tdef: Dictionary = data.machines.tractors[model]
			var tractor: Variant = farm.machines.get("tractor")
			if not J.truthy(Progression.is_unlocked(data, farm, tdef.get("unlock"))) or (tractor != null and J.eq(tractor.get("model"), model)) or (model == "old" and J.truthy(tractor)):
				continue
			if free.call() < tdef.price + 20.0:
				return "saving"
			if not J.truthy(Town.is_town_open(state, data)):
				return "none"
			exec.call({"type": "buyMachine", "farmId": fid, "item": step})
			return "done"
		var tool: Variant = data.machines.tools.get(step)
		if tool != null:
			if J.truthy(Machines.has_tool(farm, step)) or not J.truthy(Progression.is_unlocked(data, farm, tool.get("unlock"))):
				continue
			if free.call() < tool.price + 15.0:
				return "saving"
			if not J.truthy(Town.is_town_open(state, data)):
				return "none"
			exec.call({"type": "buyMachine", "farmId": fid, "item": step})
			return "done"
	return "none"


## Dokupione działki pod pole (bez działki domowej – ta jest osobnym krokiem 'homeField').
static func _field_plots(state: Dictionary, data: Dictionary, farm: Dictionary) -> Array:
	var seen := {}
	var ids: Array = []
	for b in farm.beds:
		if J.truthy(b.get("garden")):
			continue
		var key := J.str(b.plotId)
		if seen.has(key):
			continue
		seen[key] = true
		ids.append(b.plotId)
	return ids.filter(func(id): return not J.truthy(Land.plot_def(data, id).get("home")))


## Co posiać na zagonie teraz (wg profilu, z płodozmianem).
static func _choose_crop(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, bed: Dictionary) -> Variant:
	var cal: Dictionary = GameTime.calendar_of(state.time.minute, data)
	var crops: Variant = p.farming.get("crops")
	var list_v: Variant = crops.get(cal.season.id) if crops != null else null
	var list: Array = list_v if list_v != null else []
	# tylko to, co zdąży urosnąć przed zimą (ozimina zimuje)
	var ok: Array = list.filter(func(c): return J.truthy(Fields.can_sow(state, data, c)) and (J.truthy(Fields.crop_def(data, c).get("winterHardy")) or Fields.estimate_ready_day(state, data, c, cal.day + 1.0) != null))
	if ok.size() == 0:
		return null
	# kolejny zagon – kolejna uprawa z listy; płodozmian: nie to samo co poprzednio
	var idx := J.index_of(farm.beds.filter(func(b): return not J.truthy(b.get("garden"))), bed)
	var options: Array = ok.filter(func(c): return not J.eq(c, bed.get("lastCrop")))
	var pool: Array = options if options.size() > 0 else ok
	var k := idx % pool.size()
	return pool[k] if k >= 0 else null


static func _machine(data: Dictionary, farm: Dictionary, action: String, bed: Dictionary) -> bool:
	return J.truthy(Machines.has_tractor(farm)) and J.truthy(Machines.has_tool(farm, Work.machine_tool(data, action, bed)))


static func _go(data: Dictionary, farm: Dictionary, exec: Callable, bed: Dictionary, action: String, extra: Dictionary = {}) -> bool:
	if J.truthy(Work.bed_task(farm, bed.id)):
		return false
	var cmd := {"type": "fieldWork", "farmId": farm.id, "bedIds": [bed.id], "action": action, "method": "machine" if _machine(data, farm, action, bed) else "hand"}
	return _ok(exec.call(J.merged(cmd, extra)))


## Prace polowe: zbiór, orka, nawożenie, siew, odchwaszczanie.
static func _field_work(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable, free: Callable) -> void:
	var fid: Variant = farm.id
	var cal: Dictionary = GameTime.calendar_of(state.time.minute, data)
	# grządki ogródka (garden) obsługuje ai/branches.js – tu tylko zagony polowe
	var beds: Array = farm.beds.filter(func(b): return not J.truthy(b.get("garden")))
	if cal.season.id == "winter" or beds.size() == 0:
		return
	var queued: int = farm.work.queue.size()
	var limit := 14 if J.truthy(Machines.has_tractor(farm)) else 6
	if queued >= limit:
		return
	# żniwa zbożowe bez kombajnu – wynajem, gdy dużo gotowych zagonów
	var grain_ready: Array = beds.filter(func(b): return J.truthy(Fields.is_ready(b)) and J.truthy(Fields.crop_def(data, b.crop).get("grain")) and not J.truthy(Work.bed_task(farm, b.id)))
	if grain_ready.size() >= 3 and not J.truthy(Machines.has_tool(farm, "combine")) and not J.truthy(farm.machines.get("combineRental")) and free.call() > float(grain_ready.size()) * data.machines.combineRental.pricePerBed + 30.0:
		exec.call({"type": "rentCombine", "farmId": fid})
	var rented := {}
	var rental: Variant = farm.machines.get("combineRental")
	var rented_beds: Variant = rental.get("beds") if rental != null else null
	if rented_beds != null:
		for id in rented_beds:
			rented[J.str(id)] = true
	for bed in beds:
		if farm.work.queue.size() >= limit:
			break
		if J.truthy(Work.bed_task(farm, bed.id)) or rented.has(J.str(bed.id)):
			continue
		if J.truthy(Fields.is_ready(bed)):
			_go(data, farm, exec, bed, "harvest")
			continue
		if J.truthy(bed.get("crop")):
			if bed.weeds > 0.35 and bed.growth < 0.85 and (free.call() > 5.0 if _machine(data, farm, "weed", bed) else true):
				_go(data, farm, exec, bed, "weed")
			continue
		var crop: Variant = _choose_crop(state, data, farm, p, bed)
		if not J.truthy(crop):
			# na zapas: zaoranie ścierniska jesienią pod oziminę albo wiosną
			continue
		if not J.eq(bed.get("soil"), "plowed"):
			_go(data, farm, exec, bed, "plow")
			continue
		if bed.fertility < 0.85 and J.nz(farm.inventory.get("manure"), 0.0) >= 1.0:
			_go(data, farm, exec, bed, "fertilize", {"fert": "manure"})
			continue
		if free.call() < Fields.crop_def(data, crop).seedCost + 5.0:
			continue
		_go(data, farm, exec, bed, "sow", {"crop": crop})
	# łąka
	for m in farm.meadows:
		if not J.truthy(Fields.can_mow(state, data, farm, m).get("ok")) or farm.work.queue.any(func(t): return J.eq(t.get("plotId"), m.plotId)):
			continue
		exec.call({"type": "mow", "farmId": fid, "plotId": m.plotId, "method": "machine" if J.truthy(Machines.has_tractor(farm)) and J.truthy(Machines.has_tool(farm, "mower")) else "hand"})


## Zwierzęta: zakup do celu z profilu, krycie, sprzedaż tuczników i cieląt.
static func _herd(state: Dictionary, data: Dictionary, farm: Dictionary, p: Dictionary, exec: Callable, free: Callable) -> void:
	var F: Dictionary = p.farming
	var fid: Variant = farm.id
	var cows: Array = farm.livestock.filter(func(a): return J.eq(a.get("species"), "cow") and J.eq(a.get("role"), "cow"))
	var pigs: Array = farm.livestock.filter(func(a): return J.eq(a.get("species"), "pig"))
	var want_cows: float = J.nz(F.get("cows"), 0.0)
	# sprzedaż (skup żywca w miasteczku)
	if J.truthy(Town.is_town_open(state, data)):
		for a in pigs:
			if J.eq(a.get("role"), "fattener") and a.weight >= data.livestock.pig.targetWeight * J.nz(F.get("sellWeightFactor"), 1.0):
				exec.call({"type": "sellLivestock", "farmId": fid, "animalId": a.id})
		var shed: Variant = J.find(farm.buildings, func(b): return J.eq(b.get("type"), "cowshed"))
		for a in farm.livestock:
			if not J.eq(a.get("species"), "cow") or not J.eq(a.get("role"), "calf"):
				continue
			# cielę zostaje, jeśli w oborze będzie miejsce na krowę, a profil chce więcej krów
			if float(cows.size()) < want_cows and shed != null and Livestock.occupancy(farm, shed.id) < Livestock.building_def(data, shed).capacity:
				continue
			if a.ageDays >= 3.0:
				exec.call({"type": "sellLivestock", "farmId": fid, "animalId": a.id})
		for a in farm.livestock:
			if J.eq(a.get("species"), "cow") and J.eq(a.get("role"), "bull") and not J.truthy(F.get("bull")):
				exec.call({"type": "sellLivestock", "farmId": fid, "animalId": a.id})
		# zakupy
		if J.truthy(Progression.is_unlocked(data, farm, "cowshed")) and float(cows.size()) < want_cows:
			var cow_breed: Variant = J.nz(F.get("cowBreed"), "holstein")
			var price: float = data.livestock.shop.cow[cow_breed]
			if free.call() > price + 60.0:
				exec.call({"type": "buyLivestock", "farmId": fid, "kind": "cow", "breed": cow_breed})
		if J.truthy(F.get("bull")) and J.truthy(Progression.is_unlocked(data, farm, "bull")) and cows.size() >= 3 and not farm.livestock.any(func(a): return J.eq(a.get("role"), "bull")) and free.call() > data.livestock.shop.bull + 100.0:
			exec.call({"type": "buyLivestock", "farmId": fid, "kind": "bull"})
		var fatteners := 0.0
		for a in pigs:
			if J.eq(a.get("role"), "fattener"):
				fatteners += 1.0
		var pig_breed: Variant = J.nz(F.get("pigBreed"), "whitePig")
		if J.truthy(Progression.is_unlocked(data, farm, "pigsty")) and fatteners < J.nz(F.get("pigs"), 0.0):
			var price: float = data.livestock.shop.piglet[pig_breed]
			var i := fatteners
			while i < F.pigs and free.call() > price + 30.0:
				if not _ok(exec.call({"type": "buyLivestock", "farmId": fid, "kind": "piglet", "breed": pig_breed})):
					break
				i += 1.0
		var sows := 0.0
		for a in pigs:
			if J.eq(a.get("role"), "sow"):
				sows += 1.0
		if J.truthy(Progression.is_unlocked(data, farm, "sow")) and sows < J.nz(F.get("sows"), 0.0) and free.call() > data.livestock.shop.sow[pig_breed] + 60.0:
			exec.call({"type": "buyLivestock", "farmId": fid, "kind": "sow", "breed": pig_breed})
	# krycie: krowy bez byka – inseminacja, gdy laktacja słabnie; maciory – zawsze
	var bull: bool = farm.livestock.any(func(a): return J.eq(a.get("role"), "bull"))
	for a in farm.livestock:
		# JS: a.pregnantDays !== null (brak pola też oznacza „pomiń”)
		if not (a.has("pregnantDays") and a.pregnantDays == null):
			continue
		if J.eq(a.get("role"), "cow") and not bull and J.nz(a.get("lactation"), 0.0) < 0.7 and free.call() > 60.0:
			exec.call({"type": "breedAnimal", "farmId": fid, "animalId": a.id})
		if J.eq(a.get("role"), "sow") and not farm.livestock.any(func(x): return J.eq(x.get("motherId"), a.id) and J.eq(x.get("role"), "piglet")) and free.call() > 50.0:
			exec.call({"type": "breedAnimal", "farmId": fid, "animalId": a.id})


## Czy bot ma do zrobienia albo odkłada na odblokowaną już inwestycję z profilu (obora, ciągnik, działka…)?
## Próba „na sucho” – polecenia nie są wysyłane. Profil z rungsAfterInvest nie kupuje wtedy szczebli drzewka,
## żeby szczeble nie zjadały pieniędzy odkładanych na budynek.
static func invest_saving(state: Dictionary, data: Dictionary, farm, p) -> Variant:
	if not J.truthy(farming_active(data, farm, p)):
		return false
	# 'done' (stać nas na inwestycję) też wstrzymuje szczeble – inwestycja ma pierwszeństwo
	var dry := func(_cmd): return {"ok": false}
	var free := func() -> float: return farm.cash - J.nz(p.get("cashBuffer"), 0.0)
	return _invest(state, data, farm, p, dry, free) != "none"


## Codzienny obchód gospodarstwa rolnego bota.
static func ai_farming_daily(state: Dictionary, data: Dictionary, farm, p, exec, free_cash) -> Variant:
	if not J.truthy(farming_active(data, farm, p)):
		return "none"
	var F: Dictionary = p.farming
	var fid: Variant = farm.id
	var free: Callable = free_cash
	var t: Variant = farm.machines.get("tractor")
	if t != null and J.truthy(t.get("broken")) and J.truthy(Town.is_town_open(state, data)):
		exec.call({"type": "repairTractor", "farmId": fid, "mode": "fast" if free.call() > 300.0 else "slow"})
	elif t != null and not J.truthy(t.get("broken")) and t.condition < 0.35 and free.call() > 120.0:
		exec.call({"type": "repairTractor", "farmId": fid, "mode": "service"})
	if t != null and J.nz(farm.inventory.get("fuel"), 0.0) < 25.0 and free.call() > 30.0:
		exec.call({"type": "buy", "farmId": fid, "item": "fuel", "qty": 40.0})
	care_livestock(state, data, farm, p, exec)
	_herd(state, data, farm, p, exec, free)
	_field_work(state, data, farm, p, exec, free)
	_sell_produce(state, data, farm, p, exec)
	if J.truthy(F.get("insure")) and farm.beds.any(func(b): return J.truthy(b.get("crop"))) and not J.truthy(FarmTick.is_insured(state, data, farm)) and free.call() > 120.0:
		exec.call({"type": "buyInsurance", "farmId": fid})
	# śrutownik: pasza dla kur z własnego zboża
	if J.truthy(Machines.has_tool(farm, "mill")) and farm.animals.size() > 0 and farm.inventory.feed < 3.0:
		exec.call({"type": "millFeed", "farmId": fid, "bags": 3.0})
	# mleko na zamówienia: rezerwa = przyjęte dostawy
	var milk_orders := 0.0
	for o in state.orders.active:
		if J.eq(o.get("takenBy"), fid) and J.eq(o.get("item"), "milk"):
			milk_orders += o.qty
	if not J.eq(farm.get("dairyReserve"), milk_orders):
		exec.call({"type": "setDairyReserve", "farmId": fid, "liters": milk_orders})
	return _invest(state, data, farm, p, exec, free)


## Zamówienia rolne, które bot chce przyjąć (mleko na abonament, usługi, płody).
static func ai_accept_farm_order(state: Dictionary, data: Dictionary, farm, p, o) -> Variant:
	var F: Variant = p.get("farming")
	if not J.truthy(F):
		return false
	if J.truthy(o.get("service")):
		return J.truthy(Machines.has_tractor(farm)) and J.truthy(Machines.has_tool(farm, o.service)) and J.nz(F.get("services"), 0.0) > 0.0
	if J.eq(o.get("item"), "milk"):
		var daily := 0.0
		for a in farm.livestock:
			if J.truthy(Livestock.is_lactating(a)):
				daily += J.nz(a.get("yieldToday"), 0.0)
		return daily >= o.qty * (1.4 if J.truthy(o.get("subscription")) else 0.6) and J.nz(F.get("milkOrders"), 0.0) > 0.0
	return false
