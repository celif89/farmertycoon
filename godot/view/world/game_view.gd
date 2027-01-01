class_name GameView3D
extends Node3D
## Widok gry 3D: łączy scenę Godota z symulacją (odpowiednik src/view/gameView.js).
## Tylko CZYTA stan symulacji (Game.sim.state) i reaguje na jej zdarzenia (Game.sim_event).
## Składa się z warstw (ViewLayer) – każda to osobny plik w godot/view/layers/ (lista LAYER_SCRIPTS).
##
## Dla warstw:
##   view.camera, view.day_night, view.data, view.player_id, view.layer("coops"), view.effects (warstwa "effects")
##   view.add_pick(node, info, aabb)  – obiekt do klikania (info jak userData.pick w JS: {"type": "coop", "id": ...})
##   view.frame_ctx                    – kontekst bieżącej klatki (patrz _make_ctx)
## Dla interfejsu:
##   sygnały picked(info, screen_pos), hover_changed(info), ground_clicked(pos), long_pressed(info, screen_pos)
##   world_pos_of(what) / screen_pos(what) / focus_on(what), ground_under(screen_pos)

signal picked(info: Dictionary, screen_pos: Vector2)
signal hover_changed(info: Dictionary)
signal ground_clicked(pos: Vector3, screen_pos: Vector2)
signal long_pressed(info: Dictionary, screen_pos: Vector2)

## Zdarzenia, po których wszystkie warstwy od razu dopasowują się do stanu (jak syncAll w gameView.js).
const SYNC_EVENTS := [
	"henBought", "plotBought", "auctionWon", "auctionAnnounced", "auctionFailed", "collectorBought", "collectorSold",
	"orderDone", "animalMoved", "coopUpgraded", "coopBuilt", "upgradeBought", "chickGrown", "broodHatched",
	"incubatorHatched", "animalSold", "buildingBuilt", "buildingUpgraded", "livestockBought", "livestockSold",
	"livestockMoved", "calfGrown", "pigletsWeaned", "bedBuilt", "bedRemoved", "calfBorn", "pigletsBorn",
	"machineBought", "tripStarted", "tripReturned", "objectMoved", "objectRemoved", "storyTalk", "fieldLaidOut", "meadowSet", "rareHatched", "fieldWorkDone", "weatherDamage", "cropLost",
	"agroOpen", "agroPromo", "agroPromoEnd", "agroBusGone", "agroBusEmpty", "leagueOpen", "gloryWon",
]

## Warstwy w kolejności aktualizacji. Brakujący plik (jeszcze nieprzeniesiony) jest pomijany.
const LAYER_SCRIPTS := [
	["world", "res://view/layers/world_layer.gd"], # teren, drogi, staw, wieś, kościół, sklep, targ, natura
	["seasons", "res://view/layers/seasons_layer.gd"], # śnieg, liście, odcienie pór roku, deszcz
	["effects", "res://view/layers/effects_layer.gd"], # piórka, iskry, dym z kominów, chmury, świetliki, motyle
	["plots", "res://view/layers/plots_layer.gd"], # działki, tabliczki „na sprzedaż”, licytacje
	["coops", "res://view/layers/coops_layer.gd"], # kurniki (z gniazdami, poidłem, rampą) i podgląd budowy
	["hens", "res://view/layers/hens_layer.gd"], # kury, koguty, pisklęta
	["farm", "res://view/layers/farm_layer.gd"], # budynki gospodarskie, zagony, łąki, krowy, świnie, ciągnik, pogoda
	["branches", "res://view/layers/branches_layer.gd"], # króliki, ule i pszczoły, drzewa, cechy działki, resztki, rój
	["traffic", "res://view/layers/traffic_layer.gd"], # pojazdy na drogach
	["trips", "res://view/layers/trips_layer.gd"], # kursy do sąsiednich wsi (rower, wóz, busik)
	["villagers", "res://view/layers/villagers_layer.gd"], # mieszkańcy, gospodarze, pomocnicy
]

var data: Dictionary
var camera: CameraRig
var day_night: DayNight
var layers: Array = []
var player_id := "farm1"
## Kontekst bieżącej klatki (patrz _make_ctx).
var frame_ctx: Dictionary = {}
## Upływ czasu realnego (do animacji).
var time := 0.0
## Pierwszy błąd każdej części (do dziennika problemów).
var part_errors := {}

var _layer_by_name := {}
var _picks := {} # instance_id → {"node", "info", "aabb"}
var _sync_t := 0.0
var _hover_t := 0.0
var _hover_key := ""
var _mouse_pos := Vector2(-1, -1)


func _ready() -> void:
	data = Game.data
	day_night = DayNight.new()
	day_night.name = "DayNight"
	add_child(day_night)
	camera = CameraRig.new()
	camera.name = "Camera"
	add_child(camera)
	camera.clicked.connect(_on_click)
	camera.long_pressed.connect(_on_long_press)
	camera.hovered.connect(func(p: Vector2) -> void: _mouse_pos = p)
	for entry in LAYER_SCRIPTS:
		var path: String = entry[1]
		if not ResourceLoader.exists(path):
			continue
		var scr: Variant = load(path)
		if scr == null:
			continue
		var layer: ViewLayer = scr.new()
		layer.layer_name = entry[0]
		layer.name = String(entry[0]).capitalize()
		layer.view = self
		layer.data = data
		add_child(layer)
		layers.append(layer)
		_layer_by_name[entry[0]] = layer
	for layer in layers:
		layer.setup()
	Game.game_loaded.connect(_on_game_loaded)
	Game.sim_event.connect(_on_sim_event)
	if Game.sim != null:
		_on_game_loaded()


func layer(layer_name: String) -> ViewLayer:
	return _layer_by_name.get(layer_name)


## Warstwa efektów (piórka, iskry…) albo null.
var effects: ViewLayer:
	get:
		return _layer_by_name.get("effects")


func _on_game_loaded() -> void:
	var st: Dictionary = Game.sim.state
	player_id = Game.sim.player_id()
	var farm: Dictionary = Game.sim.player()
	var plot: Dictionary = ViewLayout.plots().get(farm.get("plotId", "plot1"), {})
	var slots: Array = plot.get("slots", [])
	var home := Vector3(18, 0, 18)
	if not slots.is_empty():
		home = Vector3(float(slots[0].x) - 6.0, 0.0, float(slots[0].z) + 2.0)
	elif plot.has("rect"):
		home = Vector3((plot.rect[0] + plot.rect[2]) / 2.0, 0.0, (plot.rect[1] + plot.rect[3]) / 2.0)
	camera.set_home(home, 46.0)
	# _picks nie czyścimy: obiekty usuwane z drzewa same wypisują się (tree_exiting), a te z setup() mają zostać
	data = Game.data
	for layer in layers:
		layer.data = data
		layer.reset(st)
	for layer in layers:
		layer.sync(st)


func _on_sim_event(e: Dictionary) -> void:
	if Game.sim == null:
		return
	var st: Dictionary = Game.sim.state
	for layer in layers:
		layer.on_event(e, st)
	if SYNC_EVENTS.has(e.get("type", "")):
		sync_all()


## Natychmiastowe dopasowanie wszystkich warstw do stanu (po zdarzeniach zmieniających gospodarstwa).
func sync_all() -> void:
	if Game.sim == null:
		return
	var st: Dictionary = Game.sim.state
	_sync_t = 0.25
	for layer in layers:
		layer.sync(st)


## Efekt z warstwy efektów, np. view.fx("sparkle", [pos, 8, Color("#fff2c0")]).
## Bezpieczne, gdy warstwy efektów (jeszcze) nie ma albo nie zna tej nazwy.
## Nazwy: feathers(pos, count), sparkle(pos, count, color), burst(pos, color, count), bubbles(pos, color),
##        rare_flash(pos, color), fox_run(from, to), puff(pos), set_chimneys(list of Vector3)
func fx(method: String, args: Array = []) -> void:
	var e: Node = _layer_by_name.get("effects")
	if e != null and e.has_method(method):
		e.callv(method, args)


## Kontekst klatki dla warstw:
##   state, data, minute (minuta gry z ułamkiem – płynny ruch), day, hour (z ułamkiem), cal (calendarOf), season (cal.season),
##   dt (sekundy realne), game_dt (minuty gry w tej klatce), speed, daytime (kury na dworze), night (0..1),
##   focus (punkt, na który patrzy kamera), cam_distance, time (sekundy od startu), player_id
func _make_ctx(dt: float) -> Dictionary:
	var st: Dictionary = Game.sim.state
	var minute: float = float(st.time.minute) + clampf(Game.acc, 0.0, 1.0)
	var cal: Dictionary = GameTime.calendar_of(minute, data)
	var mpd: float = data.balance.time.minutesPerDay
	var rsd: float = data.balance.time.realSecondsPerDayAtSpeed1
	return {
		"state": st, "data": data, "minute": minute, "day": GameTime.day_of(minute, data), "hour": GameTime.hour_of(minute, data),
		"cal": cal, "season": cal.get("season", {}), "dt": dt, "game_dt": dt * mpd / rsd * Game.speed, "speed": Game.speed,
		"daytime": GameTime.is_daytime_for_hens(minute, data), "night": day_night.night_factor, "focus": camera.target,
		"cam_distance": camera.distance, "time": time, "player_id": player_id,
	}


func _process(dt: float) -> void:
	time += dt
	if Game.sim == null:
		return
	var ctx := _make_ctx(dt)
	frame_ctx = ctx
	day_night.watch_fps(dt)
	day_night.update_sky(ctx.hour, camera.target, camera.distance * 0.75, ctx.season, camera.distance)
	_sync_t -= dt
	if _sync_t <= 0.0:
		_sync_t = 0.25
		for layer in layers:
			layer.sync(ctx.state)
	for layer in layers:
		layer.update(ctx)
	# podpowiedź pod kursorem (myszą) – co ~0,12 s
	_hover_t -= dt
	if _hover_t <= 0.0 and camera.last_pointer == "mouse" and _mouse_pos.x >= 0.0:
		_hover_t = 0.12
		var info := pick_at(_mouse_pos)
		var key := JSON.stringify(info)
		if key != _hover_key:
			_hover_key = key
			hover_changed.emit(info)


# ---------- klikanie ----------

## Rejestruje obiekt do klikania. aabb – prostopadłościan w układzie węzła (np. AABB(Vector3(-2,0,-2), Vector3(4,3,4))).
## info – co to jest, jak userData.pick w JS: {"type": "coop", "id": "coop3"}, {"type": "hen", "id": "a5"}, {"type": "building", "id": "b2"}…
## priority – mniejsze wygrywa (0 zwierzęta i podgląd budowy, 1 zwierzęta gospodarskie, 2 budynki i reszta).
func add_pick(node: Node3D, info: Dictionary, aabb: AABB, priority: int = 2) -> void:
	_picks[node.get_instance_id()] = {"node": node, "info": info, "aabb": aabb, "priority": priority}
	if not node.tree_exiting.is_connected(_on_pick_gone.bind(node.get_instance_id())):
		node.tree_exiting.connect(_on_pick_gone.bind(node.get_instance_id()))


func remove_pick(node: Node3D) -> void:
	_picks.erase(node.get_instance_id())


func _on_pick_gone(id: int) -> void:
	_picks.erase(id)


## Co jest pod punktem ekranu: info najbliższego obiektu (z najmniejszym priorytetem) albo {}.
func pick_at(screen_pos: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var best: Dictionary = {}
	var best_key := Vector2(INF, INF)
	for id in _picks:
		var p: Dictionary = _picks[id]
		var node: Node3D = p.node
		if not is_instance_valid(node) or not node.is_visible_in_tree():
			continue
		var inv := node.global_transform.affine_inverse()
		var lf := inv * from
		var ld := (inv.basis * dir)
		var hit: Variant = (p.aabb as AABB).intersects_ray(lf, ld)
		if hit == null:
			continue
		var d := from.distance_to(node.global_transform * (hit as Vector3))
		var key := Vector2(p.priority, d)
		if key.x < best_key.x or (key.x == best_key.x and key.y < best_key.y):
			best_key = key
			best = p.info
	return best


func _on_click(screen_pos: Vector2) -> void:
	var info := pick_at(screen_pos)
	if not info.is_empty():
		picked.emit(info, screen_pos)
		return
	var g: Variant = camera.ground_point(screen_pos)
	if g != null:
		ground_clicked.emit(g, screen_pos)


func _on_long_press(screen_pos: Vector2) -> void:
	long_pressed.emit(pick_at(screen_pos), screen_pos)


## Punkt na ziemi pod pozycją ekranu (do stawiania budynków) albo null.
func ground_under(screen_pos: Vector2) -> Variant:
	return camera.ground_point(screen_pos)


# ---------- pozycje obiektów ----------

## Pozycja w świecie: Vector3, "shop", "market", "board", "plot:<id>", "slot:<plot>:<slot>" albo id obiektu
## (warstwy pytane po kolei przez world_pos). null – nie ma takiego.
func world_pos_of(what: Variant) -> Variant:
	if what is Vector3:
		return what
	if not (what is String):
		return null
	var w: String = what
	var places := ViewLayout.places()
	if w == "shop":
		return Vector3(places.shop.x, 2.8, float(places.shop.z) + 1.0)
	if w == "board" and places.has("noticeBoard"):
		return Vector3(places.noticeBoard.x, 2.6, places.noticeBoard.z)
	if w == "market":
		var r: Array = places.market.rect
		var cx := (float(r[0]) + float(r[2])) / 2.0
		var cz := (float(r[1]) + float(r[3])) / 2.0
		return ViewLayout.ground(cx, cz, 2.0)
	if w.begins_with("plot:"):
		var p: Dictionary = ViewLayout.plots().get(w.substr(5), {})
		if p.is_empty():
			return null
		var x := (float(p.rect[0]) + float(p.rect[2])) / 2.0
		var z := (float(p.rect[1]) + float(p.rect[3])) / 2.0
		return ViewLayout.ground(x, z, 1.0)
	if w.begins_with("slot:"):
		var parts := w.split(":")
		var plot: Dictionary = ViewLayout.plots().get(parts[1], {})
		for s in plot.get("slots", []):
			if s.id == parts[2]:
				return ViewLayout.ground(s.x, s.z, 1.5)
		return null
	for layer in layers:
		var p: Variant = layer.world_pos(w)
		if p != null:
			return p
	return null


## Pozycja na ekranie: {"pos": Vector2, "visible": bool} albo null.
func screen_pos(what: Variant) -> Variant:
	var p: Variant = world_pos_of(what)
	if p == null:
		return null
	var wp: Vector3 = p
	if camera.is_position_behind(wp):
		return {"pos": Vector2(-1000, -1000), "visible": false}
	var sp := camera.unproject_position(wp)
	var vr := get_viewport().get_visible_rect()
	return {"pos": sp, "visible": vr.grow(vr.size.x * 0.03).has_point(sp)}


func focus_on(what: Variant, dist: float = 32.0) -> void:
	var p: Variant = world_pos_of(what)
	if p == null:
		return
	var v: Vector3 = p
	if not (what is String and what == "church"):
		v.y = 0.0
	camera.fly_to(v + Vector3(0, 0, 2), dist)


## Czy gracz używa teraz dotyku (ostatnie dotknięcie było palcem).
func is_touch() -> bool:
	return camera.last_pointer == "touch"
