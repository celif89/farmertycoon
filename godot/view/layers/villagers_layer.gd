extends ViewLayer
## Ludzie we wsi (odpowiednik src/view/villagersView.js + helperDuties z src/view/gameView.js):
## mieszkańcy spacerujący po drodze (w dni targowe – na targ), gospodarze-boty z koszykami na targ,
## pani Krysia przed sklepem i pomocnicy gracza chodzący po swoim rewirze z ikonką zadania nad głową.
## Widok tylko CZYTA stan symulacji. Losowość – VRand.fx (nie wpływa na grę).
##
## Dla innych warstw: gather_at(pos, seconds) – wieś przychodzi popatrzeć (np. na rzadką kurę).
## world_pos: "krysia" (głowa Krysi), "helper:<imię>" (głowa pomocnika), "farmer:<farmId>".

const HELPER_COATS := ["#6a9a4a", "#5b88b5", "#d9a441", "#8a6bb0"]
const VILLAGER_COUNT := 7
## Z tej odległości kamery ludziki przestają rzucać cienie (jak smallShadows w gameView.js).
const SHADOW_DIST := 70.0
## Pudełko do klikania ludzika (w układzie modelu).
const PICK_BOX := AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 1.95, 0.8))
## Model ludzika – rejestrujemy go sami, gdyby rejestr modeli przerwał się na innym pliku.
const PEOPLE := preload("res://view/models/people.gd")


# ---------- wspólne: chód ludzika ----------

## Ludzik w ruchu (mieszkaniec, gospodarz, pomocnik) – wspólne pola.
class Walker:
	var model: Node3D
	var parts: Dictionary
	var pos := Vector3.ZERO
	var heading := 0.0
	var path: Array = [] # Vector3
	var phase := 0.0
	var speed := 1.2
	var basket := false


static func _nearest_index(path: PackedVector3Array, p: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in path.size():
		var r := path[i]
		var d := (r.x - p.x) * (r.x - p.x) + (r.z - p.z) * (r.z - p.z)
		if d < bd:
			bd = d
			best = i
	return best


## Wspólna animacja chodu (nogi, ręce, kołysanie, rozglądanie się na postoju).
static func _animate(w: Walker, dt: float, move_dt: float, moving: bool, t: float) -> void:
	var p := w.parts
	if p.is_empty():
		return
	w.phase += move_dt * (7.5 * w.speed if moving else 0.0)
	var s := sin(w.phase) * 0.5 if moving else 0.0
	var leg_l: Node3D = p.legL
	var leg_r: Node3D = p.legR
	var arm_l: Node3D = p.armL
	var arm_r: Node3D = p.armR
	var body: Node3D = p.body
	var head: Node3D = p.head
	leg_l.rotation.x = VRand.damp(leg_l.rotation.x, s, 15.0, dt)
	leg_r.rotation.x = VRand.damp(leg_r.rotation.x, -s, 15.0, dt)
	arm_l.rotation.x = VRand.damp(arm_l.rotation.x, -s * 0.8, 15.0, dt)
	arm_r.rotation.x = VRand.damp(arm_r.rotation.x, 0.15 if w.basket else s * 0.8, 15.0, dt)
	body.position.y = absf(cos(w.phase)) * 0.05 if moving else 0.0
	body.rotation.z = sin(w.phase) * 0.05 if moving else sin(t * 1.5 + w.phase) * 0.015
	head.rotation.y = 0.0 if moving else sin(t * 0.7 + w.phase) * 0.5


## Ruch po liście punktów. Zwraca true, gdy ludzik się porusza.
static func _step_along(w: Walker, move_dt: float, dt: float) -> bool:
	if w.path.is_empty() or move_dt <= 0.0:
		return false
	var t: Vector3 = w.path[0]
	var dx := t.x - w.pos.x
	var dz := t.z - w.pos.z
	var d := sqrt(dx * dx + dz * dz)
	var step := w.speed * move_dt
	if d <= step:
		w.pos = t
		w.path.pop_front()
		return not w.path.is_empty()
	w.pos.x += (dx / d) * step
	w.pos.z += (dz / d) * step
	w.pos.y = ViewLayout.height_at(w.pos.x, w.pos.z)
	w.heading = VRand.angle_damp(w.heading, atan2(dx, dz), 8.0, dt)
	return true


static func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, ViewLayout.height_at(x, z), z)


# ---------- mieszkaniec ----------

class Villager extends Walker:
	var home: Vector3
	var state := "home"
	var timer := 0.0
	var leave_at := 7.0
	var return_at := 20.0
	var side_offset := 0.0
	var at_market := false
	var gather_until := -1.0
	var gather_point := Vector3.ZERO


# ---------- gospodarz (bot) ----------

class Farmer extends Walker:
	var farm_id := ""
	var door: Vector3
	var route: Array = [] # drzwi → brama → droga → wejście na targ
	var stall: Vector3
	var state := "home"


# ---------- pomocnik gracza ----------

class HelperActor extends Walker:
	var helper_name := ""
	var icon: Label3D
	var icon_text := ""
	var timer := 0.0
	var spots_key := ""


var _road: PackedVector3Array
var _villagers: Array = []
var _farmers: Array = []
var _helpers := {} # imię → HelperActor
var _krysia: Node3D
var _krysia_parts: Dictionary = {}
var _market_entry := Vector3.ZERO
var _market_rect: Array = [0, 0, 1, 1]
var _farm_doors := {} # farmId → Vector3 (drzwi domu gospodarza)
var _farm_door_step := {} # farmId → Vector3 (1,5 m przed progiem)
var _house_doors: Array = [] # domy sąsiadów, kościół, sklep
var _time := 0.0
var _helper_t := 0.0
var _helper_list: Array = []
var _shadows := true
var _last_gather := -100.0

static var _emoji_font: Font


func reset(state: Dictionary) -> void:
	clear_children()
	_villagers.clear()
	_farmers.clear()
	_helpers.clear()
	_helper_list = []
	_helper_t = 0.0
	_shadows = true
	if not Models.has("villager"):
		PEOPLE.register_all()
	_compute_places(state)
	var road_all := ViewLayout.road_path(0)
	_road = PackedVector3Array()
	for p in road_all:
		if absf(p.x) < 52.0:
			_road.append(p)
	if _road.size() < 8:
		_road = road_all
	# mieszkańcy
	for i in VILLAGER_COUNT:
		var home: Vector3 = _house_doors[i % _house_doors.size()]
		home.y = ViewLayout.height_at(home.x, home.z)
		var v := Villager.new()
		v.model = Models.create("villager", {"seed": i})
		v.parts = v.model.get_meta("parts", {})
		v.home = home
		v.pos = home
		v.phase = VRand.fx.next() * 10.0
		v.speed = VRand.fx.range_f(1.0, 1.4)
		v.leave_at = VRand.fx.range_f(6.2, 8.5)
		v.return_at = VRand.fx.range_f(19.5, 21.5)
		v.side_offset = VRand.fx.range_f(0.5, 1.1) * (-1.0 if VRand.fx.next() < 0.5 else 1.0)
		v.model.visible = false
		add_child(v.model)
		view.add_pick(v.model, {"type": "villager", "seed": i}, PICK_BOX)
		_villagers.append(v)
	# gospodarze z koszykami (tylko boty – gracz „jest” kamerą)
	var farms: Array = state.get("farms", [])
	for farm in farms:
		if farm.get("ownerType") != "ai":
			continue
		var f := _make_farmer(state, farm)
		if f != null:
			_farmers.append(f)
	# pani Krysia przed sklepem
	_krysia = Models.create("villager", {"seed": 4, "woman": true, "coatColor": "#c9573f"})
	_krysia_parts = _krysia.get_meta("parts", {})
	var sd: Vector3 = _shop_door()
	_krysia.position = _ground(sd.x + 1.3, sd.z + 0.2)
	add_child(_krysia)
	view.add_pick(_krysia, {"type": "krysia"}, PICK_BOX)


## Drzwi domów, sklepu i kościoła oraz wejście na targ – liczone jak w src/view/world.js
## (te same modele: drzwi domu w (-w·0,12; d/2 + 0,9), kościoła w (0; 7,5)).
func _compute_places(state: Dictionary) -> void:
	_house_doors.clear()
	for h in ViewLayout.HOUSES:
		_house_doors.append(_door_of(h.x, h.z, h.rot, Vector3(-float(h.w) * 0.12, 0.0, float(h.d) / 2.0 + 0.9)))
	_house_doors.append(_door_of(ViewLayout.CHURCH.x, ViewLayout.CHURCH.z, ViewLayout.CHURCH.rot, Vector3(0.0, 0.0, 7.5)))
	_house_doors.append(_shop_door())
	_farm_doors.clear()
	_farm_door_step.clear()
	var plots := ViewLayout.plots()
	for farm in state.get("farms", []):
		var plot: Dictionary = plots.get(farm.get("plotId", ""), {})
		if plot.has("house"):
			var hs: Dictionary = plot.house
			_farm_doors[farm.id] = _door_of(float(hs.x), float(hs.z), float(hs.get("rot", 0.0)), Vector3(-0.6, 0.0, 3.0))
			_farm_door_step[farm.id] = _door_of(float(hs.x), float(hs.z), float(hs.get("rot", 0.0)), Vector3(-0.6, 0.0, 4.5))
		elif plot.has("gate"):
			_farm_doors[farm.id] = _ground(float(plot.gate.x), float(plot.gate.z))
	var mr: Array = ViewLayout.market().rect
	_market_rect = mr
	_market_entry = _ground((float(mr[0]) + float(mr[2])) / 2.0, float(mr[3]) + 0.5)


func _door_of(x: float, z: float, rot: float, local: Vector3) -> Vector3:
	var w := Basis(Vector3.UP, rot) * local + Vector3(x, 0.0, z)
	return _ground(w.x, w.z)


func _shop_door() -> Vector3:
	var s := ViewLayout.shop()
	return _door_of(float(s.x), float(s.z), 0.0, Vector3(-7.0 * 0.12, 0.0, 5.0 / 2.0 + 0.9))


func _make_farmer(state: Dictionary, farm: Dictionary) -> Farmer:
	var plot: Dictionary = ViewLayout.plots().get(farm.get("plotId", ""), {})
	if plot.is_empty() or not _farm_doors.has(farm.id):
		return null
	var door: Vector3 = _farm_doors[farm.id]
	var gate := _ground(float(plot.gate.x), float(plot.gate.z))
	# odnoga drogi spod bramy do drogi głównej (jak ROAD_BRANCHES w src/view/layout.js)
	var map: Dictionary = ViewLayout.map()
	var nav := {"map": map}
	var roads: Dictionary = map.roads
	var branch: Array = []
	var ids: Variant = NavRoads.road_path(nav, plot.gate.get("road"), roads.town)
	var main_ids: Variant = NavRoads.road_path(nav, roads.west, roads.town)
	if ids is Array and main_ids is Array:
		for id in ids:
			var n: Array = roads.nodes[id]
			branch.append(_ground(float(n[0]), float(n[1])))
			if (main_ids as Array).has(id):
				break
	var joint: Vector3 = branch.back() if not branch.is_empty() else gate
	var a := _nearest_index(_road, joint)
	var b := _nearest_index(_road, _market_entry)
	var along: Array = []
	var k := a
	while k != b:
		if k % 3 == 0:
			along.append(_road[k])
		k += 1 if a < b else -1
	var route: Array = [door, gate]
	route.append_array(branch)
	route.append_array(along)
	route.append(_market_entry)
	# stragan gospodarstwa: kolejność gospodarstw jak w world.js (x = targ + 2,2 + i·4,6)
	var idx: int = (state.farms as Array).find(farm)
	var sx: float = float(_market_rect[0]) + 2.2 + float(maxi(0, idx)) * 4.6
	var stall := _ground(sx, float(_market_rect[1]) + 2.0)
	stall.z -= 0.2
	var f := Farmer.new()
	f.farm_id = farm.id
	f.basket = true
	var coat: Variant = farm.get("color")
	f.model = Models.create("villager", {"seed": 1 if farm.plotId == "plot2" else 2, "woman": farm.plotId == "plot3", "basket": true, "coatColor": coat})
	f.parts = f.model.get_meta("parts", {})
	f.door = door
	f.route = route
	f.stall = stall
	f.pos = door
	f.phase = VRand.fx.next() * 10.0
	f.speed = 1.25
	f.model.visible = false
	add_child(f.model)
	view.add_pick(f.model, {"type": "farmer", "farmId": farm.id}, PICK_BOX)
	return f


## Wieś przychodzi popatrzeć (np. na rzadką kurę). pos – punkt na ziemi, seconds – jak długo stoją (sekundy realne).
func gather_at(pos: Vector3, seconds: float = 40.0) -> void:
	_last_gather = _time
	for v in _villagers:
		var vl: Villager = v
		if vl.state == "home":
			continue
		var idx := _nearest_index(_road, pos)
		var spot := _ground(pos.x + VRand.fx.range_f(-3.0, 3.0), pos.z + VRand.fx.range_f(-2.0, 0.0))
		vl.path = _road_path(vl, vl.pos, idx)
		vl.path.append(spot)
		vl.state = "toMarket"
		vl.at_market = true
		vl.gather_until = _time + seconds
		vl.gather_point = pos


func on_event(e: Dictionary, state: Dictionary) -> void:
	# rzadka albo legendarna kura gracza – wieś przychodzi popatrzeć (jak w gameView.js)
	if e.get("type") != "rareHatched" or _time - _last_gather < 1.0:
		return
	var rarity: String = str(e.get("rarity", ""))
	if rarity != "rare" and rarity != "legendary":
		return
	var coop_id: String = str(e.get("coopId", ""))
	var owner: Variant = e.get("farmId")
	if owner == null:
		for f in state.get("farms", []):
			for c in f.get("coops", []):
				if c.id == coop_id:
					owner = f.id
	if owner != view.player_id:
		return
	var pos: Variant = _coop_spot(state, coop_id)
	if pos == null:
		return
	gather_at(pos, 90.0 if rarity == "legendary" else 40.0)


func world_pos(what: String) -> Variant:
	if what == "krysia" and _krysia != null:
		return _krysia.position + Vector3(0, 2.1, 0)
	if what.begins_with("helper:"):
		var h: HelperActor = _helpers.get(what.substr(7))
		if h != null and h.model.visible:
			return h.pos + Vector3(0, 2.1, 0)
	if what.begins_with("farmer:"):
		for f in _farmers:
			if f.farm_id == what.substr(7) and f.model.visible:
				return f.pos + Vector3(0, 2.1, 0)
	return null


func _market_spot() -> Vector3:
	var r := _market_rect
	var x := VRand.fx.range_f(float(r[0]) + 1.0, float(r[2]) - 1.0)
	var z := VRand.fx.range_f(float(r[1]) + 4.5, float(r[3]) - 1.0)
	return _ground(x, z)


func update(ctx: Dictionary) -> void:
	var dt: float = ctx.dt
	_time += dt
	var state: Dictionary = ctx.state
	var hour: float = ctx.hour
	var move_dt := dt * minf(8.0, float(ctx.speed))
	var market_open := Market.is_market_open(state)
	var t: float = ctx.time
	for v in _villagers:
		_update_villager(v, dt, move_dt, hour, market_open, t)
	for f in _farmers:
		_update_farmer(f, dt, move_dt, hour, market_open, state, t)
	# pomocnicy: miejsca i ikonki liczone co ~0,5 s (nie co klatkę)
	_helper_t -= dt
	if _helper_t <= 0.0:
		_helper_t = 0.5
		var pf: Variant = _player_farm(state)
		_helper_list = helper_duties(state, data, pf) if pf != null else []
	_update_helpers(dt, move_dt, t)
	# Krysia kiwa się i czasem macha
	if _krysia != null and not _krysia_parts.is_empty():
		var p := _krysia_parts
		(p.body as Node3D).rotation.z = sin(_time * 1.2) * 0.03
		(p.head as Node3D).rotation.y = sin(_time * 0.6) * 0.5
		var wave := pow(maxf(0.0, sin(_time * 0.5)), 8.0)
		(p.armR as Node3D).rotation.z = -wave * 2.4
		(p.armR as Node3D).rotation.x = -wave * 0.3
		_krysia.visible = hour > 5.5 and hour < 21.0
	# z daleka cienie ludzików są niewidoczne – oszczędzamy kartę graficzną
	var want_shadows: bool = float(ctx.cam_distance) < SHADOW_DIST
	if want_shadows != _shadows:
		_shadows = want_shadows
		for c in get_children():
			_set_shadows(c, want_shadows)


func _set_shadows(n: Node, on: bool) -> void:
	if n is GeometryInstance3D and not (n is Label3D) and not (n is SpriteBase3D):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_set_shadows(c, on)


func _player_farm(state: Dictionary) -> Variant:
	for f in state.get("farms", []):
		if f.id == view.player_id:
			return f
	return null


func _place(w: Walker) -> void:
	w.model.position = w.pos
	w.model.rotation.y = w.heading


# ---------- mieszkańcy ----------

func _update_villager(v: Villager, dt: float, move_dt: float, hour: float, market_open: bool, t: float) -> void:
	var awake := hour >= v.leave_at and hour < v.return_at
	if v.state == "home":
		if awake:
			v.model.visible = true
			v.pos = v.home
			_wander(v, market_open)
		else:
			return
	if not awake and v.state != "goingHome":
		v.state = "goingHome"
		v.gather_until = -1.0
		v.path = _road_path(v, v.pos, _nearest_index(_road, v.home))
		v.path.append(v.home)
	var moving := false
	if v.state == "walk" or v.state == "goingHome" or v.state == "toMarket":
		moving = _step_along(v, move_dt, dt)
		if v.path.is_empty():
			if v.state == "goingHome":
				v.state = "home"
				v.model.visible = false
				return
			v.state = "pause"
			v.timer = VRand.fx.range_f(8.0, 20.0) if v.at_market else VRand.fx.range_f(1.5, 6.0)
			if v.at_market:
				v.heading = PI # twarzą do straganów
	elif v.state == "pause":
		if v.gather_until > _time:
			# zbiegowisko: stoją i patrzą na to, co się dzieje
			var d := v.gather_point - v.pos
			if d.length() > 0.1:
				v.heading = VRand.angle_damp(v.heading, atan2(d.x, d.z), 4.0, dt)
		else:
			v.timer -= move_dt
			if v.timer <= 0.0:
				_wander(v, market_open)
	_animate(v, dt, move_dt, moving, t)
	_place(v)


## Trasa mieszkańca po drodze (od najbliższego punktu do punktu to_idx), poboczem – każdy swoją stroną.
func _road_path(v: Villager, from: Vector3, to_idx: int) -> Array:
	var a := _nearest_index(_road, from)
	var pts: Array = []
	var dir := 1 if to_idx > a else -1
	var i := a
	while i != to_idx:
		if (dir > 0 and i > to_idx) or (dir < 0 and i < to_idx):
			break
		var p := _road[i]
		var n := _road[mini(_road.size() - 1, i + 1)]
		var m := _road[maxi(0, i - 1)]
		var tx := n.x - m.x
		var tz := n.z - m.z
		var l := sqrt(tx * tx + tz * tz)
		if l == 0.0:
			l = 1.0
		var x := p.x + (-tz / l) * v.side_offset
		var z := p.z + (tx / l) * v.side_offset
		pts.append(_ground(x, z))
		i += dir * 3
	pts.append(_road[to_idx])
	return pts


func _wander(v: Villager, market_open: bool) -> void:
	v.at_market = false
	v.gather_until = -1.0
	if market_open and VRand.fx.next() < 0.6:
		# dzień targowy: idziemy pooglądać stragany
		var idx := _nearest_index(_road, _market_entry)
		v.path = _road_path(v, v.pos, idx)
		v.path.append(_market_entry)
		v.path.append(_market_spot())
		v.state = "toMarket"
		v.at_market = true
		return
	var target := int(floor(VRand.fx.range_f(4.0, float(_road.size() - 4))))
	v.path = _road_path(v, v.pos, clampi(target, 0, _road.size() - 1))
	v.state = "walk"


# ---------- gospodarze ----------

func _update_farmer(f: Farmer, dt: float, move_dt: float, hour: float, market_open: bool, state: Dictionary, t: float) -> void:
	var farm: Variant = null
	for x in state.farms:
		if x.id == f.farm_id:
			farm = x
			break
	var want_market := market_open and farm != null and Goods.stall_total(farm) > 0.0
	if f.state == "home":
		if want_market:
			f.model.visible = true
			f.pos = f.door
			f.path = f.route.duplicate()
			f.path.append(f.stall)
			f.state = "toMarket"
		elif hour > 7.0 and hour < 18.0 and not f.model.visible and VRand.fx.next() < dt * 0.02:
			# krótki spacer po podwórku
			f.model.visible = true
			f.pos = f.door
			var a: Vector3 = f.route[1] if f.route.size() > 1 else f.door
			f.path = [a.lerp(f.door, 0.5), f.door]
			f.state = "stroll"
	if f.state == "atMarket" and not want_market:
		f.path = f.route.duplicate()
		f.path.reverse()
		f.state = "goingHome"
	var moving := _step_along(f, move_dt, dt)
	if f.path.is_empty():
		if f.state == "toMarket":
			f.state = "atMarket"
			f.heading = 0.0
		elif f.state == "goingHome" or f.state == "stroll":
			f.state = "home"
			f.model.visible = false
	if not f.model.visible:
		return
	_animate(f, dt, move_dt, moving, t)
	_place(f)


# ---------- pomocnicy ----------

## Pomocnicy gracza (etap 5.1): chodzą po swoim rewirze; gdy właśnie coś zrobili (h.doing), idą tam,
## a nad głową mają ikonkę zadania (🥚 jajka, 💧 woda, 🧹 sprzątanie…). Tylko czyta stan symulacji.
## Wynik: [{name, absentToday, working, icon, spots: [Vector3]}].
func helper_duties(state: Dictionary, d: Dictionary, farm: Dictionary) -> Array:
	var task_defs: Dictionary = d.balance.helper.get("taskDefs", {})
	var out: Array = []
	for h in farm.get("helpers", []):
		var now: Dictionary = Helpers.helper_now(state, d, farm, h)
		var list: Array = now.get("list", [])
		var last: Variant = list.back() if not list.is_empty() else null
		var focus: Array = _spots_of(state, farm, str(last.get("placeId", ""))) if last != null else []
		var spots: Array = focus
		if spots.is_empty():
			for place_id in now.get("rewir", []):
				spots.append_array(_spots_of(state, farm, str(place_id)))
		var icon: Variant = null
		if last != null:
			var def: Variant = task_defs.get(str(last.get("task", "")))
			if def is Dictionary:
				icon = def.get("icon")
		out.append({
			"name": str(h.get("name", "")),
			"absentToday": bool(h.get("absentToday", false)),
			"working": bool(now.working) and not (now.get("tasks", []) as Array).is_empty() and not (now.get("rewir", []) as Array).is_empty(),
			"icon": icon,
			"spots": spots,
		})
	return out


## Miejsca pracy w rewirze: zagony/grządki, ule, rampa kurnika, drzwi budynku.
## Pozycje bierze z warstw kurników i gospodarstwa; bez nich – ze stanu (środek obiektu).
func _spots_of(state: Dictionary, farm: Dictionary, place_id: String) -> Array:
	var out: Array = []
	if place_id == "garden" or place_id == "field":
		var want_garden := place_id == "garden"
		for b in farm.get("beds", []):
			if bool(b.get("garden", false)) != want_garden:
				continue
			var p: Variant = _layer_pos("farm", str(b.id))
			if p != null:
				var v: Vector3 = p
				out.append(_ground(v.x, v.z))
			elif b.has("x"):
				out.append(_ground(float(b.x), float(b.z)))
			if out.size() >= 8:
				break
		return out
	if place_id == "apiary":
		for b in farm.get("buildings", []):
			if b.get("type") == "hive" or b.get("type") == "beePavilion":
				var p: Variant = _building_door(state, b)
				if p != null:
					out.append(p)
		return out
	var ramp: Variant = _coop_spot(state, place_id)
	if ramp != null:
		return [ramp]
	for b in farm.get("buildings", []):
		if b.id == place_id:
			var p: Variant = _building_door(state, b)
			if p != null:
				out.append(p)
	return out


func _layer_pos(layer_name: String, what: String) -> Variant:
	var l: ViewLayer = view.layer(layer_name)
	if l == null:
		return null
	var p: Variant = l.world_pos(what)
	return p if p is Vector3 else null


## Dół rampy kurnika (miejsce przy wejściu) – z warstwy kurników albo z położenia kurnika w stanie.
func _coop_spot(state: Dictionary, coop_id: String) -> Variant:
	if coop_id == "":
		return null
	var p: Variant = _layer_pos("coops", "ramp:" + coop_id)
	if p != null:
		var v: Vector3 = p
		return _ground(v.x, v.z)
	for farm in state.get("farms", []):
		for c in farm.get("coops", []):
			if c.id != coop_id:
				continue
			# przód kurnika (lokalne +Z) obrócony jak model; rampa przy lewym brzegu
			var lv: Array = data.buildings.coop.levels
			var fp: Array = lv[clampi(int(c.get("level", 1)) - 1, 0, lv.size() - 1)].get("footprint", [-2, -2, 2, 2])
			var r := Land.rotate_point(float(fp[0]) + 0.8, float(fp[3]) + 0.4, c.get("rot", 0.0))
			return _ground(float(c.x) + float(r[0]), float(c.z) + float(r[1]))
	p = _layer_pos("coops", coop_id)
	if p != null:
		var v: Vector3 = p
		return _ground(v.x, v.z)
	return null


## Drzwi budynku: z warstwy gospodarstwa ("door:<id>") albo przód budynku policzony ze stanu.
func _building_door(_state: Dictionary, b: Dictionary) -> Variant:
	# jak this.farm.buildings.get(id)?.door w JS – drzwi z warstwy gospodarstwa
	var fl: ViewLayer = view.layer("farm")
	if fl != null and "buildings" in fl:
		var refs: Variant = fl.get("buildings")
		if refs is Dictionary and (refs as Dictionary).has(b.id):
			var ref: Variant = refs[b.id]
			if ref is Dictionary and ref.get("door") is Vector3:
				var dv: Vector3 = ref.door
				return _ground(dv.x, dv.z)
	if not b.has("x"):
		return null
	var front := 2.0
	var def: Variant = data.buildings.get(b.get("type", ""))
	if def is Dictionary and def.has("levels"):
		var lv: Array = def.levels
		if not lv.is_empty():
			var fp: Variant = lv[clampi(int(b.get("level", 1)) - 1, 0, lv.size() - 1)].get("footprint")
			if fp is Array:
				front = float(fp[3]) + 0.4
	var r := Land.rotate_point(0.0, front, b.get("rot", 0.0))
	return _ground(float(b.x) + float(r[0]), float(b.z) + float(r[1]))


func _update_helpers(dt: float, move_dt: float, t: float) -> void:
	var names := {}
	for h in _helper_list:
		names[h.name] = true
	for n in _helpers.keys():
		if not names.has(n):
			var a: HelperActor = _helpers[n]
			a.model.queue_free()
			_helpers.erase(n)
	var door: Variant = _farm_doors.get(view.player_id)
	var i := 0
	for h in _helper_list:
		if not _helpers.has(h.name):
			_helpers[h.name] = _make_helper(h.name, i)
		_update_helper(_helpers[h.name], h, door, dt, move_dt, t)
		i += 1


func _make_helper(helper_name: String, index: int) -> HelperActor:
	var a := HelperActor.new()
	a.helper_name = helper_name
	a.model = Models.create("villager", {"seed": 3 + index * 5, "woman": helper_name.ends_with("a"), "coatColor": HELPER_COATS[index % HELPER_COATS.size()]})
	a.parts = a.model.get_meta("parts", {})
	a.speed = 1.2
	a.icon = _make_icon()
	a.icon.position = Vector3(0, 2.5, 0)
	a.icon.visible = false
	a.model.add_child(a.icon)
	a.model.visible = false
	add_child(a.model)
	if not _shadows:
		_set_shadows(a.model, false)
	view.add_pick(a.model, {"type": "helper", "name": helper_name}, PICK_BOX)
	return a


## Droga pieszo (lepiej niż w JS, gdzie pomocnik szedł na przełaj przez budynki): ten sam planista co zwierzęta
## (omija budynki i zagony, wychodzi bramą, idzie drogą). Bez trasy – prosto do celu.
func _walk_route(from: Vector3, goal: Vector3) -> Array:
	var st: Variant = Game.sim.state if Game.sim != null else null
	if st == null:
		return [goal]
	var r: Variant = NavRoutes.plan_route(st, data, {"x": from.x, "z": from.z}, {"x": goal.x, "z": goal.z}, {"mode": "animal"})
	if not (r is Dictionary) or bool(r.get("blocked", false)):
		return [goal]
	var out: Array = []
	var pts: Array = r.get("pts", [])
	for i in range(1, pts.size()):
		out.append(_ground(float(pts[i].x), float(pts[i].z)))
	if out.is_empty() or (out.back() as Vector3).distance_to(goal) > 0.3:
		out.append(goal)
	return out


## Ikonka zadania nad głową: emoji na „bąbelku” (billboard, zawsze na wierzchu – jak makeIconSprite w JS).
func _make_icon() -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = 0.0075
	l.font_size = 96
	l.outline_size = 0
	l.modulate = Color.WHITE
	l.shaded = false
	l.render_priority = 9
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var f := _icon_font()
	if f != null:
		l.font = f
	# kremowy „bąbelek” pod emoji (kolorowe emoji nie mają obrysu)
	var bubble := Sprite3D.new()
	bubble.texture = _bubble_texture()
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.no_depth_test = true
	bubble.shaded = false
	bubble.pixel_size = 0.9 / 96.0
	bubble.render_priority = 8
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bubble.position = Vector3(0, 0.0, -0.01)
	l.add_child(bubble)
	return l


static var _bubble_tex: Texture2D


## Okrągły bąbelek z miękkim brzegiem i cieniutką obwódką (rysowany raz, wspólny dla wszystkich ikon).
static func _bubble_texture() -> Texture2D:
	if _bubble_tex == null:
		var n := 96
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		var fill := Color("#fff8ea")
		var rim := Color("#c99a6a")
		var c := (n - 1) / 2.0
		for y in n:
			for x in n:
				var d := Vector2(x - c, y - c).length()
				var r := n / 2.0 - 2.0
				var col := fill
				if d > r - 3.0:
					col = rim
				col.a = clampf(r + 0.5 - d, 0.0, 1.0) * 0.96
				img.set_pixel(x, y, col)
		_bubble_tex = ImageTexture.create_from_image(img)
	return _bubble_tex


## Czcionka z kolorowymi emoji (systemowa: Noto Color Emoji / Apple / Segoe; w przeglądarce – z plików gry).
static func _icon_font() -> Font:
	if _emoji_font == null and OS.has_feature("web"):
		_emoji_font = UITheme.font("bold")
	if _emoji_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Noto Color Emoji", "Apple Color Emoji", "Segoe UI Emoji", "Twemoji", "EmojiOne Color"])
		sf.multichannel_signed_distance_field = false
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_emoji_font = sf
	return _emoji_font


func _update_helper(a: HelperActor, h: Dictionary, door: Variant, dt: float, move_dt: float, t: float) -> void:
	var working: bool = door != null and not h.absentToday and h.working
	if not working:
		a.model.visible = false
		return
	if not a.model.visible:
		a.model.visible = true
		a.pos = door
		a.path = []
	var icon: String = str(h.icon) if h.icon != null else ""
	if icon != a.icon_text:
		a.icon_text = icon
		a.icon.text = icon
		a.icon.visible = icon != ""
	# ikonka lekko podskakuje (żeby było widać, że pracuje)
	a.icon.position.y = 2.45 + sin(t * 3.0 + a.phase) * 0.06
	var spots: Array = h.spots
	# nowe miejsce pracy → idzie od razu, nie czeka na koniec krzątania
	var parts := PackedStringArray()
	for p in spots:
		parts.append("%.1f,%.1f" % [p.x, p.z])
	var key := "|".join(parts)
	if key != a.spots_key:
		a.spots_key = key
		a.timer = 0.0
		a.path = []
	a.timer -= move_dt
	if a.path.is_empty() and a.timer <= 0.0 and not spots.is_empty():
		var s: Vector3 = spots[int(floor(VRand.fx.next() * spots.size())) % spots.size()]
		var goal := _ground(s.x + VRand.fx.range_f(-1.0, 1.0), s.z + VRand.fx.range_f(0.5, 1.5))
		var step_out: Variant = _farm_door_step.get(view.player_id)
		if step_out != null and door != null and a.pos.distance_to(door) < 0.6:
			# najpierw krok przed próg (żeby nie ściąć narożnika domu), potem do celu
			a.path = [step_out]
			a.path.append_array(_walk_route(step_out, goal))
		else:
			a.path = _walk_route(a.pos, goal)
		a.timer = VRand.fx.range_f(3.0, 8.0)
	var moving := _step_along(a, move_dt, dt)
	_animate(a, dt, move_dt, moving, t)
	if not moving and a.path.is_empty() and a.parts.has("armR"):
		(a.parts.armR as Node3D).rotation.x = sin(t * 8.0) * 0.6 # praca widłami
	_place(a)
