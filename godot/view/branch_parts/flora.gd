extends RefCounted
## Drobne bryły i tekstury warstwy gałęzi (branches_layer.gd):
##  - kępka kwiatów łąki kwietnej (łodyżki + kwiatki osobno – kwiatki dostają kolor sztuki w MultiMesh),
##  - zapasowe drzewo skraju lasu (gdy model "tree" z natury jeszcze nie istnieje),
##  - pszczoła (mała bryłka do MultiMesh),
##  - dymek „resztki dla świnki” (różowy, z ryjkiem) – tekstura liczona w kodzie (bez płótna).

const S := preload("res://view/branch_parts/shapes.gd")
const GOLDEN := 2.39996

static var _cache := {}


## Łodyżki i liście kępki (wysokość ≈ 1, podstawa w (0,0,0)) – kolor biały (kolor sztuki z MultiMesh).
static func flower_stems() -> ArrayMesh:
	if _cache.has("stems"):
		return _cache.stems
	var items: Array = []
	for i in 6:
		var p := _head_pos(i)
		var ln := p.length()
		var q := Quaternion(Vector3.UP, p.normalized())
		items.append([Geo.cyl(0.018 * 0.6, 0.018, ln, 3, true), Transform3D(Basis(q), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, ln / 2.0, 0))])
	# liście u podstawy
	for i in 4:
		var a := i * 1.7 + 0.3
		var t := Transform3D(Basis.from_euler(Vector3(0.35, a, 0), EULER_ORDER_YXZ), Vector3.ZERO) * Transform3D(Basis.from_scale(Vector3(1, 1, 0.35)), Vector3(0, 0.25, 0))
		items.append([Geo.cone(0.07, 0.5, 3), t])
	_cache["stems"] = S.merge(items)
	return _cache.stems


## Kwiatki kępki (ośmiościany na szczytach łodyżek).
static func flower_heads() -> ArrayMesh:
	if _cache.has("heads"):
		return _cache.heads
	var items: Array = []
	for i in 6:
		var p := _head_pos(i)
		items.append([S.octa(0.09), S.xf(p.x, p.y, p.z, 1, 0.55, 1, 0, i * GOLDEN, 0)])
		# środek kwiatka (żółty pyłek) – mały, jaśniejszy
		items.append([S.octa(0.035), S.xf(p.x, p.y + 0.04, p.z), Color(1.0, 0.92, 0.55)])
	_cache["heads"] = S.merge(items)
	return _cache.heads


static func _head_pos(i: int) -> Vector3:
	var a := i * GOLDEN
	var r := 0.1 + (i % 3) * 0.14
	var h := 0.55 + ((i * 5) % 4) * 0.15
	return Vector3(sin(a) * r, h, cos(a) * r)


## Pszczoła: mała, lekko wydłużona bryłka (kolor sztuki – żółty albo brązowy).
static func bee_mesh() -> ArrayMesh:
	if not _cache.has("bee"):
		_cache["bee"] = S.merge([[Geo.ico(0.06, 0), S.xf(0, 0, 0, 0.9, 0.85, 1.15)]])
	return _cache.bee


## Zapasowe drzewo skraju lasu (sosna albo brzoza) – gdy w rejestrze nie ma modelu "tree".
static func fallback_tree(pine: bool, color: Color) -> Node3D:
	var g := Node3D.new()
	if pine:
		Parts.cyl(g, 0.14, 0.22, 1.6, Pal.c("trunk"), 0, 0.8, 0, 5)
		for i in 3:
			var r := 1.5 - i * 0.35
			Parts.cone(g, r, 1.6, color, 0, 1.6 + i * 0.9, 0, 7, Mat.of(color, {"foliage": 0.3, "wind": [0.04, 4.5]}))
	else:
		Parts.cyl(g, 0.1, 0.16, 2.6, Pal.c("birch"), 0, 1.3, 0, 5)
		Parts.ico(g, 1.2, color, 0, 3.1, 0, 0, Mat.of(color, {"foliage": 1.0, "wind": [0.05, 4.0]})).scale = Vector3(1, 1.25, 1)
	return g


## Dymek „resztki dla świnki”: różowa ramka z ryjkiem (jak makeBadgeSprite('scraps') w JS). Tekst – Label3D.
static func scraps_badge_texture() -> ImageTexture:
	if _cache.has("badge"):
		return _cache.badge
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var fill := Color("#ffe6ea")
	var stroke := Color("#c0577a")
	var snout := Color("#f2a6b4")
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var c := Color(0, 0, 0, 0)
			# zaokrąglony prostokąt (4..252 × 4..124, promień 54) z obwódką 6 px
			var sd := _round_rect_sd(p, Vector2(128, 64), Vector2(124, 60), 54.0)
			c = _over(c, fill, clampf(0.5 - sd, 0.0, 1.0))
			c = _over(c, stroke, clampf(3.5 - absf(sd), 0.0, 1.0))
			# ryjek
			var se := _ellipse_sd(p, Vector2(58, 64), Vector2(30, 22))
			c = _over(c, snout, clampf(0.5 - se, 0.0, 1.0))
			c = _over(c, stroke, clampf(2.5 - absf(se), 0.0, 1.0))
			for nx in [49.0, 67.0]:
				c = _over(c, stroke, clampf(0.5 - _ellipse_sd(p, Vector2(nx, 64), Vector2(5, 8)), 0.0, 1.0))
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	_cache["badge"] = ImageTexture.create_from_image(img)
	return _cache.badge


static func _round_rect_sd(p: Vector2, c: Vector2, half: Vector2, r: float) -> float:
	var q := (p - c).abs() - (half - Vector2(r, r))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r


static func _ellipse_sd(p: Vector2, c: Vector2, r: Vector2) -> float:
	var d := (p - c) / r
	return (d.length() - 1.0) * minf(r.x, r.y)


## Nakładanie koloru z przezroczystością (a – pokrycie piksela).
static func _over(dst: Color, src: Color, a: float) -> Color:
	if a <= 0.0:
		return dst
	var out_a := a + dst.a * (1.0 - a)
	if out_a <= 0.0:
		return Color(0, 0, 0, 0)
	var rgb := (Color(src.r, src.g, src.b) * a + Color(dst.r, dst.g, dst.b) * dst.a * (1.0 - a)) / out_a
	return Color(rgb.r, rgb.g, rgb.b, out_a)
