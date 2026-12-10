class_name NavAnimals
extends RefCounted
## Trasy zwierząt między „miejscami”: inside (budynek) → pen (wybieg) → meadow (łąka).
## Jeden kod dla każdego gatunku: punkty przejścia (drzwi, brama wybiegu, brama działki, drogi)
## biorą się z budynku i z mapy, a gatunek mówi tylko, dokąd w ogóle chodzi (livestock.json → movement.places).
## Odpowiednik src/sim/nav/animals.js.

const PLACE_ORDER := ["inside", "pen", "meadow"]


## Numer zwierzęcia w budynku (do stałych miejsc w środku / na wybiegu / na łące).
static func slot_of(farm, a) -> Variant:
	var same: Array = []
	var livestock: Variant = farm.get("livestock")
	if livestock != null:
		for x in livestock:
			if J.eq(x.get("buildingId"), a.get("buildingId")):
				same.append(x)
	# indexOf – ten sam obiekt (tożsamość, nie zawartość)
	var idx := -1
	for k in same.size():
		if is_same(same[k], a):
			idx = k
			break
	return {"i": maxf(0.0, float(idx)), "n": maxf(1.0, float(same.size()))}


## Punkt „spoczynku” zwierzęcia w danym miejscu.
static func place_point(data: Dictionary, site, place, slot, meadow_plot_id) -> Variant:
	if J.eq(place, "inside"):
		return site.inside.call(slot.i, slot.n)
	if J.eq(place, "pen"):
		return site.penSpot.call(slot.i, slot.n)
	if J.eq(place, "meadow") and J.truthy(meadow_plot_id):
		return NavSites.meadow_spot(data, meadow_plot_id, slot.i, slot.n)
	return site.inside.call(slot.i, slot.n)


## Trasa w kierunku „na zewnątrz” (inside → pen → meadow). Zwraca listę punktów.
## Na łąkę: przez drzwi, w poprzek wybiegu do bramy, po podwórku do bramy działki, drogą do łąki.
static func _outward(state: Dictionary, data: Dictionary, b, site, from, to, slot, meadow_plot_id) -> Dictionary:
	var pts: Array = []
	if J.eq(from, "inside"):
		pts.append(site.inside.call(slot.i, slot.n))
		pts.append(site.doorIn)
		pts.append(site.doorOut)
	if J.eq(from, "pen"):
		pts.append(site.penSpot.call(slot.i, slot.n))
	if J.eq(to, "pen"):
		pts.append(site.penSpot.call(slot.i, slot.n))
		return {"pts": pts, "blocked": false}
	# na łąkę
	pts.append(site.gateIn)
	pts.append(site.gateOut)
	var spot: Dictionary = NavSites.meadow_spot(data, meadow_plot_id, slot.i, slot.n)
	var r: Dictionary = NavRoutes.plan_route(state, data, J.merged({"plotId": b.plotId}, site.gateOut), J.merged({"plotId": meadow_plot_id}, spot), {"mode": "animal"})
	pts.append_array(r.pts.slice(1))
	return {"pts": pts, "blocked": r.blocked}


## Trasa zwierzęcia z miejsca do miejsca (dowolny kierunek) wraz z pomiarem.
## Zwraca { pts, m, blocked } albo null, gdy zwierzę nie ma budynku.
static func animal_route(state: Dictionary, data: Dictionary, farm, a, from, to, meadow_plot_id = null, slot_in = null) -> Variant:
	var b: Variant = null
	var buildings: Variant = farm.get("buildings")
	if buildings != null:
		for x in buildings:
			if J.eq(x.id, a.get("buildingId")):
				b = x
				break
	if b == null or J.eq(from, to):
		return null
	var site: Dictionary = NavSites.shed_site(data, b)
	var slot: Variant = slot_in if slot_in != null else slot_of(farm, a)
	var fi := PLACE_ORDER.find(from)
	var ti := PLACE_ORDER.find(to)
	var r: Dictionary
	if fi < ti:
		r = _outward(state, data, b, site, from, to, slot, meadow_plot_id)
	else:
		r = _outward(state, data, b, site, to, from, slot, meadow_plot_id)
		var rev: Array = r.pts.duplicate()
		rev.reverse()
		r.pts = rev
	var profiles: Variant = data.map.roads.get("profiles")
	var animal: Variant = profiles.get("animal") if profiles != null else null
	var turn_slow: Variant = animal.get("turnSlow") if animal != null else null
	return {"pts": r.pts, "blocked": r.blocked, "m": NavGeom.measure(r.pts, {"turnSlow": J.nz(turn_slow, 0.2)})}
