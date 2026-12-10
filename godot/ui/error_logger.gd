extends Logger
## Łapie błędy Godota (błędy skryptów, push_error) – odpowiednik window.onerror z main.js.
## Błąd nie zatrzymuje gry (GDScript przerywa tylko funkcję, w której wystąpił); UIRoot zapisuje go w dzienniku
## problemów (Menu → 🩺), zapisuje grę i pokazuje mały komunikat. Wywoływane z dowolnego wątku – dalej przez call_deferred.

## Callable(kind: String, text: String)
var on_error: Callable
var _busy := false


func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	if _busy or not on_error.is_valid():
		return
	if error_type == ERROR_TYPE_WARNING:
		return
	_busy = true
	var msg := rationale if rationale != "" else code
	var where := "%s:%d (%s)" % [file.get_file(), line, function]
	for bt in script_backtraces:
		if bt.get_frame_count() > 0:
			where = "%s:%d (%s)" % [bt.get_frame_file(0).get_file(), bt.get_frame_line(0), bt.get_frame_function(0)]
			break
	var kind := "błąd skryptu" if error_type == ERROR_TYPE_SCRIPT else ("błąd shadera" if error_type == ERROR_TYPE_SHADER else "błąd")
	on_error.call(kind, "%s @ %s" % [msg.left(200), where])
	_busy = false


func _log_message(_message: String, _error: bool) -> void:
	pass
