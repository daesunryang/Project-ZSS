extends TestCase
## F-36 measurements (docs/15 §31, notes/f36-async-cells.md): what loading
## an explored town cell from its file costs the server thread, on that
## thread (as before F-36, and still in tests and tools) and with the read
## on a worker thread (as on a server). The save is the one a run through
## the largest town leaves (the setup of procedural_map_measure_test.gd);
## it is then started again twice and the same run is made on each.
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
	return {"load_ms": load_ms, "tick_ms": tick_ms, "all_ms": all_ms, "town_cells": town_cells, "most_loads_in_a_tick": most_loads_in_a_tick, "background": cells.background_load_count, "forced": cells.forced_load_count, "failed": cells.failed_load_count, "generated": map.structures_placed, "structures": (world.get_system(BuildingService.SYSTEM_ID) as BuildingService).structure_count()}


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
