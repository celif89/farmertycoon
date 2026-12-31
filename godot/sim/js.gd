class_name J
extends RefCounted
## Pomocnicze funkcje, które odtwarzają zachowanie JavaScriptu.
##
## Logika gry została przetłumaczona 1:1 z `src/sim` (JavaScript). Żeby wyniki były identyczne
## (test zgodności `npm run parity`), wszędzie tam, gdzie GDScript zachowuje się inaczej niż JS,
## używamy funkcji z tej klasy:
## - `J.keys(d)` – kolejność kluczy jak w JS (klucze-liczby rosnąco, potem reszta w kolejności wstawiania),
## - `J.sort(arr, cmp)` – sortowanie STABILNE (jak Array.sort w JS; sort_custom w Godocie nie jest stabilny),
## - `J.round(x)` – Math.round z JS (-2.5 → -2; roundf w Godocie daje -3),
## - `J.str(x)` – String(x) z JS (5.0 → "5", a nie "5.0"),
## - `J.to_fixed(x, n)` – Number.toFixed z JS (0.125 → "0.13"; "%.2f" w Godocie daje "0.12"),
## - `J.truthy(v)` – prawdziwość z JS (pusta tablica i pusty słownik są w JS „prawdą”),
## - `J.eq(a, b)` – porównanie === bez błędu przy różnych typach (w GDScript 1.0 == "a" to błąd),
## - `J.hypot(x, y)` – Math.hypot dokładnie jak w silniku V8,
## - `J.imul`, `J.u32`, `J.i32` – 32-bitowa arytmetyka generatora losowego.
## Wszystkie liczby stanu gry to float (JSON w Godocie daje float) – jak w JS.

const _U32 := 0xFFFFFFFF

# ---------- 32-bitowa arytmetyka (generator losowy) ----------

## Liczba jako 32 bity bez znaku (JS: x >>> 0).
static func u32(x: int) -> int:
	return x & _U32


## Liczba jako 32 bity ze znakiem (JS: x | 0).
static func i32(x: int) -> int:
	var v := x & _U32
	return v - 0x100000000 if v >= 0x80000000 else v


## Math.imul – mnożenie 32-bitowe (wynik jako 32 bity bez znaku).
static func imul(a: int, b: int) -> int:
	var ua := a & _U32
	var ub := b & _U32
	var al := ua & 0xFFFF
	var ah := ua >> 16
	var bl := ub & 0xFFFF
	var bh := ub >> 16
	return (al * bl + (((ah * bl + al * bh) & 0xFFFF) << 16)) & _U32


## ToUint32 z JS dla liczby zmiennoprzecinkowej (obcięcie do całkowitej, potem modulo 2^32).
static func to_uint32(x: float) -> int:
	if is_nan(x) or is_inf(x):
		return 0
	var t := x
	t = floorf(t) if t >= 0.0 else ceilf(t)
	var m := fmod(t, 4294967296.0)
	if m < 0.0:
		m += 4294967296.0
	return int(m)


# ---------- liczby ----------

## Math.round z JS: połówki w górę (także dla liczb ujemnych: -2.5 → -2).
static func round(x: float) -> float:
	var r := floorf(x)
	return r + 1.0 if x - r >= 0.5 else r


## Math.hypot dokładnie jak w V8 (normalizacja do największej wartości + sumowanie Kahana).
static func hypot(x: float, y: float) -> float:
	var ax := absf(x)
	var ay := absf(y)
	if is_inf(ax) or is_inf(ay):
		return INF
	if is_nan(ax) or is_nan(ay):
		return NAN
	var mx := ax if ax > ay else ay
	if mx == 0.0:
		return 0.0
	var sum := 0.0
	var comp := 0.0
	for v in [ax, ay]:
		var n: float = v / mx
		var summand := n * n - comp
		var prelim := sum + summand
		comp = (prelim - sum) - summand
		sum = prelim
	return sqrt(sum) * mx


## Math.max dla tablicy (pusta → -Infinity, jak Math.max()).
static func max_of(arr: Array) -> float:
	var m := -INF
	for v in arr:
		if is_nan(float(v)):
			return NAN
		if v > m:
			m = v
	return m


## Math.min dla tablicy (pusta → Infinity).
static func min_of(arr: Array) -> float:
	var m := INF
	for v in arr:
		if is_nan(float(v)):
			return NAN
		if v < m:
			m = v
	return m


## Suma liczb w tablicy.
static func sum(arr: Array) -> float:
	var s := 0.0
	for v in arr:
		s += v
	return s


## Number(v) z JS (tylko przypadki używane w grze).
static func num(v: Variant) -> float:
	match typeof(v):
		TYPE_NIL:
			return 0.0
		TYPE_BOOL:
			return 1.0 if v else 0.0
		TYPE_INT, TYPE_FLOAT:
			return float(v)
		TYPE_STRING, TYPE_STRING_NAME:
			var s := String(v).strip_edges()
			if s == "":
				return 0.0
			if s.is_valid_float():
				return s.to_float()
			return NAN
	return NAN


static func is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT


# ---------- tekst ----------

## String(x) z JS. Liczby całkowite bez „.0”, ułamki – najkrótszy zapis (jak w JS).
static func str(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT:
			return "%d" % v
		TYPE_FLOAT:
			return _num_to_string(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return String(v)
		TYPE_ARRAY:
			var parts := PackedStringArray()
			for x in v:
				parts.append("" if x == null else J.str(x))
			return ",".join(parts)
		TYPE_DICTIONARY:
			return "[object Object]"
	return var_to_str(v)


static func _num_to_string(x: float) -> String:
	if is_nan(x):
		return "NaN"
	if is_inf(x):
		return "Infinity" if x > 0.0 else "-Infinity"
	if x == 0.0:
		return "0"
	if x == floorf(x) and absf(x) < 1e18:
		return "%d" % int(x)
	# najkrótszy zapis cyfr, który po odczytaniu daje tę samą liczbę (jak w JS), potem reguły Number::toString
	var neg := x < 0.0
	var ax := absf(x)
	var ex: Array = _exact_decimal(ax) # [cyfry, pozycja kropki]
	var digits: String = ex[0]
	var n: int = ex[1]
	for p in range(1, 18):
		var r: Array = _round_digits(digits, n, p)
		if parse_decimal(r[0], r[1] - r[0].length()) == ax:
			digits = r[0]
			n = r[1]
			break
	while digits.length() > 1 and digits[digits.length() - 1] == "0":
		digits = digits.substr(0, digits.length() - 1)
	var k := digits.length()
	var out := ""
	if k <= n and n <= 21:
		out = digits + "0".repeat(n - k)
	elif 0 < n and n <= 21:
		out = digits.substr(0, n) + "." + digits.substr(n)
	elif -6 < n and n <= 0:
		out = "0." + "0".repeat(-n) + digits
	else:
		var e := n - 1
		var es := ("+" if e >= 0 else "-") + ("%d" % absi(e))
		out = digits if k == 1 else digits.substr(0, 1) + "." + digits.substr(1)
		out += "e" + es
	return ("-" + out) if neg else out


## Zaokrągla dokładne cyfry (wartość = 0.cyfry × 10^n) do p cyfr znaczących. Zwraca [cyfry, n].
static func _round_digits(digits: String, n: int, p: int) -> Array:
	if digits.length() <= p:
		return [digits, n]
	var head := digits.substr(0, p)
	var up := digits.unicode_at(p) >= 0x35 # '5'
	if not up:
		return [head, n]
	var chars := head.to_utf8_buffer()
	var i := chars.size() - 1
	while i >= 0:
		if chars[i] == 0x39:
			chars[i] = 0x30
			i -= 1
		else:
			chars[i] += 1
			break
	var res := chars.get_string_from_utf8()
	if i < 0:
		return ["1" + res.substr(0, res.length() - 1), n + 1]
	return [res, n]


# ---------- duże liczby naturalne (do dokładnego odczytu i zapisu liczb) ----------
# Liczba = tablica „cyfr” o podstawie 10^7, od najmniej znaczącej.
const _BASE := 10000000


static func _big_from_int(v: int) -> Array:
	var out: Array = []
	while v > 0:
		out.append(v % _BASE)
		v = v / _BASE
	return out


static func _big_from_digits(s: String) -> Array:
	var out: Array = []
	var i := s.length()
	while i > 0:
		var a := maxi(0, i - 7)
		out.append(int(s.substr(a, i - a)))
		i = a
	_big_trim(out)
	return out


static func _big_trim(a: Array) -> void:
	while a.size() > 0 and a[a.size() - 1] == 0:
		a.pop_back()


static func _big_mul_small(a: Array, k: int) -> void:
	var carry := 0
	for i in a.size():
		var v: int = a[i] * k + carry
		a[i] = v % _BASE
		carry = v / _BASE
	while carry > 0:
		a.append(carry % _BASE)
		carry = carry / _BASE


static func _big_mul_pow2(a: Array, n: int) -> void:
	while n >= 20:
		_big_mul_small(a, 1 << 20)
		n -= 20
	if n > 0:
		_big_mul_small(a, 1 << n)


static func _big_mul_pow5(a: Array, n: int) -> void:
	while n >= 13:
		_big_mul_small(a, 1220703125) # 5^13
		n -= 13
	if n > 0:
		_big_mul_small(a, int(pow(5, n)))


static func _big_mul_pow10(a: Array, n: int) -> void:
	if a.is_empty():
		return
	var limbs := n / 7
	for i in limbs:
		a.push_front(0)
	var r := n % 7
	if r > 0:
		_big_mul_small(a, int(pow(10, r)))


static func _big_cmp(a: Array, b: Array) -> int:
	if a.size() != b.size():
		return 1 if a.size() > b.size() else -1
	for i in range(a.size() - 1, -1, -1):
		if a[i] != b[i]:
			return 1 if a[i] > b[i] else -1
	return 0


static func _big_to_string(a: Array) -> String:
	if a.is_empty():
		return "0"
	var s := "%d" % a[a.size() - 1]
	for i in range(a.size() - 2, -1, -1):
		s += "%07d" % a[i]
	return s


## Bity liczby: [mantysa całkowita m, wykładnik e], x = m × 2^e (x > 0, skończona).
static func _frexp(x: float) -> Array:
	var buf := PackedByteArray()
	buf.resize(8)
	buf.encode_double(0, x)
	var bits := buf.decode_s64(0)
	var exp_bits := (bits >> 52) & 0x7FF
	var mant := bits & 0xFFFFFFFFFFFFF
	if exp_bits == 0:
		return [mant, -1074]
	return [mant | (1 << 52), exp_bits - 1075]


static func _from_bits(bits: int) -> float:
	var buf := PackedByteArray()
	buf.resize(8)
	buf.encode_s64(0, bits)
	return buf.decode_double(0)


static func _bits_of(x: float) -> int:
	var buf := PackedByteArray()
	buf.resize(8)
	buf.encode_double(0, x)
	return buf.decode_s64(0)


## Dokładny zapis dziesiętny liczby dodatniej: [cyfry, n], gdzie x = 0.cyfry × 10^n.
static func _exact_decimal(x: float) -> Array:
	var fr := _frexp(x)
	var m: int = fr[0]
	var e: int = fr[1]
	var big := _big_from_int(m)
	var shift := 0
	if e >= 0:
		_big_mul_pow2(big, e)
	else:
		_big_mul_pow5(big, -e)
		shift = -e
	var s := _big_to_string(big)
	var n := s.length() - shift
	var lead := 0
	while lead < s.length() - 1 and s[lead] == "0":
		lead += 1
	s = s.substr(lead)
	while s.length() > 1 and s[s.length() - 1] == "0":
		s = s.substr(0, s.length() - 1)
	return [s, n]


const _POW10: Array[float] = [1.0, 10.0, 100.0, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22]


## Dokładna wartość cyfry × 10^exp10 jako najbliższa liczba double (jak w JS).
## (Godot: String.to_float() i JSON potrafią pomylić się o 1 bit przy 16–17 cyfrach.)
static func parse_decimal(digits: String, exp10: int) -> float:
	var lead := 0
	while lead < digits.length() and digits[lead] == "0":
		lead += 1
	digits = digits.substr(lead)
	if digits == "":
		return 0.0
	while digits.length() > 1 and digits[digits.length() - 1] == "0":
		digits = digits.substr(0, digits.length() - 1)
		exp10 += 1
	if digits.length() <= 15 and absi(exp10) <= 22:
		var v := float(int(digits))
		return v * _POW10[exp10] if exp10 >= 0 else v / _POW10[-exp10]
	if digits.length() + exp10 > 310:
		return INF
	if digits.length() + exp10 < -330:
		return 0.0
	# przybliżenie, potem poprawka po dokładnym porównaniu z połówkami sąsiednich liczb
	var c := ("%se%d" % [digits, exp10]).to_float()
	var dec := _big_from_digits(digits)
	for _i in 8:
		if c == 0.0 or is_inf(c):
			return c
		var fr := _frexp(c)
		var m: int = fr[0]
		var e: int = fr[1]
		# górna połówka: (2m+1) × 2^(e-1); dolna: (2m-1) × 2^(e-1), a gdy m = 2^52 – (4m-1) × 2^(e-2)
		var cmp_up := _cmp_dec_mid(dec, exp10, 2 * m + 1, e - 1)
		if cmp_up > 0 or (cmp_up == 0 and (m & 1) == 1):
			c = _from_bits(_bits_of(c) + 1)
			continue
		var low_m := 2 * m - 1
		var low_e := e - 1
		if m == (1 << 52) and e > -1074:
			low_m = 4 * m - 1
			low_e = e - 2
		var cmp_low := _cmp_dec_mid(dec, exp10, low_m, low_e)
		if cmp_low < 0 or (cmp_low == 0 and (m & 1) == 1):
			c = _from_bits(_bits_of(c) - 1)
			continue
		return c
	return c


## Porównuje dec × 10^exp10 z mid × 2^e2 (dokładnie, na dużych liczbach).
static func _cmp_dec_mid(dec: Array, exp10: int, mid: int, e2: int) -> int:
	var left := dec.duplicate()
	var right := _big_from_int(mid)
	if exp10 >= 0:
		_big_mul_pow10(left, exp10)
	else:
		_big_mul_pow10(right, -exp10)
	if e2 >= 0:
		_big_mul_pow2(right, e2)
	else:
		_big_mul_pow2(left, -e2)
	return _big_cmp(left, right)


## Odczyt liczby z tekstu (jak Number("...") / JSON.parse w JS – dokładnie).
static func parse_number(s: String) -> float:
	s = s.strip_edges()
	var neg := false
	if s.begins_with("-"):
		neg = true
		s = s.substr(1)
	elif s.begins_with("+"):
		s = s.substr(1)
	var exp10 := 0
	var e_at := s.findn("e")
	if e_at >= 0:
		exp10 = int(s.substr(e_at + 1))
		s = s.substr(0, e_at)
	var dot := s.find(".")
	if dot >= 0:
		exp10 -= s.length() - dot - 1
		s = s.substr(0, dot) + s.substr(dot + 1)
	var v := parse_decimal(s, exp10)
	return -v if neg else v


## Number.prototype.toFixed z JS: dokładna wartość binarna liczby, połówki w górę (0.125 → "0.13").
static func to_fixed(x: float, digits: int = 0) -> String:
	if is_nan(x):
		return "NaN"
	if absf(x) >= 1e21:
		return _num_to_string(x)
	var neg := x < 0.0
	var ax := absf(x)
	var n := 0 # wynik jako liczba całkowita (wartość * 10^digits)
	var pow10 := 1
	for i in digits:
		pow10 *= 10
	var buf := PackedByteArray()
	buf.resize(8)
	buf.encode_double(0, ax)
	var bits := buf.decode_s64(0)
	var exp_bits := (bits >> 52) & 0x7FF
	var mant := bits & 0xFFFFFFFFFFFFF
	if exp_bits == 0:
		n = 0 # liczby podnormalne – w grze nie występują
	else:
		mant |= 1 << 52
		var e := exp_bits - 1075
		if e >= 0:
			if e > 10:
				n = int(ax) * pow10 # bardzo duże liczby (powyżej 2^63 nieobsługiwane)
			else:
				n = (mant << e) * pow10
		else:
			var k := -e
			if k > 62 or mant > 0x7FFFFFFFFFFFFFFF / pow10:
				n = int(round(ax * pow10))
			else:
				var num_scaled := mant * pow10
				var q := num_scaled >> k
				var rem := num_scaled & ((1 << k) - 1)
				var half := 1 << (k - 1)
				n = q + (1 if rem >= half else 0)
	var s := "%d" % n
	if digits > 0:
		while s.length() <= digits:
			s = "0" + s
		s = s.substr(0, s.length() - digits) + "." + s.substr(s.length() - digits)
	return ("-" + s) if neg else s


## String.prototype.padStart.
static func pad_start(s: String, length: int, fill: String = " ") -> String:
	if s.length() >= length or fill == "":
		return s
	var pad := ""
	while pad.length() < length - s.length():
		pad += fill
	return pad.substr(0, length - s.length()) + s


static var _fill_re: RegEx = null

## text.replace(/\{(\w+)\}/g, (_, k) => vars[k] ?? `{${k}}`) – wstawianie zmiennych do tekstów zdarzeń.
static func fill_text(text: String, vars: Dictionary) -> String:
	if _fill_re == null:
		_fill_re = RegEx.new()
		_fill_re.compile("\\{(\\w+)\\}")
	var out := ""
	var pos := 0
	for m in _fill_re.search_all(text):
		out += text.substr(pos, m.get_start() - pos)
		var k := m.get_string(1)
		var v: Variant = vars.get(k)
		out += ("{" + k + "}") if v == null else J.str(v)
		pos = m.get_end()
	return out + text.substr(pos)


## String.prototype.replace z tekstem (zamienia tylko PIERWSZE wystąpienie – jak w JS).
static func replace_first(s: String, what: String, with_text: String) -> String:
	var i := s.find(what)
	if i < 0:
		return s
	return s.substr(0, i) + with_text + s.substr(i + what.length())


# ---------- prawda / równość ----------

## Prawdziwość jak w JS: null, false, 0, NaN, "" → fałsz; tablice i słowniki (także puste) → prawda.
static func truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return v
		TYPE_INT:
			return v != 0
		TYPE_FLOAT:
			return v != 0.0 and not is_nan(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return String(v) != ""
	return true


## a === b z JS: różne typy → false (zamiast błędu), liczby int/float porównywane jako liczby,
## słowniki i tablice – ten sam obiekt (is_same), a nie ta sama zawartość.
static func eq(a: Variant, b: Variant) -> bool:
	var ta := typeof(a)
	var tb := typeof(b)
	var na := ta == TYPE_INT or ta == TYPE_FLOAT
	var nb := tb == TYPE_INT or tb == TYPE_FLOAT
	if na and nb:
		return float(a) == float(b)
	if ta == TYPE_STRING_NAME:
		ta = TYPE_STRING
	if tb == TYPE_STRING_NAME:
		tb = TYPE_STRING
	if ta != tb:
		return false
	if ta == TYPE_DICTIONARY or ta == TYPE_ARRAY or ta == TYPE_OBJECT:
		return is_same(a, b)
	return a == b


## a ?? b
static func nz(a: Variant, b: Variant) -> Variant:
	return b if a == null else a


## a || b (zwraca pierwszą „prawdziwą” wartość, jak w JS).
static func either(a: Variant, b: Variant) -> Variant:
	return a if truthy(a) else b


# ---------- tablice ----------

## arr.includes(v) – porównanie jak === (1 i 1.0 to ta sama liczba; w Godocie Array.has(1) nie znajdzie 1.0).
static func includes(arr: Variant, v: Variant) -> bool:
	if arr == null:
		return false
	for x in arr:
		if eq(x, v):
			return true
	return false


## arr.indexOf(v) – porównanie jak === (obiekty: ten sam obiekt).
static func index_of(arr: Array, v: Variant) -> int:
	for i in arr.size():
		if eq(arr[i], v):
			return i
	return -1


## arr[i] albo arr.at(i): poza zakresem → null (jak undefined w JS, zamiast błędu).
static func at(arr: Variant, i: int) -> Variant:
	if arr == null:
		return null
	var n: int = arr.size()
	if i < 0:
		i += n
	if i < 0 or i >= n:
		return null
	return arr[i]


## arr.find(pred) → element albo null.
static func find(arr: Array, pred: Callable) -> Variant:
	for x in arr:
		if pred.call(x):
			return x
	return null


## arr.findIndex(pred) → indeks albo -1.
static func find_index(arr: Array, pred: Callable) -> int:
	for i in arr.size():
		if pred.call(arr[i]):
			return i
	return -1


## arr.splice(start, count) – usuwa i zwraca usunięte elementy.
static func splice(arr: Array, start: int, count: int) -> Array:
	var n := arr.size()
	if start < 0:
		start = maxi(n + start, 0)
	start = mini(start, n)
	count = clampi(count, 0, n - start)
	var removed := arr.slice(start, start + count)
	for i in count:
		arr.remove_at(start)
	return removed


## Stabilne sortowanie w miejscu (jak Array.sort w JS). `cmp(a, b)` zwraca liczbę: < 0 – a przed b.
## (Godot: sort_custom nie jest stabilny, więc równe elementy mogłyby zamienić się miejscami.)
static func sort(arr: Array, cmp: Callable) -> Array:
	var n := arr.size()
	if n < 2:
		return arr
	var src := arr.duplicate()
	var dst := arr.duplicate()
	var width := 1
	while width < n:
		var lo := 0
		while lo < n:
			var mid := mini(lo + width, n)
			var hi := mini(lo + 2 * width, n)
			var i := lo
			var j := mid
			var k := lo
			while i < mid and j < hi:
				if _cmp_num(cmp.call(src[i], src[j])) <= 0.0:
					dst[k] = src[i]
					i += 1
				else:
					dst[k] = src[j]
					j += 1
				k += 1
			while i < mid:
				dst[k] = src[i]
				i += 1
				k += 1
			while j < hi:
				dst[k] = src[j]
				j += 1
				k += 1
			lo += 2 * width
		var t := src
		src = dst
		dst = t
		width *= 2
	for x in n:
		arr[x] = src[x]
	return arr


static func _cmp_num(r: Variant) -> float:
	if typeof(r) == TYPE_BOOL:
		return 1.0 if r else 0.0
	if r == null:
		return 0.0
	var f := float(r)
	return 0.0 if is_nan(f) else f


## Kopia tablicy posortowana stabilnie (jak [...arr].sort(cmp)).
static func sorted(arr: Array, cmp: Callable) -> Array:
	return sort(arr.duplicate(), cmp)


# ---------- obiekty ----------

## Object.keys(d) w kolejności JS: najpierw klucze-indeksy („0”, „12”) rosnąco, potem pozostałe w kolejności dodania.
static func keys(d: Variant) -> Array:
	if d == null:
		return []
	var ks: Array = d.keys()
	var has_index := false
	for k in ks:
		if _is_index_key(k):
			has_index = true
			break
	if not has_index:
		return ks
	var idx: Array = []
	var rest: Array = []
	for k in ks:
		if _is_index_key(k):
			idx.append(k)
		else:
			rest.append(k)
	idx.sort_custom(func(a, b): return int(a) < int(b))
	return idx + rest


static func _is_index_key(k: Variant) -> bool:
	if typeof(k) != TYPE_STRING and typeof(k) != TYPE_STRING_NAME:
		return typeof(k) == TYPE_INT
	var s := String(k)
	var n := s.length()
	if n == 0 or n > 10:
		return false
	if n > 1 and s[0] == "0":
		return false
	for c in s:
		if c < "0" or c > "9":
			return false
	return int(s) < 4294967295


## Object.values(d) w kolejności JS.
static func values(d: Variant) -> Array:
	var out: Array = []
	for k in keys(d):
		out.append(d[k])
	return out


## Object.entries(d) w kolejności JS: [[klucz, wartość], ...].
static func entries(d: Variant) -> Array:
	var out: Array = []
	for k in keys(d):
		out.append([k, d[k]])
	return out


## Głęboka kopia (jak JSON.parse(JSON.stringify(v)) dla zwykłych danych).
static func clone(v: Variant) -> Variant:
	if typeof(v) == TYPE_DICTIONARY or typeof(v) == TYPE_ARRAY:
		return v.duplicate(true)
	return v


## Object.assign(target, src) – płytkie scalenie (klucze z null też są kopiowane).
static func assign(target: Dictionary, src: Variant) -> Dictionary:
	if src == null:
		return target
	for k in keys(src):
		target[k] = src[k]
	return target


## { ...a, ...b } – nowy słownik.
static func merged(a: Variant, b: Variant) -> Dictionary:
	var out := {}
	assign(out, a)
	assign(out, b)
	return out


# ---------- JSON i skrót stanu (test zgodności) ----------

## Zamiana liczb całkowitych z JSON na float (tak jak w JS wszystkie liczby są jednego typu).
static func floatify(v: Variant) -> Variant:
	match typeof(v):
		TYPE_INT:
			return float(v)
		TYPE_ARRAY:
			for i in v.size():
				v[i] = floatify(v[i])
			return v
		TYPE_DICTIONARY:
			for k in v.keys():
				v[k] = floatify(v[k])
			return v
	return v


static var _num_re: RegEx = null

## Wczytanie JSON jak JSON.parse w JS: liczby jako float, DOKŁADNIE (długie ułamki przez parse_number).
## Zwraca null, gdy tekst nie jest poprawnym JSON-em.
static func parse_json(text: String) -> Variant:
	if _num_re == null:
		_num_re = RegEx.new()
		# tekst w cudzysłowie albo liczba – długie liczby zamieniamy na znacznik, żeby policzyć je dokładnie
		_num_re.compile("\"(?:[^\"\\\\]|\\\\.)*\"|-?\\d+(?:\\.\\d+)?(?:[eE][+-]?\\d+)?")
	var parts := PackedStringArray()
	var pos := 0
	var long_nums := false
	for m in _num_re.search_all(text):
		var tok := m.get_string()
		if tok[0] == "\"":
			continue
		var sig := tok.replace("-", "").replace(".", "")
		var epos := sig.findn("e")
		if epos >= 0:
			sig = sig.substr(0, epos)
		if sig.lstrip("0").length() <= 15 and epos < 0:
			continue # krótkie liczby Godot czyta dokładnie
		long_nums = true
		parts.append(text.substr(pos, m.get_start() - pos))
		parts.append("\"\u0001" + tok + "\"")
		pos = m.get_end()
	var src := text
	if long_nums:
		parts.append(text.substr(pos))
		src = "".join(parts)
	var json := JSON.new()
	if json.parse(src) != OK:
		return null
	return _fix_numbers(json.data) if long_nums else floatify(json.data)


static func _fix_numbers(v: Variant) -> Variant:
	match typeof(v):
		TYPE_INT:
			return float(v)
		TYPE_STRING:
			var s: String = v
			if s.length() > 1 and s.unicode_at(0) == 1:
				return parse_number(s.substr(1))
			return v
		TYPE_ARRAY:
			for i in v.size():
				v[i] = _fix_numbers(v[i])
			return v
		TYPE_DICTIONARY:
			for k in v.keys():
				v[k] = _fix_numbers(v[k])
			return v
	return v


## Kanoniczny zapis wartości do skrótu stanu – IDENTYCZNY jak `canon()` w scripts/parity/canon.js:
## klucze posortowane, klucze z null pominięte, liczby jako round(x * 1e6) (całkowite).
static func canon(v: Variant) -> String:
	var parts := PackedStringArray()
	_canon_into(v, parts)
	return "".join(parts)


static func _canon_into(v: Variant, out: PackedStringArray) -> void:
	match typeof(v):
		TYPE_NIL:
			out.append("null")
		TYPE_BOOL:
			out.append("true" if v else "false")
		TYPE_INT, TYPE_FLOAT:
			out.append(canon_num(float(v)))
		TYPE_STRING, TYPE_STRING_NAME:
			out.append(canon_str(String(v)))
		TYPE_ARRAY:
			out.append("[")
			var first := true
			for x in v:
				if not first:
					out.append(",")
				first = false
				_canon_into(x, out)
			out.append("]")
		TYPE_DICTIONARY:
			# klucz-liczba (błąd tłumaczenia – w JS klucze są zawsze tekstem) zapisujemy z „#”, żeby test go wykrył
			var names: Array = []
			var by_name := {}
			for k in v.keys():
				if v[k] == null:
					continue
				var name := String(k) if typeof(k) == TYPE_STRING or typeof(k) == TYPE_STRING_NAME else "#" + var_to_str(k)
				names.append(name)
				by_name[name] = k
			names.sort()
			out.append("{")
			var first := true
			for name in names:
				if not first:
					out.append(",")
				first = false
				out.append(canon_str(name))
				out.append(":")
				_canon_into(v[by_name[name]], out)
			out.append("}")
		_:
			out.append(canon_str(var_to_str(v)))


static func canon_num(x: float) -> String:
	if is_nan(x):
		return "NaN"
	if is_inf(x):
		return "Inf" if x > 0.0 else "-Inf"
	if absf(x) >= 1e12:
		return "E" + _num_to_string(x)
	var r := J.round(x * 1e6)
	return "%d" % int(r)


static func canon_str(s: String) -> String:
	var b := s.replace("\\", "\\\\").replace("\"", "\\\"")
	var out := ""
	var plain := true
	for c in b:
		if c.unicode_at(0) < 0x20:
			plain = false
			break
	if plain:
		return "\"" + b + "\""
	for c in b:
		var code := c.unicode_at(0)
		out += ("\\u%04x" % code) if code < 0x20 else c
	return "\"" + out + "\""


## Skrót SHA-1 kanonicznego zapisu (pierwsze 16 znaków).
static func hash_of(v: Variant) -> String:
	return canon(v).sha1_text().substr(0, 16)


## JSON.stringify z JS (zapis gry): kolejność kluczy jak w JS, liczby jak String(x) (1 → "1", nie "1.0"),
## liczby nieskończone → null. Dzięki temu zapis z Godota czyta wersja przeglądarkowa i odwrotnie.
static func stringify(v: Variant) -> String:
	var parts := PackedStringArray()
	_stringify_into(v, parts)
	return "".join(parts)


static func _stringify_into(v: Variant, out: PackedStringArray) -> void:
	match typeof(v):
		TYPE_NIL:
			out.append("null")
		TYPE_BOOL:
			out.append("true" if v else "false")
		TYPE_INT:
			out.append("%d" % v)
		TYPE_FLOAT:
			out.append("null" if is_nan(v) or is_inf(v) else _num_to_string(v))
		TYPE_STRING, TYPE_STRING_NAME:
			out.append(json_str(String(v)))
		TYPE_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT64_ARRAY:
			out.append("[")
			var first := true
			for x in v:
				if not first:
					out.append(",")
				first = false
				_stringify_into(x, out)
			out.append("]")
		TYPE_DICTIONARY:
			out.append("{")
			var first := true
			for k in keys(v):
				if not first:
					out.append(",")
				first = false
				out.append(json_str(str(k)))
				out.append(":")
				_stringify_into(v[k], out)
			out.append("}")
		_:
			out.append("null")


## Tekst w cudzysłowie jak w JSON.stringify (JS).
## (klucze i id powtarzają się tysiące razy – krótkie teksty pamiętamy)
static func json_str(s: String) -> String:
	if s.length() > 32:
		return _json_str(s)
	var q: Variant = _quoted.get(s)
	if q == null:
		q = _json_str(s)
		if _quoted.size() > 5000:
			_quoted.clear()
		_quoted[s] = q
	return q


static var _quoted := {}


static func _json_str(s: String) -> String:
	var needs := false
	for c in s:
		var code := c.unicode_at(0)
		if code < 0x20 or c == "\"" or c == "\\":
			needs = true
			break
	if not needs:
		return "\"" + s + "\""
	var out := ""
	for c in s:
		var code := c.unicode_at(0)
		match c:
			"\"":
				out += "\\\""
			"\\":
				out += "\\\\"
			"\n":
				out += "\\n"
			"\r":
				out += "\\r"
			"\t":
				out += "\\t"
			"\b":
				out += "\\b"
			"\f":
				out += "\\f"
			_:
				out += ("\\u%04x" % code) if code < 0x20 else c
	return "\"" + out + "\""


# --- atan2 jak w V8 (fdlibm, e_atan2.c + s_atan.c) ---
# Wbudowany atan2 Godota różni się od V8 na ostatnim bicie, a kąt trasy wpływa na stan gry.
# Stałe zapisane bitami, bo Godot czyta długie literały liczbowe niedokładnie.
static var _atan_k: Dictionary = {}


static func _atan_const() -> Dictionary:
	if _atan_k.is_empty():
		var b := func(arr: Array) -> Array: return arr.map(func(v): return _from_bits(v))
		_atan_k = {
			"hi": b.call([0x3fddac670561bb4f, 0x3fe921fb54442d18, 0x3fef730bd281f69b, 0x3ff921fb54442d18]),
			"lo": b.call([0x3c7a2b7f222f65e2, 0x3c81a62633145c07, 0x3c7007887af0cbbd, 0x3c91a62633145c07]),
			"aT": b.call([0x3fd555555555550d, -0x403666666667143c, 0x3fc24924920083ff, -0x40438e3901dce98f,
				0x3fb745cdc54c206e, -0x404c4f0d508b6593, 0x3fb10d66a0d03d51, -0x405221d2ad210266,
				0x3fa97b4b24760deb, -0x405d4bbbd39593d1, 0x3f90ad3ae322da11]),
			"pi_o_4": _from_bits(0x3fe921fb54442d18),
			"pi_o_2": _from_bits(0x3ff921fb54442d18),
			"pi": _from_bits(0x400921fb54442d18),
			"pi_lo": _from_bits(0x3ca1a62633145c07),
		}
	return _atan_k


static func _hi_word(x: float) -> int:
	return _bits_of(x) >> 32


static func atan(x: float) -> float:
	var k := _atan_const()
	var hx := _hi_word(x)
	var ix := hx & 0x7fffffff
	var id := -1
	if ix >= 0x44100000:
		if is_nan(x):
			return x
		return (k.hi[3] + k.lo[3]) if hx > 0 else (-k.hi[3] - k.lo[3])
	if ix < 0x3fdc0000:
		if ix < 0x3e400000:
			return x
	else:
		x = absf(x)
		if ix < 0x3ff30000:
			if ix < 0x3fe60000:
				id = 0
				x = (2.0 * x - 1.0) / (2.0 + x)
			else:
				id = 1
				x = (x - 1.0) / (x + 1.0)
		elif ix < 0x40038000:
			id = 2
			x = (x - 1.5) / (1.0 + 1.5 * x)
		else:
			id = 3
			x = -1.0 / x
	var a: Array = k.aT
	var z := x * x
	var w := z * z
	var s1: float = z * (a[0] + w * (a[2] + w * (a[4] + w * (a[6] + w * (a[8] + w * a[10])))))
	var s2: float = w * (a[1] + w * (a[3] + w * (a[5] + w * (a[7] + w * a[9]))))
	if id < 0:
		return x - x * (s1 + s2)
	var r: float = k.hi[id] - ((x * (s1 + s2) - k.lo[id]) - x)
	return -r if hx < 0 else r


static func atan2(y: float, x: float) -> float:
	if is_nan(x) or is_nan(y):
		return NAN
	var k := _atan_const()
	var bx := _bits_of(x)
	var by := _bits_of(y)
	var hx := bx >> 32
	var lx := bx & 0xffffffff
	var ix := hx & 0x7fffffff
	var hy := by >> 32
	var ly := by & 0xffffffff
	var iy := hy & 0x7fffffff
	if hx == 0x3ff00000 and lx == 0:
		return J.atan(y)
	var m := (1 if hy < 0 else 0) | (2 if hx < 0 else 0)
	if (iy | ly) == 0:
		if m < 2:
			return y
		return k.pi if m == 2 else -k.pi
	if (ix | lx) == 0:
		return -k.pi_o_2 if hy < 0 else k.pi_o_2
	if ix == 0x7ff00000:
		if iy == 0x7ff00000:
			return [k.pi_o_4, -k.pi_o_4, 3.0 * k.pi_o_4, -3.0 * k.pi_o_4][m]
		return [0.0, -0.0, k.pi, -k.pi][m]
	if iy == 0x7ff00000:
		return -k.pi_o_2 if hy < 0 else k.pi_o_2
	var e := (iy - ix) >> 20
	var z := 0.0
	if e > 60:
		z = k.pi_o_2 + 0.5 * k.pi_lo
		m &= 1
	elif hx < 0 and e < -60:
		z = 0.0
	else:
		z = J.atan(absf(y / x))
	match m:
		0:
			return z
		1:
			return -z
		2:
			return k.pi - (z - k.pi_lo)
	return (z - k.pi_lo) - k.pi
