extends TestCase
## F-36: world cells read on a worker thread (docs/09 §15.1.2). The world
## that comes out is the one the load on the server thread makes (parity,
## memory store and real files), a cell is never half in memory, cells are
## applied in the order they were asked for and within the budget of a
## tick, a cell that is asked for again / needed / no longer wanted / in a
## save while it is LOADING, a read that fails on the worker, and a
## shutdown with loads on workers.
##
## Workers are real WorkerThreadPool threads. A test that needs a worker to
## wait holds it with a semaphore; a test that needs a worker to be done
## waits for it by frames (never by wall time).

const WORLD: String = "cell_bg_load_world"
const TEST_ROOT: String = "user://test_saves"
const TICK: float = 0.1
const NEVER: float = 1.0e9
const MAX_WAIT_FRAMES: int = 600
const SPAWN: Vector3 = Vector3(5.0, 0.0, 5.0)
const FLOOR: String = "dev_floor"
const WALL: String = "dev_wall"
const DOOR: String = "dev_door"
const KIND: String = BuildingService.ENTITY_KIND_STRUCTURE
## Cells of the outer preload ring of a player at SPAWN (distance 3) that
## the donor fills. Structures per cell: STRUCTURES.
const CONTENT_CELLS: PackedStringArray = ["cell_3_-1", "cell_3_0", "cell_3_1"]
const STRUCTURES: int = 7
const OUTER_CELLS: int = 24
const S: Dictionary = {
	"unloaded": WorldCellLifecycle.State.UNLOADED,
	"loading": WorldCellLifecycle.State.LOADING,
	"preloaded": WorldCellLifecycle.State.PRELOADED,
	"active": WorldCellLifecycle.State.ACTIVE,
}

var _settings: WorldCellSettings = null
var _root: String = ""
var _spawn: Vector3 = SPAWN
var _loaded_order: PackedStringArray = []


## Holds the worker of a cell until the test lets it go, and counts.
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
	## When not empty only these cells are held.
	var hold_only: Dictionary[String, bool] = {}
	var fail_read: Dictionary[String, bool] = {}
	var gates: Dictionary[String, Semaphore] = {}
	var reader_calls: PackedStringArray = []
	var save_calls: int = 0

	func load_cell_reader(cell_id: String) -> WorldCellStore.Reader:
		reader_calls.append(cell_id)
		var loaded: Dictionary = load_cell(cell_id)
		if fail_read.has(cell_id):
			loaded = {WorldCellStore.KEY_ERROR: ERR_FILE_CORRUPT, WorldCellStore.KEY_DOCUMENT: {}, WorldCellStore.KEY_WARNINGS: PackedStringArray(["injected read failure"])}
		var gate: Semaphore = null
		if hold and (hold_only.is_empty() or hold_only.has(cell_id)):
			gate = Semaphore.new()
			gates[cell_id] = gate
		return GatedReader.new(loaded, gate)

	func save_cells(world: ServerWorld, cell_ids: PackedStringArray) -> Error:
		save_calls += 1
		return super.save_cells(world, cell_ids)

	## Lets the worker of one cell go on.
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
	_root = TEST_ROOT.path_join("cell_bg_load_%d" % Time.get_ticks_usec())
	_spawn = SPAWN
	_loaded_order = []
	# 10 m cells on a 100 m map. The player's cell and its neighbours are
	# active, one more ring is needed at once and the ring after that (24
	# cells around a player in the middle) is the outer preload ring: the
	# cells that go to a worker.
	_settings = WorldCellSettings.new()
	_settings.cell_size_m = 10.0
	_settings.bounds_min_m = Vector2(-50.0, -50.0)
	_settings.bounds_max_m = Vector2(50.0, 50.0)
	_settings.active_radius_cells = 1
	_settings.preload_radius_cells = 3
	_settings.preload_lookahead_sec = 0.0
	_settings.deactivate_delay_sec = 0.0
	_settings.unload_delay_sec = 0.5
	_settings.refresh_period_sec = 0.0
	_settings.max_preload_loads_per_refresh = 1000
	_settings.max_load_applies_per_tick = 1
	_settings.max_loads_in_flight = 4
	_settings.retry_delay_sec = 3.0
	# F-37: these tests are about the outer ring. Every cell a player needs
	# is loaded in the look, as before F-37 (what a join does with the
	# shipped value is world_cell_join_load_test.gd).
	_settings.sync_load_radius_cells = _settings.preload_radius_cells


func after_each() -> void:
	SaveService.remove_tree(_root)
	GameLogger.set_capture(false)


func _config() -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.gameplay.world_half_extent_m = 50.0
	config.gameplay.player_spawn_position = _spawn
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


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _state(world: ServerWorld, cell_id: String) -> int:
	return _cells(world).state_of(cell_id)


func _log_has(text: String) -> bool:
	for line: String in GameLogger.captured_lines():
		if line.contains(text):
			return true
	return false


func _lines_with(text: String) -> PackedStringArray:
	var lines: PackedStringArray = []
	for line: String in GameLogger.captured_lines():
		if line.contains(text):
			# Without the timestamp in front of the level.
			lines.append(line.substr(line.find("[")))
	return lines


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
## so what a tick finds does not depend on thread timing.
func _run_settled(world: ServerWorld, ticks: int) -> void:
	for tick: int in range(ticks):
		await _wait_for_workers(world)
		world.step_systems(TICK)


## Fills one loaded cell of `world`: structures (one door, open), two items
## and two zombies (one hurt).
func _fill(world: ServerWorld, cell: Vector2i) -> void:
	var cell_id: String = WorldCellGrid.id_of(cell)
	var base: Vector2i = Vector2i(cell.x * 10, cell.y * 10)
	var building: BuildingService = _building(world)
	var placed: Array[Array] = [[FLOOR, Vector2i(2, 2), 0], [FLOOR, Vector2i(3, 2), 1], [WALL, Vector2i(2, 2), 0], [WALL, Vector2i(3, 2), 0], [WALL, Vector2i(5, 5), 1], [WALL, Vector2i(5, 6), 1], [DOOR, Vector2i(5, 7), 1]]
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
	var zombies: ZombieService = _zombies(world)
	var hurt: String = str(zombies.spawn_zombie(world, origin + Vector3(7.0, 0.0, 3.0), 1.25).event["zombie_id"])
	zombies.spawn_zombie(world, origin + Vector3(1.5, 0.0, 8.0), -2.0)
	assert_true(zombies.apply_damage_to_zombie(hurt, 37.5, "test").ok)
	building.drain_events()
	zombies.drain_events()


## Cell documents as a save holds them ({cell_id: document}): the cells
## filled by a world of their own.
func _content(cell_ids: PackedStringArray = CONTENT_CELLS) -> Dictionary:
	var donor: ServerWorld = ServerComposition.create_world(WORLD, _config())
	var documents: Dictionary = {}
	for cell_id: String in cell_ids:
		assert_true(_cells(donor).load_cell_now(donor, cell_id))
		_fill(donor, WorldCellGrid.parse_id(cell_id) as Vector2i)
		documents[cell_id] = WorldCellStore.json_copy(donor.cell_document(cell_id))
		assert_eq(donor.cell_index.count_in_cell(cell_id, KIND), STRUCTURES)
	return documents


func _gated_store(hold: bool) -> GatedStore:
	var store: GatedStore = GatedStore.new()
	store.replace_documents(_content())
	store.hold = hold
	return store


## What one cell holds in memory, as the text a save would hold.
func _cell_text(world: ServerWorld, cell_id: String) -> String:
	return _text(WorldCellStore.json_copy(world.cell_document(cell_id)))


func _text(value: Variant) -> String:
	return JSON.stringify(value, "", true, true)


## Everything the world would save, as text. The loot seed of the
## containers is drawn at random for every new world, so it is left out.
func _world_text(world: ServerWorld) -> String:
	var seed_pattern: RegEx = RegEx.create_from_string("\"world_loot_seed\":[0-9]+")
	return seed_pattern.sub(JSON.stringify(world.to_documents(), "", true, true), "\"world_loot_seed\":0", true)


# ------------------------------------------------------------ parity

func test_background_loading_makes_the_world_the_server_thread_makes() -> void:
	var content: Dictionary = _content()
	var plain_store: WorldCellStore = WorldCellStore.new()
	plain_store.replace_documents(content)
	var plain: ServerWorld = _world(plain_store, false)
	plain.join("alice")
	for tick: int in range(40):
		plain.step_systems(TICK)
	var plain_order: PackedStringArray = _loaded_order.duplicate()
	_loaded_order = []
	var store: WorldCellStore = WorldCellStore.new()
	store.replace_documents(content)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	await _run_settled(world, 40)
	var cells: WorldCellService = _cells(world)
	assert_eq(cells.background_load_count, OUTER_CELLS, "the outer ring went to workers")
	assert_eq(_cells(plain).background_load_count, 0)
	assert_eq(cells.forced_load_count, 0, "nothing had to be waited for")
	assert_eq(cells.pending_load_count(), 0)
	assert_eq(_loaded_order, plain_order, "the cells came into memory in the same order")
	assert_eq(cells.loaded_cell_ids(), _cells(plain).loaded_cell_ids())
	assert_eq(cells.active_cell_ids(), _cells(plain).active_cell_ids())
	assert_eq(cells.load_count, _cells(plain).load_count)
	for cell_id: String in CONTENT_CELLS:
		assert_eq(world.cell_index.count_in_cell(cell_id, KIND), STRUCTURES, cell_id)
		assert_eq(_cell_text(world, cell_id), _cell_text(plain, cell_id), cell_id)
		assert_eq(world.cell_index.entities_in_cell(cell_id), plain.cell_index.entities_in_cell(cell_id), cell_id)
	assert_eq(_building(world).structure_ids(), _building(plain).structure_ids())
	assert_eq(world.ids.get_next_sequence(), plain.ids.get_next_sequence(), "no id was handed out differently")
	assert_eq(_world_text(world), _world_text(plain), "the whole save of both worlds is the same text")


func test_real_cell_files_read_on_a_worker_give_the_same_world() -> void:
	# A saved world whose content cells were released to their files.
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), _config())
	var first: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(first)
	for cell_id: String in CONTENT_CELLS:
		assert_true(_cells(first).load_cell_now(first, cell_id))
		_fill(first, WorldCellGrid.parse_id(cell_id) as Vector2i)
	assert_eq(_cells(first).release_cells_now(first, CONTENT_CELLS), OK)
	assert_eq(persistence.save(first), OK)
	first = null
	var save: SaveService = SaveService.new(_root)
	for cell_id: String in CONTENT_CELLS:
		assert_true(save.saved_cell_ids(WORLD).has(cell_id), cell_id + " has a file")
	var generation: int = save.current_generation(WORLD)
	# The same save, started twice: loads on the server thread, then on workers.
	var plain: ServerWorld = WorldPersistence.new(SaveService.new(_root), _config()).load_or_create(WORLD)
	assert_false(_cells(plain).is_background_loading(), "a world made by a test or a tool loads on its own thread")
	plain.join("alice")
	for tick: int in range(40):
		plain.step_systems(TICK)
	var world: ServerWorld = WorldPersistence.new(SaveService.new(_root), _config(), false, Callable(), true).load_or_create(WORLD)
	var cells: WorldCellService = _cells(world)
	assert_true(cells.is_background_loading())
	world.join("alice")
	await _run_settled(world, 40)
	assert_eq(save.current_generation(WORLD), generation, "neither start wrote a save")
	assert_eq(cells.background_load_count, OUTER_CELLS)
	assert_eq(cells.pending_load_count(), 0)
	assert_eq(cells.failed_load_count, 0)
	assert_eq(cells.loaded_cell_ids(), _cells(plain).loaded_cell_ids())
	for cell_id: String in CONTENT_CELLS:
		assert_eq(world.cell_index.count_in_cell(cell_id, KIND), STRUCTURES, cell_id)
		assert_eq(_cell_text(world, cell_id), _cell_text(plain, cell_id), cell_id)
	assert_eq(_building(world).structure_ids(), _building(plain).structure_ids())
	assert_eq(_zombies(world).zombie_ids(), _zombies(plain).zombie_ids())
	assert_eq(world.inventory.world_item_ids(), plain.inventory.world_item_ids())
	# And what both would write is the same world.
	var documents: Dictionary = world.to_documents()
	var plain_documents: Dictionary = plain.to_documents()
	assert_eq(JSON.stringify(documents["cells"], "", true, true), JSON.stringify(plain_documents["cells"], "", true, true))
	assert_eq(JSON.stringify(documents["world_state"], "", true, true), JSON.stringify(plain_documents["world_state"], "", true, true))


func test_the_decoder_and_the_server_thread_report_the_same_bad_structures() -> void:
	# One structure of cell_3_0 names a definition that does not exist.
	var content: Dictionary = _content()
	var entries: Array = content["cell_3_0"]["systems"][BuildingService.SYSTEM_ID][BuildingService.KEY_STRUCTURES]
	entries[2]["definition_id"] = "no_such_piece"
	var plain_store: WorldCellStore = WorldCellStore.new()
	plain_store.replace_documents(content)
	var plain: ServerWorld = _world(plain_store, false)
	plain.join("alice")
	plain.step_systems(TICK)
	var plain_errors: PackedStringArray = _lines_with("cell could not be loaded")
	assert_eq(plain_errors.size(), 1)
	assert_contains(plain_errors[0], "unknown definition no_such_piece")
	GameLogger.set_capture(false)
	GameLogger.set_capture(true)
	var store: WorldCellStore = WorldCellStore.new()
	store.replace_documents(content)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	await _run_settled(world, 30)
	assert_eq(_lines_with("cell could not be loaded"), plain_errors, "the same log line")
	assert_eq(_state(world, "cell_3_0"), S["unloaded"])
	assert_eq(_cells(world).failed_load_count, _cells(plain).failed_load_count)
	assert_eq(world.cell_index.count_in_cell("cell_3_0", KIND), 0, "nothing of the structures came in")
	assert_eq(_cell_text(world, "cell_3_0"), _cell_text(plain, "cell_3_0"), "what did come in before the failure is the same in both")
	assert_eq(world.cell_index.count_in_cell("cell_3_1", KIND), STRUCTURES, "the other cells are not held back")


# ------------------------------------------------------------ never half in memory, the budget

func test_a_loading_cell_holds_nothing_until_it_comes_in_whole() -> void:
	var store: GatedStore = _gated_store(true)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	var cells: WorldCellService = _cells(world)
	assert_eq(cells.pending_load_count(), 4, "max_loads_in_flight cells are on workers")
	assert_eq(cells.loaded_cell_ids().size(), 25, "the needed cells were loaded at once, on this thread")
	assert_eq(cells.active_cell_ids().size(), 9)
	var loading: PackedStringArray = []
	for cell_id: String in store.reader_calls:
		loading.append(cell_id)
		assert_eq(_state(world, cell_id), S["loading"], cell_id)
		assert_false(world.is_cell_loaded(cell_id), "nothing may enter " + cell_id)
		assert_eq(world.cell_index.count_in_cell(cell_id), 0)
	for tick: int in range(5):
		world.step_systems(TICK)
	assert_eq(cells.pending_load_count(), 4, "held workers hold their cells, and no further read starts")
	assert_eq(store.reader_calls.size(), 4)
	assert_eq(_building(world).structure_count(), 0)
	# Nothing can be built in a cell that is LOADING.
	assert_eq(_state(world, world.cell_id_at(Vector3(-15.0, 0.0, -25.0))), S["loading"])
	var refused: ActionResult = _building(world).place_structure(world, FLOOR, Vector2i(-15, -25), 0)
	assert_false(refused.ok)
	assert_eq(refused.reason, BuildingService.REASON_CELL_NOT_LOADED)
	store.release_all()
	await _wait_for_workers(world)
	assert_eq(cells.ready_load_count(), 4)
	assert_eq(cells.loaded_cell_ids().size(), 25, "a finished worker changes nothing by itself")
	# One cell a tick, whole, in the order they were asked for.
	for index: int in range(4):
		var before: int = cells.load_count
		store.hold = false
		world.step_systems(TICK)
		assert_eq(cells.load_count - before, 1, "max_load_applies_per_tick")
		assert_eq(_state(world, loading[index]), S["preloaded"], loading[index])
		for later: int in range(index + 1, 4):
			assert_eq(_state(world, loading[later]), S["loading"], loading[later])
		await _wait_for_workers(world)
	await _run_settled(world, 30)
	assert_eq(cells.pending_load_count(), 0)
	for cell_id: String in CONTENT_CELLS:
		assert_eq(world.cell_index.count_in_cell(cell_id, KIND), STRUCTURES, cell_id)
		assert_eq(world.cell_index.count_in_cell(cell_id), STRUCTURES + 4, cell_id + ": two items and two zombies as well")


func test_the_apply_budget_of_a_tick_is_a_setting() -> void:
	_settings.max_load_applies_per_tick = 3
	_settings.max_loads_in_flight = 1000
	var store: GatedStore = _gated_store(true)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	var cells: WorldCellService = _cells(world)
	assert_eq(cells.pending_load_count(), OUTER_CELLS, "every cell of the outer ring is on a worker")
	store.release_all()
	await _wait_for_workers(world)
	var loaded: int = cells.load_count
	world.step_systems(TICK)
	assert_eq(cells.load_count - loaded, 3)
	world.step_systems(TICK)
	assert_eq(cells.load_count - loaded, 6)
	assert_eq(cells.pending_load_count(), OUTER_CELLS - 6)
	cells.finish_pending_loads(world)
	assert_eq(cells.pending_load_count(), 0)
	assert_eq(cells.loaded_cell_ids().size(), 49)


func test_cells_are_applied_in_the_order_they_were_asked_for() -> void:
	var store: GatedStore = _gated_store(true)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	var cells: WorldCellService = _cells(world)
	var asked: PackedStringArray = store.reader_calls.duplicate()
	assert_eq(asked.size(), 4)
	# The workers of the later three finish; the first is still held.
	for index: int in range(1, 4):
		store.release(asked[index])
	store.hold = false
	for tick: int in range(5):
		await tree.process_frame
		world.step_systems(TICK)
	assert_eq(cells.ready_load_count(), 0, "a load behind one that still runs is not ready")
	for cell_id: String in asked:
		assert_eq(_state(world, cell_id), S["loading"], cell_id + " waits for the first")
	assert_eq(_loaded_order.size(), 25)
	store.release(asked[0])
	await _run_settled(world, 4)
	assert_eq(_loaded_order.slice(25, 29), asked)


# ------------------------------------------------------------ asked for again, needed, no longer wanted

func test_a_cell_that_is_loading_is_not_asked_for_again() -> void:
	var store: GatedStore = _gated_store(true)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	var cells: WorldCellService = _cells(world)
	var asked: PackedStringArray = store.reader_calls.duplicate()
	for tick: int in range(10):
		world.step_systems(TICK)
	assert_eq(store.reader_calls, asked, "ten looks later the same four reads, each once")
	assert_eq(cells.background_load_count, 4)
	# load_cell_now of a LOADING cell finishes that load instead of starting one.
	var target: String = asked[1]
	store.release(asked[0])
	store.release(target)
	assert_true(cells.load_cell_now(world, target))
	assert_eq(_state(world, target), S["preloaded"])
	assert_eq(_state(world, asked[0]), S["preloaded"], "with the load that was asked for before it")
	assert_eq(_state(world, asked[2]), S["loading"], "and not the ones after it")
	assert_eq(cells.forced_load_count, 2)
	assert_eq(store.calls_for(target), 1)
	store.release_all()
	cells.finish_pending_loads(world)


func test_a_cell_a_player_needs_while_it_is_loading_is_finished_at_once() -> void:
	_settings.max_loads_in_flight = 1000
	var store: GatedStore = _gated_store(true)
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	assert_eq(cells.pending_load_count(), OUTER_CELLS)
	assert_eq(_state(world, "cell_3_-1"), S["loading"])
	# The workers may go on, but nobody waits for them: the player steps one
	# cell east, so column 3 is needed now and column 4 is the outer ring.
	store.release_all()
	store.hold = false
	world.get_player(player_id).position = Vector3(15.0, 0.0, 5.0)
	world.step_systems(TICK)
	assert_true(cells.forced_load_count > 0, "this thread waited for the worker")
	for cell_id: String in ["cell_3_-2", "cell_3_-1", "cell_3_0", "cell_3_1", "cell_3_2"]:
		assert_true(cells.is_loaded(cell_id), cell_id + " is in memory in the tick it became needed")
	assert_eq(world.cell_index.count_in_cell("cell_3_-1", KIND), STRUCTURES, "whole")
	assert_eq(store.calls_for("cell_3_-1"), 1, "read once")
	world.get_player(player_id).position = Vector3(25.0, 0.0, 5.0)
	world.step_systems(TICK)
	for cell_id: String in cells.active_cell_ids():
		for near: Vector2i in world.cell_grid.neighbours(WorldCellGrid.parse_id(cell_id) as Vector2i):
			assert_true(cells.is_loaded(WorldCellGrid.id_of(near)), "an active cell never borders a cell that is not in memory")
	cells.finish_pending_loads(world)


func test_a_cell_nobody_wants_any_more_finishes_loading_and_is_released_intact() -> void:
	# Two outer rings; the content is in the far one, west of the player,
	# and only its worker is held. The loads asked for before it go on.
	const FAR: String = "cell_-4_0"
	_settings.preload_radius_cells = 4
	_settings.max_loads_in_flight = 1000
	var store: GatedStore = GatedStore.new()
	store.replace_documents(_content(PackedStringArray([FAR])))
	store.hold = true
	store.hold_only[FAR] = true
	var world: ServerWorld = _world(store, true)
	var player_id: String = world.join("alice").player_id
	var cells: WorldCellService = _cells(world)
	assert_eq(_state(world, FAR), S["loading"])
	var saved: String = _text(store.document_of(FAR))
	var structures_when_loaded: Array[int] = []
	# (The index, not the world: a callback of the world that holds the world
	# would keep it alive.)
	var index: WorldCellIndex = world.cell_index
	cells.cell_loaded.connect(func(cell_id: String) -> void:
		if cell_id == FAR:
			structures_when_loaded.append(index.count_in_cell(FAR, KIND)))
	# The player steps one cell east: FAR is five cells away, nobody wants it.
	world.get_player(player_id).position = Vector3(15.0, 0.0, 5.0)
	for tick: int in range(20):
		await tree.process_frame
		world.step_systems(TICK)
	assert_eq(_state(world, FAR), S["loading"], "a LOADING cell is not released, however long nobody wants it")
	assert_eq(_text(store.document_of(FAR)), saved, "and not saved")
	assert_eq(world.cell_index.count_in_cell(FAR), 0)
	store.release(FAR)
	await _run_settled(world, 70)
	assert_eq(structures_when_loaded.size(), 1, "it came in once")
	assert_eq(structures_when_loaded[0], STRUCTURES, "whole")
	assert_eq(_state(world, FAR), S["unloaded"], "and left by the normal rules")
	assert_eq(world.cell_index.count_in_cell(FAR), 0)
	assert_true(store.save_calls > 0)
	assert_eq(_text(store.document_of(FAR)), saved, "with everything it had")
	assert_eq(cells.failed_load_count, 0)


# ------------------------------------------------------------ saves while a cell is loading

func test_a_save_leaves_a_loading_cell_as_it_is_in_the_save() -> void:
	_settings.max_loads_in_flight = 1000
	var store: GatedStore = _gated_store(true)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	var cells: WorldCellService = _cells(world)
	assert_eq(_state(world, "cell_3_-1"), S["loading"])
	var saved: String = _text(store.document_of("cell_3_-1"))
	var documents: Dictionary = world.to_documents()
	assert_eq(_state(world, "cell_3_-1"), S["loading"], "a save does not wait for a load")
	assert_eq(cells.forced_load_count, 0)
	# With a memory store the cell documents of a save are the cells that are
	# not in memory: the LOADING cell is one of them, unchanged.
	assert_eq(_text((documents["cells"] as Dictionary)["cell_3_-1"]), saved)
	assert_eq(_building(world).structure_count(), 0, "and nothing of it is in memory, so nothing of it is in the world document")
	store.release_all()
	cells.finish_pending_loads(world)
	assert_eq(_cell_text(world, "cell_3_-1"), saved)


func test_a_stray_in_a_loading_cell_makes_a_save_finish_that_load() -> void:
	_settings.max_loads_in_flight = 1000
	var store: GatedStore = _gated_store(true)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	var cells: WorldCellService = _cells(world)
	assert_eq(_state(world, "cell_3_-1"), S["loading"])
	# Something turns up in the cell while its saved entities are on a worker.
	var stray: String = world.inventory.spawn_world_item("dev_test_item", 1, "cell_3_-1", Vector3(31.0, 0.0, -9.0))
	assert_false(stray.is_empty())
	store.release_all()
	store.hold = false
	var documents: Dictionary = world.to_documents()
	assert_eq(_state(world, "cell_3_-1"), S["preloaded"], "the save merged what was saved for the cell before it wrote it")
	assert_true(cells.forced_load_count > 0)
	assert_eq(world.cell_index.count_in_cell("cell_3_-1", KIND), STRUCTURES)
	assert_not_null(world.inventory.get_item(stray))
	assert_false((documents["cells"] as Dictionary).has("cell_3_-1"), "it is in memory now, so the world document holds it")
	assert_true(JSON.stringify(documents["world_state"]).contains(stray))
	cells.finish_pending_loads(world)


func test_a_cell_read_while_a_background_save_writes_is_whole() -> void:
	# Real files, a save on one worker and cell reads on others, many rounds:
	# the reader must never see a manifest or a cell file between two states
	# of a save (it would load an empty cell or a backup copy).
	var save: SaveService = SaveService.new(_root)
	var persistence: WorldPersistence = WorldPersistence.new(save, _config(), true, Callable(), true)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	var cells: WorldCellService = _cells(world)
	for cell_id: String in CONTENT_CELLS:
		assert_true(cells.load_cell_now(world, cell_id))
		_fill(world, WorldCellGrid.parse_id(cell_id) as Vector2i)
	assert_eq(cells.release_cells_now(world, CONTENT_CELLS), OK)
	var player_id: String = world.join("alice").player_id
	var expected: Dictionary = {}
	for round_index: int in range(12):
		# In: the content cells are read on workers while a save is written.
		world.get_player(player_id).position = SPAWN
		persistence.request_save(world)
		world.step_systems(TICK)
		await _run_settled(world, 30)
		assert_true(await _wait_until(func() -> bool: return not persistence.is_save_in_flight()))
		for cell_id: String in CONTENT_CELLS:
			assert_eq(world.cell_index.count_in_cell(cell_id, KIND), STRUCTURES, "round %d: %s is whole" % [round_index, cell_id])
			if not expected.has(cell_id):
				expected[cell_id] = _cell_text(world, cell_id)
			assert_eq(_cell_text(world, cell_id), expected[cell_id], "round %d: %s" % [round_index, cell_id])
		# Out: far west, until they are released to their files again.
		world.get_player(player_id).position = Vector3(-45.0, 0.0, 5.0)
		for tick: int in range(10):
			world.step_systems(TICK)
		assert_true(await _wait_until(func() -> bool: return not persistence.is_save_in_flight() and cells.state_of("cell_3_0") == S["unloaded"]), "round %d: released" % round_index)
	assert_eq(cells.failed_load_count, 0)
	assert_eq(cells.failed_save_count, 0)
	assert_false(_log_has("cell file problem"), "no read fell back to a backup copy")
	assert_eq(persistence.flush(), OK)


# ------------------------------------------------------------ a read that fails

func test_a_read_that_fails_on_the_worker_is_reported_like_a_failed_load() -> void:
	var store: GatedStore = _gated_store(false)
	store.fail_read["cell_3_0"] = true
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	var cells: WorldCellService = _cells(world)
	var transitions: Array[Array] = []
	cells.cell_state_changed.connect(func(cell_id: String, from: int, to: int) -> void:
		if cell_id == "cell_3_0":
			transitions.append([from, to]))
	await _run_settled(world, 28)
	assert_eq(_state(world, "cell_3_0"), S["unloaded"])
	assert_eq(cells.failed_load_count, 1)
	assert_eq(transitions.size(), 2)
	assert_eq(transitions[0], [S["unloaded"], S["loading"]])
	assert_eq(transitions[1], [S["loading"], S["unloaded"]])
	assert_true(_log_has("cell could not be loaded"), "logged on the server thread")
	assert_true(_log_has("cell_id=cell_3_0"), "with the cell id")
	assert_true(_log_has("store error: " + error_string(ERR_FILE_CORRUPT)), "and what the worker met")
	assert_eq(world.cell_index.count_in_cell("cell_3_0"), 0)
	assert_eq(world.cell_index.count_in_cell("cell_3_1", KIND), STRUCTURES, "the other cells are not held back")
	assert_eq(store.calls_for("cell_3_0"), 1, "no retry before retry_delay_sec")
	await _run_settled(world, 30)
	assert_eq(cells.failed_load_count, 2, "retried after retry_delay_sec, failed again")
	store.fail_read.clear()
	await _run_settled(world, 40)
	assert_eq(_state(world, "cell_3_0"), S["preloaded"], "the retry after the fault was fixed loads it")
	assert_eq(world.cell_index.count_in_cell("cell_3_0", KIND), STRUCTURES)
	assert_eq(cells.failed_load_count, 2)


func test_a_corrupt_cell_file_fails_on_the_worker_and_is_logged_once_here() -> void:
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), _config())
	var first: ServerWorld = persistence.load_or_create(WORLD)
	for cell_id: String in CONTENT_CELLS:
		assert_true(_cells(first).load_cell_now(first, cell_id))
		_fill(first, WorldCellGrid.parse_id(cell_id) as Vector2i)
	assert_eq(_cells(first).release_cells_now(first, CONTENT_CELLS), OK)
	first = null
	var save: SaveService = SaveService.new(_root)
	var path: String = save.world_dir(WORLD).path_join(SaveService.cell_file("cell_3_0"))
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ this is not json")
	file.close()
	SaveService.remove_tree(save.world_dir(WORLD).path_join(SaveService.BACKUPS_DIR))
	GameLogger.set_capture(false)
	GameLogger.set_capture(true)
	var world: ServerWorld = WorldPersistence.new(SaveService.new(_root), _config(), false, Callable(), true).load_or_create(WORLD)
	world.join("alice")
	await _run_settled(world, 28)
	var cells: WorldCellService = _cells(world)
	assert_eq(_state(world, "cell_3_0"), S["unloaded"])
	assert_eq(cells.failed_load_count, 1)
	assert_true(_log_has("store error: " + error_string(ERR_FILE_CORRUPT)))
	assert_true(_log_has("cell file problem"), "what the reader met is logged here, not on the worker")
	assert_true(_log_has("no readable copy of save file"))
	assert_eq(world.cell_index.count_in_cell("cell_3_1", KIND), STRUCTURES, "the rest of the world is not affected")
	cells.cancel_pending_loads()


# ------------------------------------------------------------ shutdown

func test_cancelling_waits_for_the_workers_and_leaves_the_cells_unloaded() -> void:
	var store: GatedStore = _gated_store(true)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	var cells: WorldCellService = _cells(world)
	var asked: PackedStringArray = store.reader_calls.duplicate()
	assert_eq(cells.pending_load_count(), 4)
	var saved: String = _text(store.document_of("cell_3_-1"))
	var loads: int = cells.load_count
	store.release_all()
	cells.cancel_pending_loads()
	assert_eq(cells.pending_load_count(), 0)
	for cell_id: String in asked:
		assert_eq(_state(world, cell_id), S["unloaded"], cell_id)
		assert_eq(world.cell_index.count_in_cell(cell_id), 0)
	assert_eq(cells.load_count, loads, "nothing of them came into memory")
	assert_eq(cells.failed_load_count, 0, "and it is not a failure")
	assert_eq(_building(world).structure_count(), 0)
	assert_eq(_text(store.document_of("cell_3_-1")), saved, "the save still has them")
	assert_false(_log_has("[ERROR]"))
	# The cells can be loaded again afterwards.
	store.hold = false
	await _run_settled(world, 30)
	assert_eq(world.cell_index.count_in_cell("cell_3_-1", KIND), STRUCTURES)


func test_a_world_that_goes_away_with_loads_on_workers_waits_for_them() -> void:
	var store: GatedStore = _gated_store(true)
	var world: ServerWorld = _world(store, true)
	world.join("alice")
	assert_eq(_cells(world).pending_load_count(), 4)
	var service: WeakRef = weakref(_cells(world))
	var gates: Array[Semaphore] = []
	for cell_id: String in store.gates:
		gates.append(store.gates[cell_id])
	# The workers go on only after the world's last reference is given up.
	for gate: Semaphore in gates:
		gate.post()
	world = null
	assert_null(service.get_ref(), "the world and its cell service are gone")
	assert_false(_log_has("[ERROR]"))


func test_the_server_shutdown_save_cancels_the_loads_first() -> void:
	# What NetworkService.stop() does: cancel, then the blocking save.
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), _config(), true, Callable(), true)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	var cells: WorldCellService = _cells(world)
	for cell_id: String in CONTENT_CELLS:
		assert_true(cells.load_cell_now(world, cell_id))
		_fill(world, WorldCellGrid.parse_id(cell_id) as Vector2i)
	assert_eq(cells.release_cells_now(world, CONTENT_CELLS), OK)
	var player_id: String = world.join("alice").player_id
	assert_true(cells.pending_load_count() > 0, "cell files are being read")
	world.leave(player_id)
	cells.cancel_pending_loads()
	assert_eq(persistence.save_now_and_wait(world), OK)
	assert_false(persistence.is_save_in_flight())
	assert_eq(cells.pending_load_count(), 0)
	world = null
	# The save is whole: a new start finds every structure.
	var restarted: ServerWorld = WorldPersistence.new(SaveService.new(_root), _config()).load_or_create(WORLD)
	assert_not_null(restarted)
	for cell_id: String in CONTENT_CELLS:
		assert_true(_cells(restarted).load_cell_now(restarted, cell_id))
		assert_eq(restarted.cell_index.count_in_cell(cell_id, KIND), STRUCTURES, cell_id)
