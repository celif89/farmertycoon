extends UIPanel
## Ekran nowej gry (src/ui/panels/newgame.js): tryb (swobodna gra / scenariusz / piaskownica), start, kod wsi z opisem świata,
## poziom trudności (karty + „Własne ustawienia” suwakami), konkurenci; w scenariuszach – lista z kłosami i kłódkami.
## Jedno przewijane okno, duże karty pod palec. Grę zaczyna ui.start_new_game(opcje).
## args: {first: bool (pierwsze uruchomienie – okno modalne), mode: "free" | "scenario" | "sandbox", scenario: id}

const Why := preload("res://ui/why.gd")
const Card := preload("res://ui/widgets/card.gd")
const WorldText := preload("res://ui/world_text.gd")
const UISettings := preload("res://ui/settings.gd")

const MODES := [
	{"id": "free", "icon": "🌻", "name": "Swobodna gra", "desc": "Własne gospodarstwo, cele i sąsiedzi do wyprzedzenia."},
	{"id": "scenario", "icon": "📖", "name": "Scenariusz", "desc": "Historia z celem, terminem i oceną w kłosach."},
	{"id": "sandbox", "icon": "🏖️", "name": "Piaskownica", "desc": "Wszystko odblokowane, bez rankingu i celów. Osobny zapis."},
]

const RIVALS := [
	{"id": "classic", "icon": "🧢👒", "name": "Heniek i Grażyna", "desc": "Starzy znajomi: Heniek zaczyna od świnki albo kurnika, Grażyna – od kurnika albo pasieki."},
	{"id": "random", "icon": "🎲", "name": "Losowi sąsiedzi", "desc": "Dwoje gospodarzy z okolicy – losowe imiona, charaktery i starty."},
]

## Etap 6.1: fabuła „Zeszyt dziadka” (tylko swobodna gra).
const STORY := [
	{"id": true, "icon": "📓", "name": "Z fabułą", "desc": "Zeszyt dziadka: stare sprawy, przyjaciele z sąsiednich wsi i ich kartki. Bez terminów, w swoim tempie."},
	{"id": false, "icon": "🌾", "name": "Bez fabuły", "desc": "Samo gospodarowanie. Fabułę można włączyć później w grze."},
]

var opt := {}
var custom := {}
var progress := {}
var unlocked: Array = []
var first := false

var mode_cards := {}
var start_cards := {}
var diff_cards := {}
var rival_cards := {}
var story_cards := {}
var story_box: Control
var scen_cards := {}
var start_box: Control
var village_box: Control
var diff_box: Control
var custom_box: Control
var rival_box: Control
var cash_box: Control
var scen_box: Control
var code_input: LineEdit
var world_box: VBoxContainer
var cash_val: Label
var summary: Label
var warn: Label
var start_btn: Button
var _world_sig := ""


func title() -> String:
	return "🐔 Nowe gospodarstwo" if args.get("first", false) == true else "🆕 Nowa gra"


func modal() -> bool:
	return args.get("first", false) == true


func kind() -> String:
	return "newgame"


func width() -> float:
	return 780.0


func _outer(content: Control) -> Control:
	return content.get_parent()


func build(b: VBoxContainer) -> void:
	first = args.get("first", false) == true
	var d := data
	progress = UISettings.scenario_progress()
	unlocked = Scenarios.unlocked_scenarios(d, progress)
	var want_scen: Variant = args.get("scenario")
	var scen_pick: Variant = want_scen if want_scen != null and unlocked.has(want_scen) else null
	if scen_pick == null:
		for id in unlocked:
			if float(progress.get(id, {}).get("stars", 0)) <= 0.0:
				scen_pick = id
				break
	if scen_pick == null and unlocked.size() > 0:
		scen_pick = unlocked[0]
	opt = {"mode": args.get("mode", "free"), "start": d.starts.default, "code": WorldText.random_code(d), "difficulty": d.difficulty.default,
		"rivals": "classic", "story": true, "scenario": scen_pick, "sandboxCash": float(d.scenarios.sandbox.cash.default)}
	for l in d.difficulty.levels:
		if l.id == d.difficulty.default:
			custom = (l.params as Dictionary).duplicate()
	b.add_theme_constant_override("separation", 8)
	if first:
		var intro := UIKit.para("Witaj w Kokoszkowie! Wybierz, od czego zaczynasz – każda gra jest inna. Obok gospodarzą sąsiedzi – zobaczymy, kto pierwszy zostanie najważniejszym gospodarzem w okolicy!")
		intro.add_theme_font_size_override("font_size", 14)
		b.add_child(intro)

	# ---- 1. tryb ----
	var mc := _grid(b, 170.0)
	for m in MODES:
		var id: String = m.id
		var c := _card(mc, func() -> void: _pick("mode", id))
		c.add_line(m.icon, "", 30)
		c.add_line(m.name, "Bold")
		c.add_line(m.desc, "Note", 12)
		mode_cards[id] = c

	# ---- scenariusze ----
	var sc := section("Wybierz scenariusz", b)
	scen_box = _outer(sc)
	var i := 0
	for id in d.scenarios.order:
		i += 1
		var s: Dictionary = d.scenarios.scenarios[id]
		var open := unlocked.has(id)
		var best := float(progress.get(id, {}).get("stars", 0))
		var wins := float(progress.get(id, {}).get("wins", 0))
		var st: Dictionary = d.starts.starts[s.start]
		var sid: String = id
		var c := _card(sc, func() -> void: _pick("scenario", sid))
		UIKit.gate(c, [Why.when(not open, "Najpierw wygraj poprzedni scenariusz.")])
		if not open:
			c.modulate = Color(1, 1, 1, 0.6)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		c.box.add_child(row)
		var ic := UIKit.label(s.icon if open else "🔒")
		ic.add_theme_font_size_override("font_size", 30)
		row.add_child(ic)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 1)
		row.add_child(col)
		var head := HBoxContainer.new()
		var nm := UIKit.label("%d. %s" % [i, s.name], "Bold")
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(nm)
		head.add_child(WorldText.stars_node(best))
		col.add_child(head)
		col.add_child(UIKit.para("⏳ %s · %s %s · 🗺️ %s%s" % [WorldText.days_text(d, float(s.days)), st.icon, st.name, s.get("code", ""), (" · wygrane: %s" % J.str(wins)) if wins > 0.0 else ""], "Small"))
		col.add_child(UIKit.para(s.desc if open else "🔒 Odblokuj, wygrywając poprzedni scenariusz.", ""))
		_ignore_mouse(row)
		scen_cards[id] = c
	note(sc, "Za wygraną dostajesz 1–3 kłosy 🌾. Kolejne scenariusze odblokowują się po kolei. Każda próba to ta sama wieś, ale inny los.")

	# ---- 2. start ----
	var ss := section("Od czego zaczynasz?", b)
	start_box = _outer(ss)
	var sg := _grid(ss, 150.0)
	for id in d.starts.order:
		var s: Dictionary = d.starts.starts[id]
		var sid: String = id
		var c := _card(sg, func() -> void: _pick("start", sid))
		c.add_line(s.icon, "", 36)
		c.add_line(s.name, "Bold")
		c.add_line(s.get("summary", ""), "", 12)
		c.add_line(s.get("rhythm", ""), "Note", 11)
		var df := int(s.get("difficulty", 1))
		var stars: Label = c.add_line("Trudność: " + "★".repeat(df) + "☆".repeat(maxi(0, 3 - df)), "Small", 12)
		stars.tooltip_text = "Trudność startu"
		start_cards[id] = c

	# ---- 3. wieś (kod) ----
	var vs := section("Twoja wieś", b)
	village_box = _outer(vs)
	var cr := UIKit.buttons(vs)
	cr.add_child(UIKit.label("Kod wsi", "Bold"))
	code_input = LineEdit.new()
	code_input.theme_type_variation = "CodeInput"
	code_input.max_length = int(d.worldgen.code.length)
	code_input.text = opt.code
	code_input.custom_minimum_size.x = 150
	code_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	code_input.text_changed.connect(_on_code)
	cr.add_child(code_input)
	cr.add_child(button("🎲 Losuj", func() -> void:
		opt.code = WorldText.random_code(data)
		code_input.text = opt.code
		_sync(), "small"))
	cr.add_child(button("📋 Kopiuj", func() -> void:
		var ok := WorldText.copy_text(opt.code)
		ui.toast("📋 Skopiowano kod wsi: %s" % opt.code if ok else "Kod wsi: %s – przepisz go ręcznie." % opt.code, "good" if ok else "info"), "small"))
	var wb := UIKit.boxed(vs, "Inset")
	world_box = VBoxContainer.new()
	world_box.add_theme_constant_override("separation", 2)
	wb.add_child(world_box)
	note(vs, "Ten sam kod = ta sama wieś (gleba, cechy działki, sąsiedzi). Podaj go znajomym!")

	# ---- piaskownica: gotówka ----
	var cs := section("Gotówka na start", b)
	cash_box = _outer(cs)
	var C: Dictionary = d.scenarios.sandbox.cash
	var crow := UIKit.row(cs)
	crow.add_child(UIKit.label("💰 Ile pieniędzy?"))
	var cash_slider := _slider(float(C.min), float(C.max), float(C.step), float(opt.sandboxCash))
	crow.add_child(cash_slider)
	cash_val = UIKit.label("", "Bold")
	cash_val.custom_minimum_size.x = 96
	cash_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	crow.add_child(cash_val)
	cash_slider.value_changed.connect(func(v: float) -> void:
		opt.sandboxCash = v
		_sync())
	note(cs, "W piaskownicy całe drzewko rozwoju jest od razu odblokowane. Nie ma rankingu ani celów – buduj dla przyjemności.")

	# ---- 4. trudność ----
	var ds := section("Poziom trudności", b)
	diff_box = _outer(ds)
	var dg := _grid(ds, 140.0)
	var levels: Array = (d.difficulty.levels as Array).duplicate()
	levels.append({"id": "custom", "icon": "🛠️", "name": "Własne ustawienia", "desc": "Ustaw wszystko po swojemu suwakami poniżej."})
	for l in levels:
		var lid: String = l.id
		var c := _card(dg, func() -> void: _pick("difficulty", lid))
		c.add_line(l.get("icon", ""), "", 26)
		c.add_line(l.name, "Bold")
		c.add_line(l.get("desc", ""), "Note", 11)
		diff_cards[lid] = c
	var cb := section("Własne ustawienia", ds)
	custom_box = _outer(cb)
	var sliders := UIKit.columns(cb, 300.0)
	for key in d.difficulty.custom:
		var def: Dictionary = d.difficulty.custom[key]
		var k: String = key
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 6)
		var name_l := UIKit.para(def.name, "Small")
		name_l.custom_minimum_size.x = 120
		name_l.size_flags_horizontal = Control.SIZE_FILL
		r.add_child(name_l)
		var sl := _slider(float(def.min), float(def.max), float(def.step), float(custom.get(key, def.min)))
		r.add_child(sl)
		var val := UIKit.label("", "Bold")
		val.custom_minimum_size.x = 70
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(val)
		var show := func(v: float) -> void: val.text = "wyłączone" if k == "bankruptcyDays" and v == 0.0 else J.str(v)
		show.call(sl.value)
		sl.value_changed.connect(func(v: float) -> void:
			custom[k] = v
			show.call(v)
			opt.difficulty = "custom"
			_sync())
		sliders.add_child(r)
	note(ds, "Poziom trudności możesz później obniżyć w menu (podwyższyć tylko przy nowej grze).")

	# ---- 5. konkurenci ----
	var rs := section("Sąsiedzi do wyprzedzenia", b)
	rival_box = _outer(rs)
	var rg := _grid(rs, 220.0)
	for r in RIVALS:
		var rid: String = r.id
		var c := _card(rg, func() -> void: _pick("rivals", rid))
		c.add_line(r.icon, "", 26)
		c.add_line(r.name, "Bold")
		c.add_line(r.desc, "Note", 12)
		rival_cards[rid] = c

	# ---- fabuła ----
	var fs := section("Fabuła", b)
	story_box = _outer(fs)
	var fg := _grid(fs, 220.0)
	for r in STORY:
		var on: bool = r.id
		var c := _card(fg, func() -> void: _pick("story", on))
		c.add_line(r.icon, "", 26)
		c.add_line(r.name, "Bold")
		c.add_line(r.desc, "Note", 12)
		story_cards[on] = c

	# ---- start ----
	var foot := UIKit.boxed(b, "Inset")
	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 6)
	foot.add_child(fv)
	summary = UIKit.para("", "Bold")
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fv.add_child(summary)
	var br := UIKit.buttons(fv, true)
	start_btn = button("🐣 Zaczynamy!", _go, "primary big")
	br.add_child(start_btn)
	if not first:
		br.add_child(button("Anuluj", close))
	warn = UIKit.para("", "Note")
	warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fv.add_child(warn)
	_sync()


func _grid(parent: Control, min_w: float) -> Container:
	var g := UIKit.columns(parent, min_w)
	g.set("h_gap", 8.0)
	g.set("v_gap", 8.0)
	return g


func _card(parent: Control, on_press: Callable) -> Button:
	var c: Button = Card.new()
	c.pressed.connect(on_press)
	parent.add_child(c)
	return c


func _ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in n.get_children():
		_ignore_mouse(ch)


func _slider(lo: float, hi: float, step: float, value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size.x = 120
	s.focus_mode = Control.FOCUS_NONE
	return s


func _pick(key: String, value: Variant) -> void:
	opt[key] = value
	_sync()


func _on_code(t: String) -> void:
	var norm: String = str(Worldgen.normalize_code(data, t))
	if norm != t:
		var caret := code_input.caret_column
		code_input.text = norm
		code_input.caret_column = mini(caret, norm.length())
	opt.code = norm
	_sync()


func _go() -> void:
	var base := {"difficulty": opt.difficulty, "customDifficulty": custom.duplicate() if opt.difficulty == "custom" else null}
	var code: String = opt.code if opt.code != "" else WorldText.random_code(data)
	if opt.mode == "scenario":
		ui.start_new_game({"mode": "scenario", "scenario": opt.scenario})
	elif opt.mode == "sandbox":
		base.merge({"mode": "sandbox", "start": opt.start, "code": code, "sandboxCash": opt.sandboxCash}, true)
		ui.start_new_game(base)
	else:
		base.merge({"mode": "free", "start": opt.start, "code": code, "rivals": opt.rivals, "story": opt.story}, true)
		ui.start_new_game(base)


func _sync() -> void:
	var d := data
	var m: String = opt.mode
	for id in mode_cards:
		mode_cards[id].set_selected(id == m)
	for id in start_cards:
		start_cards[id].set_selected(id == opt.start)
	for id in diff_cards:
		diff_cards[id].set_selected(id == opt.difficulty)
	for id in rival_cards:
		rival_cards[id].set_selected(id == opt.rivals)
	for id in story_cards:
		story_cards[id].set_selected(id == opt.story)
	for id in scen_cards:
		scen_cards[id].set_selected(id == opt.scenario)
	custom_box.modulate.a = 1.0 if opt.difficulty == "custom" else 0.55
	start_box.visible = m != "scenario"
	village_box.visible = m != "scenario"
	diff_box.visible = m != "scenario"
	rival_box.visible = m == "free"
	story_box.visible = m == "free"
	cash_box.visible = m == "sandbox"
	scen_box.visible = m == "scenario"
	cash_val.text = UITexts.zl(opt.sandboxCash)
	# opis świata liczymy tylko, gdy zmienił się kod albo start (świat zależy od startu: generator odrzuca niegrywalne)
	var code_len := int(d.worldgen.code.length)
	var sig := "%s|%s" % [opt.code, opt.start]
	if m != "scenario" and sig != _world_sig:
		_world_sig = sig
		UIKit.clear(world_box)
		if str(opt.code).length() == code_len:
			WorldText.fill_lines(world_box, WorldText.world_lines(d, opt.code, opt.start))
		else:
			world_box.add_child(UIKit.para("Kod wsi ma %d znaków (litery i cyfry). Wpisz albo wylosuj." % code_len, "Note"))
	var st: Dictionary = d.starts.starts[opt.start]
	var sc: Variant = d.scenarios.scenarios.get(opt.scenario) if opt.scenario != null else null
	var diff_name := "własne ustawienia"
	for l in d.difficulty.levels:
		if l.id == opt.difficulty:
			diff_name = l.name
	if m == "scenario":
		summary.text = "%s %s – %s" % [sc.icon, sc.name, WorldText.days_text(d, float(sc.days))] if sc != null else "Wybierz scenariusz."
	else:
		summary.text = "%s · %s %s · 🗺️ %s · %s%s" % ["🏖️ Piaskownica" if m == "sandbox" else "🌻 Swobodna gra", st.icon, st.name, opt.code if opt.code != "" else "—", diff_name,
			(" · %s" % UITexts.zl(opt.sandboxCash)) if m == "sandbox" else ""]
	UIKit.gate(start_btn, [Why.when(sc == null, "Wybierz scenariusz.")] if m == "scenario" else [Why.when(str(opt.code).length() != code_len, "Kod wsi musi mieć %d znaków." % code_len)])
	var slot_now: String = Game.slot
	if first:
		warn.text = ""
	elif m == "sandbox":
		warn.text = "Obecna piaskownica zostanie zastąpiona. Zwykła gra zostaje w osobnym zapisie." if slot_now == "sandbox" else "Piaskownica ma osobny zapis – twoja zwykła gra zostaje i wrócisz do niej z menu."
	else:
		warn.text = "Obecna gra (swobodna albo scenariusz) zostanie zastąpiona. Piaskownica ma osobny zapis." if slot_now == "main" else "Zwykła gra zostanie zastąpiona. Twoja piaskownica zostaje w osobnym zapisie."
	warn.visible = warn.text != ""
