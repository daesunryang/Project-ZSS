extends TestCase
## F-12 (docs/09 §15.4, §15.4.1): the window wall, the fence and its gate stop
## bodies but not sight, shots and blows; walls and closed doors stop blows
## too; a bed takes two tiles and is slept in. The client side of these
## pieces: window_fence_bed_view_test.gd.

const WORLD: String = "window_fence_bed_world"
const TICK: float = 0.05
const NEVER: float = 1.0e9
const INPUT_TIMEOUT_MSEC: int = 500
const SPAWN: Vector3 = Vector3(5.5, 0.0, 5.5)
const WALL: String = "dev_wall"
const DOOR: String = "dev_door"
const FLOOR: String = "dev_floor"
const WINDOW: String = "window_wall"
const FENCE: String = "fence"
const GATE: String = "fence_gate"
const BED: String = "bed"
const EAST: int = 1
const WEST: int = 3
## Yaw of a blow towards +X.
const AIM_EAST: float = -PI / 2.0
const FURNITURE: int = StructureGrid.Layer.FURNITURE
const TAKEN: String = BuildingService.REASON_SLOT_OCCUPIED


## One person who is no player and no zombie (the NPCs' place).
class Bystander extends MeleeTargetSource:
	var position: Vector3 = Vector3.ZERO
	var hits: int = 0

	func melee_target_ids() -> PackedStringArray:
		return PackedStringArray(["npc_000001"])

	func melee_target_position(_target_id: String) -> Vector3:
		return position

	func apply_melee_damage(_target_id: String, _amount: float, _attacker_id: String, _weapon: MeleeWeaponDefinition) -> ActionResult:
		hits += 1
		return ActionResult.success({"health_after": 1.0, "died": false})


var _building_settings: BuildingSettings = null
var _zombie_settings: ZombieSettings = null
var _cells: WorldCellSettings = null
var _alice: PlayerState = null
var _sequence: int = 0
var _now_msec: int = 0


func before_each() -> void:
	GameLogger.set_capture(true)
	_building_settings = BuildingSettings.new()
	_building_settings.instant_completion = true
	_zombie_settings = ZombieSettings.new()
	_zombie_settings.dev_spawn_count = 0
	_zombie_settings.ai_period_sec = 0.1
	_zombie_settings.ai_bucket_count = 1
	_zombie_settings.attack_windup_sec = 0.0
	_zombie_settings.wander_pause_min_sec = NEVER
	_zombie_settings.wander_pause_max_sec = NEVER
	_cells = WorldCellSettings.new()
	_cells.cell_size_m = 10.0
	_cells.bounds_min_m = Vector2(-50.0, -50.0)
	_cells.bounds_max_m = Vector2(50.0, 50.0)
	_cells.active_radius_cells = 1
	_cells.preload_radius_cells = 1
	_cells.preload_lookahead_sec = 0.0
	_cells.deactivate_delay_sec = 0.0
	_cells.unload_delay_sec = 0.5
	_cells.refresh_period_sec = 0.0
	_cells.max_preload_loads_per_refresh = 1000
	_sequence = 0
	_now_msec = 0


func after_each() -> void:
	GameLogger.set_capture(false)


func _world(store: WorldCellStore = null) -> ServerWorld:
	# from_defaults() hands out shared cached resources: replace, never edit.
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.gameplay.world_half_extent_m = 50.0
	config.gameplay.player_spawn_position = SPAWN
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.health_recovery_per_world_sec = 0.0
	config.survival.respawn_delay_sec = NEVER
	config.player_noise = PlayerNoiseSettings.new()
	config.player_noise.footstep_loudness = 0.0
	config.zombie = _zombie_settings
	config.building = _building_settings
	config.world_cells = _cells
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(store)
	world.seed_new_world(DevWorldSeed.new())
	# Cells are in memory only while somebody is there.
	_alice = world.join("alice")
	return world


func _building(world: ServerWorld) -> BuildingService:
	return world.get_system(BuildingService.SYSTEM_ID) as BuildingService


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _place(world: ServerWorld, definition_id: String, tile: Vector2i, rotation: int = 0) -> String:
	var result: ActionResult = _building(world).place_structure(world, definition_id, tile, rotation)
	assert_true(result.ok, "test setup: %s at %s: %s" % [definition_id, str(tile), result.reason])
	return str(result.event.get(BuildingService.KEY_STRUCTURE_ID, ""))


func _alice_at(position: Vector3) -> PlayerState:
	_alice.position = position
	return _alice


func _run(world: ServerWorld, seconds: float) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		world.step_systems(TICK)


## Walks +X for two seconds.
func _walk_east(world: ServerWorld, player: PlayerState) -> void:
	for index: int in range(40):
		_sequence += 1
		_now_msec += 10
		world.set_move_input(player.player_id, _sequence, Vector2(1.0, 0.0), 0.0, _now_msec)
		world.step_movement(TICK, _now_msec, INPUT_TIMEOUT_MSEC)


func _zombie_at(world: ServerWorld, position: Vector3, facing: Vector3) -> ZombieState:
	return _zombies(world).get_zombie(str(_zombies(world).spawn_zombie(world, position, ZombiePerception.yaw_towards(facing, 0.0)).event["zombie_id"]))


# ------------------------------------------------------------ data and grid

func test_the_four_pieces_are_what_they_are() -> void:
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	for definition_id: String in [WINDOW, FENCE, GATE]:
		var piece: StructureDefinition = catalog.get_definition(definition_id)
		assert_true(piece.is_edge() and piece.blocks_movement and piece.see_through and piece.player_buildable, definition_id)
		assert_eq(piece.is_door, definition_id == GATE, definition_id)
	assert_false(catalog.get_definition(WALL).see_through or catalog.get_definition(DOOR).see_through)
	var bed: StructureDefinition = catalog.get_definition(BED)
	assert_true(bed.placement == StructureDefinition.Placement.FURNITURE and bed.two_tiles and bed.is_bed() and bed.player_buildable)
	assert_eq(bed.rest_recovery, 1.5)
	assert_false(catalog.get_definition("workbench").is_bed())
	# What a definition may not say.
	var broken: StructureDefinition = catalog.get_definition(FLOOR).duplicate()
	broken.see_through = true
	assert_contains("; ".join(broken.validate()), "see_through")
	broken = catalog.get_definition(WALL).duplicate()
	broken.two_tiles = true
	assert_contains("; ".join(broken.validate()), "only furniture")
	broken = bed.duplicate()
	broken.rest_recovery = -1.0
	assert_contains("; ".join(broken.validate()), "rest_recovery")


func test_a_bed_takes_the_tile_in_front_of_it_as_well() -> void:
	var grid: StructureGrid = StructureGrid.new(1.0)
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	var bed: StructureDefinition = catalog.get_definition(BED)
	# [rotation, second tile, middle, the edge between the two tiles]
	for row: Array in [[0, Vector2i(3, 5), Vector3(3.5, 0.0, 5.0), Vector3i(3, 5, StructureGrid.Layer.EDGE_LOW_Z)], [1, Vector2i(2, 4), Vector3(3.0, 0.0, 4.5), Vector3i(3, 4, StructureGrid.Layer.EDGE_LOW_X)],
			[2, Vector2i(3, 3), Vector3(3.5, 0.0, 4.0), Vector3i(3, 4, StructureGrid.Layer.EDGE_LOW_Z)], [3, Vector2i(4, 4), Vector3(4.0, 0.0, 4.5), Vector3i(4, 4, StructureGrid.Layer.EDGE_LOW_X)]]:
		var second: Vector2i = row[1]
		assert_eq(StructureGrid.slots_of(bed, Vector2i(3, 4), row[0]), [Vector3i(3, 4, FURNITURE), Vector3i(second.x, second.y, FURNITURE)] as Array[Vector3i], str(row))
		assert_eq(grid.anchor_of(bed, Vector2i(3, 4), row[0]), row[2], str(row))
		assert_eq(StructureGrid.edge_inside(Vector2i(3, 4), row[0]), row[3], str(row))
	# Every other piece is where its one slot is.
	for definition_id: String in [WALL, FLOOR, "workbench"]:
		var piece: StructureDefinition = catalog.get_definition(definition_id)
		for rotation: int in range(StructureGrid.ROTATION_COUNT):
			var slot: Vector3i = StructureGrid.slot_of(piece.placement, Vector2i(3, 4), rotation)
			assert_eq(StructureGrid.slots_of(piece, Vector2i(3, 4), rotation), [slot] as Array[Vector3i])
			assert_eq(grid.anchor_of(piece, Vector2i(3, 4), rotation), grid.slot_anchor(slot))


func test_a_line_passes_the_edges_it_is_told_to() -> void:
	var grid: StructureGrid = StructureGrid.new(1.0)
	var near: int = StructureGrid.slot_key(Vector3i(1, 0, StructureGrid.Layer.EDGE_LOW_X))
	var far: int = StructureGrid.slot_key(Vector3i(2, 0, StructureGrid.Layer.EDGE_LOW_X))
	var from: Vector3 = Vector3(0.5, 0.0, 0.5)
	var to: Vector3 = Vector3(2.5, 0.0, 0.5)
	var both: Dictionary[int, bool] = {near: true, far: true}
	var near_only: Dictionary[int, bool] = {near: true}
	var far_only: Dictionary[int, bool] = {far: true}
	assert_true(grid.is_step_blocked(from, to, both))
	assert_true(grid.is_step_blocked(from, to, both, near_only), "the wall behind the window")
	assert_true(grid.is_step_blocked(from, to, both, far_only), "the wall before the window")
	assert_false(grid.is_step_blocked(from, to, both, both))
	# Through a corner: one way round has to let it pass.
	var corner: Dictionary[int, bool] = {}
	for slot: Vector3i in [Vector3i(1, 0, StructureGrid.Layer.EDGE_LOW_X), Vector3i(0, 1, StructureGrid.Layer.EDGE_LOW_Z)]:
		corner[StructureGrid.slot_key(slot)] = true
	var across: Vector3 = Vector3(1.5, 0.0, 1.5)
	assert_true(grid.is_step_blocked(from, across, corner))
	assert_false(grid.is_step_blocked(from, across, corner, near_only), "round by the window")


# ------------------------------------------------------------ bodies, sight, blows

## [piece, door open, a body passes, a line passes]
const PIECES: Array[Array] = [["", false, true, true], [WALL, false, false, false], [DOOR, false, false, false], [DOOR, true, true, true],
	[WINDOW, false, false, true], [FENCE, false, false, true], [GATE, false, false, true], [GATE, true, true, true], ["barricade", false, false, true]]


## A world with one piece between tile (5, 5) and tile (6, 5).
func _world_with(row: Array) -> ServerWorld:
	var world: ServerWorld = _world()
	if not str(row[0]).is_empty():
		var piece: String = _place(world, row[0], Vector2i(5, 5), EAST)
		if row[1]:
			assert_true(_building(world).set_door_open(world, piece, true).ok)
	return world


func test_who_and_what_gets_past_each_piece() -> void:
	_zombie_settings.sight_range_m = 0.0
	for row: Array in PIECES:
		var world: ServerWorld = _world_with(row)
		var alice: PlayerState = _alice_at(SPAWN)
		var beyond: Vector3 = SPAWN + Vector3.RIGHT
		assert_eq(not world.is_line_blocked(SPAWN, beyond), row[3], "line: %s" % str(row))
		assert_eq(not world.is_line_blocked(beyond, SPAWN), row[3], "line back: %s" % str(row))
		# A blow of a fist (reach 1.5 m) at a zombie, then at a person.
		var zombie: ZombieState = _zombie_at(world, beyond, Vector3.RIGHT)
		var health: float = zombie.health
		var combat: CombatService = world.get_system(CombatService.SYSTEM_ID) as CombatService
		var blow: ActionResult = combat.request_melee_attack(world, alice.player_id, AIM_EAST)
		assert_true(blow.ok, blow.reason)
		assert_eq(zombie.health < health, row[3], "blow at a zombie: %s" % str(row))
		# What an NPC picks to hit.
		var npc: NpcState = NpcState.new()
		npc.position = SPAWN
		zombie.position = beyond
		assert_eq(NpcFighting.nearest_zombie(world, npc, 1.5), zombie.zombie_id if row[3] else "", "an NPC's blow: %s" % str(row))
		assert_true(_zombies(world).apply_damage_to_zombie(zombie.zombie_id, 1.0e6, alice.player_id).ok)
		var person: Bystander = Bystander.new()
		person.position = beyond
		assert_eq(combat.add_target_source(person), OK)
		_run(world, 2.0)
		assert_true(combat.request_melee_attack(world, alice.player_id, AIM_EAST).ok)
		assert_eq(person.hits, 1 if row[3] else 0, "blow at a person: %s" % str(row))
		_walk_east(world, alice)
		assert_eq(alice.position.x > 6.0, row[2], "walking: %s at %s" % [str(row), str(alice.position)])


func test_a_window_still_being_built_stops_nobody() -> void:
	_building_settings.instant_completion = false
	var world: ServerWorld = _world_with([WINDOW, false])
	var alice: PlayerState = _alice_at(SPAWN)
	_walk_east(world, alice)
	assert_true(alice.position.x > 6.0, str(alice.position))


func test_a_zombie_sees_and_hits_through_a_window_and_over_a_fence() -> void:
	for row: Array in PIECES:
		if row[1]:
			continue
		var world: ServerWorld = _world_with(row)
		var alice: PlayerState = _alice_at(Vector3(6.2, 0.0, 5.5))
		var health: float = _survival(world).get_vitals(alice.player_id).health
		var zombie: ZombieState = _zombie_at(world, Vector3(5.4, 0.0, 5.5), Vector3.RIGHT)
		_run(world, 1.0)
		assert_eq(zombie.target_player_id == alice.player_id, row[3], "sees: %s" % str(row))
		assert_eq(_survival(world).get_vitals(alice.player_id).health < health, row[3], "hits: %s" % str(row))
		if not row[2]:
			assert_true(zombie.position.x < 6.0, "but does not climb: %s" % str(row))


func test_a_zombie_that_sees_you_over_a_fence_walks_around_it() -> void:
	var world: ServerWorld = _world()
	for z: int in range(3, 8):
		_place(world, FENCE, Vector2i(5, z), EAST)
	var alice: PlayerState = _alice_at(Vector3(9.5, 0.0, 5.5))
	var zombie: ZombieState = _zombie_at(world, Vector3(3.5, 0.0, 5.5), Vector3.RIGHT)
	_run(world, 0.3)
	assert_eq(zombie.state, ZombieState.State.CHASE, "it sees over the fence")
	_run(world, 6.0)
	assert_true(ZombiePerception.flat_distance(zombie.position, alice.position) <= _zombie_settings.attack_range_m, "it came around: %s" % str(zombie.position))


# ------------------------------------------------------------ placing a bed

func test_a_bed_needs_both_of_its_tiles() -> void:
	var world: ServerWorld = _world()
	var service: BuildingService = _building(world)
	var tile: Vector2i = Vector2i(3, 4)
	var head: Vector3i = Vector3i(3, 4, FURNITURE)
	var foot: Vector3i = Vector3i(3, 5, FURNITURE)
	# Furniture or a fire on either tile, and a wall through the middle.
	for row: Array in [["workbench", tile, 0], ["workbench", Vector2i(3, 5), 0], ["campfire", Vector2i(3, 5), 0], [BED, Vector2i(3, 6), 2], [WALL, tile, 2], [FENCE, Vector2i(3, 5), 0]]:
		var there: String = _place(world, row[0], row[1], row[2])
		assert_eq(service.place_structure(world, BED, tile, 0).reason, TAKEN, str(row))
		assert_true(service.remove_structure(world, there).ok)
	# Water under the second tile, and a river bank through the middle.
	service.set_static_blockers("lake", PackedInt64Array(), PackedInt64Array([StructureGrid.slot_key(Vector3i(3, 5, StructureGrid.Layer.TILE))]))
	assert_eq(service.place_structure(world, BED, tile, 0).reason, BuildingService.REASON_TERRAIN)
	service.set_static_blockers("lake", PackedInt64Array([StructureGrid.slot_key(StructureGrid.edge_inside(tile, 0))]), PackedInt64Array())
	assert_eq(service.place_structure(world, BED, tile, 0).reason, TAKEN)
	service.clear_static_blockers("lake")
	# The edge of the world.
	assert_eq(service.place_structure(world, BED, Vector2i(3, 49), 0).reason, BuildingService.REASON_OUT_OF_BOUNDS)
	assert_eq(service.structure_count(), 0)
	# Floors under it and walls around it are fine.
	_place(world, FLOOR, tile)
	_place(world, FLOOR, Vector2i(3, 5))
	_place(world, WALL, tile, 0)
	_place(world, WALL, tile, EAST)
	var bed: String = _place(world, BED, tile, 0)
	assert_eq([service.structure_id_at(head), service.structure_id_at(foot)], [bed, bed])
	# Now nothing else gets on either tile or through the middle.
	assert_eq(service.place_structure(world, "workbench", Vector2i(3, 5), 0).reason, TAKEN)
	assert_eq(service.place_structure(world, WALL, tile, 2).reason, TAKEN)
	assert_eq(service.place_structure(world, WALL, Vector2i(3, 5), 0).reason, TAKEN, "the same edge from the other side")
	_place(world, WALL, Vector2i(3, 5), 2)
	# Taking it away frees both.
	assert_true(service.remove_structure(world, bed).ok)
	assert_eq([service.structure_id_at(head), service.structure_id_at(foot)], ["", ""])
	_place(world, "workbench", Vector2i(3, 5))


func test_the_reach_to_a_bed_is_measured_to_its_middle() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = _alice_at(SPAWN)
	var reach: float = _building_settings.placement_range_m
	# The middle of a bed on tiles (5, 8) and (5, 9) is z = 9.
	alice.position = Vector3(5.5, 0.0, 9.0 - reach - 0.1)
	assert_eq(_building(world).try_place(world, alice.player_id, BED, Vector2i(5, 8), 0).reason, BuildingService.REASON_TOO_FAR)
	alice.position.z += 0.2
	assert_true(_building(world).try_place(world, alice.player_id, BED, Vector2i(5, 8), 0).ok)


func test_a_bed_across_two_cells_is_saved_once_and_comes_back_whole() -> void:
	var store: WorldCellStore = WorldCellStore.new()
	var world: ServerWorld = _world(store)
	var service: BuildingService = _building(world)
	var alice: PlayerState = _alice_at(SPAWN)
	_run(world, 1.0)
	# The bed belongs to cell (0, 0); its foot is in cell (0, 1).
	var bed: String = _place(world, BED, Vector2i(5, 9), 0)
	var window: String = _place(world, WINDOW, Vector2i(5, 5), EAST)
	var foot: Vector3i = Vector3i(5, 10, FURNITURE)
	assert_eq(world.cell_index.cell_of(bed), "cell_0_0")
	var before: Dictionary = service.get_structure(bed).to_dict()
	alice.position = Vector3(5.5, 0.0, 35.5)
	world.step_movement(TICK, 0, INPUT_TIMEOUT_MSEC)
	_run(world, 2.0)
	assert_false(service.has_structure(bed), "released")
	assert_eq(service.structure_id_at(foot), "")
	assert_eq(service.blocking_edge_count(), 0)
	alice.position = SPAWN
	world.step_movement(TICK, 0, INPUT_TIMEOUT_MSEC)
	_run(world, 1.0)
	assert_eq(service.get_structure(bed).to_dict(), before)
	assert_eq([service.structure_id_at(Vector3i(5, 9, FURNITURE)), service.structure_id_at(foot)], [bed, bed])
	assert_true(service.has_structure(window) and service.is_edge_blocked(Vector3i(6, 5, StructureGrid.Layer.EDGE_LOW_X)))
	assert_false(world.is_line_blocked(SPAWN, SPAWN + Vector3.RIGHT), "a window again, not a wall")
	# A document with two beds over each other is refused as a whole.
	for row: Array in [[5, false], [4, true]]:
		var fresh: ServerWorld = _world()
		var other: Dictionary = before.duplicate(true)
		other["structure_id"] = "structure_000901"
		other["transform"] = {"tile": [row[0], 8], "rotation": 0}
		var document: Dictionary = {"schema_version": BuildingService.CELL_SCHEMA_VERSION, BuildingService.KEY_STRUCTURES: [before, other]}
		assert_eq(_building(fresh).restore_cell_document(fresh, "cell_0_0", document).is_empty(), row[1], str(row))
		assert_eq(_building(fresh).structure_count(), 2 if row[1] else 0, str(row))


# ------------------------------------------------------------ sleeping in a bed

## Fatigue a player loses in ten world minutes of sleep.
func _fatigue_lost(world: ServerWorld, player: PlayerState) -> float:
	var vitals: PlayerVitals = _survival(world).get_vitals(player.player_id)
	vitals.fatigue = 90.0
	world.step_systems(600.0 / world.clock.time_scale)
	return 90.0 - vitals.fatigue


func test_who_lies_down_beside_a_bed_sleeps_in_it_and_rests_faster() -> void:
	var world: ServerWorld = _world()
	var service: BuildingService = _building(world)
	var bed: String = _place(world, BED, Vector2i(6, 5), 0)
	var middle: Vector3 = Vector3(6.5, 0.0, 6.0)
	var beside: Vector3 = Vector3(5.3, 0.0, 5.5)
	var alice: PlayerState = _alice_at(beside)
	var bob: PlayerState = world.join("bob")
	bob.position = Vector3(7.7, 0.0, 6.5)
	assert_true(_survival(world).start_rest(alice.player_id).ok)
	assert_eq([service.bed_of(alice.player_id), alice.position], [bed, middle])
	# One sleeper a bed: the other lies on the ground where it stands.
	assert_true(_survival(world).start_rest(bob.player_id).ok)
	assert_eq([service.bed_of(bob.player_id), bob.position], ["", Vector3(7.7, 0.0, 6.5)])
	var on_the_ground: float = _fatigue_lost(world, bob)
	assert_true(on_the_ground > 0.0)
	var in_the_bed: float = _fatigue_lost(world, alice)
	assert_true(absf(in_the_bed - on_the_ground * 1.5) < 0.001, "%f in the bed, %f on the ground" % [in_the_bed, on_the_ground])
	assert_eq(alice.position, middle, "it lies still")
	# Up again beside the bed, which is free for the next one.
	assert_true(_survival(world).stop_rest(alice.player_id).ok)
	assert_eq([service.bed_of(alice.player_id), alice.position], ["", beside])
	assert_true(_survival(world).stop_rest(bob.player_id).ok)
	assert_eq(bob.position, Vector3(7.7, 0.0, 6.5))
	assert_true(_survival(world).start_rest(bob.player_id).ok)
	assert_eq([service.bed_of(bob.player_id), bob.position], [bed, middle])


func test_a_bed_out_of_reach_unfinished_or_behind_a_wall_is_not_slept_in() -> void:
	var world: ServerWorld = _world()
	var service: BuildingService = _building(world)
	_place(world, BED, Vector2i(8, 5), 0)
	var alice: PlayerState = _alice_at(Vector3(8.5 - _building_settings.work_range_m - 0.05, 0.0, 6.0))
	assert_true(_survival(world).start_rest(alice.player_id).ok)
	assert_eq(service.bed_of(alice.player_id), "", "too far")
	assert_true(_survival(world).stop_rest(alice.player_id).ok)
	alice.position.x += 0.1
	assert_true(_survival(world).start_rest(alice.player_id).ok)
	assert_ne(service.bed_of(alice.player_id), "", "just near enough")
	assert_true(_survival(world).stop_rest(alice.player_id).ok)
	# Nobody lies down through a wall or a window.
	for definition_id: String in [WALL, WINDOW]:
		var pieces: Array[String] = [_place(world, definition_id, Vector2i(7, 5), WEST), _place(world, definition_id, Vector2i(7, 6), WEST)]
		assert_true(_survival(world).start_rest(alice.player_id).ok)
		assert_eq(service.bed_of(alice.player_id), "", definition_id)
		assert_true(_survival(world).stop_rest(alice.player_id).ok)
		for structure_id: String in pieces:
			assert_true(service.remove_structure(world, structure_id).ok)
	# Not in a bed that is still being built.
	_building_settings.instant_completion = false
	alice.position = Vector3(5.5, 0.0, 15.0)
	_place(world, BED, Vector2i(6, 14), 0)
	assert_true(_survival(world).start_rest(alice.player_id).ok)
	assert_eq(service.bed_of(alice.player_id), "", "a blueprint")


func test_what_ends_a_sleep_in_a_bed() -> void:
	var beside: Vector3 = Vector3(5.3, 0.0, 5.5)
	var middle: Vector3 = Vector3(6.5, 0.0, 6.0)
	for ending: String in ["demolished", "died", "left", "walled in"]:
		var world: ServerWorld = _world()
		var service: BuildingService = _building(world)
		var bed: String = _place(world, BED, Vector2i(6, 5), 0)
		var alice: PlayerState = _alice_at(beside)
		assert_true(_survival(world).start_rest(alice.player_id).ok)
		assert_eq(service.bed_of(alice.player_id), bed, ending)
		match ending:
			"demolished":
				# It sleeps on, on the ground and no faster.
				assert_true(service.remove_structure(world, bed).ok)
				assert_true(_survival(world).is_resting(alice.player_id))
				assert_eq(world.player_modifier(alice.player_id, PlayerModifier.FATIGUE_RECOVERY), 1.0)
				assert_true(_survival(world).stop_rest(alice.player_id).ok)
				assert_eq(alice.position, beside)
			"died":
				assert_true(_survival(world).apply_damage(alice.player_id, DamageInput.create("test_source", BodyPart.Part.TORSO, Wound.Type.BRUISE, 1.0e6)).ok)
				assert_eq(alice.position, beside, "the body lies beside the bed")
			"left":
				world.leave(alice.player_id)
				assert_eq(alice.position, beside, "it is back beside the bed")
			"walled in":
				# Somebody builds a wall along the bed meanwhile: nobody gets up through it.
				_place(world, WALL, Vector2i(6, 5), WEST)
				_place(world, WALL, Vector2i(6, 6), WEST)
				assert_true(_survival(world).stop_rest(alice.player_id).ok)
				assert_eq(alice.position, middle)
		assert_eq(service.bed_of(alice.player_id), "", ending)
