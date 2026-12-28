extends TestCase
## art-real-busan: the real Busan map in the photo-textured set
## (notes/art-real-busan.md). Synthetic packs (BusanTestPacks). Headless:
## nodes without rendering.
## Behaviour under test:
##   - a building's look is Korean (brick, exterior tile, dryvit, concrete
##     panel; never siding), follows from the building alone, and its
##     cladding pieces and wall layers exist;
##   - a drawn cell costs what it cost in Style A: the ground, ONE mesh of
##     details ("BusanKit") in place of the batch of boxes, the shells; the
##     cells around the player get more details, one mesh a call;
##   - the building the player stands in is taken away in the kit as well;
##   - retaining walls are the same walls as in Style A, their tops follow
##     the ground;
##   - the kit pieces load, are small, and the sizes of the windows are the
##     same in the script and in the shell shader;
##   - roads are painted only where they run straight (lines, a crossing
##     and a stop line before a junction), bare ground beside a road is its
##     pavement, beside a building a yard, and a Style A texture is as it was;
##   - a forest mixes black pines and zelkovas, every tree drawn once;
##   - Style A still draws its own nodes.

const SEED: int = 20261130
const CELL_M: float = 50.0
const HALF_M: float = 4000.0
const MODULE_M: float = 1.0
const MAX_UPDATES: int = 400
const TOWN_CELL: Vector2i = Vector2i(2, 2)
const FOREST_CELL: Vector2i = Vector2i(4, 2)
const PILOT: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT
const STYLE_A: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A
const MAX_KIT_PIECE_TRIANGLES: int = 220
const KIT_PIECES: PackedStringArray = ["win_home", "win_home_bars", "win_apartment", "win_shop", "ac_unit", "drain_pipe",
	"gas_pipe", "gas_meter", "canopy", "unit_box", "sign_vertical", "shop_glass", "shutter_closed", "shutter_half",
	"water_tank", "water_tank_panel", "stair_room", "shop_bay", "shop_bay_shut", "shop_bay_half", "shop_door_frame", "awning", "awning_end",
	"a_frame_sign", "crate_stack"]
const BUILDINGS: String = "buildings/"
const BUILDING_TYPES: PackedStringArray = ["house", "villa", "apartment", "store", "pharmacy", "church", "warehouse"]

var _parent: Node3D = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_parent = Node3D.new()
	GroundHeight.bind(null)
	StyleAModels.use_environment_model_set(PILOT)


func after_each() -> void:
	GroundHeight.bind(null)
	if is_instance_valid(_parent):
		_parent.free()
	_parent = null
	StyleAModels.use_environment_model_set(STYLE_A)
	GameLogger.set_capture(false)


func _generator() -> BusanMapGenerator:
	var directory: String = BusanTestPacks.standard_directory()
	var regions: BusanRegionSet = BusanRegionSet.open(BusanMapIndex.load_directory(directory), PackedStringArray([BusanTestPacks.REGION_A]))
	if not regions.is_usable():
		fail("test setup: the synthetic regions cannot be opened: %s" % regions.error)
	return BusanMapGenerator.new(ProceduralMapSettings.load_or_null(), BusanTestPacks.settings(directory), regions, SEED, CELL_M, Vector2(-HALF_M, -HALF_M), Vector2(HALF_M, HALF_M), HALF_M, MODULE_M)


func _busan_terrain() -> ClientTerrain:
	var cells: WorldCellSettings = WorldCellSettings.new()
	cells.cell_size_m = CELL_M
	cells.bounds_min_m = Vector2(-HALF_M, -HALF_M)
	cells.bounds_max_m = Vector2(HALF_M, HALF_M)
	var map: ClientWorldMap = ClientWorldMap.new()
	map.apply(ClientWorldMap.describe(WorldCellGrid.new(cells)))
	var generator: BusanMapGenerator = _generator()
	var terrain: ClientTerrain = ClientTerrain.new(null, BusanTestPacks.settings(BusanTestPacks.standard_directory()))
	terrain.bind_map(map)
	terrain.apply(ClientTerrain.describe({
		ProceduralMapService.KEY_WORLD_SEED: str(generator.world_seed),
		ProceduralMapService.KEY_GENERATOR_VERSION: ProceduralMapGenerator.GENERATOR_VERSION,
		ProceduralMapService.KEY_LEGACY_CELLS: PackedStringArray(),
		ProceduralMapService.KEY_LEGACY_CELLS_2: PackedStringArray(),
		ClientTerrain.KEY_HALF_EXTENT: HALF_M,
		ClientTerrain.KEY_MODULE: MODULE_M,
		ClientTerrain.KEY_FINGERPRINT: generator.layout_fingerprint(),
		ClientTerrain.KEY_MAP_ID: BusanMapSettings.MAP_ID_BUSAN,
		ClientTerrain.KEY_REGIONS: generator.regions().rows(),
	}))
	if not terrain.is_known():
		fail("test setup: the Busan terrain is unknown: %s" % terrain.reason())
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


func test_a_building_looks_korean_and_the_same_to_everything_that_draws_it() -> void:
	var seen: Dictionary[String, bool] = {}
	for building_type: String in BUILDING_TYPES:
		for number: int in range(40):
			var id: String = "b_%s_%d" % [building_type, number]
			var tile: Vector2i = Vector2i(number * 37 - 300, number * 11 + 5)
			var look: BusanBuildingLook = BusanBuildingLook.of(building_type, id, BusanBuildingLook.block_of(tile))
			var again: BusanBuildingLook = BusanBuildingLook.of(building_type, id, BusanBuildingLook.block_of(tile))
			assert_eq(look.variant, again.variant)
			assert_eq(look.wall_key, again.wall_key)
			assert_true(RealPilotEnv.layer_of(look.wall_key) >= 0, "wall layer %s" % look.wall_key)
			assert_false(look.wall_key.contains("siding"), "no siding in Busan")
			seen[look.wall_key] = true
			if building_type == "apartment":
				assert_eq(look.style, BusanBuildingLook.Style.APARTMENT)
				assert_eq(look.facade_profile, BusanBuildingLook.FACADE_APARTMENT)
				assert_true(BusanBuildingLook.PANEL_VARIANTS.has(look.variant))
			elif building_type in ["house", "villa", "store", "pharmacy"]:
				assert_eq(look.facade_profile, BusanBuildingLook.FACADE_VILLA)
				assert_true(BusanBuildingLook.BRICK_VARIANTS.has(look.variant))
				assert_eq(look.wall_key, BusanBuildingLook.BRICK_VARIANTS[look.variant], "the storeys above show the cladding of the first")
			else:
				assert_eq(look.facade_profile, "", "as on the generated map")
	assert_true(seen.size() >= 6, "kinds of wall seen: %d" % seen.size())
	assert_eq(BusanBuildingLook.block_of(Vector2i(-1, 49)), Vector2i(-1, 0))
	# A block has two claddings of a kind at most (few draw calls).
	var in_block: Dictionary[String, bool] = {}
	for number: int in range(60):
		in_block[BusanBuildingLook.of("villa", "v%d" % number, Vector2i(7, -3)).variant] = true
	assert_true(in_block.size() <= 2, "claddings of one block: %d" % in_block.size())
	# Every cladding piece a look can ask for is there.
	for name: String in BuildingDecorLayout.busan_shell_asset_names():
		assert_not_null(RealPilotEnv.mesh_for(BUILDINGS + name), name)


func test_a_forest_mixes_black_pines_and_zelkovas() -> void:
	var terrain: ClientTerrain = _busan_terrain()
	GroundHeight.bind(terrain)
	var planted: int = terrain.terrain_of(FOREST_CELL).trees.size()
	assert_true(planted > 20, "test setup: a forest of %d trees" % planted)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(0))
	visuals.bind(terrain)
	_draw(visuals, _middle_of(FOREST_CELL))
	var pines: MultiMeshInstance3D = visuals.visual_of(FOREST_CELL).trees
	assert_not_null(pines)
	if pines == null or pines.get_child_count() != 1:
		fail("one batch a kind, the second under the first")
		return
	var zelkovas: MultiMeshInstance3D = pines.get_child(0) as MultiMeshInstance3D
	assert_not_null(StyleAModels.mesh_for("tree_pine"))
	assert_eq(pines.multimesh.mesh, StyleAModels.mesh_for("tree_pine"))
	assert_eq(zelkovas.multimesh.mesh, StyleAModels.mesh_for("tree_zelkova"))
	assert_eq(zelkovas.cast_shadow, pines.cast_shadow)
	assert_eq(pines.multimesh.instance_count + zelkovas.multimesh.instance_count, planted, "every tree once")
	assert_eq(visuals.tree_instance_count(), planted)
	var look: BusanTerrainVisuals.CellLook = visuals._busan.look_of(FOREST_CELL)
	assert_eq(look.draw_items, look.ground.mesh.get_surface_count() + look.ground.get_child_count() + pines.multimesh.mesh.get_surface_count() + zelkovas.multimesh.mesh.get_surface_count(), "both kinds are counted")
	assert_true(mini(pines.multimesh.instance_count, zelkovas.multimesh.instance_count) * 3 >= planted, "neither kind is rare: %d pines of %d" % [pines.multimesh.instance_count, planted])
	# A set without them keeps the trees it had, one kind a cell.
	StyleAModels.use_environment_model_set(STYLE_A)
	var plain: TerrainVisuals = TerrainVisuals.new(_parent, _looks(0))
	plain.bind(terrain)
	_draw(plain, _middle_of(FOREST_CELL))
	assert_eq(plain.visual_of(FOREST_CELL).trees.get_child_count(), 0)
	assert_eq(plain.visual_of(FOREST_CELL).trees.multimesh.instance_count, planted)


func test_a_drawn_cell_costs_what_it_cost_in_style_a() -> void:
	var terrain: ClientTerrain = _busan_terrain()
	GroundHeight.bind(terrain)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(1))
	visuals.bind(terrain)
	_draw(visuals, _middle_of(TOWN_CELL))
	var busan: BusanTerrainVisuals = visuals._busan
	var look: BusanTerrainVisuals.CellLook = busan.look_of(TOWN_CELL)
	assert_not_null(look)
	if look == null:
		return
	var ground: MeshInstance3D = look.ground
	assert_eq(ground.mesh.get_surface_count(), 1)
	assert_eq((ground.mesh.surface_get_material(0) as ShaderMaterial).shader, BusanTerrainVisuals.GROUND_SHADER_REAL)
	assert_null(ground.get_node_or_null(BusanTerrainVisuals.BOXES_NODE), "the kit stands in for the boxes")
	var kit: MeshInstance3D = ground.get_node_or_null(BusanTerrainVisuals.KIT_NODE) as MeshInstance3D
	assert_not_null(kit)
	var shells: MultiMeshInstance3D = ground.get_node_or_null(BusanTerrainVisuals.SHELLS_NODE) as MultiMeshInstance3D
	assert_not_null(shells)
	if kit == null or shells == null:
		return
	assert_eq(kit, look.kit)
	assert_eq(kit.mesh.get_surface_count(), 1, "one draw call")
	assert_eq(kit.mesh.surface_get_material(0), RealPilotEnv.parts_material())
	assert_eq(kit.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_eq((shells.material_override as ShaderMaterial).shader, BusanTerrainVisuals.SHELL_SHADER_REAL)
	assert_true(ground.get_child_count() <= 2, "the kit and the shells, nothing else")
	var trees: int = 0 if visuals.visual_of(TOWN_CELL).trees == null else visuals.visual_of(TOWN_CELL).trees.multimesh.mesh.get_surface_count() * (1 + visuals.visual_of(TOWN_CELL).trees.get_child_count())
	assert_eq(look.draw_items, 3 + trees)
	assert_eq(look.kit_buildings.size(), look.shell_boxes)
	assert_true(look.kit_triangles > 0)
	# The cells around the player get their details, one mesh a call.
	for _update: int in range(20):
		visuals.update(_middle_of(TOWN_CELL), true)
	assert_true(look.kit_near, "the player's cell has the details")
	assert_true(busan.kit_near_builds >= 1 and busan.kit_near_builds <= 9)
	assert_eq(kit.mesh, look.kit_mesh_near)
	assert_true(look.kit_triangles_near > look.kit_triangles, "%d > %d" % [look.kit_triangles_near, look.kit_triangles])
	print("[measure] busan kit of cell %s: %d triangles, near the player %d, %d buildings" % [TOWN_CELL, look.kit_triangles, look.kit_triangles_near, look.kit_buildings.size()])
	var with_windows: int = 0
	for slot: BusanTerrainVisuals.ShellSlot in look.shells:
		assert_true(slot.kit_storeys <= BusanKitCell.KIT_STOREYS)
		if slot.kit_storeys > 0:
			with_windows += 1
			assert_true(slot.upper)
	assert_eq(with_windows, look.upper_shells, "every building of several storeys has real windows")
	# Standing in a building of several storeys takes it away in the kit too.
	var tall: BusanTerrainVisuals.ShellSlot = null
	for slot: BusanTerrainVisuals.ShellSlot in look.shells:
		if slot.upper:
			tall = slot
			break
	assert_not_null(tall, "test setup: the cell has a building of several storeys")
	if tall != null:
		var inside: Vector2i = tall.footprint.position
		var focus: Vector3 = Vector3(float(inside.x) + 0.5, 0.0, float(inside.y) + 0.5)
		visuals.update(focus, true)
		assert_eq(busan.hidden_shell_id(), tall.definition.building_id)
		var hidden: Vector4 = kit.get_instance_shader_parameter(BusanTerrainVisuals.PARAM_PART_HIDE)
		assert_eq(int(hidden.x), tall.index)
		visuals.update(_middle_of(TOWN_CELL) + Vector3(0.0, 0.0, 0.01), true)
	# Far away the details go, and everything is forgotten.
	_draw(visuals, _middle_of(Vector2i(40, 40)))
	visuals.update(_middle_of(Vector2i(40, 40)), true)
	assert_eq(busan.cell_count(), 0)
	visuals.clear()


func test_style_a_still_draws_its_own_nodes() -> void:
	StyleAModels.use_environment_model_set(STYLE_A)
	var terrain: ClientTerrain = _busan_terrain()
	GroundHeight.bind(terrain)
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, _looks(1))
	visuals.bind(terrain)
	_draw(visuals, _middle_of(TOWN_CELL))
	var look: BusanTerrainVisuals.CellLook = visuals._busan.look_of(TOWN_CELL)
	assert_not_null(look)
	if look != null:
		assert_null(look.kit)
		assert_null(look.ground.get_node_or_null(BusanTerrainVisuals.KIT_NODE))
		assert_ne((look.ground.mesh.surface_get_material(0) as ShaderMaterial).shader, BusanTerrainVisuals.GROUND_SHADER_REAL)
	visuals.clear()


func test_retaining_walls_are_the_same_walls_and_follow_the_ground() -> void:
	var generator: BusanMapGenerator = _generator()
	var tuning: BusanPresentationSettings = BusanPresentationSettings.new()
	var walls: int = 0
	for x: int in range(2, 5):
		for z: int in range(2, 4):
			var land: BusanCellTerrain = generator.terrain_of(Vector2i(x, z)) as BusanCellTerrain
			var boxes: Array[Transform3D] = BusanTerrainGeometry.wall_boxes(land, MODULE_M, tuning)
			var prisms: Array[PackedVector3Array] = BusanTerrainGeometry.wall_prisms(land, MODULE_M, tuning)
			assert_eq(prisms.size(), boxes.size())
			for index: int in range(mini(prisms.size(), boxes.size())):
				walls += 1
				var prism: PackedVector3Array = prisms[index]
				assert_eq(prism.size(), 8)
				var middle: Vector3 = Vector3.ZERO
				for corner: int in range(4):
					assert_true(prism[corner + 4].y > prism[corner].y, "a top above its bottom")
					assert_eq(Vector2(prism[corner + 4].x, prism[corner + 4].z), Vector2(prism[corner].x, prism[corner].z))
					middle += prism[corner] * 0.25
				var box: Transform3D = boxes[index]
				assert_true(Vector2(middle.x - box.origin.x, middle.z - box.origin.z).length() < 0.01, "where its box stands")
	assert_true(walls > 0, "test setup: the standard world has retaining walls")
	# A builder turns a block into five faces that look outward.
	var builder: BusanKit.Builder = BusanKit.Builder.new()
	builder.add_prism(PackedVector3Array([Vector3(0, 0, 0), Vector3(0.3, 0, 0), Vector3(0.3, 0, 1), Vector3(0, 0, 1),
		Vector3(0, 1, 0), Vector3(0.3, 1, 0), Vector3(0.3, 1.5, 1), Vector3(0, 1.5, 1)]), 0.0)
	assert_eq(builder.triangle_count(), 10)
	var center: Vector3 = Vector3(0.15, 0.6, 0.5)
	for triangle: int in range(builder.triangle_count()):
		var at: Vector3 = (builder.vertices[triangle * 3] + builder.vertices[triangle * 3 + 1] + builder.vertices[triangle * 3 + 2]) / 3.0
		assert_true(builder.normals[triangle * 3].dot(at - center) > 0.0, "face %d looks outward" % triangle)
		# Clockwise seen from outside.
		var wound: Vector3 = (builder.vertices[triangle * 3 + 2] - builder.vertices[triangle * 3]).cross(builder.vertices[triangle * 3 + 1] - builder.vertices[triangle * 3])
		assert_true(wound.dot(builder.normals[triangle * 3]) > 0.0, "face %d is wound to its normal" % triangle)


func test_the_kit_pieces_are_small_and_agree_with_the_shell_shader() -> void:
	for name: String in KIT_PIECES:
		var piece: BusanKit.Piece = BusanKit.piece(name)
		assert_not_null(piece, name)
		if piece == null:
			continue
		assert_true(piece.triangle_count() > 0 and piece.triangle_count() <= MAX_KIT_PIECE_TRIANGLES, "%s: %d triangles" % [name, piece.triangle_count()])
		assert_eq(piece.colors.size(), piece.vertices.size())
		for color: Color in piece.colors:
			if roundi(color.a * 255.0) >= RealPilotEnv.layer_count():
				fail("%s names a layer that does not exist" % name)
				break
	assert_eq(BusanKit.unit_box().triangle_count(), 12)
	var shader: String = BusanTerrainVisuals.SHELL_SHADER_REAL.code
	for style: int in range(BusanKit.STYLE_BAY_M.size()):
		var sizes: String = "vec3(%.1f, %.1f, %.1f)" % [BusanKit.STYLE_BAY_M[style], BusanKit.STYLE_WINDOW_M[style].x, BusanKit.STYLE_WINDOW_M[style].y]
		assert_true(shader.contains(sizes), "the shell shader has the window of style %d: %s" % [style, sizes])
	assert_true(shader.contains("const float MAX_FILL = %.2f;" % BusanKit.MAX_FILL))
	assert_false(shader.contains("ALPHA"), "nothing transparent")
	assert_eq(BusanKit.bays_of(7.3, BusanBuildingLook.Style.HOME), 3)
	assert_eq(BusanKit.bays_of(0.4, BusanBuildingLook.Style.SHOP), 1)
	assert_true(is_equal_approx(BusanKit.opening_width(1.0, BusanBuildingLook.Style.HOME), 0.86))
	# A window on a wall that looks toward +x stands on that wall, turned to it.
	var pose: Transform3D = BusanKit.wall_pose(Vector3(5.0, 3.0, 2.0), Vector2(1.0, 0.0))
	assert_true((pose.basis.z - Vector3(1.0, 0.0, 0.0)).length() < 0.001, "its front looks out of the wall")
	assert_true(RealPilotEnv.layer_count() <= RealPilotEnv.MAX_LAYERS)


## A world of bare ground with a street 6 tiles wide along z (x 70..75) and
## one along x (z 80..85) that cross: the surface of a world tile.
func _crossing_surface(tile: Vector2i) -> int:
	if (tile.x >= 70 and tile.x <= 75) or (tile.y >= 80 and tile.y <= 85):
		return BusanCellTerrain.SURFACE_ROAD_MINOR
	return BusanCellTerrain.SURFACE_GROUND


## The tile bytes of a cell of that world.
func _crossing_tiles(cell: Vector2i) -> PackedByteArray:
	var tiles: PackedByteArray = []
	tiles.resize(50 * 50)
	for z: int in range(50):
		for x: int in range(50):
			tiles[x + z * 50] = _crossing_surface(cell * 50 + Vector2i(x, z))
	return tiles


func test_roads_are_painted_where_they_run_straight_and_bare_ground_is_sorted() -> void:
	var tiles: int = 50
	var land: BusanCellTerrain = BusanCellTerrain.new()
	land.cell = Vector2i(1, 1)
	land.tiles_per_cell = tiles
	land.surface.resize(tiles * tiles)
	land.pad.resize(tiles * tiles)
	for z: int in range(tiles):
		for x: int in range(tiles):
			land.surface[x + z * tiles] = _crossing_surface(Vector2i(x + tiles, z + tiles))
	# A building far from the streets.
	land.pad[5 + 5 * tiles] = 1
	var started: int = Time.get_ticks_usec()
	var detail: BusanGroundDetail.Detail = BusanGroundDetail.of(land, _crossing_tiles)
	print("[ground detail] a cell: %d us" % (Time.get_ticks_usec() - started))
	# The street along z, far from the crossing: local x 20..25.
	for across: int in range(6):
		var at: int = (20 + across) + 5 * tiles
		assert_eq(detail.second[at] & BusanGroundDetail.MARK_PAINTED, BusanGroundDetail.MARK_PAINTED, "painted %d" % across)
		assert_eq(detail.second[at] & (BusanGroundDetail.MARK_ALONG_X | BusanGroundDetail.MARK_CROSSING | BusanGroundDetail.MARK_NO_LINES), 0)
		assert_eq(detail.first[at] & 15, across)
		assert_eq((detail.first[at] >> BusanGroundDetail.WIDTH_SHIFT) + 1, 6)
	# The street along x: its tiles say so.
	assert_eq(detail.second[5 + 32 * tiles] & (BusanGroundDetail.MARK_PAINTED | BusanGroundDetail.MARK_ALONG_X), BusanGroundDetail.MARK_PAINTED | BusanGroundDetail.MARK_ALONG_X)
	assert_eq(detail.first[5 + 32 * tiles] & 15, 2)
	# Where the two cross nothing is painted; before it a crossing, then a stop line.
	assert_eq(detail.second[22 + 32 * tiles], 0, "the junction")
	for step: int in range(BusanGroundDetail.CROSSING_TILES):
		var before: int = 22 + (29 - BusanGroundDetail.CROSSING_FROM - step) * tiles
		assert_eq(detail.second[before] & BusanGroundDetail.MARK_CROSSING, BusanGroundDetail.MARK_CROSSING, "crossing %d" % step)
		assert_eq(detail.second[before] & BusanGroundDetail.MARK_JUNCTION_HIGH, BusanGroundDetail.MARK_JUNCTION_HIGH)
	assert_eq(detail.second[22 + (29 - BusanGroundDetail.STOP_AT) * tiles] & BusanGroundDetail.MARK_STOP, BusanGroundDetail.MARK_STOP)
	assert_eq(detail.second[22 + (36 + BusanGroundDetail.STOP_AT) * tiles] & (BusanGroundDetail.MARK_STOP | BusanGroundDetail.MARK_JUNCTION_HIGH), BusanGroundDetail.MARK_STOP)
	assert_true(detail.painted_tiles > 0 and detail.crossing_tiles == 4 * 6 * BusanGroundDetail.CROSSING_TILES, "%d crossing tiles" % detail.crossing_tiles)
	# Bare ground: a pavement along the street, a yard at the building, earth far from both; a street stays a street.
	assert_eq(detail.kinds[18 + 5 * tiles], BusanGroundDetail.KIND_PAVEMENT)
	assert_eq(detail.kinds[6 + 6 * tiles], BusanGroundDetail.KIND_YARD)
	assert_eq(detail.kinds[5 + 5 * tiles], BusanTerrainGeometry.GroundKind.PAD)
	assert_eq(detail.kinds[45 + 10 * tiles], BusanTerrainGeometry.GroundKind.GROUND)
	assert_eq(detail.kinds[22 + 5 * tiles], BusanTerrainGeometry.GroundKind.ROAD_MINOR)
	assert_true(BusanGroundDetail.KIND_PAVEMENT * BusanTerrainGeometry.KIND_ALPHA_STEP <= 255 and BusanGroundDetail.KIND_PAVEMENT < BusanTerrainVisuals.GROUND_KINDS)
	assert_eq(BusanTerrainVisuals.GROUND_PHOTOS.size(), BusanGroundDetail.KIND_PAVEMENT + 1)
	assert_eq(BusanTerrainVisuals.GROUND_OVER.size(), BusanTerrainVisuals.GROUND_PHOTOS.size())
	assert_eq(BusanTerrainVisuals.GROUND_PHOTO_TINTS.size(), BusanTerrainVisuals.GROUND_PHOTOS.size())
	for key: String in BusanTerrainVisuals.GROUND_PHOTOS:
		assert_true(RealPilotEnv.layer_of(key) >= 0, key)
	# The same every time, and a steep tile stays earth.
	var again: BusanGroundDetail.Detail = BusanGroundDetail.of(land, _crossing_tiles)
	assert_eq(again.kinds, detail.kinds)
	assert_eq(again.first, detail.first)
	assert_eq(again.second, detail.second)
	land.corner_height_cm.resize((tiles + 1) * (tiles + 1))
	land.corner_height_cm[7 + 6 * (tiles + 1)] = BusanGroundDetail.BANK_CM
	assert_eq(BusanGroundDetail.of(land, _crossing_tiles).kinds[6 + 6 * tiles], BusanTerrainGeometry.GroundKind.GROUND, "a bank")
	land.corner_height_cm = PackedInt32Array()
	# In the texture: the kind at the first pixel of a tile, the marks at the next along x and along z.
	var settings: BusanPresentationSettings = BusanPresentationSettings.new()
	var side: int = BusanTerrainGeometry.texture_side(land, settings)
	var per_tile: int = settings.ground_pixels_per_tile
	var plain: PackedByteArray = BusanTerrainGeometry.ground_image_bytes(land, settings, true)
	var marked: PackedByteArray = BusanTerrainGeometry.ground_image_bytes(land, settings, true, PackedColorArray(), detail)
	assert_eq(marked.size(), plain.size())
	var road: int = 22 + 5 * tiles
	var pixel: int = (22 * per_tile + 5 * per_tile * side) * 4
	assert_eq(marked[pixel + 3], BusanTerrainGeometry.GroundKind.ROAD_MINOR * BusanTerrainGeometry.KIND_ALPHA_STEP)
	assert_eq(marked[pixel + 4 + 3], detail.first[road])
	assert_eq(marked[pixel + side * 4 + 3], detail.second[road])
	assert_eq(marked[(18 * per_tile + 5 * per_tile * side) * 4 + 3], BusanGroundDetail.KIND_PAVEMENT * BusanTerrainGeometry.KIND_ALPHA_STEP)
	# Style A (no detail): every pixel of a tile says its kind, as before.
	assert_eq(plain[pixel + 4 + 3], BusanTerrainGeometry.GroundKind.ROAD_MINOR * BusanTerrainGeometry.KIND_ALPHA_STEP)
	assert_eq(plain[(18 * per_tile + 5 * per_tile * side) * 4 + 3], BusanTerrainGeometry.GroundKind.GROUND * BusanTerrainGeometry.KIND_ALPHA_STEP)
	var shader: String = BusanTerrainVisuals.GROUND_SHADER_REAL.code
	assert_true(shader.contains("const int KINDS = %d;" % BusanTerrainVisuals.GROUND_KINDS))
	assert_true(shader.contains("const int KIND_ROAD_MAJOR = %d;" % BusanTerrainGeometry.GroundKind.ROAD_MAJOR) and shader.contains("const int KIND_ROAD_MINOR = %d;" % BusanTerrainGeometry.GroundKind.ROAD_MINOR))
