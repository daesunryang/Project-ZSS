extends TestCase
## C plan 3C (protocol 30): the detailed SurvivorLook over real ENet (server
## + 2..3 clients in this process). A creation request may carry a look;
## the server checks it (3B) and every client mirror gets the same complete
## document, on creation, on the join snapshot of a late joiner, after a
## reconnect and after a restart. A character without one stays a 13-slot
## character everywhere, a next character never keeps the old look, a
## saved look today's data refuses stays in the save but is not sent, and
## bad requests and bad rows change nothing.

const WORLD: String = "survivor_look_net_test_world"
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 20
const QUIET_TICKS: int = 40
const GENEROUS_RATE: float = 60.0
const GENEROUS_BURST: int = 60
const LETHAL_DAMAGE: float = 100000.0
const DELAY_SEC: float = 1.0

var _cluster: NetTestCluster = null
var _net_settings: NetworkSettings = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _save_root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_save_root = ""
	_net_settings = NetworkSettings.new()
	_net_settings.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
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
	_config.require_character_creation = true
	_cluster = NetTestCluster.new(tree, _net_settings, _config)
	_world = null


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


## Sends one request through the real RPC path and waits: [ok, reason].
func _send(client: NetworkService, request_id: Variant, character_name: Variant, appearance: Variant, traits: Variant, look: Variant) -> Array:
	var rows: Array[Array] = []
	_module(client).create_result.connect(func(id: int, ok: bool, reason: String) -> void: rows.append([id, ok, reason]))
	_module(client).send_raw_create_request(request_id, character_name, appearance, traits, look)
	if not await _wait(func() -> bool: return rows.size() >= 1):
		fail("no answer to %s" % str(look).left(60))
		return [false, "no_answer"]
	return [rows[0][1], rows[0][2]]


## The public request API (what a creation screen calls).
func _create(client: NetworkService, character_name: String, appearance: Dictionary, look: Dictionary = {}, traits: PackedStringArray = PackedStringArray()) -> Array:
	var rows: Array[Array] = []
	_module(client).create_result.connect(func(id: int, ok: bool, reason: String) -> void: rows.append([id, ok, reason]))
	var request_id: int = _module(client).request_create_character(character_name, appearance, traits, look)
	if request_id == CharacterNetModule.NO_REQUEST or not await _wait(func() -> bool: return rows.size() >= 1):
		fail("request not answered")
		return [false, "no_answer"]
	return [rows[0][1], rows[0][2]]


func _kill(player_id: String) -> void:
	var survival: SurvivalService = _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	var result: ActionResult = survival.apply_damage(player_id, DamageInput.create("test", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE))
	if not result.ok:
		fail("test setup: kill failed: " + result.reason)


func _extreme_look(sex: String, low: bool, base: Dictionary = {}, outfit: Dictionary = {}) -> Dictionary:
	var sliders: Dictionary = {}
	for key: String in SurvivorLook.SLIDERS:
		sliders[key] = roundi(SurvivorLook.SLIDERS[key] * SurvivorLook.SLIDER_STEPS) if low else SurvivorLook.SLIDER_STEPS
	sliders.merge(base, true)
	return SurvivorLook.check_document({"sex": sex, "base": sliders, "outfit": outfit}).event.get("look", {})


## "" when `client` mirrors the character of `player_id` as the server
## would send it (name, appearance, look), otherwise what differs.
func _mismatch(client: NetworkService, player_id: String) -> String:
	var state: PlayerState = _world.get_player(player_id)
	var mirror: ClientCharacterState = _mirror(client)
	if not mirror.has_character(player_id):
		return "no character of %s" % player_id
	if mirror.character_name(player_id) != state.character.name or mirror.appearance(player_id) != state.character.appearance:
		return "name or appearance"
	var expected: Dictionary = CharacterNetModule.sendable_look(state.character)
	if mirror.look(player_id) != expected:
		return "look %s vs %s" % [str(mirror.look(player_id)).left(80), str(expected).left(80)]
	return ""


func _assert_agree(clients: Array, player_ids: Array, label: String) -> void:
	for client: NetworkService in clients:
		for player_id: String in player_ids:
			var ok: bool = await _wait(func() -> bool: return _mismatch(client, player_id).is_empty())
			assert_true(ok, "%s: %s sees %s (%s)" % [label, client.client_state.local_player_id, player_id, _mismatch(client, player_id)])


# ------------------------------------------------------------ creating

func test_a_created_look_reaches_every_client_and_late_joiners() -> void:
	assert_true(_start_server(), "server started")
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	var alice_look: Dictionary = _extreme_look("female", true, {"hair": "long"}, {"outer": "none", "top": "hoodie", "hat": "trail", "bag": "pack", "gloves": "work"})
	var held_before: int = _world.inventory.items_in_inventory(_world.get_player(alice_id).inventory_id).size()
	assert_eq(await _create(a, "Alice", {"sex": "female"}, alice_look, PackedStringArray(["clumsy", "quick_hands"])), [true, ""])
	# Bob: the earlier 13-slot request.
	assert_eq(await _create(b, "Bob", {"top_color": "navy", "beard": "goatee"}), [true, ""])
	await _assert_agree([a, b], [alice_id, bob_id], "created")
	assert_eq(_world.get_player(alice_id).character.look, alice_look, "the server keeps the request's look")
	assert_eq(_mirror(b).look(alice_id), alice_look, "bob sees alice's detailed look")
	assert_eq(_mirror(b).look(alice_id)["base"]["jaw"], -100)
	assert_eq(_mirror(a).look(bob_id), {}, "bob has none: his 13 slots are what is shown")
	assert_eq(_mirror(a).appearance(bob_id)["beard"], "goatee")
	assert_eq(_world.inventory.items_in_inventory(_world.get_player(alice_id).inventory_id).size(), held_before, "the outfit is no item")
	# Private data stays private: traits only in the owner's row.
	assert_eq(Array(_mirror(a).own_traits()), ["clumsy", "quick_hands"])
	assert_eq(Array(_mirror(b).own_traits()), [])
	var server_module: CharacterNetModule = _module(_cluster.server)
	assert_false(server_module._make_row(alice_id, bob_id).has(ClientCharacterState.KEY_TRAITS), "no traits in bob's copy of alice's row")
	assert_true(server_module._make_row(alice_id, bob_id).has(ClientCharacterState.KEY_LOOK), "the look is public like the appearance")
	# Mirrors hand out independent copies.
	_mirror(b).look(alice_id)["base"]["jaw"] = 0
	assert_eq(_mirror(b).look(alice_id)["base"]["jaw"], -100)
	assert_eq(_mirror(a).look(alice_id), _mirror(b).look(alice_id))

	# Nothing is resent while nothing changes.
	var changes: Array = [0]
	_mirror(b).changed.connect(func() -> void: changes[0] += 1)
	await _settle(QUIET_TICKS)
	assert_eq(changes[0], 0, "no row per tick")

	# A late joiner gets the look in its join snapshot, and again after it reconnects.
	var c: NetworkService = await _join("carol")
	if c == null:
		return
	var carol_id: String = c.client_state.local_player_id
	assert_eq(_mirror(c).look(alice_id), alice_look, "straight from the join snapshot")
	assert_eq(_mirror(c).look(bob_id), {})
	_cluster.remove_client(c)
	assert_true(await _wait(func() -> bool: return not _world.is_player_connected(carol_id)), "carol left")
	var c2: NetworkService = await _join("carol")
	if c2 == null:
		return
	assert_eq(_mirror(c2).look(alice_id), alice_look)
	# Alice herself reconnects and sees her own look.
	_cluster.remove_client(a)
	assert_true(await _wait(func() -> bool: return not _world.is_player_connected(alice_id)), "alice left")
	var a2: NetworkService = await _join("alice")
	if a2 == null:
		return
	await _assert_agree([a2, b, c2], [alice_id, bob_id], "reconnected")
	assert_eq(_mirror(a2).look(alice_id), alice_look)
	assert_eq(Array(_mirror(a2).own_traits()), ["clumsy", "quick_hands"])
	assert_eq(_mirror(b).rejected_payload_count + _mirror(c2).rejected_payload_count + _mirror(a2).rejected_payload_count, 0, "no row was refused")
	assert_eq(_cluster.server.rejected_intent_count(), 0)


func test_the_next_character_does_not_keep_the_old_look() -> void:
	assert_true(_start_server(), "server started")
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	var masked: Dictionary = _extreme_look("male", false, {"beard": "full", "beard_color": "gray"}, {"mask": "cloth"})
	assert_eq(await _create(a, "First", {"sex": "male", "beard": "full"}, masked), [true, ""])
	await _assert_agree([a, b], [alice_id], "first")
	assert_eq(_mirror(b).look(alice_id)["base"]["beard"], "full", "the beard under the mask is sent")
	_kill(alice_id)
	assert_true(await _wait(func() -> bool: return _mirror(a).can_create_character()), "alice may create the next character")
	assert_eq(await _create(a, "Second", {"top_color": "red"}), [true, ""])
	await _assert_agree([a, b], [alice_id], "second")
	assert_eq(_mirror(b).look(alice_id), {}, "the dead character's look is gone")
	assert_eq(_mirror(a).look(alice_id), {})
	assert_eq(_mirror(a).character_generation(alice_id), 2)
	_kill(alice_id)
	assert_true(await _wait(func() -> bool: return _mirror(a).can_create_character()))
	var third: Dictionary = _extreme_look("female", false)
	assert_eq(await _create(a, "Third", {"sex": "female"}, third), [true, ""])
	await _assert_agree([a, b], [alice_id], "third")
	assert_eq(_mirror(b).look(alice_id), third)


# ------------------------------------------------------------ refusals

func test_bad_look_requests_are_refused_and_change_nothing() -> void:
	assert_true(_start_server(), "server started")
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	var too_wide: Dictionary = {}
	for index: int in range(CharacterProfile.LOOK_MAX_ENTRIES + 1):
		too_wide["k%d" % index] = 0
	var cases: Array = [
		[[], IntentValidator.REASON_BAD_TYPE],
		["female", IntentValidator.REASON_BAD_TYPE],
		[{"sex": "male", "base": [1]}, IntentValidator.REASON_BAD_TYPE],
		[{"sex": "male", "base": {"jaw": [1]}}, IntentValidator.REASON_BAD_TYPE],
		[{"sex": "male", "base": too_wide}, CharacterNetModule.REASON_PAYLOAD_TOO_LARGE],
		[{"sex": "x".repeat(AppearanceSlot.ID_MAX_LENGTH + 1)}, CharacterNetModule.REASON_PAYLOAD_TOO_LARGE],
		[{"sex": "male", "base": {}, "outfit": {}, "extra": {}}, CharacterNetModule.REASON_PAYLOAD_TOO_LARGE],
		[{"sex": "male", "base": {"jaw": 1000}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"sex": "male", "outfit": {"hat": "crown"}}, SurvivorLook.REASON_UNKNOWN_OPTION],
		[{"sex": "female"}, CharacterRules.REASON_LOOK_SEX_MISMATCH],
		[{"sex": "female", "base": {"beard": "full"}}, SurvivorLook.REASON_BEARD_NOT_ALLOWED],
	]
	for case: Array in cases:
		assert_eq(await _send(a, 1, "Alice", {"sex": "male"}, [], case[0]), [false, case[1]], str(case[0]).left(60))
	assert_false(_world.has_character(alice_id), "nothing was created")
	await _settle()
	assert_false(_mirror(b).has_character(alice_id), "nobody heard of alice")
	assert_eq(_cluster.server.rejected_intent_count(), cases.size(), "every refusal counted")
	# Then a good one works (null look: the earlier request).
	assert_eq(await _send(a, 2, "Alice", {"sex": "male"}, [], null), [true, ""])
	assert_false(_world.get_player(alice_id).character.has_look())


func test_a_client_of_the_previous_protocol_is_refused() -> void:
	assert_eq(BuildInfo.PROTOCOL_VERSION, 36, "the look argument and row key came with protocol 30, the wardrobe intent with 31")
	assert_true(_start_server(), "server started")
	var old: NetworkService = _cluster.add_client("mallory", false)
	var reasons: Array[String] = []
	old.join_rejected.connect(func(reason: String) -> void: reasons.append(reason))
	await _cluster.wait_until(func() -> bool: return old.multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and old.multiplayer.get_unique_id() != 1)
	old.send_join_request(BuildInfo.PROTOCOL_VERSION - 1, BuildInfo.game_version(), "mallory")
	await _cluster.wait_until(func() -> bool: return reasons.size() > 0)
	assert_eq(reasons, [IntentValidator.REASON_PROTOCOL_MISMATCH] as Array[String])
	assert_eq(_cluster.server.joined_peer_count(), 0)


# ------------------------------------------------------------ saved looks

func test_looks_survive_a_restart_and_a_refused_saved_look_is_not_sent() -> void:
	_save_root = "user://test_saves/survivor_look_net_%d" % Time.get_ticks_usec()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_save_root), _config)
	_world = persistence.load_or_create(WORLD)
	assert_not_null(_world)
	if _world == null:
		return
	assert_true(_start_server(persistence), "server started")
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	var c: NetworkService = await _join("carol")
	if a == null or b == null or c == null:
		return
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	var carol_id: String = c.client_state.local_player_id
	var alice_look: Dictionary = _extreme_look("female", true)
	var bob_look: Dictionary = _extreme_look("male", false, {"beard": "stubble"}, {"glasses": "round"})
	assert_eq(await _create(a, "Alice", {"sex": "female"}, alice_look), [true, ""])
	assert_eq(await _create(b, "Bob", {"sex": "male"}, bob_look), [true, ""])
	assert_eq(await _create(c, "Carol", {"top_color": "yellow"}), [true, ""])
	var saved: Dictionary = SaveService.new(_save_root).load_world(WORLD)
	assert_eq(int(((saved["players"] as Dictionary)[alice_id] as Dictionary)[PlayerState.KEY_CHARACTER]["look"]["base"]["jaw"]), -100, "the creation saved the look")

	await _cluster.shutdown()
	_cluster = null
	_world = WorldPersistence.new(SaveService.new(_save_root), _config).load_or_create(WORLD)
	assert_not_null(_world, "world restored from save")
	if _world == null:
		return
	# Bob's saved look is one today's data no longer accepts (a retired hat).
	_world.get_player(bob_id).character.look["outfit"]["glasses"] = "retired_glasses"
	var persistence2: WorldPersistence = WorldPersistence.new(SaveService.new(_save_root), _config)
	_cluster = NetTestCluster.new(tree, _net_settings, _config)
	assert_true(_start_server(persistence2), "server restarted")
	var a2: NetworkService = await _join("alice")
	var b2: NetworkService = await _join("bob")
	var c2: NetworkService = await _join("carol")
	if a2 == null or b2 == null or c2 == null:
		return
	await _assert_agree([a2, b2, c2], [alice_id, bob_id, carol_id], "after the restart")
	assert_eq(_mirror(c2).look(alice_id), alice_look)
	assert_eq(_mirror(a2).look(alice_id), alice_look)
	assert_eq(_mirror(a2).look(bob_id), {}, "the refused look is not sent")
	assert_true(_mirror(a2).has_character(bob_id), "bob is still there with his 13 slots")
	assert_eq(_mirror(c2).look(carol_id), {})
	assert_eq(_mirror(a2).rejected_payload_count + _mirror(b2).rejected_payload_count + _mirror(c2).rejected_payload_count, 0, "every row was accepted")
	assert_eq(_world.get_player(bob_id).character.look["outfit"]["glasses"], "retired_glasses", "the save keeps it")
	assert_eq(_world.to_documents()["players"][bob_id][PlayerState.KEY_CHARACTER]["look"]["outfit"]["glasses"], "retired_glasses")


# ------------------------------------------------------------ pure checks

func test_request_shape_and_mirror_rows() -> void:
	assert_eq(CharacterNetModule.validate_create_request(1, "a", {}, []), "", "no look: the earlier request")
	assert_eq(CharacterNetModule.validate_create_request(1, "a", {}, [], null), "")
	assert_eq(CharacterNetModule.validate_create_request(1, "a", {}, [], {"sex": "male", "base": {"jaw": -100.0}}), "", "JSON numbers are fine")
	assert_eq(CharacterNetModule.validate_create_request(1, "a", {}, [], 5), IntentValidator.REASON_BAD_TYPE)
	assert_eq(CharacterNetModule.validate_create_request(1, "a", {}, [], {1: "male"}), IntentValidator.REASON_BAD_TYPE)
	assert_eq(CharacterNetModule.validate_create_request(1, "a", {}, [], {"base": {"jaw": null}}), IntentValidator.REASON_BAD_TYPE)

	var mirror: ClientCharacterState = ClientCharacterState.new(_config.character, _config.appearance)
	var female: Dictionary = _config.appearance.default_selection()
	female["sex"] = "female"
	var look: Dictionary = _extreme_look("female", true)
	var row: Dictionary = {"player_id": "player_000002", "name": "Alice", "appearance": female, "character_generation": 0, "look": look}
	assert_true(mirror.apply_join("player_000001", {"schema_version": ClientCharacterState.SCHEMA_VERSION, "characters": [row], "self": {"can_create": true, "reason": ""}}))
	assert_eq(mirror.look("player_000002"), look)
	look["base"]["jaw"] = 0
	assert_eq(mirror.look("player_000002")["base"]["jaw"], -100, "the mirror keeps its own copy")
	look["base"]["jaw"] = -100
	var own: Dictionary = row.duplicate(true)
	own["player_id"] = "player_000001"
	own["traits"] = ["clumsy"]
	assert_eq(mirror.apply_rows([own]), 1, "an own row may carry traits and a look")
	var bad: Array = []
	for broken_look: Variant in [{}, "look", {"sex": "male"}, {"sex": "female"}, _extreme_look("male", true), {"sex": "female", "base": {"jaw": 1000}}]:
		var broken: Dictionary = row.duplicate(true)
		broken["player_id"] = "player_000003"
		broken["look"] = broken_look
		bad.append(broken)
	var foreign_traits: Dictionary = row.duplicate(true)
	foreign_traits["player_id"] = "player_000003"
	foreign_traits["traits"] = []
	bad.append(foreign_traits)
	assert_eq(mirror.apply_rows(bad), 0, "incomplete, wrong-sex and out-of-range looks are refused")
	assert_false(mirror.has_character("player_000003"))
	var without: Dictionary = row.duplicate(true)
	without.erase("look")
	without["character_generation"] = 0
	assert_eq(mirror.apply_rows([without]), 1)
	assert_eq(mirror.look("player_000002"), {}, "a row without a look clears the old one")

	var config: LaunchConfig = LaunchConfig.parse(PackedStringArray(["--client", "--connect=127.0.0.1:24680", "--player-key=a", "--character-name=A", "--character-look={\"sex\":\"female\",\"base\":{\"jaw\":-100}}"]), false)
	assert_eq(config.errors.size(), 0, "; ".join(config.errors))
	assert_eq(int(config.character_look["base"]["jaw"]), -100)
	assert_true(LaunchConfig.parse(PackedStringArray(["--client", "--character-look=[1]", "--character-name=A"]), false).errors.size() > 0)
	assert_true(LaunchConfig.parse(PackedStringArray(["--client", "--character-look={\"sex\":\"male\"}"]), false).errors.size() > 0, "needs a name")
