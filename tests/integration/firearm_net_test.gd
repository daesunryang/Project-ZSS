extends TestCase
## F-17: fire and reload intent RPCs and firearm event replication over real
## ENet (server + 2 clients): the server decides, the requester alone gets
## the result, every client gets the same events in the same order, the
## owner sees the gun's rounds, and manipulated / forged messages change
## nothing.

const WORLD: String = "firearm_net_test_world"
const MODULE_SCRIPT: String = "res://scripts/services/multiplayer/firearm_net_module.gd"
const NEVER: float = 1.0e9
## Yaw 0 faces -Z.
const AIM_MINUS_Z: float = 0.0
const GUN: String = "gun_net_test"
const SIGHT: String = "att_net_test"
const AMMO: String = "ammo_net_test"
const DAMAGE: float = 40.0
const RANGE_M: float = 30.0
const MAGAZINE: int = 6
const RELOAD_SEC: float = 0.2
const USES: int = 300
const ZOMBIE_HEALTH: float = 100.0
const ZOMBIE_AHEAD: Vector3 = Vector3(0.0, 0.0, -5.0)
const WAIT_MSEC: int = 5000
## Physics frames (server ticks) waited before asserting that nothing more
## arrived.
const SETTLE_TICKS: int = 20
const GENEROUS_RATE: float = 240.0
const GENEROUS_BURST: int = 240
## Shorter than a server tick: every tick may fire.
const SHORT_INTERVAL_SEC: float = 0.001
const LONG_INTERVAL_SEC: float = 1000.0
const FORGED_SEQUENCE: int = 999
const FORGED_REQUEST_ID: int = 77

var _cluster: NetTestCluster = null
var _net_settings: NetworkSettings = null
var _firearm_net: FirearmNetSettings = null
var _config: CompositionConfig = null
var _gun: FirearmDefinition = null
var _world: ServerWorld = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_net_settings = NetworkSettings.new()
	_net_settings.autosave_interval_sec = 0.0
	_firearm_net = FirearmNetSettings.new()
	# Out of the way unless a test is about the limiter.
	_firearm_net.fire_intent_rate_per_sec = GENEROUS_RATE
	_firearm_net.fire_intent_burst = GENEROUS_BURST
	_firearm_net.reload_intent_rate_per_sec = GENEROUS_RATE
	_firearm_net.reload_intent_burst = GENEROUS_BURST
	_gun = FirearmDefinition.new()
	_gun.firearm_id = GUN
	_gun.display_name = GUN
	_gun.ammo_item_id = AMMO
	_gun.base_damage = DAMAGE
	_gun.fire_interval_sec = SHORT_INTERVAL_SEC
	_gun.range_m = RANGE_M
	_gun.spread_deg = 0.0
	_gun.recoil = 0.0
	_gun.magazine_size = MAGAZINE
	_gun.reload_sec = RELOAD_SEC
	_gun.max_durability = USES
	_gun.noise_loudness = 0.0
	_gun.slots = PackedStringArray(["top"])
	_config = CompositionConfig.from_defaults()
	_config.gameplay = GameplaySettings.new()
	_config.clock = WorldClockSettings.new()
	_config.survival = SurvivalSettings.new()
	_config.survival.health_recovery_per_world_sec = 0.0
	_config.survival.wound_recovery_per_world_sec = 0.0
	_config.survival.respawn_delay_sec = NEVER
	_config.noise = NoiseSettings.new()
	_config.player_noise = PlayerNoiseSettings.new()
	_config.player_noise.footstep_loudness = 0.0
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
	# Exact damage, one gun. A catalog of its own: the shared one is cached.
	_config.catalog = ItemCatalog.load_directory()
	for row: Array in [[GUN, 1], [AMMO, 50], [SIGHT, 1]]:
		var definition: ItemDefinition = ItemDefinition.new()
		definition.definition_id = row[0]
		definition.display_name = row[0]
		definition.max_stack = row[1]
		_config.catalog.add(definition)
	_config.firearm = FirearmSettings.new()
	_config.firearm.damage_roll_min = 1.0
	_config.firearm.damage_roll_max = 1.0
	_config.firearms = FirearmCatalog.new()
	assert_eq(_config.firearms.add(_gun), OK, "test setup: the gun definition")
	var sight: AttachmentDefinition = AttachmentDefinition.new()
	sight.attachment_id = SIGHT
	sight.slot = "top"
	sight.fits = PackedStringArray(["pistol"])
	sight.fit_sec = RELOAD_SEC
	assert_eq(_config.firearms.add_attachment(sight), OK, "test setup: the attachment definition")
	_config.firearm_net = _firearm_net
	_cluster = NetTestCluster.new(tree, _net_settings, _config)
	_world = null


func after_each() -> void:
	Engine.print_error_messages = true
	await _cluster.shutdown()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _start_server() -> bool:
	_world = ServerComposition.create_world(WORLD, _config)
	if _world == null:
		return false
	_world.seed_new_world(DevWorldSeed.new())
	return _cluster.start_server(_world, null) == OK


## Starts the server and joins "alice" and "bob". Empty on failure.
func _start_with_two_clients() -> Array[NetworkService]:
	var joined: Array[NetworkService] = []
	if not _start_server():
		fail("server did not start")
		return joined
	var a: NetworkService = await _cluster.join_client("alice")
	var b: NetworkService = await _cluster.join_client("bob")
	if a == null or b == null:
		fail("clients did not join")
		return joined
	joined.append(a)
	joined.append(b)
	return joined


func _module(service: NetworkService) -> FirearmNetModule:
	return service.get_module(FirearmNetModule.MODULE_NAME) as FirearmNetModule


func _firearms() -> FirearmService:
	return _world.get_system(FirearmService.SYSTEM_ID) as FirearmService


func _zombies() -> ZombieService:
	return _world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _spawn(position: Vector3) -> String:
	return str(_zombies().spawn_zombie(_world, position).event.get("zombie_id", ""))


func _health(zombie_id: String) -> float:
	return _zombies().get_zombie(zombie_id).health


## Server side: the player gets a gun with `rounds` loaded and `spare`
## rounds of ammunition. Returns the gun's item id.
func _arm(player_id: String, rounds: int, spare: int = 0) -> String:
	var player: PlayerState = _world.get_player(player_id)
	var gun_id: String = _world.inventory.spawn_world_item(GUN, 1, _world.cell_id_at(player.position), player.position)
	assert_true(_world.try_pickup(player_id, gun_id).ok, "test setup: the gun")
	if rounds > 0:
		assert_true(_world.inventory.set_item_firearm_state(player.inventory_id, gun_id, rounds, 1.0).ok, "test setup: rounds")
	if spare > 0:
		var ammo_id: String = _world.inventory.spawn_world_item(AMMO, spare, _world.cell_id_at(player.position), player.position)
		assert_true(_world.try_pickup(player_id, ammo_id).ok, "test setup: ammunition")
	return gun_id


## The rounds the client believes are in the gun (-1 = it does not have it).
func _mirrored_rounds(client: NetworkService, item_id: String) -> int:
	var entry: Dictionary = client.client_state.get_inventory_item(item_id)
	return -1 if entry.is_empty() else int(entry.get(ItemInstance.KEY_LOADED_ROUNDS, 0))


## Rows [kind, request_id, ok, reason] of every result signal of `service`.
func _results_of(service: NetworkService) -> Array[Array]:
	var rows: Array[Array] = []
	_module(service).fire_result.connect(func(request_id: int, ok: bool, reason: String) -> void: rows.append(["fire", request_id, ok, reason]))
	_module(service).reload_result.connect(func(request_id: int, ok: bool, reason: String) -> void: rows.append(["reload", request_id, ok, reason]))
	_module(service).fit_result.connect(func(request_id: int, ok: bool, reason: String) -> void: rows.append(["fit", request_id, ok, reason]))
	return rows


## Every event signal of `service`, in arrival order.
func _events_of(service: NetworkService) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	_module(service).firearm_event.connect(func(event: Dictionary) -> void: rows.append(event))
	return rows


func _wait(condition: Callable, timeout_msec: int = WAIT_MSEC) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(timeout_msec)
	while Engine.get_physics_frames() < last_tick:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


## Lets the server run some ticks so anything still in flight arrives.
func _settle() -> void:
	for tick: int in range(SETTLE_TICKS):
		await tree.physics_frame


func _column(events: Array[Dictionary], key: String) -> Array:
	var values: Array = []
	for event: Dictionary in events:
		values.append(event.get(key, null))
	return values


## A well-formed public shot event, as the server would broadcast it.
func _public_shot(sequence: int) -> Dictionary:
	return {
		ClientFirearmState.KEY_SEQUENCE: sequence,
		ClientFirearmState.KEY_EVENT_TYPE: ClientFirearmState.EVENT_SHOT,
		ClientFirearmState.KEY_ATTACKER_ID: "player_000001",
		ClientFirearmState.KEY_FIREARM_ID: GUN,
		ClientFirearmState.KEY_POSITION: Vector3(1.0, 0.0, 2.0),
		ClientFirearmState.KEY_WORLD_TIME: 12.5,
		ClientFirearmState.KEY_AIM_YAW: 0.5,
		ClientFirearmState.KEY_PELLETS: [{
			ClientFirearmState.PELLET_END: Vector2(1.0, -3.0),
			ClientFirearmState.PELLET_TARGET_ID: "zombie_000002",
			ClientFirearmState.PELLET_TARGET_DIED: false,
			ClientFirearmState.PELLET_DAMAGE: 8.0,
		}],
		ClientFirearmState.KEY_EMPTIED: true,
	}


func _public_reload(sequence: int) -> Dictionary:
	return {
		ClientFirearmState.KEY_SEQUENCE: sequence,
		ClientFirearmState.KEY_EVENT_TYPE: ClientFirearmState.EVENT_RELOAD_STARTED,
		ClientFirearmState.KEY_ATTACKER_ID: "player_000001",
		ClientFirearmState.KEY_FIREARM_ID: GUN,
		ClientFirearmState.KEY_POSITION: Vector3(1.0, 0.0, 2.0),
		ClientFirearmState.KEY_WORLD_TIME: 12.5,
		ClientFirearmState.KEY_DURATION: 2.0,
		ClientFirearmState.KEY_EMPTIED: false,
		ClientFirearmState.KEY_ROUNDS: 3,
	}


# ------------------------------------------------------------ 1. reload, then fire

func test_reload_then_fire_reaches_both_clients_and_the_owner_sees_the_rounds() -> void:
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var b: NetworkService = clients[1]
	var alice_id: String = a.client_state.local_player_id
	var gun_id: String = _arm(alice_id, 0, MAGAZINE + 2)
	var zombie_id: String = _spawn(_world.get_player(alice_id).position + ZOMBIE_AHEAD)
	var a_results: Array[Array] = _results_of(a)
	var b_results: Array[Array] = _results_of(b)
	var a_events: Array[Dictionary] = _events_of(a)
	var b_events: Array[Dictionary] = _events_of(b)

	var reload_id: int = _module(a).request_reload(gun_id)
	assert_true(reload_id > 0, "a joined client gets a request id")
	var reloaded: bool = await _wait(func() -> bool: return a_events.size() == 2 and b_events.size() == 2 and _mirrored_rounds(a, gun_id) == MAGAZINE)
	assert_true(reloaded, "reload started and ended for both, alice sees a full magazine (events %d/%d, rounds %d)" % [a_events.size(), b_events.size(), _mirrored_rounds(a, gun_id)])
	if not reloaded:
		return
	assert_eq(a_results, [["reload", reload_id, true, ""]], "the requester gets one success result")
	assert_eq(_column(a_events, ClientFirearmState.KEY_EVENT_TYPE), [FirearmService.EVENT_RELOAD_STARTED, FirearmService.EVENT_RELOADED])
	assert_eq(a_events[0][ClientFirearmState.KEY_DURATION], RELOAD_SEC, "the client knows how long it takes")
	assert_eq([a_events[0][ClientFirearmState.KEY_EMPTIED], a_events[0][ClientFirearmState.KEY_ROUNDS]], [true, MAGAZINE], "that the gun was empty, and how many go in")
	assert_eq(_world.inventory.get_item(gun_id).loaded_rounds, MAGAZINE, "the server loaded the gun")
	assert_false(b.client_state.has_inventory_item(gun_id), "bob is told nothing about alice's gun")

	var fire_id: int = _module(a).request_fire(AIM_MINUS_Z, gun_id)
	var done: bool = await _wait(func() -> bool: return a_results.size() == 2 and a_events.size() == 3 and b_events.size() == 3 and _mirrored_rounds(a, gun_id) == MAGAZINE - 1)
	assert_true(done, "the shot arrived (results %d, events %d/%d)" % [a_results.size(), a_events.size(), b_events.size()])
	if not done:
		return
	await _settle()

	assert_eq(_health(zombie_id), ZOMBIE_HEALTH - DAMAGE, "the server's zombie lost health")
	assert_eq(a_results[1], ["fire", fire_id, true, ""])
	assert_eq(b_results.size(), 0, "the other client never gets the requester's results")
	assert_eq(a_events, b_events, "both clients received the same events in the same order")
	assert_eq(_module(_cluster.server).recent_events(), a_events, "... and they are what the server broadcast")
	assert_eq(_module(a).recent_events(), a_events, "client mirror")
	assert_eq(_module(b).last_event_sequence(), 3)
	# The whole payload of the shot, decided from server state.
	var shot: Dictionary = a_events[2]
	var world_time: Variant = shot.get(ClientFirearmState.KEY_WORLD_TIME, null)
	assert_true(typeof(world_time) == TYPE_FLOAT and float(world_time) >= 0.0 and float(world_time) <= _world.clock.world_time_sec, "world_time is the server clock")
	var origin: Vector3 = _world.get_player(alice_id).position
	assert_eq(shot, {
		ClientFirearmState.KEY_SEQUENCE: 3,
		ClientFirearmState.KEY_EVENT_TYPE: FirearmService.EVENT_SHOT,
		ClientFirearmState.KEY_ATTACKER_ID: alice_id,
		ClientFirearmState.KEY_FIREARM_ID: GUN,
		ClientFirearmState.KEY_POSITION: origin,
		ClientFirearmState.KEY_WORLD_TIME: world_time,
		ClientFirearmState.KEY_EMPTIED: false,
		ClientFirearmState.KEY_AIM_YAW: AIM_MINUS_Z,
		ClientFirearmState.KEY_PELLETS: [{
			ClientFirearmState.PELLET_END: shot[ClientFirearmState.KEY_PELLETS][0][ClientFirearmState.PELLET_END],
			ClientFirearmState.PELLET_TARGET_ID: zombie_id,
			ClientFirearmState.PELLET_TARGET_DIED: false,
			ClientFirearmState.PELLET_DAMAGE: DAMAGE,
		}],
	}, "no item id, rounds or wear in the public event")
	var end: Vector2 = shot[ClientFirearmState.KEY_PELLETS][0][ClientFirearmState.PELLET_END]
	assert_true(end.is_equal_approx(Vector2(origin.x, origin.z + ZOMBIE_AHEAD.z + _config.firearm.target_radius_m)), "the pellet ends at the zombie: %s" % str(end))
	assert_eq(_gun.uses_left(float(a.client_state.get_inventory_item(gun_id)["condition"])), USES - 1, "alice sees the wear")
	assert_eq(_firearms().drain_events().size(), 0, "the module is the consumer of the firearm event queue")


# ------------------------------------------------------------ 2. refusals

func test_an_attachment_and_who_aims_reach_both_clients() -> void:
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var b: NetworkService = clients[1]
	var alice_id: String = a.client_state.local_player_id
	var alice: PlayerState = _world.get_player(alice_id)
	var gun_id: String = _arm(alice_id, 0)
	assert_true(_world.inventory.add_items(alice.inventory_id, {SIGHT: 1}).ok)
	var sight_id: String = ""
	for item: ItemInstance in _world.inventory.items_in_inventory(alice.inventory_id):
		sight_id = item.item_instance_id if item.definition_id == SIGHT else sight_id
	assert_true(await _wait(func() -> bool: return a.client_state.has_inventory_item(sight_id)), "what a rule puts into the inventory reaches its owner")
	assert_false(b.client_state.has_inventory_item(sight_id))
	var a_results: Array[Array] = _results_of(a)
	var b_events: Array[Dictionary] = _events_of(b)
	var fit_id: int = _module(a).request_fit(sight_id, gun_id)
	assert_true(await _wait(func() -> bool: return b_events.size() == 2 and not a.client_state.has_inventory_item(sight_id)), "bob saw it happen: %d" % b_events.size())
	assert_eq(a_results, [["fit", fit_id, true, ""]])
	assert_eq(_column(b_events, ClientFirearmState.KEY_EVENT_TYPE), [ClientFirearmState.EVENT_FIT_STARTED, ClientFirearmState.EVENT_FITTED])
	assert_eq(_column(b_events, ItemInstance.KEY_ATTACHMENTS), [null, [SIGHT]])
	assert_eq(_column(b_events, ClientFirearmState.KEY_ATTACHMENT_ID), [SIGHT, null])
	assert_eq(a.client_state.get_inventory_item(gun_id).get(ItemInstance.KEY_ATTACHMENTS), [SIGHT], "the owner's own row")
	# Aiming.
	_module(a).request_aim(true, gun_id)
	assert_true(await _wait(func() -> bool: return b_events.size() >= 3))
	assert_eq(b_events[2][ClientFirearmState.KEY_EVENT_TYPE], ClientFirearmState.EVENT_AIMED)
	assert_eq(b_events[2][ClientFirearmState.KEY_ATTACKER_ID], alice_id)
	assert_eq(b_events[2][ItemInstance.KEY_ATTACHMENTS], [SIGHT])
	assert_eq(b_events[2][ClientFirearmState.KEY_EMPTIED], true)
	_module(a).request_aim(false, "")
	assert_true(await _wait(func() -> bool: return b_events[b_events.size() - 1][ClientFirearmState.KEY_EVENT_TYPE] == ClientFirearmState.EVENT_LOWERED))
	# The gun chosen: it comes off again.
	_module(a).request_fit(gun_id, "")
	assert_true(await _wait(func() -> bool: return not a.client_state.get_inventory_item(gun_id).has(ItemInstance.KEY_ATTACHMENTS)))
	assert_true(await _wait(func() -> bool: return a.client_state.inventory.size() == alice_item_count(alice)), "the owner has it back")
	var refused_id: int = _module(a).request_fit(gun_id, "")
	assert_true(await _wait(func() -> bool: return a_results.size() == 3))
	assert_eq(a_results[2], ["fit", refused_id, false, FirearmService.REASON_NOTHING_FITTED])


func alice_item_count(player: PlayerState) -> int:
	return _world.inventory.items_in_inventory(player.inventory_id).size()


func test_refused_requests_are_answered_with_the_reason_and_make_no_events() -> void:
	_gun.fire_interval_sec = LONG_INTERVAL_SEC
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var b: NetworkService = clients[1]
	var alice_id: String = a.client_state.local_player_id
	var gun_id: String = _arm(alice_id, 2)
	var zombie_id: String = _spawn(_world.get_player(alice_id).position + ZOMBIE_AHEAD)
	var a_results: Array[Array] = _results_of(a)
	var b_results: Array[Array] = _results_of(b)
	var a_events: Array[Dictionary] = _events_of(a)
	var b_events: Array[Dictionary] = _events_of(b)

	var first: int = _module(a).request_fire(AIM_MINUS_Z)
	var second: int = _module(a).request_fire(AIM_MINUS_Z)
	var third: int = _module(a).request_reload()
	var fourth: int = _module(a).request_fire(AIM_MINUS_Z, "item_999999")
	# Bob carries no gun.
	var fifth: int = _module(b).request_fire(AIM_MINUS_Z)
	var sixth: int = _module(b).request_reload(gun_id)
	assert_true(await _wait(func() -> bool: return a_results.size() == 4 and b_results.size() == 2), "every request was answered (%d, %d)" % [a_results.size(), b_results.size()])
	await _settle()
	assert_eq(a_results, [
		["fire", first, true, ""],
		["fire", second, false, FirearmService.REASON_ON_COOLDOWN],
		["reload", third, false, FirearmService.REASON_NO_AMMO],
		["fire", fourth, false, FirearmService.REASON_NO_FIREARM],
	])
	assert_eq(b_results, [
		["fire", fifth, false, FirearmService.REASON_NO_FIREARM],
		["reload", sixth, false, FirearmService.REASON_NO_FIREARM],
	], "another player's gun is no gun of mine")
	assert_eq(a_events.size(), 1, "only the accepted shot produced an event")
	assert_eq(b_events, a_events)
	assert_eq(_health(zombie_id), ZOMBIE_HEALTH - DAMAGE, "only the accepted shot did damage")
	assert_eq(_world.inventory.get_item(gun_id).loaded_rounds, 1, "and spent a round")
	assert_eq(_cluster.server.rejected_intent_count(FirearmService.REASON_NO_FIREARM), 3)
	assert_eq(_cluster.server.rejected_intent_count(), 5, "every refusal is counted")


# ------------------------------------------------------------ 3. manipulated requests

func test_manipulated_requests_are_rejected_and_change_nothing() -> void:
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var b: NetworkService = clients[1]
	var alice_id: String = a.client_state.local_player_id
	var gun_id: String = _arm(alice_id, 2, 4)
	var zombie_id: String = _spawn(_world.get_player(alice_id).position + ZOMBIE_AHEAD)
	var a_results: Array[Array] = _results_of(a)
	var a_events: Array[Dictionary] = _events_of(a)
	var b_events: Array[Dictionary] = _events_of(b)
	var document: Dictionary = _firearms().to_world_document()
	var bad_type: String = IntentValidator.REASON_BAD_TYPE
	var bad_yaw: String = FirearmService.REASON_BAD_AIM_YAW
	var long_id: String = "x".repeat(IntentValidator.ENTITY_ID_MAX_LENGTH + 1)
	# [request_id, aim_yaw, item id, expected reason]
	var fire_cases: Array[Array] = [
		[1, "0.0", "", bad_type],
		[2, 0, "", bad_type],
		["3", AIM_MINUS_Z, "", bad_type],
		[4, Vector2(1.0, 0.0), "", bad_type],
		[5, null, "", bad_type],
		[6.5, AIM_MINUS_Z, "", bad_type],
		[7, AIM_MINUS_Z, 12, bad_type],
		[8, AIM_MINUS_Z, null, bad_type],
		[9, AIM_MINUS_Z, {"player_id": "player_000002"}, bad_type],
		[10, NAN, "", bad_yaw],
		[11, INF, "", bad_yaw],
		[12, 100.0, "", bad_yaw],
		[13, AIM_MINUS_Z, long_id, IntentValidator.REASON_BAD_ITEM_ID],
		[-1, AIM_MINUS_Z, "", IntentValidator.REASON_BAD_SEQUENCE],
	]
	# [request_id, item id, expected reason]
	var reload_cases: Array[Array] = [
		["20", "", bad_type],
		[21, 5, bad_type],
		[22, null, bad_type],
		[23, [gun_id], bad_type],
		[24, long_id, IntentValidator.REASON_BAD_ITEM_ID],
		[-2, "", IntentValidator.REASON_BAD_SEQUENCE],
	]
	var expected_counts: Dictionary[String, int] = {}
	var expected_results: Array[Array] = []
	for case: Array in fire_cases:
		expected_counts[case[3]] = expected_counts.get(case[3], 0) + 1
		# Only a usable request id can be answered.
		if typeof(case[0]) == TYPE_INT and int(case[0]) >= 0:
			expected_results.append(["fire", case[0], false, case[3]])
		_module(a).send_raw_fire_request(case[0], case[1], case[2])
	for case: Array in reload_cases:
		expected_counts[case[2]] = expected_counts.get(case[2], 0) + 1
		if typeof(case[0]) == TYPE_INT and int(case[0]) >= 0:
			expected_results.append(["reload", case[0], false, case[2]])
		_module(a).send_raw_reload_request(case[0], case[1])
	var total: int = fire_cases.size() + reload_cases.size()
	var counted: bool = await _wait(func() -> bool: return _cluster.server.rejected_intent_count() >= total and a_results.size() >= expected_results.size())
	assert_true(counted, "every manipulated request was seen (%d of %d)" % [_cluster.server.rejected_intent_count(), total])
	await _settle()

	assert_eq(_cluster.server.rejected_intent_count(), total, "rejection counter")
	for reason: String in expected_counts:
		assert_eq(_cluster.server.rejected_intent_count(reason), expected_counts[reason], "rejections for " + reason)
	assert_eq(a_results, expected_results, "the requester is told why (when the request id is usable)")
	assert_eq(_health(zombie_id), ZOMBIE_HEALTH, "no damage")
	assert_eq(_world.inventory.get_item(gun_id).loaded_rounds, 2, "no round spent or loaded")
	assert_eq(_world.inventory.get_item(gun_id).condition, 1.0, "no wear")
	assert_false(_firearms().is_reloading(alice_id), "no reload started")
	assert_eq(_firearms().to_world_document(), document, "firearm state (RNG) untouched")
	assert_eq(a_events.size() + b_events.size(), 0, "no event reached a client")
	assert_eq(_module(_cluster.server).recent_events().size(), 0, "no event was broadcast")
	# The path itself works: a clean request from the same peer is accepted.
	var request_id: int = _module(a).request_fire(AIM_MINUS_Z)
	assert_true(await _wait(func() -> bool: return a_events.size() == 1 and b_events.size() == 1), "a valid request still goes through")
	assert_eq(a_results[a_results.size() - 1], ["fire", request_id, true, ""])
	assert_eq(_health(zombie_id), ZOMBIE_HEALTH - DAMAGE)


func test_requests_before_join_are_rejected() -> void:
	assert_true(_start_server(), "server started")
	var stranger: NetworkService = _cluster.add_client("mallory", false)
	var results: Array[Array] = _results_of(stranger)
	var events: Array[Dictionary] = _events_of(stranger)
	var connected: bool = await _wait(func() -> bool: return stranger.multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	assert_true(connected, "transport connected (no join request sent)")
	if not connected:
		return
	assert_eq(_module(stranger).request_fire(AIM_MINUS_Z), FirearmNetModule.NO_REQUEST, "the client API sends nothing before the join")
	assert_eq(_module(stranger).request_reload(), FirearmNetModule.NO_REQUEST)
	_module(stranger).send_raw_fire_request(1, AIM_MINUS_Z, "")
	_module(stranger).send_raw_reload_request(2, "")
	var rejected: bool = await _wait(func() -> bool: return _cluster.server.rejected_intent_count(NetworkService.NOT_JOINED) == 2)
	assert_true(rejected, "the server refused the requests of a peer that has not joined")
	await _settle()
	assert_eq(_cluster.server.rejected_intent_count(), 2, "exactly the raw requests reached the server")
	assert_eq(results.size() + events.size(), 0, "an unjoined peer is told nothing")
	assert_eq(_module(_cluster.server).recent_events().size(), 0)
	assert_eq(_world.online_player_ids().size(), 0)


func test_request_floods_are_rate_limited_per_peer() -> void:
	const BURST: int = 2
	const FLOOD: int = 6
	# One new token every 100 seconds: only the burst passes within the test.
	_firearm_net.fire_intent_rate_per_sec = 0.01
	_firearm_net.fire_intent_burst = BURST
	_firearm_net.reload_intent_rate_per_sec = 0.01
	_firearm_net.reload_intent_burst = 1
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var b: NetworkService = clients[1]
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	var gun_id: String = _arm(alice_id, MAGAZINE)
	_arm(bob_id, MAGAZINE)
	var a_results: Array[Array] = _results_of(a)
	var b_results: Array[Array] = _results_of(b)
	var a_events: Array[Dictionary] = _events_of(a)
	for index: int in range(FLOOD):
		_module(a).request_fire(AIM_MINUS_Z)
	# The reload bucket is its own: two requests, one passes the limiter
	# (and is refused by the rule: the magazine is not empty but no ammo).
	_module(a).request_reload()
	_module(a).request_reload()
	assert_true(await _wait(func() -> bool: return a_results.size() == FLOOD + 2), "every request was answered (%d)" % a_results.size())
	await _settle()
	# What passes the limiter meets the rules: requests of one tick after the
	# first are inside the gun's interval.
	var accepted: int = 0
	var limited: Dictionary[String, int] = {"fire": 0, "reload": 0}
	var ruled: Dictionary[String, int] = {"fire": 0, "reload": 0}
	for row: Array in a_results:
		if row[2]:
			accepted += 1
		elif row[3] == NetworkService.RATE_LIMITED:
			limited[row[0]] += 1
		else:
			ruled[row[0]] += 1
	assert_true(accepted >= 1, "the first shot is accepted")
	assert_eq(accepted + ruled["fire"], BURST, "only the burst reaches the rules")
	assert_eq(limited["fire"], FLOOD - BURST, "the rest is refused as rate_limited")
	assert_eq([ruled["reload"], limited["reload"]], [1, 1], "the reload limiter counts on its own")
	assert_eq(_cluster.server.rejected_intent_count(NetworkService.RATE_LIMITED), FLOOD - BURST + 1, "rejection counter")
	assert_eq(a_events.size(), accepted, "refused requests make no events")
	assert_eq(_world.inventory.get_item(gun_id).loaded_rounds, MAGAZINE - accepted, "refused requests spend no rounds")
	# The bucket is per peer: bob is not limited by alice's flood.
	var request_id: int = _module(b).request_fire(AIM_MINUS_Z)
	assert_true(await _wait(func() -> bool: return b_results.size() == 1), "bob was answered")
	assert_eq(b_results, [["fire", request_id, true, ""]])


# ------------------------------------------------------------ 4. forged server messages

func test_server_only_rpcs_sent_by_a_client_are_ignored() -> void:
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var b: NetworkService = clients[1]
	var alice_id: String = a.client_state.local_player_id
	var gun_id: String = _arm(alice_id, MAGAZINE)
	var server_results: Array[Array] = _results_of(_cluster.server)
	var server_events: Array[Dictionary] = _events_of(_cluster.server)
	var a_events: Array[Dictionary] = _events_of(a)
	var b_results: Array[Array] = _results_of(b)
	var b_events: Array[Dictionary] = _events_of(b)
	_module(a).request_fire(AIM_MINUS_Z)
	assert_true(await _wait(func() -> bool: return a_events.size() == 1 and b_events.size() == 1), "one real event first")
	var real_events: Array[Dictionary] = _module(_cluster.server).recent_events()
	var forged: Dictionary = _public_shot(FORGED_SEQUENCE)
	var b_peer: int = b.multiplayer.get_unique_id()

	# Real ENet path. The engine refuses these (the sender is not the
	# authority; clients cannot reach each other) and reports each refusal as
	# an engine error, which is the expected outcome here, so error printing
	# is off for exactly this block (tools/run_tests.sh fails on any error line).
	Engine.print_error_messages = false
	for peer_id: int in [NetworkService.SERVER_PEER_ID, b_peer]:
		_module(a)._rpc_fire_result.rpc_id(peer_id, FORGED_REQUEST_ID, true, "")
		_module(a)._rpc_reload_result.rpc_id(peer_id, FORGED_REQUEST_ID, true, "")
		_module(a)._rpc_fit_result.rpc_id(peer_id, FORGED_REQUEST_ID, true, "")
		_module(a)._rpc_firearm_events.rpc_id(peer_id, [forged])
	await _settle()
	Engine.print_error_messages = true

	# Script-level guard, independent of the engine: a handler that is not
	# running an RPC sent by the server does nothing (sender id 0 here).
	for service: NetworkService in [b, _cluster.server]:
		_module(service)._rpc_fire_result(FORGED_REQUEST_ID, true, "")
		_module(service)._rpc_reload_result(FORGED_REQUEST_ID, true, "")
		_module(service)._rpc_fit_result(FORGED_REQUEST_ID, true, "")
		_module(service)._rpc_firearm_events([forged])
	# ... and a client never acts on a request addressed to it.
	_module(b)._rpc_request_fire(FORGED_REQUEST_ID, AIM_MINUS_Z, "")
	_module(b)._rpc_request_reload(FORGED_REQUEST_ID, "")
	_module(b)._rpc_request_fit(FORGED_REQUEST_ID, gun_id, "")
	_module(b)._rpc_request_aim(FORGED_REQUEST_ID, true, "")
	await _settle()

	assert_eq(b_results.size(), 0, "bob received no forged result")
	assert_eq(b_events.size(), 1, "bob received no forged event")
	assert_eq(_module(b).recent_events(), real_events, "bob's mirror is untouched")
	assert_eq(_module(b).last_event_sequence(), 1)
	assert_eq(server_results.size() + server_events.size(), 0, "the server never handles client-bound messages")
	assert_eq(_module(_cluster.server).recent_events(), real_events, "the server's broadcast record is untouched")
	assert_eq(_world.inventory.get_item(gun_id).loaded_rounds, MAGAZINE - 1, "no extra shot")
	# Alice is still a normal client afterwards.
	_module(a).request_fire(AIM_MINUS_Z)
	assert_true(await _wait(func() -> bool: return a_events.size() == 2 and b_events.size() == 2), "real events still flow")
	assert_eq(_column(b_events, ClientFirearmState.KEY_SEQUENCE), [1, 2])


# ------------------------------------------------------------ 5. impersonation

func test_a_request_cannot_name_another_player() -> void:
	# The contract: a request id, the aim and which of MY guns. Nothing else.
	var script: GDScript = load(MODULE_SCRIPT) as GDScript
	var arguments: Dictionary[String, Array] = {}
	for method: Dictionary in script.get_script_method_list():
		var names: Array = []
		for argument: Dictionary in method["args"]:
			names.append(str(argument["name"]))
		arguments[str(method["name"])] = names
	assert_eq(arguments.get("_rpc_request_fire", []), ["request_id", "aim_yaw", "item_instance_id"], "no player, position, target or damage argument")
	assert_eq(arguments.get("_rpc_request_reload", []), ["request_id", "item_instance_id"])

	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var b: NetworkService = clients[1]
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	var alice_gun: String = _arm(alice_id, MAGAZINE)
	var bob_gun: String = _arm(bob_id, MAGAZINE)
	var a_results: Array[Array] = _results_of(a)
	var a_events: Array[Dictionary] = _events_of(a)

	# Naming bob's gun does not fire it.
	var stolen: int = _module(a).request_fire(AIM_MINUS_Z, bob_gun)
	var own: int = _module(a).request_fire(AIM_MINUS_Z)
	assert_true(await _wait(func() -> bool: return a_results.size() == 2 and a_events.size() == 1), "both answered")
	assert_eq(a_results, [["fire", stolen, false, FirearmService.REASON_NO_FIREARM], ["fire", own, true, ""]])
	if a_events.is_empty():
		return
	assert_eq(a_events[0][ClientFirearmState.KEY_ATTACKER_ID], alice_id, "the shooter is the sending peer's player")
	assert_eq(a_events[0][ClientFirearmState.KEY_POSITION], _world.get_player(alice_id).position)
	assert_eq(_world.inventory.get_item(bob_gun).loaded_rounds, MAGAZINE, "bob's gun was not fired")
	assert_eq(_world.inventory.get_item(alice_gun).loaded_rounds, MAGAZINE - 1)

	# Smuggling a player id as an extra argument does not reach the handler
	# (the engine reports the argument mismatch as an error: expected here).
	Engine.print_error_messages = false
	_module(a)._rpc_request_fire.rpc_id(NetworkService.SERVER_PEER_ID, FORGED_REQUEST_ID, AIM_MINUS_Z, "", bob_id)
	_module(a)._rpc_request_reload.rpc_id(NetworkService.SERVER_PEER_ID, FORGED_REQUEST_ID, "", bob_id)
	await _settle()
	Engine.print_error_messages = true
	assert_eq(a_events.size(), 1, "no shot for the smuggled request")
	assert_eq(a_results.size(), 2, "no answer for the smuggled request")
	assert_eq(_world.inventory.get_item(bob_gun).loaded_rounds, MAGAZINE)
	assert_eq(_firearms().cooldown_remaining(bob_id), 0.0)


# ------------------------------------------------------------ late join, batching

func test_a_late_joiner_starts_after_the_events_already_sent_and_batches_keep_their_order() -> void:
	_firearm_net.max_events_per_message = 1
	_firearm_net.broadcast_damage_numbers = false
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var b: NetworkService = clients[1]
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	_arm(alice_id, MAGAZINE)
	_arm(bob_id, MAGAZINE)
	_spawn(_world.get_player(alice_id).position + ZOMBIE_AHEAD)
	var b_events: Array[Dictionary] = _events_of(b)
	_module(a).request_fire(AIM_MINUS_Z)
	assert_true(await _wait(func() -> bool: return b_events.size() == 1), "first event replicated")
	var c: NetworkService = await _cluster.join_client("carol")
	assert_not_null(c, "carol joined")
	if c == null:
		return
	var c_events: Array[Dictionary] = _events_of(c)
	assert_eq(_module(c).recent_events().size(), 0, "past events are not replayed")
	assert_eq(_module(c).last_event_sequence(), 1, "the join snapshot carries the event baseline")
	# Both shots land in the queue between two server ticks (server-side
	# calls, not requests), so one tick has to send two messages.
	var aims: Array = [1.0, 1.1]
	assert_true(_firearms().request_fire(_world, alice_id, aims[0], "").ok, "test setup: alice's shot")
	assert_true(_firearms().request_fire(_world, bob_id, aims[1], "").ok, "test setup: bob's shot")
	var done: bool = await _wait(func() -> bool: return b_events.size() == 3 and c_events.size() == 2)
	assert_true(done, "every event arrived (%d/%d)" % [b_events.size(), c_events.size()])
	await _settle()
	assert_eq(c_events, b_events.slice(1), "the late joiner gets the same events as the others")
	assert_eq(_column(c_events, ClientFirearmState.KEY_SEQUENCE), [2, 3])
	assert_eq(_column(c_events, ClientFirearmState.KEY_AIM_YAW), aims, "the order the server decided them")
	assert_eq(_column(c_events, ClientFirearmState.KEY_ATTACKER_ID), [alice_id, bob_id])
	for event: Dictionary in b_events:
		for pellet: Dictionary in event[ClientFirearmState.KEY_PELLETS]:
			assert_false(pellet.has(ClientFirearmState.PELLET_DAMAGE), "damage numbers are withheld from every client by the setting")
	assert_eq(_module(b).rejected_event_count + _module(c).rejected_event_count, 0)


# ------------------------------------------------------------ client-side validation

func test_a_client_drops_malformed_messages_even_from_the_server() -> void:
	var clients: Array[NetworkService] = await _start_with_two_clients()
	if clients.is_empty():
		return
	var a: NetworkService = clients[0]
	var server_module: FirearmNetModule = _module(_cluster.server)
	var a_peer: int = a.multiplayer.get_unique_id()
	var a_results: Array[Array] = _results_of(a)
	var a_events: Array[Dictionary] = _events_of(a)
	var bad_yaw: Dictionary = _public_shot(11)
	bad_yaw[ClientFirearmState.KEY_AIM_YAW] = NAN
	var oversized: Array = []
	for index: int in range(FirearmNetModule.MAX_EVENTS_PER_MESSAGE + 1):
		oversized.append(_public_shot(100 + index))
	# A server of another build (or a bug) sending what this client cannot use.
	server_module._rpc_firearm_events.rpc_id(a_peer, "not a list")
	server_module._rpc_firearm_events.rpc_id(a_peer, oversized)
	server_module._rpc_firearm_events.rpc_id(a_peer, ["junk", bad_yaw, _public_shot(10), _public_shot(10), 7, _public_reload(12)])
	server_module._rpc_fire_result.rpc_id(a_peer, "1", true, "")
	server_module._rpc_fire_result.rpc_id(a_peer, 1, "yes", "")
	server_module._rpc_fire_result.rpc_id(a_peer, 2, true, FirearmService.REASON_ON_COOLDOWN)
	server_module._rpc_reload_result.rpc_id(a_peer, 3, false, "")
	server_module._rpc_reload_result.rpc_id(a_peer, -4, false, FirearmService.REASON_NO_AMMO)
	server_module._rpc_fire_result.rpc_id(a_peer, 5, false, "x".repeat(FirearmNetModule.REASON_MAX_LENGTH + 1))
	server_module._rpc_reload_result.rpc_id(a_peer, 6, false, FirearmService.REASON_NO_AMMO)
	assert_true(await _wait(func() -> bool: return a_results.size() >= 1), "the well-formed result arrived last")
	await _settle()
	assert_eq(a_results, [["reload", 6, false, FirearmService.REASON_NO_AMMO]], "only the well-formed result is passed on")
	assert_eq(a_events, [_public_shot(10), _public_reload(12)], "only the well-formed, new events are passed on")
	assert_eq(_module(a).last_event_sequence(), 12)
	# "not a list", the oversized message, "junk", the NaN yaw, the repeated sequence, 7.
	assert_eq(_module(a).rejected_event_count, 6, "every dropped payload is counted")


# ------------------------------------------------------------ rules (no network)

func test_default_settings_and_composition() -> void:
	assert_true(ResourceLoader.exists(FirearmNetSettings.DEFAULT_PATH), "default settings resource is shipped")
	var settings: FirearmNetSettings = FirearmNetSettings.load_or_default()
	assert_eq(settings.validate().size(), 0, "; ".join(settings.validate()))
	var config: CompositionConfig = CompositionConfig.from_defaults()
	assert_not_null(config.firearm_net)
	assert_eq(config.validate().size(), 0, "; ".join(config.validate()))
	# The fastest shipped gun must not be throttled by the limiter.
	for firearm_id: String in config.firearms.firearm_ids():
		var gun: FirearmDefinition = config.firearms.get_definition(firearm_id)
		assert_true(1.0 / gun.fire_interval_sec <= settings.fire_intent_rate_per_sec, "the limiter lets %s fire at its rate" % firearm_id)
	var broken: FirearmNetSettings = FirearmNetSettings.new()
	broken.fire_intent_rate_per_sec = 0.0
	broken.max_events_per_message = FirearmNetModule.MAX_EVENTS_PER_MESSAGE + 1
	assert_eq(broken.validate().size(), 2, "; ".join(broken.validate()))
	config.firearm_net = broken
	assert_true(config.validate().size() > 0, "composition validation covers the firearm network settings")
	config.firearm_net = null
	assert_true(config.validate().size() > 0, "a missing settings object is reported")

	var service: NetworkService = NetworkService.new()
	assert_eq(ServerComposition.install_net_modules(service, CompositionConfig.from_defaults()), OK)
	var module: FirearmNetModule = service.get_module(FirearmNetModule.MODULE_NAME) as FirearmNetModule
	assert_not_null(module, "the composition installs the firearm module")
	assert_eq(str(module.name), FirearmNetModule.MODULE_NAME, "same node name on every peer")
	assert_eq(module.request_fire(AIM_MINUS_Z), FirearmNetModule.NO_REQUEST, "nothing is sent while offline")
	assert_eq(module.request_reload(), FirearmNetModule.NO_REQUEST)
	# Channel 0, reliable; requests from any peer, answers only from the server.
	var rpc_config: Dictionary = (module.get_script() as Script).get_rpc_config()
	var expected_modes: Dictionary[String, int] = {
		"_rpc_request_fire": MultiplayerAPI.RPC_MODE_ANY_PEER,
		"_rpc_request_reload": MultiplayerAPI.RPC_MODE_ANY_PEER,
		"_rpc_request_fit": MultiplayerAPI.RPC_MODE_ANY_PEER,
		"_rpc_request_aim": MultiplayerAPI.RPC_MODE_ANY_PEER,
		"_rpc_fit_result": MultiplayerAPI.RPC_MODE_AUTHORITY,
		"_rpc_fire_result": MultiplayerAPI.RPC_MODE_AUTHORITY,
		"_rpc_reload_result": MultiplayerAPI.RPC_MODE_AUTHORITY,
		"_rpc_firearm_events": MultiplayerAPI.RPC_MODE_AUTHORITY,
	}
	assert_eq(rpc_config.size(), expected_modes.size(), "no other RPC")
	for method: String in expected_modes:
		var method_config: Dictionary = rpc_config.get(StringName(method), rpc_config.get(method, {}))
		assert_eq(method_config.get("rpc_mode", -1), expected_modes[method], method + " mode")
		assert_eq(method_config.get("transfer_mode", -1), MultiplayerPeer.TRANSFER_MODE_RELIABLE, method + " is reliable")
		assert_eq(method_config.get("channel", -1), NetworkSettings.CHANNEL_RELIABLE, method + " channel")
		assert_eq(method_config.get("call_local", true), false, method + " is remote only")
	service.free()


func test_request_validation_rules() -> void:
	var limit: float = TAU
	var long_id: String = "x".repeat(IntentValidator.ENTITY_ID_MAX_LENGTH + 1)
	assert_eq(FirearmNetModule.validate_fire_request(1, 0.25, "", limit), "")
	assert_eq(FirearmNetModule.validate_fire_request(0, -TAU, "item_000004", limit), "", "the bound itself is allowed")
	assert_eq(FirearmNetModule.validate_fire_request("1", 0.25, "", limit), IntentValidator.REASON_BAD_TYPE)
	assert_eq(FirearmNetModule.validate_fire_request(1, 1, "", limit), IntentValidator.REASON_BAD_TYPE)
	assert_eq(FirearmNetModule.validate_fire_request(1, 0.25, 4, limit), IntentValidator.REASON_BAD_TYPE)
	assert_eq(FirearmNetModule.validate_fire_request(1, 0.25, null, limit), IntentValidator.REASON_BAD_TYPE)
	assert_eq(FirearmNetModule.validate_fire_request(-1, 0.25, "", limit), IntentValidator.REASON_BAD_SEQUENCE)
	assert_eq(FirearmNetModule.validate_fire_request(1, NAN, "", limit), FirearmService.REASON_BAD_AIM_YAW)
	assert_eq(FirearmNetModule.validate_fire_request(1, TAU + 0.001, "", limit), FirearmService.REASON_BAD_AIM_YAW)
	assert_eq(FirearmNetModule.validate_fire_request(1, 0.25, long_id, limit), IntentValidator.REASON_BAD_ITEM_ID)
	assert_eq(FirearmNetModule.validate_reload_request(1, ""), "")
	assert_eq(FirearmNetModule.validate_reload_request(1.0, ""), IntentValidator.REASON_BAD_TYPE)
	assert_eq(FirearmNetModule.validate_reload_request(1, 3), IntentValidator.REASON_BAD_TYPE)
	assert_eq(FirearmNetModule.validate_reload_request(-1, ""), IntentValidator.REASON_BAD_SEQUENCE)
	assert_eq(FirearmNetModule.validate_reload_request(1, long_id), IntentValidator.REASON_BAD_ITEM_ID)
	assert_eq(FirearmNetModule.validate_fit_request(1, "item_000004", ""), "")
	assert_eq(FirearmNetModule.validate_fit_request(1, "item_000004", 5), IntentValidator.REASON_BAD_TYPE)
	assert_eq(FirearmNetModule.validate_fit_request(1, null, ""), IntentValidator.REASON_BAD_TYPE)
	assert_eq(FirearmNetModule.validate_fit_request(-1, "item_000004", ""), IntentValidator.REASON_BAD_SEQUENCE)
	assert_eq(FirearmNetModule.validate_fit_request(1, "item_000004", long_id), IntentValidator.REASON_BAD_ITEM_ID)
	assert_eq(FirearmNetModule.validate_aim_request(1, true, ""), "")
	assert_eq(FirearmNetModule.validate_aim_request(1, 1, ""), IntentValidator.REASON_BAD_TYPE)
	assert_eq(FirearmNetModule.validate_aim_request(1, true, long_id), IntentValidator.REASON_BAD_ITEM_ID)


func test_public_event_projection_and_client_validation() -> void:
	# Real server events, straight from the firearm system (no network).
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config)
	world.seed_new_world(DevWorldSeed.new())
	_world = world
	var alice: PlayerState = world.join("alice")
	_arm(alice.player_id, 1, 2)
	var zombie_id: String = _spawn(alice.position + ZOMBIE_AHEAD)
	var raw: Dictionary = _firearms().request_fire(world, alice.player_id, AIM_MINUS_Z, "").event
	assert_eq(raw["pellets"][0]["target_id"], zombie_id, "test setup: a hit")

	var full: Dictionary = FirearmNetModule.to_public_event(raw, 7, true)
	assert_eq(full.keys(), [
		ClientFirearmState.KEY_SEQUENCE, ClientFirearmState.KEY_EVENT_TYPE, ClientFirearmState.KEY_ATTACKER_ID, ClientFirearmState.KEY_FIREARM_ID,
		ClientFirearmState.KEY_POSITION, ClientFirearmState.KEY_WORLD_TIME, ClientFirearmState.KEY_EMPTIED, ClientFirearmState.KEY_AIM_YAW, ClientFirearmState.KEY_PELLETS,
	], "the item id, the rounds left and the wear stay on the server")
	assert_eq(full[ClientFirearmState.KEY_EMPTIED], true, "that was the last one")
	var not_last: Dictionary = raw.duplicate()
	not_last["rounds_left"] = 1
	assert_eq(FirearmNetModule.to_public_event(not_last, 7, true)[ClientFirearmState.KEY_EMPTIED], false)
	assert_eq(full[ClientFirearmState.KEY_SEQUENCE], 7)
	assert_eq(full[ClientFirearmState.KEY_POSITION], alice.position)
	assert_eq(full[ClientFirearmState.KEY_PELLETS][0][ClientFirearmState.PELLET_TARGET_ID], zombie_id)
	assert_eq(full[ClientFirearmState.KEY_PELLETS][0][ClientFirearmState.PELLET_DAMAGE], DAMAGE)
	assert_eq(ClientFirearmState.validate_event(full), "", "the server's projection passes the client's validation")
	var lean: Dictionary = FirearmNetModule.to_public_event(raw, 7, false)
	assert_false((lean[ClientFirearmState.KEY_PELLETS][0] as Dictionary).has(ClientFirearmState.PELLET_DAMAGE), "damage numbers can be withheld")
	assert_eq(ClientFirearmState.validate_event(lean), "")
	var started: Dictionary = FirearmNetModule.to_public_event(_firearms().request_reload(world, alice.player_id, "").event, 8, true)
	assert_eq(started.keys(), [
		ClientFirearmState.KEY_SEQUENCE, ClientFirearmState.KEY_EVENT_TYPE, ClientFirearmState.KEY_ATTACKER_ID, ClientFirearmState.KEY_FIREARM_ID,
		ClientFirearmState.KEY_POSITION, ClientFirearmState.KEY_WORLD_TIME, ClientFirearmState.KEY_EMPTIED, ClientFirearmState.KEY_DURATION, ClientFirearmState.KEY_ROUNDS,
	], "no item id, loaded rounds or reason")
	assert_eq([started[ClientFirearmState.KEY_EMPTIED], started[ClientFirearmState.KEY_ROUNDS]], [true, 2])
	assert_eq(started[ClientFirearmState.KEY_DURATION], RELOAD_SEC)
	assert_eq(ClientFirearmState.validate_event(started), "")
	var stopped: Dictionary = {"event_type": FirearmService.EVENT_RELOAD_CANCELLED, "attacker_id": alice.player_id, "firearm_id": raw["firearm_id"], "position": raw["position"], "world_time": 1.0, "duration_sec": 0.0, "loaded_rounds": 1}
	assert_eq(FirearmNetModule.to_public_event(stopped, 9, true)[ClientFirearmState.KEY_EMPTIED], false, "a reload that ends early leaves something in the gun, or nothing")
	stopped["loaded_rounds"] = 0
	assert_eq(FirearmNetModule.to_public_event(stopped, 9, true)[ClientFirearmState.KEY_EMPTIED], true)
	var dressed: Dictionary = raw.duplicate()
	dressed["attachments"] = [SIGHT]
	assert_eq(FirearmNetModule.to_public_event(dressed, 7, true)[ItemInstance.KEY_ATTACHMENTS], [SIGHT], "what is on the gun is seen")
	# Anything this module does not know is never forwarded.
	var unknown: Dictionary = raw.duplicate()
	unknown["event_type"] = "player_secret"
	assert_eq(FirearmNetModule.to_public_event(unknown, 9, true), {}, "unknown event types are not forwarded")

	# Client side: only well-formed, newer events enter the mirror.
	var state: ClientFirearmState = ClientFirearmState.new(2)
	assert_eq(state.apply_event(_public_shot(1)), "")
	assert_eq(state.apply_event(_public_reload(2)), "")
	assert_eq(state.apply_event(_public_shot(2)), ClientFirearmState.REASON_STALE_EVENT, "a repeated sequence is dropped")
	var dirty: Dictionary = _public_shot(5)
	dirty["rounds_left"] = 3
	assert_eq(state.apply_event(dirty), "")
	assert_eq(state.last_sequence, 5)
	assert_eq(state.recent_events(), [_public_reload(2), _public_shot(5)], "bounded, oldest first, unknown keys stripped")
	state.recent_events()[1][ClientFirearmState.KEY_PELLETS][0][ClientFirearmState.PELLET_TARGET_ID] = "tampered"
	assert_eq(state.recent_events()[1], _public_shot(5), "readers get copies")

	var long_id: String = "x".repeat(ClientFirearmState.ID_MAX_LENGTH + 1)
	# [key, bad value] applied to a well-formed shot; null = key removed.
	var malformed: Array[Array] = [
		[ClientFirearmState.KEY_SEQUENCE, 0],
		[ClientFirearmState.KEY_SEQUENCE, "6"],
		[ClientFirearmState.KEY_SEQUENCE, 6.0],
		[ClientFirearmState.KEY_EVENT_TYPE, 3],
		[ClientFirearmState.KEY_ATTACKER_ID, ""],
		[ClientFirearmState.KEY_ATTACKER_ID, long_id],
		[ClientFirearmState.KEY_FIREARM_ID, ""],
		[ClientFirearmState.KEY_FIREARM_ID, 4],
		[ClientFirearmState.KEY_AIM_YAW, NAN],
		[ClientFirearmState.KEY_AIM_YAW, 4.0],
		[ClientFirearmState.KEY_AIM_YAW, 1],
		[ClientFirearmState.KEY_POSITION, [1.0, 0.0, 2.0]],
		[ClientFirearmState.KEY_POSITION, Vector3(INF, 0.0, 0.0)],
		[ClientFirearmState.KEY_WORLD_TIME, -1.0],
		[ClientFirearmState.KEY_WORLD_TIME, null],
		[ClientFirearmState.KEY_PELLETS, []],
		[ClientFirearmState.KEY_PELLETS, "pellets"],
		[ClientFirearmState.KEY_PELLETS, [7]],
		[ClientFirearmState.KEY_PELLETS, null],
		[ClientFirearmState.KEY_EMPTIED, 1],
		[ItemInstance.KEY_ATTACHMENTS, SIGHT],
		[ItemInstance.KEY_ATTACHMENTS, [SIGHT, SIGHT]],
	]
	for case: Array in malformed:
		var event: Dictionary = _public_shot(6)
		if case[1] == null:
			event.erase(case[0])
		else:
			event[case[0]] = case[1]
		assert_eq(state.apply_event(event), ClientFirearmState.REASON_BAD_EVENT, "malformed %s = %s" % [str(case[0]), str(case[1])])
	# [pellet key, bad value]
	var bad_pellets: Array[Array] = [
		[ClientFirearmState.PELLET_END, [1.0, 2.0]],
		[ClientFirearmState.PELLET_END, Vector2(NAN, 0.0)],
		[ClientFirearmState.PELLET_TARGET_ID, 5],
		[ClientFirearmState.PELLET_TARGET_ID, long_id],
		[ClientFirearmState.PELLET_TARGET_DIED, 1],
		[ClientFirearmState.PELLET_DAMAGE, -1.0],
		[ClientFirearmState.PELLET_DAMAGE, "8"],
	]
	for case: Array in bad_pellets:
		var event: Dictionary = _public_shot(6)
		event[ClientFirearmState.KEY_PELLETS][0][case[0]] = case[1]
		assert_eq(state.apply_event(event), ClientFirearmState.REASON_BAD_EVENT, "malformed pellet %s = %s" % [str(case[0]), str(case[1])])
	var died_without_hit: Dictionary = _public_shot(6)
	died_without_hit[ClientFirearmState.KEY_PELLETS][0][ClientFirearmState.PELLET_TARGET_ID] = ""
	assert_eq(state.apply_event(died_without_hit), "", "a miss is well-formed")
	died_without_hit[ClientFirearmState.KEY_SEQUENCE] = 7
	died_without_hit[ClientFirearmState.KEY_PELLETS][0][ClientFirearmState.PELLET_TARGET_DIED] = true
	assert_eq(state.apply_event(died_without_hit), ClientFirearmState.REASON_BAD_EVENT, "a miss cannot kill")
	var too_many: Dictionary = _public_shot(7)
	for index: int in range(FirearmDefinition.MAX_PELLETS):
		too_many[ClientFirearmState.KEY_PELLETS].append(too_many[ClientFirearmState.KEY_PELLETS][0])
	assert_eq(state.apply_event(too_many), ClientFirearmState.REASON_BAD_EVENT, "more pellets than any gun has")
	var no_duration: Dictionary = _public_reload(7)
	no_duration.erase(ClientFirearmState.KEY_DURATION)
	assert_eq(state.apply_event(no_duration), ClientFirearmState.REASON_BAD_EVENT)
	for count: Variant in [-1, 2.0, "3"]:
		var bad_rounds: Dictionary = _public_reload(7)
		bad_rounds[ClientFirearmState.KEY_ROUNDS] = count
		assert_eq(state.apply_event(bad_rounds), ClientFirearmState.REASON_BAD_EVENT, "rounds %s" % str(count))
	var older: Dictionary = _public_reload(7)
	older.erase(ClientFirearmState.KEY_EMPTIED)
	older.erase(ClientFirearmState.KEY_ROUNDS)
	assert_eq(ClientFirearmState.validate_event(older), "", "a server that does not tell it yet")
	var unknown_type: Dictionary = _public_shot(7)
	unknown_type[ClientFirearmState.KEY_EVENT_TYPE] = "player_secret"
	assert_eq(state.apply_event(unknown_type), ClientFirearmState.REASON_UNKNOWN_EVENT)
	for payload: Variant in [null, 5, "firearm_shot", [], [_public_shot(7)]]:
		assert_eq(state.apply_event(payload), ClientFirearmState.REASON_BAD_EVENT, "not an event: %s" % str(payload))
	assert_eq(state.last_sequence, 6, "rejected payloads leave the mirror alone")
	state.reset(40)
	assert_eq(state.recent_events().size(), 0)
	assert_eq(state.apply_event(_public_shot(40)), ClientFirearmState.REASON_STALE_EVENT, "the join baseline is the newest event already sent")
	assert_eq(state.apply_event(_public_shot(41)), "")
