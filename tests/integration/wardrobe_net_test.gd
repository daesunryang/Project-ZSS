extends TestCase
## C plan 3E-2 (protocol 31, docs/09 §14.24 "추가 착용"): the wardrobe over
## real ENet (server + 2..3 clients in this process). User (2026-12-16):
## "시작 복장은 기본으로 보관하고, 추가로 획득한 옷만 아이템으로 교체".
##   - an item found in a container is worn, swapped, taken off and the
##     starting outfit restored by requests; every client sees the look to
##     show, only the owner learns which item instance is worn;
##   - dropping, storing and dying (into the body) take a worn item off at once and
##     everybody sees it; picking it up again does not wear it; the next
##     character starts with nothing worn;
##   - what is worn survives a save, a restart and a reconnect;
##   - forged and malformed requests are refused and change nothing.

const WORLD: String = "wardrobe_net_test_world"
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 20
const QUIET_TICKS: int = 40
const GENEROUS_RATE: float = 60.0
const GENEROUS_BURST: int = 60
const LETHAL_DAMAGE: float = 100000.0
const DELAY_SEC: float = 0.5
const HERE: Vector3 = Vector3(1.0, 0.0, 2.0)
const FEMALE_OUTFIT: Dictionary = {"outer": "none", "top": "hoodie", "hat": "trail"}
const MALE_OUTFIT: Dictionary = {"outer": "original", "top": "tee", "hat": "none"}

var _cluster: NetTestCluster = null
var _net_settings: NetworkSettings = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _save_root: String = ""
## A crate the tests put new items into; clients take them out through the
## real container requests (an item a server rule creates is not replicated
## until it moves through an intent).
var _stash_id: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_save_root = ""
	_net_settings = NetworkSettings.new()
	_net_settings.autosave_interval_sec = 0.0
	_net_settings.pickup_intent_rate_per_sec = GENEROUS_RATE
	_net_settings.pickup_intent_burst = GENEROUS_BURST
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
	_config.gameplay.player_spawn_position = HERE
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.survival = SurvivalSettings.new()
	_config.survival.respawn_delay_sec = DELAY_SEC
	_config.noise = NoiseSettings.new()
	_config.player_noise = PlayerNoiseSettings.new()
	_config.player_noise.footstep_loudness = 0.0
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.character = CharacterSettings.new()
	_config.character.create_intent_rate_per_sec = GENEROUS_RATE
	_config.character.create_intent_burst = GENEROUS_BURST
	_config.character.wardrobe_intent_rate_per_sec = GENEROUS_RATE
	_config.character.wardrobe_intent_burst = GENEROUS_BURST
	_config.inventory_net = InventoryNetSettings.new()
	_config.inventory_net.drop_intent_rate_per_sec = GENEROUS_RATE
	_config.inventory_net.drop_intent_burst = GENEROUS_BURST
	_config.containers = ContainerSettings.new()
	_config.containers.search_duration_sec = 0.0
	_config.container_net = ContainerNetSettings.new()
	_config.container_net.container_intent_rate_per_sec = GENEROUS_RATE
	_config.container_net.container_intent_burst = GENEROUS_BURST
	_config.require_character_creation = true
	_cluster = NetTestCluster.new(tree, _net_settings, _config)
	_world = null
	_stash_id = ""


func after_each() -> void:
	if _cluster != null:
		await _cluster.shutdown()
	if not _save_root.is_empty():
		SaveService.remove_tree(_save_root)
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _start_server(persistence: WorldPersistence = null) -> bool:
	if _world == null:
		_world = ServerComposition.create_world(WORLD, _config)
		if _world == null:
			return false
		_world.seed_new_world(_config.dev_seed)
	return _cluster.start_server(_world, persistence) == OK


func _join(player_key: String) -> NetworkService:
	var client: NetworkService = await _cluster.join_client(player_key)
	if client == null:
		fail("%s did not join" % player_key)
	return client


func _module(service: NetworkService) -> CharacterNetModule:
	return service.get_module(CharacterNetModule.MODULE_NAME) as CharacterNetModule


func _mirror(service: NetworkService) -> ClientCharacterState:
	return _module(service).client_state


func _inventory_module(service: NetworkService) -> InventoryNetModule:
	return service.get_module(InventoryNetModule.MODULE_NAME) as InventoryNetModule


func _container_module(service: NetworkService) -> ContainerNetModule:
	return service.get_module(ContainerNetModule.MODULE_NAME) as ContainerNetModule


func _wardrobe() -> WardrobeService:
	return _world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService


func _wait(condition: Callable, timeout_msec: int = WAIT_MSEC) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(timeout_msec)
	while Engine.get_physics_frames() < last_tick:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


func _settle(ticks: int = SETTLE_TICKS) -> void:
	for tick: int in range(ticks):
		await tree.physics_frame


## Creates the client's character with a detailed look: [ok, reason].
func _create(client: NetworkService, character_name: String, sex: String, outfit: Dictionary) -> Array:
	var rows: Array[Array] = []
	_module(client).create_result.connect(func(id: int, ok: bool, reason: String) -> void: rows.append([id, ok, reason]))
	var look: Dictionary = {"sex": sex, "base": {"height": 30}, "outfit": outfit.duplicate()}
	var request_id: int = _module(client).request_create_character(character_name, {"sex": sex}, PackedStringArray(), look)
	if request_id == CharacterNetModule.NO_REQUEST or not await _wait(func() -> bool: return rows.size() >= 1):
		fail("creation not answered")
		return [false, "no_answer"]
	return [rows[0][1], rows[0][2]]


## Sends one wardrobe request through `send` (returns the request id) and
## waits for its answer: [ok, reason, action].
func _ask(client: NetworkService, send: Callable) -> Array:
	var rows: Array[Array] = []
	var listener: Callable = func(id: int, action: String, ok: bool, reason: String) -> void: rows.append([id, action, ok, reason])
	_module(client).wardrobe_result.connect(listener)
	var request_id: Variant = send.call()
	await _wait(func() -> bool: return not rows.is_empty())
	_module(client).wardrobe_result.disconnect(listener)
	if rows.is_empty():
		fail("no answer to a wardrobe request")
		return [false, "no_answer", ""]
	if typeof(request_id) == TYPE_INT and int(request_id) != int(rows[0][0]):
		fail("the answer carries another request id")
	return [rows[0][2], rows[0][3], rows[0][1]]


func _wear(client: NetworkService, item_id: String) -> Array:
	return await _ask(client, func() -> int: return _module(client).request_wear(item_id))


func _take_off(client: NetworkService, slot: String) -> Array:
	return await _ask(client, func() -> int: return _module(client).request_take_off(slot))


func _restore(client: NetworkService) -> Array:
	return await _ask(client, func() -> int: return _module(client).request_restore_start())


## A new item put into the stash crate and taken out by the client through
## the real container requests (open, take, close). Returns its id.
func _pick_up_new(client: NetworkService, definition_id: String) -> String:
	if _stash_id.is_empty():
		_stash_id = _crate(HERE + Vector3(-0.5, 0.0, 0.0))
	var containers: ContainerService = _world.get_system(ContainerService.SYSTEM_ID) as ContainerService
	var item_id: String = _world.inventory.spawn_detached_item(containers.get_container(_stash_id).inventory_id, definition_id, 1)
	var mirror: ClientContainerState = _container_module(client).client_state
	_container_module(client).request_open(_stash_id)
	var listed: bool = await _wait(func() -> bool: return mirror.open_container_id() == _stash_id and mirror.contents().any(func(row: Dictionary) -> bool: return str(row.get("item_instance_id", "")) == item_id))
	if not listed:
		fail("the client never saw %s in the stash" % definition_id)
		return item_id
	_container_module(client).request_take(_stash_id, item_id, 1)
	if not await _wait(func() -> bool: return _carried_by_client(client, item_id)):
		fail("%s was not taken" % definition_id)
	_container_module(client).request_close(_stash_id)
	await _wait(func() -> bool: return mirror.open_container_id().is_empty())
	return item_id


func _carried_by_client(client: NetworkService, item_id: String) -> bool:
	for entry: Dictionary in client.client_state.inventory:
		if str(entry.get("item_instance_id", "")) == item_id:
			return true
	return false


func _kill(player_id: String) -> void:
	var survival: SurvivalService = _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	var result: ActionResult = survival.apply_damage(player_id, DamageInput.create("test", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE))
	if not result.ok:
		fail("test setup: kill failed: " + result.reason)


## True when `client` shows `player_id` with the look the server shows now.
func _shows_server_look(client: NetworkService, player_id: String) -> bool:
	return _mirror(client).look(player_id) == _wardrobe().display_look(player_id) and not _mirror(client).look(player_id).is_empty()


func _assert_all_show(clients: Array, player_id: String, label: String) -> void:
	for client: NetworkService in clients:
		var ok: bool = await _wait(func() -> bool: return _shows_server_look(client, player_id))
		assert_true(ok, "%s: %s shows %s as the server does" % [label, client.client_state.local_player_id, player_id])


func _outfit_seen(client: NetworkService, player_id: String) -> Dictionary:
	return _mirror(client).look(player_id).get(SurvivorLook.KEY_OUTFIT, {})


func _crate(at: Vector3) -> String:
	(_world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).load_cell_now(_world, _world.cell_id_at(at))
	var containers: ContainerService = _world.get_system(ContainerService.SYSTEM_ID) as ContainerService
	var crate: ActionResult = containers.create_container(_world, "dev_crate", at, "wear_household")
	if not crate.ok:
		fail("test setup: crate refused: " + crate.reason)
	return str(crate.event.get("container_id", ""))


# ------------------------------------------------------------ 1. found, worn, swapped, restored

func test_a_found_item_is_worn_swapped_taken_off_and_the_start_restored() -> void:
	assert_true(_start_server(), "server started")
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	assert_eq(await _create(a, "Alice", "female", FEMALE_OUTFIT), [true, ""])
	assert_eq(await _create(b, "Bob", "male", MALE_OUTFIT), [true, ""])
	var start_look: Dictionary = _world.get_player(alice_id).character.look.duplicate(true)
	assert_eq(_world.inventory.items_in_inventory(_world.get_player(alice_id).inventory_id).size(), 0, "the starting outfit grants no item")
	await _assert_all_show([a, b], alice_id, "created")

	# Found: a crate rolls the clothing table; alice takes what it held.
	var crate_id: String = _crate(HERE + Vector3(0.5, 0.0, 0.0))
	_container_module(a).request_open(crate_id)
	assert_true(await _wait(func() -> bool: return _container_module(a).client_state.open_container_id() == crate_id and not _container_module(a).client_state.contents().is_empty()), "alice searched the crate")
	var found: Dictionary = _container_module(a).client_state.contents()[0] if not _container_module(a).client_state.contents().is_empty() else {}
	var found_id: String = str(found.get("item_instance_id", ""))
	var found_wearable: WearableDefinition = _config.wearables.for_item(str(found.get("definition_id", "")))
	assert_not_null(found_wearable, "the crate held clothing: " + str(found.get("definition_id", "")))
	if found_wearable == null:
		return
	_container_module(a).request_take(crate_id, found_id, 1)
	assert_true(await _wait(func() -> bool: return _carried_by_client(a, found_id)), "alice carries what she found")
	_container_module(a).request_close(crate_id)

	# Worn: everybody sees it, only alice knows which item it is.
	var worn_found: Array = await _wear(a, found_id)
	if found_wearable.slot == "outer":
		assert_eq(worn_found, [false, WardrobeService.REASON_JACKET_NEEDS_TEE, CharacterNetModule.ACTION_WEAR], "a jacket over the hoodie is refused")
	else:
		assert_eq(worn_found, [true, "", CharacterNetModule.ACTION_WEAR])
		await _assert_all_show([a, b], alice_id, "found item worn")
		assert_true(await _wait(func() -> bool: return _mirror(a).own_worn() == {found_wearable.slot: found_id}), "the owner's row names the item")
		assert_true((await _restore(a))[0], "back to the start")
	# A known cap and beanie, picked up through the real pickup request.
	var cap: String = await _pick_up_new(a, "wear_cap")
	var beanie: String = await _pick_up_new(a, "wear_beanie")
	assert_eq(await _wear(a, cap), [true, "", CharacterNetModule.ACTION_WEAR])
	await _assert_all_show([a, b], alice_id, "cap")
	assert_eq(_outfit_seen(b, alice_id)["hat"], "cap", "bob sees the cap")
	assert_eq(_mirror(b).own_worn(), {}, "bob is told nothing about alice's items")
	var server_module: CharacterNetModule = _module(_cluster.server)
	assert_false(server_module._make_row(alice_id, bob_id).has(ClientCharacterState.KEY_WORN), "no worn ids in bob's copy")
	assert_eq(server_module._make_row(alice_id, alice_id)[ClientCharacterState.KEY_WORN], {"hat": cap})
	assert_true(await _wait(func() -> bool: return _mirror(a).own_worn() == {"hat": cap}))
	# Swapped: the beanie takes the cap's place; the cap stays carried.
	assert_eq(await _wear(a, beanie), [true, "", CharacterNetModule.ACTION_WEAR])
	await _assert_all_show([a, b], alice_id, "beanie")
	assert_eq(_outfit_seen(b, alice_id)["hat"], "beanie")
	assert_true(_carried_by_client(a, cap), "the cap is still carried")
	# Taken off: the starting hat shows again.
	assert_eq(await _take_off(a, "hat"), [true, "", CharacterNetModule.ACTION_TAKE_OFF])
	await _assert_all_show([a, b], alice_id, "taken off")
	assert_eq(_outfit_seen(b, alice_id)["hat"], "trail", "her own trail hat again")
	# Restored: two worn, one press.
	var watch: String = await _pick_up_new(a, "wear_watch")
	assert_true((await _wear(a, cap))[0])
	assert_true((await _wear(a, watch))[0])
	assert_true(await _wait(func() -> bool: return _mirror(a).own_worn() == {"hat": cap, "wrist": watch}))
	assert_eq(await _restore(a), [true, "", CharacterNetModule.ACTION_RESTORE_START])
	await _assert_all_show([a, b], alice_id, "restored")
	assert_eq(_mirror(b).look(alice_id), CharacterNetModule.sendable_look(_world.get_player(alice_id).character), "exactly the starting look")
	assert_eq(_world.get_player(alice_id).character.look, start_look, "the starting look never changed")
	assert_true(await _wait(func() -> bool: return _mirror(a).own_worn().is_empty()))

	# Nothing is resent while nothing changes.
	var changes: Array = [0]
	_mirror(b).changed.connect(func() -> void: changes[0] += 1)
	await _settle(QUIET_TICKS)
	assert_eq(changes[0], 0, "no row per tick")

	# A late joiner and a reconnect get the current look; worn ids stay private.
	assert_true((await _wear(a, beanie))[0])
	var c: NetworkService = await _join("carol")
	if c == null:
		return
	assert_eq(_outfit_seen(c, alice_id)["hat"], "beanie", "from the join snapshot")
	assert_eq(_mirror(c).own_worn(), {})
	_cluster.remove_client(a)
	assert_true(await _wait(func() -> bool: return not _world.is_player_connected(alice_id)), "alice left")
	var a2: NetworkService = await _join("alice")
	if a2 == null:
		return
	assert_eq(_mirror(a2).own_worn(), {"hat": beanie}, "alice still knows what she wears")
	await _assert_all_show([a2, b, c], alice_id, "reconnected")
	assert_eq(_mirror(a2).rejected_payload_count + _mirror(b).rejected_payload_count + _mirror(c).rejected_payload_count, 0, "every row was accepted")
	if found_wearable.slot == "outer":
		assert_eq(_cluster.server.rejected_intent_count(), 1, "only the jacket was refused")
	else:
		assert_eq(_cluster.server.rejected_intent_count(), 0, "nothing was refused on the way")


# ------------------------------------------------------------ 2. leaving the inventory

func test_drop_container_and_death_take_worn_items_off_and_the_dead_body_keeps_its_look() -> void:
	assert_true(_start_server(), "server started")
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	assert_eq(await _create(a, "Alice", "male", MALE_OUTFIT), [true, ""])
	assert_eq(await _create(b, "Bob", "female", FEMALE_OUTFIT), [true, ""])
	var cap: String = await _pick_up_new(a, "wear_cap")
	var watch: String = await _pick_up_new(a, "wear_watch")
	var scarf: String = await _pick_up_new(a, "wear_scarf")
	for item_id: String in [cap, watch, scarf]:
		assert_true((await _wear(a, item_id))[0], "wear " + item_id)
	await _assert_all_show([a, b], alice_id, "dressed")
	assert_eq(_outfit_seen(b, alice_id)["hat"], "cap")
	# Dropped: off at once, for everybody; picked up again: not worn.
	_inventory_module(a).request_drop(cap)
	assert_true(await _wait(func() -> bool: return _outfit_seen(b, alice_id).get("hat", "") == "none"), "bob sees the cap gone")
	assert_false(_wardrobe().worn_items(alice_id).has("hat"))
	assert_true(await _wait(func() -> bool: return not _mirror(a).own_worn().has("hat")))
	a.request_pickup(cap)
	assert_true(await _wait(func() -> bool: return _carried_by_client(a, cap)), "picked up again")
	await _settle()
	assert_false(_wardrobe().worn_items(alice_id).has("hat"), "picking up does not wear it")
	assert_eq(_outfit_seen(b, alice_id)["hat"], "none")
	# Stored: putting the watch into a crate takes it off.
	var crate_id: String = _crate(HERE + Vector3(0.5, 0.0, 0.0))
	_container_module(a).request_open(crate_id)
	assert_true(await _wait(func() -> bool: return _container_module(a).client_state.open_container_id() == crate_id), "crate open")
	_container_module(a).request_put(crate_id, watch, 1)
	assert_true(await _wait(func() -> bool: return _outfit_seen(b, alice_id).get("wrist", "") == "none"), "bob sees the watch gone")
	assert_eq(_wardrobe().worn_items(alice_id), {"neck": scarf})
	_container_module(a).request_close(crate_id)
	# Died: the scarf goes into the body (corpse-loot, user: "옷은 시체가
	# 가지고 있게") and the dead body keeps what it wore (C plan step 5).
	_kill(alice_id)
	assert_true(await _wait(func() -> bool: return not _carried_by_client(a, scarf)), "the scarf left the inventory")
	assert_eq(_wardrobe().worn_items(alice_id), {})
	assert_false(_world.inventory.world_item_ids().has(scarf), "nothing lies on the ground")
	var containers: ContainerService = _world.get_system(ContainerService.SYSTEM_ID) as ContainerService
	var body_id: String = containers.container_id_of_source(ContainerService.body_source_key(ContainerInstance.BODY_KIND_PLAYER, alice_id, PlayerState.FIRST_CHARACTER_GENERATION))
	assert_false(body_id.is_empty(), "alice left a body")
	if not body_id.is_empty():
		assert_eq(_world.inventory.get_item(scarf).location_id, containers.get_container(body_id).inventory_id, "the scarf is in it")
	await _settle()
	assert_eq(_outfit_seen(b, alice_id).get("neck", ""), "scarf", "bob still sees the scarf on the dead body")
	assert_eq(_outfit_seen(a, alice_id).get("neck", ""), "scarf", "alice too")
	assert_true(await _wait(func() -> bool: return _mirror(a).can_create_character()), "alice may create the next character")
	assert_eq(await _create(a, "Second", "female", FEMALE_OUTFIT), [true, ""])
	await _assert_all_show([a, b], alice_id, "next character")
	assert_eq(_mirror(a).own_worn(), {})
	assert_eq(_outfit_seen(b, alice_id)["hat"], "trail", "the new character's own outfit")
	assert_eq(_mirror(a).rejected_payload_count + _mirror(b).rejected_payload_count, 0)


# ------------------------------------------------------------ 3. refusals

func test_forged_and_malformed_wardrobe_requests_change_nothing() -> void:
	assert_true(_start_server(), "server started")
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	# Before a character: nothing to dress.
	assert_eq(await _restore(a), [false, WardrobeService.REASON_NO_DETAILED_LOOK, CharacterNetModule.ACTION_RESTORE_START])
	assert_eq(await _create(a, "Alice", "female", FEMALE_OUTFIT), [true, ""])
	assert_eq(await _create(b, "Bob", "male", MALE_OUTFIT), [true, ""])
	var cap: String = await _pick_up_new(a, "wear_cap")
	var bobs_watch: String = await _pick_up_new(b, "wear_watch")
	var water: String = await _pick_up_new(a, "dev_water_bottle")
	assert_true((await _wear(a, cap))[0])
	await _assert_all_show([a, b], alice_id, "cap")
	var look_before: Dictionary = _mirror(b).look(alice_id)
	var rejected_before: int = _cluster.server.rejected_intent_count()
	# Refused by the rules (each answered, counted, nothing changes).
	var rule_cases: Array = [
		[func() -> int: return _module(a).request_wear(bobs_watch), InventoryService.REASON_NOT_IN_INVENTORY],
		[func() -> int: return _module(a).request_wear(water), WardrobeService.REASON_NOT_WEARABLE],
		[func() -> int: return _module(a).request_wear(cap), WardrobeService.REASON_ALREADY_WORN],
		[func() -> int: return _module(a).request_wear("item_999999"), InventoryService.REASON_UNKNOWN_ITEM],
		[func() -> int: return _module(a).request_take_off("crown"), WardrobeService.REASON_UNKNOWN_SLOT],
		[func() -> int: return _module(a).request_take_off("wrist"), WardrobeService.REASON_NOTHING_WORN],
	]
	for case: Array in rule_cases:
		var answer: Array = await _ask(a, case[0])
		assert_eq([answer[0], answer[1]], [false, case[1]], str(case[1]))
	# Malformed (refused before the rules).
	var raw_cases: Array = [
		[7, "dance", "hat", CharacterNetModule.REASON_BAD_ACTION],
		[8, "wear", "", CharacterNetModule.REASON_BAD_ACTION],
		[9, "restore_start", "hat", CharacterNetModule.REASON_BAD_ACTION],
		[10, "wear", "x".repeat(WardrobeService.ITEM_ID_MAX_LENGTH + 1), CharacterNetModule.REASON_PAYLOAD_TOO_LARGE],
		[11, "wear", 5, IntentValidator.REASON_BAD_TYPE],
		[-1, "wear", cap, ""],
		["12", "wear", cap, ""],
	]
	for case: Array in raw_cases:
		var rows: Array[Array] = []
		var listener: Callable = func(id: int, _action: String, ok: bool, reason: String) -> void: rows.append([id, ok, reason])
		_module(a).wardrobe_result.connect(listener)
		_module(a).send_raw_wardrobe_request(case[0], case[1], case[2])
		if str(case[3]).is_empty():
			await _settle()
			assert_eq(rows.size(), 0, "no answer to an unusable request id %s" % str(case[0]))
		else:
			assert_true(await _wait(func() -> bool: return not rows.is_empty()), "answered %s" % str(case).left(80))
			assert_eq(rows[0] if not rows.is_empty() else [], [case[0], false, case[3]], str(case).left(80))
		_module(a).wardrobe_result.disconnect(listener)
	# Bob cannot take alice's cap off: the actor is the sender, never an argument.
	assert_eq(await _take_off(b, "hat"), [false, WardrobeService.REASON_NOTHING_WORN, CharacterNetModule.ACTION_TAKE_OFF])
	await _settle()
	assert_eq(_wardrobe().worn_items(alice_id), {"hat": cap}, "alice still wears her cap")
	assert_eq(_wardrobe().worn_items(bob_id), {})
	assert_eq(_mirror(b).look(alice_id), look_before, "nobody saw a change")
	assert_eq(_cluster.server.rejected_intent_count() - rejected_before, rule_cases.size() + raw_cases.size() + 1, "every refusal counted")
	# A dead character cannot change clothes.
	_kill(alice_id)
	assert_eq((await _take_off(a, "hat"))[1], SurvivalService.REASON_PLAYER_DEAD)


func test_a_wardrobe_flood_is_rate_limited_and_premature_requests_refused() -> void:
	_config.character.wardrobe_intent_rate_per_sec = 0.5
	_config.character.wardrobe_intent_burst = 2
	assert_true(_start_server(), "server started")
	var early: NetworkService = _cluster.add_client("mallory", false)
	await _cluster.wait_until(func() -> bool: return early.multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and early.multiplayer.get_unique_id() != 1)
	_module(early).send_raw_wardrobe_request(1, "restore_start", "")
	assert_true(await _cluster.wait_until(func() -> bool: return _cluster.server.rejected_intent_count(NetworkService.NOT_JOINED) >= 1), "a request before the join is refused")
	var a: NetworkService = await _join("alice")
	if a == null:
		return
	assert_eq(await _create(a, "Alice", "female", FEMALE_OUTFIT), [true, ""])
	var reasons: Array[String] = []
	for index: int in range(4):
		reasons.append(str((await _take_off(a, "hat"))[1]))
	assert_eq(reasons, [WardrobeService.REASON_NOTHING_WORN, WardrobeService.REASON_NOTHING_WORN, NetworkService.RATE_LIMITED, NetworkService.RATE_LIMITED] as Array[String])


# ------------------------------------------------------------ 4. saved

func test_what_is_worn_survives_a_save_a_restart_and_a_reconnect() -> void:
	_save_root = "user://test_saves/wardrobe_net_%d" % Time.get_ticks_usec()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_save_root), _config)
	_world = persistence.load_or_create(WORLD)
	assert_not_null(_world)
	if _world == null:
		return
	assert_true(_start_server(persistence), "server started")
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	assert_eq(await _create(a, "Alice", "female", FEMALE_OUTFIT), [true, ""])
	assert_eq(await _create(b, "Bob", "male", MALE_OUTFIT), [true, ""])
	var cap: String = await _pick_up_new(a, "wear_cap")
	var tee: String = await _pick_up_new(a, "wear_tee")
	var save: SaveService = SaveService.new(_save_root)
	var generation: int = save.current_generation(WORLD)
	assert_true((await _wear(a, cap))[0])
	assert_true((await _wear(a, tee))[0])
	assert_true(await _wait(func() -> bool: return save.current_generation(WORLD) > generation), "an accepted request saved the world")
	await _settle()
	var saved: Dictionary = save.load_world(WORLD)
	assert_eq(saved["error"], OK)
	var fragment: Dictionary = (((saved["players"] as Dictionary)[alice_id] as Dictionary).get("systems", {}) as Dictionary).get(WardrobeService.SYSTEM_ID, {})
	assert_eq(fragment.get(WardrobeService.KEY_WORN, {}), {"hat": cap, "top": tee}, "the player file holds the references")
	var held: int = _world.inventory.items_in_inventory(_world.get_player(alice_id).inventory_id).size()

	await _cluster.shutdown()
	_cluster = null
	_world = WorldPersistence.new(SaveService.new(_save_root), _config).load_or_create(WORLD)
	assert_not_null(_world, "restored")
	if _world == null:
		return
	assert_eq(_wardrobe().worn_items(alice_id), {"hat": cap, "top": tee})
	assert_eq(_world.inventory.items_in_inventory(_world.get_player(alice_id).inventory_id).size(), held, "no item was made or copied")
	_cluster = NetTestCluster.new(tree, _net_settings, _config)
	assert_true(_start_server(WorldPersistence.new(SaveService.new(_save_root), _config)), "server restarted")
	var b2: NetworkService = await _join("bob")
	var a2: NetworkService = await _join("alice")
	if a2 == null or b2 == null:
		return
	assert_eq(_mirror(a2).own_worn(), {"hat": cap, "top": tee})
	await _assert_all_show([a2, b2], alice_id, "after the restart")
	assert_eq(_outfit_seen(b2, alice_id)["top"], "tee")
	assert_eq(_outfit_seen(b2, alice_id)["hat"], "cap")


# ------------------------------------------------------------ 5. pure checks

func test_request_shape_rows_and_settings() -> void:
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, "wear", "item_000001"), "")
	assert_eq(CharacterNetModule.validate_wardrobe_request(0, "take_off", "hat"), "")
	assert_eq(CharacterNetModule.validate_wardrobe_request(2, "restore_start", ""), "")
	assert_eq(CharacterNetModule.validate_wardrobe_request(1.0, "wear", "a"), IntentValidator.REASON_BAD_TYPE)
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, &"wear", "a"), IntentValidator.REASON_BAD_TYPE)
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, "wear", null), IntentValidator.REASON_BAD_TYPE)
	assert_eq(CharacterNetModule.validate_wardrobe_request(-1, "wear", "a"), IntentValidator.REASON_BAD_SEQUENCE)
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, "steal", "a"), CharacterNetModule.REASON_BAD_ACTION)
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, "take_off", ""), CharacterNetModule.REASON_BAD_ACTION)
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, "restore_start", "x"), CharacterNetModule.REASON_BAD_ACTION)
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, "wear", "x".repeat(65)), CharacterNetModule.REASON_PAYLOAD_TOO_LARGE)
	var service: NetworkService = NetworkService.new()
	assert_eq(ServerComposition.install_net_modules(service, CompositionConfig.from_defaults()), OK)
	assert_eq(_module(service).request_wear("item_000001"), CharacterNetModule.NO_REQUEST, "nothing is sent while not joined")
	service.free()
	var settings: CharacterSettings = CharacterSettings.load_or_default()
	assert_true(settings.wardrobe_intent_rate_per_sec > 0.0 and settings.wardrobe_intent_burst >= 1)
	assert_true(settings.save_after_wardrobe)
	assert_eq(settings.validate().size(), 0)
	var broken: CharacterSettings = CharacterSettings.new()
	broken.wardrobe_intent_rate_per_sec = 0.0
	assert_true(broken.validate().size() > 0)

	# Mirror rows: "worn" only in the own row, with a look, known slots.
	var mirror: ClientCharacterState = ClientCharacterState.new(_config.character, _config.appearance)
	var female: Dictionary = _config.appearance.default_selection()
	female["sex"] = "female"
	var look: Dictionary = SurvivorLook.check_document({"sex": "female", "outfit": {"hat": "cap"}}).event["look"]
	var own: Dictionary = {"player_id": "player_000001", "name": "Alice", "appearance": female, "character_generation": 1, "look": look, "traits": [], "worn": {"hat": "item_000007"}}
	assert_true(mirror.apply_join("player_000001", {"schema_version": ClientCharacterState.SCHEMA_VERSION, "characters": [own], "self": {"can_create": false, "reason": "character_alive"}}))
	assert_eq(mirror.own_worn(), {"hat": "item_000007"})
	mirror.own_worn()["hat"] = "changed"
	assert_eq(mirror.own_worn(), {"hat": "item_000007"}, "a copy")
	var bad: Array = []
	var foreign: Dictionary = own.duplicate(true)
	foreign["player_id"] = "player_000002"
	foreign.erase("traits")
	bad.append(foreign)
	for broken_worn: Variant in [{}, {"crown": "item_1"}, {"hat": ""}, {"hat": 5}, {"hat": "x".repeat(65)}, ["hat"]]:
		var row: Dictionary = own.duplicate(true)
		row["worn"] = broken_worn
		bad.append(row)
	var lookless: Dictionary = own.duplicate(true)
	lookless.erase("look")
	bad.append(lookless)
	assert_eq(mirror.apply_rows(bad), 0, "foreign, malformed and lookless worn maps are refused")
	assert_false(mirror.has_character("player_000002"))
	assert_eq(mirror.own_worn(), {"hat": "item_000007"})
	var undressed: Dictionary = own.duplicate(true)
	undressed.erase("worn")
	assert_eq(mirror.apply_rows([undressed]), 1)
	assert_eq(mirror.own_worn(), {}, "a row without worn means nothing is worn")
