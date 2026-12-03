extends TestCase
## busan-phase0: the real Busan map as a generator (BusanMapGenerator,
## BusanCellPlan, BusanBuildingPart, BusanCellTerrain;
## notes/busan-phase0.md §3.3). Synthetic packs (BusanTestPacks); the
## shipped packs too when they are there.
## Behaviour under test:
##   - cells of a region in use are town cells of that region, every other
##     cell is empty; one town row per region; no roads, no legacy cells;
##   - the same packs and seed give the same plans in any query order and
##     from any generator; another seed keeps streets, lots and the places
##     of real buildings and changes rooms, containers and zombies;
##   - every building is sound: all floor tiles are reached from an outer
##     door, containers stand on floor tiles, no tile on a way or in water;
##     ids are those of the generated map and find their building again;
##   - a real building that crosses cell borders is placed by its cells in
##     parts: every piece and every container exactly once;
##   - real buildings by water, on the edge of their region or without a
##     fitting archetype are left out or made smaller, never unsound;
##   - heights: both cells of a border give the same corner heights, the
##     ground under a building is level, a region added later moves no
##     height of the first; steps and cliffs block, doors and ways do not;
##     the edge of the baked area blocks and opens when the next region is
##     in use; a path leads from the spawn tile to the door of every
##     building;
##   - trees and zombies stand where they may; storeys and shop signs.

const SEED: int = 20261130
const OTHER_SEED: int = 4242
const TILES: int = BusanTestPacks.TILES
const CELL_M: float = 50.0
const HALF_EXTENT_M: float = 4000.0
const SHIPPED: String = BusanMapSettings.DEFAULT_PACKS_PATH
const A_CELLS: Rect2i = Rect2i(2, 2, 3, 2)
const B_CELLS: Rect2i = Rect2i(5, 2, 2, 2)
const PATH_NODES: int = 400000
const PATH_RADIUS_M: float = 1000.0


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _settings() -> ProceduralMapSettings:
	return ProceduralMapSettings.load_or_null()


func _generator(seed_value: int = SEED, region_ids: PackedStringArray = PackedStringArray([BusanTestPacks.REGION_A]), busan: BusanMapSettings = null, settings: ProceduralMapSettings = null) -> BusanMapGenerator:
	var directory: String = BusanTestPacks.standard_directory()
	var regions: BusanRegionSet = BusanRegionSet.open(BusanMapIndex.load_directory(directory), region_ids)
	if not regions.is_usable():
		fail("test setup: the synthetic regions cannot be opened: %s" % regions.error)
	return BusanMapGenerator.new(settings if settings != null else _settings(), busan if busan != null else BusanTestPacks.settings(directory), regions, seed_value, CELL_M, Vector2(-HALF_EXTENT_M, -HALF_EXTENT_M), Vector2(HALF_EXTENT_M, HALF_EXTENT_M), HALF_EXTENT_M, 1.0)


func _both(seed_value: int = SEED) -> BusanMapGenerator:
	return _generator(seed_value, PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_B]))


func _cells_of(rect: Rect2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x: int in range(rect.position.x, rect.end.x):
		for z: int in range(rect.position.y, rect.end.y):
			cells.append(Vector2i(x, z))
	return cells


func _plan(generator: BusanMapGenerator, cell: Vector2i) -> BusanCellPlan:
	return generator.plan_cell(cell) as BusanCellPlan


func _land(generator: BusanMapGenerator, cell: Vector2i) -> BusanCellTerrain:
	return generator.terrain_of(cell) as BusanCellTerrain


func _summaries(generator: BusanMapGenerator, cells: Array[Vector2i]) -> Dictionary:
	var all: Dictionary = {}
	for cell: Vector2i in cells:
		all[cell] = JSON.stringify(generator.plan_cell(cell).summary())
	return all


## The building whose first tile is `origin` (null = left out).
func _building_at(generator: BusanMapGenerator, origin: Vector2i) -> ProceduralBuilding:
	var cell: Vector2i = Vector2i(floori(float(origin.x) / float(TILES)), floori(float(origin.y) / float(TILES)))
	for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
		if building.definition.origin_tile == origin:
			return building
	return null


func _piece_key(piece: Dictionary) -> String:
	var tile: Vector2i = piece[MapBuildingPlan.KEY_TILE]
	return "%s|%d|%d|%d" % [str(piece[MapBuildingPlan.KEY_DEFINITION_ID]), tile.x, tile.y, int(piece[MapBuildingPlan.KEY_ROTATION])]


func _edge(x: int, z: int, layer: int) -> int:
	return StructureGrid.slot_key(Vector3i(x, z, layer))


func _blocked(generator: BusanMapGenerator, cell: Vector2i) -> Dictionary[int, bool]:
	var keys: Dictionary[int, bool] = {}
	for key: int in generator.terrain_of(cell).blocked_edge_keys():
		keys[key] = true
	return keys


## The blocked edges of a cell without those of its trees (a tree belongs
## to one cell; everything else both cells of a border work out alike).
func _blocked_land(generator: BusanMapGenerator, cell: Vector2i) -> Dictionary[int, bool]:
	var keys: Dictionary[int, bool] = {}
	var land: BusanCellTerrain = _land(generator, cell)
	if land.walkable:
		for key: int in land.edge_keys + land.wall_edge_keys:
			keys[key] = true
	return keys


## What must hold for every building and every cell of a region.
func _check_cells(generator: BusanMapGenerator, cells: Array[Vector2i], label: String) -> Dictionary:
	var settings: ProceduralMapSettings = _settings()
	var totals: Dictionary = {"buildings": 0, "real": 0, "pieces": 0, "max_pieces": 0, "max_cell": Vector2i.ZERO, "containers": 0, "zombies": 0, "max_edge_pieces": 0, "unsound": 0, "on_way_or_water": 0, "trees": 0}
	var ids: Dictionary[String, bool] = {}
	var placed_pieces: Dictionary[String, int] = {}
	var placed_containers: Dictionary[String, int] = {}
	var wanted_pieces: int = 0
	var wanted_containers: int = 0
	for cell: Vector2i in cells:
		var plan: BusanCellPlan = _plan(generator, cell)
		var terrain: BusanCellTerrain = _land(generator, cell)
		assert_eq(plan.kind, ProceduralMapGenerator.CellKind.TOWN, "%s: %s is a town cell" % [label, str(cell)])
		totals["trees"] = int(totals["trees"]) + terrain.trees.size()
		totals["zombies"] = int(totals["zombies"]) + plan.zombie_positions.size()
		for index: int in range(plan.buildings.size()):
			var building: ProceduralBuilding = plan.buildings[index]
			var definition: MapBuildingDefinition = building.definition
			totals["buildings"] = int(totals["buildings"]) + 1
			if generator.is_real_building(building):
				totals["real"] = int(totals["real"]) + 1
			if building.building_id() != ProceduralMapGenerator.building_id_of(cell, index) or ids.has(building.building_id()):
				fail("%s: building %s has a wrong or repeated id" % [label, building.building_id()])
			ids[building.building_id()] = true
			if generator.building_by_id(building.building_id()) != building:
				fail("%s: building %s is not found by its id" % [label, building.building_id()])
			# A building closed at the entrance is walked into by nobody; one with
			# blocked stairs loses its stair tile (BusanBuildingAccess).
			var access: BusanBuildingAccess = generator.access_of(building)
			var walked: int = 0 if access.entrance_blocked else (definition.tile_count() - 1 if access.has_stair_pile() else definition.tile_count())
			if not definition.validate().is_empty() or building.reached_tiles().size() != walked:
				totals["unsound"] = int(totals["unsound"]) + 1
				print("[busan] UNSOUND %s %s %s at %s size %s: %s, reached %d of %d" % [label, building.building_id(), building.archetype_id, str(definition.origin_tile), str(definition.size_tiles), "; ".join(definition.validate()), building.reached_tiles().size(), definition.tile_count()])
			for x: int in range(definition.size_tiles.x):
				for z: int in range(definition.size_tiles.y):
					if not definition.has_tile(Vector2i(x, z)):
						continue
					var tile: Vector2i = definition.origin_tile + Vector2i(x, z)
					var surface: int = generator.surface_at(tile)
					if surface == BusanMapPack.SURFACE_ROAD_MAJOR or surface == BusanMapPack.SURFACE_ROAD_MINOR or generator.river_kind_at(tile) != ProceduralRivers.LAND:
						totals["on_way_or_water"] = int(totals["on_way_or_water"]) + 1
			wanted_pieces += building.pieces(true).size()
			wanted_containers += definition.containers.size()
			totals["containers"] = int(totals["containers"]) + definition.containers.size()
		var cell_pieces: int = 0
		for part: ProceduralBuilding in plan.placed_buildings():
			for piece: Dictionary in part.pieces(true):
				if BusanBuildingPart.cell_of_piece(part.definition, piece, TILES) != cell:
					fail("%s: cell %s places a piece of another cell" % [label, str(cell)])
				placed_pieces[_piece_key(piece)] = int(placed_pieces.get(_piece_key(piece), 0)) + 1
				cell_pieces += 1
			for index: int in part.placed_container_indices():
				var key: String = MapBuildingPlan.container_source_key(ProceduralMapGenerator.MAP_ID, part.building_id(), index)
				placed_containers[key] = int(placed_containers.get(key, 0)) + 1
				var stands: Vector2i = part.definition.origin_tile + part.definition.containers[index].tile_offset
				if BusanBuildingPart.cell_of_tile(stands, TILES) != cell:
					fail("%s: cell %s places a container of another cell" % [label, str(cell)])
		totals["pieces"] = int(totals["pieces"]) + cell_pieces
		if cell_pieces > int(totals["max_pieces"]):
			totals["max_pieces"] = cell_pieces
			totals["max_cell"] = cell
		totals["max_edge_pieces"] = maxi(int(totals["max_edge_pieces"]), plan.edge_pieces)
		assert_true(cell_pieces <= 4000, "%s: %s holds %d pieces, at most max_structures_per_cell" % [label, str(cell), cell_pieces])
		# Zombies: on a way, on land, in no building.
		for position: Vector3 in plan.zombie_positions:
			var tile: Vector2i = generator.tile_at(position)
			var surface: int = generator.surface_at(tile)
			if surface < BusanMapPack.SURFACE_ROAD_MAJOR or surface > BusanMapPack.SURFACE_FOOTPATH or generator.river_kind_at(tile) != ProceduralRivers.LAND or BusanBuildingPart.cell_of_tile(tile, TILES) != cell or terrain.is_pad_at(tile - cell * TILES):
				fail("%s: a zombie of %s stands on %s, which is no free way tile of the cell" % [label, str(cell), str(tile)])
		# Trees: on plain forest or grass ground, away from buildings.
		for index: int in terrain.trees:
			@warning_ignore("integer_division")
			var local: Vector2i = Vector2i(index % TILES, index / TILES)
			if terrain.surface_at(local) != BusanMapPack.SURFACE_GROUND or terrain.flags[index] == 0 or terrain.is_pad_at(local) or terrain.kind_at(local) != ProceduralCellTerrain.TREE:
				fail("%s: a tree of %s stands on tile %s where none may" % [label, str(cell), str(local)])
	var twice: int = 0
	for key: String in placed_pieces:
		if placed_pieces[key] != 1:
			twice += 1
	for key: String in placed_containers:
		if placed_containers[key] != 1:
			twice += 1
	assert_eq(twice, 0, "%s: no piece and no container is placed by two cells" % label)
	assert_eq(placed_pieces.size(), wanted_pieces, "%s: the cells together place every piece of every building" % label)
	assert_eq(placed_containers.size(), wanted_containers, "%s: and every container" % label)
	assert_eq(int(totals["unsound"]), 0, "%s: every floor tile of every building is reached from an outer door, containers stand on floor tiles" % label)
	assert_eq(int(totals["on_way_or_water"]), 0, "%s: no building tile on a street or in water" % label)
	assert_true(int(totals["max_edge_pieces"]) <= settings.max_edge_pieces_per_cell + 2 * (BusanMapPack.BUILDING_MAX_SIDE * 4), "%s: lots are not filled beyond max_edge_pieces_per_cell" % label)
	return totals


# ------------------------------------------------------------ cells, towns

func test_region_cells_are_town_cells_and_everything_else_is_empty() -> void:
	var generator: BusanMapGenerator = _generator()
	assert_true(generator.is_usable())
	assert_eq(generator.map_id(), BusanMapSettings.MAP_ID_BUSAN)
	for cell: Vector2i in _cells_of(A_CELLS):
		assert_eq(generator.cell_kind(cell), ProceduralMapGenerator.CellKind.TOWN)
		assert_eq(generator.town_of(cell), 0)
		assert_true(generator.is_walkable_cell(cell))
		assert_eq(generator.generator_version_of(cell), BusanMapGenerator.CELL_VERSION_BASE + 1)
		assert_false(generator.is_legacy_cell(cell))
	# The backdrop margin, the other region (not in use), the origin, far away.
	for cell: Vector2i in [Vector2i(1, 2), Vector2i(5, 2), Vector2i(3, 4), Vector2i(0, 0), Vector2i(-20, 30)]:
		assert_eq(generator.cell_kind(cell), ProceduralMapGenerator.CellKind.WILD, "%s is empty land" % str(cell))
		assert_eq(generator.town_of(cell), -1)
		assert_eq(generator.district_of(cell), ProceduralMapGenerator.District.NONE)
		assert_eq(generator.generator_version_of(cell), 0)
		var plan: ProceduralCellPlan = generator.plan_cell(cell)
		assert_true(plan.is_empty() and plan.buildings.is_empty() and plan.placed_buildings().is_empty() and plan.zombie_positions.is_empty(), "nothing is placed in %s" % str(cell))
		assert_true(generator.terrain_of(cell).blocked_edge_keys().is_empty() and generator.terrain_of(cell).blocked_tile_keys().is_empty(), "%s blocks nothing by itself" % str(cell))
	assert_eq(generator.cell_kind(Vector2i(500, 0)), ProceduralMapGenerator.CellKind.OUTSIDE, "beyond the world")
	assert_true(_land(generator, Vector2i(1, 2)).backdrop and not _land(generator, Vector2i(1, 2)).walkable, "a margin cell has tiles and heights to draw")
	assert_true(_land(generator, Vector2i(1, 2)).corner_height_cm.size() == (TILES + 1) * (TILES + 1))
	assert_true(_land(generator, Vector2i(0, 0)).is_plain() and _land(generator, Vector2i(0, 0)).surface.is_empty(), "the origin is in no pack")
	assert_eq(generator.height_at(Vector3(10.0, 0.0, 10.0)), 0.0)
	assert_eq(generator.roads().size(), 0)
	assert_eq(generator.forests().size(), 0)
	assert_null(generator.rivers())
	assert_eq(generator.legacy_cells().size(), 0)
	assert_false(generator.has_road(Vector2i(2, 2), 0), "streets are tiles, no cell borders")
	assert_true(generator.same_bank(Vector3(110.0, 0.0, 110.0), Vector3(240.0, 0.0, 110.0)))
	assert_eq(generator.spawn_position(), Vector3(160.5, 0.0, 129.5))


func test_one_town_row_per_region_and_districts_from_the_lots() -> void:
	var both: BusanMapGenerator = _both()
	var towns: Array[Dictionary] = both.towns()
	assert_eq(towns.size(), 2)
	assert_eq(towns[0][ProceduralMapGenerator.KEY_TOWN_INDEX], 0)
	assert_eq(towns[0][ProceduralMapGenerator.KEY_TOWN_CORNER], Vector2i(3, 3), "the cell corner in the middle of cells 2..4 x 2..3")
	assert_eq(towns[0][ProceduralMapGenerator.KEY_TOWN_HOME], true)
	assert_eq(towns[1][ProceduralMapGenerator.KEY_TOWN_HOME], false)
	assert_true(absf(float(towns[0][ProceduralMapGenerator.KEY_TOWN_RADIUS_M]) - Vector2(3.0, 2.0).length() * CELL_M * 0.5) < 0.01, "half the diagonal")
	assert_eq(both.town_of(Vector2i(5, 2)), 1)
	assert_eq(both.generator_version_of(Vector2i(6, 3)), BusanMapGenerator.CELL_VERSION_BASE + 1)
	# Cell (2,2): one detached lot and one villa lot (no majority) -> DETACHED.
	assert_eq(both.district_of(Vector2i(2, 2)), ProceduralMapGenerator.District.DETACHED)
	assert_eq(both.district_of(Vector2i(4, 2)), ProceduralMapGenerator.District.VILLA, "its only lot is a villa lot")
	assert_eq(both.district_of(Vector2i(5, 2)), ProceduralMapGenerator.District.CENTER, "its only lot is commercial")
	assert_eq(_plan(both, Vector2i(5, 2)).district, ProceduralMapGenerator.District.CENTER)
	assert_eq(_plan(both, Vector2i(5, 2)).town_index, 1)
	# NPC homes are found through the towns (NpcHomePicker).
	var home: ProceduralBuilding = NpcHomePicker.new(both, NpcHomeSettings.new()).pick("npc_test", {})
	assert_not_null(home, "an NPC finds a home in a region")
	if home != null:
		assert_true(both.is_walkable_cell(home.cell))


# ------------------------------------------------------------ determinism

func test_the_same_packs_and_seed_give_the_same_plans_in_any_order() -> void:
	var cells: Array[Vector2i] = _cells_of(A_CELLS)
	var first: Dictionary = _summaries(_generator(), cells)
	var backwards: Array[Vector2i] = cells.duplicate()
	backwards.reverse()
	var second_generator: BusanMapGenerator = _generator()
	# Terrain first, in the other order, then the plans: nothing depends on it.
	for cell: Vector2i in backwards:
		second_generator.terrain_of(cell)
	var second: Dictionary = _summaries(second_generator, backwards)
	for cell: Vector2i in cells:
		assert_eq(second[cell], first[cell], "the plan of %s" % str(cell))
	# With the second region in use the cells of the first stay what they are.
	var with_both: Dictionary = _summaries(_both(), cells)
	for cell: Vector2i in cells:
		assert_eq(with_both[cell], first[cell], "the plan of %s with test_b in use" % str(cell))
	# A cache that holds nothing gives the same again.
	var tiny: BusanMapSettings = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	tiny.plan_cache_cells = 1
	tiny.terrain_cache_cells = 1
	tiny.building_cache_size = 1
	var uncached: Dictionary = _summaries(_generator(SEED, PackedStringArray([BusanTestPacks.REGION_A]), tiny), cells)
	for cell: Vector2i in cells:
		assert_eq(uncached[cell], first[cell], "the plan of %s from a generator that keeps nothing" % str(cell))


func test_another_seed_keeps_the_streets_and_changes_the_rooms() -> void:
	var one: BusanMapGenerator = _generator(SEED)
	var other: BusanMapGenerator = _generator(OTHER_SEED)
	var differing: int = 0
	for cell: Vector2i in _cells_of(A_CELLS):
		var mine: BusanCellTerrain = _land(one, cell)
		var theirs: BusanCellTerrain = _land(other, cell)
		assert_eq(mine.surface, theirs.surface, "the streets of %s" % str(cell))
		assert_eq(mine.river, theirs.river, "the water of %s" % str(cell))
		if JSON.stringify(one.plan_cell(cell).summary()) != JSON.stringify(other.plan_cell(cell).summary()):
			differing += 1
	assert_true(differing > 0, "rooms, containers or zombies differ")
	# Real buildings stand where the pack says, whatever the seed.
	for row: Array in BusanTestPacks.A_BUILDINGS:
		var origin: Vector2i = Vector2i(int(row[0]), int(row[1]))
		var mine: ProceduralBuilding = _building_at(one, origin)
		var theirs: ProceduralBuilding = _building_at(other, origin)
		assert_eq(mine == null, theirs == null, "the building at %s is there for both seeds or for none" % str(origin))
		if mine != null and theirs != null:
			assert_eq(mine.definition.size_tiles, theirs.definition.size_tiles)
	assert_ne(one.layout_fingerprint(), other.layout_fingerprint())


func test_the_fingerprint_names_everything_that_decides_the_map() -> void:
	var base: String = _generator().layout_fingerprint()
	assert_eq(base.length(), 64)
	assert_eq(_generator().layout_fingerprint(), base, "the same inputs")
	assert_ne(_both().layout_fingerprint(), base, "another set of regions")
	assert_ne(_generator(SEED, PackedStringArray([BusanTestPacks.REGION_B, BusanTestPacks.REGION_A])).layout_fingerprint(), _both().layout_fingerprint(), "the same regions in another order")
	var taller: BusanMapSettings = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	taller.height_scale_permille = 700
	assert_ne(_generator(SEED, PackedStringArray([BusanTestPacks.REGION_A]), taller).layout_fingerprint(), base, "another height scale")
	var steps: BusanMapSettings = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	steps.wall_step_cm = 80
	assert_ne(_generator(SEED, PackedStringArray([BusanTestPacks.REGION_A]), steps).layout_fingerprint(), base, "another wall step")
	var other_settings: ProceduralMapSettings = _settings().duplicate(true) as ProceduralMapSettings
	other_settings.town_zombie_percent = 99
	assert_ne(_generator(SEED, PackedStringArray([BusanTestPacks.REGION_A]), null, other_settings).layout_fingerprint(), base, "other numbers of the generated map")
	assert_ne(ProceduralMapGenerator.new(_settings(), SEED, CELL_M, Vector2(-HALF_EXTENT_M, -HALF_EXTENT_M), Vector2(HALF_EXTENT_M, HALF_EXTENT_M), HALF_EXTENT_M, 1.0).layout_fingerprint(), base, "the procedural map of the same seed")


# ------------------------------------------------------------ buildings

func test_every_building_of_the_synthetic_regions_is_sound() -> void:
	var generator: BusanMapGenerator = _both()
	var cells: Array[Vector2i] = _cells_of(A_CELLS)
	cells.append_array(_cells_of(B_CELLS))
	var totals: Dictionary = _check_cells(generator, cells, "synthetic")
	assert_eq(int(totals["real"]), BusanTestPacks.A_BUILDINGS.size() - 1 + BusanTestPacks.B_BUILDINGS.size(), "every real building but the one by the stream")
	assert_true(int(totals["buildings"]) > int(totals["real"]) + 8, "the lots hold buildings (%d in all)" % int(totals["buildings"]))
	assert_true(int(totals["containers"]) > 0)
	print("[busan] synthetic regions: %s" % JSON.stringify(totals))


func test_real_buildings_become_buildings_of_their_kind() -> void:
	var generator: BusanMapGenerator = _generator()
	var apartment: ProceduralBuilding = _building_at(generator, Vector2i(140, 108))
	assert_not_null(apartment)
	assert_eq(apartment.definition.size_tiles, Vector2i(20, 10), "the rectangle of the pack")
	assert_eq(apartment.definition.building_type, "apartment")
	assert_eq(apartment.definition.door_side, MapBuildingPlan.SIDE_HIGH_Z, "its door in the side the pack names")
	assert_eq(apartment.cell, Vector2i(2, 2), "the cell of its first tile owns it")
	assert_true(generator.is_real_building(apartment))
	assert_eq(generator.levels_of(apartment), 12, "the storeys of the pack")
	var house: ProceduralBuilding = _building_at(generator, Vector2i(106, 106))
	assert_eq(house.definition.building_type, "house")
	assert_eq(house.building_id(), "gen_p2_p2_0", "real buildings come first, in pack order")
	assert_eq(apartment.building_id(), "gen_p2_p2_1")
	# A school rectangle of 10 x 20 fits no school: another archetype.
	var school: ProceduralBuilding = _building_at(generator, Vector2i(125, 140))
	assert_not_null(school, "a rectangle too small for its kind still gets a building")
	assert_ne(school.definition.building_type, "school")
	assert_eq(school.definition.size_tiles, Vector2i(10, 20))
	assert_true(["warehouse", "workshop"].has(_building_at(generator, Vector2i(192, 142)).definition.building_type), "a warehouse or a workshop")
	assert_eq(_building_at(generator, Vector2i(188, 118)).definition.building_type in ["store", "pharmacy", "clinic"], true, "a commercial building")
	assert_null(_building_at(generator, Vector2i(213, 110)), "a building beside water is left out")
	# Lot buildings follow the real ones and are no real buildings.
	var plan: BusanCellPlan = _plan(generator, Vector2i(2, 2))
	assert_true(plan.buildings.size() > 3)
	var generated: ProceduralBuilding = plan.buildings[3]
	assert_false(generator.is_real_building(generated))
	assert_true(Rect2i(102, 133, 16, 14).grow(-1).encloses(generated.footprint()) or Rect2i(137, 133, 11, 6).grow(-1).encloses(generated.footprint()), "a generated building keeps a tile to the edge of its lot")
	var levels: int = generator.levels_of(generated)
	assert_true(levels >= 1 and levels <= 5)
	assert_eq(generator.levels_of(generated), levels, "always the same")


func test_a_building_too_large_for_its_archetype_is_made_smaller_in_the_middle() -> void:
	# A house of 60 x 5 tiles: no room layout is asked to be wrong; whatever
	# it becomes is sound and lies inside the rectangle.
	var spec: Dictionary = BusanTestPacks.standard_spec_a()
	spec[BusanTestPacks.KEY_BUILDINGS] = [[102, 102, 44, 4, 1, 1, 4], [104, 160, 4, 4, 7, 1, 0], [160, 130, 80, 40, 4, 3, 1]]
	spec[BusanTestPacks.KEY_LOTS] = []
	spec[BusanTestPacks.KEY_TILE] = func(_tile: Vector2i) -> int: return BusanMapPack.SURFACE_GROUND
	var directory: String = "user://test_busan/odd_buildings"
	assert_eq(BusanTestPacks.write_world(directory, [spec], PackedStringArray([BusanTestPacks.REGION_A])), OK)
	var regions: BusanRegionSet = BusanRegionSet.open(BusanMapIndex.load_directory(directory), PackedStringArray([BusanTestPacks.REGION_A]))
	assert_eq(regions.error, "")
	var generator: BusanMapGenerator = BusanMapGenerator.new(_settings(), BusanTestPacks.settings(directory), regions, SEED, CELL_M, Vector2(-HALF_EXTENT_M, -HALF_EXTENT_M), Vector2(HALF_EXTENT_M, HALF_EXTENT_M), HALF_EXTENT_M, 1.0)
	var totals: Dictionary = _check_cells(generator, _cells_of(A_CELLS), "odd buildings")
	assert_eq(int(totals["real"]), 3, "a long house, the smallest building and a school of 80 x 40 tiles")
	for rect: Rect2i in [Rect2i(102, 102, 44, 4), Rect2i(104, 160, 4, 4), Rect2i(160, 130, 80, 40)]:
		var found: ProceduralBuilding = null
		for cell: Vector2i in _cells_of(A_CELLS):
			for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
				if rect.encloses(building.footprint()):
					found = building
		assert_not_null(found, "a building stands inside %s" % str(rect))
	# The school covers eight cells' worth of borders: four cells place parts.
	var school_cells: int = 0
	for cell: Vector2i in _cells_of(A_CELLS):
		for part: ProceduralBuilding in generator.plan_cell(cell).placed_buildings():
			if part.definition.size_tiles.x >= 26:
				school_cells += 1
	assert_true(school_cells >= 4, "the school is placed by every cell it stands in (%d)" % school_cells)
	BusanTestPacks.remove(directory)


func test_a_building_across_cell_borders_is_placed_in_parts() -> void:
	var generator: BusanMapGenerator = _generator()
	var apartment: ProceduralBuilding = _building_at(generator, Vector2i(140, 108))
	var west: BusanCellPlan = _plan(generator, Vector2i(2, 2))
	var east: BusanCellPlan = _plan(generator, Vector2i(3, 2))
	assert_true(west.buildings.has(apartment), "the owner cell lists the building")
	assert_false(east.buildings.has(apartment), "the other cell does not")
	var west_part: BusanBuildingPart = null
	var east_part: BusanBuildingPart = null
	for part: ProceduralBuilding in west.placed_buildings():
		if part is BusanBuildingPart and (part as BusanBuildingPart).whole() == apartment:
			west_part = part
	for part: ProceduralBuilding in east.placed_buildings():
		if part is BusanBuildingPart and (part as BusanBuildingPart).whole() == apartment:
			east_part = part
	assert_true(west_part != null and east_part != null, "both cells place a part")
	if west_part == null or east_part == null:
		return
	assert_eq(west_part.building_id(), apartment.building_id(), "a part keeps the id of its building")
	assert_eq(east_part.cell, Vector2i(3, 2))
	for floors: bool in [true, false]:
		var whole: Array[Dictionary] = apartment.pieces(floors)
		# (pieces() of a part is a read-only list.)
		var parts: Array[Dictionary] = west_part.pieces(floors).duplicate()
		parts.append_array(east_part.pieces(floors))
		assert_eq(parts.size(), whole.size(), "both parts together have every piece once (floors: %s)" % str(floors))
		var seen: Dictionary[String, bool] = {}
		for piece: Dictionary in parts:
			seen[_piece_key(piece)] = true
		assert_eq(seen.size(), whole.size())
	# The wall on the border x = 150 belongs to the eastern cell.
	for piece: Dictionary in east_part.pieces(false):
		var slot: Vector3i = StructureGrid.slot_of(StructureDefinition.Placement.EDGE, piece[MapBuildingPlan.KEY_TILE] as Vector2i, int(piece[MapBuildingPlan.KEY_ROTATION]))
		assert_true(slot.x >= 150, "a piece of the eastern part has its slot in the eastern cell")
	var containers: PackedInt32Array = west_part.placed_container_indices()
	containers.append_array(east_part.placed_container_indices())
	containers.sort()
	assert_eq(containers, apartment.placed_container_indices(), "every container belongs to one part, under its index in the whole building")
	# The building that ends on the last tile of cell (3,2): its east wall
	# stands on the border, which belongs to cell (4,2).
	var shop: ProceduralBuilding = _building_at(generator, Vector2i(188, 118))
	var beyond: Array[Dictionary] = []
	for part: ProceduralBuilding in _plan(generator, Vector2i(4, 2)).placed_buildings():
		if part is BusanBuildingPart and (part as BusanBuildingPart).whole() == shop:
			beyond = part.pieces(true)
	assert_eq(beyond.size(), shop.definition.size_tiles.y, "cell (4,2) places the east wall of the building beside it and nothing else of it")
	# The building on the corner of four cells.
	var depot: ProceduralBuilding = _building_at(generator, Vector2i(192, 142))
	var corner_pieces: int = 0
	var corner_cells: int = 0
	for cell: Vector2i in [Vector2i(3, 2), Vector2i(4, 2), Vector2i(3, 3), Vector2i(4, 3)]:
		for part: ProceduralBuilding in _plan(generator, cell).placed_buildings():
			if part is BusanBuildingPart and (part as BusanBuildingPart).whole() == depot:
				corner_pieces += part.pieces(true).size()
				corner_cells += 1
	assert_eq(corner_cells, 4)
	assert_eq(corner_pieces, depot.pieces(true).size())
	# A building inside one cell is placed whole, not as a part.
	assert_true(west.placed_buildings().has(_building_at(generator, Vector2i(106, 106))))


# ------------------------------------------------------------ heights and edges

func test_both_cells_of_a_border_give_the_same_heights() -> void:
	var both: BusanMapGenerator = _both()
	var cells: Array[Vector2i] = _cells_of(A_CELLS)
	cells.append_array(_cells_of(B_CELLS))
	var checked: int = 0
	for cell: Vector2i in cells:
		var mine: BusanCellTerrain = _land(both, cell)
		assert_eq(mine.corner_height_cm.size(), (TILES + 1) * (TILES + 1))
		for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var theirs: BusanCellTerrain = _land(both, cell + step)
			if theirs.corner_height_cm.is_empty():
				continue
			for along: int in range(TILES + 1):
				var here: Vector2i = Vector2i(TILES, along) if step.x == 1 else Vector2i(along, TILES)
				var there: Vector2i = Vector2i(0, along) if step.x == 1 else Vector2i(along, 0)
				if mine.corner_cm(here) != theirs.corner_cm(there):
					fail("cells %s and %s give corner %d of their border the heights %d and %d" % [str(cell), str(cell + step), along, mine.corner_cm(here), theirs.corner_cm(there)])
				checked += 1
	assert_true(checked > 500, "borders were compared (%d corners)" % checked)
	# Region test_b joins: no height of a cell of test_a moves.
	var alone: BusanMapGenerator = _generator()
	for cell: Vector2i in _cells_of(A_CELLS):
		assert_eq(_land(alone, cell).corner_height_cm, _land(both, cell).corner_height_cm, "the heights of %s with and without the next region" % str(cell))
	# Plain ground: the lattice of the pack, evenly in between.
	var land: BusanCellTerrain = _land(alone, Vector2i(2, 2))
	assert_eq(land.corner_cm(Vector2i(0, 0)), BusanTestPacks.BASE_HEIGHT_CM)
	assert_eq(land.corner_cm(Vector2i(2, 25)), BusanTestPacks.BASE_HEIGHT_CM + 2 * BusanTestPacks.SLOPE_X_CM + 25 * BusanTestPacks.SLOPE_Z_CM)
	assert_true(absf(alone.height_at(Vector3(102.0, 0.0, 125.0)) - float(land.corner_cm(Vector2i(2, 25))) / 100.0) < 0.001)
	assert_true(absf(alone.tile_height_m(Vector2i(102, 125)) - float(land.tile_height_cm(Vector2i(2, 25))) / 100.0) < 0.001)
	assert_true(absf(alone.height_at(Vector3(149.999, 0.0, 120.0)) - alone.height_at(Vector3(150.001, 0.0, 120.0))) < 0.01, "the ground goes on across a cell border")
	# Half as high.
	var flat: BusanMapSettings = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	flat.height_scale_permille = 500
	assert_eq(_land(_generator(SEED, PackedStringArray([BusanTestPacks.REGION_A]), flat), Vector2i(2, 2)).corner_cm(Vector2i(0, 0)), 250)


func test_the_ground_under_a_building_is_level() -> void:
	var generator: BusanMapGenerator = _both()
	var cells: Array[Vector2i] = _cells_of(A_CELLS)
	cells.append_array(_cells_of(B_CELLS))
	var levelled: int = 0
	for cell: Vector2i in cells:
		for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
			var footprint: Rect2i = building.footprint()
			var door: Dictionary = MapBuildingPlan.door_piece(building.definition)
			var door_tile: Vector2i = door[MapBuildingPlan.KEY_TILE]
			var wanted: float = generator.tile_height_m(door_tile)
			for corner: Vector2i in [footprint.position, footprint.end, Vector2i(footprint.end.x, footprint.position.y), Vector2i(footprint.position.x, footprint.end.y), footprint.get_center()]:
				# A point just inside the footprint's corner lattice.
				var probe: Vector3 = Vector3(clampf(float(corner.x), float(footprint.position.x), float(footprint.end.x)), 0.0, clampf(float(corner.y), float(footprint.position.y), float(footprint.end.y)))
				if absf(generator.height_at(probe) - wanted) > 0.001:
					fail("the ground under %s is not level: %.3f m at %s, %.3f m at its door" % [building.building_id(), generator.height_at(probe), str(corner), wanted])
			for x: int in range(footprint.position.x, footprint.end.x):
				for z: int in range(footprint.position.y, footprint.end.y):
					var tile_cell: Vector2i = BusanBuildingPart.cell_of_tile(Vector2i(x, z), TILES)
					if not _land(generator, tile_cell).is_pad_at(Vector2i(x, z) - tile_cell * TILES):
						fail("tile (%d, %d) of %s is not marked as levelled ground" % [x, z, building.building_id()])
			# The ground in front of the door is about as high as the floor.
			var front: Vector2i = door_tile + StructureGrid.SIDE_DIRECTIONS[int(door[MapBuildingPlan.KEY_ROTATION])]
			assert_true(absf(generator.tile_height_m(front) - wanted) < 0.5, "%s: the ground in front of the door is %.2f m, the floor %.2f m" % [building.building_id(), generator.tile_height_m(front), wanted])
			levelled += 1
	assert_true(levelled > 15)
	# The house on the ramp: its floor is as high as the ground at its door
	# (z = 160: 5 m up the ramp of 30 cm per metre).
	var house: ProceduralBuilding = _building_at(generator, Vector2i(180, 160))
	assert_eq(house.definition.door_side, MapBuildingPlan.SIDE_LOW_Z)
	var door_x: int = house.definition.origin_tile.x + house.definition.door_offset
	var expected_cm: int = BusanTestPacks.BASE_HEIGHT_CM + 60 * BusanTestPacks.SLOPE_Z_CM + 5 * BusanTestPacks.RAMP_CM_PER_M
	assert_true(absf(generator.tile_height_m(Vector2i(door_x, 160)) * 100.0 - float(expected_cm + (door_x - 100) * BusanTestPacks.SLOPE_X_CM)) <= 3.0, "the floor of the house on the ramp")


func test_steps_and_cliffs_block_and_doors_and_ways_do_not() -> void:
	var generator: BusanMapGenerator = _generator()
	# The house on the ramp (cell (3,3)): behind it the ground is 2.4 m higher.
	var house: ProceduralBuilding = _building_at(generator, Vector2i(180, 160))
	var land: BusanCellTerrain = _land(generator, Vector2i(3, 3))
	var blocked: Dictionary[int, bool] = _blocked(generator, Vector2i(3, 3))
	var walls: PackedInt64Array = land.buildable_edge_keys()
	var back_wall: int = _edge(185, 168, StructureGrid.Layer.EDGE_LOW_Z)
	assert_true(blocked.has(back_wall), "the step behind the house blocks")
	assert_true(walls.has(back_wall), "and the wall of the house may stand on it")
	assert_true(absf(generator.tile_height_m(Vector2i(185, 168)) - generator.tile_height_m(Vector2i(185, 167))) >= 1.0, "test setup: the ground behind the house is at least a metre higher")
	var door: Dictionary = MapBuildingPlan.door_piece(house.definition)
	var door_key: int = StructureGrid.slot_key(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, door[MapBuildingPlan.KEY_TILE] as Vector2i, int(door[MapBuildingPlan.KEY_ROTATION])))
	assert_false(blocked.has(door_key), "the edge of the outer door is never blocked")
	for key: int in walls:
		assert_true(blocked.has(key), "every buildable edge is a blocked edge")
	for key: int in land.edge_keys:
		assert_false(walls.has(key), "water, cliffs and the edge of the map are not buildable")
	# No door of any building is blocked by the land.
	for cell: Vector2i in _cells_of(A_CELLS):
		var cell_blocked: Dictionary[int, bool] = _blocked(generator, cell)
		for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
			var doors: Array[Dictionary] = [MapBuildingPlan.door_piece(building.definition)]
			doors.append_array(building.extra_doors)
			for piece: Dictionary in doors:
				var key: int = StructureGrid.slot_key(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, piece[MapBuildingPlan.KEY_TILE] as Vector2i, int(piece[MapBuildingPlan.KEY_ROTATION])))
				var owner_cell: Vector2i = BusanBuildingPart.cell_of_piece(building.definition, piece, TILES)
				if _blocked(generator, owner_cell).has(key) or cell_blocked.has(key):
					fail("an outer door of %s is blocked by the land" % building.building_id())
	# The cliff (cell (4,3)): 2 m per metre between x = 225 and 230.
	var cliff: Dictionary[int, bool] = _blocked(generator, Vector2i(4, 3))
	assert_true(cliff.has(_edge(229, 175, StructureGrid.Layer.EDGE_LOW_X)), "a cliff between two tiles of plain ground blocks")
	assert_true(cliff.has(_edge(226, 175, StructureGrid.Layer.EDGE_LOW_X)))
	assert_false(_land(generator, Vector2i(4, 3)).buildable_edge_keys().has(_edge(229, 175, StructureGrid.Layer.EDGE_LOW_X)), "a cliff is not buildable")
	assert_false(cliff.has(_edge(227, 160, StructureGrid.Layer.EDGE_LOW_X)), "two tiles of the steps: open, however steep")
	assert_false(cliff.has(_edge(226, 160, StructureGrid.Layer.EDGE_LOW_X)), "steps and the ground beside them: open")
	assert_false(cliff.has(_edge(228, 160, StructureGrid.Layer.EDGE_LOW_X)))
	assert_true(cliff.has(_edge(229, 160, StructureGrid.Layer.EDGE_LOW_X)), "beside the steps the cliff blocks")
	assert_false(cliff.has(_edge(226, 161, StructureGrid.Layer.EDGE_LOW_Z)), "along the steps")
	assert_false(cliff.has(_edge(240, 190, StructureGrid.Layer.EDGE_LOW_X)), "even ground")
	# No edge between two tiles of a way is ever blocked.
	for cell: Vector2i in _cells_of(A_CELLS):
		var cell_land: BusanCellTerrain = _land(generator, cell)
		var cell_blocked: Dictionary[int, bool] = _blocked(generator, cell)
		for z: int in range(TILES):
			for x: int in range(1, TILES):
				if cell_land.is_way_at(Vector2i(x, z)) and cell_land.is_way_at(Vector2i(x - 1, z)) and cell_land.kind_at(Vector2i(x, z)) != ProceduralCellTerrain.WATER and cell_land.kind_at(Vector2i(x - 1, z)) != ProceduralCellTerrain.WATER:
					if cell_blocked.has(_edge(cell.x * TILES + x, cell.y * TILES + z, StructureGrid.Layer.EDGE_LOW_X)):
						fail("an edge between two way tiles of %s is blocked" % str(cell))
	# A lower wall step makes more steps.
	var low: BusanMapSettings = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	low.wall_step_cm = 20
	assert_true(_land(_generator(SEED, PackedStringArray([BusanTestPacks.REGION_A]), low), Vector2i(3, 3)).wall_edge_keys.size() > land.wall_edge_keys.size())


func test_water_and_the_edge_of_the_baked_area_block() -> void:
	var alone: BusanMapGenerator = _generator()
	var east: Dictionary[int, bool] = _blocked(alone, Vector2i(4, 2))
	# The east border of test_a (x = 250) while test_b is not in use.
	assert_true(east.has(_edge(250, 110, StructureGrid.Layer.EDGE_LOW_X)), "the edge of the baked area blocks")
	assert_true(east.has(_edge(250, 129, StructureGrid.Layer.EDGE_LOW_X)), "also where the street runs on in the next region")
	assert_true(_blocked(alone, Vector2i(2, 2)).has(_edge(100, 129, StructureGrid.Layer.EDGE_LOW_X)), "the west border")
	assert_true(_blocked(alone, Vector2i(2, 2)).has(_edge(120, 100, StructureGrid.Layer.EDGE_LOW_Z)), "the north border")
	assert_true(_blocked(alone, Vector2i(3, 3)).has(_edge(160, 200, StructureGrid.Layer.EDGE_LOW_Z)), "the south border")
	var all_around: int = 0
	for cell: Vector2i in _cells_of(A_CELLS):
		for key: int in _land(alone, cell).edge_keys:
			all_around += 1
	assert_true(all_around >= 2 * (150 + 100), "every tile of the outline has its edge")
	# With test_b in use the shared border is open, and both cells agree.
	var both: BusanMapGenerator = _both()
	var open_east: Dictionary[int, bool] = _blocked(both, Vector2i(4, 2))
	assert_false(open_east.has(_edge(250, 110, StructureGrid.Layer.EDGE_LOW_X)), "the border to a region in use is open")
	assert_false(open_east.has(_edge(250, 129, StructureGrid.Layer.EDGE_LOW_X)))
	assert_true(_blocked(both, Vector2i(6, 2)).has(_edge(350, 110, StructureGrid.Layer.EDGE_LOW_X)), "the far edge of test_b blocks")
	for cell: Vector2i in [Vector2i(4, 2), Vector2i(4, 3), Vector2i(2, 2), Vector2i(3, 2), Vector2i(5, 2)]:
		var mine: Dictionary[int, bool] = _blocked_land(both, cell)
		var theirs: Dictionary[int, bool] = _blocked_land(both, cell + Vector2i(1, 0))
		for z: int in range(TILES):
			var key: int = _edge((cell.x + 1) * TILES, cell.y * TILES + z, StructureGrid.Layer.EDGE_LOW_X)
			if mine.has(key) != theirs.has(key):
				fail("cells %s and its eastern neighbour do not agree about their border at z %d" % [str(cell), z])
	for cell: Vector2i in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2)]:
		var mine: Dictionary[int, bool] = _blocked_land(both, cell)
		var theirs: Dictionary[int, bool] = _blocked_land(both, cell + Vector2i(0, 1))
		for x: int in range(TILES):
			var key: int = _edge(cell.x * TILES + x, (cell.y + 1) * TILES, StructureGrid.Layer.EDGE_LOW_Z)
			if mine.has(key) != theirs.has(key):
				fail("cells %s and its southern neighbour do not agree about their border at x %d" % [str(cell), x])
	# Water: the stream blocks, its bridge does not; nothing is built on it.
	var stream: Dictionary[int, bool] = _blocked(alone, Vector2i(4, 2))
	assert_true(stream.has(_edge(210, 110, StructureGrid.Layer.EDGE_LOW_X)), "the bank of the stream")
	assert_true(stream.has(_edge(213, 110, StructureGrid.Layer.EDGE_LOW_X)))
	assert_false(stream.has(_edge(210, 129, StructureGrid.Layer.EDGE_LOW_X)), "the bridge is open at both ends")
	assert_false(stream.has(_edge(213, 129, StructureGrid.Layer.EDGE_LOW_X)))
	assert_true(stream.has(_edge(211, 128, StructureGrid.Layer.EDGE_LOW_Z)), "the sides of the bridge")
	assert_true(alone.is_water_at(Vector3(211.5, 0.0, 110.5)) and not alone.is_water_at(Vector3(211.5, 0.0, 129.5)))
	assert_eq(alone.river_kind_at(Vector2i(211, 129)), ProceduralRivers.BRIDGE)
	assert_eq(_land(alone, Vector2i(4, 2)).kind_at(Vector2i(11, 10)), ProceduralCellTerrain.WATER)
	assert_true(_land(alone, Vector2i(4, 2)).blocked_tile_keys().has(StructureGrid.slot_key(Vector3i(211, 110, StructureGrid.Layer.TILE))))
	assert_eq(alone.river_mask(Vector2i(3, 2)).size(), 0, "a cell without water has no mask")
	assert_eq(alone.river_mask(Vector2i(4, 2)).size(), TILES * TILES)
	assert_eq(alone.surface_at(Vector2i(150, 129)), BusanMapPack.SURFACE_ROAD_MINOR)
	assert_eq(alone.surface_at(Vector2i(226, 150)), BusanMapPack.SURFACE_STEPS)


func test_a_path_leads_from_the_spawn_tile_to_every_door() -> void:
	var generator: BusanMapGenerator = _generator()
	var grid: StructureGrid = StructureGrid.new(1.0)
	var blocking: Dictionary[int, bool] = {}
	var buildings: Array[ProceduralBuilding] = []
	for cell: Vector2i in _cells_of(A_CELLS):
		for key: int in generator.terrain_of(cell).blocked_edge_keys():
			blocking[key] = true
		for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
			buildings.append(building)
			for piece: Dictionary in building.pieces(false):
				# Walls, blocked doors and piles block; doors are opened by whoever
				# walks through.
				if str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) != building.definition.door_definition_id:
					blocking[StructureGrid.slot_key(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, piece[MapBuildingPlan.KEY_TILE] as Vector2i, int(piece[MapBuildingPlan.KEY_ROTATION])))] = true
	var is_blocked: Callable = func(slot: Vector3i) -> bool: return blocking.has(StructureGrid.slot_key(slot))
	var finder: GridPathFinder = GridPathFinder.new(grid)
	var spawn: Vector3 = generator.spawn_position()
	assert_eq(generator.surface_at(generator.tile_at(spawn)), BusanMapPack.SURFACE_ROAD_MINOR, "new characters start on the street")
	var unreached: PackedStringArray = []
	var across_the_stream: int = 0
	for building: ProceduralBuilding in buildings:
		var door: Dictionary = MapBuildingPlan.door_piece(building.definition)
		var closed: bool = generator.is_entrance_blocked(building)
		var front: Vector2i = (door[MapBuildingPlan.KEY_TILE] as Vector2i) + StructureGrid.SIDE_DIRECTIONS[int(door[MapBuildingPlan.KEY_ROTATION])]
		var result: GridPathResult = finder.find_path(spawn, grid.tile_center(front), is_blocked, PATH_NODES, PATH_RADIUS_M)
		if not result.found:
			unreached.append("%s (door front %s)" % [building.building_id(), str(front)])
			continue
		if front.x > BusanTestPacks.STREAM_X.y:
			across_the_stream += 1
		for waypoint: Vector3 in result.waypoints:
			if generator.is_water_at(waypoint):
				fail("the way to %s leads through water at %s" % [building.building_id(), str(waypoint)])
			if not generator.is_walkable_cell(BusanBuildingPart.cell_of_tile(generator.tile_at(waypoint), TILES)):
				fail("the way to %s leaves the baked area at %s" % [building.building_id(), str(waypoint)])
		# And into the house: its door tile.
		assert_eq(finder.find_path(spawn, grid.tile_center(door[MapBuildingPlan.KEY_TILE] as Vector2i), is_blocked, PATH_NODES, PATH_RADIUS_M).found, not closed, "the door tile of %s (closed at the entrance: %s)" % [building.building_id(), str(closed)])
	assert_eq(", ".join(unreached), "", "every door is reached from the spawn tile (%d buildings)" % buildings.size())
	assert_true(across_the_stream > 0, "buildings east of the stream are reached over the bridge")
	# Not out of the baked area, not through the pond.
	assert_false(finder.find_path(spawn, Vector3(60.5, 0.0, 129.5), is_blocked, PATH_NODES, PATH_RADIUS_M).found, "nobody walks out of the baked area")
	assert_false(finder.find_path(spawn, Vector3(110.5, 0.0, 165.5), is_blocked, PATH_NODES, PATH_RADIUS_M).found, "nobody walks into the pond")


# ------------------------------------------------------------ trees, zombies, names

func test_trees_stand_on_forest_and_grass_and_zombies_on_ways() -> void:
	var crowded: ProceduralMapSettings = _settings().duplicate(true) as ProceduralMapSettings
	crowded.town_zombies_per_cell_max = 30
	crowded.town_zombie_percent = 100
	# Without the rule of the start (BSN-20, its own test below): this
	# counts the cells that have ways.
	var anywhere: BusanMapSettings = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	anywhere.spawn_safe_radius_m = 0.0
	var generator: BusanMapGenerator = _generator(SEED, PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_B]), anywhere, crowded)
	var cells: Array[Vector2i] = _cells_of(A_CELLS)
	cells.append_array(_cells_of(B_CELLS))
	var totals: Dictionary = _check_cells(generator, cells, "crowded")
	assert_eq(int(totals["zombies"]), 30 * (cells.size() - 2), "every cell that has streets, alleys or footpaths gets its zombies (cells (4,3) and (6,3) have none: steps are no place for them)")
	var forest: BusanCellTerrain = _land(generator, Vector2i(4, 2))
	var forest_tiles: int = BusanTestPacks.FOREST.get_area()
	assert_true(forest.trees.size() > forest_tiles * 6 / 100 and forest.trees.size() < forest_tiles * 20 / 100, "about 12 percent of the forest tiles hold a tree (%d of %d)" % [forest.trees.size(), forest_tiles])
	var grass: int = _land(generator, Vector2i(6, 3)).trees.size()
	assert_true(grass > 0 and grass < BusanTestPacks.GRASS.get_area() * 6 / 100, "a few trees on the grass (%d)" % grass)
	assert_eq(_land(generator, Vector2i(3, 2)).trees.size(), 0, "no forest, no trees")
	var tree: int = forest.trees[0]
	@warning_ignore("integer_division")
	var tree_tile: Vector2i = Vector2i(4, 2) * TILES + Vector2i(tree % TILES, tree / TILES)
	assert_true(forest.blocked_tile_keys().has(StructureGrid.slot_key(Vector3i(tree_tile.x, tree_tile.y, StructureGrid.Layer.TILE))), "a tree blocks its tile")
	assert_true(_blocked(generator, Vector2i(4, 2)).has(_edge(tree_tile.x, tree_tile.y, StructureGrid.Layer.EDGE_LOW_X)), "and its edges")
	assert_eq(_land(_generator(), Vector2i(4, 2)).trees, forest.trees, "the same trees every time")
	assert_ne(_land(_generator(OTHER_SEED), Vector2i(4, 2)).trees, forest.trees, "other trees for another seed")
	var bare: BusanMapSettings = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	bare.forest_tree_per_10000 = 0
	bare.green_tree_per_10000 = 0
	assert_eq(_land(_generator(SEED, PackedStringArray([BusanTestPacks.REGION_A]), bare), Vector2i(4, 2)).trees.size(), 0)
	# Without zombies in the settings there are none.
	var empty: ProceduralMapSettings = _settings().duplicate(true) as ProceduralMapSettings
	empty.town_zombies_per_cell_max = 0
	assert_eq(_generator(SEED, PackedStringArray([BusanTestPacks.REGION_A]), null, empty).plan_cell(Vector2i(2, 2)).zombie_positions.size(), 0)


## BSN-20: a new character does not start among zombies.
func test_no_first_zombie_stands_near_the_start() -> void:
	var crowded: ProceduralMapSettings = _settings().duplicate(true) as ProceduralMapSettings
	crowded.town_zombies_per_cell_max = 30
	crowded.town_zombie_percent = 100
	var cells: Array[Vector2i] = _cells_of(A_CELLS)
	var near_by_radius: Dictionary[float, int] = {}
	for radius: float in [0.0, 40.0, 75.0]:
		var busan: BusanMapSettings = BusanTestPacks.settings(BusanTestPacks.standard_directory())
		busan.spawn_safe_radius_m = radius
		var generator: BusanMapGenerator = _generator(SEED, PackedStringArray([BusanTestPacks.REGION_A]), busan, crowded)
		var start: Vector3 = generator.spawn_position()
		var nearest: float = INF
		var within_75: int = 0
		var total: int = 0
		for cell: Vector2i in cells:
			for position: Vector3 in generator.plan_cell(cell).zombie_positions:
				total += 1
				nearest = minf(nearest, position.distance_to(start))
				if position.distance_to(start) < 75.0:
					within_75 += 1
		near_by_radius[radius] = within_75
		print("[busan] start radius %.0f m: %d first zombies, nearest %.1f m from the start, %d within 75 m" % [radius, total, nearest, within_75])
		assert_true(total > 0, "cells away from the start keep their zombies (radius %.0f)" % radius)
		assert_true(nearest >= radius, "no first zombie nearer than %.0f m to the start (nearest %.1f)" % [radius, nearest])
	assert_true(near_by_radius[0.0] > 0, "without the rule zombies do stand near the start (the rule is what keeps them away)")
	assert_eq(near_by_radius[75.0], 0)
	var wrong: BusanMapSettings = BusanMapSettings.new()
	wrong.spawn_safe_radius_m = -1.0
	assert_false(wrong.validate().is_empty(), "a negative radius is refused")
	var other: BusanMapSettings = BusanMapSettings.new()
	other.spawn_safe_radius_m = 41.0
	assert_ne(other.geometry_numbers(), BusanMapSettings.new().geometry_numbers(), "the radius is part of the layout fingerprint")
	if not FileAccess.file_exists(SHIPPED.path_join(BusanMapIndex.FILE_NAME)):
		print("[busan] SKIPPED: no shipped region index at %s" % SHIPPED)
		return
	var shipped_index: BusanMapIndex = BusanMapIndex.load_directory(SHIPPED)
	var shipped: BusanRegionSet = BusanRegionSet.open(shipped_index, shipped_index.default_ids())
	assert_true(shipped.is_usable(), "the shipped default region opens")
	if not shipped.is_usable():
		return
	var tuning: BusanMapSettings = BusanMapSettings.load_or_default()
	var real: BusanMapGenerator = BusanMapGenerator.new(_settings(), tuning, shipped, SEED, CELL_M, Vector2(-HALF_EXTENT_M, -HALF_EXTENT_M), Vector2(HALF_EXTENT_M, HALF_EXTENT_M), HALF_EXTENT_M, 1.0)
	var real_start: Vector3 = real.spawn_position()
	var real_nearest: float = INF
	var real_total: int = 0
	var pack: BusanMapPack = shipped.packs[0]
	for x: int in range(pack.cell_min.x, pack.cell_max.x + 1):
		for z: int in range(pack.cell_min.y, pack.cell_max.y + 1):
			for position: Vector3 in real.plan_cell(Vector2i(x, z)).zombie_positions:
				real_total += 1
				real_nearest = minf(real_nearest, position.distance_to(real_start))
	print("[busan] shipped default region: %d first zombies, nearest %.1f m from the start %s (setting %.0f m)" % [real_total, real_nearest, str(real_start), tuning.spawn_safe_radius_m])
	assert_true(real_total > 0)
	assert_true(real_nearest >= tuning.spawn_safe_radius_m, "the shipped map starts away from its first zombies")


func test_shops_get_invented_signs_and_homes_none() -> void:
	var generator: BusanMapGenerator = _both()
	var table: BusanNameTable = BusanNameTable.load_or_default()
	var signs: int = 0
	var cells: Array[Vector2i] = _cells_of(A_CELLS)
	cells.append_array(_cells_of(B_CELLS))
	for cell: Vector2i in cells:
		for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
			var text: String = generator.sign_of(building)
			if ["house", "villa", "apartment", "shed"].has(building.definition.building_type):
				assert_eq(text, "", "a home has no sign")
			elif not text.is_empty():
				signs += 1
				assert_eq(table.banned_word_in(text), "", "the sign '%s'" % text)
				assert_eq(generator.sign_of(building), text, "always the same sign")
				assert_eq(_both().sign_of(building), text, "from any generator")
	assert_true(signs > 0, "the shops of the regions have signs")
	assert_eq(generator.sign_of(null), "")
	var shop: ProceduralBuilding = _building_at(generator, Vector2i(188, 118))
	assert_false(generator.sign_of(shop).is_empty(), "a commercial building has a sign: %s" % generator.sign_of(shop))


# ------------------------------------------------------------ the shipped packs

func test_every_building_of_the_shipped_regions_is_sound() -> void:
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
	var generator: BusanMapGenerator = BusanMapGenerator.new(_settings(), BusanMapSettings.load_or_default(), regions, SEED, CELL_M, Vector2(-HALF_EXTENT_M, -HALF_EXTENT_M), Vector2(HALF_EXTENT_M, HALF_EXTENT_M), HALF_EXTENT_M, 1.0)
	assert_true(generator.is_usable())
	for region: int in range(regions.size()):
		var pack: BusanMapPack = regions.packs[region]
		var cells: Array[Vector2i] = _cells_of(Rect2i(pack.cell_min, pack.cell_max - pack.cell_min + Vector2i.ONE))
		var totals: Dictionary = _check_cells(generator, cells, pack.region_id)
		print("[busan] shipped region %s: %d cells, %s" % [pack.region_id, cells.size(), JSON.stringify(totals)])
		assert_true(int(totals["buildings"]) > 0, "%s has buildings" % pack.region_id)
		# Both cells of every border give the same corner heights.
		var differing: int = 0
		for cell: Vector2i in cells:
			var mine: BusanCellTerrain = _land(generator, cell)
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var theirs: BusanCellTerrain = _land(generator, cell + step)
				if theirs.corner_height_cm.is_empty():
					continue
				for along: int in range(TILES + 1):
					if mine.corner_cm(Vector2i(TILES, along) if step.x == 1 else Vector2i(along, TILES)) != theirs.corner_cm(Vector2i(0, along) if step.x == 1 else Vector2i(along, 0)):
						differing += 1
		assert_eq(differing, 0, "%s: both cells of a border give the same heights" % pack.region_id)
		# New characters start on a way of a walkable cell.
		for spawn: Vector2i in pack.spawns:
			assert_true(BusanMapPack.is_way(generator.surface_at(spawn)) and generator.river_kind_at(spawn) == ProceduralRivers.LAND, "%s: spawn tile %s is a way on land" % [pack.region_id, str(spawn)])


# ------------------------------------------------------------ piece lists (2026-12-04)

## The piece lists are worked out once and without the floors when no floors
## are placed: they must be the lists that were worked out every time before.
func test_the_kept_piece_lists_are_the_lists_worked_out_piece_by_piece() -> void:
	var generator: BusanMapGenerator = _generator()
	var parts: int = 0
	for cell: Vector2i in _cells_of(Rect2i(Vector2i(2, 2), Vector2i(3, 2))):
		for building: ProceduralBuilding in _plan(generator, cell).buildings:
			var with_floors: PackedStringArray = []
			var without: PackedStringArray = []
			for piece: Dictionary in building.pieces(true):
				with_floors.append(_piece_key(piece))
				if str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) != building.definition.floor_definition_id:
					without.append(_piece_key(piece))
			var edges: PackedStringArray = []
			for piece: Dictionary in building.pieces(false):
				edges.append(_piece_key(piece))
			assert_eq(edges, without, "without floors: the same pieces in the same order (%s)" % building.building_id())
			assert_eq(with_floors.size(), without.size() + building.definition.tile_count())
			if generator.is_real_building(building):
				assert_true(building.pieces(false).is_read_only(), "a kept list cannot be changed by who asked for it")
		for part: ProceduralBuilding in _plan(generator, cell).placed_buildings():
			if not part is BusanBuildingPart:
				continue
			parts += 1
			var all: PackedStringArray = []
			var wanted: PackedStringArray = []
			for piece: Dictionary in part.pieces(true):
				all.append(_piece_key(piece))
				if str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) != part.definition.floor_definition_id:
					wanted.append(_piece_key(piece))
			var mine: PackedStringArray = []
			for piece: Dictionary in part.pieces(false):
				mine.append(_piece_key(piece))
			assert_eq(mine, wanted, "a part without floors: the same pieces in the same order")
			assert_eq((part as BusanBuildingPart).has_pieces(), not all.is_empty())
	assert_true(parts >= 6, "the test region has buildings across cell borders (%d parts)" % parts)
