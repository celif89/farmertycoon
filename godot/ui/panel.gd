class_name UIPanel
extends Node
## Bazowa klasa okna (odpowiednik obiektu { kind, title, body, refresh } z wersji przeglądarkowej).
## Okno to plik res://ui/panels/<nazwa>.gd z klasą „extends UIPanel”. Otwiera się przez
##   UIRoot.instance.open_panel("coop", {"id": "coop1"})
## Menedżer okien (UIWindows) ustawia `ui`, `args`, `panel_name`, woła build(body) RAZ, a potem refresh()
## mniej więcej 4 razy na sekundę (nie wtedy, gdy palec/mysz jest wciśnięta na oknie – przycisk pod palcem nie znika).
## Pełny opis API: docs/GODOT_UI.md.
##
## Przykład:
##   extends UIPanel
##   var eggs: Label
##   func title() -> String: return "🐔 Kurnik"
##   func build(b: VBoxContainer) -> void:
##       var s := section("Gniazdo")
##       eggs = kv(s, "Jajka:", "0")
##       buttons(s).add_child(action("🧺 Zbierz jajka", {"type": "collectEggs", "coopId": args.id}, "primary"))
##   func refresh() -> void:
##       UIKit.set_text(eggs, str(...))

## Interfejs (UIRoot) – toasty, inne okna, widok 3D (ui.view).
var ui: Node
## Argumenty z open_panel (np. {"id": "coop1", "tab": "hens"}).
var args: Dictionary = {}
## Nazwa pliku okna (np. "coop").
var panel_name := ""
## Treść okna (przewijana). Dodawaj do niej sekcje i wiersze.
var body: VBoxContainer
## Ramka okna (UIWindowFrame) – zwykle niepotrzebna.
var frame: Control

var _sigs := {}


# ---------- do nadpisania ----------

## Tytuł okna (z emoji), np. "🐔 Kurnik 1".
func title() -> String:
	return panel_name


## Buduje treść okna (raz). body = przewijany VBoxContainer.
func build(_body: VBoxContainer) -> void:
	pass


## Odświeżenie (~4×/s, także po każdym poleceniu gracza). Zmieniaj teksty i stany przycisków, nie przebudowuj wszystkiego.
## Gdy trzeba przebudować część okna – UIKit.clear(kontener) i zbuduj ją od nowa (najlepiej tylko po zmianie „podpisu”: changed()).
func refresh() -> void:
	pass


## Okno modalne: bez ×, Esc go nie zamyka, zasłania mapę (np. ekran nowej gry przy pierwszym uruchomieniu, bankructwo).
func modal() -> bool:
	return false


## Domyślna szerokość okna w px (gracz może ją zmienić – zapamiętana osobno dla każdego okna).
func width() -> float:
	return 470.0


## Szerokie okno (statystyki, handel, pole…): ~88% ekranu na dużym monitorze, do 1120 px.
func wide() -> bool:
	return false


## Rodzaj okna – do isOpen/toggle i samouczka ('panelOpened'). Domyślnie nazwa (+ ":" + id).
func kind() -> String:
	var id: Variant = args.get("id")
	return panel_name if id == null else "%s:%s" % [panel_name, str(id)]


## Klucz zapamiętanego położenia i rozmiaru (domyślnie nazwa okna).
func layout_key() -> String:
	return panel_name


## Id postawionej rzeczy, której dotyczy okno (kurnik, budynek, grządka, drzewo) – wtedy na dole okna jest pasek
## „📍 Przestaw / 🗑️ Usuń” (ui/object_tools.gd). "" = bez paska. Może się zmieniać w trakcie (zaznaczona grządka).
func object_id() -> String:
	return ""


## Hasło wyjaśnienia pod „?” w nagłówku (ui/help_texts.gd). Domyślnie nazwa okna; okna budynków – rodzaj budynku.
func help_key() -> String:
	return panel_name


## Okno się otworzyło (po build) / zamknęło.
func on_open() -> void:
	pass


func on_close() -> void:
	pass


# ---------- pomocniki ----------

## Polecenie gracza (z farmId gracza). Błąd = czerwony komunikat z tekstem z UITexts.ERRORS. Okno odświeża się samo.
func dispatch(cmd: Dictionary) -> Dictionary:
	return ui.dispatch(cmd)


func close() -> void:
	ui.windows.close()


func toast(text: String, kind_name: String = "info", ms: int = 3600) -> void:
	ui.toast(text, kind_name, ms)


## Stan gry i dane (skróty).
var state: Dictionary:
	get:
		return Game.sim.state if Game.sim != null else {}


var data: Dictionary:
	get:
		return Game.data


var player: Dictionary:
	get:
		return Game.sim.player() if Game.sim != null else {}


## Nowa sekcja z nagłówkiem (jak section() w JS) – dodana do body (albo do `parent`). Zwraca kontener na treść.
func section(heading: String = "", parent: Control = null) -> VBoxContainer:
	return UIKit.section(parent if parent != null else body, heading)


## Wiersz „etykieta … wartość”; zwraca Label wartości (do zmiany w refresh).
func kv(parent: Control, key: String, value: String = "") -> Label:
	return UIKit.kv(parent, key, value)


## Rząd przycisków (zawija się na wąskim ekranie).
func buttons(parent: Control = null) -> HFlowContainer:
	return UIKit.buttons(parent if parent != null else body)


func button(text: String, on_press: Callable, style: String = "", tip: String = "") -> Button:
	return UIKit.button(text, on_press, style, tip)


## Przycisk wysyłający polecenie (on_ok(result) po sukcesie).
func action(text: String, cmd: Dictionary, style: String = "", on_ok: Callable = Callable(), tip: String = "") -> Button:
	return UIKit.action(text, cmd, style, on_ok, tip)


func note(parent: Control, text: String, variant: String = "Note") -> Label:
	return UIKit.note(parent, text, variant)


## true, gdy „podpis” pod kluczem się zmienił (do przebudowy fragmentów okna tylko wtedy, gdy trzeba).
func changed(key: String, sig: Variant) -> bool:
	var s: String = var_to_str(sig) if not (sig is String) else sig
	if _sigs.get(key) == s:
		return false
	_sigs[key] = s
	return true


# ---------- budowanie po kawałku (żeby okno nie zacinało gry) ----------

## Zadania czekające na swoją kolej: [[klucz, Callable], …].
var _jobs: Array = []


## Fragment okna: przebudowa (render) tylko, gdy zmienił się „podpis” i gdy fragment widać (ukryta zakładka poczeka,
## aż gracz ją otworzy). `box` – kontener, który render czyści i zapełnia.
func part(key: String, box: Control, sig: Variant, render: Callable) -> void:
	if shown(box) and changed(key, sig):
		later(key, render)


## Czy warto teraz odświeżać ten kontener (jest na widoku).
func shown(box: Control) -> bool:
	return UIKit.instant or box.is_visible_in_tree()


## Lista wierszy/kart: items = [[id, podpis, func() -> Control], …] w kolejności na ekranie. Nowy albo zmieniony wiersz powstaje
## od nowa, reszta zostaje. W `box` mogą być tylko te wiersze.
func row_list(key: String, box: Control, items: Array) -> void:
	if not shown(box):
		return
	var have: Dictionary = box.get_meta("rows", {})
	var order: Array = items.map(func(it: Array) -> String: return str(it[0]))
	for id in have.keys():
		if not order.has(id):
			_drop_row(box, have[id].node)
			have.erase(id)
	box.set_meta("rows", have)
	box.set_meta("row_order", order)
	for it in items:
		var id := str(it[0])
		var s: String = it[1] if it[1] is String else var_to_str(it[1])
		if have.has(id) and have[id].sig == s:
			continue
		if have.has(id):
			have[id].sig = s
		else:
			have[id] = {"sig": s, "node": null}
		later(key + "/" + id, _make_row.bind(box, id, it[2]))
	_arrange_rows(box)


func _make_row(box: Control, id: String, make: Callable) -> void:
	var have: Dictionary = box.get_meta("rows", {})
	if not have.has(id):
		return # wiersz zdążył zniknąć
	var old: Variant = have[id].node
	var node: Control = make.call()
	have[id].node = node
	box.add_child(node)
	_drop_row(box, old)
	_arrange_rows(box)


func _drop_row(box: Control, node: Variant) -> void:
	if node != null:
		box.remove_child(node)
		(node as Node).queue_free()


func _arrange_rows(box: Control) -> void:
	var have: Dictionary = box.get_meta("rows")
	var i := 0
	for id in box.get_meta("row_order"):
		var node: Variant = have[id].node if have.has(id) else null
		if node != null:
			if (node as Node).get_index() != i:
				box.move_child(node, i)
			i += 1


## Zadanie na później: od razu, jeśli w tej klatce jest jeszcze czas, inaczej w następnych (nowsze o tym samym kluczu zastępuje starsze).
func later(key: String, job: Callable) -> void:
	for j in _jobs:
		if j[0] == key:
			j[1] = job
			return
	if _jobs.is_empty() and UIKit.may_work():
		UIKit.work(job)
		return
	_jobs.append([key, job])
	set_process(true)


func _process(_dt: float) -> void:
	if _jobs.is_empty():
		set_process(false)
		return
	while not _jobs.is_empty() and UIKit.may_work():
		UIKit.work(_jobs.pop_front()[1])
	if ui != null and ui.get("windows") is UIWindows:
		ui.windows.fit() # okno rośnie razem z treścią


## Przebudowa całego okna (zachowuje przewinięcie).
func rebuild() -> void:
	if frame != null and frame.has_method("rebuild"):
		frame.rebuild()
