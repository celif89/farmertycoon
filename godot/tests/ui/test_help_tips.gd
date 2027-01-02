extends TestCase
## Dymki „czego brakuje” (ui/why.gd, UIKit.gate, UIKit.lock_for) i wyjaśnienia pod „?” (ui/help_texts.gd).

const Why := preload("res://ui/why.gd")
const HelpTexts := preload("res://ui/help_texts.gd")


func _game() -> Dictionary:
	Game.new_game({"start": "kurnik", "seed": 7.0})
	return Game.sim.player()


func test_cash_reason_counts_when_shown() -> void:
	var farm := _game()
	farm.cash = 80.0
	var b := Button.new()
	UIKit.gate(b, [Why.cash(farm, 200.0)], "Opis")
	check(b.disabled, "za mało pieniędzy = wyszarzony")
	check(Why.tip_of(b).contains("Brakuje 120,00 zł") or Why.tip_of(b).contains("Brakuje 120"), Why.tip_of(b))
	check(Why.tip_of(b).ends_with("Opis"), "zwykły opis zostaje pod powodem")
	farm.cash = 150.0
	check(Why.tip_of(b).contains("Brakuje 50"), "kwota liczy się przy pokazaniu: " + Why.tip_of(b))
	farm.cash = 300.0
	UIKit.gate(b, [Why.cash(farm, 200.0)], "Opis")
	check(not b.disabled)
	check_eq(Why.tip_of(b), "Opis")
	b.free()


func test_unlock_reason_lists_missing_rungs() -> void:
	var farm := _game()
	check_eq(Why.unlock(Game.data, farm, "coop"), "")
	var t: String = Why.unlock_text("rabbitPen")
	check(t.contains("Klatki") and t.contains("Zagroda z wybiegiem"), "oba brakujące szczeble po kolei: " + t)
	check(t.contains("Koszt: 2 pkt rozwoju i 60"), "suma kosztów: " + t)
	check(t.contains("Do następnego poziomu"), t)
	check(Why.unlock_text("land").contains("Potrzebny poziom 4"), Why.unlock_text("land"))
	check(Why.unlock_text("cowshed").contains("Siano"), "warunek szczebla: " + Why.unlock_text("cowshed"))
	farm.unlockAll = true
	check_eq(Why.unlock_text("rabbitPen"), "")


func test_every_feature_has_reason() -> void:
	_game()
	for br in Game.data.development.branches:
		for r in br.rungs:
			for f in r.unlocks:
				check(Progression.is_unlocked(Game.data, Game.sim.player(), f) or Why.unlock_text(f).length() > 20, "brak powodu: %s" % f)
	for n in Game.data.skills.nodes:
		check(Why.skill_text(n.id).length() > 20, "umiejętność %s" % n.id)


func test_every_window_has_help() -> void:
	for f in ResourceLoader.list_directory("res://ui/panels"):
		if not f.ends_with(".gd"):
			continue
		var n := f.trim_suffix(".gd")
		if n == "building" or n == "automation_section" or RegEx.create_from_string("^p\\d_").search(n) != null:
			continue
		check(HelpTexts.of(n) != "" or HelpTexts.WITHOUT.has(n), "okno „%s” bez wyjaśnienia: dopisz hasło w ui/help_texts.gd" % n)
	for k in Game.data.buildings:
		if Game.data.buildings[k] is Dictionary and (Game.data.buildings[k] as Dictionary).has("levels"):
			check(HelpTexts.of(k) != "", "budynek „%s” bez wyjaśnienia" % k)
	for br in Game.data.development.branches:
		check(HelpTexts.of("branch:" + br.id) != "", "gałąź „%s” bez wyjaśnienia" % br.id)


func test_help_is_short() -> void:
	for k in HelpTexts.TEXTS:
		var t: String = HelpTexts.TEXTS[k]
		var n := RegEx.create_from_string("[.!?…](\\s|$)").search_all(t).size()
		check(n >= 2 and n <= 4, "%s: %d zdań" % [k, n])
		check(t.length() <= 290, "%s: %d znaków" % [k, t.length()])
