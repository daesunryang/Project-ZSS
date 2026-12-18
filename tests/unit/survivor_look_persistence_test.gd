extends TestCase
## C plan 3B: the detailed SurvivorLook of a character on the server. It is
## created with the character, copied with it, saved in the player file and
## read back after a real restart, next to the unchanged 13 slots. A
## character without one keeps only its 13 slots (nothing is derived), a
## malformed look refuses the whole request, and outfit choices grant no
## item.

const WORLD: String = "survivor_look_persistence_test_world"
const SINGLE: String = "t3b_single"
const SPAWN_AT: Vector3 = Vector3(1.0, 0.0, 2.0)
const DELAY_SEC: float = 5.0
const TICK: float = 0.1
const LETHAL_DAMAGE: float = 100000.0

var _survival_settings: SurvivalSettings = null
var _gameplay: GameplaySettings = null
var _character: CharacterSettings = null
var _root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_root = ""
	_survival_settings = SurvivalSettings.new()
	_survival_settings.respawn_delay_sec = DELAY_SEC
	_gameplay = GameplaySettings.new()
	_gameplay.player_spawn_position = SPAWN_AT
	_character = CharacterSettings.new()


func after_each() -> void:
	if not _root.is_empty():
		SaveService.remove_tree(_root)
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _config(require_creation: bool) -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: never mutate them.
	config.survival = _survival_settings
	config.gameplay = _gameplay
	config.character = _character
	var catalog: ItemCatalog = ItemCatalog.new()
	var single: ItemDefinition = ItemDefinition.new()
	single.definition_id = SINGLE
	catalog.add(single)
	config.catalog = catalog
	config.dev_seed = DevWorldSeed.new()
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.require_character_creation = require_creation
	return config


func _rules() -> CharacterRules:
	return CharacterRules.new(CharacterSettings.new(), AppearanceCatalog.load_directory())


func _kill(world: ServerWorld, player_id: String) -> void:
	var survival: SurvivalService = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	var result: ActionResult = survival.apply_damage(player_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE))
	if not result.ok:
		fail("test setup: kill failed: " + result.reason)


func _run(world: ServerWorld, seconds: float) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		world.step_systems(TICK)


## Every slider at its lowest (`low`) or highest value, with the given choices.
func _extreme_look(sex: String, low: bool, base: Dictionary = {}, outfit: Dictionary = {}) -> Dictionary:
	var sliders: Dictionary = {}
	for key: String in SurvivorLook.SLIDERS:
		sliders[key] = roundi(SurvivorLook.SLIDERS[key] * SurvivorLook.SLIDER_STEPS) if low else SurvivorLook.SLIDER_STEPS
	sliders.merge(base, true)
	return {"sex": sex, "base": sliders, "outfit": outfit.duplicate()}


func _complete(look: Dictionary) -> Dictionary:
	var checked: ActionResult = SurvivorLook.check_document(look)
	assert_true(checked.ok, "test setup: look is valid: " + checked.reason)
	return checked.event.get("look", {})


## What a player holds, as sorted definition ids (no item ids: two players
## get different ones).
func _held(world: ServerWorld, player_id: String) -> PackedStringArray:
	var ids: PackedStringArray = []
	for item: ItemInstance in world.inventory.items_in_inventory(world.get_player(player_id).inventory_id):
		ids.append("%s x%d" % [item.definition_id, item.quantity])
	ids.sort()
	return ids


func _last_fatal_line() -> String:
	var lines: PackedStringArray = GameLogger.captured_lines()
	for index: int in range(lines.size() - 1, -1, -1):
		if lines[index].contains("[FATAL]") or lines[index].contains("[ERROR]"):
			return lines[index]
	return ""


# ------------------------------------------------------------ requests

func test_a_request_without_a_look_is_the_earlier_request() -> void:
	var rules: CharacterRules = _rules()
	var checked: ActionResult = rules.check_request("Rick", {"top_color": "red"})
	assert_true(checked.ok, checked.reason)
	assert_eq(checked.event[CharacterProfile.KEY_LOOK], {}, "no look requested, none made")
	var profile: CharacterProfile = CharacterRules.profile_of(checked)
	assert_false(profile.has_look())
	assert_false(profile.to_dict().has(CharacterProfile.KEY_LOOK), "saved in the earlier shape")
	assert_eq(profile.appearance, rules.catalog.check_selection({"top_color": "red"}).event["appearance"], "13 slots unchanged")


func test_a_request_with_a_look_keeps_the_complete_integer_document() -> void:
	var rules: CharacterRules = _rules()
	var sparse: Dictionary = {"sex": "female", "base": {"jaw": -100, "age": 100, "hair": "long"}, "outfit": {"hat": "trail"}}
	var checked: ActionResult = rules.check_request("Maggie", {"sex": "female"}, [], sparse)
	assert_true(checked.ok, checked.reason)
	var look: Dictionary = checked.event[CharacterProfile.KEY_LOOK]
	assert_eq(look, _complete(sparse))
	assert_eq(look["base"]["jaw"], -100)
	assert_eq(typeof(look["base"]["age"]), TYPE_INT, "sliders are integer hundredths")
	assert_eq(look["base"]["face_width"], 0, "a missing slider has its default")
	assert_eq(look["outfit"]["mask"], "none")
	assert_eq(sparse["base"].size(), 3, "the request is not changed")
	assert_eq(CharacterRules.profile_of(checked).look, look)


func test_malformed_looks_and_contradictions_are_refused() -> void:
	var rules: CharacterRules = _rules()
	var cases: Array = [
		["not a look", SurvivorLook.REASON_BAD_TYPE],
		[[], SurvivorLook.REASON_BAD_TYPE],
		[{"sex": "robot"}, SurvivorLook.REASON_UNKNOWN_SEX],
		[{"sex": 1}, SurvivorLook.REASON_BAD_TYPE],
		[{"sex": "male", "extra": {}}, SurvivorLook.REASON_UNKNOWN_KEY],
		[{"sex": "male", "base": {"jaw": 101}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"sex": "male", "base": {"age": -1}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"sex": "male", "base": {"jaw": 0.5}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"sex": "male", "base": {"jaw": "1"}}, SurvivorLook.REASON_BAD_TYPE],
		[{"sex": "male", "base": {"tail": 0}}, SurvivorLook.REASON_UNKNOWN_KEY],
		[{"sex": "male", "base": {"hair": "mohawk"}}, SurvivorLook.REASON_UNKNOWN_OPTION],
		[{"sex": "male", "outfit": {"hat": "crown"}}, SurvivorLook.REASON_UNKNOWN_OPTION],
		[{"sex": "male", "outfit": {"top": "hoodie"}}, SurvivorLook.REASON_JACKET_NEEDS_TEE],
		[{"sex": "female", "base": {"beard": "full"}}, SurvivorLook.REASON_BEARD_NOT_ALLOWED],
		# Both fields describe one body.
		[{"sex": "female"}, CharacterRules.REASON_LOOK_SEX_MISMATCH],
		# A look without a sex is a male look: no silent default to the slots.
		[{"base": {"jaw": 10}}, CharacterRules.REASON_LOOK_SEX_MISMATCH, {"sex": "female"}],
	]
	for case: Array in cases:
		var appearance: Dictionary = case[2] if case.size() > 2 else {"sex": "male"}
		var checked: ActionResult = rules.check_request("Rick", appearance, [], case[0])
		assert_false(checked.ok, "refused: %s" % str(case[0]))
		assert_eq(checked.reason, case[1], str(case[0]))
	# The look is checked after the name and the slots, before the traits.
	assert_eq(rules.check_request("", {}, [], "bad").reason, rules.check_request("", {}).reason, "name first")
	assert_eq(rules.check_request("Rick", {"sex": "female", "beard": "goatee"}, [], "bad").reason, CharacterRules.REASON_BEARD_NOT_ALLOWED, "slots first")
	assert_eq(rules.check_request("Rick", {}, ["no_such_trait"], "bad").reason, SurvivorLook.REASON_BAD_TYPE, "look before traits")


func test_a_refused_look_creates_nothing() -> void:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config(true))
	var alice: PlayerState = world.join("alice")
	var before: Dictionary = world.to_documents()["players"]
	var bad: Array = [{"sex": "male", "base": {"jaw": 1000}}, {"sex": "female"}, {"sex": "male", "outfit": {"top": "base"}}]
	for look: Variant in bad:
		var result: ActionResult = world.create_character(alice.player_id, "Rick", {"sex": "male"}, [], look)
		assert_false(result.ok, str(look))
		assert_false(alice.has_character(), "no partial character")
		assert_false(world.is_online(alice.player_id))
	assert_eq(world.to_documents()["players"], before, "the player file is unchanged")
	# A living character is not replaced or touched by a refused look either.
	var good: Dictionary = _extreme_look("male", true)
	assert_true(world.create_character(alice.player_id, "Rick", {"sex": "male"}, [], good).ok)
	var kept: Dictionary = alice.character.to_dict()
	assert_false(world.create_character(alice.player_id, "Other", {"sex": "male"}, [], {"sex": "robot"}).ok)
	assert_eq(alice.character.to_dict(), kept)


# ------------------------------------------------------------ copies

func test_copies_do_not_share_the_look() -> void:
	var look: Dictionary = _complete(_extreme_look("male", false, {"beard": "full"}, {"mask": "cloth"}))
	var original: CharacterProfile = CharacterProfile.create("Rick", {"sex": "male"}, PackedStringArray(["farm_raised"]), look)
	look["base"]["jaw"] = 0
	assert_eq(original.look["base"]["jaw"], 100, "create copies the given look")
	var copied: CharacterProfile = original.copy()
	copied.look["base"]["jaw"] = -50
	copied.look["outfit"]["mask"] = "none"
	assert_eq(original.look["base"]["jaw"], 100, "a copy's nested change stays in the copy")
	assert_eq(original.look["outfit"]["mask"], "cloth")
	var saved: Dictionary = original.to_dict()
	saved[CharacterProfile.KEY_LOOK]["base"]["jaw"] = 7
	assert_eq(original.look["base"]["jaw"], 100, "the saved document is a copy")
	var next: CharacterProfile = CharacterRules.without_traits(original)
	assert_eq(next.traits.size(), 0)
	assert_eq(next.look, original.look, "the look carries over with the name")
	next.look["base"]["jaw"] = 1
	assert_eq(original.look["base"]["jaw"], 100)

	var world: ServerWorld = ServerComposition.create_world(WORLD, _config(true))
	var alice: PlayerState = world.join("alice")
	var bob: PlayerState = world.join("bob")
	var request: Dictionary = _extreme_look("female", true)
	var created: ActionResult = world.create_character(alice.player_id, "Alice", {"sex": "female"}, [], request)
	assert_true(created.ok, created.reason)
	assert_true(world.create_character(bob.player_id, "Bob", {"sex": "female"}, [], request).ok)
	request["base"]["jaw"] = 55
	created.event["look"]["base"]["jaw"] = 66
	alice.character.look["outfit"]["hat"] = "cap"
	assert_eq(bob.character.look["base"]["jaw"], -100, "players do not share a look")
	assert_eq(bob.character.look["outfit"]["hat"], "none")
	assert_eq(alice.character.look["base"]["jaw"], -100, "neither with the request nor with the event")


# ------------------------------------------------------------ saving

func test_detailed_looks_survive_save_and_restart() -> void:
	_root = "user://test_saves/survivor_look_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config(true)
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), config)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var alice: PlayerState = world.join("alice")
	var bob: PlayerState = world.join("bob")
	var carol: PlayerState = world.join("carol")
	# Alice: every slider at its lowest, female, full outfit.
	var alice_look: Dictionary = _extreme_look("female", true, {"hair": "long", "hair_color": "gray", "brow": "arched"},
			{"outer": "none", "top": "hoodie", "top_color": "black", "bottom": "shorts", "hat": "beanie", "glasses": "goggles", "ears": "stud", "neck": "scarf", "bag": "pack", "gloves": "work", "wrist": "watch"})
	# Bob: every slider at its highest, a full beard under a cloth mask.
	var bob_look: Dictionary = _extreme_look("male", false, {"beard": "full", "beard_color": "brown", "hair": "crop"}, {"mask": "cloth", "hat": "cap", "bag": "sling"})
	assert_eq(world.create_character(alice.player_id, "Alice", {"sex": "female", "hair_style": "long"}, ["clumsy", "quick_hands"], alice_look).reason, "")
	assert_eq(world.create_character(bob.player_id, "Bob", {"sex": "male", "beard": "full"}, [], bob_look).reason, "")
	# Carol: the earlier request, 13 slots only.
	assert_eq(world.create_character(carol.player_id, "Carol", {"top_color": "navy", "beard": "goatee"}).reason, "")
	assert_eq(_held(world, alice.player_id), _held(world, carol.player_id), "a full outfit grants no item")
	assert_eq(_held(world, bob.player_id), _held(world, carol.player_id))
	var held: PackedStringArray = _held(world, alice.player_id)
	var profiles: Dictionary = {}
	for state: PlayerState in [alice, bob, carol]:
		profiles[state.player_id] = state.character.to_dict()
		world.leave(state.player_id)
	assert_eq(persistence.save(world), OK)
	var file: Dictionary = world.to_documents()["players"][carol.player_id]
	assert_false((file[PlayerState.KEY_CHARACTER] as Dictionary).has(CharacterProfile.KEY_LOOK), "carol's file keeps the earlier shape")
	assert_eq(int(file["schema_version"]), 5, "same player file version")

	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)
	assert_not_null(restored, "the save loads: %s" % _last_fatal_line())
	if restored == null:
		return
	for player_id: String in profiles:
		assert_eq(restored.get_player(player_id).character.to_dict(), profiles[player_id], player_id)
	var restored_alice: CharacterProfile = restored.get_player(alice.player_id).character
	var restored_bob: CharacterProfile = restored.get_player(bob.player_id).character
	assert_eq(restored_alice.look, _complete(alice_look))
	assert_eq(restored_alice.look["base"]["jaw"], -100)
	assert_eq(restored_alice.look["base"]["age"], 0)
	assert_eq(typeof(restored_alice.look["base"]["jaw"]), TYPE_INT, "integers again after JSON")
	assert_eq(restored_bob.look["base"]["jaw"], 100)
	assert_eq(restored_bob.look["base"]["beard"], "full", "the beard under the mask is kept")
	assert_eq(restored_bob.look["outfit"]["mask"], "cloth")
	assert_eq(restored_bob.appearance["beard"], "full")
	assert_false(restored.get_player(carol.player_id).character.has_look(), "nothing derived for carol")
	assert_eq(restored.get_player(carol.player_id).character.appearance["beard"], "goatee")
	restored.join("alice")
	assert_true(restored.is_online(alice.player_id))
	assert_eq(_held(restored, alice.player_id), held, "loading grants nothing either")
	# Saved again unchanged.
	assert_eq(restored.to_documents()["players"][bob.player_id][PlayerState.KEY_CHARACTER], profiles[bob.player_id])


func test_existing_player_files_load_unchanged() -> void:
	var rules: CharacterRules = _rules()
	var migrator: SaveMigrator = SaveMigrations.defaults()[SaveService.CATEGORY_PLAYER]
	var state: PlayerState = PlayerState.new()
	state.player_id = "player_000001"
	state.player_key = "alice"
	state.inventory_id = "inventory_000002"
	state.character = CharacterProfile.create("Alice", rules.catalog.check_selection({"sex": "female", "hair_style": "long"}).event["appearance"], PackedStringArray())
	var current: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	var same: Dictionary = migrator.migrate(current)
	assert_eq(int(same["schema_version"]), 5)
	assert_eq(same[PlayerState.KEY_CHARACTER], current[PlayerState.KEY_CHARACTER], "a v5 file needs no migration")
	var loaded: PlayerState = PlayerState.from_dict(current)
	var restored: CharacterProfile = rules.restore_profile(loaded.character)
	assert_false(restored.has_look())
	assert_eq(restored.appearance, state.character.appearance)
	var resaved: Dictionary = loaded.to_dict()
	resaved[PlayerState.KEY_CHARACTER] = restored.to_dict()
	assert_eq(JSON.stringify(resaved, "", true), JSON.stringify(state.to_dict(), "", true), "saved again as it was")
	# A v4 file still goes through its migration and gets no look.
	var old: Dictionary = current.duplicate(true)
	old["schema_version"] = 4
	old[PlayerState.KEY_CHARACTER]["appearance"]["hair_style"] = "bob"
	var migrated: PlayerState = PlayerState.from_dict(migrator.migrate(old))
	assert_not_null(migrated)
	assert_eq(migrated.character.appearance["hair_style"], "long")
	assert_false(rules.restore_profile(migrated.character).has_look())


func test_saved_looks_are_checked_on_load() -> void:
	var rules: CharacterRules = _rules()
	var look: Dictionary = _complete(_extreme_look("male", false))
	var base: Dictionary = {"name": "Rick", "appearance": {"sex": "male"}, "traits": [], "look": look}
	assert_eq(CharacterProfile.validate_dict(base).size(), 0, "; ".join(CharacterProfile.validate_dict(base)))
	for bad: Variant in [3, "look", [], {}, {"sex": "female", "base": {}, "outfit": {}}, {"sex": 1}, {"base": {}},
			{"sex": "male", "base": [], "outfit": {}}, {"sex": "male", "base": {"jaw": []}}, {"sex": "male", "other": {}},
			{"sex": "male", "base": {}, "outfit": {}, "x": 1}]:
		var broken: Dictionary = base.duplicate(true)
		broken["look"] = bad
		assert_true(CharacterProfile.validate_dict(broken).size() > 0, "refused: %s" % str(bad))
	# JSON floats come back as integers.
	var parsed: CharacterProfile = CharacterProfile.from_dict(JSON.parse_string(JSON.stringify(base)))
	assert_eq(typeof(parsed.look["base"]["jaw"]), TYPE_FLOAT, "JSON gives floats")
	assert_eq(rules.restore_profile(parsed).look, look)
	# A look today's data no longer accepts is kept as saved, never replaced.
	var retired: Dictionary = base.duplicate(true)
	retired["look"]["base"]["hair"] = "retired_style"
	retired["look"]["outfit"]["hat"] = "retired_hat"
	var kept: CharacterProfile = rules.restore_profile(CharacterProfile.from_dict(retired))
	assert_eq(kept.look, retired["look"], "kept exactly")
	assert_true(GameLogger.captured_lines()[-1].contains("saved look is no longer valid"), "and logged")
	# A saved look whose slots did not name a sex gives the slots its sex.
	var sexless: Dictionary = base.duplicate(true)
	sexless["appearance"] = {}
	sexless["look"]["sex"] = "female"
	sexless["look"]["base"]["beard"] = "none"
	assert_eq(rules.restore_profile(CharacterProfile.from_dict(sexless)).appearance["sex"], "female")


# ------------------------------------------------------------ next characters

func test_the_next_character_starts_with_its_own_look() -> void:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config(true))
	var alice: PlayerState = world.join("alice")
	assert_true(world.create_character(alice.player_id, "First", {"sex": "male"}, [], _extreme_look("male", false, {"beard": "full"}, {"mask": "cloth"})).ok)
	_kill(world, alice.player_id)
	_run(world, DELAY_SEC + 1.0)
	assert_true(world.create_character(alice.player_id, "Second", {"top_color": "red"}).ok, "an earlier request after a death")
	assert_eq(alice.character_generation, 2)
	assert_false(alice.character.has_look(), "the dead character's look does not carry over")
	_kill(world, alice.player_id)
	_run(world, DELAY_SEC + 1.0)
	var third: Dictionary = _extreme_look("female", true)
	assert_true(world.create_character(alice.player_id, "Third", {"sex": "female"}, [], third).ok)
	assert_eq(alice.character.look, _complete(third))

	# Where nobody creates characters, the next one keeps the look.
	var lenient: ServerWorld = ServerComposition.create_world(WORLD, _config(false))
	var bob: PlayerState = lenient.join("bob")
	var look: Dictionary = _complete(_extreme_look("male", true, {"beard": "stubble"}))
	bob.character = CharacterProfile.create("Bob", lenient.character_rules.catalog.default_selection(), PackedStringArray(["farm_raised"]), look)
	_kill(lenient, bob.player_id)
	_run(lenient, DELAY_SEC + 1.0)
	assert_eq(bob.character_generation, 2)
	assert_eq(bob.character.look, look)
	assert_eq(bob.character.traits.size(), 0)
