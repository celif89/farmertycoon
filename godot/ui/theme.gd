class_name UITheme
extends RefCounted
## Motyw interfejsu (odpowiednik src/ui/styles.css): ciepłe brązy, drewno, papier, zaokrąglone rogi, czcionka Nunito.
## Budowany w kodzie (bez pliku .tres), żeby jednym przełącznikiem zmieniać gęstość (kompaktowe/normalne okna)
## i tryb dotyku (przyciski ≥ 44 px) – UIRoot woła UITheme.build({...}) i podmienia motyw całego interfejsu.
##
## Odmiany (theme_type_variation) dla autorów okien – zamiast klas CSS:
##   Przyciski:  "Btn" + styl + rozmiar, styl: "" | Primary | Danger | Ghost | Soft, rozmiar: "" | Small | Tiny | Big
##               np. "BtnPrimary", "BtnSmall", "BtnDangerSmall", "BtnPrimaryBig" (UIKit.button(..., "primary small") składa nazwę).
##   Karty:      "Card", "CardSelected" (duże przyciski-karty: start, tryb, trudność)
##   HUD:        "HudButton", "HudButtonActive", "HudButtonGlow", "HudButtonAlert", "SpeedButton", "SpeedButtonActive", "CamButton"
##   Zakładki:   "Tab", "TabActive"
##   Napisy:     "Heading" (nagłówek sekcji), "Title" (nagłówek okna), "Note", "NoteWarn", "NoteGood", "Bold", "Big", "Small",
##               "HudValue", "HudUnit", "HudIcon", "Badge"
##   Panele:     "WindowFrame", "Paper", "HudBar", "HudPill", "SideCard", "Toast", "ToastError", "ToastGood", "ToastWarn",
##               "TipPanel", "TutorialBubble", "Inset", "Gossip", "AttnBubble", "Chip"
##   Paski:      ProgressBar (złoty), "MeterLow" (pomarańczowy), "MeterGreen" (zielony), "MeterBlue"

# ---- kolory (styles.css → :root) ----
const WOOD := Color("#a8744c")
const WOOD_DARK := Color("#7d5236")
const WOOD_LIGHT := Color("#c99a6a")
const PAPER := Color("#fbf3e2")
const PAPER_DARK := Color("#efe0c2")
const PAPER_EDGE := Color("#d8c39c")
const INK := Color("#4a3426")
const INK_SOFT := Color("#7a5e48")
const GREEN := Color("#6aa84e")
const GREEN_DARK := Color("#4f8a3a")
const RED := Color("#c0573f")
const RED_DARK := Color("#8f3a2a")
const GOLD := Color("#e8b84a")
const CREAM := Color("#fff6e4")
const SHADOW := Color(0.235, 0.137, 0.078, 0.35)
const BLUE := Color("#5b88b5")

const FONT_DIR := "res://ui/fonts/"

static var _fonts := {}
## Czcionki zapasowe z emoji i symbolami. W przeglądarce gra nie widzi czcionek systemu – bez nich byłyby kwadraciki.
## Znaku, którego w nich nie ma, szuka jeszcze system (na komputerze).
const WEB_FALLBACKS := ["SymbolsWeb.ttf", "EmojiWeb.ttf"]


## Czcionka Nunito: "regular" | "italic" | "bold" | "extrabold" | "black". Emoji – z WEB_FALLBACKS.
static func font(weight: String = "regular") -> Font:
	if _fonts.has(weight):
		return _fonts[weight]
	var file: String = {"regular": "Nunito-Regular.ttf", "italic": "Nunito-Italic.ttf", "bold": "Nunito-Bold.ttf",
		"extrabold": "Nunito-ExtraBold.ttf", "black": "Nunito-Black.ttf"}.get(weight, "Nunito-Regular.ttf")
	var f: FontFile = null
	var path := FONT_DIR + file
	if ResourceLoader.exists(path):
		f = load(path) as FontFile
	if f == null and FileAccess.file_exists(path):
		# plik nie zaimportowany (np. pierwsze uruchomienie bez edytora) – wczytaj bezpośrednio
		f = FontFile.new()
		f.load_dynamic_font(path)
	if f == null:
		_fonts[weight] = ThemeDB.fallback_font
		return ThemeDB.fallback_font
	f.allow_system_fallback = true
	# własne czcionki z emoji wszędzie, nie tylko w przeglądarce: szukanie znaku w systemie trwało ok. 1,5 ms na każdy napis
	f.fallbacks = web_fallbacks()
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	f.oversampling = 0.0
	_fonts[weight] = f
	return f


static func web_fallbacks() -> Array[Font]:
	var out: Array[Font] = []
	for file in WEB_FALLBACKS:
		out.append(load(FONT_DIR + file) as Font)
	return out


static func box(bg: Color, radius: int = 10, border: int = 0, border_color: Color = Color.TRANSPARENT, margin: Vector4 = Vector4(8, 6, 8, 6)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if border > 0:
		s.set_border_width_all(border)
		s.border_color = border_color
	s.content_margin_left = margin.x
	s.content_margin_top = margin.y
	s.content_margin_right = margin.z
	s.content_margin_bottom = margin.w
	s.anti_aliasing = true
	s.anti_aliasing_size = 0.8
	s.corner_detail = 8
	return s


static func _shadow(s: StyleBoxFlat, size: int = 10, offset: Vector2 = Vector2(0, 4), color: Color = SHADOW) -> StyleBoxFlat:
	s.shadow_color = color
	s.shadow_size = size
	s.shadow_offset = offset
	return s


## Przycisk jak .btn w CSS: płaski z „podcięciem” u dołu (inset 0 -3px 0), po najechaniu jaśniejszy i 1 px wyżej,
## wciśnięty – niższy podcięcie. pad = odstępy wewnętrzne, edge = kolor podcięcia.
static func _btn_styles(bg: Color, edge: Color, pad: Vector2, radius: int, edge_px: int) -> Dictionary:
	var normal := box(bg, radius, 0, Color.TRANSPARENT, Vector4(pad.x, pad.y, pad.x, pad.y))
	normal.border_width_bottom = edge_px
	normal.border_color = edge
	normal.content_margin_bottom = pad.y
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.07)
	hover.expand_margin_top = 1
	hover.content_margin_top = pad.y
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.05)
	pressed.border_width_bottom = maxi(1, edge_px - 2)
	pressed.border_width_top = edge_px - pressed.border_width_bottom
	pressed.border_color = edge
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(bg, 0.45)
	disabled.border_color = Color(edge, 0.45)
	var focus := box(Color.TRANSPARENT, radius + 2, 2, Color(GOLD, 0.85))
	focus.draw_center = false
	focus.expand_margin_left = 2
	focus.expand_margin_right = 2
	focus.expand_margin_top = 2
	focus.expand_margin_bottom = 2
	return {"normal": normal, "hover": hover, "pressed": pressed, "disabled": disabled, "focus": focus, "hover_pressed": pressed}


static func _set_btn(t: Theme, type: String, st: Dictionary, fg: Color, size: int, weight: String = "extrabold") -> void:
	for k in st:
		t.set_stylebox(k, type, st[k])
	t.set_color("font_color", type, fg)
	t.set_color("font_hover_color", type, fg)
	t.set_color("font_pressed_color", type, fg)
	t.set_color("font_hover_pressed_color", type, fg)
	t.set_color("font_focus_color", type, fg)
	t.set_color("font_disabled_color", type, Color(fg, 0.5))
	t.set_color("icon_normal_color", type, fg)
	t.set_font("font", type, font(weight))
	t.set_font_size("font_size", type, size)
	t.set_constant("h_separation", type, 6)


## Buduje cały motyw. opts: {"dense": bool (okna kompaktowe), "touch": bool (dotyk – większe przyciski)}.
static func build(opts: Dictionary = {}) -> Theme:
	var dense: bool = opts.get("dense", false)
	var touch: bool = opts.get("touch", false)
	var t := Theme.new()
	var fs := 13 if dense else 15 # tekst okien
	t.default_font = font("regular")
	# napis, zanim trafi do okna, liczy się czcionką domyślną silnika – niech też zna nasze emoji (inaczej szuka ich w systemie: 0,5 ms na napis)
	ThemeDB.fallback_font = font("regular")
	var base := ThemeDB.get_default_theme()
	base.default_font = font("regular")
	# tak samo pogrubienia w RichTextLabel: pierwsze [b] rysowało domyślne litery silnika (w przeglądarce prawie sekunda w menu)
	for pair in [["normal_font", "regular"], ["bold_font", "bold"], ["italics_font", "italic"], ["bold_italics_font", "bold"], ["mono_font", "regular"]]:
		base.set_font(pair[0], "RichTextLabel", font(pair[1]))
	t.default_font_size = fs
	t.set_meta("dense", dense)
	t.set_meta("touch", touch)

	# ---- napisy ----
	t.set_color("font_color", "Label", INK)
	t.set_color("font_shadow_color", "Label", Color.TRANSPARENT)
	t.set_constant("line_spacing", "Label", 1)
	var label_var := func(name: String, weight: String, size: int, color: Color) -> void:
		t.set_type_variation(name, "Label")
		t.set_font("font", name, font(weight))
		t.set_font_size("font_size", name, size)
		t.set_color("font_color", name, color)
	label_var.call("Bold", "extrabold", fs, INK)
	label_var.call("Heading", "extrabold", fs + 1 if dense else fs + 1, WOOD_DARK)
	label_var.call("Note", "regular", fs - 2, INK_SOFT)
	label_var.call("NoteWarn", "bold", fs - 2, RED)
	label_var.call("NoteGood", "bold", fs - 2, GREEN_DARK)
	label_var.call("Small", "bold", fs - 3, INK_SOFT)
	label_var.call("Big", "black", 26, WOOD_DARK)
	label_var.call("HudValue", "extrabold", 16, INK)
	label_var.call("HudUnit", "bold", 12, INK_SOFT)
	label_var.call("HudIcon", "regular", 16, INK)
	label_var.call("Badge", "extrabold", 12, Color.WHITE)
	label_var.call("Title", "black", 16 if dense else 20, CREAM)
	t.set_color("font_shadow_color", "Title", Color(0.24, 0.12, 0.04, 0.55))
	t.set_constant("shadow_offset_x", "Title", 0)
	t.set_constant("shadow_offset_y", "Title", 2)

	# ---- tekst z formatowaniem (BBCode) ----
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_font("normal_font", "RichTextLabel", font("regular"))
	t.set_font("bold_font", "RichTextLabel", font("extrabold"))
	t.set_font("italics_font", "RichTextLabel", font("italic"))
	t.set_font("bold_italics_font", "RichTextLabel", font("bold"))
	for k in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]:
		t.set_font_size(k, "RichTextLabel", fs)
	t.set_constant("line_separation", "RichTextLabel", 2)
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_stylebox("focus", "RichTextLabel", StyleBoxEmpty.new())

	# ---- przyciski (.btn) ----
	var pad_y := 6 if dense else 8
	var pad_x := 10 if dense else 13
	if touch:
		pad_y = 11
		pad_x = 14
	var sizes := {
		"": {"pad": Vector2(pad_x, pad_y), "font": fs - 1 if not dense else fs, "radius": 10},
		"Small": {"pad": Vector2(pad_x - 3, (pad_y - 3) if not touch else 10), "font": fs - 2, "radius": 9},
		"Tiny": {"pad": Vector2(6, (2 if not touch else 8)), "font": fs - 3, "radius": 7},
		"Big": {"pad": Vector2(22, 12), "font": 17, "radius": 12},
	}
	var styles := {
		"": [PAPER_DARK, PAPER_EDGE, INK],
		"Primary": [GREEN, GREEN_DARK, Color.WHITE],
		"Danger": [RED, RED_DARK, Color.WHITE],
		"Soft": [Color("#fff6dc"), Color("#e8cf98"), INK],
		"Ghost": [Color(1, 1, 1, 0), Color(1, 1, 1, 0), INK_SOFT],
	}
	for sname in styles:
		for zname in sizes:
			var type: String = "Btn" + sname + zname
			if type == "Btn":
				type = "Button"
			else:
				t.set_type_variation(type, "Button")
			var z: Dictionary = sizes[zname]
			var c: Array = styles[sname]
			var st := _btn_styles(c[0], c[1], z.pad, z.radius, 3 if zname != "Tiny" else 2)
			if sname == "Ghost":
				for k in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
					(st[k] as StyleBoxFlat).border_width_bottom = 0
					(st[k] as StyleBoxFlat).border_width_top = 0
				(st.hover as StyleBoxFlat).bg_color = Color(WOOD, 0.1)
			_set_btn(t, type, st, c[2], z.font)
	t.set_color("font_outline_color", "BtnPrimary", Color(GREEN_DARK, 0.6))

	# karty (wybór startu, trybu, trudności)
	for v in [["Card", PAPER_EDGE, Color("#f6ecd6")], ["CardSelected", GREEN, Color("#e4f3d8")]]:
		var cs := box(v[2], 14, 3, v[1], Vector4(8, 8, 8, 8))
		var ch := cs.duplicate() as StyleBoxFlat
		ch.bg_color = (v[2] as Color).lightened(0.25)
		var cp := cs.duplicate() as StyleBoxFlat
		cp.bg_color = (v[2] as Color).darkened(0.04)
		if v[0] == "CardSelected":
			_shadow(cs, 4, Vector2.ZERO, Color(GREEN, 0.35))
			_shadow(ch, 4, Vector2.ZERO, Color(GREEN, 0.35))
		var cd := cs.duplicate() as StyleBoxFlat
		cd.bg_color = Color(cd.bg_color, 0.55)
		t.set_type_variation(v[0], "Button")
		_set_btn(t, v[0], {"normal": cs, "hover": ch, "pressed": cp, "hover_pressed": cp, "disabled": cd, "focus": StyleBoxEmpty.new()}, INK, fs, "bold")

	# ---- HUD ----
	var hb_pad := Vector2(10, 7) if touch else Vector2(6, 4)
	var hud_variants := {
		"HudButton": [PAPER, Color("#e6d3ae"), INK],
		"HudButtonActive": [GREEN, GREEN_DARK, Color("#fffdf6")],
		"HudButtonGlow": [Color("#fff1b8"), GOLD, INK],
		"HudButtonAlert": [Color("#ffd9cf"), Color("#e8a090"), INK],
		"HudButtonDim": [Color(PAPER, 0.6), Color("#e6d3ae"), INK_SOFT],
		"HudChip": [Color("#fff3c8"), Color("#e8cf98"), INK],
		"HudChipSandbox": [Color("#dff0f7"), Color("#b8d6e4"), INK],
		"HudChipUrgent": [Color("#ffd9c8"), Color("#e8a090"), INK],
		"SpeedButton": [WOOD_LIGHT, Color("#b5845a"), INK],
		"SpeedButtonActive": [PAPER, GOLD, INK],
	}
	for hv in hud_variants:
		var c2: Array = hud_variants[hv]
		var st2 := _btn_styles(c2[0], c2[1], hb_pad, 8, 2)
		if hv == "HudButtonGlow" or hv == "HudChipUrgent":
			for k in ["normal", "hover"]:
				_shadow(st2[k], 6, Vector2.ZERO, Color(GOLD, 0.8))
		t.set_type_variation(hv, "Button")
		_set_btn(t, hv, st2, c2[2], (17 if str(hv).begins_with("HudButton") else 14) + (2 if touch else 0))
		if touch:
			t.set_constant("icon_max_width", hv, 0)
	var cam := box(Color(PAPER, 0.94), 24, 2, WOOD, Vector4(6, 4, 6, 4))
	_shadow(cam, 8, Vector2(0, 3))
	var cam_p := cam.duplicate() as StyleBoxFlat
	cam_p.bg_color = PAPER_DARK
	var cam_h := cam.duplicate() as StyleBoxFlat
	cam_h.bg_color = Color.WHITE
	t.set_type_variation("CamButton", "Button")
	_set_btn(t, "CamButton", {"normal": cam, "hover": cam_h, "pressed": cam_p, "hover_pressed": cam_p, "disabled": cam, "focus": StyleBoxEmpty.new()}, INK, 22)

	# zakładki (własne przyciski – wygodniejsze niż TabContainer przy przewijanej treści)
	var tab_pad := Vector2(12, 10) if touch else (Vector2(8, 3) if dense else Vector2(10, 5))
	var tab := box(Color("#ecdcbc"), 8, 0, Color.TRANSPARENT, Vector4(tab_pad.x, tab_pad.y, tab_pad.x, tab_pad.y))
	tab.corner_radius_bottom_left = 0
	tab.corner_radius_bottom_right = 0
	var tab_h := tab.duplicate() as StyleBoxFlat
	tab_h.bg_color = Color("#f3e6cb")
	var tab_a := tab.duplicate() as StyleBoxFlat
	tab_a.bg_color = Color("#fff8ea")
	tab_a.border_width_bottom = 3
	tab_a.border_color = GOLD
	t.set_type_variation("Tab", "Button")
	_set_btn(t, "Tab", {"normal": tab, "hover": tab_h, "pressed": tab_a, "hover_pressed": tab_a, "disabled": tab, "focus": StyleBoxEmpty.new()}, INK_SOFT, fs - 2)
	t.set_type_variation("TabActive", "Button")
	_set_btn(t, "TabActive", {"normal": tab_a, "hover": tab_a, "pressed": tab_a, "hover_pressed": tab_a, "disabled": tab_a, "focus": StyleBoxEmpty.new()}, INK, fs - 2)

	# × w nagłówku okna (okrągły, papierowy)
	var cl_r := 22 if touch else 16
	var cl := box(PAPER, cl_r, 0, Color.TRANSPARENT, Vector4(0, 0, 0, 0))
	cl.border_width_bottom = 2
	cl.border_color = PAPER_DARK
	var cl_h := cl.duplicate() as StyleBoxFlat
	cl_h.bg_color = Color.WHITE
	var cl_p := cl.duplicate() as StyleBoxFlat
	cl_p.bg_color = PAPER_DARK
	t.set_type_variation("WinClose", "Button")
	_set_btn(t, "WinClose", {"normal": cl, "hover": cl_h, "pressed": cl_p, "hover_pressed": cl_p, "disabled": cl, "focus": StyleBoxEmpty.new()}, INK, 24 if touch else 22, "black")
	t.set_constant("icon_max_width", "WinClose", 0)
	t.set_meta("close_size", cl_r * 2)

	# „?” z wyjaśnieniem (okrągły znaczek przy nazwach)
	var hd_r := 15 if touch else 10
	var hd := box(Color("#fff6dc"), hd_r, 2, GOLD, Vector4(0, 0, 0, 0))
	var hd_h := hd.duplicate() as StyleBoxFlat
	hd_h.bg_color = Color.WHITE
	for sb: StyleBoxFlat in [hd, hd_h]:
		sb.content_margin_left = hd_r - 5
		sb.content_margin_right = hd_r - 5
	t.set_type_variation("HelpDot", "Button")
	_set_btn(t, "HelpDot", {"normal": hd, "hover": hd_h, "pressed": hd_h, "hover_pressed": hd_h, "disabled": hd, "focus": StyleBoxEmpty.new()}, WOOD_DARK, 17 if touch else 13, "black")

	# ---- panele ----
	var pc := func(name: String, sb: StyleBox) -> void:
		t.set_type_variation(name, "PanelContainer")
		t.set_stylebox("panel", name, sb)
	t.set_stylebox("panel", "PanelContainer", StyleBoxEmpty.new())
	var frame := _shadow(box(Color("#a46d45"), 18, 4, WOOD_DARK, Vector4(12, 8, 12, 12) if not dense else Vector4(6, 4, 6, 6)), 22, Vector2(0, 10), Color(0.2, 0.12, 0.06, 0.45))
	pc.call("WindowFrame", frame)
	var paper := box(PAPER, 10, 0, Color.TRANSPARENT, Vector4(14, 10, 14, 12) if not dense else Vector4(8, 6, 8, 6))
	paper.border_width_bottom = 3
	paper.border_color = Color(0.24, 0.12, 0.04, 0.25)
	pc.call("Paper", paper)
	var bar := _shadow(box(Color("#a87650"), 16, 3, WOOD_DARK, Vector4(8, 6, 8, 6)), 12, Vector2(0, 5))
	pc.call("HudBar", bar)
	var pill := box(PAPER, 10, 0, Color.TRANSPARENT, Vector4(9, 3, 10, 3) if not touch else Vector4(10, 6, 11, 6))
	pill.border_width_bottom = 2
	pill.border_color = PAPER_DARK
	pc.call("HudPill", pill)
	var pill_bump := pill.duplicate() as StyleBoxFlat
	pill_bump.bg_color = Color("#fff6cf")
	pc.call("HudPillBump", pill_bump)
	pc.call("SideCard", _shadow(box(Color(PAPER, 0.96), 12, 2, WOOD, Vector4(10, 6, 10, 8)), 10, Vector2(0, 4)))
	pc.call("Toast", _shadow(box(PAPER, 12, 3, WOOD, Vector4(16, 8, 16, 8)), 12, Vector2(0, 5)))
	pc.call("ToastError", _shadow(box(Color("#fff1ea"), 12, 3, RED, Vector4(16, 8, 16, 8)), 12, Vector2(0, 5)))
	pc.call("ToastGood", _shadow(box(Color("#f6fbef"), 12, 3, GREEN, Vector4(16, 8, 16, 8)), 12, Vector2(0, 5)))
	pc.call("ToastWarn", _shadow(box(Color("#fff8e6"), 12, 3, Color("#d99a3a"), Vector4(16, 8, 16, 8)), 12, Vector2(0, 5)))
	pc.call("TipPanel", _shadow(box(PAPER, 10, 2, WOOD, Vector4(11, 7, 11, 8)), 10, Vector2(0, 4)))
	pc.call("TutorialBubble", _shadow(box(Color("#fffaf0"), 16, 3, GREEN, Vector4(14, 10, 14, 10)), 12, Vector2(0, 5)))
	pc.call("Inset", box(Color("#fff8ea"), 10, 0, Color.TRANSPARENT, Vector4(10, 6, 10, 6)))
	var gossip := box(Color("#fff8e6"), 6, 0, Color.TRANSPARENT, Vector4(10, 6, 10, 6))
	gossip.border_width_left = 4
	gossip.border_color = GOLD
	pc.call("Gossip", gossip)
	pc.call("AttnBubble", _shadow(box(Color("#fff3dc"), 999, 2, RED, Vector4(8, 2, 8, 2)), 8, Vector2(0, 3)))
	pc.call("Chip", box(Color("#efe5d0"), 8, 0, Color.TRANSPARENT, Vector4(8, 3, 8, 3)))
	pc.call("ChipGood", box(Color("#e4f3d8"), 8, 0, Color.TRANSPARENT, Vector4(8, 3, 8, 3)))
	pc.call("ChipGold", box(Color("#fff6dc"), 10, 2, GOLD, Vector4(10, 4, 10, 4)))
	pc.call("BellPanel", _shadow(box(PAPER, 12, 2, WOOD, Vector4(10, 6, 10, 8)), 12, Vector2(0, 5)))
	pc.call("Menu", _shadow(box(PAPER, 10, 2, WOOD, Vector4(6, 6, 6, 6)), 10, Vector2(0, 4)))
	pc.call("BadgeGreen", box(GREEN, 9, 0, Color.TRANSPARENT, Vector4(8, 2, 8, 2)))
	pc.call("TableHead", box(Color("#efe0c2"), 6, 0, Color.TRANSPARENT, Vector4(6, 3, 6, 3)))
	pc.call("TableRow", box(Color(1, 1, 1, 0), 4, 0, Color.TRANSPARENT, Vector4(6, 2, 6, 2)))
	pc.call("TableRowAlt", box(Color("#f6ead2"), 4, 0, Color.TRANSPARENT, Vector4(6, 2, 6, 2)))
	pc.call("Sticky", box(PAPER, 0, 0, Color.TRANSPARENT, Vector4(6, 2, 6, 2)))
	t.set_stylebox("panel", "Panel", StyleBoxEmpty.new())

	# ---- paski postępu (.meter) ----
	var meter_bg := box(PAPER_DARK, 7, 0, Color.TRANSPARENT, Vector4(0, 0, 0, 0))
	meter_bg.border_width_top = 1
	meter_bg.border_color = Color(0.3, 0.2, 0.1, 0.12)
	var meter_fill := func(c: Color, light: Color) -> StyleBoxFlat:
		var s := box(c, 7, 0, Color.TRANSPARENT, Vector4(0, 0, 0, 0))
		s.border_width_top = 3
		s.border_color = light
		return s
	t.set_stylebox("background", "ProgressBar", meter_bg)
	t.set_stylebox("fill", "ProgressBar", meter_fill.call(Color("#ddb456"), Color("#f2d77a")))
	t.set_color("font_color", "ProgressBar", INK)
	t.set_font("font", "ProgressBar", font("extrabold"))
	t.set_font_size("font_size", "ProgressBar", 10)
	for mv in [["MeterLow", Color("#dc7a4e"), Color("#f0a070")], ["MeterGreen", GREEN, Color("#9ccc6c")], ["MeterBlue", BLUE, Color("#8fb6dc")]]:
		t.set_type_variation(mv[0], "ProgressBar")
		t.set_stylebox("fill", mv[0], meter_fill.call(mv[1], mv[2]))
		t.set_stylebox("background", mv[0], meter_bg)

	# ---- pola tekstowe i liczby ----
	var edit := box(Color.WHITE, 8, 2, PAPER_EDGE, Vector4(8, 4 if not touch else 9, 8, 4 if not touch else 9))
	var edit_f := edit.duplicate() as StyleBoxFlat
	edit_f.border_color = GOLD
	var edit_ro := edit.duplicate() as StyleBoxFlat
	edit_ro.bg_color = Color("#fbf6ec")
	t.set_stylebox("normal", "LineEdit", edit)
	t.set_stylebox("focus", "LineEdit", edit_f)
	t.set_stylebox("read_only", "LineEdit", edit_ro)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(INK_SOFT, 0.6))
	t.set_color("caret_color", "LineEdit", WOOD_DARK)
	t.set_color("selection_color", "LineEdit", Color(GOLD, 0.45))
	t.set_font("font", "LineEdit", font("extrabold"))
	t.set_font_size("font_size", "LineEdit", fs + (2 if touch else 0))
	t.set_stylebox("normal", "TextEdit", edit)
	t.set_stylebox("focus", "TextEdit", edit_f)
	t.set_stylebox("read_only", "TextEdit", edit_ro)
	t.set_color("font_color", "TextEdit", INK)
	t.set_color("font_readonly_color", "TextEdit", INK)
	t.set_font_size("font_size", "TextEdit", fs - 2)
	t.set_color("selection_color", "TextEdit", Color(GOLD, 0.45))
	t.set_type_variation("CodeInput", "LineEdit")
	t.set_font("font", "CodeInput", font("black"))
	t.set_font_size("font_size", "CodeInput", 24)
	t.set_color("font_color", "CodeInput", WOOD_DARK)
	t.set_stylebox("normal", "CodeInput", box(Color.WHITE, 12, 3, PAPER_EDGE, Vector4(14, 6, 14, 6)))
	t.set_stylebox("focus", "CodeInput", box(Color.WHITE, 12, 3, GOLD, Vector4(14, 6, 14, 6)))

	# ---- suwaki ----
	var slider := box(PAPER_DARK, 4, 0, Color.TRANSPARENT, Vector4(0, 3, 0, 3))
	var slider_fill := box(GOLD, 4, 0, Color.TRANSPARENT, Vector4(0, 3, 0, 3))
	t.set_stylebox("slider", "HSlider", slider)
	t.set_stylebox("grabber_area", "HSlider", slider_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)
	var knob := _circle_texture(22 if touch else 18, WOOD, PAPER)
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", _circle_texture(22 if touch else 18, WOOD_DARK, Color.WHITE))
	t.set_icon("grabber_disabled", "HSlider", knob)

	# ---- przewijanie ----
	var sb_bg := box(Color(0.47, 0.3, 0.18, 0.08), 6, 0, Color.TRANSPARENT, Vector4(3, 3, 3, 3))
	var grab := box(Color(WOOD_LIGHT, 0.85), 6, 0, Color.TRANSPARENT, Vector4(4 if not touch else 7, 4, 4 if not touch else 7, 4))
	var grab_h := box(WOOD, 6, 0, Color.TRANSPARENT, Vector4(4, 4, 4, 4))
	for sbt in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sbt, sb_bg)
		t.set_stylebox("scroll_focus", sbt, sb_bg)
		t.set_stylebox("grabber", sbt, grab)
		t.set_stylebox("grabber_highlight", sbt, grab_h)
		t.set_stylebox("grabber_pressed", sbt, grab_h)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())

	# ---- podpowiedzi Godota (tooltip_text) i menu ----
	t.set_stylebox("panel", "TooltipPanel", _shadow(box(PAPER, 10, 2, WOOD, Vector4(10, 6, 10, 7)), 8, Vector2(0, 3)))
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_font("font", "TooltipLabel", font("bold"))
	t.set_font_size("font_size", "TooltipLabel", 13)
	t.set_stylebox("panel", "PopupMenu", _shadow(box(PAPER, 10, 2, WOOD, Vector4(4, 4, 4, 4)), 8, Vector2(0, 3)))
	t.set_stylebox("hover", "PopupMenu", box(PAPER_DARK, 6))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_font("font", "PopupMenu", font("bold"))
	t.set_font_size("font_size", "PopupMenu", fs)
	t.set_stylebox("panel", "PopupPanel", _shadow(box(PAPER, 10, 2, WOOD, Vector4(6, 6, 6, 6)), 8, Vector2(0, 3)))
	# lista rozwijana (OptionButton) wygląda jak zwykły przycisk
	var ob := _btn_styles(PAPER_DARK, PAPER_EDGE, Vector2(pad_x, pad_y), 10, 3)
	_set_btn(t, "OptionButton", ob, INK, fs - 1, "bold")
	t.set_constant("arrow_margin", "OptionButton", 6)
	# pola wyboru
	for cb in ["CheckBox", "CheckButton"]:
		t.set_color("font_color", cb, INK)
		t.set_color("font_hover_color", cb, INK)
		t.set_color("font_pressed_color", cb, INK)
		t.set_color("font_hover_pressed_color", cb, INK)
		t.set_color("font_focus_color", cb, INK)
		t.set_font("font", cb, font("bold"))
		t.set_font_size("font_size", cb, fs - 1)
		for k in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			t.set_stylebox(k, cb, box(Color(1, 1, 1, 0) if k != "hover" else Color(WOOD, 0.08), 6, 0, Color.TRANSPARENT, Vector4(2, 2 if not touch else 8, 6, 2 if not touch else 8)))
	t.set_icon("checked", "CheckBox", _check_texture(true, touch))
	t.set_icon("unchecked", "CheckBox", _check_texture(false, touch))
	t.set_icon("checked_disabled", "CheckBox", _check_texture(true, touch))
	t.set_icon("unchecked_disabled", "CheckBox", _check_texture(false, touch))
	t.set_icon("checked", "CheckButton", _switch_texture(true, touch))
	t.set_icon("unchecked", "CheckButton", _switch_texture(false, touch))
	t.set_icon("checked_disabled", "CheckButton", _switch_texture(true, touch))
	t.set_icon("unchecked_disabled", "CheckButton", _switch_texture(false, touch))

	# ---- odstępy kontenerów ----
	t.set_constant("separation", "VBoxContainer", 4 if dense else 6)
	t.set_constant("separation", "HBoxContainer", 6 if dense else 8)
	t.set_constant("h_separation", "HFlowContainer", 6)
	t.set_constant("v_separation", "HFlowContainer", 6)
	t.set_constant("h_separation", "GridContainer", 8)
	t.set_constant("v_separation", "GridContainer", 6 if dense else 8)
	t.set_constant("separation", "HSeparator", 6)
	var sep := StyleBoxLine.new()
	sep.color = Color("#e4d2ae")
	sep.thickness = 2
	t.set_stylebox("separator", "HSeparator", sep)
	return t


## Kółko (uchwyt suwaka) rysowane w kodzie.
static func _circle_texture(d: int, ring: Color, fill: Color) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d / 2.0
	for y in d:
		for x in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - dist, 0.0, 1.0)
			var c := ring if dist > r - 3.0 else fill
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)


## Pole wyboru: zaokrąglony kwadrat, zielony z ptaszkiem.
static func _check_texture(on: bool, touch: bool) -> ImageTexture:
	var d := 24 if touch else 18
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var rad := 5.0
	for y in d:
		for x in d:
			var px := Vector2(x + 0.5, y + 0.5)
			var q := (px - Vector2(d / 2.0, d / 2.0)).abs() - Vector2(d / 2.0 - rad, d / 2.0 - rad)
			var dist := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() - rad
			var a := clampf(-dist + 0.5, 0.0, 1.0)
			if a <= 0.0:
				continue
			var c := (GREEN if on else Color.WHITE)
			if dist > -2.0:
				c = GREEN_DARK if on else PAPER_EDGE
			img.set_pixel(x, y, Color(c, a))
	if on:
		# ptaszek
		var pts := [Vector2(0.25, 0.52), Vector2(0.43, 0.7), Vector2(0.76, 0.32)]
		for i in 2:
			var a0: Vector2 = pts[i] * d
			var b0: Vector2 = pts[i + 1] * d
			for s in 40:
				var p := a0.lerp(b0, s / 39.0)
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						var xx := int(p.x) + ox
						var yy := int(p.y) + oy
						if xx >= 0 and yy >= 0 and xx < d and yy < d:
							img.set_pixel(xx, yy, Color.WHITE)
	return ImageTexture.create_from_image(img)


## Przełącznik (CheckButton): pigułka z kółkiem.
static func _switch_texture(on: bool, touch: bool) -> ImageTexture:
	var h := 24 if touch else 18
	var w := h * 2 - 4
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var r := h / 2.0
	var knob_x := (w - r) if on else r
	for y in h:
		for x in w:
			var px := Vector2(x + 0.5, y + 0.5)
			var cx := clampf(px.x, r, w - r)
			var dist := px.distance_to(Vector2(cx, r))
			var a := clampf(r - dist, 0.0, 1.0)
			if a <= 0.0:
				continue
			var c := GREEN if on else PAPER_EDGE
			var kd := px.distance_to(Vector2(knob_x, r))
			if kd < r - 2.5:
				c = Color.WHITE
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)
