extends TestCase
## Character traits over real ENet (notes/skills-traits.md §5): a creation
## request carries trait ids, the server checks them (a client sends ids
## only), forged lists are refused and counted and change nothing, the
## owner is told its own traits and nobody else is, and traits survive a
## server restart.

const WORLD: String = "trait_net_test_world"
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 20
const GENEROUS_RATE: float = 60.0
const GENEROUS_BURST: int = 60
const ALICE_NAME: String = "Alice Kim"
const BOB_NAME: String = "김철수"
## 4 + 3 points against -3 and -4.
const ALICE_TRAITS: Array = ["thin_skin", "grey_presence", "clumsy", "steady_nerves"]
const ALICE_TRAITS_SORTED: Array = ["clumsy", "grey_presence", "steady_nerves", "thin_skin"]

var _cluster: NetTestCluster = null
var _net_settings: NetworkSettings = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _save_root: String = ""
var _next_request_id: int = 100


func before_each() -> void:
	GameLogger.set_capture(true)
	_save_root = ""
	_next_request_id = 100
	_net_settings = NetworkSettings.new()
	_net_settings.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.survival = SurvivalSettings.new()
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

func _start_server() -> bool:
	_world = ServerComposition.create_world(WORLD, _config)
	if _world == null:
		return false
	_world.seed_new_world(_config.dev_seed)
	return _cluster.start_server(_world, null) == OK


func _join(player_key: String) -> NetworkService:
	var client: NetworkService = await _cluster.join_client(player_key)
	assert_not_null(client, "%s joined" % player_key)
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


func _settle() -> void:
	for tick: int in range(SETTLE_TICKS):
		await tree.physics_frame


## Sends one raw creation request and waits for its answer: [ok, reason].
func _request(client: NetworkService, character_name: String, traits: Variant) -> Array:
	var rows: Array[Array] = []
	var on_result: Callable = func(request_id: int, ok: bool, reason: String) -> void: rows.append([request_id, ok, reason])
	_module(client).create_result.connect(on_result)
	_next_request_id += 1
	var request_id: int = _next_request_id
	_module(client).send_raw_create_request(request_id, character_name, {}, traits)
	var answered: bool = await _wait(func() -> bool: return rows.size() >= 1)
	_module(client).create_result.disconnect(on_result)
	if not answered:
		fail("the creation request was not answered")
		return [false, "no_answer"]
	if int(rows[0][0]) != request_id:
		fail("the answer carries another request id: %s" % str(rows[0]))
	return [rows[0][1], rows[0][2]]


# ------------------------------------------------------------ tests

func test_forged_trait_lists_are_refused_counted_and_change_nothing() -> void:
	assert_true(_start_server())
	var a: NetworkService = await _join("alice")
	if a == null:
		return
	var alice_id: String = a.client_state.local_player_id
	var too_long: Array = []
	for index: int in range(TraitSettings.HARD_MAX_TRAITS + 1):
		too_long.append("clumsy")
	var more_than_allowed: Array = Array(_config.traits.definitions_of_kind(TraitDefinition.KIND_BAD).map(func(definition: TraitDefinition) -> String: return definition.trait_id)).slice(0, _config.trait_settings.max_traits + 1)
	# [traits argument, expected reason]
	var forged: Array[Array] = [
		["fast_learner", IntentValidator.REASON_BAD_TYPE],
		[{"fast_learner": true}, IntentValidator.REASON_BAD_TYPE],
		[7, IntentValidator.REASON_BAD_TYPE],
		[[7, "clumsy"], IntentValidator.REASON_BAD_TYPE],
		[[["clumsy"]], IntentValidator.REASON_BAD_TYPE],
		[too_long, CharacterNetModule.REASON_PAYLOAD_TOO_LARGE],
		[["x".repeat(TraitDefinition.ID_MAX_LENGTH + 1)], CharacterNetModule.REASON_PAYLOAD_TOO_LARGE],
		[["no_such_trait"], TraitRules.REASON_UNKNOWN],
		[["clumsy", "clumsy"], TraitRules.REASON_DUPLICATE],
		[["steady_nerves", "faint_hearted", "clumsy"], TraitRules.REASON_CONFLICT],
		[["fast_learner"], TraitRules.REASON_POINTS_NEGATIVE],
		[["fast_learner", "frail"], TraitRules.REASON_POINTS_NEGATIVE],
		[more_than_allowed, TraitRules.REASON_TOO_MANY],
	]
	var rejected_before: int = _cluster.server.rejected_intent_count()
	for row: Array in forged:
		var answer: Array = await _request(a, ALICE_NAME, row[0])
		assert_eq(answer, [false, row[1]], "refused: %s" % str(row[0]).left(60))
		assert_false(_world.has_character(alice_id), "no character was made")
	assert_eq(_cluster.server.rejected_intent_count() - rejected_before, forged.size(), "every refusal was counted")
	assert_true(_mirror(a).can_create_character(), "alice may still create her character")
	# A total of exactly 0 passes; the server keeps the ids sorted.
	assert_eq(await _request(a, ALICE_NAME, ALICE_TRAITS), [true, ""])
	assert_eq(Array(_world.get_player(alice_id).character.traits), ALICE_TRAITS_SORTED)


func test_only_the_owner_is_told_its_traits() -> void:
	assert_true(_start_server())
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	assert_eq(_mirror(a).own_traits(), PackedStringArray(), "nothing before the character exists")
	assert_eq(_module(a).request_create_character(ALICE_NAME, {}, PackedStringArray(ALICE_TRAITS)) != CharacterNetModule.NO_REQUEST, true)
	assert_true(await _wait(func() -> bool: return _mirror(a).has_character(alice_id)), "alice sees her character")
	assert_eq(Array(_mirror(a).own_traits()), ALICE_TRAITS_SORTED, "the owner knows its traits")
	assert_eq(await _request(b, BOB_NAME, []), [true, ""])
	assert_true(await _wait(func() -> bool: return _mirror(b).has_character(alice_id) and _mirror(a).has_character(bob_id)))
	await _settle()
	assert_eq(_mirror(b).character_name(alice_id), ALICE_NAME, "bob knows alice's name")
	assert_eq(_mirror(b).own_traits(), PackedStringArray(), "bob has none of his own")
	assert_eq(_mirror(b).rejected_payload_count, 0, "no row bob got carried somebody else's traits")
	# What the server builds for each viewer.
	var own_row: Dictionary = _module(_cluster.server)._make_row(alice_id, alice_id)
	var foreign_row: Dictionary = _module(_cluster.server)._make_row(alice_id, bob_id)
	assert_eq(own_row.get(ClientCharacterState.KEY_TRAITS, null), ALICE_TRAITS_SORTED)
	assert_false(foreign_row.has(ClientCharacterState.KEY_TRAITS), "the row for another player has no traits")
	var fragment: Dictionary = _module(_cluster.server).build_join_fragment(bob_id)
	for row: Variant in (fragment["characters"] as Array):
		assert_eq((row as Dictionary).has(ClientCharacterState.KEY_TRAITS), str((row as Dictionary)[ClientCharacterState.KEY_PLAYER_ID]) == bob_id, "a join fragment carries only the viewer's own traits")
	# A late joiner learns the names but not the traits.
	var c: NetworkService = await _join("carol")
	if c == null:
		return
	assert_true(await _wait(func() -> bool: return _mirror(c).has_character(alice_id)))
	assert_eq(_mirror(c).own_traits(), PackedStringArray())
	assert_eq(_mirror(c).rejected_payload_count, 0)


func test_the_client_mirror_refuses_foreign_traits() -> void:
	var mirror: ClientCharacterState = ClientCharacterState.new(_config.character, _config.appearance)
	var look: Dictionary = _config.appearance.default_selection()
	var own: Dictionary = {"player_id": "player_000001", "name": ALICE_NAME, "appearance": look, "character_generation": 1, "traits": ["clumsy"]}
	var other: Dictionary = {"player_id": "player_000002", "name": BOB_NAME, "appearance": look, "character_generation": 0}
	var fragment: Dictionary = {"schema_version": ClientCharacterState.SCHEMA_VERSION, "characters": [own, other], "self": {"can_create": false, "reason": "character_alive"}}
	assert_true(mirror.apply_join("player_000001", fragment))
	assert_eq(mirror.own_traits(), PackedStringArray(["clumsy"]))
	# Traits in the row of another player: the row is dropped.
	var leaking: Dictionary = other.duplicate(true)
	leaking["traits"] = ["frail"]
	leaking["name"] = "Changed"
	assert_eq(mirror.apply_rows([leaking]), 0)
	assert_eq(mirror.character_name("player_000002"), BOB_NAME)
	# Malformed own trait lists are dropped too.
	for bad: Variant in ["clumsy", [7], [""], ["x".repeat(TraitDefinition.ID_MAX_LENGTH + 1)], {"clumsy": true}]:
		var row: Dictionary = own.duplicate(true)
		row["traits"] = bad
		assert_eq(mirror.apply_rows([row]), 0, "refused: %s" % str(bad).left(40))
	assert_eq(mirror.own_traits(), PackedStringArray(["clumsy"]), "the earlier state is kept")
	# The own row without the key (an older server) is still a valid row.
	var plain: Dictionary = own.duplicate(true)
	plain.erase("traits")
	assert_eq(mirror.apply_rows([plain]), 1)
	assert_eq(mirror.own_traits(), PackedStringArray())
	var joined_with_leak: Dictionary = fragment.duplicate(true)
	((joined_with_leak["characters"] as Array)[1] as Dictionary)["traits"] = ["frail"]
	assert_false(mirror.apply_join("player_000001", joined_with_leak), "a join fragment with foreign traits is refused whole")


func test_traits_survive_a_server_restart() -> void:
	_save_root = "user://test_saves/trait_net_%d" % Time.get_ticks_usec()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_save_root), _config)
	_world = persistence.load_or_create(WORLD)
	assert_not_null(_world)
	if _world == null:
		return
	assert_eq(_cluster.start_server(_world, persistence), OK)
	var a: NetworkService = await _join("alice")
	if a == null:
		return
	var alice_id: String = a.client_state.local_player_id
	assert_eq(await _request(a, ALICE_NAME, ALICE_TRAITS), [true, ""])
	# A created character is saved at once, with its traits.
	var saved: Dictionary = SaveService.new(_save_root).load_world(WORLD)
	assert_eq(saved["error"], OK)
	var saved_character: Dictionary = ((saved["players"] as Dictionary)[alice_id] as Dictionary)[PlayerState.KEY_CHARACTER]
	assert_eq(saved_character[CharacterProfile.KEY_TRAITS], ALICE_TRAITS_SORTED)
	await _cluster.shutdown()
	_cluster = null
	_world = null
	var persistence2: WorldPersistence = WorldPersistence.new(SaveService.new(_save_root), _config)
	_world = persistence2.load_or_create(WORLD)
	assert_not_null(_world, "world restored from save")
	if _world == null:
		return
	assert_eq(Array(_world.get_player(alice_id).character.traits), ALICE_TRAITS_SORTED)
	_cluster = NetTestCluster.new(tree, _net_settings, _config)
	assert_eq(_cluster.start_server(_world, persistence2), OK)
	var a2: NetworkService = await _join("alice")
	if a2 == null:
		return
	assert_eq(a2.client_state.local_player_id, alice_id)
	assert_true(await _wait(func() -> bool: return _mirror(a2).has_character(alice_id)))
	assert_eq(Array(_mirror(a2).own_traits()), ALICE_TRAITS_SORTED, "the join fragment tells the owner its traits again")
