extends PanelContainer
## Tryb budowy (main.js → enterBuildMode / exitBuildMode / placeCoop / placeBuilding + dragHook z bindTouch):
## przezroczysty podgląd budynku (duch z warstwy kurników: zielony = można stawiać, czerwony = nie) chodzi za myszą,
## na dotyku stoi tam, gdzie stuknął palec (i da się go przeciągnąć palcem). Klik – postaw, R – obróć, Esc – anuluj.
## Na dole ekranu pasek podpowiedzi z przyciskami ↻ Obróć / ✔ Postaw / ✖ Anuluj (.place-hint).
##
## Użycie (z okien):
##   const BuildMode := preload("res://ui/panels/p2_build_mode.gd")
##   BuildMode.enter(ui, "coop")            # nowy kurnik z podglądem
##   BuildMode.place_building(ui, "hive")   # budynek z menu (podgląd, a gdy go nie ma – samo stawia w wolnym miejscu)
##   BuildMode.exit(ui)                     # koniec trybu (bez komunikatu)
##   BuildMode.enter_move(ui, id)           # przestawianie tego, co już stoi
## Węzeł żyje jako dziecko UIRoot („BuildMode”); flaga ui.build_mode wstrzymuje kolejkę okien i chowa ikony uwagi.

const ObjectTools := preload("res://ui/object_tools.gd")
const NODE_NAME := "BuildMode"
## Jak daleko (m) od ducha można złapać go palcem.
const GRAB_RADIUS := 7.0

var ui: Node
var kind := "coop"
var rot := 0
## Przestawiany obiekt (stan gry) albo null, gdy to budowa nowego.
var moving: Variant = null
## Dotyk: punkt na ziemi, gdzie stoi podgląd (null = środek ekranu).
var touch_point: Variant = null
## Wynik ostatniego sprawdzenia miejsca: {pos: {x, z} | null, plotId, valid, reason}.
var ghost: Dictionary = {}

var _text: RichTextLabel
var _reason: Label
var _place_btn: Button
var _style: StyleBoxFlat
var _last_mouse: Variant = null
var _valid_shown: Variant = null


# ---------- wejście / wyjście (statyczne – wołane z okien) ----------

static func active(root: Node) -> Node:
	return root.get_node_or_null(NODE_NAME) if root != null else null


## Nowy budynek z podglądem (kind: "coop" albo typ z buildings.json).
## moved – obiekt, który przestawiamy (null = budowa nowego).
static func enter(root: Node, building_kind: String = "coop", moved: Variant = null) -> Node:
	exit(root)
	var bm: PanelContainer = load("res://ui/panels/p2_build_mode.gd").new()
	bm.moving = moved
	if moved != null:
		bm.rot = int(moved.get("rot", 0.0))
		bm.touch_point = Vector3(float(moved.x), 0.0, float(moved.z))
	bm.ui = root
	bm.kind = building_kind
	bm.name = NODE_NAME
	root.windows.close(true)
	root.build_mode = true
	root.add_child(bm)
	if moved != null:
		if root.view != null and root.view.has_method("focus_on"):
			root.view.call("focus_on", Vector3(float(moved.x), 0.0, float(moved.z)), 40.0)
	elif root.has_method("focus_home"):
		root.focus_home()
	return bm


## Przestawianie tego, co już stoi (kurnik, budynek, grządka, zagon, drzewo) – ten sam podgląd, za darmo.
static func enter_move(root: Node, object_id: String) -> Node:
	var found: Variant = ObjectTools.find(object_id)
	if found == null:
		return null
	if J.truthy(found.obj.get("cover")): # grządka w szklarni – przestawia się całą szklarnię
		return enter_move(root, str(found.obj.cover))
	var bm := enter(root, found.kind, found.obj)
	return bm


static func exit(root: Node) -> void:
	var bm := active(root)
	if bm != null:
		bm.call("_finish")


## Budowa z menu (main.js → placeBuilding): budynek z podglądem stawia się jak kurnik; gdy podglądu nie da się pokazać
## (brak modelu 3D albo widoku) – budynek staje sam w pierwszym wolnym miejscu na działce.
static func place_building(root: Node, building_kind: String) -> void:
	var d: Dictionary = Game.data
	var levels: Array = d.buildings.get(building_kind, {}).get("levels", [])
	var has_view: bool = root.view != null and root.view.has_method("layer") and root.view.call("layer", "coops") != null
	if has_view and not levels.is_empty() and (levels[0] as Dictionary).has("footprint") and Models.has(building_kind):
		enter(root, building_kind)
		return
	var farm: Dictionary = Game.sim.player()
	var spot: Variant = Land.find_free_spot(Game.sim.state, d, farm, 1.0, building_kind)
	if spot == null:
		root.toast("⚠️ " + UITexts.error_text("noSpace"), "error", 3000)
		return
	var r: Dictionary = root.dispatch({"type": "build", "kind": building_kind, "plotId": spot.plotId, "x": spot.x, "z": spot.z, "rot": J.nz(spot.get("rot"), 0.0)})
	if r.get("ok", false):
		root.windows.close(true)
		root.toast("🏗️ %s stoi!" % d.buildings[building_kind].name, "good")
		if root.view != null and root.view.has_method("sync_all"):
			root.view.call("sync_all")


# ---------- węzeł ----------

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_style = UITheme.box(UITheme.PAPER, 12, 2, UITheme.WOOD, Vector4(14, 8, 14, 10))
	_style.shadow_color = UITheme.SHADOW
	_style.shadow_size = 8
	_style.shadow_offset = Vector2(0, 3)
	add_theme_stylebox_override("panel", _style)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	_text = UIKit.rich("")
	_text.custom_minimum_size.x = 300
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_text)
	_reason = UIKit.label("", "NoteWarn")
	_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_reason)
	var row := UIKit.buttons(v, true)
	if kind not in ["bed", "gardenBed", "tree"]:
		row.add_child(UIKit.button("↻ Obróć", rotate_ghost, "small", "Obróć budynek (R)"))
	_place_btn = UIKit.button("✔ Postaw", place, "primary small")
	row.add_child(_place_btn)
	row.add_child(UIKit.button("✖ Anuluj", cancel, "small", "Anuluj (Esc)"))
	_update_text()
	# klik w świat: stawia (mysz) albo przenosi podgląd (dotyk) – zwykłe okna obiektów są wtedy wyłączone (UIRoot.on_world_click)
	var view: Node = ui.view
	if view != null:
		view.connect("picked", _on_world_click)
		view.connect("ground_clicked", _on_ground_click)
		var cam: Variant = view.get("camera")
		if cam != null:
			cam.set("drag_hook", {"start": _drag_start, "move": _drag_move, "end": func() -> void: pass})
	Game.game_loaded.connect(_finish)
	Game.sim_event.connect(_on_sim_event)
	_layout.call_deferred()
	get_viewport().size_changed.connect(_layout)
	# wejście: wysunięcie z dołu
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.2)


func _touch() -> bool:
	if ui.touch:
		return true
	var view: Node = ui.view
	return view != null and view.has_method("is_touch") and view.call("is_touch")


func _update_text() -> void:
	var nm := "kurnik" if kind == "coop" else str(Game.data.buildings.get(kind, {}).get("name", kind)).to_lower()
	if moving != null:
		nm = "przestaw: " + str(ObjectTools.label_of(ObjectTools.find(moving.id))[1]).to_lower()
	if _touch():
		_text.text = "📐 %s: stuknij miejsce albo przeciągnij budynek palcem, aż będzie zielony, i stuknij [b]Postaw[/b]" % (nm.left(1).to_upper() + nm.substr(1))
	else:
		_text.text = "📐 %s – wybierz miejsce na swojej działce: [b]klik[/b] – postaw, [b]R[/b] – obróć, [b]Esc[/b] – anuluj" % (nm.left(1).to_upper() + nm.substr(1))
	_place_btn.visible = _touch()


func _layout() -> void:
	var vp: Vector2 = ui.get_viewport_rect().size if ui != null else get_viewport_rect().size
	var w := minf(vp.x - 32.0, 560.0)
	_text.custom_minimum_size.x = maxf(200.0, w - 40.0)
	size = Vector2(w, 0)
	reset_size()
	var bottom_pad := 16.0
	if ui.touch:
		bottom_pad = 70.0 # przyciski kamery w lewym dolnym rogu
	position = Vector2((vp.x - size.x) / 2.0, vp.y - size.y - bottom_pad)


func _process(_dt: float) -> void:
	if Game.sim == null or ui == null:
		_finish()
		return
	var view: Node = ui.view
	var layer: Variant = view.call("layer", "coops") if view != null and view.has_method("layer") else null
	if layer == null:
		return
	var point: Variant = null
	if _touch():
		if touch_point == null:
			var cam: Variant = view.get("camera")
			if cam != null:
				var t: Vector3 = cam.get("target")
				touch_point = Vector3(t.x, 0.0, t.z)
		point = touch_point
	else:
		var mp: Vector2 = view.get_viewport().get_mouse_position()
		# kursor nad paskiem podpowiedzi albo nad oknem – podgląd zostaje, gdzie był
		if get_global_rect().has_point(ui.get_global_mouse_position()):
			point = _last_mouse
		else:
			point = view.call("ground_under", mp)
			_last_mouse = point
	ghost = layer.call("update_ghost", point, rot, kind, moving)
	var valid: bool = ghost.get("valid", false)
	if _valid_shown == null or _valid_shown != valid:
		_valid_shown = valid
		_style.border_color = UITheme.GREEN if valid else UITheme.RED
		_place_btn.disabled = not valid
	var reason := ""
	if not valid and ghost.get("pos") != null:
		reason = "⚠️ " + str(UITexts.ERRORS.get(str(ghost.get("reason", "")), "Tu nie można budować."))
	if _reason.text != reason:
		_reason.text = reason
		_reason.visible = reason != ""
		_layout.call_deferred()
	if _place_btn.visible != _touch():
		_update_text()
		_layout.call_deferred()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_R:
		rotate_ghost()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_ESCAPE:
		cancel()
		get_viewport().set_input_as_handled()


func rotate_ghost() -> void:
	rot = (rot + 1) % 4


func cancel() -> void:
	_finish()
	ui.toast("Zostaje tam, gdzie było." if moving != null else "Budowa anulowana.", "info")


## Postaw budynek tam, gdzie stoi podgląd (placeCoop w JS).
func place() -> void:
	if ghost.get("pos") == null:
		return
	if not ghost.get("valid", false):
		ui.toast("⚠️ " + str(UITexts.ERRORS.get(str(ghost.get("reason", "")), "Tu nie można budować.")), "error", 2000)
		return
	var pos: Dictionary = ghost.pos
	if moving != null:
		var nm: String = ObjectTools.label_of(ObjectTools.find(moving.id))[1]
		if ui.dispatch({"type": "moveObject", "id": moving.id, "plotId": ghost.plotId, "x": pos.x, "z": pos.z, "rot": float(rot)}).get("ok", false):
			_finish()
			ui.toast("📍 %s – już w nowym miejscu!" % nm, "good")
		return
	if kind != "coop":
		var r: Dictionary = ui.dispatch({"type": "build", "kind": kind, "plotId": ghost.plotId, "x": pos.x, "z": pos.z, "rot": float(rot)})
		if r.get("ok", false):
			var nm: String = Game.data.buildings[kind].name
			_finish()
			ui.toast("🏗️ %s stoi!" % nm, "good")
			if ui.view != null and ui.view.has_method("sync_all"):
				ui.view.call("sync_all")
		return
	# kurnik: tryb kończy zdarzenie coopBuilt (komunikat daje GameEvents)
	ui.dispatch({"type": "buildCoop", "plotId": ghost.plotId, "x": pos.x, "z": pos.z, "rot": float(rot)})


func _on_world_click(_info: Dictionary, screen_pos: Vector2) -> void:
	_on_click(screen_pos)


func _on_ground_click(_pos: Vector3, screen_pos: Vector2) -> void:
	_on_click(screen_pos)


func _on_click(screen_pos: Vector2) -> void:
	if is_queued_for_deletion():
		return
	if _touch():
		# tablet: podgląd staje tam, gdzie stuknął palec (potem można go przeciągnąć albo stuknąć „Postaw”)
		var p: Variant = ui.view.call("ground_under", screen_pos)
		if p != null:
			touch_point = p
		return
	place()


func _drag_start(screen_pos: Vector2) -> bool:
	var gp: Variant = ghost.get("pos")
	if gp == null:
		return false
	var p: Variant = ui.view.call("ground_under", screen_pos)
	if p == null:
		return false
	var v: Vector3 = p
	if Vector2(v.x - float(gp.x), v.z - float(gp.z)).length() > GRAB_RADIUS:
		return false
	touch_point = v
	return true


func _drag_move(screen_pos: Vector2) -> void:
	var p: Variant = ui.view.call("ground_under", screen_pos)
	if p != null:
		touch_point = p


func _on_sim_event(e: Dictionary) -> void:
	if e.get("type") == "coopBuilt" and Game.sim != null and e.get("farmId") == Game.sim.player_id():
		_finish()


## Sprząta: duch, przeciąganie palcem, flaga trybu budowy, pasek.
func _finish() -> void:
	if is_queued_for_deletion():
		return
	if ui != null:
		ui.build_mode = false
		var view: Node = ui.view
		if view != null:
			var layer: Variant = view.call("layer", "coops") if view.has_method("layer") else null
			if layer != null:
				layer.call("hide_ghost")
			var cam: Variant = view.get("camera")
			if cam != null:
				cam.set("drag_hook", {})
			if view.is_connected("picked", _on_world_click):
				view.disconnect("picked", _on_world_click)
			if view.is_connected("ground_clicked", _on_ground_click):
				view.disconnect("ground_clicked", _on_ground_click)
	if Game.game_loaded.is_connected(_finish):
		Game.game_loaded.disconnect(_finish)
	if Game.sim_event.is_connected(_on_sim_event):
		Game.sim_event.disconnect(_on_sim_event)
	set_process(false)
	name = NODE_NAME + "_old"
	queue_free()
