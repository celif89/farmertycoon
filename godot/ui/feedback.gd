extends Control
## „Soczyste” efekty nad grą (src/ui/feedback.js → FlyFx): jajka i monety lecące łukiem do licznika,
## napis „+5 zł” unoszący się w górę, dymek „Ko ko!” nad punktem, konfetti z piórek przy awansie.
## Wszystko rysowane w jednym _draw (bez węzłów na cząstkę) i bez łapania myszy.
## Losowość tylko wizualna (własny RandomNumberGenerator – nie wpływa na symulację).

var _items: Array = [] # {kind, from, to, b, start, dur, i, on_each, done}
var _floats: Array = [] # {text, at, t, life, good}
var _speech: Array = [] # {text, at, t, life}
var _feathers: Array = [] # {x, y0, dx, dy, rot, t, delay, life, color}
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _font: Font
var _bold: Font

const FEATHER_COLORS := [Color("#fff8ee"), Color("#f7d24a"), Color("#f28fb0"), Color("#8fc9f5"), Color("#9ccc6c"), Color("#e8574a")]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_font = UITheme.font("black")
	_bold = UITheme.font("bold")


## Wyrzuca `count` (max 14) jajek ("egg") albo monet ("coin") z punktu `from` i wysyła łukiem do `to`.
## on_each – gdy każdy doleci (np. podbij licznik), on_done – gdy dolecą wszystkie.
func fly(kind: String, from: Vector2, to: Vector2, count: int, on_each: Callable = Callable(), on_done: Callable = Callable(), burst: float = 40.0) -> void:
	var n := clampi(count, 1, 14)
	var group := {"left": n, "on_done": on_done}
	for i in n:
		_items.append({"kind": kind, "from": from, "to": to,
			"b": Vector2(from.x + (_rng.randf() - 0.5) * burst * 2.0, from.y - _rng.randf() * burst - 10.0),
			"start": _t + i * 0.07, "dur": 0.7 + _rng.randf() * 0.2, "i": i, "on_each": on_each, "group": group})


## Napis unoszący się w górę („+5 zł”). kind "good" = złoty.
func float_text(text: String, at: Vector2, kind: String = "") -> void:
	_floats.append({"text": text, "at": at, "t": 0.0, "life": 1.4, "good": kind == "good"})


## Dymek z tekstem nad punktem (np. „Ko ko!” nad kurą).
func speech(text: String, at: Vector2, ms: int = 1300) -> void:
	_speech.append({"text": text, "at": at, "t": 0.0, "life": ms / 1000.0})


## Konfetti z piórek (awans).
func confetti(count: int = 60) -> void:
	for i in count:
		_feathers.append({"x": _rng.randf() * size.x, "dx": (_rng.randf() - 0.5) * 200.0, "dy": size.y * (0.6 + _rng.randf() * 0.5),
			"rot": (_rng.randf() - 0.5) * TAU * 2.0, "t": 0.0, "delay": _rng.randf() * 0.4, "life": 1.8 + _rng.randf() * 1.6,
			"color": FEATHER_COLORS[i % FEATHER_COLORS.size()]})


func _process(dt: float) -> void:
	_t += dt
	var busy := not (_items.is_empty() and _floats.is_empty() and _speech.is_empty() and _feathers.is_empty())
	for it in _items.duplicate():
		if _t - float(it.start) >= float(it.dur):
			_items.erase(it)
			if (it.on_each as Callable).is_valid():
				(it.on_each as Callable).call()
			it.group.left -= 1
			if int(it.group.left) == 0 and (it.group.on_done as Callable).is_valid():
				(it.group.on_done as Callable).call()
	for arr in [_floats, _speech, _feathers]:
		for f in (arr as Array).duplicate():
			f.t += dt
			if float(f.t) >= float(f.life) + float(f.get("delay", 0.0)):
				(arr as Array).erase(f)
	if busy:
		queue_redraw()


func _draw() -> void:
	for it in _items:
		var t := clampf((_t - float(it.start)) / float(it.dur), 0.0, 1.0)
		if _t < float(it.start):
			continue
		var from: Vector2 = it.from
		var to: Vector2 = it.to
		var b: Vector2 = it.b
		var p: Vector2
		# najpierw „podskok” w bok, potem lot łukiem do licznika
		if t < 0.3:
			var k := t / 0.3
			p = from.lerp(b, 1.0 - (1.0 - k) * (1.0 - k))
		else:
			var k := (t - 0.3) / 0.7
			p = b.lerp(to, k * k * (3.0 - 2.0 * k)) - Vector2(0, sin(k * PI) * 60.0)
		var s := t / 0.15 if t < 0.15 else 1.0 - maxf(0.0, t - 0.85) * 3.0
		var rot := t * TAU * (1.0 if int(it.i) % 2 == 1 else -1.0)
		draw_set_transform(p, rot, Vector2(s, s))
		if it.kind == "coin":
			draw_circle(Vector2(1, 2), 12.0, Color(0, 0, 0, 0.25))
			draw_circle(Vector2.ZERO, 12.0, Color("#b8860b"))
			draw_circle(Vector2.ZERO, 10.0, Color("#f2c94c"))
			draw_circle(Vector2(-3, -3), 4.5, Color("#fff3b0", 0.8))
			draw_string(_font, Vector2(-7, 4), "zł", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#8a5a10"))
		else:
			draw_set_transform(p, rot, Vector2(s * 0.8, s))
			draw_circle(Vector2(1, 3), 11.0, Color(0, 0, 0, 0.2))
			draw_circle(Vector2.ZERO, 11.0, Color("#d9b98e"))
			draw_circle(Vector2(-0.5, -0.5), 10.0, Color("#f2dcb8"))
			draw_circle(Vector2(-3, -4), 4.5, Color("#fffaf0"))
	draw_set_transform(Vector2.ZERO)
	for f in _floats:
		var k: float = float(f.t) / float(f.life)
		var a := minf(1.0, k / 0.15) * (1.0 - maxf(0.0, (k - 0.6) / 0.4))
		var at: Vector2 = f.at + Vector2(0, 10.0 - 60.0 * (1.0 - pow(1.0 - k, 2.0)))
		var w := _font.get_string_size(f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var pos := at - Vector2(w / 2.0, -7)
		draw_string_outline(_font, pos, f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(UITheme.WOOD_DARK, a))
		draw_string(_font, pos, f.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(Color("#fff3b0") if f.good else Color.WHITE, a))
	for sp in _speech:
		var k: float = float(sp.t) / float(sp.life)
		var a := minf(1.0, k / 0.15) * (1.0 if k < 0.8 else 1.0 - (k - 0.8) / 0.2)
		var sc := 0.5 + 0.6 * (k / 0.15) if k < 0.15 else (1.1 - (k - 0.15) if k < 0.25 else 1.0)
		var at: Vector2 = sp.at - Vector2(0, 14.0 * maxf(0.0, (k - 0.8) / 0.2))
		var ts := _bold.get_string_size(sp.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		var r := Rect2(-ts.x / 2.0 - 10.0, -ts.y - 10.0, ts.x + 20.0, ts.y + 6.0)
		draw_set_transform(at, 0.0, Vector2(sc, sc))
		var box := UITheme.box(Color(1, 1, 1, a), 12, 2, Color(UITheme.WOOD, a))
		draw_style_box(box, r)
		draw_string(_bold, Vector2(r.position.x + 10.0, r.end.y - 7.0), sp.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(UITheme.INK, a))
	draw_set_transform(Vector2.ZERO)
	for fe in _feathers:
		var tt: float = float(fe.t) - float(fe.delay)
		if tt < 0.0:
			continue
		var k := clampf(tt / float(fe.life), 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 1.6)
		var pos := Vector2(float(fe.x) + float(fe.dx) * e, -30.0 + (float(fe.dy) + 30.0) * e)
		draw_set_transform(pos, float(fe.rot) * e, Vector2(1.0, 1.0))
		var c: Color = fe.color
		c.a = 1.0 - k
		draw_set_transform(pos, float(fe.rot) * e, Vector2(0.55, 1.0))
		draw_circle(Vector2.ZERO, 9.0, c)
	draw_set_transform(Vector2.ZERO)
