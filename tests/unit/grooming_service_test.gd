extends TestCase
## C plan step 4 (docs/09 §14.24 "자라는 머리와 오염"): GroomingService.
## User (2026-12-17): "게임 속 생존 시간에 따라 조금씩 자라고, 다듬으면 원래
## 길이로 복원", "먼지와 흙은 씻으면 사라지고 혈흔은 지혈 후 점차 옅어짐".

const WORLD: String = "grooming_test_world"
const DELAY_SEC: float = 5.0
const TICK: float = 0.1
const LETHAL_DAMAGE: float = 100000.0
## Calendar seconds of the test durations (the clock runs faster).
const HAIR_SEC: float = 200.0
const BEARD_SEC: float = 100.0
const SOIL_SEC: float = 50.0
const BLOOD_SEC: float = 40.0

var _root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_root = ""


func after_each() -> void:
	if not _root.is_empty():
		SaveService.remove_tree(_root)
	GameLogger.set_capture(false)


func _config() -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: never mutate them.
	var survival: SurvivalSettings = config.survival.duplicate()
	survival.respawn_delay_sec = DELAY_SEC
	config.survival = survival
	var character: CharacterSettings = config.character.duplicate()
	character.grooming_hair_full_world_sec = HAIR_SEC
	character.grooming_beard_full_world_sec = BEARD_SEC
	character.grooming_soil_full_world_sec = SOIL_SEC
	character.grooming_blood_fade_world_sec = BLOOD_SEC
	character.grooming_cooldown_sec = 1.0
	config.character = character
	config.dev_seed = DevWorldSeed.new()
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.require_character_creation = true
	return config


func _world() -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_not_null(world)
	return world


func _grooming(world: ServerWorld) -> GroomingService:
	return world.get_system(GroomingService.SYSTEM_ID) as GroomingService


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _player(world: ServerWorld, key: String, sex: String, detailed: bool = true) -> String:
	var state: PlayerState = world.join(key)
	var look: Variant = {"sex": sex, "outfit": {"hat": "none"}} if detailed else null
	assert_eq(world.create_character(state.player_id, key.capitalize(), {"sex": sex}, [], look).reason, "", "create " + key)
	return state.player_id


## Advances `world_sec` calendar seconds in real ticks.
func _run_world(world: ServerWorld, world_sec: float) -> void:
	var ticks: int = ceili(world_sec / (TICK * world.clock.time_scale))
	for tick: int in ticks:
		world.step_systems(TICK)


func _doc(world: ServerWorld, player_id: String) -> Dictionary:
	return _grooming(world).visible_document(player_id)


func _hair(world: ServerWorld, player_id: String) -> int:
	return int(_doc(world, player_id).get(SurvivorGrooming.KEY_HAIR, 0))


func _marks(world: ServerWorld, player_id: String) -> Array:
	return _doc(world, player_id).get(SurvivorGrooming.KEY_MARKS, SurvivorGrooming.no_marks())


func _wound(world: ServerWorld, player_id: String, part: BodyPart.Part, type: Wound.Type, damage: float) -> Dictionary:
	var result: ActionResult = _survival(world).apply_damage(player_id, DamageInput.create("zombie_000001", part, type, damage))
	assert_true(result.ok, "wound")
	return result.event["wound"]


func test_growth_counts_only_living_online_time_and_stops_at_the_end() -> void:
	var world: ServerWorld = _world()
	var him: String = _player(world, "minho", "male")
	var her: String = _player(world, "jisu", "female")
	assert_eq(_doc(world, him), {}, "a new character is trimmed and clean")
	var start: float = world.clock.world_time_sec
	_run_world(world, HAIR_SEC / 2.0)
	var raw: Dictionary = _grooming(world).raw_state(him)
	assert_true(absi(int(raw["hair_ms"]) - roundi((world.clock.world_time_sec - start) * 1000.0)) <= 2, "hair follows calendar time")
	assert_eq(_hair(world, him), SurvivorGrooming.GROWTH_STEPS / 2, "half way")
	assert_eq(int(_doc(world, him)[SurvivorGrooming.KEY_BEARD]), SurvivorGrooming.GROWTH_STEPS, "beard grows faster and stops")
	assert_eq(int(_doc(world, her)[SurvivorGrooming.KEY_BEARD]), 0, "no beard for women")
	assert_eq(int(_grooming(world).raw_state(her)["beard_ms"]), 0)
	assert_eq(int(_doc(world, him)[SurvivorGrooming.KEY_SOIL]), SurvivorGrooming.SOIL_STEPS)
	# Away: nothing grows while the player is offline.
	world.leave(him)
	var before: Dictionary = _grooming(world).raw_state(him)
	_run_world(world, HAIR_SEC)
	assert_eq(_grooming(world).raw_state(him), before, "offline time does not count")
	world.join("minho")
	_run_world(world, HAIR_SEC)
	assert_eq(int(_grooming(world).raw_state(him)["hair_ms"]), roundi(HAIR_SEC * 1000.0), "stops at the longest")
	assert_eq(_hair(world, him), SurvivorGrooming.GROWTH_STEPS)


func test_big_and_small_ticks_give_the_same_growth() -> void:
	var small: ServerWorld = _world()
	var big: ServerWorld = _world()
	var a: String = _player(small, "minho", "male")
	var b: String = _player(big, "minho", "male")
	for tick: int in 40:
		small.step_systems(TICK / 4.0)
	big.step_systems(TICK * 10.0)
	assert_eq(_grooming(small).raw_state(a), _grooming(big).raw_state(b))


func test_dead_characters_do_not_grow_and_the_next_one_starts_clean() -> void:
	var world: ServerWorld = _world()
	var him: String = _player(world, "minho", "male")
	_run_world(world, HAIR_SEC / 4.0)
	_survival(world).apply_damage(him, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE))
	var at_death: Dictionary = _grooming(world).raw_state(him)
	assert_true(int(at_death["hair_ms"]) > 0)
	_run_world(world, (DELAY_SEC + 1.0) * world.clock.time_scale)
	assert_eq(_grooming(world).raw_state(him), at_death, "a dead character does not grow")
	assert_eq(_grooming(world).try_trim(him).reason, SurvivalService.REASON_PLAYER_DEAD, "a dead character cannot groom")
	assert_eq(world.create_character(him, "Next", {"sex": "male"}, [], {"sex": "male"}).reason, "")
	assert_eq(_grooming(world).raw_state(him)["hair_ms"], 0, "the next character starts trimmed")
	assert_eq(_doc(world, him), {})


func test_trim_and_wash_restore_only_their_part_and_keep_the_look() -> void:
	var world: ServerWorld = _world()
	var him: String = _player(world, "minho", "male")
	var look_before: Dictionary = world.get_player(him).character.look.duplicate(true)
	var grooming: GroomingService = _grooming(world)
	assert_eq(grooming.try_trim(him).reason, GroomingService.REASON_NOTHING_TO_TRIM)
	assert_eq(grooming.try_wash(him).reason, GroomingService.REASON_NOTHING_TO_WASH)
	# Below the first visible step there is still nothing to trim or wash.
	_run_world(world, SOIL_SEC / SurvivorGrooming.SOIL_STEPS / 2.0)
	assert_true(int(grooming.raw_state(him)["soil_ms"]) > 0, "some unseen dust")
	assert_eq(grooming.try_trim(him).reason, GroomingService.REASON_NOTHING_TO_TRIM, "unseen growth")
	assert_eq(grooming.try_wash(him).reason, GroomingService.REASON_NOTHING_TO_WASH, "unseen dust")
	_run_world(world, SOIL_SEC)
	var wound: Dictionary = _wound(world, him, BodyPart.Part.LEFT_ARM, Wound.Type.LACERATION, 30.0)
	assert_true(bool(wound["is_bleeding"]))
	_run_world(world, 1.0)
	assert_eq(int(_marks(world, him)[BodyPart.Part.LEFT_ARM]), SurvivorGrooming.MARK_BLEEDING)
	var announced: Array[String] = []
	grooming.visible_changed.connect(func(player_id: String) -> void: announced.append(player_id))
	var health: float = _survival(world).get_vitals(him).health
	assert_eq(grooming.try_wash(him).reason, "")
	assert_eq(announced, [him] as Array[String], "one change, one announcement")
	assert_eq(int(_doc(world, him)[SurvivorGrooming.KEY_SOIL]), 0, "washed")
	assert_true(int(_doc(world, him)[SurvivorGrooming.KEY_HAIR]) > 0, "washing does not cut hair")
	assert_eq(int(_marks(world, him)[BodyPart.Part.LEFT_ARM]), SurvivorGrooming.MARK_BLEEDING, "washing keeps the blood")
	assert_true(_survival(world).get_vitals(him).injuries[0].is_bleeding, "no treatment")
	assert_eq(_survival(world).get_vitals(him).health, health, "no healing")
	assert_eq(grooming.try_trim(him).reason, GroomingService.REASON_TOO_SOON, "cooldown")
	_run_world(world, 1.5 * world.clock.time_scale)
	assert_eq(grooming.try_trim(him).reason, "")
	var doc: Dictionary = _doc(world, him)
	assert_eq(int(doc[SurvivorGrooming.KEY_HAIR]), 0)
	assert_eq(int(doc[SurvivorGrooming.KEY_BEARD]), 0)
	assert_eq(world.get_player(him).character.look, look_before, "the starting look is not touched")
	var plain: String = _player(world, "plain", "male", false)
	assert_eq(grooming.try_wash(plain).reason, GroomingService.REASON_NO_DETAILED_LOOK)
	assert_eq(grooming.try_wash("nobody").reason, GroomingService.REASON_UNKNOWN_PLAYER)
	assert_eq(_doc(world, plain), {})


func test_blood_dries_in_steps_after_the_bleeding_stops_and_returns_when_it_bleeds_again() -> void:
	var world: ServerWorld = _world()
	var her: String = _player(world, "jisu", "female")
	var first: Dictionary = _wound(world, her, BodyPart.Part.RIGHT_LEG, Wound.Type.LACERATION, 15.0)
	var second: Dictionary = _wound(world, her, BodyPart.Part.RIGHT_LEG, Wound.Type.LACERATION, 20.0)
	_wound(world, her, BodyPart.Part.HEAD, Wound.Type.BRUISE, 5.0)
	_run_world(world, 1.0)
	var marks: Array = _marks(world, her)
	assert_eq(int(marks[BodyPart.Part.RIGHT_LEG]), SurvivorGrooming.MARK_BLEEDING)
	assert_eq(int(marks[BodyPart.Part.HEAD]), SurvivorGrooming.MARK_BRUISE)
	assert_eq(_survival(world).stop_bleeding(her, str(first["wound_id"])).reason, "", "stop first")
	_run_world(world, 1.0)
	assert_eq(int(_marks(world, her)[BodyPart.Part.RIGHT_LEG]), SurvivorGrooming.MARK_BLEEDING, "the other wound still bleeds")
	assert_eq(_survival(world).stop_bleeding(her, str(second["wound_id"])).reason, "", "stop second")
	_run_world(world, 1.0)
	assert_eq(int(_marks(world, her)[BodyPart.Part.RIGHT_LEG]), SurvivorGrooming.BLOOD_STEPS, "fresh blood right after")
	var seen: Array[int] = []
	for step: int in 12:
		_run_world(world, BLOOD_SEC / 10.0)
		var mark: int = int(_marks(world, her)[BodyPart.Part.RIGHT_LEG])
		if seen.is_empty() or seen[-1] != mark:
			seen.append(mark)
	assert_eq(seen, [4, 3, 2, 1, SurvivorGrooming.MARK_CLOSED] as Array[int], "fades in steps, then a closed cut")
	# Bleeding again: fresh blood, and the drying starts over afterwards.
	var third: Dictionary = _wound(world, her, BodyPart.Part.RIGHT_LEG, Wound.Type.LACERATION, 15.0)
	_run_world(world, 1.0)
	assert_eq(int(_marks(world, her)[BodyPart.Part.RIGHT_LEG]), SurvivorGrooming.MARK_BLEEDING)
	assert_eq(_survival(world).stop_bleeding(her, str(third["wound_id"])).reason, "", "stop third")
	_run_world(world, 1.0)
	assert_eq(int(_marks(world, her)[BodyPart.Part.RIGHT_LEG]), SurvivorGrooming.BLOOD_STEPS)
	# Nothing private reaches the visible document.
	var text: String = JSON.stringify(_doc(world, her))
	for secret: String in [str(third["wound_id"]), "zombie_000001", "severity", "laceration", "_ms"]:
		assert_false(text.contains(secret), secret)


func test_state_survives_save_restart_and_old_files_stay_valid() -> void:
	_root = "user://test_saves/grooming_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), config)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var him: String = _player(world, "minho", "male")
	var her: String = _player(world, "jisu", "female")
	var plain: String = _player(world, "plain", "male", false)
	_run_world(world, SOIL_SEC / 2.0)
	var cut: Dictionary = _wound(world, her, BodyPart.Part.LEFT_HAND, Wound.Type.LACERATION, 30.0)
	_run_world(world, 1.0)
	assert_eq(_survival(world).stop_bleeding(her, str(cut["wound_id"])).reason, "", "stop cut")
	_run_world(world, BLOOD_SEC / 3.0)
	var raws: Dictionary = {}
	var docs: Dictionary = {}
	for player_id: String in [him, her, plain]:
		world.leave(player_id)
		raws[player_id] = _grooming(world).raw_state(player_id)
		docs[player_id] = _doc(world, player_id)
	assert_eq(persistence.save(world), OK)
	var files: Dictionary = world.to_documents()["players"]
	assert_false((files[plain]["systems"] as Dictionary).has(GroomingService.SYSTEM_ID), "a clean survivor saves no fragment")
	var fragment: Dictionary = files[her]["systems"][GroomingService.SYSTEM_ID]
	assert_eq(int(fragment["schema_version"]), 1)
	assert_true(fragment["blood"].has("left_hand"), "the drying blood is saved")
	for key: String in ["hair_ms", "beard_ms", "soil_ms"]:
		assert_eq(typeof(fragment[key]), TYPE_INT, key + " is an integer")
	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)
	assert_not_null(restored)
	if restored == null:
		return
	for player_id: String in [him, her, plain]:
		assert_eq(_grooming(restored).raw_state(player_id), raws[player_id], "raw " + player_id)
		assert_eq(_doc(restored, player_id), docs[player_id], "visible " + player_id)
	# The blood goes on drying from where it was after the reconnect.
	restored.join("jisu")
	_run_world(restored, BLOOD_SEC)
	assert_eq(int(_marks(restored, her)[BodyPart.Part.LEFT_HAND]), SurvivorGrooming.MARK_CLOSED)


## 2026-12-17 follow-up (coordinator review): the stop itself starts the
## drying. Before, the blood was made only at the next step from a diff of
## the bleeding parts, so a stop followed by a save, a leave or a restart
## before any step lost the blood (also a wound and its stop in one tick,
## and a stop before the first step after a join).
func _blood_ms(world: ServerWorld, player_id: String, part: String) -> Variant:
	return (_grooming(world).raw_state(player_id)[GroomingService.KEY_BLOOD] as Dictionary).get(part, null)


func test_a_stop_saved_before_any_step_keeps_fresh_blood_across_a_restart_and_a_reconnect() -> void:
	_root = "user://test_saves/grooming_stop_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config()
	var world: ServerWorld = WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var her: String = _player(world, "jisu", "female")
	var him: String = _player(world, "minho", "male")
	_run_world(world, 1.0)
	# Her wound and its stop in the same tick, then she leaves: no step between.
	var cut: Dictionary = _wound(world, her, BodyPart.Part.LEFT_HAND, Wound.Type.LACERATION, 20.0)
	assert_eq(_survival(world).stop_bleeding(her, str(cut["wound_id"])).reason, "", "stop at once")
	assert_eq(_blood_ms(world, her, "left_hand"), 0, "the stop makes fresh drying blood at once")
	assert_eq(int(_marks(world, her)[BodyPart.Part.LEFT_HAND]), SurvivorGrooming.BLOOD_STEPS, "fresh blood shows at once")
	world.leave(her)
	assert_eq(_blood_ms(world, her, "left_hand"), 0, "leaving right after the stop keeps the blood")
	# He leaves still bleeding (a stop after the next join is checked below).
	var gash: Dictionary = _wound(world, him, BodyPart.Part.TORSO, Wound.Type.LACERATION, 20.0)
	world.leave(him)
	assert_eq(WorldPersistence.new(SaveService.new(_root), config).save(world), OK)
	var fragment: Dictionary = world.to_documents()["players"][her]["systems"].get(GroomingService.SYSTEM_ID, {})
	assert_eq((fragment.get("blood", {}) as Dictionary).get("left_hand", null), 0, "the saved fragment has the fresh blood")
	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)
	assert_not_null(restored)
	if restored == null:
		return
	assert_eq(_blood_ms(restored, her, "left_hand"), 0, "restored fresh")
	assert_eq(int(_marks(restored, her)[BodyPart.Part.LEFT_HAND]), SurvivorGrooming.BLOOD_STEPS, "restored fresh blood shows")
	# Reconnect: the drying goes on by calendar time from the next tick.
	restored.join("jisu")
	assert_eq(_blood_ms(restored, her, "left_hand"), 0, "a join alone does not age the blood")
	_run_world(restored, BLOOD_SEC / 2.0)
	assert_eq(int(_marks(restored, her)[BodyPart.Part.LEFT_HAND]), 2, "half dried after half the fade")
	# He rejoins bleeding and is treated before the first step after the join.
	restored.join("minho")
	assert_eq(int(_marks(restored, him)[BodyPart.Part.TORSO]), SurvivorGrooming.MARK_BLEEDING)
	assert_eq(_survival(restored).stop_bleeding(him, str(gash["wound_id"])).reason, "", "stop right after the join")
	assert_eq(_blood_ms(restored, him, "torso"), 0, "a stop before the first step after a join still dries")
	_run_world(restored, BLOOD_SEC)
	assert_eq(int(_marks(restored, her)[BodyPart.Part.LEFT_HAND]), SurvivorGrooming.MARK_CLOSED, "dried: a closed cut")
	assert_eq(int(_marks(restored, him)[BodyPart.Part.TORSO]), SurvivorGrooming.MARK_CLOSED)


func test_several_wounds_of_one_part_dry_from_the_last_stop_and_an_instant_rebleed_shows_at_once() -> void:
	var world: ServerWorld = _world()
	var her: String = _player(world, "jisu", "female")
	var first: Dictionary = _wound(world, her, BodyPart.Part.RIGHT_ARM, Wound.Type.LACERATION, 15.0)
	var second: Dictionary = _wound(world, her, BodyPart.Part.RIGHT_ARM, Wound.Type.LACERATION, 15.0)
	assert_eq(_survival(world).stop_bleeding(her, str(first["wound_id"])).reason, "")
	assert_eq(_blood_ms(world, her, "right_arm"), null, "the other wound of the part still bleeds: no drying yet")
	assert_eq(int(_marks(world, her)[BodyPart.Part.RIGHT_ARM]), SurvivorGrooming.MARK_BLEEDING)
	_run_world(world, BLOOD_SEC / 2.0)
	assert_eq(_survival(world).stop_bleeding(her, str(second["wound_id"])).reason, "")
	assert_eq(_blood_ms(world, her, "right_arm"), 0, "the last stop starts the drying, fresh")
	# Bleeding again before any step: fresh blood shows at once, and the stop
	# of the new wound starts the drying over (not from the earlier stop).
	var third: Dictionary = _wound(world, her, BodyPart.Part.RIGHT_ARM, Wound.Type.LACERATION, 15.0)
	assert_eq(int(_marks(world, her)[BodyPart.Part.RIGHT_ARM]), SurvivorGrooming.MARK_BLEEDING, "an instant rebleed shows")
	_run_world(world, BLOOD_SEC / 2.0)
	assert_eq(int(_marks(world, her)[BodyPart.Part.RIGHT_ARM]), SurvivorGrooming.MARK_BLEEDING, "still bleeding")
	assert_eq(_survival(world).stop_bleeding(her, str(third["wound_id"])).reason, "")
	assert_eq(_blood_ms(world, her, "right_arm"), 0, "dries again from the new stop")
	_run_world(world, BLOOD_SEC / 2.0)
	assert_eq(int(_marks(world, her)[BodyPart.Part.RIGHT_ARM]), 2, "half dried after half the fade from the new stop")
	# A failed stop (not bleeding any more) changes nothing.
	var ms: Variant = _blood_ms(world, her, "right_arm")
	assert_false(_survival(world).stop_bleeding(her, str(third["wound_id"])).ok)
	assert_eq(_blood_ms(world, her, "right_arm"), ms, "a refused stop does not refresh the blood")


func test_bad_and_foreign_fragments() -> void:
	var world: ServerWorld = _world()
	var him: String = _player(world, "minho", "male")
	var grooming: GroomingService = _grooming(world)
	var good: Dictionary = {"schema_version": 1, "character_generation": 1, "hair_ms": 5000, "beard_ms": 0, "soil_ms": 0, "blood": {}}
	for bad: Dictionary in [
		{},
		{"schema_version": 2, "character_generation": 1, "hair_ms": 1, "beard_ms": 0, "soil_ms": 0, "blood": {}},
		{"schema_version": 1, "character_generation": 1, "hair_ms": -1, "beard_ms": 0, "soil_ms": 0, "blood": {}},
		{"schema_version": 1, "character_generation": 1, "hair_ms": 1.5, "beard_ms": 0, "soil_ms": 0, "blood": {}},
		{"schema_version": 1, "character_generation": 1, "hair_ms": 1, "beard_ms": 0, "soil_ms": 0, "blood": {"tail": 3}},
		{"schema_version": 1, "character_generation": 0, "hair_ms": 1, "beard_ms": 0, "soil_ms": 0, "blood": {}},
	]:
		assert_false(grooming.restore_player_fragment(him, bad).is_empty(), JSON.stringify(bad))
	assert_eq(grooming.raw_state(him)["hair_ms"], 0, "a refused fragment changes nothing")
	var foreign: Dictionary = good.duplicate()
	foreign["character_generation"] = 2
	assert_true(grooming.restore_player_fragment(him, foreign).is_empty(), "another character's fragment is dropped, not an error")
	assert_eq(grooming.raw_state(him)["hair_ms"], 0)
	var long: Dictionary = good.duplicate()
	long["hair_ms"] = 10 ** 12
	assert_true(grooming.restore_player_fragment(him, long).is_empty())
	assert_eq(grooming.raw_state(him)["hair_ms"], roundi(HAIR_SEC * 1000.0), "kept at today's longest")
