extends UIPanel
## Rozmowa na początek scenariusza (src/ui/panels/scenario.js → scenarioIntroPanel): kwestie po kolei („Dalej”),
## na końcu opis, cele i kryteria kłosów – „Do roboty!”. Okno modalne – gra stoi, dopóki gracz nie przeczyta.
## args: {on_done: Callable – po „Do roboty!” (UIRoot puszcza wtedy czas i pokazuje gospodarstwo)}

const P3 := preload("res://ui/panels/p3_common.gd")
const WorldText := preload("res://ui/world_text.gd")

var def: Dictionary
var lines: Array = []
var list: VBoxContainer
var outro: VBoxContainer
var next_btn: Button
var skip_btn: Button
var i := 0


func title() -> String:
	var s: Variant = state.get("scenario")
	var d: Variant = Scenarios.scenario_def(data, s.id) if s is Dictionary else null
	return "%s %s" % [d.icon, d.name] if d != null else "📖 Scenariusz"


func modal() -> bool:
	return true


func kind() -> String:
	return "scenarioIntro"


func width() -> float:
	return 560.0


func build(b: VBoxContainer) -> void:
	var s: Variant = state.get("scenario")
	if not (s is Dictionary):
		UIKit.buttons(b, true).add_child(button("OK", close, "primary"))
		return
	var d := data
	def = Scenarios.scenario_def(d, s.id)
	var dia: Variant = def.get("dialogues")
	lines = dia.get("intro", []) if dia is Dictionary else []
	b.add_theme_constant_override("separation", 10)
	list = P3.stack(b, 10)
	outro = VBoxContainer.new()
	outro.add_theme_constant_override("separation", 6)
	outro.visible = false
	b.add_child(outro)
	var desc := UIKit.para(def.desc)
	desc.add_theme_font_size_override("font_size", 15)
	P3.card(outro, "gold").add_child(desc)
	var gs := section("Cele – masz %s" % WorldText.days_text(d, float(def.days)), outro)
	for g in def.goals:
		gs.add_child(UIKit.para("🎯 %s" % g.title))
	P3.star_criteria(section("Ocena", outro), def)
	var row := UIKit.buttons(b, true)
	next_btn = button("Dalej ▸", _step, "primary")
	skip_btn = button("Pomiń rozmowę", func() -> void:
		while i < lines.size():
			_step()
		_step()) # od razu cele
	row.add_child(next_btn)
	row.add_child(skip_btn)
	_step()


func _step() -> void:
	if i < lines.size():
		var sp := P3.speech(lines[i])
		list.add_child(sp)
		i += 1
		# nowa kwestia wjeżdża lekko z boku
		sp.modulate.a = 0.0
		var tw := sp.create_tween()
		tw.tween_property(sp, "modulate:a", 1.0, 0.25)
		_scroll_down.call_deferred()
		return
	if not outro.visible:
		outro.visible = true
		skip_btn.visible = false
		next_btn.text = "💪 Do roboty!"
		_scroll_down.call_deferred()
		return
	_finish()


func _scroll_down() -> void:
	if frame == null or not is_instance_valid(frame):
		return
	var sc: Variant = frame.get("scroll")
	if sc is ScrollContainer:
		await get_tree().process_frame
		if is_instance_valid(sc):
			(sc as ScrollContainer).scroll_vertical = int((sc as ScrollContainer).get_v_scroll_bar().max_value)


func _finish() -> void:
	close()
	var done: Variant = args.get("on_done")
	if done is Callable and (done as Callable).is_valid():
		(done as Callable).call()
