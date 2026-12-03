extends TestCase
## busan-phase0, docs/15 §35 BSN-11 and BSN-15..19: how far people get into
## the buildings of the real Busan map (BusanBuildingAccess,
## BusanMapGenerator.access_of). User, 2026-11-30: "아파트 같은 경우는 2,3,4
## 층정도만 구현하고 나머지는 계단이 물건으로 막혀있는 식으로 하거나 아니면
## 입구부터 막혀있는 식으로 조절해". Synthetic packs (BusanTestPacks).
## Behaviour under test:
##   - the rule: only tall real buildings are touched; the share that is
##     closed at the entrance follows the setting; the open storeys stay
##     within the range and the building; the answer depends on the pack
##     rectangle only (not on the world seed, not on the regions in use);
##   - a building closed at the entrance: every outer door is a blocked
##     door, it has no rooms and no containers, no NPC lives in it, no path
##     leads in;
##   - a building with blocked stairs: one tile by the outer wall is closed
##     off by pile pieces, every other tile is still walked to, no container
##     and no NPC spot is lost, no path leads onto the stair tile;
##   - a server world builds both without a refused piece, the pieces block
##     movers and paths, and the NPCs of the roster get homes that can be
##     entered;
##   - the shipped packs: every tall building is closed or has its pile.

const WORLD: String = "busan_access_world"
const SEED: int = 20261130
const OTHER_SEED: int = 777
const CELL_M: float = 50.0
const HALF_EXTENT_M: float = 4000.0
const NEVER: float = 1.0e9
const A_CELLS: Rect2i = Rect2i(2, 2, 3, 2)
const B_CELLS: Rect2i = Rect2i(5, 2, 2, 2)
const PATH_NODES: int = 400000
const PATH_RADIUS_M: float = 1000.0
const ALL: int = 10000
const SAMPLE: int = 4000
const CONTAINER_INDICES: int = 8
const SHIPPED: String = BusanMapSettings.DEFAULT_PACKS_PATH
## The apartment of the synthetic region test_a (12 storeys).
const APARTMENT: Vector2i = Vector2i(140, 108)


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

## Busan settings of the synthetic packs: buildings are tall from
## `tall_from` storeys, `blocked` per ten thousand of them are closed.
func _busan(blocked: int, tall_from: int = 2) -> BusanMapSettings:
	var made: BusanMapSettings = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	made.tall_building_levels_from = tall_from
	made.entrance_blocked_per_10000 = blocked
	return made


func _generator(busan: BusanMapSettings, seed_value: int = SEED, region_ids: PackedStringArray = PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_B])) -> BusanMapGenerator:
	var regions: BusanRegionSet = BusanRegionSet.open(BusanMapIndex.load_directory(BusanTestPacks.standard_directory()), region_ids)
	if not regions.is_usable():
		fail("test setup: the synthetic regions cannot be opened: %s" % regions.error)
	return BusanMapGenerator.new(ProceduralMapSettings.load_or_null(), busan, regions, seed_value, CELL_M, Vector2(-HALF_EXTENT_M, -HALF_EXTENT_M), Vector2(HALF_EXTENT_M, HALF_EXTENT_M), HALF_EXTENT_M, 1.0)


func _cells_of(rect: Rect2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x: int in range(rect.position.x, rect.end.x):
		for z: int in range(rect.position.y, rect.end.y):
			cells.append(Vector2i(x, z))
	return cells


func _buildings(generator: BusanMapGenerator, rects: Array[Rect2i] = [A_CELLS, B_CELLS]) -> Array[ProceduralBuilding]:
	var all: Array[ProceduralBuilding] = []
	for rect: Rect2i in rects:
		for cell: Vector2i in _cells_of(rect):
			all.append_array(generator.plan_cell(cell).buildings)
	return all


func _slot(piece: Dictionary) -> Vector3i:
	return StructureGrid.slot_of(StructureDefinition.Placement.EDGE, piece[MapBuildingPlan.KEY_TILE] as Vector2i, int(piece[MapBuildingPlan.KEY_ROTATION]))


func _slot_key(piece: Dictionary) -> int:
	return StructureGrid.slot_key(_slot(piece))


func _id_of(piece: Dictionary) -> String:
	return str(piece[MapBuildingPlan.KEY_DEFINITION_ID])


## Every edge of the map nobody walks through: the land's, and every piece
## of every building that is no door.
func _blocking(generator: BusanMapGenerator) -> Dictionary[int, bool]:
	var blocking: Dictionary[int, bool] = {}
	for rect: Rect2i in [A_CELLS, B_CELLS]:
		for cell: Vector2i in _cells_of(rect):
			for key: int in generator.terrain_of(cell).blocked_edge_keys():
				blocking[key] = true
	for building: ProceduralBuilding in _buildings(generator):
		for piece: Dictionary in building.pieces(false):
			if _id_of(piece) != building.definition.door_definition_id:
				blocking[_slot_key(piece)] = true
	return blocking


func _found(generator: BusanMapGenerator, blocking: Dictionary[int, bool], to_tile: Vector2i) -> bool:
	var grid: StructureGrid = StructureGrid.new(1.0)
	var is_blocked: Callable = func(slot: Vector3i) -> bool: return blocking.has(StructureGrid.slot_key(slot))
	return GridPathFinder.new(grid).find_path(generator.spawn_position(), grid.tile_center(to_tile), is_blocked, PATH_NODES, PATH_RADIUS_M).found


func _config(busan: BusanMapSettings) -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.health_recovery_per_world_sec = 0.0
	config.survival.respawn_delay_sec = NEVER
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.dev_seed = DevWorldSeed.new()
	config.world_cells = WorldCellSettings.new()
	config.world_cells.refresh_period_sec = 0.0
	config.world_cells.preload_lookahead_sec = 0.0
	config.world_cells.deactivate_delay_sec = 0.0
	config.world_cells.unload_delay_sec = 0.0
	config.world_cells.max_preload_loads_per_refresh = 1000
	config.map_content = MapContentDefinition.load_or_null()
	config.procedural_map = (ProceduralMapSettings.load_or_null() as ProceduralMapSettings).duplicate(true) as ProceduralMapSettings
	config.procedural_map.world_seed = SEED
	config.procedural_map.town_zombies_per_cell_max = 0
	config.procedural_map.roadside_zombie_percent = 0
	config.procedural_map.wild_zombie_per_10000 = 0
	config.busan_map = busan
	config.map_id = BusanMapSettings.MAP_ID_BUSAN
	config.map_region_ids = PackedStringArray([BusanTestPacks.REGION_B])
	return config


func _world(config: CompositionConfig) -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(WorldCellStore.new())
	if world.seed_new_world(DevWorldSeed.new()) != OK:
		fail("test setup: the world could not be seeded")
	return world


func _load_all(world: ServerWorld) -> void:
	var cells: WorldCellService = world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService
	var map: ProceduralMapService = world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService
	for rect: Rect2i in [A_CELLS, B_CELLS]:
		for cell: Vector2i in _cells_of(rect):
			assert_true(cells.load_cell_now(world, WorldCellGrid.id_of(cell)), "cell %s is loaded" % str(cell))
			assert_true(map.finish_cell_now(world, WorldCellGrid.id_of(cell)), "cell %s is built" % str(cell))


# ------------------------------------------------------------ the rule

func test_only_tall_buildings_are_closed_or_piled() -> void:
	var settings: BusanMapSettings = BusanMapSettings.new()
	assert_eq(settings.validate().size(), 0, "; ".join(settings.validate()))
	assert_eq(settings.validate_against(ProceduralMapSettings.load_or_null(), StructureCatalog.load_directory()).size(), 0, "the shipped blocked door and pile are blocking edge pieces")
	var closed: int = 0
	var piled: int = 0
	for index: int in range(SAMPLE):
		var rect: Rect2i = Rect2i(1000 + index * 7, 2000 - index * 3, 8 + index % 30, 8 + index % 17)
		for levels: int in [1, 2, 4]:
			var low: BusanBuildingAccess = BusanBuildingAccess.decide(rect, levels, settings)
			if low.tall or low.entrance_blocked or low.stairs_blocked or low.open_levels != levels or low.built_levels != BusanBuildingAccess.BUILT_LEVELS:
				fail("a building of %d storeys is left open, whole" % levels)
		var levels_tall: int = 5 + index % 40
		var tall: BusanBuildingAccess = BusanBuildingAccess.decide(rect, levels_tall, settings)
		var again: BusanBuildingAccess = BusanBuildingAccess.decide(rect, levels_tall, settings)
		if not tall.tall or tall.shown_levels != levels_tall or tall.entrance_blocked != again.entrance_blocked or tall.open_levels != again.open_levels:
			fail("a tall building gets the same answer every time")
		if tall.entrance_blocked:
			closed += 1
			if tall.open_levels != 0 or tall.built_levels != 0 or tall.enterable_levels() != 0 or tall.stairs_blocked:
				fail("a closed building has no open storey")
		else:
			piled += 1
			if tall.open_levels < settings.tall_open_levels_min or tall.open_levels > settings.tall_open_levels_max or not tall.stairs_blocked or tall.enterable_levels() != BusanBuildingAccess.BUILT_LEVELS:
				fail("an open tall building is open for %d..%d storeys, the rest behind a pile" % [settings.tall_open_levels_min, settings.tall_open_levels_max])
	print("[busan] access rule over %d tall rectangles: %d closed at the entrance, %d with blocked stairs (setting %d per 10000)" % [SAMPLE, closed, piled, settings.entrance_blocked_per_10000])
	@warning_ignore("integer_division")
	var expected: int = SAMPLE * settings.entrance_blocked_per_10000 / ALL
	@warning_ignore("integer_division")
	assert_true(absi(closed - expected) <= SAMPLE / 20, "about %d of %d are closed, %d are" % [expected, SAMPLE, closed])
	# The share is the setting; storeys never exceed the building.
	var never: BusanMapSettings = BusanMapSettings.new()
	never.entrance_blocked_per_10000 = 0
	var always: BusanMapSettings = BusanMapSettings.new()
	always.entrance_blocked_per_10000 = ALL
	var low_rule: BusanMapSettings = BusanMapSettings.new()
	low_rule.tall_building_levels_from = 2
	low_rule.entrance_blocked_per_10000 = 0
	for index: int in range(200):
		var rect: Rect2i = Rect2i(index * 11, index * 5, 10, 12)
		if BusanBuildingAccess.decide(rect, 20, never).entrance_blocked or not BusanBuildingAccess.decide(rect, 20, always).entrance_blocked:
			fail("the share closed at the entrance is the setting")
		var two: BusanBuildingAccess = BusanBuildingAccess.decide(rect, 2, low_rule)
		if two.open_levels != 2 or two.stairs_blocked:
			fail("a building of two storeys is open for both: nothing is above the pile")
	# Settings out of range are refused.
	var bad: BusanMapSettings = BusanMapSettings.new()
	bad.tall_open_levels_min = 5
	assert_true(bad.validate().size() > 0)
	bad = BusanMapSettings.new()
	bad.entrance_blocked_per_10000 = ALL + 1
	assert_true(bad.validate().size() > 0)
	bad = BusanMapSettings.new()
	bad.stair_pile_definition_id = "dev_door"
	assert_true(bad.validate_against(ProceduralMapSettings.load_or_null(), StructureCatalog.load_directory()).size() > 0, "a door is no pile")
	bad.stair_pile_definition_id = "no_such_piece"
	assert_true(bad.validate_against(ProceduralMapSettings.load_or_null(), StructureCatalog.load_directory()).size() > 0)


func test_the_answer_depends_on_the_pack_only() -> void:
	var busan: BusanMapSettings = _busan(BusanMapSettings.new().entrance_blocked_per_10000)
	var first: BusanMapGenerator = _generator(busan, SEED)
	var by_origin: Dictionary[Vector2i, BusanBuildingAccess] = {}
	for building: ProceduralBuilding in _buildings(first):
		var access: BusanBuildingAccess = first.access_of(building)
		assert_eq(access.shown_levels, first.levels_of(building))
		assert_eq(first.is_entrance_blocked(building), access.entrance_blocked)
		assert_eq(first.enterable_levels_of(building), 0 if access.entrance_blocked else BusanBuildingAccess.BUILT_LEVELS)
		if not first.is_real_building(building):
			assert_true(not access.tall and not access.entrance_blocked and not access.has_stair_pile() and not building.is_sealed() and building.blocking_pieces.is_empty(), "a building generated on a lot is open")
			continue
		by_origin[building.definition.origin_tile] = access
	assert_true(by_origin.size() >= 8, "test setup: real buildings (%d)" % by_origin.size())
	# Another world seed gives a building other rooms; only test_a in use
	# gives the world fewer buildings. What the rule says does not change.
	for generator: BusanMapGenerator in [_generator(busan, OTHER_SEED), _generator(busan, SEED, PackedStringArray([BusanTestPacks.REGION_A]))]:
		var same: int = 0
		for building: ProceduralBuilding in _buildings(generator, [A_CELLS] as Array[Rect2i]):
			var origin: Vector2i = building.definition.origin_tile
			if not generator.is_real_building(building) or not by_origin.has(origin):
				continue
			var access: BusanBuildingAccess = generator.access_of(building)
			assert_eq(access.shown_levels, by_origin[origin].shown_levels)
			assert_eq(access.entrance_blocked, by_origin[origin].entrance_blocked, "building at %s: closed or not" % str(origin))
			assert_eq(access.open_levels, by_origin[origin].open_levels, "building at %s: open storeys" % str(origin))
			same += 1
		assert_true(same >= 5, "the buildings of test_a are compared (%d)" % same)


# ------------------------------------------------------------ closed at the entrance

func test_a_closed_building_has_blocked_doors_and_nothing_inside() -> void:
	var busan: BusanMapSettings = _busan(ALL)
	var generator: BusanMapGenerator = _generator(busan)
	var blocking: Dictionary[int, bool] = _blocking(generator)
	var closed: int = 0
	for building: ProceduralBuilding in _buildings(generator):
		var access: BusanBuildingAccess = generator.access_of(building)
		if not generator.is_real_building(building) or not access.tall:
			assert_false(building.is_sealed())
			continue
		closed += 1
		var definition: MapBuildingDefinition = building.definition
		assert_true(access.entrance_blocked and building.is_sealed() and generator.is_entrance_blocked(building), "%s is closed" % building.building_id())
		assert_eq(generator.enterable_levels_of(building), 0)
		assert_eq(access.shown_levels, generator.levels_of(building), "it still shows its storeys")
		assert_eq(definition.containers.size(), 0, "nothing is kept in a closed building")
		assert_eq(building.interior_pieces.size(), 0, "and no rooms are built")
		assert_eq(building.reached_tiles().size(), 0)
		assert_false(NpcHomePicker.is_home(building), "no NPC lives in it")
		assert_eq(definition.validate().size(), 0)
		var doors: Dictionary[int, bool] = {}
		for door: Dictionary in building.outer_door_pieces():
			assert_eq(_id_of(door), busan.blocked_door_definition_id)
			doors[_slot_key(door)] = false
		assert_eq(doors.size(), building.outer_door_count())
		for piece: Dictionary in building.pieces(false):
			assert_ne(_id_of(piece), definition.door_definition_id, "a closed building has no door")
			if _id_of(piece) == busan.blocked_door_definition_id:
				assert_true(doors.has(_slot_key(piece)), "a blocked door stands where a door would")
				doors[_slot_key(piece)] = true
		assert_false(doors.values().has(false), "every outer door is blocked")
		# The summary names it (a client with other settings draws another map).
		assert_eq(str(building.summary()[ProceduralBuilding.KEY_SEALED]), busan.blocked_door_definition_id)
		# No way leads through the door.
		assert_false(_found(generator, blocking, MapBuildingPlan.door_piece(definition)[MapBuildingPlan.KEY_TILE] as Vector2i), "nobody walks into %s" % building.building_id())
	assert_true(closed >= 6, "test setup: the tall real buildings (%d)" % closed)
	# The fingerprint tells the two rules apart.
	assert_ne(generator.layout_fingerprint(), _generator(_busan(0)).layout_fingerprint())


# ------------------------------------------------------------ blocked stairs

func test_blocked_stairs_close_one_tile_off_and_nothing_else() -> void:
	var busan: BusanMapSettings = _busan(0, BusanMapSettings.new().tall_building_levels_from)
	var generator: BusanMapGenerator = _generator(busan)
	var blocking: Dictionary[int, bool] = _blocking(generator)
	var piled: int = 0
	for building: ProceduralBuilding in _buildings(generator):
		var access: BusanBuildingAccess = generator.access_of(building)
		var definition: MapBuildingDefinition = building.definition
		if not access.tall:
			assert_true(building.blocking_pieces.is_empty() and not access.has_stair_pile(), "%s has no pile" % building.building_id())
			assert_eq(building.reached_tiles().size(), definition.tile_count())
			continue
		assert_true(generator.is_real_building(building))
		assert_false(access.entrance_blocked or building.is_sealed())
		assert_true(access.stairs_blocked and access.open_levels >= busan.tall_open_levels_min and access.open_levels <= busan.tall_open_levels_max and access.open_levels < access.shown_levels)
		assert_eq(generator.enterable_levels_of(building), BusanBuildingAccess.BUILT_LEVELS, "the engine builds one storey")
		assert_true(access.has_stair_pile(), "%s (%s, %s) has a stair tile" % [building.building_id(), building.archetype_id, str(definition.size_tiles)])
		if not access.has_stair_pile():
			continue
		piled += 1
		var offset: Vector2i = access.stair_tile - definition.origin_tile
		assert_true(definition.has_tile(offset) and definition.is_wall_tile(offset), "the stair tile lies by the outer wall")
		assert_true(access.pile_pieces.size() >= 1 and access.pile_pieces.size() <= 3)
		assert_eq(building.blocking_pieces, access.pile_pieces)
		var placed: Dictionary[int, bool] = {}
		for piece: Dictionary in building.pieces(false):
			assert_false(placed.has(_slot_key(piece)), "no two pieces of %s share an edge" % building.building_id())
			placed[_slot_key(piece)] = true
		for piece: Dictionary in access.pile_pieces:
			assert_eq(_id_of(piece), busan.stair_pile_definition_id)
			var slot: Vector3i = _slot(piece)
			var beside: Vector2i = Vector2i(slot.x, slot.y) - (Vector2i(1, 0) if slot.z == StructureGrid.Layer.EDGE_LOW_X else Vector2i(0, 1))
			assert_true(Vector2i(slot.x, slot.y) == access.stair_tile or beside == access.stair_tile, "a pile piece stands on an edge of the stair tile")
			assert_true(building.footprint().has_point(Vector2i(slot.x, slot.y)) and building.footprint().has_point(beside), "inside the building")
		var reached: Dictionary[Vector2i, bool] = building.reached_tiles()
		assert_eq(reached.size(), definition.tile_count() - 1, "every tile but the stair tile is walked to")
		assert_false(reached.has(offset))
		for placement: MapContainerPlacement in definition.containers:
			assert_ne(placement.tile_offset, offset, "no container behind the pile")
		var home: NpcHomeLayout = NpcHomeLayout.of(definition)
		assert_true(home.home_offset != offset and home.bed_offset != offset and home.water_offset != offset, "no spot of an NPC behind the pile")
		assert_eq((building.summary()[ProceduralBuilding.KEY_BLOCKING] as Array).size(), access.pile_pieces.size())
		# Paths: to the door tile yes, onto the stair tile no.
		assert_true(_found(generator, blocking, MapBuildingPlan.door_piece(definition)[MapBuildingPlan.KEY_TILE] as Vector2i), "the door tile of %s" % building.building_id())
		assert_false(_found(generator, blocking, access.stair_tile), "nobody walks onto the blocked stairs of %s" % building.building_id())
	assert_true(piled >= 2, "test setup: the apartment of test_a and the tall building of test_b (%d)" % piled)
	# The apartment crosses a cell border: its pile is placed once.
	var apartment: ProceduralBuilding = null
	for building: ProceduralBuilding in generator.plan_cell(Vector2i(2, 2)).buildings:
		if building.footprint().has_point(APARTMENT + Vector2i.ONE):
			apartment = building
	assert_not_null(apartment, "test setup: the apartment")
	if apartment != null:
		var counted: int = 0
		for cell: Vector2i in [Vector2i(2, 2), Vector2i(3, 2)]:
			for part: ProceduralBuilding in (generator.plan_cell(cell) as BusanCellPlan).placed_buildings():
				if part.building_id() != apartment.building_id():
					continue
				for piece: Dictionary in part.pieces(false):
					if _id_of(piece) == busan.stair_pile_definition_id:
						counted += 1
		assert_eq(counted, apartment.blocking_pieces.size(), "the cells of the apartment place its pile once")


# ------------------------------------------------------------ in a server world

func test_a_server_builds_closed_buildings_and_piles_and_they_block() -> void:
	for blocked: int in [ALL, 0]:
		var busan: BusanMapSettings = _busan(blocked)
		var config: CompositionConfig = _config(busan)
		config.npc_roster = NpcRoster.load_or_null()
		assert_eq("\n".join(config.validate()), "")
		var world: ServerWorld = _world(config)
		_load_all(world)
		var map: ProceduralMapService = world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService
		var generator: BusanMapGenerator = map.generator() as BusanMapGenerator
		var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
		var containers: ContainerService = world.get_system(ContainerService.SYSTEM_ID) as ContainerService
		var navigation: NavigationService = world.get_system(NavigationService.SYSTEM_ID) as NavigationService
		var kind: String = ZombieService.ENTITY_KIND_ZOMBIE
		var checked: int = 0
		for planned: ProceduralBuilding in _buildings(generator):
			var access: BusanBuildingAccess = generator.access_of(planned)
			# Every piece of the plan stands, as the definition the plan names.
			for piece: Dictionary in planned.pieces(false):
				var standing: StructureInstance = building.get_structure(building.structure_id_at(_slot(piece)))
				if standing == null or standing.definition_id != _id_of(piece):
					fail("%s: the piece at %s does not stand as %s" % [planned.building_id(), str(_slot(piece)), _id_of(piece)])
			if access.entrance_blocked:
				checked += 1
				for door: Dictionary in planned.outer_door_pieces():
					var tile: Vector2i = door[MapBuildingPlan.KEY_TILE]
					assert_true(building.is_edge_blocked(_slot(door)), "the blocked door of %s blocks" % planned.building_id())
					assert_false(building.try_set_door(world, "nobody", building.structure_id_at(_slot(door)), true).ok, "and cannot be opened")
					var inside: Vector3 = building.grid.tile_center(tile)
					var outside: Vector3 = building.grid.tile_center(tile + StructureGrid.SIDE_DIRECTIONS[int(door[MapBuildingPlan.KEY_ROTATION])])
					assert_ne(building.resolve_movement_step(kind, outside, inside), inside, "a zombie is stopped at the blocked door")
					assert_false(navigation.find_path(outside, inside).found, "and no path leads in")
				for index: int in range(CONTAINER_INDICES):
					assert_false(containers.has_source(MapBuildingPlan.container_source_key(ProceduralMapGenerator.MAP_ID, planned.building_id(), index)), "nothing is kept in %s" % planned.building_id())
			elif access.has_stair_pile():
				checked += 1
				for piece: Dictionary in access.pile_pieces:
					assert_true(building.is_edge_blocked(_slot(piece)), "the pile of %s blocks" % planned.building_id())
				var stair: Vector3 = building.grid.tile_center(access.stair_tile)
				for side: int in range(StructureGrid.ROTATION_COUNT):
					var from: Vector3 = building.grid.tile_center(access.stair_tile + StructureGrid.SIDE_DIRECTIONS[side])
					assert_ne(building.resolve_movement_step(kind, from, stair), stair, "nobody steps onto the blocked stairs of %s" % planned.building_id())
				var door: Dictionary = MapBuildingPlan.door_piece(planned.definition)
				var front: Vector2i = (door[MapBuildingPlan.KEY_TILE] as Vector2i) + StructureGrid.SIDE_DIRECTIONS[int(door[MapBuildingPlan.KEY_ROTATION])]
				assert_false(navigation.find_path(building.grid.tile_center(front), stair).found, "and no path leads there")
				for index: int in planned.placed_container_indices():
					assert_true(containers.has_source(MapBuildingPlan.container_source_key(ProceduralMapGenerator.MAP_ID, planned.building_id(), index)), "%s keeps its containers" % planned.building_id())
		assert_true(checked >= 2, "test setup: closed or piled buildings were built (%d)" % checked)
		assert_eq(map.refused_structures, 0, "no piece was refused")
		# The NPCs of the roster live in buildings that can be entered.
		var npcs: NpcService = world.get_system(NpcService.SYSTEM_ID) as NpcService
		var placed: int = 0
		for definition_id: String in config.npc_roster.npc_definition_ids:
			if npcs.seeded_npc_id(config.npc_roster.roster_id, definition_id).is_empty():
				continue
			placed += 1
			var home: ProceduralBuilding = generator.building_by_id(npcs.seeded_home(config.npc_roster.roster_id, definition_id))
			assert_not_null(home, "the home of %s" % definition_id)
			if home != null:
				assert_false(generator.is_entrance_blocked(home) or home.is_sealed(), "%s lives in a building that can be entered" % definition_id)
				assert_true(generator.enterable_levels_of(home) >= 1)
				var layout: NpcHomeLayout = NpcHomeLayout.of(home.definition)
				var stair: Vector2i = generator.access_of(home).stair_tile - home.definition.origin_tile
				assert_true(layout.home_offset != stair and layout.bed_offset != stair and layout.water_offset != stair, "and none of its spots is behind a pile")
		print("[busan] access, %d per 10000 closed: %d closed or piled buildings built, %d NPCs of the roster placed" % [blocked, checked, placed])
		assert_true(placed > 0, "NPCs live in the Busan world")


# ------------------------------------------------------------ the shipped packs

func test_every_tall_building_of_the_shipped_packs_is_closed_or_piled() -> void:
	if not FileAccess.file_exists(SHIPPED.path_join(BusanMapIndex.FILE_NAME)):
		print("[busan] SKIPPED: no shipped region index at %s" % SHIPPED)
		return
	var index: BusanMapIndex = BusanMapIndex.load_directory(SHIPPED)
	var ids: PackedStringArray = []
	for row: Dictionary in index.regions:
		ids.append(str(row[BusanMapIndex.KEY_ID]))
	var regions: BusanRegionSet = BusanRegionSet.open(index, ids)
	assert_eq(regions.error, "", "the shipped packs can be opened")
	if not regions.is_usable():
		return
	var busan: BusanMapSettings = BusanMapSettings.load_or_default()
	var generator: BusanMapGenerator = BusanMapGenerator.new(ProceduralMapSettings.load_or_null(), busan, regions, SEED, CELL_M, Vector2(-HALF_EXTENT_M, -HALF_EXTENT_M), Vector2(HALF_EXTENT_M, HALF_EXTENT_M), HALF_EXTENT_M, 1.0)
	for region: int in range(regions.size()):
		var pack: BusanMapPack = regions.packs[region]
		var totals: Dictionary = {"buildings": 0, "tall": 0, "closed": 0, "piled": 0, "no_stair_tile": 0, "homes": 0, "containers": 0}
		var open_levels: Dictionary = {}
		for cell: Vector2i in _cells_of(Rect2i(pack.cell_min, pack.cell_max - pack.cell_min + Vector2i.ONE)):
			for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
				var access: BusanBuildingAccess = generator.access_of(building)
				totals["buildings"] = int(totals["buildings"]) + 1
				totals["containers"] = int(totals["containers"]) + building.definition.containers.size()
				if NpcHomePicker.is_home(building):
					totals["homes"] = int(totals["homes"]) + 1
					if building.is_sealed():
						fail("%s: a closed building is offered as a home" % building.building_id())
				var expected: int = 0 if access.entrance_blocked else (building.definition.tile_count() - 1 if access.has_stair_pile() else building.definition.tile_count())
				if building.reached_tiles().size() != expected:
					fail("%s: %d tiles are walked to, expected %d" % [building.building_id(), building.reached_tiles().size(), expected])
				if not access.tall:
					if building.is_sealed() or not building.blocking_pieces.is_empty():
						fail("%s is not tall and is closed or piled" % building.building_id())
					continue
				totals["tall"] = int(totals["tall"]) + 1
				if access.shown_levels < busan.tall_building_levels_from:
					fail("%s is tall with %d storeys" % [building.building_id(), access.shown_levels])
				if access.entrance_blocked:
					totals["closed"] = int(totals["closed"]) + 1
				elif access.has_stair_pile():
					totals["piled"] = int(totals["piled"]) + 1
					open_levels[access.open_levels] = int(open_levels.get(access.open_levels, 0)) + 1
				else:
					totals["no_stair_tile"] = int(totals["no_stair_tile"]) + 1
		print("[busan] access in shipped region %s: %s, open storeys of the piled ones %s" % [pack.region_id, JSON.stringify(totals), JSON.stringify(open_levels)])
		assert_eq(int(totals["closed"]) + int(totals["piled"]) + int(totals["no_stair_tile"]), int(totals["tall"]))
		assert_eq(int(totals["no_stair_tile"]), 0, "%s: every tall building that can be entered has its stair tile" % pack.region_id)
		assert_true(int(totals["homes"]) > 0, "%s: buildings an NPC can live in remain" % pack.region_id)
