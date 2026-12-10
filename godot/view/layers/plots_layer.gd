extends ViewLayer
## Działki wokół wsi (odpowiednik src/view/plotsView.js): tabliczki „Na sprzedaż” / „Licytacja” z narożnikami
## i wstążkami, a po zakupie – płot i tabliczka właściciela. Klikanie działki: {"type": "plot", "plotId"}.
## Przebudowa tylko po zmianie „podpisu” (właściciel | licytacja).

const Buildings := preload("res://view/models/buildings.gd")

var _items := {} # plotId → {"key", "group"}


func reset(_state: Dictionary) -> void:
	clear_children()
	_items.clear()


func sync(state: Dictionary) -> void:
	var land: Dictionary = state.get("land", {})
	var owners: Dictionary = land.get("owners", {})
	var auction: Variant = land.get("auction")
	for plot_id in ViewLayout.plots():
		var plot: Dictionary = ViewLayout.plots()[plot_id]
		if plot.get("home", false):
			continue
		var owner: Variant = owners.get(plot_id)
		var on_auction: bool = auction is Dictionary and auction.get("plotId") == plot_id
		var key := "%s|%s" % [owner, on_auction]
		var cur: Variant = _items.get(plot_id)
		if cur is Dictionary and cur.key == key:
			continue
		if cur is Dictionary:
			(cur.group as Node3D).queue_free()
		_items[plot_id] = {"key": key, "group": _build(state, plot_id, plot, owner, on_auction)}


func world_pos(what: String) -> Variant:
	if what.begins_with("plotSign:"):
		var p: Dictionary = ViewLayout.plots().get(what.substr(9), {})
		if p.is_empty():
			return null
		return ViewLayout.ground(p.gate.x, p.gate.z, 2.2)
	return null


func _build(state: Dictionary, plot_id: String, plot: Dictionary, owner: Variant, on_auction: bool) -> Node3D:
	var g := Node3D.new()
	g.name = plot_id
	add_child(g)
	var rc: Array = plot.rect
	var x0: float = rc[0]
	var z0: float = rc[1]
	var x1: float = rc[2]
	var z1: float = rc[3]
	var gate: Dictionary = plot.gate
	var gx: float = gate.x
	var gz: float = gate.z
	if owner != null:
		var farm: Dictionary = {}
		for f in state.get("farms", []):
			if f.get("id") == owner:
				farm = f
				break
		var fence := Buildings.make_fence([[x0, z0], [x1, z0], [x1, z1], [x0, z1]],
			{"closed": true, "gaps": [{"x": gx, "z": gz, "width": gate.width}], "spacing": 2.0})
		g.add_child(fence)
		var sign := Models.create("farmSign", {"text": _owner_label(farm), "color": farm.get("color", "#888888")})
		sign.position = Vector3(gx + float(gate.width) / 2.0 + 0.6, ViewLayout.height_at(gx + 2.0, gz) - 0.05, gz - 0.6)
		g.add_child(sign)
	else:
		# narożniki z czerwonymi (licytacja – złotymi) wstążkami
		var ribbon_col := 0xe8b84a if on_auction else 0xd0574a
		for p in [[x0, z0], [x1, z0], [x0, z1], [x1, z1]]:
			var h := ViewLayout.height_at(p[0], p[1])
			Parts.cyl(g, 0.08, 0.1, 1.2, Pal.c("woodLight"), p[0], h + 0.6, p[1], 5)
			Parts.box(g, 0.25, 0.12, 0.02, ribbon_col, p[0] + 0.12, h + 1.1, p[1], Mat.plain(ribbon_col))
			# drugi koniec wstążki – zwisa
			var tail := Parts.box(g, 0.06, 0.22, 0.02, ribbon_col, p[0] + 0.22, h + 0.98, p[1], Mat.plain(ribbon_col))
			tail.rotation.z = 0.3
		var opts := {"text": "LICYTACJA", "sub": "u sołtysa", "color": "#b8860b"} if on_auction else \
			{"text": "NA SPRZEDAŻ", "sub": "%s zł" % _price(plot_id), "color": "#a0402e"}
		var sign := Models.create("plotSign", opts)
		sign.position = Vector3(gx, ViewLayout.height_at(gx, gz) - 0.05, gz + (0.8 if gz == z0 else -0.8))
		# tabliczka przodem do drogi (na zewnątrz działki)
		if gz == z0:
			sign.rotation.y = PI
		g.add_child(sign)
	MeshKit.merge_static(g)
	var hit := Node3D.new()
	hit.position = ViewLayout.ground((x0 + x1) / 2.0, (z0 + z1) / 2.0)
	g.add_child(hit)
	view.add_pick(hit, {"type": "plot", "plotId": plot_id}, AABB(Vector3(-(x1 - x0) / 2.0, 0, -(z1 - z0) / 2.0), Vector3(x1 - x0, 0.3, z1 - z0)))
	return g


func _price(plot_id: String) -> String:
	var p: Variant = Land.plot_price(data, plot_id)
	if p == null:
		return "?"
	return J.str(float(p))


func _owner_label(farm: Dictionary) -> String:
	if farm.get("ownerType", "") == "player":
		return "U Ciebie"
	var short := str(farm.get("ownerShort", "?"))
	match short:
		"Heniek":
			return "U Heńka"
		"Grażyna":
			return "U Grażyny"
	return "U " + short
