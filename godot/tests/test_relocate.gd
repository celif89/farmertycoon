extends TestCase
## Przestawianie i usuwanie wszystkiego, co postawił gracz (sim/relocate.gd).

const P := TestUtil.P
const Relocate := preload("res://sim/relocate.gd")


func _sim(rungs: Array = []) -> Simulation:
	var sim := TestUtil.new_sim({"seed": 5.0})
	var farm := TestUtil.player(sim)
	farm["cash"] = 20000.0
	farm["unlockAll"] = true
	farm.development.owned.append_array(rungs)
	return sim


func _build(sim: Simulation, kind: String) -> Dictionary:
	var farm := TestUtil.player(sim)
	var spot: Variant = Land.find_free_spot(sim.state, sim.data, farm, 1.0, kind)
	check(spot != null, "brak miejsca na " + kind)
	var cmd := {"type": "buildCoop" if kind == "coop" else "build", "farmId": P, "kind": kind}
	cmd.merge(spot)
	var r := sim.dispatch(cmd)
	check(r.ok, "build %s: %s" % [kind, r.get("error")])
	return farm.coops.back() if kind == "coop" else farm.buildings.back()


func _move(sim: Simulation, o: Dictionary, spot: Dictionary) -> Dictionary:
	var cmd := {"type": "moveObject", "farmId": P, "id": o.id}
	cmd.merge(spot)
	return sim.dispatch(cmd)


func _remove(sim: Simulation, o: Dictionary) -> Dictionary:
	return sim.dispatch({"type": "removeObject", "farmId": P, "id": o.id})


func test_move_every_kind_for_free() -> void:
	for kind in ["coop", "hutch", "cowshed", "pigsty", "barn", "granary", "cellar", "hive", "greenhouse", "roadStand", "pigPen", "beePavilion"]:
		var sim := _sim()
		var farm := TestUtil.player(sim)
		var o := _build(sim, kind)
		var spot: Variant = Land.find_free_spot(sim.state, sim.data, farm, 1.0, kind)
		if spot == null:
			continue
		var cash: float = farm.cash
		var r := _move(sim, o, spot)
		check(r.ok, "przestaw %s: %s" % [kind, r.get("error")])
		check_eq(o.x, spot.x, kind)
		check_eq(o.z, spot.z, kind)
		check_eq(farm.cash, cash, "przestawienie jest za darmo")
		sim.advance(1440)
		check_eq(JSON.parse_string(sim.to_save({})).state.farms[0].id, P)


func test_move_by_one_step_over_itself_and_bad_places() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var o := _build(sim, "hutch")
	var ok := false
	for d in [[1.0, 0.0], [-1.0, 0.0], [0.0, 1.0], [0.0, -1.0]]:
		if _move(sim, o, {"plotId": o.plotId, "x": o.x + d[0], "z": o.z + d[1], "rot": o.rot}).ok:
			ok = true
			break
	check(ok, "własne miejsce nie blokuje przesunięcia o krok")
	var coop: Dictionary = farm.coops[0]
	check_eq(_move(sim, o, {"plotId": coop.plotId, "x": coop.x, "z": coop.z, "rot": 0.0}).error, "noSpace")
	check_eq(_move(sim, o, {"plotId": "nie_ma", "x": 0.0, "z": 0.0, "rot": 0.0}).error, "badSlot")
	check_eq(_move(sim, {"id": "nic"}, {"plotId": coop.plotId, "x": 0.0, "z": 0.0}).error, "unknownObject")
	var bot: Dictionary = sim.state.farms[1]
	if bot.coops.size() > 0:
		check_eq(_move(sim, bot.coops[0], {"plotId": coop.plotId, "x": 0.0, "z": 0.0}).error, "unknownObject", "cudzych budynków nie ruszamy")


func test_greenhouse_takes_its_beds() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var o := _build(sim, "greenhouse")
	var beds: Array = farm.beds.filter(func(b: Dictionary) -> bool: return b.get("cover") == o.id)
	check_eq(beds.size(), 4)
	check_eq(_move(sim, beds[0], {"plotId": o.plotId, "x": 0.0, "z": 0.0}).error, "bedInGreenhouse")
	check_eq(_remove(sim, beds[0]).error, "bedInGreenhouse")
	var off := Vector2(beds[0].x - o.x, beds[0].z - o.z)
	var spot: Variant = Land.find_free_spot(sim.state, sim.data, farm, 1.0, "greenhouse")
	spot["rot"] = o.rot
	if _move(sim, o, spot).ok:
		check_eq(Vector2(beds[0].x - o.x, beds[0].z - o.z), off, "grządki jadą ze szklarnią")
	check(_remove(sim, o).ok, "usuń szklarnię")
	check_eq(farm.beds.filter(func(b: Dictionary) -> bool: return b.get("cover") == o.id).size(), 0)


func test_remove_refunds_part_of_value() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	for kind in ["hutch", "barn", "cellar", "roadStand", "hive"]:
		var before: float = farm.cash
		var o := _build(sim, kind)
		var cost: float = before - float(farm.cash)
		var r := _remove(sim, o)
		check(r.ok, "usuń %s: %s" % [kind, r.get("error")])
		var refund: float = float(farm.cash) - (before - cost)
		check(refund > 0.0 and refund < cost, "%s: zwrot %s z %s" % [kind, refund, cost])
		check(not farm.buildings.any(func(b: Dictionary) -> bool: return b.id == o.id))


func test_remove_hutch_rehomes_rabbits_or_uses_holding() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var a := _build(sim, "hutch")
	for i in 4:
		check(sim.dispatch({"type": "buyRabbit", "farmId": P, "breed": "rabbitGrey", "sex": "f", "buildingId": a.id}).ok, "królik")
	var b := _build(sim, "hutch")
	var info: Dictionary = Relocate.removal_info(sim.state, sim.data, farm, a.id)
	check_eq(info.moved, 4)
	check_eq(info.held, 0)
	check(_remove(sim, a).ok)
	check_eq(Livestock.beasts_in(farm, b.id).size(), 4, "króliki w drugiej klatce")
	check_eq(Relocate.removal_info(sim.state, sim.data, farm, b.id).held, 4)
	check(_remove(sim, b).ok)
	check_eq(farm.livestock.size(), 0)
	check_eq(farm.holding.size(), 4, "bez klatki – do kojca")
	sim.advance(1440 * 2)
	check(sim.dispatch({"type": "holdingSell", "farmId": P, "all": true}).ok, "kojec da się sprzedać")


func test_remove_last_coop_and_play_on() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	sim.advance(1440 * 2)
	var coop: Dictionary = farm.coops[0]
	var hens: int = farm.animals.size()
	check(hens > 0)
	var r := _remove(sim, coop)
	check(r.ok, str(r.get("error")))
	check_eq(farm.coops.size(), 0)
	check_eq(farm.animals.size(), 0)
	check_eq(farm.holding.size(), hens)
	sim.advance(1440 * 4)
	var fresh := _build(sim, "coop")
	check(sim.dispatch({"type": "holdingPlace", "farmId": P, "animalId": farm.holding[0].animal.id, "placeId": fresh.id}).ok, "kura wraca do nowego kurnika")
	sim.advance(1440)


func test_brooding_hen_and_full_store_block_removal() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	farm.animals[0]["brood"] = {"eggs": [], "hatchAt": null}
	check_eq(_remove(sim, farm.coops[0]).error, "broodInside")
	var o := _build(sim, "granary")
	farm.inventory["wheat"] = 400.0
	check_eq(_remove(sim, o).error, "storeInUse")
	farm.inventory["wheat"] = 10.0
	check(_remove(sim, o).ok)


func test_hives_move_to_free_slots_or_are_bought_back() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var a := _build(sim, "hive")
	var b := _build(sim, "hive")
	Apiary.create_colony(sim.state, sim.data, farm, {"buildingId": a.id, "slot": 0.0})
	check(_remove(sim, a).ok)
	check_eq(farm.hives.size(), 1)
	check_eq(farm.hives[0].buildingId, b.id, "rodzina w drugim ulu")
	var cash: float = farm.cash
	check(_remove(sim, b).ok)
	check_eq(farm.hives.size(), 0)
	check(farm.cash > cash, "pszczelarz odkupuje rodzinę")
	sim.advance(1440)


func test_beds_trees_and_stand() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	var spot: Variant = Land.find_garden_spot(sim.state, sim.data, farm)
	var cmd := {"type": "buildBed", "farmId": P, "garden": true}
	cmd.merge(spot)
	check(sim.dispatch(cmd).ok)
	var bed: Dictionary = farm.beds.back()
	var next: Variant = Land.find_garden_spot(sim.state, sim.data, farm)
	check(_move(sim, bed, next).ok, "grządka w nowym miejscu")
	check_eq([bed.x, bed.z], [next.x, next.z])
	check(_remove(sim, bed).ok)
	var ts: Variant = Land.find_free_spot(sim.state, sim.data, farm, 1.0, "tree")
	var t: Dictionary = Orchard.create_tree(sim.state, sim.data, farm, {"kind": "apple", "plotId": ts.plotId, "x": ts.x, "z": ts.z})
	var n: int = farm.trees.size()
	var ts2: Variant = Land.find_free_spot(sim.state, sim.data, farm, 1.0, "tree")
	check(_move(sim, t, ts2).ok, "drzewo przesadzone")
	check(_remove(sim, t).ok)
	check_eq(farm.trees.size(), n - 1)
	var st := _build(sim, "roadStand")
	farm["stand"] = {"items": {"carrot": 7.0}, "earned": 0.0}
	farm.inventory["carrot"] = 1.0
	check(_remove(sim, st).ok)
	check_eq(farm.inventory.carrot, 8.0, "towar ze stoiska wraca do magazynu")
	check_eq(farm.stand, null)


func test_helper_forgets_removed_place() -> void:
	var sim := _sim()
	var farm := TestUtil.player(sim)
	check(sim.dispatch({"type": "hireHelper", "farmId": P}).ok, "pomocnik")
	var o := _build(sim, "hutch")
	farm.helpers[0].rewir = [farm.coops[0].id, o.id]
	check(_remove(sim, o).ok)
	check_eq(farm.helpers[0].rewir, [farm.coops[0].id])
	sim.advance(1440)
