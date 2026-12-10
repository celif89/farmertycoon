# API godot/sim (z sygnatur src/sim)

Wygenerowane z eksportów JS. Nazwa funkcji = snake_case nazwy z JS, klasa = tabela w docs/GODOT.md.
Parametr `opts` = obiekt rozkładany w JS (`{ a, b } = {}`) – w GDScript słownik, czytany przez `opts.get("a", domyślna)`.

## AiAutomation  (src/sim/ai/automation.js → sim/ai/automation.gd)
- AiAutomation.can_round(data: Dictionary, farm, p)
- AiAutomation.ai_round(state: Dictionary, data: Dictionary, farm, exec, p)
- AiAutomation.ai_buy_devices(data: Dictionary, farm, exec, free, p)

## AiBranches  (src/sim/ai/branches.js → sim/ai/branches.gd)
- AiBranches.rung_order(state: Dictionary, data: Dictionary, farm, p)
- AiBranches.ai_branches_sell(state: Dictionary, data: Dictionary, farm, p, exec, at_market = false)
- AiBranches.ai_branches_daily(state: Dictionary, data: Dictionary, farm, p, exec, free)
- AiBranches.ai_branches_noon(state: Dictionary, data: Dictionary, farm, p, exec)

## AiController  (src/sim/ai/controller.js → sim/ai/controller.gd)
- AiController.profile_of(data: Dictionary, farm, override = null)
- AiController.ai_phases_at(state: Dictionary, data: Dictionary, farm, mod, profile)
- AiController.run_ai_phase(state: Dictionary, data: Dictionary, farm, phase, exec, profile_override)
- AiController.ai_event_decision(state: Dictionary, data: Dictionary, farm, act)

## AiFarming  (src/sim/ai/farming.js → sim/ai/farming.gd)
- AiFarming.farming_active(data: Dictionary, farm, p)
- AiFarming.ai_milking(state: Dictionary, data: Dictionary, farm, exec)
- AiFarming.care_livestock(state: Dictionary, data: Dictionary, farm, p, exec)
- AiFarming.invest_saving(state: Dictionary, data: Dictionary, farm, p)
- AiFarming.ai_farming_daily(state: Dictionary, data: Dictionary, farm, p, exec, free_cash)
- AiFarming.ai_accept_farm_order(state: Dictionary, data: Dictionary, farm, p, o)

## Animals  (src/sim/animals.js → sim/animals.gd)
- Animals.is_hen_sad(animal, data: Dictionary)
- Animals.is_coop_sick(coop, minute)
- Animals.has_rooster(farm, coop_id)
- Animals.daily_feed_need(data: Dictionary, farm, animal, season)
- Animals.feeder_capacity(data: Dictionary, farm, coop)
- Animals.age_lay_factor(data: Dictionary, animal)
- Animals.is_old(data: Dictionary, animal)
- Animals.is_coop_dirty(data: Dictionary, coop)
- Animals.is_coop_clean(data: Dictionary, coop)
- Animals.lay_chance(state: Dictionary, data: Dictionary, farm, hen, season)
- Animals.farm_minute(state: Dictionary, data: Dictionary, farm, ctx, events)
- Animals.hatch_eggs(state: Dictionary, data: Dictionary, farm, eggs, base_rate, coop_id, follow_mother_id, events, source = "broody")
- Animals.nursery_room(data: Dictionary, farm, coop)
- Animals.take_eggs_for_brooding(coop, max_v, opts: Dictionary = {})   # opts = { onlyFertileIfCandled = true } = {}
- Animals.max_brood_eggs(data: Dictionary, farm)
- Animals.start_brood(state: Dictionary, data: Dictionary, hen, eggs)
- Animals.farm_midnight(state: Dictionary, data: Dictionary, farm, ctx, events)

## Automation  (src/sim/automation.js → sim/automation.gd)
- Automation.device_def(data: Dictionary, id)
- Automation.place_kind(data: Dictionary, place)
- Automation.devices_for(data: Dictionary, kind)
- Automation.devices_of(farm, place)
- Automation.has_device(farm, place, id)
- Automation.auto_factor(data: Dictionary, auto, key)
- Automation.auto_moisture(data: Dictionary, auto)
- Automation.device_for(data: Dictionary, farm, place, task)
- Automation.work_places(data: Dictionary, farm)
- Automation.find_work_place(data: Dictionary, farm, id)
- Automation.automation_hourly(state: Dictionary, data: Dictionary, farm)
- Automation.automation_midnight(state: Dictionary, data: Dictionary, farm, events)
- Automation.fill_days(data: Dictionary, b)
- Automation.device_commands(state: Dictionary, data: Dictionary, farm, mod, plan_feed)
- Automation.helper_covered_places(farm)
- Automation.round_commands(state: Dictionary, data: Dictionary, farm, plan_feed, opts: Dictionary = {})   # opts = { skip = helperCoveredPlaces(farm) } = {}
- Automation.needs_round(state: Dictionary, data: Dictionary, farm)
- Automation.run_farm_round(state: Dictionary, data: Dictionary, farm, apply, plan_feed)
- Automation.attention_list(state: Dictionary, data: Dictionary, farm)
- Automation.action_kind(data: Dictionary, cmd)
- Automation.count_action(state: Dictionary, data: Dictionary, farm, cmd)
- Automation.routine_share(farm, from_day = null, to_day = null)   # fromDay = -Infinity (gdy null); toDay = Infinity (gdy null)
- Automation.handlers() -> Dictionary  # automationHandlers: { "typ": Callable } dla: buyDevice
- Automation.cmd_buy_device(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary

## Apiary  (src/sim/branches/apiary.js → sim/branches/apiary.gd)
- Apiary.queen_def(data: Dictionary, breed)
- Apiary.honey_item(data: Dictionary, type)
- Apiary.max_colonies(data: Dictionary, farm)
- Apiary.hive_slots(data: Dictionary, farm)
- Apiary.free_hive_slot(data: Dictionary, farm)
- Apiary.find_hive(farm, id)
- Apiary.create_colony(state: Dictionary, data: Dictionary, farm, slot, opts: Dictionary = {})   # opts = { strength = data.bees.colony.startStrength, queen = 'carnica', stores = 6, origin = 'bought' } = {}
- Apiary.record_queen_in_book(state: Dictionary, data: Dictionary, farm, breed)
- Apiary.hive_honey(h)
- Apiary.dominant_honey(data: Dictionary, h)
- Apiary.bloom_value(v, day_in_season)
- Apiary.forage_sources(state: Dictionary, data: Dictionary, farm, season = null, day_in_season = null)   # season = calendarOf(state.time.minute, data).season.id (gdy null); dayInSeason = calendarOf(state.time.minute - 1, data).dayInSeason (gdy null)
- Apiary.pollination_of(data: Dictionary, farm)
- Apiary.apiary_midnight(state: Dictionary, data: Dictionary, farm, events, yesterday = null)
- Apiary.start_swarm(state: Dictionary, data: Dictionary, farm, h, events)
- Apiary.debug_swarm(state: Dictionary, data: Dictionary, farm)
- Apiary.apiary_minute(state: Dictionary, data: Dictionary, farm, events)
- Apiary.harvest_hive(state: Dictionary, data: Dictionary, farm, h, opts: Dictionary)   # opts = { extractor }
- Apiary.honey_items(data: Dictionary)

## BranchCommands  (src/sim/branches/commands.js → sim/branches/commands.gd)
- BranchCommands.handlers() -> Dictionary  # branchHandlers: { "typ": Callable } dla: buyRabbit, sellRabbits, catchRabbit, collectScraps, buyColony, harvestHoney, feedBees, treatBees, setEntrance, inspectHive, waterBees, catchSwarm, replaceQueen, helperRefuse, repairRuin, plantTree, pruneTrees, pickFruit, stockStand, unstockStand, useSlugPellets
- BranchCommands.cmd_buy_rabbit(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_sell_rabbits(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_catch_rabbit(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_collect_scraps(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_buy_colony(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_harvest_honey(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_feed_bees(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_treat_bees(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_set_entrance(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_inspect_hive(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_water_bees(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_catch_swarm(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_replace_queen(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_helper_refuse(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_repair_ruin(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_plant_tree(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_prune_trees(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_pick_fruit(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_stock_stand(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_unstock_stand(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- BranchCommands.cmd_use_slug_pellets(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary

## Orchard  (src/sim/branches/orchard.js → sim/branches/orchard.gd)
- Orchard.tree_kind(data: Dictionary, kind)
- Orchard.find_tree(farm, id)
- Orchard.create_tree(state: Dictionary, data: Dictionary, farm, opts: Dictionary)   # opts = { kind, plotId, x, z, age = 0, old = false }
- Orchard.tree_potential(data: Dictionary, farm, t, year)
- Orchard.is_blooming(data: Dictionary, t, season)
- Orchard.is_ripe(t)
- Orchard.orchard_midnight(state: Dictionary, data: Dictionary, farm, events)
- Orchard.blossom_frost(state: Dictionary, data: Dictionary, farm, loss)
- Orchard.pick_fruit(state: Dictionary, data: Dictionary, farm, trees)

## Rabbits  (src/sim/branches/rabbits.js → sim/branches/rabbits.gd)
- Rabbits.rabbit_breed(data: Dictionary, breed)
- Rabbits.is_rabbit_hutch(data: Dictionary, b)
- Rabbits.rabbits_in(farm, building_id)
- Rabbits.all_rabbits(farm)
- Rabbits.rabbit_daily_need(data: Dictionary, farm, b)
- Rabbits.create_rabbit(state: Dictionary, data: Dictionary, farm, building_id, opts: Dictionary)   # opts = { breed, role = 'doe', sex = null, ageDays = null, origin = 'shop', motherId = null }
- Rabbits.record_rabbit_in_book(state: Dictionary, data: Dictionary, farm, breed)
- Rabbits.remove_rabbit(state: Dictionary, data: Dictionary, farm, a, reason, price = 0.0)
- Rabbits.is_crowded(data: Dictionary, farm, b)
- Rabbits.rabbit_value(data: Dictionary, a)
- Rabbits.rabbit_kg(data: Dictionary, a)
- Rabbits.rabbit_sale_price(state: Dictionary, data: Dictionary, farm, a, place)
- Rabbits.rabbits_midnight(state: Dictionary, data: Dictionary, farm, events)
- Rabbits.debug_kits(state: Dictionary, data: Dictionary, farm)
- Rabbits.hutch_for(data: Dictionary, farm)

## Village  (src/sim/branches/village.js → sim/branches/village.gd)
- Village.scraps_minute(state: Dictionary, data: Dictionary, farm, events)
- Village.stand_price(state: Dictionary, data: Dictionary, farm, item)
- Village.stand_minute(state: Dictionary, data: Dictionary, farm, events)
- Village.slugs_midnight(state: Dictionary, data: Dictionary, farm, yesterday, events)
- Village.use_slug_pellets(state: Dictionary, data: Dictionary, farm)

## Breeds  (src/sim/breeds.js → sim/breeds.gd)
- Breeds.breed_def(data: Dictionary, breed_id)
- Breeds.rarity_def(data: Dictionary, rarity_id)
- Breeds.rarity_of(data: Dictionary, breed_id)
- Breeds.rarity_rank(data: Dictionary, breed_id)
- Breeds.breeds_of_rarity(data: Dictionary, rarity_id)
- Breeds.egg_class_of(data: Dictionary, breed_id)
- Breeds.inherit_breed(state: Dictionary, data: Dictionary, farm, mother_breed, father_breed)
- Breeds.record_in_book(state: Dictionary, data: Dictionary, farm, breed_id)

## Capacity  (src/sim/capacity.js → sim/capacity.gd)
- Capacity.capacity_of(data: Dictionary, place)
- Capacity.occupants_of(farm, place)
- Capacity.used_places(farm, place)
- Capacity.reserved_places(data: Dictionary, farm, place)
- Capacity.young_per_birth(data: Dictionary, species)
- Capacity.free_places(data: Dictionary, farm, place)
- Capacity.room_now(data: Dictionary, farm, place)
- Capacity.fill_share(data: Dictionary, farm, place)
- Capacity.is_nearly_full(data: Dictionary, farm, place)
- Capacity.can_breed_in(data: Dictionary, farm, place, species)
- Capacity.animal_places(data: Dictionary, farm)
- Capacity.species_of_place(data: Dictionary, place)
- Capacity.enforce_capacity(state: Dictionary, data: Dictionary, farm, events = [])
- Capacity.crowd_warnings(data: Dictionary, farm, events = [])
- Capacity.find_place(farm, id)
- Capacity.is_coop_place(place)

## Commands  (src/sim/commands.js → sim/commands.gd)
- Commands.apply_command(state: Dictionary, data: Dictionary, command)
- Commands.handlers() -> Dictionary  # commandHandlers: { "typ": Callable } dla: collectEggs, fillFeeder, refillWater, cleanCoop, sell, buy, buyHen, buyRooster, sellAnimal, moveAnimal, buyUpgrade, candleEggs, setForHatching, upgradeCoop, buildCoop, buyPlot, placeBid, acceptOrder, fulfillOrder, collectorTrade, learnSkill, buyRung, payDebt, eventChoice, setDifficulty
- Commands.cmd_collect_eggs(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_fill_feeder(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_refill_water(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_clean_coop(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_sell(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_buy(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_buy_hen(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_buy_rooster(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_sell_animal(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_move_animal(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_buy_upgrade(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_candle_eggs(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_set_for_hatching(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_upgrade_coop(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_build_coop(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_buy_plot(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_place_bid(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_accept_order(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_fulfill_order(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_collector_trade(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_learn_skill(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_buy_rung(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_pay_debt(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_event_choice(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Commands.cmd_set_difficulty(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary

## SimData  (src/sim/data.js → sim/data.gd)
- SimData.clone_data(data = null)   # data = gameData (gdy null)

## Economy  (src/sim/economy.js → sim/economy.gd)
- Economy.round_money(value)
- Economy.get_price(state: Dictionary, data: Dictionary, place_id = null, item = null, farm_id = null, side = null)
- Economy.build_price(data: Dictionary, farm, base_cost)
- Economy.add_cash(farm, amount)
- Economy.can_spend(data: Dictionary, farm, amount, opts: Dictionary = {})   # opts = { credit = false } = {}
- Economy.spend(farm, amount, category = "other")
- Economy.earn(farm, amount, category = "other")

## BranchEvents  (src/sim/events/branches.js → sim/events/branches.gd)
- BranchEvents.branch_requirement(state: Dictionary, data: Dictionary, def, farm)
- BranchEvents.branch_chance(state: Dictionary, data: Dictionary, def_id, farm, c)
- BranchEvents.fire_branch(state: Dictionary, data: Dictionary, item, events, ctx)
- BranchEvents.branch_minute(state: Dictionary, data: Dictionary, act, events, log)
- BranchEvents.expire_branch(state: Dictionary, data: Dictionary, act, events, farm)
- BranchEvents.resolve_branch(state: Dictionary, data: Dictionary, farm, act, choice, events)

## Events  (src/sim/events/index.js → sim/events/events.gd)
- Events.fill_text(text, vars)
- Events.events_midnight(state: Dictionary, data: Dictionary, events)
- Events.events_minute(state: Dictionary, data: Dictionary, events, ai_decide)
- Events.force_event(state: Dictionary, data: Dictionary, def_id = null, farm_id = null, events = [])
- Events.resolve_event(state: Dictionary, data: Dictionary, farm, event_id, choice, events)

## FarmCommands  (src/sim/farming/commands.js → sim/farming/commands.gd)
- FarmCommands.garden_bed_count(farm)
- FarmCommands.garden_bed_limit(data: Dictionary, farm)
- FarmCommands.note_sold(data: Dictionary, farm, item, qty)
- FarmCommands.income_category(data: Dictionary, item)
- FarmCommands.sell_produce(state: Dictionary, data: Dictionary, farm, opts: Dictionary)   # opts = { place, item, qty }
- FarmCommands.buy_supplies(state: Dictionary, data: Dictionary, farm, opts: Dictionary)   # opts = { item, qty, place = 'shop' }
- FarmCommands.take_milk_for_order(farm, liters)
- FarmCommands.handlers() -> Dictionary  # farmingHandlers: { "typ": Callable } dla: buildBed, layoutField, removeBed, fieldWork, cancelWork, setMeadow, mow, build, upgradeBuilding, buyLivestock, sellLivestock, moveLivestock, feedTrough, waterBuilding, cleanBuilding, milk, breedAnimal, setDairyReserve, vetLivestock, millFeed, buyMachine, repairTractor, rentCombine, hireHelper, fireHelper, setHelperTasks, setHelperWage, buyInsurance
- FarmCommands.cmd_build_bed(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_layout_field(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_remove_bed(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_field_work(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_cancel_work(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_set_meadow(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_mow(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_build(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_upgrade_building(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_buy_livestock(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_sell_livestock(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_move_livestock(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_feed_trough(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_water_building(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_clean_building(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_milk(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_breed_animal(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_set_dairy_reserve(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_vet_livestock(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_mill_feed(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_buy_machine(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_repair_tractor(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_rent_combine(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_hire_helper(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_fire_helper(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_set_helper_tasks(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_set_helper_wage(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- FarmCommands.cmd_buy_insurance(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary

## Fields  (src/sim/farming/fields.js → sim/farming/fields.gd)
- Fields.crop_def(data: Dictionary, crop_id)
- Fields.bed_size(data: Dictionary, bed)
- Fields.bed_area_factor(data: Dictionary, bed)
- Fields.seed_cost_for(data: Dictionary, bed, crop_id)
- Fields.bed_blooming(data: Dictionary, bed)
- Fields.create_bed(state: Dictionary, data: Dictionary, plot_id, x, z, opts = {})
- Fields.find_bed(farm, bed_id)
- Fields.bed_phase(data: Dictionary, bed)
- Fields.is_ready(bed)
- Fields.can_work_fields(state: Dictionary, data: Dictionary, minute = null)   # minute = state.time.minute (gdy null)
- Fields.can_sow(state: Dictionary, data: Dictionary, crop_id, minute = null, bed = null)   # minute = state.time.minute (gdy null)
- Fields.can_work_bed(state: Dictionary, data: Dictionary, bed, minute = null)   # minute = state.time.minute (gdy null)
- Fields.estimate_ready_day(state: Dictionary, data: Dictionary, crop_id, from_day = null, growth = 0.0)   # fromDay = dayOf(state.time.minute, data) (gdy null)
- Fields.beds_midnight(state: Dictionary, data: Dictionary, farm, yesterday, events)
- Fields.damage_beds(state: Dictionary, data: Dictionary, farm, range_v, filter, param_name = null)
- Fields.expected_yield(state: Dictionary, data: Dictionary, farm, bed)
- Fields.harvest_bed(state: Dictionary, data: Dictionary, farm, bed)
- Fields.plow_bed(bed)
- Fields.sow_bed(state: Dictionary, data: Dictionary, bed, crop_id)
- Fields.fertilize_bed(state: Dictionary, data: Dictionary, bed, kind)
- Fields.weed_bed(bed)
- Fields.meadow_area(state: Dictionary, data: Dictionary, farm, plot_id)
- Fields.find_meadow(farm, plot_id)
- Fields.pasture_available(state: Dictionary, data: Dictionary, farm)
- Fields.meadows_midnight(state: Dictionary, data: Dictionary, farm)
- Fields.graze_meadows(state: Dictionary, data: Dictionary, farm, cows)
- Fields.mow_yield(state: Dictionary, data: Dictionary, farm, meadow)
- Fields.can_mow(state: Dictionary, data: Dictionary, farm, meadow)
- Fields.bed_layout(state: Dictionary, data: Dictionary, farm, plot_id, can_place_fn)

## Herd  (src/sim/farming/herd.js → sim/farming/herd.gd)
- Herd.herd_meadow(farm)
- Herd.herd_hours(state: Dictionary, data: Dictionary, minute = null)   # minute = state.time.minute (gdy null)
- Herd.wanted_place(state: Dictionary, data: Dictionary, farm, a, opts: Dictionary = {})   # opts = { tripHours = 0, motherPlace = null } = {}
- Herd.trip_minutes(state: Dictionary, data: Dictionary, farm, a, from, to, meadow, slot)
- Herd.reset_place(a)
- Herd.herd_minute(state: Dictionary, data: Dictionary, farm, events)
- Herd.herd_counts(farm, building_id)

## Livestock  (src/sim/farming/livestock.js → sim/farming/livestock.gd)
- Livestock.beast_breed(data: Dictionary, breed)
- Livestock.rarity_rank_of(data: Dictionary, breed)
- Livestock.building_def(data: Dictionary, b)
- Livestock.find_building(farm, id)
- Livestock.find_beast(farm, id)
- Livestock.beasts_in(farm, building_id)
- Livestock.occupancy(farm, building_id)
- Livestock.has_room(data: Dictionary, farm, b)
- Livestock.species_of(data: Dictionary, type)
- Livestock.feeds_of(data: Dictionary, species)
- Livestock.shed_for(data: Dictionary, farm, species)
- Livestock.is_lactating(a)
- Livestock.is_beast_sick(state: Dictionary, a)
- Livestock.create_beast(state: Dictionary, data: Dictionary, farm, building_id, opts: Dictionary)   # opts = { species, role, breed, ageDays = 0, weight = null, origin = 'town', motherId = null, sex = null }
- Livestock.record_beast_in_book(state: Dictionary, data: Dictionary, farm, breed)
- Livestock.remove_beast(state: Dictionary, data: Dictionary, farm, a, reason, price = 0.0)
- Livestock.add_to_trough(data: Dictionary, b, species, item, qty)
- Livestock.trough_capacity(data: Dictionary, b)
- Livestock.daily_need(data: Dictionary, farm, b)
- Livestock.livestock_midnight(state: Dictionary, data: Dictionary, farm, events)
- Livestock.milking_window(state: Dictionary, data: Dictionary, minute = null)   # minute = state.time.minute (gdy null)
- Livestock.milk_building(state: Dictionary, data: Dictionary, farm, b)
- Livestock.add_milk(state: Dictionary, farm, liters, q = 1.0)
- Livestock.take_milk(farm, liters)
- Livestock.spoil_milk(state: Dictionary, data: Dictionary, farm)
- Livestock.beast_value(data: Dictionary, a, state = null)
- Livestock.beast_sale_price(state: Dictionary, data: Dictionary, a)
- Livestock.breeding_paused(farm, b, events)

## Machines  (src/sim/farming/machines.js → sim/farming/machines.gd)
- Machines.create_machines_state()
- Machines.has_tractor(farm)
- Machines.has_tool(farm, tool_v)
- Machines.tractor_ready(state: Dictionary, farm)
- Machines.tractor_def(data: Dictionary, farm)
- Machines.fuel_need(data: Dictionary, farm, base)
- Machines.roll_breakdown(state: Dictionary, data: Dictionary, farm)
- Machines.machines_value(data: Dictionary, farm)

## Records  (src/sim/farming/records.js → sim/farming/records.gd)
- Records.register_beast(state: Dictionary, data: Dictionary, farm, a)
- Records.update_beast_card(state: Dictionary, farm, a)
- Records.beast_award(state: Dictionary, data: Dictionary, farm, id, text)
- Records.beast_gone(state: Dictionary, data: Dictionary, farm, a, reason, price = 0.0)

## Storage  (src/sim/farming/storage.js → sim/farming/storage.gd)
- Storage.store_group_of(data: Dictionary, item)
- Storage.unit_size(data: Dictionary, item)
- Storage.store_capacity(data: Dictionary, farm, group)
- Storage.store_used(data: Dictionary, farm, group)
- Storage.store_room(data: Dictionary, farm, item)
- Storage.has_building(farm, type)
- Storage.quick_sale_price(state: Dictionary, data: Dictionary, item)
- Storage.add_pumpkins(farm, weights)
- Storage.take_pumpkins(farm, n)
- Storage.take_item(farm, item, qty)
- Storage.store_harvest(state: Dictionary, data: Dictionary, farm, item, qty, extra = {})
- Storage.storage_midnight(state: Dictionary, data: Dictionary, farm, opts: Dictionary)   # opts = { rainy }
- Storage.millable_bags(data: Dictionary, farm)

## FarmTick  (src/sim/farming/tick.js → sim/farming/tick.gd)
- FarmTick.is_insured(state: Dictionary, data: Dictionary, farm)
- FarmTick.weather_damage(state: Dictionary, data: Dictionary, farm, kind)
- FarmTick.farming_midnight(state: Dictionary, data: Dictionary, events)
- FarmTick.farming_minute(state: Dictionary, data: Dictionary, events, mod)

## Town  (src/sim/farming/town.js → sim/farming/town.gd)
- Town.create_town_state(data: Dictionary)
- Town.is_town_open(state: Dictionary, data: Dictionary, minute = null)   # minute = state.time.minute (gdy null)
- Town.grain_price(state: Dictionary, data: Dictionary, item, minute = null)   # minute = state.time.minute (gdy null)
- Town.sell_grain(state: Dictionary, data: Dictionary, farm, item, qty)
- Town.town_midnight(state: Dictionary, data: Dictionary)
- Town.dairy_price(state: Dictionary, data: Dictionary)
- Town.dairy_truck(state: Dictionary, data: Dictionary, events)

## Weather  (src/sim/farming/weather.js → sim/farming/weather.gd)
- Weather.create_weather_state()
- Weather.ensure_weather(state: Dictionary, data: Dictionary)
- Weather.weather_midnight(state: Dictionary, data: Dictionary, events)
- Weather.today_weather(state: Dictionary)
- Weather.weather_def(data: Dictionary, type)
- Weather.forecast_accuracy(data: Dictionary, farm, k)
- Weather.forecast_for(state: Dictionary, data: Dictionary, farm)
- Weather.is_rainy(data: Dictionary, type)

## Work  (src/sim/farming/work.js → sim/farming/work.gd)
- Work.create_work_state()
- Work.machine_tool(data: Dictionary, action, bed)
- Work.work_duration(state: Dictionary, data: Dictionary, farm, action, method, target)
- Work.bed_task(farm, bed_id)
- Work.check_bed_action(state: Dictionary, data: Dictionary, bed, action, opts: Dictionary = {})   # opts = { crop } = {}
- Work.workers_now(state: Dictionary, data: Dictionary, farm)
- Work.work_minute(state: Dictionary, data: Dictionary, farm, events)
- Work.finish_task(state: Dictionary, data: Dictionary, farm, t, w, events)
- Work.enqueue_task(state: Dictionary, data: Dictionary, farm, opts: Dictionary)   # opts = { action, method, bedId = null, plotId = null, crop = null, fert = null, targetFarmId = null, area = 0, bed = null, service = null, paid = 0 }
- Work.drive_speed(data: Dictionary, farm)
- Work.tractor_at(state: Dictionary, data: Dictionary, farm)
- Work.drive_route(state: Dictionary, data: Dictionary, farm, t, from = null)   # from = t.from (gdy null)

## Goals  (src/sim/goals.js → sim/goals.gd)
- Goals.goal_list(data: Dictionary, farm)
- Goals.current_goal(farm, data: Dictionary)
- Goals.goal_value(state: Dictionary, data: Dictionary, farm, goal)
- Goals.goal_progress(state: Dictionary, data: Dictionary, farm, goal = null)   # goal = currentGoal(farm, data) (gdy null)
- Goals.update_goals(state: Dictionary, data: Dictionary)

## Goods  (src/sim/goods.js → sim/goods.gd)
- Goods.trade_def(data: Dictionary, item)
- Goods.market_def(data: Dictionary, item)
- Goods.trade_goods(data: Dictionary)
- Goods.market_goods(data: Dictionary)
- Goods.animal_good(data: Dictionary, item)
- Goods.empty_stall()
- Goods.stall_qty(farm, item)
- Goods.stall_total(farm)
- Goods.stall_price_of(farm, item)

## Gossip  (src/sim/gossip.js → sim/gossip.gd)
- Gossip.gossip_candidates(state: Dictionary, data: Dictionary)
- Gossip.update_gossip(state: Dictionary, data: Dictionary)

## Helpers  (src/sim/helpers.js → sim/helpers.gd)
- Helpers.helper_candidates(state: Dictionary, data: Dictionary)
- Helpers.helper_slots(data: Dictionary, farm)
- Helpers.avg_skill(h)
- Helpers.expected_wage(data: Dictionary, h)
- Helpers.helper_wage(data: Dictionary, h)
- Helpers.find_helper(farm, name)
- Helpers.candidate_skills(state: Dictionary, data: Dictionary, name)
- Helpers.create_helper(state: Dictionary, data: Dictionary, name, farm = null)
- Helpers.helper_midnight(state: Dictionary, data: Dictionary, farm, events, pay)
- Helpers.feed_plan(data: Dictionary, farm, b, days = 1.3)
- Helpers.is_beekeeper(data: Dictionary, h)
- Helpers.helper_hours(data: Dictionary, h)
- Helpers.helper_works_at(data: Dictionary, h, hour)
- Helpers.helper_capacity(data: Dictionary, h)
- Helpers.template_plan(data: Dictionary, farm, template_id)
- Helpers.normalize_helper(data: Dictionary, farm, h)
- Helpers.adopt_new_places(data: Dictionary, farm, h)
- Helpers.helper_round(state: Dictionary, data: Dictionary, farm)
- Helpers.helper_load(state: Dictionary, data: Dictionary, farm, h)
- Helpers.sync_helper_places(data: Dictionary, farm)
- Helpers.helper_now(state: Dictionary, data: Dictionary, farm, h)
- Helpers.helper_learn(data: Dictionary, farm, name, area)
- Helpers.machine_round(state: Dictionary, data: Dictionary, farm, mod)

## Holding  (src/sim/holding.js → sim/holding.gd)
- Holding.holding_species(entry)
- Holding.holding_price(state: Dictionary, data: Dictionary, farm, entry)
- Holding.handlers() -> Dictionary  # holdingHandlers: { "typ": Callable } dla: holdingSell, holdingPlace, setBreeding
- Holding.cmd_holding_sell(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Holding.cmd_holding_place(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Holding.cmd_set_breeding(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary

## Land  (src/sim/land.js → sim/land.gd)
- Land.create_land_state()
- Land.plot_def(data: Dictionary, plot_id)
- Land.plot_area(data: Dictionary, plot_id)
- Land.plot_price(data: Dictionary, plot_id)
- Land.plot_owner(state: Dictionary, plot_id)
- Land.farm_plots(state: Dictionary, farm)
- Land.plots_for_sale(state: Dictionary, data: Dictionary)
- Land.rotate_point(dx, dz, rot)
- Land.rotate_rect(rect, x, z, rot)
- Land.coop_footprint(data: Dictionary, level, x, z, rot)
- Land.kind_footprint(data: Dictionary, kind, level, x, z, rot)
- Land.occupied_rects(state: Dictionary, data: Dictionary, plot_id = null, ignore_id = null)
- Land.can_place(state: Dictionary, data: Dictionary, farm, opts: Dictionary)   # opts = { plotId, x, z, rot = 0, level = 1, ignoreCoopId = null, ignoreId = null, kind = 'coop' }
- Land.find_garden_spot(state: Dictionary, data: Dictionary, farm)
- Land.find_free_spot(state: Dictionary, data: Dictionary, farm, level = 1.0, kind = "coop", opts: Dictionary = {})   # opts = { plots = null } = {}
- Land.auction_min_bid(state: Dictionary, data: Dictionary)
- Land.land_midnight(state: Dictionary, data: Dictionary, events)
- Land.land_minute(state: Dictionary, data: Dictionary, events, pay)

## Market  (src/sim/market.js → sim/market.gd)
- Market.create_market_state(data: Dictionary)
- Market.fresh_market_item(data: Dictionary, id)
- Market.seasonal_price_factor(data: Dictionary, minute, item = "egg")
- Market.seasonal_demand_factor(data: Dictionary, minute)
- Market.market_price(state: Dictionary, data: Dictionary, item, minute = null)   # minute = state.time.minute (gdy null)
- Market.is_market_day(state: Dictionary, data: Dictionary, day = null)   # day = dayOf(state.time.minute, data) (gdy null)
- Market.market_hours(state: Dictionary, data: Dictionary, day = null)   # day = dayOf(state.time.minute, data) (gdy null)
- Market.is_market_open(state: Dictionary)
- Market.next_market_day(state: Dictionary, data: Dictionary)
- Market.forecast_price(state: Dictionary, data: Dictionary, item)
- Market.shop_egg_room(state: Dictionary, data: Dictionary, farm)
- Market.shop_farm_limit(data: Dictionary, farm)
- Market.record_shop_eggs(state: Dictionary, farm, qty)
- Market.market_midnight(state: Dictionary, data: Dictionary)
- Market.market_clock(state: Dictionary, data: Dictionary, events, hooks = {})
- Market.return_stall(farm, events = [], item = null)
- Market.stall_ask(state: Dictionary, data: Dictionary, farm, item = "egg")
- Market.market_tick(state: Dictionary, data: Dictionary, events, on_sale)

## NavAnimals  (src/sim/nav/animals.js → sim/nav/animals.gd)
- NavAnimals.slot_of(farm, a)
- NavAnimals.place_point(data: Dictionary, site, place, slot, meadow_plot_id)
- NavAnimals.animal_route(state: Dictionary, data: Dictionary, farm, a, from, to, meadow_plot_id = null, slot_in = null)

## NavGeom  (src/sim/nav/geom.js → sim/nav/geom.gd)
- NavGeom.poly_length(pts)
- NavGeom.dedupe(pts, eps = 0.05)
- NavGeom.smooth_corners(points, radius, step = 0.7)
- NavGeom.measure(points, opts: Dictionary = {})   # opts = { turnSlow = 0 } = {}
- NavGeom.point_at(m, f, by_cost = true)
- NavGeom.point_at_distance(m, s)
- NavGeom.segment_hits_rect(a, b, r)
- NavGeom.segments_cross(a, b, c, d)
- NavGeom.dist_to_segment(p, a, b)
- NavGeom.dist(a, b = null)
- NavGeom.in_rect(p, r, pad = 0.0)
- NavGeom.grow(r, pad)

## NavRoads  (src/sim/nav/roads.js → sim/nav/roads.gd)
- NavRoads.road_graph(data: Dictionary)
- NavRoads.road_path(data: Dictionary, from, to)
- NavRoads.node_point(data: Dictionary, id)
- NavRoads.road_chains(data: Dictionary)
- NavRoads.nearest_road(data: Dictionary, p)
- NavRoads.road_width(data: Dictionary, kind)

## NavRoutes  (src/sim/nav/routes.js → sim/nav/routes.gd)
- NavRoutes.profile(data: Dictionary, mode)
- NavRoutes.plan_route(state: Dictionary, data: Dictionary, from_in, to_in, opts: Dictionary = {})   # opts = { mode = 'vehicle', ignore = [] } = {}
- NavRoutes.measured_route(state: Dictionary, data: Dictionary, from, to, opts)
- NavRoutes.route_minutes(m, speed)
- NavRoutes.locate(data: Dictionary, p)

## NavSites  (src/sim/nav/sites.js → sim/nav/sites.gd)
- NavSites.building_level(data: Dictionary, b)
- NavSites.shed_site(data: Dictionary, b)
- NavSites.gate_side(plot)
- NavSites.plot_gate(data: Dictionary, plot_id)
- NavSites.plot_fence(data: Dictionary, plot_id)
- NavSites.free_spot_near_gate(state: Dictionary, data: Dictionary, plot_id, clearance = 1.6, prefer = null)   # prefer = { x: 4.5, along: 4 } (gdy null)
- NavSites.park_spot(state: Dictionary, data: Dictionary, farm)
- NavSites.work_area(data: Dictionary, owner, task)
- NavSites.serpentine_path(area)
- NavSites.meadow_spot(data: Dictionary, plot_id, i = 0.0, n = 1.0)

## NavYard  (src/sim/nav/yard.js → sim/nav/yard.gd)
- NavYard.yard_obstacles(state: Dictionary, data: Dictionary, plot_id, ignore = [])
- NavYard.plan_yard(plot_rect, obstacles, a, b, pad = null)   # pad = () => 0.4 (gdy null)

## Orders  (src/sim/orders.js → sim/orders.gd)
- Orders.create_order(state: Dictionary, data: Dictionary, t)
- Orders.orders_tick(state: Dictionary, data: Dictionary, events, mod)
- Orders.animals_for_order(data: Dictionary, farm, order)
- Orders.can_fulfill(data: Dictionary, farm, order)
- Orders.take_produce(farm, item, qty)
- Orders.can_do_service(farm, order)
- Orders.complete_order(state: Dictionary, data: Dictionary, farm, o, events)
- Orders.service_task_done(state: Dictionary, data: Dictionary, farm, order_id, events)

## Params  (src/sim/params.js → sim/params.gd)
- Params.param(data: Dictionary, farm = null, name = null, base = 0.0)
- Params.difficulty_param(state: Dictionary, name)
- Params.resolve_difficulty(data: Dictionary, level = null, custom = null)   # level = data.difficulty.default (gdy null)

## Progression  (src/sim/progression.js → sim/progression.gd)
- Progression.xp_for_next_level(data: Dictionary, level)
- Progression.total_xp_for_level(data: Dictionary, level)
- Progression.level_progress(data: Dictionary, farm)
- Progression.unlock_level(data: Dictionary, feature)
- Progression.rung_def(data: Dictionary, id)
- Progression.rungs_for(data: Dictionary, feature)
- Progression.owns_rung(farm, id)
- Progression.is_unlocked(data: Dictionary, farm, feature)
- Progression.unlock_hint(data: Dictionary, feature)
- Progression.can_buy_rung(data: Dictionary, farm, id)
- Progression.legacy_rungs(data: Dictionary, level)
- Progression.set_legacy_level(data: Dictionary, farm, level)
- Progression.create_development(start = "kurnik", free_rungs = [])
- Progression.rung_unlock_names(data: Dictionary, id)
- Progression.unlocks_at(data: Dictionary, level)
- Progression.add_xp(data: Dictionary, farm, reason, qty = 1.0, events = [])
- Progression.add_xp_raw(data: Dictionary, farm, amount, reason, events = [])
- Progression.mark_first(data: Dictionary, farm, key, events = [])
- Progression.skill_node(data: Dictionary, id)
- Progression.can_learn_skill(data: Dictionary, farm, id)

## Ranking  (src/sim/ranking.js → sim/ranking.gd)
- Ranking.animal_value(data: Dictionary, animal)
- Ranking.farm_wealth(data: Dictionary, farm, state = null)
- Ranking.ranking(state: Dictionary, data: Dictionary)
- Ranking.rank_of(state: Dictionary, data: Dictionary, farm_id)

## SimRng  (src/sim/rng.js → sim/rng.gd)
- SimRng.random(state: Dictionary)
- SimRng.random_int(state: Dictionary, min_v, max_v = null)
- SimRng.pick(state: Dictionary, array)
- SimRng.seed_to_uint32(seed)

## Rules  (src/sim/rules.js → sim/rules.gd)
- Rules.step_minute(state: Dictionary, data: Dictionary, ai_decide)

## SaveGame  (src/sim/save.js → sim/save.gd)
- SaveGame.serialize_save(state: Dictionary, extra = {})
- SaveGame.deserialize_save(text, data: Dictionary)
- SaveGame.migrate_v1to_v2(save, data: Dictionary)
- SaveGame.migrate_v2to_v3(save, data: Dictionary)
- SaveGame.migrate_v3to_v4(save, data: Dictionary)
- SaveGame.migrate_v4to_v5(save)
- SaveGame.migrate_v5to_v6(save, data: Dictionary)
- SaveGame.migrate_v6to_v7(save)
- SaveGame.migrate_v7to_v8(save, data: Dictionary)

## Scenarios  (src/sim/scenarios.js → sim/scenarios.gd)
- Scenarios.scenario_def(data: Dictionary, id)
- Scenarios.apply_scenario_world(data: Dictionary, world, def)
- Scenarios.create_scenario_state(state: Dictionary, data: Dictionary, id, farm)
- Scenarios.scenario_forbids_branch(state: Dictionary, data: Dictionary, branch_id)
- Scenarios.debt_due(state: Dictionary, data: Dictionary)
- Scenarios.next_installment(state: Dictionary, data: Dictionary)
- Scenarios.pay_debt(state: Dictionary, data: Dictionary, farm, amount)
- Scenarios.debt_reserve(state: Dictionary, data: Dictionary, farm)
- Scenarios.scenario_goal_value(state: Dictionary, data: Dictionary, farm, goal)
- Scenarios.scenario_tick(state: Dictionary, data: Dictionary, events)
- Scenarios.force_scenario_end(state: Dictionary, data: Dictionary, result)
- Scenarios.scenario_status(state: Dictionary, data: Dictionary)
- Scenarios.unlocked_scenarios(data: Dictionary, progress = {})

## Simulation  (src/sim/simulation.js → sim/simulation.gd)

## Starts  (src/sim/starts.js → sim/starts.gd)
- Starts.start_def(data: Dictionary, id)
- Starts.place_start_building(state: Dictionary, data: Dictionary, farm, kind, spot = null)
- Starts.apply_start(state: Dictionary, data: Dictionary, farm = null, start_id = null, opts = {})
- Starts.apply_world_to_farm(state: Dictionary, data: Dictionary, farm = null, world = null)
- Starts.ruin_repair_price(data: Dictionary, feature)
- Starts.apply_scenario_setup(state: Dictionary, data: Dictionary, farm, def)

## SimState  (src/sim/state.js → sim/state.gd)
- SimState.next_id(state: Dictionary, prefix)
- SimState.find_farm(state: Dictionary, farm_id)
- SimState.player_farm(state: Dictionary)
- SimState.find_coop(farm, coop_id)
- SimState.locate_coop(state: Dictionary, coop_id)
- SimState.find_animal(farm, animal_id)
- SimState.coop_animals(farm, coop_id)
- SimState.adult_hens(farm, coop_id)
- SimState.coop_level_def(data: Dictionary, coop)
- SimState.coop_occupancy(farm, coop_id)
- SimState.coop_has_room(farm, coop, data: Dictionary)
- SimState.total_capacity(farm, data: Dictionary)
- SimState.roosters_in(farm, coop_id)
- SimState.create_animal(state: Dictionary, data: Dictionary, farm, coop_id, opts: Dictionary = {})   # opts = { sex = 'hen', stage = 'adult', ageDays = data.balance.hens.boughtAgeDays, motherId = null, fatherId = null, breed = null, origin = 'shop' } = {}
- SimState.count_loss(farm, reason)
- SimState.remove_animal(state: Dictionary, data: Dictionary, farm, animal, reason, price = 0.0)
- SimState.grow_up_chick(state: Dictionary, data: Dictionary, farm, chick)
- SimState.create_coop(state: Dictionary, plot_id, x, z, rot = 0.0, level = 1.0)
- SimState.empty_inventory()
- SimState.farming_fields()
- SimState.stage5_farm_fields()
- SimState.stage51_farm_fields()
- SimState.stage51_state_fields()
- SimState.stage5_state_fields()
- SimState.create_farm(state: Dictionary, data: Dictionary, opts: Dictionary)   # opts = { id, name, owner, ownerShort, ownerType, profile = null, color, plotId, cash, feed = 3 }
- SimState.schedule_lay_time(state: Dictionary, data: Dictionary, hen, season)
- SimState.create_new_game(data: Dictionary, options = {})

## Stats  (src/sim/stats.js → sim/stats.gd)
- Stats.create_stats_state()
- Stats.record_stat(state: Dictionary, data: Dictionary, farm, id, amount = 1.0)
- Stats.record_best(state: Dictionary, data: Dictionary, farm, id, value, label = "")
- Stats.register_animal(state: Dictionary, data: Dictionary, farm, a)
- Stats.update_animal_card(state: Dictionary, farm, a)
- Stats.animal_laid_egg(state: Dictionary, data: Dictionary, farm, hen)
- Stats.animal_offspring(state: Dictionary, farm, parent_id)
- Stats.animal_award(state: Dictionary, data: Dictionary, farm, animal_id, text)
- Stats.animal_gone(state: Dictionary, data: Dictionary, farm, a, reason, price = 0.0)
- Stats.daily_snapshot(state: Dictionary, data: Dictionary, farm, opts: Dictionary)   # opts = { wealth, rank }
- Stats.category_revealed(state: Dictionary, data: Dictionary, category_id)

## GameTime  (src/sim/time.js → sim/time.gd)
- GameTime.minutes_per_day(data: Dictionary)
- GameTime.day_of(minute, data: Dictionary)
- GameTime.minute_of_day(minute, data: Dictionary)
- GameTime.hour_of(minute, data: Dictionary)
- GameTime.format_clock(minute, data: Dictionary)
- GameTime.calendar_of(minute, data: Dictionary)
- GameTime.season_of(minute, data: Dictionary)
- GameTime.days_per_year(data: Dictionary)
- GameTime.is_daytime_for_hens(minute, data: Dictionary)
- GameTime.day_start_minute(day, data: Dictionary)

## Trade  (src/sim/trade.js → sim/trade.gd)
- Trade.animals_for_sale(data: Dictionary, farm, item)
- Trade.trade_income_category(data: Dictionary, item)
- Trade.stock_of(data: Dictionary, farm, item)
- Trade.skup_price(state: Dictionary, data: Dictionary, farm, item, animal = null)
- Trade.reference_price(state: Dictionary, data: Dictionary, farm, item)
- Trade.sell_to_skup(state: Dictionary, data: Dictionary, farm, item, qty, opts: Dictionary = {})   # opts = { fee = 0, auto = false } = {}
- Trade.list_on_stall(state: Dictionary, data: Dictionary, farm, item, qty)
- Trade.settle_market_sale(state: Dictionary, data: Dictionary, farm, item, rec, events)
- Trade.auto_sell_by_helper(farm)
- Trade.auto_sell_tick(state: Dictionary, data: Dictionary, events, mod)
- Trade.trade_rows(state: Dictionary, data: Dictionary, farm)
- Trade.handlers() -> Dictionary  # tradeHandlers: { "typ": Callable } dla: skupSell, marketList, marketSetPrice, marketWithdraw, setAutoSell
- Trade.cmd_skup_sell(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Trade.cmd_market_list(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Trade.cmd_market_set_price(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Trade.cmd_market_withdraw(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary
- Trade.cmd_set_auto_sell(state: Dictionary, data: Dictionary, farm: Dictionary, cmd: Dictionary) -> Dictionary

## Worldgen  (src/sim/worldgen.js → sim/worldgen.gd)
- Worldgen.normalize_code(data: Dictionary, code)
- Worldgen.code_from_number(data: Dictionary, n)
- Worldgen.code_to_seed(data: Dictionary, code)
- Worldgen.world_forage(data: Dictionary, world, season)
- Worldgen.is_playable(data: Dictionary, world, start)
- Worldgen.generate_world(data: Dictionary, code, opts: Dictionary = {})   # opts = { start = 'kurnik' } = {}
- Worldgen.world_mods(data: Dictionary, world)
- Worldgen.describe_world(data: Dictionary, world)
- Worldgen.year_gossip(data: Dictionary, world, rs)
- Worldgen.year_weather_factor(data: Dictionary, world, type)
- Worldgen.year_factor(data: Dictionary, world, key)
- Worldgen.village_likes(data: Dictionary, world, category)
