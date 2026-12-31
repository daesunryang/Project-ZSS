extends TestCase
## F-8 over real ENet (server + 2..3 clients): a client names a recipe, the
## server makes it, everybody sees who is at work and the items end up where
## the server put them. Rules: tests/unit/crafting_service_test.gd.

const WORLD: String = "crafting_net_test_world"
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 20
const NEVER: float = 1.0e9
## The recipe of these tests, made fast.
const RECIPE: String = "salad"
const WORK_SEC: float = 1.0
const LONG_WORK_SEC: float = 600.0
const JUNK: String = "dev_melee_pipe"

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
	_config.survival.respawn_delay_sec = NEVER
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_set_work_sec(WORK_SEC)
	_cluster = NetTestCluster.new(tree, net_settings, _config)
	_world = null


func after_each() -> void:
	if _cluster != null:
		await _cluster.shutdown()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _set_work_sec(work_sec: float) -> void:
	var recipe: RecipeDefinition = RecipeCatalog.load_directory().get_recipe(RECIPE).duplicate() as RecipeDefinition
	recipe.work_sec = work_sec
	_config.recipes = RecipeCatalog.new()
	_config.recipes.add(recipe)


## A server and one client for each name; [] when something failed.
func _start(names: Array) -> Array[NetworkService]:
	var clients: Array[NetworkService] = []
	_world = ServerComposition.create_world(WORLD, _config)
	assert_not_null(_world, "world")
	_world.seed_new_world(_config.dev_seed)
	assert_eq(_cluster.start_server(_world, null), OK)
	for key: String in names:
		var client: NetworkService = await _cluster.join_client(key)
		assert_not_null(client, key + " joined")
		if client == null:
			return []
		clients.append(client)
	return clients


func _module(service: NetworkService) -> CraftingNetModule:
	return service.get_module(CraftingNetModule.MODULE_NAME) as CraftingNetModule


func _mirror(service: NetworkService) -> ClientCraftingState:
	return _module(service).client_state


func _crafting() -> CraftingService:
	return _world.get_system(CraftingService.SYSTEM_ID) as CraftingService


func _bag(client: NetworkService) -> String:
	return _world.get_player(client.client_state.local_player_id).inventory_id


func _give(client: NetworkService, units: Dictionary[String, int]) -> void:
	assert_true(_world.inventory.add_items(_bag(client), units).ok, "setup: " + str(units))


func _carried(client: NetworkService, definition_id: String) -> int:
	return int(CraftingRules.carried_of(_world.inventory.items_in_inventory(_bag(client))).get(definition_id, 0))


## Rows [request_id, ok, reason] of every answer `client` gets.
func _results_of(client: NetworkService) -> Array[Array]:
	var rows: Array[Array] = []
	_module(client).craft_result.connect(func(request_id: int, ok: bool, reason: String) -> void: rows.append([request_id, ok, reason]))
	return rows


## Rows [player_id, recipe_id, reason] of every ending `client` sees.
func _endings_of(client: NetworkService) -> Array[Array]:
	var rows: Array[Array] = []
	_mirror(client).crafting_ended.connect(func(player_id: String, recipe_id: String, reason: String) -> void: rows.append([player_id, recipe_id, reason]))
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


## item id -> its data, of what the server says and what the client mirrors:
## [the bag of the client's player, what lies in the world].
func _server_items(client: NetworkService) -> Array:
	var bag: Dictionary = {}
	for item: ItemInstance in _world.inventory.items_in_inventory(_bag(client)):
		bag[item.item_instance_id] = item.to_dict()
	var lying: Dictionary = {}
	for item_id: String in _world.inventory.world_item_ids():
		lying[item_id] = _world.inventory.describe_world_item(item_id)
	return [bag, lying]


func _mirrored_items(client: NetworkService) -> Array:
	var bag: Dictionary = {}
	for item: Dictionary in client.client_state.inventory:
		bag[item["item_instance_id"]] = item
	var lying: Dictionary = {}
	for item_id: String in client.client_state.world_items:
		lying[item_id] = client.client_state.world_items[item_id]
	return [bag, lying]


func _assert_items_match(clients: Array[NetworkService], label: String) -> void:
	for client: NetworkService in clients:
		var matches: bool = await _wait(func() -> bool: return _mirrored_items(client) == _server_items(client))
		assert_true(matches, "%s: %s mirrors %s, the server has %s" % [label, client.client_state.local_player_id, str(_mirrored_items(client)), str(_server_items(client))])


# ------------------------------------------------------------ tests

func test_everybody_sees_somebody_make_something() -> void:
	var clients: Array[NetworkService] = await _start(["alice", "bob"])
	if clients.is_empty():
		return
	var alice: NetworkService = clients[0]
	var alice_id: String = alice.client_state.local_player_id
	_give(alice, {"vegetable": 3, "fruit": 2})
	var results: Array[Array] = _results_of(alice)
	var bob_endings: Array[Array] = _endings_of(clients[1])
	var alice_endings: Array[Array] = _endings_of(alice)
	var request_id: int = _module(alice).request_start(RECIPE)
	assert_true(await _wait(func() -> bool: return _mirror(clients[1]).recipe_of(alice_id) == RECIPE), "bob sees alice at work")
	assert_true(await _wait(func() -> bool: return not results.is_empty()), "alice is answered")
	assert_eq(results, [[request_id, true, ""]] as Array[Array])
	assert_eq(_mirror(alice).recipe_of(alice_id), RECIPE)
	assert_eq(_mirror(alice).recipe_of(clients[1].client_state.local_player_id), "", "bob does nothing")
	assert_true(await _wait(func() -> bool: return not bob_endings.is_empty() and not alice_endings.is_empty()), "it ends")
	assert_eq(bob_endings, [[alice_id, RECIPE, CraftingService.STOP_FINISHED]] as Array[Array])
	assert_eq(alice_endings, bob_endings)
	assert_eq([_carried(alice, RECIPE), _carried(alice, "vegetable"), _carried(alice, "fruit")], [1, 1, 1])
	await _assert_items_match(clients, "finished")


func test_a_result_that_does_not_fit_lies_there_for_everybody() -> void:
	var clients: Array[NetworkService] = await _start(["alice", "bob"])
	if clients.is_empty():
		return
	var alice: NetworkService = clients[0]
	_give(alice, {"vegetable": 3, "fruit": 2})
	for slot: int in _world.inventory.capacity_of(_bag(alice)) - 2:
		_give(alice, {JUNK: 1})
	var endings: Array[Array] = _endings_of(clients[1])
	_module(alice).request_start(RECIPE)
	assert_true(await _wait(func() -> bool: return not endings.is_empty()), "it ends")
	assert_eq([_carried(alice, RECIPE), _carried(alice, "vegetable")], [0, 1])
	assert_eq(ConstructionTestKit.lying(_world, RECIPE), 1)
	await _assert_items_match(clients, "at the feet")


func test_a_newcomer_sees_the_work_and_a_leaver_is_forgotten() -> void:
	_set_work_sec(LONG_WORK_SEC)
	var clients: Array[NetworkService] = await _start(["alice", "bob"])
	if clients.is_empty():
		return
	var alice_id: String = clients[0].client_state.local_player_id
	_give(clients[0], {"vegetable": 2, "fruit": 1})
	_module(clients[0]).request_start(RECIPE)
	assert_true(await _wait(func() -> bool: return _mirror(clients[1]).recipe_of(alice_id) == RECIPE))
	await _settle()
	var carol: NetworkService = await _cluster.join_client("carol")
	assert_not_null(carol, "carol joined")
	assert_eq(_mirror(carol).recipe_of(alice_id), RECIPE, "it is in the join snapshot")
	assert_true(_mirror(carol).share_of(alice_id) > 0.0 and _mirror(carol).share_of(alice_id) < 0.1, "not from the beginning, not nearly done")
	_cluster.remove_client(clients[0])
	for client: NetworkService in [clients[1], carol]:
		assert_true(await _wait(func() -> bool: return _mirror(client).recipe_of(alice_id).is_empty()), "forgotten")
	assert_eq(_crafting().rows().size(), 0)


func test_a_second_press_does_not_disturb_the_first() -> void:
	var clients: Array[NetworkService] = await _start(["alice"])
	if clients.is_empty():
		return
	_give(clients[0], {"vegetable": 4, "fruit": 2})
	var results: Array[Array] = _results_of(clients[0])
	var endings: Array[Array] = _endings_of(clients[0])
	var first: int = _module(clients[0]).request_start(RECIPE)
	var second: int = _module(clients[0]).request_start(RECIPE)
	assert_true(await _wait(func() -> bool: return not endings.is_empty()), "it ends")
	await _settle()
	assert_eq(results, [[first, true, ""], [second, false, CraftingService.REASON_ALREADY_CRAFTING]] as Array[Array])
	assert_eq([_carried(clients[0], RECIPE), _carried(clients[0], "vegetable")], [1, 2])


func test_a_player_can_stop() -> void:
	_set_work_sec(LONG_WORK_SEC)
	var clients: Array[NetworkService] = await _start(["alice", "bob"])
	if clients.is_empty():
		return
	_give(clients[0], {"vegetable": 2, "fruit": 1})
	var results: Array[Array] = _results_of(clients[0])
	var endings: Array[Array] = _endings_of(clients[1])
	var ids: Array[int] = [_module(clients[0]).request_stop(), _module(clients[0]).request_start(RECIPE), _module(clients[0]).request_stop()]
	assert_true(await _wait(func() -> bool: return results.size() == 3 and not endings.is_empty()))
	assert_eq(results, [[ids[0], false, CraftingService.REASON_NOT_CRAFTING], [ids[1], true, ""], [ids[2], true, ""]] as Array[Array])
	assert_eq(endings, [[clients[0].client_state.local_player_id, RECIPE, CraftingService.STOP_STOPPED]] as Array[Array])
	assert_eq(_carried(clients[0], "vegetable"), 2)


## F-10: the client names the thing, everybody sees the work, and the owner's
## mirror gets the better condition.
func test_a_worn_weapon_is_repaired() -> void:
	var repair: RecipeDefinition = RecipeCatalog.load_directory().get_recipe("repair_metal").duplicate() as RecipeDefinition
	repair.work_sec = WORK_SEC
	_config.recipes.add(repair)
	var clients: Array[NetworkService] = await _start(["alice", "bob"])
	if clients.is_empty():
		return
	var alice: NetworkService = clients[0]
	var alice_id: String = alice.client_state.local_player_id
	_give(alice, {"melee_hatchet": 1, "melee_wrench": 1, "scrap_metal": 5})
	var hatchet: String = ConstructionTestKit.stacks(_world, _world.get_player(alice_id), "melee_hatchet")[0]
	assert_true(_world.inventory.set_item_condition(_bag(alice), hatchet, 0.0).ok)
	var results: Array[Array] = _results_of(alice)
	var bob_endings: Array[Array] = _endings_of(clients[1])
	var bobs: int = _module(clients[1]).request_start("repair_metal", hatchet)
	var refused: Array[Array] = _results_of(clients[1])
	assert_true(await _wait(func() -> bool: return not refused.is_empty()))
	assert_eq(refused, [[bobs, false, CraftingRules.REASON_ITEM_MISSING]] as Array[Array], "nobody repairs what somebody else carries")
	var request_id: int = _module(alice).request_start("repair_metal", hatchet)
	assert_true(await _wait(func() -> bool: return _mirror(clients[1]).recipe_of(alice_id) == "repair_metal"), "bob sees alice at work")
	assert_true(await _wait(func() -> bool: return not bob_endings.is_empty()), "it ends")
	assert_eq(results, [[request_id, true, ""]] as Array[Array])
	assert_eq(bob_endings, [[alice_id, "repair_metal", CraftingService.STOP_FINISHED]] as Array[Array])
	assert_eq([_world.inventory.get_item(hatchet).condition, _carried(alice, "scrap_metal")], [0.5, 1])
	await _assert_items_match(clients, "repaired")


## F-18: the owner's mirror gets the parts, the rounds and the attachment, and nobody else
## can ask for it.
func test_a_gun_is_taken_apart() -> void:
	var apart: RecipeDefinition = RecipeCatalog.load_directory().get_recipe("dismantle_gun").duplicate() as RecipeDefinition
	apart.work_sec = WORK_SEC
	_config.recipes.add(apart)
	var clients: Array[NetworkService] = await _start(["alice", "bob"])
	if clients.is_empty():
		return
	var alice: NetworkService = clients[0]
	var alice_id: String = alice.client_state.local_player_id
	_give(alice, {"gun_k17_service": 1, "melee_wrench": 1})
	var gun: String = ConstructionTestKit.stacks(_world, _world.get_player(alice_id), "gun_k17_service")[0]
	assert_true(_world.inventory.set_item_attachments(_bag(alice), gun, ["att_red_dot"]).ok)
	assert_true(_world.inventory.set_item_firearm_state(_bag(alice), gun, 6, 1.0).ok)
	var refused: Array[Array] = _results_of(clients[1])
	var bobs: int = _module(clients[1]).request_start("dismantle_gun", gun)
	assert_true(await _wait(func() -> bool: return not refused.is_empty()))
	assert_eq(refused, [[bobs, false, CraftingRules.REASON_ITEM_MISSING]] as Array[Array])
	var endings: Array[Array] = _endings_of(alice)
	_module(alice).request_start("dismantle_gun", gun)
	assert_true(await _wait(func() -> bool: return not endings.is_empty()), "it ends")
	assert_eq(endings, [[alice_id, "dismantle_gun", CraftingService.STOP_FINISHED]] as Array[Array])
	assert_eq([_carried(alice, "gun_k17_service"), _carried(alice, "firearm_parts"), _carried(alice, "ammo_9mm"), _carried(alice, "att_red_dot")], [0, 2, 6, 1])
	await _assert_items_match(clients, "taken apart")


func test_malformed_and_hurried_requests_change_nothing() -> void:
	var clients: Array[NetworkService] = await _start(["alice"])
	if clients.is_empty():
		return
	_give(clients[0], {"vegetable": 2, "fruit": 1})
	var results: Array[Array] = _results_of(clients[0])
	var module: CraftingNetModule = _module(clients[0])
	module.send_raw_start("x", RECIPE)
	module.send_raw_start(-1, RECIPE)
	module.send_raw_start(1, 5)
	module.send_raw_start(2, null)
	module.send_raw_start(3, "no_such_recipe")
	module.send_raw_start(4, "s".repeat(5000))
	module.send_raw_start(5, RECIPE, 7)
	assert_true(await _wait(func() -> bool: return _cluster.server.rejected_intent_count() == 7), "every one was refused (%d)" % _cluster.server.rejected_intent_count())
	await _settle()
	assert_eq(results, [
		[1, false, IntentValidator.REASON_BAD_TYPE],
		[2, false, IntentValidator.REASON_BAD_TYPE],
		[3, false, CraftingService.REASON_UNKNOWN_RECIPE],
		[4, false, CraftingService.REASON_UNKNOWN_RECIPE],
		[5, false, IntentValidator.REASON_BAD_TYPE],
	] as Array[Array], "answers go to usable request ids only, in order")
	results.clear()
	for request_id: int in range(10, 10 + CraftingNetModule.BURST * 4):
		module.send_raw_start(request_id, "no_such_recipe")
	assert_true(await _wait(func() -> bool: return results.size() == CraftingNetModule.BURST * 4))
	assert_true(results.any(func(row: Array) -> bool: return row[2] == NetworkService.RATE_LIMITED), "a flood is cut off")
	assert_eq(_crafting().rows().size(), 0)
	assert_eq(_carried(clients[0], "vegetable"), 2)
	# What does not come from the server changes no mirror.
	module._rpc_rows([{"player_id": "player_000001", "recipe_id": RECIPE, "place_id": "", "done": 0.0, "left_sec": 1.0, "reason": ""}])
	module._rpc_result(1, true, "")
	assert_eq(_mirror(clients[0]).recipe_of("player_000001"), "")
	assert_eq(results.size(), CraftingNetModule.BURST * 4)
