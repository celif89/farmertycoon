extends UIPanel
## Drobne klocki okien kurnika i handlu (część P1): kolorowa kropka zwierzęcia, jajko w gnieździe, plakietka rzadkości,
## karta-wiersz, przycisk-polecenie przez okno (panel.dispatch – błąd pokaże toast), „link” do innego okna.
## Plik leży w ui/panels, więc formalnie dziedziczy po UIPanel – nie otwieraj go jako okna, używaj przez preload:
##   const K := preload("res://ui/panels/p1_kit.gd")


## Kropka w kolorze zwierzęcia (.hen-dot).
class Dot extends Control:
	var color := Color("#c4592e")
	var diameter := 14.0

	func _init(c: Color = Color("#c4592e"), d: float = 14.0) -> void:
		color = c
		diameter = d
		custom_minimum_size = Vector2(d, d)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_color(c: Color) -> void:
		if c != color:
			color = c
			queue_redraw()

	func _draw() -> void:
		var r := diameter * 0.5
		var c := size * 0.5
		draw_circle(c + Vector2(0, 1), r, Color(0.3, 0.18, 0.1, 0.25))
		draw_circle(c, r, Color("#8a6a52"))
		draw_circle(c, r - 2.0, color)
		draw_circle(c + Vector2(-r * 0.3, -r * 0.3), r * 0.25, Color(1, 1, 1, 0.35))


## Jajko w gnieździe (.mini-egg): nieprześwietlone / zapłodnione / niezapłodnione, rasowe / złote.
class MiniEgg extends Control:
	var kind := ""      # "" | "fertile" | "blind"
	var rare := ""      # "" | "premium" | "golden"

	func _init(p_kind: String = "", p_rare: String = "") -> void:
		kind = p_kind
		rare = p_rare
		custom_minimum_size = Vector2(15, 19)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _shape(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 24:
			var t := TAU * float(i) / 24.0
			var y := sin(t)
			# jajko: górna połowa węższa
			var k := 0.82 if y < 0.0 else 1.0
			pts.append(c + Vector2(cos(t) * rx * k, y * ry))
		return pts

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.5 + 0.5)
		var fill := Color("#f5e2c4")
		var edge := Color("#c9a27a")
		if rare == "premium":
			fill = Color("#cfe6ff")
			edge = Color("#4f8fc0")
		elif rare == "golden":
			fill = Color("#f7d24a")
			edge = Color("#d9a441")
			draw_circle(c, 9.0, Color(0.95, 0.76, 0.29, 0.35))
		if kind == "fertile":
			fill = Color("#ffe6a8") if rare == "" else fill
			edge = Color("#d9a441")
		var a := 0.55 if kind == "blind" else 1.0
		draw_colored_polygon(_shape(c + Vector2(0, 1), 6.5, 8.5), Color(0.3, 0.18, 0.1, 0.18 * a))
		draw_colored_polygon(_shape(c, 6.5, 8.5), Color(edge, a))
		draw_colored_polygon(_shape(c, 4.8, 6.8), Color(fill, a))
		if kind == "fertile":
			draw_circle(c + Vector2(0, 1), 2.2, Color("#f2b632"))
		draw_circle(c + Vector2(-2.0, -3.0), 1.4, Color(1, 1, 1, 0.55 * a))


## Plakietka rzadkości rasy (.rarity-tag): biały tekst na kolorze rzadkości.
static func rarity_tag(text: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 0
	sb.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", sb)
	var l := UIKit.label(text, "Bold")
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", color.darkened(0.35))
	l.add_theme_constant_override("outline_size", 3)
	p.add_child(l)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


## Karta z ramką (np. zamówienie, urządzenie, wiersz oferty). variant: "Inset" | "Paper" | "ChipGold" | "ChipGood" | "Chip".
## Zwraca HBox na treść (karta = jej rodzic).
static func card_row(parent: Control, variant: String = "Inset", sep: int = 10) -> HBoxContainer:
	var card := UIKit.boxed(parent, variant)
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", sep)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(r)
	return r


## Wiersz „tekst … przycisk” (.upgrade-row): tekst (BBCode) rozciągnięty, przycisk po prawej.
static func offer_row(parent: Control, bbcode: String, btn: Control, variant: String = "Inset") -> HBoxContainer:
	var r := card_row(parent, variant)
	var t := UIKit.rich(bbcode)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(t)
	if btn != null:
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(btn)
	return r


## Przycisk wysyłający polecenie przez okno (panel.dispatch: błąd → toast po polsku, okno odświeża się samo).
## on_ok(result) – po udanym poleceniu.
static func act(panel: UIPanel, text: String, cmd: Dictionary, style: String = "", tip: String = "", on_ok: Callable = Callable()) -> Button:
	var go := func() -> void:
		var r: Dictionary = panel.dispatch(cmd)
		if r.get("ok", false) and on_ok.is_valid():
			on_ok.call(r)
	return UIKit.button(text, go, style, tip)


## Tekst z ikoną-emoji w dużym rozmiarze (ikona zamówienia, urządzenia).
static func big_icon(text: String, px: int = 24, w: float = 32.0) -> Label:
	var l := UIKit.label(text)
	l.add_theme_font_size_override("font_size", px)
	l.custom_minimum_size.x = w
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


## Kolor tekstu stanu (cls z animal_status: good | warn | bad | "").
static func status_variant(cls: String) -> String:
	match cls:
		"good":
			return "NoteGood"
		"bad", "warn":
			return "NoteWarn"
	return "Note"


## Przewija okno tak, żeby kontrolka była widoczna (np. rozwinięty wykres pod tabelą).
static func scroll_to(c: Control) -> void:
	var n: Node = c.get_parent()
	while n != null and not (n is ScrollContainer):
		n = n.get_parent()
	if n is ScrollContainer:
		(n as ScrollContainer).ensure_control_visible.call_deferred(c)
