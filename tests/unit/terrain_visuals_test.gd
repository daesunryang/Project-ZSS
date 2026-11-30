extends TestCase
## F-34 (docs/09 §15.3.2): the client's placeholder terrain. The pure
## geometry (TerrainPresentation), the looks (TerrainPresentationSettings)
## and the nodes (TerrainVisuals): only cells with something to draw get
## nodes, a few cells per update, only around the focus, far cells are
## freed, nothing is drawn while the terrain is unknown, and what is drawn
## is what the terrain says. Headless: nodes without rendering.

const SEED: int = 20261123
const CELL_M: float = 50.0
## The shipped world: 8 km x 8 km (F-35), cells -80..79.
const HALF_M: float = 4000.0
const MIN_CELL: Vector2i = Vector2i(-80, -80)
const MAX_CELL: Vector2i = Vector2i(79, 79)
const MODULE_M: float = 1.0
const TILES: int = 50
const FLOAT_TOLERANCE: float = 0.0001
## More updates than any test here needs.
const MAX_UPDATES: int = 400

var _parent: Node3D = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_parent = Node3D.new()


func after_each() -> void:
	if is_instance_valid(_parent):
		_parent.free()
	_parent = null
	GameLogger.set_capture(false)


func _server_generator() -> ProceduralMapGenerator:
	return ProceduralMapGenerator.new(ProceduralMapSettings.load_or_null(), SEED, CELL_M, Vector2(-HALF_M, -HALF_M), Vector2(HALF_M, HALF_M), HALF_M, MODULE_M)


func _fragment(generator: ProceduralMapGenerator) -> Dictionary:
	return ClientTerrain.describe({
		ProceduralMapService.KEY_WORLD_SEED: str(generator.world_seed),
		ProceduralMapService.KEY_GENERATOR_VERSION: ProceduralMapGenerator.GENERATOR_VERSION,
		ProceduralMapService.KEY_LEGACY_CELLS: PackedStringArray(),
		ProceduralMapService.KEY_LEGACY_CELLS_2: PackedStringArray(),
		"world_half_extent_m": HALF_M,
		"grid_module_m": MODULE_M,
		"fingerprint": generator.layout_fingerprint(),
		ClientTerrain.KEY_MAP_ID: BusanMapSettings.MAP_ID_PROCEDURAL,
		ClientTerrain.KEY_REGIONS: [],
	})


## A terrain that knows the shipped 8 km map.
func _known_terrain() -> ClientTerrain:
	var settings: WorldCellSettings = WorldCellSettings.new()
	settings.cell_size_m = CELL_M
	settings.bounds_min_m = Vector2(-HALF_M, -HALF_M)
	settings.bounds_max_m = Vector2(HALF_M, HALF_M)
	var map: ClientWorldMap = ClientWorldMap.new()
	map.apply(ClientWorldMap.describe(WorldCellGrid.new(settings)))
	var terrain: ClientTerrain = ClientTerrain.new()
	terrain.bind_map(map)
	terrain.apply(_fragment(_server_generator()))
	return terrain


func _looks(radius: int, margin: int, per_frame: int) -> TerrainPresentationSettings:
	var settings: TerrainPresentationSettings = TerrainPresentationSettings.new()
	settings.radius_cells = radius
	settings.keep_margin_cells = margin
	settings.cells_built_per_frame = per_frame
	return settings


func _middle(cell: Vector2i) -> Vector3:
	return Vector3((float(cell.x) + 0.5) * CELL_M, 0.0, (float(cell.y) + 0.5) * CELL_M)


## Updates until nothing is left to build; returns the number of updates
## that built something.
func _settle(visuals: TerrainVisuals, focus: Vector3) -> int:
	var updates: int = 0
	for attempt: int in range(MAX_UPDATES):
		if visuals.update(focus) == 0:
			break
		updates += 1
	return updates


func _river_cell(generator: ProceduralMapGenerator) -> Vector2i:
	for z: int in range(generator.min_cell().y + 4, generator.max_cell().y - 3):
		for x: int in range(generator.min_cell().x + 4, generator.max_cell().x - 3):
			if not generator.river_mask(Vector2i(x, z)).is_empty():
				return Vector2i(x, z)
	return Vector2i.MAX


func _forest_cell(generator: ProceduralMapGenerator) -> Vector2i:
	for forest: Dictionary in generator.forests():
		var corner: Vector2i = forest[ProceduralMapGenerator.KEY_FOREST_CORNER]
		var terrain: ProceduralCellTerrain = generator.terrain_of(corner)
		if terrain.ground == ProceduralCellTerrain.Ground.FOREST and not terrain.trees.is_empty():
			return corner
	return Vector2i.MAX


## A cell with nothing to draw at all (Vector2i.MAX when there is none).
func _empty_cell(generator: ProceduralMapGenerator) -> Vector2i:
	for x: int in range(generator.min_cell().x, generator.max_cell().x + 1):
		var cell: Vector2i = Vector2i(x, generator.min_cell().y + 1)
		if not TerrainPresentation.has_anything(generator.terrain_of(cell)):
			return cell
	return Vector2i.MAX


## The tiles the rectangles cover, as a mask with `kind` on them.
func _painted(rects: Array[Rect2i], size: int, kind: int) -> PackedByteArray:
	var mask: PackedByteArray = []
	mask.resize(size * size)
	for rect: Rect2i in rects:
		for x: int in range(rect.position.x, rect.end.x):
			for z: int in range(rect.position.y, rect.end.y):
				mask[x + z * size] += kind
	return mask


## `mask` with everything that is not `kind` taken out.
func _only(mask: PackedByteArray, kind: int) -> PackedByteArray:
	var only: PackedByteArray = []
	only.resize(mask.size())
	for index: int in range(mask.size()):
		only[index] = kind if mask[index] == kind else 0
	return only


# ------------------------------------------------------------ pure geometry

func test_the_cell_of_a_position_and_the_cells_around_it() -> void:
	assert_eq(TerrainPresentation.cell_of(Vector3(10.0, 3.0, 99.9), CELL_M), Vector2i(0, 1))
	assert_eq(TerrainPresentation.cell_of(Vector3(-0.1, 0.0, -50.0), CELL_M), Vector2i(-1, -1), "negative coordinates round down")
	assert_eq(TerrainPresentation.cell_of(Vector3(10.0, 0.0, 10.0), 0.0), Vector2i.ZERO, "no cell size, no division")
	assert_eq(TerrainPresentation.cell_distance(Vector2i(2, -3), Vector2i(-1, 1)), 4)
	var low: Vector2i = Vector2i(-40, -40)
	var high: Vector2i = Vector2i(39, 39)
	var around: Array[Vector2i] = TerrainPresentation.wanted_cells(Vector2i(5, -7), 2, low, high)
	assert_eq(around.size(), 25)
	assert_eq(around[0], Vector2i(5, -7), "the nearest first")
	for index: int in range(1, around.size()):
		assert_true(TerrainPresentation.cell_distance(around[index - 1], Vector2i(5, -7)) <= TerrainPresentation.cell_distance(around[index], Vector2i(5, -7)))
	assert_eq(TerrainPresentation.wanted_cells(Vector2i(5, -7), 0, low, high), [Vector2i(5, -7)] as Array[Vector2i])
	assert_eq(TerrainPresentation.wanted_cells(low, 1, low, high).size(), 4, "a corner of the map: only the cells of the map")
	assert_eq(TerrainPresentation.wanted_cells(Vector2i(500, 500), 2, low, high).size(), 0, "far outside the map")
	assert_eq(TerrainPresentation.wanted_cells(Vector2i(0, 0), -1, low, high).size(), 0)


func test_tiles_of_one_kind_become_a_few_rectangles_that_cover_them_exactly() -> void:
	var w: int = ProceduralCellTerrain.WATER
	var b: int = ProceduralCellTerrain.BRIDGE
	var mask: PackedByteArray = [
		0, w, w, 0,
		0, w, w, 0,
		b, b, b, b,
		w, w, 0, w,
	]
	var water: Array[Rect2i] = TerrainPresentation.kind_rects(mask, 4, w)
	assert_eq(water, [Rect2i(1, 0, 2, 2), Rect2i(0, 3, 2, 1), Rect2i(3, 3, 1, 1)] as Array[Rect2i], "equal runs below each other are one rectangle")
	assert_eq(TerrainPresentation.rects_area(water), 7)
	assert_eq(TerrainPresentation.kind_rects(mask, 4, b), [Rect2i(0, 2, 4, 1)] as Array[Rect2i])
	assert_eq(TerrainPresentation.kind_rects(mask, 4, ProceduralCellTerrain.TREE).size(), 0, "a kind that is not there")
	assert_eq(TerrainPresentation.kind_rects(mask, 5, w).size(), 0, "a mask of another size is not read")
	assert_eq(TerrainPresentation.kind_rects(PackedByteArray(), 0, w).size(), 0)
	assert_eq(TerrainPresentation.kind_rects(PackedByteArray(), 50, w).size(), 0, "a cell without a river")
	# A real river cell: the rectangles are the water, tile for tile.
	var generator: ProceduralMapGenerator = _server_generator()
	var cell: Vector2i = _river_cell(generator)
	assert_ne(cell, Vector2i.MAX)
	var terrain: ProceduralCellTerrain = generator.terrain_of(cell)
	for kind: int in [w, b]:
		var rects: Array[Rect2i] = TerrainPresentation.kind_rects(terrain.river, TILES, kind)
		assert_true(_painted(rects, TILES, kind) == _only(terrain.river, kind), "kind %d: every tile once, nothing else" % kind)
		assert_eq(TerrainPresentation.rects_area(rects), terrain.river.count(kind))
	var water_rects: int = TerrainPresentation.kind_rects(terrain.river, TILES, w).size()
	assert_true(water_rects >= 1 and water_rects < terrain.water_tile_count(), "%d rectangles for %d water tiles" % [water_rects, terrain.water_tile_count()])


func test_street_strips_lie_along_the_borders_that_are_streets() -> void:
	assert_eq(TerrainPresentation.road_rects(0, 3, TILES).size(), 0)
	assert_eq(TerrainPresentation.road_rects(ProceduralCellTerrain.ROAD_LOW_Z, 3, TILES), [Rect2i(0, 0, TILES, 3)] as Array[Rect2i])
	assert_eq(TerrainPresentation.road_rects(ProceduralCellTerrain.ROAD_HIGH_X, 3, TILES), [Rect2i(TILES - 3, 0, 3, TILES)] as Array[Rect2i])
	assert_eq(TerrainPresentation.road_rects(ProceduralCellTerrain.ROAD_LOW_X | ProceduralCellTerrain.ROAD_HIGH_Z, 3, TILES), [Rect2i(0, TILES - 3, TILES, 3), Rect2i(0, 0, 3, TILES - 3)] as Array[Rect2i])
	var all: int = ProceduralCellTerrain.ROAD_LOW_Z | ProceduralCellTerrain.ROAD_HIGH_X | ProceduralCellTerrain.ROAD_HIGH_Z | ProceduralCellTerrain.ROAD_LOW_X
	var ring: Array[Rect2i] = TerrainPresentation.road_rects(all, 3, TILES)
	assert_eq(ring.size(), 4)
	assert_eq(TerrainPresentation.rects_area(ring), TILES * TILES - (TILES - 6) * (TILES - 6), "a ring three tiles wide")
	assert_eq(_painted(ring, TILES, 1).count(2), 0, "the corners are covered once")
	assert_eq(TerrainPresentation.road_rects(all, 0, TILES).size(), 0)
	assert_eq(TerrainPresentation.rects_area(TerrainPresentation.road_rects(all, 1000, 10)), 100, "never wider than half the cell")
	assert_eq(TerrainPresentation.road_rects(all, 3, 0).size(), 0)


func test_rectangles_become_flat_quads_in_metres() -> void:
	assert_eq(TerrainPresentation.quad_arrays([] as Array[Rect2i], 1.0, 0.1), [])
	var arrays: Array = TerrainPresentation.quad_arrays([Rect2i(1, 2, 3, 4), Rect2i(0, 0, 1, 1)] as Array[Rect2i], 2.0, 0.25)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	assert_eq(vertices.size(), 8)
	assert_eq(indices.size(), 12)
	assert_eq((arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size(), 8)
	assert_eq(vertices[0], Vector3(2.0, 0.25, 4.0))
	assert_eq(vertices[2], Vector3(8.0, 0.25, 12.0))
	assert_eq(indices[6], 4, "the second rectangle uses its own corners")
	for index: int in indices:
		assert_true(index >= 0 and index < vertices.size())


func test_a_tree_stands_in_the_middle_of_its_tile_and_always_looks_the_same() -> void:
	assert_eq(TerrainPresentation.tile_center(0, TILES, 1.0), Vector3(0.5, 0.0, 0.5))
	assert_eq(TerrainPresentation.tile_center(TILES + 2, TILES, 1.0), Vector3(2.5, 0.0, 1.5))
	assert_eq(TerrainPresentation.tile_center(3, 2, 4.0), Vector3(6.0, 0.0, 6.0))
	assert_eq(TerrainPresentation.tile_center(3, 0, 1.0), Vector3.ZERO)
	assert_eq(TerrainPresentation.cell_origin(Vector2i(-2, 3), CELL_M), Vector3(-100.0, 0.0, 150.0))
	assert_eq(TerrainPresentation.tile_position(Vector2i(-2, 3), TILES + 2, TILES, 1.0), Vector3(-97.5, 0.0, 151.5))
	var cell: Vector2i = Vector2i(7, -9)
	var scales: Dictionary[int, bool] = {}
	for index: int in range(0, TILES * TILES, 37):
		var transform: Transform3D = TerrainPresentation.tree_transform(cell, index, TILES, 1.0, 0.8, 1.25)
		assert_eq(transform, TerrainPresentation.tree_transform(cell, index, TILES, 1.0, 0.8, 1.25))
		assert_true(transform.origin.is_equal_approx(TerrainPresentation.tile_center(index, TILES, 1.0)))
		var factor: float = transform.basis.get_scale().x
		assert_true(factor >= 0.8 - FLOAT_TOLERANCE and factor <= 1.25 + FLOAT_TOLERANCE, "scale %f" % factor)
		assert_true(absf(transform.basis.get_scale().y - factor) < FLOAT_TOLERANCE, "the same on every axis")
		scales[roundi(factor * 1000.0)] = true
	assert_true(scales.size() > 4, "trees differ")
	assert_true(TerrainPresentation.tile_hash(cell, 5) >= 0)
	assert_ne(TerrainPresentation.tile_hash(cell, 5), TerrainPresentation.tile_hash(cell + Vector2i(1, 0), 5))


# ------------------------------------------------------------ the looks

func test_the_shipped_looks_are_valid_and_bad_ones_are_named() -> void:
	assert_eq(TerrainPresentationSettings.new().validate().size(), 0)
	assert_true(ResourceLoader.exists(TerrainPresentationSettings.DEFAULT_PATH))
	var shipped: TerrainPresentationSettings = TerrainPresentationSettings.load_or_default()
	assert_eq(shipped.validate().size(), 0)
	assert_true(shipped.resource_path == TerrainPresentationSettings.DEFAULT_PATH, "the file was loaded, not the defaults")
	var fallback: TerrainPresentationSettings = TerrainPresentationSettings.load_or_default("res://data/tuning/no_such_terrain_settings.tres")
	assert_eq(fallback.validate().size(), 0)
	var bad: TerrainPresentationSettings = TerrainPresentationSettings.new()
	bad.radius_cells = -1
	bad.cells_built_per_frame = 0
	bad.water_height_m = 0.0
	bad.tree_scale_min = 2.0
	bad.tree_scale_max = 1.0
	bad.tree_sides = 2
	bad.tree_trunk_height_m = 0.0
	bad.tree_crown_base_m = NAN
	assert_eq(bad.validate().size(), 7)


# ------------------------------------------------------------ the nodes

func test_nothing_is_drawn_while_the_terrain_is_unknown() -> void:
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(1, 0, 4))
	assert_not_null(visuals.root())
	assert_eq(visuals.root().get_parent(), _parent, "the terrain has a node of its own")
	assert_eq(visuals.update(Vector3.ZERO), 0, "no terrain bound")
	var terrain: ClientTerrain = ClientTerrain.new()
	visuals.bind(terrain)
	assert_eq(visuals.update(Vector3.ZERO), 0, "the terrain is unknown")
	assert_eq(visuals.node_count(), 0)
	assert_eq(visuals.cell_count(), 0)


func test_the_cells_around_the_focus_are_built_a_few_per_update() -> void:
	var terrain: ClientTerrain = _known_terrain()
	assert_true(terrain.is_known())
	var generator: ProceduralMapGenerator = terrain.generator()
	var center: Vector2i = _river_cell(generator)
	assert_ne(center, Vector2i.MAX)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(2, 1, 3))
	visuals.bind(terrain)
	assert_eq(visuals.update(_middle(center), false), 0, "the local player is not in the world")
	assert_eq(visuals.cell_count(), 0)
	assert_eq(visuals.update(_middle(center)), 3, "three cells per update")
	assert_eq(visuals.cell_count(), 3)
	assert_true(visuals.has_cell(center), "the nearest first")
	assert_eq(visuals.pending_count(), 22)
	assert_eq(_settle(visuals, _middle(center)), 8, "25 cells, three at a time")
	assert_eq(visuals.cell_count(), 25)
	assert_eq(visuals.pending_count(), 0)
	assert_eq(visuals.built_cell_total, 25)
	assert_eq(visuals.update(_middle(center)), 0, "nothing more to do")
	# What stands there is what the terrain says, cell by cell.
	var nodes: int = 0
	var trees: int = 0
	var water: int = 0
	var bridges: int = 0
	var drawn_water: int = 0
	var drawn_bridges: int = 0
	for cell: Vector2i in TerrainPresentation.wanted_cells(center, 2, generator.min_cell(), generator.max_cell()):
		var land: ProceduralCellTerrain = generator.terrain_of(cell)
		var visual: TerrainVisuals.CellVisual = visuals.visual_of(cell)
		assert_not_null(visual, "cell %s" % str(cell))
		if visual == null:
			continue
		var what: String = "cell %s" % str(cell)
		assert_eq(visual.tree_count, land.trees.size(), what)
		assert_eq(visual.trees != null, not land.trees.is_empty(), what)
		assert_eq(visual.water_tiles, land.water_tile_count(), what)
		assert_eq(visual.bridge_tiles, land.bridge_tile_count(), what)
		assert_eq(visual.tinted, land.ground != ProceduralCellTerrain.Ground.GRASS, what)
		var flat_wanted: bool = land.has_river() or land.ground != ProceduralCellTerrain.Ground.GRASS or land.road_sides != 0
		assert_eq(visual.flat != null, flat_wanted, what)
		if visual.trees != null:
			assert_eq(visual.trees.multimesh.instance_count, land.trees.size(), what)
			assert_eq(visual.trees.position, TerrainPresentation.cell_origin(cell, CELL_M), what)
			assert_eq(str(visual.trees.name), TerrainVisuals.TREES_PREFIX + WorldCellGrid.id_of(cell))
			# Where each instance stands is TerrainPresentation.tree_transform()
			# (tested above): a headless MultiMesh keeps no instance transforms.
			nodes += 1
		if visual.flat != null:
			var surfaces: int = int(visual.tinted) + int(visual.gravel_lane) + int(visual.road_tiles > 0) + int(visual.water_tiles > 0) + int(visual.bridge_tiles > 0)
			assert_eq(visual.flat.mesh.get_surface_count(), surfaces, what)
			assert_eq(visual.flat.position, TerrainPresentation.cell_origin(cell, CELL_M), what)
			nodes += 1
		trees += land.trees.size()
		water += land.water_tile_count()
		bridges += land.bridge_tile_count()
		drawn_water += visual.water_tiles
		drawn_bridges += visual.bridge_tiles
	assert_true(water > 0, "the focus is on a river")
	assert_eq(drawn_water, water, "the drawn water is the water")
	assert_eq(drawn_bridges, bridges)
	assert_eq(visuals.tree_instance_count(), trees, "one instance per tree")
	assert_eq(visuals.node_count(), nodes, "at most two nodes per cell, none for nothing")
	assert_true(visuals.quad_count() > 0 and visuals.quad_count() < water + bridges + 25 * 5, "%d rectangles for %d water and %d bridge tiles" % [visuals.quad_count(), water, bridges])


func test_a_trailer_park_has_a_centered_gravel_strip_clear_of_trailers() -> void:
	var terrain: ClientTerrain = _known_terrain()
	var generator: ProceduralMapGenerator = terrain.generator()
	var lanes: Dictionary[bool, bool] = {}
	for z: int in range(generator.min_cell().y, generator.max_cell().y + 1):
		for x: int in range(generator.min_cell().x, generator.max_cell().x + 1):
			var cell: Vector2i = Vector2i(x, z)
			if generator.district_of(cell) != ProceduralMapGenerator.District.TRAILER:
				continue
			var plan: ProceduralCellPlan = generator.plan_cell(cell)
			if plan.buildings.is_empty():
				continue
			var land: ProceduralCellTerrain = generator.terrain_of(cell, plan)
			var lane: Rect2i = TerrainVisuals.trailer_gravel_rect(plan, land.tiles_per_cell, land.road_tiles)
			var wider_x: bool = lane.size.x > lane.size.y
			if lanes.has(wider_x):
				continue
			lanes[wider_x] = true
			assert_eq(mini(lane.size.x, lane.size.y), ProceduralMapGenerator.TRAILER_LANE_TILES)
			assert_eq(Rect2(lane).get_center(), Vector2.ONE * land.tiles_per_cell * 0.5)
			for lot: ProceduralBuilding in plan.buildings:
				var local: Rect2i = lot.footprint()
				local.position -= cell * land.tiles_per_cell
				assert_false(local.intersects(lane), lot.building_id())
			var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(0, 0, 1))
			visuals.bind(terrain)
			assert_eq(visuals.update(_middle(cell)), 1)
			assert_true(visuals.visual_of(cell).gravel_lane)
			var mesh: Mesh = visuals.visual_of(cell).flat.mesh
			assert_eq((mesh.surface_get_material(1) as StandardMaterial3D).albedo_color, TerrainVisuals.TRAILER_GRAVEL_COLOR)
			if lanes.size() == 2:
				return
	assert_eq(lanes.size(), 2)


func test_a_cell_with_nothing_to_draw_gets_no_node() -> void:
	var terrain: ClientTerrain = _known_terrain()
	var cell: Vector2i = _empty_cell(terrain.generator())
	assert_ne(cell, Vector2i.MAX, "the shipped map has plain grass somewhere")
	if cell == Vector2i.MAX:
		return
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(0, 0, 1))
	visuals.bind(terrain)
	assert_eq(visuals.update(_middle(cell)), 1)
	assert_eq(visuals.cell_count(), 1, "it was worked out")
	assert_eq(visuals.node_count(), 0, "and costs nothing")
	assert_null(visuals.visual_of(cell).flat)
	assert_null(visuals.visual_of(cell).trees)
	assert_eq(visuals.update(_middle(cell)), 0, "and is not worked out again")


func test_a_forest_cell_is_a_tinted_ground_and_one_batch_of_trees() -> void:
	var terrain: ClientTerrain = _known_terrain()
	var cell: Vector2i = _forest_cell(terrain.generator())
	assert_ne(cell, Vector2i.MAX)
	var land: ProceduralCellTerrain = terrain.terrain_of(cell)
	var looks: TerrainPresentationSettings = _looks(0, 0, 1)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, looks)
	visuals.bind(terrain)
	assert_eq(visuals.update(_middle(cell)), 1)
	var visual: TerrainVisuals.CellVisual = visuals.visual_of(cell)
	assert_true(visual.tinted)
	assert_eq(visuals.tree_instance_count(), land.trees.size())
	assert_true(visuals.node_count() <= 2)
	var mesh: Mesh = visual.trees.multimesh.mesh
	var model: String = "tree_broadleaf" if TerrainPresentation.tile_hash(cell, 0) % 3 != 0 else "tree_conifer"
	assert_eq(mesh, StyleAModels.mesh_for(model))
	assert_eq(mesh.get_surface_count(), 1, "trunk and crown share one vertex-colored surface")
	assert_true((mesh.surface_get_material(0) as StandardMaterial3D).vertex_color_use_as_albedo, "the GLB face palette modulates the albedo")
	var box: AABB = mesh.get_aabb()
	assert_true(absf(box.position.y) < FLOAT_TOLERANCE, "the tree stands on the ground")
	assert_true(box.end.y > 5.0, "the model has a full canopy")
	assert_eq(visual.flat.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func test_cells_too_far_from_the_focus_are_freed_and_the_margin_keeps_the_near_ones() -> void:
	var terrain: ClientTerrain = _known_terrain()
	var center: Vector2i = _river_cell(terrain.generator())
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(1, 1, 100))
	visuals.bind(terrain)
	assert_eq(visuals.update(_middle(center)), 9)
	# One cell over: the three cells left behind are within the margin.
	assert_eq(visuals.update(_middle(center + Vector2i(1, 0))), 3)
	assert_eq(visuals.cell_count(), 12)
	assert_eq(visuals.freed_cell_total, 0)
	assert_true(visuals.has_cell(center + Vector2i(-1, 0)))
	# One more: the first column is three cells away now.
	assert_eq(visuals.update(_middle(center + Vector2i(2, 0))), 3)
	assert_eq(visuals.freed_cell_total, 3)
	assert_false(visuals.has_cell(center + Vector2i(-1, 0)))
	assert_eq(visuals.cell_count(), 12)
	# Far away: everything that was there is gone.
	var far: Vector2i = center + Vector2i(0, 4)
	visuals.update(_middle(far))
	assert_eq(visuals.cell_count(), 9)
	for cell: Vector2i in TerrainPresentation.wanted_cells(far, 1, MIN_CELL, MAX_CELL):
		assert_true(visuals.has_cell(cell))
	var nodes: int = 0
	for cell: Vector2i in TerrainPresentation.wanted_cells(far, 1, MIN_CELL, MAX_CELL):
		nodes += int(visuals.visual_of(cell).flat != null) + int(visuals.visual_of(cell).trees != null)
	assert_eq(visuals.node_count(), nodes, "no node of a freed cell is left")
	# Beyond the map: nothing to build, and what is too far is freed.
	assert_eq(visuals.update(Vector3(HALF_M * 3.0, 0.0, 0.0)), 0)
	assert_eq(visuals.cell_count(), 0)
	assert_eq(visuals.node_count(), 0)
	# At a corner of the map only the cells of the map.
	assert_eq(visuals.update(Vector3(-HALF_M + 1.0, 0.0, -HALF_M + 1.0)), 4)


func test_everything_is_freed_when_the_terrain_changes_or_becomes_unknown() -> void:
	var terrain: ClientTerrain = _known_terrain()
	var generator: ProceduralMapGenerator = _server_generator()
	var center: Vector2i = _river_cell(generator)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(1, 1, 100))
	visuals.bind(terrain)
	visuals.update(_middle(center))
	assert_true(visuals.node_count() > 0)
	visuals.bind(terrain)
	assert_true(visuals.node_count() > 0, "the same terrain bound again changes nothing")
	# The server has no generated map any more (another join).
	terrain.apply({})
	assert_eq(visuals.node_count(), 0)
	assert_eq(visuals.cell_count(), 0)
	assert_eq(visuals.update(_middle(center)), 0)
	# Known again: built again from nothing.
	terrain.apply(_fragment(generator))
	assert_eq(visuals.node_count(), 0, "not before the next update")
	assert_eq(visuals.update(_middle(center)), 9)
	var nodes: int = visuals.node_count()
	assert_true(nodes > 0)
	# A description this client cannot draw.
	var other: Dictionary = _fragment(generator)
	other[ClientTerrain.KEY_WORLD_SEED] = str(SEED + 1)
	terrain.apply(other)
	assert_false(terrain.is_known())
	assert_eq(visuals.node_count(), 0, "a map that may be wrong is not drawn")
	# Another terrain bound: the old one no longer clears anything.
	terrain.apply(_fragment(generator))
	visuals.update(_middle(center))
	assert_eq(visuals.node_count(), nodes)
	visuals.bind(ClientTerrain.new())
	assert_eq(visuals.node_count(), 0)
	terrain.apply({})
	assert_eq(visuals.update(_middle(center)), 0)
