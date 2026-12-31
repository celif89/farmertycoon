extends RefCounted
## Zapis automatyczny „po kawałku”: tekst zapisu powstaje przez kilka–kilkanaście klatek, najwyżej BUDGET_US na klatkę.
## Pisany naraz zatrzymywał grę co minutę na kilkadziesiąt milisekund (widać było szarpnięcie).
## Wynik jest identyczny z J.stringify(dane) – sprawdza to test_save.gd.

const BUDGET_US := 1500
## Tak głęboko dzielimy dane na kawałki (stan → gospodarstwa → gospodarstwo → zwierzęta → sztuka).
const SPLIT_DEPTH := 5

var _stack: Array = [] # [kontener, klucze (null = tablica), indeks]
var _out := PackedStringArray()


## data – kopia danych (gra w tym czasie idzie dalej).
func _init(data: Dictionary) -> void:
	_open(data)


func _open(v: Variant) -> void:
	_out.append("{" if v is Dictionary else "[")
	_stack.append([v, J.keys(v) if v is Dictionary else null, 0])


## Jeden kawałek pracy. true = gotowe (tekst w text()).
func step(budget_us: int = BUDGET_US) -> bool:
	var t0 := Time.get_ticks_usec()
	while not _stack.is_empty():
		var top: Array = _stack[-1]
		var i: int = top[2]
		var keys: Variant = top[1]
		if i >= (keys.size() if keys != null else top[0].size()):
			_out.append("}" if keys != null else "]")
			_stack.pop_back()
			continue
		top[2] = i + 1
		if i > 0:
			_out.append(",")
		var v: Variant
		if keys != null:
			_out.append(J.json_str(str(keys[i])))
			_out.append(":")
			v = top[0][keys[i]]
		else:
			v = top[0][i]
		if (v is Dictionary or v is Array) and _stack.size() < SPLIT_DEPTH:
			_open(v)
		else:
			J._stringify_into(v, _out)
		if Time.get_ticks_usec() - t0 > budget_us:
			return false
	return true


func text() -> String:
	return "".join(_out)
