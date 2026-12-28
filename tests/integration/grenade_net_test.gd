extends TestCase
## Grenades over real ENet (docs/09 §14.32; server + 2 clients): the server
## decides, the requester alone gets the result, both clients are told of the
## throw and of the blast, and manipulated requests change nothing.

const WORLD: String = "grenade_net_test_world"
const NEVER: float = 1.0e9
## Yaw 0 faces -Z.
const AIM_MINUS_Z: float = 0.0
const THROW_M: float = 10.0
const FUSE_SEC: float = 0.4
const ZOMBIE_HEALTH: float = 1000.0
const WAIT_MSEC: int = 5000
const SETTLE_TICKS: int = 20

var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _settings: GrenadeSettings = null
var _world: ServerWorld = null


func before_each() -> void:
	GameLogger.set_capture(true)
	var net: NetworkSettings = NetworkSettings.new()
	net.autosave_interval_sec = 0.0
	_settings = GrenadeSettings.new()
	_settings.fuse_sec = FUSE_SEC
	_settings.throw_intent_rate_per_sec = 240.0
	_settings.throw_intent_burst = 240
	_config = CompositionConfig.from_defaults()
	_config.gameplay = GameplaySettings.new()
	_config.clock = WorldClockSettings.new()
	_config.player_noise = PlayerNoiseSettings.new()
	# Zombies are placed by the tests, never see, never move, never attack.
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.zombie.max_health = ZOMBIE_HEALTH
	_config.zombie.wander_pause_min_sec = NEVER
	_config.zombie.wander_pause_max_sec = NEVER
	_config.zombie.sight_range_m = 0.0
	_config.zombie.wander_speed_mps = 0.0
	_config.zombie.investigate_speed_mps = 0.0
	_config.zombie.chase_speed_mps = 0.0
	_config.zombie.search_speed_mps = 0.0
	_config.grenade = _settings
	_cluster = NetTestCluster.new(tree, net, _config)
	_world = null


func after_each() -> void:
	await _cluster.shutdown()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _start_server() -> bool:
	_world = ServerComposition.create_world(WORLD, _config)
	_world.seed_new_world(DevWorldSeed.new())
	return _cluster.start_server(_world, null) == OK


func _start_with_two_clients() -> Array[NetworkService]:
	var joined: Array[NetworkService] = []
	assert_true(_start_server(), "the server started")
	for player_name: String in ["alice", "bob"]:
		var client: NetworkService = await _cluster.join_client(player_name)
		if client == null:
			fail(player_name + " did not join")
			return []
		joined.append(client)
	return joined


func _module(service: NetworkService) -> GrenadeNetModule:
	return service.get_module(GrenadeNetModule.MODULE_NAME) as GrenadeNetModule


## Server side: the player gets `quantity` grenades. Returns the item id.
func _arm(player_id: String, quantity: int) -> String:
	var player: PlayerState = _world.get_player(player_id)
	var item_id: String = _world.inventory.spawn_world_item(_settings.item_id, quantity, _world.cell_id_at(player.position), player.position)
	assert_true(_world.try_pickup(player_id, item_id).ok, "test setup: the grenades")
	return item_id


func _results_of(service: NetworkService) -> Array[Array]:
	var rows: Array[Array] = []
	_module(service).throw_result.connect(func(request_id: int, ok: bool, reason: String) -> void: rows.append([request_id, ok, reason]))
	return rows


func _events_of(service: NetworkService) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	_module(service).grenade_event.connect(func(event: Dictionary) -> void: rows.append(event))
	return rows


func _wait(condition: Callable) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(WAIT_MSEC)
	while Engine.get_physics_frames() < last_tick:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


func _settle() -> void:
	for tick: int in range(SETTLE_TICKS):
		await tree.physics_frame


# ------------------------------------------------------------ tests

func test_a_throw_and_its_blast_reach_both_clients() -> void:
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var alice_id: String = a.client_state.local_player_id
	var item_id: String = _arm(alice_id, 2)
	var from: Vector3 = _world.get_player(alice_id).position
	var at: Vector3 = from + Vector3(0, 0, -THROW_M)
	var zombies: ZombieService = _world.get_system(ZombieService.SYSTEM_ID) as ZombieService
	var zombie_id: String = str(zombies.spawn_zombie(_world, at).event["zombie_id"])
	var a_results: Array[Array] = _results_of(a)
	var b_results: Array[Array] = _results_of(clients[1])
	var a_events: Array[Dictionary] = _events_of(a)
	var b_events: Array[Dictionary] = _events_of(clients[1])
	var request_id: int = _module(a).request_throw(AIM_MINUS_Z, THROW_M, item_id)
	assert_true(request_id > 0, "a joined client gets a request id")
	assert_true(await _wait(func() -> bool: return a_events.size() == 2 and b_events.size() == 2), "thrown and exploded for both (%d, %d)" % [a_events.size(), b_events.size()])
	await _settle()
	assert_eq(a_results, [[request_id, true, ""]])
	assert_eq(b_results, [], "the other client never gets the requester's result")
	assert_eq(a_events, b_events, "both were told the same, in the same order")
	if a_events.size() != 2:
		return
	assert_eq(a_events[0][GrenadeNetModule.KEY_EVENT_TYPE], GrenadeService.EVENT_THROWN)
	assert_eq(a_events[1][GrenadeNetModule.KEY_EVENT_TYPE], GrenadeService.EVENT_EXPLODED)
	for event: Dictionary in a_events:
		assert_eq(event[GrenadeNetModule.KEY_ATTACKER_ID], alice_id)
		assert_true((event[GrenadeNetModule.KEY_POSITION] as Vector3).is_equal_approx(from))
		assert_true((event[GrenadeNetModule.KEY_LANDING] as Vector3).is_equal_approx(at))
		assert_true(is_equal_approx(event[GrenadeNetModule.KEY_FUSE], FUSE_SEC))
	assert_true(absf(ZOMBIE_HEALTH - zombies.get_zombie(zombie_id).health - _settings.centre_damage) < 0.01, "the server's zombie was hurt")
	assert_eq(int(a.client_state.get_inventory_item(item_id).get("quantity", 0)), 1, "alice sees one grenade less")


func test_refused_and_manipulated_requests_are_answered_and_change_nothing() -> void:
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var alice_id: String = a.client_state.local_player_id
	var item_id: String = _arm(alice_id, 2)
	var bobs: String = _arm(clients[1].client_state.local_player_id, 1)
	var results: Array[Array] = _results_of(a)
	var events: Array[Dictionary] = _events_of(a)
	var bad_type: String = IntentValidator.REASON_BAD_TYPE
	# [request_id, aim_yaw, distance_m, item id, expected reason]
	var cases: Array[Array] = [
		["1", AIM_MINUS_Z, THROW_M, item_id, bad_type],
		[2, 0, THROW_M, item_id, bad_type],
		[3, AIM_MINUS_Z, "10", item_id, bad_type],
		[4, AIM_MINUS_Z, THROW_M, null, bad_type],
		[5, AIM_MINUS_Z, THROW_M, {"player_id": "player_000002"}, bad_type],
		[6, NAN, THROW_M, item_id, GrenadeService.REASON_BAD_AIM_YAW],
		[7, AIM_MINUS_Z, NAN, item_id, GrenadeService.REASON_BAD_DISTANCE],
		[8, AIM_MINUS_Z, -5.0, item_id, GrenadeService.REASON_BAD_DISTANCE],
		[9, AIM_MINUS_Z, THROW_M, "x".repeat(IntentValidator.ENTITY_ID_MAX_LENGTH + 1), IntentValidator.REASON_BAD_ITEM_ID],
		[-1, AIM_MINUS_Z, THROW_M, item_id, IntentValidator.REASON_BAD_SEQUENCE],
		[10, AIM_MINUS_Z, THROW_M, bobs, GrenadeService.REASON_NO_GRENADE],
		[11, AIM_MINUS_Z, THROW_M, "", GrenadeService.REASON_NO_GRENADE],
	]
	var wanted: Array[Array] = []
	for case: Array in cases:
		if typeof(case[0]) == TYPE_INT and int(case[0]) >= 0:
			wanted.append([case[0], false, case[4]])
		_module(a).send_raw_request(case[0], case[1], case[2], case[3])
	assert_true(await _wait(func() -> bool: return _cluster.server.rejected_intent_count() >= cases.size() and results.size() >= wanted.size()), "every request was seen (%d of %d)" % [_cluster.server.rejected_intent_count(), cases.size()])
	await _settle()
	assert_eq(_cluster.server.rejected_intent_count(), cases.size())
	assert_eq(results, wanted, "the requester is told why (when the request id is usable)")
	assert_eq(events, [], "nothing was thrown")
	assert_eq(_world.inventory.get_item(item_id).quantity, 2)
	assert_eq(_world.inventory.get_item(bobs).quantity, 1)
	# The path itself works.
	_module(a).request_throw(AIM_MINUS_Z, THROW_M, item_id)
	assert_true(await _wait(func() -> bool: return events.size() == 2), "a clean request still goes through")


func test_strangers_and_floods_are_refused() -> void:
	# One new token every 100 seconds: only the burst passes within the test.
	_settings.throw_intent_rate_per_sec = 0.01
	_settings.throw_intent_burst = 2
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var results: Array[Array] = _results_of(a)
	for index: int in range(5):
		_module(a).request_throw(AIM_MINUS_Z, THROW_M, "item_999999")
	assert_true(await _wait(func() -> bool: return results.size() == 5))
	assert_eq(_cluster.server.rejected_intent_count(NetworkService.RATE_LIMITED), 3, "only the burst reached the rules")
	var stranger: NetworkService = _cluster.add_client("mallory", false)
	assert_true(await _wait(func() -> bool: return stranger.multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED), "connected, not joined")
	assert_eq(_module(stranger).request_throw(AIM_MINUS_Z, THROW_M, "item_1"), GrenadeNetModule.NO_REQUEST, "the client API sends nothing before the join")
	_module(stranger).send_raw_request(1, AIM_MINUS_Z, THROW_M, "item_1")
	assert_true(await _wait(func() -> bool: return _cluster.server.rejected_intent_count(NetworkService.NOT_JOINED) == 1))


func test_a_client_keeps_only_well_formed_events() -> void:
	var good: Dictionary = {
		GrenadeNetModule.KEY_EVENT_TYPE: GrenadeService.EVENT_THROWN,
		GrenadeNetModule.KEY_ATTACKER_ID: "player_000001",
		GrenadeNetModule.KEY_POSITION: Vector3(1, 0, 2),
		GrenadeNetModule.KEY_LANDING: Vector3(1, 0, -8),
		GrenadeNetModule.KEY_FUSE: 3.0,
	}
	assert_true(GrenadeNetModule.is_event(good))
	for change: Array in [
		[GrenadeNetModule.KEY_EVENT_TYPE, "firearm_shot"], [GrenadeNetModule.KEY_EVENT_TYPE, 1],
		[GrenadeNetModule.KEY_ATTACKER_ID, ""], [GrenadeNetModule.KEY_ATTACKER_ID, "x".repeat(IntentValidator.ENTITY_ID_MAX_LENGTH + 1)],
		[GrenadeNetModule.KEY_POSITION, [1, 0, 2]], [GrenadeNetModule.KEY_LANDING, Vector3(NAN, 0, 0)],
		[GrenadeNetModule.KEY_FUSE, -1.0], [GrenadeNetModule.KEY_FUSE, INF], ["more", 1],
	]:
		var bad: Dictionary = good.duplicate()
		bad[change[0]] = change[1]
		assert_false(GrenadeNetModule.is_event(bad), str(change))
	var short: Dictionary = good.duplicate()
	short.erase(GrenadeNetModule.KEY_FUSE)
	assert_false(GrenadeNetModule.is_event(short))
	assert_false(GrenadeNetModule.is_event(null))
