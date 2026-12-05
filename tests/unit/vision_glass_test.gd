extends TestCase
## Glass one looks through (docs/11 §2.22): which edges of a building have a
## window or the glass of a shop front, and what the wall there is drawn as.

const STRUCTURE_ID: String = "structure_000001"
const SHOP_ORIGIN: Vector2i = Vector2i(20, 30)
const SHOP_SIZE: Vector2i = Vector2i(9, 6)
const DOOR_OFFSET: int = 4
const SIDE_LOW_X: int = 3
const RUNS: Vector2i = Vector2i(3, 2)
const KEYS_TRIED: int = 200
const PILOT: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT
const STYLE_A: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A


func after_each() -> void:
	# (The tests run with the Style A set, tests/run_tests.gd.)
	StyleAModels.use_environment_model_set(STYLE_A)


func _shop(building_id: String = "test_shop") -> MapBuildingDefinition:
	var definition: MapBuildingDefinition = MapBuildingDefinition.new()
	definition.building_id = building_id
	definition.origin_tile = SHOP_ORIGIN
	definition.size_tiles = SHOP_SIZE
	definition.door_side = SIDE_LOW_X
	definition.door_offset = DOOR_OFFSET
	return definition


func _wall_row(tile: Vector2i, rotation: int) -> Array:
	var definition: StructureDefinition = StructureCatalog.load_directory().get_definition(StructureVisuals.WALL_DEFINITION_ID)
	return [STRUCTURE_ID, StructureVisuals.WALL_DEFINITION_ID, tile.x, tile.y, rotation, "completed", false, 0.0, 0.35, {}, definition.build_costs.duplicate()]


func _visuals(root: Node3D, look: int) -> StructureVisuals:
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	visuals.wall_look = func(_slot: Vector3i) -> int: return look
	assert_eq(mirror.apply_rows([_wall_row(Vector2i.ZERO, 0)]), 1)
	visuals.flush()
	return visuals


func test_the_bays_with_glass_lie_beside_the_door_on_its_wall() -> void:
	var door_tile: Vector2i = SHOP_ORIGIN + Vector2i(0, DOOR_OFFSET)
	var seen: Dictionary[String, bool] = {}
	for number: int in range(KEYS_TRIED):
		var definition: MapBuildingDefinition = _shop("shop_%d" % number)
		var key: int = definition.building_id.hash() & BusanTerrainGeometry.HASH_MASK
		var edges: Array[Vector3i] = BusanKitCell.open_bay_edges(definition, RUNS)
		var expected: int = 0
		for side: int in [-1, 1]:
			for index: int in range(RUNS.x if side < 0 else RUNS.y):
				var piece: String = BusanKitCell.bay_piece(key, side, index)
				seen[piece] = true
				if piece != BusanKitCell.BAY_SHUT:
					expected += 1
		assert_eq(edges.size(), expected, "one edge for every bay that is not shut")
		for edge: Vector3i in edges:
			assert_eq(edge.z, SIDE_LOW_X, "on the wall of the door")
			assert_eq(edge.x, door_tile.x)
			assert_true(edge.y != door_tile.y and edge.y >= door_tile.y - RUNS.x and edge.y <= door_tile.y + RUNS.y, "beside the door, within the runs")
		assert_eq(BusanKitCell.open_bay_edges(definition, RUNS), edges, "the same every time")
	assert_eq(seen.size(), 3, "open, half shut and shut bays all occur")


func test_cladding_windows_leave_out_the_door_and_the_glass_of_a_shop_front() -> void:
	var definition: MapBuildingDefinition = _shop()
	var door: Dictionary = MapBuildingPlan.door_piece(definition)
	var door_slot: Vector3i = StructureGrid.slot_of(StructureDefinition.Placement.EDGE, door[MapBuildingPlan.KEY_TILE], door[MapBuildingPlan.KEY_ROTATION])
	var no_doors: Array[Dictionary] = []
	var plain: Array[Vector3i] = BuildingDecorLayout.window_slots(definition, "house", no_doors)
	assert_false(plain.is_empty(), "a house has windows")
	assert_false(plain.has(door_slot), "no window in the door")
	for slot: Vector3i in plain:
		assert_true(slot.z == StructureGrid.Layer.EDGE_LOW_X or slot.z == StructureGrid.Layer.EDGE_LOW_Z, "windows stand on edges")
	# Every tile of the wall of the door is glass of the shop front.
	var front: Array[Vector3i] = []
	for z: int in range(SHOP_SIZE.y):
		if z != DOOR_OFFSET:
			front.append(Vector3i(SHOP_ORIGIN.x, SHOP_ORIGIN.y + z, SIDE_LOW_X))
	var front_slots: Array[Vector3i] = BuildingDecorLayout.slots_of_edges(front)
	assert_eq(front_slots.size(), SHOP_SIZE.y - 1)
	var with_front: Array[Vector3i] = BuildingDecorLayout.window_slots(definition, "house", no_doors, front)
	for slot: Vector3i in front_slots:
		assert_eq(slot.z, StructureGrid.Layer.EDGE_LOW_X)
		assert_eq(slot.x, SHOP_ORIGIN.x)
		assert_false(with_front.has(slot), "no cladding window where the shop front stands")
	var others: int = 0
	for slot: Vector3i in plain:
		if not (slot.z == StructureGrid.Layer.EDGE_LOW_X and slot.x == SHOP_ORIGIN.x):
			others += 1
			assert_true(with_front.has(slot), "the other walls keep their windows")
	assert_true(others > 0)
	assert_true(BuildingDecorLayout.window_slots(definition, "no_such_profile", no_doors).is_empty(), "no facade, no windows")


func test_a_shop_front_stays_a_shop_front_and_sight_passes_it() -> void:
	var field: VisionField = VisionField.new(VisionSettings.new(), 1.0)
	var front: Vector3i = Vector3i(SHOP_ORIGIN.x, SHOP_ORIGIN.y + 1, StructureGrid.Layer.EDGE_LOW_X)
	var window: Vector3i = Vector3i(SHOP_ORIGIN.x, SHOP_ORIGIN.y + 2, StructureGrid.Layer.EDGE_LOW_X)
	var wall: Vector3i = Vector3i(SHOP_ORIGIN.x, SHOP_ORIGIN.y + 3, StructureGrid.Layer.EDGE_LOW_X)
	field.add_glazed([front], VisionField.GLAZED_FRONT)
	field.add_building(_shop(), 0.0, 6.0, [front, window])
	assert_eq(field.glazed_kind(front), VisionField.GLAZED_FRONT, "what was known first stays")
	assert_eq(field.glazed_kind(window), VisionField.GLAZED_WINDOW)
	assert_eq(field.glazed_kind(wall), VisionField.GLAZED_NONE)
	for z: int in range(SHOP_SIZE.y):
		field.set_edge(Vector3i(SHOP_ORIGIN.x, SHOP_ORIGIN.y + z, StructureGrid.Layer.EDGE_LOW_X), true)
	# Standing right outside the shop front and looking in.
	field.update(Vector3(float(SHOP_ORIGIN.x) - 0.5, 0.0, float(SHOP_ORIGIN.y) + 1.5), -PI / 2.0)
	assert_true(field.reaches(Vector2i(SHOP_ORIGIN.x + 3, SHOP_ORIGIN.y + 1)), "through the glass of the front")
	assert_true(field.shows(Vector3(float(SHOP_ORIGIN.x) + 3.5, 0.0, float(SHOP_ORIGIN.y) + 1.5)), "who stands behind the glass is drawn")


func test_storeys_only_the_ground_floor_is_darkened_from_outside() -> void:
	var settings: VisionSettings = VisionSettings.new()
	var field: VisionField = VisionField.new(settings, 1.0)
	var floor_y: float = 12.0
	var number: int = field.add_building(_shop(), floor_y, floor_y + 9.0)
	field.update(Vector3(float(SHOP_ORIGIN.x) - 4.5, 0.0, float(SHOP_ORIGIN.y) + 1.5), -PI / 2.0)
	var inside: Vector2i = SHOP_ORIGIN + Vector2i(2, 2)
	var open: Vector2i = SHOP_ORIGIN - Vector2i(4, 0)
	# The shaders darken a tile of a building up to this height only: what is
	# higher (the roof, the storeys above) is drawn as it always was.
	assert_true(is_equal_approx(field.map_value(inside, VisionField.CHANNEL_CEILING), floor_y + settings.ceiling_height_m), "the ceiling of the ground floor")
	assert_true(is_equal_approx(field.map_value(inside, VisionField.CHANNEL_OPEN), 0.0), "inside a building")
	assert_true(is_equal_approx(field.map_value(open, VisionField.CHANNEL_OPEN), 1.0), "the open")
	assert_true(field.map_value(open, VisionField.CHANNEL_CEILING) > floor_y + 1000.0, "no ceiling over the open")
	assert_true(is_equal_approx(field.building_floor_y(number), floor_y))
	assert_true(is_equal_approx(field.building_top_y(number), floor_y + 9.0), "the camera is kept out up to the top of the storeys above")


func test_a_wall_with_a_window_is_the_same_piece_with_the_material_that_opens_it() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var visuals: StructureVisuals = _visuals(root, VisionField.GLAZED_WINDOW)
	assert_eq(visuals.batch_instance_count(), 1, "still one logical wall")
	assert_eq(root.get_child_count(), 1)
	assert_true(visuals.has_visual(STRUCTURE_ID))
	var batch: MultiMeshInstance3D = root.get_node_or_null(StructureVisuals.BATCH_PREFIX + StructureVisuals.WINDOW_BATCH_NAME) as MultiMeshInstance3D
	assert_not_null(batch, "the batch of walls with a window")
	if batch != null:
		assert_eq(batch.multimesh.mesh, StyleAModels.mesh_for(StructureVisuals.WALL_DEFINITION_ID), "the same wall piece")
		assert_eq(batch.multimesh.instance_count, 1)
		assert_eq(batch.material_override, RealPilotEnv.opening_material())
		assert_eq((batch.material_override as ShaderMaterial).shader, RealPilotEnv.SHADER_OPENING)
	root.free()


func test_walls_with_a_window_share_the_batch_of_their_regions() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	visuals.wall_look = func(_slot: Vector3i) -> int: return VisionField.GLAZED_WINDOW
	var rows: Array = []
	var far: int = StructureVisuals.BATCH_TILES * StructureVisuals.WINDOW_BATCH_REGIONS
	# Two walls of the first batch and one of the next.
	var tiles: Array[Vector2i] = [Vector2i(1, 1), Vector2i(far - 1, 1), Vector2i(far + 1, 1)]
	for index: int in range(tiles.size()):
		var row: Array = _wall_row(tiles[index], 0)
		row[0] = "structure_%06d" % (index + 1)
		rows.append(row)
	assert_eq(mirror.apply_rows(rows), tiles.size())
	visuals.flush()
	assert_eq(visuals.batch_instance_count(), tiles.size())
	assert_eq(root.get_child_count(), 2, "two batches for the three walls")
	var first: MultiMeshInstance3D = root.get_node_or_null(StructureVisuals.BATCH_PREFIX + StructureVisuals.WINDOW_BATCH_NAME) as MultiMeshInstance3D
	assert_not_null(first)
	if first != null:
		assert_eq(first.multimesh.instance_count, 2)
	# One of them goes: its batch is made again, the other stays.
	assert_eq(mirror.apply_removed(["structure_000002"]), 1)
	visuals.flush()
	assert_eq(visuals.batch_instance_count(), 2)
	first = root.get_node_or_null(StructureVisuals.BATCH_PREFIX + StructureVisuals.WINDOW_BATCH_NAME) as MultiMeshInstance3D
	assert_not_null(first)
	if first != null:
		assert_eq(first.multimesh.instance_count, 1)
	root.free()


func test_a_plain_wall_stays_plain() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var visuals: StructureVisuals = _visuals(root, VisionField.GLAZED_NONE)
	assert_eq(visuals.batch_instance_count(), 1)
	var batch: MultiMeshInstance3D = root.get_node_or_null(StructureVisuals.BATCH_PREFIX + StructureVisuals.WALL_DEFINITION_ID + "_solid") as MultiMeshInstance3D
	assert_not_null(batch)
	if batch != null:
		assert_eq(batch.multimesh.mesh, StyleAModels.mesh_for(StructureVisuals.WALL_DEFINITION_ID))
		assert_null(batch.material_override, "the material of the piece itself")
	root.free()


func test_the_style_a_set_draws_every_wall_as_before() -> void:
	# Its materials have no window to open and its shops no glass front.
	for look: int in [VisionField.GLAZED_WINDOW, VisionField.GLAZED_FRONT]:
		var root: Node3D = Node3D.new()
		var visuals: StructureVisuals = _visuals(root, look)
		assert_eq(visuals.batch_instance_count(), 1)
		var batch: MultiMeshInstance3D = root.get_node_or_null(StructureVisuals.BATCH_PREFIX + StructureVisuals.WALL_DEFINITION_ID + "_solid") as MultiMeshInstance3D
		assert_not_null(batch)
		if batch != null:
			assert_eq(batch.multimesh.instance_count, 1)
		root.free()


func test_no_wall_is_drawn_behind_the_glass_of_a_shop_front() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var visuals: StructureVisuals = _visuals(root, VisionField.GLAZED_FRONT)
	assert_eq(visuals.batch_instance_count(), 0, "nothing is drawn")
	assert_eq(root.get_child_count(), 0)
	assert_true(visuals.has_visual(STRUCTURE_ID), "the wall still has its place (labels, targeting)")
	root.free()
