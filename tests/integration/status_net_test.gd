extends TestCase
## Status indicators over real ENet (server + 2 clients). Indicators are
## owner only and levels only: each client mirrors the levels of its own
## character, from the join snapshot and from every level change on the
## server; nobody learns another player's indicators, and no message
## carries a value behind a level. A client sends nothing about status.
## Rules: tests/unit/status_test.gd.

const WORLD: String = "status_net_test_world"
const NEVER: float = 1.0e9
const WAIT_TICKS: int = 600
const SETTLE_TICKS: int = 20
const FROZEN_NEED_HOURS: float = 100000.0
## Slow enough that a value set by the test keeps its level for the test.
const SLOW_FALL_PER_HOUR: float = 0.001

var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _world: ServerWorld = null


func before_each() -> void:
	GameLogger.set_capture(true)
	var net_settings: NetworkSettings = NetworkSettings.new()
	net_settings.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.survival = SurvivalSettings.new()
	_config.survival.hunger_hours_to_max = FROZEN_NEED_HOURS
	_config.survival.thirst_hours_to_max = FROZEN_NEED_HOURS
	_config.survival.fatigue_hours_to_max = FROZEN_NEED_HOURS
	_config.survival.respawn_delay_sec = NEVER
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.status = StatusSettings.new()
	_config.status.nausea_fall_per_world_hour = SLOW_FALL_PER_HOUR
	_config.status.stress_fall_per_world_hour = SLOW_FALL_PER_HOUR
	_config.status.boredom_rise_per_world_hour = 0.0
	_cluster = NetTestCluster.new(tree, net_settings, _config)
	_world = ServerComposition.create_world(WORLD, _config)
	_world.seed_new_world(_config.dev_seed)


func after_each() -> void:
	if _cluster != null:
		await _cluster.shutdown()
	GameLogger.set_capture(false)


func _status() -> StatusService:
	return _world.get_system(StatusService.SYSTEM_ID) as StatusService


func _module(service: NetworkService) -> StatusNetModule:
	return service.get_module(StatusNetModule.MODULE_NAME) as StatusNetModule


func _mirror(service: NetworkService) -> ClientStatusState:
	return _module(service).client_state


## True when nothing in `value` is a float: a level is an integer, a value
## behind it would be a float.
func _has_no_float(value: Variant) -> bool:
	match typeof(value):
		TYPE_FLOAT:
			return false
		TYPE_DICTIONARY:
			for key: Variant in value as Dictionary:
				if not _has_no_float(key) or not _has_no_float((value as Dictionary)[key]):
					return false
		TYPE_ARRAY:
			for entry: Variant in value as Array:
				if not _has_no_float(entry):
					return false
	return true


func test_each_owner_is_told_its_own_levels_and_nothing_else() -> void:
	assert_eq(_cluster.start_server(_world, null), OK)
	var a: NetworkService = await _cluster.join_client("alice")
	var b: NetworkService = await _cluster.join_client("bob")
	if a == null or b == null:
		fail("clients did not join")
		return
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	await _cluster.wait_ticks(SETTLE_TICKS)
	assert_eq(_mirror(a).levels.size() + _mirror(b).levels.size(), 0, "fresh characters are fine")

	# The server raises alice's nausea and stress; only alice hears of it.
	var b_changes: Array[int] = [0]
	_mirror(b).changed.connect(func() -> void: b_changes[0] += 1)
	assert_true(_status().set_stored_value(alice_id, StatusKind.NAUSEA, 61.5).ok)
	assert_true(_status().set_stored_value(alice_id, StatusKind.STRESS, 30.0).ok)
	assert_true(await _cluster.wait_ticks_until(func() -> bool: return _mirror(a).level_of(StatusKind.NAUSEA) == StatusKind.Level.DANGER and _mirror(a).level_of(StatusKind.STRESS) == StatusKind.Level.CAUTION, WAIT_TICKS), "alice's mirror follows the server")
	assert_eq(_mirror(a).levels, _status().levels_of(alice_id), "the same levels as the server")
	await _cluster.wait_ticks(SETTLE_TICKS)
	assert_eq(b_changes[0], 0, "bob was told nothing about alice")
	assert_eq(_mirror(b).levels.size(), 0, "bob's mirror holds his own levels only")
	assert_eq(_mirror(b).level_of(StatusKind.NAUSEA), StatusKind.Level.OK)

	# What travels: schema and levels, integers only. No value (61.5) at all.
	var snapshot: Dictionary = _module(_cluster.server).make_snapshot(alice_id)
	assert_eq(snapshot.size(), 2)
	assert_eq(snapshot["schema_version"], StatusNetModule.SCHEMA_VERSION)
	assert_eq(snapshot[ClientStatusState.KEY_LEVELS], {StatusKind.NAUSEA: int(StatusKind.Level.DANGER), StatusKind.STRESS: int(StatusKind.Level.CAUTION)})
	assert_true(_has_no_float(snapshot), "levels only: no raw value in the payload")
	assert_true(_has_no_float(_module(_cluster.server).build_join_fragment(alice_id)), "nor in the join fragment")
	assert_true(_has_no_float(_mirror(a).levels), "the client holds integers only")
	assert_eq(_module(_cluster.server).make_snapshot(bob_id)[ClientStatusState.KEY_LEVELS], {}, "bob's snapshot is empty")

	# A wound shows as levels too (injury, pain), read from the survival state.
	var survival: SurvivalService = _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	for index: int in range(4):
		assert_true(survival.apply_damage(bob_id, DamageInput.create("test", BodyPart.Part.TORSO, Wound.Type.BRUISE, 20.0)).ok)
	assert_true(await _cluster.wait_ticks_until(func() -> bool: return _mirror(b).level_of(StatusKind.PAIN) == StatusKind.Level.DANGER, WAIT_TICKS), "bob sees his pain level")
	assert_eq(_mirror(b).level_of(StatusKind.INJURY), StatusKind.Level.DANGER)
	assert_eq(_mirror(a).level_of(StatusKind.PAIN), StatusKind.Level.OK, "alice does not see bob's pain")
	assert_eq(_mirror(a).rejected_count + _mirror(b).rejected_count, 0, "every message was valid")

	# A new client of alice gets her levels in the join snapshot.
	_cluster.remove_client(a)
	assert_true(await _cluster.wait_ticks_until(func() -> bool: return not _world.is_online(alice_id), WAIT_TICKS), "alice left")
	var a2: NetworkService = await _cluster.join_client("alice")
	if a2 == null:
		fail("alice did not rejoin")
		return
	assert_true(await _cluster.wait_ticks_until(func() -> bool: return _mirror(a2).level_of(StatusKind.NAUSEA) == StatusKind.Level.DANGER, WAIT_TICKS), "rejoined with her levels")
	assert_eq(_mirror(a2).levels, _status().levels_of(alice_id))

	# A new character starts fine and the owner is told.
	assert_true(_world.start_new_character(alice_id).ok)
	assert_true(await _cluster.wait_ticks_until(func() -> bool: return _mirror(a2).levels.is_empty(), WAIT_TICKS), "reset for the new character")
	assert_eq(StatusNetModule.MODULE_NAME, "StatusNet")
