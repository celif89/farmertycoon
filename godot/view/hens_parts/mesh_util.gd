extends RefCounted
## Drobne narzędzia do siatek modeli kur i kurników.
## strip_uv: MeshKit.merge_static łączy bryły z UV (box, walec) i bez UV (ico, extrude) w jednym SurfaceTool –
## Godot wtedy sypie błędami „!first && !(format & ARRAY_FORMAT_TEX_UV)”. Nasze modele nie mają tekstur,
## więc przed scaleniem podmieniamy siatki na wersje bez UV (pamięć podręczna – ta sama siatka = ta sama kopia).

static var _cache := {}


static func strip_uv(root: Node) -> void:
	for c in root.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var mi: MeshInstance3D = c
			mi.mesh = no_uv(mi.mesh)
		strip_uv(c)


static func no_uv(m: Mesh) -> Mesh:
	if not (m is ArrayMesh) or m.get_surface_count() != 1:
		return m
	var key := m.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	if (m.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV) == 0:
		_cache[key] = m
		return m
	var arrays := m.surface_get_arrays(0)
	arrays[Mesh.ARRAY_TEX_UV] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# trzymamy też oryginał, żeby id nie zostało użyte ponownie przez inną siatkę
	_cache[key] = out
	_cache["src%d" % key] = m
	return out
