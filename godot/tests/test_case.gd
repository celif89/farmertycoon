class_name TestCase
extends RefCounted
## Bazowa klasa testów (własny mały framework – bez wtyczek, działa w trybie bez okna).
## Test = plik tests/test_*.gd z klasą „extends TestCase” i funkcjami test_*().

var failures: Array[String] = []
var current := ""


func check(cond: bool, msg: String = "") -> bool:
	if not cond:
		failures.append("%s: %s" % [current, msg if msg != "" else "warunek nie spełniony"])
	return cond


func check_eq(actual: Variant, expected: Variant, msg: String = "") -> bool:
	var ok: bool = J.eq(actual, expected) if (typeof(actual) != TYPE_DICTIONARY and typeof(actual) != TYPE_ARRAY) else actual == expected
	if not ok:
		failures.append("%s: %s oczekiwano %s, jest %s" % [current, msg, var_to_str(expected), var_to_str(actual)])
	return ok


func check_near(actual: float, expected: float, eps: float = 1e-9, msg: String = "") -> bool:
	if absf(actual - expected) > eps:
		failures.append("%s: %s oczekiwano %s, jest %s" % [current, msg, expected, actual])
		return false
	return true


func load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		failures.append("%s: brak pliku %s" % [current, path])
		return null
	return J.parse_json(f.get_as_text())
