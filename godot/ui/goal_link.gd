extends RefCounted
## Dokąd prowadzi cel z zeszytu dziadka: { text (przycisk), panel, args }. Jedno miejsce dla okien „story” i „story_talk”.

const Story := preload("res://sim/story.gd")


static func of(data: Dictionary, farm: Dictionary, goal: Dictionary) -> Dictionary:
	var v := Story.goal_village(data, farm, goal)
	if v == "":
		return {"text": "🏦 Idź do banku", "panel": "bank", "args": {}}
	return {"text": "🗺️ Pokaż na mapie", "panel": "region", "args": {"village": v}}
