class_name NavRoads
extends RefCounted
## Sieć dróg z map.json (graf): najkrótsza droga między węzłami, łańcuchy do rysowania, odległość od drogi.
## Odpowiednik src/sim/nav/roads.js.

# JS: WeakMap roads → graf. Tu: kilka ostatnich par [roads, graf], porównanie tożsamości (is_same).
static var _cache: Array = []
const _CACHE_MAX := 8


## Graf dróg (liczony raz na zestaw danych).
## { nodes: { id: {id, x, z} }, adj: { id: [{to, len, kind}] }, edges: [{a, b, kind, len}], town, west }
static func road_graph(data: Dictionary) -> Variant:
	var roads: Dictionary = data.map.roads
	for pair in _cache:
		if is_same(pair[0], roads):
			return pair[1]
	var nodes := {}
	for e in J.entries(roads.nodes):
		var id: String = e[0]
		nodes[id] = {"id": id, "x": e[1][0], "z": e[1][1]}
	var adj := {}
	for id in nodes:
		adj[id] = []
	var edges: Array = []
	for ed in roads.edges:
		var a: String = ed[0]
		var b: String = ed[1]
		var kind = ed[2]
		var seg_len = NavGeom.dist(nodes.get(a), nodes.get(b))
		adj[a].append({"to": b, "len": seg_len, "kind": kind})
		adj[b].append({"to": a, "len": seg_len, "kind": kind})
		edges.append({"a": a, "b": b, "kind": kind, "len": seg_len})
	var g := {"nodes": nodes, "adj": adj, "edges": edges, "town": roads.get("town"), "west": roads.get("west")}
	if _cache.size() >= _CACHE_MAX:
		_cache.pop_front()
	_cache.append([roads, g])
	return g


## Najkrótsza droga (Dijkstra) – lista id węzłów albo null, gdy nie ma połączenia.
static func road_path(data: Dictionary, from, to) -> Variant:
	var g: Dictionary = road_graph(data)
	if from == null or to == null or not g.nodes.has(from) or not g.nodes.has(to):
		return null
	if J.eq(from, to):
		return [from]
	var d := {from: 0.0}
	var prev := {}
	# słownik jako Set: kolejność wstawiania jak w JS (ponowne dodanie istniejącego nie zmienia miejsca)
	var open := {from: true}
	var done := {}
	while open.size() > 0:
		var cur: Variant = null
		for id in open:
			if cur == null or d[id] < d[cur]:
				cur = id
		open.erase(cur)
		if cur == to:
			break
		done[cur] = true
		for e in g.adj[cur]:
			if done.has(e.to):
				continue
			var nd: float = d[cur] + e.len
			if nd < d.get(e.to, INF):
				d[e.to] = nd
				prev[e.to] = cur
				open[e.to] = true
	if not prev.has(to):
		return null
	var out: Array = [to]
	while out[0] != from:
		out.push_front(prev[out[0]])
	return out


## JS: nodePoint(data, id)
static func node_point(data: Dictionary, id) -> Variant:
	var n: Variant = road_graph(data).nodes.get(id) if id != null else null
	return {"x": n.x, "z": n.z} if n != null else null


static func _key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


## Łańcuchy dróg do rysowania: ciągi węzłów między skrzyżowaniami/końcami (stopień ≠ 2), jednego rodzaju.
## Zwraca [{ kind, ids, pts: [{x,z}] }].
static func road_chains(data: Dictionary) -> Variant:
	var g: Dictionary = road_graph(data)
	var used := {}
	var out: Array = []
	for e in g.edges:
		if used.has(_key(e.a, e.b)):
			continue
		# idziemy w obie strony, dopóki węzeł ma stopień 2 i ten sam rodzaj drogi
		var chain: Array = [e.a, e.b]
		used[_key(e.a, e.b)] = true
		for dir in [1, -1]:
			for _guard in 500:
				var end: String = chain.back() if dir == 1 else chain[0]
				var before: String = chain[chain.size() - 2] if dir == 1 else chain[1]
				if g.adj[end].size() != 2:
					break
				var next: Variant = null
				for x in g.adj[end]:
					if x.to != before:
						next = x
						break
				if next == null or not J.eq(next.kind, e.kind) or used.has(_key(end, next.to)):
					break
				used[_key(end, next.to)] = true
				if dir == 1:
					chain.append(next.to)
				else:
					chain.push_front(next.to)
		var pts: Array = []
		for id in chain:
			pts.append({"x": g.nodes[id].x, "z": g.nodes[id].z})
		out.append({"kind": e.kind, "ids": chain, "pts": pts})
	return out


## Odległość punktu od osi najbliższej drogi (w metrach) i jej rodzaj.
static func nearest_road(data: Dictionary, p) -> Variant:
	var g: Dictionary = road_graph(data)
	var best := INF
	var kind: Variant = null
	for e in g.edges:
		var d: float = NavGeom.dist_to_segment(p, g.nodes[e.a], g.nodes[e.b])
		if d < best:
			best = d
			kind = e.kind
	return {"dist": best, "kind": kind}


## Szerokość drogi danego rodzaju (z danych).
static func road_width(data: Dictionary, kind) -> Variant:
	var w: Variant = data.map.roads.get("width")
	var v: Variant = w.get(kind) if w != null and kind != null else null
	if v != null:
		return v
	return 3.4 if J.eq(kind, "main") else 2.5
