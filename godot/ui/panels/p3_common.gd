extends UIPanel
## Wspólne klocki okien etapu 5 (część P3: króliki, pasieka, sad, stoisko, cechy działki, działka, scenariusze).
## Odpowiednik branchText.js (bar, rarityTag, honeyChip), barn.js (careRow, upgradeRow), apiary.js (hiveLabel)
## i scenario.js (speech, goalRow, starCriteria, dayLabel, modsText).
## To NIE jest okno – same funkcje statyczne. „extends UIPanel” tylko po to, żeby rejestr okien (test: każdy plik
## w ui/panels to UIPanel) go przyjął. Użycie: const P3 := preload("res://ui/panels/p3_common.gd")

const Why := preload("res://ui/why.gd")

const AUTOMATION_SECTION := "res://ui/panels/automation_section.gd"
const BUILD_MODE := "res://ui/panels/p2_build_mode.gd"

const PARAM_NAMES := {"marketPrice": "ceny na targu", "standTraffic": "kupcy przy stoisku", "rabbitPrice": "ceny królików", "shopPrice": "ceny w sklepie", "homemadePrice": "ceny wyrobów w okolicy"}

const LOSE_REASONS := {
	"missedInstallment": "Rata nie wpłynęła na czas – bank nie czekał.",
	"timeUp": "Czas minął, a nie wszystkie cele zostały osiągnięte.",
	"bankrupt": "Gospodarstwo zbankrutowało.",
	"animalLost": "Zginęło zwierzę – a miało przetrwać wszystko.",
	"negativeCash": "Na koniec zostały długi (gotówka poniżej zera).",
	"debug": "Przegrana z panelu testowego.",
}

const FOCUS := Color("#6aa84e")
const EDGE := Color("#e6d3ae")


func title() -> String:
	return "🧩 Klocki okien"


# ---------- porządki ----------

## Czyści kontener bez wyjmowania dzieci z drzewa od razu (bezpieczne w trakcie naciskania przycisku, który
## właśnie znika): dzieci są chowane i zwalniane na końcu klatki. Kontenery pomijają ukryte dzieci w układzie.
static func wipe(node: Node) -> void:
	for c in node.get_children():
		if c is CanvasItem:
			(c as CanvasItem).visible = false
		c.queue_free()


## Podpis do porównania („czy coś się zmieniło”) – jak JSON.stringify w JS.
static func sig(v: Variant) -> String:
	return var_to_str(v)


# ---------- ramki ----------

## Karta (hive-card, upgrade-row): zaokrąglona ramka na papierze. tone: "" | "focus" | "sick" | "locked" | "good" | "gold".
static func card(parent: Control, tone: String = "") -> PanelContainer:
	var bg := Color("#fffaf0")
	var edge := EDGE
	var w := 2
	match tone:
		"focus":
			bg = Color("#f4fbec")
			edge = FOCUS
			w = 3
		"sick":
			bg = Color("#fff1ea")
			edge = Color("#e0a08a")
		"locked":
			bg = Color("#f5efe2")
		"good":
			bg = Color("#f1f9e9")
			edge = Color("#b9d9a0")
		"gold":
			bg = Color("#fff6dc")
			edge = Color("#e8b84a")
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(bg, 12, w, edge, Vector4(10, 8, 10, 8)))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if tone == "locked":
		p.modulate = Color(1, 1, 1, 0.78)
	if parent != null:
		parent.add_child(p)
	return p


## Wiersz „upgrade-row”: z lewej tekst (VBox), z prawej przyciski (VBox). Zwraca [tekst, przyciski, karta].
static func upgrade_row(parent: Control, tone: String = "") -> Array:
	var c := card(parent, tone)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	c.add_child(h)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 2)
	h.add_child(text)
	var right := VBoxContainer.new()
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_theme_constant_override("separation", 4)
	h.add_child(right)
	return [text, right, c]


## Kontener na listę kart z odstępem.
static func stack(parent: Control, gap: int = 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", gap)
	if parent != null:
		parent.add_child(v)
	return v


## Plakietka w kolorze (rzadkość, „jesteś tu”…).
static func tag(text: String, bg: Color, fg: Color = Color("#fffdf6")) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(bg, 8, 0, Color.TRANSPARENT, Vector4(7, 1, 7, 2)))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := UIKit.label(text, "Bold")
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", fg)
	p.add_child(l)
	return p


## Plakietka rzadkości (zwykła – bez plakietki). null, gdy nie ma czego pokazać.
static func rarity_tag(data: Dictionary, rarity_id: Variant) -> Control:
	for r in data.breeds.rarities:
		if r.id == rarity_id and float(r.rank) > 0.0:
			var fg := Color("#4a3426") if r.id == "legendary" else Color("#fffdf6")
			return tag(r.name, Color(r.color), fg)
	return null


## Kolorowy „słoik” z rodzajem miodu (kropka w kolorze miodu + nazwa).
static func honey_chip(data: Dictionary, type: String, text: String = "") -> PanelContainer:
	var t: Dictionary = data.bees.honeyTypes.get(type, {})
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color("#fff3d6"), 10, 1, Color("#ecd39a"), Vector4(6, 2, 8, 2)))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.tooltip_text = str(t.get("desc", ""))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	p.add_child(h)
	h.add_child(dot(Color(t.get("color", "#e8a830")), 11.0))
	var l := UIKit.label("%s%s" % [t.get("name", type), (" " + text) if text != "" else ""], "Small")
	h.add_child(l)
	return p


## Kółko w kolorze (rasa królika, miód).
static func dot(color: Color, d: float = 14.0) -> Control:
	var p := Panel.new()
	var s := UITheme.box(color, int(d), 1, color.darkened(0.25), Vector4.ZERO)
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size = Vector2(d, d)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Odmiana paska z klasy CSS (low/water/clean/bad).
static func meter_variant(cls: String) -> String:
	match cls:
		"low", "bad":
			return "MeterLow"
		"water":
			return "MeterBlue"
		"clean":
			return "MeterGreen"
	return ""


## Pasek z podpisem (bar() z branchText.js).
static func bar(parent: Control, text: String, value: float, cls: String = "", label_w: float = 110.0) -> ProgressBar:
	var r := UIKit.row(parent, 8)
	if text != "":
		var l := UIKit.label(text, "Small")
		l.custom_minimum_size.x = label_w
		r.add_child(l)
	var p := UIKit.meter(value, meter_variant(cls), 12.0)
	r.add_child(p)
	return p


## Wiersz opieki (careRow z barn.js): ikona, tekst nad paskiem, przycisk po prawej.
static func care_row(parent: Control, icon: String, text: String, value: float, cls: String, btn: Control = null) -> void:
	var c := card(parent)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	c.add_child(h)
	var ic := UIKit.label(icon)
	ic.add_theme_font_size_override("font_size", 22)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 3)
	h.add_child(mid)
	mid.add_child(UIKit.para(text))
	mid.add_child(UIKit.meter(value, meter_variant(cls), 12.0))
	if btn != null:
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(btn)


## Rozbudowa budynku (upgradeRow z barn.js).
static func building_upgrade(parent: Control, data: Dictionary, farm: Dictionary, b: Dictionary) -> void:
	var def: Dictionary = data.buildings[b.type]
	var cur: Variant = Livestock.building_def(data, b)
	var lv := int(b.level)
	var next: Variant = def.levels[lv] if lv < def.levels.size() else null
	var price := Economy.build_price(data, farm, float(next.cost)) if next != null else 0.0
	var ok: bool = next != null and Progression.is_unlocked(data, farm, next.get("unlock"))
	var parts := upgrade_row(parent, "" if ok or next == null else "locked")
	var text: VBoxContainer = parts[0]
	text.add_child(UIKit.label("%s (poziom %d)" % [cur.name if cur != null else def.name, lv], "Bold"))
	if next != null:
		var species: Variant = def.get("species")
		text.add_child(UIKit.para("Następny poziom: %s%s." % [J.str(next.capacity), " miejsc" if species != null else " jednostek miejsca"], "Note"))
		if not ok:
			text.add_child(UIKit.lock_for(data, next.get("unlock")))
	var bid: String = b.id
	var up := UIKit.action("Rozbuduj: %s (%s)" % [next.name, UITexts.zl(price)] if next != null else "Najwyższy poziom",
		{"type": "upgradeBuilding", "buildingId": bid}, "primary small")
	UIKit.gate(up, ["To już najwyższy poziom."] if next == null else [Why.unlock(data, farm, next.get("unlock")), Why.cash(farm, price)])
	(parts[1] as Control).add_child(up)


## Wybór z listy (select). items = [[id, tekst]]. on_pick(id).
static func select(items: Array, current: String, on_pick: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.fit_to_longest_item = false
	var i := 0
	for it in items:
		o.add_item(str(it[1]), i)
		o.set_item_metadata(i, it[0])
		if it[0] == current:
			o.select(i)
		i += 1
	o.item_selected.connect(func(idx: int) -> void: on_pick.call(str(o.get_item_metadata(idx))))
	return o


## Przycisk „👀” – zamyka okno i pokazuje obiekt na mapie.
static func look_button(ui: Node, id: Variant, dist: float, text: String = "👀", tip: String = "Pokaż na mapie") -> Button:
	return UIKit.button(text, func() -> void: focus(ui, id, dist), "small", tip)


static func focus(ui: Node, id: Variant, dist: float) -> void:
	ui.windows.close()
	var v: Variant = ui.get("view")
	if v != null and (v as Node).has_method("focus_on"):
		v.call("focus_on", id, dist)


## Postaw budynek (game.placeBuilding w JS): tryb budowy z podglądem (p2_build_mode.gd), a gdy go nie ma – okno budowy.
static func place_building(ui: Node, kind: String) -> void:
	if ResourceLoader.exists(BUILD_MODE):
		var bm: Variant = load(BUILD_MODE)
		if bm != null and (bm as Script).can_instantiate():
			bm.call("place_building", ui, kind)
			return
	ui.open_panel("build", {"kind": kind})


## Sekcja automatyki (deviceSection) – jeśli już jest w projekcie (pisze ją inny etap). Zwraca węzeł albo null.
static func device_section(panel: UIPanel, parent: Control, place_id: String) -> Variant:
	if not ResourceLoader.exists(AUTOMATION_SECTION):
		return null
	var s: Variant = load(AUTOMATION_SECTION)
	if s == null or not (s as Script).can_instantiate():
		return null
	return s.call("build", panel, parent, place_id)


# ---------- pasieka ----------

## Nazwa ula: „Ul 2” albo „Pawilon, miejsce 3”.
static func hive_label(data: Dictionary, farm: Dictionary, h: Dictionary) -> String:
	var b: Variant = Livestock.find_building(farm, h.get("buildingId"))
	if b == null:
		return "Ul"
	var def: Dictionary = data.buildings.get(b.type, {})
	if float(def.get("colonies", 1.0)) > 1.0:
		var same: Array = farm.buildings.filter(func(x: Dictionary) -> bool: return x.type == b.type)
		var n := same.find(b) + 1
		return "%s%s, miejsce %s" % [def.name, (" %d" % n) if n > 1 else "", J.str(float(h.slot) + 1.0)]
	var singles: Array = farm.buildings.filter(func(x: Dictionary) -> bool: return float(data.buildings.get(x.type, {}).get("colonies", 0.0)) == 1.0)
	return "Ul %d" % (singles.find(b) + 1)


# ---------- scenariusze ----------

## „jesień, dzień 5 (za 3 dni)” dla dnia gry.
static func day_label(data: Dictionary, state: Dictionary, day: float) -> String:
	var cal := GameTime.calendar_of((day - 1.0) * float(data.balance.time.minutesPerDay), data)
	var left := day - GameTime.day_of(state.time.minute, data)
	var when := "dziś" if left <= 0.0 else ("jutro" if left == 1.0 else "za %s dni" % J.str(left))
	var year := (" roku %s" % J.str(cal.year)) if float(cal.year) != float(GameTime.calendar_of(state.time.minute, data).year) else ""
	return "%s%s, dzień %s (%s)" % [str(cal.season.name).to_lower(), year, J.str(cal.dayInSeason), when]


static func mods_text(mods: Array) -> String:
	var out: Array = []
	for m in mods:
		var name: String = PARAM_NAMES.get(m.param, str(m.param))
		var v := float(m.value)
		if m.op == "mul":
			out.append("%s %s%s%%" % [name, "−" if v < 1.0 else "+", J.str(J.round(absf(1.0 - v) * 100.0))])
		else:
			out.append("%s %s%s" % [name, "+" if v > 0.0 else "", J.str(v)])
	return ", ".join(out)


## Jedna linijka dialogu: awatar (emoji w kółku), dymek z imieniem i tekstem.
static func speech(line: Dictionary) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var av := PanelContainer.new()
	av.add_theme_stylebox_override("panel", UITheme._shadow(UITheme.box(Color("#fff3d0"), 26, 2, Color("#e2c48a"), Vector4(4, 2, 4, 2)), 4, Vector2(0, 2)))
	av.custom_minimum_size = Vector2(48, 48)
	av.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	av.tooltip_text = str(line.get("who", ""))
	var ic := UIKit.label(str(line.get("icon", "🙂")))
	ic.add_theme_font_size_override("font_size", 26)
	ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	av.add_child(ic)
	h.add_child(av)
	var bub := PanelContainer.new()
	bub.add_theme_stylebox_override("panel", UITheme._shadow(UITheme.box(Color("#fffdf6"), 14, 2, Color("#ead7b0"), Vector4(12, 8, 12, 9)), 6, Vector2(0, 3), Color(0.24, 0.14, 0.08, 0.18)))
	bub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	bub.add_child(v)
	var who := UIKit.label(str(line.get("who", "")), "Bold")
	who.add_theme_color_override("font_color", UITheme.WOOD_DARK)
	v.add_child(who)
	var t := UIKit.para(str(line.get("text", "")))
	t.add_theme_font_size_override("font_size", 14)
	v.add_child(t)
	h.add_child(bub)
	return h


## Pasek postępu z podpisem po lewej i wartością po prawej (scen-goal).
static func progress_row(parent: Control, left: String, right: String, value: float, done: bool) -> void:
	var c := card(parent, "good" if done else "")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	c.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var l := UIKit.para(left)
	h.add_child(l)
	var r := UIKit.label(right, "Bold")
	if done:
		r.add_theme_color_override("font_color", UITheme.GREEN_DARK)
	h.add_child(r)
	v.add_child(UIKit.meter(value, "MeterGreen" if done else "", 12.0))


## Cel scenariusza z paskiem.
static func goal_row(parent: Control, g: Dictionary) -> void:
	var done := float(g.value) >= float(g.target)
	var right := ("%s/%s" % [J.str(g.value), J.str(g.target)]) if float(g.target) > 1.0 else ("gotowe" if done else "…")
	progress_row(parent, "%s %s" % ["✅" if done else "🎯", g.title], right, float(g.value) / maxf(0.0001, float(g.target)), done)


## Kryteria kłosów: 1 za wygraną + po jednym za każdy dodatkowy warunek. done = null (jeszcze nie wiadomo) albo [bool].
static func star_criteria(parent: Control, def: Dictionary, done: Variant = null) -> void:
	var box := stack(parent, 3)
	var add := func(text: String, state: int) -> void:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var ic := UIKit.label("🌾")
		ic.add_theme_font_size_override("font_size", 16)
		if state == 2:
			ic.modulate = Color(1, 1, 1, 0.3)
		h.add_child(ic)
		var l := UIKit.para(text, "NoteGood" if state == 1 else ("Note" if state == 2 else ""))
		h.add_child(l)
		box.add_child(h)
	var won: bool = done != null
	add.call("Wygrana – wszystkie cele%s" % (" ✔" if won else ""), 1 if won else 0)
	var stars: Array = def.get("stars", [])
	for i in stars.size():
		var ok: bool = won and i < (done as Array).size() and J.truthy(done[i])
		add.call("%s%s" % [stars[i].title, (" ✔" if ok else " ✖") if won else ""], (1 if ok else 2) if won else 0)
