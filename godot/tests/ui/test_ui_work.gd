extends TestCase
## Okna budują się po kawałku (UIPanel.part / row_list / later, tabela z „podpisem” wiersza): niezmienione wiersze zostają,
## ukryte zakładki czekają, a zaległa praca kończy się w następnych klatkach.

const DataTable := preload("res://ui/widgets/table.gd")

## W testach drzewo jeszcze nie działa, więc widoczność czytamy wprost z kontenera.
class Panel1 extends UIPanel:
	func shown(box: Control) -> bool:
		return box.visible


var _made: Array = []


func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root


func _panel() -> Array:
	var host := VBoxContainer.new()
	_root().add_child(host)
	var p := Panel1.new()
	host.add_child(p)
	_made = []
	return [p, host]


func _item(id: String, sig: Variant) -> Array:
	return [id, sig, func() -> Control:
		_made.append(id)
		var l := Label.new()
		l.text = "%s:%s" % [id, str(sig)]
		return l]


func _texts(box: Node) -> Array:
	return box.get_children().map(func(c: Node) -> String: return (c as Label).text)


func test_row_list_keeps_unchanged_rows() -> void:
	var made := _panel()
	var p: UIPanel = made[0]
	var box := VBoxContainer.new()
	made[1].add_child(box)
	p.row_list("x", box, [_item("a", 1), _item("b", 1), _item("c", 1)])
	check_eq(_texts(box), ["a:1", "b:1", "c:1"])
	var b := box.get_child(1)
	_made.clear()
	p.row_list("x", box, [_item("c", 2), _item("b", 1), _item("d", 1)])
	check_eq(_texts(box), ["c:2", "b:1", "d:1"], "nowa kolejność, zmieniony i dodany wiersz")
	check_eq(_made, ["c", "d"], "powstają tylko zmienione i nowe")
	check(box.get_child(1) == b, "niezmieniony wiersz to ten sam węzeł")
	made[1].free()


func test_hidden_part_waits() -> void:
	var made := _panel()
	var p: UIPanel = made[0]
	var box := VBoxContainer.new()
	made[1].add_child(box)
	var count := [0]
	var render := func() -> void: count[0] += 1
	UIKit.instant = false
	box.visible = false
	p.part("k", box, 1, render)
	p._process(0.0)
	check_eq(count[0], 0, "ukryta zakładka nic nie kosztuje")
	box.visible = true
	UIKit._work_usec = 0
	p.part("k", box, 1, render)
	check_eq(count[0], 1, "po pokazaniu – od razu")
	p.part("k", box, 1, render)
	check_eq(count[0], 1, "bez zmian – nic")
	UIKit.instant = true
	made[1].free()


func test_busy_frame_postpones_work() -> void:
	var made := _panel()
	var p: UIPanel = made[0]
	var box := VBoxContainer.new()
	made[1].add_child(box)
	UIKit.instant = false
	UIKit.may_work()
	UIKit._work_usec = 1000000 # ta klatka jest już pełna
	p.row_list("x", box, [_item("a", 1), _item("b", 1)])
	check_eq(_texts(box), [], "praca czeka")
	p.row_list("x", box, [_item("b", 2)]) # zanim przyszła kolej, „a” zniknęło, a „b” się zmieniło
	UIKit._work_usec = 0 # następna klatka
	p._process(0.0)
	check_eq(_texts(box), ["b:2"], "zostaje tylko aktualny stan")
	check_eq(_made, ["b"])
	UIKit.instant = true
	made[1].free()


func test_table_rebuilds_only_changed_rows() -> void:
	var t: Control = DataTable.new()
	t.call("setup", [{"id": "name", "title": "Towar"}, {"id": "n", "title": "Ile", "sort": func(r: Dictionary) -> float: return r.n}], {"key": "name"})
	_root().add_child(t)
	var built: Array = []
	var cell := func(r: Dictionary, col: String) -> Variant:
		if col == "n":
			built.append(r.name)
		return str(r[col])
	var sig := func(r: Dictionary) -> Array: return [r.n]
	var order := func() -> Array: return (t.get("_left") as Node).get_children().slice(1).map(func(c: Node) -> String: return (c.get_child(0) as Label).text)
	t.call("set_rows", [{"name": "jajko", "n": 3.0}, {"name": "mleko", "n": 1.0}], cell, sig)
	check_eq(order.call(), ["jajko", "mleko"])
	built.clear()
	t.call("set_rows", [{"name": "jajko", "n": 3.0}, {"name": "miód", "n": 2.0}, {"name": "mleko", "n": 5.0}], cell, sig)
	check_eq(order.call(), ["jajko", "miód", "mleko"])
	check_eq(built, ["miód", "mleko"], "jajko bez zmian")
	built.clear()
	t.call("_on_header", t.get("columns")[1])
	check_eq(order.call(), ["miód", "jajko", "mleko"], "sortowanie")
	check_eq(built, [], "sortowanie tylko przestawia wiersze")
	var right: Node = t.get("_right")
	check_eq(((right.get_child(1)).get_child(0) as Label).text, "2.0", "komórki idą za swoim wierszem")
	t.free()


func test_table_name_and_cells_have_equal_height() -> void:
	var t: Control = DataTable.new()
	t.call("setup", [{"id": "name", "title": "Towar"}, {"id": "n", "title": "Ile"}], {"key": "name"})
	_root().add_child(t)
	t.call("set_rows", [{"name": "a", "h": 80.0}, {"name": "b", "h": 10.0}], func(r: Dictionary, col: String) -> Variant:
		if col == "name":
			return r.name
		var c := Control.new()
		c.custom_minimum_size.y = r.h
		return c)
	for i in [1, 2]:
		var l: Control = (t.get("_left") as Node).get_child(i)
		var r: Control = (t.get("_right") as Node).get_child(i)
		check_eq(l.custom_minimum_size.y, r.custom_minimum_size.y, "wiersz %d" % i)
		check(r.custom_minimum_size.y >= r.get_child(0).custom_minimum_size.y, "treść się mieści")
	t.free()


func test_vanished_object_has_a_name() -> void:
	var tools: GDScript = load("res://ui/object_tools.gd")
	check_eq(tools.label_of(tools.find("nie-ma-takiego")).size(), 2, "przestawiana rzecz zniknęła – okno dalej działa")
