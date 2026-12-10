class_name NavGeom
extends RefCounted
## SZKIELET – do przetłumaczenia z src/sim/nav/geom.js (etap 6a). Sygnatury funkcji są kontraktem dla innych modułów.

## JS: polyLength(pts)
static func poly_length(pts) -> Variant:
	push_error("TODO: NavGeom.poly_length")
	return null

## JS: dedupe(pts, eps = 0.05)
static func dedupe(pts, eps = 0.05) -> Variant:
	push_error("TODO: NavGeom.dedupe")
	return null

## JS: smoothCorners(points, radius, step = 0.7)
static func smooth_corners(points, radius, step = 0.7) -> Variant:
	push_error("TODO: NavGeom.smooth_corners")
	return null

## JS: measure(points, { turnSlow = 0 } = {})
static func measure(points, opts: Dictionary = {}) -> Variant:
	push_error("TODO: NavGeom.measure")
	return null

## JS: pointAt(m, f, byCost = true)
static func point_at(m, f, by_cost = true) -> Variant:
	push_error("TODO: NavGeom.point_at")
	return null

## JS: pointAtDistance(m, s)
static func point_at_distance(m, s) -> Variant:
	push_error("TODO: NavGeom.point_at_distance")
	return null

## JS: segmentHitsRect(a, b, r)
static func segment_hits_rect(a, b, r) -> Variant:
	push_error("TODO: NavGeom.segment_hits_rect")
	return null

## JS: segmentsCross(a, b, c, d)
static func segments_cross(a, b, c, d) -> Variant:
	push_error("TODO: NavGeom.segments_cross")
	return null

## JS: distToSegment(p, a, b)
static func dist_to_segment(p, a, b) -> Variant:
	push_error("TODO: NavGeom.dist_to_segment")
	return null

## JS: dist(a, b)
static func dist(a, b = null) -> Variant:
	push_error("TODO: NavGeom.dist")
	return null

## JS: inRect(p, r, pad = 0)
static func in_rect(p, r, pad = 0.0) -> Variant:
	push_error("TODO: NavGeom.in_rect")
	return null

## JS: grow(r, pad)
static func grow(r, pad) -> Variant:
	push_error("TODO: NavGeom.grow")
	return null
