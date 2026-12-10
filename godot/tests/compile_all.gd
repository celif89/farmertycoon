extends SceneTree
## Sprawdza, czy wszystkie skrypty projektu się kompilują:
##   godot --headless --path godot --script res://tests/compile_all.gd [-- katalog]

var code := 1


func _initialize() -> void:
	_run()
	quit(code)


func _run() -> void:
	var dir := "res://"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	var files := []
	_collect(dir, files)
	var bad := 0
	for f in files:
		if f.ends_with("compile_all.gd") or f.ends_with("run_tests.gd"):
			continue
		var s = load(f)
		if s == null or not s.can_instantiate():
			bad += 1
			print("✗ ", f)
	print("Skrypty: %d, z błędami: %d" % [files.size(), bad])
	code = 1 if bad > 0 else 0


func _collect(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with("."):
			_collect(dir.path_join(d), out)
