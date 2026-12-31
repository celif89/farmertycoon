class_name Pal
extends RefCounted
## Ciepła, miękka paleta „zabawkowej dioramy” (kopia src/view/palette.js). Bez czystej czerni.
## Wartości to liczby 0xRRGGBB (jak w JS); kolor Godota: Pal.col(0x8cc265) albo Pal.c("wood").

const P := {
	"grass": [0x8cc265, 0x7db85a, 0x9ccc6c, 0x6faa52, 0xa6cf74],
	"grassDark": 0x5f9a4a,
	"soil": 0x9a6b4a,
	"soilDark": 0x7a5238,
	"soilLight": 0xb88a62,
	"road": 0xd8b98a,
	"roadDark": 0xc4a072,
	"water": 0x6fc3d8,
	"waterDeep": 0x4aa3bf,
	"sand": 0xe6d1a0,
	"stone": 0xb9b2a6,
	"stoneDark": 0x948c80,
	"wood": 0xa8744c,
	"woodDark": 0x7d5236,
	"woodLight": 0xc99a6a,
	"plank": 0xb98858,
	"white": 0xf7f1e6,
	"cream": 0xf3e3c3,
	"trunk": 0x8a5a3c,
	"leaf": [0x6fae4f, 0x83bd58, 0x5d9e48, 0x9cc95e, 0x79b04a],
	"pine": [0x4f8f5a, 0x5a9a5f, 0x467f52],
	"birch": 0xece6da,
	"bush": [0x6aa84e, 0x5c9a46, 0x7fb556],
	"flower": [0xf7d24a, 0xf28fb0, 0xffffff, 0xb59cf0, 0xf2805a, 0x8fc9f5],
	"walls": [0xf7ecd6, 0xf3dcb0, 0xe9cfa6, 0xd9e6d0, 0xf0d0c0, 0xdde4ef, 0xf5e6a8, 0xe8d8c8],
	"roofs": [0xc9573f, 0xb5543d, 0x8f5a46, 0x5f7f8f, 0xa8473a, 0x6e8f5a, 0xd07a45],
	"shutters": [0x5b88b5, 0x6aa36a, 0xb5584a, 0x8a6bb0],
	"windowDay": 0x9fc6d8,
	"windowNight": 0xffc861,
	"door": 0x8a5a3c,
	"hen": {"white": {"body": 0xfaf4e8, "wing": 0xefe4d0, "tail": 0xe8dcc6}, "brown": {"body": 0xb5683a, "wing": 0x9a5530, "tail": 0x5a3a2a}, "speckled": {"body": 0xd8d2c8, "wing": 0x8f8a84, "tail": 0x6a6560}, "ginger": {"body": 0xe39a4e, "wing": 0xcf8040, "tail": 0x8a4a28}, "black": {"body": 0x4a4550, "wing": 0x3d3944, "tail": 0x34303a}},
	"comb": 0xe0443a,
	"beak": 0xf2b23a,
	"legs": 0xf0a83a,
	"eye": 0x3a2a22,
	"egg": 0xf5e2c4,
	"eggWhite": 0xfbf6ec,
	"straw": 0xe8c86a,
	"feed": 0xd9b45a,
	"skin": [0xf2c9a0, 0xe8b48a, 0xd9a07a],
	"clothes": [0x5b88b5, 0xc9573f, 0x6aa36a, 0x8a6bb0, 0xd9a441, 0x5f7f8f, 0xb5584a],
	"hair": [0x6a4a32, 0x3f3330, 0xc8a070, 0xe0e0e0],
}


## 0xRRGGBB (sRGB) → Color.
static func col(hex: int) -> Color:
	return Color.hex((hex << 8) | 0xff)


## Kolor z palety po nazwie (np. "wood"); dla list – element i (z zawinięciem).
static func c(name: String, i: int = 0) -> Color:
	var v: Variant = P[name]
	if v is Array:
		return col(v[posmod(i, v.size())])
	return col(v)


# Rodzaj powierzchni – ukryty w kanale alfa koloru, wzór rysuje toy.gdshader. Alfa przechodzi przez darkened(), scalanie brył
# i kolory wierzchołków. Działa na nieruchomych bryłach przyjmujących śnieg (Mat.of, nie Mat.plain).

static func _surface(v: Variant, a: float) -> Color:
	var out := any(v)
	out.a = a
	return out


## Dachówka (Parts.gable_roof daje ją sam).
static func tiles(v: Variant) -> Color:
	return _surface(v, 0.9)


## Deski poziome (kurnik, chlewik, spichlerz).
static func planks(v: Variant) -> Color:
	return _surface(v, 0.8)


## Deski pionowe (stodoła, wrota).
static func boards(v: Variant) -> Color:
	return _surface(v, 0.7)


## Tynk (domy, obora, kościół).
static func plaster(v: Variant) -> Color:
	return _surface(v, 0.6)


static func brick(v: Variant) -> Color:
	return _surface(v, 0.5)


## Liczba albo Color → Color (wygodne w klockach modeli).
static func any(v: Variant) -> Color:
	if v is Color:
		return v
	return col(int(v))
