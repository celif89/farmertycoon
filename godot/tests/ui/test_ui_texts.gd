extends TestCase
## Teksty interfejsu (port tests/uiTexts.test.js + liczby i kwoty po polsku).


func _sim_files(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_sim_files(dir.path_join(d), out)


## Każdy kod błędu, który symulacja może zwrócić graczowi (_fail("kod") / {"error": "kod"}), ma polski tekst w UITexts.ERRORS.
func test_every_sim_error_has_polish_text() -> void:
	var files: Array = []
	_sim_files("res://sim", files)
	check(files.size() > 20, "za mało plików symulacji: %d" % files.size())
	var re := RegEx.create_from_string("(?:fail\\(|\"error\":\\s*)\"([a-zA-Z]+)\"")
	var missing: Array = []
	var seen := 0
	for path in files:
		var f := FileAccess.open(path, FileAccess.READ)
		for line in f.get_as_text().split("\n"):
			if line.strip_edges().begins_with("#"):
				continue # komentarze (tam bywa przykładowe {"error": "kod"})
			for m in re.search_all(line):
				seen += 1
				var code := m.get_string(1)
				if not UITexts.ERRORS.has(code) and not missing.has(code):
					missing.append("%s (%s)" % [code, path.get_file()])
	check(seen > 100, "znaleziono tylko %d kodów" % seen)
	check_eq(missing, [], "kody bez tekstu:")


func test_error_text_fallback() -> void:
	check_eq(UITexts.error_text("notEnoughCash"), UITexts.ERRORS.notEnoughCash)
	check(UITexts.error_text("zupelnieNowyKod") != "", "nieznany kod też ma jakiś tekst")
	check(UITexts.error_text(null) != "", "brak kodu też ma tekst")


func test_plural_and_money() -> void:
	check_eq(UITexts.n_eggs(1), "1 jajko")
	check_eq(UITexts.n_eggs(3), "3 jajka")
	check_eq(UITexts.n_eggs(5), "5 jajek")
	check_eq(UITexts.n_eggs(22), "22 jajka")
	check_eq(UITexts.n_eggs(12), "12 jajek")
	check_eq(UITexts.zl(12.5), "12,50 zł")
	check_eq(UITexts.zl(-3), "-3,00 zł")
	check_eq(UITexts.zl(12345.678), "12 345,68 zł")


func test_bbcode_escape() -> void:
	check_eq(UITexts.bb("[b]Kura[/b]"), "[lb]b[rb]Kura[lb]/b[rb]")
	check_eq(UITexts.bb("zwykły tekst"), "zwykły tekst")


func test_tutorial_matches_done_if() -> void:
	var T: GDScript = load("res://ui/tutorial.gd")
	check(T.matches({"type": "panelOpened", "panel": "hive:12"}, {"panel": "hive"}), "luźne porównanie tekstów")
	check(T.matches({"type": "fieldWorkDone", "action": "water"}, {"action": "water"}))
	check(not T.matches({"type": "fieldWorkDone", "action": "sow"}, {"action": "water"}))
	check(T.matches({"type": "sold"}, null), "brak warunków = pasuje")
