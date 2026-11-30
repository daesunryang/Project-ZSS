extends TestCase
## busan-phase0: the real Busan map through WorldPersistence and real files
## (notes/busan-phase0.md §3.1): save -> process "restart" (a brand-new
## world object from disk) -> restore. Synthetic packs (BusanTestPacks).
##   - a Busan world comes back as a Busan world with the same regions, its
##     built cells exactly as they were, nothing placed twice;
##   - a region is added: every cell and record of the first region stays
##     as it is, the cells of the new region are generated when they are
##     first loaded, the border between the two opens, the world document
##     lists both from then on (also when a later start asks for less);
##   - a world whose region pack changed (another sha256), or is gone, does
##     not start;
##   - the saved kind of map wins: a procedural world started as Busan
##     stays procedural, a Busan world started as procedural stays Busan;
##   - cells of a Busan world never become legacy cells.

const WORLD: String = "busan_persist_world"
const NEVER: float = 1.0e9
const SEED: int = 20261130
const TILES: int = BusanTestPacks.TILES
const FLOORS: bool = false
const KIND_STRUCTURE: String = BuildingService.ENTITY_KIND_STRUCTURE
const KIND_CONTAINER: String = ContainerService.ENTITY_KIND_CONTAINER
const A_CELLS: Array[Vector2i] = [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)]
const B_CELLS: Array[Vector2i] = [Vector2i(5, 2), Vector2i(6, 2), Vector2i(5, 3), Vector2i(6, 3)]
const CHANGED_DIRECTORY: String = "user://test_busan/persist_changed"

var _root: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	_root = "user://test_saves/busan_persist_%d" % Time.get_ticks_usec()


func after_each() -> void:
	SaveService.remove_tree(_root)
	BusanTestPacks.remove(CHANGED_DIRECTORY)
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _config(map_id: String = BusanMapSettings.MAP_ID_BUSAN, extra_regions: PackedStringArray = PackedStringArray(), directory: String = "") -> CompositionConfig:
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
	config.busan_map = BusanTestPacks.settings(directory if not directory.is_empty() else BusanTestPacks.standard_directory())
	config.map_id = map_id
	config.map_region_ids = extra_regions
	return config


func _start(config: CompositionConfig) -> ServerWorld:
	return WorldPersistence.new(SaveService.new(_root), config).load_or_create(WORLD)


func _save(world: ServerWorld) -> void:
	assert_eq(_cells(world).get_store().save_cells(world, PackedStringArray()), OK, "the world is saved")


func _map(world: ServerWorld) -> ProceduralMapService:
	return world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService


func _building(world: ServerWorld) -> BuildingService:
	return world.get_system(BuildingService.SYSTEM_ID) as BuildingService


func _cells(world: ServerWorld) -> WorldCellService:
	return world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService


func _id(cell: Vector2i) -> String:
	return WorldCellGrid.id_of(cell)


func _load(world: ServerWorld, cell: Vector2i) -> void:
	assert_true(_cells(world).load_cell_now(world, _id(cell)), "cell %s is loaded" % str(cell))
	assert_true(_map(world).finish_cell_now(world, _id(cell)), "cell %s is built" % str(cell))


## "structure id|definition|x|z|rotation" of every structure of a cell,
## sorted: the same ids mean the very same entities.
func _entities(world: ServerWorld, cell: Vector2i) -> PackedStringArray:
	var rows: PackedStringArray = []
	for structure_id: String in world.cell_index.entities_in_cell(_id(cell), KIND_STRUCTURE):
		var structure: StructureInstance = _building(world).get_structure(structure_id)
		rows.append("%s|%s|%d|%d|%d" % [structure_id, structure.definition_id, structure.tile.x, structure.tile.y, structure.rotation])
	for container_id: String in world.cell_index.entities_in_cell(_id(cell), KIND_CONTAINER):
		rows.append("container|%s" % container_id)
	rows.sort()
	return rows


func _planned_count(world: ServerWorld, cell: Vector2i) -> int:
	var count: int = 0
	for part: ProceduralBuilding in _map(world).generator().plan_cell(cell).placed_buildings():
		count += part.pieces(FLOORS).size()
	return count


func _region_ids(document: Dictionary) -> PackedStringArray:
	var ids: PackedStringArray = []
	for row: Dictionary in (document.get(ProceduralMapService.KEY_REGIONS, []) as Array):
		ids.append(str(row[BusanRegionSet.KEY_ID]))
	return ids


func _border() -> Vector3i:
	return Vector3i(250, 129, StructureGrid.Layer.EDGE_LOW_X)


# ------------------------------------------------------------ tests

func test_a_busan_world_comes_back_as_it_was() -> void:
	var world: ServerWorld = _start(_config())
	assert_not_null(world)
	assert_true(_map(world).is_busan())
	var seed_before: int = _map(world).world_seed()
	var fingerprint: String = _map(world).generator().layout_fingerprint()
	for cell: Vector2i in [Vector2i(2, 2), Vector2i(3, 2)]:
		_load(world, cell)
	var before: Dictionary = {}
	for cell: Vector2i in [Vector2i(2, 2), Vector2i(3, 2)]:
		before[cell] = _entities(world, cell)
		assert_true((before[cell] as PackedStringArray).size() > 0, "test setup: cell %s holds structures" % str(cell))
	var player_position: Vector3 = world.join("busan_persist_player").position
	_save(world)
	var again: ServerWorld = _start(_config())
	assert_not_null(again, "the saved Busan world starts again")
	if again == null:
		return
	var map: ProceduralMapService = _map(again)
	assert_true(map.is_busan() and map.generator() is BusanMapGenerator)
	assert_eq(map.world_seed(), seed_before)
	assert_eq(map.generator().layout_fingerprint(), fingerprint, "the same map")
	assert_eq(_region_ids(map.to_world_document()), PackedStringArray([BusanTestPacks.REGION_A]))
	for cell: Vector2i in [Vector2i(2, 2), Vector2i(3, 2)]:
		assert_true(_cells(again).load_cell_now(again, _id(cell)))
		assert_true(map.is_cell_complete(_id(cell)), "a built cell is complete when it comes back")
		assert_eq(_entities(again, cell), before[cell], "cell %s holds the very same structures and containers" % str(cell))
	assert_eq(map.structures_placed, 0, "nothing is placed again")
	assert_eq(map.containers_placed, 0)
	assert_eq(again.get_player(again.join("busan_persist_player").player_id).position, player_position, "the player is where it was: on the spawn tile of the pack")
	assert_eq(map.legacy_cell_ids().size() + map.legacy_cell_ids(ProceduralMapGenerator.FIRST_TERRAIN_VERSION).size(), 0, "saved cells of a Busan world are no legacy cells")
	assert_false((again.get_system(MapContentService.SYSTEM_ID) as MapContentService).is_seeded(), "the start town is not placed in a Busan world that is started again")
	assert_eq(_building(again).structure_ids_in_cell(again, _id(Vector2i(0, 0))).size(), 0)


func test_a_region_is_added_to_a_saved_world() -> void:
	var world: ServerWorld = _start(_config())
	for cell: Vector2i in A_CELLS:
		_load(world, cell)
	var before: Dictionary = {}
	for cell: Vector2i in A_CELLS:
		before[cell] = _entities(world, cell)
	assert_true(_building(world).is_edge_blocked(_border()), "the east border of the first region is closed")
	var seed_before: int = _map(world).world_seed()
	_save(world)
	# The next start uses region test_b as well.
	var wider: ServerWorld = _start(_config(BusanMapSettings.MAP_ID_BUSAN, PackedStringArray([BusanTestPacks.REGION_B])))
	assert_not_null(wider, "the world starts with one region more")
	if wider == null:
		return
	var map: ProceduralMapService = _map(wider)
	assert_eq(map.world_seed(), seed_before)
	assert_eq(map.regions().region_ids(), PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_B]), "the saved region first, the new one behind it")
	assert_eq(_region_ids(map.to_world_document()), PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_B]), "the world document lists both now")
	for cell: Vector2i in A_CELLS:
		assert_true(_cells(wider).load_cell_now(wider, _id(cell)))
		assert_true(map.is_cell_complete(_id(cell)))
		assert_eq(_entities(wider, cell), before[cell], "cell %s of the first region is exactly what it was" % str(cell))
	assert_eq(map.structures_placed, 0, "nothing of the first region is placed again")
	# The new region is generated when its cells are first loaded.
	var new_pieces: int = 0
	for cell: Vector2i in B_CELLS:
		_load(wider, cell)
		assert_eq(wider.cell_index.entities_in_cell(_id(cell), KIND_STRUCTURE).size(), _planned_count(wider, cell), "cell %s of the new region holds what it places" % str(cell))
		new_pieces += _planned_count(wider, cell)
	assert_true(new_pieces > 0, "the new region has buildings")
	assert_eq(map.structures_placed, new_pieces)
	assert_eq(map.refused_structures, 0)
	# The border between the regions is open now; the far edge is closed.
	assert_false(_building(wider).is_edge_blocked(_border()), "the border to the new region is open")
	var from: Vector3 = Vector3(249.5, 0.0, 129.5)
	var to: Vector3 = Vector3(251.5, 0.0, 129.5)
	assert_eq(_building(wider).resolve_movement_step(ZombieService.ENTITY_KIND_ZOMBIE, from, to), to, "the street runs on")
	assert_true(_building(wider).is_edge_blocked(Vector3i(350, 129, StructureGrid.Layer.EDGE_LOW_X)))
	var b_before: PackedStringArray = _entities(wider, Vector2i(5, 2))
	_save(wider)
	# A later start that does not ask for test_b any more: the world keeps it.
	var later: ServerWorld = _start(_config())
	assert_not_null(later, "the world starts without the option")
	if later == null:
		return
	assert_eq(_map(later).regions().region_ids(), PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_B]), "a region a world uses stays in use")
	assert_true(_cells(later).load_cell_now(later, _id(Vector2i(5, 2))))
	assert_eq(_entities(later, Vector2i(5, 2)), b_before)
	assert_true(_cells(later).load_cell_now(later, _id(Vector2i(4, 2))))
	assert_eq(_entities(later, Vector2i(4, 2)), before[Vector2i(4, 2)])
	assert_eq(_map(later).structures_placed, 0)


func test_a_world_whose_region_pack_changed_does_not_start() -> void:
	var world: ServerWorld = _start(_config())
	_load(world, Vector2i(2, 2))
	_save(world)
	# The same region id and content version, another file.
	var changed: Dictionary = BusanTestPacks.standard_spec_a()
	(changed[BusanTestPacks.KEY_LOTS] as Array).append([110, 180, 8, 8, 0, 0])
	assert_eq(BusanTestPacks.write_world(CHANGED_DIRECTORY, [changed, BusanTestPacks.standard_spec_b()], PackedStringArray([BusanTestPacks.REGION_A])), OK)
	var logged: int = GameLogger.captured_lines().size()
	assert_null(_start(_config(BusanMapSettings.MAP_ID_BUSAN, PackedStringArray(), CHANGED_DIRECTORY)), "a world is not started with another pack than it was made with")
	var lines: String = "\n".join(GameLogger.captured_lines().slice(logged))
	assert_contains(lines, "is not the one this world was made with", "and the log says which region changed")
	assert_contains(lines, BusanTestPacks.REGION_A)
	# The region is gone from the index.
	assert_eq(BusanTestPacks.write_world(CHANGED_DIRECTORY, [BusanTestPacks.standard_spec_b()], PackedStringArray([BusanTestPacks.REGION_B])), OK)
	logged = GameLogger.captured_lines().size()
	assert_null(_start(_config(BusanMapSettings.MAP_ID_BUSAN, PackedStringArray(), CHANGED_DIRECTORY)), "nor without the region")
	assert_contains("\n".join(GameLogger.captured_lines().slice(logged)), "not in the index")
	# No packs at all on this server.
	logged = GameLogger.captured_lines().size()
	assert_null(_start(_config(BusanMapSettings.MAP_ID_BUSAN, PackedStringArray(), "user://test_busan/no_such_directory")))
	assert_contains("\n".join(GameLogger.captured_lines().slice(logged)), "cannot be opened")
	var no_settings: CompositionConfig = _config(BusanMapSettings.MAP_ID_PROCEDURAL)
	no_settings.busan_map = null
	assert_null(_start(no_settings), "a Busan world does not start on a server without Busan settings")
	# With the packs it was made with it still starts: nothing was harmed.
	var again: ServerWorld = _start(_config())
	assert_not_null(again, "the save itself is untouched")
	if again != null:
		assert_true(_cells(again).load_cell_now(again, _id(Vector2i(2, 2))))
		assert_true(_map(again).is_cell_complete(_id(Vector2i(2, 2))))


func test_a_world_keeps_the_kind_of_map_it_was_made_as() -> void:
	# A procedural world, started again with --map=busan_namgu.
	var procedural: ServerWorld = _start(_config(BusanMapSettings.MAP_ID_PROCEDURAL))
	assert_false(_map(procedural).is_busan())
	var fingerprint: String = _map(procedural).generator().layout_fingerprint()
	assert_eq(_map(procedural).to_world_document()[ProceduralMapService.KEY_MAP_ID], BusanMapSettings.MAP_ID_PROCEDURAL)
	_save(procedural)
	var still_procedural: ServerWorld = _start(_config(BusanMapSettings.MAP_ID_BUSAN, PackedStringArray([BusanTestPacks.REGION_B])))
	assert_not_null(still_procedural)
	if still_procedural != null:
		var map: ProceduralMapService = _map(still_procedural)
		assert_eq(map.map_id(), BusanMapSettings.MAP_ID_PROCEDURAL, "a procedural world never becomes Busan")
		assert_false(map.generator() is BusanMapGenerator)
		assert_eq(map.generator().layout_fingerprint(), fingerprint)
		assert_null(map.spawn_position_or_null())
		assert_eq(still_procedural.new_character_position(), still_procedural.gameplay.player_spawn_position)
		assert_true((still_procedural.get_system(MapContentService.SYSTEM_ID) as MapContentService).is_seeded(), "its start town stands")
		assert_false(map.to_world_document().has(ProceduralMapService.KEY_REGIONS))
	SaveService.remove_tree(_root)
	# A Busan world, started again as procedural.
	var busan: ServerWorld = _start(_config())
	_load(busan, Vector2i(2, 2))
	var before: PackedStringArray = _entities(busan, Vector2i(2, 2))
	_save(busan)
	var still_busan: ServerWorld = _start(_config(BusanMapSettings.MAP_ID_PROCEDURAL))
	assert_not_null(still_busan)
	if still_busan != null:
		assert_true(_map(still_busan).is_busan(), "a Busan world never becomes procedural")
		assert_true(_map(still_busan).generator() is BusanMapGenerator)
		assert_true(_cells(still_busan).load_cell_now(still_busan, _id(Vector2i(2, 2))))
		assert_eq(_entities(still_busan, Vector2i(2, 2)), before)
		assert_false((still_busan.get_system(MapContentService.SYSTEM_ID) as MapContentService).is_seeded(), "and gets no start town")
		assert_eq(still_busan.new_character_position(), Vector3(float(BusanTestPacks.A_SPAWN.x) + 0.5, 0.0, float(BusanTestPacks.A_SPAWN.y) + 0.5))


func test_a_save_from_before_the_map_kind_was_saved_is_a_procedural_world() -> void:
	var world: ServerWorld = _start(_config(BusanMapSettings.MAP_ID_PROCEDURAL))
	_save(world)
	# What an older build wrote: no map_id in the document.
	var document: Dictionary = _map(world).to_world_document()
	document.erase(ProceduralMapService.KEY_MAP_ID)
	var fresh: ServerWorld = ServerComposition.create_world(WORLD, _config(BusanMapSettings.MAP_ID_BUSAN))
	assert_eq("\n".join(_map(fresh).restore_world_document(document)), "")
	assert_eq(_map(fresh).map_id(), BusanMapSettings.MAP_ID_PROCEDURAL, "a document without map_id is a procedural world")
	assert_false(_map(fresh).generator() is BusanMapGenerator)
	# Documents that name nonsense are refused.
	var unknown: Dictionary = _map(world).to_world_document()
	unknown[ProceduralMapService.KEY_MAP_ID] = "atlantis"
	assert_contains("\n".join(_map(ServerComposition.create_world(WORLD, _config())).restore_world_document(unknown)), "unknown map_id")
	var busan: Dictionary = _map(world).to_world_document()
	busan[ProceduralMapService.KEY_MAP_ID] = BusanMapSettings.MAP_ID_BUSAN
	assert_contains("\n".join(_map(ServerComposition.create_world(WORLD, _config())).restore_world_document(busan)), "regions must list")
	busan[ProceduralMapService.KEY_REGIONS] = [{"id": BusanTestPacks.REGION_A, "content_version": 1}]
	assert_contains("\n".join(_map(ServerComposition.create_world(WORLD, _config())).restore_world_document(busan)), "needs id, content_version and sha256")
	busan[ProceduralMapService.KEY_REGIONS] = [{"id": BusanTestPacks.REGION_A, "content_version": 2, "sha256": FileAccess.get_sha256(BusanTestPacks.standard_directory().path_join("test_a.lhmap"))}]
	assert_contains("\n".join(_map(ServerComposition.create_world(WORLD, _config())).restore_world_document(busan)), "is not the one this world was made with", "another content version")
