class_name NavYard
extends RefCounted
## Przejście po podwórku / polu w obrębie jednej działki: omijanie budynków, kurników i zagonów.
## Graf widoczności: narożniki (powiększonych) przeszkód + start + cel, A* po odcinkach, które nie
## przecinają żadnej przeszkody. Przeszkody: prostokąty z occupiedRects() i zarezerwowane miejsca działki.
## Odpowiednik src/sim/nav/yard.js.
## Uwaga: w JS wynik planYard to tablica z polem `blocked`. Tablica w GDScript nie ma pól, więc
## plan_yard() zwraca same punkty, a _plan_yard_res() – { pts, blocked } (używa jej NavRoutes).

# Pamięć podręczna modułu (jak `const memo = new Map()` w JS): klucz tekstowy → { pts, blocked }.
static var _memo := {}
const MEMO_MAX := 4000


## Przeszkody na działce: [{ id, kind, rect }]. ignore – id obiektów pominiętych (np. zagon docelowy).
static func yard_obstacles(state: Dictionary, data: Dictionary, plot_id, ignore = []) -> Variant:
	var plot: Variant = Land.plot_def(data, plot_id)
	var out: Array = []
	for o in Land.occupied_rects(state, data, plot_id):
		if J.includes(ignore, o.id):
			continue
		out.append({"id": o.id, "kind": "bed" if o.kind == "bed" else "building", "rect": o.rect})
	var reserved: Variant = plot.get("reserved") if plot != null else null
	if reserved != null:
		for i in reserved.size():
			out.append({"id": "res" + J.str(i), "kind": "building", "rect": reserved[i]})
	return out


## Ścieżka A→B wewnątrz prostokąta działki bez wchodzenia w przeszkody.
## pad(kind) – odstęp od przeszkody (zwierzę mniej, ciągnik więcej; zagony mają miedze 1 m).
## Zwraca listę punktów (z A i B). Gdy przejścia nie ma – prosta A→B (w JS z flagą blocked).
static func plan_yard(plot_rect, obstacles, a, b, pad = null) -> Variant:
	return _plan_yard_res(plot_rect, obstacles, a, b, pad).pts


## planYard z flagą: { pts, blocked }.
static func _plan_yard_res(plot_rect, obstacles, a, b, pad = null) -> Dictionary:
	if pad == null:
		pad = func(_kind): return 0.4
	var rects := PackedStringArray()
	for o in obstacles:
		rects.append(J.str(o.rect))
	var key: String = "%s|%s|%s,%s|%s,%s|%s|%s" % [
		J.str(plot_rect), ";".join(rects),
		J.to_fixed(a.x, 2), J.to_fixed(a.z, 2), J.to_fixed(b.x, 2), J.to_fixed(b.z, 2),
		J.str(pad.call("bed")), J.str(pad.call("building")),
	]
	var res: Variant = _memo.get(key)
	if res == null:
		res = _plan(plot_rect, obstacles, a, b, pad)
		if _memo.size() > MEMO_MAX:
			_memo.clear()
		_memo[key] = res
	var out: Array = []
	for p in res.pts:
		out.append(p.duplicate())
	return {"pts": out, "blocked": res.blocked}


static func _clear(solid: Array, p, q) -> bool:
	for r in solid:
		if NavGeom.segment_hits_rect(p, q, r):
			return false
	return true


static func _plan(plot_rect, obstacles, a, b, pad: Callable) -> Dictionary:
	var solid: Array = []
	for o in obstacles:
		solid.append(NavGeom.grow(o.rect, pad.call(o.kind)))
	if _clear(solid, a, b):
		return {"pts": [a, b], "blocked": false}
	var bound: Array = NavGeom.grow(plot_rect, -0.3)
	var nodes: Array = [a, b]
	for o in obstacles:
		var r: Array = NavGeom.grow(o.rect, pad.call(o.kind) + 0.15)
		for p in [{"x": r[0], "z": r[1]}, {"x": r[2], "z": r[1]}, {"x": r[2], "z": r[3]}, {"x": r[0], "z": r[3]}]:
			if not NavGeom.in_rect(p, bound):
				continue
			var inside := false
			for s in solid:
				if NavGeom.in_rect(p, s):
					inside = true
					break
			if inside:
				continue
			nodes.append(p)
	# A* z leniwym sprawdzaniem widoczności
	var n := nodes.size()
	var g: Array = []
	g.resize(n)
	g.fill(INF)
	var f: Array = []
	f.resize(n)
	f.fill(INF)
	var prev: Array = []
	prev.resize(n)
	prev.fill(-1)
	var closed: Array = []
	closed.resize(n)
	closed.fill(false)
	g[0] = 0.0
	f[0] = NavGeom.dist(a, b)
	for _guard in n * 2 + 10:
		var cur := -1
		for i in n:
			if not closed[i] and f[i] < INF and (cur < 0 or f[i] < f[cur]):
				cur = i
		if cur < 0:
			break
		if cur == 1:
			var out: Array = []
			var i := 1
			while i >= 0:
				out.push_front({"x": nodes[i].x, "z": nodes[i].z})
				i = prev[i]
			return {"pts": out, "blocked": false}
		closed[cur] = true
		for j in n:
			if closed[j] or j == cur:
				continue
			var ng: float = g[cur] + NavGeom.dist(nodes[cur], nodes[j])
			if ng >= g[j]:
				continue
			if not _clear(solid, nodes[cur], nodes[j]):
				continue
			g[j] = ng
			f[j] = ng + NavGeom.dist(nodes[j], b)
			prev[j] = cur
	return {"pts": [a.duplicate(), b.duplicate()], "blocked": true}
