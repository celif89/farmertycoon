extends TestCase
## Wersja przeglądarkowa nie widzi czcionek systemu: każdy znak użyty w grze musi być w Nunito albo w czcionkach zapasowych
## (EmojiWeb, SymbolsWeb). Brakuje? Uruchom `python3 scripts/web-fonts.py` i dodaj zmienione pliki do repozytorium.

## U+FE0F – niewidoczny znacznik „kolorowe emoji”, U+200D – łącznik, U+26F6 – ⛶ pełny ekran (przycisku nie ma w przeglądarce).
const IGNORED := [0xFE0F, 0x200D, 0x26F6]


func test_every_character_has_a_glyph() -> void:
	var fonts: Array = [UITheme.font("regular")]
	fonts.append_array(UITheme.web_fallbacks())
	check_eq(float(fonts.size()), 3.0, "Nunito + dwie czcionki zapasowe")
	var files: Array[String] = []
	for dir in ["res://ui", "res://view", "res://game", "res://sim", "res://data"]:
		_collect(dir, files)
	check(files.size() > 100, "lista plików gry")
	var missing := {}
	for path in files:
		var text := FileAccess.get_file_as_string(path)
		for i in text.length():
			var c := text.unicode_at(i)
			if c < 127 or missing.has(c) or c in IGNORED:
				continue
			if not fonts.any(func(f: Font) -> bool: return f.has_char(c)):
				missing[c] = path
	for c in missing:
		check(false, "brak znaku %s (U+%X) – %s" % [String.chr(c), c, missing[c]])


func _collect(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") or f.ends_with(".json"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_collect(dir + "/" + d, out)
