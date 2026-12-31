extends UIPanel
## Zeszyt dziadka (etap 6.1): bieżący cel fabuły, zebrane kartki, podjęte decyzje i przełącznik fabuły.

const P3 := preload("res://ui/panels/p3_common.gd")
const Region := preload("res://sim/region.gd")
const Story := preload("res://sim/story.gd")

var now_box: VBoxContainer
var bar: ProgressBar
var bar_text: Label


func title() -> String:
	return "📓 Zeszyt dziadka"


func kind() -> String:
	return "story"


func width() -> float:
	return 560.0


func build(b: VBoxContainer) -> void:
	b.add_theme_constant_override("separation", 8)
	var S: Variant = player.get("story")
	if not S is Dictionary:
		note(b, "Fabuła działa w swobodnej grze. W scenariuszach i piaskownicy zeszyt leży u Krysi pod ladą.")
		return
	now_box = VBoxContainer.new()
	now_box.add_theme_constant_override("separation", 6)
	b.add_child(now_box)
	if S.done.size() > 0:
		var pages := section("Kartki (%d z %d)" % [S.done.size(), data.story.chapters.size()], b)
		var ids: Array = S.done.duplicate()
		ids.reverse()
		for id in ids:
			_page(pages, S, Story.chapter_def(data, id))
	var foot := buttons(b)
	if J.truthy(S.on):
		foot.add_child(button("Wyłącz fabułę", func() -> void:
			dispatch({"type": "setStory", "on": false})
			rebuild(), "ghost small", "Rozmowy i cele z zeszytu znikną. Możesz je włączyć z powrotem w tym oknie."))


func _page(parent: Control, S: Dictionary, ch: Variant) -> void:
	if ch == null:
		return
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	P3.card(parent, "").add_child(v)
	v.add_child(UIKit.para("%s %s" % [ch.icon, ch.title], "Bold"))
	var t := UIKit.para(ch.page)
	t.add_theme_font_override("font", UITheme.font("italic"))
	t.add_theme_font_size_override("font_size", 14)
	v.add_child(t)
	if S.choices.has(ch.id):
		for o in ch.choice.options:
			if o.id == S.choices[ch.id]:
				v.add_child(UIKit.para("Twoja decyzja: „%s”. %s." % [o.label, o.effect], "Small"))
	v.add_child(UIKit.para("🎁 %s" % ch.reward.text, "NoteGood"))


func refresh() -> void:
	if now_box == null:
		return
	var S: Dictionary = player.story
	if changed("now", [S.on, S.phase, S.chapter, player.level >= 2.0]):
		_render_now(S)
	var g: Variant = Story.goal_progress(data, player)
	if g is Dictionary and bar != null:
		UIKit.set_meter(bar, g.value / g.target)
		UIKit.set_text(bar_text, "%s z %s" % [UITexts.zl(g.value), UITexts.zl(g.target)] if g.money else ("Jeszcze nie" if g.value < g.target else "Zrobione"))


func _render_now(S: Dictionary) -> void:
	P3.wipe(now_box)
	bar = null
	if not J.truthy(S.on):
		now_box.add_child(UIKit.para("Fabuła jest wyłączona. Możesz do niej wrócić w każdej chwili, zacznie się tam, gdzie została przerwana."))
		buttons(now_box).add_child(button("Włącz fabułę", func() -> void:
			dispatch({"type": "setStory", "on": true})
			rebuild(), "primary"))
		return
	var ch: Dictionary = Story.chapter_def(data, S.chapter)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	P3.card(now_box, "gold").add_child(v)
	match S.phase:
		"wait":
			v.add_child(UIKit.para("Dziadek Józef zostawił po sobie zeszyt. Podobno leży u Krysi pod ladą. Zajrzy do ciebie, gdy zdobędziesz 2. poziom." if S.done.is_empty()
				else "Na razie cisza. Ktoś odezwie się jutro albo pojutrze."))
		"intro", "outro":
			v.add_child(UIKit.para("%s %s" % [ch.icon, ch.title], "Bold"))
			v.add_child(UIKit.para("Ktoś chce z tobą porozmawiać."))
			buttons(v).add_child(button("💬 Porozmawiaj", func() -> void: ui.open_panel("story_talk"), "primary"))
		"goal":
			v.add_child(UIKit.para("%s %s" % [ch.icon, ch.title], "Bold"))
			v.add_child(UIKit.para("🎯 " + ch.goal.text))
			bar = UIKit.meter(0.0, "MeterGreen", 10.0)
			v.add_child(bar)
			bar_text = UIKit.para("", "Small")
			v.add_child(bar_text)
			v.add_child(UIKit.para(ch.goal.hint, "Note"))
			buttons(v).add_child(button("🗺️ Pokaż na mapie", func() -> void: ui.open_panel("region", {"village": ch.goal.village}), "primary small"))
		"end":
			v.add_child(UIKit.para(data.story.end))
