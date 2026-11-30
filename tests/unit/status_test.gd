extends TestCase
## Status indicators (docs/02 "상태 지표"): the level boundaries of every
## threshold, the rules of each status (fear from zombies nearby, stress,
## boredom, depression, nausea, drunkenness), tick-size independence, the
## movement penalties, the reset for a new character, save -> load of the
## "status" player fragment, the client mirror and the HUD icon data. No
## nodes. Network: tests/integration/status_net_test.gd.

const WORLD: String = "status_test_world"
const TICK: float = 0.05
const NEVER: float = 1.0e9
const EPSILON: float = 0.0001
const HOUR: float = 3600.0
const FROZEN_NEED_HOURS: float = 100000.0
const SPAWN: Vector3 = Vector3(5.5, 0.0, 5.5)
const BAD_FOOD: String = "test_bad_food"
const LIQUOR: String = "test_liquor"
const GOOD_FOOD: String = "test_good_food"
const LIQUOR_MOOD: float = 15.0

var _settings: StatusSettings = null
var _survival_settings: SurvivalSettings = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_settings = StatusSettings.new()
	_survival_settings = SurvivalSettings.new()
	# Nothing but the test changes a vital.
	_survival_settings.hunger_hours_to_max = FROZEN_NEED_HOURS
	_survival_settings.thirst_hours_to_max = FROZEN_NEED_HOURS
	_survival_settings.fatigue_hours_to_max = FROZEN_NEED_HOURS
	_survival_settings.health_recovery_per_world_sec = 0.0
	_survival_settings.wound_recovery_per_world_sec = 0.0
	_survival_settings.bleeding_health_loss_per_severity_per_world_sec = 0.0
	_survival_settings.respawn_delay_sec = NEVER


func after_each() -> void:
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _catalog() -> ItemCatalog:
	var catalog: ItemCatalog = ItemCatalog.new()
	var bad: ItemDefinition = _food(BAD_FOOD)
	bad.consume_sickness_chance = 1.0
	catalog.add(bad)
	var liquor: ItemDefinition = _food(LIQUOR)
	liquor.consume_mood_change = LIQUOR_MOOD
	liquor.consume_causes_hand_tremor = true
	catalog.add(liquor)
	catalog.add(_food(GOOD_FOOD))
	return catalog


func _food(definition_id: String) -> ItemDefinition:
	var definition: ItemDefinition = ItemDefinition.new()
	definition.definition_id = definition_id
	definition.max_stack = 10
	definition.consume_hunger_reduction = 1.0
	return definition


func _config() -> CompositionConfig:
	# from_defaults() hands out shared cached resources: replace, never edit.
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.gameplay.world_half_extent_m = 50.0
	config.gameplay.player_spawn_position = SPAWN
	# Scale 1: a second of step_systems() is a calendar second too.
	config.clock = WorldClockSettings.new()
	config.clock.time_scale = 1.0
	config.survival = _survival_settings
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	# Zombies that neither notice nor move: they only stand near the player.
	config.zombie.sight_range_m = 0.0
	config.zombie.hearing_multiplier = 0.0
	config.zombie.wander_speed_mps = 0.0
	config.catalog = _catalog()
	config.status = _settings
	config.world_cells = WorldCellSettings.new()
	config.world_cells.cell_size_m = 10.0
	config.world_cells.bounds_min_m = Vector2(-50.0, -50.0)
	config.world_cells.bounds_max_m = Vector2(50.0, 50.0)
	config.world_cells.active_radius_cells = 1
	config.world_cells.preload_radius_cells = 2
	config.world_cells.preload_lookahead_sec = 0.0
	config.world_cells.refresh_period_sec = 0.0
	return config


func _world() -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	world.seed_new_world(DevWorldSeed.new())
	return world


func _status(world: ServerWorld) -> StatusService:
	return world.get_system(StatusService.SYSTEM_ID) as StatusService


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _run(world: ServerWorld, seconds: float, tick: float = TICK) -> void:
	for index: int in range(roundi(seconds / tick)):
		world.step_systems(tick)


func _near(actual: float, expected: float, tolerance: float = EPSILON) -> bool:
	return absf(actual - expected) <= tolerance


func _give(world: ServerWorld, player: PlayerState, definition_id: String) -> String:
	var item_id: String = world.inventory.spawn_world_item(definition_id, 1, world.cell_id_at(player.position), player.position)
	var result: ActionResult = world.try_pickup(player.player_id, item_id)
	if not result.ok:
		fail("test setup: pickup failed: " + result.reason)
	return item_id


func _bruise(world: ServerWorld, player_id: String, damage: float) -> void:
	if not _survival(world).apply_damage(player_id, DamageInput.create("test", BodyPart.Part.TORSO, Wound.Type.BRUISE, damage)).ok:
		fail("test setup: damage refused")


func _wound(severity: float, bleeding: bool) -> Wound:
	var wound: Wound = Wound.new()
	wound.severity = severity
	wound.is_bleeding = bleeding
	return wound


func _json(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value)) as Dictionary


# ------------------------------------------------------------ data and levels

func test_the_shipped_settings_are_valid_and_broken_ones_are_refused() -> void:
	var shipped: StatusSettings = StatusSettings.load_or_default()
	assert_eq(shipped.validate().size(), 0, "; ".join(shipped.validate()))
	assert_eq(_settings.validate().size(), 0, "the script defaults are valid too")
	var breakers: Array[Callable] = [
		func(s: StatusSettings) -> void: s.default_thresholds = Vector3(50.0, 25.0, 75.0),
		func(s: StatusSettings) -> void: s.pain_thresholds = Vector3(0.0, 25.0, 75.0),
		func(s: StatusSettings) -> void: s.stamina_thresholds = Vector3(10.0, 20.0, 101.0),
		func(s: StatusSettings) -> void: s.injury_thresholds = Vector3(10.0, 20.0, NAN),
		func(s: StatusSettings) -> void: s.need_critical_fraction = 0.0,
		func(s: StatusSettings) -> void: s.fear_check_interval_sec = 0.0,
		func(s: StatusSettings) -> void: s.fear_rise_per_sec = -1.0,
		func(s: StatusSettings) -> void: s.nausea_fall_per_world_hour = NAN,
		func(s: StatusSettings) -> void: s.pain_critical_movement_multiplier = 1.5,
		func(s: StatusSettings) -> void: s.bleeding_full_count = 0,
	]
	for index: int in range(breakers.size()):
		var broken: StatusSettings = StatusSettings.new()
		breakers[index].call(broken)
		assert_true(broken.validate().size() > 0, "broken settings %d are refused" % index)


func test_the_status_list_has_17_indicators_and_8_stored_values() -> void:
	assert_eq(StatusKind.IDS.size(), 17)
	var seen: Dictionary[String, bool] = {}
	for status_id: String in StatusKind.IDS:
		assert_false(seen.has(status_id), "ids are unique: " + status_id)
		seen[status_id] = true
		assert_true(StatusPresentationFormatter.STATUS_NAMES.has(status_id), "a Korean name for " + status_id)
		assert_true(StatusPresentationFormatter.STATUS_GLYPHS.has(status_id), "an icon label for " + status_id)
	assert_eq(StatusKind.STORED_IDS.size(), 8)
	for status_id: String in StatusKind.STORED_IDS:
		assert_true(StatusKind.is_valid(status_id))
	for status_id: String in StatusKind.NO_CAUSE_IDS:
		assert_true(StatusKind.is_valid(status_id))
	assert_eq(StatusKind.LEVEL_NAMES.size(), 4, "four levels")
	assert_false(StatusKind.is_valid("mood"))
	assert_false(StatusKind.is_stored(StatusKind.HUNGER), "hunger is read from the vitals")


func test_a_value_at_a_threshold_has_that_level_for_every_indicator() -> void:
	var step: float = 0.001
	for status_id: String in StatusKind.IDS:
		var thresholds: Vector3 = _settings.thresholds_of(status_id)
		assert_eq(StatusRules.level_for(0.0, thresholds), StatusKind.Level.OK, status_id)
		assert_eq(StatusRules.level_for(thresholds.x - step, thresholds), StatusKind.Level.OK, status_id + " just below caution")
		assert_eq(StatusRules.level_for(thresholds.x, thresholds), StatusKind.Level.CAUTION, status_id + " at caution")
		assert_eq(StatusRules.level_for(thresholds.x + step, thresholds), StatusKind.Level.CAUTION, status_id + " just above caution")
		assert_eq(StatusRules.level_for(thresholds.y - step, thresholds), StatusKind.Level.CAUTION, status_id + " just below danger")
		assert_eq(StatusRules.level_for(thresholds.y, thresholds), StatusKind.Level.DANGER, status_id + " at danger")
		assert_eq(StatusRules.level_for(thresholds.y + step, thresholds), StatusKind.Level.DANGER, status_id + " just above danger")
		assert_eq(StatusRules.level_for(thresholds.z - step, thresholds), StatusKind.Level.DANGER, status_id + " just below critical")
		assert_eq(StatusRules.level_for(thresholds.z, thresholds), StatusKind.Level.CRITICAL, status_id + " at critical")
		assert_eq(StatusRules.level_for(StatusRules.VALUE_MAX, thresholds), StatusKind.Level.CRITICAL, status_id + " at the top")
	assert_eq(_settings.thresholds_of(StatusKind.FEAR), Vector3(25.0, 50.0, 75.0))
	assert_eq(_settings.thresholds_of(StatusKind.STAMINA), Vector3(60.0, 80.0, 95.0))
	assert_eq(_settings.thresholds_of(StatusKind.INJURY), Vector3(10.0, 40.0, 70.0))
	assert_eq(_settings.thresholds_of(StatusKind.PAIN), Vector3(15.0, 45.0, 75.0))


func test_need_stamina_infection_and_wound_levels_follow_their_sources() -> void:
	var s: SurvivalSettings = SurvivalSettings.new()
	var critical: float = s.need_max * _settings.need_critical_fraction
	var cases: Array[Array] = [
		[0.0, StatusKind.Level.OK], [s.need_caution_threshold - 0.01, StatusKind.Level.OK],
		[s.need_caution_threshold, StatusKind.Level.CAUTION], [s.need_danger_threshold - 0.01, StatusKind.Level.CAUTION],
		[s.need_danger_threshold, StatusKind.Level.DANGER], [critical - 0.01, StatusKind.Level.DANGER],
		[critical, StatusKind.Level.CRITICAL], [s.need_max, StatusKind.Level.CRITICAL],
	]
	for row: Array in cases:
		assert_eq(StatusRules.need_level(float(row[0]), s.need_max, s.need_caution_threshold, s.need_danger_threshold, _settings.need_critical_fraction), row[1], "need %s" % str(row[0]))
	# Stamina: 100 x the share that is spent.
	assert_true(_near(StatusRules.stamina_value(100.0, 100.0), 0.0))
	assert_true(_near(StatusRules.stamina_value(40.0, 100.0), 60.0))
	assert_true(_near(StatusRules.stamina_value(0.0, 100.0), 100.0))
	assert_eq(StatusRules.level_for(StatusRules.stamina_value(41.0, 100.0), _settings.stamina_thresholds), StatusKind.Level.OK)
	assert_eq(StatusRules.level_for(StatusRules.stamina_value(40.0, 100.0), _settings.stamina_thresholds), StatusKind.Level.CAUTION)
	assert_eq(StatusRules.level_for(StatusRules.stamina_value(20.0, 100.0), _settings.stamina_thresholds), StatusKind.Level.DANGER)
	assert_eq(StatusRules.level_for(StatusRules.stamina_value(5.0, 100.0), _settings.stamina_thresholds), StatusKind.Level.CRITICAL)
	# Infection: nothing shows while it is latent.
	assert_eq(StatusRules.infection_level(InfectionState.Stage.NONE), StatusKind.Level.OK)
	assert_eq(StatusRules.infection_level(InfectionState.Stage.LATENT), StatusKind.Level.OK)
	assert_eq(StatusRules.infection_level(InfectionState.Stage.EARLY), StatusKind.Level.CAUTION)
	assert_eq(StatusRules.infection_level(InfectionState.Stage.PROGRESSING), StatusKind.Level.DANGER)
	assert_eq(StatusRules.infection_level(InfectionState.Stage.SEVERE), StatusKind.Level.CRITICAL)
	assert_eq(StatusRules.infection_level(InfectionState.Stage.TERMINAL), StatusKind.Level.CRITICAL)
	# Wounds.
	var none: Array[Wound] = []
	assert_true(_near(StatusRules.injury_value(none, 3.0), 0.0))
	assert_true(_near(StatusRules.pain_value(none, 30.0, 1.5), 0.0))
	assert_true(_near(StatusRules.bleeding_value(none, 4), 0.0))
	var wounds: Array[Wound] = [_wound(0.5, false), _wound(0.4, true)]
	assert_true(_near(StatusRules.injury_value(wounds, 3.0), 30.0), "0.9 of 3.0")
	assert_true(_near(StatusRules.pain_value(wounds, 30.0, 1.5), 33.0), "(0.5 + 0.4 x 1.5) x 30")
	assert_true(_near(StatusRules.bleeding_value(wounds, 4), 25.0), "one of four")
	# Bleeding wounds 1, 2, 3 are caution, danger, critical.
	var bleeding: Array[Wound] = []
	var expected: Array[int] = [StatusKind.Level.CAUTION, StatusKind.Level.DANGER, StatusKind.Level.CRITICAL, StatusKind.Level.CRITICAL]
	for index: int in range(expected.size()):
		bleeding.append(_wound(0.3, true))
		assert_eq(StatusRules.level_for(StatusRules.bleeding_value(bleeding, _settings.bleeding_full_count), _settings.thresholds_of(StatusKind.BLEEDING)), expected[index], "%d bleeding wounds" % (index + 1))


func test_approach_moves_linearly_and_never_passes_the_target() -> void:
	assert_true(_near(StatusRules.approach(0.0, 40.0, 20.0, 4.0, 1.0), 20.0))
	assert_true(_near(StatusRules.approach(0.0, 40.0, 20.0, 4.0, 5.0), 40.0), "stops at the target")
	assert_true(_near(StatusRules.approach(40.0, 0.0, 20.0, 4.0, 2.5), 30.0))
	assert_true(_near(StatusRules.approach(40.0, 0.0, 20.0, 4.0, 100.0), 0.0))
	assert_true(_near(StatusRules.approach(7.0, 7.0, 20.0, 4.0, 3.0), 7.0))
	assert_true(_near(StatusRules.approach(7.0, 50.0, 20.0, 4.0, 0.0), 7.0), "no time, no change")
	assert_true(_near(StatusRules.fear_target(0, 20.0), 0.0))
	assert_true(_near(StatusRules.fear_target(2, 20.0), 40.0))
	assert_true(_near(StatusRules.fear_target(9, 20.0), 100.0), "capped")


# ------------------------------------------------------------ fear

func test_fear_follows_the_living_zombies_within_the_radius() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var status: StatusService = _status(world)
	_run(world, 3.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.FEAR), 0.0), "no zombie, no fear")
	assert_eq(status.level_of(alice.player_id, StatusKind.FEAR), StatusKind.Level.OK)

	# Far zombies do not count (the radius is 15 m).
	assert_true(_zombies(world).spawn_zombie(world, SPAWN + Vector3(15.5, 0.0, 0.0)).ok)
	assert_true(_zombies(world).spawn_zombie(world, SPAWN + Vector3(0.0, 0.0, -30.0)).ok)
	assert_eq(_zombies(world).living_count_near(world, alice.position, _settings.fear_radius_m), 0)
	_run(world, 3.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.FEAR), 0.0), "zombies out of the radius")

	# One zombie near: fear rises to 20 and stays (below caution).
	var first: ActionResult = _zombies(world).spawn_zombie(world, SPAWN + Vector3(14.5, 0.0, 0.0))
	assert_true(first.ok)
	assert_eq(_zombies(world).living_count_near(world, alice.position, _settings.fear_radius_m), 1)
	_run(world, 5.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.FEAR), 20.0), "one zombie = 20")
	assert_eq(status.level_of(alice.player_id, StatusKind.FEAR), StatusKind.Level.OK)

	# Many near, also across a cell border: 4 zombies = 80 = critical.
	for offset: Vector3 in [Vector3(-6.0, 0.0, 0.0), Vector3(0.0, 0.0, 9.0), Vector3(3.0, 0.0, -3.0)]:
		assert_true(_zombies(world).spawn_zombie(world, SPAWN + offset).ok)
	assert_eq(_zombies(world).living_count_near(world, alice.position, _settings.fear_radius_m), 4)
	_run(world, 6.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.FEAR), 80.0), "four zombies = 80")
	assert_eq(status.level_of(alice.player_id, StatusKind.FEAR), StatusKind.Level.CRITICAL)

	# A dead zombie does not frighten; fear falls slowly (4 per second).
	var zombie_id: String = str(first.event.get("zombie_id", ""))
	assert_true(_zombies(world).has_zombie(zombie_id), "test setup: the spawn event names the zombie")
	assert_true(_zombies(world).apply_damage_to_zombie(zombie_id, 100000.0, alice.player_id).ok)
	assert_eq(_zombies(world).living_count_near(world, alice.position, _settings.fear_radius_m), 3)
	_run(world, 2.0)
	var falling: float = status.value_of(alice.player_id, StatusKind.FEAR)
	assert_true(falling < 80.0 and falling > 60.0, "falling toward 60, slower than it rose: %f" % falling)
	_run(world, 10.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.FEAR), 60.0), "three zombies = 60")
	assert_eq(status.level_of(alice.player_id, StatusKind.FEAR), StatusKind.Level.DANGER)


func test_fear_does_not_depend_on_the_tick_size() -> void:
	var results: Array[float] = []
	for tick: float in [0.05, 0.25, 1.0]:
		var world: ServerWorld = _world()
		var alice: PlayerState = world.join("alice")
		for offset: Vector3 in [Vector3(4.0, 0.0, 0.0), Vector3(-4.0, 0.0, 0.0), Vector3(0.0, 0.0, 4.0)]:
			assert_true(_zombies(world).spawn_zombie(world, SPAWN + offset).ok)
		_run(world, 2.0, tick)
		results.append(_status(world).value_of(alice.player_id, StatusKind.FEAR))
	assert_true(_near(results[0], 40.0, 0.001), "2 s x 20 per s toward 60: %f" % results[0])
	assert_true(_near(results[1], results[0], 0.001), "0.25 s ticks: %f" % results[1])
	assert_true(_near(results[2], results[0], 0.001), "1 s ticks: %f" % results[2])


# ------------------------------------------------------------ stress, boredom, depression

func test_stress_rises_under_pain_and_falls_without_it_whatever_the_tick() -> void:
	var results: Array[float] = []
	for tick: float in [1.0, 60.0, 900.0]:
		var world: ServerWorld = _world()
		var alice: PlayerState = world.join("alice")
		var status: StatusService = _status(world)
		# Four bruises of severity 0.4: pain 48 = danger (45).
		for index: int in range(4):
			_bruise(world, alice.player_id, 20.0)
		_run(world, HOUR, tick)
		assert_eq(status.level_of(alice.player_id, StatusKind.PAIN), StatusKind.Level.DANGER)
		results.append(status.value_of(alice.player_id, StatusKind.STRESS))
	assert_true(_near(results[0], _settings.stress_rise_per_world_hour, 0.01), "one hour of pain: %f" % results[0])
	assert_true(_near(results[1], results[0], 0.01), "60 s ticks: %f" % results[1])
	assert_true(_near(results[2], results[0], 0.01), "900 s ticks: %f" % results[2])

	# Without pain or fear it falls again, never below 0.
	var calm: ServerWorld = _world()
	var bob: PlayerState = calm.join("bob")
	assert_true(_status(calm).set_stored_value(bob.player_id, StatusKind.STRESS, 12.0).ok)
	_run(calm, HOUR, 60.0)
	assert_true(_near(_status(calm).value_of(bob.player_id, StatusKind.STRESS), 12.0 - _settings.stress_fall_per_world_hour, 0.01))
	_run(calm, 3.0 * HOUR, 60.0)
	assert_true(_near(_status(calm).value_of(bob.player_id, StatusKind.STRESS), 0.0))

	# Fear at danger raises stress too.
	assert_true(_status(calm).set_stored_value(bob.player_id, StatusKind.FEAR, 100.0).ok)
	calm.step_systems(1.0)
	assert_true(_status(calm).value_of(bob.player_id, StatusKind.STRESS) > 0.0, "frightened -> stress")


func test_boredom_rises_while_idle_and_falls_while_active() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var status: StatusService = _status(world)
	_run(world, 2.0 * HOUR, 60.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.BOREDOM), 2.0 * _settings.boredom_rise_per_world_hour, 0.01), "two idle hours")
	# Tick size does not matter.
	var other: ServerWorld = _world()
	var bob: PlayerState = other.join("bob")
	_run(other, 2.0 * HOUR, 1800.0)
	assert_true(_near(_status(other).value_of(bob.player_id, StatusKind.BOREDOM), status.value_of(alice.player_id, StatusKind.BOREDOM), 0.01))

	# Acting keeps it from rising: an activity counts for the memory time.
	assert_true(status.set_stored_value(alice.player_id, StatusKind.BOREDOM, 50.0).ok)
	status.record_activity(alice.player_id)
	_run(world, _settings.boredom_activity_memory_sec - 1.0, 1.0)
	assert_true(status.value_of(alice.player_id, StatusKind.BOREDOM) < 50.0, "falls while active")
	var after_activity: float = status.value_of(alice.player_id, StatusKind.BOREDOM)
	_run(world, 60.0, 1.0)
	assert_true(status.value_of(alice.player_id, StatusKind.BOREDOM) > after_activity - 0.01, "idle again after the memory time")

	# A resting character is not bored.
	var before_rest: float = status.value_of(alice.player_id, StatusKind.BOREDOM)
	assert_true(_survival(world).start_rest(alice.player_id).ok)
	_run(world, HOUR, 60.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.BOREDOM), before_rest), "unchanged asleep")


func test_depression_rises_while_bored_in_pain_or_starving() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var status: StatusService = _status(world)
	_run(world, HOUR, 60.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.DEPRESSION), 0.0), "nothing wrong, no depression")
	for index: int in range(4):
		_bruise(world, alice.player_id, 20.0)
	_run(world, 2.0 * HOUR, 60.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.DEPRESSION), 2.0 * _settings.depression_rise_per_world_hour, 0.01), "two hours in pain")

	var bored: ServerWorld = _world()
	var bob: PlayerState = bored.join("bob")
	assert_true(_status(bored).set_stored_value(bob.player_id, StatusKind.BOREDOM, 90.0).ok)
	_run(bored, HOUR, 60.0)
	assert_true(_near(_status(bored).value_of(bob.player_id, StatusKind.DEPRESSION), _settings.depression_rise_per_world_hour, 0.01), "an hour of danger-level boredom")

	var hungry: ServerWorld = _world()
	var carol: PlayerState = hungry.join("carol")
	_survival(hungry).get_vitals(carol.player_id).hunger = _survival_settings.need_danger_threshold + 1.0
	_run(hungry, HOUR, 60.0)
	assert_eq(_status(hungry).level_of(carol.player_id, StatusKind.HUNGER), StatusKind.Level.DANGER)
	assert_true(_near(_status(hungry).value_of(carol.player_id, StatusKind.DEPRESSION), _settings.depression_rise_per_world_hour, 0.01), "an hour of hunger")
	# Fed again, it falls slowly.
	_survival(hungry).get_vitals(carol.player_id).hunger = 0.0
	hungry.step_systems(1.0)
	hungry.step_systems(HOUR)
	assert_true(_status(hungry).value_of(carol.player_id, StatusKind.DEPRESSION) < _settings.depression_rise_per_world_hour, "falling")


# ------------------------------------------------------------ nausea, drunkenness

func test_food_that_makes_sick_brings_nausea_and_it_passes() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var status: StatusService = _status(world)
	var good: ActionResult = ItemConsumption.try_consume(world, alice.player_id, _give(world, alice, GOOD_FOOD))
	assert_true(good.ok, good.reason)
	assert_false(bool(good.event["sick"]))
	assert_true(_near(status.value_of(alice.player_id, StatusKind.NAUSEA), 0.0), "good food, no nausea")
	var bad: ActionResult = ItemConsumption.try_consume(world, alice.player_id, _give(world, alice, BAD_FOOD))
	assert_true(bad.ok, bad.reason)
	assert_true(bool(bad.event["sick"]), "the test food always makes sick")
	assert_true(_near(status.value_of(alice.player_id, StatusKind.NAUSEA), _settings.nausea_per_food_sickness))
	assert_eq(status.level_of(alice.player_id, StatusKind.NAUSEA), StatusKind.Level.DANGER, "known at once, not a tick later")
	# A second bad meal adds up to the top of the scale.
	assert_true(ItemConsumption.try_consume(world, alice.player_id, _give(world, alice, BAD_FOOD)).ok)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.NAUSEA), StatusRules.VALUE_MAX))
	assert_eq(status.level_of(alice.player_id, StatusKind.NAUSEA), StatusKind.Level.CRITICAL)
	_run(world, 2.0 * HOUR, 60.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.NAUSEA), StatusRules.VALUE_MAX - 2.0 * _settings.nausea_fall_per_world_hour, 0.01), "falls with time")
	_run(world, 10.0 * HOUR, 600.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.NAUSEA), 0.0))
	assert_eq(status.level_of(alice.player_id, StatusKind.NAUSEA), StatusKind.Level.OK)


func test_a_drink_makes_drunk_lifts_the_mood_and_wears_off() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var status: StatusService = _status(world)
	assert_true(status.set_stored_value(alice.player_id, StatusKind.DEPRESSION, 40.0).ok)
	assert_true(status.set_stored_value(alice.player_id, StatusKind.BOREDOM, 10.0).ok)
	assert_true(ItemConsumption.try_consume(world, alice.player_id, _give(world, alice, LIQUOR)).ok)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.DRUNKENNESS), _settings.drunkenness_per_drink))
	assert_true(_near(status.value_of(alice.player_id, StatusKind.DEPRESSION), 40.0 - LIQUOR_MOOD), "mood change lowers depression")
	assert_true(_near(status.value_of(alice.player_id, StatusKind.BOREDOM), 0.0), "and boredom, not below 0")
	assert_eq(status.level_of(alice.player_id, StatusKind.DRUNKENNESS), StatusKind.Level.CAUTION)
	assert_true(_near(status.player_movement_multiplier(alice.player_id), 1.0), "tipsy: no penalty yet")
	assert_true(ItemConsumption.try_consume(world, alice.player_id, _give(world, alice, LIQUOR)).ok)
	assert_eq(status.level_of(alice.player_id, StatusKind.DRUNKENNESS), StatusKind.Level.DANGER)
	assert_true(_near(status.player_movement_multiplier(alice.player_id), _settings.drunkenness_danger_movement_multiplier))
	assert_true(ItemConsumption.try_consume(world, alice.player_id, _give(world, alice, LIQUOR)).ok)
	assert_eq(status.level_of(alice.player_id, StatusKind.DRUNKENNESS), StatusKind.Level.CRITICAL)
	assert_true(_near(status.player_movement_multiplier(alice.player_id), _settings.drunkenness_critical_movement_multiplier))
	assert_true(world.player_movement_multiplier(alice.player_id) <= _settings.drunkenness_critical_movement_multiplier + EPSILON, "the world applies it")
	_run(world, HOUR, 60.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.DRUNKENNESS), StatusRules.VALUE_MAX - _settings.drunkenness_fall_per_world_hour, 0.01))
	# The shipped alcohol is such a drink.
	var alcohol: ItemDefinition = ItemCatalog.load_directory().get_definition("alcohol")
	assert_not_null(alcohol)
	if alcohol != null:
		assert_true(alcohol.consume_causes_hand_tremor and alcohol.is_consumable())
	# A negative mood change adds depression.
	status.record_consumed(alice.player_id, false, -10.0, false)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.DEPRESSION), 10.0), "three drinks took 40 to 0, then +10: %f" % status.value_of(alice.player_id, StatusKind.DEPRESSION))


# ------------------------------------------------------------ penalties, levels of the vitals

func test_pain_slows_a_little_and_the_vitals_show_as_levels() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var status: StatusService = _status(world)
	world.step_systems(TICK)
	assert_eq(status.levels_of(alice.player_id).size(), 0, "a fresh character is fine")
	assert_true(_near(status.player_movement_multiplier(alice.player_id), 1.0))
	_bruise(world, alice.player_id, 10.0)
	world.step_systems(TICK)
	assert_eq(status.level_of(alice.player_id, StatusKind.INJURY), StatusKind.Level.OK, "severity 0.2 of 3.0 is below caution")
	assert_true(_near(status.player_movement_multiplier(alice.player_id), 1.0), "a light wound has no status penalty")
	for index: int in range(4):
		_bruise(world, alice.player_id, 20.0)
	world.step_systems(TICK)
	assert_eq(status.level_of(alice.player_id, StatusKind.PAIN), StatusKind.Level.DANGER, "pain 54")
	assert_eq(status.level_of(alice.player_id, StatusKind.INJURY), StatusKind.Level.DANGER, "severity 1.8 of 3.0")
	assert_eq(status.level_of(alice.player_id, StatusKind.BLEEDING), StatusKind.Level.OK, "bruises do not bleed")
	assert_true(_near(status.player_movement_multiplier(alice.player_id), _settings.pain_danger_movement_multiplier))
	_survival(world).get_vitals(alice.player_id).injuries.append(_wound(1.0, true))
	world.step_systems(TICK)
	assert_eq(status.level_of(alice.player_id, StatusKind.PAIN), StatusKind.Level.CRITICAL, "pain 99")
	assert_eq(status.level_of(alice.player_id, StatusKind.BLEEDING), StatusKind.Level.CAUTION, "one bleeding wound")
	assert_true(_near(status.player_movement_multiplier(alice.player_id), _settings.pain_critical_movement_multiplier))

	# Needs, stamina and infection.
	var vitals: PlayerVitals = _survival(world).get_vitals(alice.player_id)
	vitals.hunger = _survival_settings.need_caution_threshold
	vitals.thirst = _survival_settings.need_danger_threshold
	vitals.fatigue = _survival_settings.need_max
	vitals.stamina = _survival_settings.max_stamina * 0.2
	vitals.infection.stage = InfectionState.Stage.EARLY
	status.set_stored_value(alice.player_id, StatusKind.FEAR, 0.0)
	var levels: Dictionary = status.levels_of(alice.player_id)
	assert_eq(levels.get(StatusKind.HUNGER), int(StatusKind.Level.CAUTION))
	assert_eq(levels.get(StatusKind.THIRST), int(StatusKind.Level.DANGER))
	assert_eq(levels.get(StatusKind.FATIGUE), int(StatusKind.Level.CRITICAL))
	assert_eq(levels.get(StatusKind.STAMINA), int(StatusKind.Level.DANGER))
	assert_eq(levels.get(StatusKind.INFECTION), int(StatusKind.Level.CAUTION))
	# Nothing causes these yet.
	for status_id: String in StatusKind.NO_CAUSE_IDS:
		assert_false(levels.has(status_id), status_id + " has no cause")
	# Levels only: every entry is an integer 1..3.
	for status_id: Variant in levels:
		assert_true(StatusKind.is_valid(str(status_id)))
		assert_eq(typeof(levels[status_id]), TYPE_INT)
		assert_true(int(levels[status_id]) >= 1 and int(levels[status_id]) <= 3)


func test_set_stored_value_refuses_what_it_cannot_store() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var status: StatusService = _status(world)
	assert_eq(status.set_stored_value(alice.player_id, "mood", 5.0).reason, StatusService.REASON_UNKNOWN_STATUS)
	assert_eq(status.set_stored_value(alice.player_id, StatusKind.HUNGER, 5.0).reason, StatusService.REASON_NOT_STORED)
	assert_eq(status.set_stored_value(alice.player_id, StatusKind.FEAR, -1.0).reason, StatusService.REASON_BAD_VALUE)
	assert_eq(status.set_stored_value(alice.player_id, StatusKind.FEAR, NAN).reason, StatusService.REASON_BAD_VALUE)
	assert_eq(status.set_stored_value("player_999999", StatusKind.FEAR, 5.0).reason, StatusService.REASON_UNKNOWN_PLAYER)
	assert_true(status.set_stored_value(alice.player_id, StatusKind.WETNESS, 500.0).ok)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.WETNESS), StatusRules.VALUE_MAX), "clamped to the scale")


# ------------------------------------------------------------ characters, offline, saving

func test_a_dead_character_shows_nothing_and_a_new_one_starts_blank() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var status: StatusService = _status(world)
	assert_true(status.set_stored_value(alice.player_id, StatusKind.STRESS, 80.0).ok)
	assert_true(status.set_stored_value(alice.player_id, StatusKind.NAUSEA, 60.0).ok)
	world.step_systems(TICK)
	assert_eq(status.level_of(alice.player_id, StatusKind.STRESS), StatusKind.Level.CRITICAL)
	status.drain_changed_players()
	assert_true(_survival(world).apply_damage(alice.player_id, DamageInput.create("test", BodyPart.Part.TORSO, Wound.Type.BRUISE, 100000.0)).ok)
	world.step_systems(TICK)
	assert_eq(status.levels_of(alice.player_id).size(), 0, "a dead character shows no indicator")
	assert_true(status.drain_changed_players().has(alice.player_id), "the owner is told")
	var nausea_dead: float = status.value_of(alice.player_id, StatusKind.NAUSEA)
	_run(world, HOUR, 60.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.NAUSEA), nausea_dead), "the dead do not advance")
	assert_true(_near(status.player_movement_multiplier(alice.player_id), 1.0))

	assert_true(world.start_new_character(alice.player_id).ok)
	for status_id: String in StatusKind.STORED_IDS:
		assert_true(_near(status.value_of(alice.player_id, status_id), 0.0), status_id + " starts at 0")
	assert_true(status.drain_changed_players().has(alice.player_id))
	assert_true(world.to_documents()["players"][alice.player_id]["systems"].has(StatusService.SYSTEM_ID) == false, "nothing to save for a blank character")


func test_an_offline_player_does_not_advance() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var bob: PlayerState = world.join("bob")
	var status: StatusService = _status(world)
	assert_true(status.set_stored_value(alice.player_id, StatusKind.NAUSEA, 60.0).ok)
	world.leave(alice.player_id)
	_run(world, HOUR, 60.0)
	assert_true(_near(status.value_of(alice.player_id, StatusKind.NAUSEA), 60.0), "frozen while offline")
	assert_true(status.value_of(bob.player_id, StatusKind.BOREDOM) > 0.0, "bob, online, advanced")
	assert_false(status.drain_changed_players().has(alice.player_id))
	assert_not_null(world.join("alice"))
	assert_eq(status.level_of(alice.player_id, StatusKind.NAUSEA), StatusKind.Level.DANGER, "levels are back when it returns")
	_run(world, HOUR, 60.0)
	assert_true(status.value_of(alice.player_id, StatusKind.NAUSEA) < 60.0, "and it advances again")


func test_status_survives_save_and_load() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var bob: PlayerState = world.join("bob")
	var status: StatusService = _status(world)
	assert_true(status.set_stored_value(alice.player_id, StatusKind.FEAR, 37.5).ok)
	assert_true(status.set_stored_value(alice.player_id, StatusKind.STRESS, 51.0).ok)
	assert_true(status.set_stored_value(alice.player_id, StatusKind.DRUNKENNESS, 80.0).ok)
	var documents: Dictionary = world.to_documents()
	assert_true(SaveService.is_json_safe(documents["players"]))
	var alice_doc: Dictionary = documents["players"][alice.player_id]
	var fragment: Dictionary = (alice_doc["systems"] as Dictionary)[StatusService.SYSTEM_ID]
	assert_eq(fragment["schema_version"], PlayerStatus.SCHEMA_VERSION)
	assert_eq((fragment[PlayerStatus.KEY_VALUES] as Dictionary).size(), 3, "values at 0 are not written")
	assert_false((documents["players"][bob.player_id]["systems"] as Dictionary).has(StatusService.SYSTEM_ID), "nothing to save for a blank status")

	var restored: ServerWorld = ServerComposition.create_world(WORLD, _config())
	var errors: PackedStringArray = restored.restore_documents(_json(documents["world_state"]), _json(documents["players"]), _json(documents["cells"]))
	assert_eq(errors.size(), 0, "; ".join(errors))
	var status2: StatusService = _status(restored)
	assert_true(_near(status2.value_of(alice.player_id, StatusKind.FEAR), 37.5))
	assert_true(_near(status2.value_of(alice.player_id, StatusKind.STRESS), 51.0))
	assert_true(_near(status2.value_of(alice.player_id, StatusKind.DRUNKENNESS), 80.0))
	assert_true(_near(status2.value_of(bob.player_id, StatusKind.FEAR), 0.0))
	assert_not_null(restored.join("alice"))
	assert_eq(status2.level_of(alice.player_id, StatusKind.STRESS), StatusKind.Level.DANGER)
	assert_eq(status2.level_of(alice.player_id, StatusKind.DRUNKENNESS), StatusKind.Level.CRITICAL)


func test_a_broken_status_fragment_is_refused_and_a_removed_status_is_dropped() -> void:
	var ok: Array = PlayerStatus.from_dict({"schema_version": 1, "values": {"fear": 12.5, "gone_status": 9, "stress": 999.0, "hunger": 3}})
	assert_eq((ok[1] as PackedStringArray).size(), 0)
	var status: PlayerStatus = ok[0]
	assert_true(_near(status.value_of(StatusKind.FEAR), 12.5))
	assert_true(_near(status.value_of(StatusKind.STRESS), StatusRules.VALUE_MAX), "lowered to the scale")
	assert_eq(status.values.size(), 2, "an unknown status and a derived one are dropped")
	for broken: Dictionary in [
		{}, {"schema_version": 2, "values": {}}, {"schema_version": 1}, {"schema_version": 1, "values": []},
		{"schema_version": 1, "values": {"fear": -1.0}}, {"schema_version": 1, "values": {"fear": "high"}},
	]:
		assert_null(PlayerStatus.from_dict(broken)[0], "refused: %s" % str(broken))
	var world: ServerWorld = _world()
	var errors: PackedStringArray = _status(world).restore_player_fragment("player_000001", {"schema_version": 1, "values": {"fear": -3}})
	assert_eq(errors.size(), 1)
	assert_contains(errors[0], "player_000001")


# ------------------------------------------------------------ client mirror and HUD data

func test_the_client_mirror_accepts_levels_only() -> void:
	var mirror: ClientStatusState = ClientStatusState.new()
	var changes: Array[int] = [0]
	mirror.changed.connect(func() -> void: changes[0] += 1)
	assert_true(mirror.apply_snapshot({"schema_version": 1, "levels": {"fear": 2, "bleeding": 1}}))
	assert_eq(mirror.level_of(StatusKind.FEAR), StatusKind.Level.DANGER)
	assert_eq(mirror.level_of(StatusKind.BLEEDING), StatusKind.Level.CAUTION)
	assert_eq(mirror.level_of(StatusKind.HUNGER), StatusKind.Level.OK, "no entry = fine")
	assert_eq(changes[0], 1)
	assert_true(mirror.apply_snapshot({"schema_version": 1, "levels": {"fear": 2, "bleeding": 1}}))
	assert_eq(changes[0], 1, "the same levels again change nothing")
	var rejected: Array[Dictionary] = [
		{}, {"schema_version": 1}, {"schema_version": 2, "levels": {}}, {"schema_version": 1, "levels": []},
		{"schema_version": 1, "levels": {"fear": 2}, "values": {"fear": 61.5}},
		{"schema_version": 1, "levels": {"mood": 1}}, {"schema_version": 1, "levels": {"fear": 0}},
		{"schema_version": 1, "levels": {"fear": 4}}, {"schema_version": 1, "levels": {"fear": 61.5}},
		{"schema_version": 1, "levels": {"fear": "danger"}}, {"schema_version": 1, "levels": {7: 1}},
	]
	for snapshot: Dictionary in rejected:
		assert_false(mirror.apply_snapshot(snapshot), "refused: %s" % str(snapshot))
	assert_eq(mirror.rejected_count, rejected.size())
	assert_eq(mirror.levels, {"fear": 2, "bleeding": 1}, "a refused message changes nothing")
	assert_true(mirror.apply_snapshot({"schema_version": 1, "levels": {}}))
	assert_eq(mirror.levels.size(), 0)
	assert_eq(changes[0], 2)


func test_the_hud_gets_one_icon_per_indicator_that_is_not_fine() -> void:
	assert_eq(StatusPresentationFormatter.build_icons({}).size(), 0, "everything fine: no icon")
	var icons: Array[Dictionary] = StatusPresentationFormatter.build_icons({"nausea": 3, "hunger": 1, "fear": 2, "unknown": 2, "thirst": 0, "pain": 9})
	assert_eq(icons.size(), 3, "unknown ids, OK and invalid levels are skipped")
	assert_eq(icons[0][StatusPresentationFormatter.KEY_STATUS_ID], "hunger", "display order of StatusKind.IDS")
	assert_eq(icons[1][StatusPresentationFormatter.KEY_STATUS_ID], "fear")
	assert_eq(icons[2][StatusPresentationFormatter.KEY_STATUS_ID], "nausea")
	assert_eq(icons[0][StatusPresentationFormatter.KEY_NAME], "허기")
	assert_eq(icons[0][StatusPresentationFormatter.KEY_LEVEL_NAME], "주의")
	assert_eq(icons[1][StatusPresentationFormatter.KEY_LEVEL_NAME], "위험")
	assert_eq(icons[2][StatusPresentationFormatter.KEY_LEVEL_NAME], "심각")
	assert_ne(icons[0][StatusPresentationFormatter.KEY_COLOR], icons[1][StatusPresentationFormatter.KEY_COLOR], "a colour per level")
	assert_ne(icons[1][StatusPresentationFormatter.KEY_COLOR], icons[2][StatusPresentationFormatter.KEY_COLOR])
	assert_eq(StatusPresentationFormatter.summary({"fear": 2, "bleeding": 1}), "공포 위험, 출혈 주의")
	assert_eq(StatusPresentationFormatter.summary({}), "")
	assert_eq(StatusPresentationFormatter.status_name(StatusKind.ENCUMBRANCE), "무거운 짐")
	assert_eq(StatusPresentationFormatter.status_name(StatusKind.DRUNKENNESS), "취함")
