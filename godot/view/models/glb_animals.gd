extends RefCounted
## Zwierzęta z plików .glb (na razie krowa) – odpowiednik src/view/models/glbAnimals.js + src/view/assets/models.js.
## Plik wczytujemy RAZ w czasie gry (GLTFDocument – bez kroku importu w edytorze), potem tylko klonujemy (PackedScene).
## Wpis w data/models.json: plik (względem res://assets/), skala, klipy, prędkość chodu, materiały ras.
## Brak pliku albo błąd = ostrzeżenie i model z brył (make_cow z farm.gd) – gra się nie wywraca.
##
## Model krowy z pliku: opakowanie (Node3D) – widok ustawia jego pozycję i obrót, a animacje ruszają kośćmi w środku.
## meta "anim" – animator (farm_parts/glb_animator.gd: set_state(stan, prędkość), update(dt)), meta "glb" = true.
## Eksport: plik .glb ma importer „keep” (krowa.glb.import), więc trafia do gry bez zmian.

const Animator := preload("res://view/farm_parts/glb_animator.gd")
const FarmModels := preload("res://view/models/farm.gd")

static var _defs: Variant = null
static var _scenes := {} # nazwa → PackedScene | null (nie udało się)
static var _breed_mats := {} # "model|rasa|materiał" → Material


static func register_all() -> void:
	# krowa: z pliku krowa.glb (ze szkieletem i animacjami), a gdy go brak – z brył
	Models.register("cow", func(o: Dictionary) -> Node3D:
		var m: Variant = make_glb_cow(o)
		return m if m != null else FarmModels.make_cow(o))


static func defs() -> Dictionary:
	if _defs == null:
		_defs = {}
		var f := FileAccess.open("res://data/models.json", FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_defs = parsed
	return _defs


static func model_def(model_name: String) -> Dictionary:
	var d: Variant = defs().get(model_name)
	return d if d is Dictionary else {}


## Czy model z pliku jest gotowy (wczytany bez błędu).
static func has_loaded(model_name: String) -> bool:
	return _scene(model_name) != null


## Scena modelu (wczytana raz). null – brak pliku albo błąd.
static func _scene(model_name: String) -> PackedScene:
	if _scenes.has(model_name):
		return _scenes[model_name]
	_scenes[model_name] = null
	var def := model_def(model_name)
	if not def.has("file"):
		return null
	var path := "res://assets/" + str(def.file)
	var root: Node = null
	if FileAccess.file_exists(path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(path, st) == OK:
			root = doc.generate_scene(st)
	elif ResourceLoader.exists(path):
		# plik zaimportowany przez edytor (gdyby ktoś zmienił importer) – też działa
		var ps: Variant = load(path)
		if ps is PackedScene:
			root = (ps as PackedScene).instantiate()
	if root == null:
		push_warning("[modele] Nie udało się wczytać %s – używam modelu zastępczego z brył." % path)
		return null
	_prepare(root, def, path)
	var packed := PackedScene.new()
	_own(root, root)
	if packed.pack(root) != OK:
		root.free()
		return null
	root.free()
	_scenes[model_name] = packed
	return packed


## Materiały z pliku → materiał „zabawki” (toy.gdshader, jak reszta sceny: tak samo ciemnieje w nocy),
## animacje w pętli, cienie. Brakujące klipy – ostrzeżenie (ta czynność będzie bez animacji).
static func _prepare(root: Node, def: Dictionary, path: String) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for s in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			mi.mesh.surface_set_material(s, _scene_material(src))
	for n in root.find_children("*", "AnimationPlayer", true, false):
		var ap: AnimationPlayer = n
		for a in ap.get_animation_list():
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		for clip in (def.get("clips", {}) as Dictionary).values():
			if not ap.has_animation(str(clip)):
				push_warning("[modele] %s: brak klipu animacji „%s” – ta czynność będzie bez animacji." % [path, clip])


static func _scene_material(src: Material) -> Material:
	var col := Color.WHITE
	var nm := ""
	if src != null:
		nm = src.resource_name
		if src is BaseMaterial3D:
			col = (src as BaseMaterial3D).albedo_color
	var m := Mat.plain(col, {"roughness": 0.75})
	var out := m.duplicate() as Material
	out.resource_name = nm
	return out


static func _own(node: Node, owner_node: Node) -> void:
	for c in node.get_children():
		c.owner = owner_node
		_own(c, owner_node)


## Kolory rasy: biel z pliku → kolor ciała rasy, czerń → kolor łat albo przyciemnione ciało (jak w JS).
static func _breed_colors(breed: String) -> Variant:
	var breeds: Dictionary = SimData.game_data().livestock.breeds
	var b: Variant = breeds.get(breed)
	if not (b is Dictionary) or not b.has("colors"):
		return null
	var look: Dictionary = b.colors
	var body := Color(str(look.body))
	var spots: Variant = Color(str(look.spots)) if look.get("spots") != null else null
	if spots == null or (spots as Color).get_luminance() > 0.4:
		spots = body * 0.3
		spots.a = 1.0
	return {"body": body, "spots": spots}


static func _apply_breed(object: Node, model_name: String, def: Dictionary, breed: String) -> void:
	if breed == "" or (def.get("keepColorsFor", []) as Array).has(breed):
		return
	var colors: Variant = _breed_colors(breed)
	if colors == null:
		return
	var mats: Dictionary = def.get("materials", {})
	var roles := {}
	if mats.has("body"):
		roles[str(mats.body)] = colors.body
	if mats.has("spots"):
		roles[str(mats.spots)] = colors.spots
	for n in object.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		for s in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			if src == null or not roles.has(src.resource_name):
				continue
			var key := "%s|%s|%s" % [model_name, breed, src.resource_name]
			if not _breed_mats.has(key):
				var m := Mat.plain(roles[src.resource_name], {"roughness": 0.75})
				_breed_mats[key] = m
			mi.set_surface_override_material(s, _breed_mats[key])


## Krowa z pliku krowa.glb (cielę – mniejsza, byk – większy). null = brak pliku.
static func make_glb_cow(o: Dictionary = {}) -> Variant:
	var ps := _scene("cow")
	if ps == null:
		return null
	var def := model_def("cow")
	var inst: Node3D = ps.instantiate()
	var calf: bool = o.get("calf", false)
	var bull: bool = o.get("bull", false)
	var scale: float = float(def.get("scale", 1.0)) * (float(def.get("calfScale", 0.6)) if calf else (float(def.get("bullScale", 1.12)) if bull else 1.0))
	inst.scale = Vector3.ONE * scale
	_apply_breed(inst, "cow", def, str(o.get("breed", "holstein")))
	var root := Node3D.new()
	root.rotation_order = EULER_ORDER_XYZ
	root.add_child(inst)
	var ap: AnimationPlayer = null
	var found := inst.find_children("*", "AnimationPlayer", true, false)
	if not found.is_empty():
		ap = found[0]
	root.set_meta("anim", Animator.new(ap, def, scale))
	root.set_meta("glb", true)
	root.set_meta("scale", scale)
	return root
