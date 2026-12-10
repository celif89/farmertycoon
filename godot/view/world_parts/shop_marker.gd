extends RefCounted
## Znacznik nad sklepem (odpowiednik makeShopMarker z src/view/sprites.js): kremowe kółko z brązową obwódką,
## koszyk z jajkami i „szpilka” w dół. Rysowany raz piksel po pikselu (bez plików graficznych).

const SIZE := 128


static func make() -> Sprite3D:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var s := float(SIZE) / 256.0 # współrzędne jak na płótnie 256×256 w JS
	var cream := Color("#fff3dc")
	var brown := Color("#8a5a3c")
	var basket := Color("#d88a4a")
	var weave := Color("#a0602e")
	var handle := Color("#a0402e")
	var egg := Color("#f5e2c4")
	for py in SIZE:
		for px in SIZE:
			var p := Vector2(px + 0.5, py + 0.5) / s
			var col := Color(0, 0, 0, 0)
			var dc := p.distance_to(Vector2(128, 120))
			# szpilka
			if p.y > 205.0 and p.y < 248.0 and absf(p.x - 128.0) < (248.0 - p.y) * 0.6:
				col = brown
			if dc < 102.0:
				col = brown
			if dc < 90.0:
				col = cream
				# jajka
				if _egg(p, Vector2(112, 100), 16.0) or _egg(p, Vector2(140, 98), 15.0):
					col = egg
				# ucho koszyka
				var dh := p.distance_to(Vector2(128, 112))
				if p.y < 112.0 and absf(dh - 38.0) < 5.0:
					col = handle
				# koszyk (trapez) z plecionką
				if p.y >= 112.0 and p.y <= 168.0:
					var t := (p.y - 112.0) / 56.0
					var x0 := lerpf(72.0, 90.0, t)
					var x1 := lerpf(184.0, 166.0, t)
					if p.x >= x0 and p.x <= x1:
						col = basket
						for wx in [104.0, 128.0, 152.0]:
							var lx: float = lerpf(wx, wx - (wx - 128.0) * 0.2, clampf((p.y - 118.0) / 44.0, 0.0, 1.0))
							if absf(p.x - lx) < 2.5 and p.y > 118.0 and p.y < 162.0:
								col = weave
			# miękki brzeg (antyaliasing obwódki)
			if dc > 100.0 and dc < 103.0 and col == brown:
				col.a = clampf(103.0 - dc, 0.0, 1.0)
			img.set_pixel(px, py, col)
	img.generate_mipmaps()
	var spr := Sprite3D.new()
	spr.texture = ImageTexture.create_from_image(img)
	spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	spr.pixel_size = 2.4 / SIZE
	spr.shaded = false
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spr.name = "ShopMarker"
	return spr


static func _egg(p: Vector2, c: Vector2, r: float) -> bool:
	var d := p - c
	return (d.x * d.x) / (r * r * 0.72) + (d.y * d.y) / (r * r * 1.05) < 1.0
