extends RefCounted
## Mieszkańcy wsi – model „villager” z ruchomymi częściami (odpowiednik makeVillager z src/view/models/creatures.js).
## Ludzik patrzy w +Z. Meta "parts": {body, head, legL, legR, armL, armR} – do animacji chodu (warstwa villagers).
## Opcje: seed (int), basket (koszyk z jajkami w prawej ręce), woman (true/false; brak = seed parzysty),
##        coatColor ("#rrggbb", liczba albo Color – kolor kubraka, np. kolor gospodarstwa).

static func register_all() -> void:
	Models.register("villager", func(o: Dictionary) -> Node3D: return make_villager(o))


## Klocek części ciała: bryła z materiałem bez śniegu (ludzie nie „pokrywają się” śniegiem).
static func _part(parent: Node3D, m: Mesh, color: Variant, x: float = 0.0, y: float = 0.0, z: float = 0.0) -> MeshInstance3D:
	return Parts.mesh(parent, m, color, x, y, z, Mat.plain(color))


static func _color(v: Variant) -> Color:
	if v is Color:
		return v
	if v is String:
		return Color(v as String)
	return Pal.any(int(v))


static func make_villager(o: Dictionary = {}) -> Node3D:
	var seed: int = int(o.get("seed", 0))
	var basket: bool = bool(o.get("basket", false))
	var is_woman: bool = bool(o.woman) if o.get("woman") != null else seed % 2 == 0
	var root := Parts.group()
	var skin := Pal.c("skin", seed * 7 + 13)
	var coat: Color = _color(o.coatColor) if o.get("coatColor") != null else Pal.c("clothes", seed * 7 + 26)
	var pants: Color = Pal.col([0x4a5a7a, 0x6a5a4a, 0x5a5a5a][seed % 3])
	var blouse := Pal.c("clothes", seed * 7 + 65)
	var shoe := Pal.col(0x5a4030)

	var body := Parts.group(root, 0, 0, 0, "body")
	var legs: Array = []
	for s in [-1.0, 1.0]:
		var pivot := Parts.group(body, s * 0.1, 0.72, 0)
		_part(pivot, Geo.box(0.13, 0.7, 0.15), skin if is_woman else pants, 0, -0.35, 0)
		_part(pivot, Geo.box(0.15, 0.1, 0.24), shoe, 0, -0.68, 0.04)
		legs.append(pivot)
	if is_woman:
		# spódnica, bluzka i fartuszek
		_part(body, Geo.cyl(0.2, 0.34, 0.6, 7), coat, 0, 0.75, 0)
		_part(body, Geo.cyl(0.17, 0.2, 0.45, 7), blouse, 0, 1.2, 0)
		_part(body, Geo.box(0.3, 0.45, 0.04), Pal.c("white"), 0, 0.8, 0.27).rotation.x = -0.18
		# pasek fartuszka (drobiazg – lepiej wygląda z bliska)
		_part(body, Geo.cyl(0.205, 0.205, 0.05, 7), Pal.c("white"), 0, 1.0, 0)
	else:
		_part(body, Geo.cyl(0.2, 0.22, 0.7, 7), coat, 0, 1.08, 0)
		# pasek i kołnierzyk
		_part(body, Geo.cyl(0.225, 0.225, 0.06, 7), Pal.col(0x6a4a32), 0, 0.78, 0)
		_part(body, Geo.cyl(0.14, 0.18, 0.06, 7), coat.lightened(0.18), 0, 1.44, 0)
	var arms: Array = []
	for s in [-1.0, 1.0]:
		var pivot := Parts.group(body, s * 0.25, 1.36, 0)
		_part(pivot, Geo.box(0.1, 0.55, 0.12), blouse if is_woman else coat, 0, -0.27, 0)
		_part(pivot, Geo.ico(0.06, 0), skin, 0, -0.57, 0)
		arms.append(pivot)
	var head := Parts.group(body, 0, 1.58, 0, "head")
	_part(head, Geo.ico(0.17, 1), skin)
	_part(head, Geo.ico(0.03, 0), Pal.col(0xe8a080), 0, -0.01, 0.17)
	for s in [-1.0, 1.0]:
		var eye := _part(head, Geo.ico(0.022, 0), Pal.c("eye"), s * 0.06, 0.03, 0.15)
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# rumieńce
		var cheek := _part(head, Geo.ico(0.03, 0), Pal.col(0xf0a088), s * 0.1, -0.04, 0.12)
		cheek.scale = Vector3(1, 0.6, 0.4)
		cheek.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not is_woman:
		# włosy spod kapelusza / kaszkietu (z tyłu i po bokach głowy)
		var hair := _part(head, Geo.ico(0.175, 1), Pal.c("hair", seed * 3 + 1), 0, 0.03, -0.035)
		hair.scale = Vector3(1.04, 0.85, 0.95)
	if is_woman:
		# chustka na głowie (czasza kuli) i węzełek pod brodą
		var scarf_col := Pal.c("flower", seed * 7 + 39)
		var scarf := _part(head, _cap(0.19, PI / 1.8), scarf_col, 0, 0.02, -0.01)
		scarf.rotation.x = -0.35
		_part(head, Geo.ico(0.05, 0), scarf_col, 0, -0.14, -0.1)
	elif seed % 4 == 1:
		# kaszkiet
		_part(head, Geo.cyl(0.18, 0.18, 0.08, 8), Pal.col(0x6a6a5a), 0, 0.13, 0)
		_part(head, Geo.box(0.22, 0.03, 0.14), Pal.col(0x5a5a4a), 0, 0.1, 0.16)
	else:
		# słomkowy kapelusz z czerwoną wstążką
		_part(head, Geo.cyl(0.3, 0.3, 0.03, 10), Pal.c("straw"), 0, 0.11, 0)
		_part(head, Geo.cyl(0.15, 0.17, 0.14, 8), Pal.c("straw"), 0, 0.18, 0)
		_part(head, Geo.cyl(0.172, 0.172, 0.04, 8), Pal.col(0xb5543d), 0, 0.14, 0)
	var bask: Node3D = null
	if basket:
		# wiklinowy koszyk z jajkami w prawej ręce
		bask = Parts.group(arms[1], 0, -0.72, 0.05)
		var b := bask
		_part(b, Geo.cyl(0.17, 0.13, 0.16, 8), Pal.col(0xc99a5a))
		# pałąk (pół obręczy z kilku klocków – w Godocie nie ma torusa w zestawie)
		for k in 7:
			var a := PI * (float(k) + 0.5) / 7.0
			var seg := _part(b, Geo.box(0.03, 0.06, 0.03), Pal.col(0xa8744c), 0, 0.08 + sin(a) * 0.13, cos(a) * 0.13)
			seg.rotation.x = -a + PI / 2.0
		for i in 4:
			var egg := _part(b, Geo.ico(0.045, 0), Pal.col(0xf5e2c4), -0.06 + float(i % 2) * 0.1, 0.09, -0.04 + float(i / 2) * 0.08)
			egg.scale.y = 1.25
	var parts := {"body": body, "head": head, "legL": legs[0], "legR": legs[1], "armL": arms[0], "armR": arms[1]}
	root.set_meta("parts", parts)
	# scalamy drobne bryły w każdej ruchomej części (mniej wywołań rysowania)
	for g in [body, head, legs[0], legs[1], arms[0], arms[1], bask]:
		if g != null:
			_merge(g)
	return root


## Scala bezpośrednie bryły części w jedną siatkę z kolorami wierzchołków (jak mergeStatic(…, { shallow: true }) w JS).
## Własna wersja zamiast MeshKit.merge_static: tamta wywraca się na mieszance brył z UV (box, cyl) i bez UV (ico).
static func _merge(g: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for c in g.get_children():
		if not (c is MeshInstance3D):
			continue
		var mi: MeshInstance3D = c
		var mat: Material = mi.material_override
		if mi.mesh == null or mat == null or not mat.has_meta("plain_color"):
			continue
		var col: Color = mat.get_meta("plain_color")
		var xf := mi.transform
		var nb := xf.basis.inverse().transposed()
		var arr := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: Variant = arr[Mesh.ARRAY_INDEX]
		var order: PackedInt32Array = idx if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0 else PackedInt32Array(range(verts.size()))
		var flip := xf.basis.determinant() < 0.0
		for t in range(0, order.size() - 2, 3):
			var tri := [order[t], order[t + 2], order[t + 1]] if flip else [order[t], order[t + 1], order[t + 2]]
			for i in tri:
				st.set_color(col)
				st.set_normal((nb * norms[i]).normalized())
				st.add_vertex(xf * verts[i])
		g.remove_child(mi)
		mi.queue_free()
		any = true
	if not any:
		return
	var out := MeshInstance3D.new()
	out.name = "merged"
	out.mesh = st.commit()
	out.material_override = Mat.baked({"snow": 0.0})
	g.add_child(out)
	g.move_child(out, 0)


static var _caps := {}


## Czasza kuli od bieguna do kąta theta (jak SphereGeometry(r, 8, 5, 0, 2π, 0, theta)) – chustka.
static func _cap(r: float, theta: float, w_seg: int = 8, h_seg: int = 5) -> ArrayMesh:
	var key := "%s|%s" % [r, theta]
	if _caps.has(key):
		return _caps[key]
	var verts := PackedVector3Array()
	var pt := func(i: int, j: int) -> Vector3:
		var phi := TAU * float(i) / float(w_seg)
		var th := theta * float(j) / float(h_seg)
		return Vector3(-r * cos(phi) * sin(th), r * cos(th), r * sin(phi) * sin(th))
	for j in h_seg:
		for i in w_seg:
			# te same wierzchołki co w SphereGeometry: a = (i+1, j), b = (i, j), c = (i, j+1), d = (i+1, j+1)
			var a: Vector3 = pt.call(i + 1, j)
			var b: Vector3 = pt.call(i, j)
			var c: Vector3 = pt.call(i, j + 1)
			var d: Vector3 = pt.call(i + 1, j + 1)
			# kolejność jak w Three.js (przód przeciwnie do wskazówek, patrząc z zewnątrz)
			if j > 0:
				verts.append_array([a, b, d])
			verts.append_array([b, c, d])
	var m := Geo.from_triangles(verts)
	_caps[key] = m
	return m
