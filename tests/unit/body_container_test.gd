extends TestCase
## corpse-loot ticket A (docs/09 §15.3.6): a body is a container of the
## definition "body" (ContainerService.create_body). It is searched and taken
## from like any container, nobody can put into it, its public row carries
## what a client needs to draw it, and remove_body takes it out of the world
## with what is left inside (destroyed, ids retired). Server rules only; the
## callers (deaths, rising, corpse removal) are in body_owner_test.gd.

const WORLD: String = "body_container_test_world"
const TICK: float = 0.05
const NEVER: float = 1.0e9
const FOOD: String = "dev_food_ration"
const WATER: String = "dev_water_bottle"
const NEAR: Vector3 = Vector3(1.0, 0.0, 0.0)
const OWNER: String = "player_000077"


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _world(search_sec: float = 0.0) -> ServerWorld:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	config.gameplay = GameplaySettings.new()
	config.clock = WorldClockSettings.new()
	config.clock.time_scale = 1.0
	config.dev_seed = DevWorldSeed.new()
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	var settings: ContainerSettings = ContainerSettings.new()
	settings.search_duration_sec = search_sec
	config.containers = settings
	var survival: SurvivalSettings = config.survival.duplicate()
	survival.respawn_delay_sec = NEVER
	config.survival = survival
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	assert_not_null(world)
	# A player in the world keeps the cells at the origin loaded.
	world.join("anchor")
	return world


func _service(world: ServerWorld) -> ContainerService:
	return world.get_system(ContainerService.SYSTEM_ID) as ContainerService


func _body(kind: String = ContainerInstance.BODY_KIND_ZOMBIE) -> Dictionary:
	return {ContainerInstance.BODY_KIND: kind, ContainerInstance.BODY_OWNER_ID: OWNER, ContainerInstance.BODY_YAW: 0.5}


## A body near the origin holding one food and one water. Returns its id.
func _make_body(world: ServerWorld, body: Dictionary = {}, remove_at: float = ContainerInstance.NO_REMOVE_TIME) -> String:
	var made: ActionResult = _service(world).create_body(world, NEAR, 4, body if not body.is_empty() else _body(), "body/test/1", "", remove_at)
	assert_true(made.ok, "body created: " + made.reason)
	var container_id: String = str(made.event.get(ContainerService.KEY_CONTAINER_ID, ""))
	var inventory_id: String = _service(world).get_container(container_id).inventory_id
	assert_false(world.inventory.spawn_detached_item(inventory_id, FOOD, 1).is_empty())
	assert_false(world.inventory.spawn_detached_item(inventory_id, WATER, 1).is_empty())
	return container_id


func _item_ids(world: ServerWorld, container_id: String) -> PackedStringArray:
	var ids: PackedStringArray = []
	for entry: Dictionary in _service(world).contents_of(container_id):
		ids.append(str(entry[ContainerService.ENTRY_ITEM_ID]))
	return ids


func _run(world: ServerWorld, seconds: float) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		world.step_systems(TICK)


# ------------------------------------------------------------ tests

func test_a_body_is_a_container_with_its_owner_in_the_public_row() -> void:
	var world: ServerWorld = _world()
	var service: ContainerService = _service(world)
	var container_id: String = _make_body(world)
	var container: ContainerInstance = service.get_container(container_id)
	assert_eq(container.definition_id, ContainerService.BODY_DEFINITION_ID)
	assert_eq(container.slot_count, 4, "the slot count of its owner, not of the definition")
	assert_true(container.is_body())
	var row: Dictionary = service.public_row(container)
	assert_eq(row[ContainerService.KEY_BODY], {"kind": "zombie", "owner_id": OWNER, "yaw": 0.5}, "kind, owner and facing are public")
	assert_eq(service.container_id_of_source("body/test/1"), container_id)
	assert_false(service.create_body(world, NEAR, 4, _body(), "body/test/1").ok, "one body per owner key")
	assert_eq(service.create_body(world, NEAR, 4, {"kind": "ghost", "owner_id": OWNER, "yaw": 0.0}, "body/test/2").reason, ContainerService.REASON_NOT_A_BODY)
	assert_eq(service.create_body(world, NEAR, 4, {}, "body/test/3").reason, ContainerService.REASON_NOT_A_BODY)
	# An ordinary container's row says it is no body.
	var crate: ActionResult = service.create_container(world, "dev_crate", NEAR + Vector3(0.5, 0.0, 0.0))
	assert_eq(crate.event[ContainerService.KEY_BODY], {})


func test_a_body_is_searched_and_taken_from_but_nothing_is_put_into_it() -> void:
	var world: ServerWorld = _world()
	var service: ContainerService = _service(world)
	var container_id: String = _make_body(world)
	var player: String = world.join("taker").player_id
	var carried: String = world.inventory.spawn_world_item(FOOD, 1, world.cell_id_at(Vector3.ZERO), Vector3.ZERO)
	assert_true(world.try_pickup(player, carried).ok)
	assert_true(service.try_open(world, player, container_id).ok)
	assert_eq(service.session_phase(player), ContainerService.PHASE_OPEN)
	var before: PackedStringArray = _item_ids(world, container_id)
	var refused: ActionResult = service.try_put(world, player, container_id, carried, InventoryService.WHOLE_STACK)
	assert_eq(refused.reason, ContainerService.REASON_BODY_NO_PUT, "nobody puts into a body")
	assert_eq(_item_ids(world, container_id), before, "a refused put changes nothing")
	assert_true(world.inventory.get_item(carried).location_id == world.get_player(player).inventory_id, "the item stays carried")
	var taken: ActionResult = service.try_take(world, player, container_id, before[0], InventoryService.WHOLE_STACK)
	assert_true(taken.ok, taken.reason)
	assert_eq(_item_ids(world, container_id).size(), 1)


## User 2026-12-20 (docs/15 CL-08 "ㅇㅇ"): a person's body, which rolls
## nothing, is still searched on its first open like any container, with
## the same interruption; after that it opens at once.
func test_a_persons_body_is_searched_on_the_first_open_like_a_container() -> void:
	const SEARCH_SEC: float = 1.0
	var world: ServerWorld = _world(SEARCH_SEC)
	var service: ContainerService = _service(world)
	for kind: String in [ContainerInstance.BODY_KIND_PLAYER, ContainerInstance.BODY_KIND_NPC]:
		var made: ActionResult = service.create_body(world, NEAR, 4, _body(kind), "body/search/" + kind)
		assert_true(made.ok, made.reason)
		var container: ContainerInstance = service.get_container(str(made.event.get(ContainerService.KEY_CONTAINER_ID, "")))
		if container == null:
			return
		assert_false(container.searched, kind + ": not searched yet, though it rolls nothing")
		assert_false(world.inventory.spawn_detached_item(container.inventory_id, FOOD, 1).is_empty())
		var player: String = world.join("searcher_" + kind).player_id
		assert_true(service.try_open(world, player, container.container_id).ok)
		assert_eq(service.session_phase(player), ContainerService.PHASE_SEARCHING, kind + ": the first open is a search")
		assert_eq(service.contents_of(container.container_id).size(), 1, "the server knows what is inside")
		# Hurt while searching: the search stops, as for any container.
		assert_true((world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService).apply_damage(player, DamageInput.create("zombie_000001", BodyPart.Part.LEFT_ARM, Wound.Type.BRUISE, 1.0)).ok)
		_run(world, TICK)
		assert_eq(service.session_phase(player), ContainerService.PHASE_NONE, kind + ": a hit stops the search")
		assert_false(container.searched)
		assert_true(service.try_open(world, player, container.container_id).ok)
		_run(world, SEARCH_SEC * 0.5)
		assert_eq(service.session_phase(player), ContainerService.PHASE_SEARCHING, "half way: still searching")
		_run(world, SEARCH_SEC)
		assert_eq(service.session_phase(player), ContainerService.PHASE_OPEN, kind + ": open after the search")
		assert_true(container.searched)
		assert_eq(service.contents_of(container.container_id).size(), 1, "the search adds nothing to a person's body")
		assert_true(service.try_close(world, player, container.container_id).ok)
		assert_true(service.try_open(world, player, container.container_id).ok)
		assert_eq(service.session_phase(player), ContainerService.PHASE_OPEN, kind + ": only the first open is a search")
		assert_true(service.try_close(world, player, container.container_id).ok)


func test_removing_a_body_destroys_what_is_left_and_closes_it() -> void:
	var world: ServerWorld = _world()
	var service: ContainerService = _service(world)
	var container_id: String = _make_body(world)
	var inventory_id: String = service.get_container(container_id).inventory_id
	var left: PackedStringArray = _item_ids(world, container_id)
	var player: String = world.join("viewer").player_id
	assert_true(service.try_open(world, player, container_id).ok)
	service.drain_events()
	var removed: ActionResult = service.remove_body(world, container_id, "test")
	assert_true(removed.ok, removed.reason)
	assert_eq(removed.event["destroyed_item_instance_ids"], Array(left), "the items left inside are reported")
	assert_false(service.has_container(container_id))
	assert_false(world.inventory.has_inventory(inventory_id))
	for item_id: String in left:
		assert_null(world.inventory.get_item(item_id), "destroyed: " + item_id)
		assert_true(world.registry.is_tombstoned(item_id), "the id is retired: " + item_id)
	assert_true(world.registry.is_tombstoned(container_id))
	assert_eq(service.session_phase(player), ContainerService.PHASE_NONE, "whoever had it open has nothing open")
	var types: Array = []
	for event: Dictionary in service.drain_events():
		types.append(event["event_type"])
	assert_true(types.has(ContainerService.EVENT_REMOVED))
	assert_eq(service.remove_body(world, container_id, "again").reason, ContainerService.REASON_UNKNOWN_CONTAINER)
	var crate: String = str(service.create_container(world, "dev_crate", NEAR).event[ContainerService.KEY_CONTAINER_ID])
	assert_eq(service.remove_body(world, crate, "no body").reason, ContainerService.REASON_UNKNOWN_CONTAINER, "only bodies are removed with their content")


func test_a_body_with_a_removal_time_goes_by_itself() -> void:
	var world: ServerWorld = _world()
	var service: ContainerService = _service(world)
	var container_id: String = _make_body(world, {}, world.clock.action_time_sec + 1.0)
	var left: PackedStringArray = _item_ids(world, container_id)
	_run(world, 0.5)
	assert_true(service.has_container(container_id), "not before its time")
	_run(world, 1.0)
	assert_false(service.has_container(container_id), "gone once its time came")
	assert_true(world.registry.is_tombstoned(left[0]))


func test_a_player_body_shows_its_worn_items_until_they_are_taken() -> void:
	var world: ServerWorld = _world()
	var service: ContainerService = _service(world)
	var base: Dictionary = SurvivorLook.check_document({"sex": "male", "outfit": {"hat": "none"}}).event["look"]
	var hats: PackedStringArray = SurvivorLook.options_of("hat")
	var hat: String = hats[hats.size() - 1]
	assert_ne(hat, "none")
	var body: Dictionary = _body(ContainerInstance.BODY_KIND_PLAYER)
	body[ContainerInstance.BODY_LOOK] = base
	body[ContainerInstance.BODY_WEAR] = {}
	body[ContainerInstance.BODY_APPEARANCE] = {}
	var made: ActionResult = service.create_body(world, NEAR, 4, body, "body/player/x/1")
	var container_id: String = str(made.event[ContainerService.KEY_CONTAINER_ID])
	var container: ContainerInstance = service.get_container(container_id)
	var hat_item: String = world.inventory.spawn_detached_item(container.inventory_id, FOOD, 1)
	container.body[ContainerInstance.BODY_WORN] = {"hat": [hat_item, hat]}
	assert_eq(service.public_body(container)[ContainerInstance.BODY_LOOK]["outfit"]["hat"], hat, "the body wears what is inside")
	assert_false(service.public_body(container).has(ContainerInstance.BODY_WORN), "no item id in the public row")
	var player: String = world.join("looter").player_id
	assert_true(service.try_open(world, player, container_id).ok)
	service.drain_events()
	assert_true(service.try_take(world, player, container_id, hat_item, InventoryService.WHOLE_STACK).ok)
	var changed: Array = service.drain_events().filter(func(event: Dictionary) -> bool: return event["event_type"] == ContainerService.EVENT_CHANGED)
	assert_eq(changed.size(), 1, "the row goes out again")
	assert_eq(changed[0][ContainerService.KEY_BODY][ContainerInstance.BODY_LOOK]["outfit"]["hat"], "none", "the hat left the body's look")


func test_a_body_leaves_and_comes_back_with_its_cell() -> void:
	var world: ServerWorld = _world()
	var service: ContainerService = _service(world)
	var container_id: String = _make_body(world, {}, 500.0)
	var cell_id: String = world.cell_id_at(NEAR)
	var before: Dictionary = service.public_row(service.get_container(container_id))
	var items: PackedStringArray = _item_ids(world, container_id)
	var document: Dictionary = service.to_cell_document(cell_id)
	assert_eq(document["schema_version"], ContainerService.CELL_SCHEMA_VERSION)
	service.release_cell(world, cell_id)
	assert_false(service.has_container(container_id))
	assert_eq(service.restore_cell_document(world, cell_id, document).size(), 0)
	assert_eq(service.public_row(service.get_container(container_id)), before, "the same body")
	assert_eq(_item_ids(world, container_id), items, "with the same items")
	assert_eq(service.get_container(container_id).remove_at, 500.0)
	assert_eq(service.container_id_of_source("body/test/1"), container_id)


func test_documents_written_before_bodies_load_as_ordinary_containers() -> void:
	var world: ServerWorld = _world()
	var service: ContainerService = _service(world)
	var crate: String = str(service.create_container(world, "dev_crate", NEAR).event[ContainerService.KEY_CONTAINER_ID])
	var cell_id: String = world.cell_id_at(NEAR)
	var document: Dictionary = service.to_cell_document(cell_id)
	service.release_cell(world, cell_id)
	# What a save of cell schema 1 held: no body keys.
	document["schema_version"] = 1
	for entry: Dictionary in document[ContainerService.KEY_CONTAINERS]:
		entry.erase(ContainerInstance.KEY_BODY)
		entry.erase(ContainerInstance.KEY_REMOVE_AT)
	assert_eq(service.restore_cell_document(world, cell_id, document).size(), 0)
	assert_false(service.get_container(crate).is_body())
	assert_eq(service.get_container(crate).remove_at, ContainerInstance.NO_REMOVE_TIME)
	assert_null(ContainerInstance.from_dict({"container_id": "container_1"}), "still a shape check")
	var bad: Dictionary = service.get_container(crate).to_dict()
	bad[ContainerInstance.KEY_BODY] = {"kind": "player"}
	assert_null(ContainerInstance.from_dict(bad), "a body without an owner is refused")
