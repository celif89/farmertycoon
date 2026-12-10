extends RefCounted
## Animacje modelu z pliku .glb (odpowiednik src/view/assets/animator.js): własny AnimationPlayer na sztukę,
## płynne przenikanie stanów. Stany: "idle" (stoi), "walk" (idzie), "eat" (skubie trawę) – nazwy klipów w models.json.
## Czas animacji podaje widok z czasu GRY (pauza zatrzymuje, ×2/×4 przyspiesza): player jest w trybie ręcznym (advance).

var player: AnimationPlayer
var def: Dictionary
var scale := 1.0
var state := ""
var clips := {} # stan → nazwa animacji w playerze
var _time_scale := 1.0


func _init(anim_player: AnimationPlayer, model_def: Dictionary, model_scale: float = 1.0) -> void:
	player = anim_player
	def = model_def
	scale = model_scale
	if player != null:
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var c: Dictionary = def.get("clips", {})
		for st in c:
			if player.has_animation(str(c[st])):
				clips[st] = str(c[st])
	set_state("idle")


## Przełącz stan (z przenikaniem). speed – prędkość w m/s czasu animacji (dla chodu).
func set_state(st: String, speed: float = 0.0) -> void:
	if player == null:
		return
	var anim: String = clips.get(st, clips.get("idle", ""))
	if anim == "":
		return
	if st == "walk":
		# krok dopasowany do prędkości: klip przy skali czasu 1 idzie walkSpeed m/s (dla skali 1)
		var ts := speed / (float(def.get("walkSpeed", 0.75)) * scale)
		_time_scale = clampf(ts, 0.3, float(def.get("maxWalkTimeScale", 6.0)))
	if state == st:
		return
	state = st
	if st != "walk":
		_time_scale = 1.0
	var first := not player.is_playing()
	player.play(anim, 0.0 if first else float(def.get("fade", 0.25)))
	# każda sztuka zaczyna klip w innym miejscu – stado nie rusza się identycznie
	var length := player.get_animation(anim).length
	player.seek(VRand.fx.next() * length, false)


func update(dt: float) -> void:
	if player != null and dt > 0.0:
		player.advance(dt * _time_scale)
