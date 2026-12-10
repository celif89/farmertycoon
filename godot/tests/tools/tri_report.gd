extends SceneTree
## Raport: ile trójkątów rysuje każda część świata (do szukania „ciężkich” miejsc – wydajność na tablecie).
## godot --headless --path . --script res://tests/tools/tri_report.gd -- [big=1]

var totals := {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var g: Node = root.get_node("Game")
	g.new_game({"start": "kurnik", "seed": 7.0})
	g.set_speed(0.0)
	if "big=1" in OS.get_cmdline_user_args():
		DebugTools.big_farm(g)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	_walk(main.get_node("World"), "")
	var keys := totals.keys()
	keys.sort_custom(func(a, b) -> bool: return totals[a] > totals[b])
	var sum := 0
	for k in keys:
		sum += totals[k]
	for k in keys.slice(0, 40):
		print("%9d  %s" % [totals[k], k])
	print("RAZEM %d" % sum)
	await process_frame
	quit()

func _tris(m: Mesh) -> int:
	if m == null:
		return 0
	var t := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var idx: Variant = arr[Mesh.ARRAY_INDEX]
		t += ((idx as PackedInt32Array).size() if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t

func _walk(n: Node, path: String) -> void:
	var p := path + "/" + String(n.name)
	var key := "/".join(p.split("/").slice(0, 4))
	if n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree():
		totals[key] = totals.get(key, 0) + _tris((n as MeshInstance3D).mesh)
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).is_visible_in_tree():
		var mm := (n as MultiMeshInstance3D).multimesh
		if mm != null:
			var cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			totals[key + " [MM]"] = totals.get(key + " [MM]", 0) + _tris(mm.mesh) * cnt
	for c in n.get_children():
		_walk(c, p)
