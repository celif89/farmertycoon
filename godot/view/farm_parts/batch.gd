extends RefCounted
## Zbiór sztuk jednego kształtu jako MultiMesh (odpowiednik klasy Batch z farmView.js – InstancedMesh).
## begin() → add(...) × N → end(): całość rysuje się jednym wywołaniem; tablica rośnie, gdy brakuje miejsca.
## Kolor sztuki – kolor instancji (mnożony przez kolor wierzchołków w toy.gdshader).

var parent: Node3D
var mesh: Mesh
var material: Material
var shadow := true
var mmi: MultiMeshInstance3D
var cap := 0
var count := 0
var _buf := PackedFloat32Array()


func _init(parent_node: Node3D, m: Mesh, mat: Material, cast_shadow: bool = true) -> void:
	parent = parent_node
	mesh = m
	material = mat
	# na telefonie/tablecie (renderer „mobile”) drobne rośliny bez cieni – cień to drugie rysowanie tysięcy brył
	shadow = cast_shadow and RenderingServer.get_current_rendering_method() == "forward_plus"


func begin() -> void:
	count = 0
	_buf.resize(0)


## Sztuka: pozycja, obrót wokół Y, skala (sx, sy, sz), kolor.
func add(x: float, y: float, z: float, ry: float, sx: float, sy: float, sz: float, col: Color) -> void:
	var c := cos(ry)
	var s := sin(ry)
	# macierz 3×4 wierszami (format bufora MultiMesh): R_y(ry) · S
	_buf.append_array([c * sx, 0.0, s * sz, x, 0.0, sy, 0.0, y, -s * sx, 0.0, c * sz, z, col.r, col.g, col.b, 1.0])
	count += 1


func end() -> void:
	if count > cap:
		if mmi != null:
			mmi.queue_free()
		cap = maxi(64, int(ceil(count * 1.4)))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = cap
		mmi = MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = material
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
	if mmi == null:
		return
	var mm2 := mmi.multimesh
	var full := _buf
	if count < cap:
		full = _buf.duplicate()
		# reszta tablicy – sztuki „schowane” (zerowa skala), widoczna liczba i tak je pomija
		full.resize(cap * 16)
	mm2.buffer = full
	mm2.visible_instance_count = count
	mmi.visible = count > 0


func clear() -> void:
	if mmi != null:
		mmi.queue_free()
	mmi = null
	cap = 0
	count = 0
	_buf.resize(0)
