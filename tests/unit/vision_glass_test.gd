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
const DOOR_DEFINITION_ID: String = "dev_door"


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
	return [STRUCTURE_ID, StructureVisuals.WALL_DEFINITION_ID, tile.x, tile.y, rotation, "completed", false, 0.0, 0.35, {}, definition.build_costs.duplicate(), 0]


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


func _wall_batch(root: Node3D, kind: String = "solid") -> MultiMeshInstance3D:
	return root.get_node_or_null(StructureVisuals.BATCH_PREFIX + StructureVisuals.WALL_DEFINITION_ID + "_" + kind) as MultiMeshInstance3D


## The building the player stands in, around the walls of these tests (world metres).
const CUT_AREA: Rect2 = Rect2(-1.0, -1.0, 6.0, 4.0)
## Another building, in another region of the batches (StructureVisuals.BATCH_TILES).
const FAR_CUT_AREA: Rect2 = Rect2(100.0, 100.0, 6.0, 4.0)


func test_a_wall_with_a_window_is_the_same_piece_with_the_window_opened_in_it() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var visuals: StructureVisuals = _visuals(root, VisionField.GLAZED_WINDOW)
	assert_eq(visuals.batch_instance_count(), 1, "still one logical wall")
	assert_eq(root.get_child_count(), 2, "the wall, and its shadow")
	assert_true(visuals.has_visual(STRUCTURE_ID))
	assert_true(visuals.has_window(STRUCTURE_ID))
	var batch: MultiMeshInstance3D = _wall_batch(root, StructureVisuals.WINDOW_KIND)
	assert_not_null(batch, "the batch of the walls with a window")
	if batch != null:
		assert_eq(batch.multimesh.mesh, StyleAModels.mesh_for(StructureVisuals.WALL_DEFINITION_ID), "the same wall piece")
		assert_eq(batch.multimesh.instance_count, 1)
		assert_eq(batch.material_override, RealPilotEnv.wall_material(), "opened outside a building too")
		assert_eq((batch.material_override as ShaderMaterial).shader, RealPilotEnv.SHADER_WALL)
		# INSTANCE_CUSTOM.r 1 (WINDOW_CUSTOM): the window is opened. (The
		# headless rendering server keeps no instance data to read back.)
		assert_true(batch.multimesh.use_custom_data)
		visuals.set_cut_area(CUT_AREA)
		assert_eq(batch.material_override, RealPilotEnv.wall_material(), "and inside it")
	root.free()


## 2026-12-06: the material that opens a window and draws both faces costs
## every pixel of it, so only the walls with a window are drawn with it out
## of the cut area: they have a batch of their own in each region.
func test_walls_with_a_window_have_a_batch_of_their_own() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	var window_slot: Vector3i = StructureGrid.slot_of(StructureDefinition.Placement.EDGE, Vector2i(2, 1), 0)
	visuals.wall_look = func(slot: Vector3i) -> int: return VisionField.GLAZED_WINDOW if slot == window_slot else VisionField.GLAZED_NONE
	var tiles: Array[Vector2i] = [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]
	var rows: Array = []
	for index: int in range(tiles.size()):
		var row: Array = _wall_row(tiles[index], 0)
		row[0] = "structure_%06d" % (index + 1)
		rows.append(row)
	assert_eq(mirror.apply_rows(rows), tiles.size())
	visuals.flush()
	assert_eq(visuals.batch_instance_count(), tiles.size())
	assert_eq(root.get_child_count(), 3, "the walls, the wall with a window, and their shadows")
	var plain: MultiMeshInstance3D = _wall_batch(root)
	var window: MultiMeshInstance3D = _wall_batch(root, StructureVisuals.WINDOW_KIND)
	assert_not_null(plain)
	assert_not_null(window)
	if plain != null and window != null:
		assert_eq([plain.multimesh.instance_count, window.multimesh.instance_count], [2, 1])
		assert_true(plain.multimesh.use_custom_data and window.multimesh.use_custom_data, "NO_WINDOW_CUSTOM and WINDOW_CUSTOM")
		assert_null(plain.material_override, "out of the cut area: as before")
		assert_eq(window.material_override, RealPilotEnv.wall_material())
	assert_false(visuals.has_window("structure_000001"))
	assert_true(visuals.has_window("structure_000002"))
	# The wall with the window goes: its batch goes with it.
	assert_eq(mirror.apply_removed(["structure_000002"]), 1)
	visuals.flush()
	assert_eq(visuals.batch_instance_count(), 2)
	assert_eq(root.get_child_count(), 2)
	assert_null(_wall_batch(root, StructureVisuals.WINDOW_KIND))
	assert_false(visuals.has_window("structure_000002"))
	root.free()


## The walls cast their shadows from one batch with the material of the
## piece, as before (2026-12-06): the shadow passes cost no more, and the
## batch of the walls with a window adds no draw call to them.
func test_the_walls_cast_their_shadows_from_one_plain_batch() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	var window_slot: Vector3i = StructureGrid.slot_of(StructureDefinition.Placement.EDGE, Vector2i(2, 1), 0)
	visuals.wall_look = func(slot: Vector3i) -> int: return VisionField.GLAZED_WINDOW if slot == window_slot else VisionField.GLAZED_NONE
	var rows: Array = []
	for index: int in range(3):
		var row: Array = _wall_row(Vector2i(1 + index, 1), 0)
		row[0] = "structure_%06d" % (index + 1)
		rows.append(row)
	assert_eq(mirror.apply_rows(rows), 3)
	visuals.flush()
	var shadow: MultiMeshInstance3D = _wall_batch(root, StructureVisuals.SHADOW_KIND)
	assert_not_null(shadow)
	if shadow != null:
		assert_eq(shadow.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		assert_eq(shadow.multimesh.instance_count, 3, "every wall")
		assert_eq(shadow.multimesh.mesh, StyleAModels.mesh_for(StructureVisuals.WALL_DEFINITION_ID))
		assert_null(shadow.material_override, "the material of the piece")
		assert_false(shadow.multimesh.use_custom_data)
		visuals.set_cut_area(CUT_AREA)
		assert_null(shadow.material_override, "inside a building too")
	for kind: String in ["solid", StructureVisuals.WINDOW_KIND]:
		var batch: MultiMeshInstance3D = _wall_batch(root, kind)
		assert_not_null(batch, kind)
		if batch != null:
			assert_eq(batch.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, kind)
	assert_eq(visuals.batch_instance_count(), 3, "the shadows are not counted")
	root.free()


## Only the building the local player stands in is cut (2026-12-06): the
## walls of the regions the cut area touches get the material the cutaway
## cuts, the others keep the material of the piece; only materials change.
func test_a_plain_wall_is_cut_only_in_the_cut_area() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var visuals: StructureVisuals = _visuals(root, VisionField.GLAZED_NONE)
	assert_eq(visuals.batch_instance_count(), 1)
	var batch: MultiMeshInstance3D = _wall_batch(root)
	assert_not_null(batch)
	if batch != null:
		assert_eq(batch.multimesh.mesh, StyleAModels.mesh_for(StructureVisuals.WALL_DEFINITION_ID))
		assert_false(visuals.has_window(STRUCTURE_ID), "NO_WINDOW_CUSTOM")
		assert_null(batch.material_override, "outside a building nothing is cut")
		var full: int = visuals.full_rebuild_total
		var regions: int = visuals.region_rebuild_total
		visuals.set_cut_area(CUT_AREA)
		assert_true(visuals.in_cut_area(Vector2i.ZERO))
		assert_eq(batch.material_override, RealPilotEnv.wall_material(), "cut by the cutaway, its top drawn")
		visuals.set_cut_area(FAR_CUT_AREA)
		assert_false(visuals.in_cut_area(Vector2i.ZERO))
		assert_null(batch.material_override, "another building's region")
		visuals.set_cut_area(Rect2())
		assert_null(batch.material_override, "out again")
		visuals.flush()
		assert_eq([visuals.full_rebuild_total, visuals.region_rebuild_total], [full, regions], "nothing was rebuilt")
	root.free()


func test_a_region_built_inside_the_cut_area_is_cut() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	visuals.wall_look = func(_slot: Vector3i) -> int: return VisionField.GLAZED_NONE
	visuals.set_cut_area(CUT_AREA)
	assert_eq(mirror.apply_rows([_wall_row(Vector2i.ZERO, 0)]), 1)
	visuals.flush()
	var batch: MultiMeshInstance3D = _wall_batch(root)
	assert_not_null(batch)
	if batch != null:
		assert_eq(batch.material_override, RealPilotEnv.wall_material())
		visuals.set_cut_area(Rect2())
		assert_null(batch.material_override)
	root.free()


func test_with_the_vision_off_walls_and_doors_are_drawn_as_before() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	var door: Array = _wall_row(Vector2i(2, 0), 0)
	door[0] = "structure_000002"
	door[1] = DOOR_DEFINITION_ID
	door[10] = catalog.get_definition(DOOR_DEFINITION_ID).build_costs.duplicate()
	assert_eq(mirror.apply_rows([_wall_row(Vector2i.ZERO, 0), door]), 2)
	visuals.flush()
	visuals.set_cut_area(CUT_AREA)
	assert_true(root.get_child_count() >= 2, "walls, doors and leaves")
	for child: Node in root.get_children():
		var batch: MultiMeshInstance3D = child as MultiMeshInstance3D
		assert_not_null(batch)
		if batch != null:
			assert_null(batch.material_override, "the material of the piece itself: " + batch.name)
			assert_false(batch.multimesh.use_custom_data, "no window data: " + batch.name)
			assert_eq(batch.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "its own shadow: " + batch.name)
	assert_null(_wall_batch(root, StructureVisuals.SHADOW_KIND), "no batch of shadows")
	root.free()


func test_doors_and_their_leaves_are_cut_in_the_cut_area() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	visuals.wall_look = func(_slot: Vector3i) -> int: return VisionField.GLAZED_NONE
	var door: Array = _wall_row(Vector2i(2, 0), 0)
	door[1] = DOOR_DEFINITION_ID
	door[10] = catalog.get_definition(DOOR_DEFINITION_ID).build_costs.duplicate()
	assert_eq(mirror.apply_rows([door]), 1)
	visuals.flush()
	var named: Dictionary[String, MultiMeshInstance3D] = {}
	for child: Node in root.get_children():
		if child is MultiMeshInstance3D:
			named[str(child.name)] = child as MultiMeshInstance3D
	var body: String = StructureVisuals.BATCH_PREFIX + DOOR_DEFINITION_ID + "_solid"
	assert_true(named.has(body) and named.has(body + "_leaf"), "the door and its leaf: %s" % str(named.keys()))
	for key: String in named:
		assert_null(named[key].material_override, "outside a building: " + key)
	visuals.set_cut_area(CUT_AREA)
	for key: String in named:
		assert_eq(named[key].material_override, RealPilotEnv.cut_material(), key)
	visuals.set_cut_area(Rect2())
	for key: String in named:
		assert_null(named[key].material_override, "out again: " + key)
	root.free()


func test_the_style_a_set_draws_every_wall_as_before() -> void:
	# Its materials have no window to open and its shops no glass front.
	for look: int in [VisionField.GLAZED_WINDOW, VisionField.GLAZED_FRONT]:
		var root: Node3D = Node3D.new()
		var visuals: StructureVisuals = _visuals(root, look)
		assert_eq(visuals.batch_instance_count(), 1)
		var batch: MultiMeshInstance3D = _wall_batch(root)
		assert_not_null(batch)
		if batch != null:
			assert_eq(batch.multimesh.instance_count, 1)
			assert_null(batch.material_override, "no cutaway, no window")
		root.free()


func test_no_wall_is_drawn_behind_the_glass_of_a_shop_front() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var root: Node3D = Node3D.new()
	var visuals: StructureVisuals = _visuals(root, VisionField.GLAZED_FRONT)
	assert_eq(visuals.batch_instance_count(), 0, "nothing is drawn")
	assert_eq(root.get_child_count(), 0)
	assert_true(visuals.has_visual(STRUCTURE_ID), "the wall still has its place (labels, targeting)")
	root.free()
