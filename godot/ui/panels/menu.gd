extends UIPanel
## Menu gry (src/ui/panels/menu.js): zapis, wczytanie, nowa gra, eksport/import, samouczek, poziom trudności,
## wielkość interfejsu, okna (kompaktowe/normalne, przywróć układ), grafika, pełny ekran, sterowanie, dziennik problemów.

const WorldText := preload("res://ui/world_text.gd")
const MODE_NAMES := {"free": "🌻 Swobodna gra", "scenario": "📖 Scenariusz", "sandbox": "🏖️ Piaskownica"}


func title() -> String:
	return "📜 Menu gry"


func width() -> float:
	return 520.0


## Po zmianie ustawienia: menu otwiera się od nowa (z zaznaczonym wyborem).
func _reopen() -> void:
	ui.windows.close(true)
	ui.open_panel("menu")


func _choice_row(parent: Control, items: Array, current: Variant, on_pick: Callable) -> HFlowContainer:
	var row := buttons(parent)
	for it in items:
		var v: Variant = it[0]
		var go := func() -> void:
			on_pick.call(v)
			_reopen()
		row.add_child(button(it[1], go, "primary small" if J.eq(v, current) else "small"))
	return row


func build(b: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	b.add_child(grid)
	var items := [
		["▶ Wróć do gry", close, "primary"],
		["💾 Zapisz grę", func() -> void: ui.save_game(true), ""],
		["📂 Wczytaj grę", func() -> void: ui.load_game(), ""],
		["🆕 Nowa gra", func() -> void: ui.open_new_game(), ""],
		["⬇️ Eksportuj zapis do pliku", func() -> void: ui.export_save(), ""],
		["⬆️ Importuj zapis z pliku", func() -> void: ui.import_save(), ""],
		["🎓 Samouczek od nowa", func() -> void: ui.restart_tutorial(), ""],
		["🩺 Dziennik problemów", func() -> void: ui.open_panel("problems"), ""],
	]
	for it in items:
		var bt := button(it[0], it[1], it[2])
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
		grid.add_child(bt)
	_game_info(b)
	# poziom trudności
	var st: Dictionary = state.settings.difficulty
	var cur := "Własne ustawienia"
	if st.level != "custom":
		for l in data.difficulty.levels:
			if l.id == st.level:
				cur = l.name
	var s := section("Poziom trudności: %s" % cur)
	var easier: Array = data.difficulty.levels.filter(func(l: Dictionary) -> bool: return float(l.rank) < float(st.rank))
	if easier.is_empty():
		note(s, "Łatwiej już się nie da. 🙂")
	else:
		var row := buttons(s)
		for l in easier:
			var id: String = l.id
			row.add_child(button("Obniż na „%s”" % l.name, func() -> void:
				dispatch({"type": "setDifficulty", "level": id})
				close(), "small"))
	var cols := UIKit.columns(b, 230.0)
	var s1 := section("Wielkość interfejsu", cols)
	_choice_row(s1, [[0.8, "80%"], [1.0, "100%"], [1.2, "120%"], [1.4, "140%"]], ui.ui_scale, func(v: Variant) -> void: ui.set_ui_scale(float(v)))
	var s2 := section("Okna", cols)
	var row2 := _choice_row(s2, [["compact", "▤ Kompaktowe"], ["normal", "▢ Normalne"]], ui.density, func(v: Variant) -> void: ui.set_density(str(v)))
	row2.add_child(button("↺ Przywróć układ okien", func() -> void:
		ui.windows.reset_layout()
		_reopen(), "small"))
	note(s2, "Okna pamiętają miejsce i rozmiar. Rozmiar zmienisz, ciągnąc za prawą albo dolną krawędź okna (lub róg ◢); dwuklik w róg – rozmiar domyślny.")
	var s3 := section("Grafika")
	var row3 := _choice_row(s3, [["auto", "Automatycznie"], ["high", "Ładna"], ["balanced", "Średnia"], ["fast", "Szybka"]], ui.quality, func(v: Variant) -> void: ui.set_quality(str(v)))
	if ui.can_fullscreen():
		row3.add_child(button("⛶ Pełny ekran", func() -> void: ui.toggle_fullscreen(), "small"))
	note(s3, "Gdy gra się tnie (np. na starszym tablecie), wybierz „Średnia” albo „Szybka”. Na wynik gry nie ma to wpływu.")
	var cols2 := UIKit.columns(b, 300.0)
	var s4 := section("Tablet", cols2)
	for t in [
		"[b]Jeden palec[/b] – przesuwanie widoku, [b]stuknięcie[/b] – jak kliknięcie",
		"[b]Dwa palce[/b] – rozsuń / zsuń, żeby przybliżyć / oddalić; skręć palcami, żeby obrócić widok",
		"[b]Przytrzymaj palec[/b] na obiekcie – podpowiedź",
		"Przyciski w lewym dolnym rogu: + / − zoom, ↺ ↻ obrót, 🏠 powrót do gospodarstwa",
		"Budowa: stuknij miejsce albo przeciągnij budynek palcem, aż będzie zielony, i stuknij [b]Postaw[/b]",
		"Coś stoi w złym miejscu? W oknie tej rzeczy na dole są przyciski [b]📍 Przestaw[/b] i [b]🗑️ Usuń[/b] (cała lista: 🔨 Budowa)",
	]:
		s4.add_child(_li(t))
	var s5 := section("Klawiatura i mysz", cols2)
	for t in [
		"[b]Lewy przycisk – kliknij i trzymaj[/b] (albo [b]WASD / strzałki[/b]) – przesuwanie widoku",
		"[b]Wciśnięte kółko[/b] (albo [b]prawy przycisk[/b]) i ruch myszą – obracanie i pochylanie widoku",
		"[b]Kółko myszy[/b] – przybliżanie i oddalanie",
		"[b]Q / E[/b] – obrót kamery o 90°",
		"[b]Spacja[/b] – pauza, [b]1 / 2 / 3 / 4[/b] – prędkość ×1 / ×2 / ×4 / ×8",
		"[b]K[/b] – umiejętności, [b]R[/b] – rozwój, [b]B[/b] – budowa, [b]I[/b] – statystyki, [b]O[/b] – zamówienia, [b]P[/b] – pole, [b]G[/b] – gospodarstwo, [b]M[/b] – miasteczko",
		"[b]Esc[/b] – zamknij okno / menu. Okna można przeciągać za nagłówek i rozciągać za brzeg.",
		"[b]Kliknij[/b] kurnik, sklep, targ, tablicę ogłoszeń albo Krysię; kliknij kurę, by ją zaczepić",
	]:
		s5.add_child(_li(t))
	note(b, "Gra zapisuje się sama co dzień gry, przy pauzie w tle i przy zamykaniu.")


func _li(t: String) -> RichTextLabel:
	var r := UIKit.rich("• " + t)
	r.add_theme_font_size_override("normal_font_size", 13)
	r.add_theme_font_size_override("bold_font_size", 13)
	return r


## Etap 5: co to za gra – tryb, start, kod wsi (z kopiowaniem) i opis wsi; przejście do drugiego zapisu.
func _game_info(b: VBoxContainer) -> void:
	var d := data
	var st := state
	var m: String = ui.mode()
	var dev: Variant = player.get("development")
	var start: Variant = d.starts.starts.get(dev.get("start")) if dev is Dictionary and dev.get("start") != null else null
	var scen: Variant = d.scenarios.scenarios.get(st.scenario.id) if st.get("scenario") is Dictionary else null
	var code: Variant = st.world.get("code") if st.get("world") is Dictionary else null
	var other := "main" if Game.slot == "sandbox" else "sandbox"
	var info: Variant = ui.save_info(other)
	var s := section("Ta gra")
	s.add_child(UIKit.rich("[b]%s[/b]%s%s" % [MODE_NAMES.get(m, m), (" – %s %s" % [scen.icon, scen.name]) if scen != null else "",
		(" · start: %s %s" % [start.icon, start.name]) if start != null else ""]))
	if code != null:
		var row := UIKit.row(s)
		row.add_child(UIKit.label("🗺️ Kod wsi:"))
		var cl := UIKit.label(str(code), "Big")
		cl.add_theme_font_override("font", UITheme.font("black"))
		row.add_child(cl)
		var c: String = str(code)
		row.add_child(button("📋 Kopiuj", func() -> void:
			var ok := WorldText.copy_text(c)
			ui.toast("📋 Skopiowano kod wsi: %s" % c if ok else "Kod wsi: %s – przepisz go ręcznie." % c, "good" if ok else "info"), "small"))
	else:
		note(s, "Klasyczne Kokoszkowo (gra sprzed etapu 5 – bez kodu wsi).")
	if st.get("world") is Dictionary:
		var box := VBoxContainer.new()
		box.visible = false
		var tg := button("🔎 Jaka to wieś? ▾", Callable(), "ghost small")
		tg.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tg.pressed.connect(func() -> void:
			if box.get_child_count() == 0:
				WorldText.fill_lines(box, WorldText.describe_lines(d, st.world))
			box.visible = not box.visible
			tg.text = "🔎 Jaka to wieś? ▴" if box.visible else "🔎 Jaka to wieś? ▾")
		s.add_child(tg)
		s.add_child(box)
	var row2 := buttons(s)
	if scen != null:
		row2.add_child(button("🎯 Cele scenariusza", func() -> void: ui.open_scenario(), "small"))
	if info is Dictionary:
		row2.add_child(button("🏖️ Przejdź do piaskownicy" if other == "sandbox" else "🌻 Wróć do zwykłej gry", func() -> void: ui.switch_slot(other), "small"))
		var parts: Array = []
		if info.get("mode") == "scenario":
			parts.append("scenariusz")
		var ist: Variant = d.starts.starts.get(info.get("start")) if info.get("start") != null else null
		if ist != null:
			parts.append(ist.name)
		if info.get("code") != null:
			parts.append(info.code)
		if info.get("day") != null:
			parts.append("dzień %s" % J.str(info.day))
		note(s, "Drugi zapis: %s" % " · ".join(parts))
