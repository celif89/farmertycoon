extends SceneTree
## Ile „rysowań” (draw calls) i trójkątów kosztuje klatka, warstwa po warstwie (wymaga okna, np. xvfb + opengl3).
##   godot --path godot --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/tools/draw_report.gd -- [big=1] [dist=60] [quality=2]


func _initialize() -> void:
	_run.call_deferred()


func _info() -> Array:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var vp := root.get_viewport_rid()
	var out: Array = []
	for t in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS]:
		out.append(RenderingServer.viewport_get_render_info(vp, t, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		out.append(RenderingServer.viewport_get_render_info(vp, t, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	return out


func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g: Node = root.get_node("Game")
	g.new_game({"start": "kurnik", "seed": 7.0})
	if a.has("big"):
		DebugTools.big_farm(g)
		DebugTools.all_branches(g)
	DebugTools.skip_time(g, 4 * 60)
	g.set_speed(0.0)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var ui: Node = main.get_node("UI/UIRoot")
	ui.windows.close(true)
	var view: Node = main.get_node("World")
	view.day_night.apply_quality(int(a.get("quality", "2")))
	if a.has("dist"):
		view.camera.set("distance", float(a.dist))
		view.camera.set("distance_goal", float(a.dist))
	for i in 10:
		await process_frame
	var all: Array = await _info()
	print("RAZEM  świat: %d rysowań / %d tr.   cienie: %d / %d   interfejs: %d" % [all[0], all[1], all[2], all[3], all[4]])
	view.day_night.sun.shadow_enabled = false
	var ns: Array = await _info()
	print("bez cieni: %d" % ns[0])
	view.day_night.sun.shadow_enabled = true
	for l in view.layers:
		l.visible = false
		var x: Array = await _info()
		print("  %-10s świat %4d (%7d tr.)  cienie %4d (%7d tr.)" % [l.layer_name, all[0] - x[0], all[1] - x[1], all[2] - x[2], all[3] - x[3]])
		l.visible = true
	await process_frame
	quit()
