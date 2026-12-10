class_name NavGeom
extends RefCounted
## Geometria ścieżek (czysta, bez Three.js): długości, punkt na łamanej, łuki na zakrętach, przecięcia.
## Punkt = { x, z }. Używają jej i symulacja (czas dojazdu), i widok (ruch na ekranie).
## Odpowiednik src/sim/nav/geom.js.


## JS: dist(a, b)
static func dist(a, b = null) -> Variant:
	return J.hypot(b.x - a.x, b.z - a.z)


## JS: polyLength(pts)
static func poly_length(pts) -> Variant:
	var s := 0.0
	for i in range(1, pts.size()):
		s += dist(pts[i - 1], pts[i])
	return s


## Usuwa punkty-duplikaty (bliżej niż eps).
static func dedupe(pts, eps = 0.05) -> Variant:
	var out: Array = []
	for p in pts:
		if out.size() == 0 or dist(out.back(), p) > eps:
			out.append({"x": p.x, "z": p.z})
	return out


## Zaokrągla narożniki łamanej łukami (krzywa Béziera w każdym narożniku).
## radius – jak daleko od narożnika zaczyna się łuk (nie więcej niż połowa sąsiednich odcinków).
static func smooth_corners(points, radius, step = 0.7) -> Variant:
	var pts: Array = dedupe(points)
	if pts.size() < 3 or radius <= 0.0:
		return pts
	var out: Array = [pts[0]]
	for i in range(1, pts.size() - 1):
		var a: Dictionary = pts[i - 1]
		var v: Dictionary = pts[i]
		var b: Dictionary = pts[i + 1]
		var la: float = dist(a, v)
		var lb: float = dist(v, b)
		var r: float = minf(radius, minf(la / 2.0, lb / 2.0))
		# prawie prosto – bez łuku
		var lab := la * lb
		var dot: float = ((v.x - a.x) * (b.x - v.x) + (v.z - a.z) * (b.z - v.z)) / (lab if lab != 0.0 and not is_nan(lab) else 1.0)
		if r < 0.05 or dot > 0.995:
			out.append(v)
			continue
		var p0 := {"x": v.x + ((a.x - v.x) / la) * r, "z": v.z + ((a.z - v.z) / la) * r}
		var p2 := {"x": v.x + ((b.x - v.x) / lb) * r, "z": v.z + ((b.z - v.z) / lb) * r}
		var n: float = maxf(2.0, ceilf((2.0 * r) / step))
		var k := 0.0
		while k <= n:
			var t := k / n
			var u := 1.0 - t
			out.append({"x": u * u * p0.x + 2.0 * u * t * v.x + t * t * p2.x, "z": u * u * p0.z + 2.0 * u * t * v.z + t * t * p2.z})
			k += 1.0
	out.append(pts.back())
	return dedupe(out, 0.02)


## Pomiar trasy: długości narastająco i „koszt” (czas) narastająco.
## turnSlow > 0 – na zakrętach pojazd zwalnia: odcinek po skręcie o kąt φ kosztuje len × (1 + turnSlow × φ / krok).
## Widok i symulacja liczą czas tak samo, więc to, co widać, zgadza się z czasem dojazdu.
static func measure(points, opts: Dictionary = {}) -> Variant:
	var turn_slow: float = J.num(opts.get("turnSlow", 0.0))
	var pts: Array = points
	var cum: Array = [0.0]
	var cost: Array = [0.0]
	var prev_heading: Variant = null
	for i in range(1, pts.size()):
		var seg_len: float = dist(pts[i - 1], pts[i])
		var h: float = J.atan2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z)
		var k := 1.0
		if turn_slow > 0.0 and prev_heading != null and seg_len > 0.0:
			var d: float = absf(h - prev_heading)
			if d > PI:
				d = PI * 2.0 - d
			k += turn_slow * minf(3.0, d / maxf(0.3, seg_len))
		if seg_len > 0.0:
			prev_heading = h
		cum.append(cum[i - 1] + seg_len)
		cost.append(cost[i - 1] + seg_len * k)
	return {"pts": pts, "cum": cum, "cost": cost, "length": cum.back(), "totalCost": cost.back()}


## Punkt na zmierzonej trasie dla ułamka czasu f (0..1). Zwraca { x, z, heading, s } (s – przebyta droga w metrach).
## byCost=false – ułamek drogi zamiast czasu.
static func point_at(m, f, by_cost = true) -> Variant:
	var pts: Array = m.pts
	if pts.size() == 0:
		return {"x": 0.0, "z": 0.0, "heading": 0.0, "s": 0.0}
	if pts.size() == 1:
		return {"x": pts[0].x, "z": pts[0].z, "heading": 0.0, "s": 0.0}
	var arr: Array = m.cost if by_cost else m.cum
	var total: float = arr.back()
	# NaN przechodzi dalej jak w JS (Math.min/max z NaN dają NaN)
	var target: float = (NAN if is_nan(f) else maxf(0.0, minf(1.0, f))) * total
	var lo := 0
	var hi := arr.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if arr[mid] <= target:
			lo = mid
		else:
			hi = mid
	var seg: float = arr[hi] - arr[lo]
	var t: float = (target - arr[lo]) / seg if seg > 0.0 else 0.0
	var a: Dictionary = pts[lo]
	var b: Dictionary = pts[hi]
	return {
		"x": a.x + (b.x - a.x) * t,
		"z": a.z + (b.z - a.z) * t,
		"heading": J.atan2(b.x - a.x, b.z - a.z),
		"s": m.cum[lo] + (m.cum[hi] - m.cum[lo]) * t,
	}


## Punkt w odległości s (metry) od początku trasy.
static func point_at_distance(m, s) -> Variant:
	return point_at(m, s / m.length if m.length > 0.0 else 0.0, false)


## Czy odcinek AB przecina wnętrze prostokąta [x0, z0, x1, z1] (Liang–Barsky).
static func segment_hits_rect(a, b, r) -> Variant:
	var t0 := 0.0
	var t1 := 1.0
	var dx: float = b.x - a.x
	var dz: float = b.z - a.z
	var p: Array = [-dx, dx, -dz, dz]
	var q: Array = [a.x - r[0], r[2] - a.x, a.z - r[1], r[3] - a.z]
	for i in 4:
		var pi_: float = p[i]
		var qi: float = q[i]
		if absf(pi_) < 1e-12:
			if qi <= 0.0:
				return false
		else:
			var t := qi / pi_
			if pi_ < 0.0:
				if t > t1:
					return false
				if t > t0:
					t0 = t
			else:
				if t < t0:
					return false
				if t < t1:
					t1 = t
	return t1 - t0 > 1e-9


static func _orient(p, q, r) -> float:
	return (q.x - p.x) * (r.z - p.z) - (q.z - p.z) * (r.x - p.x)


## Czy odcinki AB i CD się przecinają (właściwie, nie tylko stykają).
static func segments_cross(a, b, c, d) -> Variant:
	var d1 := _orient(c, d, a)
	var d2 := _orient(c, d, b)
	var d3 := _orient(a, b, c)
	var d4 := _orient(a, b, d)
	return ((d1 > 1e-9 and d2 < -1e-9) or (d1 < -1e-9 and d2 > 1e-9)) and ((d3 > 1e-9 and d4 < -1e-9) or (d3 < -1e-9 and d4 > 1e-9))


## Odległość punktu od odcinka.
static func dist_to_segment(p, a, b) -> Variant:
	var dx: float = b.x - a.x
	var dz: float = b.z - a.z
	var l2 := dx * dx + dz * dz
	var t: float = maxf(0.0, minf(1.0, ((p.x - a.x) * dx + (p.z - a.z) * dz) / l2)) if l2 > 0.0 else 0.0
	return J.hypot(p.x - (a.x + dx * t), p.z - (a.z + dz * t))


## JS: inRect(p, r, pad = 0)
static func in_rect(p, r, pad = 0.0) -> Variant:
	return p.x > r[0] - pad and p.x < r[2] + pad and p.z > r[1] - pad and p.z < r[3] + pad


## JS: grow(r, pad)
static func grow(r, pad) -> Variant:
	return [r[0] - pad, r[1] - pad, r[2] + pad, r[3] + pad]
