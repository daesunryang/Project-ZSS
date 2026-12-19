extends TestCase
## C plan 3E-1 (docs/09 §14.24 "추가 착용"): the starting outfit stays the
## character's look and grants nothing; only items a character carries can
## be worn over it, by reference. User (2026-12-16): "시작 복장은 기본으로
## 보관하고, 추가로 획득한 옷만 아이템으로 교체".

const WORLD: String = "wardrobe_test_world"
const SPAWN_AT: Vector3 = Vector3(1.0, 0.0, 2.0)
const DELAY_SEC: float = 5.0
const TICK: float = 0.1
const LETHAL_DAMAGE: float = 100000.0
const MALE_LOOK_OUTFIT: Dictionary = {"outer": "original", "top": "tee", "hat": "none", "bag": "pack"}
const FEMALE_LOOK_OUTFIT: Dictionary = {"outer": "none", "top": "hoodie", "top_color": "original", "hat": "trail"}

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
	config.survival = survival
	var gameplay: GameplaySettings = config.gameplay.duplicate()
	gameplay.player_spawn_position = SPAWN_AT
	config.gameplay = gameplay
	config.dev_seed = DevWorldSeed.new()
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.require_character_creation = true
	return config


func _world() -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_not_null(world)
	return world


func _wardrobe(world: ServerWorld) -> WardrobeService:
	return world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService


## Joins and creates a character with a detailed look of `sex`.
func _player(world: ServerWorld, key: String, sex: String) -> String:
	var state: PlayerState = world.join(key)
	var outfit: Dictionary = FEMALE_LOOK_OUTFIT if sex == "female" else MALE_LOOK_OUTFIT
	var look: Dictionary = {"sex": sex, "base": {"height": 30}, "outfit": outfit.duplicate()}
	var created: ActionResult = world.create_character(state.player_id, key.capitalize(), {"sex": sex}, [], look)
	assert_eq(created.reason, "", "create %s" % key)
	return state.player_id


## A new item lying at the player's feet, picked up. Returns its id.
func _give(world: ServerWorld, player_id: String, definition_id: String) -> String:
	var at: Vector3 = world.get_player(player_id).position
	var item_id: String = world.inventory.spawn_world_item(definition_id, 1, world.cell_id_at(at), at)
	assert_false(item_id.is_empty(), "spawn " + definition_id)
	assert_eq(world.try_pickup(player_id, item_id).reason, "", "pick up " + definition_id)
	return item_id


func _inventory_of(world: ServerWorld, player_id: String) -> String:
	return world.get_player(player_id).inventory_id


func _held(world: ServerWorld, player_id: String) -> PackedStringArray:
	var ids: PackedStringArray = []
	for item: ItemInstance in world.inventory.items_in_inventory(_inventory_of(world, player_id)):
		ids.append("%s:%s:%d" % [item.item_instance_id, item.definition_id, item.quantity])
	return ids


func _outfit(world: ServerWorld, player_id: String) -> Dictionary:
	return _wardrobe(world).display_look(player_id)["outfit"]


func _kill(world: ServerWorld, player_id: String) -> void:
	var survival: SurvivalService = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	assert_true(survival.apply_damage(player_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE)).ok, "kill")


func _run(world: ServerWorld, seconds: float) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		world.step_systems(TICK)


# ------------------------------------------------------------ data

func test_every_wearable_names_a_garment_and_a_single_item() -> void:
	var wearables: WearableCatalog = WearableCatalog.load_directory()
	var items: ItemCatalog = ItemCatalog.load_directory()
	assert_eq(wearables.size(), 25)
	assert_eq(wearables.validate_against(items), PackedStringArray())
	var covered: Dictionary = {}
	for item_id: String in wearables.item_definition_ids():
		var wearable: WearableDefinition = wearables.for_item(item_id)
		assert_eq(wearable.validate(), PackedStringArray(), item_id)
		covered["%s=%s" % [wearable.slot, wearable.option]] = true
	# Every garment option of every wearable slot has exactly one item.
	for slot: String in WearableDefinition.SLOTS:
		for option: String in SurvivorLook.options_of(slot):
			assert_eq(covered.has("%s=%s" % [slot, option]), not WearableDefinition.NOT_WORN_OPTIONS.has(option), "%s=%s" % [slot, option])
	assert_eq(CompositionConfig.from_defaults().validate(), PackedStringArray(), "the default composition accepts the wearables")


func test_definitions_refuse_colours_nothing_and_unknown_options() -> void:
	for case: Array in [["wear_x", "top_color", "red"], ["wear_x", "hat", "none"], ["wear_x", "top", "base"], ["wear_x", "hat", "crown"], ["Wear X", "hat", "cap"], ["wear_x", "beard", "full"]]:
		var definition: WearableDefinition = WearableDefinition.new()
		definition.item_definition_id = case[0]
		definition.slot = case[1]
		definition.option = case[2]
		assert_false(definition.validate().is_empty(), str(case))
	var catalog: WearableCatalog = WearableCatalog.new()
	var stacked: ItemCatalog = ItemCatalog.new()
	var item: ItemDefinition = ItemDefinition.new()
	item.definition_id = "wear_x"
	item.max_stack = 5
	stacked.add(item)
	var ok: WearableDefinition = WearableDefinition.new()
	ok.item_definition_id = "wear_x"
	ok.slot = "hat"
	ok.option = "cap"
	assert_eq(catalog.add(ok), OK)
	assert_eq(catalog.add(ok), ERR_ALREADY_EXISTS)
	assert_eq(catalog.validate_against(stacked).size(), 1, "a worn item must not stack")
	assert_eq(catalog.validate_against(ItemCatalog.new()).size(), 1, "a worn item must exist")


func test_compose_keeps_the_start_and_the_jacket_rule() -> void:
	var base: Dictionary = SurvivorLook.check_document({"sex": "male", "outfit": {"top_color": "red", "bag": "pack"}}).event["look"]
	var before: Dictionary = base.duplicate(true)
	var hooded: Dictionary = WardrobeService.compose_look(base, {"top": "hoodie"})
	assert_eq(base, before, "the start is not changed")
	assert_eq(hooded["outfit"]["top"], "hoodie")
	assert_eq(hooded["outfit"]["outer"], "none", "a worn hoodie hides the starting jacket")
	assert_eq(hooded["outfit"]["top_color"], "red", "colours stay")
	assert_eq(hooded["outfit"]["bag"], "pack", "other slots stay")
	assert_eq(hooded["base"], base["base"], "the body stays")
	assert_true(SurvivorLook.check_document(hooded).ok, "a valid look")
	assert_eq(WardrobeService.compose_look(base, {})["outfit"]["outer"], "original", "nothing worn: the start")


# ------------------------------------------------------------ wearing

func test_the_starting_outfit_grants_nothing_and_takes_no_slot() -> void:
	var world: ServerWorld = _world()
	var her: String = _player(world, "jisu", "female")
	var him: String = _player(world, "minho", "male")
	assert_eq(_held(world, her), PackedStringArray(), "no starting clothes in the inventory")
	assert_eq(_held(world, him), PackedStringArray())
	assert_eq(_wardrobe(world).worn_items(her), {})
	assert_eq(_outfit(world, her)["hat"], "trail", "the start shows")
	assert_eq(_outfit(world, him)["outer"], "original")
	assert_eq(_wardrobe(world).to_player_fragment(her), {}, "nothing worn: nothing saved")


func test_wearing_replacing_and_taking_off_by_slot() -> void:
	for sex: String in ["female", "male"]:
		var world: ServerWorld = _world()
		var player: String = _player(world, "p_" + sex, sex)
		var start: Dictionary = world.get_player(player).character.look.duplicate(true)
		var cap: String = _give(world, player, "wear_cap")
		var held: PackedStringArray = _held(world, player)
		var worn: ActionResult = _wardrobe(world).try_wear(player, cap)
		assert_eq(worn.reason, "", sex)
		assert_eq(worn.event["slot"], "hat")
		assert_eq(worn.event["replaced_item_instance_id"], "")
		assert_eq(worn.event["look"]["outfit"]["hat"], "cap")
		assert_eq(_held(world, player), held, "the worn item stays in its slot")
		assert_eq(world.get_player(player).character.look, start, "the starting look never changes")
		# The same kind, another instance: replaces the reference.
		var second_cap: String = _give(world, player, "wear_cap")
		var replaced: ActionResult = _wardrobe(world).try_wear(player, second_cap)
		assert_eq(replaced.event["replaced_item_instance_id"], cap)
		assert_eq(_wardrobe(world).worn_items(player), {"hat": second_cap})
		assert_eq(_wardrobe(world).try_wear(player, second_cap).reason, WardrobeService.REASON_ALREADY_WORN)
		var watch: String = _give(world, player, "wear_watch")
		assert_eq(_wardrobe(world).try_wear(player, watch).reason, "")
		var off: ActionResult = _wardrobe(world).try_take_off(player, "hat")
		assert_eq(off.reason, "")
		assert_eq(off.event["removed"], [{"slot": "hat", "item_instance_id": second_cap}])
		assert_eq(off.event["look"]["outfit"]["hat"], start["outfit"].get("hat", "none") if sex == "male" else "trail", "the start shows again")
		assert_eq(_wardrobe(world).try_take_off(player, "hat").reason, WardrobeService.REASON_NOTHING_WORN)
		assert_eq(_wardrobe(world).try_restore_start(player).reason, "")
		assert_eq(_wardrobe(world).worn_items(player), {})
		assert_eq(_wardrobe(world).try_restore_start(player).reason, WardrobeService.REASON_NOTHING_WORN)
		assert_eq(_wardrobe(world).display_look(player)["outfit"], SurvivorLook.check_document(start).event["look"]["outfit"], "back to the start")


func test_refused_requests_change_nothing() -> void:
	var world: ServerWorld = _world()
	var her: String = _player(world, "jisu", "female")
	var him: String = _player(world, "minho", "male")
	var his_cap: String = _give(world, him, "wear_cap")
	var water: String = _give(world, her, "dev_water_bottle")
	var lying: String = world.inventory.spawn_world_item("wear_beanie", 1, world.cell_id_at(SPAWN_AT), SPAWN_AT)
	var wardrobe: WardrobeService = _wardrobe(world)
	var before: Dictionary = wardrobe.display_look(her)
	assert_eq(wardrobe.try_wear(her, his_cap).reason, InventoryService.REASON_NOT_IN_INVENTORY, "another player's item")
	assert_eq(wardrobe.try_wear(her, lying).reason, InventoryService.REASON_NOT_IN_INVENTORY, "an item lying in the world")
	assert_eq(wardrobe.try_wear(her, water).reason, WardrobeService.REASON_NOT_WEARABLE, "not clothing")
	assert_eq(wardrobe.try_wear(her, "item_999999").reason, InventoryService.REASON_UNKNOWN_ITEM)
	assert_eq(wardrobe.try_wear("player_999999", his_cap).reason, WardrobeService.REASON_UNKNOWN_PLAYER)
	assert_eq(wardrobe.try_take_off(her, "top_color").reason, WardrobeService.REASON_UNKNOWN_SLOT)
	assert_eq(wardrobe.try_take_off(her, "beard").reason, WardrobeService.REASON_UNKNOWN_SLOT)
	assert_eq(wardrobe.display_look(her), before)
	assert_eq(wardrobe.worn_items(her), {})
	assert_eq(wardrobe.worn_items(him), {}, "his cap was not put on either")
	# A character with only the 13 slots has no outfit to dress over.
	var old: PlayerState = world.join("old")
	assert_eq(world.create_character(old.player_id, "Old", {"sex": "male"}).reason, "")
	var old_cap: String = _give(world, old.player_id, "wear_cap")
	assert_eq(wardrobe.try_wear(old.player_id, old_cap).reason, WardrobeService.REASON_NO_DETAILED_LOOK)
	assert_eq(wardrobe.display_look(old.player_id), {})


func test_the_jacket_goes_over_the_tee_only() -> void:
	var world: ServerWorld = _world()
	var wardrobe: WardrobeService = _wardrobe(world)
	# Female start: hoodie, no jacket.
	var her: String = _player(world, "jisu", "female")
	var jacket: String = _give(world, her, "wear_jacket")
	var tee: String = _give(world, her, "wear_tee")
	assert_eq(wardrobe.try_wear(her, jacket).reason, WardrobeService.REASON_JACKET_NEEDS_TEE, "not over the starting hoodie")
	assert_eq(wardrobe.worn_items(her), {})
	assert_eq(wardrobe.try_wear(her, tee).reason, "")
	assert_eq(wardrobe.try_wear(her, jacket).reason, "", "over a worn tee")
	assert_eq(_outfit(world, her)["outer"], "original")
	# Taking the tee off shows the starting hoodie: the jacket comes off too.
	var off: ActionResult = wardrobe.try_take_off(her, "top")
	assert_eq(off.event["removed"], [{"slot": "outer", "item_instance_id": jacket}, {"slot": "top", "item_instance_id": tee}])
	assert_eq(_outfit(world, her)["top"], "hoodie")
	assert_eq(_outfit(world, her)["outer"], "none")
	# Putting a hoodie on over a worn jacket takes the jacket off with it.
	assert_eq(wardrobe.try_wear(her, tee).reason, "")
	assert_eq(wardrobe.try_wear(her, jacket).reason, "")
	var hoodie: String = _give(world, her, "wear_hoodie")
	var hooded: ActionResult = wardrobe.try_wear(her, hoodie)
	assert_eq(hooded.event["also_removed"], [{"slot": "outer", "item_instance_id": jacket}])
	assert_eq(wardrobe.worn_items(her), {"top": hoodie})
	assert_true(SurvivorLook.check_document(hooded.event["look"]).ok)
	# Male start: jacket over tee. A worn hoodie hides the starting jacket;
	# taking it off brings the jacket back.
	var him: String = _player(world, "minho", "male")
	var his_hoodie: String = _give(world, him, "wear_hoodie")
	assert_eq(wardrobe.try_wear(him, his_hoodie).reason, "")
	assert_eq(_outfit(world, him)["outer"], "none")
	assert_true(SurvivorLook.check_document(wardrobe.display_look(him)).ok)
	assert_eq(wardrobe.try_take_off(him, "top").reason, "")
	assert_eq(_outfit(world, him)["outer"], "original", "the starting jacket again")
	assert_eq(_outfit(world, him)["top"], "tee")


func test_a_dead_character_cannot_dress() -> void:
	var world: ServerWorld = _world()
	var him: String = _player(world, "minho", "male")
	var cap: String = _give(world, him, "wear_cap")
	_kill(world, him)
	assert_true(_in_body(world, him, cap), "the body took it")
	assert_eq(_wardrobe(world).try_wear(him, cap).reason, "player_dead")
	assert_eq(_wardrobe(world).try_restore_start(him).reason, "player_dead")


# ------------------------------------------------------------ leaving the inventory

func test_a_worn_item_that_leaves_the_inventory_is_taken_off_and_not_put_back() -> void:
	var world: ServerWorld = _world()
	var wardrobe: WardrobeService = _wardrobe(world)
	var her: String = _player(world, "jisu", "female")
	var him: String = _player(world, "minho", "male")
	# Dropped, then picked up again.
	var cap: String = _give(world, her, "wear_cap")
	assert_eq(wardrobe.try_wear(her, cap).reason, "")
	assert_eq(world.try_drop_item(her, cap).reason, "")
	assert_eq(wardrobe.worn_items(her), {}, "dropping takes it off")
	assert_eq(_outfit(world, her)["hat"], "trail", "the start shows")
	assert_eq(world.try_pickup(her, cap).reason, "")
	assert_eq(wardrobe.worn_items(her), {}, "picking it up does not put it on")
	# Traded away (the exchange transaction trades commit).
	assert_eq(wardrobe.try_wear(her, cap).reason, "")
	var watch: String = _give(world, her, "wear_watch")
	assert_eq(wardrobe.try_wear(her, watch).reason, "")
	var traded: ActionResult = world.inventory.exchange_items(_inventory_of(world, her), [{"item_instance_id": cap, "quantity": 1}], _inventory_of(world, him), [])
	assert_eq(traded.reason, "")
	assert_eq(wardrobe.worn_items(her), {"wrist": watch}, "only the traded item comes off")
	assert_eq(wardrobe.worn_items(him), {}, "the receiver does not wear it")
	assert_eq(wardrobe.try_wear(him, cap).reason, "", "the new owner may")
	# Stored in a container (a detached inventory, ContainerService's move).
	var box: String = world.inventory.create_detached_inventory(4)
	assert_eq(world.inventory.transfer_item(_inventory_of(world, her), watch, box, 1).reason, "")
	assert_eq(wardrobe.worn_items(her), {})
	# Used up / removed by a server rule.
	assert_eq(world.remove_player_item(him, cap, 1).reason, "")
	assert_eq(wardrobe.worn_items(him), {})
	assert_eq(_outfit(world, him)["hat"], "none")


## True when `item_id` is in the body of `player_id`'s first character
## (corpse-loot: worn items go into the body too).
func _in_body(world: ServerWorld, player_id: String, item_id: String) -> bool:
	var containers: ContainerService = world.get_system(ContainerService.SYSTEM_ID) as ContainerService
	var body: ContainerInstance = containers.get_container(containers.container_id_of_source(ContainerService.body_source_key(ContainerInstance.BODY_KIND_PLAYER, player_id, PlayerState.FIRST_CHARACTER_GENERATION)))
	return body != null and world.inventory.get_item(item_id) != null and world.inventory.get_item(item_id).location_id == body.inventory_id


func test_death_puts_worn_items_into_the_body_once_and_the_next_character_wears_nothing() -> void:
	var world: ServerWorld = _world()
	var wardrobe: WardrobeService = _wardrobe(world)
	var her: String = _player(world, "jisu", "female")
	var cap: String = _give(world, her, "wear_cap")
	var scarf: String = _give(world, her, "wear_scarf")
	assert_eq(wardrobe.try_wear(her, cap).reason, "")
	assert_eq(wardrobe.try_wear(her, scarf).reason, "")
	var items_before: int = world.inventory.item_count()
	_kill(world, her)
	assert_eq(_held(world, her), PackedStringArray(), "everything carried left")
	assert_eq(world.inventory.item_count(), items_before, "moved once, nothing created or lost")
	assert_true(_in_body(world, her, cap), "the worn cap is in the body (user: 옷은 시체가 가지고 있게)")
	assert_true(_in_body(world, her, scarf))
	assert_eq(wardrobe.worn_items(her), {})
	_run(world, DELAY_SEC + 1.0)
	var look: Dictionary = {"sex": "female", "outfit": {"hat": "beanie"}}
	assert_eq(world.create_character(her, "Next", {"sex": "female"}, [], look).reason, "")
	assert_eq(world.get_player(her).character_generation, 2)
	assert_eq(wardrobe.worn_items(her), {}, "nothing worn by the next character")
	assert_eq(_held(world, her), PackedStringArray(), "the next character starts empty")
	assert_eq(_outfit(world, her)["hat"], "beanie", "its own start")
	assert_eq(world.inventory.item_count(), items_before)


# ------------------------------------------------------------ saving

func test_worn_items_survive_save_and_restart() -> void:
	_root = "user://test_saves/wardrobe_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_root), config)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var her: String = _player(world, "jisu", "female")
	var him: String = _player(world, "minho", "male")
	var plain: String = _player(world, "plain", "male")
	var cap: String = _give(world, her, "wear_cap")
	var tee: String = _give(world, her, "wear_tee")
	var jacket: String = _give(world, her, "wear_jacket")
	var spare_cap: String = _give(world, her, "wear_cap")
	var pack: String = _give(world, him, "wear_sling_bag")
	for request: Array in [[her, cap], [her, tee], [her, jacket], [him, pack]]:
		assert_eq(_wardrobe(world).try_wear(request[0], request[1]).reason, "")
	var looks: Dictionary = {}
	var held: Dictionary = {}
	for player_id: String in [her, him, plain]:
		looks[player_id] = _wardrobe(world).display_look(player_id)
		held[player_id] = _held(world, player_id)
		world.leave(player_id)
	var items: int = world.inventory.item_count()
	assert_eq(persistence.save(world), OK)
	var files: Dictionary = world.to_documents()["players"]
	assert_false((files[plain]["systems"] as Dictionary).has(WardrobeService.SYSTEM_ID), "nothing worn: the file has no fragment")
	assert_eq(files[her]["systems"][WardrobeService.SYSTEM_ID], {"schema_version": 1, "character_generation": 1, "worn": {"hat": cap, "top": tee, "outer": jacket}})
	assert_eq(int(files[her]["schema_version"]), PlayerState.SCHEMA_VERSION, "same player file version")
	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)
	assert_not_null(restored, "the save loads")
	if restored == null:
		return
	assert_eq(_wardrobe(restored).worn_items(her), {"hat": cap, "top": tee, "outer": jacket})
	assert_eq(_wardrobe(restored).worn_items(him), {"bag": pack})
	assert_eq(_wardrobe(restored).worn_items(plain), {})
	for player_id: String in [her, him, plain]:
		assert_eq(_wardrobe(restored).display_look(player_id), looks[player_id], player_id)
		assert_eq(_held(restored, player_id), held[player_id], "the same items " + player_id)
	assert_eq(restored.inventory.item_count(), items, "no item created or lost")
	assert_true(_held(restored, her).size() == 4 and spare_cap != cap)
	# After a reconnect the references still work.
	restored.join("jisu")
	assert_eq(_wardrobe(restored).try_take_off(her, "top").event["removed"], [{"slot": "outer", "item_instance_id": jacket}, {"slot": "top", "item_instance_id": tee}])


func test_wrong_saved_references_are_dropped_without_making_items() -> void:
	var world: ServerWorld = _world()
	var her: String = _player(world, "jisu", "female")
	var him: String = _player(world, "minho", "male")
	var cap: String = _give(world, her, "wear_cap")
	var his_watch: String = _give(world, him, "wear_watch")
	var water: String = _give(world, her, "dev_water_bottle")
	var lying: String = world.inventory.spawn_world_item("wear_beanie", 1, world.cell_id_at(SPAWN_AT), SPAWN_AT)
	var jacket: String = _give(world, her, "wear_jacket")
	assert_eq(_wardrobe(world).try_wear(her, cap).reason, "")
	var documents: Dictionary = world.to_documents()
	var file: Dictionary = documents["players"][her]
	# Hand-edited / stale references: another player's item, an item lying in
	# the world, an item that does not exist, a non-garment, a cap in the
	# wrong slot and a jacket over the starting hoodie.
	file["systems"][WardrobeService.SYSTEM_ID]["worn"] = {"hat": cap, "wrist": his_watch, "glasses": lying, "mask": "item_999999", "bag": water, "neck": cap, "outer": jacket}
	var items: int = world.inventory.item_count()
	var restored: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_eq(restored.restore_documents(documents["world_state"], documents["players"], documents["cells"]), PackedStringArray(), "the save still loads")
	assert_eq(_wardrobe(restored).worn_items(her), {"hat": cap}, "only the valid reference stays")
	assert_eq(_wardrobe(restored).worn_items(him), {}, "his item is not put on for him either")
	assert_eq(restored.inventory.item_count(), items, "nothing created")
	# A fragment of an earlier character is ignored; a malformed one refuses the file.
	file["systems"][WardrobeService.SYSTEM_ID] = {"schema_version": 1, "character_generation": 7, "worn": {"hat": cap}}
	var stale: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_eq(stale.restore_documents(documents["world_state"], documents["players"], documents["cells"]), PackedStringArray())
	assert_eq(_wardrobe(stale).worn_items(her), {})
	for broken: Dictionary in [{"schema_version": 2, "character_generation": 1, "worn": {}}, {"schema_version": 1, "character_generation": 1, "worn": {"top_color": cap}}, {"schema_version": 1, "character_generation": 1, "worn": []}, {"schema_version": 1, "character_generation": 0, "worn": {}}]:
		file["systems"][WardrobeService.SYSTEM_ID] = broken
		var refused: ServerWorld = ServerComposition.create_world(WORLD, _config())
		assert_false(refused.restore_documents(documents["world_state"], documents["players"], documents["cells"]).is_empty(), str(broken))
