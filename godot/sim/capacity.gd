class_name Capacity
extends RefCounted
## Pojemność budynków – TWARDY LIMIT (etap 5.1) – odpowiednik src/sim/capacity.js.
##
## BŁĄD z etapu 5: w klatce na 6 miejsc żyło 26 królików. Przyczyna: narodziny (młode króliki, prosięta po odsadzeniu,
## cielęta) nie sprawdzały wolnych miejsc, a kurnik liczył tylko dorosłe kury – sklep sprzedawał kury, choć pisklęta
## za chwilę miały dorosnąć. Przepełnienie było „ściskiem” (więcej chorób), a gracz nie miał wyjścia.
##
## Zasady:
## - miejsca zajmuje KAŻDE zwierzę w budynku (także młode i ssące prosięta), w kurniku: dorosłe kury + pisklęta
##   (kogut ma własną grzędę – limit kogutów osobno, balance.hens.maxRoostersPerCoop);
## - ciąża rezerwuje miejsca na przyszłe młode (`reservedPlaces`) – zakup i krycie biorą je pod uwagę;
## - samica zachodzi w ciążę tylko wtedy, gdy jest miejsce na najmniejszy miot; poród daje tylu młodych, ilu się zmieści;
## - „ciasno” (≥ capacityRules.crowdShare miejsc) = więcej chorób i ostrzeżenie zawczasu;
## - siatka bezpieczeństwa: `enforceCapacity` (po wczytaniu zapisu i co północ) przenosi nadwyżkę do innego budynku
##   z miejscem albo do tymczasowego kojca `farm.holding` (u sąsiada) – zwierzęta nie przepadają.


static func is_coop_place(place) -> bool:
	return place != null and typeof(place) == TYPE_DICTIONARY and typeof(place.get("nest")) == TYPE_ARRAY


static func _building_cap(data: Dictionary, b) -> float:
	var def: Variant = data.buildings.get(b.get("type"))
	if def == null:
		return 0.0
	var levels: Variant = def.get("levels")
	if levels == null:
		return 0.0
	var lv_num: Variant = b.get("level")
	if not J.is_number(lv_num):
		return 0.0
	var i: float = lv_num - 1.0
	if i < 0.0 or i != floorf(i) or i >= levels.size():
		return 0.0
	return J.nz(levels[int(i)].get("capacity"), 0.0)


## Pojemność miejsca: kurnik albo budynek ze zwierzętami.
static func capacity_of(data: Dictionary, place) -> float:
	return SimState.coop_level_def(data, place).capacity if is_coop_place(place) else _building_cap(data, place)


## Zwierzęta zajmujące miejsca w danym kurniku/budynku.
static func occupants_of(farm, place) -> Array:
	if is_coop_place(place):
		return farm.animals.filter(func(a): return J.eq(a.get("coopId"), place.id) and (a.get("stage") == "chick" or a.get("sex") == "hen"))
	return J.nz(farm.get("livestock"), []).filter(func(a): return J.eq(a.get("buildingId"), place.id))


static func used_places(farm, place) -> float:
	return float(occupants_of(farm, place).size())


## Ile młodych przyjdzie na świat z ciąż w tym budynku (najmniejszy miot) – te miejsca są już zajęte „na zapas”.
static func reserved_places(data: Dictionary, farm, place) -> float:
	if is_coop_place(place):
		return 0.0 # kurnik: wylęg sprawdza nurseryRoom (animals.gd) i miejsce przy klucie
	var n := 0.0
	for a in occupants_of(farm, place):
		if a.get("pregnantDays") == null:
			continue
		n += young_per_birth(data, a.get("species"))
	return n


## Najmniejsza liczba młodych z jednego porodu (rezerwacja miejsc i warunek krycia).
static func young_per_birth(data: Dictionary, species) -> float:
	if J.eq(species, "rabbit"):
		return data.rabbits.litter[0]
	if J.eq(species, "pig"):
		return data.livestock.pig.litter[0]
	return 1.0


## Wolne miejsca (z rezerwacją na młode w drodze).
static func free_places(data: Dictionary, farm, place) -> float:
	return capacity_of(data, place) - used_places(farm, place) - reserved_places(data, farm, place)


## Wolne miejsca w chwili porodu/wylęgu (bez rezerwacji – rodzące się młode właśnie ją „odbierają”).
static func room_now(data: Dictionary, farm, place) -> float:
	return maxf(0.0, capacity_of(data, place) - used_places(farm, place))


## Zapełnienie 0..1+ (z rezerwacją).
static func fill_share(data: Dictionary, farm, place) -> float:
	var cap := capacity_of(data, place)
	return (used_places(farm, place) + reserved_places(data, farm, place)) / cap if cap > 0.0 else 0.0


## „Ciasno”: zapełnienie ≥ capacityRules.crowdShare – więcej chorób, ostrzeżenie dla gracza.
static func is_nearly_full(data: Dictionary, farm, place) -> bool:
	return fill_share(data, farm, place) >= data.balance.capacityRules.crowdShare


## Czy można dziś kryć/zapładniać w tym budynku: rozród włączony i jest miejsce na najmniejszy miot.
static func can_breed_in(data: Dictionary, farm, place, species) -> bool:
	return not J.eq(place.get("breeding"), false) and free_places(data, farm, place) >= young_per_birth(data, species)


## Wszystkie miejsca ze zwierzętami: kurniki i budynki z gatunkiem.
static func animal_places(data: Dictionary, farm) -> Array:
	var out: Array = farm.coops.duplicate()
	for b in J.nz(farm.get("buildings"), []):
		var def: Variant = data.buildings.get(b.get("type"))
		if def != null and J.truthy(def.get("species")):
			out.append(b)
	return out


## Gatunek miejsca: 'hen' dla kurnika, inaczej buildings.json → species.
static func species_of_place(data: Dictionary, place) -> Variant:
	if is_coop_place(place):
		return "hen"
	var def: Variant = data.buildings.get(place.get("type"))
	return J.nz(def.get("species") if def != null else null, null)


static func _young_first(a) -> float:
	var role: Variant = a.get("role")
	return 0.0 if a.get("stage") == "chick" or J.includes(["kit", "piglet", "calf"], role) else 1.0


## Siatka bezpieczeństwa: nadwyżka ponad pojemność → inny budynek tego gatunku z miejscem albo tymczasowy kojec.
## Najpierw przenosimy młode (pisklęta, króliczki, prosięta, cielęta), potem resztę; nigdy kwoki na jajach.
## Zwraca liczbę zwierząt odesłanych do kojca (przeniesione między budynkami się nie liczą).
static func enforce_capacity(state: Dictionary, data: Dictionary, farm, events = []) -> float:
	if farm.get("holding") == null:
		farm["holding"] = []
	var held := 0.0
	for place in animal_places(data, farm):
		var cap := capacity_of(data, place)
		var over := used_places(farm, place) - cap
		if over <= 0.0:
			continue
		var coop := is_coop_place(place)
		var movable: Array = occupants_of(farm, place).filter(func(a): return not J.truthy(a.get("brood")) and a.get("activity") != "roof" and not J.truthy(a.get("trip")))
		J.sort(movable, func(x, y): return _young_first(x) - _young_first(y))
		for a in movable:
			if over <= 0.0:
				break
			# ssące prosię idzie razem z matką – zostawiamy, jeśli to możliwe (najpierw inne)
			var target: Variant = null
			var sp: Variant = species_of_place(data, place)
			for p in animal_places(data, farm):
				if not is_same(p, place) and J.eq(species_of_place(data, p), sp) and room_now(data, farm, p) > 0.0:
					target = p
					break
			if target != null:
				if coop:
					a.coopId = target.id
				else:
					a.buildingId = target.id
			else:
				if coop:
					farm.animals = farm.animals.filter(func(x): return not is_same(x, a))
				else:
					farm.livestock = farm.livestock.filter(func(x): return not is_same(x, a))
				farm.holding.append({"kind": "hen" if coop else "beast", "fromId": place.id, "animal": a})
				held += 1.0
			over -= 1.0
	if held != 0.0:
		events.append({"type": "holdingPen", "farmId": farm.id, "count": held, "total": float(farm.holding.size())})
	return held


## Ostrzeżenie „ciasno” zawczasu: raz, gdy budynek przekroczy capacityRules.crowdShare (flaga `crowdWarned`
## zeruje się, gdy znów zrobi się luźno). Wołane co godzinę.
static func crowd_warnings(data: Dictionary, farm, events = []) -> void:
	for place in animal_places(data, farm):
		if is_coop_place(place):
			continue # kurnik: pełny = brak wylęgu i zakupu (osobne komunikaty), bez chorób ze ścisku
		var crowded := is_nearly_full(data, farm, place)
		if crowded and not J.truthy(place.get("crowdWarned")):
			events.append({"type": "placeCrowded", "farmId": farm.id, "placeId": place.id, "species": species_of_place(data, place),
				"used": used_places(farm, place), "reserved": reserved_places(data, farm, place), "capacity": capacity_of(data, place)})
		if crowded != J.truthy(place.get("crowdWarned")):
			place["crowdWarned"] = crowded


## Miejsce o danym id (kurnik albo budynek).
static func find_place(farm, id) -> Variant:
	var c: Variant = SimState.find_coop(farm, id)
	if c != null:
		return c
	return J.find(J.nz(farm.get("buildings"), []), func(b): return J.eq(b.get("id"), id))
