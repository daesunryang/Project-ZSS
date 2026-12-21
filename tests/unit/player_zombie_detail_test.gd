extends TestCase
## C plan step 5: the zombie of a detailed survivor keeps the survivor's
## face, body, worn clothes and visible wear as a photograph (ZombieLook
## "detail" and "wear"). User decisions (2026-12-18): "그 캐릭터가 죽으면 그
## 얼굴 그대로 좀비가 될 예정이야", "텍스처만", identity "알아봐도 된다".
## No network here (player_zombie_detail_net_test.gd has the wire).

const WORLD: String = "player_zombie_detail_test_world"
const SPAWN_AT: Vector3 = Vector3(1.0, 0.0, 2.0)
const DEATH_AT: Vector3 = Vector3(6.0, 0.0, -4.0)
const DELAY_SEC: float = 5.0
const TICK: float = 0.1
const LETHAL_DAMAGE: float = 100000.0
const HAIR_SEC: float = 200.0
const BEARD_SEC: float = 100.0
const SOIL_SEC: float = 50.0
const MALE_LOOK: Dictionary = {"sex": "male", "base": {"height": 40, "fat": 30, "jaw": -55, "hair": "crop", "beard": "stubble"}, "outfit": {"outer": "none", "top": "hoodie", "top_color": "red", "hat": "none"}}
const FEMALE_LOOK: Dictionary = {"sex": "female", "base": {"height": -60, "skin": -40, "hair": "long", "hair_color": "blond"}, "outfit": {"outer": "original", "top": "tee", "mask": "none"}}

var _root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_root = ""


func after_each() -> void:
	if not _root.is_empty():
		SaveService.remove_tree(_root)
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _config() -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: never mutate them.
	var survival: SurvivalSettings = config.survival.duplicate()
	survival.respawn_delay_sec = DELAY_SEC
	survival.infection_chance_bite = 1.0
	config.survival = survival
	var gameplay: GameplaySettings = config.gameplay.duplicate()
	gameplay.player_spawn_position = SPAWN_AT
	config.gameplay = gameplay
	var character: CharacterSettings = config.character.duplicate()
	character.grooming_hair_full_world_sec = HAIR_SEC
	character.grooming_beard_full_world_sec = BEARD_SEC
	character.grooming_soil_full_world_sec = SOIL_SEC
	config.character = character
	config.dev_seed = DevWorldSeed.new()
	var zombie: ZombieSettings = ZombieSettings.new()
	zombie.dev_spawn_count = 0
	# At once and on its feet: tests/unit/zombie_rise_test.gd has the rise.
	zombie.player_rise_delay_sec = 0.0
	zombie.rise_duration_sec = 0.0
	zombie.sight_range_m = 0.0
	zombie.hearing_multiplier = 0.0
	zombie.wander_pause_min_sec = 1.0e9
	zombie.wander_pause_max_sec = 1.0e9
	zombie.wander_speed_mps = 0.0
	config.zombie = zombie
	config.require_character_creation = true
	return config


func _world() -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_not_null(world)
	return world


func _wardrobe(world: ServerWorld) -> WardrobeService:
	return world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService


func _grooming(world: ServerWorld) -> GroomingService:
	return world.get_system(GroomingService.SYSTEM_ID) as GroomingService


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _player(world: ServerWorld, key: String, look: Variant) -> String:
	var state: PlayerState = world.join(key)
	var sex: String = str((look as Dictionary)["sex"]) if look != null else "male"
	assert_eq(world.create_character(state.player_id, key.capitalize(), {"sex": sex}, [], look).reason, "", "create " + key)
	return state.player_id


func _give(world: ServerWorld, player_id: String, definition_id: String) -> String:
	var at: Vector3 = world.get_player(player_id).position
	var item_id: String = world.inventory.spawn_world_item(definition_id, 1, world.cell_id_at(at), at)
	assert_false(item_id.is_empty(), "spawn " + definition_id)
	assert_eq(world.try_pickup(player_id, item_id).reason, "", "pick up " + definition_id)
	return item_id


func _run_world(world: ServerWorld, world_sec: float) -> void:
	for tick: int in ceili(world_sec / (TICK * world.clock.time_scale)):
		world.step_systems(TICK)


func _run(world: ServerWorld, seconds: float) -> void:
	for tick: int in roundi(seconds / TICK):
		world.step_systems(TICK)


func _infect(world: ServerWorld, player_id: String) -> void:
	var result: ActionResult = _survival(world).apply_infection_exposure(player_id, InfectionState.Exposure.BITE, "zombie_000001")
	assert_eq(str(result.event.get("event_type", "")), SurvivalService.EVENT_PLAYER_INFECTED, "infected")


func _kill(world: ServerWorld, player_id: String) -> void:
	assert_true(_survival(world).apply_damage(player_id, DamageInput.create("zombie_000001", BodyPart.Part.LEFT_ARM, Wound.Type.LACERATION, LETHAL_DAMAGE)).ok, "kill")


func _held(world: ServerWorld, player_id: String) -> Array[ItemInstance]:
	return world.inventory.items_in_inventory(world.get_player(player_id).inventory_id)


## A dressed, grown survivor standing at DEATH_AT: [player_id, cap id].
func _dressed_survivor(world: ServerWorld, key: String, look: Dictionary) -> Array:
	var player_id: String = _player(world, key, look)
	var cap: String = _give(world, player_id, "wear_cap")
	assert_true(_wardrobe(world).try_wear(player_id, cap).ok, "wear the cap")
	_run_world(world, HAIR_SEC * 0.5)
	world.get_player(player_id).position = DEATH_AT
	return [player_id, cap]


func _only_zombie(world: ServerWorld) -> ZombieState:
	var ids: PackedStringArray = _zombies(world).zombie_ids()
	assert_eq(ids.size(), 1, "one zombie")
	return _zombies(world).get_zombie(ids[0]) if ids.size() == 1 else null


func _sample_look(sex: String = "male") -> Dictionary:
	var detail: Dictionary = SurvivorLook.check_document(MALE_LOOK if sex == "male" else FEMALE_LOOK).event["look"]
	var marks: Array = SurvivorGrooming.no_marks()
	marks[2] = SurvivorGrooming.MARK_BLEEDING
	marks[0] = SurvivorGrooming.MARK_CLOSED
	var wear: Dictionary = SurvivorGrooming.document(7, 5 if sex == "male" else 0, 3, marks)
	var appearance: Dictionary = AppearanceCatalog.load_directory().default_selection()
	appearance["sex"] = sex
	if sex == "female":
		appearance["beard"] = AppearanceCatalog.NO_BEARD
	return ZombieLook.inherited(appearance, "player_000001", "", ZombieLook.ORIGIN_PLAYER, detail, wear)


# ------------------------------------------------------------ the document

func test_the_detail_is_a_deep_photograph_of_a_valid_pair() -> void:
	var detail: Dictionary = SurvivorLook.check_document(MALE_LOOK).event["look"]
	var wear: Dictionary = SurvivorGrooming.document(4, 6, 2, SurvivorGrooming.no_marks())
	var appearance: Dictionary = AppearanceCatalog.load_directory().default_selection()
	appearance["sex"] = "male"
	var look: Dictionary = ZombieLook.inherited(appearance, "player_000001", "", ZombieLook.ORIGIN_PLAYER, detail, wear)
	assert_true(ZombieLook.has_detail(look))
	assert_eq(look[ZombieLook.KEY_DETAIL], detail)
	assert_eq(look[ZombieLook.KEY_WEAR], wear)
	assert_true(ZombieLook.valid_shape(look))
	detail["base"]["height"] = -100
	wear[SurvivorGrooming.KEY_MARKS][0] = SurvivorGrooming.MARK_BLEEDING
	assert_eq(look[ZombieLook.KEY_DETAIL]["base"]["height"], 40, "the zombie keeps its own copy")
	assert_eq(look[ZombieLook.KEY_WEAR][SurvivorGrooming.KEY_MARKS][0], SurvivorGrooming.MARK_NONE)
	# Only a player zombie can carry it; a clean survivor has wear {}.
	assert_false(ZombieLook.has_detail(ZombieLook.inherited(appearance, "npc_1", "", ZombieLook.ORIGIN_NPC, detail, wear)))
	assert_eq(ZombieLook.inherited(appearance, "player_000001", "", ZombieLook.ORIGIN_PLAYER, detail, {})[ZombieLook.KEY_WEAR], {})
	# Nothing private: the keys are the public look only.
	assert_eq(look.keys(), ["appearance", "outfit", "origin", "detail", "wear"])


func test_malformed_details_are_refused_on_the_wire_and_at_spawn() -> void:
	var good: Dictionary = _sample_look()
	assert_true(ZombieLook.valid_shape(good))
	assert_true(ZombieNetProtocol.valid_look(good))
	var cases: Dictionary = {}
	var float_slider: Dictionary = good.duplicate(true)
	float_slider["detail"]["base"]["height"] = 40.0
	cases["a float slider"] = float_slider
	var missing: Dictionary = good.duplicate(true)
	(missing["detail"]["base"] as Dictionary).erase("jaw")
	cases["a missing slider"] = missing
	var extra: Dictionary = good.duplicate(true)
	extra["detail"]["outfit"]["cape"] = "red"
	cases["an unknown key"] = extra
	var option: Dictionary = good.duplicate(true)
	option["detail"]["outfit"]["hat"] = "crown"
	cases["an unknown option"] = option
	var range_slider: Dictionary = good.duplicate(true)
	range_slider["detail"]["base"]["age"] = -5
	cases["a slider out of range"] = range_slider
	var alone: Dictionary = good.duplicate(true)
	alone.erase("wear")
	cases["detail without wear"] = alone
	var wear_only: Dictionary = good.duplicate(true)
	wear_only.erase("detail")
	cases["wear without detail"] = wear_only
	var npc: Dictionary = good.duplicate(true)
	npc["origin"] = "npc"
	cases["an npc with a detail"] = npc
	var unnamed: Dictionary = good.duplicate(true)
	unnamed.erase("origin")
	cases["no origin"] = unnamed
	var grown: Dictionary = good.duplicate(true)
	grown["wear"]["hair"] = SurvivorGrooming.GROWTH_STEPS + 1
	cases["hair past the longest step"] = grown
	var float_wear: Dictionary = good.duplicate(true)
	float_wear["wear"]["soil"] = 3.0
	cases["a float step"] = float_wear
	var short_marks: Dictionary = good.duplicate(true)
	(short_marks["wear"]["marks"] as Array).pop_back()
	cases["nine marks"] = short_marks
	var other_sex: Dictionary = good.duplicate(true)
	other_sex["appearance"]["sex"] = "female"
	cases["the 13 slots name the other sex"] = other_sex
	var bearded_woman: Dictionary = _sample_look("female")
	bearded_woman["wear"]["beard"] = 3
	cases["beard growth on a woman"] = bearded_woman
	var beard_option: Dictionary = _sample_look("female")
	beard_option["detail"]["base"]["beard"] = "full"
	cases["a beard option on a woman"] = beard_option
	var jacket: Dictionary = good.duplicate(true)
	jacket["detail"]["outfit"]["outer"] = "original"
	cases["the jacket over a hoodie"] = jacket
	var not_a_dict: Dictionary = good.duplicate(true)
	not_a_dict["detail"] = "male"
	cases["a string detail"] = not_a_dict
	for reason: String in cases:
		assert_false(ZombieLook.valid_shape(cases[reason]), reason)
		assert_false(ZombieNetProtocol.valid_look(cases[reason]), reason + " (wire)")
	assert_true(ZombieLook.valid_shape(_sample_look("female")), "a valid woman")


func test_a_json_save_reads_back_as_integers_and_damage_is_recovered() -> void:
	var catalog: AppearanceCatalog = AppearanceCatalog.load_directory()
	var good: Dictionary = _sample_look()
	var through_json: Variant = JSON.parse_string(JSON.stringify(good))
	assert_eq(typeof(through_json["detail"]["base"]["height"]), TYPE_FLOAT, "JSON gives floats")
	var restored: Dictionary = ZombieLook.restore(through_json, "zombie_000001", catalog)
	assert_eq(restored, good)
	assert_eq(typeof(restored["detail"]["base"]["height"]), TYPE_INT)
	assert_eq(typeof(restored["wear"]["marks"][2]), TYPE_INT)
	assert_true(ZombieLook.valid_shape(restored), "a restored look is a valid wire look")
	# A bad wear is dropped alone; a bad detail drops both; the 13 slots stay.
	var bad_wear: Dictionary = good.duplicate(true)
	bad_wear["wear"]["hair"] = 99
	var kept: Dictionary = ZombieLook.restore(bad_wear, "zombie_000001", catalog)
	assert_eq(kept["detail"], good["detail"])
	assert_eq(kept["wear"], {})
	var bad_detail: Dictionary = good.duplicate(true)
	bad_detail["detail"]["outfit"]["hat"] = "crown"
	var plain: Dictionary = ZombieLook.restore(bad_detail, "zombie_000001", catalog)
	assert_false(ZombieLook.has_detail(plain))
	assert_false(plain.has("wear"))
	assert_eq(plain["appearance"], good["appearance"])
	var half: Dictionary = good.duplicate(true)
	half.erase("wear")
	assert_eq(ZombieLook.restore(half, "zombie_000001", catalog)["wear"], {}, "a lost wear key reads as clean")
	var fractional: Dictionary = good.duplicate(true)
	fractional["detail"]["base"]["height"] = 40.5
	assert_false(ZombieLook.has_detail(ZombieLook.restore(fractional, "zombie_000001", catalog)))
	assert_contains("\n".join(GameLogger.captured_lines()), "invalid saved detailed look dropped")
	# Saves from before step 5 read exactly as before.
	var old: Dictionary = good.duplicate(true)
	old.erase("detail")
	old.erase("wear")
	assert_eq(ZombieLook.restore(old, "zombie_000001", catalog), old)
	assert_eq(ZombieLook.restore({}, "zombie_000001", catalog), {})
	# A ZombieState copy is independent of the zombie that made it.
	var zombie: ZombieState = ZombieState.new()
	zombie.zombie_id = "zombie_000001"
	zombie.look = good.duplicate(true)
	var saved: Dictionary = zombie.to_dict()
	saved["look"]["detail"]["base"]["height"] = 0
	assert_eq(zombie.look["detail"]["base"]["height"], 40)


# ------------------------------------------------------------ the server

func test_an_infected_survivor_turns_with_what_it_wore_and_drops_only_the_item() -> void:
	var world: ServerWorld = _world()
	var dressed: Array = _dressed_survivor(world, "minho", MALE_LOOK)
	var him: String = dressed[0]
	var cap: String = dressed[1]
	var shown_alive: Dictionary = _wardrobe(world).display_look(him)
	var wear_alive: Dictionary = _grooming(world).visible_document(him)
	assert_eq(shown_alive["outfit"]["hat"], "cap", "the worn cap is shown")
	assert_true(int(wear_alive.get("hair", 0)) > 0 and int(wear_alive.get("beard", 0)) > 0, "grown: %s" % str(wear_alive))
	var carried_before: int = _held(world, him).size()
	_infect(world, him)
	_kill(world, him)
	assert_false(_survival(world).is_alive(him))
	var zombie: ZombieState = _only_zombie(world)
	if zombie == null:
		return
	assert_eq(zombie.look[ZombieLook.KEY_DETAIL], shown_alive, "the zombie wears what the survivor showed")
	assert_eq(zombie.look[ZombieLook.KEY_WEAR]["hair"], wear_alive["hair"])
	assert_eq(zombie.look[ZombieLook.KEY_WEAR]["beard"], wear_alive["beard"])
	assert_true(ZombieLook.valid_shape(zombie.look))
	assert_eq(zombie.look["origin"], ZombieLook.ORIGIN_PLAYER)
	# The cap went into the body, as the one item it is, and up with it
	# (corpse-loot): the zombie carries it, nothing lies on the ground.
	assert_eq(_held(world, him).size(), 0)
	assert_eq(carried_before, 1)
	assert_eq(world.inventory.get_item(cap).location_id, _zombies(world).carried_inventory_id(zombie.zombie_id))
	assert_eq(world.inventory.world_item_ids().size(), 0)
	assert_eq(_wardrobe(world).worn_items(him), {})
	# The dead body keeps the cap on until the next character.
	assert_eq(_wardrobe(world).display_look(him)["outfit"]["hat"], "cap")
	# Nothing private: no item, id, name, trait or stat in the look.
	var text: String = JSON.stringify(zombie.look)
	for forbidden: String in [cap, him, "Minho", "player_id", "item", "trait", "health", "infection", "wound"]:
		assert_not_contains(text, forbidden)


func test_the_zombie_does_not_change_with_the_next_character_the_cap_or_growth() -> void:
	var world: ServerWorld = _world()
	var dressed: Array = _dressed_survivor(world, "minho", MALE_LOOK)
	var him: String = dressed[0]
	var cap: String = dressed[1]
	var her: String = _player(world, "jisu", FEMALE_LOOK)
	_infect(world, him)
	_kill(world, him)
	var zombie: ZombieState = _only_zombie(world)
	if zombie == null:
		return
	var photo: Dictionary = zombie.look.duplicate(true)
	# Another survivor gets the cap (the zombie carried it: test setup moves
	# it straight across) and wears it, then the world runs on.
	assert_true(world.inventory.transfer_item(_zombies(world).carried_inventory_id(zombie.zombie_id), cap, world.get_player(her).inventory_id, 1).ok)
	assert_true(_wardrobe(world).try_wear(her, cap).ok)
	_run(world, DELAY_SEC + 1.0)
	# The next character is someone else with another look.
	assert_eq(world.create_character(him, "Second", {"sex": "female"}, [], FEMALE_LOOK).reason, "")
	assert_eq(_wardrobe(world).display_look(him)["sex"], "female", "the next character shows its own look")
	assert_eq(_wardrobe(world).display_look(him)["outfit"]["hat"], "none")
	world.get_player(him).character.look["base"]["height"] = 100
	_run_world(world, HAIR_SEC)
	assert_true(int(_grooming(world).visible_document(him).get("hair", 0)) > 0, "the next character grows")
	assert_eq(zombie.look, photo, "the zombie is a photograph")
	assert_eq(_zombies(world).zombie_count(), 1)


func test_deaths_without_infection_and_13_slot_characters_keep_their_old_paths() -> void:
	var world: ServerWorld = _world()
	var dressed: Array = _dressed_survivor(world, "minho", MALE_LOOK)
	var him: String = dressed[0]
	_kill(world, him)
	assert_eq(_zombies(world).zombie_count(), 0, "no infection, no zombie")
	assert_eq(_wardrobe(world).display_look(him)["outfit"]["hat"], "cap", "the dead body keeps its look")
	_run(world, DELAY_SEC + 1.0)
	assert_eq(world.create_character(him, "Again", {"sex": "male"}, [], MALE_LOOK).reason, "")
	assert_eq(_wardrobe(world).display_look(him)["outfit"]["hat"], "none", "the frozen look ends with the character")
	# A 13-slot character turns with the 13 slots only.
	var plain: String = _player(world, "plain", null)
	world.get_player(plain).position = DEATH_AT
	_infect(world, plain)
	_kill(world, plain)
	var zombie: ZombieState = _only_zombie(world)
	if zombie == null:
		return
	assert_false(ZombieLook.has_detail(zombie.look))
	assert_eq(zombie.look.keys(), ["appearance", "outfit", "origin"])


func test_a_woman_turns_without_beard_and_a_delayed_spawn_keeps_the_photograph() -> void:
	var world: ServerWorld = _world()
	var dressed: Array = _dressed_survivor(world, "jisu", FEMALE_LOOK)
	var her: String = dressed[0]
	var zombies: ZombieService = _zombies(world)
	_infect(world, her)
	# A death inside the zombie step waits for the end of the step.
	zombies._stepping = true
	_kill(world, her)
	zombies._stepping = false
	assert_eq(zombies.zombie_count(), 0, "still waiting")
	assert_eq(zombies._pending_player_zombies.size(), 1)
	var shown: Dictionary = _wardrobe(world).display_look(her)
	_run(world, DELAY_SEC + 1.0)
	assert_eq(zombies.zombie_count(), 1)
	var zombie: ZombieState = _only_zombie(world)
	if zombie == null:
		return
	assert_eq(zombie.look[ZombieLook.KEY_DETAIL], shown)
	assert_eq(zombie.look[ZombieLook.KEY_DETAIL]["sex"], "female")
	assert_eq(int(zombie.look[ZombieLook.KEY_WEAR].get("beard", 0)), 0)
	assert_true(zombies._pending_player_zombies.is_empty())
	# A refused spawn (the limit) leaves nothing behind for the next death.
	var dressed_again: Array = _dressed_survivor(world, "dana", FEMALE_LOOK)
	zombies._settings.max_active_zombies = 1
	_infect(world, dressed_again[0])
	_kill(world, dressed_again[0])
	assert_eq(zombies.zombie_count(), 1, "skipped at the limit")
	assert_eq(zombies.skipped_player_zombie_count, 1)
	assert_true(zombies._pending_player_zombies.is_empty())


func test_a_detailed_zombie_survives_a_save_and_restart_exactly() -> void:
	_root = "user://test_saves/player_zombie_detail_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), config)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var dressed: Array = _dressed_survivor(world, "minho", MALE_LOOK)
	_infect(world, dressed[0])
	_kill(world, dressed[0])
	var zombie: ZombieState = _only_zombie(world)
	if zombie == null:
		return
	var photo: Dictionary = zombie.look.duplicate(true)
	assert_eq(persistence.save(world), OK)
	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)
	assert_not_null(restored)
	if restored == null:
		return
	(restored.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).load_all_saved_cells(restored)
	var again: ZombieState = _zombies(restored).get_zombie(zombie.zombie_id)
	assert_not_null(again)
	if again == null:
		return
	assert_eq(again.look, photo)
	assert_eq(typeof(again.look["detail"]["base"]["height"]), TYPE_INT, "integers after JSON")
	assert_true(ZombieNetProtocol.valid_look(again.look), "a restored look can be sent")
