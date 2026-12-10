class_name NavSites
extends RefCounted
## Punkty „zagrody”: drzwi budynku, wybieg z bramą, żłób, poidło, miejsca w środku, bramy działek,
## miejsce postoju ciągnika i wjazd na zagon. Wszystko liczone z danych (buildings.json, map.json),
## więc symulacja, widok i testy widzą te same punkty. Lokalnie drzwi są od strony +Z budynku.
## Odpowiednik src/sim/nav/sites.js.

## Rozstaw rzędów przy pracy na zagonie i na łące (metry).
const WORK_ROW := {"bed": 1.6, "meadow": 4.0}


## JS: buildingLevel(data, b)
static func building_level(data: Dictionary, b) -> Variant:
	var levels: Array = data.buildings[b.type].levels
	return levels[int(minf(b.level, float(levels.size())) - 1.0)]


## JS: const local = (b) => (lx, lz) => …  – punkt lokalny budynku → świat.
static func _local(b, lx: float, lz: float) -> Dictionary:
	var d: Array = Land.rotate_point(lx, lz, b.rot)
	return {"x": b.x + d[0], "z": b.z + d[1]}


static func _frac(v: float) -> float:
	return v - floorf(v)


## Mały, deterministyczny „rozrzut” dla numeru zwierzęcia (bez losowania).
static func _spread(i: float, _n: float) -> Dictionary:
	# ciąg „R2” – punkty równo rozłożone w kwadracie 0..1 × 0..1
	return {"u": _frac(0.5 + i * 0.7548777), "v": _frac(0.5 + i * 0.5698403)}


## Zagroda budynku ze zwierzętami (obora, chlewik): pozycje w świecie.
## pen – wybieg (prostokąt w świecie), penLocal – lokalnie; gate – środek bramy w płocie wybiegu.
## Funkcje z JS (inside, penSpot, fence, walls) są tu Callable: site.inside.call(i, n), site.fence.call() itd.
static func shed_site(data: Dictionary, b) -> Variant:
	var def: Dictionary = building_level(data, b)
	var w: float = def.body.w
	var d: float = def.body.d
	var fp: Array = def.footprint
	var pen: Array = [fp[0] + 0.4, d / 2.0 + 0.3, fp[2] - 0.4, fp[3] - 0.4]
	var gate_width := 2.0
	var inside := func(i = 0.0, n = 1.0) -> Dictionary:
		var s := NavSites._spread(i, n)
		return NavSites._local(b, (s.u - 0.5) * (w - 1.6), -d / 2.0 + 0.8 + s.v * (d - 2.2))
	## Miejsce zwierzęcia na wybiegu (stałe dla numeru – tu startuje i kończy przejście).
	var pen_spot := func(i = 0.0, n = 1.0) -> Dictionary:
		var s := NavSites._spread(i + 3.0, n)
		var x0: float = pen[0] + 0.9
		var x1: float = pen[2] - 0.9
		var z0: float = pen[1] + 1.8
		var z1: float = pen[3] - 1.6
		return NavSites._local(b, x0 + s.u * (x1 - x0), z0 + s.v * maxf(0.0, z1 - z0))
	## Płot wybiegu: odcinki w świecie; w środku boku od strony bramy – przerwa na bramę.
	var fence := func() -> Array:
		var c: Array = []
		for xz in [[pen[0], pen[1]], [pen[2], pen[1]], [pen[2], pen[3]], [pen[0], pen[3]]]:
			c.append(NavSites._local(b, xz[0], xz[1]))
		var g0 := NavSites._local(b, -gate_width / 2.0, pen[3])
		var g1 := NavSites._local(b, gate_width / 2.0, pen[3])
		var out: Array = [[c[1], c[2]], [c[3], c[0]], [c[2], g1], [g0, c[3]]]
		# bok przy budynku: płot tylko po bokach ściany (ściana z drzwiami jest „płotem” sama)
		if pen[0] < -w / 2.0 - 0.05:
			out.append([c[0], NavSites._local(b, -w / 2.0, pen[1])])
		if pen[2] > w / 2.0 + 0.05:
			out.append([NavSites._local(b, w / 2.0, pen[1]), c[1]])
		return out
	## Ściany budynku jako odcinki – z przerwą na drzwi (do testów: zwierzę wchodzi tylko drzwiami).
	var walls := func(door_width = 1.6) -> Array:
		var c: Array = []
		for xz in [[-w / 2.0, -d / 2.0], [w / 2.0, -d / 2.0], [w / 2.0, d / 2.0], [-w / 2.0, d / 2.0]]:
			c.append(NavSites._local(b, xz[0], xz[1]))
		return [[c[0], c[1]], [c[1], c[2]], [c[3], c[0]], [c[2], NavSites._local(b, door_width / 2.0, d / 2.0)], [NavSites._local(b, -door_width / 2.0, d / 2.0), c[3]]]
	return {
		"id": b.id,
		"building": b,
		"body": def.body,
		"penLocal": pen,
		"pen": Land.rotate_rect(pen, b.x, b.z, b.rot),
		"footprint": Land.rotate_rect(fp, b.x, b.z, b.rot),
		"inside": inside,
		"doorIn": _local(b, 0.0, d / 2.0 - 0.5),
		"door": _local(b, 0.0, d / 2.0),
		"doorOut": _local(b, 0.0, d / 2.0 + 0.9),
		"gateIn": _local(b, 0.0, pen[3] - 0.9),
		"gate": _local(b, 0.0, pen[3]),
		"gateOut": _local(b, 0.0, pen[3] + 1.0),
		"gateWidth": gate_width,
		"trough": _local(b, pen[0] + 1.4, pen[1] + 0.7),
		"water": _local(b, pen[2] - 1.2, pen[1] + 0.8),
		"penSpot": pen_spot,
		"fence": fence,
		"walls": walls,
	}


# ---------- działki ----------
## Strona działki, po której jest brama, i kierunek „do środka”.
static func gate_side(plot) -> Variant:
	var x0: float = plot.rect[0]
	var z0: float = plot.rect[1]
	var x1: float = plot.rect[2]
	var z1: float = plot.rect[3]
	var g: Dictionary = plot.gate
	var cand: Array = [[absf(g.z - z0), 0.0, 1.0], [absf(g.z - z1), 0.0, -1.0], [absf(g.x - x0), 1.0, 0.0], [absf(g.x - x1), -1.0, 0.0]]
	var d: Array = J.sort(cand, func(p, q): return p[0] - q[0])[0]
	return {"ix": d[1], "iz": d[2]}


## Brama działki: punkt na płocie, punkt w środku (podwórko) i węzeł drogi przed bramą.
static func plot_gate(data: Dictionary, plot_id) -> Variant:
	var plot: Dictionary = Land.plot_def(data, plot_id)
	var side: Dictionary = gate_side(plot)
	var ix: float = side.ix
	var iz: float = side.iz
	var g := {"x": plot.gate.x, "z": plot.gate.z}
	return {
		"at": g,
		"inside": {"x": g.x + ix * 1.2, "z": g.z + iz * 1.2},
		"deep": {"x": g.x + ix * 3.0, "z": g.z + iz * 3.0},
		"road": plot.gate.get("road"),
		"width": J.nz(plot.gate.get("width"), 3.0),
		"inward": {"x": ix, "z": iz},
	}


## Płot działki jako odcinki (z przerwą na bramę) – do testów i rysowania.
static func plot_fence(data: Dictionary, plot_id) -> Variant:
	var plot: Dictionary = Land.plot_def(data, plot_id)
	var x0: float = plot.rect[0]
	var z0: float = plot.rect[1]
	var x1: float = plot.rect[2]
	var z1: float = plot.rect[3]
	var g: Dictionary = plot.gate
	var hw: float = J.nz(g.get("width"), 3.0) / 2.0
	var sides: Array = [
		[{"x": x0, "z": z0}, {"x": x1, "z": z0}],
		[{"x": x1, "z": z0}, {"x": x1, "z": z1}],
		[{"x": x1, "z": z1}, {"x": x0, "z": z1}],
		[{"x": x0, "z": z1}, {"x": x0, "z": z0}],
	]
	var out: Array = []
	for side in sides:
		var a: Dictionary = side[0]
		var b: Dictionary = side[1]
		var horizontal: bool = a.z == b.z
		var on_side: bool = absf(g.z - a.z) < 0.01 if horizontal else absf(g.x - a.x) < 0.01
		if not on_side:
			out.append([a, b])
			continue
		# przerwa w miejscu bramy
		if horizontal:
			var lo := minf(a.x, b.x)
			var hi := maxf(a.x, b.x)
			out.append([{"x": lo, "z": a.z}, {"x": g.x - hw, "z": a.z}])
			out.append([{"x": g.x + hw, "z": a.z}, {"x": hi, "z": a.z}])
		else:
			var lo := minf(a.z, b.z)
			var hi := maxf(a.z, b.z)
			out.append([{"x": a.x, "z": lo}, {"x": a.x, "z": g.z - hw}])
			out.append([{"x": a.x, "z": g.z + hw}, {"x": a.x, "z": hi}])
	return out


## Wolne miejsce na podwórku blisko bramy (do środka działki) – np. postój ciągnika.
static func free_spot_near_gate(state: Dictionary, data: Dictionary, plot_id, clearance = 1.6, prefer = null) -> Variant:
	if prefer == null:
		prefer = {"x": 4.5, "along": 4.0}
	var plot: Dictionary = Land.plot_def(data, plot_id)
	var g: Dictionary = plot_gate(data, plot_id)
	var obstacles: Array = []
	for o in NavYard.yard_obstacles(state, data, plot_id):
		obstacles.append(NavGeom.grow(o.rect, clearance))
	var bound: Array = NavGeom.grow(plot.rect, -clearance - 0.3)
	var ix: float = g.inward.x
	var iz: float = g.inward.z
	# wzdłuż płotu (prostopadle do kierunku „do środka”)
	var ax := 1.0 if iz != 0.0 else 0.0
	var az := 1.0 if ix != 0.0 else 0.0
	# kandydaci: pasy coraz głębiej od bramy, wzdłuż płotu; najlepszy – blisko preferowanego miejsca
	var cand: Array = []
	var x0: float = plot.rect[0]
	var z0: float = plot.rect[1]
	var x1: float = plot.rect[2]
	var z1: float = plot.rect[3]
	var span: float = x1 - x0 if ax != 0.0 else z1 - z0
	var depth := 3.0
	while depth <= 24.0:
		var side := -span
		while side <= span:
			var p := {"x": g.at.x + ix * depth + ax * side, "z": g.at.z + iz * depth + az * side}
			cand.append({"p": p, "cost": absf(side - prefer.x) + absf(depth - prefer.along) * 0.7})
			side += 1.5
		depth += 1.5
	J.sort(cand, func(p, q): return p.cost - q.cost)
	for c in cand:
		var p: Dictionary = c.p
		if not NavGeom.in_rect(p, bound):
			continue
		var hit := false
		for r in obstacles:
			if NavGeom.in_rect(p, r):
				hit = true
				break
		if not hit:
			return p
	return g.deep


## Miejsce postoju ciągnika gospodarstwa: na działce domowej, niedaleko bramy.
static func park_spot(state: Dictionary, data: Dictionary, farm) -> Variant:
	var p: Dictionary = free_spot_near_gate(state, data, farm.plotId, 1.8)
	return {"plotId": farm.plotId, "x": p.x, "z": p.z}


## Prostokąt pracy: zagon (wnętrze) albo łąka (cała działka bez brzegu).
static func work_area(data: Dictionary, owner, task) -> Variant:
	if J.truthy(task.get("bedId")):
		var b: Variant = null
		var beds: Variant = owner.get("beds") if owner != null else null
		if beds != null:
			for x in beds:
				if J.eq(x.id, task.bedId):
					b = x
					break
		if b == null:
			return null
		return {"plotId": b.plotId, "rect": [b.x - 3.2, b.z - 3.2, b.x + 3.2, b.z + 3.2], "gap": WORK_ROW.bed, "bedId": b.id}
	var plot_id: Variant = task.get("plotId")
	if J.truthy(plot_id) and data.map.plots.get(plot_id) != null:
		var r: Array = data.map.plots[plot_id].rect
		return {"plotId": plot_id, "rect": [r[0] + 2.0, r[1] + 2.0, r[2] - 2.0, r[3] - 2.0], "gap": WORK_ROW.meadow, "bedId": null}
	return null


## Ścieżka pracy „wężykiem” (rzędy tam i z powrotem) – lista punktów.
static func serpentine_path(area) -> Variant:
	var x0: float = area.rect[0]
	var z0: float = area.rect[1]
	var x1: float = area.rect[2]
	var z1: float = area.rect[3]
	var rows: float = maxf(1.0, J.round((z1 - z0) / area.gap) + 1.0)
	var out: Array = []
	var r := 0.0
	while r < rows:
		var z: float = z0 + ((r * (z1 - z0)) / (rows - 1.0) if rows > 1.0 else (z1 - z0) / 2.0)
		if fmod(r, 2.0) == 0.0:
			out.append({"x": x0, "z": z})
			out.append({"x": x1, "z": z})
		else:
			out.append({"x": x1, "z": z})
			out.append({"x": x0, "z": z})
		r += 1.0
	return out


## Miejsce zwierzęcia na łące (stałe dla numeru), z dala od płotu.
static func meadow_spot(data: Dictionary, plot_id, i = 0.0, n = 1.0) -> Variant:
	var r: Array = data.map.plots[plot_id].rect
	var g: Dictionary = plot_gate(data, plot_id)
	var s := _spread(i + 7.0, n)
	# bliżej bramy – krowy nie rozchodzą się po całej działce, tylko pasą się stadem
	var w: float = minf(14.0, r[2] - r[0] - 4.0)
	var h: float = minf(12.0, r[3] - r[1] - 4.0)
	var cx: float = maxf(r[0] + 2.0 + w / 2.0, minf(r[2] - 2.0 - w / 2.0, g.at.x + g.inward.x * (h / 2.0 + 3.0)))
	var cz: float = maxf(r[1] + 2.0 + h / 2.0, minf(r[3] - 2.0 - h / 2.0, g.at.z + g.inward.z * (h / 2.0 + 3.0)))
	return {"x": cx + (s.u - 0.5) * w, "z": cz + (s.v - 0.5) * h}
