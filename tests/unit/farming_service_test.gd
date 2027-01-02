extends TestCase
## F-7 (docs/09 §15.5.2): players plant, water, harvest and take rain water in a
## server world. Pure rules: farming_rules_test.gd. Network:
## farming_net_test.gd. The shipped definitions are used on purpose.

const TICK: float = 0.05
const DAY: int = 86400
const SPAWN: Vector3 = Vector3(5.5, 0.0, 5.5)
const TILE: Vector2i = Vector2i(6, 5)
const FAR_AWAY: Vector3 = Vector3(15.5, 0.0, 5.5)
const WATER: String = "dirty_water"

var _config: CompositionConfig = null
var _world: ServerWorld = null
var _building: BuildingService = null
var _farming: FarmingService = null
var _crafting: CraftingService = null
var _alice: PlayerState = null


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
	_world = ServerComposition.create_world("farming_world", _config)
	_world.seed_new_world(DevWorldSeed.new())
	_building = _world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	_farming = _world.get_system(FarmingService.SYSTEM_ID) as FarmingService
	_crafting = _world.get_system(CraftingService.SYSTEM_ID) as CraftingService
	_alice = _world.join("alice")


func after_each() -> void:
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _put(definition_id: String, tile: Vector2i = TILE) -> StructureInstance:
	var placed: ActionResult = _building.place_completed_structure(_world, definition_id, tile, 0)
	assert_true(placed.ok, placed.reason)
	return _building.get_structure(str(placed.event[BuildingService.KEY_STRUCTURE_ID]))


func _give(definition_id: String, quantity: int = 1, player: PlayerState = _alice) -> void:
	assert_true(_world.inventory.add_items(player.inventory_id, {definition_id: quantity}).ok, "setup: " + definition_id)


func _carried(definition_id: String, player: PlayerState = _alice) -> int:
	return ConstructionTestKit.carried(_world, player, definition_id)


func _item(definition_id: String, player: PlayerState = _alice) -> String:
	return ConstructionTestKit.stacks(_world, player, definition_id)[0]


## Tends with the first stack of `definition_id`, "" = with nothing. The reason.
func _tend(piece: StructureInstance, definition_id: String = "", player: PlayerState = _alice) -> String:
	return _farming.try_tend(_world, player.player_id, piece.structure_id, _item(definition_id, player) if not definition_id.is_empty() else "").reason


func _run(seconds: float) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		_world.step_systems(TICK)


## Calendar time alone goes by.
func _pass(seconds: int) -> void:
	_world.clock.world_time_sec += float(seconds)


func _row(piece: StructureInstance) -> Array:
	var row: Dictionary = _building.public_row(piece)
	return [row[BuildingService.KEY_CROP], row[BuildingService.KEY_GROWTH], row[BuildingService.KEY_WATER]]


## Why the works that ended since the last call did.
func _endings() -> PackedStringArray:
	var reasons: PackedStringArray = []
	for event: Dictionary in _crafting.drain_events():
		if str(event["recipe_id"]).is_empty():
			reasons.append(event["reason"])
	return reasons


func _plant(piece: StructureInstance, seed_id: String) -> void:
	_give(seed_id)
	assert_eq(_tend(piece, seed_id), "")
	_run(FarmingService.WORK_SEC + 0.2)
	assert_eq(_endings(), PackedStringArray([CraftingService.STOP_FINISHED]))


# ------------------------------------------------------------ tests

func test_from_seed_to_harvest() -> void:
	var bed: StructureInstance = _put("garden_bed")
	assert_eq(_row(bed), ["", 0, 0])
	_give("lettuce_seeds", 3)
	_give(WATER, 2)
	assert_eq(_tend(bed, "lettuce_seeds"), "")
	assert_eq([_crafting.rows()[0]["recipe_id"], _crafting.rows()[0]["place_id"]], [FarmRules.ACTION_PLANT, bed.structure_id], "everybody sees who kneels where")
	_run(FarmingService.WORK_SEC - 0.5)
	assert_eq([_row(bed), _carried("lettuce_seeds")], [["", 0, 0], 3], "it takes its time")
	_run(1.0)
	assert_eq([_row(bed), _carried("lettuce_seeds")], [["lettuce", 0, 0], 2], "one seed")
	assert_eq(_tend(bed, WATER), "")
	assert_eq([_row(bed)[2], _carried(WATER)], [1, 1], "one water, at once")
	_pass(DAY / 2)
	assert_eq(_row(bed), ["lettuce", 50, 1])
	_pass(DAY / 2)
	assert_eq(_row(bed), ["lettuce", 100, 0])
	var xp: int = _skills().xp_of(_alice.player_id, SkillCatalog.FARMING)
	assert_eq(_tend(bed), "", "harvesting needs nothing")
	_run(FarmingService.WORK_SEC + 0.2)
	assert_eq(_carried("lettuce"), 1)
	assert_true(_carried("lettuce_seeds") in [3, 4], "one or two seeds come back")
	assert_eq(_row(bed), ["", 0, 0])
	assert_eq(_skills().xp_of(_alice.player_id, SkillCatalog.FARMING) - xp, FarmingService.XP_PER_DAY)
	assert_eq(_tend(bed, "lettuce_seeds"), "", "and again")


func _skills() -> SkillService:
	return _world.get_system(SkillService.SYSTEM_ID) as SkillService


func test_every_crop_comes_out_as_approved_and_a_master_gets_half_as_much_more() -> void:
	var bed: StructureInstance = _put("garden_bed")
	for master: bool in [false, true]:
		if master:
			assert_true(_skills().add_xp(_alice.player_id, SkillCatalog.FARMING, 100000).ok)
		for crop: CropDefinition in _config.crops.all():
			_plant(bed, crop.seed_id)
			var left: int = crop.grow_sec
			while left > 0:
				_give(WATER)
				assert_eq(_tend(bed, WATER), "", crop.crop_id)
				_pass(DAY)
				left -= DAY
			var before: int = _carried(crop.produce_id)
			var level: int = _skills().level_of(_alice.player_id, SkillCatalog.FARMING)
			assert_eq(_tend(bed), "", crop.crop_id)
			_run(FarmingService.WORK_SEC + 0.2)
			var got: int = _carried(crop.produce_id) - before
			# (Enough harvests, and a beginner is none any more.)
			var exact: float = crop.produce_quantity * (1.5 if master else 1.0 + 0.5 * (level - 1) / (_skills().settings().max_level - 1))
			assert_true(got in [floori(exact), ceili(exact)], "%s at level %d: %d" % [crop.crop_id, level, got])
			_endings()
			# Thirteen harvests are more than anybody carries.
			assert_true(_world.inventory.drop_all_items(_alice.inventory_id, _world.cell_id_at(SPAWN), SPAWN).ok)


func test_what_a_bed_refuses() -> void:
	var bed: StructureInstance = _put("garden_bed")
	_give("dev_wood")
	_give("tomato_seeds", 2)
	_give(WATER, 3)
	assert_eq(_tend(bed), FarmingService.REASON_SEEDS_MISSING)
	assert_eq(_tend(bed, "dev_wood"), FarmingService.REASON_SEEDS_MISSING)
	assert_eq(_tend(bed, WATER), FarmingService.REASON_SEEDS_MISSING, "first something has to grow")
	var bob: PlayerState = _world.join("bob")
	_give("radish_seeds", 1, bob)
	assert_eq(_farming.try_tend(_world, _alice.player_id, bed.structure_id, _item("radish_seeds", bob)).reason, FarmingService.REASON_SEEDS_MISSING, "what somebody else carries")
	assert_eq(_farming.try_tend(_world, _alice.player_id, "structure_999999", "").reason, BuildingService.REASON_UNKNOWN_STRUCTURE)
	assert_eq(_farming.try_tend(_world, "player_000099", bed.structure_id, "").reason, ServerWorld.REASON_NOT_ONLINE)
	assert_eq(_tend(_put("workbench", Vector2i(5, 6))), BuildingService.REASON_NOT_USABLE)
	_alice.position = FAR_AWAY
	assert_eq(_tend(bed, "tomato_seeds"), BuildingService.REASON_TOO_FAR)
	_alice.position = SPAWN
	_plant(bed, "tomato_seeds")
	assert_eq(_tend(bed), FarmingService.REASON_WATER_MISSING)
	assert_eq(_tend(bed, "tomato_seeds"), FarmingService.REASON_WATER_MISSING, "one thing a bed")
	assert_eq([_tend(bed, WATER), _tend(bed, WATER)], ["", ""])
	assert_eq(_tend(bed, WATER), FarmingService.REASON_SOIL_WET)
	assert_eq(_carried(WATER), 1, "a refused water is still there")
	# A blueprint grows nothing.
	var plan: ActionResult = _building.place_structure(_world, "garden_bed", Vector2i(6, 6), 0)
	assert_eq(_tend(_building.get_structure(str(plan.event[BuildingService.KEY_STRUCTURE_ID])), WATER), BuildingService.REASON_NOT_USABLE)
	(_world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService).apply_damage(_alice.player_id, DamageInput.create("test_source", BodyPart.Part.TORSO, Wound.Type.BRUISE, 100000.0))
	assert_eq(_tend(bed), "player_dead")


func test_any_clean_water_will_do() -> void:
	var bed: StructureInstance = _put("garden_bed")
	_plant(bed, "strawberry_seeds")
	for water: String in FarmRules.WATER_ITEMS:
		_give(water)
		assert_eq(_tend(bed, water), "", water)
		assert_eq(_carried(water), 0, water)
		_pass(DAY)
	assert_eq(_row(bed), ["strawberry", 60, 0])


func test_who_gets_up_has_planted_nothing() -> void:
	var bed: StructureInstance = _put("garden_bed")
	_give("raw_potato", 2)
	var causes: Dictionary[String, Callable] = {
		CraftingService.STOP_MOVED: func() -> void: _alice.position += Vector3(1.0, 0.0, 0.0),
		CraftingService.STOP_STOPPED: func() -> void: _crafting.try_stop(_world, _alice.player_id),
		CraftingRules.REASON_MATERIALS_MISSING: func() -> void: _world.try_drop_item(_alice.player_id, _item("raw_potato")),
	}
	for reason: String in causes:
		assert_eq(_tend(bed, "raw_potato"), "", reason)
		assert_eq(_tend(bed, "raw_potato"), CraftingService.REASON_ALREADY_CRAFTING)
		_run(1.0)
		causes[reason].call()
		_run(FarmingService.WORK_SEC)
		assert_eq(_endings(), PackedStringArray([reason]))
		assert_eq(_row(bed), ["", 0, 0])
		_alice.position = SPAWN
	assert_eq(ConstructionTestKit.lying(_world, "raw_potato"), 2)


func test_two_at_one_bed() -> void:
	var bed: StructureInstance = _put("garden_bed")
	var bob: PlayerState = _world.join("bob")
	_give("tomato_seeds")
	_give("radish_seeds", 1, bob)
	assert_eq(_tend(bed, "tomato_seeds"), "")
	_run(0.5)
	assert_eq(_tend(bed, "radish_seeds", bob), "")
	_run(FarmingService.WORK_SEC + 0.5)
	assert_eq(_endings(), PackedStringArray([CraftingService.STOP_FINISHED, FarmingService.REASON_GARDEN_CHANGED]))
	assert_eq([_row(bed)[0], _carried("radish_seeds", bob)], ["tomato", 1], "who comes second keeps the seed")
	bed.ripe_at_sec = 0
	assert_eq([_tend(bed), _tend(bed, "", bob)], ["", ""])
	_run(FarmingService.WORK_SEC + 0.5)
	assert_eq(_carried("tomato") + _carried("tomato", bob), 5, "one harvest")
	# The bed is taken down under the hands.
	_endings()
	assert_eq(_tend(bed, "radish_seeds", bob), "")
	assert_true(_building.remove_structure(_world, bed.structure_id).ok)
	_run(FarmingService.WORK_SEC + 0.5)
	assert_eq(_endings(), PackedStringArray([FarmingService.REASON_GARDEN_CHANGED]))
	assert_eq(_carried("radish_seeds", bob), 1)


func test_a_harvest_without_room_lies_at_the_feet() -> void:
	var bed: StructureInstance = _put("garden_bed")
	_plant(bed, "strawberry_seeds")
	bed.ripe_at_sec = 0
	for index: int in _world.inventory.capacity_of(_alice.inventory_id):
		_give("dev_melee_pipe")
	assert_eq(_tend(bed), "")
	_run(FarmingService.WORK_SEC + 0.2)
	assert_eq([_carried("strawberry"), ConstructionTestKit.lying(_world, "strawberry")], [0, 6])


func test_a_barrel_gives_five_waters_at_a_time_and_only_what_finds_room() -> void:
	var barrel: StructureInstance = _put("rain_barrel")
	assert_eq(_tend(barrel), FarmingService.REASON_BARREL_EMPTY)
	_pass(DAY)
	assert_eq(_row(barrel), ["", 0, 12])
	assert_eq(_tend(barrel), "")
	assert_eq([_row(barrel)[2], _carried(WATER)], [7, 5])
	assert_eq([_tend(barrel), _tend(barrel)], ["", ""])
	assert_eq([_row(barrel)[2], _carried(WATER)], [0, 12])
	assert_eq(_tend(barrel), FarmingService.REASON_BARREL_EMPTY)
	_pass(9 * DAY)
	assert_eq(_row(barrel)[2], 20)
	# Three more fit on the stack of two, then the bag is full.
	while _world.inventory.items_in_inventory(_alice.inventory_id).size() < _world.inventory.capacity_of(_alice.inventory_id):
		_give("dev_melee_pipe")
	assert_eq(_tend(barrel), "")
	assert_eq([_row(barrel)[2], _carried(WATER)], [17, 15])
	assert_eq(_tend(barrel), InventoryService.REASON_INVENTORY_FULL)
	assert_eq(_row(barrel)[2], 17, "nothing is spilt")


func test_built_by_hand_a_bed_begins_dry_and_a_barrel_empty() -> void:
	_pass(9 * DAY)
	for definition_id: String in ["garden_bed", "rain_barrel"]:
		var placed: ActionResult = _building.place_structure(_world, definition_id, TILE, 0)
		var piece: StructureInstance = _building.get_structure(str(placed.event[BuildingService.KEY_STRUCTURE_ID]))
		assert_eq(_row(piece), ["", 0, 0], "a blueprint holds nothing")
		_pass(DAY)
		assert_true(_building.complete_structure(_world, piece.structure_id).ok)
		assert_eq(_row(piece), ["", 0, 0], definition_id)
		_pass(DAY)
		assert_eq(_row(piece)[2], 12 if definition_id == "rain_barrel" else 0, definition_id)
		assert_true(_building.remove_structure(_world, piece.structure_id).ok)


func test_everybody_is_told_step_by_step_and_not_more() -> void:
	var bed: StructureInstance = _put("garden_bed")
	_plant(bed, "lettuce_seeds")
	_give(WATER)
	assert_eq(_tend(bed, WATER), "")
	_building.drain_events()
	var told: Array[int] = []
	# (A tenth of a percent a step.)
	for step: int in range(1001):
		_pass(DAY / 1000)
		_world.step_systems(1.0)
		for event: Dictionary in _building.drain_events():
			assert_eq([event["event_type"], event["cause"]], [BuildingService.EVENT_CHANGED, BuildingService.CAUSE_GARDEN])
			told.append(int(event[BuildingService.KEY_GROWTH]))
	assert_eq(told.size(), 20, str(told))
	assert_eq(told[-1], 100)
	_pass(5 * DAY)
	_run(2.0)
	assert_eq(_building.drain_events(), [] as Array[Dictionary], "a ripe one is told once")
	# A barrel: every water, until it is full.
	_building.remove_structure(_world, bed.structure_id)
	_put("rain_barrel")
	_building.drain_events()
	for step: int in range(25):
		_pass(7200)
		_world.step_systems(1.0)
	assert_eq(_building.drain_events().size(), 20)


func test_a_save_keeps_the_garden_and_it_grows_while_its_cell_is_away() -> void:
	var bed: StructureInstance = _put("garden_bed")
	var barrel: StructureInstance = _put("rain_barrel", Vector2i(5, 6))
	_plant(bed, "radish_seeds")
	_give(WATER, 2)
	assert_eq([_tend(bed, WATER), _tend(bed, WATER)], ["", ""])
	_pass(DAY / 2)
	var before: Array = [_row(bed), _row(barrel)]
	assert_eq(before, [["radish", 25, 2], ["", 0, 6]])
	var cell_id: String = bed.cell_id
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_building.to_cell_document(cell_id)))
	_building.release_cell(_world, cell_id)
	_pass(DAY)
	assert_eq(_building.restore_cell_document(_world, cell_id, saved), PackedStringArray())
	bed = _building.get_structure(bed.structure_id)
	barrel = _building.get_structure(barrel.structure_id)
	assert_eq([_row(bed), _row(barrel)], [["radish", 75, 1], ["", 0, 18]])
	_building.drain_events()
	_pass(DAY / 2)
	_run(1.5)
	assert_eq(_building.drain_events().size(), 2, "both are looked after again")
	assert_eq(_tend(bed), "", "ripe")


func test_what_no_saved_bed_may_hold() -> void:
	var bed: StructureInstance = _put("garden_bed")
	_plant(bed, "radish_seeds")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(bed.to_dict()))
	assert_not_null(StructureInstance.from_dict(saved))
	for bad: Dictionary in [{"crop_id": "Bad Id"}, {"crop_id": 5}, {"crop_id": ""}, {"crop_sec": 0}, {"crop_sec": 1.5}, {"ripe_at_sec": "1"}, {"dry_at_sec": null}]:
		assert_null(StructureInstance.from_dict(saved.merged(bad, true)), str(bad))
	# The document of any other piece is what it was.
	for key: String in [StructureInstance.KEY_CROP_ID, StructureInstance.KEY_CROP_SEC, StructureInstance.KEY_RIPE_AT, StructureInstance.KEY_DRY_AT]:
		assert_false(_put_wall().to_dict().has(key), key)


func _put_wall() -> StructureInstance:
	var id: String = _building.structure_id_at(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, Vector2i(8, 8), 0))
	return _building.get_structure(id) if not id.is_empty() else _put("dev_wall", Vector2i(8, 8))


func test_a_crop_that_left_the_game_only_leaves_the_bed() -> void:
	var bed: StructureInstance = _put("garden_bed")
	_plant(bed, "radish_seeds")
	bed.crop_id = "mandrake"
	bed.ripe_at_sec = 0
	assert_eq(_tend(bed), "")
	_run(FarmingService.WORK_SEC + 0.2)
	assert_eq(_row(bed), ["", 0, 0])
	assert_eq(_carried("radish"), 0)


func test_seeds_lie_in_houses_supermarkets_and_warehouses() -> void:
	var tables: LootTableCatalog = LootTableCatalog.load_directory()
	for table_id: String in ["dev_house", "gen_supermarket", "dev_warehouse"]:
		assert_true(tables.get_table(table_id).subtable_ids.has("seeds"), table_id)
	for crop: CropDefinition in _config.crops.all():
		assert_true(crop.seed_id == "raw_potato" or tables.get_table("seeds").item_definition_ids.has(crop.seed_id), crop.crop_id)
