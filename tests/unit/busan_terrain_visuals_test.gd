extends TestCase
## busan-phase0, the looks of the real Busan map on a client
## (notes/busan-phase0.md "2026-12-03 화면"): GroundHeight (the drawn height
## of the ground), BusanTerrainGeometry (pure geometry) and
## BusanTerrainVisuals (the nodes, through TerrainVisuals). Synthetic packs
## (BusanTestPacks). Headless: nodes without rendering.
## Behaviour under test:
##   - GroundHeight is 0 everywhere without a terrain, with an unknown one
##     and on the procedural map; on a Busan map it is the generator's
##     height, continuous across tiles and cells, and 0 again once unbound;
##   - the ground mesh has a vertex per tile corner at that corner's height
##     in a walked cell and one per 5 m in a backdrop cell, faces up, and
##     its texture shows streets as streets;
##   - steps get slabs where they rise, blocked steps in the ground get
##     boxes beside them, a building of several storeys gets a shell above
##     its eaves and one of a single storey none;
##   - a shop sign hangs outside its door, says what the generator says,
##     and no sign uses a banned word;
##   - a drawn cell is one ground mesh with at most one batch of boxes and
##     one of shells under it; the shell of the building the player stands
##     in is taken away; only near signs have text, never more than the
##     pool; cells that are freed are forgotten;
##   - on the procedural map nothing of this is made.

const SEED: int = 20261130
const CELL_M: float = 50.0
const HALF_M: float = 4000.0
const MODULE_M: float = 1.0
const TILES: int = BusanTestPacks.TILES
const TOLERANCE: float = 0.0001
const MAX_UPDATES: int = 400
## Cell (2,2) of test_a: buildings, a lot, the street. Cell (4,3): steps.
const TOWN_CELL: Vector2i = Vector2i(2, 2)
const STEPS_CELL: Vector2i = Vector2i(4, 3)
const BACKDROP_CELL: Vector2i = Vector2i(1, 2)
const STREET_TILE: Vector2i = Vector2i(110, 129)

var _parent: Node3D = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_parent = Node3D.new()
	GroundHeight.bind(null)


func after_each() -> void:
	GroundHeight.bind(null)
	if is_instance_valid(_parent):
		_parent.free()
	_parent = null
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _generator() -> BusanMapGenerator:
	var directory: String = BusanTestPacks.standard_directory()
	var regions: BusanRegionSet = BusanRegionSet.open(BusanMapIndex.load_directory(directory), PackedStringArray([BusanTestPacks.REGION_A]))
	if not regions.is_usable():
		fail("test setup: the synthetic regions cannot be opened: %s" % regions.error)
	return BusanMapGenerator.new(ProceduralMapSettings.load_or_null(), BusanTestPacks.settings(directory), regions, SEED, CELL_M, Vector2(-HALF_M, -HALF_M), Vector2(HALF_M, HALF_M), HALF_M, MODULE_M)


func _map() -> ClientWorldMap:
	var settings: WorldCellSettings = WorldCellSettings.new()
	settings.cell_size_m = CELL_M
	settings.bounds_min_m = Vector2(-HALF_M, -HALF_M)
	settings.bounds_max_m = Vector2(HALF_M, HALF_M)
	var map: ClientWorldMap = ClientWorldMap.new()
	map.apply(ClientWorldMap.describe(WorldCellGrid.new(settings)))
	return map


func _fragment(generator: ProceduralMapGenerator, busan: bool) -> Dictionary:
	return ClientTerrain.describe({
		ProceduralMapService.KEY_WORLD_SEED: str(generator.world_seed),
		ProceduralMapService.KEY_GENERATOR_VERSION: ProceduralMapGenerator.GENERATOR_VERSION,
		ProceduralMapService.KEY_LEGACY_CELLS: PackedStringArray(),
		ProceduralMapService.KEY_LEGACY_CELLS_2: PackedStringArray(),
		ClientTerrain.KEY_HALF_EXTENT: HALF_M,
		ClientTerrain.KEY_MODULE: MODULE_M,
		ClientTerrain.KEY_FINGERPRINT: generator.layout_fingerprint(),
		ClientTerrain.KEY_MAP_ID: BusanMapSettings.MAP_ID_BUSAN if busan else BusanMapSettings.MAP_ID_PROCEDURAL,
		ClientTerrain.KEY_REGIONS: (generator as BusanMapGenerator).regions().rows() if busan else [],
	})


## A client terrain that knows the synthetic Busan world.
func _busan_terrain() -> ClientTerrain:
	var terrain: ClientTerrain = ClientTerrain.new(null, BusanTestPacks.settings(BusanTestPacks.standard_directory()))
	terrain.bind_map(_map())
	terrain.apply(_fragment(_generator(), true))
	if not terrain.is_known():
		fail("test setup: the Busan terrain is unknown: %s" % terrain.reason())
	return terrain


## A client terrain that knows the shipped procedural map.
func _procedural_terrain() -> ClientTerrain:
	var terrain: ClientTerrain = ClientTerrain.new()
	terrain.bind_map(_map())
	terrain.apply(_fragment(ProceduralMapGenerator.new(ProceduralMapSettings.load_or_null(), SEED, CELL_M, Vector2(-HALF_M, -HALF_M), Vector2(HALF_M, HALF_M), HALF_M, MODULE_M), false))
	if not terrain.is_known():
		fail("test setup: the procedural terrain is unknown: %s" % terrain.reason())
	return terrain


func _looks(radius: int) -> TerrainPresentationSettings:
	var settings: TerrainPresentationSettings = TerrainPresentationSettings.new()
	settings.radius_cells = radius
	settings.keep_margin_cells = 0
	settings.cells_built_per_frame = 4
	return settings


func _draw(visuals: TerrainVisuals, focus: Vector3) -> void:
	for _update: int in range(MAX_UPDATES):
		visuals.update(focus, true)
		if visuals.pending_count() == 0:
			return
	fail("the terrain around %s was not drawn in %d updates" % [focus, MAX_UPDATES])


func _middle_of(cell: Vector2i) -> Vector3:
	return Vector3((float(cell.x) + 0.5) * CELL_M, 0.0, (float(cell.y) + 0.5) * CELL_M)


func _land(generator: BusanMapGenerator, cell: Vector2i) -> BusanCellTerrain:
	return generator.terrain_of(cell) as BusanCellTerrain


## The first building of the cells of test_a that `wanted` accepts.
func _find_building(generator: BusanMapGenerator, wanted: Callable) -> ProceduralBuilding:
	for x: int in range(2, 5):
		for z: int in range(2, 4):
			for building: ProceduralBuilding in generator.plan_cell(Vector2i(x, z)).buildings:
				if wanted.call(building):
					return building
	return null


# ------------------------------------------------------------ GroundHeight

func test_the_ground_is_flat_without_a_busan_map() -> void:
	var somewhere: Vector3 = Vector3(123.4, 0.0, 135.6)
	assert_true(GroundHeight.is_flat(), "nothing bound")
	assert_eq(GroundHeight.at(somewhere), 0.0)
	assert_eq(GroundHeight.lifted(somewhere), somewhere)
	var unknown: ClientTerrain = ClientTerrain.new()
	GroundHeight.bind(unknown)
	assert_true(GroundHeight.is_flat(), "an unknown terrain")
	assert_eq(GroundHeight.at(somewhere), 0.0)
	var procedural: ClientTerrain = _procedural_terrain()
	GroundHeight.bind(procedural)
	assert_true(GroundHeight.is_flat(), "the procedural map has no heights")
	for place: Vector3 in [somewhere, Vector3.ZERO, Vector3(-950.5, 0.0, 3120.25), Vector3(3999.0, 0.0, -3999.0)]:
		assert_eq(GroundHeight.at(place), 0.0, "procedural map at %s" % place)
		assert_eq(GroundHeight.lifted(place), place)
		assert_eq(GroundHeight.flattened(place + Vector3.UP * 4.0, place), place + Vector3.UP * 4.0)


func test_the_ground_follows_the_heights_of_a_busan_map() -> void:
	var terrain: ClientTerrain = _busan_terrain()
	var generator: BusanMapGenerator = terrain.generator() as BusanMapGenerator
	var before: int = GroundHeight.revision()
	GroundHeight.bind(terrain)
	assert_ne(GroundHeight.revision(), before, "binding changes the revision")
	assert_false(GroundHeight.is_flat())
	var places: Array[Vector3] = [Vector3(110.5, 0.0, 129.5), Vector3(160.25, 0.0, 129.75), Vector3(187.3, 0.0, 165.9), Vector3(226.5, 0.0, 150.5), Vector3(149.999, 7.0, 120.0), Vector3(150.0, 0.0, 120.0)]
	for place: Vector3 in places:
		assert_true(absf(GroundHeight.at(place) - generator.height_at(place)) <= TOLERANCE, "the generator's height at %s" % place)
		assert_true(GroundHeight.at(place) > 0.0, "the synthetic ground is above 0 at %s" % place)
		assert_true(absf(GroundHeight.lifted(place).y - place.y - GroundHeight.at(place)) <= TOLERANCE)
		assert_eq(Vector2(GroundHeight.lifted(place).x, GroundHeight.lifted(place).z), Vector2(place.x, place.z), "only y is changed")
	# A tile corner has the height of that corner, and nothing jumps at a
	# border of cells.
	var corner_cm: int = _land(generator, TOWN_CELL).corner_cm(Vector2i(10, 29))
	assert_true(absf(GroundHeight.at(Vector3(110.0, 0.0, 129.0)) - float(corner_cm) / 100.0) <= TOLERANCE)
	assert_true(absf(GroundHeight.at(Vector3(149.9999, 0.0, 129.5)) - GroundHeight.at(Vector3(150.0001, 0.0, 129.5))) <= 0.01, "continuous across the border of two cells")
	assert_true(absf(GroundHeight.flattened(Vector3(110.5, 20.0, 129.5), Vector3(110.5, 0.0, 129.5)).y - 20.0 + GroundHeight.at(Vector3(110.5, 0.0, 129.5))) <= TOLERANCE)
	# A cell no pack has: the flat ground.
	assert_eq(GroundHeight.at(Vector3(-2000.0, 0.0, 2000.0)), 0.0)
	var bound: int = GroundHeight.revision()
	terrain.clear()
	assert_true(GroundHeight.is_flat(), "the terrain became unknown")
	assert_ne(GroundHeight.revision(), bound)
	assert_eq(GroundHeight.at(places[0]), 0.0)
	GroundHeight.unbind(terrain)
	assert_true(GroundHeight.is_flat())


func test_unbinding_another_terrain_changes_nothing() -> void:
	var terrain: ClientTerrain = _busan_terrain()
	GroundHeight.bind(terrain)
	GroundHeight.unbind(ClientTerrain.new())
	assert_false(GroundHeight.is_flat())
	GroundHeight.unbind(terrain)
	assert_true(GroundHeight.is_flat())


# ------------------------------------------------------------ geometry

func test_the_ground_mesh_has_a_vertex_per_tile_corner_at_its_height() -> void:
	var generator: BusanMapGenerator = _generator()
	var land: BusanCellTerrain = _land(generator, TOWN_CELL)
	assert_true(land.walkable)
	assert_eq(BusanTerrainGeometry.ground_vertex_count(TILES, 1), 2601)
	assert_eq(BusanTerrainGeometry.ground_triangle_count(TILES, 1), 5000)
	var arrays: Array = BusanTerrainGeometry.ground_arrays(land, MODULE_M, 1)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	assert_eq(vertices.size(), 2601)
	assert_eq(normals.size(), 2601)
	assert_eq(uvs.size(), 2601)
	assert_eq(indices.size(), 5000 * 3)
	var row: int = TILES + 1
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(50, 0), Vector2i(0, 50), Vector2i(50, 50), Vector2i(10, 29), Vector2i(33, 7)]:
		var vertex: Vector3 = vertices[corner.x + corner.y * row]
		assert_true(vertex.is_equal_approx(Vector3(float(corner.x), float(land.corner_cm(corner)) / 100.0, float(corner.y))), "corner %s" % corner)
	assert_eq(uvs[0], Vector2.ZERO)
	assert_eq(uvs[uvs.size() - 1], Vector2.ONE)
	for index: int in range(normals.size()):
		if absf(normals[index].length() - 1.0) > 0.001 or normals[index].y <= 0.0:
			fail("normal %d is not a unit vector that points up: %s" % [index, normals[index]])
			break
	# Every triangle shows its front to the sky (clockwise seen from above).
	@warning_ignore("integer_division")
	for triangle: int in range(indices.size() / 3):
		var a: Vector3 = vertices[indices[triangle * 3]]
		var b: Vector3 = vertices[indices[triangle * 3 + 1]]
		var c: Vector3 = vertices[indices[triangle * 3 + 2]]
		if (c - a).cross(b - a).y <= 0.0:
			fail("triangle %d faces down" % triangle)
			break


func test_a_backdrop_cell_has_a_coarse_ground_mesh() -> void:
	var generator: BusanMapGenerator = _generator()
	var land: BusanCellTerrain = _land(generator, BACKDROP_CELL)
	assert_true(land.backdrop)
	var settings: BusanPresentationSettings = BusanPresentationSettings.new()
	assert_eq(settings.validate(), PackedStringArray())
	assert_eq(BusanTerrainGeometry.ground_vertex_count(TILES, settings.backdrop_step_tiles), 121)
	assert_eq(BusanTerrainGeometry.ground_triangle_count(TILES, settings.backdrop_step_tiles), 200)
	var arrays: Array = BusanTerrainGeometry.ground_arrays(land, MODULE_M, settings.backdrop_step_tiles)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_eq(vertices.size(), 121)
	assert_true(vertices[120].is_equal_approx(Vector3(50.0, float(land.corner_cm(Vector2i(50, 50))) / 100.0, 50.0)))
	assert_true(vertices[1].is_equal_approx(Vector3(5.0, float(land.corner_cm(Vector2i(5, 0))) / 100.0, 0.0)))
	# A step that does not divide the cell falls back to every corner.
	assert_eq(BusanTerrainGeometry.ground_vertex_count(TILES, 7), 2601)
	# The two cells of a border give the same heights along it.
	var town: PackedVector3Array = BusanTerrainGeometry.ground_arrays(_land(generator, TOWN_CELL), MODULE_M, 1)[Mesh.ARRAY_VERTEX]
	for step: int in range(11):
		assert_true(absf(vertices[10 + step * 11].y - town[step * 5 * (TILES + 1)].y) <= TOLERANCE, "border height %d" % step)
	assert_eq(BusanTerrainGeometry.ground_arrays(_land(generator, Vector2i(-40, -40)), MODULE_M, 1), [], "a cell no pack has")


func test_the_ground_texture_shows_what_the_tiles_are() -> void:
	var generator: BusanMapGenerator = _generator()
	var land: BusanCellTerrain = _land(generator, TOWN_CELL)
	var settings: BusanPresentationSettings = BusanPresentationSettings.new()
	settings.color_variation = 0.0
	var side: int = BusanTerrainGeometry.texture_side(land, settings)
	assert_eq(side, TILES * settings.ground_pixels_per_tile)
	var bytes: PackedByteArray = BusanTerrainGeometry.ground_image_bytes(land, settings)
	assert_eq(bytes.size(), side * side * 3)
	var local: Vector2i = STREET_TILE - TOWN_CELL * TILES
	assert_eq(land.surface_at(local), BusanCellTerrain.SURFACE_ROAD_MINOR, "test setup: a street tile")
	assert_eq(BusanTerrainGeometry.tile_color(land, local.x + local.y * TILES, settings), settings.road_minor_color)
	var at: int = (local.x * settings.ground_pixels_per_tile + local.y * settings.ground_pixels_per_tile * side) * 3
	assert_eq(bytes[at], roundi(settings.road_minor_color.r * 255.0))
	assert_eq(bytes[at + 2], roundi(settings.road_minor_color.b * 255.0))
	# The pond of the standard world (x 105..118, z 160..175) lies in cell (2,3).
	var pond: BusanCellTerrain = _land(generator, Vector2i(2, 3))
	assert_eq(BusanTerrainGeometry.tile_color(pond, 10 + 15 * TILES, settings), settings.water_bed_color)
	# Levelled ground of a building, and the same bytes every time.
	var pads: int = 0
	for index: int in range(TILES * TILES):
		if land.pad[index] != 0 and land.surface[index] == BusanCellTerrain.SURFACE_GROUND:
			pads += 1
			assert_eq(BusanTerrainGeometry.tile_color(land, index, settings), settings.pad_color)
			break
	assert_eq(pads, 1, "test setup: the cell has a building")
	# With the kind of ground of every pixel's tile in a fourth byte (what
	# the ground shader reads): the same colours.
	var with_kind: PackedByteArray = BusanTerrainGeometry.ground_image_bytes(land, settings, true)
	assert_eq(with_kind.size(), side * side * 4)
	var kind_at: int = (local.x * settings.ground_pixels_per_tile + local.y * settings.ground_pixels_per_tile * side) * 4
	assert_eq(with_kind[kind_at], bytes[at])
	assert_eq(with_kind[kind_at + 2], bytes[at + 2])
	assert_eq(with_kind[kind_at + 3], BusanTerrainGeometry.GroundKind.ROAD_MINOR * BusanTerrainGeometry.KIND_ALPHA_STEP)
	assert_eq(BusanTerrainGeometry.tile_kind(pond, 10 + 15 * TILES), BusanTerrainGeometry.GroundKind.WATER_BED)
	for kind: int in BusanTerrainGeometry.GroundKind.values():
		assert_true(kind * BusanTerrainGeometry.KIND_ALPHA_STEP <= 255, "every kind fits a byte")
	settings.color_variation = 0.06
	assert_eq(BusanTerrainGeometry.ground_image_bytes(land, settings), BusanTerrainGeometry.ground_image_bytes(land, settings))
	assert_ne(BusanTerrainGeometry.ground_image_bytes(land, settings), bytes, "pixels vary")
	# A backdrop cell: fewer pixels.
	assert_eq(BusanTerrainGeometry.texture_side(_land(generator, BACKDROP_CELL), settings), TILES * settings.backdrop_pixels_per_tile)


func test_steps_get_slabs_where_they_rise() -> void:
	var generator: BusanMapGenerator = _generator()
	var settings: BusanPresentationSettings = BusanPresentationSettings.new()
	var land: BusanCellTerrain = _land(generator, STEPS_CELL)
	var rising: int = 0
	for index: int in range(TILES * TILES):
		if land.surface[index] == BusanCellTerrain.SURFACE_STEPS:
			rising += 1
	assert_true(rising > 0, "test setup: the cell has steps")
	var boxes: Array[Transform3D] = BusanTerrainGeometry.step_boxes(land, MODULE_M, settings)
	assert_true(not boxes.is_empty(), "steps on a slope get slabs")
	assert_eq(boxes.size() % settings.step_treads_per_tile, 0)
	assert_true(boxes.size() <= rising * settings.step_treads_per_tile)
	for box: Transform3D in boxes:
		var scale: Vector3 = box.basis.get_scale()
		var tile: Vector2i = Vector2i(floori(box.origin.x), floori(box.origin.z))
		if land.surface_at(tile) != BusanCellTerrain.SURFACE_STEPS:
			fail("a slab stands on a tile that is no steps: %s" % tile)
			break
		var top: float = box.origin.y + scale.y * 0.5
		var low: float = 1.0e9
		var high: float = -1.0e9
		for corner: Vector2i in [tile, tile + Vector2i(1, 0), tile + Vector2i(0, 1), tile + Vector2i(1, 1)]:
			low = minf(low, float(land.corner_cm(corner)) / 100.0)
			high = maxf(high, float(land.corner_cm(corner)) / 100.0)
		if top < low - TOLERANCE or top > high + TOLERANCE or scale.y <= 0.0:
			fail("a slab's top (%f) is outside the ground of its tile (%f..%f)" % [top, low, high])
			break
	# Flat steps get none.
	settings.step_min_rise_m = 100.0
	assert_true(BusanTerrainGeometry.step_boxes(land, MODULE_M, settings).is_empty())


func test_blocked_steps_in_the_ground_get_boxes_beside_them() -> void:
	var generator: BusanMapGenerator = _generator()
	var settings: BusanPresentationSettings = BusanPresentationSettings.new()
	var with_walls: int = 0
	for x: int in range(2, 5):
		for z: int in range(2, 4):
			var land: BusanCellTerrain = _land(generator, Vector2i(x, z))
			var boxes: Array[Transform3D] = BusanTerrainGeometry.wall_boxes(land, MODULE_M, settings)
			assert_true(boxes.size() <= land.wall_edge_keys.size() * 2, "at most a box on each side of an edge")
			if land.wall_edge_keys.is_empty():
				assert_true(boxes.is_empty())
				continue
			with_walls += int(not boxes.is_empty())
			for box: Transform3D in boxes:
				var scale: Vector3 = box.basis.get_scale()
				if scale.y < settings.wall_min_rise_m or absf(minf(scale.x, scale.z) - settings.wall_thickness_m) > TOLERANCE or absf(maxf(scale.x, scale.z) - MODULE_M) > TOLERANCE:
					fail("a wall box of cell (%d,%d) has a wrong size: %s" % [x, z, scale])
					break
				if box.origin.x < -1.0 or box.origin.z < -1.0 or box.origin.x > float(TILES) + 1.0 or box.origin.z > float(TILES) + 1.0:
					fail("a wall box of cell (%d,%d) is outside it: %s" % [x, z, box.origin])
					break
				# It stands beside a tile that is not levelled.
				var tile: Vector2i = Vector2i(clampi(floori(box.origin.x), 0, TILES - 1), clampi(floori(box.origin.z), 0, TILES - 1))
				if land.is_pad_at(tile):
					fail("a wall box of cell (%d,%d) stands on levelled ground: %s" % [x, z, box.origin])
					break
	assert_true(with_walls > 0, "the standard world has buildings on sloping ground")


func test_a_tall_building_gets_a_shell_above_its_eaves() -> void:
	var generator: BusanMapGenerator = _generator()
	var settings: BusanPresentationSettings = BusanPresentationSettings.new()
	var tall: ProceduralBuilding = _find_building(generator, func(building: ProceduralBuilding) -> bool: return generator.levels_of(building) >= 3)
	assert_not_null(tall, "test setup: a building of three storeys or more")
	if tall == null:
		return
	var levels: int = generator.levels_of(tall)
	var pad_m: float = generator.tile_height_m(tall.definition.origin_tile)
	var origin: Vector2 = Vector2(tall.cell) * CELL_M
	var boxes: Array[Transform3D] = BusanTerrainGeometry.shell_boxes(tall.definition, levels, pad_m, MODULE_M, origin, settings)
	assert_eq(boxes.size(), BuildingDecorLayout.footprint_parts(tall.definition).size())
	var covered: float = 0.0
	for box: Transform3D in boxes:
		var scale: Vector3 = box.basis.get_scale()
		assert_true(absf(scale.y - float(levels - 1) * settings.storey_height_m) <= TOLERANCE)
		assert_true(absf(box.origin.y - scale.y * 0.5 - (pad_m + BuildingDecorLayout.ROOF_EAVE_M)) <= TOLERANCE, "it starts at the eaves of the first storey")
		covered += (scale.x - settings.shell_outset_m * 2.0) * (scale.z - settings.shell_outset_m * 2.0)
		var middle: Vector2i = Vector2i(floori(box.origin.x + origin.x), floori(box.origin.z + origin.y))
		assert_true(tall.footprint().has_point(middle), "over its own footprint")
	var tiles: int = 0
	for x: int in range(tall.definition.size_tiles.x):
		for z: int in range(tall.definition.size_tiles.y):
			tiles += int(tall.definition.has_tile(Vector2i(x, z)))
	assert_true(absf(covered - float(tiles)) <= 0.01, "the shell covers the footprint exactly")
	assert_true(BusanTerrainGeometry.shell_boxes(tall.definition, 1, pad_m, MODULE_M, origin, settings).is_empty(), "one storey: no shell")
	assert_eq(BusanTerrainGeometry.shell_storeys(100, settings), settings.shell_max_levels - 1)
	assert_eq(BusanTerrainGeometry.shell_storeys(0, settings), 0)


## A building is one colour from the ground to its roof, and its roof lies
## on top of the storeys that are drawn as a shell (not inside them).
func test_the_shell_has_the_colour_of_the_first_storey_and_the_roof_lies_on_top() -> void:
	var settings: BusanPresentationSettings = BusanPresentationSettings.new()
	assert_eq("
".join(settings.validate()), "")
	for profile: String in BuildingDecorLayout.FACADES:
		var facade: String = BuildingDecorLayout.FACADES[profile]
		if not settings.shell_facade_colors.has(facade):
			assert_eq(settings.shell_color_of(profile, "gen_p1_p1_0"), settings.shell_plain_color, "%s has no colour of its own" % facade)
			continue
		var seen: Dictionary[Color, bool] = {}
		for index: int in range(32):
			var building_id: String = "gen_p1_p1_%d" % index
			var tint: Color = BuildingDecorLayout.WALL_TINTS[(building_id.hash() >> 3) % BuildingDecorLayout.WALL_TINTS.size()]
			assert_eq(settings.shell_color_of(profile, building_id), settings.shell_facade_colors[facade] * tint, "%s: the cladding's colour with the building's own tint" % profile)
			seen[tint] = true
		assert_true(seen.size() > 1, "test setup: buildings with different tints")
	for facade: String in ["house_siding", "villa_brick", "apartment_panel"]:
		assert_true(settings.shell_facade_colors.has(facade), "%s has a colour" % facade)
	assert_eq(settings.shell_color_of("store", "gen_p1_p1_0"), settings.shell_plain_color, "a building without cladding: the colour of a plain wall")
	# The roof.
	var generator: BusanMapGenerator = _generator()
	var tall: ProceduralBuilding = _find_building(generator, func(building: ProceduralBuilding) -> bool: return generator.levels_of(building) >= 3)
	var low: ProceduralBuilding = _find_building(generator, func(building: ProceduralBuilding) -> bool: return generator.levels_of(building) == 1)
	assert_not_null(tall, "test setup: a building of three storeys or more")
	assert_not_null(low, "test setup: a building of one storey")
	if tall == null or low == null:
		return
	assert_eq(GroundHeight.roof_lift_m(tall), 0.0, "nothing bound: the roof stays on the eaves")
	GroundHeight.bind(_procedural_terrain())
	assert_eq(GroundHeight.roof_lift_m(tall), 0.0, "the procedural map: the roof stays on the eaves")
	GroundHeight.bind(_busan_terrain())
	var looks: BusanPresentationSettings = BusanPresentationSettings.load_or_default()
	var storeys: int = BusanTerrainGeometry.shell_storeys(generator.levels_of(tall), looks)
	assert_true(storeys >= 2)
	assert_true(absf(GroundHeight.roof_lift_m(tall) - float(storeys) * looks.storey_height_m) <= TOLERANCE, "the roof is lifted by the storeys of the shell")
	var pad_m: float = generator.tile_height_m(tall.definition.origin_tile)
	var boxes: Array[Transform3D] = BusanTerrainGeometry.shell_boxes(tall.definition, generator.levels_of(tall), pad_m, MODULE_M, Vector2.ZERO, looks)
	var top: float = boxes[0].origin.y + boxes[0].basis.get_scale().y * 0.5
	assert_true(absf(pad_m + BuildingDecorLayout.ROOF_EAVE_M + GroundHeight.roof_lift_m(tall) - top) <= TOLERANCE, "exactly onto the top of the shell")
	assert_eq(GroundHeight.roof_lift_m(low), 0.0, "one storey: the roof stays on the eaves")
	assert_eq(GroundHeight.roof_lift_m(null), 0.0, "a hand-made building")


func test_a_shop_sign_hangs_outside_its_door_and_uses_no_banned_word() -> void:
	var generator: BusanMapGenerator = _generator()
	var settings: BusanPresentationSettings = BusanPresentationSettings.new()
	var table: BusanNameTable = BusanNameTable.load_or_default()
	var shops: int = 0
	for x: int in range(2, 5):
		for z: int in range(2, 4):
			for building: ProceduralBuilding in generator.plan_cell(Vector2i(x, z)).buildings:
				var text: String = generator.sign_of(building)
				if text.is_empty():
					continue
				shops += 1
				assert_eq(table.banned_word_in(text), "", "the sign \"%s\" uses a banned word" % text)
				var pad_m: float = generator.tile_height_m(building.definition.origin_tile)
				var place: BusanTerrainGeometry.SignPlace = BusanTerrainGeometry.sign_place(building.definition, text, pad_m, MODULE_M, settings)
				assert_eq(place.text, text)
				assert_eq(place.building_id, building.building_id())
				assert_true(absf(place.anchor.y - pad_m - settings.sign_height_m) <= TOLERANCE)
				assert_true(absf(place.normal.length() - 1.0) <= TOLERANCE)
				var footprint: Rect2 = Rect2(Vector2(building.footprint().position), Vector2(building.footprint().size))
				var flat: Vector2 = Vector2(place.anchor.x, place.anchor.z)
				assert_false(footprint.has_point(flat), "the sign of %s hangs outside the walls" % building.building_id())
				assert_true(footprint.grow(settings.sign_wall_offset_m + TOLERANCE).has_point(flat), "close to its wall")
				assert_true(footprint.has_point(flat - place.normal * (settings.sign_wall_offset_m + 0.5)), "its back is to the building")
				assert_true(place.width_m >= settings.sign_min_width_m - TOLERANCE and place.width_m <= settings.sign_max_width_m + TOLERANCE)
				var board: Transform3D = BusanTerrainGeometry.sign_board(place, settings)
				assert_true(absf(board.basis.get_scale().x - place.width_m) <= TOLERANCE)
				var front: Vector3 = BusanTerrainGeometry.sign_text_transform(place, settings, 0.01).basis.z
				assert_true(Vector2(front.x, front.z).distance_to(place.normal) <= 0.001, "the text looks the way the sign looks")
	assert_true(shops > 0, "test setup: the standard world has shops")
	# Whatever the table can make.
	for name: String in BusanNames.new(table).all_names():
		if not table.banned_word_in(name).is_empty():
			fail("the name \"%s\" uses the banned word \"%s\"" % [name, table.banned_word_in(name)])
			break


func test_a_shop_has_shop_windows_beside_its_door() -> void:
	var generator: BusanMapGenerator = _generator()
	var settings: BusanPresentationSettings = BusanPresentationSettings.new()
	var windows: int = 0
	for x: int in range(2, 5):
		for z: int in range(2, 4):
			for building: ProceduralBuilding in generator.plan_cell(Vector2i(x, z)).buildings:
				if generator.sign_of(building).is_empty():
					continue
				var frames: Array[Transform3D] = []
				var panes: Array[Transform3D] = []
				var pad_m: float = generator.tile_height_m(building.definition.origin_tile)
				var made: int = BusanTerrainGeometry.add_shop_windows(frames, panes, building.definition, pad_m, MODULE_M, settings)
				assert_eq(frames.size(), made)
				assert_true(made <= 2, "one window on each side of the door at most")
				assert_true(panes.size() >= frames.size(), "a pane a tile")
				windows += made
				var footprint: Rect2 = Rect2(Vector2(building.footprint().position), Vector2(building.footprint().size))
				var normal: Vector2 = BusanTerrainGeometry.SIDE_NORMALS[posmod(building.definition.door_side, StructureGrid.ROTATION_COUNT)]
				var tangent: Vector2 = Vector2(-normal.y, normal.x)
				var door_tile: Vector2i = MapBuildingPlan.door_piece(building.definition)[MapBuildingPlan.KEY_TILE]
				var door_middle: Vector2 = (Vector2(door_tile) + Vector2(0.5, 0.5)) * MODULE_M
				for frame: Transform3D in frames:
					var size: Vector3 = frame.basis.get_scale()
					var flat: Vector2 = Vector2(frame.origin.x, frame.origin.z)
					assert_false(footprint.has_point(flat), "a window of %s is outside the walls" % building.building_id())
					assert_true(footprint.grow(settings.shop_window_wall_offset_m + settings.shop_window_depth_m + TOLERANCE).has_point(flat), "on the wall")
					assert_true(footprint.has_point(flat - normal * 0.5), "the wall the door is in")
					assert_true(size.x <= float(settings.shop_window_max_tiles) * MODULE_M + TOLERANCE)
					assert_true(absf(size.y - settings.shop_window_height_m) <= TOLERANCE)
					assert_true(absf(frame.origin.y - pad_m - settings.shop_window_sill_m - settings.shop_window_height_m * 0.5) <= TOLERANCE, "it stands on the ground of the building")
					assert_true(absf((flat - door_middle).dot(tangent)) - size.x * 0.5 >= 0.5 * MODULE_M - TOLERANCE, "it leaves the door free")
				for pane: Transform3D in panes:
					assert_true(pane.basis.get_scale().y < settings.shop_window_height_m, "a pane is inside the frame")
				# Where another building stands against the wall there is no window.
				var none: Array[Transform3D] = []
				assert_eq(BusanTerrainGeometry.add_shop_windows(none, none, building.definition, pad_m, MODULE_M, settings, func(_tile: Vector2i) -> bool: return false), 0)
				assert_true(none.is_empty())
	assert_true(windows > 0, "test setup: a shop with free wall beside its door")
	settings.shop_window_max_tiles = 0
	var off: Array[Transform3D] = []
	var shop: ProceduralBuilding = _find_building(generator, func(building: ProceduralBuilding) -> bool: return not generator.sign_of(building).is_empty())
	assert_eq(BusanTerrainGeometry.add_shop_windows(off, off, shop.definition, 0.0, MODULE_M, settings), 0, "turned off")


func test_the_ground_goes_on_beyond_the_drawn_cells_as_one_coarse_mesh() -> void:
	var generator: BusanMapGenerator = _generator()
	var settings: BusanPresentationSettings = BusanPresentationSettings.new()
	var height_of: Callable = func(corner: Vector2i) -> Vector2: return generator.surveyed_height_at_corner(corner * TILES)
	var drawn: Dictionary[Vector2i, bool] = {TOWN_CELL: true}
	var arrays: Array = BusanTerrainGeometry.far_ground_arrays(TOWN_CELL, 2, CELL_M, height_of, drawn, settings)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_eq(vertices.size(), 36, "a vertex per cell corner of 5 x 5 cells")
	assert_eq((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), 24 * 6, "the drawn cell is left out")
	assert_eq((arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size(), 36)
	# The low corner of the middle cell: where it is in the world, at the
	# surveyed height (a little under it).
	var corner: int = 2 + 2 * 6
	var surveyed: Vector2 = generator.surveyed_height_at_corner(TOWN_CELL * TILES)
	assert_eq(surveyed.y, 1.0, "test setup: the pack has a height there")
	assert_true(surveyed.x > 0.0)
	assert_true(vertices[corner].distance_to(Vector3(100.0, surveyed.x - settings.far_ground_sink_m, 100.0)) <= 0.001, str(vertices[corner]))
	assert_eq((arrays[Mesh.ARRAY_COLOR] as PackedColorArray)[corner], settings.far_ground_color)
	# Where nothing was baked: level, in the colour of what is not known.
	assert_eq(generator.surveyed_height_at_corner(Vector2i(-40, -40) * TILES), Vector2.ZERO)
	var nowhere: Array = BusanTerrainGeometry.far_ground_arrays(Vector2i(-40, -40), 1, CELL_M, height_of, {}, settings)
	for color: Color in nowhere[Mesh.ARRAY_COLOR] as PackedColorArray:
		assert_eq(color, settings.far_unknown_color)
	for vertex: Vector3 in nowhere[Mesh.ARRAY_VERTEX] as PackedVector3Array:
		assert_true(absf(vertex.y + settings.far_ground_sink_m) <= TOLERANCE)
	# Nothing when every cell is drawn, and when it is turned off.
	assert_eq(BusanTerrainGeometry.far_ground_arrays(TOWN_CELL, 0, CELL_M, height_of, {}, settings), [])
	var all: Dictionary[Vector2i, bool] = {}
	for x: int in range(1, 4):
		for z: int in range(1, 4):
			all[Vector2i(x, z)] = true
	assert_eq(BusanTerrainGeometry.far_ground_arrays(TOWN_CELL, 1, CELL_M, height_of, all, settings), [])
	# Drawn: one node for the whole map, without a shadow.
	var terrain: ClientTerrain = _busan_terrain()
	GroundHeight.bind(terrain)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(1))
	visuals.bind(terrain)
	var busan: BusanTerrainVisuals = visuals._busan
	var street: Vector3 = Vector3(float(STREET_TILE.x) + 0.5, 0.0, float(STREET_TILE.y) + 0.5)
	_draw(visuals, street)
	var far: MeshInstance3D = busan.far_ground()
	assert_not_null(far, "the far ground is drawn")
	if far != null:
		assert_eq(far.name, StringName(BusanTerrainVisuals.FAR_GROUND_NODE))
		assert_eq(far.mesh.get_surface_count(), 1, "one draw item")
		assert_eq(far.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_true(busan.far_ground_builds >= 1)
	var builds: int = busan.far_ground_builds
	visuals.update(street, true)
	visuals.update(street + Vector3(0.3, 0.0, 0.0), true)
	assert_true(busan.far_ground_builds <= builds + 1, "it is not made again while the player stays in a cell")
	visuals.clear()


func test_only_a_shell_that_hides_the_player_is_cut_open() -> void:
	var terrain: ClientTerrain = _busan_terrain()
	var generator: BusanMapGenerator = terrain.generator() as BusanMapGenerator
	GroundHeight.bind(terrain)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(1))
	visuals.bind(terrain)
	var busan: BusanTerrainVisuals = visuals._busan
	var tall: ProceduralBuilding = _find_building(generator, func(building: ProceduralBuilding) -> bool: return building.cell == TOWN_CELL and generator.levels_of(building) >= 2)
	assert_not_null(tall, "test setup: a building of several storeys in the cell")
	if tall == null:
		return
	var street: Vector3 = Vector3(float(STREET_TILE.x) + 0.5, 0.0, float(STREET_TILE.y) + 0.5)
	_draw(visuals, street)
	visuals.update(street, true)
	assert_eq(busan.cut_shell_ids(), PackedStringArray(), "without a camera no shell is cut")
	var slot: BusanTerrainVisuals.ShellSlot = null
	for candidate: BusanTerrainVisuals.ShellSlot in busan.look_of(TOWN_CELL).shells:
		if candidate.definition == tall.definition and candidate.upper:
			slot = candidate
			break
	assert_not_null(slot)
	if slot == null:
		return
	assert_true(slot.box.size.y > 0.0 and slot.far_box.size.y > slot.box.size.y, "the box of the shell, and of the whole building")
	# The player stands west of the building, the camera looks down at it
	# across the building: the line passes through the shell.
	var middle: Vector3 = slot.box.get_center()
	var player: Vector3 = Vector3(slot.box.position.x - 2.0, slot.box.position.y - 1.5, middle.z)
	var eye: Vector3 = middle + (middle - player)
	busan._cut_along(true, eye, player)
	assert_true(slot.cut, "the shell between the camera and the player is cut open")
	assert_true(busan.cut_shell_ids().has(tall.building_id()))
	# The same view from beside the building: it stays whole.
	var aside: Vector3 = Vector3(0.0, 0.0, slot.box.size.z + 3.0)
	busan._cut_along(true, eye + aside, player + aside)
	assert_false(slot.cut, "a building beside the line is not cut")
	assert_false(busan.cut_shell_ids().has(tall.building_id()))
	# A camera above the street that looks at a player on the street.
	busan._cut_along(true, street + Vector3(0.0, 9.0, 6.0), street + Vector3.UP)
	assert_false(slot.cut)
	# Back behind the building, then no camera.
	busan._cut_along(true, eye, player)
	assert_true(slot.cut)
	busan._cut_along(false, Vector3.INF, Vector3.INF)
	assert_false(slot.cut)
	assert_eq(busan.cut_shell_ids(), PackedStringArray())
	assert_true(BusanTerrainVisuals.SHELL_SHADER.contains("extent.w > 0.5"), "the shader cuts only a box that is marked")
	visuals.clear()


func test_a_container_behind_a_wall_has_no_label_on_the_busan_map_only() -> void:
	var containers: ContainerCatalog = ContainerCatalog.load_directory()
	var looks: ClientPresentationSettings = ClientPresentationSettings.new()
	var markers: ContainerMarkers = ContainerMarkers.new(_parent, containers, looks)
	var definition_id: String = containers.definition_ids()[0]
	var inside: Vector3 = Vector3(102.5, 0.0, 103.5)
	var outside: Vector3 = Vector3(104.5, 0.0, 103.5)
	var mirror: Dictionary = {
		"in": {ClientContainerState.KEY_DEFINITION_ID: definition_id, ClientContainerState.KEY_POSITION: inside, ClientContainerState.KEY_SEARCHED: false},
		"out": {ClientContainerState.KEY_DEFINITION_ID: definition_id, ClientContainerState.KEY_POSITION: outside, ClientContainerState.KEY_SEARCHED: false},
	}
	# A wall along x = 103.5: a place west of it is hidden from a place east of it.
	var asked: Array[Vector3] = []
	markers.sight_blocked = func(from: Vector3, to: Vector3) -> bool:
		asked.append(to)
		return (from.x < 103.5) != (to.x < 103.5)
	var street: Vector3 = Vector3(105.5, 0.0, 103.5)
	# The procedural map (level ground): as before, every near label shows.
	markers.sync(mirror, street)
	assert_eq(markers.label_count(), 2, "the rule is for the Busan map only")
	assert_true(asked.is_empty(), "nothing is looked up on level ground")
	# The Busan map: the one behind the wall has no label; its body stays.
	GroundHeight.bind(_busan_terrain())
	assert_false(GroundHeight.is_flat())
	markers.sync(mirror, street)
	assert_eq(markers.label_count(), 1)
	assert_null(markers.label_of("in"), "behind the wall: no label that could show through it")
	assert_not_null(markers.label_of("out"))
	assert_eq(markers.body_instance_count(), 2)
	# The player walks in: the label of the room shows, the other one goes.
	markers.update_focus(Vector3(101.5, 0.0, 103.5))
	assert_not_null(markers.label_of("in"))
	assert_null(markers.label_of("out"))
	# Without the rule (no build presentation): every near label.
	markers.sight_blocked = Callable()
	markers.update_focus(street)
	assert_eq(markers.label_count(), 2)
	markers.sync({})


# ------------------------------------------------------------ nodes

func test_a_drawn_cell_is_one_ground_mesh_with_two_batches_at_most() -> void:
	var terrain: ClientTerrain = _busan_terrain()
	var generator: BusanMapGenerator = terrain.generator() as BusanMapGenerator
	GroundHeight.bind(terrain)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(1))
	visuals.bind(terrain)
	_draw(visuals, _middle_of(TOWN_CELL))
	var busan: BusanTerrainVisuals = visuals._busan
	assert_eq(busan.cell_count(), 9, "the cell, its neighbours of the region and of the backdrop")
	var look: BusanTerrainVisuals.CellLook = busan.look_of(TOWN_CELL)
	assert_not_null(look)
	if look == null:
		return
	assert_true(look.walkable)
	assert_eq(look.vertex_count, 2601)
	assert_eq(look.triangle_count, 5000)
	var ground: MeshInstance3D = visuals.visual_of(TOWN_CELL).flat
	assert_eq(ground, look.ground)
	assert_eq(ground.name, StringName(TerrainVisuals.FLAT_PREFIX + WorldCellGrid.id_of(TOWN_CELL)))
	assert_eq(ground.position, Vector3(100.0, 0.0, 100.0))
	assert_eq(ground.mesh.get_surface_count(), 1, "no water in this cell: one surface")
	assert_eq(ground.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var material: ShaderMaterial = ground.mesh.surface_get_material(0) as ShaderMaterial
	assert_not_null(material, "the ground is drawn by the ground shader")
	if material != null:
		assert_eq((material.get_shader_parameter(BusanTerrainVisuals.PARAM_GROUND) as Texture2D).get_width(), look.texture_side)
		assert_eq(float(material.get_shader_parameter(BusanTerrainVisuals.PARAM_TILES)), float(TILES))
		assert_eq(int(material.get_shader_parameter(BusanTerrainVisuals.PARAM_PIXELS_PER_TILE)), busan.settings().ground_pixels_per_tile)
		assert_false(BusanTerrainVisuals.GROUND_SHADER.contains("ALPHA"), "nothing transparent")
	assert_true(ground.get_child_count() <= 2, "boxes and shells, nothing else")
	var boxes: MultiMeshInstance3D = ground.get_node_or_null(BusanTerrainVisuals.BOXES_NODE) as MultiMeshInstance3D
	var shells: MultiMeshInstance3D = ground.get_node_or_null(BusanTerrainVisuals.SHELLS_NODE) as MultiMeshInstance3D
	assert_not_null(shells, "the cell has buildings of several storeys")
	if shells != null:
		assert_eq(shells.multimesh.instance_count, look.shell_boxes)
		assert_eq(shells.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if boxes != null:
		assert_eq(boxes.multimesh.instance_count, look.step_boxes + look.wall_boxes + look.sign_boards + look.shop_window_boxes)
	var trees: int = 0 if visuals.visual_of(TOWN_CELL).trees == null else visuals.visual_of(TOWN_CELL).trees.multimesh.mesh.get_surface_count() * (1 + visuals.visual_of(TOWN_CELL).trees.get_child_count())
	assert_eq(look.draw_items, 1 + int(boxes != null) + int(shells != null) + trees)
	# The cell with the pond and the stream has flat water besides.
	var wet: MeshInstance3D = visuals.visual_of(Vector2i(2, 3)).flat
	assert_true(wet.mesh.get_surface_count() >= 2, "water is a flat surface of its own")
	assert_true(visuals.visual_of(Vector2i(2, 3)).water_tiles > 0)
	# A backdrop cell: the ground and nothing else.
	var far: BusanTerrainVisuals.CellLook = busan.look_of(BACKDROP_CELL)
	assert_not_null(far)
	if far != null:
		assert_false(far.walkable)
		assert_eq(far.vertex_count, 121)
		assert_eq(far.draw_items, far.ground.mesh.get_surface_count())
		assert_eq(far.ground.get_child_count(), 0)
		assert_null(visuals.visual_of(BACKDROP_CELL).trees)
	# Trees stand on the ground (the batch itself cannot be read back
	# without a renderer: the pose that goes into it is checked).
	var planted: int = 0
	for cell: Vector2i in [TOWN_CELL, Vector2i(3, 2), Vector2i(4, 2), Vector2i(3, 3), Vector2i(4, 3)]:
		var land: BusanCellTerrain = _land(generator, cell)
		for tile: int in land.trees:
			planted += 1
			var pose: Transform3D = BusanTerrainGeometry.tree_transform(land, tile, MODULE_M, 0.8, 1.25)
			var world: Vector3 = _middle_of(cell) - Vector3(CELL_M, 0.0, CELL_M) * 0.5 + pose.origin
			if absf(world.y - generator.tile_height_m(Vector2i(floori(world.x), floori(world.z)))) > 0.001 or world.y <= 0.0:
				fail("a tree of cell %s does not stand on its tile: %s" % [cell, world])
				break
	assert_true(planted > 0, "test setup: the standard world has trees")
	# Far away everything is freed and forgotten.
	_draw(visuals, _middle_of(Vector2i(40, 40)))
	visuals.update(_middle_of(Vector2i(40, 40)), true)
	assert_eq(busan.cell_count(), 0)
	assert_eq(busan.sign_text_count(), 0)
	visuals.clear()


func test_the_shell_over_the_player_is_taken_away_and_near_signs_have_text() -> void:
	var terrain: ClientTerrain = _busan_terrain()
	var generator: BusanMapGenerator = terrain.generator() as BusanMapGenerator
	GroundHeight.bind(terrain)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(1))
	visuals.bind(terrain)
	var busan: BusanTerrainVisuals = visuals._busan
	var tall: ProceduralBuilding = _find_building(generator, func(building: ProceduralBuilding) -> bool: return building.cell == TOWN_CELL and generator.levels_of(building) >= 2)
	assert_not_null(tall, "test setup: a building of several storeys in the cell")
	if tall == null:
		return
	var inside: Vector2i = Vector2i.ZERO
	for x: int in range(tall.definition.size_tiles.x):
		if tall.definition.has_tile(Vector2i(x, 1)):
			inside = tall.definition.origin_tile + Vector2i(x, 1)
			break
	var street: Vector3 = Vector3(float(STREET_TILE.x) + 0.5, 0.0, float(STREET_TILE.y) + 0.5)
	_draw(visuals, street)
	visuals.update(street, true)
	assert_eq(busan.hidden_shell_id(), "", "on the street no shell is taken away")
	var slot: BusanTerrainVisuals.ShellSlot = null
	for candidate: BusanTerrainVisuals.ShellSlot in busan.look_of(TOWN_CELL).shells:
		if candidate.definition == tall.definition:
			slot = candidate
			break
	assert_not_null(slot)
	if slot == null:
		return
	visuals.update(Vector3(float(inside.x) + 0.5, 0.0, float(inside.y) + 0.5), true)
	assert_eq(busan.hidden_shell_id(), tall.building_id())
	assert_true(busan._hidden.has(slot), "that shell is the one that is collapsed")
	visuals.update(street, true)
	assert_eq(busan.hidden_shell_id(), "")
	assert_true(busan._hidden.is_empty(), "and stands again")
	# Signs: text only near, never more than the pool.
	var settings: BusanPresentationSettings = busan.settings()
	var shop: BusanTerrainGeometry.SignPlace = null
	for cell: Vector2i in [TOWN_CELL, Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3)]:
		if busan.look_of(cell) != null and not busan.look_of(cell).signs.is_empty():
			shop = busan.look_of(cell).signs[0]
			break
	assert_not_null(shop, "test setup: a shop near the cell")
	if shop == null:
		return
	visuals.update(Vector3(shop.anchor.x, 0.0, shop.anchor.z), true)
	assert_true(busan.sign_texts().has(shop.text), "the sign beside the player has its text")
	assert_true(busan.sign_text_count() <= settings.sign_pool_size)
	var signs: Node3D = visuals.root().get_node_or_null(BusanTerrainVisuals.SIGNS_NODE) as Node3D
	assert_not_null(signs)
	assert_eq(signs.get_child_count(), settings.sign_pool_size)
	for label: Node in signs.get_children():
		if (label as Label3D).visible:
			assert_true(Vector2((label as Label3D).position.x - shop.anchor.x, (label as Label3D).position.z - shop.anchor.z).length() <= settings.sign_text_distance_m + 1.0)
			assert_eq((label as Label3D).alpha_cut, Label3D.ALPHA_CUT_DISCARD, "no transparent text")
	# Inside the shop (docs/11 §2.22) its own sign has no text: from the
	# camera outside the cut wall the words would hang between the camera
	# and the player and cover the room (seen 2026-12-10). Out again, back.
	var owner: ProceduralBuilding = _find_building(generator, func(building: ProceduralBuilding) -> bool: return building.building_id() == shop.building_id)
	assert_not_null(owner)
	if owner == null:
		return
	busan.set_cut_area(VisionPresenter.cut_area_of(owner.footprint(), MODULE_M))
	visuals.update(Vector3(shop.anchor.x, 0.0, shop.anchor.z), true)
	assert_false(busan.sign_texts().has(shop.text), "inside the shop its own sign has no text")
	busan.set_cut_area(Rect2())
	visuals.update(Vector3(shop.anchor.x, 0.0, shop.anchor.z), true)
	assert_true(busan.sign_texts().has(shop.text), "out of the shop the text is back")
	visuals.clear()
	assert_eq(busan.sign_text_count(), 0)
	assert_eq(busan.cell_count(), 0)


func test_far_buildings_stand_on_the_ground_and_near_ones_keep_their_first_storey() -> void:
	var terrain: ClientTerrain = _busan_terrain()
	var generator: BusanMapGenerator = terrain.generator() as BusanMapGenerator
	GroundHeight.bind(terrain)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(1))
	visuals.bind(terrain)
	var busan: BusanTerrainVisuals = visuals._busan
	var settings: BusanPresentationSettings = busan.settings()
	var here: Vector3 = _middle_of(TOWN_CELL)
	_draw(visuals, here)
	visuals.update(here, true)
	var look: BusanTerrainVisuals.CellLook = busan.look_of(TOWN_CELL)
	assert_not_null(look)
	if look == null:
		return
	# One box for every rectangle of every building, also of one storey.
	var parts: int = 0
	var upper: int = 0
	for building: ProceduralBuilding in generator.plan_cell(TOWN_CELL).buildings:
		var count: int = BuildingDecorLayout.footprint_parts(building.definition).size()
		parts += count
		if generator.levels_of(building) >= 2:
			upper += count
		# The storeys drawn are the storeys the access rule shows, whether
		# the entrance is blocked or not.
		assert_eq(generator.access_of(building).shown_levels, generator.levels_of(building))
		for slot: BusanTerrainVisuals.ShellSlot in look.shells:
			if slot.definition == building.definition:
				assert_eq(int(slot.data.r), BusanTerrainGeometry.shell_storeys(generator.access_of(building).shown_levels, settings))
	assert_eq(look.shell_boxes, parts)
	assert_eq(look.upper_shells, upper)
	assert_true(parts > upper, "test setup: buildings of one storey in the cell")
	assert_eq(busan.far_box_count(), 0, "near the player nothing is drawn from the ground")
	for slot: BusanTerrainVisuals.ShellSlot in look.shells:
		var pad_m: float = generator.tile_height_m(slot.definition.origin_tile)
		var height: float = slot.far_pose.basis.get_scale().y
		assert_true(absf((slot.far_pose.origin.y - height * 0.5) - (pad_m - settings.shell_far_sink_m)) < 0.001, "the far box starts under the ground of the building")
		if slot.upper:
			var near_height: float = slot.pose.basis.get_scale().y
			assert_true(absf((slot.far_pose.origin.y + height * 0.5) - (slot.pose.origin.y + near_height * 0.5)) < 0.001, "and ends where the upper storeys end")
			assert_true(slot.pose.origin.y - near_height * 0.5 > pad_m + 1.0, "near, the first storey is left to the structures")
		else:
			assert_true(slot.pose.basis.get_scale().length() < 0.01, "near, a building of one storey has no box")
		assert_eq(slot.far_data.r, slot.data.r + 1.0, "one more row of windows from the ground")
	# The player walks away: the same cells, now far.
	var cell_m: float = CELL_M
	var away: Vector3 = here + Vector3(cell_m * float(settings.shell_far_from_cells), 0.0, 0.0)
	busan._update_far(away)
	for slot: BusanTerrainVisuals.ShellSlot in look.shells:
		assert_true(slot.far, "every building of a cell that far is drawn from the ground")
	assert_true(busan.far_box_count() >= look.shell_boxes)
	busan._update_far(here + Vector3(cell_m * float(settings.shell_far_from_cells - 1), 0.0, 0.0))
	var near_again: int = 0
	for slot: BusanTerrainVisuals.ShellSlot in look.shells:
		if not slot.far:
			near_again += 1
	assert_true(near_again > 0, "one cell nearer the buildings wholly inside the cell are near again")
	busan._update_far(here)
	assert_eq(busan.far_box_count(), 0)
	visuals.clear()


func test_the_procedural_map_gets_nothing_of_this() -> void:
	var terrain: ClientTerrain = _procedural_terrain()
	GroundHeight.bind(terrain)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(2))
	visuals.bind(terrain)
	var generator: ProceduralMapGenerator = terrain.generator()
	var town: Vector3 = Vector3(12.0, 0.0, -7.0)
	_draw(visuals, town)
	visuals.update(town, true)
	var busan: BusanTerrainVisuals = visuals._busan
	assert_false(busan.handles(generator))
	assert_eq(busan.cell_count(), 0)
	assert_null(busan._settings, "the Busan looks are not even loaded")
	assert_null(visuals.root().get_node_or_null(BusanTerrainVisuals.SIGNS_NODE))
	for node: Node in visuals.root().get_children():
		assert_eq(node.get_child_count(), 0, "nothing hangs under a node of the procedural terrain")
		assert_eq(node.position.y, 0.0)
	assert_true(GroundHeight.is_flat())
