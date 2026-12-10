extends RefCounted
## Płot wzdłuż listy punktów [[x, z], …] dopasowany do terenu (odpowiednik makeFence z src/view/models/buildings.js).
## Lokalna kopia dla warstwy gospodarstwa: wybiegi obory i chlewika. Wynik trzeba scalić (MeshKit.merge_static).


static func make(points: Array, opts: Dictionary = {}) -> Node3D:
	var color: Variant = opts.get("color", Pal.P.woodLight)
	var post_color: Variant = opts.get("postColor", Pal.P.wood)
	var spacing: float = opts.get("spacing", 1.6)
	var height: float = opts.get("height", 0.95)
	var g := Node3D.new()
	var post_mesh := Geo.box(0.14, height + 0.15, 0.14)
	var post_y := (height + 0.15) / 2.0
	for i in points.size() - 1:
		var x0: float = points[i][0]
		var z0: float = points[i][1]
		var x1: float = points[i + 1][0]
		var z1: float = points[i + 1][1]
		var length := Vector2(x1 - x0, z1 - z0).length()
		var n := maxi(1, roundi(length / spacing))
		for k in n:
			var t0 := float(k) / n
			var t1 := float(k + 1) / n
			var ax := x0 + (x1 - x0) * t0
			var az := z0 + (z1 - z0) * t0
			var bx := x0 + (x1 - x0) * t1
			var bz := z0 + (z1 - z0) * t1
			Parts.mesh(g, post_mesh, post_color, ax, ViewLayout.height_at(ax, az) - 0.05 + post_y, az)
			var seg_len := Vector2(bx - ax, bz - az).length()
			var ang := atan2(bz - az, bx - ax)
			var hy := (ViewLayout.height_at(ax, az) + ViewLayout.height_at(bx, bz)) / 2.0
			for ry in [height * 0.4, height * 0.82]:
				var rail := Parts.box(g, seg_len, 0.09, 0.06, color, (ax + bx) / 2.0, hy + ry, (az + bz) / 2.0)
				rail.rotation.y = -ang
				# lekki spadek poręczy na pochyłym terenie
				rail.rotation.z = atan2(ViewLayout.height_at(bx, bz) - ViewLayout.height_at(ax, az), seg_len)
			if k == n - 1:
				Parts.mesh(g, post_mesh, post_color, bx, ViewLayout.height_at(bx, bz) - 0.05 + post_y, bz)
	return g
