extends TestCase
## Character traits (notes/skills-traits.md §5), no network: the shipped
## trait data, the rules of choosing (points, conflicts, limits), the saved
## profile (also one written before traits existed), creating a character
## with traits through ServerWorld, what happens to traits when a character
## ends, the creation model the screen uses, and the NPC trait field.

const WORLD: String = "trait_test_world"
const TRAIT_COUNT: int = 47
const GOOD_COUNT: int = 17
const SKILL_COUNT: int = 12
const BAD_COUNT: int = 18
const LETHAL_DAMAGE: float = 100000.0
const DELAY_SEC: float = 2.0
const TICK: float = 0.1
## The exclusion pairs the user approved (notes/skills-traits.md §5).
const PAIRS: Array[Array] = [
	["steady_nerves", "faint_hearted"],
	["short_sleeper", "heavy_sleeper"],
	["short_sleeper", "restless_sleeper"],
	["light_eater", "bottomless_stomach"],
	["iron_gut", "sensitive_gut"],
	["fast_learner", "late_bloomer"],
	["quick_healer", "slow_healer"],
	["tough_skin", "thin_skin"],
	["cat_step", "clumsy"],
	["grey_presence", "loud_presence"],
	["keen_ears", "hard_of_hearing"],
	["wide_view", "short_sighted"],
	["night_vision", "short_sighted"],
	["quick_hands", "clumsy_hands"],
	["regular_exercise", "asthmatic"],
]
const FRIENDS: Dictionary = {
	"npc_jang_dohun": ["cooks_touch", "grease_monkey", "steady_nerves"],
	"npc_park_seojun": ["grey_presence", "reserve_marksman", "bottomless_stomach"],
	"npc_choi_yeongrak": ["electrician_certificate", "farm_raised", "faint_hearted"],
}

var _root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_root = ""


func after_each() -> void:
	if not _root.is_empty():
		SaveService.remove_tree(_root)
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _trait(trait_id: String, kind: String, cost: int, excludes: Array = []) -> TraitDefinition:
	var definition: TraitDefinition = TraitDefinition.new()
	definition.trait_id = trait_id
	definition.display_name = trait_id
	definition.description = "test trait"
	definition.kind = kind
	definition.point_cost = cost
	definition.excludes = PackedStringArray(excludes)
	return definition


## good_a (3), good_b (2), bad_a (-3, excludes good_b), bad_b (-1).
func _small_rules(max_traits: int = 3) -> TraitRules:
	var catalog: TraitCatalog = TraitCatalog.new()
	catalog.add(_trait("good_a", TraitDefinition.KIND_GOOD, 3))
	catalog.add(_trait("good_b", TraitDefinition.KIND_GOOD, 2, ["bad_a"]))
	catalog.add(_trait("bad_a", TraitDefinition.KIND_BAD, -3, ["good_b"]))
	catalog.add(_trait("bad_b", TraitDefinition.KIND_BAD, -1))
	var settings: TraitSettings = TraitSettings.new()
	settings.max_traits = max_traits
	return TraitRules.new(settings, catalog)


func _shipped_rules() -> TraitRules:
	return TraitRules.new(TraitSettings.load_or_default(), TraitCatalog.load_directory())


func _config(require_creation: bool) -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	config.survival = SurvivalSettings.new()
	config.survival.respawn_delay_sec = DELAY_SEC
	config.gameplay = GameplaySettings.new()
	config.dev_seed = DevWorldSeed.new()
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.require_character_creation = require_creation
	return config


func _kill(world: ServerWorld, player_id: String) -> void:
	var survival: SurvivalService = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	var result: ActionResult = survival.apply_damage(player_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE))
	if not result.ok:
		fail("test setup: kill failed: " + result.reason)


func _run(world: ServerWorld, seconds: float) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		world.step_systems(TICK)


# ------------------------------------------------------------ 1. the shipped data

func test_the_shipped_traits_load_and_agree_with_each_other() -> void:
	var catalog: TraitCatalog = TraitCatalog.load_directory()
	assert_eq(catalog.size(), TRAIT_COUNT, "every trait file is a valid definition")
	assert_eq(catalog.validate().size(), 0, "; ".join(catalog.validate()))
	assert_eq(catalog.definitions_of_kind(TraitDefinition.KIND_GOOD).size(), GOOD_COUNT)
	assert_eq(catalog.definitions_of_kind(TraitDefinition.KIND_SKILL).size(), SKILL_COUNT)
	assert_eq(catalog.definitions_of_kind(TraitDefinition.KIND_BAD).size(), BAD_COUNT)
	var names: Dictionary[String, bool] = {}
	for trait_id: String in catalog.trait_ids():
		var definition: TraitDefinition = catalog.get_definition(trait_id)
		assert_eq(definition.validate().size(), 0, "; ".join(definition.validate()))
		assert_false(names.has(definition.display_name), "the name %s is used once" % definition.display_name)
		names[definition.display_name] = true
		if definition.kind == TraitDefinition.KIND_BAD:
			assert_true(definition.point_cost < 0, "%s gives points" % trait_id)
		else:
			assert_true(definition.point_cost > 0, "%s costs points" % trait_id)
		for key: Variant in definition.effects:
			assert_true(TraitEffect.is_known(str(key)), "%s: effect key %s is known" % [trait_id, str(key)])
		for skill_id: Variant in definition.skill_start_levels:
			assert_true(SkillCatalog.has_skill(str(skill_id)), "%s: skill %s exists" % [trait_id, str(skill_id)])
			assert_true(definition.skill_xp_multipliers.has(skill_id) or SkillCatalog.is_conditioned(str(skill_id)), "%s: a trained start skill also learns faster" % trait_id)
		for skill_id: Variant in definition.skill_xp_multipliers:
			assert_true(SkillCatalog.has_skill(str(skill_id)), "%s: skill %s exists" % [trait_id, str(skill_id)])
		if definition.kind == TraitDefinition.KIND_SKILL:
			assert_false(definition.skill_start_levels.is_empty(), "%s raises a skill" % trait_id)
		else:
			assert_false(definition.effects.is_empty() and definition.skill_start_levels.is_empty(), "%s does something" % trait_id)
		assert_true(definition.job_ids.is_empty(), "no job system yet")
		for other_id: String in definition.excludes:
			assert_true(catalog.get_definition(other_id).excludes.has(trait_id), "%s <-> %s is listed on both sides" % [trait_id, other_id])


func test_the_approved_pairs_exclude_each_other_and_nothing_else_does() -> void:
	var catalog: TraitCatalog = TraitCatalog.load_directory()
	var listed: int = 0
	for trait_id: String in catalog.trait_ids():
		listed += catalog.get_definition(trait_id).excludes.size()
	assert_eq(listed, PAIRS.size() * 2, "exactly the approved pairs, each on both sides")
	for pair: Array in PAIRS:
		assert_true(catalog.conflicts(str(pair[0]), str(pair[1])), "%s excludes %s" % pair)
		assert_true(catalog.conflicts(str(pair[1]), str(pair[0])), "and the other way round")
	assert_false(catalog.conflicts("steady_nerves", "thin_skin"))
	assert_false(catalog.conflicts("steady_nerves", "no_such_trait"))


func test_definitions_refuse_bad_data() -> void:
	assert_eq(_trait("fine", TraitDefinition.KIND_GOOD, 2).validate().size(), 0)
	assert_true(_trait("Bad Id", TraitDefinition.KIND_GOOD, 2).validate().size() > 0)
	assert_true(_trait("free_good", TraitDefinition.KIND_GOOD, 0).validate().size() > 0, "a good trait costs points")
	assert_true(_trait("paid_bad", TraitDefinition.KIND_BAD, 2).validate().size() > 0, "a bad trait gives points")
	assert_true(_trait("odd_kind", "neutral", 1).validate().size() > 0)
	assert_true(_trait("self_ref", TraitDefinition.KIND_GOOD, 1, ["self_ref"]).validate().size() > 0)
	var unknown_key: TraitDefinition = _trait("unknown_key", TraitDefinition.KIND_GOOD, 1)
	unknown_key.effects = {"flying_speed": 2.0}
	assert_true(unknown_key.validate().size() > 0, "an effect key nobody defined")
	var zero_factor: TraitDefinition = _trait("zero_factor", TraitDefinition.KIND_GOOD, 1)
	zero_factor.effects = {TraitEffect.HUNGER_RATE: 0.0}
	assert_true(zero_factor.validate().size() > 0, "a multiplier of 0 is a typing error")
	var bad_skill: TraitDefinition = _trait("bad_skill", TraitDefinition.KIND_SKILL, 1)
	bad_skill.skill_start_levels = {"juggling": 3}
	assert_true(bad_skill.validate().size() > 0)
	var low_level: TraitDefinition = _trait("low_level", TraitDefinition.KIND_SKILL, 1)
	low_level.skill_start_levels = {SkillCatalog.COOKING: SkillSettings.MIN_LEVEL}
	assert_true(low_level.validate().size() > 0, "a start level must be above level 1")
	# A catalog refuses a one-sided or dangling exclusion and a duplicate id.
	var catalog: TraitCatalog = TraitCatalog.new()
	assert_eq(catalog.add(_trait("one", TraitDefinition.KIND_GOOD, 1, ["two"])), OK)
	assert_eq(catalog.add(_trait("two", TraitDefinition.KIND_BAD, -1)), OK)
	assert_eq(catalog.validate().size(), 1, "two does not exclude one")
	assert_eq(catalog.add(_trait("one", TraitDefinition.KIND_GOOD, 1)), ERR_ALREADY_EXISTS)
	assert_eq(catalog.add(_trait("three", TraitDefinition.KIND_GOOD, 1, ["nobody"])), OK)
	assert_eq(catalog.validate().size(), 2, "nobody does not exist")
	assert_eq(TraitSettings.new().validate().size(), 0)
	var settings: TraitSettings = TraitSettings.new()
	settings.max_traits = TraitSettings.HARD_MAX_TRAITS + 1
	assert_true(settings.validate().size() > 0)


func test_effects_combine_over_the_traits_of_a_character() -> void:
	var catalog: TraitCatalog = TraitCatalog.load_directory()
	var none: PackedStringArray = []
	for key: String in TraitEffect.keys():
		assert_eq(catalog.combined_effect(none, key), TraitEffect.neutral_value(key), "%s: no trait, no effect" % key)
	assert_eq(TraitEffect.neutral_value(TraitEffect.HUNGER_RATE), 1.0)
	assert_eq(TraitEffect.neutral_value(TraitEffect.INVENTORY_CAPACITY), 0.0)
	var light: TraitDefinition = catalog.get_definition("light_eater")
	assert_true(light.effect(TraitEffect.HUNGER_RATE) < 1.0, "a light eater gets hungry more slowly")
	assert_true(catalog.get_definition("bottomless_stomach").effect(TraitEffect.HUNGER_RATE) > 1.0)
	# Multipliers multiply, amounts add up, unknown ids are skipped.
	var frail_gut: PackedStringArray = ["frail", "sensitive_gut", "no_such_trait"]
	var expected: float = catalog.get_definition("frail").effect(TraitEffect.FOOD_SICKNESS_CHANCE) * catalog.get_definition("sensitive_gut").effect(TraitEffect.FOOD_SICKNESS_CHANCE)
	assert_true(is_equal_approx(catalog.combined_effect(frail_gut, TraitEffect.FOOD_SICKNESS_CHANCE), expected))
	assert_true(catalog.combined_effect(PackedStringArray(["packing_expert"]), TraitEffect.INVENTORY_CAPACITY) > 0.0)
	# Skill traits: where a character starts and how fast it learns.
	var chosen: PackedStringArray = ["cooks_touch", "camping_expert", "regular_exercise"]
	var levels: Dictionary[String, int] = catalog.skill_start_levels(chosen)
	assert_eq(levels.get(SkillCatalog.COOKING, 0), 3)
	assert_eq(levels.get(SkillCatalog.FORAGING, 0), 2)
	assert_eq(levels.get(SkillCatalog.TRAPPING, 0), 2)
	assert_eq(levels.get(SkillCatalog.FITNESS, 0), 3)
	assert_false(levels.has(SkillCatalog.MELEE))
	assert_true(catalog.skill_xp_multiplier(chosen, SkillCatalog.COOKING) > 1.0)
	assert_eq(catalog.skill_xp_multiplier(chosen, SkillCatalog.MELEE), 1.0)


# ------------------------------------------------------------ 2. the rules of choosing

func test_a_selection_is_checked_in_order() -> void:
	var rules: TraitRules = _small_rules()
	assert_eq(rules.check_selection("good_a").reason, TraitRules.REASON_BAD_TYPE)
	assert_eq(rules.check_selection({"good_a": true}).reason, TraitRules.REASON_BAD_TYPE)
	assert_eq(rules.check_selection(null).reason, TraitRules.REASON_BAD_TYPE)
	assert_eq(rules.check_selection(["bad_a", 7]).reason, TraitRules.REASON_BAD_TYPE)
	assert_eq(rules.check_selection(["bad_a", "bad_b", "good_a", "good_b"]).reason, TraitRules.REASON_TOO_MANY, "size before the ids")
	assert_eq(rules.check_selection(["bad_a", "nothing"]).reason, TraitRules.REASON_UNKNOWN)
	assert_eq(rules.check_selection(["bad_b", "bad_b"]).reason, TraitRules.REASON_DUPLICATE)
	assert_eq(rules.check_selection(["good_b", "bad_a"]).reason, TraitRules.REASON_CONFLICT)
	assert_eq(rules.check_selection(["bad_a", "good_b"]).reason, TraitRules.REASON_CONFLICT, "in either order")
	assert_eq(rules.check_selection(["good_a"]).reason, TraitRules.REASON_POINTS_NEGATIVE)
	# No traits is always fine.
	var empty: ActionResult = rules.check_selection([])
	assert_true(empty.ok)
	assert_eq(empty.event[TraitRules.KEY_TRAITS], PackedStringArray())
	assert_true(rules.check_selection(PackedStringArray()).ok, "a PackedStringArray is a list too")
	# Bad traits alone are fine; the answer is sorted.
	var bad_only: ActionResult = rules.check_selection(["bad_b", "bad_a"])
	assert_true(bad_only.ok)
	assert_eq(bad_only.event[TraitRules.KEY_TRAITS], PackedStringArray(["bad_a", "bad_b"]))


func test_the_points_must_not_fall_below_zero() -> void:
	var rules: TraitRules = _small_rules()
	assert_eq(rules.remaining_points(PackedStringArray()), 0, "nothing to start from")
	assert_eq(rules.remaining_points(PackedStringArray(["good_a"])), -3)
	assert_eq(rules.remaining_points(PackedStringArray(["bad_a"])), 3)
	# Exactly 0 is allowed.
	assert_eq(rules.remaining_points(PackedStringArray(["good_a", "bad_a"])), 0)
	assert_true(rules.check_selection(["good_a", "bad_a"]).ok, "a total of exactly 0 passes")
	# One point short is refused.
	assert_eq(rules.remaining_points(PackedStringArray(["good_b", "bad_b"])), -1)
	assert_eq(rules.check_selection(["good_b", "bad_b"]).reason, TraitRules.REASON_POINTS_NEGATIVE, "-1 does not pass")
	# Start points are spent first.
	rules.settings.start_points = 1
	assert_true(rules.check_selection(["good_b", "bad_b"]).ok)
	assert_eq(rules.remaining_points(PackedStringArray(["unknown"])), 1, "an unknown id costs nothing")
	# The limit is the smaller of the setting and the protocol limit.
	rules.settings.max_traits = 0
	assert_eq(rules.check_selection(["bad_b"]).reason, TraitRules.REASON_TOO_MANY)
	assert_eq(rules.conflicting_trait("good_b", PackedStringArray(["bad_b", "bad_a"])), "bad_a")
	assert_eq(rules.conflicting_trait("good_a", PackedStringArray(["bad_b", "bad_a"])), "")


func test_every_approved_pair_is_refused_by_the_shipped_rules() -> void:
	var rules: TraitRules = _shipped_rules()
	assert_eq(rules.settings.start_points, 0)
	for pair: Array in PAIRS:
		assert_eq(rules.check_selection(pair).reason, TraitRules.REASON_CONFLICT, "%s + %s" % pair)
	# A shipped selection that balances: 4 + 3 against -3 and -4.
	assert_true(rules.check_selection(["grey_presence", "steady_nerves", "clumsy", "thin_skin"]).ok)
	assert_eq(rules.check_selection(["grey_presence", "steady_nerves", "clumsy"]).reason, TraitRules.REASON_POINTS_NEGATIVE)


# ------------------------------------------------------------ 3. the profile

func test_the_profile_saves_its_traits_and_older_profiles_have_none() -> void:
	var profile: CharacterProfile = CharacterProfile.create("김철수", {"top_color": "red"}, PackedStringArray(["bad_a", "good_a"]))
	assert_true(profile.has_trait("good_a"))
	assert_false(profile.has_trait("good_b"))
	var document: Dictionary = profile.to_dict()
	assert_eq(document[CharacterProfile.KEY_TRAITS], ["bad_a", "good_a"])
	assert_true(SaveService.is_json_safe(document))
	var parsed: CharacterProfile = CharacterProfile.from_dict(JSON.parse_string(JSON.stringify(document)))
	assert_not_null(parsed)
	assert_eq(parsed.traits, PackedStringArray(["bad_a", "good_a"]))
	assert_eq(profile.copy().traits, profile.traits)
	# A profile written before traits existed has no key: it loads, no traits.
	var older: Dictionary = {"name": "김철수", "appearance": {"top_color": "red"}}
	assert_eq(CharacterProfile.validate_dict(older).size(), 0)
	assert_eq(CharacterProfile.from_dict(older).traits, PackedStringArray())
	# Malformed trait lists are refused.
	for bad: Variant in ["good_a", {"a": 1}, [7], [""], ["x".repeat(TraitDefinition.ID_MAX_LENGTH + 1)]]:
		var broken: Dictionary = older.duplicate(true)
		broken[CharacterProfile.KEY_TRAITS] = bad
		assert_null(CharacterProfile.from_dict(broken), "refused: %s" % str(bad).left(40))
	var too_many: Array = []
	for index: int in range(TraitSettings.HARD_MAX_TRAITS + 1):
		too_many.append("trait_%d" % index)
	var crowded: Dictionary = older.duplicate(true)
	crowded[CharacterProfile.KEY_TRAITS] = too_many
	assert_null(CharacterProfile.from_dict(crowded))
	# The whole player document: same schema, with and without the key.
	var state: PlayerState = PlayerState.new()
	state.player_id = "player_000001"
	state.player_key = "alice"
	state.inventory_id = "inventory_000002"
	state.character = profile
	var player_document: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	assert_eq(PlayerState.from_dict(player_document).character.traits, profile.traits)
	(player_document[PlayerState.KEY_CHARACTER] as Dictionary).erase(CharacterProfile.KEY_TRAITS)
	var old_state: PlayerState = PlayerState.from_dict(player_document)
	assert_not_null(old_state, "a player file without traits still loads")
	assert_eq(old_state.character.traits, PackedStringArray())


func test_character_rules_check_the_traits_of_a_request() -> void:
	var appearance: AppearanceCatalog = AppearanceCatalog.load_directory()
	var rules: CharacterRules = CharacterRules.new(CharacterSettings.new(), appearance, _small_rules())
	var look: Dictionary = appearance.default_selection()
	assert_eq(rules.check_request("Rick", look, "good_a").reason, CharacterRules.REASON_BAD_TYPE)
	assert_eq(rules.check_request("Rick", look, ["good_a"]).reason, TraitRules.REASON_POINTS_NEGATIVE)
	assert_eq(rules.check_request("R", look, ["good_a"]).reason, CharacterNameRules.REASON_TOO_SHORT, "the name is judged before the traits")
	var accepted: ActionResult = rules.check_request("Rick", look, ["good_a", "bad_a"])
	assert_true(accepted.ok)
	assert_eq(CharacterRules.profile_of(accepted).traits, PackedStringArray(["bad_a", "good_a"]))
	# No trait argument asks for none.
	var plain: ActionResult = rules.check_request("Rick", look)
	assert_true(plain.ok)
	assert_eq(CharacterRules.profile_of(plain).traits, PackedStringArray())
	assert_eq(rules.default_profile().traits, PackedStringArray())
	# Rules built without trait data know no trait.
	var bare: CharacterRules = CharacterRules.new(CharacterSettings.new(), appearance)
	assert_true(bare.check_request("Rick", look, []).ok)
	assert_eq(bare.check_request("Rick", look, ["bad_a"]).reason, TraitRules.REASON_UNKNOWN)
	# A trait that left the data is dropped from a loaded profile.
	var saved: CharacterProfile = CharacterProfile.create("Rick", look, PackedStringArray(["good_a", "retired_trait", "bad_a", "bad_a"]))
	var restored: CharacterProfile = rules.restore_profile(saved)
	assert_eq(restored.traits, PackedStringArray(["bad_a", "good_a"]))
	assert_eq(restored.name, "Rick")
	assert_eq(CharacterRules.without_traits(restored).traits, PackedStringArray())
	assert_eq(CharacterRules.without_traits(restored).name, "Rick")


# ------------------------------------------------------------ 4. the server world

func test_the_server_creates_a_character_with_the_traits_it_checked() -> void:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config(true))
	var alice: PlayerState = world.join("alice")
	var look: Dictionary = {"top_color": "red"}
	# Refused requests change nothing.
	var refusals: Dictionary = {
		TraitRules.REASON_UNKNOWN: ["no_such_trait"],
		TraitRules.REASON_DUPLICATE: ["clumsy", "clumsy"],
		TraitRules.REASON_CONFLICT: ["steady_nerves", "faint_hearted"],
		TraitRules.REASON_POINTS_NEGATIVE: ["fast_learner"],
		CharacterRules.REASON_BAD_TYPE: "fast_learner",
	}
	for reason: String in refusals:
		var refused: ActionResult = world.create_character(alice.player_id, "Alice", look, refusals[reason])
		assert_false(refused.ok)
		assert_eq(refused.reason, reason)
		assert_false(world.has_character(alice.player_id), "%s: no character was made" % reason)
		assert_false(world.is_online(alice.player_id))
	var too_many: Array = Array(world.character_rules.traits.catalog.trait_ids()).slice(0, world.character_rules.traits.max_traits() + 1)
	assert_eq(world.create_character(alice.player_id, "Alice", look, too_many).reason, TraitRules.REASON_TOO_MANY)
	# Accepted: the traits are the character's, sorted.
	var created: ActionResult = world.create_character(alice.player_id, "Alice", look, ["thin_skin", "grey_presence"])
	assert_true(created.ok, created.reason)
	assert_eq(created.event["traits"], ["grey_presence", "thin_skin"])
	assert_eq(world.get_player(alice.player_id).character.traits, PackedStringArray(["grey_presence", "thin_skin"]))
	# A request without traits makes a character without traits.
	var bob: PlayerState = world.join("bob")
	assert_true(world.create_character(bob.player_id, "Bob", look).ok)
	assert_eq(world.get_player(bob.player_id).character.traits, PackedStringArray())


func test_traits_end_with_the_character_that_had_them() -> void:
	# Where players create their characters: the next one has what its own
	# request asked for.
	var strict: ServerWorld = ServerComposition.create_world(WORLD, _config(true))
	var alice: PlayerState = strict.join("alice")
	assert_true(strict.create_character(alice.player_id, "Alice", {}, ["clumsy", "cat_step"]).reason == TraitRules.REASON_CONFLICT)
	assert_true(strict.create_character(alice.player_id, "Alice", {}, ["clumsy", "quick_hands"]).ok)
	_kill(strict, alice.player_id)
	_run(strict, DELAY_SEC + 1.0)
	assert_eq(strict.get_player(alice.player_id).character.traits, PackedStringArray(["clumsy", "quick_hands"]), "the dead character keeps them until the next one exists")
	assert_true(strict.create_character(alice.player_id, "Alice Two", {}, ["frail"]).ok)
	assert_eq(strict.get_player(alice.player_id).character_generation, 2)
	assert_eq(strict.get_player(alice.player_id).character.traits, PackedStringArray(["frail"]))
	# Where the server starts characters itself: no traits, not even the
	# ones a start_new_character() caller's earlier profile had.
	var lenient: ServerWorld = ServerComposition.create_world(WORLD + "_lenient", _config(false))
	var bob: PlayerState = lenient.join("bob")
	assert_eq(bob.character.traits, PackedStringArray(), "a default character has none")
	bob.character = CharacterProfile.create("Bob", lenient.character_rules.catalog.default_selection(), PackedStringArray(["frail"]))
	assert_true(lenient.start_new_character(bob.player_id).ok)
	assert_eq(lenient.get_player(bob.player_id).character.name, "Bob", "the name carries over")
	assert_eq(lenient.get_player(bob.player_id).character.traits, PackedStringArray(), "the traits do not")


func test_traits_survive_save_and_restart_and_a_retired_trait_is_dropped() -> void:
	_root = "user://test_saves/trait_test_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config(true)
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), config)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var alice: PlayerState = world.join("alice")
	var alice_id: String = alice.player_id
	assert_true(world.create_character(alice_id, "Alice", {}, ["iron_gut", "sensitive_gut"]).reason == TraitRules.REASON_CONFLICT)
	assert_true(world.create_character(alice_id, "Alice", {}, ["iron_gut", "heavy_sleeper"]).ok)
	assert_eq(persistence.save(world), OK)
	var saved: Dictionary = SaveService.new(_root).load_world(WORLD)
	assert_eq(saved["error"], OK)
	var saved_character: Dictionary = ((saved["players"] as Dictionary)[alice_id] as Dictionary)[PlayerState.KEY_CHARACTER]
	assert_eq(saved_character[CharacterProfile.KEY_TRAITS], ["heavy_sleeper", "iron_gut"], "the trait ids are in the player file")
	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)
	assert_not_null(restored)
	if restored == null:
		return
	assert_eq(restored.get_player(alice_id).character.traits, PackedStringArray(["heavy_sleeper", "iron_gut"]))
	# The same save read by a build whose data no longer has iron_gut.
	var smaller: CompositionConfig = _config(true)
	smaller.traits = TraitCatalog.new()
	smaller.traits.add(TraitCatalog.load_directory().get_definition("heavy_sleeper"))
	var reduced: ServerWorld = WorldPersistence.new(SaveService.new(_root), smaller).load_or_create(WORLD)
	assert_not_null(reduced, "an unknown trait does not make the save unloadable")
	if reduced != null:
		assert_eq(reduced.get_player(alice_id).character.traits, PackedStringArray(["heavy_sleeper"]))


func test_the_composition_needs_trait_data_and_checks_it() -> void:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	assert_eq(config.traits.size(), TRAIT_COUNT)
	assert_eq(config.validate().size(), 0, "; ".join(config.validate()))
	assert_eq(config.trait_rules().catalog, config.traits)
	var missing: CompositionConfig = _config(true)
	missing.traits = null
	assert_true("; ".join(missing.validate()).contains("traits"))
	var broken: CompositionConfig = _config(true)
	broken.traits = TraitCatalog.new()
	broken.traits.add(_trait("one", TraitDefinition.KIND_GOOD, 1, ["two"]))
	assert_true(broken.validate().size() > 0, "a dangling exclusion and NPC traits that do not exist")


# ------------------------------------------------------------ 5. the creation model

func test_the_creation_model_toggles_traits_and_counts_points() -> void:
	var rules: CharacterRules = CharacterRules.new(CharacterSettings.new(), AppearanceCatalog.load_directory(), _small_rules())
	var model: CharacterCreationModel = CharacterCreationModel.new(rules)
	assert_eq(model.chosen_traits(), PackedStringArray())
	assert_eq(model.remaining_points(), 0)
	assert_true(model.has_enough_points())
	# A good trait may be chosen first; the points go below 0.
	assert_true(model.toggle_trait("good_b"))
	assert_true(model.is_trait_chosen("good_b"))
	assert_eq(model.remaining_points(), -2)
	assert_false(model.has_enough_points())
	assert_eq(model.check("Rick").reason, TraitRules.REASON_POINTS_NEGATIVE, "the local check is the server's")
	# What a chosen trait excludes cannot be chosen.
	assert_eq(model.trait_block_reason("bad_a"), CharacterCreationModel.BLOCK_CONFLICT)
	assert_eq(model.blocking_trait("bad_a"), "good_b")
	assert_false(model.toggle_trait("bad_a"))
	assert_false(model.is_trait_chosen("bad_a"))
	assert_eq(model.trait_block_reason("nothing"), CharacterCreationModel.BLOCK_UNKNOWN)
	assert_false(model.toggle_trait("nothing"))
	# Taking the trait off frees the other one.
	assert_true(model.toggle_trait("good_b"))
	assert_eq(model.trait_block_reason("bad_a"), "")
	assert_true(model.toggle_trait("bad_a"))
	assert_true(model.toggle_trait("good_a"))
	assert_eq(model.remaining_points(), 0)
	assert_true(model.has_enough_points())
	assert_eq(model.trait_block_reason("good_b"), CharacterCreationModel.BLOCK_CONFLICT)
	# The limit (3 here) blocks more, never taking one off.
	assert_true(model.toggle_trait("bad_b"))
	assert_eq(model.chosen_traits(), PackedStringArray(["bad_a", "good_a", "bad_b"]), "in the order chosen")
	var crowded: CharacterCreationModel = CharacterCreationModel.new(CharacterRules.new(CharacterSettings.new(), AppearanceCatalog.load_directory(), _small_rules(1)))
	assert_true(crowded.toggle_trait("bad_b"))
	assert_eq(crowded.trait_block_reason("good_a"), CharacterCreationModel.BLOCK_TOO_MANY)
	assert_false(crowded.toggle_trait("good_a"))
	assert_eq(crowded.trait_block_reason("bad_b"), "", "a chosen trait can always be taken off")
	# What is sent passes the server's rules, sorted.
	var checked: ActionResult = model.check("Rick")
	assert_true(checked.ok, checked.reason)
	assert_eq(checked.event[CharacterProfile.KEY_TRAITS], PackedStringArray(["bad_a", "bad_b", "good_a"]))
	# The random look does not touch the traits; reset clears them.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	model.randomize_selection(rng)
	assert_eq(model.chosen_traits().size(), 3)
	model.reset()
	assert_eq(model.chosen_traits(), PackedStringArray())
	assert_eq(model.remaining_points(), 0)


func test_the_picker_texts() -> void:
	assert_eq(TraitPresentationFormatter.format_cost(3), "−3", "a trait that costs points")
	assert_eq(TraitPresentationFormatter.format_cost(-2), "+2", "a trait that gives points")
	assert_eq(TraitPresentationFormatter.format_points(4), "남은 포인트: 4")
	assert_eq(TraitPresentationFormatter.format_points_problem(0), "")
	assert_contains(TraitPresentationFormatter.format_points_problem(-2), "2")
	assert_eq(TraitPresentationFormatter.format_conflict("새가슴"), "새가슴과 함께 고를 수 없음")
	assert_eq(TraitPresentationFormatter.format_conflict("근시"), "근시와 함께 고를 수 없음")
	assert_eq(TraitPresentationFormatter.group_title(TraitDefinition.KIND_GOOD), "좋은 특성")
	assert_eq(TraitPresentationFormatter.group_title(TraitDefinition.KIND_SKILL), "능력 특성")
	assert_eq(TraitPresentationFormatter.group_title(TraitDefinition.KIND_BAD), "나쁜 특성")
	var settings: CharacterSettings = CharacterSettings.new()
	for reason: String in TraitRules.REASONS:
		var text: String = ClientPresentationFormatter.format_creation_reason(reason, settings)
		assert_false(text.is_empty() or text.contains(reason), "%s has its own sentence" % reason)


# ------------------------------------------------------------ 6. NPCs

func test_the_three_friends_have_their_traits() -> void:
	var traits: TraitCatalog = TraitCatalog.load_directory()
	var npcs: NpcCatalog = NpcCatalog.load_directory()
	assert_eq(npcs.validate_against(AppearanceCatalog.load_directory(), traits).size(), 0, "; ".join(npcs.validate_against(AppearanceCatalog.load_directory(), traits)))
	for definition_id: String in FRIENDS:
		var definition: NpcDefinition = npcs.get_definition(definition_id)
		assert_not_null(definition, definition_id)
		if definition == null:
			continue
		assert_eq(Array(definition.traits), FRIENDS[definition_id], definition_id)
	var names: Array = []
	for trait_id: String in npcs.get_definition("npc_jang_dohun").traits:
		names.append(traits.get_definition(trait_id).display_name)
	assert_eq(names, ["손맛", "기름밥 10년", "담력"])
	assert_eq(npcs.get_definition("dev_npc_dohyun").traits, PackedStringArray(), "the dev NPCs have none")


func test_npc_traits_are_checked_against_the_trait_data() -> void:
	var traits: TraitCatalog = TraitCatalog.load_directory()
	var definition: NpcDefinition = NpcCatalog.load_directory().get_definition("npc_jang_dohun").duplicate() as NpcDefinition
	assert_eq(definition.validate_against(null, traits).size(), 0)
	# No point rule for NPCs: three good traits are fine.
	definition.traits = PackedStringArray(["fast_learner", "tough_skin", "packing_expert"])
	assert_eq(definition.validate_against(null, traits).size(), 0)
	definition.traits = PackedStringArray(["steady_nerves", "no_such_trait"])
	assert_eq(definition.validate_against(null, traits).size(), 1, "unknown id")
	definition.traits = PackedStringArray(["steady_nerves", "steady_nerves"])
	assert_eq(definition.validate_against(null, traits).size(), 1, "listed twice")
	definition.traits = PackedStringArray(["steady_nerves", "faint_hearted"])
	assert_eq(definition.validate_against(null, traits).size(), 1, "a pair that excludes each other")
	assert_eq(definition.validate_against(null).size(), 0, "without trait data the traits are not checked")
