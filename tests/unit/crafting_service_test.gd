extends TestCase
## CraftingService (F-8, docs/09 §14.33): making things from what a player
## carries. The shipped recipes are used on purpose. The recipes themselves:
## crafting_rules_test.gd. Network: tests/integration/crafting_net_test.gd.

const TICK: float = 0.05
const SPAWN: Vector3 = Vector3(5.5, 0.0, 5.5)
const FIRE_TILE: Vector2i = Vector2i(6, 5)
const BENCH_TILE: Vector2i = Vector2i(4, 5)
const BAT: String = "melee_wooden_bat"
const NAIL_BAT: String = "melee_nail_bat"
const HATCHET: String = "melee_hatchet"
const GUN: String = "gun_k17_service"
const ATTACHMENT: String = "att_ext_mag_pistol"
const DISMANTLE: String = "dismantle_gun"
const JUNK: String = "dev_melee_pipe"
## Everything else a player can do with its hands; each starts one of them.
const OTHER_WORK: PackedStringArray = ["cook", "search", "trade", "reload", "fit", "swing", "shoot", "throw"]

var _config: CompositionConfig = null
var _world: ServerWorld = null
var _crafting: CraftingService = null
var _alice: PlayerState = null
var _bob: PlayerState = null


func before_each() -> void:
	GameLogger.set_capture(true)
	# from_defaults() hands out shared cached resources: replace, never edit.
	_config = CompositionConfig.from_defaults()
	_config.gameplay = GameplaySettings.new()
	_config.gameplay.world_half_extent_m = 50.0
	_config.gameplay.player_spawn_position = SPAWN
	_config.clock = WorldClockSettings.new()
	_config.survival = SurvivalSettings.new()
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.building = BuildingSettings.new()
	_start()


func after_each() -> void:
	GameLogger.set_capture(false)


func _start() -> void:
	_world = ServerComposition.create_world("crafting_world", _config)
	_world.seed_new_world(DevWorldSeed.new())
	_crafting = _world.get_system(CraftingService.SYSTEM_ID) as CraftingService
	_alice = _world.join("alice")
	_bob = _world.join("bob")


func _recipe(recipe_id: String) -> RecipeDefinition:
	return _config.recipes.get_recipe(recipe_id)


func _building() -> BuildingService:
	return _world.get_system(BuildingService.SYSTEM_ID) as BuildingService


func _survival() -> SurvivalService:
	return _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _skills() -> SkillService:
	return _world.get_system(SkillService.SYSTEM_ID) as SkillService


func _fire() -> String:
	var placed: ActionResult = _building().place_completed_structure(_world, "campfire", FIRE_TILE, 0)
	assert_true(placed.ok, placed.reason)
	return str(placed.event[BuildingService.KEY_STRUCTURE_ID])


func _bench() -> String:
	var placed: ActionResult = _building().place_completed_structure(_world, "workbench", BENCH_TILE, 0)
	assert_true(placed.ok, placed.reason)
	return str(placed.event[BuildingService.KEY_STRUCTURE_ID])


func _give(definition_id: String, quantity: int = 1) -> void:
	assert_true(ConstructionTestKit.give(_world, _alice, definition_id, quantity), "setup: %d %s" % [quantity, definition_id])


func _carried(definition_id: String) -> int:
	return ConstructionTestKit.carried(_world, _alice, definition_id)


func _stack(definition_id: String) -> String:
	return ConstructionTestKit.stacks(_world, _alice, definition_id)[0]


## Everything a recipe needs, with a fire or a workbench when it wants one.
func _prepare(recipe_id: String) -> void:
	var recipe: RecipeDefinition = _recipe(recipe_id)
	if recipe.needs_fire:
		_fire()
	if recipe.needs_bench:
		_bench()
	for item_id: String in recipe.ingredients:
		_give(item_id, recipe.ingredients[item_id])
	if not recipe.any_tool_of.is_empty():
		_give(recipe.any_tool_of[0])


func _begin(recipe_id: String) -> void:
	var started: ActionResult = _crafting.try_start(_world, _alice.player_id, recipe_id)
	assert_true(started.ok, "%s: %s" % [recipe_id, started.reason])


func _refusal(recipe_id: String) -> String:
	return _crafting.try_start(_world, _alice.player_id, recipe_id).reason


func _run(seconds: float, tick_sec: float = TICK) -> void:
	for tick: int in range(roundi(seconds / tick_sec)):
		_world.step_systems(tick_sec)


## Why the work ended, from the recorded events (none = it goes on).
func _endings() -> PackedStringArray:
	var reasons: PackedStringArray = []
	for row: Dictionary in _crafting.drain_events():
		if str(row["recipe_id"]).is_empty():
			reasons.append(str(row["reason"]))
	return reasons


func _hit(amount: float) -> void:
	assert_true(_survival().apply_damage(_alice.player_id, DamageInput.create("zombie_000001", BodyPart.Part.LEFT_ARM, Wound.Type.BRUISE, amount)).ok)


## Every unit of every item alice carries or that lies in the world.
func _all_units() -> Dictionary:
	var units: Dictionary = {}
	for item: ItemInstance in _world.inventory.items_in_inventory(_alice.inventory_id):
		units[item.definition_id] = int(units.get(item.definition_id, 0)) + item.quantity
	for item_id: String in _world.inventory.world_item_ids():
		var item: ItemInstance = _world.inventory.get_item(item_id)
		units[item.definition_id] = int(units.get(item.definition_id, 0)) + item.quantity
	return units


# ------------------------------------------------------------ making

func test_every_recipe_turns_its_materials_into_its_result() -> void:
	for recipe: RecipeDefinition in _config.recipes.all():
		_start()
		_prepare(recipe.recipe_id)
		for item_id: String in recipe.ingredients:
			_give(item_id)
		_crafting.drain_events()
		var before: Dictionary = _all_units()
		var xp_before: int = _skills().xp_of(_alice.player_id, recipe.skill_id)
		_begin(recipe.recipe_id)
		# The many guns take a minute and more each: longer steps.
		_run(recipe.work_sec - 0.5, TICK if recipe.group.is_empty() else 0.5)
		assert_eq(_all_units(), before, recipe.recipe_id + ": nothing changes before it is done")
		_run(1.0)
		var after: Dictionary = before.duplicate()
		for item_id: String in recipe.ingredients:
			after[item_id] = int(after[item_id]) - recipe.ingredients[item_id]
		after[recipe.result_id] = int(before.get(recipe.result_id, 0)) + recipe.result_quantity
		assert_eq(_all_units(), after, recipe.recipe_id)
		assert_eq(_carried(recipe.result_id), recipe.result_quantity, recipe.recipe_id + " is in the bag")
		assert_eq(_skills().xp_of(_alice.player_id, recipe.skill_id) - xp_before, recipe.xp, recipe.recipe_id)
		assert_eq(_endings(), PackedStringArray([CraftingService.STOP_FINISHED]), recipe.recipe_id)
		assert_eq(_crafting.rows(), [] as Array[Dictionary])


func test_what_is_made_joins_the_stack_that_is_carried() -> void:
	_give("vegetable", 4)
	_give("fruit", 2)
	for time: int in 2:
		_begin("salad")
		_run(_recipe("salad").work_sec + TICK)
	assert_eq(ConstructionTestKit.stacks(_world, _alice, "salad").size(), 1)
	assert_eq(_carried("salad"), 2)


func test_two_stacks_of_nails_make_one_bat() -> void:
	_give(BAT)
	_give("melee_hammer")
	_give("dev_nails", 6)
	assert_eq(_refusal(NAIL_BAT), CraftingRules.REASON_MATERIALS_MISSING)
	# (Rusty nails stay a stack of their own.)
	assert_true(_world.inventory.set_item_condition(_alice.inventory_id, _stack("dev_nails"), 0.5).ok)
	_give("dev_nails", 7)
	assert_eq(ConstructionTestKit.stacks(_world, _alice, "dev_nails").size(), 2, "setup")
	_begin(NAIL_BAT)
	_run(_recipe(NAIL_BAT).work_sec + TICK)
	assert_eq([_carried(NAIL_BAT), _carried("dev_nails"), _carried(BAT)], [1, 3, 0])
	assert_eq(_world.inventory.get_item(_stack(NAIL_BAT)).condition, 1.0, "nails do not make it old")


func test_a_result_without_a_free_slot_lies_at_the_feet() -> void:
	_fire()
	_give("cooking_pot")
	_give("fruit", 4)
	_fill_the_bag()
	_begin("jam")
	_run(_recipe("jam").work_sec + TICK)
	assert_eq([_carried("fruit"), _carried("jam"), ConstructionTestKit.lying(_world, "jam")], [1, 0, 2])
	assert_eq(_endings(), PackedStringArray([CraftingService.STOP_FINISHED]))
	# The slot the materials leave is good enough.
	_start()
	_prepare(NAIL_BAT)
	_fill_the_bag()
	_begin(NAIL_BAT)
	_run(_recipe(NAIL_BAT).work_sec + TICK)
	assert_eq([_carried(NAIL_BAT), ConstructionTestKit.lying(_world, NAIL_BAT)], [1, 0])


func _fill_the_bag() -> void:
	for slot: int in _world.inventory.capacity_of(_alice.inventory_id) - _world.inventory.items_in_inventory(_alice.inventory_id).size():
		_give(JUNK)


func test_a_worn_bat_makes_a_worn_weapon_and_the_spear_is_new() -> void:
	_prepare(NAIL_BAT)
	assert_true(_world.inventory.set_item_condition(_alice.inventory_id, _stack(BAT), 0.4).ok)
	_begin(NAIL_BAT)
	_run(_recipe(NAIL_BAT).work_sec + TICK)
	assert_true(is_equal_approx(_world.inventory.get_item(_stack(NAIL_BAT)).condition, 0.4))
	_prepare("melee_spear")
	_begin("melee_spear")
	_run(_recipe("melee_spear").work_sec + TICK)
	assert_eq(_world.inventory.get_item(_stack("melee_spear")).condition, 1.0)


func test_a_tired_player_takes_longer_and_everybody_is_told() -> void:
	_prepare("melee_spear")
	_begin("melee_spear")
	_run(10.0)
	_crafting.drain_events()
	_survival().get_vitals(_alice.player_id).fatigue = 80.0
	var slow: float = _survival().handling_multiplier(_alice.player_id)
	assert_true(slow < 0.9, "setup: a tired player is slow (%.2f)" % slow)
	_run(TICK)
	var told: Array[Dictionary] = _crafting.drain_events()
	assert_eq(told.size(), 1)
	assert_true(absf(float(told[0]["left_sec"]) - 10.0 / slow) < 0.2, str(told[0]))
	assert_true(absf(float(told[0]["done"]) - 0.5) < 0.01, str(told[0]))
	_run(10.0)
	assert_eq(_carried("melee_spear"), 0, "it would be done by now")
	assert_eq(_crafting.drain_events().size(), 0, "told once, not every tick")
	_run(10.0 / slow - 10.0 + 0.2)
	assert_eq(_carried("melee_spear"), 1)


func test_two_cooks_share_a_fire_and_newcomers_are_told() -> void:
	_prepare("stew")
	_give("fruit", 3)
	assert_true(ConstructionTestKit.give(_world, _bob, "fruit", 3) and ConstructionTestKit.give(_world, _bob, "cooking_pot", 1))
	_begin("stew")
	assert_true(_crafting.try_start(_world, _bob.player_id, "jam").ok)
	_run(10.0)
	var rows: Array[Dictionary] = _crafting.rows()
	assert_eq(rows.size(), 2)
	assert_eq([rows[0]["player_id"], rows[0]["recipe_id"], rows[0]["reason"]], [_alice.player_id, "stew", ""])
	assert_true(_building().has_structure(str(rows[0]["place_id"])) and rows[0]["place_id"] == rows[1]["place_id"])
	assert_true(absf(float(rows[0]["done"]) - 0.25) < 0.01 and absf(float(rows[0]["left_sec"]) - 30.0) < 0.2, str(rows[0]))
	_run(_recipe("stew").work_sec)
	assert_eq([_carried("stew"), ConstructionTestKit.carried(_world, _bob, "jam")], [2, 2])


func test_what_is_broken_is_neither_a_tool_nor_a_material() -> void:
	_prepare(NAIL_BAT)
	for part: String in ["melee_hammer", BAT]:
		assert_true(_world.inventory.set_item_condition(_alice.inventory_id, _stack(part), 0.0).ok)
		assert_eq(_refusal(NAIL_BAT), CraftingRules.REASON_TOOL_MISSING if part == "melee_hammer" else CraftingRules.REASON_MATERIALS_MISSING, part)
		assert_true(_world.inventory.set_item_condition(_alice.inventory_id, _stack(part), 0.3).ok)
	# With a whole bat in a later slot that one is taken.
	assert_true(_world.inventory.set_item_condition(_alice.inventory_id, _stack(BAT), 0.0).ok)
	var broken: String = _stack(BAT)
	_give(BAT)
	_begin(NAIL_BAT)
	_run(_recipe(NAIL_BAT).work_sec + TICK)
	assert_eq(ConstructionTestKit.stacks(_world, _alice, BAT), PackedStringArray([broken]))
	assert_eq(_world.inventory.get_item(_stack(NAIL_BAT)).condition, 1.0)


# ------------------------------------------------------------ repairing (F-10)

## Alice carries a hatchet in this condition, a hammer and scrap metal.
func _worn_hatchet(condition: float, scrap: int = 4) -> String:
	_give(HATCHET)
	_give("melee_hammer")
	_give("scrap_metal", scrap)
	assert_true(_world.inventory.set_item_condition(_alice.inventory_id, _stack(HATCHET), condition).ok)
	return _stack(HATCHET)


func _repair(item_id: String, recipe_id: String = "repair_metal") -> String:
	return _crafting.try_start(_world, _alice.player_id, recipe_id, item_id).reason


func _condition(item_id: String) -> float:
	return snappedf(_world.inventory.get_item(item_id).condition, 0.0001)


func test_a_repair_gives_half_of_the_durability_back() -> void:
	var combat: CombatService = _world.get_system(CombatService.SYSTEM_ID) as CombatService
	var hatchet: String = _worn_hatchet(0.0, 9)
	assert_eq(combat.weapon_for(_world, _alice.player_id).weapon_id, "melee_hammer", "setup: a broken hatchet hits nobody")
	assert_eq(_repair(hatchet), "")
	assert_eq(_crafting.rows()[0]["recipe_id"], "repair_metal")
	_run(_recipe("repair_metal").work_sec - 0.5)
	assert_eq([_condition(hatchet), _carried("scrap_metal")], [0.0, 9], "nothing changes before it is done")
	_run(1.0)
	assert_eq([_condition(hatchet), _carried("scrap_metal"), _carried("melee_hammer")], [0.5, 5, 1])
	assert_eq(_endings(), PackedStringArray([CraftingService.STOP_FINISHED]))
	assert_eq(_skills().xp_of(_alice.player_id, SkillCatalog.REPAIR), 10)
	assert_eq(combat.weapon_for(_world, _alice.player_id).weapon_id, HATCHET, "it is the best weapon again")
	assert_true(_world.inventory.set_item_condition(_alice.inventory_id, hatchet, 0.7).ok)
	assert_eq(_repair(hatchet), "")
	_run(_recipe("repair_metal").work_sec + TICK)
	assert_eq([_condition(hatchet), _carried("scrap_metal")], [1.0, 1], "never better than new")
	assert_eq(_repair(hatchet), CraftingRules.REASON_NOT_WORN)


func test_a_broken_gun_is_repaired_and_keeps_its_rounds() -> void:
	var guns: FirearmService = _world.get_system(FirearmService.SYSTEM_ID) as FirearmService
	_give(GUN)
	_give("melee_wrench")
	_give("scrap_metal", 6)
	assert_true(_world.inventory.set_item_firearm_state(_alice.inventory_id, _stack(GUN), 3, 0.0).ok)
	assert_eq(guns.request_fire(_world, _alice.player_id, 0.0, _stack(GUN)).reason, FirearmService.REASON_NO_FIREARM)
	assert_eq(_repair(_stack(GUN), "repair_gun"), "")
	_run(_recipe("repair_gun").work_sec + TICK)
	assert_eq([_condition(_stack(GUN)), _world.inventory.get_item(_stack(GUN)).loaded_rounds, _carried("scrap_metal"), _carried("melee_wrench")], [0.5, 3, 0, 1])
	assert_true(guns.request_fire(_world, _alice.player_id, 0.0, _stack(GUN)).ok)


## F-18: the parts, the rounds in it and what is on it.
func test_a_gun_comes_apart_and_gives_back_what_is_in_and_on_it() -> void:
	_give(GUN)
	_give("melee_wrench")
	var gun: String = _stack(GUN)
	assert_true(_world.inventory.set_item_attachments(_alice.inventory_id, gun, [ATTACHMENT]).ok)
	assert_true(_world.inventory.set_item_firearm_state(_alice.inventory_id, gun, 20, 0.4).ok)
	var before: Dictionary = _all_units()
	assert_eq(_repair(gun, DISMANTLE), "")
	assert_eq(_crafting.rows()[0]["recipe_id"], DISMANTLE)
	_run(_recipe(DISMANTLE).work_sec - 0.5)
	assert_eq(_all_units(), before, "nothing changes before it is done")
	_run(1.0)
	assert_eq(_all_units(), {"melee_wrench": 1, "firearm_parts": 2, "ammo_9mm": 20, ATTACHMENT: 1})
	assert_eq([_carried("firearm_parts"), _carried("ammo_9mm"), _carried(ATTACHMENT)], [2, 20, 1], "all of it in the bag")
	assert_eq(_endings(), PackedStringArray([CraftingService.STOP_FINISHED]))
	assert_eq(_skills().xp_of(_alice.player_id, SkillCatalog.CRAFTING), 5)
	assert_eq(_repair(gun, DISMANTLE), CraftingRules.REASON_ITEM_MISSING, "it is gone")


func test_a_broken_gun_comes_apart_and_what_finds_no_room_lies_at_the_feet() -> void:
	_give("melee_wrench")
	_give(GUN)
	var gun: String = _stack(GUN)
	assert_true(_world.inventory.set_item_attachments(_alice.inventory_id, gun, [ATTACHMENT]).ok)
	assert_true(_world.inventory.set_item_firearm_state(_alice.inventory_id, gun, 7, 0.0).ok)
	while _world.inventory.items_in_inventory(_alice.inventory_id).size() < _world.inventory.capacity_of(_alice.inventory_id):
		_give(JUNK)
	var before: Dictionary = _all_units()
	assert_eq(_repair(gun, DISMANTLE), "")
	_run(_recipe(DISMANTLE).work_sec + TICK)
	var after: Dictionary = before.duplicate()
	after.erase(GUN)
	after.merge({"firearm_parts": 2, "ammo_9mm": 7, ATTACHMENT: 1})
	assert_eq(_all_units(), after, "nothing is lost")
	assert_eq(["firearm_parts", "ammo_9mm", ATTACHMENT].filter(func(item_id: String) -> bool: return _carried(item_id) > 0).size(), 1, "one of the three has the slot of the gun")


func test_a_gun_that_leaves_the_hands_or_is_fired_is_not_taken_apart() -> void:
	var guns: FirearmService = _world.get_system(FirearmService.SYSTEM_ID) as FirearmService
	_give(GUN)
	_give("melee_wrench")
	var gun: String = _stack(GUN)
	assert_true(_world.inventory.set_item_firearm_state(_alice.inventory_id, gun, 5, 1.0).ok)
	assert_eq(_repair(gun, DISMANTLE), "")
	_run(1.0)
	assert_true(guns.request_fire(_world, _alice.player_id, 0.0, gun).ok, "it still fires")
	_run(TICK)
	assert_eq(_endings(), PackedStringArray([CraftingService.STOP_SWITCHED]))
	_run(3.0)
	assert_eq(_repair(gun, DISMANTLE), "")
	assert_true(_world.inventory.drop_item(_alice.inventory_id, gun, _world.cell_id_at(SPAWN), SPAWN).ok)
	_run(TICK)
	assert_eq(_endings(), PackedStringArray([CraftingRules.REASON_ITEM_MISSING]))
	_run(_recipe(DISMANTLE).work_sec)
	assert_eq([_carried("firearm_parts"), _world.inventory.get_item(gun).loaded_rounds], [0, 4])


## F-18: what comes off the bench is empty and new, and it fires.
func test_a_gun_that_was_made_is_new_and_empty() -> void:
	var guns: FirearmService = _world.get_system(FirearmService.SYSTEM_ID) as FirearmService
	_prepare(GUN)
	_begin(GUN)
	_run(_recipe(GUN).work_sec + TICK)
	var gun: ItemInstance = _world.inventory.get_item(_stack(GUN))
	assert_eq([gun.loaded_rounds, gun.condition, gun.attachments.size()], [0, 1.0, 0])
	_give("ammo_9mm", 5)
	assert_true(guns.request_reload(_world, _alice.player_id, gun.item_instance_id).ok)
	_run(4.0)
	assert_true(guns.request_fire(_world, _alice.player_id, 0.0, gun.item_instance_id).ok)


func test_a_skilled_player_needs_less() -> void:
	var hatchet: String = _worn_hatchet(0.1, 2)
	assert_eq(_repair(hatchet), CraftingRules.REASON_MATERIALS_MISSING)
	assert_true(_skills().add_xp(_alice.player_id, SkillCatalog.REPAIR, _config.skills.max_xp()).ok)
	assert_eq(_repair(hatchet), "")
	_run(_recipe("repair_metal").work_sec + TICK)
	assert_eq([_condition(hatchet), _carried("scrap_metal")], [0.6, 0])
	assert_eq(_recipe("repair_metal").ingredients["scrap_metal"], 4, "the shipped recipe is as it was")


func test_what_a_repair_is_refused_for() -> void:
	var hatchet: String = _worn_hatchet(0.5)
	_give(GUN)
	assert_true(_world.inventory.set_item_condition(_alice.inventory_id, _stack(GUN), 0.5).ok)
	assert_true(ConstructionTestKit.give(_world, _bob, HATCHET, 1))
	for item_id: String in ["item_999999", _stack("scrap_metal"), _stack(GUN), ConstructionTestKit.stacks(_world, _bob, HATCHET)[0]]:
		assert_eq(_repair(item_id), CraftingRules.REASON_ITEM_MISSING, item_id)
	assert_eq(_repair(hatchet, "repair_wood"), CraftingRules.REASON_ITEM_MISSING, "not with nails")
	assert_eq(_repair(""), CraftingService.REASON_UNKNOWN_RECIPE, "a repair of nothing")
	assert_eq(_repair(hatchet, "melee_spear"), CraftingService.REASON_UNKNOWN_RECIPE, "nothing is made out of it")
	assert_eq(_repair("", DISMANTLE), CraftingService.REASON_UNKNOWN_RECIPE, "nothing is taken apart")
	assert_eq(_repair(hatchet, DISMANTLE), CraftingRules.REASON_ITEM_MISSING, "a hatchet has no parts")
	_lie_down()
	assert_eq(_repair(hatchet), PostureService.REASON_PLAYER_PRONE)


func test_whatever_stops_a_repair_leaves_everything_as_it_was() -> void:
	var causes: Dictionary[String, Callable] = {
		CraftingRules.REASON_ITEM_MISSING: _put_down.bind(HATCHET),
		CraftingRules.REASON_TOOL_MISSING: _put_down.bind("melee_hammer"),
		CraftingRules.REASON_MATERIALS_MISSING: _put_down.bind("scrap_metal"),
		CraftingService.STOP_SWITCHED: _do.bind("swing"),
		CraftingService.STOP_STOPPED: func() -> void: assert_true(_crafting.try_stop(_world, _alice.player_id).ok),
	}
	for reason: String in causes:
		for seconds: float in [5.0, _recipe("repair_metal").work_sec - TICK]:
			_start()
			var hatchet: String = _worn_hatchet(0.3)
			assert_eq(_repair(hatchet), "")
			_run(seconds)
			assert_eq(_endings(), PackedStringArray(), "setup: it goes on")
			var before: Dictionary = _all_units()
			causes[reason].call()
			_run(1.0)
			assert_eq(_endings(), PackedStringArray([reason]), "after %s s" % seconds)
			assert_eq([_all_units(), _condition(hatchet)], [before, 0.3], reason)


# ------------------------------------------------------------ stopping

func test_whatever_stops_the_work_leaves_the_materials() -> void:
	var causes: Dictionary[String, Callable] = {
		CraftingService.STOP_MOVED: func() -> void: _alice.position += Vector3(0.6, 0.0, 0.0),
		CraftingService.STOP_INTERRUPTED: _hit.bind(1.0),
		SurvivalService.REASON_PLAYER_DEAD: _hit.bind(100000.0),
		SurvivalService.REASON_PLAYER_RESTING: func() -> void: assert_true(_survival().start_rest(_alice.player_id).ok),
		PostureService.REASON_PLAYER_PRONE: _lie_down,
		ServerWorld.REASON_NOT_ONLINE: func() -> void: _world.leave(_alice.player_id),
		CraftingService.STOP_STOPPED: func() -> void: assert_true(_crafting.try_stop(_world, _alice.player_id).ok),
		CraftingRules.REASON_FIRE_OUT: func() -> void: _world.clock.world_time_sec += 1.0e6,
		CraftingRules.REASON_TOOL_MISSING: func() -> void: _put_down("frying_pan"),
		CraftingRules.REASON_MATERIALS_MISSING: func() -> void: _put_down("rice"),
	}
	for reason: String in causes:
		_start()
		_prepare("fried_rice")
		_begin("fried_rice")
		_run(5.0)
		assert_eq(_endings(), PackedStringArray(), "setup: it goes on")
		var before: Dictionary = _all_units()
		causes[reason].call()
		_run(TICK)
		assert_eq(_endings(), PackedStringArray([reason]))
		assert_eq(_crafting.rows(), [] as Array[Dictionary], reason)
		_run(_recipe("fried_rice").work_sec)
		if reason != SurvivalService.REASON_PLAYER_DEAD:
			assert_eq(_all_units(), before, reason)
		assert_eq(int(_all_units().get("fried_rice", 0)), 0, reason)


## F-12: a gun is made at a workbench that stands within reach.
func test_a_gun_needs_a_workbench_until_it_is_done() -> void:
	for item_id: String in _recipe(GUN).ingredients:
		_give(item_id, _recipe(GUN).ingredients[item_id])
	assert_eq(_refusal(GUN), CraftingRules.REASON_BENCH_MISSING, "before the tool")
	_fire()
	assert_eq(_refusal(GUN), CraftingRules.REASON_BENCH_MISSING, "a fire is none")
	var bench: String = _bench()
	assert_eq(_refusal(GUN), CraftingRules.REASON_TOOL_MISSING)
	_give("melee_wrench")
	_alice.position = SPAWN + Vector3(3.0, 0.0, 0.0)
	assert_eq(_refusal(GUN), CraftingRules.REASON_BENCH_MISSING, "too far from it")
	_alice.position = SPAWN
	_begin(GUN)
	assert_eq(_crafting.rows()[0]["place_id"], bench)
	_run(5.0)
	assert_eq(_endings(), PackedStringArray(), "setup: it goes on")
	var before: Dictionary = _all_units()
	assert_true(_building().remove_structure(_world, bench).ok)
	_run(TICK)
	assert_eq(_endings(), PackedStringArray([CraftingRules.REASON_BENCH_MISSING]))
	_run(_recipe(GUN).work_sec)
	assert_eq(_all_units(), before, "the materials stay")
	# Rounds, a repair and taking apart need none.
	_begin_with("ammo_9mm")
	assert_eq(_crafting.rows()[0]["place_id"], "")
	assert_true(_crafting.try_stop(_world, _alice.player_id).ok)
	_give(GUN)
	assert_true(_crafting.try_start(_world, _alice.player_id, DISMANTLE, _stack(GUN)).ok)


func _begin_with(recipe_id: String) -> void:
	_prepare(recipe_id)
	_begin(recipe_id)


func _lie_down() -> void:
	var posture: PostureService = _world.get_system(PostureService.SYSTEM_ID) as PostureService
	assert_true(posture.request_posture(_world, _alice.player_id, PlayerPosture.Kind.PRONE).ok)


func _put_down(definition_id: String) -> void:
	assert_true(_world.inventory.drop_item(_alice.inventory_id, _stack(definition_id), _world.cell_id_at(SPAWN), SPAWN).ok)


func test_a_small_step_does_not_stop_it_and_a_stopped_work_starts_anew() -> void:
	_prepare("melee_spear")
	_begin("melee_spear")
	_run(15.0)
	_alice.position += Vector3(0.4, 0.0, 0.0)
	_run(1.0)
	assert_eq(_endings(), PackedStringArray())
	assert_true(_crafting.try_stop(_world, _alice.player_id).ok)
	assert_eq(_crafting.try_stop(_world, _alice.player_id).reason, CraftingService.REASON_NOT_CRAFTING)
	_begin("melee_spear")
	_run(19.0)
	assert_eq(_carried("melee_spear"), 0)
	_run(1.5)
	assert_eq(_carried("melee_spear"), 1)


## Whichever way it leaves the bag.
func test_a_tool_that_goes_to_somebody_else_ends_the_work() -> void:
	for exchanged: bool in [false, true]:
		_start()
		_prepare(NAIL_BAT)
		_begin(NAIL_BAT)
		_run(1.0)
		var hammer: String = _stack("melee_hammer")
		var given: ActionResult = _world.inventory.exchange_items(_alice.inventory_id, [{InventoryService.OFFER_ITEM_ID: hammer, InventoryService.OFFER_QUANTITY: 1}], _bob.inventory_id, []) if exchanged else _world.inventory.transfer_item(_alice.inventory_id, hammer, _bob.inventory_id, 1)
		assert_true(given.ok, given.reason)
		_run(TICK)
		assert_eq(_endings(), PackedStringArray([CraftingRules.REASON_TOOL_MISSING]), "exchanged: %s" % exchanged)


func test_materials_that_go_in_the_last_tick_make_nothing() -> void:
	_prepare(NAIL_BAT)
	_begin(NAIL_BAT)
	_run(_recipe(NAIL_BAT).work_sec - TICK)
	assert_eq(_crafting.rows().size(), 1, "setup: one tick left")
	assert_true(_world.inventory.drop_item(_alice.inventory_id, _stack("dev_nails"), _world.cell_id_at(SPAWN), SPAWN, 1).ok)
	_run(1.0)
	assert_eq([_carried(NAIL_BAT), _carried(BAT), _carried("dev_nails")], [0, 1, 9])
	assert_eq(_endings(), PackedStringArray([CraftingRules.REASON_MATERIALS_MISSING]))


func test_something_else_stops_the_work_and_keeps_it_from_starting() -> void:
	for other: String in OTHER_WORK:
		_start()
		_ready_for(other)
		_prepare("melee_spear")
		_begin("melee_spear")
		_run(1.0)
		assert_eq(_endings(), PackedStringArray(), "setup: " + other)
		_do(other)
		_run(TICK)
		assert_eq(_endings(), PackedStringArray([CraftingService.STOP_SWITCHED]), other)
		_start()
		_ready_for(other)
		_prepare("melee_spear")
		_do(other)
		assert_eq(_refusal("melee_spear"), CraftingService.REASON_BUSY, other)


func _ready_for(other: String) -> void:
	match other:
		"cook":
			_fire()
			_give("raw_meat")
		"reload":
			_give(GUN)
			_give("ammo_9mm", 5)
		"fit":
			_give(GUN)
			_give(ATTACHMENT)
		"shoot":
			_give(GUN)
			assert_true(_world.inventory.set_item_firearm_state(_alice.inventory_id, _stack(GUN), 5, 1.0).ok)
		"throw":
			_give("grenade")


func _do(other: String) -> void:
	var guns: FirearmService = _world.get_system(FirearmService.SYSTEM_ID) as FirearmService
	var result: ActionResult = null
	match other:
		"cook":
			result = _building().try_set_work(_world, _alice.player_id, _building().nearest_burning_fire(_alice.position), true)
		"search":
			var containers: ContainerService = _world.get_system(ContainerService.SYSTEM_ID) as ContainerService
			var box: ActionResult = containers.create_container(_world, "dev_crate", SPAWN)
			assert_true(box.ok, box.reason)
			result = containers.try_open(_world, _alice.player_id, str(box.event["container_id"]))
		"trade":
			var trade: TradeService = _world.get_system(TradeService.SYSTEM_ID) as TradeService
			result = trade.request_trade(_world, _bob.player_id, _alice.player_id)
			assert_true(result.ok, result.reason)
			_run(TICK)
			assert_eq(_endings(), PackedStringArray(), "somebody asking for a trade stops nobody's work")
			result = trade.accept(_world, _alice.player_id, trade.session_of(_alice.player_id).session_id)
		"reload":
			result = guns.request_reload(_world, _alice.player_id, _stack(GUN))
		"fit":
			result = guns.request_fit(_world, _alice.player_id, _stack(ATTACHMENT), _stack(GUN))
		"swing":
			result = (_world.get_system(CombatService.SYSTEM_ID) as CombatService).request_melee_attack(_world, _alice.player_id, 0.0)
		"shoot":
			result = guns.request_fire(_world, _alice.player_id, 0.0, _stack(GUN))
		"throw":
			result = (_world.get_system(GrenadeService.SYSTEM_ID) as GrenadeService).request_throw(_world, _alice.player_id, 0.0, 15.0, _stack("grenade"))
	assert_true(result.ok, "setup: %s: %s" % [other, result.reason])


func test_what_a_start_is_refused_for() -> void:
	assert_eq(_refusal("no_such_recipe"), CraftingService.REASON_UNKNOWN_RECIPE)
	assert_eq(_crafting.try_start(_world, "player_999999", "salad").reason, ServerWorld.REASON_NOT_ONLINE)
	assert_eq(_refusal("stew"), CraftingRules.REASON_FIRE_OUT)
	var fire_id: String = _fire()
	assert_eq(_refusal("stew"), CraftingRules.REASON_TOOL_MISSING)
	_give("cooking_pot")
	assert_eq(_refusal("stew"), CraftingRules.REASON_MATERIALS_MISSING)
	assert_eq(_building().nearest_burning_fire(SPAWN), fire_id)
	assert_eq(_building().nearest_burning_fire(SPAWN + Vector3(10.0, 0.0, 0.0)), "", "too far to cook at")
	_give("vegetable", 2)
	_give("fruit", 1)
	_begin("salad")
	assert_eq(_refusal("salad"), CraftingService.REASON_ALREADY_CRAFTING)
	_run(_recipe("salad").work_sec + TICK)
	assert_eq(_carried("salad"), 1, "the first one goes on")
	_lie_down()
	assert_eq(_refusal("salad"), PostureService.REASON_PLAYER_PRONE)
	_hit(100000.0)
	assert_eq(_refusal("salad"), SurvivalService.REASON_PLAYER_DEAD)


func test_food_cooked_at_a_fire_teaches_cooking() -> void:
	var fire_id: String = _fire()
	_give("raw_meat", 2)
	var before: int = _skills().xp_of(_alice.player_id, SkillCatalog.COOKING)
	assert_true(_building().try_set_work(_world, _alice.player_id, fire_id, true).ok)
	_run(_config.catalog.get_definition("raw_meat").cook_sec * 2.0 + 1.0)
	assert_eq(_carried("grilled_meat"), 2)
	assert_eq(_skills().xp_of(_alice.player_id, SkillCatalog.COOKING) - before, 2 * _config.skills.cooking_xp_per_grilled_item)
