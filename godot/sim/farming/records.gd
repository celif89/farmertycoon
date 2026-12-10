class_name Records
extends RefCounted
## Karty krów i świń gracza (statystyki → Obora), jak karty kur. Tylko gospodarstwo gracza.
## Odpowiednik src/sim/farming/records.js.


static func _is_player(farm: Variant) -> bool:
	return farm != null and J.eq(farm.get("ownerType"), "player")


## JS: registerBeast(state, data, farm, a)
static func register_beast(state: Dictionary, data: Dictionary, farm, a) -> void:
	if not _is_player(farm) or not J.truthy(state.get("playerStats")):
		return
	if state.playerStats.get("herd") == null:
		state.playerStats["herd"] = {}
	var herd: Dictionary = state.playerStats.herd
	herd[a.id] = {
		"id": a.id, "name": a.get("name"), "species": a.get("species"), "role": a.get("role"), "breed": a.get("breed"),
		"origin": a.get("origin"), "motherId": a.get("motherId"),
		"day": GameTime.day_of(state.time.minute, data), "milk": 0.0, "calves": 0.0, "startWeight": a.get("weight"),
		"endDay": null, "endReason": null, "soldFor": 0.0, "awards": [],
	}
	var mother: Variant = herd.get(a.motherId) if J.truthy(a.get("motherId")) else null
	if mother != null:
		mother["calves"] = J.nz(mother.get("calves"), 0.0) + 1.0


## Aktualizacja karty (imię po dorośnięciu, waga).
static func update_beast_card(state: Dictionary, farm, a) -> void:
	var card: Variant = _card(state, farm, a.id)
	if card != null:
		J.assign(card, {"name": a.get("name"), "role": a.get("role"), "weight": a.get("weight")})


## JS: beastAward(state, data, farm, id, text)
static func beast_award(state: Dictionary, data: Dictionary, farm, id, text) -> void:
	var card: Variant = _card(state, farm, id)
	if card != null:
		card.awards.append({"day": GameTime.day_of(state.time.minute, data), "text": text})


## JS: beastGone(state, data, farm, a, reason, price = 0)
static func beast_gone(state: Dictionary, data: Dictionary, farm, a, reason, price = 0.0) -> void:
	var herd: Variant = _herd(state, farm)
	var card: Variant = herd.get(a.id) if herd != null else null
	if card == null:
		return
	J.assign(card, {"endDay": GameTime.day_of(state.time.minute, data), "endReason": reason, "soldFor": price, "name": a.get("name"), "weight": a.get("weight")})
	# JS: h.endDay !== null (brak pola też przechodzi)
	var gone: Array = J.values(herd).filter(func(h): return not h.has("endDay") or h.endDay != null)
	J.sort(gone, func(x, y): return x.endDay - y.endDay)
	var max_v: float = data.stats.maxDepartedHens
	for h in gone.slice(0, int(maxf(0.0, float(gone.size()) - max_v))):
		herd.erase(h.id)


static func _herd(state: Dictionary, farm: Variant) -> Variant:
	if not _is_player(farm):
		return null
	var ps: Variant = state.get("playerStats")
	return ps.get("herd") if ps != null else null


static func _card(state: Dictionary, farm: Variant, id: Variant) -> Variant:
	var herd: Variant = _herd(state, farm)
	return herd.get(id) if herd != null else null
