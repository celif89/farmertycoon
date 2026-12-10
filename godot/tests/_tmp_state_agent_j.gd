extends SceneTree
func _initialize() -> void:
	print("T1 ", J.fill_text("a {x} b", {"x": 10.0}))
	print("T2 ", J.str([1.0, 2.5]))
	quit(0)
