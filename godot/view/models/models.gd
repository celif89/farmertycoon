class_name Models
extends RefCounted
## Rejestr (fabryka) modeli 3D – odpowiednik src/view/models/registry.js.
## Cały widok tworzy modele WYŁĄCZNIE przez Models.create("nazwa", opcje).
## Podmiana modelu z brył na plik .glb = Models.register("hen", func(o): return ...) w jednym miejscu.
##
## Fabryki rejestrują pliki z godot/view/models/*.gd w swojej funkcji static func register_all()
## (lista w Models.ensure()).

static var _factories := {}
static var _ready := false

## Pliki z modelami (każdy ma static func register_all()). Nowy plik modeli = dopisz tutaj.
const MODEL_SCRIPTS := [
	"res://view/models/nature.gd",
	"res://view/models/buildings.gd",
	"res://view/models/coop.gd",
	"res://view/models/people.gd",
	"res://view/models/creatures.gd",
	"res://view/models/farm.gd",
	"res://view/models/plants.gd",
	"res://view/models/stage5.gd",
	"res://view/models/workshops.gd",
	"res://view/models/agromax.gd",
	"res://view/models/monument.gd",
	"res://view/models/transport.gd",
	"res://view/models/glb_animals.gd",
]


static func register(model_name: String, factory: Callable) -> void:
	_factories[model_name] = factory


static func has(model_name: String) -> bool:
	ensure()
	return _factories.has(model_name)


static func create(model_name: String, opts: Dictionary = {}) -> Node3D:
	ensure()
	if not _factories.has(model_name):
		push_error("Brak modelu: " + model_name)
		var empty := Node3D.new()
		empty.set_meta("model_name", model_name)
		return empty
	var obj: Node3D = (_factories[model_name] as Callable).call(opts)
	obj.set_meta("model_name", model_name)
	return obj


## Czyści rejestr (przy wyjściu z gry). Lambdy w statycznym słowniku zostawione do końca
## wywracały Godota przy zamykaniu („corrupted size vs. prev_size”).
static func clear() -> void:
	_factories.clear()
	_ready = false


static func names() -> Array:
	ensure()
	var ks := _factories.keys()
	ks.sort()
	return ks


## Rejestruje wszystkie modele (raz). Brakujący plik (jeszcze nieprzeniesiony) – pomijany.
static func ensure() -> void:
	if _ready:
		return
	_ready = true
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and not tree.root.tree_exiting.is_connected(clear):
		tree.root.tree_exiting.connect(clear)
	for path in MODEL_SCRIPTS:
		if not ResourceLoader.exists(path):
			continue
		var scr: Variant = load(path)
		# plik z błędem nie może zatrzymać rejestracji pozostałych modeli
		if scr is GDScript and (scr as GDScript).can_instantiate() and (scr as GDScript).has_method("register_all"):
			(scr as GDScript).call("register_all")
		else:
			push_error("Modele: nie można wczytać " + path)
