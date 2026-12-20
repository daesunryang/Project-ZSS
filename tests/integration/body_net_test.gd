extends TestCase
## corpse-loot (docs/09 §15.3.6): bodies over real ENet (one server, up to
## three clients in one process). A body is a container whose row carries
## its public body; the client draws a body, no box.
##   - A player who joins after a death sees the body where it lies, with its
##     public look, and nothing of what is inside until it opens it.
##   - Nobody can put anything into a body; forged and malformed requests
##     change nothing; the dead owner cannot open its own body.
##   - Two players taking the same stack at once: exactly one gets it.
##   - A killed zombie leaves a body row everybody near sees; it is searched
##     on the first open.
## Server rules: tests/unit/body_container_test.gd, body_owner_test.gd;
## client validation and drawing: container_net_state_test.gd,
## container_presentation_test.gd.

const WORLD: String = "body_net_test_world"
const SINGLE: String = "cl_single"
const STACK: String = "cl_stack"
const STACK_MAX: int = 10
const CELL: String = DevWorldSeed.DEV_CELL_ID
## Players spawn at the origin; every position here is within pickup and
## container reach of it.
const ITEM_AT: Vector3 = Vector3(1.0, 0.0, 0.5)
const OTHER_ITEM_AT: Vector3 = Vector3(-0.5, 0.0, 1.0)
const DEATH_AT: Vector3 = Vector3(1.5, 0.0, -1.0)
const ZOMBIE_AT: Vector3 = Vector3(-1.0, 0.0, -1.0)
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 20
const GENEROUS_RATE: float = 120.0
const GENEROUS_BURST: int = 120
const LETHAL_DAMAGE: float = 100000.0
const NEVER: float = 1.0e9
const MISSING_ITEM_ID: String = "item_999999"
const MISSING_CONTAINER_ID: String = "container_999999"
const FORGED_REQUEST_ID: int = 77
## The keys of a player body row and of any other body row.
const PLAYER_BODY_KEYS: Array = ["appearance", "kind", "look", "owner_id", "wear", "yaw"]
const OTHER_BODY_KEYS: Array = ["kind", "owner_id", "yaw"]

var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _world: ServerWorld = null


func before_each() -> void:
	GameLogger.set_capture(true)
	var network_settings: NetworkSettings = NetworkSettings.new()
	network_settings.autosave_interval_sec = 0.0
	network_settings.pickup_intent_rate_per_sec = GENEROUS_RATE
	network_settings.pickup_intent_burst = GENEROUS_BURST
	# from_defaults() hands out shared cached resources: replace, never edit.
	_config = CompositionConfig.from_defaults()
	_config.gameplay = GameplaySettings.new()
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.catalog = _new_catalog()
	_config.survival = SurvivalSettings.new()
	_config.survival.respawn_delay_sec = NEVER
	_config.noise = NoiseSettings.new()
	_config.player_noise = PlayerNoiseSettings.new()
	_config.player_noise.footstep_loudness = 0.0
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	# Bodies open at once (no search time).
	_config.containers = ContainerSettings.new()
	_config.containers.search_duration_sec = 0.0
	_config.container_net = ContainerNetSettings.new()
	_config.container_net.container_intent_rate_per_sec = GENEROUS_RATE
	_config.container_net.container_intent_burst = GENEROUS_BURST
	_cluster = NetTestCluster.new(tree, network_settings, _config)
	_world = null


func after_each() -> void:
	Engine.print_error_messages = true
	if _cluster != null:
		await _cluster.shutdown()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _new_catalog() -> ItemCatalog:
	var catalog: ItemCatalog = ItemCatalog.load_directory()
	var single: ItemDefinition = ItemDefinition.new()
	single.definition_id = SINGLE
	catalog.add(single)
	var stack: ItemDefinition = ItemDefinition.new()
	stack.definition_id = STACK
	stack.max_stack = STACK_MAX
	catalog.add(stack)
	return catalog


func _start_server() -> bool:
	_world = ServerComposition.create_world(WORLD, _config)
	if _world == null:
		return false
	_world.seed_new_world(_config.dev_seed)
	return _cluster.start_server(_world, null) == OK


func _join(player_key: String) -> NetworkService:
	var client: NetworkService = await _cluster.join_client(player_key)
	if client == null:
		fail("%s did not join" % player_key)
	return client


func _wait(condition: Callable, timeout_msec: int = WAIT_MSEC) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(timeout_msec)
	while Engine.get_physics_frames() < last_tick:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


func _settle() -> void:
	for tick: int in range(SETTLE_TICKS):
		await tree.physics_frame


func _survival() -> SurvivalService:
	return _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _containers() -> ContainerService:
	return _world.get_system(ContainerService.SYSTEM_ID) as ContainerService


func _zombies() -> ZombieService:
	return _world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _module(client: NetworkService) -> ContainerNetModule:
	return client.get_module(ContainerNetModule.MODULE_NAME) as ContainerNetModule


func _mirror(client: NetworkService) -> ClientContainerState:
	return _module(client).client_state


## A player that exists before its client joins and carries `stacks`
## ([definition, quantity] rows) and wears the starter hat: its inventory
## arrives with the join. Returns the carried item ids in stack order.
func _prepare(player_key: String, stacks: Array) -> Array[String]:
	var player: PlayerState = _world.join(player_key)
	var ids: Array[String] = []
	for stack: Array in stacks:
		var item_id: String = _world.inventory.spawn_world_item(str(stack[0]), int(stack[1]), CELL, player.position)
		if not _world.try_pickup(player.player_id, item_id).ok:
			fail("test setup: %s could not pick up %s" % [player_key, str(stack[0])])
		ids.append(item_id)
	_world.leave(player.player_id)
	return ids


func _kill(player_id: String) -> void:
	var result: ActionResult = _survival().apply_damage(player_id, DamageInput.create("test", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE))
	if not result.ok:
		fail("test setup: kill failed: " + result.reason)


## The body of `player_id`'s first character ("" = none).
func _body_id(player_id: String) -> String:
	return _containers().container_id_of_source(ContainerService.body_source_key(ContainerInstance.BODY_KIND_PLAYER, player_id, PlayerState.FIRST_CHARACTER_GENERATION))


## Item ids inside a container, sorted.
func _inside(container_id: String) -> Array:
	var ids: Array = []
	var container: ContainerInstance = _containers().get_container(container_id)
	if container != null:
		for item: ItemInstance in _world.inventory.items_in_inventory(container.inventory_id):
			ids.append(item.item_instance_id)
	ids.sort()
	return ids


func _carried(player_id: String) -> Array:
	var ids: Array = []
	for item: ItemInstance in _world.inventory.items_in_inventory(_world.get_player(player_id).inventory_id):
		ids.append(item.item_instance_id)
	ids.sort()
	return ids


## The client's copy of a body row's public body ({} = none or unknown).
func _seen_body(client: NetworkService, container_id: String) -> Dictionary:
	return _mirror(client).get_container(container_id).get(ClientContainerState.KEY_BODY, {})


## Sends one request and waits for its answer: [ok, reason].
func _answer(client: NetworkService, send: Callable) -> Array:
	var rows: Array[Array] = []
	var listener: Callable = func(_request_id: int, ok: bool, reason: String) -> void: rows.append([ok, reason])
	_module(client).container_result.connect(listener)
	send.call()
	await _wait(func() -> bool: return not rows.is_empty())
	_module(client).container_result.disconnect(listener)
	if rows.is_empty():
		fail("no answer to a container request")
		return [false, "no_answer"]
	return rows[0]


func _open(client: NetworkService, container_id: String) -> Array:
	return await _answer(client, func() -> int: return _module(client).request_open(container_id))


func _take(client: NetworkService, container_id: String, item_id: String, quantity: int) -> Array:
	return await _answer(client, func() -> int: return _module(client).request_take(container_id, item_id, quantity))


func _put(client: NetworkService, container_id: String, item_id: String, quantity: int) -> Array:
	return await _answer(client, func() -> int: return _module(client).request_put(container_id, item_id, quantity))


## Alice (carrying a single item and a stack) dies at DEATH_AT; returns
## [alice client, alice id, body id, her item ids] or [] on a setup failure.
func _alice_dies() -> Array:
	var alice_items: Array[String] = _prepare("alice", [[SINGLE, 1], [STACK, 4]])
	var alice: NetworkService = await _join("alice")
	if alice == null:
		return []
	var alice_id: String = alice.client_state.local_player_id
	_world.get_player(alice_id).position = DEATH_AT
	await _wait(func() -> bool: return alice.client_state.position_of(alice_id).distance_to(DEATH_AT) < 0.01)
	_kill(alice_id)
	var body_id: String = _body_id(alice_id)
	if body_id.is_empty():
		fail("server: alice left no body")
		return []
	return [alice, alice_id, body_id, alice_items]


# ------------------------------------------------------------ tests

func test_a_late_joiner_sees_the_body_with_its_public_look_and_not_what_is_inside() -> void:
	assert_true(_start_server(), "server started")
	var bob: NetworkService = await _join("bob")
	if bob == null:
		return
	var died: Array = await _alice_dies()
	if died.is_empty():
		return
	var alice_id: String = died[1]
	var body_id: String = died[2]
	var alice_items: Array = (died[3] as Array).duplicate()
	alice_items.sort()
	assert_eq(_inside(body_id), alice_items, "server: everything alice carried is in her body")
	assert_true(await _wait(func() -> bool: return not _seen_body(bob, body_id).is_empty()), "bob, there already, sees the body arrive")
	# Carol joins after the death: the body comes with her join.
	var carol: NetworkService = await _join("carol")
	if carol == null:
		return
	assert_true(await _wait(func() -> bool: return _mirror(carol).has_container(body_id)), "carol, joining later, sees the body")
	var row: Dictionary = _mirror(carol).get_container(body_id)
	assert_eq(row[ClientContainerState.KEY_DEFINITION_ID], ContainerService.BODY_DEFINITION_ID)
	assert_true((row[ClientContainerState.KEY_POSITION] as Vector3).distance_to(DEATH_AT) < 0.01, "where alice died")
	assert_false(row[ClientContainerState.KEY_SEARCHED], "a player body is searched on its first open (CL-08)")
	var body: Dictionary = row[ClientContainerState.KEY_BODY]
	var keys: Array = body.keys()
	keys.sort()
	assert_eq(keys, PLAYER_BODY_KEYS, "a player body row: kind, owner, yaw, look, wear, appearance and nothing else")
	assert_eq(body["kind"], ContainerInstance.BODY_KIND_PLAYER)
	assert_eq(body["owner_id"], alice_id)
	assert_false((body["appearance"] as Dictionary).is_empty(), "the 13-slot appearance to draw her by")
	assert_eq(body, _containers().public_body(_containers().get_container(body_id)), "exactly what the server makes public")
	assert_eq(_seen_body(bob, body_id), body, "the same for everybody")
	assert_eq(_mirror(carol).contents().size(), 0, "nothing of what is inside before it is opened")
	assert_eq(_mirror(carol).rejected_payload_count, 0)
	assert_eq(_mirror(bob).rejected_payload_count, 0)
	# Opened: what is inside, for the one who opened it.
	assert_eq(await _open(carol, body_id), [true, ""])
	assert_true(await _wait(func() -> bool: return _mirror(carol).contents().size() == 2), "carol sees the two stacks inside")
	assert_true(await _wait(func() -> bool: return _mirror(bob).get_container(body_id)[ClientContainerState.KEY_SEARCHED] == true), "bob sees it was searched")
	assert_eq(_mirror(bob).contents().size(), 0, "bob did not open it: he sees nothing inside")


## Regression (coordinator review, real-window capture 2026-12-19): the row
## was announced when the body was made, before the belongings moved in, so
## whoever was near at the death saw the body without its worn cap (a late
## joiner got a fresh row and saw it right).
func test_who_is_near_at_the_death_sees_the_body_wearing_what_it_wore() -> void:
	assert_true(_start_server(), "server started")
	var bob: NetworkService = await _join("bob")
	if bob == null:
		return
	var dana: PlayerState = _world.join("dana")
	var look: Dictionary = {"sex": "female", "base": {"hair": "long"}, "outfit": {"outer": "none", "top": "tee", "hat": "none"}}
	# Joining gave dana a 13-slot character: give it the detailed look.
	var checked: ActionResult = SurvivorLook.check_document(look)
	assert_true(checked.ok, "test setup: the look is valid")
	dana.character.look = checked.event["look"]
	var cap: String = _world.inventory.spawn_world_item("wear_cap", 1, CELL, dana.position)
	assert_true(_world.try_pickup(dana.player_id, cap).ok, "test setup: dana picks up the cap")
	var wardrobe: WardrobeService = _world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService
	assert_true(wardrobe.try_wear(dana.player_id, cap).ok, "test setup: dana wears the cap")
	dana.position = DEATH_AT
	_kill(dana.player_id)
	var body_id: String = _body_id(dana.player_id)
	if body_id.is_empty():
		fail("server: dana left no body")
		return
	var public: Dictionary = _containers().public_body(_containers().get_container(body_id))
	assert_ne(str(public["look"]["outfit"]["hat"]), "none", "server: the body wears the cap")
	assert_true(await _wait(func() -> bool: return not _seen_body(bob, body_id).is_empty()), "bob sees the body arrive")
	await _settle()
	assert_eq(_seen_body(bob, body_id), public, "bob, near at the death, sees the body with its cap")
	assert_eq(_mirror(bob).rejected_payload_count, 0)


func test_nothing_goes_into_a_body_and_forged_requests_change_nothing() -> void:
	assert_true(_start_server(), "server started")
	var bob_items: Array[String] = _prepare("bob", [[SINGLE, 1]])
	var bob: NetworkService = await _join("bob")
	if bob == null:
		return
	var died: Array = await _alice_dies()
	if died.is_empty():
		return
	var alice: NetworkService = died[0]
	var bob_id: String = bob.client_state.local_player_id
	var body_id: String = died[2]
	var alice_items: Array = died[3]
	if not await _wait(func() -> bool: return _mirror(bob).has_container(body_id) and _mirror(alice).has_container(body_id)):
		fail("the body row did not arrive")
		return
	var inside: Array = _inside(body_id)
	var carried: Array = _carried(bob_id)
	assert_eq(await _open(alice, body_id), [false, "player_dead"], "the dead owner cannot open her own body")
	assert_eq(await _put(bob, body_id, bob_items[0], 1), [false, ContainerService.REASON_NOT_OPEN])
	assert_eq(await _open(bob, body_id), [true, ""])
	assert_eq(await _put(bob, body_id, bob_items[0], 1), [false, ContainerService.REASON_BODY_NO_PUT], "nothing goes into a body")
	assert_eq(await _put(bob, body_id, bob_items[0], InventoryService.WHOLE_STACK), [false, ContainerService.REASON_BODY_NO_PUT])
	assert_eq(await _take(bob, body_id, MISSING_ITEM_ID, 1), [false, ContainerService.REASON_ITEM_NOT_INSIDE])
	assert_eq(await _take(bob, body_id, bob_items[0], 1), [false, ContainerService.REASON_ITEM_NOT_INSIDE], "his own stack is not inside")
	assert_eq(await _take(bob, body_id, str(alice_items[1]), 5), [false, InventoryService.REASON_BAD_QUANTITY], "more than the stack holds")
	assert_eq(await _open(bob, MISSING_CONTAINER_ID), [false, ContainerService.REASON_UNKNOWN_CONTAINER])
	# A client cannot send what only the server sends, nor more arguments
	# (engine errors, the expected outcome: printing is off).
	var containers_before: int = _containers().container_count()
	Engine.print_error_messages = false
	_module(bob)._rpc_container_rows.rpc_id(NetworkService.SERVER_PEER_ID, [[MISSING_CONTAINER_ID, ContainerService.BODY_DEFINITION_ID, 0.0, 0.0, 0.0, true, {"kind": "zombie", "owner_id": "zombie_000001", "yaw": 0.0}]])
	_module(bob)._rpc_request_container_put.rpc_id(NetworkService.SERVER_PEER_ID, FORGED_REQUEST_ID, body_id, bob_items[0], 1, body_id)
	await _settle()
	Engine.print_error_messages = true
	assert_eq(_containers().container_count(), containers_before, "a forged row from a client creates nothing")
	assert_eq(_inside(body_id), inside, "the body holds exactly what it held")
	assert_eq(_carried(bob_id), carried, "bob carries exactly what he carried")
	# Taking out works: the worn-or-carried stack goes to bob.
	assert_eq(await _take(bob, body_id, str(alice_items[0]), InventoryService.WHOLE_STACK), [true, ""])
	assert_true(await _wait(func() -> bool: return bob.client_state.has_inventory_item(str(alice_items[0]))), "bob carries what he took")
	assert_false(_inside(body_id).has(alice_items[0]))


func test_two_players_take_the_same_stack_and_exactly_one_gets_it() -> void:
	assert_true(_start_server(), "server started")
	var bob: NetworkService = await _join("bob")
	var carol: NetworkService = await _join("carol")
	if bob == null or carol == null:
		return
	var died: Array = await _alice_dies()
	if died.is_empty():
		return
	var body_id: String = died[2]
	var stack_id: String = str((died[3] as Array)[1])
	if not await _wait(func() -> bool: return _mirror(bob).has_container(body_id) and _mirror(carol).has_container(body_id)):
		fail("the body row did not arrive")
		return
	assert_eq(await _open(bob, body_id), [true, ""])
	assert_eq(await _open(carol, body_id), [true, ""])
	var results: Array[Array] = []
	var collect: Callable = func(_request_id: int, ok: bool, reason: String) -> void: results.append([ok, reason])
	_module(bob).container_result.connect(collect)
	_module(carol).container_result.connect(collect)
	_module(bob).request_take(body_id, stack_id, InventoryService.WHOLE_STACK)
	_module(carol).request_take(body_id, stack_id, InventoryService.WHOLE_STACK)
	assert_true(await _wait(func() -> bool: return results.size() == 2), "both were answered")
	_module(bob).container_result.disconnect(collect)
	_module(carol).container_result.disconnect(collect)
	results.sort_custom(func(x: Array, y: Array) -> bool: return bool(x[0]) and not bool(y[0]))
	assert_eq(results, [[true, ""], [false, ContainerService.REASON_ITEM_NOT_INSIDE]], "one winner, and a clear refusal for the other")
	var holders: int = 0
	for client: NetworkService in [bob, carol]:
		if _carried(client.client_state.local_player_id).has(stack_id):
			holders += 1
	assert_eq(holders, 1, "the stack is carried by exactly one of them")
	assert_false(_inside(body_id).has(stack_id), "and no longer in the body")
	assert_eq(_world.inventory.get_item(stack_id).quantity, 4, "nothing was copied or lost")
	assert_true(await _wait(func() -> bool: return _mirror(bob).contents().size() == 1 and _mirror(carol).contents().size() == 1), "both mirrors show the one stack left")


func test_a_killed_zombie_leaves_a_body_everybody_near_sees_and_it_is_searched_once() -> void:
	assert_true(_start_server(), "server started")
	var bob: NetworkService = await _join("bob")
	var carol: NetworkService = await _join("carol")
	if bob == null or carol == null:
		return
	var bob_id: String = bob.client_state.local_player_id
	var zombie_id: String = str(_zombies().spawn_zombie(_world, ZOMBIE_AT).event.get("zombie_id", ""))
	if zombie_id.is_empty():
		fail("test setup: no zombie")
		return
	assert_true(_zombies().apply_damage_to_zombie(zombie_id, LETHAL_DAMAGE, bob_id).ok, "bob kills the zombie")
	var body_id: String = _containers().container_id_of_source(ContainerService.body_source_key(ContainerInstance.BODY_KIND_ZOMBIE, zombie_id))
	if body_id.is_empty():
		fail("server: the zombie left no body")
		return
	assert_true(await _wait(func() -> bool: return not _seen_body(bob, body_id).is_empty() and not _seen_body(carol, body_id).is_empty()), "both see the zombie's body")
	var body: Dictionary = _seen_body(carol, body_id)
	var keys: Array = body.keys()
	keys.sort()
	assert_eq(keys, OTHER_BODY_KEYS, "a zombie body row: kind, owner, yaw only")
	assert_eq(body["kind"], ContainerInstance.BODY_KIND_ZOMBIE)
	assert_eq(body["owner_id"], zombie_id)
	assert_false(_mirror(carol).get_container(body_id)[ClientContainerState.KEY_SEARCHED], "an ordinary zombie's body is searched on the first open")
	assert_eq(await _open(bob, body_id), [true, ""])
	assert_true(await _wait(func() -> bool: return _mirror(carol).get_container(body_id)[ClientContainerState.KEY_SEARCHED] == true), "carol sees it was searched")
	assert_eq(_mirror(bob).contents().size(), _inside(body_id).size(), "bob sees what the search found")
	assert_true(_inside(body_id).size() <= 1, "a little at most (zombie_body rolls once)")
	assert_eq(await _put(bob, body_id, MISSING_ITEM_ID, 1), [false, ContainerService.REASON_BODY_NO_PUT], "nothing goes into a zombie's body either")
