extends TestCase
## P2-A2: ZombieService — sensing (sight vs sound), chase/attack/search,
## damage, persistence, determinism, limits, invalid input and a soak run.

const WORLD: String = "zombie_test_world"
const TICK: float = 0.05
## Yaw facing +Z (yaw 0 faces -Z).
const YAW_PLUS_Z: float = PI
const NEVER: float = 1.0e9
const POSITION_TOLERANCE: float = 0.000001

var _settings: ZombieSettings = null
var _survival_settings: SurvivalSettings = null
var _noise_settings: NoiseSettings = null
var _clock_settings: WorldClockSettings = null
var _root: String = ""
## P3-1: zombies are simulated only in active world cells. A test that puts
## a zombie more than 100 m from every player to isolate a zombie rule
## turns this on: the whole map is active, as it was before cells existed.
var _whole_map_active: bool = false


func before_each() -> void:
	GameLogger.set_capture(true)
	_settings = ZombieSettings.new()
	_settings.dev_spawn_count = 0
	# Idle zombies stand still unless a test wants wandering.
	_settings.wander_pause_min_sec = NEVER
	_settings.wander_pause_max_sec = NEVER
	_survival_settings = SurvivalSettings.new()
	# Isolate zombie behaviour from B3 time rules: no natural healing and no
	# respawn inside a test run (both are covered by survival_recovery_test).
	_survival_settings.health_recovery_per_world_sec = 0.0
	_survival_settings.respawn_delay_sec = NEVER
	_noise_settings = NoiseSettings.new()
	_clock_settings = WorldClockSettings.new()
	_root = "user://test_saves/zombie_%d" % Time.get_ticks_usec()
	_whole_map_active = false


func after_each() -> void:
	SaveService.remove_tree(_root)
	GameLogger.set_capture(false)


func _config() -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.clock = _clock_settings
	config.survival = _survival_settings
	config.noise = _noise_settings
	config.zombie = _settings
	if _whole_map_active:
		config.world_cells = WorldCellSettings.new()
		config.world_cells.active_radius_cells = config.world_cells.preload_radius_cells + 60
		config.world_cells.preload_radius_cells = config.world_cells.active_radius_cells + 1
	return config


func _world() -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	world.seed_new_world(DevWorldSeed.new())
	return world


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _noise(world: ServerWorld) -> NoiseService:
	return world.get_system(NoiseService.SYSTEM_ID) as NoiseService


func _spawn(world: ServerWorld, position: Vector3, yaw: float = 0.0) -> String:
	var result: ActionResult = _zombies(world).spawn_zombie(world, position, yaw)
	return str(result.event.get("zombie_id", ""))


## Steps the world for `seconds` of real time, collecting zombie events.
func _run(world: ServerWorld, seconds: float, events: Array[Dictionary] = []) -> void:
	var service: ZombieService = _zombies(world)
	for tick: int in range(roundi(seconds / TICK)):
		world.step_systems(TICK)
		events.append_array(service.drain_events())


## Steps until an event of `event_type` appears (true) or `max_seconds` pass.
func _run_until_event(world: ServerWorld, event_type: String, max_seconds: float, events: Array[Dictionary]) -> bool:
	var service: ZombieService = _zombies(world)
	for tick: int in range(roundi(max_seconds / TICK)):
		world.step_systems(TICK)
		var fresh: Array[Dictionary] = service.drain_events()
		events.append_array(fresh)
		for event: Dictionary in fresh:
			if event["event_type"] == event_type:
				return true
	return false


## Index of the first matching event at or after `from`, or -1.
func _find(events: Array[Dictionary], from: int, zombie_id: String, event_type: String, key: String = "", value: Variant = null) -> int:
	for index: int in range(maxi(from, 0), events.size()):
		var event: Dictionary = events[index]
		if event["zombie_id"] != zombie_id or event["event_type"] != event_type:
			continue
		if key.is_empty() or event.get(key, null) == value:
			return index
	return -1


func _count(events: Array[Dictionary], zombie_id: String, event_type: String) -> int:
	var count: int = 0
	for event: Dictionary in events:
		if event["zombie_id"] == zombie_id and event["event_type"] == event_type:
			count += 1
	return count


func _state(world: ServerWorld, zombie_id: String) -> String:
	return ZombieState.state_name(_zombies(world).get_zombie(zombie_id).state)


## Deep comparison that tolerates JSON float round-trip noise.
func _approx_equal(a: Variant, b: Variant) -> bool:
	if (typeof(a) == TYPE_FLOAT or typeof(a) == TYPE_INT) and (typeof(b) == TYPE_FLOAT or typeof(b) == TYPE_INT):
		return absf(float(a) - float(b)) <= POSITION_TOLERANCE
	if typeof(a) != typeof(b):
		return false
	if typeof(a) == TYPE_ARRAY:
		if (a as Array).size() != (b as Array).size():
			return false
		for index: int in range((a as Array).size()):
			if not _approx_equal(a[index], b[index]):
				return false
		return true
	if typeof(a) == TYPE_DICTIONARY:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for key: Variant in (a as Dictionary):
			if not (b as Dictionary).has(key) or not _approx_equal(a[key], b[key]):
				return false
		return true
	return a == b


# ------------------------------------------------------------ setup / seed

func test_default_settings_and_composition() -> void:
	var loaded: ZombieSettings = ZombieSettings.load_or_default()
	assert_eq(loaded.validate().size(), 0, "; ".join(loaded.validate()))
	assert_true(ResourceLoader.exists(ZombieSettings.DEFAULT_PATH))
	assert_true(loaded.dev_spawn_count >= 10 and loaded.dev_spawn_count <= 20, "docs/13 initial test scale")
	assert_eq(loaded.pursuit_break_distance_m, 30.0, "the confirmed pursuit distance is data")
	var broken: ZombieSettings = ZombieSettings.new()
	broken.attack_body_parts = PackedStringArray(["tail"])
	broken.chase_stop_distance_m = broken.attack_range_m + 1.0
	broken.pursuit_break_distance_m = -1.0
	broken.dev_spawn_count = broken.max_active_zombies + 1
	broken.ai_period_sec = 0.0
	assert_true(broken.validate().size() >= 5, "; ".join(broken.validate()))
	var world: ServerWorld = ServerComposition.create_world(WORLD, CompositionConfig.from_defaults())
	# Later bundles register more systems (combat, ...); only the order of
	# the systems the zombies depend on is asserted here.
	var ids: PackedStringArray = world.system_ids()
	assert_true(ids.find(SurvivalService.SYSTEM_ID) >= 0 and ids.find(SurvivalService.SYSTEM_ID) < ids.find(NoiseService.SYSTEM_ID), "noise steps after survival")
	assert_true(ids.find(NoiseService.SYSTEM_ID) < ids.find(ZombieService.SYSTEM_ID), "zombies step after survival and noise")


func test_dev_seed_is_deterministic_and_uses_stable_entity_ids() -> void:
	_settings.dev_spawn_count = 12
	var first: ServerWorld = _world()
	var second: ServerWorld = _world()
	var service: ZombieService = _zombies(first)
	assert_eq(service.zombie_count(), 12)
	assert_eq(JSON.stringify(service.to_world_document()), JSON.stringify(_zombies(second).to_world_document()), "same seed -> same placement")
	assert_eq(Array(first.registry.ids_of_kind(ZombieService.ENTITY_KIND_ZOMBIE)), Array(service.zombie_ids()))
	var spawn: Vector3 = first.gameplay.player_spawn_position
	for zombie_id: String in service.zombie_ids():
		var zombie: ZombieState = service.get_zombie(zombie_id)
		assert_true(zombie_id.begins_with("zombie_"), zombie_id)
		assert_eq(first.registry.kind_of(zombie_id), ZombieService.ENTITY_KIND_ZOMBIE)
		var distance: float = ZombiePerception.flat_distance(zombie.position, spawn)
		assert_true(distance >= _settings.dev_spawn_min_radius_m - 0.001 and distance <= _settings.dev_spawn_max_radius_m + 0.001, "on the spawn ring")
		assert_true(distance - _settings.wander_radius_m > _settings.effective_sight_range_m(), "dev zombies start out of sight of the spawn point")
		assert_eq(zombie.health, _settings.max_health)
		assert_eq(zombie.state, ZombieState.State.IDLE)
	_settings.rng_seed = 777
	assert_ne(JSON.stringify(_zombies(_world()).to_world_document()), JSON.stringify(service.to_world_document()), "another seed -> another placement")


# ------------------------------------------------------------ scenarios

func test_scenario_noise_investigate_chase_attack_damage_and_infection() -> void:
	_settings.bite_chance = 1.0
	_survival_settings.infection_chance_bite = 1.0
	var world: ServerWorld = _world()
	var survival: SurvivalService = _survival(world)
	var alice: PlayerState = world.join("alice")
	# 30 m away, looking the other way: it can neither see nor reach her.
	var zombie_id: String = _spawn(world, Vector3(0, 0, 30), YAW_PLUS_Z)
	var events: Array[Dictionary] = []
	_run(world, 2.0, events)
	assert_eq(_state(world, zombie_id), "idle", "nothing sensed yet")
	assert_eq(_find(events, 0, zombie_id, ZombieService.EVENT_DETECTED), -1)

	assert_true(_noise(world).emit(alice.player_id, alice.position, 60.0, _noise_settings.default_profile).ok)
	assert_true(_run_until_event(world, ZombieService.EVENT_ATTACKED, 40.0, events), "the zombie reached and attacked the player")

	var heard: int = _find(events, 0, zombie_id, ZombieService.EVENT_DETECTED, "sense", ZombieService.SENSE_SOUND)
	var investigating: int = _find(events, heard, zombie_id, ZombieService.EVENT_STATE_CHANGED, "to", "investigate")
	var saw: int = _find(events, investigating, zombie_id, ZombieService.EVENT_DETECTED, "sense", ZombieService.SENSE_SIGHT)
	var chasing: int = _find(events, saw, zombie_id, ZombieService.EVENT_STATE_CHANGED, "to", "chase")
	var in_range: int = _find(events, chasing, zombie_id, ZombieService.EVENT_STATE_CHANGED, "to", "attack")
	var attacked: int = _find(events, in_range, zombie_id, ZombieService.EVENT_ATTACKED)
	assert_true(heard >= 0, "heard the noise")
	assert_eq(_find(events, 0, zombie_id, ZombieService.EVENT_DETECTED), heard, "sound was the first detection")
	assert_true(investigating > heard, "noise -> investigate")
	assert_eq(events[investigating]["cause"], ZombieService.CAUSE_NOISE)
	assert_true(saw > investigating, "then saw the player on the way")
	assert_eq(events[saw]["target_id"], alice.player_id)
	assert_true(chasing > saw and in_range > chasing and attacked > in_range, "investigate -> chase -> attack -> hit")

	var hit: Dictionary = events[attacked]
	assert_eq(hit["target_id"], alice.player_id)
	assert_eq(hit["wound_type"], "bite")
	assert_eq(hit["damage"], _settings.bite_damage)
	assert_eq(hit["infection"], SurvivalService.EVENT_PLAYER_INFECTED)
	assert_true(_settings.attack_body_parts.has(str(hit["body_part"])))
	assert_true(SaveService.is_json_safe(events), "events are JSON-safe")
	var vitals: PlayerVitals = survival.get_vitals(alice.player_id)
	assert_eq(vitals.health, _survival_settings.max_health - _settings.bite_damage, "damage went through survival")
	assert_eq(hit["target_health_after"], vitals.health)
	assert_eq(vitals.injuries.size(), 1)
	assert_eq(vitals.injuries[0].source_id, zombie_id)
	assert_eq(vitals.injuries[0].wound_type, Wound.Type.BITE)
	assert_eq(vitals.infection.stage, InfectionState.Stage.LATENT, "bite exposure infected the player")
	assert_eq(vitals.infection.source_id, zombie_id)
	var zombie: ZombieState = _zombies(world).get_zombie(zombie_id)
	assert_true(ZombiePerception.flat_distance(zombie.position, alice.position) <= _settings.attack_range_m)
	assert_eq(zombie.state, ZombieState.State.ATTACK)


func test_scratch_attacks_use_scratch_exposure_and_respect_cooldown() -> void:
	_settings.bite_chance = 0.0
	_survival_settings.infection_chance_scratch = 0.0
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var zombie_id: String = _spawn(world, Vector3(0, 0, 1.2), 0.0)
	var events: Array[Dictionary] = []
	_run(world, 6.0, events)
	var hits: int = _count(events, zombie_id, ZombieService.EVENT_ATTACKED)
	var first: Dictionary = events[_find(events, 0, zombie_id, ZombieService.EVENT_ATTACKED)]
	assert_eq(first["wound_type"], "scratch")
	assert_eq(first["damage"], _settings.scratch_damage)
	assert_eq(first["infection"], SurvivalService.EVENT_INFECTION_RESISTED)
	# Event world_time is calendar time; the wind-up is real seconds.
	assert_true(first["world_time"] >= _settings.attack_windup_sec * world.clock.time_scale - POSITION_TOLERANCE, "wind-up before the first hit")
	# 6 s: wind-up 0.5 s, then one hit per 1.5 s cooldown (AI period 0.5 s).
	assert_true(hits >= 3 and hits <= 4, "cooldown limits the hit rate (got %d)" % hits)
	assert_eq(_survival(world).get_vitals(alice.player_id).health, _survival_settings.max_health - hits * _settings.scratch_damage)
	assert_false(_survival(world).get_vitals(alice.player_id).infection.is_infected())


## Regression (found by the Phase 2 acceptance scenario, P2-Z). Action time
## (the clock zombie deadlines use) is a sum of tick lengths, so "the time of the last hit + cooldown" can be a
## few ulps above the clock at the decision 1.5 s later. Compared without a
## tolerance, that decision counted as too early and the hit waited for the
## next one: several of the 1.5 s intervals of this run were 2.0 s. The
## wind-up goes through the same comparison.
func test_attack_cooldown_is_not_stretched_by_float_accumulation() -> void:
	const SERVER_TICK: float = 1.0 / 60.0
	const RUN_SEC: float = 20.0
	const INTERVAL_TOLERANCE_SEC: float = 0.000001
	_settings.bite_chance = 0.0
	_settings.scratch_damage = 1.0
	_survival_settings.infection_chance_scratch = 0.0
	# The cooldown is a whole number of AI periods, so no rounding is expected.
	assert_eq(_settings.attack_cooldown_sec, 3.0 * _settings.ai_period_sec, "default tuning: cooldown = 3 AI periods")
	var world: ServerWorld = _world()
	world.join("alice")
	var zombie_id: String = _spawn(world, Vector3(0, 0, 1.2), 0.0)
	var service: ZombieService = _zombies(world)
	var in_range_at: float = -1.0
	var hit_times: PackedFloat64Array = []
	for tick: int in range(roundi(RUN_SEC / SERVER_TICK)):
		world.step_systems(SERVER_TICK)
		for event: Dictionary in service.drain_events():
			if event["zombie_id"] != zombie_id:
				continue
			if event["event_type"] == ZombieService.EVENT_STATE_CHANGED and event["to"] == "attack":
				in_range_at = world.clock.action_time_sec
			elif event["event_type"] == ZombieService.EVENT_ATTACKED:
				hit_times.append(world.clock.action_time_sec)
	assert_true(in_range_at >= 0.0 and hit_times.size() >= 10, "the zombie kept attacking (%d hits)" % hit_times.size())
	if in_range_at < 0.0 or hit_times.is_empty():
		return
	assert_true(absf(hit_times[0] - in_range_at - _settings.attack_windup_sec) <= INTERVAL_TOLERANCE_SEC, "first hit %.6f s after getting in range" % (hit_times[0] - in_range_at))
	var stretched: PackedStringArray = []
	for index: int in range(1, hit_times.size()):
		var interval: float = hit_times[index] - hit_times[index - 1]
		if absf(interval - _settings.attack_cooldown_sec) > INTERVAL_TOLERANCE_SEC:
			stretched.append("#%d %.6f" % [index, interval])
	assert_eq(stretched, PackedStringArray(), "every interval equals the %.1f s cooldown" % _settings.attack_cooldown_sec)


func test_sight_needs_range_view_cone_and_light() -> void:
	var world: ServerWorld = _world()
	world.join("alice")  # at the origin
	var in_front: String = _spawn(world, Vector3(0, 0, 10), 0.0)
	var behind: String = _spawn(world, Vector3(0, 0, -10), 0.0)
	var beside: String = _spawn(world, Vector3(10, 0, 0), 0.0)
	var too_far: String = _spawn(world, Vector3(0, 0, _settings.sight_range_m + 5.0), 0.0)
	var events: Array[Dictionary] = []
	_run(world, 2.0, events)
	assert_eq(_state(world, in_front), "chase", "in range and in the view cone")
	assert_eq(_state(world, behind), "idle", "player is behind the zombie")
	assert_eq(_state(world, beside), "idle", "player is outside the view cone")
	assert_eq(_state(world, too_far), "idle", "player is out of sight range")
	for zombie_id: String in [behind, beside, too_far]:
		assert_eq(_count(events, zombie_id, ZombieService.EVENT_DETECTED), 0)
		assert_eq(_zombies(world).get_zombie(zombie_id).target_player_id, "")

	# Darkness shortens sight (lighting factor from settings).
	_settings.light_sight_multiplier = 0.2
	var dark_world: ServerWorld = _world()
	dark_world.join("alice")
	var dark_zombie: String = _spawn(dark_world, Vector3(0, 0, 10), 0.0)
	_run(dark_world, 2.0)
	assert_eq(_state(dark_world, dark_zombie), "idle", "10 m is beyond 25 m x 0.2")


func test_sight_and_sound_are_distinguished_and_sight_wins() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var listener: String = _spawn(world, Vector3(0, 0, -10), 0.0)  # player behind it
	var watcher: String = _spawn(world, Vector3(0, 0, 10), 0.0)  # player in front
	assert_true(_noise(world).emit(alice.player_id, alice.position, 40.0, _noise_settings.default_profile).ok)
	var events: Array[Dictionary] = []
	_run(world, 0.6, events)
	# The listener only heard: it investigates the noise position.
	var listener_first: Dictionary = events[_find(events, 0, listener, ZombieService.EVENT_DETECTED)]
	assert_eq(listener_first["sense"], ZombieService.SENSE_SOUND)
	assert_eq(listener_first["position"], [0.0, 0.0, 0.0])
	var listener_change: Dictionary = events[_find(events, 0, listener, ZombieService.EVENT_STATE_CHANGED)]
	assert_eq(listener_change["to"], "investigate")
	assert_eq(listener_change["cause"], ZombieService.CAUSE_NOISE)
	# The watcher saw and heard in the same decision: sight wins.
	var watcher_first: Dictionary = events[_find(events, 0, watcher, ZombieService.EVENT_DETECTED)]
	assert_eq(watcher_first["sense"], ZombieService.SENSE_SIGHT)
	assert_eq(watcher_first["target_id"], alice.player_id)
	var watcher_change: Dictionary = events[_find(events, 0, watcher, ZombieService.EVENT_STATE_CHANGED)]
	assert_eq(watcher_change["to"], "chase")
	assert_eq(watcher_change["cause"], ZombieService.CAUSE_SIGHT)
	_run(world, 5.0, events)
	assert_eq(_find(events, 0, watcher, ZombieService.EVENT_DETECTED, "sense", ZombieService.SENSE_SOUND), -1, "the watcher never reacted to the sound")
	assert_eq(_find(events, 0, watcher, ZombieService.EVENT_STATE_CHANGED, "to", "investigate"), -1)


func test_quiet_or_distant_noise_is_not_heard() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var zombie_id: String = _spawn(world, Vector3(0, 0, -30), 0.0)
	assert_true(_noise(world).emit(alice.player_id, alice.position, 20.0, _noise_settings.default_profile).ok)
	var events: Array[Dictionary] = []
	_run(world, 2.0, events)
	assert_eq(_state(world, zombie_id), "idle", "20 loudness does not carry 30 m")
	assert_eq(_count(events, zombie_id, ZombieService.EVENT_DETECTED), 0)
	assert_eq(_count(events, zombie_id, ZombieService.EVENT_STATE_CHANGED), 0)


func test_pursuit_breaks_only_beyond_configured_distance_then_searches() -> void:
	_whole_map_active = true
	_settings.chase_speed_mps = 0.0
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var zombie_id: String = _spawn(world, Vector3(0, 0, 12), 0.0)
	var events: Array[Dictionary] = []
	_run(world, 1.0, events)
	assert_eq(_state(world, zombie_id), "chase")
	var zombie: ZombieState = _zombies(world).get_zombie(zombie_id)
	# Outside the 25 m sight range and view cone, but exactly on the pursuit
	# boundary: it is still the live chase target.
	alice.position = zombie.position + Vector3(_settings.pursuit_break_distance_m, 0.0, 0.0)
	_run(world, 1.0, events)
	assert_eq(_state(world, zombie_id), "chase", "the boundary is inclusive")
	assert_eq(zombie.target_player_id, alice.player_id)
	var last_tracked: Vector3 = zombie.focus_position
	# Leave enough margin that movement before the next AI decision cannot
	# bring the distance back under the strict greater-than boundary.
	alice.position = zombie.position + Vector3(_settings.pursuit_break_distance_m + 5.0, 0.0, 0.0)
	_run(world, 1.0, events)
	assert_eq(_state(world, zombie_id), "search", "beyond the pursuit distance -> search")
	assert_eq(zombie.target_player_id, "")
	assert_eq(zombie.focus_position, last_tracked, "searches the last tracked position")
	var search_start_distance: float = ZombiePerception.flat_distance(zombie.position, last_tracked)
	_run(world, _settings.search_duration_sec + 1.0, events)
	assert_eq(_state(world, zombie_id), "idle", "gave up after the search time")
	var chase: int = _find(events, 0, zombie_id, ZombieService.EVENT_STATE_CHANGED, "to", "chase")
	var search: int = _find(events, chase, zombie_id, ZombieService.EVENT_STATE_CHANGED, "to", "search")
	var idle: int = _find(events, search, zombie_id, ZombieService.EVENT_STATE_CHANGED, "to", "idle")
	assert_true(chase >= 0 and search > chase and idle > search)
	assert_eq(events[search]["cause"], ZombieService.CAUSE_TARGET_LOST)
	assert_eq(events[idle]["cause"], ZombieService.CAUSE_SEARCH_TIMEOUT)
	# Event world_time is calendar time; the search duration is real seconds
	# (the two clocks are separate sums of tick lengths, hence the tolerance).
	assert_true(events[idle]["world_time"] - events[search]["world_time"] >= _settings.search_duration_sec * world.clock.time_scale - POSITION_TOLERANCE)
	assert_true(ZombiePerception.flat_distance(zombie.position, last_tracked) < search_start_distance, "moved toward the last tracked position while searching")
	assert_eq(zombie.home_position, zombie.position, "stays where it ended up")
	_run(world, 5.0, events)
	assert_eq(_state(world, zombie_id), "idle")


func test_investigated_noise_without_target_ends_in_idle() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	alice.position = Vector3(-100, 0, -100)
	var zombie_id: String = _spawn(world, Vector3(0, 0, 0), 0.0)
	assert_true(_noise(world).emit("environment", Vector3(0, 0, 6), 30.0, _noise_settings.default_profile).ok)
	var events: Array[Dictionary] = []
	_run(world, 30.0, events)
	var investigate: int = _find(events, 0, zombie_id, ZombieService.EVENT_STATE_CHANGED, "to", "investigate")
	var search: int = _find(events, investigate, zombie_id, ZombieService.EVENT_STATE_CHANGED, "to", "search")
	var idle: int = _find(events, search, zombie_id, ZombieService.EVENT_STATE_CHANGED, "to", "idle")
	assert_true(investigate >= 0 and search > investigate and idle > search)
	assert_eq(events[search]["cause"], ZombieService.CAUSE_INVESTIGATED)
	assert_eq(_count(events, zombie_id, ZombieService.EVENT_DETECTED), 1, "one noise is investigated once")
	assert_eq(_state(world, zombie_id), "idle")


func test_idle_zombies_wander_near_home() -> void:
	_settings.wander_pause_min_sec = 0.5
	_settings.wander_pause_max_sec = 1.0
	var world: ServerWorld = _world()
	world.join("alice").position = Vector3(-200, 0, -200)
	var home: Vector3 = Vector3(50, 0, 50)
	var zombie_id: String = _spawn(world, home, 0.0)
	var farthest: float = 0.0
	var moved: bool = false
	for step: int in range(60):
		_run(world, 1.0)
		var zombie: ZombieState = _zombies(world).get_zombie(zombie_id)
		farthest = maxf(farthest, ZombiePerception.flat_distance(zombie.position, home))
		moved = moved or zombie.position != home
	assert_true(moved, "the zombie wandered")
	assert_true(farthest <= _settings.wander_radius_m + 0.001, "stays within the wander radius (%s)" % str(farthest))
	assert_eq(_state(world, zombie_id), "idle")


func test_dead_and_offline_players_are_not_targets() -> void:
	_settings.bite_chance = 1.0
	_settings.bite_damage = 60.0
	var world: ServerWorld = _world()
	var survival: SurvivalService = _survival(world)
	var alice: PlayerState = world.join("alice")
	var zombie_id: String = _spawn(world, Vector3(0, 0, 1.2), 0.0)
	var events: Array[Dictionary] = []
	_run(world, 5.0, events)
	assert_false(survival.is_alive(alice.player_id), "two bites of 60 kill the player")
	assert_eq(_count(events, zombie_id, ZombieService.EVENT_ATTACKED), 2)
	var last_hit: Dictionary = events[_find(events, 1 + _find(events, 0, zombie_id, ZombieService.EVENT_ATTACKED), zombie_id, ZombieService.EVENT_ATTACKED)]
	assert_true(last_hit["target_died"])
	events.clear()
	_run(world, _settings.search_duration_sec + 8.0, events)
	assert_eq(_count(events, zombie_id, ZombieService.EVENT_ATTACKED), 0, "no attacks on a dead player")
	assert_eq(_count(events, zombie_id, ZombieService.EVENT_DETECTED), 0, "a dead player is not detected again")
	assert_eq(_state(world, zombie_id), "idle", "attack -> search -> idle")
	assert_eq(survival.get_vitals(alice.player_id).injuries.size(), 2)

	# A player who was already dead before the zombie appeared.
	var fresh: String = _spawn(world, Vector3(0, 0, 5), 0.0)
	events.clear()
	_run(world, 3.0, events)
	assert_eq(_state(world, fresh), "idle")
	assert_eq(events.size(), 1, "only the spawn event")

	# An offline player (state kept by the world) is ignored as well.
	var bob: PlayerState = world.join("bob")
	bob.position = Vector3(0, 0, -10)
	_run(world, 1.0, events)
	assert_eq(_state(world, fresh), "chase")
	world.leave(bob.player_id)
	world.join("carol").position = Vector3(-200, 0, -200)  # keeps the clock running
	events.clear()
	_run(world, 3.0, events)
	assert_eq(_count(events, fresh, ZombieService.EVENT_ATTACKED), 0)
	assert_eq(_state(world, fresh), "search")
	assert_true(_survival(world).is_alive(bob.player_id))


# ------------------------------------------------------------ zombie damage

func test_zombie_takes_damage_dies_and_corpse_is_removed() -> void:
	_whole_map_active = true  # the only player stands 300 m from the zombie
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	world.join("alice").position = Vector3(-200, 0, -200)
	var zombie_id: String = _spawn(world, Vector3(20, 0, 20), 0.0)
	service.drain_events()
	var hit: ActionResult = service.apply_damage_to_zombie(zombie_id, 30.0, "player_000099")
	assert_true(hit.ok, hit.reason)
	assert_eq(hit.event["event_type"], ZombieService.EVENT_DAMAGED)
	assert_eq(hit.event["health_after"], _settings.max_health - 30.0)
	assert_false(hit.event["died"])
	assert_eq(service.snapshot_rows()[0]["health_fraction"], 0.7)
	var kill: ActionResult = service.apply_damage_to_zombie(zombie_id, 1000.0, "player_000099")
	assert_true(kill.event["died"])
	assert_eq(kill.event["health_after"], 0.0)
	assert_eq(_state(world, zombie_id), "dead")
	assert_eq(service.living_count(), 0)
	assert_eq(service.zombie_count(), 1, "corpse stays for a while")
	assert_eq(service.apply_damage_to_zombie(zombie_id, 5.0, "player_000099").reason, ZombieService.REASON_ZOMBIE_DEAD)
	var events: Array[Dictionary] = service.drain_events()
	assert_eq(events.size(), 3)
	assert_eq(events[2]["event_type"], ZombieService.EVENT_DIED)
	assert_eq(events[2]["source_id"], "player_000099")
	assert_eq(service.snapshot_rows()[0]["state"], "dead")

	var corpse_position: Vector3 = service.get_zombie(zombie_id).position
	_run(world, _settings.corpse_remove_delay_sec - 1.0, events)
	assert_true(service.has_zombie(zombie_id), "not removed before the delay")
	assert_eq(service.get_zombie(zombie_id).position, corpse_position, "corpses do not move")
	_run(world, 2.0, events)
	assert_false(service.has_zombie(zombie_id))
	assert_eq(_find(events, 0, zombie_id, ZombieService.EVENT_REMOVED), events.size() - 1)
	assert_false(world.registry.has(zombie_id))
	assert_true(world.registry.is_tombstoned(zombie_id), "the id is never reused")
	assert_eq(service.snapshot_rows().size(), 0)
	var next_id: String = _spawn(world, Vector3(20, 0, 20), 0.0)
	assert_ne(next_id, zombie_id)
	assert_true(EntityIdGenerator.sequence_of(next_id) > EntityIdGenerator.sequence_of(zombie_id))


func test_hit_zombie_notices_its_attacker() -> void:
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	var alice: PlayerState = world.join("alice")
	# Attacker close behind the zombie: unseen until it is hit.
	var close: String = _spawn(world, Vector3(0, 0, -3), 0.0)
	# Attacker beyond sight range (e.g. a ranged hit): cannot be seen at all.
	var far: String = _spawn(world, Vector3(0, 0, -(_settings.sight_range_m + 10.0)), 0.0)
	var events: Array[Dictionary] = []
	_run(world, 2.0, events)
	assert_eq(_state(world, close), "idle")
	assert_true(service.apply_damage_to_zombie(close, 10.0, alice.player_id).ok)
	assert_true(service.apply_damage_to_zombie(far, 10.0, alice.player_id).ok)
	_run(world, TICK, events)
	assert_eq(_state(world, close), "chase", "turned around and saw the attacker within one tick")
	assert_eq(service.get_zombie(close).target_player_id, alice.player_id)
	assert_true(_find(events, 0, close, ZombieService.EVENT_DETECTED, "sense", ZombieService.SENSE_SIGHT) >= 0)
	assert_eq(_state(world, far), "investigate", "walks to where the hit came from")
	var noticed: Dictionary = events[_find(events, 0, far, ZombieService.EVENT_DETECTED)]
	assert_eq(noticed["sense"], ZombieService.SENSE_DAMAGE)
	assert_eq(noticed["target_id"], alice.player_id)
	assert_eq(events[_find(events, 0, far, ZombieService.EVENT_STATE_CHANGED)]["cause"], ZombieService.CAUSE_ATTACKED)
	assert_eq(service.get_zombie(far).focus_position, alice.position)
	# Damage from something that is not a living online player is not chased.
	var other: String = _spawn(world, Vector3(100, 0, 100), 0.0)
	assert_true(service.apply_damage_to_zombie(other, 10.0, "environment").ok)
	_run(world, 1.0, events)
	assert_eq(_state(world, other), "idle")


func test_invalid_input_is_rejected_without_state_change() -> void:
	_settings.max_active_zombies = 2
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	var zombie_id: String = _spawn(world, Vector3(5, 0, 5), 0.0)
	var before: String = JSON.stringify(service.to_world_document())
	var next_sequence: int = world.ids.get_next_sequence()
	assert_eq(service.apply_damage_to_zombie("zombie_999999", 5.0, "p").reason, ZombieService.REASON_UNKNOWN_ZOMBIE)
	assert_eq(service.apply_damage_to_zombie("", 5.0, "p").reason, ZombieService.REASON_UNKNOWN_ZOMBIE)
	assert_eq(service.apply_damage_to_zombie(zombie_id, NAN, "p").reason, ZombieService.REASON_BAD_AMOUNT)
	assert_eq(service.apply_damage_to_zombie(zombie_id, INF, "p").reason, ZombieService.REASON_BAD_AMOUNT)
	assert_eq(service.apply_damage_to_zombie(zombie_id, -5.0, "p").reason, ZombieService.REASON_BAD_AMOUNT)
	assert_eq(service.apply_damage_to_zombie(zombie_id, 0.0, "p").reason, ZombieService.REASON_BAD_AMOUNT)
	assert_eq(service.apply_damage_to_zombie(zombie_id, 5.0, "").reason, ZombieService.REASON_BAD_SOURCE)
	assert_eq(service.spawn_zombie(world, Vector3(NAN, 0, 0)).reason, ZombieService.REASON_BAD_POSITION)
	assert_eq(service.spawn_zombie(world, Vector3(0, INF, 0)).reason, ZombieService.REASON_BAD_POSITION)
	assert_eq(service.spawn_zombie(world, Vector3.ZERO, NAN).reason, ZombieService.REASON_BAD_POSITION)
	assert_eq(service.spawn_zombie(null, Vector3.ZERO).reason, ZombieService.REASON_BAD_POSITION)
	assert_eq(JSON.stringify(service.to_world_document()), before, "rejected requests change nothing")
	assert_eq(world.ids.get_next_sequence(), next_sequence, "no ids are consumed by rejected requests")
	assert_null(service.get_zombie("zombie_999999"))
	# Positions outside the world are clamped, the population limit is enforced.
	var clamped: String = _spawn(world, Vector3(99999, 0, -99999), 0.0)
	assert_eq(service.get_zombie(clamped).position, Vector3(world.gameplay.world_half_extent_m, 0, -world.gameplay.world_half_extent_m))
	assert_eq(service.spawn_zombie(world, Vector3.ZERO).reason, ZombieService.REASON_LIMIT)
	assert_eq(service.zombie_count(), 2)


# ------------------------------------------------------------ network surface

func test_snapshot_rows_and_event_queue() -> void:
	_settings.max_pending_events = 5
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	var ids: PackedStringArray = []
	for index: int in range(8):
		ids.append(_spawn(world, Vector3(index * 2.0, 0, 40), 0.5))
	var rows: Array[Dictionary] = service.snapshot_rows()
	assert_eq(rows.size(), 8)
	for index: int in range(rows.size()):
		var row: Dictionary = rows[index]
		assert_eq(row.keys(), ["id", "position", "yaw", "state", "health_fraction", "type"])
		assert_eq(row["id"], ids[index], "rows are in spawn order")
		assert_eq(row["position"], Vector3(index * 2.0, 0, 40))
		assert_eq(row["yaw"], 0.5)
		assert_eq(row["state"], "idle")
		assert_eq(row["health_fraction"], 1.0)
	var events: Array[Dictionary] = service.drain_events()
	assert_eq(events.size(), 5, "undrained events are capped")
	assert_eq(service.dropped_event_count, 3)
	assert_eq(events[4]["zombie_id"], ids[7], "the newest events are kept")
	assert_eq(events[0]["event_type"], ZombieService.EVENT_SPAWNED)
	assert_eq(service.drain_events().size(), 0, "drain clears the queue")


func test_ai_decisions_are_spread_and_capped_per_tick() -> void:
	_settings.max_active_zombies = 40
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	world.join("alice").position = Vector3(-200, 0, -200)
	for index: int in range(40):
		_spawn(world, Vector3(index * 3.0, 0, 100), 0.0)
	var busiest: int = 0
	var ticks_per_period: int = roundi(_settings.ai_period_sec / TICK)
	for tick: int in range(ticks_per_period):
		world.step_systems(TICK)
		busiest = maxi(busiest, service.last_ai_update_count)
	assert_eq(service.total_ai_update_count, 40, "every zombie decided exactly once per AI period")
	assert_eq(busiest, 4, "40 zombies over 10 buckets, not all in one tick")

	# With a tight cap the backlog is carried over instead of bursting.
	_settings.max_ai_updates_per_tick = 3
	var capped_world: ServerWorld = _world()
	var capped: ZombieService = _zombies(capped_world)
	capped_world.join("alice").position = Vector3(-200, 0, -200)
	for index: int in range(40):
		_spawn(capped_world, Vector3(index * 3.0, 0, 100), 0.0)
	var over_cap: int = 0
	for tick: int in range(ticks_per_period * 4):
		capped_world.step_systems(TICK)
		if capped.last_ai_update_count > 3:
			over_cap += 1
	assert_eq(over_cap, 0, "never more than max_ai_updates_per_tick decisions in a tick")
	assert_eq(capped.total_ai_update_count, ticks_per_period * 4 * 3, "the cap is used fully while there is a backlog")


func test_nothing_happens_while_the_world_clock_is_paused() -> void:
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	var alice: PlayerState = world.join("alice")
	var zombie_id: String = _spawn(world, Vector3(0, 0, 10), 0.0)
	_run(world, 1.0)
	assert_eq(_state(world, zombie_id), "chase")
	world.leave(alice.player_id)  # nobody online -> clock paused
	var decisions_before: int = service.total_ai_update_count
	var before: String = JSON.stringify(service.to_world_document())
	service.drain_events()
	for tick: int in range(200):
		assert_eq(world.step_systems(TICK), 0.0)
	assert_eq(JSON.stringify(service.to_world_document()), before)
	assert_eq(service.drain_events().size(), 0)
	assert_eq(service.total_ai_update_count, decisions_before, "no AI decisions while paused")


# ------------------------------------------------------------ persistence

func test_save_recreate_load_keeps_state_and_rng() -> void:
	_settings.dev_spawn_count = 6
	_settings.dev_spawn_min_radius_m = 6.0
	_settings.dev_spawn_max_radius_m = 30.0
	_settings.wander_pause_min_sec = 0.2
	_settings.wander_pause_max_sec = 1.0
	_settings.bite_damage = 1.0
	_settings.scratch_damage = 1.0
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	var alice: PlayerState = world.join("alice")
	assert_true(_noise(world).emit(alice.player_id, alice.position, 50.0, _noise_settings.default_profile).ok)
	_run(world, 4.0)
	var ids: PackedStringArray = service.zombie_ids()
	assert_true(service.apply_damage_to_zombie(ids[0], 1000.0, alice.player_id).ok)  # a corpse
	assert_true(service.apply_damage_to_zombie(ids[1], 25.0, alice.player_id).ok)  # wounded + alerted
	_run(world, 3.0)
	var states: Dictionary = {}
	for zombie_id: String in ids:
		states[_state(world, zombie_id)] = true
	assert_true(states.size() >= 3, "the saved world has zombies in several states: %s" % str(states.keys()))

	var documents: Dictionary = world.to_documents()
	var saved: Dictionary = (documents["world_state"] as Dictionary)[ServerWorld.KEY_SYSTEMS][ZombieService.SYSTEM_ID]
	assert_eq(saved["schema_version"], ZombieService.SCHEMA_VERSION)
	assert_true(SaveService.is_json_safe(saved), "the zombie document is JSON-safe")
	assert_eq(SaveService.new(_root).save_world(WORLD, documents["world_state"], documents["players"]), OK)

	var loaded: Dictionary = SaveService.new(_root).load_world(WORLD)
	assert_eq(loaded["error"], OK)
	var restored_world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_eq(restored_world.restore_documents(loaded["world_state"], loaded["players"]).size(), 0)
	var restored: ZombieService = _zombies(restored_world)
	assert_eq(restored.zombie_ids(), ids, "same zombies with the same ids, no new ones injected")
	assert_true(_approx_equal(restored.to_world_document(), service.to_world_document()), "state survives save -> recreate -> load")
	for zombie_id: String in ids:
		var original: ZombieState = service.get_zombie(zombie_id)
		var copy: ZombieState = restored.get_zombie(zombie_id)
		assert_eq(copy.state, original.state)
		assert_eq(copy.target_player_id, original.target_player_id)
		assert_eq(copy.health, original.health)
		assert_eq(copy.rng.state, original.rng.state, "RNG state is saved exactly")
		assert_eq(restored_world.registry.kind_of(zombie_id), ZombieService.ENTITY_KIND_ZOMBIE)
	assert_eq(restored.to_world_document()["rng_state"], service.to_world_document()["rng_state"], "placement RNG continues")
	# The random sequences continue where they stopped.
	for zombie_id: String in ids:
		assert_eq(restored.get_zombie(zombie_id).rng.randi(), service.get_zombie(zombie_id).rng.randi())
	# New ids never collide with restored ones and the simulation goes on.
	var fresh_id: String = _spawn(restored_world, Vector3(100, 0, 100), 0.0)
	assert_false(ids.has(fresh_id))
	assert_true(EntityIdGenerator.sequence_of(fresh_id) > EntityIdGenerator.sequence_of(ids[ids.size() - 1]))
	assert_not_null(restored_world.join("alice"))
	_run(restored_world, 5.0)
	assert_true(restored.total_ai_update_count > 0, "restored zombies keep deciding")
	assert_eq(restored.living_count(), service.living_count() + 1)
	_run(restored_world, _settings.corpse_remove_delay_sec)
	assert_false(restored.has_zombie(ids[0]), "the restored corpse is still removed on time")


func test_save_recreate_load_continues_hidden_pursuit_deterministically() -> void:
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var zombie_id: String = _spawn(world, Vector3(0, 0, 12), 0.0)
	_run(world, 1.0)
	assert_eq(_state(world, zombie_id), "chase")
	var zombie: ZombieState = _zombies(world).get_zombie(zombie_id)
	alice.position = zombie.position + Vector3(10.0, 0.0, 0.0)
	zombie.target_visible = false
	zombie.focus_position = alice.position
	assert_eq(zombie.target_player_id, alice.player_id)

	var documents: Dictionary = world.to_documents()
	assert_true(SaveService.is_json_safe(documents), "the pursuit save is JSON-safe")
	var parsed: Variant = JSON.parse_string(JSON.stringify(documents))
	assert_eq(typeof(parsed), TYPE_DICTIONARY, "save serialization round-trips")
	var saved_documents: Dictionary = parsed as Dictionary
	var resumed_documents: Array[Dictionary] = []
	for copy_index: int in range(2):
		var restored_world: ServerWorld = ServerComposition.create_world(WORLD, _config())
		assert_eq(restored_world.restore_documents(saved_documents["world_state"], saved_documents["players"], saved_documents["cells"]).size(), 0)
		var restored_alice: PlayerState = restored_world.join("alice")
		var restored: ZombieState = _zombies(restored_world).get_zombie(zombie_id)
		assert_not_null(restored)
		assert_eq(restored.state, ZombieState.State.CHASE)
		assert_eq(restored.target_player_id, restored_alice.player_id)
		var distance_before: float = ZombiePerception.flat_distance(restored.position, restored_alice.position)
		_run(restored_world, 1.0)
		assert_true(ZombiePerception.flat_distance(restored.position, restored_alice.position) < distance_before, "loaded pursuit follows the live target")
		assert_eq(restored.state, ZombieState.State.CHASE)
		resumed_documents.append(restored.to_dict())
	assert_true(_approx_equal(resumed_documents[0], resumed_documents[1]), "same save and inputs resume identically")


func test_world_persistence_does_not_reseed_existing_worlds() -> void:
	_settings.dev_spawn_count = 10
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), _config())
	var created: ServerWorld = persistence.load_or_create(WORLD)
	assert_eq(_zombies(created).zombie_count(), 10)
	var ids: PackedStringArray = _zombies(created).zombie_ids()
	_settings.dev_spawn_count = 20  # a later build with more dev zombies
	var reloaded: ServerWorld = WorldPersistence.new(SaveService.new(_root), _config()).load_or_create(WORLD)
	# P3-1: a restart brings no cell into memory; this test looks at the whole world.
	(reloaded.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).load_all_saved_cells(reloaded)
	var reloaded_ids: PackedStringArray = _zombies(reloaded).zombie_ids()
	reloaded_ids.sort()  # cells are loaded one by one: not in spawn order
	assert_eq(reloaded_ids, ids, "an existing world keeps exactly its saved zombies")

	# A save written before the zombie system existed gets no zombies (docs/15 P2-3).
	var documents: Dictionary = created.to_documents()
	((documents["world_state"] as Dictionary)[ServerWorld.KEY_SYSTEMS] as Dictionary).erase(ZombieService.SYSTEM_ID)
	var old_world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_eq(old_world.restore_documents(documents["world_state"], documents["players"]).size(), 0)
	assert_eq(_zombies(old_world).zombie_count(), 0)


func test_corrupt_zombie_documents_are_rejected() -> void:
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	_spawn(world, Vector3(1, 0, 1), 0.0)
	var good: Dictionary = service.to_world_document()
	var variants: Array[Dictionary] = []
	var wrong_version: Dictionary = good.duplicate(true)
	wrong_version["schema_version"] = 99
	variants.append(wrong_version)
	var bad_rng: Dictionary = good.duplicate(true)
	bad_rng["rng_state"] = "not a number"
	variants.append(bad_rng)
	var no_list: Dictionary = good.duplicate(true)
	no_list["zombies"] = "none"
	variants.append(no_list)
	for change: Array in [["zombie_id", "player_000001"], ["state", "flying"], ["position", [0.0, "x", 0.0]], ["position", [0.0, 0.0]], ["health", -1.0], ["health", _settings.max_health + 1.0], ["yaw", "north"], ["target_visible", 1], ["rng_seed", "abc"], ["state", "dead"]]:
		var broken: Dictionary = good.duplicate(true)
		(broken["zombies"][0] as Dictionary)[change[0]] = change[1]
		variants.append(broken)
	var duplicated: Dictionary = good.duplicate(true)
	(duplicated["zombies"] as Array).append((duplicated["zombies"][0] as Dictionary).duplicate(true))
	variants.append(duplicated)
	for document: Dictionary in variants:
		var fresh_world: ServerWorld = ServerComposition.create_world(WORLD, _config())
		var fresh: ZombieService = _zombies(fresh_world)
		if fresh.restore_world_document(document).is_empty():
			fail("corrupt document accepted: %s" % JSON.stringify(document))
		assert_eq(fresh.zombie_count(), 0, "nothing is restored from a corrupt document")
		assert_eq(fresh_world.registry.count(), 0)
	var clean_world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_eq(_zombies(clean_world).restore_world_document(good).size(), 0)


# ------------------------------------------------------------ determinism / soak

## Scripted 30 s session; returns everything that must be reproducible.
func _simulate(rng_seed: int) -> String:
	_settings.rng_seed = rng_seed
	_settings.dev_spawn_count = 15
	_settings.dev_spawn_min_radius_m = 5.0
	_settings.dev_spawn_max_radius_m = 40.0
	_settings.wander_pause_min_sec = 0.5
	_settings.wander_pause_max_sec = 2.0
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	var alice: PlayerState = world.join("alice")
	var bob: PlayerState = world.join("bob")
	bob.position = Vector3(30, 0, -20)
	var events: Array[Dictionary] = []
	for tick: int in range(600):
		var angle: float = tick * 0.005
		alice.position = Vector3(-200, 0, -200) if tick >= 400 else Vector3(cos(angle) * 15.0, 0.0, sin(angle) * 15.0)
		if tick % 50 == 10:
			_noise(world).emit(bob.player_id, bob.position, 45.0, _noise_settings.default_profile)
		if tick % 90 == 45:
			var ids: PackedStringArray = service.zombie_ids()
			service.apply_damage_to_zombie(ids[int(tick / 90.0) % 2], 60.0, alice.player_id)
		world.step_systems(TICK)
		events.append_array(service.drain_events())
	var documents: Dictionary = world.to_documents()
	return JSON.stringify([service.to_world_document(), events, documents["players"], service.total_ai_update_count])


func test_same_seed_gives_identical_results() -> void:
	var first: String = _simulate(42)
	var second: String = _simulate(42)
	assert_eq(first.length(), second.length())
	assert_true(first == second, "same seed + same inputs -> identical zombies, events and player damage")
	assert_true(first.contains(ZombieService.EVENT_ATTACKED), "the scenario includes attacks")
	assert_true(first.contains("\"search\""), "the scenario includes lost targets")
	assert_true(first.contains(ZombieService.EVENT_DIED), "the scenario includes zombie deaths")
	assert_true(_simulate(43) != first, "another seed gives another run")


## Three hours of zombie (action) time in 2-second ticks. The clock is 1x so
## the survival side also sees three hours, as before P2-T1 (then the test
## accelerated the single world clock instead of using long ticks).
func test_soak_hours_of_action_time_stay_within_limits() -> void:
	const SOAK_HOURS: float = 3.0
	const SOAK_SEC_PER_TICK: float = 2.0
	_clock_settings.time_scale = 1.0
	_settings.dev_spawn_count = 20
	_settings.max_active_zombies = 24
	# F-38: bob jumps all over the map. The soak is about the one limit of
	# one area, so the two players always count as one area (the limit of
	# separate areas: zombie_area_budget_test.gd).
	_settings.area_link_distance_m = 100000.0
	_settings.dev_spawn_min_radius_m = 5.0
	_settings.dev_spawn_max_radius_m = 120.0
	_settings.wander_pause_min_sec = 2.0
	_settings.wander_pause_max_sec = 20.0
	# Players must survive for hours so the zombies stay busy.
	_settings.bite_damage = 0.01
	_settings.scratch_damage = 0.01
	_survival_settings.max_health = 10000.0
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	var noise: NoiseService = _noise(world)
	var alice: PlayerState = world.join("alice")
	var bob: PlayerState = world.join("bob")
	var half: float = world.gameplay.world_half_extent_m
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9001
	var ticks: int = roundi(SOAK_HOURS * 3600.0 / SOAK_SEC_PER_TICK)
	var violations: PackedStringArray = []
	var event_total: int = 0
	var attack_total: int = 0
	var seen_states: Dictionary = {}
	var spawn_refusals: int = 0
	for tick: int in range(ticks):
		var angle: float = tick * 0.01
		alice.position = Vector3(cos(angle) * 60.0, 0.0, sin(angle * 0.7) * 60.0)
		if tick % 400 == 0:
			bob.position = Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))
		if tick % 15 == 0:
			noise.emit("environment", Vector3(rng.randf_range(-150.0, 150.0), 0.0, rng.randf_range(-150.0, 150.0)), rng.randf_range(10.0, 90.0), _noise_settings.default_profile)
		if tick % 120 == 60:
			var ids: PackedStringArray = service.zombie_ids()
			service.apply_damage_to_zombie(ids[rng.randi_range(0, ids.size() - 1)], rng.randf_range(20.0, 80.0), alice.player_id)
		if tick % 200 == 100:
			# Keep the population up; beyond the limit the spawn must be refused.
			for attempt: int in range(3):
				if not service.spawn_zombie(world, Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half)), rng.randf_range(-PI, PI)).ok:
					spawn_refusals += 1
		world.step_systems(SOAK_SEC_PER_TICK)
		if service.last_ai_update_count > _settings.max_ai_updates_per_tick:
			violations.append("tick %d: %d AI decisions" % [tick, service.last_ai_update_count])
		if service.zombie_count() > _settings.max_active_zombies:
			violations.append("tick %d: %d zombies" % [tick, service.zombie_count()])
		if tick % 5 == 0:
			for event: Dictionary in service.drain_events():
				event_total += 1
				if event["event_type"] == ZombieService.EVENT_ATTACKED:
					attack_total += 1
		if tick % 50 == 0:
			for row: Dictionary in service.snapshot_rows():
				var position: Vector3 = row["position"]
				seen_states[row["state"]] = true
				if not position.is_finite() or absf(position.x) > half or absf(position.z) > half or not is_finite(float(row["yaw"])):
					violations.append("tick %d: %s at %s" % [tick, str(row["id"]), str(position)])
				if float(row["health_fraction"]) < 0.0 or float(row["health_fraction"]) > 1.0:
					violations.append("tick %d: %s health %s" % [tick, str(row["id"]), str(row["health_fraction"])])
		if violations.size() > 10:
			break
	assert_eq(violations.size(), 0, "; ".join(violations))
	assert_true(world.clock.action_time_sec >= SOAK_HOURS * 3600.0 - 1.0, "simulated %s seconds of zombie time" % str(world.clock.action_time_sec))
	assert_true(service.total_ai_update_count > ticks, "AI kept running (%d decisions)" % service.total_ai_update_count)
	assert_true(event_total > 100, "zombies kept reacting (%d events)" % event_total)
	assert_true(attack_total > 0, "zombies attacked during the soak")
	assert_true(spawn_refusals > 0, "the population limit was reached and enforced")
	for state_name: String in ["idle", "investigate", "chase", "search", "dead"]:
		assert_true(seen_states.has(state_name), "state %s occurred during the soak" % state_name)
	assert_eq(service.dropped_event_count, 0, "regular draining never overflowed the event queue")
	assert_true(noise.active_count() <= _noise_settings.max_active_events)
	assert_true(_survival(world).is_alive(alice.player_id) and _survival(world).is_alive(bob.player_id))
	# The long-running world still saves and restores cleanly.
	var documents: Dictionary = world.to_documents()
	assert_true(SaveService.is_json_safe(documents["world_state"]))
	var restored_world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_eq(restored_world.restore_documents(documents["world_state"], documents["players"]).size(), 0)
	assert_eq(_zombies(restored_world).zombie_ids(), service.zombie_ids())
	for line: String in GameLogger.captured_lines():
		if line.contains("[ERROR]") or line.contains("[FATAL]"):
			fail("error logged during soak: " + line)
			break


# ------------------------------------------------------------ kinds (F-2)

## FD-2 kinds on the test settings: 85 normal, 15 runners at 5.5 m/s chase
## and 80% health. `only_runners` leaves the normal kind out.
func _with_kinds(only_runners: bool = false) -> void:
	var normal: ZombieTypeDefinition = ZombieTypeDefinition.new()
	normal.spawn_weight = 85.0
	var runner: ZombieTypeDefinition = ZombieTypeDefinition.new()
	runner.type_id = ZombieTypeDefinition.RUNNER_ID
	runner.spawn_weight = 15.0
	runner.speed_multiplier = 5.5 / 3.2
	runner.health_multiplier = 0.8
	var kinds: Array[ZombieTypeDefinition] = [runner]
	if not only_runners:
		kinds.push_front(normal)
	_settings.types = kinds


func test_shipped_kinds_follow_the_user_decision() -> void:
	var loaded: ZombieSettings = ZombieSettings.load_or_default()
	assert_eq(loaded.validate(), PackedStringArray())
	var runner: ZombieTypeDefinition = loaded.type_of(ZombieTypeDefinition.RUNNER_ID)
	assert_eq(runner.type_id, ZombieTypeDefinition.RUNNER_ID)
	assert_true(absf(loaded.chase_speed_mps * runner.speed_multiplier - 5.5) < 0.0001, "FD-2: runners chase at 5.5 m/s")
	assert_true(absf(loaded.max_health_of(runner.type_id) - loaded.max_health * 0.8) < 0.0001, "FD-2: runners have 80% health")
	var total: float = 0.0
	for definition: ZombieTypeDefinition in loaded.types:
		total += definition.spawn_weight
	assert_true(absf(runner.spawn_weight / total - 0.15) < 0.0001, "FD-2: 15% of new zombies are runners")
	assert_eq(loaded.type_of(ZombieTypeDefinition.NORMAL_ID).speed_multiplier, 1.0)


func test_kind_settings_are_validated_and_empty_means_normal() -> void:
	assert_eq(_settings.pick_type(0.5), ZombieTypeDefinition.NORMAL_ID, "no kinds: every zombie is normal")
	assert_eq(_settings.max_health_of("anything"), _settings.max_health)
	var bad: ZombieTypeDefinition = ZombieTypeDefinition.new()
	bad.type_id = "Bad Id"
	bad.speed_multiplier = 0.0
	_settings.types = [bad, bad]
	var errors: String = "\n".join(_settings.validate())
	assert_contains(errors, "type_id must match")
	assert_contains(errors, "speed_multiplier")
	assert_contains(errors, "duplicate type_id")


func test_about_fifteen_percent_of_new_zombies_are_runners_and_kinds_are_deterministic() -> void:
	_with_kinds()
	_settings.max_active_zombies = 400
	var kinds: Array[PackedStringArray] = []
	for attempt: int in range(2):
		var world: ServerWorld = _world()
		var service: ZombieService = _zombies(world)
		var seen: PackedStringArray = []
		for index: int in range(400):
			var zombie_id: String = _spawn(world, Vector3(float(index % 20) * 3.0, 0, 60.0 + floorf(index / 20.0) * 3.0))
			assert_false(zombie_id.is_empty())
			seen.append(service.get_zombie(zombie_id).type_id)
		kinds.append(seen)
	var runners: int = kinds[0].count(ZombieTypeDefinition.RUNNER_ID)
	assert_true(runners >= 40 and runners <= 80, "about 15%% of 400 are runners, got %d" % runners)
	assert_eq(runners + kinds[0].count(ZombieTypeDefinition.NORMAL_ID), 400, "only the two kinds")
	assert_eq(kinds[0], kinds[1], "the same seed and ids give the same kinds")


func test_runner_has_less_health_and_reports_its_own_fraction() -> void:
	_with_kinds(true)
	var world: ServerWorld = _world()
	var service: ZombieService = _zombies(world)
	var alice: PlayerState = world.join("alice")
	var zombie_id: String = _spawn(world, Vector3(0, 0, 60))
	assert_eq(service.get_zombie(zombie_id).health, 80.0)
	var spawned: Array[Dictionary] = service.drain_events()
	assert_eq(spawned[0]["type"], ZombieTypeDefinition.RUNNER_ID, "zombie_spawned carries the kind")
	assert_true(service.apply_damage_to_zombie(zombie_id, 40.0, alice.player_id).ok)
	var row: Dictionary = service.snapshot_rows()[0]
	assert_eq(row["type"], ZombieTypeDefinition.RUNNER_ID)
	assert_eq(row["health_fraction"], 0.5, "fraction of the runner's own 80")


## Distance one zombie of the given kinds covers while chasing for `seconds`.
func _chase_distance(only_runners: bool, seconds: float) -> float:
	if only_runners:
		_with_kinds(true)
	else:
		_settings.types = []
	var world: ServerWorld = _world()
	world.join("alice")
	var start: Vector3 = Vector3(0, 0, 20)
	var zombie_id: String = _spawn(world, start, 0.0)
	_run(world, seconds)
	assert_eq(_state(world, zombie_id), "chase")
	return ZombiePerception.flat_distance(start, _zombies(world).get_zombie(zombie_id).position)


func test_runner_chases_at_five_and_a_half_metres_per_second() -> void:
	var normal: float = _chase_distance(false, 2.0)
	var runner: float = _chase_distance(true, 2.0)
	assert_true(normal > 1.0, "the normal zombie moved %.2f m" % normal)
	assert_true(absf(runner / normal - 5.5 / 3.2) < 0.01, "runner / normal distance %.3f should be 5.5 / 3.2" % (runner / normal))


## Distance one zombie covers while walking to a noise 40 m away (out of
## sight) for `seconds`.
func _investigate_distance(only_runners: bool, seconds: float) -> float:
	if only_runners:
		_with_kinds(true)
	else:
		_settings.types = []
	var world: ServerWorld = _world()
	var alice: PlayerState = world.join("alice")
	var start: Vector3 = Vector3(0, 0, 40)
	var zombie_id: String = _spawn(world, start, YAW_PLUS_Z)
	assert_true(_noise(world).emit(alice.player_id, alice.position, 50.0, _noise_settings.default_profile).ok)
	_run(world, seconds)
	assert_eq(_state(world, zombie_id), "investigate")
	return ZombiePerception.flat_distance(start, _zombies(world).get_zombie(zombie_id).position)


func test_runner_is_faster_when_walking_to_a_noise_too() -> void:
	var normal: float = _investigate_distance(false, 2.0)
	var runner: float = _investigate_distance(true, 2.0)
	assert_true(normal > 0.5, "the normal zombie moved %.2f m" % normal)
	assert_true(absf(runner / normal - 5.5 / 3.2) < 0.01, "runner / normal distance %.3f should be 5.5 / 3.2" % (runner / normal))


func test_kind_survives_save_and_older_saves_are_normal() -> void:
	_with_kinds(true)
	var world: ServerWorld = _world()
	var zombie_id: String = _spawn(world, Vector3(0, 0, 60))
	var document: Dictionary = _zombies(world).to_world_document()
	var entry: Dictionary = (document["zombies"] as Array)[0]
	assert_eq(entry["type_id"], ZombieTypeDefinition.RUNNER_ID)

	var restored: ZombieService = _zombies(ServerComposition.create_world(WORLD, _config()))
	assert_eq(restored.restore_world_document(JSON.parse_string(JSON.stringify(document))), PackedStringArray())
	assert_eq(restored.get_zombie(zombie_id).type_id, ZombieTypeDefinition.RUNNER_ID)
	assert_eq(restored.get_zombie(zombie_id).health, 80.0)

	# A save from before F-2 has no kind: the zombie is normal.
	_with_kinds()
	var old: Dictionary = document.duplicate(true)
	((old["zombies"] as Array)[0] as Dictionary).erase("type_id")
	var from_old: ZombieService = _zombies(ServerComposition.create_world(WORLD, _config()))
	assert_eq(from_old.restore_world_document(old), PackedStringArray())
	assert_eq(from_old.get_zombie(zombie_id).type_id, ZombieTypeDefinition.NORMAL_ID)

	# A kind these settings do not know becomes the first kind.
	var unknown: Dictionary = document.duplicate(true)
	((unknown["zombies"] as Array)[0] as Dictionary)["type_id"] = "ghost"
	var from_unknown: ZombieService = _zombies(ServerComposition.create_world(WORLD, _config()))
	assert_eq(from_unknown.restore_world_document(unknown), PackedStringArray())
	assert_eq(from_unknown.get_zombie(zombie_id).type_id, ZombieTypeDefinition.NORMAL_ID)

	# A kind that is not a valid id is a corrupt entry.
	var corrupt: Dictionary = document.duplicate(true)
	((corrupt["zombies"] as Array)[0] as Dictionary)["type_id"] = 7
	var from_corrupt: ZombieService = _zombies(ServerComposition.create_world(WORLD, _config()))
	assert_false(from_corrupt.restore_world_document(corrupt).is_empty())
