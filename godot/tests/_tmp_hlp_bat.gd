extends SceneTree
const S := "/tmp/claude-0/-home-user-farmertycoon/03fb7f6f-2e04-543f-a7e7-23965a6c1237/scratchpad/hlp_agent"
var lines: Array = []
func put(k: String, v) -> void:
	lines.append(k + " " + J.hash_of(v))
func _init():
	var data := SimData.game_data()
	var n := int(OS.get_cmdline_user_args()[0])
	for i in n:
		var text := FileAccess.get_file_as_string(S + "/state%d.json" % i)
		var st: Dictionary = J.parse_json(text)
		for fi in st.farms.size():
			var pre := "s%df%d" % [i, fi]
			st = J.parse_json(text)
			var farm: Dictionary = st.farms[fi]
			var pl: Array = []
			for p in Automation.work_places(data, farm):
				var q: Dictionary = p.duplicate()
				if q.get("obj") != null:
					q.obj = q.obj.id
				pl.append(q)
			put(pre + " places", pl)
			put(pre + " attention", Automation.attention_list(st, data, farm))
			put(pre + " needs", Automation.needs_round(st, data, farm))
			put(pre + " round", Automation.round_commands(st, data, farm, Helpers.feed_plan))
			put(pre + " round0", Automation.round_commands(st, data, farm, Helpers.feed_plan, {"skip": {}}))
			put(pre + " covered", Automation.helper_covered_places(farm).keys())
			for mod in [20.0, 305.0, 335.0, 360.0, 540.0, 965.0, 995.0, 1260.0]:
				put(pre + " dev" + J.str(mod), Automation.device_commands(st, data, farm, mod, Helpers.feed_plan))
				put(pre + " mach" + J.str(mod), Helpers.machine_round(st, data, farm, mod))
			for b in J.nz(farm.get("buildings"), []):
				if Automation.place_kind(data, b) == null:
					continue
				put(pre + " fill" + J.str(b.id), [Automation.fill_days(data, b), Helpers.feed_plan(data, farm, b), Helpers.feed_plan(data, farm, b, 30.0)])
			for h in J.nz(farm.get("helpers"), []):
				put(pre + " load" + h.name, Helpers.helper_load(st, data, farm, h))
				put(pre + " now" + h.name, Helpers.helper_now(st, data, farm, h))
			put(pre + " hround", Helpers.helper_round(st, data, farm))
			put(pre + " hstate", J.nz(farm.get("helpers"), []))
			for prof in ["allround", "mixed", "careful", "heniek"]:
				var p: Dictionary = data.ai.profiles[prof]
				put(pre + " rung" + prof, AiBranches.rung_order(st, data, farm, p))
				put(pre + " canRound" + prof, AiAutomation.can_round(data, farm, p))
				var cmds: Array = []
				var exec := func(c):
					cmds.append(c)
					return {"ok": true, "events": []}
				var free := func(): return farm.cash + 500.0
				AiAutomation.ai_buy_devices(data, farm, exec, free, p)
				AiAutomation.ai_round(st, data, farm, exec, p)
				AiBranches.ai_branches_sell(st, data, farm, p, exec, true)
				AiBranches.ai_branches_sell(st, data, farm, p, exec, false)
				AiBranches.ai_branches_noon(st, data, farm, p, exec)
				AiBranches.ai_branches_daily(st, data, farm, p, exec, free)
				put(pre + " ai" + prof, cmds)
			var ev: Array = []
			put(pre + " mid", [Automation.automation_midnight(st, data, farm, ev), farm.cash])
			Automation.automation_hourly(st, data, farm)
			put(pre + " hourly", farm)
			var ev2: Array = []
			Helpers.helper_midnight(st, data, farm, ev2, func(f, amt): f.cash -= amt)
			put(pre + " hmid", [J.nz(farm.get("helpers"), []), ev2, st.rng, farm.cash])
			for c in [{"type": "collectEggs"}, {"type": "fieldWork", "action": "water"}, {"type": "buy"}, {"type": "milk", "byHelper": true}, {"type": "farmRound"}]:
				Automation.count_action(st, data, farm, c)
			put(pre + " actions", [farm.actions, Automation.routine_share(farm), Automation.routine_share(farm, 3.0, 30.0)])
	print("\n".join(lines))
	quit()
