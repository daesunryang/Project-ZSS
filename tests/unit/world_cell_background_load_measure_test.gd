extends TestCase
## F-36 measurements (docs/15 §31, notes/f36-async-cells.md): what loading
## an explored town cell from its file costs the server thread, on that
## thread (as before F-36, and still in tests and tools) and with the read
## on a worker thread (as on a server). The save is the one a run through
## the largest town leaves (the setup of procedural_map_measure_test.gd);
## it is then started again twice and the same run is made on each.
## F-37 (docs/15 §32): the player is saved in the middle of that town, and
## the save is started again several times to measure the join into it:
## with every needed cell loaded in the join (as before F-37) and spread
## over the ticks after it (as on a server now).
## The numbers are printed; real time only warns (docs/12 §1.1).

const WORLD: String = "f36_measure_world"
const NEVER: float = 1.0e9
const TICK: float = 1.0 / 60.0
const CELL_M: float = 50.0
const USEC_PER_MSEC: float = 1000.0
const RUN_SPEED_MPS: float = 6.0
## The run: from this far west of a town crossing to this far east of it.
const RUN_HALF_LENGTH_M: float = 450.0
## A cell with at least this many structures counts as a town cell.
const TOWN_CELL_STRUCTURES: int = 50
const MAX_WAIT_FRAMES: int = 6
## Provisional bounds (docs/15 F36-006): one tick is 16.7 ms.
const APPLY_MEDIAN_BOUND_MS: float = 8.0
const APPLY_WORST_BOUND_MS: float = 16.0
## F-37: joins measured each way, and how long the ticks after a join are
## followed at most.
const JOIN_SAMPLES: int = 10
const JOIN_MAX_TICKS: int = 240
const JOIN_TICKS_AFTER: int = 10
const TICK_USEC: int = 16667
## Provisional bounds (docs/15 F37-006): the longest step of a spread join
## is the join itself, which loads the one cell the player stands in.
const JOIN_STEP_MEDIAN_BOUND_MS: float = 50.0
const JOIN_STEP_WORST_BOUND_MS: float = 100.0

var _root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_root = "user://test_saves/f36_measure_%d" % Time.get_ticks_usec()


func after_each() -> void:
	SaveService.remove_tree(_root)
	GameLogger.set_capture(false)


## The shipped composition, map and generated zombies; zombies do no harm,
## so the runner stays alive whatever it meets.
func _config(preload_loads_per_refresh: int) -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.respawn_delay_sec = NEVER
	config.zombie = (ZombieSettings.load_or_default() as ZombieSettings).duplicate() as ZombieSettings
	config.zombie.bite_chance = 0.0
	config.zombie.bite_damage = 0.0
	config.zombie.scratch_damage = 0.0
	config.dev_seed = DevWorldSeed.new()
	config.map_content = MapContentDefinition.load_or_null()
	config.procedural_map = ProceduralMapSettings.load_or_null()
	config.world_cells = config.world_cells.duplicate() as WorldCellSettings
	config.world_cells.max_preload_loads_per_refresh = preload_loads_per_refresh
	return config


func _map(world: ServerWorld) -> ProceduralMapService:
	return world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService


func _cells(world: ServerWorld) -> WorldCellService:
	return world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService


func _drain_events(world: ServerWorld) -> void:
	(world.get_system(BuildingService.SYSTEM_ID) as BuildingService).drain_events()
	(world.get_system(ContainerService.SYSTEM_ID) as ContainerService).drain_events()
	(world.get_system(ZombieService.SYSTEM_ID) as ZombieService).drain_events()


func _sorted(samples: Array[float]) -> Array[float]:
	var sorted: Array[float] = samples.duplicate()
	sorted.sort()
	return sorted


func _median(samples: Array[float]) -> float:
	var sorted: Array[float] = _sorted(samples)
	@warning_ignore("integer_division")
	return sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0


func _worst(samples: Array[float]) -> float:
	var sorted: Array[float] = _sorted(samples)
	return sorted[sorted.size() - 1] if not sorted.is_empty() else 0.0


func _stats(samples: Array[float]) -> String:
	if samples.is_empty():
		return "no samples"
	var sorted: Array[float] = _sorted(samples)
	@warning_ignore("integer_division")
	var p95: float = sorted[mini(sorted.size() - 1, sorted.size() * 95 / 100)]
	return "median %.3f ms, p95 %.3f ms, max %.3f ms (%d samples)" % [_median(samples), p95, sorted[sorted.size() - 1], sorted.size()]


func _largest_town(generator: ProceduralMapGenerator) -> Dictionary:
	var best: Dictionary = {}
	for town: Dictionary in generator.towns():
		if not bool(town[ProceduralMapGenerator.KEY_TOWN_HOME]) and (best.is_empty() or float(town[ProceduralMapGenerator.KEY_TOWN_RADIUS_M]) > float(best[ProceduralMapGenerator.KEY_TOWN_RADIUS_M])):
			best = town
	return best


func _run_start(world: ServerWorld) -> Vector3:
	var corner: Vector2i = _largest_town(_map(world).generator())[ProceduralMapGenerator.KEY_TOWN_CORNER]
	return Vector3(float(corner.x) * CELL_M - RUN_HALF_LENGTH_M, 0.0, float(corner.y) * CELL_M + 0.5)


## The middle of the largest town: where the player is when the save is made.
func _town_centre(world: ServerWorld) -> Vector3:
	var corner: Vector2i = _largest_town(_map(world).generator())[ProceduralMapGenerator.KEY_TOWN_CORNER]
	return Vector3(float(corner.x) * CELL_M + 0.5, 0.0, float(corner.y) * CELL_M + 0.5)


## Joins into the explored town `JOIN_SAMPLES` times, each time on a world
## started from the save. Returns per join: what the join itself cost
## ("join_ms"; "own_ms" of it is the load of the cell the player stands in,
## when that was the only load), the longest tick after it ("tick_ms"), the
## longer of the two
## ("step_ms": how long the server did nothing else at the worst moment),
## the ticks until the player may walk ("walk_ticks") and until every cell
## around it is simulated ("active_ticks"), and the counters of the last.
## Ticks are paced like a server's (the rest of 16.7 ms is slept), so the
## workers get the time between ticks they have there.
func _measure_joins(background: bool) -> Dictionary:
	var join_ms: Array[float] = []
	var own_ms: Array[float] = []
	var tick_ms: Array[float] = []
	var step_ms: Array[float] = []
	var walk_ticks: Array[float] = []
	var active_ticks: Array[float] = []
	var last: Dictionary = {}
	for sample: int in range(JOIN_SAMPLES):
		var world: ServerWorld = WorldPersistence.new(SaveService.new(_root), _config(WorldCellSettings.load_or_default().max_preload_loads_per_refresh), false, Callable(), background).load_or_create(WORLD)
		if world == null:
			fail("the explored save could not be started")
			return {}
		var cells: WorldCellService = _cells(world)
		# What a server does once after it starts (the map generator lays out
		# the towns when the first cell comes in, about 40 ms) is not part of
		# a join: every join but the first finds it done.
		_map(world).generator()
		var started: int = Time.get_ticks_usec()
		var player_id: String = world.join("alice").player_id
		var joined_ms: float = float(Time.get_ticks_usec() - started) / USEC_PER_MSEC
		var loaded_in_join: int = cells.load_count
		if loaded_in_join == 1:
			own_ms.append(float(cells.last_load_main_usec) / USEC_PER_MSEC)
		var wanted_active: int = world.cell_grid.cells_within(world.cell_grid.cell_of(world.get_player(player_id).position), WorldCellSettings.load_or_default().active_radius_cells).size()
		var longest_tick: float = 0.0
		var walk_at: int = -1 if cells.is_player_arriving(player_id) else 0
		var active_at: int = -1 if cells.active_cell_ids().size() < wanted_active else 0
		var ticks_after: int = 0
		for tick: int in range(1, JOIN_MAX_TICKS + 1):
			var tick_started: int = Time.get_ticks_usec()
			world.step_systems(TICK)
			_drain_events(world)
			var spent: int = Time.get_ticks_usec() - tick_started
			longest_tick = maxf(longest_tick, float(spent) / USEC_PER_MSEC)
			if walk_at < 0 and not cells.is_player_arriving(player_id):
				walk_at = tick
			if active_at < 0 and cells.pending_load_count() == 0 and cells.active_cell_ids().size() >= wanted_active:
				active_at = tick
			if active_at >= 0:
				ticks_after += 1
				if ticks_after >= JOIN_TICKS_AFTER:
					break
			if spent < TICK_USEC:
				OS.delay_usec(TICK_USEC - spent)
		var town_cells: int = 0
		var structures: int = 0
		for cell_id: String in cells.loaded_cell_ids():
			var count: int = world.cell_index.count_in_cell(cell_id, BuildingService.ENTITY_KIND_STRUCTURE)
			structures += count
			if count >= TOWN_CELL_STRUCTURES:
				town_cells += 1
		join_ms.append(joined_ms)
		tick_ms.append(longest_tick)
		step_ms.append(maxf(joined_ms, longest_tick))
		walk_ticks.append(float(walk_at))
		active_ticks.append(float(active_at))
		last = {"loaded_in_join": loaded_in_join, "loaded": cells.loaded_cell_ids().size(), "town_cells": town_cells, "structures": structures, "spread": cells.spread_load_count, "forced": cells.forced_load_count, "failed": cells.failed_load_count, "active": cells.active_cell_ids().size(), "wanted_active": wanted_active}
		cells = null
		world = null
	last.merge({"own_ms": own_ms, "join_ms": join_ms, "tick_ms": tick_ms, "step_ms": step_ms, "walk_ticks": walk_ticks, "active_ticks": active_ticks})
	return last


func _counts(samples: Array[float]) -> String:
	if samples.is_empty():
		return "no samples"
	var sorted: Array[float] = _sorted(samples)
	@warning_ignore("integer_division")
	return "median %d, p95 %d, max %d" % [int(_median(samples)), int(sorted[mini(sorted.size() - 1, sorted.size() * 95 / 100)]), int(sorted[sorted.size() - 1])]


func _run_ticks() -> int:
	return int(2.0 * RUN_HALF_LENGTH_M / (RUN_SPEED_MPS * TICK))


## The run through the town on a world that was started from the explored
## save. Returns what the loads of town cells cost the server thread
## ("load_ms": WorldCellService.last_load_main_usec of every tick in which
## exactly one cell came in and it was a town cell), the ticks in which a
## town cell came in ("tick_ms"), every tick ("all_ms") and the counters.
func _run_explored(world: ServerWorld, wait_for_workers: bool) -> Dictionary:
	var cells: WorldCellService = _cells(world)
	var map: ProceduralMapService = _map(world)
	var load_ms: Array[float] = []
	var tick_ms: Array[float] = []
	var all_ms: Array[float] = []
	var town_cells: int = 0
	var most_loads_in_a_tick: int = 0
	var loaded_now: PackedStringArray = []
	cells.cell_loaded.connect(func(cell_id: String) -> void: loaded_now.append(cell_id))
	var player_id: String = world.join("alice").player_id
	var from: Vector3 = _run_start(world)
	world.get_player(player_id).position = from
	cells.refresh(world)
	cells.finish_pending_loads(world)
	# The join and the move to the start of the run are not part of the run.
	var background_before: int = cells.background_load_count
	var forced_before: int = cells.forced_load_count
	for tick: int in range(_run_ticks()):
		if wait_for_workers:
			# A server tick is 16.7 ms long; this loop is not. Give the
			# workers a few frames, as a real tick would, but never wait for
			# them: what is not done is applied a tick later, as on a server.
			for frame: int in range(MAX_WAIT_FRAMES):
				if cells.ready_load_count() == cells.pending_load_count():
					break
				await tree.process_frame
		world.get_player(player_id).position = from + Vector3(float(tick) * RUN_SPEED_MPS * TICK, 0.0, 0.0)
		loaded_now.clear()
		var loads: int = cells.load_count
		var started: int = Time.get_ticks_usec()
		world.step_systems(TICK)
		_drain_events(world)
		var elapsed: float = float(Time.get_ticks_usec() - started) / USEC_PER_MSEC
		all_ms.append(elapsed)
		most_loads_in_a_tick = maxi(most_loads_in_a_tick, cells.load_count - loads)
		var town_cell_loaded: bool = false
		for cell_id: String in loaded_now:
			if world.cell_index.count_in_cell(cell_id, BuildingService.ENTITY_KIND_STRUCTURE) >= TOWN_CELL_STRUCTURES:
				town_cell_loaded = true
				town_cells += 1
		if town_cell_loaded:
			tick_ms.append(elapsed)
			if loaded_now.size() == 1:
				load_ms.append(float(cells.last_load_main_usec) / USEC_PER_MSEC)
	cells.finish_pending_loads(world)
	return {"load_ms": load_ms, "tick_ms": tick_ms, "all_ms": all_ms, "town_cells": town_cells, "most_loads_in_a_tick": most_loads_in_a_tick, "background": cells.background_load_count - background_before, "forced": cells.forced_load_count - forced_before, "failed": cells.failed_load_count, "generated": map.structures_placed, "structures": (world.get_system(BuildingService.SYSTEM_ID) as BuildingService).structure_count()}


func test_measure_loading_explored_town_cells_on_the_server_thread_and_on_a_worker() -> void:
	# 1. A run through the largest town, saved.
	var save: SaveService = SaveService.new(_root)
	var persistence: WorldPersistence = WorldPersistence.new(save, _config(1))
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var map: ProceduralMapService = _map(world)
	var cells: WorldCellService = _cells(world)
	var player_id: String = world.join("alice").player_id
	var from: Vector3 = _run_start(world)
	world.get_player(player_id).position = from
	cells.refresh(world)
	map.finish_pending(world)
	for tick: int in range(_run_ticks()):
		world.get_player(player_id).position = from + Vector3(float(tick) * RUN_SPEED_MPS * TICK, 0.0, 0.0)
		world.step_systems(TICK)
		_drain_events(world)
	map.finish_pending(world)
	# F-37: the player goes back to the middle of the town and is saved
	# there, so every later join of this save is a join into explored town.
	world.get_player(player_id).position = _town_centre(world)
	for tick: int in range(30):
		world.step_systems(TICK)
		_drain_events(world)
	map.finish_pending(world)
	assert_eq(persistence.save(world), OK)
	assert_true(map.buildings_placed > 50, "the run went through a town: %d buildings" % map.buildings_placed)
	map = null
	cells = null
	world = null
	var cell_ids: PackedStringArray = save.saved_cell_ids(WORLD)

	# 2. What one explored cell costs in parts, on one thread: the read
	# (file, JSON, migration), the decode (structures) and the apply (the
	# part that stays on the server thread).
	var probe: ServerWorld = WorldPersistence.new(SaveService.new(_root), _config(1)).load_or_create(WORLD)
	var read_ms: Array[float] = []
	var decode_ms: Array[float] = []
	var apply_ms: Array[float] = []
	var whole_ms: Array[float] = []
	var structures: int = 0
	for cell_id: String in cell_ids:
		var decoders: Dictionary = probe.cell_document_decoders(cell_id)
		var reader: WorldCellStore.Reader = _cells(probe).get_store().load_cell_reader(cell_id)
		var t0: int = Time.get_ticks_usec()
		var loaded: Dictionary = reader.read()
		var t1: int = Time.get_ticks_usec()
		var decoded: Dictionary = WorldCellDocument.decode_systems(loaded[WorldCellStore.KEY_DOCUMENT] as Dictionary, decoders)
		var t2: int = Time.get_ticks_usec()
		var errors: PackedStringArray = probe.restore_cell_document(cell_id, loaded[WorldCellStore.KEY_DOCUMENT] as Dictionary, decoded)
		var t3: int = Time.get_ticks_usec()
		assert_eq(errors.size(), 0, cell_id)
		var count: int = probe.cell_index.count_in_cell(cell_id, BuildingService.ENTITY_KIND_STRUCTURE)
		if count >= TOWN_CELL_STRUCTURES:
			structures += count
			read_ms.append(float(t1 - t0) / USEC_PER_MSEC)
			decode_ms.append(float(t2 - t1) / USEC_PER_MSEC)
			apply_ms.append(float(t3 - t2) / USEC_PER_MSEC)
			whole_ms.append(float(t3 - t0) / USEC_PER_MSEC)
	probe = null
	print("[measure] f36 one explored town cell, in parts on one thread (%d cells, %d structures): read+parse+migrate %s" % [whole_ms.size(), structures, _stats(read_ms)])
	print("[measure] f36   decode structures: %s" % _stats(decode_ms))
	print("[measure] f36   apply (the server thread part): %s" % _stats(apply_ms))
	print("[measure] f36   whole load: %s" % _stats(whole_ms))

	# 3. The same run on the explored save: every load on the server thread
	# (one outer cell a look, as before F-36) ...
	var plain: ServerWorld = WorldPersistence.new(SaveService.new(_root), _config(1)).load_or_create(WORLD)
	var before: Dictionary = await _run_explored(plain, false)
	plain = null
	# ... and with the shipped settings and the reads on workers.
	var shipped: CompositionConfig = _config(WorldCellSettings.load_or_default().max_preload_loads_per_refresh)
	var threaded: ServerWorld = WorldPersistence.new(SaveService.new(_root), shipped, false, Callable(), true).load_or_create(WORLD)
	var after: Dictionary = await _run_explored(threaded, true)
	threaded = null
	print("[measure] f36 run on the explored save, loads on the server thread: server-thread cost of loading a town cell %s; ticks in which a town cell came in %s; all ticks %s; %d town cells" % [_stats(before["load_ms"]), _stats(before["tick_ms"]), _stats(before["all_ms"]), before["town_cells"]])
	print("[measure] f36 run on the explored save, reads on workers (%d outer cells a look): server-thread cost of loading a town cell %s; ticks in which a town cell came in %s; all ticks %s; %d town cells; %d reads on workers, %d waited for, most loads in one tick %d" % [shipped.world_cells.max_preload_loads_per_refresh, _stats(after["load_ms"]), _stats(after["tick_ms"]), _stats(after["all_ms"]), after["town_cells"], after["background"], after["forced"], after["most_loads_in_a_tick"]])
	assert_eq(before["failed"], 0)
	assert_eq(after["failed"], 0)
	assert_eq(before["generated"], 0, "nothing is generated again in explored cells")
	assert_eq(after["generated"], 0)
	assert_true(int(after["town_cells"]) > 20, "the run loaded town cells: %d" % int(after["town_cells"]))
	assert_true(int(after["background"]) > 20, "on workers: %d" % int(after["background"]))
	assert_time_bound(_median(after["load_ms"]), APPLY_MEDIAN_BOUND_MS, "server-thread cost of a town cell read on a worker (median)")
	assert_time_bound(_worst(after["load_ms"]), APPLY_WORST_BOUND_MS, "server-thread cost of a town cell read on a worker (worst)")

	# 4. F-37: the join into the explored town, every needed cell loaded in
	# the join (before F-37, and still without background loading) ...
	var join_before: Dictionary = _measure_joins(false)
	# ... and spread over the ticks after it (the shipped settings).
	var join_after: Dictionary = _measure_joins(true)
	if join_before.is_empty() or join_after.is_empty():
		return
	print("[measure] f37 join into the explored town, every needed cell loaded in the join (%d cells in the join, %d of %d cells are town cells, %d structures; %d joins): the join %s; longest tick after it %s; longest server step %s; ticks until the player may walk %s; until every cell around it is simulated %s" % [join_before["loaded_in_join"], join_before["town_cells"], join_before["loaded"], join_before["structures"], JOIN_SAMPLES, _stats(join_before["join_ms"]), _stats(join_before["tick_ms"]), _stats(join_before["step_ms"]), _counts(join_before["walk_ticks"]), _counts(join_before["active_ticks"])])
	print("[measure] f37 join into the explored town, spread over the ticks after it (%d cell in the join, %d on workers, %d waited for; %d of %d cells are town cells, %d structures; %d joins): the join %s (of it the load of the player's cell %s); longest tick after it %s; longest server step %s; ticks until the player may walk %s; until every cell around it is simulated %s" % [join_after["loaded_in_join"], join_after["spread"], join_after["forced"], join_after["town_cells"], join_after["loaded"], join_after["structures"], JOIN_SAMPLES, _stats(join_after["join_ms"]), _stats(join_after["own_ms"]), _stats(join_after["tick_ms"]), _stats(join_after["step_ms"]), _counts(join_after["walk_ticks"]), _counts(join_after["active_ticks"])])
	assert_eq(join_before["failed"], 0)
	assert_eq(join_after["failed"], 0)
	assert_eq(join_after["loaded_in_join"], 1, "a spread join loads the cell the player stands in")
	assert_eq(join_after["forced"], 0, "and waits for no worker")
	assert_eq(join_after["loaded"], join_before["loaded"], "the same cells are in memory in the end")
	assert_eq(join_after["structures"], join_before["structures"], "with the same structures")
	assert_eq(join_after["active"], join_before["active"])
	assert_true(int(join_after["town_cells"]) >= 20, "the join was into town: %d town cells" % int(join_after["town_cells"]))
	assert_true(_worst(join_after["active_ticks"]) >= 0.0, "every spread join settled within %d ticks" % JOIN_MAX_TICKS)
	assert_time_bound(_median(join_after["step_ms"]), JOIN_STEP_MEDIAN_BOUND_MS, "longest server step of a join into explored town (median)")
	assert_time_bound(_worst(join_after["step_ms"]), JOIN_STEP_WORST_BOUND_MS, "longest server step of a join into explored town (worst)")
