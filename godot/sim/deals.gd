extends RefCounted
## Etap 6.2 (tylko Godot): zaufanie wsi i rozliczanie umów na dostawy. Dane: region.json → trust, contract.
## Stan: farm.region.trust = { wieś: 0..100 }, farm.region.contracts = { wieś: umowa }, farm.region.done = { wieś: ile dotrzymanych umów }.
## Umowa: { item, qty (jedna dostawa), times, every, price, bonus, start, k (zaliczone dostawy), delivered (razem sztuk), due (do którego dnia), late }.
## Ten plik nie zna region.gd (to region.gd korzysta z niego przy wycenie i powrocie kursu); oferty i podpisywanie: contracts.gd.


static func ensure(farm: Dictionary, data: Dictionary) -> void:
	var R: Dictionary = farm.region
	if not R.has("trust"):
		# zapis z etapu 6.1: wsie pamiętają dotychczasowe dostawy
		R["trust"] = {}
		var T: Dictionary = data.region.trust
		for id in R.visits:
			R.trust[id] = minf(float(T.tiers[2].min), float(R.visits[id]) * float(T.perTrip) + float(J.nz(R.sold.get(id), 0.0)) / float(T.zlPerPoint))
	for key in ["offers", "contracts", "done"]:
		if not R.has(key):
			R[key] = {}


static func trust(farm: Dictionary, village: String) -> float:
	return float(J.nz(farm.region.trust.get(village), 0.0))


## Numer progu zaufania (0…).
static func tier_index(data: Dictionary, farm: Dictionary, village: String) -> int:
	var t := trust(farm, village)
	var out := 0
	for i in data.region.trust.tiers.size():
		if t + 1e-6 >= float(data.region.trust.tiers[i].min):
			out = i
	return out


static func tier(data: Dictionary, farm: Dictionary, village: String) -> Dictionary:
	return data.region.trust.tiers[tier_index(data, farm, village)]


## Zmiana zaufania (exact – dokładnie tyle, bez premii trustGain); przekroczenie progu w górę daje zdarzenie trustTier.
static func add_trust(data: Dictionary, farm: Dictionary, village: String, n: float, events: Array, exact: bool = false) -> void:
	var before := tier_index(data, farm, village)
	var gain: float = Params.param(data, farm, "trustGain", n) if n > 0.0 and not exact else n
	farm.region.trust[village] = clampf(trust(farm, village) + gain, 0.0, 100.0)
	var now := tier_index(data, farm, village)
	if now > before:
		events.append({"type": "trustTier", "farmId": farm.id, "village": village, "tier": now, "name": data.region.trust.tiers[now].name})


## Umowa z tą wsią albo null.
static func contract_of(farm: Dictionary, village: String) -> Variant:
	return farm.region.contracts.get(village)


## Ile sztuk brakuje do końca umowy i do najbliższej dostawy.
static func left_total(c: Dictionary) -> float:
	return maxf(0.0, float(c.qty) * float(c.times) - float(c.delivered))


static func left_now(c: Dictionary) -> float:
	return maxf(0.0, float(c.qty) * (float(c.k) + 1.0) - float(c.delivered))


## Ile sztuk z ładunku idzie na umowę i za ile: { item, n, value } albo null. Nadwyżka sprzedaje się zwyczajnie.
static func split(farm: Dictionary, village: String, cargo: Dictionary, milk_quality: float = 1.0) -> Variant:
	var c: Variant = contract_of(farm, village)
	if c == null or float(J.nz(cargo.get(c.item), 0.0)) <= 0.0:
		return null
	var n := minf(float(cargo[c.item]), left_total(c))
	return {"item": c.item, "n": n, "value": Economy.round_money(n * float(c.price) * (milk_quality if J.eq(c.item, "milk") else 1.0))} if n > 0.0 else null


## Towar dojechał: dopisz dostawę do umowy. Zwraca premię (gdy to była ostatnia dostawa).
static func deliver(data: Dictionary, farm: Dictionary, village: String, n: float, events: Array) -> float:
	var c: Dictionary = contract_of(farm, village)
	c.delivered += n
	var parts := 0
	while float(c.k) < float(c.times) and float(c.delivered) + 1e-6 >= float(c.qty) * (float(c.k) + 1.0):
		c.k += 1.0
		parts += 1
	if parts == 0:
		return 0.0
	c.late = false
	c.due = float(c.start) + float(c.every) * (float(c.k) + 1.0)
	var T: Dictionary = data.region.trust
	add_trust(data, farm, village, float(T.contractPart) * parts, events)
	if float(c.k) < float(c.times):
		events.append({"type": "contractPart", "farmId": farm.id, "village": village, "k": c.k, "times": c.times, "due": c.due})
		return 0.0
	farm.region.contracts.erase(village)
	farm.region.done[village] = float(J.nz(farm.region.done.get(village), 0.0)) + 1.0
	farm.reputation = clampf(farm.reputation + float(data.region.contract.rep), 0.0, 100.0)
	add_trust(data, farm, village, float(T.contractDone), events)
	events.append({"type": "contractDone", "farmId": farm.id, "village": village, "item": c.item, "bonus": c.bonus})
	return float(c.bonus)
