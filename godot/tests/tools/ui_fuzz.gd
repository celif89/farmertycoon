extends SceneTree
## Próba okien: otwiera każde okno na rozbudowanym gospodarstwie, przeciąga jego krawędź (szerzej, węziej, niżej, wyżej)
## i co klatkę sprawdza: czy gra się nie zacina, czy okno nie wystaje poza swoją ramkę i czy napisy się mieszczą.
##   godot --headless --path godot --script res://tests/tools/ui_fuzz.gd -- [only=coop,stats] [size=1280x800] [slow=150] [dense=1] [touch=1]
## Z parametrem perf=1 tylko mierzy: otwarcie (kod / najdłuższa klatka / ile węzłów), ponowne otwarcie i odświeżenie po godzinie gry.
## Z parametrem same=1: po zmianach w grze (pieniądze, zapasy, godziny, dni) odświeżone okno musi wyglądać tak samo jak otwarte od nowa.
## Kod wyjścia 1 = znalezione problemy.

const ARGS := {
	"levelup": {"e": {"type": "levelUp", "level": 3.0, "devPoints": 1.0, "unlocks": [{"name": "Targ w środy i soboty"}, {"name": "Kogut i wylęg"}]}},
	"event": {"e": {"type": "eventHappened", "defId": "fox", "eventId": "x1", "title": "Lis w kurniku!", "icon": "🦊", "text": "W nocy lis podkopał się pod płotem i porwał kurę. Trzeba wzmocnić ogrodzenie."}},
	"message": {"title": "🎉 Cel osiągnięty!", "text": "Masz 6 kur! Odblokowano targ – w środy i soboty sprzedasz jajka drożej.", "button": "Hura!"},
	"league_review": {"e": {"type": "leagueReview", "place": 2.0, "prize": {"cash": 150.0, "rep": 2.0}, "rows": [{"id": "a", "name": "Pan Leopold", "icon": "🎩", "me": false, "total": 68.4, "place": 1.0}, {"id": "farm1", "name": "Ty", "icon": "🏡", "me": true, "total": 61.0, "place": 2.0}, {"id": "b", "name": "Farma Uśmiech", "icon": "🙂", "me": false, "total": 59.2, "place": 3.0}, {"id": "c", "name": "Jadwiga", "icon": "👵", "me": false, "total": 58.0, "place": 4.0}]}},
	"glory_won": {"road": "friends", "all": false},
	"confirm": {"title": "🍲 Na rosół?", "text": "Halinka jest jeszcze młoda i dobrze się niesie. Na pewno sprzedać ją za grosze na rosół?"},
}
const SKIP := ["automation_section", "p1_kit", "p1_trade", "p2_bed_tile", "p2_build_mode", "p2_common", "p3_common", "p4_widgets", "scenario", "scenario_intro", "scenario_end"]

var problems := 0
var slow_ms := 150.0
var worst := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	slow_ms = float(a.get("slow", "150"))
	var wh := str(a.get("size", "1280x800")).split("x")
	root.get_window().size = Vector2i(int(wh[0]), int(wh[1]))
	var g: Node = root.get_node("Game")
	g.new_game({"start": "kurnik", "seed": 7.0})
	g.set_speed(0.0)
	DebugTools.all_branches(g) # najpierw gałęzie: po rozbudowie gospodarstwa nie ma już miejsca na klatki
	DebugTools.big_farm(g)
	# etap 6.2: w Młynarach propozycja umowy, w Malowankach umowa w toku
	var R: Dictionary = g.sim.player().region
	R.offers["mlynary"] = {"item": "egg", "qty": 20.0, "times": 3.0, "every": 5.0, "price": 1.1, "until": 999.0, "story": false}
	R.contracts["malowanki"] = {"item": "egg", "qty": 30.0, "times": 3.0, "every": 5.0, "price": 1.1, "bonus": 11.9, "start": 1.0, "k": 1.0, "delivered": 38.0, "due": 999.0, "late": false}
	# etap 6.3: kredyt w toku i wpłata na wspólny cel
	var bank: Dictionary = g.sim.player().bank
	bank.account = true
	bank.loan = {"amount": 300.0, "left": 262.5, "part": 37.5, "rate": 0.03, "n": 8.0, "k": 1.0, "ok": 1.0, "due": 999.0, "late": false}
	bank.bill = {"title": "Wspólna spiżarnia", "total": 600.0, "paid": 150.0}
	# etap 7.1: warsztaty – jeden pracuje, jeden gotowy
	DebugTools.workshops(g)
	g.dispatch({"type": "startBatch", "buildingId": _workshop(g, "kitchen"), "recipe": "mayo", "n": 2.0, "repeat": true})
	g.dispatch({"type": "startBatch", "buildingId": _workshop(g, "bakery"), "recipe": "pasta", "n": 2.0})
	DebugTools.skip_time(g, 4 * 60)
	# etap 7.2: AGROMAX z promocją i autobusem
	DebugTools.agromax(g)
	# etap 7.3: plebiscyt, zarządca, drogi
	DebugTools.potega(g)
	for kind in ["hutch", "cowshed", "pigsty", "hive", "kitchen", "bakery"]:
		if not g.sim.player().buildings.any(func(b: Dictionary) -> bool: return b.type == kind):
			print("UWAGA: brak budynku „%s” – jego okno nie będzie sprawdzone" % kind)
	var ui: Node = load("res://ui/ui_root.gd").new()
	root.add_child(ui)
	await process_frame
	ui.density = "compact" if a.has("dense") else "normal"
	ui.touch = a.has("touch")
	ui.call("_rebuild_theme")
	var names: Array = []
	if a.has("only"):
		names = Array(str(a.only).split(","))
	else:
		for f in DirAccess.get_files_at("res://ui/panels"):
			if f.ends_with(".gd") and not SKIP.has(f.get_basename()):
				names.append(f.get_basename())
	if a.has("perf"):
		for n in names:
			await _perf(ui, n, _args(n))
		quit()
		return
	if a.has("same"):
		load("res://ui/kit.gd").set("instant", true)
		for n in names:
			await _same(ui, n)
		print("PROBLEMY: %d" % problems)
		quit(1 if problems > 0 else 0)
		return
	for n in names:
		await _panel(ui, n, _args(n))
	print("NAJDŁUŻSZA KLATKA %.0f ms; PROBLEMY: %d" % [worst, problems])
	quit(1 if problems > 0 else 0)


func _workshop(g: Node, kind: String) -> Variant:
	for b in g.sim.player().buildings:
		if b.type == kind:
			return b.id
	print("BRAK WARSZTATU ", kind)
	problems += 1
	return null


func _args(n: String) -> Dictionary:
	if ARGS.has(n):
		return ARGS[n]
	var p: Dictionary = root.get_node("Game").sim.player()
	var first := func(list: String) -> Variant: return p[list][0].id if p.get(list, []).size() > 0 else null
	match n:
		"coop": return {"id": first.call("coops")}
		"hen": return {"id": first.call("animals")}
		"beast":
			for x in p.livestock:
				if x.species == "cow":
					return {"id": x.id}
		"building":
			for b in p.buildings: # obora; klatki mają własne okno (rabbits)
				if b.type == "cowshed":
					return {"id": b.id}
		"plot": return {"id": "p_n1"}
		"feature": return {"id": first.call("features")} if p.get("features", []).size() > 0 else {}
		"rabbits":
			for b in p.buildings:
				if b.type == "hutch":
					return {"id": b.id}
	return {}


## Pomiar (perf=1): czasy w ms.
func _perf(ui: Node, n: String, args: Dictionary) -> void:
	var g: Node = root.get_node("Game")
	var line := "%-14s" % n
	for k in 2:
		var t := Time.get_ticks_usec()
		if ui.open_panel(n, args) == null:
			return
		var code := (Time.get_ticks_usec() - t) / 1000.0
		line += "  otwarcie %d: kod %4.0f, klatka %4.0f" % [k + 1, code, await _longest(8)]
		if k == 0:
			if ui.windows.current.is_empty():
				return
			line += ", węzły %4d" % (ui.windows.current.frame as Node).find_children("*", "", true, false).size()
			ui.windows.close(true)
			await _longest(3)
	# gra idzie dalej: godzina i trochę grosza – okno samo się odświeża
	for i in 60:
		g.sim.step()
	g.sim.player().cash = float(g.sim.player().cash) + 1.0
	var t2 := Time.get_ticks_usec()
	ui.windows.refresh(true)
	line += "  odświeżenie: kod %4.0f, klatka %4.0f" % [(Time.get_ticks_usec() - t2) / 1000.0, await _longest(3)]
	# co minutę gry (przy ×1 to ok. 6 razy na sekundę) nic się nie powinno przebudowywać
	var per_min := 0.0
	for i in 5:
		g.sim.step()
		t2 = Time.get_ticks_usec()
		ui.windows.refresh(true)
		per_min += (Time.get_ticks_usec() - t2) / 5000.0
	line += "  co minutę: %5.1f" % per_min
	ui.windows.close(true)
	await _longest(3)
	print(line)


## Okna budują od nowa tylko to, co się zmieniło – sprawdza, czy nigdzie nie zostaje stara treść.
func _same(ui: Node, n: String) -> void:
	if n in ["glory_won", "newgame"]:
		return # ogłoszenie z chwili zwycięstwa się nie zmienia, a nowa gra losuje za każdym razem inny kod wsi
	var g: Node = root.get_node("Game")
	if ui.open_panel(n, _args(n)) == null:
		return
	await _longest(3)
	var changes := {
		"bez pieniędzy": func() -> void: g.sim.player().cash = 0.0,
		"dużo pieniędzy": func() -> void: g.sim.player().cash = 99999.0,
		"zapasy": func() -> void:
			for k in ["egg", "feed", "barley", "hay", "milk", "honey_meadow", "apple", "manure", "syrup"]:
				g.sim.player().inventory[k] = float(g.sim.player().inventory.get(k, 0.0)) + 25.0,
		"godzina": func() -> void: _steps(g, 60),
		"wieczór": func() -> void: _steps(g, 9 * 60),
		"dwa dni": func() -> void: _steps(g, 2 * 1440),
	}
	for what in changes:
		if ui.windows.current.is_empty() or ui.windows.current.panel.panel_name != n:
			return # okno jednorazowe albo zastąpione komunikatem
		changes[what].call()
		_steps(g, 30) # statystyki celowo odświeżają się co pół godziny gry
		ui.windows.refresh(true)
		await _longest(2)
		if ui.windows.current.is_empty():
			return
		var kept := _look(ui.windows.current.panel.body)
		if n == "workshop":
			ui.windows.current.panel.args["id"] = ui.windows.current.panel.bid
			ui.windows.current.panel.rebuild() # otwarte od nowa wybrałoby warsztat, w którym coś jest gotowe
		else:
			ui.windows.close(true)
			ui.open_panel(n, _args(n))
		await _longest(2)
		if ui.windows.current.is_empty():
			return
		var fresh := _look(ui.windows.current.panel.body)
		if n == "region": # towary do załadunku celowo nie zmieniają kolejności, gdy okno jest otwarte
			kept.sort()
			fresh.sort()
		if kept != fresh:
			problems += 1
			print("✗ %s po zmianie „%s” zostaje stara treść:" % [n, what])
			print("    jest:     ", kept.filter(func(x: String) -> bool: return not fresh.has(x)).slice(0, 6))
			print("    powinno:  ", fresh.filter(func(x: String) -> bool: return not kept.has(x)).slice(0, 6))
			for i in mini(kept.size(), fresh.size()):
				if kept[i] != fresh[i]:
					print("    pierwsza różnica: ", kept[i], " | ", fresh[i])
					break
	ui.windows.close(true)
	await _longest(2)


func _steps(g: Node, n: int) -> void:
	for i in n:
		g.sim.step()


## Wszystko, co widać w oknie: napisy i przyciski (bez pasków, bo się animują, i bez liczb wpisanych przez gracza).
func _look(node: Node, out: Array = []) -> Array:
	for c in node.get_children():
		if c is Control and not c.visible:
			continue
		if c is Label or c is RichTextLabel:
			out.append(str(c.text))
		elif c is BaseButton:
			out.append("[%s%s]%s" % [str(c.get("text")), " –" if c.disabled else "", " " + load("res://ui/why.gd").tip_of(c)])
		_look(c, out)
	return out


func _longest(count: int) -> float:
	var out := 0.0
	for i in count:
		var t := Time.get_ticks_usec()
		await process_frame
		out = maxf(out, (Time.get_ticks_usec() - t) / 1000.0)
	return out


func _panel(ui: Node, n: String, args: Dictionary) -> void:
	print("— ", n) # wypisane PRZED otwarciem: gdy gra się zawiesi, wiadomo gdzie
	ui.windows.reset_layout()
	var panel: Node = ui.open_panel(n, args)
	if panel == null:
		return
	await _frames(n, "otwarcie", 4)
	if ui.windows.current.is_empty():
		return
	await _tabs(ui, n, panel)
	ui.windows.close(true)
	await _frames(n, "zamknięcie", 1)


func _tabs(ui: Node, n: String, panel: Node) -> void:
	var tabs: Array = (panel.get("body") as Node).find_children("*", "", true, false).filter(func(c: Node) -> bool: return c.has_method("select") and c.has_method("set_tab_visible"))
	var ids: Array = [""]
	if tabs.size() > 0:
		ids = tabs[0].ids() if tabs[0].has_method("ids") else [""]
	for id in ids:
		if id != "" and is_instance_valid(tabs[0]):
			tabs[0].call("select", id)
			await _frames(n, "zakładka " + id, 3)
		await _resize(ui, n + ("/" + id if id != "" else ""))


func _resize(ui: Node, n: String) -> void:
	var w: Control = ui.windows
	_check(ui, n, "od razu")
	# rozszerz, zwęź do minimum, wróć; potem wysokość; ruchy myszy są nierówne
	var steps: Array = []
	for i in 6: steps.append(["r", Vector2(97, 0)])
	for i in 24: steps.append(["r", Vector2(-41 - i % 5, 0)])
	for i in 4: steps.append(["b", Vector2(0, -90)])
	for i in 6: steps.append(["rb", Vector2(63, 71)])
	for i in 10: steps.append(["rb", Vector2(-77, -53)])
	var k := 0
	for s in steps:
		if w.current.is_empty():
			return
		w._on_resize(w.current, s[0], s[1])
		await _frames(n, "zmiana rozmiaru %s (szer. %d)" % [s[0], int((w.current.frame as Control).size.x) if not w.current.is_empty() else 0], 1)
		k += 1
		if k in [6, 14, 20, 30]:
			await _frames(n, "po zmianie", 2)
			_check(ui, n, "krok %d" % k)
	w._reset_size(w.current)
	await _frames(n, "rozmiar domyślny", 3)


func _frames(n: String, what: String, count: int) -> void:
	for i in count:
		var t := Time.get_ticks_usec()
		await process_frame
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		worst = maxf(worst, ms)
		if ms > slow_ms:
			_problem("%s: %s – klatka %.0f ms" % [n, what, ms])


func _problem(text: String) -> void:
	problems += 1
	print("  ✗ ", text)


## Co wystaje poza okno i które napisy są ucięte.
func _check(ui: Node, n: String, when: String) -> void:
	if ui.windows.current.is_empty():
		return
	var frame: Control = ui.windows.current.frame
	var w := int(frame.size.x)
	var box: Control = frame.get("box")
	if box.size.x > frame.size.x + 1.0:
		var who := _widest(frame.get("body"))
		_problem("%s (%s, szer. %d): treść szersza od okna o %d px – %s" % [n, when, w, int(box.size.x - frame.size.x), who])
	var seen := {}
	for c in (frame.get("body") as Node).find_children("*", "", true, false):
		if not (c is Control) or not (c as Control).is_visible_in_tree():
			continue
		var cut := ""
		if c is Label and (c as Label).text != "":
			var l: Label = c
			if l.autowrap_mode == TextServer.AUTOWRAP_OFF and (l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
				var need := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
				if need > l.size.x + 2.0:
					cut = l.text
			elif l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.size.x < 60.0 and l.get_line_count() > 3:
				cut = "(słupek liter) " + l.text
		elif c is Button and (c as Button).clip_text and (c as Button).text != "":
			var b: Button = c
			if b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x > b.size.x:
				cut = b.text
		if cut == "":
			cut = _spills(c, frame.get("body"))
		if cut != "" and not seen.has(cut):
			seen[cut] = true
			if seen.size() <= 6:
				_problem("%s (%s, szer. %d): ucięty napis „%s”" % [n, when, w, cut.left(60)])


## Napis, który wystaje poza swój kafelek, przycisk albo ramkę (albo nie mieści się na wysokość).
func _spills(c: Control, body: Control) -> String:
	if not (c is Label or c is RichTextLabel or c is Button) or str(c.get("text")) == "":
		return ""
	var r := c.get_global_rect()
	var need := c.get_combined_minimum_size()
	if need.y > c.size.y + 1.5 or need.x > c.size.x + 1.5:
		return "(za mało miejsca %s < %s) %s" % [c.size, need, c.get("text")]
	var p := c.get_parent()
	while p is Control and p != body and not (p is ScrollContainer):
		p = p.get_parent()
	if p == body and r.end.x > body.get_global_rect().end.x + 1.5:
		return "(poza prawym brzegiem okna) %s" % c.get("text")
	p = c.get_parent()
	while p is Control and p != body:
		if p is ScrollContainer:
			return ""
		if p is Button or p is PanelContainer or (p as Control).clip_contents:
			if not (p as Control).get_global_rect().grow(1.5).encloses(r):
				return "(poza ramką %s) %s" % [p.get_class(), c.get("text")]
		p = p.get_parent()
	return ""


## Najgłębszy element, który wymusza szerokość.
func _widest(node: Control) -> String:
	var cur := node
	while true:
		var next: Control = null
		var best := 0.0
		for c in cur.get_children():
			if c is Control and (c as Control).visible and (c as Control).get_combined_minimum_size().x > best:
				best = (c as Control).get_combined_minimum_size().x
				next = c
		if next == null or best < node.get_combined_minimum_size().x * 0.55:
			break
		cur = next
	var t: String = str(cur.get("text")).left(50) if cur.get("text") != null else ""
	return "%s „%s” min %d" % [cur.get_class(), t, int(cur.get_combined_minimum_size().x)]
