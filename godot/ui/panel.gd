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


## Przebudowa całego okna (zachowuje przewinięcie).
func rebuild() -> void:
	if frame != null and frame.has_method("rebuild"):
		frame.rebuild()
