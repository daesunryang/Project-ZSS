extends TestCase
## F-38 (docs/09 §15.3.4): the zombies of a generated cell that the zombie
## limit has no room for are not lost. The cell is built, stays "not
## complete" and gets its zombies later:
##   - while it is in memory, as soon as its area has room and nobody is
##     near (the cell is not simulated);
##   - after it left memory, when it is loaded the next time, also after a
##     server restart (real files);
##   - never twice, and never in a cell a player is in or next to.
## The limit itself: zombie_area_budget_test.gd.

const WORLD: String = "zombie_deferred_world"
const TICK: float = 0.1
const NEVER: float = 1.0e9
const SEED: int = 20261123
const CELL_M: float = 50.0
const KIND_ZOMBIE: String = ZombieService.ENTITY_KIND_ZOMBIE
const DRAIN_TICKS: int = 5000
## More than deferred_spawn_retry_sec (1 s) of ticks.
const RETRY_TICKS: int = 12
## Cells around a spot that must hold no generated zombie for it to be quiet.
const QUIET_RADIUS_CELLS: int = 4

var _root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_root = "user://test_saves/zombie_deferred_%d" % Time.get_ticks_usec()


func after_each() -> void:
	SaveService.remove_tree(_root)
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

## The shipped composition and generated map; every town cell asks for two
## zombies; nothing moves by itself. Cells leave memory only when a test
## releases them.
func _config(limit: int) -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.health_recovery_per_world_sec = 0.0
	config.survival.respawn_delay_sec = NEVER
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.zombie.max_active_zombies = limit
	config.zombie.wander_speed_mps = 0.0
	config.zombie.sight_range_m = 0.0
	config.zombie.corpse_remove_delay_sec = 0.0
	config.dev_seed = DevWorldSeed.new()
	config.world_cells = WorldCellSettings.new()
	config.world_cells.refresh_period_sec = 0.0
	config.world_cells.preload_lookahead_sec = 0.0
	config.world_cells.deactivate_delay_sec = 0.0
	config.world_cells.unload_delay_sec = NEVER
	config.world_cells.max_preload_loads_per_refresh = 1000
	config.procedural_map = (ProceduralMapSettings.load_or_null() as ProceduralMapSettings).duplicate(true) as ProceduralMapSettings
	config.procedural_map.world_seed = SEED
	config.procedural_map.town_zombies_per_cell_max = 2
	config.procedural_map.town_zombie_percent = 100
	config.procedural_map.roadside_zombie_percent = 0
	config.procedural_map.wild_zombie_per_10000 = 0
	return config


func _world(config: CompositionConfig) -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(WorldCellStore.new())
	if world.seed_new_world(DevWorldSeed.new()) != OK:
		fail("test setup: the world could not be seeded")
	return world


func _start(config: CompositionConfig) -> ServerWorld:
	var world: ServerWorld = WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)
	if world == null:
		fail("the world could not be created or loaded")
	return world


func _map(world: ServerWorld) -> ProceduralMapService:
	return world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _cells(world: ServerWorld) -> WorldCellService:
	return world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService


func _drain(world: ServerWorld) -> void:
	for _tick: int in range(DRAIN_TICKS):
		if _map(world).pending_cell_count() == 0:
			return
		world.step_systems(TICK)
	fail("the generated cells were not finished in %d ticks" % DRAIN_TICKS)


func _steps(world: ServerWorld, ticks: int) -> void:
	for _tick: int in range(ticks):
		world.step_systems(TICK)


## The largest town away from the start: {corner, radius_m}.
func _largest_town(world: ServerWorld) -> Dictionary:
	var best: Dictionary = {}
	for town: Dictionary in _map(world).generator().towns():
		if bool(town[ProceduralMapGenerator.KEY_TOWN_HOME]):
			continue
		if best.is_empty() or float(town[ProceduralMapGenerator.KEY_TOWN_RADIUS_M]) > float(best[ProceduralMapGenerator.KEY_TOWN_RADIUS_M]):
			best = town
	if best.is_empty():
		fail("test setup: the map has no town away from the start")
	return best


## `count` cells near the middle of the largest town whose plan has
## buildings and exactly two zombies, no two of them neighbours.
func _zombie_cells(world: ServerWorld, count: int) -> Array[Vector2i]:
	var corner: Vector2i = _largest_town(world)[ProceduralMapGenerator.KEY_TOWN_CORNER]
	var found: Array[Vector2i] = []
	for x: int in range(corner.x - 4, corner.x + 5, 2):
		for z: int in range(corner.y - 4, corner.y + 5, 2):
			var plan: ProceduralCellPlan = _map(world).generator().plan_cell(Vector2i(x, z))
			if plan.zombie_positions.size() == 2 and not plan.buildings.is_empty() and found.size() < count:
				found.append(Vector2i(x, z))
	if found.size() < count:
		fail("test setup: not enough town cells with two zombies")
	return found


## A cell far from the towns: no cell around it gets a zombie.
func _quiet_position(world: ServerWorld) -> Vector3:
	var maker: ProceduralMapGenerator = _map(world).generator()
	for x: int in range(-70, 70, 9):
		for z: int in range(-70, 70, 9):
			var quiet: bool = true
			for near: Vector2i in world.cell_grid.cells_within(Vector2i(x, z), QUIET_RADIUS_CELLS):
				if not maker.plan_cell(near).zombie_positions.is_empty():
					quiet = false
					break
			if quiet:
				return world.cell_grid.cell_center(Vector2i(x, z))
	fail("test setup: no quiet place on the map")
	return Vector3.ZERO


## The clock only runs with a player online: one stands far from the towns.
func _join_far_away(world: ServerWorld) -> String:
	var player: PlayerState = world.join("alice")
	player.position = _quiet_position(world)
	_cells(world).refresh(world)
	_drain(world)
	return player.player_id


func _load(world: ServerWorld, cell: Vector2i) -> String:
	var cell_id: String = WorldCellGrid.id_of(cell)
	assert_true(_cells(world).load_cell_now(world, cell_id), "cell %s is loaded" % cell_id)
	_drain(world)
	return cell_id


func _zombies_in(world: ServerWorld, cell_id: String) -> PackedStringArray:
	var ids: PackedStringArray = world.cell_index.entities_in_cell(cell_id, KIND_ZOMBIE)
	ids.sort()
	return ids


func _is_recorded_complete(world: ServerWorld, cell_id: String) -> bool:
	return bool(_map(world).to_cell_document(cell_id).get(ProceduralMapService.KEY_COMPLETE, false))


# ------------------------------------------------------------ waiting in memory

func test_a_cell_without_room_waits_and_gets_its_zombies_when_room_frees() -> void:
	var world: ServerWorld = _world(_config(2))
	var map: ProceduralMapService = _map(world)
	var zombies: ZombieService = _zombies(world)
	_join_far_away(world)
	assert_eq(zombies.zombie_count(), 0, "test setup: nothing generated around the player")
	var picked: Array[Vector2i] = _zombie_cells(world, 2)
	var first: String = _load(world, picked[0])
	assert_eq(_zombies_in(world, first).size(), 2, "the first cell got its zombies")
	var second: String = _load(world, picked[1])
	assert_eq(_zombies_in(world, second).size(), 0, "no room: none of them yet")
	assert_true(map.is_cell_waiting_for_zombies(second))
	assert_true(map.is_cell_complete(second), "its buildings stand")
	assert_true(world.cell_index.count_in_cell(second, BuildingService.ENTITY_KIND_STRUCTURE) > 0)
	assert_false(_is_recorded_complete(world, second), "the record says: not complete")
	assert_eq(map.deferred_zombie_cells, 1)
	assert_eq(map.skipped_zombies, 0, "nothing was given up")
	_steps(world, 3 * RETRY_TICKS)
	assert_eq(zombies.zombie_count(), 2, "it waits as long as there is no room")
	assert_true(map.is_cell_waiting_for_zombies(second))
	# The first cell leaves memory: room.
	assert_eq(_cells(world).release_cells_now(world, PackedStringArray([first])), OK)
	assert_eq(zombies.zombie_count(), 0)
	_steps(world, RETRY_TICKS)
	var late: PackedStringArray = _zombies_in(world, second)
	assert_eq(late.size(), 2, "the waiting cell got its zombies")
	var planned: PackedVector3Array = map.generator().plan_cell(picked[1]).zombie_positions
	for index: int in range(late.size()):
		assert_true(planned.has(zombies.get_zombie(late[index]).position), "where the generator planned them")
	assert_false(map.is_cell_waiting_for_zombies(second))
	assert_true(_is_recorded_complete(world, second))
	assert_eq(map.waiting_zombie_cell_count(), 0)
	assert_eq(map.deferred_zombies_placed, 2)
	assert_eq(map.zombies_placed, 4)
	_steps(world, 3 * RETRY_TICKS)
	assert_eq(_zombies_in(world, second), late, "once")
	# The first cell comes back with the two it had (a restore is never refused).
	_load(world, picked[0])
	assert_eq(_zombies_in(world, first).size(), 2)
	assert_eq(map.zombies_placed, 4, "nothing new")


func test_a_waiting_cell_that_left_memory_tries_again_when_it_is_loaded() -> void:
	var world: ServerWorld = _world(_config(2))
	var map: ProceduralMapService = _map(world)
	var zombies: ZombieService = _zombies(world)
	_join_far_away(world)
	var picked: Array[Vector2i] = _zombie_cells(world, 2)
	var first: String = _load(world, picked[0])
	var second: String = _load(world, picked[1])
	var structures: int = world.cell_index.count_in_cell(second, BuildingService.ENTITY_KIND_STRUCTURE)
	assert_true(map.is_cell_waiting_for_zombies(second))
	assert_eq(_cells(world).release_cells_now(world, PackedStringArray([second])), OK)
	assert_eq(map.waiting_zombie_cell_count(), 0, "a cell that left memory is not looked at")
	# Loaded while there is still no room: it waits again, nothing is built twice.
	_load(world, picked[1])
	assert_true(map.is_cell_waiting_for_zombies(second))
	assert_eq(world.cell_index.count_in_cell(second, BuildingService.ENTITY_KIND_STRUCTURE), structures)
	assert_eq(_cells(world).release_cells_now(world, PackedStringArray([second, first])), OK)
	assert_eq(zombies.zombie_count(), 0)
	# Loaded with room: its zombies are there at once.
	_load(world, picked[1])
	var placed: PackedStringArray = _zombies_in(world, second)
	assert_eq(placed.size(), 2)
	assert_false(map.is_cell_waiting_for_zombies(second))
	assert_true(_is_recorded_complete(world, second))
	assert_eq(world.cell_index.count_in_cell(second, BuildingService.ENTITY_KIND_STRUCTURE), structures)
	assert_eq(_cells(world).release_cells_now(world, PackedStringArray([second])), OK)
	_load(world, picked[1])
	assert_eq(_zombies_in(world, second), placed, "the same two came back; no new ones")
	assert_eq(map.zombies_placed, 4)


func test_a_waiting_cell_survives_a_server_restart() -> void:
	var config: CompositionConfig = _config(2)
	var world: ServerWorld = _start(config)
	_join_far_away(world)
	var picked: Array[Vector2i] = _zombie_cells(world, 2)
	var first: String = _load(world, picked[0])
	var second: String = _load(world, picked[1])
	var first_zombies: PackedStringArray = _zombies_in(world, first)
	assert_eq(first_zombies.size(), 2)
	assert_true(_map(world).is_cell_waiting_for_zombies(second))
	var saved_rows: PackedStringArray = []
	for zombie_id: String in first_zombies:
		saved_rows.append(JSON.stringify(_zombies(world).get_zombie(zombie_id).to_dict()))
	assert_eq(_cells(world).get_store().save_cells(world, PackedStringArray()), OK, "the world is saved")
	world = null
	var restarted: ServerWorld = _start(config)
	assert_eq(_zombies(restarted).zombie_count(), 0, "no cell is in memory yet")
	_load(restarted, picked[1])
	assert_eq(_zombies_in(restarted, second).size(), 2, "the cell that waited gets its zombies after the restart")
	assert_true(_is_recorded_complete(restarted, second))
	_load(restarted, picked[0])
	assert_eq(_zombies_in(restarted, first), first_zombies, "the saved zombies came back as they were")
	for index: int in range(first_zombies.size()):
		assert_eq(JSON.stringify(_zombies(restarted).get_zombie(first_zombies[index]).to_dict()), saved_rows[index])
	assert_eq(_map(restarted).zombies_placed, 2, "only the two that had waited were placed")


# ------------------------------------------------------------ never in sight

func test_waiting_zombies_never_appear_in_a_simulated_cell() -> void:
	var config: CompositionConfig = _config(20)
	config.world_cells.unload_delay_sec = 0.0
	var world: ServerWorld = _world(config)
	var map: ProceduralMapService = _map(world)
	var zombies: ZombieService = _zombies(world)
	var corner: Vector2i = _largest_town(world)[ProceduralMapGenerator.KEY_TOWN_CORNER]
	var alice: PlayerState = world.join("alice")
	alice.position = Vector3(float(corner.x) * CELL_M + 0.5, 0.0, float(corner.y) * CELL_M + 0.5)
	_cells(world).refresh(world)
	_drain(world)
	assert_eq(zombies.zombie_count(), 20, "the area is full")
	var waiting_near: PackedStringArray = []
	var waiting_far: PackedStringArray = []
	for cell_id: String in _cells(world).loaded_cell_ids():
		if map.is_cell_waiting_for_zombies(cell_id):
			if world.is_cell_simulated(cell_id):
				waiting_near.append(cell_id)
			else:
				waiting_far.append(cell_id)
	assert_true(not waiting_near.is_empty() and not waiting_far.is_empty(), "test setup: cells wait near the player (%d) and in the outer ring (%d)" % [waiting_near.size(), waiting_far.size()])
	# The player kills what stands around; the corpses go.
	for zombie_id: String in zombies.zombie_ids():
		if world.is_simulated_at(zombies.get_zombie(zombie_id).position):
			assert_true(zombies.apply_damage_to_zombie(zombie_id, 1000.0, alice.player_id).ok)
	_steps(world, 3 * RETRY_TICKS)
	assert_true(zombies.zombie_count() <= 20, "never more than the limit: %d" % zombies.zombie_count())
	assert_true(map.deferred_zombies_placed > 0, "the outer ring filled up")
	for cell_id: String in waiting_near:
		assert_true(map.is_cell_waiting_for_zombies(cell_id), "%s is next to the player: it still waits" % cell_id)
		assert_eq(world.cell_index.count_in_cell(cell_id, KIND_ZOMBIE), 0)
	for zombie_id: String in zombies.zombie_ids():
		assert_false(world.is_simulated_at(zombies.get_zombie(zombie_id).position), "no zombie appeared near the player")
	var filled: int = 0
	for cell_id: String in waiting_far:
		if not map.is_cell_waiting_for_zombies(cell_id):
			assert_eq(world.cell_index.count_in_cell(cell_id, KIND_ZOMBIE), 2)
			filled += 1
	assert_true(filled > 0)
	# She walks on: the cells she leaves behind get theirs when they are
	# loaded the next time, or as soon as they are out of sight.
	alice.position += Vector3(4.0 * CELL_M, 0.0, 0.0)
	_cells(world).refresh(world)
	_drain(world)
	_steps(world, 3 * RETRY_TICKS)
	assert_true(zombies.zombie_count() <= 20)
