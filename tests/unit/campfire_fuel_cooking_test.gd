extends TestCase
## campfire-cook (docs/04 §2, docs/09 §15.5.1): the firewood of a campfire
## (how much burns, how it burns down, what a save keeps) and cooking at it.
## The shipped definitions are used on purpose: what cooks into what is data.
## Network: tests/integration/construction_net_test.gd. How large the fire looks:
## build_presentation_test.gd.

const TICK: float = 0.05
const NEVER: float = 1.0e9
const SPAWN: Vector3 = Vector3(5.5, 0.0, 5.5)
const FIRE_TILE: Vector2i = Vector2i(6, 5)
const FAR_AWAY: Vector3 = Vector3(15.5, 0.0, 5.5)
const FIRE: String = "campfire"
const WOOD: String = "dev_wood"

var _config: CompositionConfig = null
var _world: ServerWorld = null
var _building: BuildingService = null
var _alice: PlayerState = null
## Real seconds one piece of firewood burns.
var _unit_sec: float = 0.0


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
	_config.catalog = ItemCatalog.load_directory()
	_config.structures = StructureCatalog.load_directory()
	_config.building = BuildingSettings.new()
	_start()


func after_each() -> void:
	GameLogger.set_capture(false)


func _start() -> void:
	_world = ServerComposition.create_world("campfire_world", _config)
	_world.seed_new_world(DevWorldSeed.new())
	_building = _world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	_alice = _world.join("alice")
	_unit_sec = float(_definition().fuel_unit_sec) / _config.clock.time_scale


func _definition() -> StructureDefinition:
	return _config.structures.get_definition(FIRE)


## A completed campfire next to the player; it burns the wood it was built of.
func _fire() -> String:
	var placed: ActionResult = _building.place_completed_structure(_world, FIRE, FIRE_TILE, 0)
	assert_true(placed.ok, placed.reason)
	return str(placed.event[BuildingService.KEY_STRUCTURE_ID])


func _fuel(fire_id: String) -> int:
	return _building.fuel_units(_building.get_structure(fire_id))


func _give(definition_id: String, quantity: int) -> void:
	assert_true(ConstructionTestKit.give(_world, _alice, definition_id, quantity), "setup: %d %s" % [quantity, definition_id])


func _carried(definition_id: String) -> int:
	return ConstructionTestKit.carried(_world, _alice, definition_id)


func _run(seconds: float) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		_world.step_systems(TICK)


## The reasons the player stopped working for, from the recorded events.
func _stop_reasons() -> PackedStringArray:
	var reasons: PackedStringArray = []
	for event: Dictionary in _building.drain_events():
		if event["event_type"] == BuildingService.EVENT_WORK_STOPPED:
			reasons.append(str(event["reason"]))
	return reasons


func test_a_finished_campfire_burns_the_wood_it_was_built_of() -> void:
	_give(WOOD, 4)
	var placed: ActionResult = _building.try_place(_world, _alice.player_id, FIRE, FIRE_TILE, 0)
	assert_true(placed.ok, placed.reason)
	var fire_id: String = str(placed.event[BuildingService.KEY_STRUCTURE_ID])
	assert_eq(placed.event[BuildingService.KEY_FUEL], 0, "a blueprint does not burn")
	assert_true(_building.try_deliver(_world, _alice.player_id, fire_id).ok)
	assert_eq(_fuel(fire_id), 0, "what is delivered is building material, not fire")
	assert_true(_building.try_set_work(_world, _alice.player_id, fire_id, true).ok)
	_run(_definition().build_work_sec + 1.0)
	assert_true(_building.get_structure(fire_id).is_standing())
	assert_eq(_fuel(fire_id), 4)


func test_every_piece_of_firewood_makes_the_fire_one_larger_until_it_is_full() -> void:
	var fire_id: String = _fire()
	_give(WOOD, 20)
	var capacity: int = _definition().fuel_capacity
	for units: int in range(5, capacity + 1):
		var fed: ActionResult = _building.try_deliver(_world, _alice.player_id, fire_id)
		assert_true(fed.ok, fed.reason)
		assert_eq(fed.event[BuildingService.KEY_FUEL], units, "one request, one piece of wood")
	assert_eq(_carried(WOOD), 20 - (capacity - 4))
	assert_eq(_building.try_deliver(_world, _alice.player_id, fire_id).reason, BuildingService.REASON_FIRE_FULL)
	assert_eq(_carried(WOOD), 20 - (capacity - 4), "a refused request takes nothing")
	assert_eq(_building.get_structure(fire_id).delivered_materials, {} as Dictionary[String, int], "firewood is not refunded")


func test_what_a_fire_refuses() -> void:
	var fire_id: String = _fire()
	assert_eq(_building.try_deliver(_world, _alice.player_id, fire_id).reason, BuildingService.REASON_NO_MATERIALS)
	_give("raw_meat", 1)
	var meat: String = ConstructionTestKit.stacks(_world, _alice, "raw_meat")[0]
	assert_eq(_building.try_deliver(_world, _alice.player_id, fire_id, meat, 1).reason, BuildingService.REASON_MATERIAL_NOT_NEEDED)
	_give(WOOD, 3)
	var wood: String = ConstructionTestKit.stacks(_world, _alice, WOOD)[0]
	assert_eq(_building.try_deliver(_world, _alice.player_id, fire_id, wood, 50).reason, InventoryService.REASON_BAD_QUANTITY)
	_alice.position = FAR_AWAY
	assert_eq(_building.try_deliver(_world, _alice.player_id, fire_id).reason, BuildingService.REASON_TOO_FAR)
	assert_eq(_building.try_set_work(_world, _alice.player_id, fire_id, true).reason, BuildingService.REASON_TOO_FAR)
	assert_eq(_fuel(fire_id), 4)
	assert_eq(_carried(WOOD), 3)
	# Any other finished piece still takes neither materials nor work.
	_alice.position = SPAWN
	var floor_id: String = str(_building.place_completed_structure(_world, "dev_floor", Vector2i(5, 6), 0).event[BuildingService.KEY_STRUCTURE_ID])
	assert_eq(_building.try_deliver(_world, _alice.player_id, floor_id).reason, BuildingService.REASON_NOT_UNDER_CONSTRUCTION)
	assert_eq(_building.try_set_work(_world, _alice.player_id, floor_id, true).reason, BuildingService.REASON_NOT_UNDER_CONSTRUCTION)


func test_a_fire_burns_down_piece_by_piece_goes_out_and_can_be_lit_again() -> void:
	var fire_id: String = _fire()
	_building.drain_events()
	# (Whole seconds a step: this is about hours.)
	var told: Array[int] = []
	for second: int in range(ceili(_unit_sec * 4.0) + 5):
		_world.step_systems(1.0)
		for event: Dictionary in _building.drain_events():
			assert_eq(event["cause"], BuildingService.CAUSE_FUEL)
			told.append(int(event[BuildingService.KEY_FUEL]))
	assert_eq(told, [3, 2, 1, 0] as Array[int], "one event for each piece that burnt up")
	assert_eq(_fuel(fire_id), 0)
	_give(WOOD, 1)
	assert_true(_building.try_deliver(_world, _alice.player_id, fire_id).ok)
	assert_eq(_fuel(fire_id), 1, "new wood lights it again")
	_run(1.0)
	assert_eq(_fuel(fire_id), 1)


func test_a_save_keeps_the_fire_and_time_goes_on_for_a_cell_that_was_away() -> void:
	var fire_id: String = _fire()
	var structure: StructureInstance = _building.get_structure(fire_id)
	var document: Dictionary = JSON.parse_string(JSON.stringify(structure.to_dict()))
	var loaded: StructureInstance = StructureInstance.from_dict(document)
	assert_not_null(loaded)
	assert_eq(loaded.burns_until_sec, structure.burns_until_sec)
	# A campfire saved before there was firewood: it is out.
	document.erase(StructureInstance.KEY_BURNS_UNTIL)
	assert_eq(StructureInstance.from_dict(document).burns_until_sec, 0)
	for bad: Variant in [-1, 1.5, "60", null]:
		document[StructureInstance.KEY_BURNS_UNTIL] = bad
		assert_null(StructureInstance.from_dict(document), str(bad))
	# The cell leaves memory, two pieces burn up meanwhile, and it comes back.
	var cell_id: String = structure.cell_id
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_building.to_cell_document(cell_id)))
	_building.release_cell(_world, cell_id)
	assert_false(_building.has_structure(fire_id))
	_world.clock.world_time_sec += float(_definition().fuel_unit_sec) * 2.0
	assert_eq(_building.restore_cell_document(_world, cell_id, saved), PackedStringArray())
	assert_eq(_fuel(fire_id), 2)
	_building.drain_events()
	_world.clock.world_time_sec += float(_definition().fuel_unit_sec)
	_run(TICK)
	assert_eq(_building.drain_events().size(), 1, "it still burns down")


func test_raw_food_is_cooked_one_after_the_other() -> void:
	var fire_id: String = _fire()
	_give("raw_meat", 2)
	_give("raw_potato", 1)
	var meat_sec: float = _config.catalog.get_definition("raw_meat").cook_sec
	var potato_sec: float = _config.catalog.get_definition("raw_potato").cook_sec
	var started: ActionResult = _building.try_set_work(_world, _alice.player_id, fire_id, true)
	assert_true(started.ok, started.reason)
	assert_eq(_building.try_set_work(_world, _alice.player_id, fire_id, true).reason, BuildingService.REASON_ALREADY_WORKING)
	_run(meat_sec - 0.5)
	assert_eq(_carried("grilled_meat"), 0, "not done yet")
	_run(1.0)
	assert_eq(_carried("grilled_meat"), 1)
	assert_eq(_carried("raw_meat"), 1)
	_run(meat_sec + potato_sec)
	assert_eq(_carried("grilled_meat"), 2)
	assert_eq(_carried("baked_potato"), 1)
	assert_eq(_carried("raw_meat") + _carried("raw_potato"), 0)
	assert_eq(_building.work_of(_alice.player_id), "")
	assert_eq(_stop_reasons(), PackedStringArray([BuildingService.STOP_COOKED]))
	assert_eq(_building.try_set_work(_world, _alice.player_id, fire_id, true).reason, BuildingService.REASON_NOTHING_TO_COOK)


func test_everybody_is_told_what_hangs_over_the_fire() -> void:
	var fire_id: String = _fire()
	_give("raw_potato", 1)
	_give("raw_meat", 1)
	_building.drain_events()
	var started: ActionResult = _building.try_set_work(_world, _alice.player_id, fire_id, true)
	assert_eq(started.event[BuildingService.KEY_FOOD], "raw_potato")
	assert_eq(_building.food_of(_alice.player_id), "raw_potato")
	assert_eq(_building.worker_rows(), [[_alice.player_id, fire_id, "raw_potato"]])
	_run(_config.catalog.get_definition("raw_potato").cook_sec + 1.0)
	assert_eq(_building.food_of(_alice.player_id), "raw_meat")
	# Raw food that comes in meanwhile does not take the place of what is over the fire.
	_give("raw_potato", 1)
	_run(2.0)
	var told: Array[String] = []
	for event: Dictionary in _building.drain_events():
		if event["event_type"] == BuildingService.EVENT_WORK_STARTED:
			assert_eq(event[BuildingService.KEY_STRUCTURE_ID], fire_id)
			assert_eq(event["cell_id"], _building.get_structure(fire_id).cell_id)
			told.append(str(event[BuildingService.KEY_FOOD]))
	assert_eq(told, ["raw_potato", "raw_meat"] as Array[String], "once for each kind, not every tick")
	assert_true(_building.try_set_work(_world, _alice.player_id, fire_id, false).ok)
	assert_eq(_building.food_of(_alice.player_id), "")
	# Work on any other piece has no food.
	var floor_id: String = str(_building.try_place(_world, _alice.player_id, "dev_floor", Vector2i(5, 6), 0).event[BuildingService.KEY_STRUCTURE_ID])
	_give(WOOD, 4)
	assert_true(_building.try_deliver(_world, _alice.player_id, floor_id).ok)
	started = _building.try_set_work(_world, _alice.player_id, floor_id, true)
	assert_true(started.ok, started.reason)
	assert_eq(started.event[BuildingService.KEY_FOOD], "")


func test_cooking_stops_when_the_cook_leaves_or_the_fire_goes_out() -> void:
	var fire_id: String = _fire()
	_give("raw_meat", 5)
	assert_true(_building.try_set_work(_world, _alice.player_id, fire_id, true).ok)
	_run(5.0)
	_alice.position = FAR_AWAY
	_run(TICK)
	assert_eq(_stop_reasons(), PackedStringArray([BuildingService.REASON_TOO_FAR]))
	assert_eq(_carried("raw_meat"), 5, "a piece that was not done is still raw")
	_alice.position = SPAWN
	assert_true(_building.try_set_work(_world, _alice.player_id, fire_id, true).ok)
	_run(_config.catalog.get_definition("raw_meat").cook_sec - 1.0)
	assert_eq(_carried("grilled_meat"), 0, "it starts anew")
	_world.clock.world_time_sec += float(_definition().fuel_unit_sec) * 4.0
	_run(TICK)
	assert_eq(_stop_reasons(), PackedStringArray([BuildingService.REASON_FIRE_OUT]))
	assert_eq(_building.try_set_work(_world, _alice.player_id, fire_id, true).reason, BuildingService.REASON_FIRE_OUT)
	assert_eq(_carried("raw_meat"), 5)


func test_cooked_food_without_a_free_slot_lies_at_the_feet_of_the_cook() -> void:
	var fire_id: String = _fire()
	_give("raw_meat", 2)
	var free_slots: int = _world.inventory.capacity_of(_alice.inventory_id) - _world.inventory.items_in_inventory(_alice.inventory_id).size()
	for index: int in free_slots:
		_give("dev_melee_pipe", 1)
	assert_true(_building.try_set_work(_world, _alice.player_id, fire_id, true).ok)
	var meat_sec: float = _config.catalog.get_definition("raw_meat").cook_sec
	_run(meat_sec + 0.5)
	assert_eq(_carried("raw_meat"), 1)
	assert_eq(_carried("grilled_meat"), 0)
	assert_eq(ConstructionTestKit.lying(_world, "grilled_meat"), 1)
	_run(meat_sec)
	assert_eq(_carried("grilled_meat"), 1, "the last raw piece leaves its slot")


func test_everything_that_can_be_cooked_becomes_something_better() -> void:
	var cooked: Dictionary[String, String] = {}
	for file_name: String in DirAccess.get_files_at(ItemCatalog.DEFAULT_DIRECTORY):
		var raw: ItemDefinition = _config.catalog.get_definition(file_name.get_basename())
		if raw == null or not raw.can_be_cooked():
			continue
		cooked[raw.definition_id] = raw.cooked_item_id
		var made: ItemDefinition = _config.catalog.get_definition(raw.cooked_item_id)
		assert_not_null(made, "%s: %s does not exist" % [raw.definition_id, raw.cooked_item_id])
		assert_false(made.can_be_cooked(), "%s is done" % made.definition_id)
		assert_eq(made.consume_sickness_chance, 0.0, made.definition_id)
		assert_true(made.consume_hunger_reduction + made.consume_thirst_reduction > raw.consume_hunger_reduction + raw.consume_thirst_reduction, made.definition_id)
	assert_eq(cooked, {"dirty_water": "boiled_water", "raw_egg": "boiled_egg", "raw_fish": "grilled_fish", "raw_meat": "grilled_meat", "raw_potato": "baked_potato"} as Dictionary[String, String])
	var bad: ItemDefinition = ItemDefinition.new()
	bad.definition_id = "bad_food"
	bad.cooked_item_id = "grilled_meat"
	assert_false(bad.validate().is_empty(), "cooking takes time")
	var stove: StructureDefinition = StructureDefinition.new()
	stove.definition_id = "bad_stove"
	stove.fuel_item_id = WOOD
	assert_false(stove.validate().is_empty(), "a fire holds at least one piece of wood")
