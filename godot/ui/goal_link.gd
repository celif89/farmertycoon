extends RefCounted
## Dokąd prowadzi cel z zeszytu dziadka: { text (przycisk), panel, args }. Jedno miejsce dla okien „story” i „story_talk”.

const Story := preload("res://sim/story.gd")
const Processing := preload("res://sim/processing.gd")


static func of(data: Dictionary, farm: Dictionary, goal: Dictionary) -> Dictionary:
	if ["workshop", "make", "makeKinds"].has(goal.type):
		if Processing.workshops(data, farm).is_empty():
			return {"text": "🔨 Postaw warsztat", "panel": "build", "args": {"tab": "workshops"}}
		return {"text": "🍲 Idź do warsztatu", "panel": "workshop", "args": {}}
	if ["agroOwn", "agroTasting", "agroFest"].has(goal.type):
		return {"text": "🏬 Zobacz AGROMAX", "panel": "agromax", "args": {}}
	if goal.type == "managerDays":
		return {"text": "🗝️ Idź do zarządcy", "panel": "manager", "args": {}}
	if ["leagueJoin", "leaguePoints", "leagueWin", "glorySteps"].has(goal.type):
		return {"text": "🏆 Zobacz plebiscyt", "panel": "league", "args": {"tab": "roads"} if goal.type == "glorySteps" else {}}
	var v := Story.goal_village(data, farm, goal)
	if v == "" and goal.type == "agroStop":
		return {"text": "🏬 Zobacz AGROMAX", "panel": "agromax", "args": {}}
	if v == "":
		return {"text": "🏦 Idź do banku", "panel": "bank", "args": {}}
	return {"text": "🗺️ Pokaż na mapie", "panel": "region", "args": {"village": v}}
