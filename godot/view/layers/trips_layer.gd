extends ViewLayer
## Kursy do sąsiednich wsi (etap 6.1): pojazd gracza wyjeżdża bramą i drogą za wieś, a na koniec kursu wraca tą samą drogą.
## Widok tylko CZYTA farm.region.trips. W symulacji kurs trwa tyle, ile droga do wsi – na mapie Kokoszkowa widać jego
## pierwszy i ostatni kawałek (DRIVE_MIN minut gry, przy krótkich kursach mniej).

const RIGHT := 0.75 # prawa strona drogi (m)
const SPEED := {"bike": 5.0, "cart": 4.0, "van": 9.0} # metry na minutę gry
const MODELS := {"bike": "tripBike", "cart": "tripCart", "van": "tripVan"}

var _nodes := {} # pojazd → model
var _routes := {}


func reset(_state: Dictionary) -> void:
	_routes.clear()
	for n in _nodes.values():
		n.queue_free()
	_nodes.clear()


func sync(state: Dictionary) -> void:
	var farm := _player(state)
	var R: Variant = farm.get("region")
	var used := {}
	if R is Dictionary:
		for t in R.trips:
			used[t.vehicle] = true
			if not _nodes.has(t.vehicle):
				var m := Models.create(MODELS[t.vehicle])
				add_child(m)
				m.visible = false
				_nodes[t.vehicle] = m
				view.add_pick(m, {"type": "regionTrip", "farmId": farm.id, "id": t.vehicle, "village": t.village}, AABB(Vector3(-0.8, 0.0, -1.8), Vector3(1.6, 2.2, 3.8)))
	for id in _nodes.keys():
		if not used.has(id):
			_nodes[id].queue_free()
			_nodes.erase(id)


static func _player(state: Dictionary) -> Dictionary:
	for f in state.get("farms", []):
		if f.get("ownerType") == "player":
			return f
	return {}


## Trasa: brama gospodarstwa → koniec drogi (miasteczko albo zachód).
func _route(state: Dictionary, farm: Dictionary, exit: String) -> Dictionary:
	var key := "%s|%s" % [farm.plotId, exit]
	if not _routes.has(key):
		var from: Variant = NavSites.plot_gate(data, farm.plotId).inside
		_routes[key] = NavRoutes.measured_route(state, data, J.merged(from, {"plotId": farm.plotId}), {"node": data.map.roads[exit]}, {"mode": "vehicle"})
	return _routes[key]


func update(ctx: Dictionary) -> void:
	if _nodes.is_empty():
		return
	var farm := _player(ctx.state)
	var R: Variant = farm.get("region")
	if not R is Dictionary:
		return
	var now: float = ctx.minute
	for t in R.trips:
		var node: Node3D = _nodes.get(t.vehicle)
		if node == null:
			continue
		var m: Dictionary = _route(ctx.state, farm, data.region.villages[t.village].exit).m
		var len: float = m.length
		var drive := minf(len / float(SPEED[t.vehicle]), (float(t.end) - float(t.start)) * 0.45)
		var f := (now - float(t.start)) / drive
		var back := now > (float(t.start) + float(t.end)) / 2.0
		if back:
			f = (float(t.end) - now) / drive
		node.visible = f < 1.0
		if not node.visible:
			continue
		var p: Dictionary = NavGeom.point_at(m, clampf(f, 0.0, 1.0))
		var h: float = float(p.heading) + (PI if back else 0.0)
		var off := RIGHT * minf(1.0, minf(float(p.s), len - float(p.s)) / 4.0)
		var x := float(p.x) - cos(h) * off
		var z := float(p.z) + sin(h) * off
		var pos := Vector3(x, ViewLayout.height_at(x, z), z)
		var moved := pos.distance_to(node.position)
		if moved > 8.0:
			node.rotation.y = h
			moved = 0.0
		else:
			node.rotation.y = VRand.angle_damp(node.rotation.y, h, 9.0, ctx.dt)
		node.position = pos
		# poza brzegiem dioramy pojazdu nie widać
		var lim := ViewLayout.half() - 2.5
		if absf(x) > lim or absf(z) > lim:
			node.visible = false
		_animate(node, moved, now, t, back)


func _animate(node: Node3D, moved: float, now: float, t: Dictionary, back: bool) -> void:
	var parts: Dictionary = node.get_meta("parts", {})
	for w in parts.get("wheels", []):
		(w as Node3D).rotation.x += moved / float(parts.wheel_r)
	var legs: Array = parts.get("legs", [])
	for i in legs.size():
		(legs[i] as Node3D).rotation.x = sin(now * 4.0 + (PI if i in [1, 2] else 0.0)) * 0.42 if moved > 0.0005 else 0.0
	if parts.get("load") is Node3D:
		(parts.load as Node3D).visible = (t.buy.size() if back else t.cargo.size()) > 0


func world_pos(what: String) -> Variant:
	if what.begins_with("trip:"):
		var n: Variant = _nodes.get(what.substr(5))
		if n != null and (n as Node3D).visible:
			return (n as Node3D).position + Vector3(0, 2.4, 0)
	return null
