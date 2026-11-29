extends TestCase
## F-35 (docs/09 §15.3.3): the 8 km world of generator version 3 in a
## world. A player far beyond the old 4 km edge walks to the new edge and
## the cells around it are built; a villa block and a trailer park stand
## exactly as planned, and a house whose footprint has a cut-out is walled
## along the cut and has nothing on it; a world made by generator version 2
## (alone, or after one made by version 1) keeps its explored cells exactly
## as they are and gets the new map everywhere else; the NPCs of the roster
## find homes of every kind, and their searches and moves list the
## buildings of the new districts. Server rules only, a memory cell store,
## no nodes. The pure generator: procedural_map_housing_test.gd. Real files
## and the cell grid that grows:
## tests/integration/procedural_map_persistence_test.gd.

const WORLD: String = "procedural_wide_world"
const TICK: float = 0.1
const NEVER: float = 1.0e9
## The shipped setting: generated buildings get no floor pieces.
const FLOORS: bool = false
const SEED: int = 20261123
const CELL_M: float = 50.0
const MODULE_M: float = 1.0
## The shipped world, and the square generator versions 1 and 2 laid out.
const HALF_M: float = 4000.0
const OLD_HALF_M: float = 2000.0
const OLD_MAX_CELL: int = 39
const VERSION_1: int = ProceduralMapGenerator.FIRST_VERSION
const VERSION_2: int = ProceduralMapGenerator.FIRST_TERRAIN_VERSION
const VERSION_3: int = ProceduralMapGenerator.GENERATOR_VERSION
const KIND_STRUCTURE: String = BuildingService.ENTITY_KIND_STRUCTURE
const KIND_CONTAINER: String = ContainerService.ENTITY_KIND_CONTAINER
const DRAIN_TICKS: int = 8000
## Pieces per tick of the old worlds: some cells are released half-built.
const HALF_BUILT_BUDGET: int = 7
const ROSTER_ID: String = "dev_npc_roster"
const ROSTER_SIZE: int = 10
const HOME_TYPES: PackedStringArray = ["house", "villa", "trailer", "apartment", "cabin"]
const NO_HOME_TYPES: PackedStringArray = ["garage", "shed", "workshop"]


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

## The shipped composition and generated map, nothing that moves by itself,
## no generated zombies, cells released as soon as nobody wants them.
func _config() -> CompositionConfig:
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
	config.procedural_map = (ProceduralMapSettings.load_or_null() as ProceduralMapSettings).duplicate(true) as ProceduralMapSettings
	config.procedural_map.world_seed = SEED
	config.procedural_map.town_zombies_per_cell_max = 0
	config.procedural_map.roadside_zombie_percent = 0
	config.procedural_map.wild_zombie_per_10000 = 0
	return config


func _world(config: CompositionConfig = null, store: WorldCellStore = WorldCellStore.new(), seed_it: bool = true) -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, config if config != null else _config())
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(store)
	if seed_it and world.seed_new_world(DevWorldSeed.new()) != OK:
		fail("test setup: the world could not be seeded")
	return world


func _map(world: ServerWorld) -> ProceduralMapService:
	return world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService


func _building(world: ServerWorld) -> BuildingService:
	return world.get_system(BuildingService.SYSTEM_ID) as BuildingService


func _containers(world: ServerWorld) -> ContainerService:
	return world.get_system(ContainerService.SYSTEM_ID) as ContainerService


func _cells(world: ServerWorld) -> WorldCellService:
	return world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService


## A generator as generator version 2 was: the old square, `legacy` of it
## planned as version 1.
func _version_2_generator(settings: ProceduralMapSettings, legacy: Dictionary = {}) -> ProceduralMapGenerator:
	return ProceduralMapGenerator.new(settings, SEED, CELL_M, Vector2(-OLD_HALF_M, -OLD_HALF_M), Vector2(OLD_HALF_M, OLD_HALF_M), OLD_HALF_M, MODULE_M, legacy, VERSION_2)


## A position in the street at a cell corner (nothing is ever built there).
func _corner_position(corner: Vector2i) -> Vector3:
	return Vector3(float(corner.x) * CELL_M + 0.5, 0.0, float(corner.y) * CELL_M + 0.5)


func _center(tile: Vector2i) -> Vector3:
	return Vector3(float(tile.x) + 0.5, 0.0, float(tile.y) + 0.5)


func _drain(world: ServerWorld) -> void:
	for _tick: int in range(DRAIN_TICKS):
		if _map(world).pending_cell_count() == 0:
			return
		world.step_systems(TICK)
	fail("the generated cells were not finished in %d ticks" % DRAIN_TICKS)


## Puts the player there: the cells left behind are released, the cells
## around the new place come into memory and are built.
func _arrive(world: ServerWorld, player_id: String, position: Vector3) -> void:
	world.get_player(player_id).position = position
	_cells(world).refresh(world)
	world.step_systems(TICK)
	_cells(world).refresh(world)
	_drain(world)


## "definition|x|z|rotation" of every structure of a cell, sorted.
func _pieces_in_cell(world: ServerWorld, cell_id: String) -> PackedStringArray:
	var rows: PackedStringArray = []
	for structure_id: String in world.cell_index.entities_in_cell(cell_id, KIND_STRUCTURE):
		var structure: StructureInstance = _building(world).get_structure(structure_id)
		rows.append("%s|%d|%d|%d" % [structure.definition_id, structure.tile.x, structure.tile.y, structure.rotation])
	rows.sort()
	return rows


## The same for what a generator plans for the cell.
func _planned_pieces(generator: ProceduralMapGenerator, cell: Vector2i) -> PackedStringArray:
	var rows: PackedStringArray = []
	for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
		for piece: Dictionary in building.pieces(FLOORS):
			var tile: Vector2i = piece[MapBuildingPlan.KEY_TILE]
			rows.append("%s|%d|%d|%d" % [str(piece[MapBuildingPlan.KEY_DEFINITION_ID]), tile.x, tile.y, int(piece[MapBuildingPlan.KEY_ROTATION])])
	rows.sort()
	return rows


## Structure pieces and containers the generator plans for the loaded cells.
func _planned_totals(world: ServerWorld) -> Vector2i:
	var totals: Vector2i = Vector2i.ZERO
	for cell_id: String in _cells(world).loaded_cell_ids():
		var plan: ProceduralCellPlan = _map(world).generator().plan_cell(WorldCellGrid.parse_id(cell_id) as Vector2i)
		totals += Vector2i(plan.piece_count(FLOORS), plan.container_count())
	return totals


## What is in memory is what the generator plans for the cells in memory,
## and nothing was left out or refused on the way.
func _assert_built_as_planned(world: ServerWorld, what: String) -> Vector2i:
	var map: ProceduralMapService = _map(world)
	var planned: Vector2i = _planned_totals(world)
	assert_eq(_building(world).structure_count(), planned.x, "%s: every planned piece stands" % what)
	assert_eq(_containers(world).container_count(), planned.y, "%s: and every planned container" % what)
	assert_eq(map.refused_structures, 0, "%s: no piece was refused" % what)
	assert_eq(map.skipped_structures + map.skipped_containers, 0, "%s: nothing was left out" % what)
	return planned


## The cells of a town (a square around its crossing that holds its disc).
func _town_cells(generator: ProceduralMapGenerator, town: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var corner: Vector2i = town[ProceduralMapGenerator.KEY_TOWN_CORNER]
	var reach: int = ceili(float(town[ProceduralMapGenerator.KEY_TOWN_RADIUS_M]) / CELL_M)
	for x: int in range(corner.x - reach, corner.x + reach):
		for z: int in range(corner.y - reach, corner.y + reach):
			if generator.town_of(Vector2i(x, z)) == int(town[ProceduralMapGenerator.KEY_TOWN_INDEX]):
				cells.append(Vector2i(x, z))
	return cells


## The first town whose crossing lies outside the old square ({} = none).
func _outer_town(generator: ProceduralMapGenerator) -> Dictionary:
	for town: Dictionary in generator.towns():
		var corner: Vector2i = town[ProceduralMapGenerator.KEY_TOWN_CORNER]
		if maxi(absi(corner.x), absi(corner.y)) > OLD_MAX_CELL + 1:
			return town
	return {}


## The first cell of a district (towns in their order) whose plan holds a
## building of `building_type`; Vector2i.MAX when there is none.
func _district_cell(generator: ProceduralMapGenerator, district: int, building_type: String) -> Vector2i:
	for town: Dictionary in generator.towns():
		for cell: Vector2i in _town_cells(generator, town):
			if generator.district_of(cell) != district:
				continue
			for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
				if building.definition.building_type == building_type:
					return cell
	return Vector2i.MAX


## The first building of the towns whose footprint has a cut-out (null =
## none).
func _cut_out_building(generator: ProceduralMapGenerator) -> ProceduralBuilding:
	for town: Dictionary in generator.towns():
		for cell: Vector2i in _town_cells(generator, town):
			if generator.district_of(cell) != ProceduralMapGenerator.District.DETACHED and generator.district_of(cell) != ProceduralMapGenerator.District.VILLA:
				continue
			for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
				if not building.definition.cut_rects.is_empty():
					return building
	return null


## The first building of each wanted type: the forests (cabins), then the
## towns in their order. {building_type: ProceduralBuilding}.
func _first_of_types(generator: ProceduralMapGenerator, wanted: PackedStringArray) -> Dictionary:
	var found: Dictionary = {}
	for forest: Dictionary in generator.forests():
		if found.has("cabin") or not wanted.has("cabin"):
			break
		var corner: Vector2i = forest[ProceduralMapGenerator.KEY_FOREST_CORNER]
		var reach: int = ceili(float(forest[ProceduralMapGenerator.KEY_FOREST_RADIUS_M]) / CELL_M)
		for x: int in range(corner.x - reach, corner.x + reach):
			for z: int in range(corner.y - reach, corner.y + reach):
				_note_types(generator, Vector2i(x, z), wanted, found)
	for town: Dictionary in generator.towns():
		for cell: Vector2i in _town_cells(generator, town):
			if found.size() >= wanted.size():
				return found
			_note_types(generator, cell, wanted, found)
	return found


func _note_types(generator: ProceduralMapGenerator, cell: Vector2i, wanted: PackedStringArray, found: Dictionary) -> void:
	for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
		var building_type: String = building.definition.building_type
		if wanted.has(building_type) and not found.has(building_type):
			found[building_type] = building


## A new world whose cells of `areas` ({generator version: Rect2i of cells})
## are planned as that older generator planned them: what a world made by
## it holds there. (The service has no switch for an older generator;
## naming cells as legacy cells is how it plans as one.)
func _world_planned_as(config: CompositionConfig, store: WorldCellStore, areas: Dictionary) -> ServerWorld:
	var world: ServerWorld = _world(config, store)
	var document: Dictionary = _map(world).to_world_document()
	var keys: Dictionary = {VERSION_1: ProceduralMapService.KEY_LEGACY_CELLS, VERSION_2: ProceduralMapService.KEY_LEGACY_CELLS_2}
	for version: int in areas:
		var area: Rect2i = areas[version]
		var ids: Array = []
		for x: int in range(area.position.x, area.end.x):
			for z: int in range(area.position.y, area.end.y):
				ids.append(WorldCellGrid.id_of(Vector2i(x, z)))
		document[keys[version]] = ids
	if not _map(world).restore_world_document(document).is_empty():
		fail("test setup: the world document with the legacy cells was refused")
	return world


## A player explores the town at `crossing` in the old world and leaves;
## everything is saved. `leave_early`: it leaves while some cells are still
## half-built. Returns the ids of the cells the store then holds.
func _explore_and_leave(world: ServerWorld, crossing: Vector2i, leave_early: bool) -> PackedStringArray:
	var player_id: String = world.join("alice").player_id
	world.get_player(player_id).position = _corner_position(crossing)
	_cells(world).refresh(world)
	if leave_early:
		for _tick: int in range(40):
			world.step_systems(TICK)
		assert_true(_map(world).pending_cell_count() > 0, "test setup: some cells are still half-built")
	else:
		_drain(world)
	world.get_player(player_id).position = Vector3(0.5, 0.0, 0.5)
	_cells(world).refresh(world)
	for _tick: int in range(5):
		world.step_systems(TICK)
		_cells(world).refresh(world)
	var store: WorldCellStore = _cells(world).get_store()
	return store.saved_cell_ids()


## The generator version in the saved record of a cell (0 = no record).
func _saved_record_version(store: WorldCellStore, cell_id: String) -> int:
	var record: Variant = (store.document_of(cell_id)[WorldCellDocument.KEY_SYSTEMS] as Dictionary).get(ProceduralMapService.SYSTEM_ID, null)
	return int((record as Dictionary)[ProceduralMapService.KEY_GENERATOR_VERSION]) if record != null else 0


func _assert_same_land(mine: ProceduralCellTerrain, theirs: ProceduralCellTerrain, what: String) -> void:
	assert_eq(mine.ground, theirs.ground, what + ": ground")
	assert_eq(mine.road_sides, theirs.road_sides, what + ": streets")
	assert_true(mine.river == theirs.river, what + ": river and bridge tiles")
	assert_true(mine.trees == theirs.trees, what + ": trees")


func _no_errors() -> void:
	assert_false(" | ".join(GameLogger.captured_lines()).contains("[ERROR]"), "no error was logged")


# ------------------------------------------------------------ the wider world

func test_a_player_beyond_the_old_edge_walks_to_the_new_edge_and_the_cells_around_it_are_built() -> void:
	var config: CompositionConfig = _config()
	var world: ServerWorld = _world(config)
	var map: ProceduralMapService = _map(world)
	var generator: ProceduralMapGenerator = map.generator()
	assert_eq(world.gameplay.world_half_extent_m, HALF_M, "the shipped world is 8 km wide")
	assert_eq(world.cell_grid.cell_count(), 160 * 160)
	assert_eq(generator.min_cell(), Vector2i(-80, -80))
	assert_eq(generator.max_cell(), Vector2i(79, 79))
	var player_id: String = world.join("alice").player_id
	var player: PlayerState = world.get_player(player_id)
	# Far out in the north-east: land that did not exist in the 4 km world.
	var far: Vector2i = Vector2i(74, -72)
	_arrive(world, player_id, _corner_position(far))
	var around: Array[Vector2i] = world.cell_grid.cells_within(far, config.world_cells.preload_radius_cells)
	assert_eq(_cells(world).loaded_cell_ids().size(), around.size(), "the cells around the player are in memory, and no others")
	for cell: Vector2i in around:
		assert_true(world.is_cell_loaded(WorldCellGrid.id_of(cell)), "cell %s is in memory" % str(cell))
		assert_true(cell.x > OLD_MAX_CELL and cell.y < -OLD_MAX_CELL - 1, "all of them beyond the old edge")
		assert_ne(generator.cell_kind(cell), ProceduralMapGenerator.CellKind.OUTSIDE, "and inside the play area")
	_assert_built_as_planned(world, "far out")
	# It walks east along a street until the world ends: at 4000 m, not at 2000.
	_arrive(world, player_id, _corner_position(Vector2i(78, -72)))
	assert_true(world.is_cell_loaded("cell_79_-72"), "the last cell of the map is in memory")
	var start: Vector3 = Vector3.INF
	for row: int in range(-75, -68):
		var from: Vector3 = _corner_position(Vector2i(78, row))
		var to: Vector3 = Vector3(HALF_M - 0.5, 0.0, from.z)
		if not _building(world).is_static_tile(_building(world).grid.tile_of(from)) and not world.is_line_blocked(from, to):
			start = from
			break
	assert_ne(start, Vector3.INF, "test setup: a street to the east edge that no river and no tree crosses")
	if start == Vector3.INF:
		return
	player.position = start
	assert_eq(world.set_move_input(player_id, 1, Vector2(1.0, 0.0), 0.0, 0), "")
	var steps: int = ceili((HALF_M - start.x) / (world.gameplay.move_speed_mps * TICK)) + 20
	for _step: int in range(steps):
		world.step_movement(TICK, 0, 1000)
	assert_eq(player.position.x, HALF_M, "the walk ends at the edge of the 8 km world")
	assert_eq(player.position.z, start.z)
	assert_eq(world.cell_id_at(player.position), WorldCellGrid.id_of(Vector2i(79, floori(start.z / CELL_M))), "in the last cell")
	# Pushing on changes nothing; it can turn round and walk back.
	for _step: int in range(10):
		world.step_movement(TICK, 0, 1000)
	assert_eq(player.position.x, HALF_M)
	assert_eq(world.set_move_input(player_id, 2, Vector2(-1.0, 0.0), 0.0, 0), "")
	world.step_movement(TICK, 0, 1000)
	assert_true(player.position.x < HALF_M and player.position.x > HALF_M - 1.0, "one step back from the edge")
	_no_errors()


func test_a_town_of_the_new_land_is_built_as_planned() -> void:
	var world: ServerWorld = _world()
	var map: ProceduralMapService = _map(world)
	var generator: ProceduralMapGenerator = map.generator()
	# The towns of the old square come first, where version 2 put them.
	var old_towns: Array[Dictionary] = _version_2_generator(_config().procedural_map).towns()
	assert_true(generator.towns().size() > old_towns.size(), "the new land has towns of its own: %d towns, %d of them old" % [generator.towns().size(), old_towns.size()])
	assert_eq(JSON.stringify(generator.towns().slice(0, old_towns.size())), JSON.stringify(old_towns), "the towns of the old square keep their numbers and places")
	var town: Dictionary = _outer_town(generator)
	assert_false(town.is_empty(), "a town outside the old square")
	if town.is_empty():
		return
	assert_true(int(town[ProceduralMapGenerator.KEY_TOWN_INDEX]) >= old_towns.size(), "the new towns are numbered after them")
	var crossing: Vector2i = town[ProceduralMapGenerator.KEY_TOWN_CORNER]
	var player_id: String = world.join("alice").player_id
	_arrive(world, player_id, _corner_position(crossing))
	var planned: Vector2i = _assert_built_as_planned(world, "the town at %s" % str(crossing))
	assert_true(planned.x > 300 and planned.y > 10, "a town centre holds many pieces and containers: %s" % str(planned))
	assert_eq(map.structures_placed, planned.x)
	var buildings: int = 0
	for offset: Vector2i in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
		var cell: Vector2i = crossing + offset
		var cell_id: String = WorldCellGrid.id_of(cell)
		var plan: ProceduralCellPlan = generator.plan_cell(cell)
		assert_eq(generator.cell_kind(cell), ProceduralMapGenerator.CellKind.TOWN, "cell %s at the crossing is town" % str(cell))
		assert_ne(generator.district_of(cell), ProceduralMapGenerator.District.NONE, "and has a district")
		assert_eq(plan.district, generator.district_of(cell))
		assert_eq(plan.generator_version, VERSION_3)
		assert_true(map.is_cell_complete(cell_id))
		assert_eq(_pieces_in_cell(world, cell_id), _planned_pieces(generator, cell), "cell %s holds exactly what was planned" % str(cell))
		if not plan.buildings.is_empty():
			assert_eq(int(map.to_cell_document(cell_id)[ProceduralMapService.KEY_GENERATOR_VERSION]), VERSION_3, "its record is a version 3 record")
		buildings += plan.buildings.size()
	assert_true(buildings > 0, "buildings stand at the crossing")
	_no_errors()


func test_a_villa_block_and_a_trailer_park_are_built_completely() -> void:
	var world: ServerWorld = _world()
	var map: ProceduralMapService = _map(world)
	var generator: ProceduralMapGenerator = map.generator()
	var player_id: String = world.join("alice").player_id
	var wanted: Dictionary[String, int] = {"villa": ProceduralMapGenerator.District.VILLA, "trailer": ProceduralMapGenerator.District.TRAILER}
	for building_type: String in wanted:
		var cell: Vector2i = _district_cell(generator, wanted[building_type], building_type)
		assert_ne(cell, Vector2i.MAX, "a %s stands in its district" % building_type)
		if cell == Vector2i.MAX:
			return
		var cell_id: String = WorldCellGrid.id_of(cell)
		var plan: ProceduralCellPlan = generator.plan_cell(cell)
		assert_eq(plan.district, wanted[building_type])
		assert_eq(plan.generator_version, VERSION_3)
		_arrive(world, player_id, _corner_position(cell))
		assert_true(map.is_cell_complete(cell_id), "the %s cell %s was finished" % [building_type, cell_id])
		var pieces: PackedStringArray = _pieces_in_cell(world, cell_id)
		assert_true(pieces.size() > 30, "the %s cell holds buildings: %d pieces" % [building_type, pieces.size()])
		assert_eq(pieces, _planned_pieces(generator, cell), "the %s cell %s holds exactly what was planned" % [building_type, cell_id])
		assert_eq(world.cell_index.count_in_cell(cell_id, KIND_CONTAINER), plan.container_count(), "and every container")
		assert_true(plan.container_count() > 0)
		for structure_id: String in world.cell_index.entities_in_cell(cell_id, KIND_STRUCTURE):
			if _building(world).get_structure(structure_id).is_under_construction():
				fail("a generated piece of %s is still under construction" % cell_id)
		_assert_built_as_planned(world, "around the %s cell" % building_type)
		# Its homes can be lived in and are walked into through a door.
		for building: ProceduralBuilding in plan.buildings:
			if building.definition.building_type != building_type:
				continue
			assert_eq(building.reached_tiles().size(), building.definition.tile_count(), "%s: every tile is reached from an outer door" % building.building_id())
			assert_true(NpcHomePicker.is_home(building), "%s can be lived in" % building.building_id())
	_no_errors()


func test_a_house_with_a_cut_out_is_walled_along_the_cut_and_leaves_the_cut_out_empty() -> void:
	var world: ServerWorld = _world()
	var generator: ProceduralMapGenerator = _map(world).generator()
	var building: ProceduralBuilding = _cut_out_building(generator)
	assert_not_null(building, "a house whose footprint is no rectangle")
	if building == null:
		return
	var definition: MapBuildingDefinition = building.definition
	var cell_id: String = WorldCellGrid.id_of(building.cell)
	var player_id: String = world.join("alice").player_id
	_arrive(world, player_id, _corner_position(building.cell))
	assert_true(_map(world).is_cell_complete(cell_id))
	var structures: StructureCatalog = CompositionConfig.from_defaults().structures
	var slots: Dictionary[int, bool] = {}
	var doors: Dictionary[int, bool] = {}
	var tiles: Dictionary[Vector2i, bool] = {}
	for structure_id: String in world.cell_index.entities_in_cell(cell_id, KIND_STRUCTURE):
		var structure: StructureInstance = _building(world).get_structure(structure_id)
		var piece: StructureDefinition = structures.get_definition(structure.definition_id)
		var key: int = StructureGrid.slot_key(StructureGrid.slot_of(piece.placement, structure.tile, structure.rotation))
		slots[key] = true
		tiles[structure.tile] = true
		if piece.is_door:
			doors[key] = true
	var cut_tiles: int = 0
	var cut_edges: int = 0
	var walls_checked: int = 0
	for x: int in range(definition.size_tiles.x):
		for z: int in range(definition.size_tiles.y):
			var offset: Vector2i = Vector2i(x, z)
			var tile: Vector2i = definition.origin_tile + offset
			if not definition.has_tile(offset):
				cut_tiles += 1
				assert_false(tiles.has(tile), "%s: nothing stands on the cut-out tile %s" % [building.building_id(), str(tile)])
				continue
			for side: int in range(StructureGrid.ROTATION_COUNT):
				var next: Vector2i = offset + StructureGrid.SIDE_DIRECTIONS[side]
				if definition.has_tile(next) or not Rect2i(Vector2i.ZERO, definition.size_tiles).has_point(next):
					continue
				# A side of the house that faces the cut-out.
				cut_edges += 1
				var key: int = StructureGrid.slot_key(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, tile, side))
				assert_true(slots.has(key), "%s: a wall or a door stands between %s and the cut-out" % [building.building_id(), str(tile)])
				if not doors.has(key):
					walls_checked += 1
					assert_true(world.is_line_blocked(_center(tile), _center(definition.origin_tile + next)), "%s: nobody walks or looks from %s into the cut-out" % [building.building_id(), str(tile)])
	assert_true(cut_tiles >= 4, "the footprint has a cut-out: %d tiles" % cut_tiles)
	assert_true(cut_edges >= 4 and walls_checked >= 3, "and walls along it: %d sides, %d walls" % [cut_edges, walls_checked])
	assert_eq(definition.tile_count(), definition.size_tiles.x * definition.size_tiles.y - cut_tiles)
	assert_eq(building.reached_tiles().size(), definition.tile_count(), "every tile of the house is reached from its doors")
	# The NPC places of the house are tiles of the house.
	var layout: NpcHomeLayout = NpcHomeLayout.of(definition)
	assert_true(layout.is_valid())
	for offset: Vector2i in [layout.home_offset, layout.bed_offset, layout.water_offset]:
		assert_true(definition.has_tile(offset), "an NPC place %s lies on the footprint" % str(offset))
	assert_eq(_pieces_in_cell(world, cell_id), _planned_pieces(generator, building.cell))
	assert_eq(_map(world).refused_structures + _map(world).skipped_structures, 0)
	_no_errors()


# ------------------------------------------------------------ worlds of generator version 2

func test_a_world_of_generator_version_2_keeps_its_cells_and_gets_the_new_map_elsewhere() -> void:
	# The old world: a player explored the middle of the first town away
	# from the start (a river runs through it). Some cells were released
	# half-built.
	var store: WorldCellStore = WorldCellStore.new()
	var old_config: CompositionConfig = _config()
	old_config.procedural_map.max_pieces_per_tick = HALF_BUILT_BUDGET
	var crossing: Vector2i = Vector2i(17, -19)
	var old_area: Rect2i = Rect2i(crossing - Vector2i(8, 8), Vector2i(16, 16))
	var old_world: ServerWorld = _world_planned_as(old_config, store, {VERSION_2: old_area})
	assert_eq(_map(old_world).generator().towns()[1][ProceduralMapGenerator.KEY_TOWN_CORNER], crossing)
	var saved: PackedStringArray = _explore_and_leave(old_world, crossing, true)
	assert_true(saved.size() >= 9, "the explored cells were saved: %d" % saved.size())
	var reference: ProceduralMapGenerator = _version_2_generator(old_config.procedural_map)
	var half_built: String = ""
	var with_land: int = 0
	for cell_id: String in saved:
		var cell: Vector2i = WorldCellGrid.parse_id(cell_id)
		assert_true(old_area.has_point(cell), "test setup: %s was planned as version 2" % cell_id)
		var record_version: int = _saved_record_version(store, cell_id)
		if record_version != 0:
			assert_eq(record_version, VERSION_2, "the record of %s is a version 2 record" % cell_id)
			var record: Dictionary = (store.document_of(cell_id)[WorldCellDocument.KEY_SYSTEMS] as Dictionary)[ProceduralMapService.SYSTEM_ID]
			if not bool(record[ProceduralMapService.KEY_COMPLETE]) and half_built.is_empty() and reference.plan_cell(cell).buildings.size() > 0:
				half_built = cell_id
		with_land += 0 if reference.terrain_of(cell).is_plain() else 1
	assert_false(half_built.is_empty(), "a cell was released half-built")
	assert_true(with_land > 0, "test setup: the old cells have water or trees")
	# What generator version 2 wrote: its version, and the list of the cells
	# of version 1 (this world never had any).
	var world_document: Dictionary = _map(old_world).to_world_document()
	world_document[ProceduralMapService.KEY_GENERATOR_VERSION] = VERSION_2
	world_document[ProceduralMapService.KEY_LEGACY_CELLS] = []
	world_document.erase(ProceduralMapService.KEY_LEGACY_CELLS_2)
	old_world = null
	# The same save under this version.
	var world: ServerWorld = _world(_config(), store, false)
	var map: ProceduralMapService = _map(world)
	assert_eq(map.restore_world_document(world_document).size(), 0)
	assert_eq(map.world_seed(), SEED)
	assert_eq(map.legacy_cell_ids(VERSION_2), saved, "every saved cell of the old world keeps the plan of version 2")
	assert_true(map.legacy_cell_ids().is_empty(), "none of them is taken for a cell of version 1")
	var generator: ProceduralMapGenerator = map.generator()
	for cell_id: String in saved:
		var cell: Vector2i = WorldCellGrid.parse_id(cell_id)
		assert_eq(generator.generator_version_of(cell), VERSION_2)
		assert_eq(generator.plan_cell(cell).generator_version, VERSION_2, "%s is planned as version 2" % cell_id)
		assert_eq(JSON.stringify(generator.plan_cell(cell).summary()), JSON.stringify(reference.plan_cell(cell).summary()), "%s: the plan generator version 2 gave" % cell_id)
		assert_eq(generator.district_of(cell), ProceduralMapGenerator.District.NONE, "an old cell has no district")
		_assert_same_land(generator.terrain_of(cell), reference.terrain_of(cell), "the land of %s" % cell_id)
	# A cell of the old square nobody was in is planned by this version.
	var unexplored: Vector2i = generator.towns()[2][ProceduralMapGenerator.KEY_TOWN_CORNER]
	assert_true(maxi(absi(unexplored.x), absi(unexplored.y)) < OLD_MAX_CELL and not saved.has(WorldCellGrid.id_of(unexplored)))
	assert_eq(generator.plan_cell(unexplored).generator_version, VERSION_3, "an unexplored cell of the old square is planned as version 3")
	assert_ne(generator.district_of(unexplored), ProceduralMapGenerator.District.NONE, "with a district")
	assert_eq(generator.max_cell(), Vector2i(79, 79), "and the world reaches as far as the new play area")
	# The world document of this version names the cells in a list of their own.
	var written: Dictionary = map.to_world_document()
	assert_eq(int(written[ProceduralMapService.KEY_GENERATOR_VERSION]), VERSION_3)
	assert_eq(Array(written[ProceduralMapService.KEY_LEGACY_CELLS]), [])
	assert_eq(Array(written[ProceduralMapService.KEY_LEGACY_CELLS_2]), Array(saved))
	var described: Dictionary = map.describe_for_clients()
	assert_eq(Array(described[ProceduralMapService.KEY_LEGACY_CELLS]), [])
	assert_eq(Array(described[ProceduralMapService.KEY_LEGACY_CELLS_2]), Array(saved), "clients are told")
	assert_eq(ClientTerrain.fragment_error(ClientTerrain.describe(described)), "", "in a fragment they accept")
	# The player comes back: the old cells are as they were left, the
	# half-built one is finished as it was begun.
	var player_id: String = world.join("alice").player_id
	_arrive(world, player_id, _corner_position(crossing))
	var old_cells_seen: int = 0
	for cell_id: String in saved:
		if not world.is_cell_loaded(cell_id):
			continue
		old_cells_seen += 1
		var cell: Vector2i = WorldCellGrid.parse_id(cell_id)
		assert_eq(_pieces_in_cell(world, cell_id), _planned_pieces(reference, cell), "old cell %s holds exactly what generator version 2 planned" % cell_id)
		assert_eq(world.cell_index.count_in_cell(cell_id, KIND_CONTAINER), reference.plan_cell(cell).container_count())
		assert_eq(int(map.to_cell_document(cell_id).get(ProceduralMapService.KEY_GENERATOR_VERSION, VERSION_2)), VERSION_2, "its record stays a version 2 record")
		for building_plan: ProceduralBuilding in generator.plan_cell(cell).buildings:
			assert_true(_config().procedural_map.archetype_by_id(building_plan.archetype_id).since_version <= VERSION_2, "no kind of version 3 in an old cell")
	assert_true(old_cells_seen >= 9)
	assert_true(map.is_cell_complete(half_built), "the half-built cell was finished as it was begun")
	assert_eq(map.skipped_structures + map.refused_structures, 0, "nothing was placed twice or refused")
	# Cells beyond the explored ones are generated by this version.
	_arrive(world, player_id, _corner_position(crossing + Vector2i(5, 0)))
	var new_records: int = 0
	for cell_id: String in _cells(world).loaded_cell_ids():
		if not saved.has(cell_id) and not map.to_cell_document(cell_id).is_empty():
			assert_eq(int(map.to_cell_document(cell_id)[ProceduralMapService.KEY_GENERATOR_VERSION]), VERSION_3)
			new_records += 1
	assert_true(new_records > 0, "cells beyond the explored ones were generated by version 3")
	assert_eq(map.skipped_structures + map.refused_structures, 0)
	assert_eq(map.legacy_cell_ids(VERSION_2), saved, "and the list of old cells did not grow")
	# A document of this version is read back as it was written.
	var again: ServerWorld = _world(_config(), store, false)
	assert_eq(_map(again).restore_world_document(written).size(), 0)
	assert_eq(_map(again).legacy_cell_ids(VERSION_2), saved)
	assert_true(_map(again).legacy_cell_ids().is_empty())
	assert_eq(_map(again).generator().layout_fingerprint(), generator.layout_fingerprint())
	assert_eq(JSON.stringify(_map(again).to_world_document()), JSON.stringify(written))
	_no_errors()


func test_a_world_of_version_1_that_version_2_went_on_with_keeps_the_cells_of_both() -> void:
	# West of the crossing the cells were made by version 1; the server was
	# then run with version 2, which made the cells east of it.
	var store: WorldCellStore = WorldCellStore.new()
	var crossing: Vector2i = Vector2i(17, -19)
	var west: Rect2i = Rect2i(crossing - Vector2i(8, 8), Vector2i(8, 16))
	var east: Rect2i = Rect2i(crossing - Vector2i(0, 8), Vector2i(8, 16))
	var old_config: CompositionConfig = _config()
	var old_world: ServerWorld = _world_planned_as(old_config, store, {VERSION_1: west, VERSION_2: east})
	var saved: PackedStringArray = _explore_and_leave(old_world, crossing, false)
	var saved_1: PackedStringArray = []
	var saved_2: PackedStringArray = []
	var legacy_1: Dictionary = {}
	for cell_id: String in saved:
		var cell: Vector2i = WorldCellGrid.parse_id(cell_id)
		if west.has_point(cell):
			saved_1.append(cell_id)
			legacy_1[cell] = VERSION_1
		elif east.has_point(cell):
			saved_2.append(cell_id)
		else:
			fail("test setup: %s was planned by this version" % cell_id)
	assert_true(saved_1.size() >= 4 and saved_2.size() >= 4, "cells of both versions were saved: %d and %d" % [saved_1.size(), saved_2.size()])
	# What generator version 2 wrote: its version and the cells of version 1.
	var world_document: Dictionary = _map(old_world).to_world_document()
	world_document[ProceduralMapService.KEY_GENERATOR_VERSION] = VERSION_2
	world_document[ProceduralMapService.KEY_LEGACY_CELLS] = Array(saved_1)
	world_document.erase(ProceduralMapService.KEY_LEGACY_CELLS_2)
	old_world = null
	var reference: ProceduralMapGenerator = _version_2_generator(old_config.procedural_map, legacy_1)
	var world: ServerWorld = _world(_config(), store, false)
	var map: ProceduralMapService = _map(world)
	assert_eq(map.restore_world_document(world_document).size(), 0)
	assert_eq(map.legacy_cell_ids(), saved_1, "the cells of version 1 are the listed ones")
	assert_eq(map.legacy_cell_ids(VERSION_2), saved_2, "every other saved cell keeps the plan of version 2")
	var generator: ProceduralMapGenerator = map.generator()
	for cell_id: String in saved:
		var cell: Vector2i = WorldCellGrid.parse_id(cell_id)
		var made_by: int = VERSION_1 if saved_1.has(cell_id) else VERSION_2
		assert_eq(generator.plan_cell(cell).generator_version, made_by, "%s keeps its version" % cell_id)
		assert_eq(JSON.stringify(generator.plan_cell(cell).summary()), JSON.stringify(reference.plan_cell(cell).summary()), "%s: the plan the old server had" % cell_id)
		_assert_same_land(generator.terrain_of(cell), reference.terrain_of(cell), "the land of %s" % cell_id)
		if made_by == VERSION_1:
			assert_true(generator.terrain_of(cell).is_plain(), "a cell of version 1 has no tree and no water")
	var written: Dictionary = map.to_world_document()
	assert_eq(int(written[ProceduralMapService.KEY_GENERATOR_VERSION]), VERSION_3)
	assert_eq(Array(written[ProceduralMapService.KEY_LEGACY_CELLS]), Array(saved_1))
	assert_eq(Array(written[ProceduralMapService.KEY_LEGACY_CELLS_2]), Array(saved_2))
	assert_eq(ClientTerrain.fragment_error(ClientTerrain.describe(map.describe_for_clients())), "")
	# The cell store is given to the world after its document was read (a
	# world without a save service): the cells are found when they are asked for.
	var late: ServerWorld = ServerComposition.create_world(WORLD, _config())
	assert_eq(_map(late).restore_world_document(world_document).size(), 0)
	_cells(late).set_store(store)
	assert_eq(_map(late).generator().layout_fingerprint(), generator.layout_fingerprint())
	assert_eq(_map(late).legacy_cell_ids(), saved_1)
	assert_eq(_map(late).legacy_cell_ids(VERSION_2), saved_2)
	late = null
	# In the world: every old cell holds what its generator planned.
	var player_id: String = world.join("alice").player_id
	_arrive(world, player_id, _corner_position(crossing))
	for cell_id: String in saved:
		if world.is_cell_loaded(cell_id):
			assert_eq(_pieces_in_cell(world, cell_id), _planned_pieces(reference, WorldCellGrid.parse_id(cell_id) as Vector2i), "old cell %s holds exactly what its generator planned" % cell_id)
	assert_eq(map.skipped_structures + map.refused_structures, 0, "nothing was placed twice or refused")
	# The document of this version is read back as it was written, whatever
	# the cell store holds by then.
	var again: ServerWorld = _world(_config(), store, false)
	assert_eq(_map(again).restore_world_document(map.to_world_document()).size(), 0)
	assert_eq(_map(again).legacy_cell_ids(), saved_1)
	assert_eq(_map(again).legacy_cell_ids(VERSION_2), saved_2, "cells this version saved since are not taken for old ones")
	# A cell in both lists, or a list that is none, is refused.
	var bad: Dictionary = written.duplicate(true)
	bad[ProceduralMapService.KEY_LEGACY_CELLS_2] = "cell_1_1"
	assert_true(_map(_world(_config(), WorldCellStore.new(), false)).restore_world_document(bad).size() > 0)
	bad[ProceduralMapService.KEY_LEGACY_CELLS_2] = ["cell_1"]
	assert_true(_map(_world(_config(), WorldCellStore.new(), false)).restore_world_document(bad).size() > 0)
	_no_errors()


# ------------------------------------------------------------ NPCs

func test_a_new_8_km_world_places_its_roster_in_generated_homes() -> void:
	var config: CompositionConfig = _config()
	config.npc_behaviour = null
	config.map_content = MapContentDefinition.load_or_null()
	config.npc_roster = NpcRoster.load_or_null()
	assert_eq(config.npc_homes.home_building_types, HOME_TYPES, "the shipped homes: houses, villas, trailers, apartment blocks and cabins")
	var world: ServerWorld = _world(config)
	var service: NpcService = world.get_system(NpcService.SYSTEM_ID) as NpcService
	var generator: ProceduralMapGenerator = _map(world).generator()
	assert_eq(generator.max_cell(), Vector2i(79, 79))
	var report: Dictionary = service.last_seed_report
	assert_eq(service.population_count(), ROSTER_SIZE)
	assert_eq(int(report[NpcService.REPORT_GENERATED_HOMES]), ROSTER_SIZE, "every NPC got a generated home")
	# The same homes as the picker alone gives for this seed and world size.
	var picker: NpcHomePicker = NpcHomePicker.new(ProceduralMapGenerator.new(config.procedural_map, SEED, CELL_M, Vector2(-HALF_M, -HALF_M), Vector2(HALF_M, HALF_M), HALF_M, MODULE_M), config.npc_homes)
	var taken: Dictionary = {}
	var types: Dictionary = {}
	for definition_id: String in config.npc_roster.npc_definition_ids:
		var home_id: String = service.seeded_home(ROSTER_ID, definition_id)
		var building: ProceduralBuilding = generator.building_by_id(home_id)
		assert_not_null(building, "%s lives in a building of the generated map (%s)" % [definition_id, home_id])
		if building == null:
			return
		assert_false(taken.has(home_id), "one NPC per building")
		assert_true(HOME_TYPES.has(building.definition.building_type), "%s lives in a home (%s)" % [definition_id, building.definition.building_type])
		assert_true(NpcHomePicker.is_home(building))
		var layout: NpcHomeLayout = NpcHomeLayout.of(building.definition)
		for offset: Vector2i in [layout.home_offset, layout.bed_offset, layout.water_offset]:
			assert_true(building.definition.has_tile(offset), "%s: its places are tiles of its home" % definition_id)
		var expected: ProceduralBuilding = picker.pick(definition_id, taken)
		assert_eq(expected.building_id() if expected != null else "", home_id, "the home the seed gives %s" % definition_id)
		taken[home_id] = true
		types[building.definition.building_type] = true
	print("[f35] the roster of seed %d lives in: %s (kinds: %s)" % [SEED, str(taken.keys()), str(types.keys())])
	_no_errors()


func test_homes_of_every_kind_can_be_lived_in_and_the_picker_takes_no_garage_or_shed() -> void:
	var settings: NpcHomeSettings = NpcHomeSettings.load_or_default()
	var generator: ProceduralMapGenerator = ProceduralMapGenerator.new(_config().procedural_map, SEED, CELL_M, Vector2(-HALF_M, -HALF_M), Vector2(HALF_M, HALF_M), HALF_M, MODULE_M)
	var found: Dictionary = _first_of_types(generator, HOME_TYPES + NO_HOME_TYPES)
	for building_type: String in HOME_TYPES:
		var building: ProceduralBuilding = found.get(building_type, null)
		assert_not_null(building, "a %s stands on the map" % building_type)
		if building == null:
			continue
		assert_true(settings.home_building_types.has(building_type), "a %s is a home" % building_type)
		assert_true(NpcHomePicker.is_home(building), "an NPC can live in the %s %s" % [building_type, building.building_id()])
		var layout: NpcHomeLayout = NpcHomeLayout.of(building.definition)
		assert_true(layout.is_valid())
		assert_eq(layout.building_type, building_type)
		for offset: Vector2i in [layout.home_offset, layout.bed_offset, layout.water_offset]:
			assert_true(building.definition.has_tile(offset), "%s: the place %s is a tile of the building" % [building.building_id(), str(offset)])
		assert_eq(layout.food_offsets.size(), building.definition.containers.size())
	for building_type: String in NO_HOME_TYPES:
		assert_not_null(found.get(building_type, null), "a %s stands on the map" % building_type)
		assert_false(settings.home_building_types.has(building_type), "a %s is no home" % building_type)
	# Forty NPCs: every one in a home, none in a garage, a shed or a workshop,
	# and the land outside the old square is lived in too.
	var picker: NpcHomePicker = NpcHomePicker.new(generator, settings)
	var taken: Dictionary = {}
	var by_type: Dictionary = {}
	var outside: int = 0
	for index: int in range(40):
		var home: ProceduralBuilding = picker.pick("npc_%02d" % index, taken)
		assert_not_null(home, "NPC %d finds a home" % index)
		if home == null:
			return
		assert_false(taken.has(home.building_id()))
		taken[home.building_id()] = true
		var home_type: String = home.definition.building_type
		by_type[home_type] = int(by_type.get(home_type, 0)) + 1
		assert_true(settings.home_building_types.has(home_type), "NPC %d lives in a home, not in a %s" % [index, home_type])
		outside += 1 if maxi(absi(home.cell.x), absi(home.cell.y)) > OLD_MAX_CELL + 1 else 0
	print("[f35] forty homes by kind: %s; %d of them outside the old square" % [str(by_type), outside])
	assert_true(by_type.size() >= 2, "homes of more than one kind: %s" % str(by_type))
	assert_true(outside > 0, "NPCs live in the new land too")


func test_searches_and_moves_list_the_buildings_of_a_villa_block_and_a_trailer_park() -> void:
	var config: CompositionConfig = _config()
	var generator: ProceduralMapGenerator = ProceduralMapGenerator.new(config.procedural_map, SEED, CELL_M, Vector2(-HALF_M, -HALF_M), Vector2(HALF_M, HALF_M), HALF_M, MODULE_M)
	var grid: StructureGrid = StructureGrid.new(MODULE_M)
	var sense: NpcSurvivalSense = NpcSurvivalSense.new(NpcScavengeSettings.load_or_default(), NpcHomes.new(NpcHomeSettings.load_or_default(), null, grid), config.melee_weapons)
	var scavenging: NpcScavenging = NpcScavenging.new(sense, grid, Callable())
	var wanted: Dictionary[String, int] = {"villa": ProceduralMapGenerator.District.VILLA, "trailer": ProceduralMapGenerator.District.TRAILER}
	for building_type: String in wanted:
		var cell: Vector2i = _district_cell(generator, wanted[building_type], building_type)
		assert_ne(cell, Vector2i.MAX)
		if cell == Vector2i.MAX:
			return
		var with_containers: Dictionary = {}
		for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
			if not building.definition.containers.is_empty():
				with_containers[building.building_id()] = building
		# What a search looks through, and what a move chooses from.
		var searched: Array = scavenging.buildings_of(generator, cell)
		assert_eq(searched.size(), with_containers.size(), "every building of the %s cell with a container is listed" % building_type)
		var listed: Array = scavenging.buildings_of(generator, cell, true)
		assert_true(scavenging.is_listed(cell, true))
		assert_eq(listed.size(), with_containers.size())
		var homes: int = 0
		var origin: Vector3 = Vector3.ZERO
		for entry: Dictionary in listed:
			var building: ProceduralBuilding = with_containers.get(str(entry[NpcScavenging.KEY_ID]), null)
			assert_not_null(building, "%s is a building of the cell" % str(entry[NpcScavenging.KEY_ID]))
			if building == null:
				continue
			assert_eq(str(entry[NpcScavenging.KEY_TYPE]), building.definition.building_type)
			var center: Vector3 = entry[NpcScavenging.KEY_CENTER]
			assert_true(building.footprint().has_point(grid.tile_of(center)), "the middle of %s lies in its footprint rectangle" % building.building_id())
			assert_eq(bool(entry[NpcScavenging.KEY_LIVABLE]), NpcHomePicker.is_home(building))
			if str(entry[NpcScavenging.KEY_TYPE]) == building_type:
				homes += 1
				assert_true(bool(entry[NpcScavenging.KEY_LIVABLE]), "an NPC can move into the %s %s" % [building_type, building.building_id()])
				origin = center
		assert_true(homes > 0, "the %s cell lists its %ss" % [building_type, building_type])
		# The choice of a move keeps to one bank of a river (NpcRelocation).
		var same_bank: Array = listed.filter(func(entry: Dictionary) -> bool: return generator.same_bank(origin, entry[NpcScavenging.KEY_CENTER] as Vector3))
		assert_true(same_bank.size() >= 1 and same_bank.size() <= listed.size())
	_no_errors()
