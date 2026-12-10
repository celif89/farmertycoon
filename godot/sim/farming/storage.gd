class_name Storage
extends RefCounted
## Magazyny: stodoła (siano, słoma, kiszonka), spichlerz (zboże), piwniczka (ziemniaki, kapusta, dynie).
## Pojemność grupy = spiżarnia domowa + budynki danego typu. Co się nie zmieści – sprzedajemy od razu taniej.
## Warzywa powoli się psują (w piwniczce wolniej), siano gnije w zawilgoconej stodole w deszczowe dni.
## Odpowiednik src/sim/farming/storage.js.

const STORE_ITEMS := ["wheat", "barley", "potato", "cabbage", "pumpkin", "silage", "hay", "straw"]


## Typ budynku-magazynu, do którego należy towar (barn / granary / cellar) albo null.
static func store_group_of(data: Dictionary, item) -> Variant:
	for type in ["barn", "granary", "cellar"]:
		if J.includes(data.buildings[type].store, item):
			return type
	return null


## Ile miejsca zajmuje jednostka towaru (dynia = kilka kg).
static func unit_size(data: Dictionary, item) -> float:
	return data.buildings.storage.pumpkinKg if J.eq(item, "pumpkin") else 1.0


## JS: storeCapacity(data, farm, group)
static func store_capacity(data: Dictionary, farm, group) -> float:
	var def: Dictionary = data.buildings[group]
	var cap := 0.0
	for it in def.store:
		cap = cap + J.nz(data.buildings.storage.home.get(it), 0.0) * unit_size(data, it)
	for b in J.nz(farm.get("buildings"), []):
		if J.eq(b.type, group):
			cap += def.levels[int(b.level) - 1].capacity
	return cap


## JS: storeUsed(data, farm, group)
static func store_used(data: Dictionary, farm, group) -> float:
	var s := 0.0
	for it in data.buildings[group].store:
		s = s + J.nz(farm.inventory.get(it), 0.0) * unit_size(data, it)
	return s


## Ile jednostek towaru jeszcze się zmieści.
static func store_room(data: Dictionary, farm, item) -> float:
	var group: Variant = store_group_of(data, item)
	if group == null:
		return INF
	return maxf(0.0, floorf((store_capacity(data, farm, group) - store_used(data, farm, group)) / unit_size(data, item)))


## JS: hasBuilding(farm, type)
static func has_building(farm, type) -> bool:
	for b in J.nz(farm.get("buildings"), []):
		if J.eq(b.type, type):
			return true
	return false


static func _best_level(farm: Dictionary, type: String) -> float:
	var best := 0.0
	for b in J.nz(farm.get("buildings"), []):
		if J.eq(b.type, type):
			best = maxf(best, b.level)
	return best


## Cena „od ręki” (gdy brak miejsca w magazynie) i do wyceny majątku: część stałej ceny skupu
## (etap 5.1: z katalogu towarów – items.json → trade; zboże – cena skupu zboża w miasteczku).
static func quick_sale_price(state: Dictionary, data: Dictionary, item) -> float:
	var T: Dictionary = data.town
	var def: Variant = Goods.trade_def(data, item)
	var base := 0.0
	if def != null and J.truthy(def.get("market")):
		base = def.skup * def.market.basePrice
	else:
		base = J.nz(def.get("skupPrice") if def != null else null, 0.0)
	if J.truthy(T.grain.get(item)):
		var town: Variant = state.get("town")
		var g: Variant = town.grain.get(item) if town != null else null
		var factor: Variant = g.get("factor") if g != null else null
		base = T.grain[item].base * J.nz(factor, 1.0)
	return Economy.round_money(base * T.quickSaleFactor)


# ---------- dynie (każda ma swoją wagę – liczy się na konkursie) ----------
## JS: addPumpkins(farm, weights)
static func add_pumpkins(farm, weights) -> void:
	var list: Array = J.nz(farm.get("pumpkins"), []).duplicate()
	list.append_array(weights)
	farm["pumpkins"] = J.sort(list, func(a, b): return b - a)
	farm.inventory["pumpkin"] = float(farm.pumpkins.size())


## Zabiera n dyń – najpierw najmniejsze (największe zostają na konkurs).
static func take_pumpkins(farm, n) -> Array:
	var list: Array = J.nz(farm.get("pumpkins"), [])
	var taken := J.splice(list, int(maxf(0.0, float(list.size()) - n)), int(n))
	farm.inventory["pumpkin"] = float(list.size())
	return taken


## JS: takeItem(farm, item, qty)
static func take_item(farm, item, qty) -> float:
	if J.eq(item, "pumpkin"):
		return float(take_pumpkins(farm, qty).size())
	var n := minf(qty, J.nz(farm.inventory.get(item), 0.0))
	farm.inventory[item] = J.round((J.nz(farm.inventory.get(item), 0.0) - n) * 100.0) / 100.0
	return n


## Plon trafia do magazynu; nadwyżka sprzedana od razu po cenie „od ręki”.
## Zwraca { stored, sold, total }.
static func store_harvest(state: Dictionary, data: Dictionary, farm, item, qty, extra = {}) -> Dictionary:
	var room := store_room(data, farm, item)
	var stored := minf(qty, room)
	var sold: float = qty - stored
	if J.eq(item, "pumpkin"):
		var w: Variant = extra.get("weights") if extra != null else null
		var weights: Array = J.nz(w, []).duplicate()
		J.sort(weights, func(a, b): return b - a)
		add_pumpkins(farm, weights.slice(0, int(stored)))
	else:
		farm.inventory[item] = J.round((J.nz(farm.inventory.get(item), 0.0) + stored) * 100.0) / 100.0
	var total := 0.0
	if sold > 0.0:
		total = Economy.round_money(sold * quick_sale_price(state, data, item))
		if total > 0.0:
			Economy.earn(farm, total, "crops")
	return {"stored": stored, "sold": sold, "total": total}


## Raz dziennie: psucie się warzyw i kiszonki, gnicie siana w deszczowy dzień.
static func storage_midnight(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Dictionary:
	var rainy := J.truthy(opts.get("rainy"))
	var S: Dictionary = data.buildings.storage
	var lost := {}
	if farm.get("spoilAcc") == null:
		farm["spoilAcc"] = {}
	for item in STORE_ITEMS:
		var qty: float = J.nz(farm.inventory.get(item), 0.0)
		if qty <= 0.0:
			continue
		var rate: float = J.nz(S.spoilPerDay.get(item), 0.0)
		var group: Variant = store_group_of(data, item)
		if J.eq(group, "cellar"):
			var lvl := _best_level(farm, "cellar")
			rate *= data.buildings.cellar.levels[int(lvl) - 1].spoilFactor if lvl != 0.0 else S.outsideFactor
		elif rate > 0.0 and not has_building(farm, group):
			rate *= S.outsideFactor
		if rainy and J.eq(group, "barn") and (item == "hay" or item == "straw"):
			var lvl := _best_level(farm, "barn")
			rate += data.buildings.barn.levels[int(lvl) - 1].dampRot if lvl != 0.0 else data.buildings.barn.levels[0].dampRot * S.outsideFactor
		if rate <= 0.0:
			continue
		var acc: float = J.nz(farm.spoilAcc.get(item), 0.0) + qty * rate
		var n := minf(qty, floorf(acc))
		farm.spoilAcc[item] = acc - n
		if n > 0.0:
			take_item(farm, item, n)
			lost[item] = n
	return lost


## Ile worków paszy można zrobić ze zboża (śrutownik).
static func millable_bags(data: Dictionary, farm) -> float:
	var per: float = data.buildings.storage.millGrainPerBag
	return floorf((J.nz(farm.inventory.get("wheat"), 0.0) + J.nz(farm.inventory.get("barley"), 0.0)) / per)
