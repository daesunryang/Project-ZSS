extends TestCase
## F-38 (docs/09 §15.3.4): the zombie limit is the limit of one area (the
## surroundings of the online players who are near each other), with a
## ceiling for the whole server.
##   - one player, or no player: exactly the old limit (64 by default);
##   - players far from each other each get their own 64;
##   - with more areas than `full_budget_area_count` the ceiling is shared
##     equally, and it is never passed by a spawn;
##   - players near each other, or linked through a third, are one area;
##   - the per-area counts follow spawns, removals, border crossings and
##     players that move; the same steps give the same world.
## Server rules only, the 8 km world, no generated map. The generated map
## and the zombies it could not place: zombie_deferred_spawn_test.gd.

const WORLD: String = "zombie_area_world"
const TICK: float = 0.05
const NEVER: float = 1.0e9
const CELL_M: float = 50.0
const AT_A: Vector3 = Vector3(25.0, 0.0, 25.0)
const AT_B: Vector3 = Vector3(3025.0, 0.0, 3025.0)
const AT_C: Vector3 = Vector3(-3025.0, 0.0, 3025.0)
const SHIPPED_LIMIT: int = 64
const SHIPPED_CEILING: int = 256

var _settings: ZombieSettings = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_settings = ZombieSettings.new()
	_settings.dev_spawn_count = 0
	_settings.wander_pause_min_sec = NEVER
	_settings.wander_pause_max_sec = NEVER
	# Nobody is seen: the zombies stay where the test put them.
	_settings.sight_range_m = 0.0


func after_each() -> void:
	GameLogger.set_capture(false)


func _world() -> ServerWorld:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.respawn_delay_sec = NEVER
	config.zombie = _settings
	config.dev_seed = DevWorldSeed.new()
	config.map_content = null
	config.procedural_map = null
	config.world_cells = WorldCellSettings.new()
	config.world_cells.refresh_period_sec = 0.0
	config.world_cells.preload_lookahead_sec = 0.0
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	world.seed_new_world(DevWorldSeed.new())
	return world


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _join(world: ServerWorld, key: String, position: Vector3) -> String:
	var player: PlayerState = world.join(key)
	player.position = position
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).refresh(world)
	return player.player_id


## Spawns up to `count` zombies on a ring around `center`; returns how many
## were accepted.
func _fill(world: ServerWorld, center: Vector3, count: int) -> int:
	var accepted: int = 0
	for index: int in range(count):
		var angle: float = TAU * float(index) / float(maxi(count, 1))
		if _zombies(world).spawn_zombie(world, center + Vector3(cos(angle) * 30.0, 0.0, sin(angle) * 30.0)).ok:
			accepted += 1
	return accepted


## Zombies whose cell is nearer to `own` than to `other` (ties: `own_first`).
func _counted_near(world: ServerWorld, own: Vector3, other: Vector3, own_first: bool) -> int:
	var service: ZombieService = _zombies(world)
	var own_cell: Vector2i = world.cell_coords_at(own)
	var other_cell: Vector2i = world.cell_coords_at(other)
	var count: int = 0
	for zombie_id: String in service.zombie_ids():
		var cell: Vector2i = world.cell_coords_at(service.get_zombie(zombie_id).position)
		var to_own: int = WorldCellGrid.distance(cell, own_cell)
		var to_other: int = WorldCellGrid.distance(cell, other_cell)
		if to_own < to_other or (to_own == to_other and own_first):
			count += 1
	return count


# ------------------------------------------------------------ settings

func test_the_shipped_numbers_and_their_validation() -> void:
	var shipped: ZombieSettings = ZombieSettings.load_or_default()
	assert_eq(shipped.validate().size(), 0, "the shipped settings are valid")
	assert_eq(shipped.max_active_zombies, SHIPPED_LIMIT, "one area: the limit that always was")
	assert_eq(shipped.full_budget_area_count, 4)
	assert_eq(shipped.zombie_ceiling(), SHIPPED_CEILING)
	assert_eq(shipped.area_link_distance_m, 400.0)
	assert_eq(shipped.deferred_spawn_retry_sec, 1.0)
	for areas: int in [0, 1, 2, 3, 4]:
		assert_eq(shipped.area_budget(areas), SHIPPED_LIMIT, "%d areas: every area gets the full limit" % areas)
	assert_eq(shipped.area_budget(5), 51, "five areas share the ceiling")
	assert_eq(shipped.area_budget(8), 32)
	assert_eq(shipped.area_budget(100000), 1, "never less than one")
	var broken: ZombieSettings = ZombieSettings.new()
	broken.full_budget_area_count = 0
	broken.area_link_distance_m = -1.0
	broken.deferred_spawn_retry_sec = 0.0
	var errors: String = "\n".join(broken.validate())
	assert_contains(errors, "full_budget_area_count")
	assert_contains(errors, "area_link_distance_m")
	assert_contains(errors, "deferred_spawn_retry_sec")
	broken.area_link_distance_m = NAN
	assert_contains("\n".join(broken.validate()), "area_link_distance_m")


# ------------------------------------------------------------ one area

func test_without_a_player_the_limit_is_the_old_one() -> void:
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	assert_eq(service.area_count(world), 0)
	assert_eq(_fill(world, AT_A, SHIPPED_LIMIT), SHIPPED_LIMIT)
	assert_false(service.has_spawn_room())
	assert_eq(service.spawn_zombie(world, AT_A).reason, ZombieService.REASON_LIMIT)
	assert_eq(service.spawn_zombie(world, AT_B).reason, ZombieService.REASON_LIMIT, "far away too: one limit for the server")
	assert_eq(service.zombie_count(), SHIPPED_LIMIT)


func test_one_player_has_exactly_the_old_limit() -> void:
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	_join(world, "alice", AT_A)
	assert_eq(service.area_count(world), 1)
	assert_eq(service.area_budget_now(world), SHIPPED_LIMIT)
	assert_eq(service.spawn_room_at(world, AT_A), SHIPPED_LIMIT)
	# Half of them far from the player: they count all the same.
	assert_eq(_fill(world, AT_A, 32), 32)
	assert_eq(_fill(world, AT_B, 32), 32)
	assert_eq(service.spawn_room_at(world, AT_A), 0)
	assert_eq(service.spawn_room_at(world, AT_B), 0)
	assert_false(service.has_spawn_room())
	assert_eq(service.spawn_zombie(world, AT_A).reason, ZombieService.REASON_LIMIT)
	assert_eq(service.spawn_zombie(world, AT_B).reason, ZombieService.REASON_LIMIT)
	assert_eq(service.zombie_count(), SHIPPED_LIMIT)
	assert_eq(service.area_population_at(world, AT_C), SHIPPED_LIMIT, "one area holds every zombie")


func test_players_who_are_together_share_one_area() -> void:
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	_join(world, "alice", AT_A)
	# Eight cells away (400 m): still linked.
	var bob: String = _join(world, "bob", AT_A + Vector3(8.0 * CELL_M, 0.0, 0.0))
	assert_eq(service.area_count(world), 1)
	assert_eq(_fill(world, AT_A, SHIPPED_LIMIT + 5), SHIPPED_LIMIT, "two players together get the one limit")
	# Nine cells away: two areas.
	world.get_player(bob).position = AT_A + Vector3(9.0 * CELL_M, 0.0, 0.0)
	assert_eq(service.area_count(world), 2)
	# A third player between them links them again.
	world.get_player(bob).position = AT_A + Vector3(16.0 * CELL_M, 0.0, 0.0)
	assert_eq(service.area_count(world), 2)
	_join(world, "carol", AT_A + Vector3(8.0 * CELL_M, 0.0, 0.0))
	assert_eq(service.area_count(world), 1, "linked through the player in the middle")
	assert_eq(service.spawn_zombie(world, AT_A).reason, ZombieService.REASON_LIMIT)


# ------------------------------------------------------------ several areas

func test_two_players_far_apart_each_get_their_zombies() -> void:
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	_join(world, "alice", AT_A)
	_join(world, "bob", AT_B)
	assert_eq(service.area_count(world), 2)
	assert_eq(service.area_budget_now(world), SHIPPED_LIMIT)
	assert_eq(_fill(world, AT_A, SHIPPED_LIMIT + 3), SHIPPED_LIMIT, "alice's town takes its 64")
	assert_eq(service.spawn_room_at(world, AT_A), 0)
	assert_eq(service.spawn_room_at(world, AT_B), SHIPPED_LIMIT, "and bob's town is not empty for it")
	assert_true(service.has_spawn_room())
	assert_eq(_fill(world, AT_B, SHIPPED_LIMIT + 3), SHIPPED_LIMIT)
	assert_eq(service.zombie_count(), 2 * SHIPPED_LIMIT)
	assert_eq(service.area_population_at(world, AT_A), SHIPPED_LIMIT)
	assert_eq(service.area_population_at(world, AT_B), SHIPPED_LIMIT)
	assert_eq(service.spawn_zombie(world, AT_A).reason, ZombieService.REASON_LIMIT)
	assert_eq(service.spawn_zombie(world, AT_B).reason, ZombieService.REASON_LIMIT)


func test_the_ceiling_is_shared_and_never_passed() -> void:
	_settings.max_active_zombies = 4
	_settings.full_budget_area_count = 2
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	_join(world, "alice", AT_A)
	var bob: String = _join(world, "bob", AT_B)
	_join(world, "carol", AT_C)
	assert_eq(service.area_count(world), 3)
	assert_eq(service.area_budget_now(world), 2, "three areas share a ceiling of eight")
	for center: Vector3 in [AT_A, AT_B, AT_C]:
		assert_eq(_fill(world, center, 5), 2)
	assert_eq(service.zombie_count(), 6)
	# Bob leaves: two areas with four each; his zombies count for whoever is
	# nearest now: alice.
	world.leave(bob)
	assert_eq(service.area_count(world), 2)
	assert_eq(service.area_budget_now(world), 4)
	assert_eq(service.area_population_at(world, AT_A), 4)
	assert_eq(service.area_population_at(world, AT_B), 4)
	assert_eq(service.area_population_at(world, AT_C), 2)
	assert_eq(_fill(world, AT_A, 3), 0, "alice's area is full")
	assert_eq(_fill(world, AT_C, 5), 2)
	assert_eq(service.zombie_count(), 8, "the ceiling")
	assert_false(service.has_spawn_room())
	# A new area appears: its share is two, but the server is at its ceiling.
	_join(world, "dave", Vector3(-3025.0, 0.0, -3025.0))
	assert_eq(service.area_count(world), 3)
	assert_eq(service.spawn_room_at(world, Vector3(-3025.0, 0.0, -3025.0)), 0)
	assert_eq(service.spawn_zombie(world, Vector3(-3025.0, 0.0, -3025.0)).reason, ZombieService.REASON_LIMIT)
	assert_eq(service.zombie_count(), 8)


func test_areas_that_join_are_over_budget_until_zombies_go() -> void:
	_settings.max_active_zombies = 3
	_settings.corpse_remove_delay_sec = 0.0
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	var alice: String = _join(world, "alice", AT_A)
	var bob: String = _join(world, "bob", AT_B)
	assert_eq(_fill(world, AT_A, 3), 3)
	assert_eq(_fill(world, AT_B, 3), 3)
	# Bob comes to alice: one area with six zombies in memory, limit three.
	world.get_player(bob).position = AT_A
	assert_eq(service.area_count(world), 1)
	assert_eq(service.zombie_count(), 6, "nothing is removed")
	assert_eq(service.spawn_room_at(world, AT_A), 0)
	assert_eq(service.spawn_zombie(world, AT_A).reason, ZombieService.REASON_LIMIT)
	# Four of them die next to the players and their corpses go.
	var killed: int = 0
	for zombie_id: String in service.zombie_ids():
		if killed < 4 and service.get_zombie(zombie_id).position.distance_to(AT_A) < 100.0:
			assert_true(service.apply_damage_to_zombie(zombie_id, 1000.0, alice).ok)
			killed += 1
	assert_eq(killed, 3, "test setup: three zombies stand next to alice")
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).refresh(world)
	world.step_systems(TICK)
	world.step_systems(TICK)
	assert_eq(service.zombie_count(), 3, "the three far ones are still in memory")
	assert_eq(service.spawn_room_at(world, AT_A), 0, "still at the limit")
	world.get_player(bob).position = AT_B
	assert_eq(service.area_count(world), 2)
	assert_eq(service.spawn_room_at(world, AT_A), 3)
	assert_eq(service.spawn_room_at(world, AT_B), 0)


# ------------------------------------------------------------ bookkeeping

func test_the_area_counts_follow_everything_that_happens() -> void:
	_settings.max_active_zombies = 40
	_settings.corpse_remove_delay_sec = 0.0
	_settings.wander_pause_min_sec = 0.0
	_settings.wander_pause_max_sec = 0.1
	_settings.wander_radius_m = 60.0
	_settings.wander_speed_mps = 20.0
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	var alice: String = _join(world, "alice", AT_A)
	var bob: String = _join(world, "bob", AT_B)
	var cells: WorldCellService = world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 38
	for round_index: int in range(40):
		var a_at: Vector3 = world.get_player(alice).position
		var b_at: Vector3 = world.get_player(bob).position
		for _spawn: int in range(4):
			var center: Vector3 = a_at if rng.randf() < 0.5 else b_at
			service.spawn_zombie(world, center + Vector3(rng.randf_range(-120.0, 120.0), 0.0, rng.randf_range(-120.0, 120.0)))
		var ids: PackedStringArray = service.zombie_ids()
		if not ids.is_empty():
			var victim: String = ids[rng.randi_range(0, ids.size() - 1)]
			if service.get_zombie(victim).is_alive():
				service.apply_damage_to_zombie(victim, 1000.0, alice)
		for _tick: int in range(10):
			world.step_systems(TICK)
		if round_index % 5 == 4:
			# The players walk a cell further apart or back.
			world.get_player(alice).position = a_at + Vector3(CELL_M * float(rng.randi_range(-1, 1)), 0.0, 0.0)
			world.get_player(bob).position = b_at + Vector3(0.0, 0.0, CELL_M * float(rng.randi_range(-1, 1)))
			cells.refresh(world)
		a_at = world.get_player(alice).position
		b_at = world.get_player(bob).position
		assert_eq(service.area_count(world), 2)
		assert_eq(service.area_population_at(world, a_at), _counted_near(world, a_at, b_at, true), "round %d: alice's area" % round_index)
		assert_eq(service.area_population_at(world, b_at), _counted_near(world, b_at, a_at, false), "round %d: bob's area" % round_index)
		assert_true(service.area_population_at(world, a_at) <= 40 and service.area_population_at(world, b_at) <= 40, "round %d: within the budget" % round_index)
		assert_eq(service.area_population_at(world, a_at) + service.area_population_at(world, b_at), service.zombie_count())
	assert_true(service.zombie_count() > 20, "test setup: zombies were spawned (%d)" % service.zombie_count())


func test_the_same_steps_give_the_same_world() -> void:
	_settings.max_active_zombies = 5
	var documents: PackedStringArray = []
	var refusals: PackedStringArray = []
	for _run: int in range(2):
		var world: ServerWorld = _world()
		var service: ZombieService = _zombies(world)
		# The order the players came in does not matter: ids are sorted.
		_join(world, "bob", AT_B)
		_join(world, "alice", AT_A)
		var refused: PackedStringArray = []
		for index: int in range(16):
			var center: Vector3 = AT_A if index % 3 != 0 else AT_B
			var result: ActionResult = service.spawn_zombie(world, center + Vector3(float(index), 0.0, 0.0))
			refused.append(result.reason if not result.ok else str(result.event["zombie_id"]))
		for _tick: int in range(20):
			world.step_systems(TICK)
		refusals.append(",".join(refused))
		var rows: PackedStringArray = []
		for zombie_id: String in service.zombie_ids():
			rows.append(JSON.stringify(service.get_zombie(zombie_id).to_dict()))
		documents.append("\n".join(rows))
	assert_eq(refusals[0], refusals[1])
	assert_eq(documents[0], documents[1])
	assert_contains(refusals[0], ZombieService.REASON_LIMIT, "test setup: some spawns were refused")
