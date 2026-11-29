extends TestCase
## F-35 measurements (docs/15 §30.1): what the 8 km world and its dense
## districts cost. The generator's setup (server start, client join), a plan
## per kind of block, and building a whole block at once, district by
## district. Prints "[measure] f35 ..." lines; the only assertions are that
## the work was done and bounds that warn (docs/12 §1.1, assert_time_bound).
## Loading explored cells from their files and a run through a town are in
## procedural_map_measure_test.gd (its town is the largest of the 8 km map).

const WORLD: String = "housing_measure_world"
const NEVER: float = 1.0e9
const CELL_M: float = 50.0
const HALF_M: float = 4000.0
const USEC_PER_MSEC: float = 1000.0
const CELLS_PER_DISTRICT: int = 40
const SETUP_BOUND_MS: float = 120.0
const DENSE_BUILD_BOUND_MS: float = 60.0
const DISTRICT_NAMES: Dictionary[int, String] = {
	ProceduralMapGenerator.District.CENTER: "centre",
	ProceduralMapGenerator.District.VILLA: "villa",
	ProceduralMapGenerator.District.DETACHED: "detached",
	ProceduralMapGenerator.District.TRAILER: "trailer",
	ProceduralMapGenerator.District.INDUSTRIAL: "industrial",
}


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


func _config() -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.respawn_delay_sec = NEVER
	config.dev_seed = DevWorldSeed.new()
	config.map_content = MapContentDefinition.load_or_null()
	config.procedural_map = ProceduralMapSettings.load_or_null()
	return config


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


func _new_generator(half_m: float, as_version: int = ProceduralMapGenerator.GENERATOR_VERSION) -> ProceduralMapGenerator:
	return ProceduralMapGenerator.new(ProceduralMapSettings.load_or_null(), 20261123, CELL_M, Vector2(-half_m, -half_m), Vector2(half_m, half_m), half_m, 1.0, {}, as_version)


func test_measure_the_setup_of_the_generator_by_world_size() -> void:
	var slowest: float = 0.0
	for half_m: float in [2000.0, 4000.0, 8000.0]:
		var setup_ms: Array[float] = []
		var print_ms: Array[float] = []
		var towns: int = 0
		for _run: int in range(5):
			var started: int = Time.get_ticks_usec()
			var generator: ProceduralMapGenerator = _new_generator(half_m)
			setup_ms.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
			started = Time.get_ticks_usec()
			generator.layout_fingerprint()
			print_ms.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
			towns = generator.towns().size()
		if is_equal_approx(half_m, HALF_M):
			slowest = _median(setup_ms)
		print("[measure] f35 generator setup, world %d km (%d towns): %s; fingerprint: %s" % [int(half_m / 500.0), towns, _stats(setup_ms), _stats(print_ms)])
	var old_ms: Array[float] = []
	for _run: int in range(5):
		var started: int = Time.get_ticks_usec()
		_new_generator(2000.0, 2)
		old_ms.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
	print("[measure] f35 setup of the generator that works as version 2 (a world with legacy cells pays it once more): %s" % _stats(old_ms))
	assert_true(slowest > 0.0)
	assert_time_bound(slowest, SETUP_BOUND_MS, "generator setup of the 8 km world (median)")


func test_measure_planning_and_building_a_block_of_each_district() -> void:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	var cells: WorldCellService = world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService
	cells.set_store(WorldCellStore.new())
	world.seed_new_world(DevWorldSeed.new())
	var map: ProceduralMapService = world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var generator: ProceduralMapGenerator = map.generator()
	# The first built blocks of each district, town by town.
	var chosen: Dictionary[int, Array] = {}
	for town: Dictionary in generator.towns():
		var corner: Vector2i = town[ProceduralMapGenerator.KEY_TOWN_CORNER]
		var reach: int = ceili(float(town[ProceduralMapGenerator.KEY_TOWN_RADIUS_M]) / CELL_M)
		for x: int in range(corner.x - reach, corner.x + reach):
			for z: int in range(corner.y - reach, corner.y + reach):
				var district: int = generator.district_of(Vector2i(x, z))
				if district == ProceduralMapGenerator.District.NONE:
					continue
				if not chosen.has(district):
					chosen[district] = []
				if (chosen[district] as Array).size() < CELLS_PER_DISTRICT and not generator.plan_cell(Vector2i(x, z)).buildings.is_empty():
					(chosen[district] as Array).append(Vector2i(x, z))
	var dense_ms: Array[float] = []
	for district: int in DISTRICT_NAMES:
		var plan_ms: Array[float] = []
		var build_ms: Array[float] = []
		var pieces: Array[float] = []
		var buildings: int = 0
		var bytes: int = 0
		for cell: Vector2i in chosen.get(district, []):
			var started: int = Time.get_ticks_usec()
			var plan: ProceduralCellPlan = generator.plan_cell(cell)
			plan_ms.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
			var cell_id: String = WorldCellGrid.id_of(cell)
			started = Time.get_ticks_usec()
			cells.load_cell_now(world, cell_id)
			map.finish_pending(world)
			building.drain_events()
			(world.get_system(ContainerService.SYSTEM_ID) as ContainerService).drain_events()
			(world.get_system(ZombieService.SYSTEM_ID) as ZombieService).drain_events()
			build_ms.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
			pieces.append(float(plan.piece_count(false)))
			buildings += plan.buildings.size()
			bytes += JSON.stringify(world.cell_document(cell_id)).length() if world.has_method("cell_document") else 0
		var count: int = maxi(build_ms.size(), 1)
		print("[measure] f35 %s block: plan %s | load + build at once %s | edge pieces median %d, max %d | %.1f buildings a block%s" % [DISTRICT_NAMES[district], _stats(plan_ms), _stats(build_ms), int(_median(pieces)), int(pieces.max()) if not pieces.is_empty() else 0, float(buildings) / float(count), (" | %.0f KB a cell document" % (float(bytes) / float(count) / 1024.0)) if bytes > 0 else ""])
		assert_true(build_ms.size() >= 10, "blocks of district %s were built" % DISTRICT_NAMES[district])
		if district == ProceduralMapGenerator.District.VILLA or district == ProceduralMapGenerator.District.TRAILER:
			dense_ms.append_array(build_ms)
	print("[measure] f35 placing: %.1f us a piece over %d pieces" % [float(map.placing_usec) / float(maxi(map.structures_placed, 1)), map.structures_placed])
	assert_eq(map.refused_structures, 0)
	assert_time_bound(_median(dense_ms), DENSE_BUILD_BOUND_MS, "building a villa or trailer block at once (median)")
