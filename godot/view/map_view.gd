extends Control
## Mapa wsi z góry (tymczasowy podgląd etapu 6a – pełny widok 3D w etapie 6b).
## Tylko CZYTA stan symulacji (Game.sim.state); nic nie zmienia.

const C_GRASS := Color("#cfe3a6")
const C_ROAD_MAIN := Color("#c9b48a")
const C_ROAD := Color("#dccba4")
const C_PLOT_FREE := Color(1, 1, 1, 0.18)
const C_COOP := Color("#a0622d")
const C_BUILDING := Color("#8b5a3c")
const C_BED := Color("#7a9a3a")
const C_GARDEN := Color("#9bbb4e")
const C_TREE := Color("#4f8a3c")
const C_HIVE := Color("#e8b33a")
const C_HEN := Color("#fffaf0")
const C_COW := Color("#5a4a42")
const C_PIG := Color("#f2a6a0")
const C_RABBIT := Color("#c8b8a8")
const C_TRACTOR := Color("#d9472b")
const C_TEXT := Color("#4a3020")

var font: Font


func _ready() -> void:
	font = get_theme_default_font()
	Game.ticked.connect(queue_redraw)
	Game.game_loaded.connect(queue_redraw)
	resized.connect(queue_redraw)


## Prostokąt świata do pokazania: wszystkie działki, miejsca i węzły dróg (+ margines).
var _bounds := Rect2()


func world_bounds() -> Rect2:
	if _bounds.has_area():
		return _bounds
	var map: Dictionary = Game.data.map
	var r := Rect2(-10.0, -10.0, 20.0, 20.0)
	for p in map.plots.values():
		r = r.expand(Vector2(p.rect[0], p.rect[1])).expand(Vector2(p.rect[2], p.rect[3]))
	for pl in map.get("places", {}).values():
		if pl is Dictionary and pl.has("rect"):
			r = r.expand(Vector2(pl.rect[0], pl.rect[1])).expand(Vector2(pl.rect[2], pl.rect[3]))
	_bounds = r.grow(6.0)
	return _bounds


## Świat (x, z) → piksele kontrolki.
func to_px(x: float, z: float) -> Vector2:
	var b := world_bounds()
	var s := scale_px()
	var off := (size - b.size * s) / 2.0
	return off + (Vector2(x, z) - b.position) * s


func scale_px() -> float:
	var b := world_bounds()
	return minf(size.x / b.size.x, size.y / b.size.y)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_GRASS)
	if Game.sim == null:
		return
	var st: Dictionary = Game.sim.state
	var data: Dictionary = Game.data
	var s := scale_px()
	# drogi
	var nodes: Dictionary = data.map.roads.nodes
	for e in data.map.roads.edges:
		if nodes.has(e[0]) and nodes.has(e[1]):
			var a: Array = nodes[e[0]]
			var b: Array = nodes[e[1]]
			draw_line(to_px(a[0], a[1]), to_px(b[0], b[1]), C_ROAD_MAIN if e[2] == "main" else C_ROAD, maxf(2.0, s * (3.0 if e[2] == "main" else 1.8)))
	# działki (kolor właściciela); podpisy rysujemy na końcu, nad budynkami
	var labels: Array = []
	for plot_id in data.map.plots.keys():
		var p: Dictionary = data.map.plots[plot_id]
		var r: Array = p.rect
		var owner_id: Variant = st.land.owners.get(plot_id)
		var col := C_PLOT_FREE
		var farm: Variant = SimState.find_farm(st, owner_id) if owner_id != null else null
		if farm != null:
			col = Color(farm.get("color", "#ffffff"))
			col.a = 0.28
		var rect := Rect2(to_px(r[0], r[1]), to_px(r[2], r[3]) - to_px(r[0], r[1]))
		draw_rect(rect, col)
		draw_rect(rect, Color(C_TEXT, 0.4), false, 1.0)
		var label: String = farm.name if farm != null else p.get("name", plot_id)
		labels.append([rect, label])
	# miasteczko: sklep i targ
	var places: Dictionary = data.map.places
	if places.has("market"):
		var mr: Array = places.market.rect
		draw_rect(Rect2(to_px(mr[0], mr[1]), to_px(mr[2], mr[3]) - to_px(mr[0], mr[1])), Color("#e9d7b0"))
		draw_string(font, to_px(mr[0], mr[1]) + Vector2(2, 12), "Targ", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_TEXT)
	for farm in st.farms:
		_draw_farm(farm, s)
	# podpisy działek pod dolną krawędzią prostokąta (nie zasłaniają kurników)
	for lb in labels:
		var rect: Rect2 = lb[0]
		draw_string(font, rect.position + Vector2(4, rect.size.y - 5), lb[1], HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 6, 12, C_TEXT)


func _draw_farm(farm: Dictionary, s: float) -> void:
	# zagony i grządki
	for b in farm.get("beds", []):
		var w := 2.0 if b.get("garden") else 4.0
		var col := C_GARDEN if b.get("garden") else C_BED
		if b.get("crop") == null:
			col = Color("#b08a5a")
		draw_rect(Rect2(to_px(b.x - w / 2.0, b.z - w / 2.0), Vector2(w, w) * s), col)
	# kurniki i kury
	for c in farm.get("coops", []):
		var pc := to_px(c.x, c.z)
		draw_rect(Rect2(pc - Vector2(2.5, 2.5) * s, Vector2(5, 5) * s), C_COOP)
	var by_coop := {}
	for a in farm.get("animals", []):
		var cid: String = a.get("coopId", "")
		by_coop[cid] = by_coop.get(cid, 0) + 1
		var c: Variant = null
		for x in farm.coops:
			if x.id == cid:
				c = x
				break
		if c == null:
			continue
		var n: int = by_coop[cid]
		var ang := n * 2.399 # złoty kąt – kury rozsypane wokół kurnika
		var rad := 3.5 + 0.5 * sqrt(n)
		var pos := to_px(c.x + cos(ang) * rad, c.z + sin(ang) * rad)
		draw_circle(pos, maxf(1.5, s * (0.45 if a.stage == "chick" else 0.7)), C_HEN if a.get("sex") != "rooster" else Color("#d9472b"))
	# budynki gospodarskie (obora, chlewik, stodoła, ule…)
	for b in farm.get("buildings", []):
		var size_w := 1.6 if b.type == "hive" else 6.0
		var col := C_HIVE if b.type == "hive" or b.type == "beePavilion" else C_BUILDING
		var pb := to_px(b.x, b.z)
		draw_rect(Rect2(pb - Vector2(size_w, size_w) * s / 2.0, Vector2(size_w, size_w) * s), col)
	# zwierzęta gospodarskie przy budynkach (krowy, świnie, króliki)
	var count := {}
	for a in farm.get("livestock", []):
		var b: Variant = null
		for x in farm.buildings:
			if x.id == a.get("buildingId"):
				b = x
				break
		if b == null:
			continue
		var n: int = count.get(b.id, 0) + 1
		count[b.id] = n
		var col := C_COW if a.get("species") == "cow" else C_PIG if a.get("species") == "pig" else C_RABBIT
		var off := Vector2(-4.0 + float(n % 5) * 2.0, 4.5 + float(n / 5) * 1.6)
		if a.get("place") == "meadow":
			off.y += 6.0
		draw_circle(to_px(b.x + off.x, b.z + off.y), maxf(1.5, s * 0.8), col)
	# drzewa
	for t in farm.get("trees", []):
		draw_circle(to_px(t.x, t.z), maxf(2.0, s * 1.2), C_TREE)
	# ciągnik
	var tr: Variant = farm.get("machines", {}).get("tractor")
	if tr is Dictionary and tr.get("at") is Dictionary:
		var p := to_px(tr.at.x, tr.at.z)
		draw_rect(Rect2(p - Vector2(1.5, 1.0) * s, Vector2(3.0, 2.0) * s), C_TRACTOR)
