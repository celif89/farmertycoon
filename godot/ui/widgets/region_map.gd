extends Control
## Mapa okolicy (okno 🗺️ Region): rysowana „ręcznie” na pergaminie – wsie, drogi, rzeka, las i pojazdy w trasie.
## Dane z region.json (pos 0..1). Klik w wieś = sygnał village_picked(id). set_state() woła okno przy odświeżaniu.

signal village_picked(id: String)

const Deals := preload("res://sim/deals.gd")
const Agromax := preload("res://sim/agromax.gd")

const PAPER := Color("#f3e6c4")
const PAPER_SPOT := Color("#ead9ae")
const GRASS := Color("#d5dda2")
const ROAD := Color("#c9a368")
const ROAD_EDGE := Color("#a57c45")
const WATER := Color("#a9cfd8")
const TREE := Color("#8fb06a")
const TREE_DARK := Color("#6f9455")
const ROOFS := [Color("#c0573f"), Color("#b8733f"), Color("#5b88b5"), Color("#8a6fa8")]

var selected := ""
## Wieś z celu fabuły (znaczek 📖) – "" gdy nie ma.
var story_village := ""
var _hover := ""
var _t := 0.0
var _paths := {}
var _paths_for := Vector2.ZERO


func _ready() -> void:
	custom_minimum_size = Vector2(300, 300)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = true
	mouse_exited.connect(func() -> void: _set_hover(""))


func set_state(p_selected: String, p_story: String) -> void:
	if selected == p_selected and story_village == p_story:
		return
	selected = p_selected
	story_village = p_story
	queue_redraw()


## Pojazdy jadą płynnie – ale rysujemy najwyżej 20 razy na sekundę i tylko, gdy ktoś jest w trasie.
func _process(dt: float) -> void:
	_t += dt
	if _t < 0.05 or Game.sim == null or not is_visible_in_tree():
		return
	_t = 0.0
	var R: Variant = Game.sim.player().get("region")
	if R is Dictionary and R.trips.size() > 0:
		queue_redraw()


func _at(pos: Array) -> Vector2:
	return Vector2(float(pos[0]) * size.x, float(pos[1]) * size.y)


func _village_at(p: Vector2) -> String:
	var best := ""
	var bd := 52.0
	for id in Game.data.region.order:
		var d := _at(Game.data.region.villages[id].pos).distance_to(p)
		if d < bd:
			bd = d
			best = id
	return best


func _set_hover(id: String) -> void:
	if _hover != id:
		_hover = id
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_hover(_village_at((event as InputEventMouseMotion).position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := _village_at((event as InputEventMouseButton).position)
		if id != "":
			accept_event()
			village_picked.emit(id)


## Droga z Kokoszkowa do wsi: łagodny łuk (punkty liczone raz na rozmiar okna).
func _path(id: String) -> PackedVector2Array:
	if _paths_for != size:
		_paths.clear()
		_paths_for = size
	if not _paths.has(id):
		var a := _at(Game.data.region.home.pos)
		var b := _at(Game.data.region.villages[id].pos)
		var side := (b - a).orthogonal().normalized() * a.distance_to(b) * 0.16
		var out := PackedVector2Array()
		for i in 25:
			var t := i / 24.0
			out.append(a.lerp(b, t) + side * sin(t * PI) * (1.0 - 0.9 * t) * 1.6)
		_paths[id] = out
	return _paths[id]


static func _along(path: PackedVector2Array, f: float) -> Vector2:
	var x := clampf(f, 0.0, 1.0) * (path.size() - 1)
	var i := mini(int(x), path.size() - 2)
	return path[i].lerp(path[i + 1], x - i)


func _draw() -> void:
	if Game.sim == null:
		return
	var rd: Dictionary = Game.data.region
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	for i in 26:
		draw_circle(Vector2(rng.randf(), rng.randf()) * size, rng.randf_range(20.0, 70.0), Color(PAPER_SPOT, 0.35))
	for i in 9:
		draw_circle(Vector2(rng.randf(), rng.randf()) * size, rng.randf_range(30.0, 60.0), Color(GRASS, 0.45))
	# rzeka: z góry, obok Młynar, na dół
	var river := PackedVector2Array()
	for i in 31:
		var t := i / 30.0
		river.append(Vector2((0.10 + 0.07 * sin(t * 7.0) + 0.02 * t) * size.x, t * size.y))
	draw_polyline(river, Color("#8fb9c4"), 13.0, true)
	draw_polyline(river, WATER, 9.0, true)
	# las wokół Dębiny i zagajniki (omijają drogi i wsie)
	var forest := _at(rd.villages.debina.pos)
	for i in 70:
		var p: Vector2
		if i < 48:
			p = forest + Vector2(rng.randfn(0.0, 0.13) * size.x, rng.randfn(0.0, 0.12) * size.y)
		else:
			p = Vector2(rng.randf(), rng.randf()) * size
		if not _free(p, 20.0) or absf(p.x - river[int(clampf(p.y / size.y, 0.0, 1.0) * 30.0)].x) < 14.0:
			continue
		var s := rng.randf_range(6.0, 9.5)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s * 1.7), p + Vector2(s * 0.8, 0), p + Vector2(-s * 0.8, 0)]), TREE if i % 2 == 0 else TREE_DARK)
		draw_rect(Rect2(p + Vector2(-1.2, 0), Vector2(2.4, 3.0)), ROAD_EDGE)
	# drogi
	for id in rd.order:
		draw_polyline(_path(id), ROAD_EDGE, 7.0, true)
	for id in rd.order:
		draw_polyline(_path(id), ROAD, 4.6, true)
	# wsie
	_houses(_at(rd.home.pos), 5, rng)
	_label(_at(rd.home.pos), "%s %s" % [rd.home.icon, rd.home.name], "", false, false)
	for id in rd.order:
		var v: Dictionary = rd.villages[id]
		var p := _at(v.pos)
		if id == selected or id == _hover:
			draw_circle(p + Vector2(0, 2), 36.0, Color(UITheme.GOLD, 0.45 if id == selected else 0.22))
		_houses(p, 3, rng)
		var need: Variant = Game.sim.state.region.villages[id].need if Game.sim.state.get("region") is Dictionary else null
		var farm: Dictionary = Game.sim.player()
		var near: bool = farm.get("region") is Dictionary
		_label(p, "%s %s" % [v.icon, v.name], "%s km%s" % [J.str(v.km), " · zaufanie %d" % floori(Deals.trust(farm, id)) if near else ""], id == selected, false)
		if near and (farm.region.contracts.has(id) or farm.region.offers.has(id)):
			_badge(p + Vector2(0, -36), "📜" if farm.region.contracts.has(id) else "✍️")
		# etap 7.2: kto tu wygrywa – my czy AGROMAX (i autobus, gdy jedzie)
		if near and Agromax.of(farm) != null:
			var bus: Variant = farm.region.agro.bus
			_badge(p + Vector2(46, 2), "🚌" if bus != null and bus.village == id else str(Game.data.agromax.tiers[Agromax.tier_index(Game.data, farm, id)].icon))
		if need is Dictionary:
			_badge(p + Vector2(30, -26), str(Game.data.items[need.item].icon))
		if id == story_village:
			_badge(p + Vector2(-30, -26), "📖")
	if Agromax.of(Game.sim.player()) != null:
		_store(_at(rd.home.pos) + Vector2(64, -30))
	_trips(rd)
	draw_rect(Rect2(Vector2(1.5, 1.5), size - Vector2(3, 3)), UITheme.WOOD_LIGHT, false, 3.0)


func _free(p: Vector2, r: float) -> bool:
	var rd: Dictionary = Game.data.region
	if p.distance_to(_at(rd.home.pos)) < 52.0:
		return false
	for id in rd.order:
		var c := _at(rd.villages[id].pos)
		if Rect2(c - Vector2(62, 34), Vector2(124, 84)).has_point(p):
			return false
		for q in _path(id):
			if p.distance_to(q) < r:
				return false
	return true


func _houses(p: Vector2, n: int, rng: RandomNumberGenerator) -> void:
	for i in n:
		var h := p + Vector2((i - (n - 1) / 2.0) * 16.0, -6.0 if i % 2 == 0 else 3.0)
		var roof: Color = ROOFS[rng.randi() % ROOFS.size()]
		draw_rect(Rect2(h + Vector2(-6, -2), Vector2(12, 9)), Color("#fff6e4"))
		draw_rect(Rect2(h + Vector2(-1.5, 2), Vector2(3, 5)), UITheme.WOOD)
		draw_colored_polygon(PackedVector2Array([h + Vector2(-8, -2), h + Vector2(0, -10), h + Vector2(8, -2)]), roof)


func _label(p: Vector2, text: String, sub: String, sel: bool, _x: bool) -> void:
	var f := UITheme.font("black")
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var tw := w
	if sub != "":
		w = maxf(w, UITheme.font("bold").get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x)
	var x := clampf(p.x - w / 2.0, 8.0, size.x - w - 8.0)
	var r := Rect2(x - 6.0, p.y + 13.0, w + 12.0, 31.0 if sub != "" else 20.0)
	draw_style_box(UITheme.box(Color("#fff6dc") if sel else Color("#fffaf0", 0.92), 8, 2, UITheme.GOLD if sel else UITheme.PAPER_EDGE, Vector4.ZERO), r)
	draw_string(f, Vector2(x + (w - tw) / 2.0, r.position.y + 15.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.INK)
	if sub != "":
		draw_string(UITheme.font("bold"), Vector2(r.position.x, r.position.y + 27.0), sub, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, UITheme.INK_SOFT)


## Sklep AGROMAX-u na mapie: niebieskie pudełko z żółtym paskiem.
func _store(p: Vector2) -> void:
	draw_rect(Rect2(p + Vector2(-19, -9), Vector2(38, 18)), Color("#2a76b4"))
	draw_rect(Rect2(p + Vector2(-19, 5), Vector2(38, 4)), Color("#f2c230"))
	draw_string(UITheme.font("black"), p + Vector2(-19, 2), "AGROMAX", HORIZONTAL_ALIGNMENT_CENTER, 38.0, 7, Color.WHITE)


func _badge(p: Vector2, icon: String) -> void:
	draw_circle(p, 14.0, UITheme.GOLD)
	draw_circle(p, 12.0, Color("#fffaf0"))
	draw_string(UITheme.font("bold"), p + Vector2(-14, 6), icon, HORIZONTAL_ALIGNMENT_CENTER, 28.0, 15, Color.WHITE)


func _trips(rd: Dictionary) -> void:
	var R: Variant = Game.sim.player().get("region")
	if not R is Dictionary:
		return
	var now: float = Game.sim.state.time.minute + clampf(Game.acc, 0.0, 1.0)
	for t in R.trips:
		var f: float = (now - t.start) / maxf(1.0, t.arrive - t.start)
		if f > 1.0:
			f = 2.0 - f
		_badge(_along(_path(t.village), f), str(rd.vehicles[t.vehicle].icon))
