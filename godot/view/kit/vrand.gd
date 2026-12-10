class_name VRand
extends RefCounted
## Losowość i drobna matematyka dla GRAFIKI (odpowiednik src/view/rand.js).
## Widok ma własny generator – nie wpływa na wynik symulacji (ta używa wyłącznie SimRng i state.rng).

var _s: int


func _init(seed_value: int = 1) -> void:
	_s = seed_value & 0xffffffff


## Liczba z [0, 1) – mulberry32 (jak makeRandom w JS).
func next() -> float:
	_s = (_s + 0x6d2b79f5) & 0xffffffff
	var t := _s
	t = J.imul(t ^ (t >> 15), t | 1)
	t = J.u32(t ^ J.u32(t + J.imul(t ^ (t >> 7), t | 61)))
	return float(J.u32(t ^ (t >> 14))) / 4294967296.0


func range_f(a: float, b: float) -> float:
	return a + next() * (b - a)


func int_in(a: int, b: int) -> int:
	return a + int(floor(next() * float(b - a + 1)))


func pick(arr: Array) -> Variant:
	if arr.is_empty():
		return null
	return arr[int(floor(next() * arr.size()))]


## Losowość „niepowtarzalna” (drobne zachowania kur i ludzi) – wspólny generator widoku.
static var fx := VRand.new(int(Time.get_ticks_usec()) & 0xffffffff)


static func smoothstep(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func damp(current: float, target: float, lambda: float, dt: float) -> float:
	return lerpf(current, target, 1.0 - exp(-lambda * dt))


## Kąt do przedziału (-π, π] – bez pętli.
static func wrap_angle(a: float) -> float:
	if is_nan(a) or is_inf(a):
		return 0.0
	return a - TAU * floor((a + PI) / TAU)


static func angle_damp(current: float, target: float, lambda: float, dt: float) -> float:
	return current + wrap_angle(target - current) * (1.0 - exp(-lambda * dt))


## Stabilna „losowość” z tekstu (np. id kury → kolor, faza ruchu).
static func hash01(s: String) -> float:
	return float(hash(s) & 0xffffff) / 16777216.0
