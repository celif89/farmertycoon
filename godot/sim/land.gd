class_name Land
extends RefCounted
## Działki: własność, ceny, zakup, licytacje u sołtysa i stawianie budynków na siatce – odpowiednik src/sim/land.js.
## Budynek = definicja w buildings.json z prostokątem zajmowanego terenu (footprint)
## względem środka budynku; obrót co 90°. W etapie 4 dojdą obora i pola – ta sama logika.


static func create_land_state() -> Dictionary:
	return {"owners": {}, "auction": null, "nextAuctionDay": 0.0}


static func plot_def(data: Dictionary, plot_id) -> Variant:
	if plot_id == null:
		return null
	return data.map.plots.get(J.str(plot_id))


static func plot_area(data: Dictionary, plot_id) -> float:
	var r: Array = plot_def(data, plot_id).rect
	return (r[2] - r[0]) * (r[3] - r[1])


## Cena działki: powierzchnia × stawka × teren × (przy drodze).
static func plot_price(data: Dictionary, plot_id) -> float:
	var p: Dictionary = plot_def(data, plot_id)
	var l: Dictionary = data.balance.land
	var v: float = plot_area(data, plot_id) * l.pricePerM2 * J.nz(l.terrainFactor.get(p.get("terrain")), 1.0) * (l.roadsideFactor if J.truthy(p.get("roadside")) else 1.0)
	return J.round(v / 5.0) * 5.0


static func plot_owner(state: Dictionary, plot_id) -> Variant:
	if plot_id == null:
		return null
	return state.land.owners.get(J.str(plot_id))


static func farm_plots(state: Dictionary, farm) -> Array:
	var out: Array = []
	for e in J.entries(state.land.owners):
		if J.eq(e[1], farm.id):
			out.append(e[0])
	return out


static func plots_for_sale(state: Dictionary, data: Dictionary) -> Array:
	return J.keys(data.map.plots).filter(func(id): return not J.truthy(plot_owner(state, id)) and not J.truthy(data.map.plots[id].get("home")))


# ---------- geometria ----------
## Obrót punktu (dx, dz) o rot × 90° – tak samo jak obrót modelu w widoku (rotation.y).
static func rotate_point(dx, dz, rot) -> Array:
	var r := fmod(fmod(float(rot), 4.0) + 4.0, 4.0)
	if r == 1.0:
		return [dz, -dx]
	if r == 2.0:
		return [-dx, -dz]
	if r == 3.0:
		return [-dz, dx]
	return [dx, dz]


## Prostokąt lokalny [x0, z0, x1, z1] → świat po obrocie i przesunięciu.
static func rotate_rect(rect, x, z, rot) -> Array:
	var corners: Array = [[rect[0], rect[1]], [rect[2], rect[1]], [rect[0], rect[3]], [rect[2], rect[3]]]
	var xs: Array = []
	var zs: Array = []
	for c in corners:
		var p := rotate_point(c[0], c[1], rot)
		xs.append(p[0] + x)
		zs.append(p[1] + z)
	return [J.min_of(xs), J.min_of(zs), J.max_of(xs), J.max_of(zs)]


static func coop_footprint(data: Dictionary, level, x, z, rot) -> Array:
	return rotate_rect(data.buildings.coop.levels[int(level) - 1].footprint, x, z, rot)


## Prostokąt zajmowany przez dowolny obiekt na siatce: kurnik, budynek etapu 4 albo zagon.
static func kind_footprint(data: Dictionary, kind, level, x, z, rot) -> Array:
	if kind == "bed":
		return rotate_rect(data.buildings.bed.footprint, x, z, rot)
	if kind == "tree":
		return rotate_rect(data.buildings.tree.footprint, x, z, rot)
	if kind == "gardenBed":
		return rotate_rect(data.buildings.gardenBed.footprint, x, z, rot)
	var def: Dictionary = data.buildings[kind]
	return rotate_rect(def.levels[int(minf(level, float(def.levels.size()))) - 1].footprint, x, z, rot)


## Wszystkie zajęte prostokąty na działce (kurniki, budynki, zagony wszystkich gospodarstw).
static func occupied_rects(state: Dictionary, data: Dictionary, plot_id = null, ignore_id = null) -> Array:
	var out: Array = []
	for f in state.farms:
		for c in f.coops:
			if J.eq(c.get("plotId"), plot_id) and not J.eq(c.id, ignore_id):
				out.append({"id": c.id, "kind": "coop", "rect": coop_footprint(data, c.level, c.x, c.z, c.rot)})
		for b in J.nz(f.get("buildings"), []):
			if J.eq(b.get("plotId"), plot_id) and not J.eq(b.id, ignore_id):
				out.append({"id": b.id, "kind": "building", "rect": kind_footprint(data, b.type, b.level, b.x, b.z, b.rot)})
		for b in J.nz(f.get("beds"), []):
			if J.eq(b.get("plotId"), plot_id) and not J.eq(b.id, ignore_id) and not J.truthy(b.get("cover")):
				out.append({"id": b.id, "kind": "bed", "rect": kind_footprint(data, "gardenBed" if J.truthy(b.get("garden")) else "bed", 1.0, b.x, b.z, 0.0)})
		for t in J.nz(f.get("trees"), []):
			if J.eq(t.get("plotId"), plot_id) and not J.eq(t.id, ignore_id):
				out.append({"id": t.id, "kind": "tree", "rect": kind_footprint(data, "tree", 1.0, t.x, t.z, 0.0)})
		# cechy działki ze świata (staw, łąka kwietna, ruina stodoły) zajmują miejsce
		for ft in J.nz(f.get("features"), []):
			if J.eq(ft.get("plotId"), plot_id) and J.truthy(ft.get("rect")) and not J.eq(ft.get("id"), ignore_id):
				out.append({"id": ft.get("id"), "kind": "feature", "rect": ft.rect})
	return out


static func _overlap(a: Array, b: Array) -> bool:
	return a[0] < b[2] and a[2] > b[0] and a[1] < b[3] and a[3] > b[1]


static func _is_finite_num(v: Variant) -> bool:
	return J.is_number(v) and is_finite(float(v))


## Opcja z obiektu rozkładanego w JS: brak (albo null) → wartość domyślna.
static func _opt(opts: Dictionary, key: String, def: Variant) -> Variant:
	var v: Variant = opts.get(key)
	return def if v == null else v


## Czy można postawić (albo rozbudować) obiekt w danym miejscu: kurnik (kind 'coop'), budynek etapu 4
## ('cowshed', 'pigsty', 'barn', 'granary', 'cellar') albo zagon ('bed'). Zwraca { ok, reason, rect }.
static func can_place(state: Dictionary, data: Dictionary, farm, opts: Dictionary) -> Dictionary:
	var plot_id: Variant = opts.get("plotId")
	var x: Variant = opts.get("x")
	var z: Variant = opts.get("z")
	var rot: Variant = _opt(opts, "rot", 0.0)
	var level: Variant = _opt(opts, "level", 1.0)
	var ignore_coop_id: Variant = opts.get("ignoreCoopId")
	var ignore_id: Variant = opts.get("ignoreId")
	var kind: Variant = _opt(opts, "kind", "coop")
	var plot: Variant = plot_def(data, plot_id)
	if plot == null:
		return {"ok": false, "reason": "badSlot"}
	if not J.eq(plot_owner(state, plot_id), farm.id):
		return {"ok": false, "reason": "notYourPlot"}
	if not (_is_finite_num(x) and _is_finite_num(z) and _is_finite_num(rot)):
		return {"ok": false, "reason": "badSlot"}
	var rect: Array = coop_footprint(data, level, x, z, rot) if kind == "coop" else kind_footprint(data, kind, level, x, z, rot)
	var pr: Array = plot.rect
	var m := 0.5
	if rect[0] < pr[0] + m or rect[1] < pr[1] + m or rect[2] > pr[2] - m or rect[3] > pr[3] - m:
		return {"ok": false, "reason": "outsidePlot", "rect": rect}
	var garden: Variant = plot.get("garden")
	for r in J.nz(plot.get("reserved"), []):
		# ogródek przy domu (zarezerwowany prostokąt z punktem plot.garden) jest miejscem na grządki
		if kind == "gardenBed" and J.truthy(garden) and garden.x >= r[0] and garden.x <= r[2] and garden.z >= r[1] and garden.z <= r[3]:
			continue
		if _overlap(rect, r):
			return {"ok": false, "reason": "noSpace", "rect": rect}
	for o in occupied_rects(state, data, plot_id, J.nz(ignore_id, ignore_coop_id)):
		if _overlap(rect, o.rect):
			return {"ok": false, "reason": "noSpace", "rect": rect}
	return {"ok": true, "rect": rect}


## Wolne miejsce na grządkę 2×2: najpierw ogródek przy domu (siatka co 2,5 m wokół plot.garden),
## potem wolne miejsca na działkach gospodarstwa. Zwraca { plotId, x, z } albo null.
static func find_garden_spot(state: Dictionary, data: Dictionary, farm) -> Variant:
	var plots := farm_plots(state, farm)
	for plot_id in plots:
		var g: Variant = plot_def(data, plot_id).get("garden")
		if not J.truthy(g):
			continue
		var dz := -2.5
		while dz <= 5.0:
			var dx := -2.5
			while dx <= 2.5:
				var x: float = g.x + dx
				var z: float = g.z + dz
				if can_place(state, data, farm, {"plotId": plot_id, "x": x, "z": z, "kind": "gardenBed"}).ok:
					return {"plotId": plot_id, "x": x, "z": z}
				dx += 2.5
			dz += 2.5
	for plot_id in plots:
		var r: Array = plot_def(data, plot_id).rect
		var z: float = r[1] + 2.0
		while z < r[3] - 2.0:
			var x: float = r[0] + 2.0
			while x < r[2] - 2.0:
				if can_place(state, data, farm, {"plotId": plot_id, "x": x, "z": z, "kind": "gardenBed"}).ok:
					return {"plotId": plot_id, "x": x, "z": z}
				x += 2.5
			z += 2.5
	return null


## Wolne miejsce na kurnik na działkach gospodarstwa (dla botów). Pętle mają twardy limit.
## Najpierw szukamy miejsca „z zapasem”: nowy kurnik da się kiedyś rozbudować do najwyższego poziomu
## i nie blokuje rozbudowy kurników, które już stoją. Dopiero gdy takiego nie ma – dowolne wolne.
static func find_free_spot(state: Dictionary, data: Dictionary, farm, level = 1.0, kind = "coop", opts: Dictionary = {}) -> Variant:
	if level == null:
		level = 1.0
	if kind == null:
		kind = "coop"
	var step := 2.0
	var kdef: Variant = data.buildings.coop if kind == "coop" else data.buildings.get(kind)
	var kdef_levels: Variant = kdef.get("levels") if kdef != null else null
	var max_level: float = float(kdef_levels.size()) if kdef_levels != null else 1.0
	var guard := 0
	var fallback: Variant = null
	var plots: Variant = opts.get("plots")
	if plots == null:
		plots = farm_plots(state, farm)
	for plot_id in plots:
		var pr: Array = plot_def(data, plot_id).rect
		var grown: Array = []
		for c in farm.coops:
			if J.eq(c.get("plotId"), plot_id):
				grown.append(coop_footprint(data, float(data.buildings.coop.levels.size()), c.x, c.z, c.rot))
		for b in J.nz(farm.get("buildings"), []):
			if J.eq(b.get("plotId"), plot_id):
				grown.append(kind_footprint(data, b.type, 9.0, b.x, b.z, b.rot))
		var z: float = pr[1] + 3.0
		while z < pr[3] - 3.0:
			var x: float = pr[0] + 5.0
			while x < pr[2] - 5.0:
				guard += 1
				if guard > 5000:
					return fallback
				for rot in [0.0, 2.0]:
					if not can_place(state, data, farm, {"plotId": plot_id, "x": x, "z": z, "rot": rot, "level": level, "kind": kind}).ok:
						continue
					if fallback == null:
						fallback = {"plotId": plot_id, "x": x, "z": z, "rot": rot}
					var big := can_place(state, data, farm, {"plotId": plot_id, "x": x, "z": z, "rot": rot, "level": max_level, "kind": kind})
					if big.ok:
						var hit := false
						for r in grown:
							if _overlap(big.rect, r):
								hit = true
								break
						if not hit:
							return {"plotId": plot_id, "x": x, "z": z, "rot": rot}
				x += step
			z += step
	return fallback


# ---------- licytacje ----------
static func auction_min_bid(state: Dictionary, data: Dictionary) -> float:
	var a: Variant = state.land.get("auction")
	if not J.truthy(a):
		return 0.0
	var top := J.max_of([0.0] + J.values(a.bids))
	return maxf(J.round(plot_price(data, a.plotId) * data.balance.land.auctionMinFactor), top + 5.0)


## O północy: czasem sołtys ogłasza licytację wolnej działki.
static func land_midnight(state: Dictionary, data: Dictionary, events) -> void:
	var L: Dictionary = data.balance.land
	var today := GameTime.day_of(state.time.minute, data)
	if not J.truthy(state.land.get("nextAuctionDay")):
		state.land["nextAuctionDay"] = today + SimRng.random_int(state, L.auctionEveryDays[0], L.auctionEveryDays[1])
	if J.truthy(state.land.get("auction")) or today < state.land.nextAuctionDay:
		return
	var free := plots_for_sale(state, data)
	state.land["nextAuctionDay"] = today + SimRng.random_int(state, L.auctionEveryDays[0], L.auctionEveryDays[1])
	if free.size() == 0:
		return
	var plot_id: Variant = SimRng.pick(state, free)
	var ends_at: float = GameTime.day_start_minute(today + L.auctionNoticeDays, data) + L.auctionHour * 60.0
	state.land["auction"] = {"plotId": plot_id, "endsAt": ends_at, "bids": {}, "announcedDay": today}
	events.append({"type": "auctionAnnounced", "plotId": plot_id, "endsAt": ends_at, "endsDay": today + L.auctionNoticeDays, "name": plot_def(data, plot_id).name, "price": plot_price(data, plot_id)})


## Co minutę: koniec licytacji. pay(farm, amount) – płatność (economy).
static func land_minute(state: Dictionary, data: Dictionary, events, pay) -> void:
	var a: Variant = state.land.get("auction")
	if not J.truthy(a) or state.time.minute < a.endsAt:
		return
	state.land["auction"] = null
	var bids: Array = J.sort(J.entries(a.bids), func(x, y): return y[1] - x[1])
	for e in bids:
		var farm_id: Variant = e[0]
		var amount: Variant = e[1]
		var farm: Variant = J.find(state.farms, func(f): return J.eq(f.id, farm_id))
		if farm == null or J.truthy(farm.get("bankrupt")) or farm.cash < amount:
			continue
		pay.call(farm, amount)
		state.land.owners[a.plotId] = farm.id
		events.append({"type": "auctionWon", "plotId": a.plotId, "farmId": farm.id, "price": amount, "name": plot_def(data, a.plotId).name, "bids": float(bids.size())})
		return
	events.append({"type": "auctionFailed", "plotId": a.plotId, "name": plot_def(data, a.plotId).name})
