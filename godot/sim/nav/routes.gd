class_name NavRoutes
extends RefCounted
## Trasy złożone: podwórko → brama działki → drogi → brama innej działki → podwórko / zagon.
## Ten sam planista dla zwierząt (krowy na łąkę) i pojazdów (ciągnik, wóz ze zlewni, busik).
## Punkt trasy: { plotId, x, z } (na działce) albo { node } (węzeł drogi, np. koniec mapy).
## Odpowiednik src/sim/nav/routes.js.


## Profile ruchu: odstęp od przeszkód i promień łuków (dane w map.json → roads.profiles).
static func profile(data: Dictionary, mode) -> Variant:
	var roads: Dictionary = data.map.roads
	var profiles: Variant = roads.get("profiles")
	var p: Variant = profiles.get(mode) if profiles != null and mode != null else null
	if p == null:
		p = {}
	var vehicle: bool = J.eq(mode, "vehicle")
	var road_radius: Variant = p.get("roadRadius")
	if road_radius == null:
		road_radius = J.nz(roads.get("curveRadius"), 3.0) if vehicle else 1.5
	return {
		"padBuilding": J.nz(p.get("padBuilding"), 1.2 if vehicle else 0.45),
		"padBed": J.nz(p.get("padBed"), 0.3 if vehicle else 0.3),
		"roadRadius": road_radius,
		"yardRadius": J.nz(p.get("yardRadius"), 0.6),
		"turnSlow": J.nz(p.get("turnSlow"), 0.8 if vehicle else 0.2),
	}


static func _yard_leg(state: Dictionary, data: Dictionary, plot_id, a, b, prof: Dictionary, ignore) -> Dictionary:
	var plot: Dictionary = Land.plot_def(data, plot_id)
	# przeszkoda, w której stoi start albo cel (np. zagon pod ciągnikiem), nie blokuje wyjazdu
	var obstacles: Array = []
	for o in NavYard.yard_obstacles(state, data, plot_id, ignore):
		var r: Array = NavGeom.grow(o.rect, prof.padBed if o.kind == "bed" else prof.padBuilding)
		if not NavGeom.in_rect(a, r) and not NavGeom.in_rect(b, r):
			obstacles.append(o)
	var pad_bed: float = prof.padBed
	var pad_building: float = prof.padBuilding
	var res: Dictionary = NavYard._plan_yard_res(plot.rect, obstacles, a, b, func(kind): return pad_bed if kind == "bed" else pad_building)
	return {"pts": res.pts, "blocked": res.blocked}


## Trasa z punktu do punktu. opts: mode 'animal' | 'vehicle', ignore – id obiektów, w które wolno wejść
## (np. zagon docelowy). Zwraca { pts, legs: [{ kind: 'yard'|'road', plotId?, pts }], blocked }.
static func plan_route(state: Dictionary, data: Dictionary, from_in, to_in, opts: Dictionary = {}) -> Variant:
	var mode: Variant = opts.get("mode", "vehicle")
	var ignore: Variant = opts.get("ignore", [])
	var prof: Dictionary = profile(data, mode)
	var from: Dictionary = locate(data, from_in)
	var to: Dictionary = locate(data, to_in)
	var from_plot: Variant = from.get("plotId")
	var to_plot: Variant = to.get("plotId")
	var legs: Array = []
	var blocked := false
	var same_yard: bool = J.truthy(from_plot) and J.truthy(to_plot) and J.eq(from_plot, to_plot)
	if same_yard:
		var y := _yard_leg(state, data, from_plot, from, to, prof, ignore)
		legs.append({"kind": "yard", "plotId": from_plot, "pts": y.pts})
		blocked = y.blocked
	else:
		var start_node: Variant = from.get("node")
		var end_node: Variant = to.get("node")
		var road: Array = []
		if J.truthy(from_plot):
			var g: Dictionary = NavSites.plot_gate(data, from_plot)
			var y := _yard_leg(state, data, from_plot, from, g.inside, prof, ignore)
			blocked = blocked or y.blocked
			legs.append({"kind": "yard", "plotId": from_plot, "pts": y.pts})
			road.append(g.inside)
			road.append(g.at)
			start_node = g.road
		else:
			if J.truthy(from.get("free")):
				road.append({"x": from.x, "z": from.z})
			road.append(NavRoads.node_point(data, start_node))
		var target: Variant = end_node
		if target == null:
			target = NavSites.plot_gate(data, to_plot).road if J.truthy(to_plot) else null
		var ids: Variant = NavRoads.road_path(data, start_node, target)
		if ids == null:
			ids = []
		if ids.size() == 0:
			blocked = true
		for id in ids:
			road.append(NavRoads.node_point(data, id))
		var end_yard: Variant = null
		if J.truthy(to_plot):
			var g: Dictionary = NavSites.plot_gate(data, to_plot)
			road.append(g.at)
			road.append(g.inside)
			var y := _yard_leg(state, data, to_plot, g.inside, to, prof, ignore)
			blocked = blocked or y.blocked
			end_yard = {"kind": "yard", "plotId": to_plot, "pts": y.pts}
		if J.truthy(to.get("free")):
			road.append({"x": to.x, "z": to.z})
		legs.append({"kind": "road", "pts": NavGeom.dedupe(road)})
		if end_yard != null:
			legs.append(end_yard)
	# łuki: na drogach szerokie, na podwórku małe (żeby nie ścinać rogów budynków)
	var pts: Array = []
	for leg in legs:
		var sm: Array = NavGeom.smooth_corners(leg.pts, prof.roadRadius if leg.kind == "road" else prof.yardRadius)
		leg["smooth"] = sm
		for p in sm:
			if pts.size() == 0 or J.hypot(pts.back().x - p.x, pts.back().z - p.z) > 0.02:
				pts.append(p)
	return {"pts": pts, "legs": legs, "blocked": blocked, "turnSlow": prof.turnSlow}


## Trasa + pomiar (długość, „koszt” z zakrętami).
static func measured_route(state: Dictionary, data: Dictionary, from, to, opts) -> Variant:
	var r: Dictionary = plan_route(state, data, from, to, opts if opts != null else {})
	return J.merged(r, {"m": NavGeom.measure(r.pts, {"turnSlow": r.turnSlow})})


## Czas przejazdu w minutach gry dla trasy przy prędkości speed (m/min).
static func route_minutes(m, speed) -> Variant:
	return m.totalCost / maxf(0.01, speed)


## Punkt bez działki i bez węzła (np. ciągnik zatrzymany na drodze): przypisz działkę albo najbliższy węzeł.
static func locate(data: Dictionary, p) -> Variant:
	if J.truthy(p.get("plotId")) or J.truthy(p.get("node")):
		return p
	for e in J.entries(data.map.plots):
		if NavGeom.in_rect(p, e[1].rect):
			return J.merged(p, {"plotId": e[0]})
	var best: Variant = null
	var bd := INF
	for n in NavRoads.road_graph(data).nodes.values():
		var d := J.hypot(n.x - p.x, n.z - p.z)
		if d < bd:
			bd = d
			best = n.id
	return J.merged(p, {"node": best, "free": true})
