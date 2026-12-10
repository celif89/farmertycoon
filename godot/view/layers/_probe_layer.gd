extends ViewLayer
## TYMCZASOWA warstwa próbna fundamentu (usuwana, gdy powstanie world_layer.gd).

func setup() -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	pm.subdivide_width = 100
	pm.subdivide_depth = 100
	ground.mesh = Geo.flatten(pm)
	ground.material_override = Mat.of(Pal.c("grass", 0), {"ground": 1.0, "snow": 1.0})
	add_child(ground)
	for i in 6:
		var house := Parts.group(self, -20.0 + i * 9.0, 0.0, 10.0)
		Parts.box(house, 5, 3, 4, Pal.c("walls", i), 0, 1.5, 0)
		var roof := Parts.gable_roof(5, 4, 1.8, Pal.c("roofs", i))
		roof.position.y = 3.0
		house.add_child(roof)
		Parts.gable(house, 5, 4, 1.8, Pal.c("walls", i), 0, 3.0, 0)
		Parts.box(house, 0.8, 0.8, 0.1, 0, 1.0, 1.8, 2.02, Mat.window_mat(i))
		Parts.box(house, 0.9, 1.6, 0.1, Pal.c("door"), -1.5, 0.8, 2.02)
		MeshKit.merge_static(house)
	for i in 30:
		var tree := Parts.group(self, -40.0 + (i % 10) * 8.0, 0.0, -10.0 - (i / 10) * 9.0)
		Parts.cyl(tree, 0.25, 0.35, 2.0, Pal.c("trunk"), 0, 1.0, 0)
		var crown := Parts.ico(tree, 1.8, Pal.c("leaf", i), 0, 3.2, 0, 1)
		crown.material_override = Mat.of(Pal.c("leaf", i), {"foliage": 1.0, "wind": [0.08, 5.0]})
		Parts.sphere(tree, 0.4, 0xf28fb0, 1.2, 0.4, 1.0)
