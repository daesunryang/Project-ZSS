extends TestCase
## Trait effects end to end over real ENet (notes/skills-traits.md §6): a
## client asks for a character with traits, and the server's rules treat
## that character differently (start levels, inventory, hunger, experience)
## while a client never sends a level, a capacity or a rate. The owner sees
## the start levels of its skill traits in its skill mirror.

const WORLD: String = "trait_effect_net_test_world"
const WAIT_MSEC: int = 8000
const GENEROUS_RATE: float = 60.0
const GENEROUS_BURST: int = 60
## 3 + 4 + 3 points against -5, -4 and -2.
const ALICE_TRAITS: Array = ["light_eater", "packing_expert", "first_aid_course", "late_bloomer", "pacifist", "heavy_sleeper"]
const HUNGER_TICKS: int = 120

var _cluster: NetTestCluster = null
var _net_settings: NetworkSettings = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _next_request_id: int = 100


func before_each() -> void:
	GameLogger.set_capture(true)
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


func _skill_mirror(service: NetworkService) -> ClientSkillState:
	return (service.get_module(SkillNetModule.MODULE_NAME) as SkillNetModule).client_state


func _wait(condition: Callable, timeout_msec: int = WAIT_MSEC) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(timeout_msec)
	while Engine.get_physics_frames() < last_tick:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


## Sends one raw creation request and waits for its answer: [ok, reason].
func _request(client: NetworkService, character_name: String, traits: Variant) -> Array:
	var rows: Array[Array] = []
	var on_result: Callable = func(request_id: int, ok: bool, reason: String) -> void: rows.append([request_id, ok, reason])
	_module(client).create_result.connect(on_result)
	_next_request_id += 1
	_module(client).send_raw_create_request(_next_request_id, character_name, {}, traits)
	var answered: bool = await _wait(func() -> bool: return rows.size() >= 1)
	_module(client).create_result.disconnect(on_result)
	if not answered:
		fail("the creation request was not answered")
		return [false, "no_answer"]
	return [rows[0][1], rows[0][2]]


# ------------------------------------------------------------ tests

func test_a_character_created_with_traits_is_treated_by_its_traits() -> void:
	assert_true(_start_server())
	var a: NetworkService = await _join("alice")
	var b: NetworkService = await _join("bob")
	if a == null or b == null:
		return
	var alice_id: String = a.client_state.local_player_id
	var bob_id: String = b.client_state.local_player_id
	assert_eq(await _request(a, "Alice Kim", ALICE_TRAITS), [true, ""])
	assert_eq(await _request(b, "Bob Lee", []), [true, ""])
	var data: TraitCatalog = _config.traits
	var skills: SkillService = _world.get_system(SkillService.SYSTEM_ID) as SkillService
	var survival: SurvivalService = _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	# 1. Start level of the skill trait, on the server and in the owner's mirror.
	var medical_level: int = int(data.get_definition("first_aid_course").skill_start_levels[SkillCatalog.MEDICAL])
	assert_eq(skills.level_of(alice_id, SkillCatalog.MEDICAL), medical_level)
	assert_eq(skills.level_of(bob_id, SkillCatalog.MEDICAL), SkillSettings.MIN_LEVEL)
	assert_true(await _wait(func() -> bool: return _skill_mirror(a).level_of(SkillCatalog.MEDICAL) == medical_level), "the owner is told its start level")
	assert_eq(_skill_mirror(b).level_of(SkillCatalog.MEDICAL), SkillSettings.MIN_LEVEL, "bob has none and is told nothing of alice's")
	# 2. Inventory capacity.
	var base: int = _config.gameplay.inventory_slot_capacity
	assert_eq(_world.inventory.capacity_of(_world.get_player(alice_id).inventory_id), base + roundi(data.get_definition("packing_expert").effect(TraitEffect.INVENTORY_CAPACITY)))
	assert_eq(_world.inventory.capacity_of(_world.get_player(bob_id).inventory_id), base)
	# 3. Hunger over the same server ticks.
	var alice_before: float = survival.get_vitals(alice_id).hunger
	var bob_before: float = survival.get_vitals(bob_id).hunger
	await _cluster.wait_ticks(HUNGER_TICKS)
	var alice_gain: float = survival.get_vitals(alice_id).hunger - alice_before
	var bob_gain: float = survival.get_vitals(bob_id).hunger - bob_before
	assert_true(bob_gain > 0.0, "test setup: hunger rises")
	assert_true(absf(alice_gain / bob_gain - data.get_definition("light_eater").effect(TraitEffect.HUNGER_RATE)) < 0.01, "a light eater: %f against %f" % [alice_gain, bob_gain])
	# 4. Experience from a server rule: slower learner, and less from fighting.
	for index: int in range(20):
		skills.record_melee_swing(alice_id, true)
		skills.record_melee_swing(bob_id, true)
	var bob_melee: int = skills.xp_of(bob_id, SkillCatalog.MELEE)
	var expected: float = float(bob_melee) * data.get_definition("late_bloomer").effect(TraitEffect.XP_GAIN) * data.get_definition("pacifist").effect(TraitEffect.COMBAT_XP_GAIN)
	assert_eq(skills.xp_of(alice_id, SkillCatalog.MELEE), roundi(expected))
	assert_true(skills.xp_of(alice_id, SkillCatalog.MELEE) < bob_melee)
