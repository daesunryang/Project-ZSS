extends TestCase
## busan-phase0: the real Busan map in a server world (ProceduralMapService
## with a BusanMapGenerator, notes/busan-phase0.md §3.3). Synthetic packs
## (BusanTestPacks), server rules only, a memory cell store, no nodes. Real
## files and a server restart: tests/integration/busan_map_persistence_test.gd.
## Behaviour under test:
##   - a new world is made as what the composition asks for; a Busan world
##     says so in its world document and to its clients; nothing is placed
##     when it is created, the hand-made start town never;
##   - new characters start on the pack's spawn tile; in a procedural world
##     where they always did;
##   - a building that crosses cell borders: whichever of its cells is
##     loaded first, every piece and every container stands exactly once; a
##     cell that is released and loaded again places nothing twice; a
##     half-built cell goes on where it stopped;
##   - the whole region builds without a refused piece; the wall of a
##     building stands on a step in the ground and the step stays when the
##     wall is taken away;
##   - movers cannot leave the baked area or walk into water; a path leads
##     from the spawn tile to a door;
##   - zombies are placed on ways; the NPCs of the roster live in generated
##     homes of the region.

const WORLD: String = "busan_service_world"
const TICK: float = 0.1
const NEVER: float = 1.0e9
const SEED: int = 20261130
const TILES: int = BusanTestPacks.TILES
const FLOORS: bool = false
const KIND_STRUCTURE: String = BuildingService.ENTITY_KIND_STRUCTURE
const KIND_CONTAINER: String = ContainerService.ENTITY_KIND_CONTAINER
const KIND_ZOMBIE: String = ZombieService.ENTITY_KIND_ZOMBIE
const DRAIN_TICKS: int = 5000
const HALF_BUILT_BUDGET: int = 7
const A_CELLS: Array[Vector2i] = [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)]


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

## The shipped composition with the synthetic Busan map, nothing that moves
## by itself, no generated zombies, cells released as soon as nobody wants
## them.
func _config(map_id: String = BusanMapSettings.MAP_ID_BUSAN, extra_regions: PackedStringArray = PackedStringArray()) -> CompositionConfig:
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
	config.busan_map = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	config.map_id = map_id
	config.map_region_ids = extra_regions
	return config


func _world(config: CompositionConfig = null) -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, config if config != null else _config())
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(WorldCellStore.new())
	if world.seed_new_world(DevWorldSeed.new()) != OK:
		fail("test setup: the world could not be seeded")
	return world


func _map(world: ServerWorld) -> ProceduralMapService:
	return world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService


func _generator(world: ServerWorld) -> BusanMapGenerator:
	return _map(world).generator() as BusanMapGenerator


func _building(world: ServerWorld) -> BuildingService:
	return world.get_system(BuildingService.SYSTEM_ID) as BuildingService


func _containers(world: ServerWorld) -> ContainerService:
	return world.get_system(ContainerService.SYSTEM_ID) as ContainerService


func _cells(world: ServerWorld) -> WorldCellService:
	return world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService


func _id(cell: Vector2i) -> String:
	return WorldCellGrid.id_of(cell)


## Brings a cell into memory and builds everything it places.
func _load(world: ServerWorld, cell: Vector2i) -> void:
	assert_true(_cells(world).load_cell_now(world, _id(cell)), "cell %s is loaded" % str(cell))
	assert_true(_map(world).finish_cell_now(world, _id(cell)), "cell %s is built" % str(cell))


func _release(world: ServerWorld, cell: Vector2i) -> void:
	assert_eq(_cells(world).release_cells_now(world, PackedStringArray([_id(cell)])), OK)
	assert_false(world.is_cell_loaded(_id(cell)), "cell %s left memory" % str(cell))


## "definition|x|z|rotation" of every structure of a cell, sorted.
func _standing(world: ServerWorld, cell: Vector2i) -> PackedStringArray:
	var rows: PackedStringArray = []
	for structure_id: String in world.cell_index.entities_in_cell(_id(cell), KIND_STRUCTURE):
		var structure: StructureInstance = _building(world).get_structure(structure_id)
		rows.append("%s|%d|%d|%d" % [structure.definition_id, structure.tile.x, structure.tile.y, structure.rotation])
	rows.sort()
	return rows


## The same for what the generator says the cell places.
func _planned(world: ServerWorld, cell: Vector2i) -> PackedStringArray:
	var rows: PackedStringArray = []
	for part: ProceduralBuilding in _generator(world).plan_cell(cell).placed_buildings():
		for piece: Dictionary in part.pieces(FLOORS):
			var tile: Vector2i = piece[MapBuildingPlan.KEY_TILE]
			rows.append("%s|%d|%d|%d" % [str(piece[MapBuildingPlan.KEY_DEFINITION_ID]), tile.x, tile.y, int(piece[MapBuildingPlan.KEY_ROTATION])])
	rows.sort()
	return rows


## The source keys of the containers the generator says the cell places.
func _planned_container_keys(world: ServerWorld, cell: Vector2i) -> PackedStringArray:
	var keys: PackedStringArray = []
	for part: ProceduralBuilding in _generator(world).plan_cell(cell).placed_buildings():
		for index: int in part.placed_container_indices():
			keys.append(MapBuildingPlan.container_source_key(ProceduralMapGenerator.MAP_ID, part.building_id(), index))
	keys.sort()
	return keys


func _building_at(world: ServerWorld, origin: Vector2i) -> ProceduralBuilding:
	var cell: Vector2i = BusanBuildingPart.cell_of_tile(origin, TILES)
	for building: ProceduralBuilding in _generator(world).plan_cell(cell).buildings:
		if building.definition.origin_tile == origin:
			return building
	fail("test setup: no building at %s" % str(origin))
	return null


func _whole_rows(building: ProceduralBuilding) -> PackedStringArray:
	var rows: PackedStringArray = []
	for piece: Dictionary in building.pieces(FLOORS):
		var tile: Vector2i = piece[MapBuildingPlan.KEY_TILE]
		rows.append("%s|%d|%d|%d" % [str(piece[MapBuildingPlan.KEY_DEFINITION_ID]), tile.x, tile.y, int(piece[MapBuildingPlan.KEY_ROTATION])])
	rows.sort()
	return rows


## How many of `wanted` (sorted rows) stand in the cells `cells`.
func _count_standing(world: ServerWorld, cells: Array[Vector2i], wanted: PackedStringArray) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	for row: String in wanted:
		counts[row] = 0
	for cell: Vector2i in cells:
		for row: String in _standing(world, cell):
			if counts.has(row):
				counts[row] += 1
	return counts


# ------------------------------------------------------------ what kind of map

func test_a_new_world_is_made_as_the_map_the_composition_asks_for() -> void:
	var world: ServerWorld = _world()
	var map: ProceduralMapService = _map(world)
	assert_eq(map.map_id(), BusanMapSettings.MAP_ID_BUSAN)
	assert_true(map.is_busan() and not map.has_hand_made_start())
	assert_true(map.generator() is BusanMapGenerator)
	assert_eq(map.regions().region_ids(), PackedStringArray([BusanTestPacks.REGION_A]), "the default region of the index")
	var document: Dictionary = map.to_world_document()
	assert_eq(document[ProceduralMapService.KEY_MAP_ID], BusanMapSettings.MAP_ID_BUSAN)
	assert_eq((document[ProceduralMapService.KEY_REGIONS] as Array).size(), 1)
	var saved: Dictionary = (document[ProceduralMapService.KEY_REGIONS] as Array)[0]
	assert_eq(saved[BusanRegionSet.KEY_ID], BusanTestPacks.REGION_A)
	assert_eq(saved[BusanRegionSet.KEY_CONTENT_VERSION], 1)
	assert_eq(saved[BusanRegionSet.KEY_SHA256], FileAccess.get_sha256(BusanTestPacks.standard_directory().path_join("test_a.lhmap")))
	assert_eq(document[ProceduralMapService.KEY_LEGACY_CELLS], [])
	var described: Dictionary = map.describe_for_clients()
	assert_eq(described.size(), ClientTerrain.FRAGMENT_KEY_COUNT)
	assert_eq(described[ProceduralMapService.KEY_MAP_ID], BusanMapSettings.MAP_ID_BUSAN)
	assert_eq(described[ProceduralMapService.KEY_REGIONS], map.regions().rows())
	assert_eq(described[ProceduralMapService.KEY_FINGERPRINT], map.generator().layout_fingerprint())
	assert_eq(ClientTerrain.fragment_error(ClientTerrain.describe(described)), "", "a fragment clients accept")
	# Nothing is placed when the world is made, and the start town never.
	assert_eq(map.structures_placed, 0)
	assert_eq(_building(world).structure_count(), 0, "no structure anywhere")
	assert_false((world.get_system(MapContentService.SYSTEM_ID) as MapContentService).is_seeded(), "the hand-made start town is not placed in a Busan world")
	# With the second region asked for.
	var wider: ServerWorld = _world(_config(BusanMapSettings.MAP_ID_BUSAN, PackedStringArray([BusanTestPacks.REGION_B])))
	assert_eq(_map(wider).regions().region_ids(), PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_B]))
	assert_eq((_map(wider).generator() as BusanMapGenerator).town_of(Vector2i(5, 2)), 1)
	# The settings alone can ask for it too.
	var by_settings: CompositionConfig = _config("")
	by_settings.busan_map.enabled = true
	assert_true(_map(_world(by_settings)).is_busan(), "busan_map.enabled decides when no map is named")


func test_a_procedural_world_stays_what_it_always_was() -> void:
	var config: CompositionConfig = _config(BusanMapSettings.MAP_ID_PROCEDURAL)
	assert_eq("\n".join(config.validate()), "")
	var world: ServerWorld = _world(config)
	var map: ProceduralMapService = _map(world)
	assert_eq(map.map_id(), BusanMapSettings.MAP_ID_PROCEDURAL)
	assert_false(map.generator() is BusanMapGenerator)
	assert_true(map.has_hand_made_start())
	assert_null(map.regions())
	assert_null(map.spawn_position_or_null())
	assert_eq(map.to_world_document()[ProceduralMapService.KEY_MAP_ID], BusanMapSettings.MAP_ID_PROCEDURAL)
	assert_false(map.to_world_document().has(ProceduralMapService.KEY_REGIONS))
	assert_eq(map.describe_for_clients()[ProceduralMapService.KEY_REGIONS], [])
	assert_true((world.get_system(MapContentService.SYSTEM_ID) as MapContentService).is_seeded(), "the hand-made start town stands")
	assert_eq(world.new_character_position(), world.gameplay.player_spawn_position, "new characters start where they always did")
	var player_id: String = world.join("procedural_player").player_id
	assert_eq(world.get_player(player_id).position, world.gameplay.player_spawn_position)
	# Without any Busan settings (the default of a composition): the same.
	var plain: CompositionConfig = _config("")
	plain.busan_map = null
	assert_eq("\n".join(plain.validate()), "")
	assert_eq(_map(_world(plain)).map_id(), BusanMapSettings.MAP_ID_PROCEDURAL)


func test_a_world_that_cannot_be_the_busan_map_is_not_made() -> void:
	var nowhere: CompositionConfig = _config()
	nowhere.busan_map = BusanTestPacks.settings("user://test_busan/no_such_directory")
	var world: ServerWorld = ServerComposition.create_world(WORLD, nowhere)
	_cells(world).set_store(WorldCellStore.new())
	assert_ne(world.seed_new_world(DevWorldSeed.new()), OK, "without region packs the world is not made")
	var unknown: CompositionConfig = _config(BusanMapSettings.MAP_ID_BUSAN, PackedStringArray(["no_such_region"]))
	var second: ServerWorld = ServerComposition.create_world(WORLD, unknown)
	_cells(second).set_store(WorldCellStore.new())
	assert_ne(second.seed_new_world(DevWorldSeed.new()), OK, "nor with a region the index does not name")
	# The composition says what is wrong before a world is tried.
	var bad_map: CompositionConfig = _config("atlantis")
	assert_contains("\n".join(bad_map.validate()), "unknown map")
	var bad_region: CompositionConfig = _config(BusanMapSettings.MAP_ID_BUSAN, PackedStringArray(["Not A Region"]))
	assert_contains("\n".join(bad_region.validate()), "no map region id")
	var no_archetypes: CompositionConfig = _config()
	no_archetypes.procedural_map = null
	assert_contains("\n".join(no_archetypes.validate()), "needs the procedural map settings")
	var bad_archetype: CompositionConfig = _config()
	bad_archetype.busan_map.house_archetypes = PackedStringArray(["no_such_archetype"])
	assert_contains("\n".join(bad_archetype.validate()), "unknown archetype")


func test_new_characters_start_on_the_spawn_tile_of_the_pack() -> void:
	var world: ServerWorld = _world()
	var spawn: Vector3 = Vector3(float(BusanTestPacks.A_SPAWN.x) + 0.5, 0.0, float(BusanTestPacks.A_SPAWN.y) + 0.5)
	assert_eq(_map(world).spawn_position_or_null(), spawn)
	assert_eq(world.new_character_position(), spawn)
	assert_eq(world.gameplay.player_spawn_position, Vector3.ZERO, "the shared settings are not touched")
	var player_id: String = world.join("busan_player").player_id
	assert_eq(world.get_player(player_id).position, spawn, "a new player starts on the street")
	assert_true(world.start_new_character(player_id).ok)
	assert_eq(world.get_player(player_id).position, spawn, "and so does its next character")
	assert_true(_generator(world).is_walkable_cell(world.cell_grid.cell_of(spawn)))


# ------------------------------------------------------------ placing

func test_a_building_across_a_cell_border_stands_once_whichever_cell_comes_first() -> void:
	var results: Array[PackedStringArray] = []
	for order: Array in [[Vector2i(2, 2), Vector2i(3, 2)], [Vector2i(3, 2), Vector2i(2, 2)]]:
		var world: ServerWorld = _world()
		var apartment: ProceduralBuilding = _building_at(world, Vector2i(140, 108))
		var wanted: PackedStringArray = _whole_rows(apartment)
		var cells: Array[Vector2i] = [Vector2i(2, 2), Vector2i(3, 2)]
		_load(world, order[0] as Vector2i)
		# One cell alone: its part stands, the rest of the building does not.
		var half: Dictionary[String, int] = _count_standing(world, cells, wanted)
		var standing: int = 0
		for row: String in half:
			assert_true(half[row] <= 1)
			standing += half[row]
		assert_true(standing > 0 and standing < wanted.size(), "after one cell a part of the building stands (%d of %d pieces)" % [standing, wanted.size()])
		assert_eq(_standing(world, order[0] as Vector2i), _planned(world, order[0] as Vector2i), "the first cell holds exactly what it places")
		_load(world, order[1] as Vector2i)
		for cell: Vector2i in cells:
			assert_eq(_standing(world, cell), _planned(world, cell), "cell %s holds exactly what it places" % str(cell))
		var whole: Dictionary[String, int] = _count_standing(world, cells, wanted)
		for row: String in whole:
			if whole[row] != 1:
				fail("piece %s stands %d times" % [row, whole[row]])
		# Its containers: each once, under the key of the whole building.
		var container_keys: PackedStringArray = []
		for index: int in range(apartment.definition.containers.size()):
			var key: String = MapBuildingPlan.container_source_key(ProceduralMapGenerator.MAP_ID, apartment.building_id(), index)
			container_keys.append(key)
			assert_false(_containers(world).container_id_of_source(key).is_empty(), "container %d of the building stands" % index)
		assert_true(container_keys.size() > 0, "test setup: the building has containers")
		assert_eq(_map(world).refused_structures, 0)
		assert_eq(_map(world).skipped_structures, 0)
		assert_eq(_map(world).skipped_containers, 0)
		# Released and loaded again, in the other order: nothing twice.
		var structures_before: int = _map(world).structures_placed
		var containers_before: int = _map(world).containers_placed
		_release(world, order[1] as Vector2i)
		_release(world, order[0] as Vector2i)
		_load(world, order[1] as Vector2i)
		_load(world, order[0] as Vector2i)
		assert_eq(_map(world).structures_placed, structures_before, "a cell that comes back places nothing")
		assert_eq(_map(world).containers_placed, containers_before)
		for cell: Vector2i in cells:
			assert_eq(_standing(world, cell), _planned(world, cell), "cell %s after it came back" % str(cell))
		var all: PackedStringArray = _standing(world, Vector2i(2, 2))
		all.append_array(_standing(world, Vector2i(3, 2)))
		results.append(all)
	assert_eq(results[0], results[1], "both orders end with the same structures")


func test_a_half_built_cell_goes_on_where_it_stopped() -> void:
	var config: CompositionConfig = _config()
	config.procedural_map.max_pieces_per_tick = HALF_BUILT_BUDGET
	var world: ServerWorld = _world(config)
	var cell: Vector2i = Vector2i(2, 2)
	var planned: PackedStringArray = _planned(world, cell)
	assert_true(_cells(world).load_cell_now(world, _id(cell)))
	world.step_systems(TICK)
	world.step_systems(TICK)
	var after_two: int = _standing(world, cell).size()
	assert_eq(after_two, 2 * HALF_BUILT_BUDGET, "the cell is built a few pieces per tick")
	assert_false(_map(world).is_cell_complete(_id(cell)))
	_release(world, cell)
	assert_true(_cells(world).load_cell_now(world, _id(cell)))
	assert_eq(_standing(world, cell).size(), after_two, "what stood comes back")
	world.step_systems(TICK)
	assert_eq(_standing(world, cell).size(), 3 * HALF_BUILT_BUDGET, "and the next pieces follow")
	assert_true(_map(world).finish_cell_now(world, _id(cell)))
	assert_eq(_standing(world, cell), planned, "the finished cell holds exactly what it places, nothing twice")
	assert_eq(_map(world).refused_structures + _map(world).skipped_structures, 0)
	# The neighbour that holds the other part of the crossing building.
	_load(world, Vector2i(3, 2))
	assert_eq(_standing(world, Vector2i(3, 2)), _planned(world, Vector2i(3, 2)))


func test_the_whole_region_builds_without_a_refused_piece() -> void:
	var config: CompositionConfig = _config()
	config.procedural_map.town_zombies_per_cell_max = 4
	config.procedural_map.town_zombie_percent = 100
	var world: ServerWorld = _world(config)
	var map: ProceduralMapService = _map(world)
	var generator: BusanMapGenerator = _generator(world)
	var pieces: int = 0
	var containers: int = 0
	var zombies: int = 0
	for cell: Vector2i in A_CELLS:
		_load(world, cell)
	for cell: Vector2i in A_CELLS:
		assert_eq(_standing(world, cell), _planned(world, cell), "cell %s" % str(cell))
		pieces += _planned(world, cell).size()
		var keys: PackedStringArray = _planned_container_keys(world, cell)
		containers += keys.size()
		for key: String in keys:
			var container_id: String = _containers(world).container_id_of_source(key)
			assert_false(container_id.is_empty(), "container %s stands" % key)
			if not container_id.is_empty():
				assert_eq(world.cell_index.cell_of(container_id), _id(cell), "in the cell that places it")
		assert_eq(world.cell_index.entities_in_cell(_id(cell), KIND_CONTAINER).size(), keys.size(), "cell %s holds its containers and no others" % str(cell))
		var planned_zombies: PackedVector3Array = generator.plan_cell(cell).zombie_positions
		zombies += planned_zombies.size()
		assert_eq(world.cell_index.entities_in_cell(_id(cell), KIND_ZOMBIE).size(), planned_zombies.size(), "cell %s holds its zombies" % str(cell))
		assert_true(map.is_cell_complete(_id(cell)))
	assert_eq(map.refused_structures, 0, "no piece is refused (a wall on a step in the ground is placed)")
	assert_eq(map.skipped_structures, 0)
	assert_eq(map.structures_placed, pieces)
	assert_eq(map.containers_placed, containers)
	assert_eq(map.zombies_placed, zombies)
	# BSN-20: no first zombie stands nearer than spawn_safe_radius_m to the
	# start, so a cell whose every free way tile is that near gets none.
	# The cells that keep a way tile farther away get theirs, all four.
	var start: Vector3 = generator.spawn_position()
	var safe_m: float = config.busan_map.spawn_safe_radius_m
	assert_true(safe_m > 0.0, "test setup: the rule of the start is on")
	var cells_with_far_ways: int = 0
	var cells_with_ways: int = 0
	for cell: Vector2i in A_CELLS:
		var ways: int = 0
		var far_ways: int = 0
		for z: int in range(cell.y * TILES, (cell.y + 1) * TILES):
			for x: int in range(cell.x * TILES, (cell.x + 1) * TILES):
				var way: Vector2i = Vector2i(x, z)
				var way_surface: int = generator.surface_at(way)
				if way_surface < BusanMapPack.SURFACE_ROAD_MAJOR or way_surface > BusanMapPack.SURFACE_FOOTPATH or BusanMapPack.water_of(BusanTestPacks.standard_tile(way)) != BusanMapPack.WATER_LAND or _building(world).is_static_tile(way):
					continue
				ways += 1
				if Vector2(float(x) - start.x, float(z) - start.z).length() >= safe_m + 1.0:
					far_ways += 1
		cells_with_ways += 1 if ways > 0 else 0
		cells_with_far_ways += 1 if far_ways > 0 else 0
		if ways > 0 and far_ways == 0:
			assert_eq(generator.plan_cell(cell).zombie_positions.size(), 0, "cell %s lies wholly near the start: no first zombie" % str(cell))
	print("[busan] first zombies: %d in %d cells with ways, %d of them with a way tile farther than %.0f m from the start" % [zombies, cells_with_ways, cells_with_far_ways, safe_m])
	assert_eq(cells_with_ways, 5, "test setup: five cells of the region have ways")
	assert_true(cells_with_far_ways >= 4, "test setup: cells with ways away from the start (%d)" % cells_with_far_ways)
	assert_true(cells_with_far_ways < cells_with_ways, "test setup: the start empties a cell (otherwise this checks nothing of BSN-20)")
	assert_true(zombies >= 4 * cells_with_far_ways, "the cells with ways away from the start got their zombies (%d)" % zombies)
	var zombie_service: ZombieService = world.get_system(ZombieService.SYSTEM_ID) as ZombieService
	for cell: Vector2i in A_CELLS:
		for zombie_id: String in world.cell_index.entities_in_cell(_id(cell), KIND_ZOMBIE):
			var tile: Vector2i = generator.tile_at(zombie_service.get_zombie(zombie_id).position)
			var surface: int = generator.surface_at(tile)
			assert_true(surface >= BusanMapPack.SURFACE_ROAD_MAJOR and surface <= BusanMapPack.SURFACE_FOOTPATH and not _building(world).is_static_tile(tile), "a zombie stands on a way tile (%s)" % str(tile))
			assert_true(zombie_service.get_zombie(zombie_id).position.distance_to(start) >= safe_m, "and not near the start (%s)" % str(tile))
	# Cells around the region hold nothing.
	for cell: Vector2i in [Vector2i(1, 2), Vector2i(5, 2), Vector2i(3, 1), Vector2i(3, 4), Vector2i(0, 0)]:
		assert_true(_cells(world).load_cell_now(world, _id(cell)))
		assert_true(map.is_cell_complete(_id(cell)))
		assert_eq(world.cell_index.entities_in_cell(_id(cell), KIND_STRUCTURE).size(), 0, "nothing stands in %s" % str(cell))
		assert_eq(world.cell_index.entities_in_cell(_id(cell), KIND_ZOMBIE).size(), 0)
	# The cell records name the Busan cell version, and no cell is a legacy cell.
	var record: Dictionary = map.to_cell_document(_id(Vector2i(2, 2)))
	assert_eq(record[ProceduralMapService.KEY_GENERATOR_VERSION], BusanMapGenerator.CELL_VERSION_BASE + 1)
	assert_eq(record[ProceduralMapService.KEY_COMPLETE], true)
	assert_true(map.to_cell_document(_id(Vector2i(1, 2))).is_empty(), "an empty cell leaves no record")
	_release(world, Vector2i(2, 2))
	_load(world, Vector2i(2, 2))
	assert_eq(map.legacy_cell_ids().size() + map.legacy_cell_ids(ProceduralMapGenerator.FIRST_TERRAIN_VERSION).size(), 0, "a cell of a Busan world never becomes a legacy cell")
	assert_true(_generator(world) == generator, "and the generator is not made again for it")


func test_a_wall_stands_on_a_step_and_the_step_stays_without_it() -> void:
	var world: ServerWorld = _world()
	var building: BuildingService = _building(world)
	_load(world, Vector2i(3, 3))
	# The house on the ramp: behind its back wall the ground is higher.
	var back: Vector3i = Vector3i(185, 168, StructureGrid.Layer.EDGE_LOW_Z)
	assert_true(building.is_static_edge(back), "the step in the ground is a static edge")
	assert_true(building.is_edge_blocked(back))
	var wall_id: String = ""
	for structure_id: String in world.cell_index.entities_in_cell(_id(Vector2i(3, 3)), KIND_STRUCTURE):
		var structure: StructureInstance = building.get_structure(structure_id)
		if structure.tile == Vector2i(185, 167) and structure.rotation == MapBuildingPlan.SIDE_HIGH_Z:
			wall_id = structure_id
	assert_false(wall_id.is_empty(), "the wall of the house stands on the step")
	assert_true(building.remove_structure(world, wall_id).ok)
	assert_true(building.is_edge_blocked(back), "without the wall the step still cannot be crossed")
	var inside: Vector3 = Vector3(185.5, 0.0, 167.5)
	assert_eq(building.resolve_movement_step(ZombieService.ENTITY_KIND_ZOMBIE, inside, inside + Vector3(0.0, 0.0, 1.0)).z < 168.0, true, "nobody steps up it")
	# A player may build there again; water stays unbuildable.
	assert_true(building.place_completed_structure(world, "dev_wall", Vector2i(185, 167), MapBuildingPlan.SIDE_HIGH_Z).ok, "a structure may stand on a step")
	_load(world, Vector2i(4, 2))
	assert_eq(building.place_completed_structure(world, "dev_wall", Vector2i(210, 110), MapBuildingPlan.SIDE_LOW_X).reason, BuildingService.REASON_TERRAIN, "not on the bank of the stream")
	_load(world, Vector2i(2, 2))
	assert_eq(building.place_completed_structure(world, "dev_wall", Vector2i(100, 110), MapBuildingPlan.SIDE_LOW_X).reason, BuildingService.REASON_TERRAIN, "not on the edge of the baked area")
	# The door of the house: open land in front of it.
	var house: ProceduralBuilding = _building_at(world, Vector2i(180, 160))
	var door: Dictionary = MapBuildingPlan.door_piece(house.definition)
	assert_false(building.is_static_edge(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, door[MapBuildingPlan.KEY_TILE] as Vector2i, int(door[MapBuildingPlan.KEY_ROTATION]))), "no step at the door")
	# Released cells take their edges back.
	_release(world, Vector2i(3, 3))
	assert_false(building.is_static_edge(back))


func test_movers_stay_in_the_baked_area_and_out_of_the_water() -> void:
	var world: ServerWorld = _world()
	var building: BuildingService = _building(world)
	var navigation: NavigationService = world.get_system(NavigationService.SYSTEM_ID) as NavigationService
	for cell: Vector2i in A_CELLS:
		_load(world, cell)
	var spawn: Vector3 = world.new_character_position()
	var kind: String = ZombieService.ENTITY_KIND_ZOMBIE
	# West along the street to the edge of the region (x = 100).
	var edge: Vector3 = Vector3(100.5, 0.0, 129.5)
	assert_eq(building.resolve_movement_step(kind, spawn, edge), edge, "the street is open as far as the region goes")
	assert_true(building.resolve_movement_step(kind, edge, Vector3(98.5, 0.0, 129.5)).x >= 100.0, "nobody walks out of the baked area")
	# East along the street: over the bridge, to the last tile of test_a.
	var east: Vector3 = Vector3(249.5, 0.0, 129.5)
	assert_eq(building.resolve_movement_step(kind, spawn, east), east, "the street crosses the stream on its bridge")
	assert_true(building.resolve_movement_step(kind, east, Vector3(251.5, 0.0, 129.5)).x < 250.0, "the next region is not in use: its border is closed")
	assert_true(building.resolve_movement_step(kind, Vector3(208.5, 0.0, 110.5), Vector3(214.5, 0.0, 110.5)).x < 210.0, "nobody walks through the stream")
	# A bounded path search from the spawn tile to the door of a building near it.
	var near: ProceduralBuilding = null
	for candidate: ProceduralBuilding in _generator(world).plan_cell(Vector2i(3, 2)).buildings:
		if Rect2i(152, 133, 20, 14).encloses(candidate.footprint()):
			near = candidate
	assert_not_null(near, "test setup: the lot south of the street holds a building")
	if near != null:
		var door: Dictionary = MapBuildingPlan.door_piece(near.definition)
		var front: Vector2i = (door[MapBuildingPlan.KEY_TILE] as Vector2i) + StructureGrid.SIDE_DIRECTIONS[int(door[MapBuildingPlan.KEY_ROTATION])]
		var path: GridPathResult = navigation.find_path(spawn, building.grid.tile_center(front))
		assert_true(path.found, "a zombie finds the way from the street to the door (%d nodes)" % path.expanded_nodes)
	assert_false(navigation.find_path(spawn, Vector3(150.5, 0.0, 98.5)).found, "no path leads out of the region")
	# With the next region in use the border is open.
	var wider: ServerWorld = _world(_config(BusanMapSettings.MAP_ID_BUSAN, PackedStringArray([BusanTestPacks.REGION_B])))
	_load(wider, Vector2i(4, 2))
	_load(wider, Vector2i(5, 2))
	assert_eq(_building(wider).resolve_movement_step(kind, east, Vector3(251.5, 0.0, 129.5)), Vector3(251.5, 0.0, 129.5), "the street runs on into the next region")


# ------------------------------------------------------------ NPCs

func test_the_npcs_of_the_roster_live_in_generated_homes_of_the_region() -> void:
	var config: CompositionConfig = _config(BusanMapSettings.MAP_ID_BUSAN, PackedStringArray([BusanTestPacks.REGION_B]))
	config.npc_roster = NpcRoster.load_or_null()
	assert_not_null(config.npc_roster, "test setup: the dev roster")
	assert_eq("\n".join(config.validate()), "")
	var world: ServerWorld = _world(config)
	var npcs: NpcService = world.get_system(NpcService.SYSTEM_ID) as NpcService
	var generator: BusanMapGenerator = _generator(world)
	var placed: int = 0
	var homes: Dictionary[String, bool] = {}
	for definition_id: String in config.npc_roster.npc_definition_ids:
		var npc_id: String = npcs.seeded_npc_id(config.npc_roster.roster_id, definition_id)
		if npc_id.is_empty():
			continue
		placed += 1
		var home_id: String = npcs.seeded_home(config.npc_roster.roster_id, definition_id)
		assert_false(home_id.is_empty(), "%s lives in a generated building" % definition_id)
		assert_false(homes.has(home_id), "one NPC per building")
		homes[home_id] = true
		var home: ProceduralBuilding = generator.building_by_id(home_id)
		assert_not_null(home, "its home %s is a building of the map" % home_id)
		if home != null:
			assert_true(generator.is_walkable_cell(home.cell), "in a region")
	print("[busan] NPCs of the dev roster placed in the synthetic regions: %d of %d" % [placed, config.npc_roster.npc_definition_ids.size()])
	assert_true(placed > 0, "NPCs live in the Busan world")
	assert_eq(npcs.seeded_npc_ids(config.npc_roster.roster_id).size(), placed, "nobody stands on the spots of the start town, which is not there")
	assert_false((world.get_system(MapContentService.SYSTEM_ID) as MapContentService).is_seeded(), "which is not placed")
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0)]:
		assert_eq(npcs.npc_ids_in_cell(_id(cell)).size(), 0, "nobody at the origin")


# ------------------------------------------------------------ cells near a player (2026-12-04, BSN-25)

## With cells read on workers (a real server), the cells around a player
## who joins come in one per tick and each is built in the tick it comes
## in: no tick builds more than one cell, and nothing is left to finish in
## the tick they all become active.
func test_the_cells_around_a_joining_player_are_built_one_a_tick() -> void:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config())
	var cells: WorldCellService = _cells(world)
	cells.set_store(WorldCellStore.new())
	cells.set_background_loading(true)
	assert_eq(world.seed_new_world(DevWorldSeed.new()), OK)
	var map: ProceduralMapService = _map(world)
	var player_id: String = world.join("busan_joiner").player_id
	var most_in_a_tick: int = map.cells_built_ahead + map.cells_finished_at_once
	assert_true(most_in_a_tick <= 1, "the join itself builds the player's own cell at most")
	var ticks: int = 0
	while cells.is_player_arriving(player_id) or cells.pending_load_count() > 0:
		var before: int = map.cells_built_ahead + map.cells_finished_at_once
		for frame: int in range(600):
			if cells.ready_load_count() == cells.pending_load_count():
				break
			await tree.process_frame
		world.step_systems(TICK)
		most_in_a_tick = maxi(most_in_a_tick, map.cells_built_ahead + map.cells_finished_at_once - before)
		ticks += 1
		if ticks > 200:
			fail("the cells around the player never came in")
			return
	assert_eq(most_in_a_tick, 1, "one cell is built whole in a tick, never more")
	assert_eq(map.cells_finished_at_once, 0, "nothing was left to finish when the cells became active")
	assert_true(map.cells_built_ahead >= 2, "the cells next to the player were built as they came in (%d)" % map.cells_built_ahead)
	var own: Vector2i = world.cell_grid.cell_of(world.get_player(player_id).position)
	for cell: Vector2i in A_CELLS:
		if WorldCellGrid.distance(cell, own) <= 1:
			assert_true(map.is_cell_complete(_id(cell)) or map.is_cell_waiting_for_zombies(_id(cell)), "cell %s next to the player is built" % str(cell))
			assert_eq(_standing(world, cell), _planned(world, cell), "cell %s holds exactly what it places" % str(cell))
	assert_eq(map.refused_structures, 0)


## A procedural world is built as before: a cell that comes in near a player
## waits for the tick it becomes active.
func test_a_procedural_world_builds_no_cell_ahead() -> void:
	var world: ServerWorld = _world(_config(BusanMapSettings.MAP_ID_PROCEDURAL))
	world.join("procedural_joiner")
	for tick: int in range(5):
		world.step_systems(TICK)
	assert_eq(_map(world).cells_built_ahead, 0)
