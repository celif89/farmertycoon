extends UIPanel
## Dziennik problemów (menu.js → touchLogPanel): błędy gry i części widoku z tej sesji, urządzenie, wersja.
## Gracz kopiuje tekst i wysyła go – po nim widać, co się zepsuło.

var _box: TextEdit


func title() -> String:
	return "🩺 Dziennik problemów"


func width() -> float:
	return 560.0


func _text() -> String:
	var lines: Array = []
	lines.append("Kokoszkowo – dziennik problemów (%s)" % Time.get_datetime_string_from_system(false, true).left(16))
	lines.append("Urządzenie: %s %s, %s (%s), procesor: %s" % [OS.get_name(), OS.get_version(), OS.get_model_name(), RenderingServer.get_video_adapter_name(), OS.get_processor_name()])
	var vp: Vector2 = ui.get_viewport_rect().size
	lines.append("Ekran: %d×%d (okno %s), skala interfejsu %s, grafika %s, okna %s" % [int(vp.x), int(vp.y), str(ui.get_window().size), J.str(ui.ui_scale), ui.quality, ui.density])
	lines.append("Wersja: Godot %s, %s" % [Engine.get_version_info().get("string", "?"), "debug" if OS.is_debug_build() else "release"])
	var mb := 1048576.0
	lines.append("Grafika: pamięć wideo %.1f MB (tekstury %.1f MB, bufory %.1f MB), obiektów w klatce %d, trójkątów %d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / mb,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / mb,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / mb,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	lines.append("FPS: %d, pamięć gry: %.1f MB" % [Engine.get_frames_per_second(), OS.get_static_memory_usage() / 1048576.0])
	if Game.sim != null:
		var info := Game.game_info()
		lines.append("Gra: %s, start %s, wieś %s, dzień %s" % [info.get("mode"), str(info.get("start")), str(info.get("code")), J.str(info.get("day", 0))])
	var pe: Variant = ui.view.get("part_errors") if ui.view != null else null
	if pe is Dictionary:
		for part in pe:
			lines.append("Widok [%s]: %s" % [part, str(pe[part])])
	for e in Game.problems:
		lines.append("%s dz.%s %s: %s" % [e.get("at", ""), J.str(e.day) if e.get("day") != null else "?", e.get("kind", ""), e.get("text", "")])
	return "\n".join(lines)


func _count() -> int:
	var pe: Variant = ui.view.get("part_errors") if ui.view != null else null
	return Game.problems.size() + (pe.size() if pe is Dictionary else 0)


func build(b: VBoxContainer) -> void:
	note(b, "Tu gra zapisuje błędy z tej sesji (okna, widok, symulacja). Skopiuj tekst i wyślij go – pomoże znaleźć przyczynę." if _count() > 0
		else "Pusto – na razie żadnych kłopotów. 👍")
	_box = TextEdit.new()
	_box.editable = false
	_box.custom_minimum_size = Vector2(0, 260)
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_box.text = _text()
	_box.add_theme_font_size_override("font_size", 12)
	b.add_child(_box)
	var row := buttons(b)
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_child(button("📋 Kopiuj", func() -> void:
		var ok := DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
		if ok:
			DisplayServer.clipboard_set(_box.text)
		ui.toast("📋 Skopiowano dziennik problemów." if ok else "Nie udało się skopiować – zaznacz tekst.", "good" if ok else "info"), "primary"))
	row.add_child(button("🧹 Wyczyść", func() -> void:
		Game.problems.clear()
		_box.text = _text()))
	row.add_child(button("Wróć", func() -> void:
		close()
		ui.open_panel("menu")))
