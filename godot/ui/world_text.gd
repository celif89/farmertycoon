extends RefCounted
## Teksty o wsi i scenariuszach używane w kilku oknach (newgame.js: describeLines, worldLines, daysText, starsNode, randomCode, copyText).
## Użycie: const WorldText := preload("res://ui/world_text.gd")

const WebBridge := preload("res://game/web_bridge.gd")


## Losowy kod wsi (losowość interfejsu – symulacja dostaje gotowy kod).
static func random_code(data: Dictionary) -> String:
	return str(Worldgen.code_from_number(data, float(randi() % 2147483647)))


## „40 dni (1 rok)”, „10 dni (1 pora roku)”.
static func days_text(data: Dictionary, days: float) -> String:
	var per_season := float(data.balance.time.daysPerSeason)
	var per_year := per_season * float(data.balance.time.seasons.size())
	if days >= per_year and fmod(days, per_year) == 0.0:
		var y := days / per_year
		return "%s dni (%s %s)" % [J.str(days), J.str(y), "rok" if y == 1.0 else "lata"]
	if fmod(days, per_season) == 0.0:
		var s := days / per_season
		return "%s dni (%s %s)" % [J.str(days), J.str(s), "pora roku" if s == 1.0 else "pory roku"]
	return "%s dni" % J.str(days)


## Kłosy 1–3 jako BBCode (zdobyte pełne, brakujące wyblakłe).
static func stars_bb(n: float, max_n: int = 3) -> String:
	var s := ""
	for i in max_n:
		s += "🌾" if float(i) < n else "[color=#00000030]🌾[/color]"
	return s


## Kłosy jako węzeł (HBox z napisami; brakujące półprzezroczyste).
static func stars_node(n: float, max_n: int = 3, font_size: int = 16) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	h.tooltip_text = "%s z %d kłosów" % [J.str(n), max_n]
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	for i in max_n:
		var l := Label.new()
		l.text = "🌾"
		l.add_theme_font_size_override("font_size", font_size)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if float(i) >= n:
			l.modulate = Color(1, 1, 1, 0.25)
		h.add_child(l)
	return h


## Opis wsi z kodu (gleba, teren, położenie, cechy działki, okolica, sąsiad, wróżby na rok): [[ikona, nazwa, tekst]].
static func world_lines(data: Dictionary, code: String, start: String) -> Array:
	var world: Variant = Worldgen.generate_world(data, code, {"start": start})
	return describe_lines(data, world)


## Linie opisu gotowego świata (też dla bieżącej gry – menu, statystyki).
static func describe_lines(data: Dictionary, world: Variant) -> Array:
	var d: Dictionary = Worldgen.describe_world(data, world)
	# charakteru roku nie zdradzamy wprost – tylko pierwsza plotka (jak we wsi)
	var year_hint: Variant = null
	var y: Variant = data.worldgen.years.get(world.get("year")) if world is Dictionary else null
	if y is Dictionary and y.get("gossip") is Array and y.gossip.size() > 0:
		year_hint = y.gossip[0]
	var feats: Array = d.get("features", [])
	var sur: Array = d.get("surroundings", [])
	return [
		["🌱", "Gleba", "%s – %s" % [d.soil, d.soilDesc]],
		["⛰️", "Działka", "%s, %s" % [d.terrain, d.location]],
		["✨", "Cechy działki", ", ".join(feats) if feats.size() > 0 else "nic szczególnego – czysta karta"],
		["🌳", "Okolica", ", ".join(sur) if sur.size() > 0 else "pola i łąki"],
		["🏠", "Najbliższy sąsiad", d.neighbour if str(d.get("neighbour", "")) != "" else "—"],
		["🌦️", "Wróżby na rok", "„%s”" % year_hint if year_hint != null else "Ludzie nie wróżą nic szczególnego."],
	]


## Linie opisu jako węzły (do kontenera).
static func fill_lines(parent: Control, lines: Array) -> void:
	for l in lines:
		var r := UIKit.rich("%s [b]%s:[/b] %s" % [l[0], l[1], UITexts.bb(l[2])])
		r.add_theme_font_size_override("normal_font_size", 13)
		r.add_theme_font_size_override("bold_font_size", 13)
		parent.add_child(r)


## Kopiowanie do schowka. false – na tym urządzeniu się nie da.
static func copy_text(text: String) -> bool:
	if WebBridge.active():
		WebBridge.copy(text)
		return true
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		return false
	DisplayServer.clipboard_set(text)
	return true
