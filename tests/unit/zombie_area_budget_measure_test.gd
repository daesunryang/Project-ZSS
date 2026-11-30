extends TestCase
## F-38: measurements, not guarantees (AGENTS.md §6). Prints what the zombie
## step costs the server thread on this machine with one full area (64
## zombies around one player, the most there could be before F-38) and at
## the ceiling (four players far apart, 64 around each: 256), standing
## around and chasing. Open ground, no generated map: the cost of the
## zombies alone. The lines start with "[measure]"; docs/15 §33.1 records
## one run. The assertions only check that the measured work happened.

const WORLD: String = "zombie_area_measure_world"
const TICK: float = 1.0 / 60.0
const TICKS: int = 600
const NEVER: float = 1.0e9
const PER_AREA: int = 64
const SPOTS: Array[Vector3] = [Vector3(25.0, 0.0, 25.0), Vector3(3025.0, 0.0, 3025.0), Vector3(-3025.0, 0.0, 3025.0), Vector3(3025.0, 0.0, -3025.0)]
## Warning bound (assert_time_bound): the zombie step at the ceiling should
## stay under half of one 60 Hz tick (16.7 ms).
const STEP_P95_BOUND_MS: float = 8.0


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


func _world(chasing: bool) -> ServerWorld:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.health_recovery_per_world_sec = 0.0
	config.survival.respawn_delay_sec = NEVER
	config.zombie = (ZombieSettings.load_or_default() as ZombieSettings).duplicate(true) as ZombieSettings
	config.zombie.dev_spawn_count = 0
	if chasing:
		# They chase for the whole run and never land a hit: the player stays
		# alive and the cost stays that of a chase.
		config.zombie.attack_range_m = 0.02
		config.zombie.chase_stop_distance_m = 0.01
		config.zombie.chase_speed_mps = 0.05
	config.dev_seed = DevWorldSeed.new()
	config.map_content = null
	config.procedural_map = null
	config.world_cells = WorldCellSettings.new()
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	world.seed_new_world(DevWorldSeed.new())
	return world


## One run: `areas` players far apart with 64 zombies around each.
## Returns {zombies, awake, median, p95, worst, ai_per_tick, tick_median, tick_p95}.
func _run(areas: int, chasing: bool) -> Dictionary:
	var world: ServerWorld = _world(chasing)
	var service: ZombieService = world.get_system(ZombieService.SYSTEM_ID) as ZombieService
	var cells: WorldCellService = world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService
	for index: int in range(areas):
		world.join("player_%d" % index).position = SPOTS[index]
	cells.refresh(world)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 38
	for index: int in range(areas):
		for _zombie: int in range(PER_AREA):
			var angle: float = rng.randf() * TAU
			# Chasing: inside the sight range, facing the player. Else: all
			# over the active cells (up to 100 m away), facing anywhere.
			var radius: float = rng.randf_range(8.0, 22.0) if chasing else rng.randf_range(30.0, 100.0)
			var position: Vector3 = SPOTS[index] + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
			var yaw: float = ZombiePerception.yaw_towards(SPOTS[index] - position, 0.0) if chasing else rng.randf_range(-PI, PI)
			assert_true(service.spawn_zombie(world, position, yaw).ok, "zombie %d of area %d is spawned" % [_zombie, index])
	assert_eq(service.spawn_zombie(world, SPOTS[0]).reason, ZombieService.REASON_LIMIT, "the area is full")
	var step_ms: PackedFloat64Array = []
	var tick_ms: PackedFloat64Array = []
	var ai_updates: int = 0
	for _tick: int in range(TICKS):
		var started: int = Time.get_ticks_usec()
		world.step_systems(TICK)
		tick_ms.append(float(Time.get_ticks_usec() - started) / 1000.0)
		step_ms.append(service.last_step_msec)
		ai_updates += service.last_ai_update_count
		service.drain_events()
	var chasers: int = 0
	for zombie_id: String in service.zombie_ids():
		if service.get_zombie(zombie_id).state == ZombieState.State.CHASE:
			chasers += 1
	step_ms.sort()
	tick_ms.sort()
	return {
		"zombies": service.zombie_count(), "awake": service.simulated_count(), "chasers": chasers,
		"median": step_ms[step_ms.size() / 2], "p95": step_ms[step_ms.size() * 95 / 100], "worst": step_ms[step_ms.size() - 1],
		"ai_per_tick": float(ai_updates) / float(TICKS),
		"tick_median": tick_ms[tick_ms.size() / 2], "tick_p95": tick_ms[tick_ms.size() * 95 / 100],
	}


func _print(label: String, row: Dictionary) -> void:
	print("[measure] f38 %s: %d zombies (%d awake, %d chasing at the end); zombie step median %.3f / p95 %.3f / worst %.3f ms; AI decisions per tick %.2f; whole tick median %.3f / p95 %.3f ms" % [label, row["zombies"], row["awake"], row["chasers"], row["median"], row["p95"], row["worst"], row["ai_per_tick"], row["tick_median"], row["tick_p95"]])


func test_measure_the_zombie_step_at_one_area_and_at_the_ceiling() -> void:
	var ceiling_areas: int = ZombieSettings.load_or_default().full_budget_area_count
	assert_eq(ceiling_areas, SPOTS.size(), "test setup: one spot per full area")
	for chasing: bool in [false, true]:
		var kind: String = "chasing" if chasing else "standing around"
		var one: Dictionary = _run(1, chasing)
		var full: Dictionary = _run(ceiling_areas, chasing)
		_print("one area, %s" % kind, one)
		_print("ceiling (%d areas), %s" % [ceiling_areas, kind], full)
		assert_eq(one["zombies"], PER_AREA)
		assert_eq(full["zombies"], PER_AREA * ceiling_areas, "the ceiling was reached")
		assert_eq(full["awake"], full["zombies"], "all of them are simulated")
		assert_true(float(full["ai_per_tick"]) > 0.0, "they made decisions")
		if chasing:
			assert_true(int(full["chasers"]) > PER_AREA, "most of them chase: %d" % full["chasers"])
		assert_time_bound(float(full["p95"]), STEP_P95_BOUND_MS, "zombie step p95 at the ceiling, %s" % kind)
