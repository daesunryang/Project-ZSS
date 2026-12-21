extends TestCase
## zombie-rise: a dead player lies for ZombieSettings.player_rise_delay_sec,
## then its zombie appears there, once, with everything the body held, and
## every zombie of a person gets up for rise_duration_sec before it does
## anything. User decisions (2026-12-21) in notes/zombie-rise.md. Server rules
## only; the wire: tests/integration/zombie_net_state_test.gd and
## interest_net_test.gd; what is drawn: rise_view_test.gd.

const WORLD: String = "zombie_rise_test_world"
const TICK: float = 0.1
const NEVER: float = 1.0e9
const LETHAL_DAMAGE: float = 100000.0
const FOOD: String = "dev_food_ration"
const CAP: String = "wear_cap"
const LIE_SEC: float = 3.0
const RISE_SEC: float = 3.1
const HERE: Vector3 = Vector3(5.5, 0.0, 5.5)
## Out of reach of every cell that HERE keeps in memory.
const FAR: Vector3 = Vector3(45.5, 0.0, 45.5)

var _zombie_settings: ZombieSettings = null
var _survival_settings: SurvivalSettings = null
var _save_root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_save_root = ""
	_zombie_settings = ZombieSettings.new()
	_zombie_settings.dev_spawn_count = 0
	_zombie_settings.player_rise_delay_sec = LIE_SEC
	_zombie_settings.rise_duration_sec = RISE_SEC
	_zombie_settings.wander_pause_min_sec = NEVER
	_zombie_settings.wander_pause_max_sec = NEVER
	_survival_settings = SurvivalSettings.new()
	_survival_settings.respawn_delay_sec = NEVER
	_survival_settings.infection_chance_bite = 1.0


func after_each() -> void:
	if not _save_root.is_empty():
		SaveService.remove_tree(_save_root)
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _config() -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	config.survival = _survival_settings
	config.zombie = _zombie_settings
	config.gameplay = GameplaySettings.new()
	config.gameplay.world_half_extent_m = 50.0
	config.gameplay.player_spawn_position = HERE
	config.clock = WorldClockSettings.new()
	config.dev_seed = DevWorldSeed.new()
	config.map_content = null
	config.npc_spots = null
	config.npc_behaviour = null
	config.containers = ContainerSettings.new()
	config.containers.search_duration_sec = 0.0
	config.world_cells = WorldCellSettings.new()
	config.world_cells.cell_size_m = 10.0
	config.world_cells.bounds_min_m = Vector2(-50.0, -50.0)
	config.world_cells.bounds_max_m = Vector2(50.0, 50.0)
	config.world_cells.active_radius_cells = 1
	config.world_cells.preload_radius_cells = 1
	config.world_cells.preload_lookahead_sec = 0.0
	config.world_cells.deactivate_delay_sec = 0.0
	config.world_cells.unload_delay_sec = 0.5
	config.world_cells.refresh_period_sec = 0.0
	config.world_cells.max_preload_loads_per_refresh = 1000
	config.require_character_creation = true
	return config


func _world(store: WorldCellStore = null) -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_not_null(world)
	if store != null:
		(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(store)
	return world


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _survival(world: ServerWorld) -> SurvivalService:
	return world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _containers(world: ServerWorld) -> ContainerService:
	return world.get_system(ContainerService.SYSTEM_ID) as ContainerService


func _run(world: ServerWorld, seconds: float) -> void:
	for tick: int in roundi(seconds / TICK):
		world.step_systems(TICK)


func _player(world: ServerWorld, key: String, at: Vector3 = HERE) -> String:
	var state: PlayerState = world.join(key)
	var look: Dictionary = {"sex": "male", "base": {"height": 30}, "outfit": {"outer": "original", "top": "tee", "hat": "none", "bag": "pack"}}
	assert_eq(world.create_character(state.player_id, key.capitalize(), {"sex": "male"}, [], look).reason, "", "create " + key)
	state.position = at
	return state.player_id


func _give(world: ServerWorld, player_id: String, definition_id: String) -> String:
	var at: Vector3 = world.get_player(player_id).position
	var item_id: String = world.inventory.spawn_world_item(definition_id, 1, world.cell_id_at(at), at)
	assert_eq(world.try_pickup(player_id, item_id).reason, "", "pick up " + definition_id)
	return item_id


func _die_infected(world: ServerWorld, player_id: String) -> void:
	assert_true(_survival(world).apply_infection_exposure(player_id, InfectionState.Exposure.BITE, "zombie_000001").ok, "infected")
	assert_true(_survival(world).apply_damage(player_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE)).ok, "killed")


func _body_of(world: ServerWorld, player_id: String, generation: int = PlayerState.FIRST_CHARACTER_GENERATION) -> ContainerInstance:
	return _containers(world).get_container(_containers(world).container_id_of_source(ContainerService.body_source_key(ContainerInstance.BODY_KIND_PLAYER, player_id, generation)))


func _ids_in(world: ServerWorld, inventory_id: String) -> PackedStringArray:
	var ids: PackedStringArray = []
	for item: ItemInstance in world.inventory.items_in_inventory(inventory_id):
		ids.append(item.item_instance_id)
	ids.sort()
	return ids


## The one zombie there is, or null (failed).
func _only_zombie(world: ServerWorld) -> ZombieState:
	var ids: PackedStringArray = _zombies(world).zombie_ids()
	assert_eq(ids.size(), 1, "exactly one zombie")
	return _zombies(world).get_zombie(ids[0]) if ids.size() == 1 else null


func _rising(world: ServerWorld, at: Vector3 = HERE) -> ZombieState:
	var spawned: ActionResult = _zombies(world).spawn_zombie(world, at, 0.0, {}, true)
	assert_true(spawned.ok, "spawn: " + spawned.reason)
	return _zombies(world).get_zombie(str(spawned.event.get("zombie_id", "")))


# ------------------------------------------------------------ the dead lie first

func test_shipped_settings() -> void:
	var shipped: ZombieSettings = ZombieSettings.load_or_default()
	assert_eq(shipped.player_rise_delay_sec, 3.0, "docs/15 ZR-01")
	assert_eq(shipped.rise_duration_sec, 3.1, "docs/15 ZR-02")
	for key: String in ["player_rise_delay_sec", "rise_duration_sec"]:
		for bad: float in [-0.1, NAN, INF]:
			var broken: ZombieSettings = ZombieSettings.new()
			broken.set(key, bad)
			assert_true(broken.validate().size() > 0, "%s = %s" % [key, bad])


func test_a_dead_player_lies_and_then_gets_up_once_with_its_items() -> void:
	var world: ServerWorld = _world()
	_player(world, "watcher", HERE + Vector3(-3.0, 0.0, 0.0))
	var ann: String = _player(world, "ann")
	world.get_player(ann).yaw = 1.25
	var food: String = _give(world, ann, FOOD)
	var item_count: int = world.inventory.item_count()
	_die_infected(world, ann)
	assert_eq(_zombies(world).zombie_count(), 0, "it lies first")
	var body: ContainerInstance = _body_of(world, ann)
	assert_not_null(body)
	assert_eq(_ids_in(world, body.inventory_id), PackedStringArray([food]))
	_run(world, LIE_SEC - TICK)
	assert_eq(_zombies(world).zombie_count(), 0, "still lying")
	assert_false(_survival(world).is_body_risen(ann))
	_run(world, TICK)
	var zombie: ZombieState = _only_zombie(world)
	if zombie == null:
		return
	assert_eq(zombie.state, ZombieState.State.RISING)
	assert_eq(zombie.position, HERE)
	assert_eq(zombie.yaw, 1.25)
	assert_true(_survival(world).is_body_risen(ann))
	assert_null(_body_of(world, ann), "the body is the zombie now")
	assert_eq(_ids_in(world, _zombies(world).carried_inventory_id(zombie.zombie_id)), PackedStringArray([food]))
	assert_eq(world.inventory.item_count(), item_count, "no item was copied or lost")
	assert_eq(world.inventory.world_item_ids().size(), 0)
	_run(world, LIE_SEC * 3.0)
	assert_eq(_zombies(world).zombie_count(), 1, "once")
	assert_eq(_zombies(world).player_zombie_count, 1)


func test_the_next_character_within_the_time_keeps_its_own_life_and_items() -> void:
	_survival_settings.respawn_delay_sec = 1.0
	var world: ServerWorld = _world()
	var ann: String = _player(world, "ann")
	var food: String = _give(world, ann, FOOD)
	_die_infected(world, ann)
	_run(world, 1.5)
	assert_eq(world.create_character(ann, "Second", {"sex": "male"}).reason, "")
	var second_food: String = _give(world, ann, FOOD)
	_survival(world).drain_events()
	_run(world, 2.0)
	var zombie: ZombieState = _only_zombie(world)
	if zombie == null:
		return
	assert_eq(zombie.position, HERE, "where the first character died")
	assert_true(_survival(world).is_alive(ann))
	assert_false(_survival(world).is_body_risen(ann), "the new character did not rise")
	for event: Dictionary in _survival(world).drain_events():
		assert_ne(str(event["event_type"]), SurvivalService.EVENT_PLAYER_BODY_ROSE)
	assert_null(_body_of(world, ann), "the first body went")
	assert_eq(_ids_in(world, _zombies(world).carried_inventory_id(zombie.zombie_id)), PackedStringArray([food]), "the first character's food")
	assert_eq(_ids_in(world, world.get_player(ann).inventory_id), PackedStringArray([second_food]), "the second one's stays its own")


func test_a_player_who_leaves_while_lying_still_gets_up() -> void:
	var world: ServerWorld = _world()
	_player(world, "watcher", HERE + Vector3(-3.0, 0.0, 0.0))
	var ann: String = _player(world, "ann")
	var food: String = _give(world, ann, FOOD)
	_die_infected(world, ann)
	_run(world, 1.0)
	world.leave(ann)
	_run(world, 2.0)
	var zombie: ZombieState = _only_zombie(world)
	if zombie == null:
		return
	assert_eq(_ids_in(world, _zombies(world).carried_inventory_id(zombie.zombie_id)), PackedStringArray([food]))
	world.join("ann")
	assert_true(_survival(world).is_body_risen(ann), "and it knows when it is back")


func test_at_the_limit_the_body_stays_a_body_with_its_items() -> void:
	_zombie_settings.max_active_zombies = 1
	_zombie_settings.sight_range_m = 0.0
	var world: ServerWorld = _world()
	var ann: String = _player(world, "ann")
	var food: String = _give(world, ann, FOOD)
	_die_infected(world, ann)
	assert_true(_zombies(world).spawn_zombie(world, HERE + Vector3(3.0, 0.0, 0.0)).ok, "the room goes while it lies")
	_run(world, LIE_SEC + 1.0)
	assert_eq(_zombies(world).zombie_count(), 1)
	assert_eq(_zombies(world).skipped_player_zombie_count, 1)
	_zombie_settings.max_active_zombies = 10
	_run(world, LIE_SEC + 1.0)
	assert_eq(_zombies(world).zombie_count(), 1, "never retried")
	assert_false(_survival(world).is_body_risen(ann))
	var body: ContainerInstance = _body_of(world, ann)
	assert_not_null(body)
	assert_eq(_ids_in(world, body.inventory_id), PackedStringArray([food]))


func test_the_time_does_not_run_while_the_clock_is_paused() -> void:
	var world: ServerWorld = _world()
	var ann: String = _player(world, "ann")
	_die_infected(world, ann)
	_run(world, 1.0)
	world.leave(ann)
	_run(world, 10.0)
	assert_eq(_zombies(world).zombie_count(), 0, "nobody is online")
	world.join("ann")
	_run(world, 1.9)
	assert_eq(_zombies(world).zombie_count(), 0, "the rest of the time runs")
	_run(world, TICK)
	assert_eq(_zombies(world).zombie_count(), 1)


## Searching takes 1.5 s, so the cap can be gone before the body gets up.
func test_a_cap_taken_out_of_the_lying_body_is_not_on_the_zombie() -> void:
	var world: ServerWorld = _world()
	var bob: String = _player(world, "bob", HERE + Vector3(1.0, 0.0, 0.0))
	var ann: String = _player(world, "ann")
	var cap: String = _give(world, ann, CAP)
	assert_true((world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService).try_wear(ann, cap).ok)
	_die_infected(world, ann)
	var body: ContainerInstance = _body_of(world, ann)
	assert_true(_containers(world).search_now(world, body.container_id))
	assert_true(_containers(world).try_open(world, bob, body.container_id).ok)
	assert_eq(_containers(world).try_take(world, bob, body.container_id, cap, InventoryService.WHOLE_STACK).reason, "")
	_run(world, LIE_SEC)
	var zombie: ZombieState = _only_zombie(world)
	if zombie == null:
		return
	assert_eq(str(zombie.look[ZombieLook.KEY_DETAIL]["outfit"]["hat"]), "none")
	assert_true(ZombieLook.valid_shape(zombie.look))
	assert_eq(_ids_in(world, world.get_player(bob).inventory_id), PackedStringArray([cap]), "bob has it, once")
	assert_eq(_zombies(world).carried_inventory_id(zombie.zombie_id) == "" or _ids_in(world, _zombies(world).carried_inventory_id(zombie.zombie_id)).is_empty(), true)


# ------------------------------------------------------------ cells and saves

func test_the_dead_wait_while_their_cell_is_out_of_memory() -> void:
	var world: ServerWorld = _world(WorldCellStore.new())
	var bob: String = _player(world, "bob", HERE + Vector3(1.0, 0.0, 0.0))
	var ann: String = _player(world, "ann")
	var food: String = _give(world, ann, FOOD)
	_die_infected(world, ann)
	world.leave(ann)
	_run(world, 1.0)
	world.get_player(bob).position = FAR
	_run(world, 6.0)
	assert_null(_body_of(world, ann), "the body left memory")
	assert_eq(_zombies(world)._pending_player_zombies.size(), 0, "and so did the one who lies")
	assert_eq(_zombies(world).zombie_count(), 0)
	assert_null(world.inventory.get_item(food))
	world.get_player(bob).position = HERE + Vector3(1.0, 0.0, 0.0)
	_run(world, TICK * 2.0)
	var zombie: ZombieState = _only_zombie(world)
	if zombie == null:
		return
	assert_eq(zombie.state, ZombieState.State.RISING, "its time was over: it gets up now")
	assert_eq(_ids_in(world, _zombies(world).carried_inventory_id(zombie.zombie_id)), PackedStringArray([food]))
	assert_null(_body_of(world, ann))


func _restart(config: CompositionConfig) -> ServerWorld:
	var restored: ServerWorld = WorldPersistence.new(SaveService.new(_save_root), config).load_or_create(WORLD)
	assert_not_null(restored, "world restored from save")
	if restored != null:
		(restored.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).load_all_saved_cells(restored)
	return restored


func test_the_dead_and_the_rising_survive_a_save_and_restart() -> void:
	_save_root = "user://test_saves/zombie_rise_%d" % Time.get_ticks_usec()
	var config: CompositionConfig = _config()
	var persistence: WorldPersistence = WorldPersistence.new(SaveService.new(_save_root), config)
	var world: ServerWorld = persistence.load_or_create(WORLD)
	assert_not_null(world)
	if world == null:
		return
	var ann: String = _player(world, "ann")
	var food: String = _give(world, ann, FOOD)
	var item_count: int = world.inventory.item_count()
	_die_infected(world, ann)
	_run(world, 1.0)
	assert_eq(persistence.save(world), OK)

	# Killed while it lies: the rest of the time runs after the start.
	var second: ServerWorld = _restart(config)
	if second == null:
		return
	assert_eq(_zombies(second).zombie_count(), 0)
	assert_eq(_zombies(second)._pending_player_zombies.size(), 1)
	assert_not_null(_body_of(second, ann))
	second.join("ann")
	_run(second, 1.9)
	assert_eq(_zombies(second).zombie_count(), 0, "not earlier")
	_run(second, TICK)
	var zombie: ZombieState = _only_zombie(second)
	if zombie == null:
		return
	assert_eq(_ids_in(second, _zombies(second).carried_inventory_id(zombie.zombie_id)), PackedStringArray([food]))
	assert_eq(second.inventory.item_count(), item_count, "no item was copied or lost")
	_run(second, 1.0)
	var elapsed: float = _zombies(second).rise_elapsed_sec(zombie.zombie_id)
	assert_true(absf(elapsed - 1.0) < 0.001, "one second into it: %s" % elapsed)
	assert_eq((WorldPersistence.new(SaveService.new(_save_root), config)).save(second), OK)

	# Killed while it gets up: it goes on from there, and nobody lies twice.
	var third: ServerWorld = _restart(config)
	if third == null:
		return
	assert_eq(_zombies(third)._pending_player_zombies.size(), 0)
	assert_null(_body_of(third, ann))
	var again: ZombieState = _only_zombie(third)
	if again == null:
		return
	assert_eq(again.zombie_id, zombie.zombie_id)
	assert_eq(again.state, ZombieState.State.RISING)
	assert_true(absf(_zombies(third).rise_elapsed_sec(again.zombie_id) - elapsed) < 0.001, "with the time that was left")
	third.join("ann")
	_run(third, 2.0)
	assert_eq(again.state, ZombieState.State.RISING)
	_run(third, TICK * 2.0)
	assert_ne(again.state, ZombieState.State.RISING)
	assert_eq(_zombies(third).zombie_count(), 1)
	assert_eq(third.inventory.item_count(), item_count)


func test_saved_documents_old_and_damaged() -> void:
	var world: ServerWorld = _world()
	var ann: String = _player(world, "ann")
	_die_infected(world, ann)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_zombies(world).to_world_document()))
	assert_eq((saved[ZombieService.KEY_LYING] as Array).size(), 1)
	assert_eq(_zombies(_world()).restore_world_document(saved).size(), 0)
	# The first two versions know nobody who lies.
	for version: int in [1, 2]:
		var old: Dictionary = saved.duplicate(true)
		old["schema_version"] = version
		old.erase(ZombieService.KEY_LYING)
		var fresh: ServerWorld = _world()
		assert_eq(_zombies(fresh).restore_world_document(old).size(), 0, "schema %d" % version)
		assert_eq(_zombies(fresh)._pending_player_zombies.size(), 0)
		var cell: Dictionary = {"schema_version": version, "zombies": []}
		assert_eq(_zombies(fresh).restore_cell_document(fresh, fresh.cell_id_at(HERE), cell).size(), 0, "cell schema %d" % version)
	var damage: Dictionary = {
		"player_id": 5, "character_generation": 1.5, "position": [1.0, 2.0], "yaw": "north", "rise_at": null,
	}
	for key: String in damage:
		var broken: Dictionary = saved.duplicate(true)
		(broken[ZombieService.KEY_LYING] as Array)[0][key] = damage[key]
		var target: ServerWorld = _world()
		assert_true(_zombies(target).restore_world_document(broken).size() > 0, "a damaged " + key)
		assert_eq(_zombies(target)._pending_player_zombies.size(), 0, "nothing is taken over from it")
	var no_list: Dictionary = saved.duplicate(true)
	no_list[ZombieService.KEY_LYING] = {}
	assert_true(_zombies(_world()).restore_world_document(no_list).size() > 0)


# ------------------------------------------------------------ getting up

func test_a_rising_zombie_does_nothing_but_can_be_hit() -> void:
	var world: ServerWorld = _world()
	# In front of its face, within its reach.
	var ann: String = _player(world, "ann", HERE + Vector3(0.0, 0.0, -1.0))
	var zombie: ZombieState = _rising(world)
	var id: String = zombie.zombie_id
	var zombies: ZombieService = _zombies(world)
	zombies.drain_events()
	_run(world, 1.0)
	assert_true(zombies.apply_damage_to_zombie(id, 10.0, ann).ok, "it can be hit")
	assert_eq(zombie.health, _zombie_settings.max_health - 10.0)
	_run(world, 2.0)
	assert_eq(zombie.state, ZombieState.State.RISING, "the hit does not cut it short")
	assert_eq(zombie.position, HERE)
	assert_eq(zombie.yaw, 0.0, "it did not turn to who hit it")
	assert_eq(zombie.target_player_id, "")
	assert_eq(_survival(world).get_vitals(ann).health, _survival_settings.max_health, "nor attack")
	var types: Array = zombies.drain_events().map(func(event: Dictionary) -> String: return str(event["event_type"]))
	assert_eq(types, [ZombieService.EVENT_DAMAGED], "nothing else happened")
	assert_true(absf(zombies.rise_elapsed_sec(id) - 3.0) < 0.001)
	_run(world, TICK * 2.0)
	assert_eq(zombies.rise_elapsed_sec(id), ZombieService.NOT_RISING)
	var changes: Array[Dictionary] = zombies.drain_events().filter(func(event: Dictionary) -> bool: return event["event_type"] == ZombieService.EVENT_STATE_CHANGED)
	assert_eq([changes[0]["from"], changes[0]["to"], changes[0]["cause"]], ["rising", "idle", ZombieService.CAUSE_RISEN])
	_run(world, 1.0)
	assert_eq(zombie.target_player_id, ann, "then it goes for who hit it")


func test_a_hit_from_behind_while_rising_is_answered_afterwards() -> void:
	var world: ServerWorld = _world()
	var ann: String = _player(world, "ann", HERE + Vector3(0.0, 0.0, 3.0))
	var zombie: ZombieState = _rising(world)
	assert_true(_zombies(world).apply_damage_to_zombie(zombie.zombie_id, 10.0, ann).ok)
	_run(world, RISE_SEC - TICK)
	assert_eq(zombie.yaw, 0.0)
	_run(world, 1.0)
	assert_eq(zombie.target_player_id, ann)


func test_a_rising_zombie_can_be_killed() -> void:
	var world: ServerWorld = _world()
	var ann: String = _player(world, "ann", HERE + Vector3(0.0, 0.0, 3.0))
	var zombie: ZombieState = _rising(world)
	_run(world, 1.0)
	var hit: ActionResult = _zombies(world).apply_damage_to_zombie(zombie.zombie_id, LETHAL_DAMAGE, ann)
	assert_true(hit.ok and bool(hit.event["died"]))
	assert_eq(zombie.state, ZombieState.State.DEAD)
	assert_eq(_zombies(world).rise_elapsed_sec(zombie.zombie_id), ZombieService.NOT_RISING)
	_run(world, RISE_SEC + 1.0)
	assert_eq(zombie.state, ZombieState.State.DEAD, "it stays dead")


func test_zombies_that_were_nobody_do_not_get_up() -> void:
	_zombie_settings.dev_spawn_count = 3
	var world: ServerWorld = _world()
	assert_eq(world.seed_new_world(DevWorldSeed.new()), OK)
	assert_true(_zombies(world).spawn_zombie(world, HERE).ok)
	assert_eq(_zombies(world).zombie_count(), 4)
	for zombie_id: String in _zombies(world).zombie_ids():
		assert_eq(_zombies(world).get_zombie(zombie_id).state, ZombieState.State.IDLE)
