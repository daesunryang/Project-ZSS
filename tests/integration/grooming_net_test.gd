extends TestCase
## C plan step 4 (protocol 32, docs/09 §14.24 "자라는 머리와 오염") over real
## ENet (server + 2..3 clients in this process). User (2026-12-17): "게임 속
## 생존 시간에 따라 조금씩 자라고, 다듬으면 원래 길이로 복원", "먼지와 흙은
## 씻으면 사라지고 혈흔은 지혈 후 점차 옅어짐".
##   - every client (late joiners too) sees the visible steps the server
##     shows, never times, wound ids, sources or severities;
##   - trim and wash requests restore their part for everybody; forged and
##     malformed requests change nothing;
##   - rows go out only when a visible step changes;
##   - the wear survives a save, a restart and a reconnect; the next
##     character starts clean.

const WORLD: String = "grooming_net_test_world"
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 20
const GENEROUS_RATE: float = 60.0
const GENEROUS_BURST: int = 60
const LETHAL_DAMAGE: float = 100000.0
const DELAY_SEC: float = 0.5
const HERE: Vector3 = Vector3(1.0, 0.0, 2.0)
const FEMALE_OUTFIT: Dictionary = {"outer": "none", "top": "hoodie", "hat": "none"}
const MALE_OUTFIT: Dictionary = {"outer": "original", "top": "tee", "hat": "none"}
## Calendar seconds (the default clock runs 24 times faster than real time).
const HAIR_SEC: float = 48.0
const BEARD_SEC: float = 24.0
const SOIL_SEC: float = 24.0
const BLOOD_SEC: float = 48.0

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
	_config.character.grooming_hair_full_world_sec = HAIR_SEC
	_config.character.grooming_beard_full_world_sec = BEARD_SEC
	_config.character.grooming_soil_full_world_sec = SOIL_SEC
	_config.character.grooming_blood_fade_world_sec = BLOOD_SEC
	_config.character.grooming_cooldown_sec = 0.0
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


func _grooming() -> GroomingService:
	return _world.get_system(GroomingService.SYSTEM_ID) as GroomingService


func _survival() -> SurvivalService:
	return _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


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


func _create(client: NetworkService, character_name: String, sex: String, outfit: Dictionary) -> Array:
	var rows: Array[Array] = []
	_module(client).create_result.connect(func(id: int, ok: bool, reason: String) -> void: rows.append([id, ok, reason]))
	var look: Dictionary = {"sex": sex, "base": {"height": 30}, "outfit": outfit.duplicate()}
	var request_id: int = _module(client).request_create_character(character_name, {"sex": sex}, PackedStringArray(), look)
	if request_id == CharacterNetModule.NO_REQUEST or not await _wait(func() -> bool: return rows.size() >= 1):
		fail("creation not answered")
		return [false, "no_answer"]
	return [rows[-1][1], rows[-1][2]]


## Sends one request through `send` and waits for its answer: [ok, reason, action].
func _ask(client: NetworkService, send: Callable) -> Array:
	var rows: Array[Array] = []
	var listener: Callable = func(id: int, action: String, ok: bool, reason: String) -> void: rows.append([id, action, ok, reason])
	_module(client).wardrobe_result.connect(listener)
	var request_id: Variant = send.call()
	await _wait(func() -> bool: return not rows.is_empty())
	_module(client).wardrobe_result.disconnect(listener)
	if rows.is_empty():
		fail("no answer to a grooming request")
		return [false, "no_answer", ""]
	if typeof(request_id) == TYPE_INT and int(request_id) != int(rows[0][0]):
		fail("the answer carries another request id")
	return [rows[0][2], rows[0][3], rows[0][1]]


func _trim(client: NetworkService) -> Array:
	return await _ask(client, func() -> int: return _module(client).request_trim())


func _wash(client: NetworkService) -> Array:
	return await _ask(client, func() -> int: return _module(client).request_wash())


## True when `client` shows `player_id` with the wear the server shows now.
func _shows_server_wear(client: NetworkService, player_id: String) -> bool:
	return _mirror(client).grooming(player_id) == _grooming().visible_document(player_id)


func _assert_all_show(clients: Array, player_id: String, label: String) -> void:
	for client: NetworkService in clients:
		var ok: bool = await _wait(func() -> bool: return _shows_server_wear(client, player_id))
		assert_true(ok, "%s: %s shows %s as the server does" % [label, client.client_state.local_player_id, player_id])


func _seen(client: NetworkService, player_id: String, key: String) -> int:
	return int(_mirror(client).grooming(player_id).get(key, 0))


func _mark_seen(client: NetworkService, player_id: String, part: BodyPart.Part) -> int:
	return int(_mirror(client).grooming(player_id).get(SurvivorGrooming.KEY_MARKS, SurvivorGrooming.no_marks())[part])


func _wound(player_id: String, part: BodyPart.Part, damage: float) -> String:
	var result: ActionResult = _survival().apply_damage(player_id, DamageInput.create("zombie_000042", part, Wound.Type.LACERATION, damage))
	if not result.ok:
		fail("test setup: wound refused: " + result.reason)
		return ""
	return str(result.event["wound"]["wound_id"])


func _kill(player_id: String) -> void:
	var result: ActionResult = _survival().apply_damage(player_id, DamageInput.create("test", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE))
	if not result.ok:
		fail("test setup: kill failed: " + result.reason)


# ------------------------------------------------------------ 1. growth, wounds, trim and wash

func test_everybody_sees_growth_blood_and_the_restore_and_nothing_private() -> void:
	assert_true(_start_server(), "server started")
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	assert_eq(await _create(a, "Alice", "female", FEMALE_OUTFIT), [true, ""])
	assert_eq(await _create(b, "Bob", "male", MALE_OUTFIT), [true, ""])
	assert_eq(_mirror(b).grooming(alice_id), {}, "a new character is clean")
	# Growth and dirt reach both clients.
	assert_true(await _wait(func() -> bool: return _seen(b, bob_id, SurvivorGrooming.KEY_BEARD) == SurvivorGrooming.GROWTH_STEPS and _seen(a, bob_id, SurvivorGrooming.KEY_SOIL) == SurvivorGrooming.SOIL_STEPS), "the beard grew and the dirt settled")
	assert_true(_seen(b, alice_id, SurvivorGrooming.KEY_HAIR) > 0, "her hair grows too")
	assert_eq(_seen(b, alice_id, SurvivorGrooming.KEY_BEARD), 0, "women grow no beard")
	# A bleeding wound shows; after the bleeding stops the blood dries.
	var cut: String = _wound(alice_id, BodyPart.Part.LEFT_ARM, 20.0)
	assert_true(await _wait(func() -> bool: return _mark_seen(b, alice_id, BodyPart.Part.LEFT_ARM) == SurvivorGrooming.MARK_BLEEDING), "bob sees her bleed")
	assert_eq(_survival().stop_bleeding(alice_id, cut).reason, "")
	assert_true(await _wait(func() -> bool: return _mark_seen(b, alice_id, BodyPart.Part.LEFT_ARM) == SurvivorGrooming.BLOOD_STEPS), "fresh blood after the stop")
	assert_true(await _wait(func() -> bool: return _mark_seen(b, alice_id, BodyPart.Part.LEFT_ARM) == 2), "half dried")
	await _assert_all_show([a, b], alice_id, "drying")
	var text: String = JSON.stringify(_mirror(b).grooming(alice_id)) + JSON.stringify(_mirror(a).grooming(alice_id))
	for secret: String in [cut, "zombie_000042", "severity", "laceration", "_ms", "source"]:
		assert_false(text.contains(secret), "nothing private: " + secret)
	# Wash: soil only. Trim: hair and beard only.
	assert_eq(await _wash(a), [true, "", CharacterNetModule.ACTION_WASH])
	assert_true(await _wait(func() -> bool: return _seen(b, alice_id, SurvivorGrooming.KEY_SOIL) == 0), "bob sees her washed")
	assert_true(_seen(b, alice_id, SurvivorGrooming.KEY_HAIR) > 0, "washing keeps the hair")
	assert_true(_mark_seen(b, alice_id, BodyPart.Part.LEFT_ARM) != SurvivorGrooming.MARK_NONE, "washing keeps the blood or the cut")
	assert_eq(await _trim(b), [true, "", CharacterNetModule.ACTION_TRIM])
	assert_true(await _wait(func() -> bool: return _seen(a, bob_id, SurvivorGrooming.KEY_BEARD) == 0 and _seen(a, bob_id, SurvivorGrooming.KEY_HAIR) == 0), "alice sees him trimmed")
	assert_true(int(_grooming().raw_state(alice_id)["hair_ms"]) > 0, "bob's trim is his own")
	var wardrobe: WardrobeService = _world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService
	assert_eq(_mirror(a).look(bob_id), wardrobe.display_look(bob_id), "the look itself is untouched")
	# A late joiner gets the current wear in the join fragment.
	var c: NetworkService = await _join("carol")
	if c == null:
		return
	await _assert_all_show([c], alice_id, "late joiner")
	await _assert_all_show([c], bob_id, "late joiner")


func test_rows_are_sent_only_when_a_visible_step_changes() -> void:
	assert_true(_start_server(), "server started")
	var a: NetworkService = await _join("alice")
	if a == null:
		return
	var alice_id: String = a.client_state.local_player_id
	assert_eq(await _create(a, "Alice", "female", FEMALE_OUTFIT), [true, ""])
	assert_true(await _wait(func() -> bool: return _seen(a, alice_id, SurvivorGrooming.KEY_HAIR) == SurvivorGrooming.GROWTH_STEPS and _seen(a, alice_id, SurvivorGrooming.KEY_SOIL) == SurvivorGrooming.SOIL_STEPS, 12000), "fully grown")
	await _settle()
	# Rows go out on visible_changed (and a new generation) only.
	var announced: Array[String] = []
	_grooming().visible_changed.connect(func(player_id: String) -> void: announced.append(player_id))
	await _settle(SETTLE_TICKS * 3)
	assert_eq(announced, [] as Array[String], "nothing changes once everything is at its end: no row")
	assert_eq(await _wash(a), [true, "", CharacterNetModule.ACTION_WASH])
	assert_eq(announced.slice(0, 1), [alice_id] as Array[String], "a wash is one announcement")
	var after_wash: int = announced.size()
	await _settle(4)
	assert_true(announced.size() - after_wash <= 1, "at most the next dirt step follows at once")


# ------------------------------------------------------------ 2. refused requests

func test_forged_and_malformed_grooming_requests_change_nothing() -> void:
	# Slow dirt (60 ticks a step) so the first wash surely finds nothing visible.
	_config.character.grooming_soil_full_world_sec = SOIL_SEC * 10.0
	assert_true(_start_server(), "server started")
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	# No character yet.
	assert_eq(await _trim(a), [false, GroomingService.REASON_NO_DETAILED_LOOK, CharacterNetModule.ACTION_TRIM])
	assert_eq(await _create(a, "Alice", "female", FEMALE_OUTFIT), [true, ""])
	assert_eq(await _wash(a), [false, GroomingService.REASON_NOTHING_TO_WASH, CharacterNetModule.ACTION_WASH], "a clean survivor has nothing to wash")
	assert_true(await _wait(func() -> bool: return _seen(a, alice_id, SurvivorGrooming.KEY_SOIL) > 2), "dirty")
	var rejected_before: int = _cluster.server.rejected_intent_count()
	var cases: Array = [
		[21, "trim", "player_000001", CharacterNetModule.REASON_BAD_ACTION],
		[22, "wash", "x", CharacterNetModule.REASON_BAD_ACTION],
		[23, "shave", "", CharacterNetModule.REASON_BAD_ACTION],
		[24, "wash", 3, IntentValidator.REASON_BAD_TYPE],
	]
	for case: Array in cases:
		var rows: Array[Array] = []
		var listener: Callable = func(id: int, _action: String, ok: bool, reason: String) -> void: rows.append([id, ok, reason])
		_module(a).wardrobe_result.connect(listener)
		_module(a).send_raw_wardrobe_request(case[0], case[1], case[2])
		assert_true(await _wait(func() -> bool: return not rows.is_empty()), "answered " + str(case))
		assert_eq(rows[0] if not rows.is_empty() else [], [case[0], false, case[3]], str(case))
		_module(a).wardrobe_result.disconnect(listener)
	assert_eq(_cluster.server.rejected_intent_count() - rejected_before, cases.size(), "every malformed request counted")
	# Bob has no character: he cannot wash alice (the actor is the sender).
	var soil_before: int = int(_grooming().raw_state(alice_id)["soil_ms"])
	assert_eq(await _wash(b), [false, GroomingService.REASON_NO_DETAILED_LOOK, CharacterNetModule.ACTION_WASH])
	assert_true(int(_grooming().raw_state(alice_id)["soil_ms"]) >= soil_before, "alice is still dirty")
	# A dead character cannot groom.
	_kill(alice_id)
	assert_eq((await _wash(a))[1], SurvivalService.REASON_PLAYER_DEAD)


func test_the_grooming_cooldown() -> void:
	_config.character.grooming_cooldown_sec = 30.0
	assert_true(_start_server(), "server started")
	var a: NetworkService = await _join("alice")
	if a == null:
		return
	var alice_id: String = a.client_state.local_player_id
	assert_eq(await _create(a, "Alice", "female", FEMALE_OUTFIT), [true, ""])
	assert_true(await _wait(func() -> bool: return _seen(a, alice_id, SurvivorGrooming.KEY_SOIL) > 0 and _seen(a, alice_id, SurvivorGrooming.KEY_HAIR) > 0), "grown and dirty")
	assert_eq(await _wash(a), [true, "", CharacterNetModule.ACTION_WASH])
	assert_eq(await _trim(a), [false, GroomingService.REASON_TOO_SOON, CharacterNetModule.ACTION_TRIM])


# ------------------------------------------------------------ 3. saved, restarted, next character

func test_wear_survives_a_save_a_restart_and_a_reconnect_and_the_next_character_is_clean() -> void:
	_save_root = "user://test_saves/grooming_net_%d" % Time.get_ticks_usec()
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
	var bob_id: String = b.client_state.local_player_id
	assert_eq(await _create(a, "Alice", "female", FEMALE_OUTFIT), [true, ""])
	assert_eq(await _create(b, "Bob", "male", MALE_OUTFIT), [true, ""])
	assert_true(await _wait(func() -> bool: return _seen(b, bob_id, SurvivorGrooming.KEY_SOIL) == SurvivorGrooming.SOIL_STEPS), "dirty")
	var save: SaveService = SaveService.new(_save_root)
	var generation: int = save.current_generation(WORLD)
	assert_eq(await _wash(b), [true, "", CharacterNetModule.ACTION_WASH])
	assert_true(await _wait(func() -> bool: return save.current_generation(WORLD) > generation), "an accepted request saved the world")
	# A wound stopped in the same server frame (no step between): the stop
	# itself makes the fresh blood, which the shutdown's save keeps.
	var cut: String = _wound(alice_id, BodyPart.Part.LEFT_ARM, 20.0)
	assert_eq(_survival().stop_bleeding(alice_id, cut).reason, "")
	assert_eq((_grooming().raw_state(alice_id)["blood"] as Dictionary).get("left_arm", null), 0, "the stop dries at once")
	# Leave first: offline time does not count, so the saved state is exact.
	await _cluster.shutdown()
	_cluster = null
	var raws: Dictionary = {alice_id: _grooming().raw_state(alice_id), bob_id: _grooming().raw_state(bob_id)}
	var shown: Dictionary = {alice_id: _grooming().visible_document(alice_id), bob_id: _grooming().visible_document(bob_id)}
	assert_false((shown[alice_id] as Dictionary).is_empty(), "alice has something to show")
	assert_true((raws[alice_id]["blood"] as Dictionary).has("left_arm"), "her drying blood is in the saved state")
	assert_eq(persistence.save(_world), OK)
	_world = WorldPersistence.new(SaveService.new(_save_root), _config).load_or_create(WORLD)
	assert_not_null(_world, "restored")
	if _world == null:
		return
	for player_id: String in raws:
		assert_eq(_grooming().raw_state(player_id), raws[player_id], "restored " + player_id)
		assert_eq(_grooming().visible_document(player_id), shown[player_id])
	_cluster = NetTestCluster.new(tree, _net_settings, _config)
	assert_true(_start_server(WorldPersistence.new(SaveService.new(_save_root), _config)), "server restarted")
	var b2: NetworkService = await _join("bob")
	var a2: NetworkService = await _join("alice")
	if a2 == null or b2 == null:
		return
	await _assert_all_show([a2, b2], alice_id, "after the restart")
	await _assert_all_show([a2, b2], bob_id, "after the restart")
	# The next character starts clean for everybody.
	_kill(alice_id)
	assert_true(await _wait(func() -> bool: return _mirror(a2).can_create_character()), "may create again")
	assert_eq(await _create(a2, "Alicetwo", "female", FEMALE_OUTFIT), [true, ""])
	assert_true(await _wait(func() -> bool: return _mirror(b2).character_name(alice_id) == "Alicetwo"), "bob sees the next character")
	assert_true(int(_grooming().raw_state(alice_id)["hair_ms"]) < int(raws[alice_id]["hair_ms"]), "the next character starts trimmed")
	await _assert_all_show([a2, b2], alice_id, "the next character")


# ------------------------------------------------------------ 4. pure checks

func test_request_shape_and_mirror_rows() -> void:
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, "trim", ""), "")
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, "wash", ""), "")
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, "trim", "a"), CharacterNetModule.REASON_BAD_ACTION)
	assert_eq(CharacterNetModule.validate_wardrobe_request(1, "wash", null), IntentValidator.REASON_BAD_TYPE)
	var service: NetworkService = NetworkService.new()
	assert_eq(ServerComposition.install_net_modules(service, CompositionConfig.from_defaults()), OK)
	assert_eq(_module(service).request_trim(), CharacterNetModule.NO_REQUEST, "nothing is sent while not joined")
	service.free()
	var settings: CharacterSettings = CharacterSettings.load_or_default()
	assert_eq(settings.validate().size(), 0)
	var broken: CharacterSettings = CharacterSettings.new()
	broken.grooming_soil_full_world_sec = 0.0
	assert_true(broken.validate().size() > 0)
	# Mirror rows: "grooming" only with a look, only valid documents.
	var mirror: ClientCharacterState = ClientCharacterState.new(_config.character, _config.appearance)
	var female: Dictionary = _config.appearance.default_selection()
	female["sex"] = "female"
	var look: Dictionary = SurvivorLook.check_document({"sex": "female", "outfit": {"hat": "cap"}}).event["look"]
	var wear: Dictionary = SurvivorGrooming.document(3, 0, 2, SurvivorGrooming.no_marks())
	var row: Dictionary = {"player_id": "player_000002", "name": "Alice", "appearance": female, "character_generation": 0, "look": look, "grooming": wear}
	assert_true(mirror.apply_join("player_000001", {"schema_version": ClientCharacterState.SCHEMA_VERSION, "characters": [row], "self": {"can_create": true, "reason": ""}}))
	assert_eq(mirror.grooming("player_000002"), wear)
	mirror.grooming("player_000002")["hair"] = 20
	assert_eq(mirror.grooming("player_000002"), wear, "a copy")
	var bad_marks: Array = SurvivorGrooming.no_marks()
	bad_marks[3] = 9
	for broken_wear: Variant in [{}, {"hair": 3}, SurvivorGrooming.document(21, 0, 0, SurvivorGrooming.no_marks()), SurvivorGrooming.document(1, 0, 0, bad_marks), {"hair": 1, "beard": 0, "soil": 0, "marks": [0]}, "x"]:
		var bad: Dictionary = row.duplicate(true)
		bad["grooming"] = broken_wear
		var before: int = mirror.rejected_payload_count
		mirror.apply_rows([bad])
		assert_eq(mirror.rejected_payload_count, before + 1, "refused " + str(broken_wear))
	var no_look: Dictionary = row.duplicate(true)
	no_look.erase("look")
	var count: int = mirror.rejected_payload_count
	mirror.apply_rows([no_look])
	assert_eq(mirror.rejected_payload_count, count + 1, "wear needs a look")
	var clean: Dictionary = row.duplicate(true)
	clean.erase("grooming")
	mirror.apply_rows([clean])
	assert_eq(mirror.grooming("player_000002"), {}, "a row without wear shows a clean survivor")
