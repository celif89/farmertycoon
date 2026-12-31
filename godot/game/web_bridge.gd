extends RefCounted
## Gra w przeglądarce (eksport Web): to, co na komputerze robi system, a w przeglądarce trzeba załatwić przez JavaScript –
## zapis przy zamknięciu karty, pobranie i wybór pliku, schowek. Poza przeglądarką nic nie robi (`active()` = false).
## Użycie: const WebBridge := preload("res://game/web_bridge.gd")

const STASH_KEY := "kokoszkowo.godot.stash."

## Wywołania zwrotne z JavaScriptu muszą być gdzieś trzymane, inaczej Godot je usunie.
static var _callbacks: Array = []


static func active() -> bool:
	return OS.has_feature("web")


## Woła `fn`, gdy gracz zamyka kartę, przełącza ją albo wychodzi z przeglądarki (iPad: przycisk ekranu głównego).
static func on_hide(fn: Callable) -> void:
	if not active():
		return
	var cb: JavaScriptObject = JavaScriptBridge.create_callback(func(_a: Array) -> void: fn.call())
	_callbacks.append(cb)
	var window: JavaScriptObject = JavaScriptBridge.get_interface("window")
	window.kokoszkowoHide = cb
	JavaScriptBridge.eval("""addEventListener('pagehide', () => window.kokoszkowoHide());
		document.addEventListener('visibilitychange', () => { if (document.hidden) window.kokoszkowoHide(); });""", true)


## Kopia zapisu na czas zamykania karty. Pliki user:// Godot przepisuje do pamięci przeglądarki dopiero w następnej klatce,
## a zamykana karta już jej nie narysuje – localStorage zapisuje się od razu.
static func stash_save(slot: String, text: String) -> void:
	if not active():
		return
	var storage: JavaScriptObject = JavaScriptBridge.get_interface("localStorage")
	if storage != null:
		# za duży zapis albo tryb prywatny – trudno, zostaje ostatni autozapis
		JavaScriptBridge.eval("try { localStorage.setItem(%s, %s) } catch (e) { console.warn('zapis', e) }" % [JSON.stringify(STASH_KEY + slot), JSON.stringify(text)], true)


## Odbiera i kasuje kopię z zamykania karty ("" – nie ma).
static func take_stash(slot: String) -> String:
	if not active():
		return ""
	var key := JSON.stringify(STASH_KEY + slot)
	var v: Variant = JavaScriptBridge.eval("(() => { try { const v = localStorage.getItem(%s); localStorage.removeItem(%s); return v || ''; } catch (e) { return ''; } })()" % [key, key], true)
	return v if v is String else ""


## Pobranie pliku tekstowego (trafia do folderu „Pobrane” / Pliki na iPadzie).
static func download(file_name: String, text: String) -> void:
	JavaScriptBridge.download_buffer(text.to_utf8_buffer(), file_name, "application/json")


## Wybór pliku z dysku; `fn` dostaje jego treść.
static func pick_text_file(fn: Callable) -> void:
	var cb: JavaScriptObject = JavaScriptBridge.create_callback(func(a: Array) -> void: fn.call(str(a[0])))
	_callbacks.append(cb)
	var window: JavaScriptObject = JavaScriptBridge.get_interface("window")
	window.kokoszkowoFile = cb
	JavaScriptBridge.eval("""(() => {
		const input = document.createElement('input');
		input.type = 'file';
		input.accept = '.json,application/json';
		input.onchange = async () => { if (input.files[0]) window.kokoszkowoFile(await input.files[0].text()); };
		input.click();
	})()""", true)


static func copy(text: String) -> void:
	JavaScriptBridge.eval("navigator.clipboard && navigator.clipboard.writeText(%s).catch(() => {})" % JSON.stringify(text), true)
