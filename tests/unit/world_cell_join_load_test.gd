extends TestCase
## F-37: a player who comes into an explored part of the world (join, new
## character, moved far away) no longer has every cell around it loaded on
## the server thread in one look (docs/09 §15.1.3, docs/15 §32). With
## background loading only the cell it stands in is loaded at once; the
## other needed cells come in from workers, nearest first, cells become
## ACTIVE as their neighbours come in, and the player stands still until
## the cells next to its own are in. The world that comes out is the one a
## join on the server thread makes.
##
## Workers are real WorkerThreadPool threads. A test that needs a worker to
## wait holds it with a semaphore; a test that needs a worker to be done
## waits for it by frames (never by wall time).

const WORLD: String = "cell_join_load_world"
const TICK: float = 0.1
const NEVER: float = 1.0e9
const MAX_WAIT_FRAMES: int = 600
const INPUT_TIMEOUT_MSEC: int = 1000
const SPAWN: Vector3 = Vector3(5.0, 0.0, 5.0)
const FLOOR: String = "dev_floor"
const WALL: String = "dev_wall"
const DOOR: String = "dev_door"
const KIND: String = BuildingService.ENTITY_KIND_STRUCTURE
const STRUCTURES: int = 7
## A player at SPAWN stands in OWN. The cells within 2 of it are active (25),
## the cells within 3 are needed (49).
const OWN: String = "cell_0_0"
const NEAR: String = "cell_1_0"
const MID: String = "cell_-2_1"
const FAR: String = "cell_3_-1"
const NEEDED_CELLS: int = 49
const ACTIVE_CELLS: int = 25
const S: Dictionary = {
	"unloaded": WorldCellLifecycle.State.UNLOADED,
	"loading": WorldCellLifecycle.State.LOADING,
	"preloaded": WorldCellLifecycle.State.PRELOADED,
	"active": WorldCellLifecycle.State.ACTIVE,
}

var _settings: WorldCellSettings = null
var _loaded_order: PackedStringArray = []


## Holds the worker of a cell until the test lets it go.
class GatedReader extends WorldCellStore.Reader:
	var _gate: Semaphore = null

	func _init(loaded: Dictionary, gate: Semaphore) -> void:
		super(loaded)
		_gate = gate

	func read() -> Dictionary:
		if _gate != null:
			_gate.wait()
		return _loaded


## A memory store whose worker reads can be held (one semaphore per cell)
## or made to fail.
class GatedStore extends WorldCellStore:
	var hold: bool = false
	var fail_read: Dictionary[String, bool] = {}
	var gates: Dictionary[String, Semaphore] = {}
	var reader_calls: PackedStringArray = []

	func load_cell_reader(cell_id: String) -> WorldCellStore.Reader:
		reader_calls.append(cell_id)
		var loaded: Dictionary = load_cell(cell_id)
		if fail_read.has(cell_id):
			loaded = {WorldCellStore.KEY_ERROR: ERR_FILE_CORRUPT, WorldCellStore.KEY_DOCUMENT: {}, WorldCellStore.KEY_WARNINGS: PackedStringArray(["injected read failure"])}
		var gate: Semaphore = null
		if hold:
			gate = Semaphore.new()
			gates[cell_id] = gate
		return GatedReader.new(loaded, gate)

	func release(cell_id: String) -> void:
		if gates.has(cell_id):
			gates[cell_id].post()
			gates.erase(cell_id)

	func release_all() -> void:
		for cell_id: String in gates.keys():
			release(cell_id)

	func calls_for(cell_id: String) -> int:
		return reader_calls.count(cell_id)


func before_each() -> void:
	GameLogger.set_capture(true)
	_loaded_order = []
	# 10 m cells on a 100 m map; the shape of the shipped settings: an active
	# radius of 2 and one more ring in memory, all of it needed at once.
	_settings = WorldCellSettings.new()
	_settings.cell_size_m = 10.0
	_settings.bounds_min_m = Vector2(-50.0, -50.0)
	_settings.bounds_max_m = Vector2(50.0, 50.0)
	_settings.active_radius_cells = 2
	_settings.preload_radius_cells = 3
	_settings.preload_lookahead_sec = 0.0
	_settings.deactivate_delay_sec = 0.0
	_settings.unload_delay_sec = 0.5
	_settings.refresh_period_sec = 0.0
	_settings.max_preload_loads_per_refresh = 1000
	# Every cell whose worker is done comes in in the next tick; the budget
	# of a tick has a test of its own.
	_settings.max_load_applies_per_tick = 1000
	_settings.max_loads_in_flight = 4
	_settings.retry_delay_sec = 3.0
	_settings.sync_load_radius_cells = 0


func after_each() -> void:
	GameLogger.set_capture(false)


func _config() -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.gameplay.world_half_extent_m = 50.0
	config.gameplay.player_spawn_position = SPAWN
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.health_recovery_per_world_sec = 0.0
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.zombie.wander_pause_min_sec = NEVER
	config.zombie.wander_pause_max_sec = NEVER
	config.building = BuildingSettings.new()
	config.building.instant_completion = true
	config.dev_seed = DevWorldSeed.new()
	config.world_cells = _settings
	return config


func _world(store: WorldCellStore, background: bool) -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	var cells: WorldCellService = _cells(world)
	cells.set_store(store)
	cells.set_background_loading(background)
	cells.cell_loaded.connect(func(cell_id: String) -> void: _loaded_order.append(cell_id))
	return world


func _cells(world: ServerWorld) -> WorldCellService:
	return world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService


func _building(world: ServerWorld) -> BuildingService:
	return world.get_system(BuildingService.SYSTEM_ID) as BuildingService


func _state(world: ServerWorld, cell_id: String) -> int:
	return _cells(world).state_of(cell_id)


func _wait_until(condition: Callable, max_frames: int = MAX_WAIT_FRAMES) -> bool:
	for frame: int in range(max_frames):
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


## Waits until every load that is on a worker is done (they are applied by
## the next ticks; nothing here depends on how long a worker took).
func _wait_for_workers(world: ServerWorld) -> void:
	var cells: WorldCellService = _cells(world)
	assert_true(await _wait_until(func() -> bool: return cells.ready_load_count() == cells.pending_load_count()), "the workers finish")


## Steps `ticks` ticks; before each one the workers that are busy finish,
## so what a tick finds does not depend on thread timing. After every tick
## the rule that must hold in every tick is checked.
func _run_settled(world: ServerWorld, ticks: int) -> void:
	for tick: int in range(ticks):
		await _wait_for_workers(world)
		world.step_systems(TICK)
		_assert_active_cells_border_only_cells_in_memory(world)


func _assert_active_cells_border_only_cells_in_memory(world: ServerWorld) -> void:
	var cells: WorldCellService = _cells(world)
	for cell_id: String in cells.active_cell_ids():
		for near: Vector2i in world.cell_grid.neighbours(WorldCellGrid.parse_id(cell_id) as Vector2i):
			if not cells.is_loaded(WorldCellGrid.id_of(near)):
				fail("active cell %s borders %s, which is not in memory" % [cell_id, WorldCellGrid.id_of(near)])
				return


## Ids of the cells exactly `distance` cells from the spawn cell, sorted.
func _ring(distance: int) -> PackedStringArray:
	var ids: PackedStringArray = []
	for cell: Vector2i in WorldCellGrid.new(_settings).ring(Vector2i.ZERO, distance):
		ids.append(WorldCellGrid.id_of(cell))
	ids.sort()
	return ids


## Fills one loaded cell of `world`: structures (one door, open), two items
## and, when asked for, two zombies (one hurt).
func _fill(world: ServerWorld, cell: Vector2i, with_zombies: bool) -> void:
	var cell_id: String = WorldCellGrid.id_of(cell)
	var base: Vector2i = Vector2i(cell.x * 10, cell.y * 10)
	var building: BuildingService = _building(world)
	var placed: Array[Array] = [[FLOOR, Vector2i(2, 2), 0], [FLOOR, Vector2i(3, 2), 1], [WALL, Vector2i(2, 2), 0], [WALL, Vector2i(3, 2), 0], [WALL, Vector2i(7, 7), 1], [WALL, Vector2i(7, 8), 1], [DOOR, Vector2i(7, 6), 1]]
	var door_id: String = ""
	for entry: Array in placed:
		var result: ActionResult = building.place_structure(world, str(entry[0]), base + (entry[1] as Vector2i), int(entry[2]))
		if not result.ok:
			fail("test setup: %s in %s was refused: %s" % [str(entry[0]), cell_id, result.reason])
			return
		door_id = str(result.event.get(BuildingService.KEY_STRUCTURE_ID, ""))
	assert_true(building.set_door_open(world, door_id, true).ok)
	var origin: Vector3 = Vector3(float(base.x), 0.0, float(base.y))
	world.inventory.spawn_world_item("dev_food_ration", 3, cell_id, origin + Vector3(4.5, 0.0, 5.25))
	world.inventory.spawn_world_item("dev_test_item", 1, cell_id, origin + Vector3(8.0, 0.5, 1.0))
	if with_zombies:
		var zombies: ZombieService = world.get_system(ZombieService.SYSTEM_ID) as ZombieService
		var hurt: String = str(zombies.spawn_zombie(world, origin + Vector3(7.0, 0.0, 3.0), 1.25).event["zombie_id"])
		zombies.spawn_zombie(world, origin + Vector3(1.5, 0.0, 8.0), -2.0)
		assert_true(zombies.apply_damage_to_zombie(hurt, 37.5, "test").ok)
		zombies.drain_events()
	building.drain_events()


## Cell documents as a save holds them ({cell_id: document}), filled by a
## world of their own. Zombies only where they are never simulated (FAR), so
## that what the cells hold does not depend on the tick they became active.
func _content(cell_ids: PackedStringArray) -> Dictionary:
	var donor: ServerWorld = ServerComposition.create_world(WORLD, _config())
	var documents: Dictionary = {}
	for cell_id: String in cell_ids:
		assert_true(_cells(donor).load_cell_now(donor, cell_id))
		_fill(donor, WorldCellGrid.parse_id(cell_id) as Vector2i, cell_id == FAR)
		documents[cell_id] = WorldCellStore.json_copy(donor.cell_document(cell_id))
		assert_eq(donor.cell_index.count_in_cell(cell_id, KIND), STRUCTURES)
	return documents


func _store(cell_ids: PackedStringArray, hold: bool) -> GatedStore:
	var store: GatedStore = GatedStore.new()
	store.replace_documents(_content(cell_ids))
	store.hold = hold
	return store


func _cell_text(world: ServerWorld, cell_id: String) -> String:
	return JSON.stringify(WorldCellStore.json_copy(world.cell_document(cell_id)), "", true, true)



## Tries to walk east for one tick; returns how far the player got.
func _try_to_walk(world: ServerWorld, player_id: String, sequence: int) -> float:
	var from: Vector3 = world.get_player(player_id).position
	assert_eq(world.set_move_input(player_id, sequence, Vector2(1.0, 0.0), 0.0, 0), "")
	world.step_movement(TICK, 0, INPUT_TIMEOUT_MSEC)
	return world.get_player(player_id).position.distance_to(from)


# ------------------------------------------------------------ the join itself

func test_a_join_loads_only_the_cell_the_player_stands_in_on_the_server_thread() -> void:
	var store: GatedStore = _store([OWN, NEAR, MID, FAR], true)
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	assert_eq(cells.load_count, 1, "one cell was loaded in the join")
	assert_eq(_loaded_order, PackedStringArray([OWN]))
	assert_eq(_state(world, OWN), S["preloaded"], "in memory, not simulated yet")
	assert_eq(world.cell_index.count_in_cell(OWN, KIND), STRUCTURES, "whole")
	assert_eq(cells.pending_load_count(), NEEDED_CELLS - 1, "every other needed cell is on a worker")
	assert_eq(cells.spread_load_count, NEEDED_CELLS - 1)
	assert_eq(cells.forced_load_count, 0, "this thread waited for no worker")
	assert_eq(cells.active_cell_ids().size(), 0, "nothing is simulated next to a cell that is not in memory")
	assert_eq(cells.waiting_active_cell_ids().size(), ACTIVE_CELLS, "every cell that should be simulated waits")
	assert_eq(cells.deferred_activation_count, ACTIVE_CELLS)
	assert_true(cells.is_player_arriving(player_id))
	assert_eq(cells.arrival_hold_count, 1)
	for cell_id: String in [NEAR, MID, FAR]:
		assert_eq(_state(world, cell_id), S["loading"], cell_id)
		assert_eq(world.cell_index.count_in_cell(cell_id), 0, cell_id + ": nothing of it is in memory")
		assert_false(world.is_cell_loaded(cell_id))
	store.release_all()
	cells.finish_pending_loads(world)
	assert_false(cells.is_player_arriving(player_id), "a settled world holds nobody")
	assert_eq(cells.active_cell_ids().size(), ACTIVE_CELLS)


func test_the_needed_cells_are_asked_for_nearest_first() -> void:
	var store: GatedStore = _store([NEAR, MID, FAR], true)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	var expected: PackedStringArray = []
	for distance: int in [1, 2, 3]:
		expected.append_array(_ring(distance))
	assert_eq(store.reader_calls, expected, "by distance from the player, then by id")
	assert_eq(expected.size(), NEEDED_CELLS - 1)
	store.release_all()
	store.hold = false
	await _run_settled(world, 6)
	assert_eq(_loaded_order.slice(1), expected, "and they came into memory in that order")
	assert_eq(_loaded_order[0], OWN)


func test_the_cells_come_in_within_the_apply_budget_of_a_tick() -> void:
	_settings.max_load_applies_per_tick = 1
	var store: GatedStore = _store([NEAR, MID, FAR], false)
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	var first_ring: int = _ring(1).size()
	for tick: int in range(first_ring - 1):
		var before: int = cells.load_count
		await _run_settled(world, 1)
		assert_eq(cells.load_count - before, 1, "one cell a tick")
		assert_true(cells.is_player_arriving(player_id), "a cell next to the player is still on its way")
		assert_eq(cells.active_cell_ids().size(), 0)
	await _run_settled(world, 1)
	assert_false(cells.is_player_arriving(player_id), "held for as many ticks as it has neighbours")
	assert_eq(cells.active_cell_ids(), PackedStringArray([OWN]))
	assert_true(cells.is_loaded(NEAR))
	await _run_settled(world, NEEDED_CELLS - 1 - first_ring - 1)
	assert_eq(cells.pending_load_count(), 1)
	assert_true(cells.active_cell_ids().size() < ACTIVE_CELLS)
	await _run_settled(world, 1)
	assert_eq(cells.pending_load_count(), 0)
	assert_eq(cells.loaded_cell_ids().size(), NEEDED_CELLS)
	assert_eq(cells.active_cell_ids().size(), ACTIVE_CELLS, "everything is there one tick per needed cell after the join")
	assert_eq(cells.forced_load_count, 0)


func test_a_world_nothing_was_saved_for_is_there_a_tick_after_the_join() -> void:
	var world: ServerWorld = _world(GatedStore.new(), true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	assert_eq(cells.pending_load_count(), NEEDED_CELLS - 1)
	await _run_settled(world, 1)
	assert_eq(cells.pending_load_count(), 0)
	assert_eq(cells.active_cell_ids().size(), ACTIVE_CELLS)
	assert_false(cells.is_player_arriving(player_id))


# ------------------------------------------------------------ active cells, the held player

func test_cells_become_active_as_their_neighbours_come_in() -> void:
	var store: GatedStore = _store([NEAR, MID, FAR], true)
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	var asked: PackedStringArray = store.reader_calls.duplicate()
	var first_ring: PackedStringArray = _ring(1)
	# Seven of the eight cells next to the player come in; the last is held.
	for index: int in range(first_ring.size() - 1):
		store.release(asked[index])
	assert_true(await _wait_until(func() -> bool: return cells.ready_load_count() == first_ring.size() - 1), "seven workers finish")
	for tick: int in range(2):
		world.step_systems(TICK)
		_assert_active_cells_border_only_cells_in_memory(world)
	assert_eq(cells.load_count, first_ring.size(), "the player's cell and seven around it")
	assert_eq(cells.active_cell_ids().size(), 0, "one neighbour of the player's cell is not in memory yet")
	assert_true(cells.is_player_arriving(player_id))
	assert_eq(world.player_movement_multiplier(player_id), 0.0)
	assert_eq(_try_to_walk(world, player_id, 1), 0.0, "the player stands still")
	# The last neighbour comes in: the player's cell is simulated and the
	# player is let go, while the rings further out are still on workers.
	store.release(asked[first_ring.size() - 1])
	assert_true(await _wait_until(func() -> bool: return cells.ready_load_count() == 1), "the eighth worker finishes")
	world.step_systems(TICK)
	_assert_active_cells_border_only_cells_in_memory(world)
	assert_eq(cells.active_cell_ids(), PackedStringArray([OWN]), "only the cell whose neighbours are all in memory")
	assert_eq(cells.waiting_active_cell_ids().size(), ACTIVE_CELLS - 1, "the others wait for the rings further out")
	assert_eq(cells.pending_load_count(), NEEDED_CELLS - 1 - first_ring.size())
	assert_false(cells.is_player_arriving(player_id))
	assert_eq(world.player_movement_multiplier(player_id), 1.0)
	assert_true(_try_to_walk(world, player_id, 2) > 0.0, "the player walks")
	# The second ring: the first ring becomes active; the third: all of it.
	for index: int in range(first_ring.size(), first_ring.size() + _ring(2).size()):
		store.release(asked[index])
	assert_true(await _wait_until(func() -> bool: return cells.ready_load_count() == _ring(2).size()), "the workers of the second ring finish")
	for tick: int in range(3):
		world.step_systems(TICK)
		_assert_active_cells_border_only_cells_in_memory(world)
	assert_eq(cells.active_cell_ids().size(), 1 + first_ring.size())
	assert_true(cells.is_loaded(MID))
	assert_eq(_state(world, FAR), S["loading"])
	store.release_all()
	store.hold = false
	await _run_settled(world, 4)
	assert_eq(cells.active_cell_ids().size(), ACTIVE_CELLS)
	assert_eq(cells.loaded_cell_ids().size(), NEEDED_CELLS)
	assert_eq(cells.waiting_active_cell_ids().size(), 0)
	assert_eq(cells.forced_load_count, 0, "nothing was waited for on the server thread")
	assert_eq(cells.arrival_hold_count, 1)
	for cell_id: String in [NEAR, MID, FAR]:
		assert_eq(store.calls_for(cell_id), 1, cell_id + " was read once")
		assert_eq(world.cell_index.count_in_cell(cell_id, KIND), STRUCTURES, cell_id)


func test_a_neighbour_that_cannot_be_loaded_does_not_hold_the_player_for_ever() -> void:
	var store: GatedStore = _store([NEAR, MID], false)
	store.fail_read[NEAR] = true
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	for tick: int in range(4):
		await _wait_for_workers(world)
		world.step_systems(TICK)
	assert_eq(cells.failed_load_count, 1)
	assert_eq(_state(world, NEAR), S["unloaded"], "it failed and is retried later, as a failed load always was")
	assert_false(cells.is_player_arriving(player_id))
	assert_eq(cells.pending_load_count(), 0)
	assert_eq(_state(world, OWN), S["active"])
	assert_true(_try_to_walk(world, player_id, 1) > 0.0)


func test_a_player_who_leaves_while_arriving_is_not_held_and_the_cells_are_read_once() -> void:
	var store: GatedStore = _store([NEAR, MID, FAR], true)
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	assert_true(cells.is_player_arriving(player_id))
	world.leave(player_id)
	assert_false(cells.is_player_arriving(player_id))
	store.release_all()
	store.hold = false
	assert_eq(world.join("alice").player_id, player_id)
	assert_true(cells.is_player_arriving(player_id), "back in the world, its cells are still on their way")
	await _run_settled(world, 4)
	assert_false(cells.is_player_arriving(player_id))
	assert_eq(cells.active_cell_ids().size(), ACTIVE_CELLS)
	assert_eq(store.reader_calls.size(), NEEDED_CELLS - 1, "no cell was asked for twice")
	assert_eq(world.cell_index.count_in_cell(NEAR, KIND), STRUCTURES)


func test_cancelling_the_loads_lets_the_held_player_go() -> void:
	var store: GatedStore = _store([NEAR], true)
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	assert_true(cells.is_player_arriving(player_id))
	store.release_all()
	cells.cancel_pending_loads()
	assert_false(cells.is_player_arriving(player_id))
	assert_eq(cells.waiting_active_cell_ids().size(), 0)
	assert_eq(cells.pending_load_count(), 0)
	assert_eq(_state(world, NEAR), S["unloaded"])


# ------------------------------------------------------------ moved far away, a new character

func test_a_player_moved_far_away_and_a_new_character_arrive_the_same_way() -> void:
	var store: GatedStore = _store([NEAR, MID, FAR, "cell_-5_-5", "cell_-4_-5"], false)
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	await _run_settled(world, 4)
	assert_eq(cells.active_cell_ids().size(), ACTIVE_CELLS)
	# Moved to the far corner of the map: one cell on this thread.
	store.hold = true
	var loads: int = cells.load_count
	world.get_player(player_id).position = Vector3(-45.0, 0.0, -45.0)
	world.step_systems(TICK)
	assert_eq(cells.load_count - loads, 1, "the cell the player stands in now")
	assert_eq(world.cell_index.count_in_cell("cell_-5_-5", KIND), STRUCTURES)
	assert_eq(_state(world, "cell_-4_-5"), S["loading"])
	assert_true(cells.is_player_arriving(player_id))
	assert_eq(cells.forced_load_count, 0)
	_assert_active_cells_border_only_cells_in_memory(world)
	store.release_all()
	store.hold = false
	await _run_settled(world, 12)
	assert_false(cells.is_player_arriving(player_id))
	assert_eq(_state(world, "cell_-5_-5"), S["active"])
	assert_eq(world.cell_index.count_in_cell("cell_-4_-5", KIND), STRUCTURES)
	assert_eq(_state(world, OWN), S["unloaded"], "the cells around the spawn point were saved and released")
	# A new character starts at the spawn point.
	store.hold = true
	loads = cells.load_count
	assert_true(world.start_new_character(player_id).ok)
	assert_eq(cells.load_count - loads, 1, "the spawn cell")
	assert_eq(_state(world, OWN), S["preloaded"])
	assert_eq(_state(world, NEAR), S["loading"])
	assert_true(cells.is_player_arriving(player_id))
	assert_eq(cells.forced_load_count, 0)
	store.release_all()
	store.hold = false
	await _run_settled(world, 12)
	assert_false(cells.is_player_arriving(player_id))
	assert_eq(_state(world, OWN), S["active"])
	assert_eq(world.cell_index.count_in_cell(NEAR, KIND), STRUCTURES)
	assert_eq(cells.failed_load_count, 0)


# ------------------------------------------------------------ parity, the old paths

func test_the_world_after_arriving_is_the_world_a_join_on_the_server_thread_makes() -> void:
	var content: Dictionary = _content([OWN, NEAR, MID, FAR])
	var plain_store: WorldCellStore = WorldCellStore.new()
	plain_store.replace_documents(content)
	var plain: ServerWorld = _world(plain_store, false)
	plain.join("alice")
	assert_eq(_cells(plain).load_count, NEEDED_CELLS, "without background loading the join loads every needed cell")
	assert_eq(_cells(plain).active_cell_ids().size(), ACTIVE_CELLS)
	for tick: int in range(30):
		plain.step_systems(TICK)
	var plain_order: PackedStringArray = _loaded_order.duplicate()
	_loaded_order = []
	var store: GatedStore = GatedStore.new()
	store.replace_documents(content)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	await _run_settled(world, 30)
	var cells: WorldCellService = _cells(world)
	assert_eq(_cells(plain).spread_load_count, 0)
	assert_eq(cells.spread_load_count, NEEDED_CELLS - 1)
	assert_eq(cells.forced_load_count, 0)
	assert_eq(cells.pending_load_count(), 0)
	var sorted_order: PackedStringArray = _loaded_order.duplicate()
	sorted_order.sort()
	plain_order.sort()
	assert_eq(sorted_order, plain_order, "the same cells came into memory (nearest first instead of by id)")
	assert_eq(cells.loaded_cell_ids(), _cells(plain).loaded_cell_ids())
	assert_eq(cells.active_cell_ids(), _cells(plain).active_cell_ids())
	assert_eq(cells.load_count, _cells(plain).load_count)
	for cell_id: String in [OWN, NEAR, MID, FAR]:
		assert_eq(world.cell_index.count_in_cell(cell_id, KIND), STRUCTURES, cell_id)
		assert_eq(_cell_text(world, cell_id), _cell_text(plain, cell_id), cell_id)
		assert_eq(world.cell_index.entities_in_cell(cell_id), plain.cell_index.entities_in_cell(cell_id), cell_id)
	var structure_ids: PackedStringArray = _building(world).structure_ids()
	var plain_structure_ids: PackedStringArray = _building(plain).structure_ids()
	structure_ids.sort()
	plain_structure_ids.sort()
	assert_eq(structure_ids, plain_structure_ids)
	assert_eq(world.ids.get_next_sequence(), plain.ids.get_next_sequence(), "no id was handed out differently")
	# Every cell holds the same (a memory store keeps what is in memory in
	# the world document in the order it came in, so that one text is
	# compared with real files below).
	for cell_id: String in cells.loaded_cell_ids():
		assert_eq(_cell_text(world, cell_id), _cell_text(plain, cell_id), cell_id)
	assert_eq(world.inventory.world_item_ids(), plain.inventory.world_item_ids())


func test_real_cell_files_give_the_same_save_after_arriving() -> void:
	var root: String = "user://test_saves/cell_join_load_%d" % Time.get_ticks_usec()
	var content: PackedStringArray = [OWN, NEAR, MID, FAR]
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(root), _config())
	var first: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(first)
	for cell_id: String in content:
		assert_true(_cells(first).load_cell_now(first, cell_id))
		_fill(first, WorldCellGrid.parse_id(cell_id) as Vector2i, cell_id == FAR)
	assert_eq(_cells(first).release_cells_now(first, content), OK)
	assert_eq(persistence.save(first), OK)
	first = null
	var save: SaveService = SaveService.new(root)
	var generation: int = save.current_generation(WORLD)
	# The same save, started twice: a join on the server thread, then one
	# that is spread over the ticks after it.
	var plain: ServerWorld = WorldPersistence.new(SaveService.new(root), _config()).load_or_create(WORLD)
	plain.join("alice")
	assert_eq(_cells(plain).load_count, NEEDED_CELLS)
	for tick: int in range(30):
		plain.step_systems(TICK)
	var world: ServerWorld = WorldPersistence.new(SaveService.new(root), _config(), false, Callable(), true).load_or_create(WORLD)
	var cells: WorldCellService = _cells(world)
	var player_id: String = world.join("alice").player_id
	assert_eq(cells.load_count, 1, "one cell file was read in the join")
	assert_eq(world.cell_index.count_in_cell(OWN, KIND), STRUCTURES)
	assert_true(cells.is_player_arriving(player_id))
	await _run_settled(world, 30)
	assert_eq(save.current_generation(WORLD), generation, "neither start wrote a save")
	assert_eq(cells.spread_load_count, NEEDED_CELLS - 1)
	assert_eq(cells.forced_load_count, 0)
	assert_eq(cells.failed_load_count, 0)
	assert_eq(cells.loaded_cell_ids(), _cells(plain).loaded_cell_ids())
	assert_eq(cells.active_cell_ids(), _cells(plain).active_cell_ids())
	for cell_id: String in content:
		assert_eq(world.cell_index.count_in_cell(cell_id, KIND), STRUCTURES, cell_id)
		assert_eq(_cell_text(world, cell_id), _cell_text(plain, cell_id), cell_id)
	assert_eq(world.ids.get_next_sequence(), plain.ids.get_next_sequence())
	# And what both would write is the same world.
	var documents: Dictionary = world.to_documents()
	var plain_documents: Dictionary = plain.to_documents()
	assert_eq(JSON.stringify(documents["cells"], "", true, true), JSON.stringify(plain_documents["cells"], "", true, true))
	assert_eq(JSON.stringify(documents["world_state"], "", true, true), JSON.stringify(plain_documents["world_state"], "", true, true))
	world = null
	plain = null
	SaveService.remove_tree(root)


func test_a_sync_radius_of_the_needed_ring_is_the_join_of_before() -> void:
	_settings.sync_load_radius_cells = _settings.preload_radius_cells
	var store: GatedStore = _store([NEAR, MID, FAR], true)
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	assert_eq(cells.load_count, NEEDED_CELLS)
	assert_eq(cells.active_cell_ids().size(), ACTIVE_CELLS)
	assert_eq(cells.pending_load_count(), 0)
	assert_eq(cells.spread_load_count, 0)
	assert_false(cells.is_player_arriving(player_id))
	var by_id: PackedStringArray = _loaded_order.duplicate()
	by_id.sort()
	assert_eq(_loaded_order, by_id, "in the order of their ids, as before")


func test_a_sync_radius_of_one_loads_the_cells_next_to_the_player_at_once() -> void:
	_settings.sync_load_radius_cells = 1
	var store: GatedStore = _store([NEAR, MID, FAR], true)
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	assert_eq(cells.load_count, 1 + _ring(1).size())
	assert_eq(world.cell_index.count_in_cell(NEAR, KIND), STRUCTURES)
	assert_eq(cells.active_cell_ids(), PackedStringArray([OWN]))
	assert_false(cells.is_player_arriving(player_id), "the cells next to it are in memory: it may walk")
	assert_eq(cells.pending_load_count(), NEEDED_CELLS - 1 - _ring(1).size())
	_assert_active_cells_border_only_cells_in_memory(world)
	store.release_all()
	cells.finish_pending_loads(world)
	assert_eq(cells.active_cell_ids().size(), ACTIVE_CELLS)


func test_without_background_loading_a_player_is_never_held() -> void:
	var store: GatedStore = _store([NEAR, MID, FAR], true)
	var world: ServerWorld = _world(store, false)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	assert_eq(cells.load_count, NEEDED_CELLS)
	assert_eq(cells.active_cell_ids().size(), ACTIVE_CELLS)
	assert_eq(store.reader_calls.size(), 0)
	assert_false(cells.is_player_arriving(player_id))
	assert_eq(cells.arrival_hold_count, 0)
	assert_eq(cells.deferred_activation_count, 0)
	assert_true(_try_to_walk(world, player_id, 1) > 0.0)


# ------------------------------------------------------------ F36-002: the pieces of a cheaper apply

func test_put_new_in_cell_is_put_for_each_with_one_signal() -> void:
	var one_by_one: WorldCellIndex = WorldCellIndex.new()
	var together: WorldCellIndex = WorldCellIndex.new()
	var signals: Array[Array] = []
	together.cells_changed.connect(func(previous: String, cell_id: String) -> void: signals.append([previous, cell_id]))
	for index: WorldCellIndex in [one_by_one, together]:
		index.put("zombie_000001", "zombie", "cell_0_0")
		index.put("structure_000002", KIND, "cell_1_1")
	signals.clear()
	var ids: PackedStringArray = ["structure_000003", "structure_000002", "structure_000004"]
	for entity_id: String in ids:
		one_by_one.put(entity_id, KIND, "cell_0_0")
	together.put_new_in_cell(ids, KIND, "cell_0_0")
	together.put_new_in_cell(PackedStringArray(), KIND, "cell_2_2")
	assert_eq(together.occupied_cell_ids(), one_by_one.occupied_cell_ids())
	assert_eq(together.occupied_cell_ids(), PackedStringArray(["cell_0_0"]), "the cell that lost its only entity is gone, an empty batch made none")
	assert_eq(together.size(), one_by_one.size())
	for kind: String in ["", KIND, "zombie"]:
		assert_eq(together.entities_in_cell("cell_0_0", kind), one_by_one.entities_in_cell("cell_0_0", kind), kind)
		assert_eq(together.count_in_cell("cell_0_0", kind), one_by_one.count_in_cell("cell_0_0", kind), kind)
	for entity_id: String in ids:
		assert_eq(together.cell_of(entity_id), "cell_0_0")
		assert_eq(together.kind_of(entity_id), KIND)
	assert_eq(signals, [["cell_1_1", "cell_0_0"], ["", "cell_0_0"]], "one for the entity that moved, one for the new ones")


func test_the_id_checks_answer_as_before_with_a_compiled_pattern() -> void:
	for id: String in ["structure_000001", "structure_7"]:
		assert_true(StructureInstance.is_valid_structure_id(id), id)
	for id: String in ["", "structure_", "structure_1a", "Structure_1", "container_1", " structure_1"]:
		assert_false(StructureInstance.is_valid_structure_id(id), id)
	for id: String in ["container_000001", "container_7"]:
		assert_true(ContainerInstance.is_valid_container_id(id), id)
	for id: String in ["", "container_", "structure_1", "container_x"]:
		assert_false(ContainerInstance.is_valid_container_id(id), id)
	for id: String in ["dev_wall", "a", "a1_b2"]:
		assert_true(ItemInstance.is_valid_definition_id(id), id)
	for id: String in ["", "1a", "Dev_wall", "dev-wall", "_a"]:
		assert_false(ItemInstance.is_valid_definition_id(id), id)
	assert_eq(WorldCellGrid.parse_id("cell_-3_12"), Vector2i(-3, 12))
	for id: String in ["", "cell_1", "cell_01_2", "cell_+1_2", "cell_-0_1", "cell_1_2_3"]:
		assert_null(WorldCellGrid.parse_id(id), id)
