extends UIPanel
## Pomocnicy ze wsi (etap 5.1; helper.js): gracz wskazuje każdemu, CO ma robić.
## - Rewir: miejsca (kurniki, budynki ze zwierzętami, ogródek, pole, pasieka) – przełączniki.
## - Zadania w kolejności ważności – przeciąganie za ☰ (mysz i palec) albo strzałki; szablony jednym kliknięciem.
## - Godziny (rano / po południu / cały dzień) i dniówka; pasek obciążenia (praca w rewirze vs ile daje radę).
## - Raport dnia: co zrobił i czego nie zdążył (z powodem). Zasady handlowe: sprzedaż bez prowizji + reguły skupu/targu.
## Wszystko przez dispatch({type: 'setHelperTasks', ...}); zatrudnienie, dniówka i zwolnienie – hireHelper / setHelperWage / fireHelper.

const W := preload("res://ui/panels/p4_widgets.gd")

var list: VBoxContainer
var hire_box: VBoxContainer


func title() -> String:
	return "👨‍🌾 Pomocnicy"


func kind() -> String:
	return "helper"


func wide() -> bool:
	return true


func build(b: VBoxContainer) -> void:
	b.add_theme_constant_override("separation", 8)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	b.add_child(list)
	hire_box = VBoxContainer.new()
	b.add_child(hire_box)
	note(b, "Wskaż każdemu pomocnikowi rewir (za co odpowiada) i zadania w kolejności ważności – przeciągnij za ☰ albo użyj strzałek. Czego nie zdąży, zobaczysz w raporcie dnia. Automaty w budynkach zdejmują mu pracę.")


func refresh() -> void:
	var farm := player
	if farm.is_empty():
		return
	var st := state
	var places := Automation.work_places(data, farm)
	var helpers_sig: Array = []
	for h in farm.get("helpers", []):
		var c: Dictionary = (h as Dictionary).duplicate()
		c.erase("doing")
		helpers_sig.append(c)
	var place_ids: Array = places.map(func(p: Dictionary) -> String: return str(p.id))
	if not changed("all", [helpers_sig, farm.get("level"), floorf(float(farm.cash) / 10.0), Helpers.helper_candidates(st, data), place_ids,
			farm.get("autoSell"), float(J.nz(farm.inventory.get("feed"), 0.0)) > 0.0]):
		return
	var cfg: Dictionary = data.balance.helper
	var slots := Helpers.helper_slots(data, farm)
	UIKit.clear(list)
	for h in farm.get("helpers", []):
		_helper_card(farm, h, places)
	UIKit.clear(hire_box)
	if not Progression.is_unlocked(data, farm, "helper"):
		note(hire_box, "Pomocnika zatrudnisz %s. " % Progression.unlock_hint(data, "helper"))
		return
	var n_helpers: int = farm.get("helpers", []).size()
	if n_helpers >= int(slots):
		note(hire_box, "Masz komplet (%d/%s)." % [n_helpers, J.str(slots)])
		for f in ["helper2", "helper3"]:
			if not Progression.is_unlocked(data, farm, f):
				hire_box.add_child(UIKit.lock_note(Progression.unlock_hint(data, f)))
				break
		return
	var names := Helpers.helper_candidates(st, data)
	var s := section("Chętni do pracy (miejsca: %d/%s)" % [n_helpers, J.str(slots)], hire_box)
	if names.is_empty():
		note(s, "Nikt nie szuka pracy – wszyscy pracują u sąsiadów.")
		return
	var cols := UIKit.columns(s, 300.0)
	cols.set("v_gap", 6.0)
	for i in mini(4, names.size()):
		var nm: String = names[i]
		var sk := Helpers.candidate_skills(st, data, nm)
		var wage := Helpers.expected_wage(data, {"skills": sk})
		var row := W.framed(cols, Color("#fff8ea"), Color("#ecdcbc"), 12, 1, Vector4(10, 6, 8, 6))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		row.add_child(hb)
		var face := UIKit.label("🧑‍🌾")
		face.add_theme_font_size_override("font_size", 24)
		hb.add_child(face)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 0)
		hb.add_child(tv)
		tv.add_child(UIKit.label(nm, "Bold"))
		tv.add_child(UIKit.para("%s · dniówka ok. %s (cały dzień)" % [_skills_text(cfg, sk), UITexts.zl(wage)], "Note"))
		var go := action("Zatrudnij", {"type": "hireHelper", "name": nm}, "primary small")
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(go)


static func _skills_text(cfg: Dictionary, sk: Variant) -> String:
	var parts: Array = []
	for id in cfg.skillAreas:
		var v: float = float(J.nz(sk.get(id) if sk is Dictionary else null, 0.0))
		parts.append("%s %s%%" % [cfg.skillAreas[id], J.str(J.round(v * 100.0))])
	return ", ".join(parts)


func _patch(h: Dictionary, patch: Dictionary) -> void:
	var cmd := {"type": "setHelperTasks", "name": h.name}
	cmd.merge(patch, true)
	dispatch(cmd)


func _helper_card(farm: Dictionary, h: Dictionary, places: Array) -> void:
	Helpers.normalize_helper(data, farm, h)
	var cfg: Dictionary = data.balance.helper
	var expected := Helpers.expected_wage(data, h)
	var sat := float(J.nz(h.get("satisfaction"), 1.0))
	var mood := "😊 zadowolony" if sat > 0.6 else "😐 tak sobie" if sat > 0.3 else "😠 chce odejść!"
	var card := W.framed(list, Color("#fffdf6"), Color("#e4d2ae"), 16, 2, Vector4(14, 10, 14, 12))
	UITheme._shadow(card.get_theme_stylebox("panel") as StyleBoxFlat, 6, Vector2(0, 2), Color(0.3, 0.18, 0.08, 0.12))
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	card.add_child(cv)
	# nagłówek
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	cv.add_child(head)
	var hn := UIKit.label("👨‍🌾 %s" % h.name, "Heading")
	hn.add_theme_font_size_override("font_size", 18)
	hn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hn)
	head.add_child(UIKit.chip(mood, "ChipGood" if sat > 0.6 else "Chip"))
	var absent := J.truthy(h.get("absentToday"))
	var info := "%s · %s · %s dni · %s" % [UITexts.bb(_skills_text(cfg, h.get("skills"))),
		("[color=#c0573f][b]dziś nie przyszedł: %s[/b][/color]" % UITexts.bb(h.get("absentReason", ""))) if absent else "[color=#4f8a3a][b]dziś w pracy[/b][/color]",
		J.str(J.nz(h.get("daysWorked"), 0.0)), mood]
	var il := UIKit.rich(info, "Note")
	il.add_theme_font_size_override("normal_font_size", 13)
	il.add_theme_font_size_override("bold_font_size", 13)
	il.add_theme_color_override("default_color", UITheme.INK_SOFT)
	cv.add_child(il)
	var grid := UIKit.columns(cv, 340.0)
	grid.set("h_gap", 22.0)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	grid.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 4)
	grid.add_child(right)

	# ---- godziny pracy i dniówka ----
	W.sub_heading(left, "Godziny i dniówka")
	var hours := _chips(left)
	for id in cfg.hours:
		var def: Dictionary = cfg.hours[id]
		var hid: String = id
		hours.add_child(W.chip(def.name, h.get("hours") == id, func() -> void: _patch(h, {"hours": hid}), "%s:00–%s:00" % [J.str(def.from), J.str(def.to)]))
	var wr := HFlowContainer.new()
	wr.add_theme_constant_override("h_separation", 6)
	left.add_child(wr)
	var wage := SpinBox.new()
	wage.min_value = 1
	wage.max_value = 50
	wage.step = 0.5
	wage.value = float(J.nz(h.get("wage"), expected))
	wage.suffix = "zł"
	wage.custom_minimum_size.x = 100
	wage.select_all_on_focus = true
	wr.add_child(wage)
	var hname: String = h.name
	wr.add_child(button("Ustaw", func() -> void:
		wage.apply()
		dispatch({"type": "setHelperWage", "name": hname, "wage": wage.value}), "small"))
	var low: bool = float(J.nz(h.get("wage"), expected)) < expected * float(cfg.satisfaction.lowWage)
	var exp_l := UIKit.label("oczekuje ok. %s" % UITexts.zl(expected), "NoteWarn" if low else "Note")
	exp_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wr.add_child(exp_l)

	# ---- szablony ----
	W.sub_heading(left, "Szablon")
	var tpl := _chips(left)
	for id in cfg.templates:
		var t: Dictionary = cfg.templates[id]
		var names: Array = []
		for x in t.tasks:
			names.append(cfg.taskDefs[x].name)
		var tid: String = id
		tpl.add_child(W.chip("%s %s" % [t.icon, t.name], h.get("template") == id, func() -> void: _patch(h, {"template": tid}), ", ".join(names)))

	# ---- zadania: włączone (w kolejności) + wyłączone (do dodania) ----
	W.sub_heading(left, "Zadania (kolejność = ważność)")
	var tasks: Array = h.get("tasks", [])
	var sl := UIKit.sortable(func(from: int, to: int) -> void: _patch(h, {"tasks": UIKit.move_item(tasks, from, to)}))
	left.add_child(sl)
	for i in tasks.size():
		var tid: String = tasks[i]
		var def: Variant = cfg.taskDefs.get(tid)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 4)
		var l := UIKit.label("%d. %s %s" % [i + 1, def.icon if def != null else "", def.name if def != null else tid], "Bold")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		r.add_child(l)
		var rm := button("✕", func() -> void: _patch(h, {"tasks": tasks.filter(func(x: Variant) -> bool: return x != tid)}), "tiny", "Usuń zadanie")
		rm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(rm)
		sl.call("add_item", r)
	if tasks.is_empty():
		note(left, "Brak zadań – pomocnik nic nie zrobi. Wybierz szablon albo dodaj zadania poniżej.", "NoteWarn")
	var off: Array = []
	for id in cfg.taskDefs:
		if not tasks.has(id):
			off.append(id)
	if not off.is_empty():
		var add := _chips(left)
		var al := UIKit.label("Dodaj:", "Note")
		al.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add.add_child(al)
		for id in off:
			var d: Dictionary = cfg.taskDefs[id]
			var aid: String = id
			add.add_child(W.chip("＋ %s %s" % [d.icon, d.name], false, func() -> void:
				var nt: Array = tasks.duplicate()
				nt.append(aid)
				_patch(h, {"tasks": nt})))

	# ---- rewir: przełączniki miejsc ----
	W.sub_heading(right, "Rewir")
	var rewir: Array = h.get("rewir", [])
	var rw := _chips(right)
	for p in places:
		var on := rewir.has(p.id)
		var pid: String = p.id
		rw.add_child(W.chip("%s%s %s" % ["✓ " if on else "", p.icon, p.name], on, func() -> void:
			var nr: Array = rewir.filter(func(x: Variant) -> bool: return x != pid) if on else rewir + [pid]
			_patch(h, {"rewir": nr})))
	if places.is_empty():
		note(right, "Nie masz jeszcze miejsc pracy dla pomocnika.")
	var free_places: Array = []
	for p in places:
		if rewir.has(p.id):
			continue
		var taken := false
		for x in farm.get("helpers", []):
			if x != h and J.includes(x.get("rewir"), p.id):
				taken = true
		if not taken:
			free_places.append(p.name)
	if not free_places.is_empty():
		note(right, "Nikt nie pilnuje: %s – obejdź je sam (🚶 Obchód) albo dodaj do rewiru." % ", ".join(free_places), "NoteWarn")

	# ---- obciążenie ----
	W.sub_heading(right, "Obciążenie")
	var load := Helpers.helper_load(state, data, farm, h)
	var cap := float(J.nz(load.get("capacity"), 0.0))
	var need := float(J.nz(load.get("need"), 0.0))
	var share := need / cap if cap > 0.0 else 0.0
	var m := UIKit.meter(minf(1.0, share), "MeterLow" if share > 1.0 else "" if share > 0.8 else "MeterGreen", 14.0)
	right.add_child(m)
	note(right, "Praca w rewirze: ok. %s min dziennie / daje radę %s min%s" % [J.str(need), J.str(cap), " – za dużo! Zatrudnij kolejną osobę albo kup automat." if share > 1.0 else ""],
		"NoteWarn" if share > 1.0 else "Note")

	# ---- raport dnia ----
	W.sub_heading(right, "Raport dnia")
	var rep := W.framed(right, Color("#fff8ea"), Color.TRANSPARENT, 10, 0, Vector4(10, 6, 10, 6))
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 2)
	rep.add_child(rv)
	rv.add_child(_report_line(places, "Dziś", h.get("report")))
	rv.add_child(_report_line(places, "Wczoraj", h.get("lastReport")))

	# ---- handel ----
	W.sub_heading(right, "Handel")
	var trade := CheckBox.new()
	trade.text = "Zawozi towar do skupu i na targ wg zasad (bez prowizji pośrednika)"
	trade.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trade.focus_mode = Control.FOCUS_NONE
	trade.button_pressed = h.get("trade") != false
	trade.toggled.connect(func(on: bool) -> void: _patch(h, {"trade": on}))
	right.add_child(trade)
	var feed := CheckBox.new()
	feed.text = "Sam dokupuje paszę u Krysi, gdy brakuje"
	feed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed.focus_mode = Control.FOCUS_NONE
	feed.button_pressed = J.truthy(h.get("buyFeed"))
	feed.toggled.connect(func(on: bool) -> void: _patch(h, {"buyFeed": on}))
	right.add_child(feed)
	var rules: Array = []
	var auto_sell: Dictionary = J.nz(farm.get("autoSell"), {})
	for item in auto_sell:
		var r: Dictionary = auto_sell[item]
		var it: Variant = data.items.get(item)
		rules.append("%s %s: ponad %s → %s" % [it.get("icon", "") if it != null else "", it.get("name", item) if it != null else item, J.str(r.get("keep")), "targ" if r.get("to") == "market" else "skup"])
	var rr := HFlowContainer.new()
	rr.add_theme_constant_override("h_separation", 6)
	right.add_child(rr)
	var rl := UIKit.para(("Zasady: " + " · ".join(rules)) if not rules.is_empty() else "Brak zasad sprzedaży.", "Note")
	rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rr.add_child(rl)
	rr.add_child(button("⚙️ Zasady w skupie", func() -> void: ui.open_panel("town"), "tiny"))

	# ---- zwolnienie ----
	var fr := UIKit.buttons(cv)
	fr.alignment = FlowContainer.ALIGNMENT_END
	fr.add_child(action("Zwolnij", {"type": "fireHelper", "name": h.name}, "danger small"))


func _chips(parent: Control) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 4)
	f.add_theme_constant_override("v_separation", 4)
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(f)
	return f


func _report_line(places: Array, label_text: String, rep: Variant) -> Control:
	if not (rep is Dictionary):
		return UIKit.para("%s: –" % label_text, "Note")
	var cfg: Dictionary = data.balance.helper
	var done: Array = []
	var dd: Dictionary = J.nz(rep.get("done"), {})
	for t in dd:
		var def: Variant = cfg.taskDefs.get(t)
		done.append("%s×%s" % [def.icon if def != null else "✔", J.str(dd[t])])
	var missed: Array = []
	var mm: Dictionary = J.nz(rep.get("missed"), {})
	for k in mm:
		var m: Dictionary = mm[k]
		var def: Variant = cfg.taskDefs.get(m.get("task"))
		var pname: String = str(m.get("placeId"))
		for p in places:
			if p.id == m.get("placeId"):
				pname = p.name
		missed.append("%s %s (%s)" % [def.icon if def != null else "", pname, cfg.missedReasons.get(m.get("reason"), str(m.get("reason")))])
	var text := "[b]%s:[/b] %s" % [label_text, UITexts.bb(("zrobił " + " ".join(done)) if not done.is_empty() else "nic jeszcze nie zrobił")]
	if not missed.is_empty():
		text += "\n[color=#b0472f]Nie zdążył: %s[/color]" % UITexts.bb(", ".join(missed))
	var r := UIKit.rich(text)
	r.add_theme_font_size_override("normal_font_size", 13)
	r.add_theme_font_size_override("bold_font_size", 13)
	return r
