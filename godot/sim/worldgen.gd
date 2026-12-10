class_name Worldgen
extends RefCounted
## Generator świata z kodu wsi (etap 5) – odpowiednik src/sim/worldgen.js. Dane i wagi: src/data/worldgen.json.
## Ten sam kod wsi (i ten sam start) = ta sama wieś: gleba, teren, położenie działki, cechy działki
## (stary sad, staw, skraj lasu, łąka kwietna, zrujnowana stodoła), mieszkańcy i ich upodobania,
## najbliższy sąsiad, charakter roku (podpowiadany plotkami) i to, co kwitnie w okolicy (dla pszczół).
## Generator ma własny generator liczb z ziarnem (nie rusza state.rng), a niegrywalne światy odrzuca.


static func _w(data: Dictionary) -> Dictionary:
	return data.worldgen


# JS toUpperCase zamienia niektóre znaki na KILKA liter (ß → SS, ligatury) – Godot tego nie robi.
const _UPPER_SPECIAL := {
	"ß": "SS", "ﬀ": "FF", "ﬁ": "FI", "ﬂ": "FL", "ﬃ": "FFI", "ﬄ": "FFL", "ﬅ": "ST", "ﬆ": "ST",
	"ŉ": "ʼN", "ǰ": "J̌", "ẖ": "H̱", "ẗ": "T̈", "ẘ": "W̊", "ẙ": "Y̊", "ẚ": "Aʾ",
}


static func _js_upper(s: String) -> String:
	var out := ""
	for ch in s:
		if _UPPER_SPECIAL.has(ch):
			out += _UPPER_SPECIAL[ch]
		else:
			out += ch.to_upper()
	return out


## Kod wsi: wielkie litery i cyfry z alfabetu (bez mylących O/0, I/1).
static func normalize_code(data: Dictionary, code) -> Variant:
	var alpha: String = _w(data).code.alphabet
	var up := _js_upper(J.str(J.nz(code, "")))
	var out := ""
	for ch in up:
		if alpha.contains(ch):
			out += ch
	return out.substr(0, int(_w(data).code.length))


## Kod z liczby (np. z losowania w UI albo z ziarna starej gry).
static func code_from_number(data: Dictionary, n) -> Variant:
	var alphabet: String = _w(data).code.alphabet
	var length := int(_w(data).code.length)
	var alen := alphabet.length()
	var v := J.to_uint32(absf(floorf(float(n))))
	var out := ""
	for i in length:
		out += alphabet[v % alen]
		# JS: v = Math.floor(v / alphabet.length) ^ (i * 2654435761 >>> 7); v >>>= 0;
		v = J.u32((v / alen) ^ (J.u32(i * 2654435761) >> 7))
	return out


## Ziarno gry z kodu wsi.
static func code_to_seed(data: Dictionary, code) -> Variant:
	return float(SimRng.seed_to_uint32("wies:" + String(normalize_code(data, code))))


static func _weight(d: Variant) -> float:
	var w: Variant = d.get("weight") if typeof(d) == TYPE_DICTIONARY else null
	return 1.0 if w == null else float(w)


static func _weighted(rs: Dictionary, defs: Dictionary) -> Variant:
	var entries: Array = []
	for e in J.entries(defs):
		if not String(e[0]).begins_with("_") and _weight(e[1]) > 0.0:
			entries.append(e)
	var total := 0.0
	for e in entries:
		total += _weight(e[1])
	var r := SimRng.random(rs) * total
	for e in entries:
		r -= _weight(e[1])
		if r <= 0.0:
			return e[0]
	return entries[0][0]


static func _weighted_count(rs: Dictionary, table: Dictionary) -> float:
	var defs := {}
	for e in J.entries(table):
		defs[e[0]] = {"weight": e[1]}
	return J.num(_weighted(rs, defs))


static func _pick_distinct(rs: Dictionary, defs: Dictionary, n: float, exclude: Array = []) -> Array:
	var pool := {}
	for e in J.entries(defs):
		if not String(e[0]).begins_with("_") and not J.includes(exclude, e[0]):
			pool[e[0]] = e[1]
	var out: Array = []
	while float(out.size()) < n and pool.size() > 0:
		var k: Variant = _weighted(rs, pool)
		out.append(k)
		pool.erase(k)
	return out


static func _shuffle(rs: Dictionary, list: Array) -> Array:
	var a := list.duplicate()
	var i := a.size() - 1
	while i > 0:
		var j := int(floorf(SimRng.random(rs) * float(i + 1)))
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t
		i -= 1
	return a


## Jedna próba losowania świata.
static func _roll_world(data: Dictionary, code: String, attempt: float, start: Variant) -> Dictionary:
	var G := _w(data)
	var rs := {"rng": float(SimRng.seed_to_uint32("swiat:" + code + ":" + J.str(attempt)))}
	var soil: Variant = _weighted(rs, G.soils)
	var terrain: Variant = _weighted(rs, G.terrains)
	var location: Variant = _weighted(rs, G.locations)
	var n_feat := _weighted_count(rs, G.features.count)
	var forced: Variant = null
	var starts_data: Variant = data.get("starts")
	if starts_data != null and starts_data.get("starts") != null:
		var st: Variant = starts_data.starts.get(start) if start != null else null
		if st != null and st.get("setup") != null:
			forced = st.setup.get("feature")
	var features := _pick_distinct(rs, G.features.defs, n_feat, [forced] if J.truthy(forced) else [])
	if J.truthy(forced):
		features.push_front(forced)
	while features.size() > 2:
		features.pop_back()
	var year: Variant = _weighted(rs, G.years)
	var surroundings := _pick_distinct(rs, G.surroundings.defs, _weighted_count(rs, G.surroundings.count))
	# mieszkańcy: imiona i upodobania przypisane do domów; najbliższy sąsiad – dom najbliżej bramy gracza
	var names := _shuffle(rs, G.village.firstNames)
	var houses: Array = []
	var hi := 0
	for h in G.village.houses:
		var hid: Variant = h.id
		var hname: Variant = names[hi % names.size()]
		var htrait: Variant = _weighted(rs, G.village.traits)
		var hstyle := SimRng.random_int(rs, 0.0, G.village.styles - 1.0)
		houses.append({"id": hid, "name": hname, "trait": htrait, "style": hstyle})
		hi += 1
	var gate: Dictionary = data.map.plots[data.balance.start.playerPlotId].gate
	var dist := func(h: Dictionary) -> float: return J.hypot(h.x - gate.x, h.z - gate.z)
	var nearest := J.sorted(G.village.houses, func(a, b): return dist.call(a) - dist.call(b))
	var neighbour: Variant = nearest[int(SimRng.random_int(rs, 0.0, minf(2.0, float(nearest.size() - 1))))].id
	# resztki: kilka domów (oszczędni zawsze), najbliższe częściej
	var scraps_houses: Array = []
	for h in houses:
		if J.truthy(G.village.traits[h["trait"]].get("scraps")):
			scraps_houses.append(h.id)
	for h in _shuffle(rs, nearest.slice(0, 6)):
		if float(scraps_houses.size()) >= G.village.scrapsHouses:
			break
		if not J.includes(scraps_houses, h.id) and SimRng.random(rs) < 0.6:
			scraps_houses.append(h.id)
	var forage := {}
	for s in surroundings:
		for e in J.entries(G.surroundings.defs[s].forage):
			var ftype: String = e[0]
			if forage.get(ftype) == null:
				forage[ftype] = {}
			for e2 in J.entries(e[1]):
				forage[ftype][e2[0]] = e2[1] # okno kwitnienia [siła, od, do]
	var village := {"houses": houses, "neighbour": neighbour, "scrapsHouses": scraps_houses}
	var feature_seed := SimRng.random_int(rs, 0.0, 1e9)
	return {
		"code": code, "attempt": attempt, "soil": soil, "terrain": terrain, "location": location,
		"features": features, "year": year, "surroundings": surroundings, "forage": forage,
		"village": village,
		"featureSeed": feature_seed,
	}


## Pożytek z okolicy i cech działki w danej porze (bez upraw gracza) – do odrzucania światów.
static func world_forage(data: Dictionary, world, season) -> Variant:
	var F: Dictionary = data.bees.forage
	var days_per_season: float = data.balance.time.daysPerSeason
	var sum: float = J.nz(F.wild.get(season), 0.0)
	for f in world.features:
		for by_season in J.values(J.nz(F.features.get(f), {})):
			sum += _forage_v(by_season.get(season), days_per_season)
	for by_season in J.values(world.forage):
		sum += _forage_v(by_season.get(season), days_per_season)
	return sum


# średnio w porze roku
static func _forage_v(x: Variant, days_per_season: float) -> float:
	if typeof(x) == TYPE_ARRAY:
		return x[0] * ((x[2] - x[1] + 1.0) / days_per_season)
	return J.nz(x, 0.0)


## Czy świat nadaje się do wybranego startu (worldgen.json → rules).
static func is_playable(data: Dictionary, world, start) -> Variant:
	var R: Variant = _w(data).rules.get(start) if start != null else null
	if not J.truthy(R):
		return true
	if J.truthy(R.get("minForage")):
		for e in J.entries(R.minForage):
			if world_forage(data, world, e[0]) < e[1]:
				return false
	if J.truthy(R.get("minScrapsHouses")) and float(world.village.scrapsHouses.size()) < R.minScrapsHouses:
		return false
	if R.get("forbid") != null:
		for pair in R.forbid:
			if J.eq(world.soil, pair[0]) and J.eq(world.terrain, pair[1]):
				return false
	return true


## Number(v) dla Math.max (tablica jednoelementowa → jej liczba, dłuższa → NaN, jak w JS).
static func _to_num(v: Variant) -> float:
	if typeof(v) == TYPE_ARRAY:
		if v.size() == 0:
			return 0.0
		if v.size() == 1:
			return _to_num(v[0])
		return NAN
	return J.num(v)


## Świat dla kodu wsi i startu: losuje, aż trafi na grywalny (maks. maxTries prób, potem bezpieczna poprawka).
static func generate_world(data: Dictionary, code, opts: Dictionary = {}) -> Variant:
	var start: Variant = opts.get("start", "kurnik")
	var norm: String = J.either(normalize_code(data, code), code_from_number(data, 1.0))
	var world: Variant = null
	var attempt := 0.0
	while attempt < _w(data).maxTries:
		world = _roll_world(data, norm, attempt, start)
		if is_playable(data, world, start):
			return world
		attempt += 1.0
	# awaryjnie: dokładamy łąkę kwietną / pola rzepaku / domy z resztkami, żeby start miał sens
	if J.eq(start, "pasieka"):
		if not J.includes(world.features, "flowerMeadow"):
			world.features = (["flowerMeadow"] + world.features).slice(0, 2)
		var rape: Variant = world.forage.get("rapeseed")
		var spring: Variant = rape.get("spring") if rape != null else null
		var a := _to_num(J.nz(spring, 0.0))
		# Math.max: NaN wygrywa
		world.forage["rapeseed"] = {"spring": NAN if is_nan(a) else maxf(a, 0.25)}
		var sur: Array = []
		for s in world.surroundings + ["rapeseedFields"]:
			if not J.includes(sur, s):
				sur.append(s)
		world.surroundings = sur
	if J.eq(start, "swinka"):
		var ids: Array = []
		for h in world.village.houses.slice(0, int(_w(data).village.scrapsHouses)):
			ids.append(h.id)
		world.village.scrapsHouses = ids
	if J.eq(start, "ogrodek") and J.eq(world.soil, "light") and J.eq(world.terrain, "hill"):
		world.terrain = "flat"
	world["fixed"] = true
	return world


## Modyfikatory parametrów ze świata (gleba, teren, położenie, cechy) – dla farm.mods gracza.
static func world_mods(data: Dictionary, world) -> Variant:
	var G := _w(data)
	var mods: Array = []
	mods.append_array(_mods_of(G.soils.get(world.soil)))
	mods.append_array(_mods_of(G.terrains.get(world.terrain)))
	mods.append_array(_mods_of(G.locations.get(world.location)))
	for f in world.features:
		mods.append_array(_mods_of(G.features.defs.get(f)))
	var out: Array = []
	for m in mods:
		out.append(J.merged(m, {"source": "world"}))
	return out


static func _mods_of(def: Variant) -> Array:
	if def == null or def.get("mods") == null:
		return []
	return def.mods


## Krótki opis świata (ekran nowej gry, panel F9).
static func describe_world(data: Dictionary, world) -> Variant:
	var G := _w(data)
	var feature_names: Array = []
	for f in world.features:
		feature_names.append(J.str(G.features.defs[f].icon) + " " + J.str(G.features.defs[f].name))
	var neighbour: Variant = null
	for h in world.village.houses:
		if J.eq(h.id, world.village.neighbour):
			neighbour = h
			break
	var surroundings: Array = []
	for s in world.surroundings:
		surroundings.append(G.surroundings.defs[s].name)
	return {
		"soil": G.soils[world.soil].name,
		"soilDesc": G.soils[world.soil].desc,
		"terrain": G.terrains[world.terrain].name,
		"location": G.locations[world.location].name,
		"features": feature_names,
		"surroundings": surroundings,
		"neighbour": (J.str(neighbour.name) + " (" + J.str(G.village.traits[neighbour["trait"]].text) + ")") if neighbour != null else "",
	}


static func _year_def(data: Dictionary, world: Variant) -> Variant:
	var year: Variant = world.get("year") if world != null else null
	if year == null:
		return null
	return _w(data).years.get(year)


## Plotka o charakterze roku (nie zdradzamy wprost).
static func year_gossip(data: Dictionary, world, rs) -> Variant:
	var y: Variant = _year_def(data, world)
	var lines: Array = []
	if y != null and y.get("gossip") != null:
		lines = y.gossip
	return lines[int(floorf(SimRng.random(rs) * float(lines.size())))] if lines.size() > 0 else null


## Mnożnik wagi pogody dla charakteru roku.
static func year_weather_factor(data: Dictionary, world, type) -> Variant:
	var y: Variant = _year_def(data, world)
	if y == null or y.get("weather") == null:
		return 1.0
	return J.nz(y.weather.get(type), 1.0)


static func year_factor(data: Dictionary, world, key) -> Variant:
	var y: Variant = _year_def(data, world)
	if y == null:
		return 1.0
	return J.nz(y.get(key), 1.0)


## Ile razy mieszkańcy lubią daną kategorię towaru (zamówienia, stoisko): 1 + (likeFactor−1) × udział domów.
static func village_likes(data: Dictionary, world, category) -> Variant:
	if world == null or not J.truthy(world.get("village")):
		return 1.0
	var G: Dictionary = _w(data).village
	var n := 0.0
	for h in world.village.houses:
		var t: Variant = G.traits.get(h["trait"])
		if t != null and t.get("likes") != null and J.includes(t.likes, category):
			n += 1.0
	return 1.0 + (G.likeFactor - 1.0) * (n / maxf(1.0, float(world.village.houses.size()))) * 3.0
