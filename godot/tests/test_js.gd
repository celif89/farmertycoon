extends TestCase
## Funkcje J (odtworzenie zachowania JavaScriptu) kontra wzorcowe wyniki z Node (tests/fixtures/js_semantics.json).

var fx: Dictionary


func _init() -> void:
	var f := FileAccess.open("res://tests/fixtures/js_semantics.json", FileAccess.READ)
	fx = J.parse_json(f.get_as_text())


func test_round() -> void:
	for row in fx.round:
		check_eq(J.round(row[0]), row[1], "Math.round(%s)" % row[0])


func test_str() -> void:
	for row in fx.str:
		check_eq(J.str(row[0]), row[1], "String(%s)" % row[1])


func test_to_fixed() -> void:
	for row in fx.toFixed:
		check_eq(J.to_fixed(row[0], int(row[1])), row[2], "toFixed(%s, %d)" % [row[0], row[1]])


func test_atan2() -> void:
	for row in fx.atan2:
		check_eq(J.atan2(row[0], row[1]), row[2], "atan2(%s, %s)" % [row[0], row[1]])


func test_hypot() -> void:
	for row in fx.hypot:
		check_eq(J.hypot(row[0], row[1]), row[2], "hypot(%s, %s)" % [row[0], row[1]])


func test_rng() -> void:
	var st := {"rng": float(SimRng.seed_to_uint32(fx.rng.seed))}
	for v in fx.rng.values:
		if not check_eq(SimRng.random(st), v, "random()"):
			return
	check_eq(st.rng, fx.rng.final, "stan generatora")


func test_seed() -> void:
	for row in fx.seeds:
		check_eq(float(SimRng.seed_to_uint32(row[0])), row[1], "seedToUint32(%s)" % [row[0]])


func test_canon() -> void:
	check_eq(J.canon(fx.canon.value), fx.canon.canon, "canon")
	check_eq(J.hash_of(fx.canon.value), fx.canon.hash, "hash")


func test_keys() -> void:
	check_eq(J.keys(J.parse_json(fx.keys.json)), fx.keys.keys, "Object.keys")


func test_sort() -> void:
	var arr: Array = fx.sort.input.duplicate()
	J.sort(arr, func(a, b): return a.v - b.v)
	var ids: Array = arr.map(func(x): return x.id)
	check_eq(ids, fx.sort.output, "stabilne sortowanie")


func test_parse_number() -> void:
	for row in fx.parse:
		var bits := J._bits_of(J.parse_number(row[0]))
		check_eq("%d" % bits, row[1], "parse_number(%s)" % row[0])


func test_stringify() -> void:
	check_eq(J.stringify(J.parse_json(fx.stringify.json)), fx.stringify.out, "JSON.stringify")
