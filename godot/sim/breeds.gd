class_name Breeds
extends RefCounted
## Rasy i rzadkość kur (src/data/breeds.json) oraz prosta dziedziczność – odpowiednik src/sim/breeds.js.
## Pisklę dziedziczy rasę po matce albo ojcu (50/50), z małą szansą na „awans” rzadkości.


static func breed_def(data: Dictionary, breed_id) -> Dictionary:
	var b: Variant = data.breeds.breeds.get(J.str(breed_id)) if breed_id != null else null
	return b if b != null else data.breeds.breeds.white


static func rarity_def(data: Dictionary, rarity_id) -> Dictionary:
	for r in data.breeds.rarities:
		if J.eq(r.id, rarity_id):
			return r
	return data.breeds.rarities[0]


static func rarity_of(data: Dictionary, breed_id) -> Variant:
	return breed_def(data, breed_id).get("rarity")


static func rarity_rank(data: Dictionary, breed_id) -> float:
	return rarity_def(data, rarity_of(data, breed_id)).rank


## Rasy danej rzadkości.
static func breeds_of_rarity(data: Dictionary, rarity_id) -> Array:
	var out: Array = []
	for e in J.entries(data.breeds.breeds):
		if J.eq(e[1].get("rarity"), rarity_id):
			out.append(e[0])
	return out


## Klasa jajek danej rasy: 'egg' | 'eggPremium' | 'eggGolden'.
static func egg_class_of(data: Dictionary, breed_id) -> String:
	var c: Variant = breed_def(data, breed_id).get("eggClass")
	return c if c != null else "egg"


## Rasa pisklęcia. mother/father – id ras (ojciec może być null).
## Zwraca { breed, upgraded }.
static func inherit_breed(state: Dictionary, data: Dictionary, farm, mother_breed, father_breed) -> Dictionary:
	var inh: Dictionary = data.breeds.inheritance
	var breed: Variant = father_breed if J.truthy(father_breed) and SimRng.random(state) < 0.5 else mother_breed
	var rank := rarity_rank(data, breed)
	var pure: bool = J.truthy(father_breed) and J.eq(father_breed, mother_breed) and rank >= 1.0
	var up: Variant = J.at(inh.upgrade, int(rank))
	var chance: float = (up if up != null else 0.0) * (inh.pureBredBonus if pure else 1.0)
	chance = Params.param(data, farm, "rareChance", chance)
	var rarities: Array = data.breeds.rarities
	if rank < float(rarities.size()) - 1.0 and SimRng.random(state) < chance:
		var options := breeds_of_rarity(data, rarities[int(rank) + 1].id)
		if options.size() > 0:
			return {"breed": SimRng.pick(state, options), "upgraded": true}
	# bardzo mała szansa na legendę z każdego rasowego wylęgu
	if rank >= 1.0 and SimRng.random(state) < Params.param(data, farm, "rareChance", inh.legendaryFromAny):
		var legends := breeds_of_rarity(data, rarities.back().id)
		if legends.size() > 0:
			return {"breed": SimRng.pick(state, legends), "upgraded": true}
	return {"breed": breed, "upgraded": false}


## Wpis do Księgi kur gospodarstwa.
static func record_in_book(state: Dictionary, data: Dictionary, farm, breed_id) -> bool:
	var day := floorf(state.time.minute / data.balance.time.minutesPerDay) + 1.0
	var key := J.str(breed_id)
	var entry: Variant = farm.book.get(key)
	if J.truthy(entry):
		entry.count += 1.0
		return false
	farm.book[key] = {"firstDay": day, "count": 1.0}
	return true
