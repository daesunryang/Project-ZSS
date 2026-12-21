extends TestCase
## corpse-loot (docs/09 §15.3.6): who leaves a body, what goes into it and
## when it goes (BodyContainers). User: "옷은 시체가 가지고 있게", "npc든
## 좀비든 죽으면 시체조사 가능 / 아이템 파밍가능", "전부 시체 안".
##   - a dead player's belongings, worn items included, are all in its body
##     and nothing lies on the ground; the body shows what it wears;
##   - the body outlives the next character and goes after its time with
##     what is left inside;
##   - a body that gets up gives its items to the zombie, which keeps them
##     through its cell leaving memory and a save of the world document;
##   - every zombie corpse is a body: an ordinary zombie's is rolled on the
##     zombie_body loot table at the first search ("무작위로 조금"), a person
##     who turned keeps what it carried and is never rolled for; the body
##     goes with the corpse.
## NPC bodies are in tests/unit/npc_health_test.gd. Server rules only (no
## network); over ENet: tests/integration/permanent_death_net_test.gd and
## tests/integration/body_net_test.gd.

const WORLD: String = "body_owner_test_world"
const TICK: float = 0.1
const NEVER: float = 1.0e9
const LETHAL_DAMAGE: float = 100000.0
const BODY_SEC: float = 3.0
const FOOD: String = "dev_food_ration"
const CAP: String = "wear_cap"
const SPAWN_AT: Vector3 = Vector3(1.0, 0.0, 2.0)
const MALE_OUTFIT: Dictionary = {"outer": "original", "top": "tee", "hat": "none", "bag": "pack"}

var _corpse_sec: float = NEVER
var _save_root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_corpse_sec = NEVER
	_save_root = ""


func after_each() -> void:
	if not _save_root.is_empty():
		SaveService.remove_tree(_save_root)
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _config() -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	var survival: SurvivalSettings = config.survival.duplicate()
	survival.respawn_delay_sec = NEVER
	survival.infection_chance_bite = 1.0
	survival.health_recovery_per_world_sec = 0.0
	config.survival = survival
	var gameplay: GameplaySettings = config.gameplay.duplicate()
	gameplay.player_spawn_position = SPAWN_AT
	config.gameplay = gameplay
	config.dev_seed = DevWorldSeed.new()
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	# At once and on its feet: tests/unit/zombie_rise_test.gd has the rise.
	config.zombie.player_rise_delay_sec = 0.0
	config.zombie.rise_duration_sec = 0.0
	config.zombie.corpse_remove_delay_sec = _corpse_sec
	var containers: ContainerSettings = ContainerSettings.new()
	containers.search_duration_sec = 0.0
	containers.player_body_remove_delay_sec = BODY_SEC
	config.containers = containers
	config.require_character_creation = true
	return config


func _world() -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_not_null(world)
	return world


func _containers(world: ServerWorld) -> ContainerService:
	return world.get_system(ContainerService.SYSTEM_ID) as ContainerService


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


## Joins and creates a male character with a detailed look.
func _player(world: ServerWorld, key: String) -> String:
	var state: PlayerState = world.join(key)
	var look: Dictionary = {"sex": "male", "base": {"height": 30}, "outfit": MALE_OUTFIT.duplicate()}
	var created: ActionResult = world.create_character(state.player_id, key.capitalize(), {"sex": "male"}, [], look)
	assert_eq(created.reason, "", "create %s" % key)
	return state.player_id


func _give(world: ServerWorld, player_id: String, definition_id: String) -> String:
	var at: Vector3 = world.get_player(player_id).position
	var item_id: String = world.inventory.spawn_world_item(definition_id, 1, world.cell_id_at(at), at)
	assert_eq(world.try_pickup(player_id, item_id).reason, "", "pick up " + definition_id)
	return item_id


func _kill(world: ServerWorld, player_id: String) -> void:
	assert_true(_survival(world).apply_damage(player_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE)).ok, "kill")


func _body_of(world: ServerWorld, player_id: String, generation: int = PlayerState.FIRST_CHARACTER_GENERATION) -> ContainerInstance:
	var key: String = ContainerService.body_source_key(ContainerInstance.BODY_KIND_PLAYER, player_id, generation)
	return _containers(world).get_container(_containers(world).container_id_of_source(key))


func _ids_in(world: ServerWorld, inventory_id: String) -> PackedStringArray:
	var ids: PackedStringArray = []
	for item: ItemInstance in world.inventory.items_in_inventory(inventory_id):
		ids.append(item.item_instance_id)
	ids.sort()
	return ids


func _run(world: ServerWorld, seconds: float) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		world.step_systems(TICK)


## A dressed player with a cap on and food, killed (uninfected, so no zombie).
## Returns [player_id, cap_id, food_id].
func _dead_dressed_player(world: ServerWorld) -> Array:
	var player_id: String = _player(world, "ann")
	var cap: String = _give(world, player_id, CAP)
	var food: String = _give(world, player_id, FOOD)
	assert_true((world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService).try_wear(player_id, cap).ok, "the cap is worn")
	_kill(world, player_id)
	return [player_id, cap, food]


# ------------------------------------------------------------ players

func test_a_dead_player_leaves_everything_in_its_body_and_nothing_on_the_ground() -> void:
	var world: ServerWorld = _world()
	var dead: Array = _dead_dressed_player(world)
	var player_id: String = dead[0]
	var body: ContainerInstance = _body_of(world, player_id)
	assert_not_null(body, "the dead player has a body")
	if body == null:
		return
	var expected: PackedStringArray = PackedStringArray([dead[1], dead[2]])
	expected.sort()
	assert_eq(_ids_in(world, body.inventory_id), expected, "the cap and the food, the same items")
	assert_eq(world.inventory.items_in_inventory(world.get_player(player_id).inventory_id).size(), 0, "nothing is carried any more")
	assert_eq(world.inventory.world_item_ids().size(), 0, "nothing lies on the ground (user: 전부 시체 안)")
	assert_eq(body.slot_count, world.inventory.capacity_of(world.get_player(player_id).inventory_id), "as many slots as the inventory had")
	assert_true(body.position.distance_to(world.get_player(player_id).position) < 0.001, "where it died")
	var shown: Dictionary = _containers(world).public_body(body)
	var cap_option: String = WearableCatalog.load_directory().for_item(CAP).option
	assert_eq(shown[ContainerInstance.BODY_KIND], ContainerInstance.BODY_KIND_PLAYER)
	assert_eq(shown[ContainerInstance.BODY_OWNER_ID], player_id)
	assert_eq(shown[ContainerInstance.BODY_LOOK]["outfit"]["hat"], cap_option, "the body wears the cap (user: 옷은 시체가 가지고 있게)")
	assert_eq(body.remove_at, world.clock.action_time_sec + BODY_SEC)


func test_the_body_outlives_the_next_character_then_goes_with_what_is_left() -> void:
	var world: ServerWorld = _world()
	var dead: Array = _dead_dressed_player(world)
	var player_id: String = dead[0]
	assert_not_null(_body_of(world, player_id), "the dead player has a body")
	if _body_of(world, player_id) == null:
		return
	var body_id: String = _body_of(world, player_id).container_id
	assert_true(world.start_new_character(player_id).ok)
	assert_true(_survival(world).is_alive(player_id))
	assert_true(_containers(world).has_container(body_id), "the body is still there for the next character")
	_run(world, BODY_SEC - 1.0)
	assert_true(_containers(world).has_container(body_id), "not before its time")
	_run(world, 1.5)
	assert_false(_containers(world).has_container(body_id), "gone after its time")
	assert_true(world.registry.is_tombstoned(dead[1]) and world.registry.is_tombstoned(dead[2]), "what was left inside left the game")
	assert_true(_captured_has("body removed"), "the removal is logged")


func test_a_body_that_gets_up_gives_its_items_to_the_zombie() -> void:
	var world: ServerWorld = _world()
	var player_id: String = _player(world, "bob")
	var food: String = _give(world, player_id, FOOD)
	assert_true(_survival(world).apply_infection_exposure(player_id, InfectionState.Exposure.BITE, "zombie_000001").ok, "infected")
	_kill(world, player_id)
	assert_true(_survival(world).is_body_risen(player_id), "the body got up")
	assert_null(_body_of(world, player_id), "and the body container went")
	var zombies: ZombieService = _zombies(world)
	assert_eq(zombies.zombie_count(), 1)
	var zombie_id: String = zombies.zombie_ids()[0]
	var carried: String = zombies.carried_inventory_id(zombie_id)
	assert_false(carried.is_empty(), "the zombie carries an inventory")
	assert_eq(_ids_in(world, carried), PackedStringArray([food]), "with the player's food, the same item")
	assert_eq(world.inventory.world_item_ids().size(), 0, "nothing on the ground")
	assert_false(zombies.give_carried_inventory(zombie_id, carried), "a zombie carries one inventory")


func test_a_zombie_keeps_what_it_carries_through_its_cell_and_the_world_document() -> void:
	var world: ServerWorld = _world()
	var player_id: String = _player(world, "cid")
	var food: String = _give(world, player_id, FOOD)
	assert_true(_survival(world).apply_infection_exposure(player_id, InfectionState.Exposure.BITE, "zombie_000001").ok)
	_kill(world, player_id)
	var zombies: ZombieService = _zombies(world)
	var zombie_id: String = zombies.zombie_ids()[0]
	var carried: String = zombies.carried_inventory_id(zombie_id)
	var cell_id: String = world.cell_index.cell_of(zombie_id)
	var document: Dictionary = zombies.to_cell_document(cell_id)
	assert_eq(document["schema_version"], ZombieService.CELL_SCHEMA_VERSION)
	zombies.release_cell(world, cell_id)
	assert_null(world.inventory.get_item(food), "the items left memory with the zombie")
	assert_false(world.registry.is_tombstoned(food), "but still exist")
	assert_eq(zombies.restore_cell_document(world, cell_id, document).size(), 0)
	assert_eq(zombies.carried_inventory_id(zombie_id), carried)
	assert_eq(_ids_in(world, carried), PackedStringArray([food]), "back with the cell")
	# The world document (a world without a saved cell store keeps them there).
	var saved: Dictionary = zombies.to_world_document()
	assert_eq(saved["schema_version"], ZombieService.SCHEMA_VERSION)
	var entry: Dictionary = (saved["zombies"] as Array)[0]
	assert_eq(entry["inventory_id"], carried)
	assert_eq((entry[ZombieService.KEY_CARRIED][InventoryService.SNAPSHOT_ITEMS] as Array).size(), 1)
	var fresh: ServerWorld = _world()
	assert_eq(_zombies(fresh).restore_world_document(saved).size(), 0)
	assert_eq(_ids_in(fresh, _zombies(fresh).carried_inventory_id(zombie_id)), PackedStringArray([food]), "the same item after a restart")
	# A zombie that names an inventory but has no items saved is a damaged save.
	var broken: Dictionary = saved.duplicate(true)
	((broken["zombies"] as Array)[0] as Dictionary).erase(ZombieService.KEY_CARRIED)
	assert_true(_zombies(_world()).restore_world_document(broken).size() > 0)
	# A schema 1 document (nobody carries anything) still loads.
	var old: Dictionary = saved.duplicate(true)
	old["schema_version"] = 1
	old["zombies"] = []
	assert_eq(_zombies(_world()).restore_world_document(old).size(), 0)


# ------------------------------------------------------------ zombies

func _zombie_body(world: ServerWorld, zombie_id: String) -> ContainerInstance:
	var key: String = ContainerService.body_source_key(ContainerInstance.BODY_KIND_ZOMBIE, zombie_id)
	return _containers(world).get_container(_containers(world).container_id_of_source(key))


func _spawn_zombie(world: ServerWorld, at: Vector3) -> String:
	var spawned: ActionResult = _zombies(world).spawn_zombie(world, at)
	assert_true(spawned.ok, spawned.reason)
	return str(spawned.event.get("zombie_id", ""))


func _kill_zombie(world: ServerWorld, zombie_id: String, killer_id: String) -> void:
	assert_true(_zombies(world).apply_damage_to_zombie(zombie_id, LETHAL_DAMAGE, killer_id).ok, "kill " + zombie_id)


func test_an_ordinary_zombie_corpse_is_a_body_with_a_little_random_loot() -> void:
	var world: ServerWorld = _world()
	var player_id: String = _player(world, "dan")
	var table: LootTable = CompositionConfig.from_defaults().loot_tables.get_table(ContainerSettings.new().zombie_body_loot_table_id)
	assert_not_null(table, "the zombie_body loot table exists")
	if table == null:
		return
	var found: int = 0
	for index: int in range(12):
		var zombie_id: String = _spawn_zombie(world, SPAWN_AT + Vector3(2.0 + 0.5 * index, 0.0, 3.0))
		_kill_zombie(world, zombie_id, player_id)
		var body: ContainerInstance = _zombie_body(world, zombie_id)
		assert_not_null(body, "every zombie corpse is a body (user: npc든 좀비든 죽으면 시체조사 가능)")
		if body == null:
			continue
		assert_eq(body.loot_table_id, table.table_id, "an ordinary zombie gets the zombie loot table")
		assert_false(body.searched, "rolled at the first search")
		assert_eq(_containers(world).public_body(body)[ContainerInstance.BODY_KIND], ContainerInstance.BODY_KIND_ZOMBIE)
		assert_true(_containers(world).search_now(world, body.container_id))
		var items: Array[ItemInstance] = world.inventory.items_in_inventory(body.inventory_id)
		assert_true(items.size() <= table.rolls_max, "a little (user: 무작위로 조금)")
		for item: ItemInstance in items:
			assert_true(table.item_definition_ids.has(item.definition_id), item.definition_id + " is in the table")
		found += items.size()
	assert_true(found > 0 and found < 12, "some corpses had something, some nothing (%d)" % found)


func test_a_person_who_turned_keeps_its_items_in_its_corpse_and_gets_no_loot() -> void:
	var world: ServerWorld = _world()
	var player_id: String = _player(world, "eve")
	var killer_id: String = _player(world, "fay")
	var food: String = _give(world, player_id, FOOD)
	assert_true(_survival(world).apply_infection_exposure(player_id, InfectionState.Exposure.BITE, "zombie_000001").ok)
	_kill(world, player_id)
	var zombie_id: String = _zombies(world).zombie_ids()[0]
	_kill_zombie(world, zombie_id, killer_id)
	var body: ContainerInstance = _zombie_body(world, zombie_id)
	assert_not_null(body)
	if body == null:
		return
	assert_eq(body.loot_table_id, "", "a person is never rolled for")
	assert_eq(_ids_in(world, body.inventory_id), PackedStringArray([food]), "what it carried is in the corpse")
	assert_eq(_zombies(world).carried_inventory_id(zombie_id), "", "the zombie carries nothing any more")
	assert_true(_containers(world).search_now(world, body.container_id))
	assert_eq(_ids_in(world, body.inventory_id), PackedStringArray([food]), "the search adds nothing")


func test_the_body_goes_with_the_corpse_and_takes_what_is_left() -> void:
	_corpse_sec = 1.0
	var world: ServerWorld = _world()
	var player_id: String = _player(world, "gus")
	var killer_id: String = _player(world, "hal")
	var food: String = _give(world, player_id, FOOD)
	assert_true(_survival(world).apply_infection_exposure(player_id, InfectionState.Exposure.BITE, "zombie_000001").ok)
	_kill(world, player_id)
	var zombie_id: String = _zombies(world).zombie_ids()[0]
	_kill_zombie(world, zombie_id, killer_id)
	var body: ContainerInstance = _zombie_body(world, zombie_id)
	assert_not_null(body, "the corpse is a body")
	if body == null:
		return
	var body_id: String = body.container_id
	_run(world, 0.5)
	assert_true(_containers(world).has_container(body_id), "not before the corpse goes")
	_run(world, 1.0)
	assert_false(_zombies(world).has_zombie(zombie_id), "the corpse went")
	assert_false(_containers(world).has_container(body_id), "and its body with it")
	assert_true(world.registry.is_tombstoned(food), "what was left inside left the game")


## Real files: a turned player's zombie with what it carries, a player body
## and an ordinary zombie's searched body are saved, the server is rebuilt
## from disk only, and everything is where it was, once.
func test_bodies_and_what_zombies_carry_survive_a_save_and_restart() -> void:
	_save_root = "user://test_saves/body_owner_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_save_root), config)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var turned_id: String = _player(world, "ivy")
	var food: String = _give(world, turned_id, FOOD)
	assert_true(_survival(world).apply_infection_exposure(turned_id, InfectionState.Exposure.BITE, "zombie_000001").ok)
	_kill(world, turned_id)
	var turned_zombie: String = _zombies(world).zombie_ids()[0]
	var carried: String = _zombies(world).carried_inventory_id(turned_zombie)
	var dead: Array = _dead_dressed_player(world)
	var body: ContainerInstance = _body_of(world, str(dead[0]))
	var killer_id: String = _player(world, "jon")
	var ordinary: String = _spawn_zombie(world, SPAWN_AT + Vector3(3.0, 0.0, 3.0))
	_kill_zombie(world, ordinary, killer_id)
	var zombie_body: ContainerInstance = _zombie_body(world, ordinary)
	if body == null or zombie_body == null or carried.is_empty():
		fail("test setup: a body or the carried inventory is missing")
		return
	assert_true(_containers(world).search_now(world, zombie_body.container_id))
	var body_items: PackedStringArray = _ids_in(world, body.inventory_id)
	var zombie_items: PackedStringArray = _ids_in(world, zombie_body.inventory_id)
	var public_body: Dictionary = _containers(world).public_body(body)
	var item_count: int = world.inventory.item_count()
	assert_eq(persistence.save(world), OK)

	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_save_root), config).load_or_create(WORLD)
	assert_not_null(restored, "world restored from save")
	if restored == null:
		return
	(restored.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).load_all_saved_cells(restored)
	assert_true(_zombies(restored).has_zombie(turned_zombie), "the turned player's zombie is back")
	assert_eq(_zombies(restored).carried_inventory_id(turned_zombie), carried)
	assert_eq(_ids_in(restored, carried), PackedStringArray([food]), "carrying the same item")
	var restored_body: ContainerInstance = _body_of(restored, str(dead[0]))
	var restored_zombie_body: ContainerInstance = _zombie_body(restored, ordinary)
	if restored_body == null or restored_zombie_body == null:
		fail("a body was not restored")
		return
	assert_eq(_ids_in(restored, restored_body.inventory_id), body_items, "the player body holds the same items")
	assert_eq(_containers(restored).public_body(restored_body), public_body, "and shows the same look")
	assert_true(ClientContainerState.is_valid_body(_containers(restored).public_body(restored_body)), "which a client still accepts (integer wear steps, not the floats JSON gives back)")
	assert_eq(SurvivorGrooming.from_saved({"hair": 1.5, "beard": 0.0, "soil": 0.0, "marks": SurvivorGrooming.no_marks()}), {}, "a step that is no whole number is refused")
	assert_eq(SurvivorGrooming.from_saved({"hair": 2.0, "beard": 0.0, "soil": 1.0, "marks": SurvivorGrooming.no_marks()}), SurvivorGrooming.document(2, 0, 1, SurvivorGrooming.no_marks()))
	assert_eq(restored_body.remove_at, body.remove_at, "and goes at the same time")
	assert_true(restored_zombie_body.searched, "the zombie body stays searched (no second roll)")
	assert_eq(_ids_in(restored, restored_zombie_body.inventory_id), zombie_items)
	assert_eq(restored.inventory.item_count(), item_count, "no item was copied or lost")
	assert_eq(restored.inventory.world_item_ids().size(), 0, "nothing on the ground")


# ------------------------------------------------------------ CL-07

## A capped player bitten and killed: its zombie. Returns [zombie_id, cap_id].
func _capped_turned_player(world: ServerWorld, key: String) -> Array:
	var player_id: String = _player(world, key)
	var cap: String = _give(world, player_id, CAP)
	assert_true((world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService).try_wear(player_id, cap).ok, "the cap is worn")
	assert_true(_survival(world).apply_infection_exposure(player_id, InfectionState.Exposure.BITE, "zombie_000001").ok, "infected")
	_kill(world, player_id)
	var ids: PackedStringArray = _zombies(world).zombie_ids()
	return [ids[ids.size() - 1], cap]


func _hat_of(public: Dictionary) -> String:
	return str(((public.get(ContainerInstance.BODY_LOOK, {}) as Dictionary).get(SurvivorLook.KEY_OUTFIT, {}) as Dictionary).get("hat", ""))


## Takes `item_id` out of `body` as `player_id` (searching first).
func _take_out(world: ServerWorld, player_id: String, body: ContainerInstance, item_id: String) -> void:
	_containers(world).search_now(world, body.container_id)
	assert_true(_containers(world).try_open(world, player_id, body.container_id).ok, "open the corpse")
	var taken: ActionResult = _containers(world).try_take(world, player_id, body.container_id, item_id, InventoryService.WHOLE_STACK)
	assert_true(taken.ok, "take: " + taken.reason)


## docs/15 CL-07 (user: "2. ㅇㅇ"): a turned player's zombie corpse is drawn
## with what it still wears, and a worn piece taken out leaves that look. The
## zombie's own look (what everyone saw while it walked) never changes.
func test_a_turned_players_zombie_corpse_loses_a_worn_piece_taken_out() -> void:
	var world: ServerWorld = _world()
	var turned: Array = _capped_turned_player(world, "kim")
	var zombie_id: String = str(turned[0])
	var cap: String = str(turned[1])
	var zombies: ZombieService = _zombies(world)
	var zombie: ZombieState = zombies.get_zombie(zombie_id)
	var living_look: Dictionary = zombie.look.duplicate(true)
	assert_ne(str(zombie.look[ZombieLook.KEY_DETAIL][SurvivorLook.KEY_OUTFIT]["hat"]), "none", "the zombie wears the cap")
	assert_eq(zombie.worn_look.get(ContainerInstance.BODY_WORN, {}).get("hat", [""])[0], cap, "it keeps which carried item is the worn cap")
	# Kept with the zombie through the world document.
	var entry: Dictionary = (zombies.to_world_document()["zombies"] as Array)[0]
	assert_eq(entry.get("worn_look", {}), zombie.worn_look, "saved with the zombie")
	var fresh: ServerWorld = _world()
	assert_eq(_zombies(fresh).restore_world_document(zombies.to_world_document()).size(), 0)
	assert_eq(_zombies(fresh).get_zombie(zombie_id).worn_look, zombie.worn_look, "and read back")
	var broken: Dictionary = zombies.to_world_document()
	((broken["zombies"] as Array)[0] as Dictionary)["worn_look"] = {"look": {}}
	assert_true(_zombies(_world()).restore_world_document(broken).size() > 0, "a damaged worn look is a damaged save")

	var killer_id: String = _player(world, "lee")
	_kill_zombie(world, zombie_id, killer_id)
	var body: ContainerInstance = _zombie_body(world, zombie_id)
	if body == null:
		fail("no zombie body")
		return
	var public: Dictionary = _containers(world).public_body(body)
	assert_ne(_hat_of(public), "none", "the corpse wears the cap")
	assert_ne(_hat_of(public), "", "and has a look")
	assert_true(ClientContainerState.is_valid_body(public), "a client accepts the zombie body with its look")
	_take_out(world, killer_id, body, cap)
	public = _containers(world).public_body(body)
	assert_eq(_hat_of(public), "none", "the cap taken out leaves the corpse's look")
	assert_true(ClientContainerState.is_valid_body(public))
	assert_eq(zombies.get_zombie(zombie_id).look, living_look, "the zombie's own look did not change")

	# An ordinary zombie's corpse has no look.
	var ordinary: String = _spawn_zombie(world, SPAWN_AT + Vector3(3.0, 0.0, 3.0))
	_kill_zombie(world, ordinary, killer_id)
	assert_false(_containers(world).public_body(_zombie_body(world, ordinary)).has(ContainerInstance.BODY_LOOK), "an ordinary zombie corpse shows no look")


## The same after a real save and restart: the corpse still wears the cap,
## and taking it out after the restart still takes it off the look.
func test_a_zombie_corpse_keeps_its_worn_look_through_a_save_and_restart() -> void:
	_save_root = "user://test_saves/body_owner_cl07_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_save_root), config)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var turned: Array = _capped_turned_player(world, "mia")
	var zombie_id: String = str(turned[0])
	var cap: String = str(turned[1])
	var killer_id: String = _player(world, "ned")
	_kill_zombie(world, zombie_id, killer_id)
	var body: ContainerInstance = _zombie_body(world, zombie_id)
	if body == null:
		fail("no zombie body")
		return
	var public: Dictionary = _containers(world).public_body(body)
	assert_ne(_hat_of(public), "none")
	assert_eq(persistence.save(world), OK)

	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_save_root), config).load_or_create(WORLD)
	assert_not_null(restored, "world restored from save")
	if restored == null:
		return
	(restored.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).load_all_saved_cells(restored)
	var restored_body: ContainerInstance = _zombie_body(restored, zombie_id)
	if restored_body == null:
		fail("the zombie body was not restored")
		return
	assert_eq(_containers(restored).public_body(restored_body), public, "the corpse shows the same look after a restart")
	assert_true(ClientContainerState.is_valid_body(_containers(restored).public_body(restored_body)))
	assert_eq(restored.join("ned").player_id, killer_id, "the killer comes back")
	_take_out(restored, killer_id, restored_body, cap)
	assert_eq(_hat_of(_containers(restored).public_body(restored_body)), "none", "taken out after the restart, the cap leaves the look")

func _captured_has(text: String) -> bool:
	for line: String in GameLogger.captured_lines():
		if line.contains(text):
			return true
	return false
