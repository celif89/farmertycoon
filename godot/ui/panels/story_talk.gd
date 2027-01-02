extends UIPanel
## Rozmowa fabuły (etap 6.1): kwestie po kolei („Dalej”), na końcu wybór, cel albo nagroda. Dane: story.json, logika: sim/story.gd.
## Na czas rozmowy gra stoi. Okno można zamknąć (×) – rozmowa czeka w zeszycie (📓).

const Why := preload("res://ui/why.gd")
const P3 := preload("res://ui/panels/p3_common.gd")
const GoalLink := preload("res://ui/goal_link.gd")
const Story := preload("res://sim/story.gd")

var ch: Dictionary = {}
var phase := ""
var lines: Array = []
var list: VBoxContainer
var outro: VBoxContainer
var row: HFlowContainer
var next_btn: Button
var skip_btn: Button
var i := 0
var _speed := -1.0


func title() -> String:
	var S: Variant = Story.running(player)
	var c: Variant = Story.chapter_def(data, S.chapter) if S != null else null
	return "%s %s" % [c.icon, c.title] if c != null else "📖 Zeszyt dziadka"


func kind() -> String:
	return "story_talk"


func width() -> float:
	return 580.0


func on_open() -> void:
	if Game.speed > 0.0:
		_speed = Game.speed
		Game.set_speed(0.0)


func on_close() -> void:
	if _speed > 0.0 and Game.speed == 0.0:
		Game.set_speed(_speed)


func build(b: VBoxContainer) -> void:
	var S: Variant = Story.running(player)
	if S == null or not ["intro", "outro"].has(S.phase):
		b.add_child(UIKit.para(UITexts.error_text("noTalk"), "Note"))
		return
	ch = Story.chapter_def(data, S.chapter)
	phase = S.phase
	lines = Story.lines(data, S, ch[phase])
	b.add_theme_constant_override("separation", 10)
	list = P3.stack(b, 10)
	outro = VBoxContainer.new()
	outro.add_theme_constant_override("separation", 8)
	outro.visible = false
	b.add_child(outro)
	row = UIKit.buttons(b, true)
	next_btn = button("Dalej ▸", _step, "primary")
	skip_btn = button("Pokaż całość", func() -> void:
		while i < lines.size():
			_say()
		_finale(), "ghost")
	row.add_child(next_btn)
	row.add_child(skip_btn)
	_step()


func _step() -> void:
	if i < lines.size():
		_say()
		if i >= lines.size():
			_finale()
		return
	_finale()


func _say(l: Variant = null) -> void:
	var sp := P3.speech(lines[i] if l == null else l)
	list.add_child(sp)
	if l == null:
		i += 1
	sp.modulate.a = 0.0
	sp.create_tween().tween_property(sp, "modulate:a", 1.0, 0.25)
	_scroll_down.call_deferred()


## Koniec kwestii: wybór, cel albo nagroda.
func _finale() -> void:
	if outro.visible:
		return
	outro.visible = true
	skip_btn.visible = false
	if phase == "outro":
		_show_reward()
	elif ch.has("choice"):
		_show_choice()
	else:
		_show_goal()
	_scroll_down.call_deferred()


func _show_choice() -> void:
	next_btn.visible = false
	outro.add_child(UIKit.para(ch.choice.text, "Bold"))
	var grid := UIKit.columns(outro, 230.0)
	grid.set("h_gap", 10.0)
	for o in ch.choice.options:
		var opt: Dictionary = o
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		UIKit.boxed(grid, "Inset").add_child(v)
		v.add_child(UIKit.para(opt.label, "Bold"))
		v.add_child(UIKit.para(opt.desc))
		v.add_child(UIKit.para(opt.effect, "NoteGood"))
		v.add_child(UIKit.spacer(0.0, true))
		var b := button(opt.label, func() -> void: _choose(opt), "primary small")
		var cost := -float(J.nz(opt.get("cash"), 0.0))
		UIKit.gate(b, [Why.cash(player, cost), Why.when(float(player.cash) < cost, "Rozmowa poczeka w zeszycie.")] if cost > 0.0 else [])
		v.add_child(b)


func _choose(o: Dictionary) -> void:
	if not dispatch({"type": "storyNext", "choice": o.id}).get("ok", false):
		return
	P3.wipe(outro)
	_say(Story.line(data, o.reply))
	_goal_card()


func _show_goal() -> void:
	if dispatch({"type": "storyNext"}).get("ok", false):
		_goal_card()


func _goal_card() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	P3.card(outro, "gold").add_child(v)
	v.add_child(UIKit.para("🎯 " + ch.goal.text, "Bold"))
	v.add_child(UIKit.para(ch.goal.hint))
	v.add_child(UIKit.para("Bez pośpiechu, nie ma terminu.", "Note"))
	next_btn.visible = true
	var link := GoalLink.of(data, player, ch.goal)
	_rewire(next_btn, link.text, func() -> void: ui.open_panel(link.panel, link.args))
	row.add_child(button("Później", close))
	if ch.id == data.story.chapters[0].id:
		row.add_child(button("Gram bez fabuły", func() -> void:
			dispatch({"type": "setStory", "on": false})
			toast("Fabuła wyłączona. Włączysz ją w zeszycie (📓).")
			close(), "ghost"))
	_scroll_down.call_deferred()


func _show_reward() -> void:
	var page := P3.card(outro, "gold")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	page.add_child(v)
	v.add_child(UIKit.para("📄 Kartka z zeszytu", "Bold"))
	var t := UIKit.para(ch.page)
	t.add_theme_font_override("font", UITheme.font("italic"))
	t.add_theme_font_size_override("font_size", 15)
	v.add_child(t)
	outro.add_child(UIKit.para("🎁 %s" % ch.reward.text, "NoteGood"))
	_rewire(next_btn, "Schowaj kartkę do zeszytu", func() -> void:
		if dispatch({"type": "storyNext"}).get("ok", false):
			close())


func _rewire(b: Button, text: String, fn: Callable) -> void:
	for c in b.pressed.get_connections():
		b.pressed.disconnect(c.callable)
	b.text = text
	b.pressed.connect(fn)


func _scroll_down() -> void:
	if frame == null or not is_instance_valid(frame) or not is_inside_tree():
		return
	var sc: Variant = frame.get("scroll")
	if sc is ScrollContainer:
		await get_tree().process_frame
		if is_instance_valid(sc):
			(sc as ScrollContainer).scroll_vertical = int((sc as ScrollContainer).get_v_scroll_bar().max_value)
