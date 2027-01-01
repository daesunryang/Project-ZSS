extends TestCase
## F-7 over real ENet (server + 2..3 clients): one tends a garden bed, everybody
## sees what grows and who kneels, and who joins later does too. Rules:
## tests/unit/farming_service_test.gd.

const WORLD: String = "farming_net_test_world"
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 20
const DAY: float = 86400.0
const SPAWN: Vector3 = Vector3(5.5, 0.0, 5.5)
const TILE: Vector2i = Vector2i(6, 5)
const WATER: String = "dirty_water"

var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _building: BuildingService = null


func before_each() -> void:
	GameLogger.set_capture(true)
	var net_settings: NetworkSettings = NetworkSettings.new()
	net_settings.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
	_config.gameplay.player_spawn_position = SPAWN
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.survival = SurvivalSettings.new()
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.building = BuildingSettings.new()
	_cluster = NetTestCluster.new(tree, net_settings, _config)


func after_each() -> void:
	await _cluster.shutdown()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _start(names: Array) -> Array[NetworkService]:
	_world = ServerComposition.create_world(WORLD, _config)
	_world.seed_new_world(_config.dev_seed)
	_building = _world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	assert_eq(_cluster.start_server(_world, null), OK)
	var clients: Array[NetworkService] = []
	for key: String in names:
		var client: NetworkService = await _cluster.join_client(key)
		assert_not_null(client, key + " joined")
		clients.append(client)
	return clients


func _module(service: NetworkService) -> StructureNetModule:
	return service.get_module(StructureNetModule.MODULE_NAME) as StructureNetModule


func _works(service: NetworkService) -> ClientCraftingState:
	return (service.get_module(CraftingNetModule.MODULE_NAME) as CraftingNetModule).client_state


func _put(definition_id: String, tile: Vector2i = TILE) -> String:
	return str(_building.place_completed_structure(_world, definition_id, tile, 0).event[BuildingService.KEY_STRUCTURE_ID])


func _give(client: NetworkService, definition_id: String) -> String:
	var bag: String = _world.get_player(client.client_state.local_player_id).inventory_id
	return str(_world.inventory.add_items(bag, {definition_id: 1}).event["received"][0]["item_instance_id"])


## [crop, growth, water] as a client mirrors it, [] when it knows no such bed.
func _seen(client: NetworkService, structure_id: String) -> Array:
	var entry: Dictionary = _module(client).client_state.get_structure(structure_id)
	return [entry.get(ClientStructureState.KEY_CROP), entry.get(ClientStructureState.KEY_GROWTH), entry.get(ClientStructureState.KEY_WATER)] if not entry.is_empty() else []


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


## Rows [request_id, ok, reason] of every answer `client` gets.
func _answers(client: NetworkService) -> Array[Array]:
	var rows: Array[Array] = []
	_module(client).structure_result.connect(func(request_id: int, ok: bool, reason: String, _id: String) -> void: rows.append([request_id, ok, reason]))
	return rows


# ------------------------------------------------------------ tests

func test_everybody_sees_a_garden_grow() -> void:
	var clients: Array[NetworkService] = await _start(["alice", "bob"])
	var bed: String = _put("garden_bed")
	var alice: NetworkService = clients[0]
	var alices: String = alice.client_state.local_player_id
	for client: NetworkService in clients:
		assert_true(await _wait(func() -> bool: return _seen(client, bed) == ["", 0, 0]), "an empty bed")
	var answers: Array[Array] = _answers(alice)
	var first: int = _module(alice).request_tend(bed, _give(alice, "radish_seeds"))
	for client: NetworkService in clients:
		assert_true(await _wait(func() -> bool: return _works(client).recipe_of(alices) == FarmRules.ACTION_PLANT and _works(client).place_of(alices) == bed), "who kneels where")
	for client: NetworkService in clients:
		assert_true(await _wait(func() -> bool: return _seen(client, bed) == ["radish", 0, 0]), "planted: " + str(_seen(client, bed)))
	var second: int = _module(alice).request_tend(bed, _give(alice, WATER))
	for client: NetworkService in clients:
		assert_true(await _wait(func() -> bool: return _seen(client, bed) == ["radish", 0, 1]), "watered: " + str(_seen(client, bed)))
	_world.clock.world_time_sec += DAY * 0.5
	for client: NetworkService in clients:
		assert_true(await _wait(func() -> bool: return _seen(client, bed) == ["radish", 25, 1]), "it grew: " + str(_seen(client, bed)))
	assert_eq(answers, [[first, true, ""], [second, true, ""]] as Array[Array])
	# Somebody who comes now sees the same, and may harvest what others planted.
	var carol: NetworkService = await _cluster.join_client("carol")
	assert_true(await _wait(func() -> bool: return _seen(carol, bed) == ["radish", 25, 1]), str(_seen(carol, bed)))
	_module(alice).request_tend(bed, _give(alice, WATER))
	assert_true(await _wait(func() -> bool: return _seen(carol, bed)[2] == 2))
	_world.clock.world_time_sec += DAY * 1.5
	assert_true(await _wait(func() -> bool: return _seen(carol, bed) == ["radish", 100, 0]), str(_seen(carol, bed)))
	_module(carol).request_tend(bed, "")
	assert_true(await _wait(func() -> bool: return carol.client_state.inventory.any(func(row: Dictionary) -> bool: return row["definition_id"] == "radish" and row["quantity"] == 2)), str(carol.client_state.inventory))
	assert_true(await _wait(func() -> bool: return _seen(clients[1], bed) == ["", 0, 0]))
	for client: NetworkService in clients + ([carol] as Array[NetworkService]):
		assert_eq(_module(client).client_state.rejected_payload_count, 0)


func test_a_barrel_is_shared() -> void:
	var clients: Array[NetworkService] = await _start(["alice", "bob"])
	var barrel: String = _put("rain_barrel")
	_world.clock.world_time_sec += DAY
	for client: NetworkService in clients:
		assert_true(await _wait(func() -> bool: return _seen(client, barrel) == ["", 0, 12]), str(_seen(client, barrel)))
	for client: NetworkService in clients:
		_module(client).request_tend(barrel, "")
		assert_true(await _wait(func() -> bool: return client.client_state.inventory.any(func(row: Dictionary) -> bool: return row["definition_id"] == WATER and row["quantity"] == 5)))
	for client: NetworkService in clients:
		assert_true(await _wait(func() -> bool: return _seen(client, barrel) == ["", 0, 2]), str(_seen(client, barrel)))


func test_a_forged_request_changes_nothing() -> void:
	var clients: Array[NetworkService] = await _start(["alice", "bob"])
	var bed: String = _put("garden_bed")
	assert_true(await _wait(func() -> bool: return not _seen(clients[0], bed).is_empty()))
	var answers: Array[Array] = _answers(clients[0])
	var module: StructureNetModule = _module(clients[0])
	var bobs: String = _give(clients[1], "radish_seeds")
	# [what is sent, the reason]
	var cases: Array[Array] = [
		[[1, bed, 5], IntentValidator.REASON_BAD_TYPE],
		[[2, 7, ""], IntentValidator.REASON_BAD_TYPE],
		[[3, "bed", ""], StructureNetModule.REASON_BAD_STRUCTURE_ID],
		[[4, bed, "x".repeat(IntentValidator.ENTITY_ID_MAX_LENGTH + 1)], IntentValidator.REASON_BAD_ITEM_ID],
		[[5, "structure_999999", ""], BuildingService.REASON_UNKNOWN_STRUCTURE],
		[[6, bed, bobs], FarmingService.REASON_SEEDS_MISSING],
		[[7, bed, "item_999999"], FarmingService.REASON_SEEDS_MISSING],
	]
	for row: Array in cases:
		module.send_raw_tend_request(row[0][0], row[0][1], row[0][2])
	assert_true(await _wait(func() -> bool: return answers.size() == cases.size()), str(answers))
	for index: int in mini(cases.size(), answers.size()):
		assert_eq(answers[index], [cases[index][0][0], false, cases[index][1]])
	module.send_raw_tend_request("8", bed, "")
	await _settle()
	assert_eq(answers.size(), cases.size(), "no request id, no answer")
	assert_eq(_seen(clients[1], bed), ["", 0, 0])


func test_a_garden_out_of_sight_is_not_spoken_of() -> void:
	var clients: Array[NetworkService] = await _start(["alice"])
	var far: String = _put("rain_barrel", Vector2i(170, 5))
	await _settle()
	assert_eq(_seen(clients[0], far), [])
	var answers: Array[Array] = _answers(clients[0])
	_module(clients[0]).request_tend(far, "")
	assert_true(await _wait(func() -> bool: return answers.size() == 1))
	assert_eq(answers[0].slice(1), [false, BuildingService.REASON_UNKNOWN_STRUCTURE])
