extends RefCounted
## Odległość od najbliższej drogi – szybka tablica (co 1 m) zamiast przeglądania tysięcy punktów drogi
## (w JS distToRoad liczone wprost; tu terenu i roślinności jest za dużo na GDScript).
## Dokładność ok. 0,1 m blisko drogi; dalej niż RADIUS – zwraca RADIUS (wystarczy do „czy wolne”).

const RADIUS := 9.0
const CELL := 1.0

static var _field := PackedFloat32Array()
static var _n := 0
static var _half := 100.0


static func build() -> void:
	if _n > 0:
		return
	_half = ViewLayout.half()
	_n = int(ceil(_half * 2.0 / CELL)) + 1
	_field.resize(_n * _n)
	_field.fill(RADIUS)
	var reach := int(ceil(RADIUS / CELL))
	for pts in ViewLayout.road_samples():
		for q in (pts as PackedVector2Array):
			var cx := int(round((q.x + _half) / CELL))
			var cz := int(round((q.y + _half) / CELL))
			for iz in range(maxi(0, cz - reach), mini(_n - 1, cz + reach) + 1):
				var wz := iz * CELL - _half
				var row := iz * _n
				for ix in range(maxi(0, cx - reach), mini(_n - 1, cx + reach) + 1):
					var wx := ix * CELL - _half
					var d := sqrt((wx - q.x) * (wx - q.x) + (wz - q.y) * (wz - q.y))
					if d < _field[row + ix]:
						_field[row + ix] = d


## Odległość od środka najbliższej drogi (m), najwyżej RADIUS.
static func dist(x: float, z: float) -> float:
	build()
	var fx := clampf((x + _half) / CELL, 0.0, _n - 1.001)
	var fz := clampf((z + _half) / CELL, 0.0, _n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * _n + ix
	var a := lerpf(_field[i], _field[i + 1], tx)
	var b := lerpf(_field[i + _n], _field[i + _n + 1], tx)
	return lerpf(a, b, tz)
