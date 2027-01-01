extends SceneTree
## Uruchamia wszystkie testy Godota bez okna:
##   godot --headless --path godot --script res://tests/run_tests.gd [-- nazwa_pliku]
## Kod wyjścia 0 = wszystko przeszło, 1 = błędy.


var exit_code := 1


## Błąd skryptu przerywa test po cichu, więc bez tego taki test „przechodził”. Teraz każdy błąd to nieudany test.
class ErrCatcher extends Logger:
	var errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			errors.append("%s @ %s:%d" % [rationale if rationale != "" else code, file.get_file(), line])


func _initialize() -> void:
	# Cała praca w osobnej funkcji: błąd skryptu przerywa tylko ją, a quit() i tak się wykona
	# (inaczej Godot bez okna „wisi” po błędzie). _initialize (nie _init): autoload Game już jest – testy interfejsu go używają.
	_run()
	quit(exit_code)


func _run() -> void:
	load("res://ui/kit.gd").set("instant", true) # testy nie mają klatek – okna budują wszystko od razu
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]
	var files: Array[String] = []
	# testy logiki (res://tests) i interfejsu (res://tests/ui)
	for dir in ["res://tests", "res://tests/ui"]:
		var dir_files: Array[String] = []
		for f in DirAccess.get_files_at(dir):
			if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd" and (filter == "" or f.contains(filter)):
				dir_files.append(("ui/" if dir.ends_with("/ui") else "") + f)
		dir_files.sort()
		files.append_array(dir_files)
	var total := 0
	var failed := 0
	var t0 := Time.get_ticks_msec()
	var catcher := ErrCatcher.new()
	OS.add_logger(catcher)
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("✗ nie da się wczytać ", f)
			failed += 1
			continue
		var inst: TestCase = script.new()
		for m in script.get_script_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			total += 1
			inst.current = f.get_file().get_basename() + "." + name
			var before := inst.failures.size()
			var t := Time.get_ticks_msec()
			catcher.errors.clear()
			inst.call(name)
			for e in catcher.errors:
				inst.failures.append("%s: błąd skryptu: %s" % [inst.current, e])
			var ms := Time.get_ticks_msec() - t
			if inst.failures.size() > before:
				failed += 1
				print("✗ ", inst.current, " (", ms, " ms)")
				for i in range(before, mini(inst.failures.size(), before + 8)):
					print("    ", inst.failures[i])
			else:
				print("✓ ", inst.current, " (", ms, " ms)")
	print("")
	print("Testy: %d, nieudane: %d, czas %.1f s" % [total, failed, (Time.get_ticks_msec() - t0) / 1000.0])
	exit_code = 1 if failed > 0 or total == 0 else 0
