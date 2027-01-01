class_name Ranking
extends RefCounted
## Ranking gospodarstw na tablicy ogłoszeń – odpowiednik src/sim/ranking.js.
## Wartość majątku = gotówka + zwierzęta + budynki + zapasy.

const _NOT_LOOSE := ["egg", "eggPremium", "eggGolden", "feed", "oldHen", "rooster", "chick"]


static func animal_value(data: Dictionary, animal) -> float:
	var shop: Dictionary = data.balance.shop
	var value: float = Breeds.breed_def(data, animal.get("breed")).value
	if J.eq(animal.get("stage"), "chick"):
		return maxf(shop.buys.chick, value * 0.3)
	if J.eq(animal.get("sex"), "rooster"):
		return maxf(shop.buys.rooster, value * 0.8)
	var b: Dictionary = data.balance.hens
	var age: float = animal.ageDays
	var k: float = 1.0 if age <= b.layDeclineStartDays else maxf(0.3, 1.0 - (age - b.layDeclineStartDays) / (b.layStopDays - b.layDeclineStartDays))
	return value * k


## Suma połowy cen włączonych urządzeń (JS: devices(auto) w farmWealth).
static func _devices(data: Dictionary, auto) -> float:
	var s := 0.0
	for e in J.entries(J.nz(auto, {})):
		var add := 0.0
		if J.truthy(e[1]):
			var d: Variant = data.automation.devices.get(e[0])
			var cost: Variant = d.get("cost") if d != null else null
			add = (cost if cost != null else 0.0) * 0.5
		s = s + add
	return s


static func farm_wealth(data: Dictionary, farm, state = null) -> float:
	var shop: Dictionary = data.balance.shop
	var inv: Dictionary = farm.inventory
	var v: float = farm.cash
	if J.truthy(state):
		for p in Land.farm_plots(state, farm):
			if not J.truthy(data.map.plots[p].get("home")):
				v += Land.plot_price(data, p) * 0.8
	v += J.nz(inv.get("eggPremium"), 0.0) * shop.buys.eggPremium + J.nz(inv.get("eggGolden"), 0.0) * shop.buys.eggGolden
	for a in farm.animals:
		v += animal_value(data, a)
	for c in farm.coops:
		v += SimState.coop_level_def(data, c).value
		if J.truthy(c.get("insulated")):
			v += shop.sells.insulation * 0.5
	for e in J.entries(farm.upgrades):
		if J.truthy(e[1]):
			v += J.nz(shop.sells.get(e[0]), 0.0) * 0.5
	# etap 5.1: sprzęt automatyzujący – połowa ceny (jak narzędzia)
	for c in farm.coops:
		v += _devices(data, c.get("auto"))
	for b in J.nz(farm.get("buildings"), []):
		v += _devices(data, b.get("auto"))
	for auto in J.values(J.nz(farm.get("auto"), {})):
		v += _devices(data, auto)
	var stall_egg: Variant = null
	var stall: Variant = farm.get("stall")
	if stall != null and stall.get("goods") != null:
		stall_egg = stall.goods.get("egg")
	v += (J.nz(inv.get("egg"), 0.0) + J.nz(stall_egg, 0.0)) * Goods.market_def(data, "egg").basePrice * 0.7
	v += J.nz(inv.get("feed"), 0.0) * shop.sells.feed * 0.8
	# etap 4: krowy i świnie, budynki gospodarskie, maszyny, zapasy w magazynach, zagony
	for a in J.nz(farm.get("livestock"), []):
		v += Rabbits.rabbit_value(data, a) if J.eq(a.get("species"), "rabbit") else Livestock.beast_value(data, a, state)
	for b in J.nz(farm.get("buildings"), []):
		var levels: Array = data.buildings[b.type].levels
		var i := 0.0
		while i < b.level:
			v += J.nz(levels[int(i)].get("cost"), 0.0) * 0.6
			i += 1.0
	v += Machines.machines_value(data, farm)
	# etap 6.1: wóz i busik – połowa ceny (jak narzędzia)
	if farm.get("region") is Dictionary:
		for id in farm.region.vehicles:
			v += data.region.vehicles[id].price * 0.5
	# etap 6.3: dług w banku nie jest majątkiem
	if farm.get("bank") is Dictionary and farm.bank.loan != null:
		v -= farm.bank.loan.left
	if state != null and J.truthy(state.get("town")):
		for item in Storage.STORE_ITEMS:
			v += J.nz(inv.get(item), 0.0) * Storage.quick_sale_price(state, data, item)
	v += float(J.nz(farm.get("beds"), []).size()) * data.crops.bed.markCost
	# etap 5: rozwój gospodarstwa – szczeble drzewka (narzędzia i wiedza) liczą się za połowę ceny
	var dev: Variant = farm.get("development")
	for id in J.nz(dev.get("owned") if dev != null else null, []):
		var r: Variant = Progression.rung_def(data, id)
		var cash: Variant = r.get("cash") if r != null else null
		v += (cash if cash != null else 0.0) * 0.5
	# etap 5: rodziny pszczele, drzewa w sadzie i płody na sprzedaż (miód, warzywa, owoce) po cenie skupu sklepu
	var hs := 0.0
	for h in J.nz(farm.get("hives"), []):
		hs = hs + data.bees.prices.colony * 0.6 * minf(1.0, h.strength / data.bees.colony.startStrength)
	v += hs
	var ts := 0.0
	for t in J.nz(farm.get("trees"), []):
		var kind: Variant = data.orchard.kinds.get(t.kind)
		var sapling: Variant = kind.get("sapling") if kind != null else null
		ts = ts + (sapling if sapling != null else 0.0) * (1.0 if J.truthy(t.get("old")) else 1.0 + minf(2.0, t.age / 40.0))
	v += ts
	for e in J.entries(inv):
		var item: String = e[0]
		var q: Variant = e[1]
		if J.is_number(q) and q > 0.0 and not J.includes(_NOT_LOOSE, item) and not J.includes(Storage.STORE_ITEMS, item) and J.truthy(shop.buys.get(item)):
			v += q * shop.buys[item] * 0.7
	return J.round(v * 100.0) / 100.0


## Ranking: posortowana lista { farm, wealth, hens, marketShare, position }.
static func ranking(state: Dictionary, data: Dictionary) -> Array:
	var total_week := 0.0
	for f in state.farms:
		total_week = total_week + f.stats.weekMarketSold
	var rows: Array = []
	for farm in state.farms:
		var hens := 0.0
		for a in farm.animals:
			if J.eq(a.get("stage"), "adult") and J.eq(a.get("sex"), "hen"):
				hens += 1.0
		rows.append({
			"farm": farm,
			"wealth": farm_wealth(data, farm, state),
			"hens": hens,
			"breeds": float(J.keys(J.nz(farm.get("book"), {})).size()),
			"marketShare": farm.stats.weekMarketSold / total_week if total_week > 0.0 else 0.0,
		})
	J.sort(rows, func(a, b): return b.wealth - a.wealth)
	for i in rows.size():
		rows[i].position = float(i + 1)
	return rows


static func rank_of(state: Dictionary, data: Dictionary, farm_id) -> Variant:
	for r in ranking(state, data):
		if J.eq(r.farm.id, farm_id):
			return r.position
	return null
