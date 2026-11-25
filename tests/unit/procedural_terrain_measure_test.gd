extends TestCase
## F-34 measurements (docs/15, the F-34 section; notes/f34-map-variety.md): what the land
## of the generated map costs. Working out the terrain of a cell, giving it
## to BuildingService when the cell comes into memory, the server tick
## while a player runs through a forest, over a river and through a town,
## a mover's step and a path search among trees. The numbers are printed;
## real time only warns (docs/12 §1.1, assert_time_bound). The F-33 numbers
## (building a cell, loading an explored cell, the save) are printed by
## procedural_map_measure_test.gd, with the land in place.

const WORLD: String = "procedural_terrain_measure_world"
const NEVER: float = 1.0e9
const TICK: float = 1.0 / 60.0
const CELL_M: float = 50.0
const TILES: int = 50
const USEC_PER_MSEC: float = 1000.0
const RUN_SPEED_MPS: float = 6.0
const RUN_HALF_LENGTH_M: float = 300.0
const STEP_SAMPLES: int = 20000
## Provisional bounds (docs/15 F34-020..): one tick is 16.7 ms.
const TERRAIN_CELL_BOUND_MS: float = 4.0
const TICK_MEDIAN_BOUND_MS: float = 2.0
const GENERATOR_SETUP_BOUND_MS: float = 50.0


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


func _config() -> CompositionConfig:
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
	return config


func _map(world: ServerWorld) -> ProceduralMapService:
	return world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService


func _cells(world: ServerWorld) -> WorldCellService:
	return world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService


func _drain_events(world: ServerWorld) -> void:
	(world.get_system(BuildingService.SYSTEM_ID) as BuildingService).drain_events()
	(world.get_system(ContainerService.SYSTEM_ID) as ContainerService).drain_events()
	(world.get_system(ZombieService.SYSTEM_ID) as ZombieService).drain_events()


func _stats(samples: Array[float]) -> String:
	if samples.is_empty():
		return "no samples"
	var sorted: Array[float] = samples.duplicate()
	sorted.sort()
	@warning_ignore("integer_division")
	var median: float = sorted[sorted.size() / 2]
	@warning_ignore("integer_division")
	var p95: float = sorted[mini(sorted.size() - 1, sorted.size() * 95 / 100)]
	return "median %.3f ms, p95 %.3f ms, max %.3f ms (%d samples)" % [median, p95, sorted[sorted.size() - 1], sorted.size()]


func _median(samples: Array[float]) -> float:
	var sorted: Array[float] = samples.duplicate()
	sorted.sort()
	@warning_ignore("integer_division")
	return sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0


func _fresh_generator() -> ProceduralMapGenerator:
	return ProceduralMapGenerator.new(ProceduralMapSettings.load_or_null(), 20261123, CELL_M, Vector2(-2000.0, -2000.0), Vector2(2000.0, 2000.0), 2000.0, 1.0)


func test_measure_the_terrain_of_a_cell() -> void:
	var setup_ms: Array[float] = []
	var generator: ProceduralMapGenerator = null
	for _round: int in range(5):
		var started: int = Time.get_ticks_usec()
		generator = _fresh_generator()
		setup_ms.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
	print("[measure] f34 generator setup (towns, roads, rivers, forests, landmarks): %s" % _stats(setup_ms))
	var started_fingerprint: int = Time.get_ticks_usec()
	generator.layout_fingerprint()
	print("[measure] f34 layout fingerprint: %.3f ms" % (float(Time.get_ticks_usec() - started_fingerprint) / USEC_PER_MSEC))
	var forest: Array[float] = []
	var river: Array[float] = []
	var town: Array[float] = []
	var plain: Array[float] = []
	var plan_ms: Array[float] = []
	var edges_forest: int = 0
	var edges_river: int = 0
	var most_edges: int = 0
	for x: int in range(generator.min_cell().x, generator.max_cell().x + 1):
		for z: int in range(generator.min_cell().y, generator.max_cell().y + 1):
			var cell: Vector2i = Vector2i(x, z)
			var started: int = Time.get_ticks_usec()
			var plan: ProceduralCellPlan = generator.plan_cell(cell)
			var planned: int = Time.get_ticks_usec()
			var terrain: ProceduralCellTerrain = generator.terrain_of(cell, plan)
			var edges: PackedInt64Array = terrain.blocked_edge_keys()
			var tiles: PackedInt64Array = terrain.blocked_tile_keys()
			var elapsed: float = float(Time.get_ticks_usec() - planned) / USEC_PER_MSEC
			plan_ms.append(float(planned - started) / USEC_PER_MSEC)
			most_edges = maxi(most_edges, edges.size())
			if terrain.has_river():
				river.append(elapsed)
				edges_river += edges.size()
			elif terrain.ground == ProceduralCellTerrain.Ground.FOREST:
				forest.append(elapsed)
				edges_forest += edges.size()
			elif generator.cell_kind(cell) == ProceduralMapGenerator.CellKind.TOWN:
				town.append(elapsed)
			else:
				plain.append(elapsed)
			assert_true(tiles.size() <= TILES * TILES)
	print("[measure] f34 plan one cell (pure, every cell of the map): %s" % _stats(plan_ms))
	print("[measure] f34 terrain + blocked edges of one forest cell: %s; %d edges per cell" % [_stats(forest), edges_forest / maxi(forest.size(), 1)])
	print("[measure] f34 terrain + blocked edges of one river cell: %s; %d edges per cell" % [_stats(river), edges_river / maxi(river.size(), 1)])
	print("[measure] f34 terrain + blocked edges of one town cell: %s" % _stats(town))
	print("[measure] f34 terrain + blocked edges of one open cell: %s; most edges in one cell %d" % [_stats(plain), most_edges])
	assert_true(forest.size() > 300 and river.size() > 100)
	assert_time_bound(_median(setup_ms), GENERATOR_SETUP_BOUND_MS, "generator setup (median)")
	assert_time_bound(_median(forest), TERRAIN_CELL_BOUND_MS, "terrain of a forest cell (median)")
	assert_time_bound(_median(river), TERRAIN_CELL_BOUND_MS, "terrain of a river cell (median)")


## Runs a player along a line (teleported every tick, like the F-33 run)
## and prints the tick times.
func _run(world: ServerWorld, label: String, from: Vector3, direction: Vector3) -> Array[float]:
	var map: ProceduralMapService = _map(world)
	var cells: WorldCellService = _cells(world)
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var zombies: ZombieService = world.get_system(ZombieService.SYSTEM_ID) as ZombieService
	var player_id: String = world.online_player_ids()[0]
	var ticks: int = int(2.0 * RUN_HALF_LENGTH_M / (RUN_SPEED_MPS * TICK))
	var all_ticks: Array[float] = []
	var loading: Array[float] = []
	var quiet: Array[float] = []
	var peak_static: int = 0
	var peak_blocking: int = 0
	var peak_zombies: int = 0
	var installed_before: int = map.terrain_cells_installed
	var terrain_before: int = map.terrain_usec
	map.max_terrain_usec = 0
	world.get_player(player_id).position = from
	cells.refresh(world)
	map.finish_pending(world)
	for tick: int in range(ticks):
		world.get_player(player_id).position = from + direction * (float(tick) * RUN_SPEED_MPS * TICK)
		var loads: int = cells.load_count
		var unloads: int = cells.unload_count
		var started: int = Time.get_ticks_usec()
		world.step_systems(TICK)
		_drain_events(world)
		var elapsed: float = float(Time.get_ticks_usec() - started) / USEC_PER_MSEC
		all_ticks.append(elapsed)
		if cells.load_count != loads or cells.unload_count != unloads:
			loading.append(elapsed)
		else:
			quiet.append(elapsed)
		peak_static = maxi(peak_static, building.static_edge_count())
		peak_blocking = maxi(peak_blocking, building.blocking_edge_count())
		peak_zombies = maxi(peak_zombies, zombies.zombie_count())
	var installed: int = map.terrain_cells_installed - installed_before
	print("[measure] f34 run %s (%d m at %.0f m/s, %d ticks of 1/60 s): all ticks %s" % [label, int(2.0 * RUN_HALF_LENGTH_M), RUN_SPEED_MPS, ticks, _stats(all_ticks)])
	print("[measure] f34 run %s: ticks with nothing special: %s" % [label, _stats(quiet)])
	print("[measure] f34 run %s: ticks that loaded or released cells: %s" % [label, _stats(loading)])
	print("[measure] f34 run %s: land installed for %d cells, %.3f ms each on average, slowest %.3f ms; peak %d static edges of %d blocking edges, %d zombies, %d structures" % [label, installed, float(map.terrain_usec - terrain_before) / USEC_PER_MSEC / float(maxi(installed, 1)), float(map.max_terrain_usec) / USEC_PER_MSEC, peak_static, peak_blocking, peak_zombies, building.structure_count()])
	return all_ticks


func test_measure_runs_through_a_forest_over_a_river_and_through_a_town() -> void:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	_cells(world).set_store(WorldCellStore.new())
	world.seed_new_world(DevWorldSeed.new())
	var map: ProceduralMapService = _map(world)
	var generator: ProceduralMapGenerator = map.generator()
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	world.join("alice")
	# The densest forest cell away from rivers.
	var forest: Vector2i = Vector2i.ZERO
	var most: int = 0
	for x: int in range(-34, 34):
		for z: int in range(-34, 34):
			var trees: int = generator.terrain_of(Vector2i(x, z)).trees.size() if generator.river_mask(Vector2i(x, z)).is_empty() else 0
			if trees > most:
				most = trees
				forest = Vector2i(x, z)
	var forest_center: Vector3 = Vector3((float(forest.x) + 0.5) * CELL_M, 0.0, (float(forest.y) + 0.5) * CELL_M)
	var forest_ticks: Array[float] = _run(world, "through a forest", forest_center - Vector3(RUN_HALF_LENGTH_M, 0.0, 0.0), Vector3.RIGHT)
	# A mover's step and a search among the trees, with the forest in memory.
	world.get_player(world.online_player_ids()[0]).position = forest_center
	_cells(world).refresh(world)
	var from: Vector3 = building.nearest_free_position(forest_center, 4)
	var started: int = Time.get_ticks_usec()
	var blocked: int = 0
	for index: int in range(STEP_SAMPLES):
		var angle: float = TAU * float(index) / float(STEP_SAMPLES)
		var to: Vector3 = from + Vector3(cos(angle), 0.0, sin(angle)) * (RUN_SPEED_MPS * TICK)
		if world.resolve_movement(ServerWorld.ENTITY_KIND_PLAYER, from, to) != to:
			blocked += 1
	print("[measure] f34 one step of a mover among trees (%d blocking edges): %.3f us (%d of %d steps hit something)" % [building.blocking_edge_count(), float(Time.get_ticks_usec() - started) / float(STEP_SAMPLES), blocked, STEP_SAMPLES])
	started = Time.get_ticks_usec()
	var sight_blocked: int = 0
	for index: int in range(STEP_SAMPLES):
		var angle: float = TAU * float(index) / float(STEP_SAMPLES)
		if world.is_line_blocked(from, from + Vector3(cos(angle), 0.0, sin(angle)) * 12.0):
			sight_blocked += 1
	print("[measure] f34 one line of sight of 12 m in the densest forest: %.3f us; %d of %d lines are blocked by a tree" % [float(Time.get_ticks_usec() - started) / float(STEP_SAMPLES), sight_blocked, STEP_SAMPLES])
	var navigation: NavigationService = world.get_system(NavigationService.SYSTEM_ID) as NavigationService
	var search_ms: Array[float] = []
	var expanded: int = 0
	var found: int = 0
	for index: int in range(40):
		var angle: float = TAU * float(index) / 40.0
		var goal: Vector3 = building.nearest_free_position(from + Vector3(cos(angle), 0.0, sin(angle)) * 30.0, 4)
		started = Time.get_ticks_usec()
		var result: GridPathResult = navigation.find_path(from, goal)
		search_ms.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
		expanded += result.expanded_nodes
		found += 1 if result.found else 0
	print("[measure] f34 a path of 30 m through the densest forest: %s; %d of 40 found, %d nodes expanded on average" % [_stats(search_ms), found, expanded / 40])
	assert_true(found >= 38, "a forest can be walked through: %d of 40 ways found" % found)
	# Over the first river, along a road if there is one: straight across.
	var rivers: ProceduralRivers = generator.rivers()
	var river: int = 0 if rivers.axis_of(0) == ProceduralRivers.AXIS_Z else 1
	var middle: int = rivers.middle_at(river, 0)
	_run(world, "across a river", Vector3(float(middle) - RUN_HALF_LENGTH_M, 0.0, 0.5), Vector3.RIGHT)
	# Through the largest town, as F-33 measured it.
	var town: Dictionary = {}
	for candidate: Dictionary in generator.towns():
		if not bool(candidate[ProceduralMapGenerator.KEY_TOWN_HOME]) and (town.is_empty() or float(candidate[ProceduralMapGenerator.KEY_TOWN_RADIUS_M]) > float(town[ProceduralMapGenerator.KEY_TOWN_RADIUS_M])):
			town = candidate
	var corner: Vector2i = town[ProceduralMapGenerator.KEY_TOWN_CORNER]
	var town_ticks: Array[float] = _run(world, "through the largest town", Vector3(float(corner.x) * CELL_M - RUN_HALF_LENGTH_M, 0.0, float(corner.y) * CELL_M + 0.5), Vector3.RIGHT)
	assert_true(map.terrain_cells_installed > 50)
	assert_eq(map.refused_structures, 0)
	assert_time_bound(_median(forest_ticks), TICK_MEDIAN_BOUND_MS, "server tick while running through a forest (median)")
	assert_time_bound(_median(town_ticks), TICK_MEDIAN_BOUND_MS, "server tick while running through a town (median)")
	assert_time_bound(float(map.max_terrain_usec) / USEC_PER_MSEC, TERRAIN_CELL_BOUND_MS * 2.0, "installing the land of one cell (slowest)")
