class_name ViewLayer
extends Node3D
## Część widoku 3D (warstwa): kurniki, kury, gospodarstwo, pojazdy… Odpowiednik klas *View z src/view.
## Warstwa TYLKO CZYTA stan symulacji (ctx.state) i reaguje na zdarzenia – nigdy go nie zmienia.
##
## Cykl życia (woła GameView3D):
##   setup()           – raz, po dodaniu do sceny (view, data już ustawione); buduj rzeczy niezależne od gry
##   reset(state)      – nowa gra / wczytany zapis: wyczyść i zbuduj od nowa
##   sync(state)       – co ~0,25 s: dopasuj obiekty do stanu (dodaj/usuń); przebudowa tylko po zmianie „podpisu”
##   update(ctx)       – co klatkę: ruch, animacje (ctx opisany w GameView3D.frame_ctx)
##   on_event(e, state)– zdarzenie symulacji (np. "eggLaid")
##   world_pos(what)   – pozycja obiektu o danym id ("coop3", "b12", "nest:coop3"…) albo null – do kamery i ikon uwagi
## Każda metoda jest wołana osobno – błąd w jednej warstwie nie zatrzymuje pozostałych.

## Nazwa warstwy (do GameView3D.layer("nazwa")).
var layer_name := ""
var view: GameView3D
var data: Dictionary


func setup() -> void:
	pass


func reset(_state: Dictionary) -> void:
	pass


func sync(_state: Dictionary) -> void:
	pass


func update(_ctx: Dictionary) -> void:
	pass


func on_event(_e: Dictionary, _state: Dictionary) -> void:
	pass


func world_pos(_what: String) -> Variant:
	return null


## Usuwa wszystkie dzieci (np. w reset).
func clear_children(node: Node = null) -> void:
	var n: Node = node if node != null else self
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()
