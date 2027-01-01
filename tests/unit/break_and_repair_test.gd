extends TestCase
## Zombies break structures down and players mend them (docs/09 §15.4.2): what
## a blow does, what can be broken, when a zombie strikes instead of walking
## around, and what a repair costs. The client side: break_and_repair_view_test.gd.

const WORLD: String = "break_and_repair_world"
const TICK: float = 0.05
const NEVER: float = 1.0e9
const WALL: String = "dev_wall"
const DOOR: String = "dev_door"
const WINDOW: String = "window_wall"
const FENCE: String = "fence"
const GATE: String = "fence_gate"
const BARRICADE: String = "barricade"
const NORTH: int = 0
const EAST: int = 1
const SOUTH: int = 2
const WEST: int = 3
## The room of these tests: five by five tiles, its middle, and a place west of it.
const LOW: Vector2i = Vector2i(5, 5)
const SIDE: int = 5
const INSIDE: Vector3 = Vector3(7.5, 0.0, 7.5)
const OUTSIDE: Vector3 = Vector3(1.5, 0.0, 7.5)
const WOOD: String = "dev_wood"
const NAILS: String = "dev_nails"

var _zombie_settings: ZombieSettings = null
var _alice: PlayerState = null
var _events: Array[Dictionary] = []


func before_each() -> void:
	GameLogger.set_capture(true)
	_zombie_settings = ZombieSettings.load_or_default().duplicate()
	_zombie_settings.dev_spawn_count = 0
	_zombie_settings.types = []
	_zombie_settings.wander_pause_min_sec = NEVER
	_zombie_settings.wander_pause_max_sec = NEVER
	_events = []


func after_each() -> void:
	GameLogger.set_capture(false)


func _world(store: WorldCellStore = null) -> ServerWorld:
	# from_defaults() hands out shared cached resources: replace, never edit.
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.gameplay.world_half_extent_m = 50.0
	config.gameplay.player_spawn_position = INSIDE
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.health_recovery_per_world_sec = 0.0
	config.survival.respawn_delay_sec = NEVER
	config.player_noise = PlayerNoiseSettings.new()
	config.player_noise.footstep_loudness = 0.0
	config.zombie = _zombie_settings
	config.building = BuildingSettings.new()
	config.world_cells = WorldCellSettings.new()
	config.world_cells.cell_size_m = 10.0
	config.world_cells.bounds_min_m = Vector2(-50.0, -50.0)
	config.world_cells.bounds_max_m = Vector2(50.0, 50.0)
	config.world_cells.active_radius_cells = 3
	config.world_cells.preload_radius_cells = 3
	config.world_cells.preload_lookahead_sec = 0.0
	config.world_cells.refresh_period_sec = 0.0
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(store)
	world.seed_new_world(DevWorldSeed.new())
	_alice = world.join("alice")
	return world


func _building(world: ServerWorld) -> BuildingService:
	return world.get_system(BuildingService.SYSTEM_ID) as BuildingService


func _zombies(world: ServerWorld) -> ZombieService:
	return world.get_system(ZombieService.SYSTEM_ID) as ZombieService


## A piece that stands. `by_map`: of a house of the map, else built by alice.
func _stand(world: ServerWorld, definition_id: String, tile: Vector2i, rotation: int, by_map: bool = false) -> String:
	var placed: ActionResult = _building(world).place_structure(world, definition_id, tile, rotation, "" if by_map else _alice.player_id)
	assert_true(placed.ok, "test setup: %s at %s: %s" % [definition_id, str(tile), placed.reason])
	var structure_id: String = str(placed.event.get(BuildingService.KEY_STRUCTURE_ID, ""))
	assert_true(_building(world).complete_structure(world, structure_id).ok)
	return structure_id


## The room of pieces of one kind; `east` stands in the middle of its east side.
## Returns the id of that piece.
func _room(world: ServerWorld, definition_id: String, east: String, by_map: bool = false) -> String:
	var gap: String = ""
	for index: int in range(SIDE):
		_stand(world, definition_id, LOW + Vector2i(index, 0), NORTH, by_map)
		_stand(world, definition_id, LOW + Vector2i(index, SIDE - 1), SOUTH, by_map)
		_stand(world, definition_id, LOW + Vector2i(0, index), WEST, by_map)
		var id: String = _stand(world, east if index == 2 else definition_id, LOW + Vector2i(SIDE - 1, index), EAST, by_map)
		if index == 2:
			gap = id
	return gap


## A zombie that is after alice already.
func _chaser(world: ServerWorld, position: Vector3) -> ZombieState:
	var zombie: ZombieState = _zombies(world).get_zombie(str(_zombies(world).spawn_zombie(world, position, ZombiePerception.yaw_towards(_alice.position - position, 0.0)).event["zombie_id"]))
	zombie.state = ZombieState.State.CHASE
	zombie.target_player_id = _alice.player_id
	zombie.focus_position = _alice.position
	return zombie


## Steps the world and keeps the zombie events, each with the second it came at;
## stops when `until` () -> bool says so.
func _run(world: ServerWorld, seconds: float, until: Callable = Callable()) -> void:
	for tick: int in range(roundi(seconds / TICK)):
		world.step_systems(TICK)
		for event: Dictionary in _zombies(world).drain_events():
			event["at_sec"] = world.clock.action_time_sec
			_events.append(event)
		if until.is_valid() and until.call():
			return


func _blows(structure_id: String = "") -> Array[Dictionary]:
	return _events.filter(func(event: Dictionary) -> bool: return event["event_type"] == ZombieService.EVENT_HIT_STRUCTURE and (structure_id.is_empty() or event["structure_id"] == structure_id))


func _near(actual: float, expected: float, by: float, message: String = "") -> void:
	assert_true(absf(actual - expected) <= by, "%s: %s, not %s" % [message, actual, expected])


func _is_inside(position: Vector3) -> bool:
	return position.x > LOW.x and position.x < LOW.x + SIDE and position.z > LOW.y and position.z < LOW.y + SIDE


# ------------------------------------------------------------ a blow

func test_a_blow_takes_health_and_the_last_one_takes_the_piece() -> void:
	var world: ServerWorld = _world()
	var building: BuildingService = _building(world)
	var wall_id: String = _stand(world, WALL, LOW, WEST)
	var slot: Vector3i = building.slot_of_structure(wall_id)
	building.drain_events()
	var hit: ActionResult = building.damage_structure(world, wall_id, 50.0, "zombie_000001")
	assert_true(hit.ok, hit.reason)
	assert_eq([hit.event["event_type"], hit.event["cause"], hit.event["state"], hit.event["health_fraction"]], [BuildingService.EVENT_CHANGED, BuildingService.CAUSE_DAMAGED, "damaged", 0.75])
	assert_true(building.is_edge_blocked(slot) and world.is_line_blocked(Vector3(4.5, 0.0, 5.5), Vector3(5.5, 0.0, 5.5)), "a damaged wall is a wall")
	for bad: float in [0.0, -1.0, NAN, INF]:
		assert_eq(building.damage_structure(world, wall_id, bad, "x").reason, BuildingService.REASON_BAD_DAMAGE, str(bad))
	assert_eq(building.damage_structure(world, "structure_999999", 1.0, "x").reason, BuildingService.REASON_UNKNOWN_STRUCTURE)
	var blueprint: String = str(building.place_structure(world, WALL, LOW, NORTH).event[BuildingService.KEY_STRUCTURE_ID])
	assert_eq(building.damage_structure(world, blueprint, 1.0, "x").reason, BuildingService.REASON_NOT_USABLE)
	assert_eq(building.get_structure(wall_id).health, 150.0, "nothing refused did anything")
	building.get_structure(wall_id).delivered_materials[WOOD] = 4
	var items: int = world.inventory.world_item_ids().size()
	var last: ActionResult = building.damage_structure(world, wall_id, 1000.0, "zombie_000001")
	assert_eq([last.event["event_type"], last.event["cause"], last.event["refund"]], [BuildingService.EVENT_REMOVED, BuildingService.CAUSE_DESTROYED, {}])
	assert_false(building.has_structure(wall_id) or building.is_edge_blocked(slot))
	assert_eq(world.inventory.world_item_ids().size(), items, "nothing of it comes back")


func test_what_players_built_can_be_broken_but_only_the_doors_of_the_map() -> void:
	var world: ServerWorld = _world()
	var building: BuildingService = _building(world)
	# [piece, of the map, can be broken]
	for row: Array in [[WALL, false, true], [WINDOW, false, true], [FENCE, false, true], [GATE, false, true], [DOOR, false, true], [WALL, true, false], [WINDOW, true, false], ["dev_blocked_door", true, false], [DOOR, true, true], [GATE, true, true]]:
		var id: String = _stand(world, row[0], LOW, EAST, row[1])
		assert_eq(building.breakable_at(building.slot_of_structure(id)), id if row[2] else "", str(row))
		assert_eq(building.breakable_between(Vector3(5.1, 0.0, 5.9), Vector3(6.9, 0.0, 5.1)), id if row[2] else "", str(row))
		if building.set_door_open(world, id, true).ok:
			assert_eq(building.breakable_at(building.slot_of_structure(id)), "", "an open door is in nobody's way")
		assert_true(building.remove_structure(world, id).ok)
	var blueprint: String = str(building.place_structure(world, WALL, LOW, EAST, _alice.player_id).event[BuildingService.KEY_STRUCTURE_ID])
	assert_eq(building.breakable_at(building.slot_of_structure(blueprint)), "")
	assert_true(building.complete_structure(world, blueprint).ok)
	assert_eq(building.breakable_between(Vector3(6.5, 0.0, 5.5), Vector3(5.5, 0.0, 5.5)), blueprint, "from the other side too")
	for apart: Vector3 in [Vector3(5.5, 0.0, 5.5), Vector3(6.5, 0.0, 6.5), Vector3(7.5, 0.0, 5.5)]:
		assert_eq(building.breakable_between(Vector3(5.5, 0.0, 5.5), apart), "", str(apart))


# ------------------------------------------------------------ a closed room

func test_a_room_is_shut_off_until_something_opens() -> void:
	var world: ServerWorld = _world()
	var navigation: NavigationService = world.get_system(NavigationService.SYSTEM_ID) as NavigationService
	assert_false(navigation.is_shut_off(OUTSIDE, INSIDE), "no walls at all")
	var door_id: String = _room(world, WALL, DOOR)
	assert_true(navigation.is_shut_off(OUTSIDE, INSIDE))
	assert_false(navigation.is_shut_off(INSIDE + Vector3(2.0, 0.0, 2.0), INSIDE), "both are in it")
	assert_false(navigation.is_shut_off(INSIDE, OUTSIDE), "the open country is no room")
	assert_true(_building(world).set_door_open(world, door_id, true).ok)
	assert_false(navigation.is_shut_off(OUTSIDE, INSIDE), "seen at once")
	assert_true(_building(world).set_door_open(world, door_id, false).ok)
	assert_true(navigation.is_shut_off(OUTSIDE, INSIDE))


func test_a_place_larger_than_the_limit_counts_as_open() -> void:
	for limit: int in [SIDE * SIDE - 1, SIDE * SIDE]:
		var world: ServerWorld = _world()
		_room(world, WALL, WALL)
		var navigation: NavigationService = world.get_system(NavigationService.SYSTEM_ID) as NavigationService
		navigation.settings = navigation.settings.duplicate()
		navigation.settings.closed_room_max_tiles = limit
		assert_eq(navigation.is_shut_off(OUTSIDE, INSIDE), limit == SIDE * SIDE, str(limit))


# ------------------------------------------------------------ breaking in

## The times the user agreed to: blows of 5, one every 1.5 s.
func test_one_zombie_breaks_each_piece_in_the_time_agreed() -> void:
	for row: Array in [[FENCE, 18.0], [GATE, 18.0], [DOOR, 30.0], [WINDOW, 45.0], [WALL, 60.0], [BARRICADE, 90.0]]:
		_events = []
		var world: ServerWorld = _world()
		_room(world, row[0], row[0])
		_alice.position = INSIDE
		var zombie: ZombieState = _chaser(world, OUTSIDE)
		_run(world, 75.0, func() -> bool: return not _blows().is_empty())
		var stood: float = _building(world).grid.distance_to_edge(zombie.position, _building(world).slot_of_structure(_blows()[0]["structure_id"])) if not _blows().is_empty() else 0.0
		_run(world, 100.0, func() -> bool: return not _blows().is_empty() and _blows()[-1]["destroyed"])
		var blows: Array[Dictionary] = _blows()
		assert_true(not blows.is_empty() and blows[-1]["destroyed"], str(row))
		if blows.is_empty():
			continue
		assert_eq(blows.size() * _zombie_settings.attack_cooldown_sec, row[1], "%s: %d blows" % [row[0], blows.size()])
		_near(blows[-1]["at_sec"] - blows[0]["at_sec"], row[1] - _zombie_settings.attack_cooldown_sec, 0.06, str(row[0]))
		assert_eq(_blows(blows[0]["structure_id"]).size(), blows.size(), "%s: it stays at one piece" % row[0])
		assert_true(stood > 0.44, "%s: it bends forward when it strikes, and would reach through: %s m" % [row[0], stood])
		assert_true(blows[0]["at_sec"] < 4.0, "%s: it begins as soon as it is there: %s" % [row[0], blows[0]["at_sec"]])
		_run(world, 3.0)
		assert_true(_is_inside(zombie.position) or zombie.state == ZombieState.State.ATTACK, "%s: and comes in: %s" % [row[0], zombie.position])


func test_zombies_add_up() -> void:
	var world: ServerWorld = _world()
	_room(world, WALL, WALL)
	for index: int in range(5):
		_chaser(world, OUTSIDE + Vector3(0.0, 0.0, 0.1 * (index - 2)))
	_run(world, 30.0, func() -> bool: return not _blows().is_empty() and _blows()[-1]["destroyed"])
	assert_eq(_blows().size(), 40)
	assert_true(_blows()[-1]["at_sec"] - _blows()[0]["at_sec"] < 13.0, "a fifth of a minute: %s" % str(_blows()[-1]["at_sec"]))


func test_it_walks_around_as_long_as_there_is_a_way() -> void:
	var world: ServerWorld = _world()
	var door_id: String = _room(world, WALL, DOOR)
	assert_true(_building(world).set_door_open(world, door_id, true).ok)
	var zombie: ZombieState = _chaser(world, OUTSIDE)
	_run(world, 15.0)
	assert_eq(_blows(), [] as Array[Dictionary])
	assert_true(_is_inside(zombie.position), "through the open door on the far side: %s" % zombie.position)


func test_of_a_house_of_the_map_it_breaks_the_door() -> void:
	var world: ServerWorld = _world()
	var door_id: String = _room(world, WALL, DOOR, true)
	var zombie: ZombieState = _chaser(world, OUTSIDE)
	_run(world, 50.0, func() -> bool: return _is_inside(zombie.position))
	assert_eq([_blows().size(), _blows(door_id).size()], [20, 20], "it went around to the door")
	assert_true(_is_inside(zombie.position))
	assert_eq(_building(world).structure_count(), SIDE * 4 - 1, "the walls stand")


## What a barricade is for: the door of a house is gone, its hole is shut again.
func test_a_barricade_shuts_the_hole_of_a_broken_door_of_the_map() -> void:
	var world: ServerWorld = _world()
	var building: BuildingService = _building(world)
	var door_id: String = _room(world, WALL, DOOR, true)
	assert_true(building.damage_structure(world, door_id, 1.0e6, "zombie_000001").ok)
	var navigation: NavigationService = world.get_system(NavigationService.SYSTEM_ID) as NavigationService
	assert_false(navigation.is_shut_off(OUTSIDE, INSIDE), "setup: the hole")
	var barricade_id: String = _stand(world, BARRICADE, LOW + Vector2i(SIDE - 1, 2), EAST)
	assert_true(navigation.is_shut_off(OUTSIDE, INSIDE))
	assert_false(world.is_line_blocked(INSIDE, Vector3(11.5, 0.0, 7.5)), "one sees and shoots over it")
	var zombie: ZombieState = _chaser(world, Vector3(12.5, 0.0, 7.5))
	_run(world, 30.0)
	assert_false(_is_inside(zombie.position))
	assert_true(_blows(barricade_id).size() >= 15 and _blows().size() == _blows(barricade_id).size(), "it strikes the barricade: %d" % _blows().size())


func test_who_leans_on_the_door_is_not_safe_either() -> void:
	# [where alice stands, who strikes]
	for at: Vector3 in [Vector3(9.95, 0.0, 7.5), Vector3(9.4, 0.0, 7.5), Vector3(9.95, 0.0, 8.05)]:
		_events = []
		var world: ServerWorld = _world()
		var door_id: String = _room(world, WALL, DOOR, true)
		_alice.position = at
		_chaser(world, Vector3(13.5, 0.0, 7.5))
		_run(world, 6.0)
		assert_true(_blows(door_id).size() >= 2, "%s: %d blows" % [at, _blows(door_id).size()])
		assert_eq(world.get_system(SurvivalService.SYSTEM_ID).get_vitals(_alice.player_id).health, 100.0, "the door still keeps it off")


func test_a_zombie_that_is_shut_in_breaks_out() -> void:
	var world: ServerWorld = _world()
	var door_id: String = _room(world, WALL, DOOR, true)
	_alice.position = Vector3(1.5, 0.0, 3.5)
	var zombie: ZombieState = _chaser(world, INSIDE)
	_run(world, 45.0, func() -> bool: return not _is_inside(zombie.position))
	assert_eq(_blows(door_id).size(), 20)
	assert_false(_is_inside(zombie.position))


func test_it_stops_when_the_door_opens_or_nobody_is_left_to_chase() -> void:
	var world: ServerWorld = _world()
	var door_id: String = _room(world, WALL, DOOR, true)
	_alice.position = INSIDE
	var zombie: ZombieState = _chaser(world, Vector3(13.5, 0.0, 7.5))
	_run(world, 5.0)
	var blows: int = _blows().size()
	assert_true(blows >= 2)
	assert_true(_building(world).set_door_open(world, door_id, true).ok)
	_run(world, 2.0)
	assert_eq(_blows().size(), blows, "an open door is walked through")
	assert_true(_is_inside(zombie.position))
	# And one whose prey is gone leaves the door alone.
	_events = []
	world = _world()
	_room(world, WALL, DOOR, true)
	_alice.position = INSIDE
	zombie = _chaser(world, Vector3(13.5, 0.0, 7.5))
	_run(world, 5.0)
	blows = _blows().size()
	assert_true(blows >= 2)
	zombie.target_player_id = "player_999999"
	_run(world, 5.0)
	assert_eq(_blows().size(), blows)
	assert_ne(zombie.state, ZombieState.State.CHASE)


func test_the_blows_are_heard_by_others_but_not_by_those_at_it() -> void:
	var world: ServerWorld = _world()
	_room(world, WALL, DOOR, true)
	_alice.position = INSIDE
	var first: ZombieState = _chaser(world, Vector3(13.5, 0.0, 7.5))
	var second: ZombieState = _chaser(world, Vector3(13.5, 0.0, 6.5))
	# It looks away from them, and another one is out of hearing.
	var near: ZombieState = _zombies(world).get_zombie(str(_zombies(world).spawn_zombie(world, Vector3(21.5, 0.0, 7.5), ZombiePerception.yaw_towards(Vector3.RIGHT, 0.0)).event["zombie_id"]))
	var far: ZombieState = _zombies(world).get_zombie(str(_zombies(world).spawn_zombie(world, Vector3(28.5, 0.0, 7.5), ZombiePerception.yaw_towards(Vector3.RIGHT, 0.0)).event["zombie_id"]))
	_run(world, 6.0)
	assert_eq([first.state, second.state], [ZombieState.State.CHASE, ZombieState.State.CHASE], "they stay at it")
	assert_eq([near.state, far.state], [ZombieState.State.INVESTIGATE, ZombieState.State.IDLE])
	assert_true(near.position.x < 21.0, "it comes")


func test_without_damage_zombies_only_stand_at_the_door() -> void:
	_zombie_settings.structure_damage = 0.0
	var world: ServerWorld = _world()
	_room(world, WALL, DOOR)
	_chaser(world, OUTSIDE)
	_run(world, 6.0)
	assert_eq(_blows(), [] as Array[Dictionary])
	assert_false("\n".join(GameLogger.captured_lines()).contains("blow rejected"), "it does not even try")


# ------------------------------------------------------------ repair

func _damaged(world: ServerWorld, definition_id: String, health: float, by_map: bool = false) -> StructureInstance:
	var id: String = _stand(world, definition_id, LOW, WEST, by_map)
	var structure: StructureInstance = _building(world).get_structure(id)
	assert_true(_building(world).damage_structure(world, id, structure.health - health, "zombie_000001").ok)
	_building(world).drain_events()
	return structure


func _carry(world: ServerWorld, player: PlayerState, wood: int, nails: int) -> void:
	for row: Array in [[WOOD, wood], [NAILS, nails]]:
		if row[1] > 0:
			assert_true(ConstructionTestKit.give(world, player, row[0], row[1]))


func _carried(world: ServerWorld, player: PlayerState) -> Array[int]:
	return [ConstructionTestKit.carried(world, player, WOOD), ConstructionTestKit.carried(world, player, NAILS)]


func test_a_repair_takes_its_share_of_the_time_and_half_the_materials() -> void:
	# [piece, health left of it, wood, nails] : walls cost 4 and 2, doors 3 and 2.
	for row: Array in [[WALL, 0.0, 2, 1], [WALL, 0.5, 1, 1], [WALL, 0.9, 1, 1], [DOOR, 0.05, 2, 1], [WINDOW, 0.01, 3, 2]]:
		var world: ServerWorld = _world()
		var building: BuildingService = _building(world)
		var definition: StructureDefinition = StructureCatalog.load_directory().get_definition(row[0])
		# (Of a map house: whoever stands there may mend it.)
		var structure: StructureInstance = _damaged(world, row[0], maxf(definition.max_health * row[1], 1.0), true)
		_alice.position = Vector3(5.5, 0.0, 5.5)
		_carry(world, _alice, 10, 10)
		var lost: float = 1.0 - structure.health / definition.max_health
		assert_true(building.try_set_work(world, _alice.player_id, structure.structure_id, true).ok)
		_run(world, definition.build_work_sec * lost - 0.1)
		assert_eq(structure.construction_state, StructureInstance.State.DAMAGED, "%s: not before its time" % str(row))
		_run(world, 0.25)
		assert_eq([structure.construction_state, structure.health], [StructureInstance.State.COMPLETED, definition.max_health], str(row))
		assert_eq(_carried(world, _alice), [10 - row[2], 10 - row[3]] as Array[int], str(row))
		assert_eq(building.work_of(_alice.player_id), "")
		var causes: Dictionary[String, int] = {}
		for event: Dictionary in building.drain_events():
			causes[str(event.get("cause", event["event_type"]))] = 1
		assert_eq(causes.keys(), [BuildingService.EVENT_WORK_STARTED, BuildingService.CAUSE_REPAIRED, BuildingService.EVENT_WORK_STOPPED], str(row))
		assert_eq(building.try_set_work(world, _alice.player_id, structure.structure_id, true).reason, BuildingService.REASON_NOT_UNDER_CONSTRUCTION, "nothing left to mend")


func test_a_repair_stops_when_the_materials_run_out_and_keeps_what_was_done() -> void:
	var world: ServerWorld = _world()
	var building: BuildingService = _building(world)
	var structure: StructureInstance = _damaged(world, WALL, 1.0)
	_alice.position = Vector3(5.5, 0.0, 5.5)
	assert_eq(building.try_set_work(world, _alice.player_id, structure.structure_id, true).reason, BuildingService.REASON_MATERIALS_MISSING, "empty hands")
	_carry(world, _alice, 1, 0)
	assert_eq(building.try_set_work(world, _alice.player_id, structure.structure_id, true).reason, BuildingService.REASON_MATERIALS_MISSING, "no nails")
	_carry(world, _alice, 0, 1)
	assert_true(building.try_set_work(world, _alice.player_id, structure.structure_id, true).ok)
	_run(world, 8.0)
	# One wood is half the wall, one nail all of it.
	_near(structure.health, 101.0, 1.5)
	assert_eq([structure.construction_state, _carried(world, _alice), building.work_of(_alice.player_id)], [StructureInstance.State.DAMAGED, [0, 0] as Array[int], ""])
	var last: Dictionary = {}
	var stopped: String = ""
	for event: Dictionary in building.drain_events():
		if event["event_type"] == BuildingService.EVENT_WORK_STOPPED:
			stopped = event["reason"]
		elif event["event_type"] == BuildingService.EVENT_CHANGED:
			last = event
	assert_eq(stopped, BuildingService.REASON_MATERIALS_MISSING)
	_near(last["health_fraction"], structure.health / 200.0, 0.0001, "the clients know where it stopped")


func test_beginning_again_is_never_cheaper() -> void:
	var world: ServerWorld = _world()
	var building: BuildingService = _building(world)
	var structure: StructureInstance = _damaged(world, WALL, 1.0)
	_alice.position = Vector3(5.5, 0.0, 5.5)
	_carry(world, _alice, 10, 10)
	for turn: int in range(4):
		assert_true(building.try_set_work(world, _alice.player_id, structure.structure_id, true).ok)
		_run(world, 1.0)
		building.try_set_work(world, _alice.player_id, structure.structure_id, false)
	_near(structure.health, 101.0, 1.5)
	assert_eq(_carried(world, _alice), [6, 6] as Array[int], "each beginning takes one of each")


func test_two_mend_twice_as_fast_and_each_pays_for_its_part() -> void:
	var world: ServerWorld = _world()
	var bob: PlayerState = world.join("bob")
	var building: BuildingService = _building(world)
	var structure: StructureInstance = _damaged(world, WALL, 1.0)
	for player: PlayerState in [_alice, bob]:
		player.position = Vector3(5.5, 0.0, 5.5)
		_carry(world, player, 5, 5)
		assert_true(building.try_set_work(world, player.player_id, structure.structure_id, true).ok)
	_run(world, 4.1)
	assert_eq(structure.construction_state, StructureInstance.State.COMPLETED)
	assert_eq([_carried(world, _alice), _carried(world, bob)], [[4, 4] as Array[int], [4, 4] as Array[int]])


func test_builders_mend_cheaper_and_learn_nothing_from_it() -> void:
	var world: ServerWorld = _world()
	var skills: SkillService = world.get_system(SkillService.SYSTEM_ID) as SkillService
	for built: int in range(1000):
		skills.record_structure_built(_alice.player_id)
	assert_eq(skills.level_of(_alice.player_id, SkillService.SKILL_CONSTRUCTION), 10)
	var xp: int = skills.xp_of(_alice.player_id, SkillService.SKILL_CONSTRUCTION)
	var structure: StructureInstance = _damaged(world, WALL, 1.0)
	_alice.position = Vector3(5.5, 0.0, 5.5)
	_carry(world, _alice, 5, 5)
	assert_true(_building(world).try_set_work(world, _alice.player_id, structure.structure_id, true).ok)
	_run(world, 8.2)
	assert_eq(structure.construction_state, StructureInstance.State.COMPLETED)
	assert_eq(_carried(world, _alice), [4, 4] as Array[int], "one wood instead of two")
	assert_eq(skills.xp_of(_alice.player_id, SkillService.SKILL_CONSTRUCTION), xp)


func test_a_door_is_held_against_a_zombie_while_it_is_mended() -> void:
	var world: ServerWorld = _world()
	var door_id: String = _room(world, WALL, DOOR, true)
	var door: StructureInstance = _building(world).get_structure(door_id)
	_alice.position = Vector3(8.0, 0.0, 7.5)
	_carry(world, _alice, 10, 10)
	_chaser(world, Vector3(13.5, 0.0, 7.5))
	_run(world, 12.0)
	var before: float = door.health
	assert_true(before < 80.0)
	assert_true(_building(world).try_set_work(world, _alice.player_id, door_id, true).ok)
	_run(world, 5.0)
	assert_true(door.health > before + 10.0, "one zombie is slower than one carpenter: %s" % door.health)
	assert_true(_blows(door_id).size() > 8, "it went on striking")
	# A piece that is gone takes its carpenter's work with it.
	assert_true(_building(world).damage_structure(world, door_id, door.health - 5.0, "x").ok)
	_building(world).try_set_work(world, _alice.player_id, door_id, true)
	assert_eq(_building(world).work_of(_alice.player_id), door_id)
	assert_true(_building(world).damage_structure(world, door_id, 1000.0, "x").ok)
	assert_eq(_building(world).work_of(_alice.player_id), "")


# ------------------------------------------------------------ saving

func test_what_is_damaged_and_what_is_gone_is_saved() -> void:
	var world: ServerWorld = _world()
	var building: BuildingService = _building(world)
	var wall: StructureInstance = _damaged(world, WALL, 70.0)
	var door_id: String = _stand(world, DOOR, LOW, EAST, true)
	assert_true(building.damage_structure(world, door_id, 100.0, "x").ok)
	var cell_id: String = wall.cell_id
	var saved: Dictionary = JSON.parse_string(JSON.stringify(building.to_cell_document(cell_id)))
	building.release_cell(world, cell_id)
	assert_eq(building.structure_count(), 0)
	assert_eq(building.restore_cell_document(world, cell_id, saved), PackedStringArray())
	assert_eq(building.structure_ids(), PackedStringArray([wall.structure_id]), "the door does not come back")
	var back: StructureInstance = building.get_structure(wall.structure_id)
	assert_eq([back.construction_state, back.health], [StructureInstance.State.DAMAGED, 70.0])
	assert_true(building.is_edge_blocked(building.slot_of_structure(wall.structure_id)))
	# It is mended from there.
	_alice.position = Vector3(5.5, 0.0, 5.5)
	_carry(world, _alice, 5, 5)
	assert_true(building.try_set_work(world, _alice.player_id, wall.structure_id, true).ok)
	_run(world, 8.0 * 130.0 / 200.0 + 0.2)
	assert_eq(back.construction_state, StructureInstance.State.COMPLETED)
