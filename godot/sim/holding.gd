class_name Holding
extends RefCounted
## Tymczasowy kojec i kontrola rozrodu (etap 5.1) – odpowiednik src/sim/holding.js.
##
## Kojec (`farm.holding`): zwierzęta, które nie zmieściły się w budynkach (np. stary zapis z przepełnioną klatką).
## Trzyma je sąsiad – nie jedzą z naszych zapasów i nie starzeją się; gracz sprzedaje je do skupu albo przenosi,
## gdy zrobi miejsce. Wpis: { kind: 'hen' | 'beast', fromId, animal }.
## Rozród: `b.breeding === false` = samiec oddzielony (króliki, byk w oborze) – żadnych nowych ciąż.


static func _fail(error: String, extra: Dictionary = {}) -> Dictionary:
	return J.merged({"ok": false, "error": error}, extra)


## Gatunek zwierzęcia z kojca: 'hen' (kury, koguty, pisklęta) albo species (cow | pig | rabbit).
static func holding_species(entry) -> Variant:
	return "hen" if entry.get("kind") == "hen" else entry.animal.get("species")


## Cena w skupie za zwierzę z kojca (kury – jak w sklepie „na rosół”, reszta – skup w miasteczku).
static func holding_price(state: Dictionary, data: Dictionary, farm, entry) -> Variant:
	var a: Dictionary = entry.animal
	if entry.get("kind") == "hen":
		var item := "chick" if a.get("stage") == "chick" else ("rooster" if a.get("sex") == "rooster" else "oldHen")
		return Economy.get_price(state, data, "shop", item, farm.id, "sell")
	if a.get("species") == "rabbit":
		return Rabbits.rabbit_sale_price(state, data, farm, a, "town")
	# ssące prosię bez matki – skup płaci jak za warchlaka o połowę taniej
	var p: Variant = Livestock.beast_sale_price(state, data, a)
	if J.truthy(p):
		return p
	return Economy.round_money(data.livestock.shop.pigletSell * 0.5)


## JS: export const holdingHandlers = { holdingSell, holdingPlace, setBreeding }
static func handlers() -> Dictionary:
	return {
		"holdingSell": cmd_holding_sell,
		"holdingPlace": cmd_holding_place,
		"setBreeding": cmd_set_breeding,
	}


## Sprzedaż zwierząt z kojca do skupu: jedno (animalId) albo wszystkie (all: true).
static func cmd_holding_sell(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var animal_id: Variant = cmd.get("animalId")
	var all: bool = J.truthy(cmd.get("all", false))
	var list: Array = J.nz(farm.get("holding"), [])
	var sold: Array = list.duplicate() if all else list.filter(func(e): return J.eq(e.animal.get("id"), animal_id))
	if sold.size() == 0:
		return _fail("unknownAnimal" if list.size() > 0 else "holdingEmpty")
	var total := 0.0
	for e in sold:
		var price: float = holding_price(state, data, farm, e)
		total += price
		if e.get("kind") == "beast":
			Records.beast_gone(state, data, farm, e.animal, "sold", price)
	total = Economy.round_money(total)
	farm["holding"] = list.filter(func(e): return not J.includes(sold, e))
	Economy.earn(farm, total, "animals")
	farm.stats["animalsSold"] = J.nz(farm.stats.get("animalsSold"), 0.0) + float(sold.size())
	return {"ok": true, "events": [{"type": "holdingSold", "farmId": farm.id, "count": float(sold.size()), "total": total}]}


## Przeniesienie zwierzęcia z kojca do kurnika/budynku z wolnym miejscem.
static func cmd_holding_place(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var animal_id: Variant = cmd.get("animalId")
	var place_id: Variant = cmd.get("placeId")
	var entry: Variant = J.find(J.nz(farm.get("holding"), []), func(e): return J.eq(e.animal.get("id"), animal_id))
	if entry == null:
		return _fail("unknownAnimal")
	var place: Variant = Capacity.find_place(farm, place_id)
	if place == null or not J.eq(Capacity.species_of_place(data, place), holding_species(entry)):
		return _fail("unknownBuilding")
	# kogut nie zajmuje miejsca kur (własna grzęda) – limit kogutów pilnuje moveAnimal; tu prosto: kury i pisklęta
	var takes_place: bool = not (entry.get("kind") == "hen" and entry.animal.get("sex") == "rooster" and entry.animal.get("stage") == "adult")
	if takes_place and Capacity.used_places(farm, place) >= Capacity.capacity_of(data, place):
		return _fail("coopFull" if Capacity.is_coop_place(place) else "shedFull")
	var a: Dictionary = entry.animal
	if entry.get("kind") == "hen":
		a["coopId"] = place.id
		a["motherId"] = null
		farm.animals.append(a)
	else:
		a["buildingId"] = place.id
		a["place"] = "inside"
		a["trip"] = null
		farm.livestock.append(a)
	farm["holding"] = farm.holding.filter(func(e): return not is_same(e, entry))
	return {"ok": true, "events": [{"type": "holdingPlaced", "farmId": farm.id, "animalId": animal_id, "placeId": place_id}]}


## „Oddziel samca” (on: false) / „Połącz parę” (on: true) – kontrola rozrodu w klatce albo oborze.
static func cmd_set_breeding(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary:
	var building_id: Variant = cmd.get("buildingId")
	var b: Variant = J.find(J.nz(farm.get("buildings"), []), func(x): return J.eq(x.get("id"), building_id))
	if b == null:
		return _fail("unknownBuilding")
	var def: Variant = data.buildings.get(b.get("type"))
	var species: Variant = def.get("species") if def != null else null
	if not J.includes(["rabbit", "cow"], species):
		return _fail("unknownBuilding")
	b["breeding"] = J.truthy(cmd.get("on"))
	if not b.breeding:
		b["breedPaused"] = false
	return {"ok": true, "events": [{"type": "breedingSet", "farmId": farm.id, "buildingId": building_id, "on": b.breeding}]}
