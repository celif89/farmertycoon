class_name UIKit
extends RefCounted
## Klocki do budowy okien (odpowiednik el/section/btn/meter/qtyButton/tabs z src/ui/windows.js i farmText.js).
## Wszystko zwraca zwykłe węzły Godota ze stylem z UITheme – okna wyglądają spójnie bez ręcznego stylowania.
## Opis z przykładami: docs/GODOT_UI.md.

const DashedSep := preload("res://ui/widgets/dashed_sep.gd")
const Columns := preload("res://ui/widgets/columns.gd")
const Tabs := preload("res://ui/widgets/tabs.gd")
const LineChart := preload("res://ui/widgets/chart.gd")
const Sparkline := preload("res://ui/widgets/sparkline.gd")
const PriceChart := preload("res://ui/widgets/price_chart.gd")
const SortableList := preload("res://ui/widgets/sortable_list.gd")
const DataTable := preload("res://ui/widgets/table.gd")
const Why := preload("res://ui/why.gd")
const HelpTexts := preload("res://ui/help_texts.gd")


# ---------- praca po kawałku (płynność okien) ----------

## Ile milisekund jednej klatki okna mogą zająć budowaniem treści. Reszta czeka na następne klatki.
const WORK_MS := 7.0
## true = wszystko od razu, także w ukrytych zakładkach (testy bez klatek – tests/run_tests.gd).
static var instant := false
static var _work_frame := -1
static var _work_usec := 0


## Czy w tej klatce jest jeszcze czas na budowanie.
static func may_work() -> bool:
	if Engine.get_process_frames() != _work_frame:
		_work_frame = Engine.get_process_frames()
		_work_usec = 0
	return instant or _work_usec < int(WORK_MS * 1000.0)


## Wykonuje kawałek pracy i dolicza go do czasu tej klatki.
static func work(job: Callable) -> void:
	var t := Time.get_ticks_usec()
	job.call()
	_work_usec += Time.get_ticks_usec() - t


# ---------- napisy ----------

## Napis bez zawijania. variant: "" | "Bold" | "Heading" | "Note" | "NoteWarn" | "NoteGood" | "Small" | "Big"…
static func label(text: String, variant: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variant != "":
		l.theme_type_variation = variant
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	return l


## Akapit (zawija się do szerokości okna).
static func para(text: String, variant: String = "") -> Label:
	var l := label(text, variant)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 90
	return l


## Tekst z formatowaniem BBCode ([b], [i], [color=#c0573f]…). Wartości z gry przepuść przez UITexts.bb().
static func rich(bbcode: String, variant: String = "") -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.custom_minimum_size.x = 40
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	if variant != "":
		r.theme_type_variation = variant
	r.text = bbcode
	return r


## Notatka pod treścią (mniejsza, brązowa); "NoteWarn" – czerwona, "NoteGood" – zielona.
static func note(parent: Control, text: String, variant: String = "Note") -> Label:
	var l := para(text, variant)
	if parent != null:
		parent.add_child(l)
	return l


## Zmienia tekst tylko, gdy jest inny (mniej pracy dla układu okna).
static func set_text(node: Control, text: String) -> void:
	if node is Label:
		if (node as Label).text != text:
			(node as Label).text = text
	elif node is Button:
		if (node as Button).text != text:
			(node as Button).text = text
	elif node is RichTextLabel:
		if (node as RichTextLabel).text != text:
			(node as RichTextLabel).text = text


static func set_visible(node: CanvasItem, on: bool) -> void:
	if node.visible != on:
		node.visible = on


## Usuwa wszystkie dzieci kontenera (do przebudowy fragmentu okna).
static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


# ---------- układ ----------

## Sekcja (.panel-section): nagłówek, treść, przerywana linia pod spodem. Zwraca VBox na treść.
static func section(parent: Control, heading: String = "") -> VBoxContainer:
	var outer := VBoxContainer.new()
	outer.name = "Section"
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 4)
	outer.set_meta("section", true)
	if heading != "":
		var h := label(heading, "Heading")
		h.name = "Heading"
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		outer.add_child(h)
	var content := VBoxContainer.new()
	content.name = "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(content)
	var sep := DashedSep.new()
	sep.name = "Sep"
	outer.add_child(sep)
	if parent != null:
		parent.add_child(outer)
	return content


## Nagłówek sekcji (np. żeby go zmienić w refresh): UIKit.section_heading(content).
static func section_heading(content: Control) -> Label:
	return content.get_parent().get_node_or_null("Heading")


## Wiersz poziomy (.row).
static func row(parent: Control = null, sep: int = -1) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.alignment = BoxContainer.ALIGNMENT_BEGIN
	if sep >= 0:
		r.add_theme_constant_override("separation", sep)
	if parent != null:
		parent.add_child(r)
	return r


## Rząd przycisków, który zawija się na wąskim ekranie (.row.buttons).
static func buttons(parent: Control = null, center: bool = false) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if center:
		f.alignment = FlowContainer.ALIGNMENT_CENTER
	if parent != null:
		parent.add_child(f)
	return f


## „Etykieta …… wartość” (wartość pogrubiona po prawej). Zwraca Label wartości.
static func kv(parent: Control, key: String, value: String = "") -> Label:
	var r := row(parent)
	var k := para(key)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(k)
	var v := label(value, "Bold")
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(v)
	return v


static func spacer(h: float = 8.0, expand: bool = false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(h, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


## Przerywana linia (jak granica sekcji).
static func hsep() -> Control:
	return DashedSep.new()


## Kolumny (.split / CSS grid auto-fit): dzieci układają się w tyle kolumn, ile się zmieści (każda ≥ min_width).
## Na wąskim ekranie – jedna kolumna. Wkładaj do niego sekcje: UIKit.section(cols, "…").
static func columns(parent: Control = null, min_width: float = 320.0) -> Container:
	var c: Container = Columns.new()
	c.set("min_column_width", min_width)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(c)
	return c


## Ramka z tłem (np. "Inset", "Gossip", "ChipGold"). Zwraca PanelContainer – dodaj do niego treść.
static func boxed(parent: Control, variant: String = "Inset") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variant
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(p)
	return p


## Plakietka z tekstem (np. stan targu).
static func chip(text: String, variant: String = "Chip") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variant
	var l := label(text, "Bold")
	l.add_theme_font_size_override("font_size", 13)
	p.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p


# ---------- przyciski ----------

## Nazwa odmiany przycisku z „klas”: "primary small" → "BtnPrimarySmall", "" → "Button", "danger" → "BtnDanger".
static func btn_variation(style: String) -> String:
	var s := ""
	var z := ""
	for w in style.split(" ", false):
		match w.to_lower():
			"primary": s = "Primary"
			"danger": s = "Danger"
			"ghost": s = "Ghost"
			"soft": s = "Soft"
			"small": z = "Small"
			"tiny": z = "Tiny"
			"big": z = "Big"
	var v := "Btn" + s + z
	return "" if v == "Btn" else v


## Przycisk. style: "" | "primary" | "danger" | "ghost" | "soft" + rozmiar "small" | "tiny" | "big" (np. "primary small").
static func button(text: String, on_press: Callable = Callable(), style: String = "", tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = btn_variation(style)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if tip != "":
		b.tooltip_text = tip
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


## Przycisk, który wysyła polecenie gracza (Game.dispatch przez UIRoot – błąd pokaże komunikat).
## on_ok(result) – po udanym poleceniu (np. zamknij okno albo pokaż toast).
static func action(text: String, cmd: Dictionary, style: String = "", on_ok: Callable = Callable(), tip: String = "") -> Button:
	var go := func() -> void:
		var ui: Node = UIRoot.instance
		var r: Dictionary = ui.dispatch(cmd) if ui != null else Game.dispatch(cmd)
		if r.get("ok", false) and on_ok.is_valid():
			on_ok.call(r)
	return button(text, go, style, tip)


## Włącza/wyłącza przycisk z podpowiedzią „dlaczego nie” (gdy wyłączony).
static func set_enabled(b: BaseButton, on: bool, why_not: String = "") -> void:
	if b.disabled == on:
		b.disabled = not on
	if why_not != "":
		b.tooltip_text = "" if on else why_not


## Przycisk z powodami „dlaczego nie”: działa, gdy lista nie ma żadnego powodu. Powody dają funkcje z ui/why.gd
## (Why.cash, Why.unlock, Why.item, Why.when albo zwykły tekst; "" = nie przeszkadza). Dymek pokazuje je po najechaniu,
## a na tablecie po stuknięciu w wyszarzony przycisk. tip – zwykły opis, widoczny zawsze.
static func gate(b: BaseButton, reasons: Array, tip: String = "") -> void:
	var left := reasons.filter(func(r: Variant) -> bool: return r is Callable or str(r) != "")
	if b.disabled == left.is_empty():
		b.disabled = not left.is_empty()
	b.set_meta("why", left)
	if b.tooltip_text != tip and tip != "":
		b.tooltip_text = tip


## Kłódka zamkniętej funkcji: „🔒 w Rozwoju: 🐇 Króliki → Klatki”. Dymek mówi, czego brakuje, a stuknięcie otwiera Rozwój na tej gałęzi.
static func lock_for(data: Dictionary, feature: Variant) -> PanelContainer:
	var c := lock_note(Progression.unlock_hint(data, feature))
	c.set_meta("why", [Why.unlock_text.bind(feature)])
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	var rungs := Progression.rungs_for(data, feature)
	if rungs.is_empty():
		return c
	var branch: String = Progression.rung_def(data, rungs[0]).branch.id
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var from := [Vector2.INF]
	c.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				from[0] = ev.global_position
			elif from[0].distance_to(ev.global_position) < 12.0 and UIRoot.instance != null: # przewijanie palcem to nie stuknięcie
				UIRoot.instance.open_panel("development", {"branch": branch}))
	return c


## Nazwa z „?” obok (gdy hasło istnieje) – tytuły kart w Budowie i Rozwoju.
static func titled(text: String, help: String = "") -> Control:
	var dot := help_dot(help) if help != "" else null
	if dot == null:
		return para(text, "Bold")
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	r.add_child(label(text, "Bold"))
	r.add_child(dot)
	return r


## Mały „?” z wyjaśnieniem w 2–3 zdaniach (ui/help_texts.gd): dymek po najechaniu, na tablecie po stuknięciu.
## key – hasło z HelpTexts. Nieznane hasło = null (nic do pokazania).
static func help_dot(key: String) -> Button:
	var text := HelpTexts.of(key)
	if text == "":
		return null
	var b := Button.new()
	b.text = "?"
	b.theme_type_variation = "HelpDot"
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_HELP
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.tooltip_text = text
	b.set_meta("help", true)
	b.pressed.connect(func() -> void:
		if UIRoot.instance != null:
			UIRoot.instance.show_tip_of(b))
	return b


## Kłódka „🔒 od poziomu N” / „🔒 w Rozwoju: …”.
static func lock_note(hint: Variant) -> PanelContainer:
	var t := "🔒"
	if hint is float or hint is int:
		t = "🔒 od poziomu %s" % J.str(float(hint))
	elif hint is String and hint != "":
		t = "🔒 " + hint
	return chip(t)


## Pole liczbowe + przycisk („Sprzedaj [10]”): on_go(n: int). max < 1 → przycisk wyłączony.
static func qty_button(text: String, max_qty: float, on_go: Callable, opts: Dictionary = {}) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 4)
	var sb := SpinBox.new()
	sb.min_value = 1
	sb.max_value = maxf(1.0, floorf(max_qty)) if opts.get("clamp", true) else 1000000.0
	sb.step = opts.get("step", 1.0)
	sb.value = opts.get("value", maxf(1.0, floorf(max_qty)))
	sb.custom_minimum_size.x = 84
	sb.select_all_on_focus = true
	sb.alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.add_child(sb)
	var go := func() -> void:
		sb.apply()
		var n := int(sb.value)
		if n > 0:
			on_go.call(n)
	var b := button(text, go, opts.get("style", "small"))
	b.disabled = max_qty < 1.0
	r.add_child(b)
	r.set_meta("spin", sb)
	r.set_meta("button", b)
	return r


## Aktualizacja qty_button w refresh (nowe maksimum).
static func qty_update(q: HBoxContainer, max_qty: float) -> void:
	var sb: SpinBox = q.get_meta("spin")
	var b: Button = q.get_meta("button")
	var m := maxf(1.0, floorf(max_qty))
	if sb.max_value != m:
		sb.max_value = m
	b.disabled = max_qty < 1.0


# ---------- paski, wykresy, tabele, zakładki ----------

## Pasek 0..1 (.meter). variant: "" (złoty) | "MeterLow" | "MeterGreen" | "MeterBlue". Zmiana: set_meter(pasek, v).
static func meter(value: float, variant: String = "", height: float = 14.0) -> ProgressBar:
	var p := ProgressBar.new()
	p.min_value = 0.0
	p.max_value = 1.0
	p.step = 0.0
	p.show_percentage = false
	p.custom_minimum_size = Vector2(40, height)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.theme_type_variation = variant
	p.value = clampf(value, 0.0, 1.0)
	return p


static func set_meter(p: ProgressBar, value: float, variant: Variant = null) -> void:
	var v := clampf(value, 0.0, 1.0)
	if absf(p.value - v) > 0.0005:
		var tw := p.create_tween()
		tw.tween_property(p, "value", v, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if variant != null and p.theme_type_variation != variant:
		p.theme_type_variation = variant


## Pasek z podpisem („Woda [████  ] 60%”) – jak bar() z branchText.js. Zwraca ProgressBar.
static func labeled_meter(parent: Control, text: String, value: float, variant: String = "") -> ProgressBar:
	var r := row(parent)
	var l := label(text, "Small")
	l.custom_minimum_size.x = 74
	r.add_child(l)
	var p := meter(value, variant, 12.0)
	r.add_child(p)
	return p


## Zakładki: list = [{"id", "label", "body": Control}] (albo "build": Callable(VBoxContainer) – zbudowane przy pierwszym pokazaniu).
## Zwraca UITabs (VBoxContainer) z metodami select(id), set_tab_visible(id, on), set_label(id, text), current.
static func tabs(list: Array, on_change: Callable = Callable(), initial: String = "") -> VBoxContainer:
	var t: VBoxContainer = Tabs.new()
	t.call("setup", list, on_change, initial)
	return t


## Wykres liniowy/słupkowy (charts.js → chart): opts {labels: [], series: [{name, color, values, bars?}], y_unit, height, format: Callable}.
static func chart(opts: Dictionary) -> Control:
	var c: Control = LineChart.new()
	c.call("set_data", opts)
	return c


## Miniwykres do wiersza tabeli.
static func sparkline(values: Array, color: Color = Color("#a0602e"), size: Vector2 = Vector2(64, 18)) -> Control:
	var s: Control = Sparkline.new()
	s.custom_minimum_size = size
	s.call("set_values", values, color)
	return s


## Wykres ceny (14 dni + dziś + prognoza): history [{day, price, sold}], today {day, price}, forecast {day, price} | null.
static func price_chart(history: Array, today: Dictionary, forecast: Variant = null) -> Control:
	var c: Control = PriceChart.new()
	c.call("set_data", history, today, forecast)
	return c


## Lista z przeciąganiem za ☰ i strzałkami ↑ ↓ (sortable.js). on_move(from, to) – po puszczeniu.
## Wiersze dodaj przez list.add_item(control).
static func sortable(on_move: Callable) -> VBoxContainer:
	var s: VBoxContainer = SortableList.new()
	s.connect("moved", on_move)
	return s


## Tabela (np. handel): columns [{id, title, width?, align?, sort?: Callable(row)->Variant}], przyklejona pierwsza kolumna,
## przewijanie w poziomie na wąskim ekranie, sortowanie po kliknięciu nagłówka. set_rows(rows, cell: Callable(row, col_id) -> Control|String).
static func table(columns: Array, opts: Dictionary = {}) -> Control:
	var t: Control = DataTable.new()
	t.call("setup", columns, opts)
	return t


## Przeniesienie elementu tablicy (kopia) – do sortowanych list.
static func move_item(arr: Array, from: int, to: int) -> Array:
	var out := arr.duplicate()
	var x: Variant = out[from]
	out.remove_at(from)
	out.insert(to, x)
	return out


# ---------- teksty towarów i pieniędzy ----------

static func zl(v: Variant) -> String:
	return UITexts.zl(v)


## „🥚 Jajko ×12”.
static func item_line(item: String, qty: Variant = null) -> String:
	var s := UITexts.item_label(Game.data, item)
	if qty != null:
		s += " ×" + J.str(float(qty))
	return s
