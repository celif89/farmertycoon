class_name MeshKit
extends RefCounted
## Łączenie wielu małych, nieruchomych brył w kilka dużych (odpowiednik src/view/merge.js).
## Zwykłe materiały Mat.of(kolor) „wypiekamy” w kolory wierzchołków – cały budynek (albo cała wieś)
## rysuje się jednym wywołaniem. Materiały specjalne (okna świecące nocą, przezroczyste) zostają osobno.
## Węzeł z meta "keep" = true (i wszystko pod nim) NIE jest scalany (ruchome części: głowa kury, drzwi).


## Scala bryły pod `root` (z transformacjami względem root) i podmienia je na scalone MeshInstance3D.
## shallow = true – tylko bezpośrednie dzieci (gdy wewnątrz są ruchome części).
static func merge_static(root: Node3D, shallow: bool = false, cast_shadow: bool = true) -> Node3D:
	var groups := {} # klucz → {"material", "st": SurfaceTool}
	var to_remove: Array = []
	var items: Array = []
	_collect(root, root, Transform3D.IDENTITY, shallow, items)
	for it in items:
		var mi: MeshInstance3D = it[0]
		var xf: Transform3D = it[1]
		var mat: Material = mi.material_override
		var key := ""
		var bake_color := Color.WHITE
		var target_mat: Material = mat
		if mat != null and mat.has_meta("plain_color"):
			bake_color = mat.get_meta("plain_color")
			key = "baked|" + str(mat.get_meta("opts_key"))
			target_mat = Mat.baked(mat.get_meta("opts"))
		else:
			key = "mat|%d" % (mat.get_instance_id() if mat != null else 0)
		if not groups.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = {"material": target_mat, "st": st, "any": false}
		_append(groups[key].st, mi.mesh, xf, bake_color)
		groups[key].any = true
		to_remove.append(mi)
	for mi in to_remove:
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	var merged := Node3D.new()
	merged.name = "merged"
	for key in groups:
		var g: Dictionary = groups[key]
		if not g.any:
			continue
		var out := MeshInstance3D.new()
		out.mesh = (g.st as SurfaceTool).commit()
		out.material_override = g.material
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		merged.add_child(out)
	root.add_child(merged)
	_prune_empty(root)
	return root


## Jedna siatka z całego modelu (do MultiMeshInstance3D – setki drzew, kur z daleka itp.).
## Zwraca {"mesh": ArrayMesh (jedna powierzchnia na materiał), "materials": [...]}. Model nie jest zmieniany.
static func bake_mesh(root: Node3D) -> ArrayMesh:
	var items: Array = []
	_collect(root, root, Transform3D.IDENTITY, false, items, true)
	var groups := {}
	var order: Array = []
	for it in items:
		var mi: MeshInstance3D = it[0]
		var mat: Material = mi.material_override
		var key := ""
		var bake_color := Color.WHITE
		var target_mat: Material = mat
		if mat != null and mat.has_meta("plain_color"):
			bake_color = mat.get_meta("plain_color")
			key = "baked|" + str(mat.get_meta("opts_key"))
			target_mat = Mat.baked(mat.get_meta("opts"))
		else:
			key = "mat|%d" % (mat.get_instance_id() if mat != null else 0)
		if not groups.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = {"material": target_mat, "st": st}
			order.append(key)
		_append(groups[key].st, mi.mesh, it[1], bake_color)
	var out := ArrayMesh.new()
	for key in order:
		var st: SurfaceTool = groups[key].st
		st.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, groups[key].material)
	return out


static func _collect(root: Node3D, node: Node, xf: Transform3D, shallow: bool, out: Array, include_keep: bool = false) -> void:
	for child in node.get_children():
		if not (child is Node3D):
			continue
		if not include_keep and child.has_meta("keep") and child.get_meta("keep"):
			continue
		var cxf: Transform3D = xf * (child as Node3D).transform
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			var mi: MeshInstance3D = child
			if mi.mesh.get_surface_count() == 1 and mi.visible:
				out.append([mi, cxf])
		if not shallow and not (child is MeshInstance3D and child.get_child_count() == 0):
			_collect(root, child, cxf, shallow, out, include_keep)


static func _append(st: SurfaceTool, m: Mesh, xf: Transform3D, color: Color) -> void:
	var arrays := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var cols: Variant = arrays[Mesh.ARRAY_COLOR]
	var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
	var idx: Variant = arrays[Mesh.ARRAY_INDEX]
	var basis := xf.basis
	var nbasis := basis.inverse().transposed()
	var has_cols: bool = cols is PackedColorArray and (cols as PackedColorArray).size() == verts.size()
	var has_uv: bool = uvs is PackedVector2Array and (uvs as PackedVector2Array).size() == verts.size()
	var order: PackedInt32Array
	if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
		order = idx
	else:
		order = PackedInt32Array(range(verts.size()))
	# lustrzane odbicie (ujemna skala) odwraca kolejność wierzchołków – poprawiamy, żeby ściany nie znikały
	var flip := basis.determinant() < 0.0
	for t in range(0, order.size() - 2, 3):
		var tri := [order[t], order[t + 2], order[t + 1]] if flip else [order[t], order[t + 1], order[t + 2]]
		for i in tri:
			var c := color
			if has_cols:
				c = color * (cols as PackedColorArray)[i]
			st.set_color(c)
			st.set_normal((nbasis * normals[i]).normalized())
			if has_uv:
				st.set_uv((uvs as PackedVector2Array)[i])
			st.add_vertex(xf * verts[i])


static func _prune_empty(node: Node) -> void:
	for child in node.get_children():
		_prune_empty(child)
		if child.get_class() == "Node3D" and child.get_child_count() == 0 and child.name != "merged" and not child.has_meta("keep") and child.get_script() == null:
			node.remove_child(child)
			child.queue_free()
