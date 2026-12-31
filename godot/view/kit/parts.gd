class_name Parts
extends RefCounted
## Proste klocki do budowania modeli low-poly (odpowiednik src/view/models/parts.js).
## Każdy klocek to MeshInstance3D dodany do `parent`, z pozycją środka (x, y, z) i materiałem Mat.of(color).
## Kolor: 0xRRGGBB albo Color. Zwracają węzeł – można go obracać (rotation), skalować, nazywać.
## Po zbudowaniu nieruchomego modelu: MeshKit.merge_static(root) – całość rysuje się jednym wywołaniem.


static func mesh(parent: Node3D, m: Mesh, color: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	# kolejność obrotów jak w Three.js (XYZ) – obroty z modeli JS przepisujemy 1:1
	mi.rotation_order = EULER_ORDER_XYZ
	mi.mesh = m
	mi.material_override = material if material != null else Mat.of(color)
	mi.position = Vector3(x, y, z)
	parent.add_child(mi)
	return mi


## Prostopadłościan; (x, y, z) to środek.
static func box(parent: Node3D, w: float, h: float, d: float, color: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0, material: Material = null) -> MeshInstance3D:
	# kolor ściany (Pal.plaster, Pal.planks, Pal.boards, Pal.brick) → bryła z cieniem przy ziemi
	var is_wall: bool = material == null and color is Color and (color as Color).a < 0.85 and h > 0.6
	return mesh(parent, Geo.wall(w, h, d) if is_wall else Geo.box(w, h, d), color, x, y, z, material)


## Walec (jak CylinderGeometry(rTop, rBottom, h, seg)); (x, y, z) to środek.
static func cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, color: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0, seg: int = 6, material: Material = null) -> MeshInstance3D:
	return mesh(parent, Geo.cyl(r_top, r_bottom, h, seg), color, x, y, z, material)


static func cone(parent: Node3D, r: float, h: float, color: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0, seg: int = 6, material: Material = null) -> MeshInstance3D:
	return mesh(parent, Geo.cone(r, h, seg), color, x, y, z, material)


static func sphere(parent: Node3D, r: float, color: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0, w_seg: int = 8, h_seg: int = 6, material: Material = null) -> MeshInstance3D:
	return mesh(parent, Geo.sphere(r, w_seg, h_seg), color, x, y, z, material)


static func ico(parent: Node3D, r: float, color: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0, detail: int = 0, material: Material = null) -> MeshInstance3D:
	return mesh(parent, Geo.ico(r, detail), color, x, y, z, material)


## Grupa (pusty węzeł) w punkcie – do składania modeli z części.
static func group(parent: Node3D = null, x: float = 0.0, y: float = 0.0, z: float = 0.0, node_name: String = "") -> Node3D:
	var g := Node3D.new()
	g.rotation_order = EULER_ORDER_XYZ
	g.position = Vector3(x, y, z)
	if node_name != "":
		g.name = node_name
	if parent != null:
		parent.add_child(g)
	return g


## Trójkątny szczyt (ściana pod dachem). Grzbiet wzdłuż osi X, szerokość w (X), głębokość d (Z), wysokość rh.
static func gable_mesh(w: float, d: float, rh: float) -> ArrayMesh:
	var shape := PackedVector2Array([Vector2(-d / 2.0, 0.0), Vector2(d / 2.0, 0.0), Vector2(0.0, rh)])
	# extrude: kształt w XY wzdłuż +Z; obracamy tak, by grzbiet szedł wzdłuż X (jak w JS: rotateY(π/2), translate(-w/2))
	var src := Geo.extrude(shape, w)
	var key := "gable|%s|%s|%s" % [w, d, rh]
	return _transformed(key, src, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-w / 2.0, 0.0, 0.0)))


static func gable(parent: Node3D, w: float, d: float, rh: float, color: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0) -> MeshInstance3D:
	return mesh(parent, gable_mesh(w, d, rh), color, x, y, z)


## Dwuspadowy dach z dwóch grubych płyt (wygląda jak zabawka), kryty dachówką. Grzbiet wzdłuż X; y = 0 to wysokość okapu.
## "plain": true – gładki (szron, papa).
static func gable_roof(w: float, d: float, rh: float, color: Variant, opts: Dictionary = {}) -> Node3D:
	var overhang: float = opts.get("overhang", 0.35)
	var thickness: float = opts.get("thickness", 0.22)
	var cover: Variant = color if opts.get("plain", false) else Pal.tiles(color)
	var g := Node3D.new()
	var half := d / 2.0
	var slope := sqrt(half * half + rh * rh)
	var theta := atan2(rh, half)
	var length := slope + overhang
	for s in [1.0, -1.0]:
		var slab := box(g, w + overhang * 2.0, thickness, length, cover)
		var dz := cos(theta)
		var dy := -sin(theta)
		var mid_z := half / 2.0 + (dz * overhang) / 2.0
		var mid_y := rh / 2.0 + (dy * overhang) / 2.0
		slab.position = Vector3(0.0, mid_y + cos(theta) * thickness * 0.5, s * (mid_z + sin(theta) * thickness * 0.5))
		# Godot i Three.js mają ten sam układ (prawoskrętny, Y w górę) – obroty przepisujemy 1:1
		slab.rotation.x = s * theta
	var ridge := box(g, w + overhang * 2.0 + 0.05, 0.18, 0.3, opts.get("ridge", color))
	ridge.position.y = rh + thickness * 0.9
	return g


## Napis 3D (szyld) – Label3D w ciepłych kolorach (zamiast tekstury z canvas w JS).
static func sign_label(parent: Node3D, text: String, x: float, y: float, z: float, size_px: int = 64, fg: Color = Color("#7d4a2a")) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UITheme.font("extrabold")
	l.font_size = size_px
	l.pixel_size = 0.005
	l.modulate = fg
	l.outline_modulate = Color("#f7ecd6")
	l.outline_size = 12
	l.position = Vector3(x, y, z)
	l.shaded = false
	l.double_sided = false
	parent.add_child(l)
	return l


static var _tcache := {}


static func _transformed(key: String, src: ArrayMesh, xf: Transform3D) -> ArrayMesh:
	if _tcache.has(key):
		return _tcache[key]
	var st := SurfaceTool.new()
	st.append_from(src, 0, xf)
	var m := st.commit()
	_tcache[key] = m
	return m
