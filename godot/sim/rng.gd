class_name SimRng
extends RefCounted
## Generator liczb losowych z ziarnem (mulberry32) – odpowiednik src/sim/rng.js.
## Stan generatora to jedna liczba 32-bitowa w stanie gry (state.rng), więc zapis/wczytanie
## gry odtwarza dokładnie tę samą „losowość”.
## UWAGA: w godot/sim nigdy nie używamy randf()/randi() ani RandomNumberGenerator.


## Zwraca liczbę z przedziału [0, 1) i przesuwa stan generatora w słowniku `state`.
static func random(state: Dictionary) -> float:
	# JS: let t = (state.rng + 0x6d2b79f5) | 0; state.rng = t >>> 0;
	var t := J.u32(int(state.rng) + 0x6d2b79f5)
	state.rng = float(t)
	# JS: t = Math.imul(t ^ (t >>> 15), t | 1);
	t = J.imul(t ^ (t >> 15), t | 1)
	# JS: t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
	t = J.u32(t ^ J.u32(t + J.imul(t ^ (t >> 7), t | 61)))
	# JS: return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	return float(J.u32(t ^ (t >> 14))) / 4294967296.0


## Losowa liczba całkowita z przedziału [min, max] (włącznie).
static func random_int(state: Dictionary, min_v: float, max_v: float) -> float:
	return min_v + floorf(random(state) * (max_v - min_v + 1.0))


## Losowy element tablicy.
static func pick(state: Dictionary, array: Array) -> Variant:
	return J.at(array, int(floorf(random(state) * array.size())))


## Zamienia dowolne ziarno (liczbę lub tekst) na liczbę 32-bitową.
static func seed_to_uint32(seed: Variant) -> int:
	if J.is_number(seed) and is_finite(float(seed)):
		return J.to_uint32(float(seed))
	var text := J.str(seed)
	var h := 2166136261
	var utf16 := text.to_utf16_buffer()
	for i in range(0, utf16.size(), 2):
		h ^= utf16.decode_u16(i)
		h = J.imul(h, 16777619)
	return J.u32(h)
