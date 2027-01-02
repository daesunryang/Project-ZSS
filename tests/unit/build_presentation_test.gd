extends TestCase
## P3-4b pure placement/targeting and Korean building text.

const STRUCTURE_ID: String = "structure_000001"


func after_each() -> void:
	for action: StringName in InputMap.get_actions():
		if not str(action).begins_with("ui_"):
			InputMap.erase_action(action)


func _catalog() -> StructureCatalog:
	return StructureCatalog.load_directory()


func _row(definition_id: String = "dev_wall", tile: Vector2i = Vector2i.ZERO, rotation: int = 0, state: String = "blueprint", fuel: int = 0) -> Array:
	var definition: StructureDefinition = _catalog().get_definition(definition_id)
	return [STRUCTURE_ID, definition_id, tile.x, tile.y, rotation, state, false, 0.0, 0.35, {}, definition.build_costs.duplicate(), fuel]


func test_development_structure_display_names_are_korean() -> void:
	var catalog: StructureCatalog = _catalog()
	var expected: Dictionary[String, String] = {
		"dev_floor": "바닥",
		"dev_wall": "벽",
		"dev_door": "문",
		"dev_storage_box": "보관 상자",
		"campfire": "모닥불",
		"workbench": "작업대",
	}
	for definition_id: String in expected:
		assert_eq(catalog.get_definition(definition_id).display_name, expected[definition_id], definition_id)


func test_ground_hit_tile_edge_rotation_and_preview_checks_are_pure() -> void:
	var grid: StructureGrid = StructureGrid.new(1.0)
	var catalog: StructureCatalog = _catalog()
	var hit: Variant = BuildModePolicy.ground_hit(Vector3(0.2, 5.0, 0.1), Vector3(0.0, -1.0, 0.0), 0.0, 10.0)
	assert_true(hit is Vector3)
	var wall: Dictionary = BuildModePolicy.placement_at(hit, catalog.get_definition("dev_wall"), grid, 0)
	assert_eq(wall.tile, Vector2i.ZERO)
	assert_eq(wall.rotation, 0, "the hit is nearest the low-Z edge")
	assert_eq(wall.slot, Vector3i(0, 0, StructureGrid.Layer.EDGE_LOW_Z))
	var rotated: Dictionary = BuildModePolicy.placement_at(hit, catalog.get_definition("dev_wall"), grid, 1)
	assert_eq(rotated.rotation, 1)
	assert_eq(rotated.slot, Vector3i(1, 0, StructureGrid.Layer.EDGE_LOW_X))
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	assert_true(BuildModePolicy.preview_is_valid(wall, mirror, Vector3(0.5, 0.0, 0.5), Vector2(-2.0, -2.0), Vector2(2.0, 2.0), 4.0, 1.0))
	assert_false(BuildModePolicy.preview_is_valid(wall, mirror, Vector3(20.0, 0.0, 20.0), Vector2(-2.0, -2.0), Vector2(2.0, 2.0), 4.0, 1.0), "range is preview-only")
	assert_true(mirror.apply_rows([_row()]) == 1)
	assert_false(BuildModePolicy.preview_is_valid(wall, mirror, Vector3.ZERO, Vector2(-2.0, -2.0), Vector2(2.0, 2.0), 4.0, 1.0), "mirror occupancy makes the ghost red")


func test_a_standing_wall_or_a_closed_door_is_between_two_places() -> void:
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var south: Vector3 = Vector3(0.5, 0.0, -0.5)
	var north: Vector3 = Vector3(0.5, 0.0, 0.5)
	assert_false(BuildModePolicy.wall_between(south, north, 1.0, mirror, catalog), "nothing stands there")
	# A wall on the low-Z edge of tile (0, 0): a blueprint is not a wall yet.
	assert_true(mirror.apply_rows([_row()]) == 1)
	assert_false(BuildModePolicy.wall_between(south, north, 1.0, mirror, catalog), "a blueprint hides nothing")
	assert_true(mirror.apply_rows([_row("dev_wall", Vector2i.ZERO, 0, "completed")]) == 1)
	assert_true(BuildModePolicy.wall_between(south, north, 1.0, mirror, catalog))
	assert_true(BuildModePolicy.wall_between(north, south, 1.0, mirror, catalog), "from either side")
	assert_true(BuildModePolicy.wall_between(Vector3(0.2, 0.0, -3.5), Vector3(0.8, 0.0, 4.5), 1.0, mirror, catalog), "a long line through the same edge")
	assert_false(BuildModePolicy.wall_between(Vector3(1.5, 0.0, -0.5), Vector3(1.5, 0.0, 0.5), 1.0, mirror, catalog), "beside the wall")
	assert_false(BuildModePolicy.wall_between(south, Vector3(0.9, 0.0, -0.1), 1.0, mirror, catalog), "on the same side")
	assert_false(BuildModePolicy.wall_between(Vector3(-0.5, 0.0, 0.5), Vector3(0.5, 0.0, 0.5), 1.0, mirror, catalog), "across the other edge of the tile")
	assert_false(BuildModePolicy.wall_between(north, north, 1.0, mirror, catalog), "one place")
	# A door: closed it hides, open it does not.
	var door: Array = _row("dev_door", Vector2i.ZERO, 0, "completed")
	assert_true(mirror.apply_rows([door]) == 1)
	assert_true(BuildModePolicy.wall_between(south, north, 1.0, mirror, catalog), "a closed door")
	door[6] = true
	assert_true(mirror.apply_rows([door]) == 1)
	assert_false(BuildModePolicy.wall_between(south, north, 1.0, mirror, catalog), "an open door")


func test_default_camera_aim_pulls_a_wall_inside_range_and_off_the_player_edges() -> void:
	var camera: CameraSettings = CameraSettings.load_or_default()
	var presentation: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	var grid: StructureGrid = StructureGrid.new(1.0)
	var player_position: Vector3 = Vector3(0.5, 0.0, 0.5)
	var target: Vector3 = player_position + Vector3.UP * camera.target_height_m
	var camera_position: Vector3 = CameraOrbitMath.camera_position(target, 0.0, camera.initial_pitch_rad, camera.camera_distance_m)
	var direction: Vector3 = camera_position.direction_to(target)
	var definition: StructureDefinition = _catalog().get_definition("dev_wall")
	var candidate: Dictionary = BuildModePolicy.aimed_placement(camera_position, direction, 0.0, presentation.build_ray_length_m, player_position, presentation.build_preview_min_distance_m, presentation.build_preview_range_m, definition, grid, 0)
	assert_true(bool(candidate.get("hit", false)))
	var preview_distance: float = StructureGrid.flat_distance(player_position, candidate["anchor"])
	assert_true(preview_distance >= presentation.build_preview_min_distance_m, "the default-camera ghost is clear of the player capsule")
	assert_true(preview_distance <= presentation.build_preview_range_m, "the client ghost remains inside server placement reach")
	var player_tile: Vector2i = grid.tile_of(player_position)
	for rotation: int in range(StructureGrid.ROTATION_COUNT):
		assert_ne(candidate["slot"], StructureGrid.slot_of(StructureDefinition.Placement.EDGE, player_tile, rotation), "the preview must not use an edge under the player")
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), _catalog())
	assert_true(BuildModePolicy.preview_is_valid(candidate, mirror, player_position, Vector2(-10.0, -10.0), Vector2(10.0, 10.0), presentation.build_preview_range_m, grid.module_m))


func test_only_build_mode_uses_the_configured_local_player_alpha() -> void:
	var presentation: ClientPresentationSettings = ClientPresentationSettings.new()
	presentation.build_mode_local_player_alpha = 0.30
	assert_eq(BuildModePolicy.local_player_alpha(false, presentation.build_mode_local_player_alpha), 1.0, "leaving build mode restores the original opacity")
	assert_eq(BuildModePolicy.local_player_alpha(true, presentation.build_mode_local_player_alpha), 0.30, "build mode uses the presentation setting")


func test_aim_at_the_players_position_moves_tile_and_edge_pieces_forward() -> void:
	var grid: StructureGrid = StructureGrid.new(1.0)
	var catalog: StructureCatalog = _catalog()
	var player_position: Vector3 = Vector3(0.5, 0.0, 0.5)
	var camera_position: Vector3 = player_position + Vector3(0.0, 1.0, 1.0)
	var direction: Vector3 = camera_position.direction_to(player_position)
	var floor_candidate: Dictionary = BuildModePolicy.aimed_placement(camera_position, direction, 0.0, 100.0, player_position, 2.5, 4.0, catalog.get_definition("dev_floor"), grid, 0)
	assert_true(bool(floor_candidate.get("hit", false)))
	assert_ne(floor_candidate["tile"], grid.tile_of(player_position))
	assert_true(StructureGrid.flat_distance(player_position, floor_candidate["anchor"]) >= 2.5)
	var wall_candidate: Dictionary = BuildModePolicy.aimed_placement(camera_position, direction, 0.0, 100.0, player_position, 2.5, 4.0, catalog.get_definition("dev_wall"), grid, 0)
	assert_true(bool(wall_candidate.get("hit", false)))
	assert_true(StructureGrid.flat_distance(player_position, wall_candidate["anchor"]) >= 2.5)
	for rotation: int in range(StructureGrid.ROTATION_COUNT):
		assert_ne(wall_candidate["slot"], StructureGrid.slot_of(StructureDefinition.Placement.EDGE, grid.tile_of(player_position), rotation))


func test_build_keys_ranges_and_actions_come_from_the_presentation_resource() -> void:
	var shipped: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	assert_eq(shipped.validate().size(), 0, "; ".join(shipped.validate()))
	var keys: Dictionary[StringName, Key] = {
		ClientInputActions.BUILD_MODE: shipped.build_mode_key,
		ClientInputActions.BUILD_FLOOR: shipped.build_floor_key,
		ClientInputActions.BUILD_WALL: shipped.build_wall_key,
		ClientInputActions.BUILD_DOOR: shipped.build_door_key,
		ClientInputActions.BUILD_STORAGE_BOX: shipped.build_storage_box_key,
		ClientInputActions.BUILD_CAMPFIRE: shipped.build_campfire_key,
		ClientInputActions.BUILD_WORKBENCH: shipped.build_workbench_key,
		ClientInputActions.BUILD_WINDOW: shipped.build_window_key,
		ClientInputActions.BUILD_FENCE: shipped.build_fence_key,
		ClientInputActions.BUILD_GATE: shipped.build_gate_key,
		ClientInputActions.BUILD_BED: shipped.build_bed_key,
		ClientInputActions.BUILD_ROTATE: shipped.build_rotate_key,
		ClientInputActions.BUILD_DELIVER: shipped.build_deliver_key,
		ClientInputActions.BUILD_WORK: shipped.build_work_key,
		ClientInputActions.BUILD_REMOVE: shipped.build_remove_key,
	}
	assert_eq(keys.values(), [KEY_L, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_PERIOD, KEY_M, KEY_COMMA, KEY_DELETE])
	ClientInputActions.register(CameraSettings.new(), shipped)
	for action: StringName in keys:
		var events: Array[InputEvent] = InputMap.action_get_events(action)
		assert_eq(events.size(), 1, str(action))
		assert_eq((events[0] as InputEventKey).physical_keycode, keys[action], str(action))
	for range_value: float in [shipped.build_preview_min_distance_m, shipped.build_preview_range_m, shipped.structure_deliver_target_range_m, shipped.structure_work_target_range_m, shipped.structure_remove_target_range_m, shipped.structure_door_target_range_m, shipped.build_ray_length_m]:
		assert_true(range_value > 0.0)
	assert_true(shipped.build_preview_min_distance_m <= shipped.build_preview_range_m)
	assert_true(absf(shipped.build_mode_local_player_alpha - 0.30) < 0.0001)
	var invalid: ClientPresentationSettings = ClientPresentationSettings.new()
	invalid.build_mode_key = invalid.build_floor_key
	assert_eq(invalid.validate().size(), 1, "; ".join(invalid.validate()))
	invalid = ClientPresentationSettings.new()
	invalid.build_preview_min_distance_m = invalid.build_preview_range_m + 0.1
	assert_eq(invalid.validate().size(), 1, "; ".join(invalid.validate()))
	invalid = ClientPresentationSettings.new()
	invalid.build_mode_local_player_alpha = 1.0
	assert_eq(invalid.validate().size(), 1, "; ".join(invalid.validate()))


func test_key_four_selects_the_storage_box_as_the_fourth_build_piece() -> void:
	var root: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	var settings: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	ClientInputActions.register(CameraSettings.new(), settings)
	var catalog: StructureCatalog = _catalog()
	var module: StructureNetModule = StructureNetModule.new(StructureNetSettings.new(), catalog)
	var world: ClientWorldState = ClientWorldState.new()
	var hud: Label = Label.new()
	var presentation: BuildPresentation = BuildPresentation.new(root, hud, settings, BuildingSettings.load_or_default(), catalog, ItemCatalog.load_directory(), module, world)
	assert_true(hud.text.contains("카메라: 휠 줌 | 높이 [PageUp/PageDown]"))
	# The preceding test proves BUILD_STORAGE_BOX is registered on KEY_4;
	# this checks that the presentation offers the matching fourth piece.
	presentation.select(BuildPresentation.STORAGE_BOX_ID)
	assert_eq(presentation.selected_definition_id(), BuildPresentation.STORAGE_BOX_ID)
	assert_eq(catalog.get_definition(BuildPresentation.STORAGE_BOX_ID).placement, StructureDefinition.Placement.FURNITURE)
	hud.free()
	module.free()
	root.free()


func test_completed_doors_batch_frame_and_leaf_and_turn_at_the_hinge() -> void:
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var grid: StructureGrid = StructureGrid.new(1.0)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), grid, ClientPresentationSettings.new())
	var door: Array = _row("dev_door", Vector2i.ZERO, 0, "completed")
	assert_eq(mirror.apply_rows([door]), 1)
	var closed: Transform3D = visuals.transform_of(STRUCTURE_ID)
	assert_eq(visuals.batch_instance_count(), 1, "one logical door")
	assert_eq(visuals.door_count(), 1)
	assert_eq(root.get_child_count(), 2, "frame and leaf each draw in a single batch")
	var frame: MultiMeshInstance3D = root.get_node(StructureVisuals.BATCH_PREFIX + "dev_door_solid") as MultiMeshInstance3D
	assert_eq(frame.multimesh.mesh, StyleAModels.mesh_for("dev_door"))
	assert_true(is_equal_approx(frame.multimesh.mesh.get_aabb().size.x, grid.module_m))
	door[ClientStructureState.ROW_DOOR_OPEN] = true
	assert_eq(mirror.apply_rows([door]), 1)
	var open: Transform3D = visuals.transform_of(STRUCTURE_ID)
	assert_eq(open.origin, closed.origin, "hinge stays in the same place")
	assert_true(is_zero_approx(open.basis.x.dot(closed.basis.x)), "leaf swings a quarter turn")
	assert_eq(root.get_child_count(), 2)
	root.free()


## busan-phase0 (BSN-21): what closes a building is drawn, from models the
## game already has, and reads as something else than a wall or a door.
func test_blocked_doors_and_furniture_piles_are_drawn_from_existing_models() -> void:
	var catalog: StructureCatalog = _catalog()
	var grid: StructureGrid = StructureGrid.new(1.0)
	for definition_id: String in [StructureDressing.BLOCKED_DOOR, StructureDressing.FURNITURE_PILE]:
		assert_not_null(catalog.get_definition(definition_id), definition_id)
		assert_true(StructureDressing.is_available(definition_id), "every model of %s is imported" % definition_id)
		for rotation: int in [0, 1]:
			var root: Node3D = Node3D.new()
			var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
			var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), grid, ClientPresentationSettings.new())
			assert_eq(mirror.apply_rows([_row(definition_id, Vector2i(3, 4), rotation, "blueprint")]), 1)
			assert_eq(visuals.dressed_count(), 0, "a blueprint is the plain see-through box")
			assert_eq(mirror.apply_rows([_row(definition_id, Vector2i(3, 4), rotation, "completed")]), 1)
			assert_eq(visuals.dressed_count(), 1)
			assert_eq(visuals.batch_instance_count(), 1, "one logical structure")
			assert_true(visuals.has_visual(STRUCTURE_ID))
			assert_eq(visuals.door_count(), 0, "it is no door: nobody opens it")
			var anchor: Vector3 = grid.slot_anchor(mirror.slot_of(STRUCTURE_ID))
			assert_true(visuals.transform_of(STRUCTURE_ID).origin.is_equal_approx(anchor), "it stands on its edge")
			# A headless MultiMesh does not give its poses back: the bounds
			# come from the parts, the batches are only counted.
			var drawn: int = 0
			for child: Node in root.get_children():
				var batch: MultiMeshInstance3D = child as MultiMeshInstance3D
				assert_not_null(batch, "only batches: %s" % child.name)
				if batch != null:
					drawn += batch.multimesh.instance_count
			assert_eq(drawn, StructureDressing.parts_of(definition_id, StructureDressing.variant_of(mirror.slot_of(STRUCTURE_ID))).size(), "every part is in a batch")
			root.free()
			for variant: int in range(StructureDressing.variant_count(definition_id)):
				_check_dressing_bounds(definition_id, variant, rotation, visuals.transform_of(STRUCTURE_ID), anchor)
	assert_false(StructureDressing.has_dressing("dev_wall"))
	assert_true(StructureDressing.parts_of("dev_wall", 0).is_empty())
	assert_ne(StructureDressing.parts_of(StructureDressing.FURNITURE_PILE, 0)[0][StructureDressing.KEY_ASSET], StructureDressing.parts_of(StructureDressing.FURNITURE_PILE, 1)[0][StructureDressing.KEY_ASSET], "two piles")


func _check_dressing_bounds(definition_id: String, variant: int, rotation: int, frame: Transform3D, anchor: Vector3) -> void:
	var parts: int = 0
	var bounds: AABB = AABB()
	for part: Dictionary in StructureDressing.parts_of(definition_id, variant):
		var box: AABB = frame * (part[StructureDressing.KEY_POSE] as Transform3D) * StructureDressing.mesh_for(str(part[StructureDressing.KEY_ASSET])).get_aabb()
		bounds = box if parts == 0 else bounds.merge(box)
		parts += 1
	assert_true(parts >= 5, "%s is made of several parts (%d)" % [definition_id, parts])
	var along: float = bounds.size.z if rotation == 1 else bounds.size.x
	var across: float = bounds.size.x if rotation == 1 else bounds.size.z
	print("[dressing] %s look %d rotation %d: %d parts, %.2f m along its edge, %.2f m across, %.2f..%.2f m high" % [definition_id, variant, rotation, parts, along, across, bounds.position.y, bounds.end.y])
	assert_true(along <= 1.2, "it stays on its own edge (%.2f m along)" % along)
	assert_true(across <= 1.5, "it does not fill the tiles beside it (%.2f m across)" % across)
	assert_true(bounds.position.y > -0.05 and bounds.end.y >= 1.5 and bounds.end.y <= 2.7, "it stands on the ground and is as high as a person (%.2f..%.2f)" % [bounds.position.y, bounds.end.y])
	assert_true(absf(bounds.get_center().x - anchor.x) < 0.35 and absf(bounds.get_center().z - anchor.z) < 0.35, "its middle is on the edge")


## busan-phase0: a change rebuilds the batches of its own region only, and
## what is drawn is what a rebuild of everything gives.
func test_a_change_rebuilds_only_its_region_and_draws_the_same() -> void:
	var catalog: StructureCatalog = _catalog()
	var grid: StructureGrid = StructureGrid.new(1.0)
	var root: Node3D = Node3D.new()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), grid, ClientPresentationSettings.new())
	var rows: Array = []
	var number: int = 0
	# Three regions of 32 x 32 tiles: walls, doors, a blocked door, a blueprint, a box.
	for corner: Vector2i in [Vector2i(2, 2), Vector2i(40, 3), Vector2i(-20, 70)]:
		for step: int in range(6):
			number += 1
			var definition_id: String = ["dev_wall", "dev_wall", "dev_door", StructureDressing.BLOCKED_DOOR, "dev_storage_box", "dev_wall"][step]
			var row: Array = _row(definition_id, corner + Vector2i(step * 2, 0), 0, "blueprint" if step == 5 else "completed")
			row[0] = "structure_%06d" % number
			rows.append(row)
	assert_eq(mirror.apply_rows(rows), rows.size())
	assert_eq(visuals.count(), rows.size())
	var full_before: int = visuals.full_rebuild_total
	var regions_before: int = visuals.region_rebuild_total
	assert_eq(regions_before, 3, "the three regions the rows are in were built, nothing else")
	# A door of the second region opens.
	var door: Array = (rows[8] as Array).duplicate()
	door[ClientStructureState.ROW_DOOR_OPEN] = true
	assert_eq(mirror.apply_rows([door]), 1)
	assert_eq(visuals.count(), rows.size())
	assert_eq(visuals.region_rebuild_total, regions_before + 1, "one region was rebuilt")
	assert_eq(visuals.full_rebuild_total, full_before, "not everything")
	# A wall of the third region goes, the blueprint of the first is finished.
	assert_eq(mirror.apply_removed([str((rows[12] as Array)[0])]), 1)
	var finished: Array = (rows[5] as Array).duplicate()
	finished[5] = "completed"
	assert_eq(mirror.apply_rows([finished]), 1)
	assert_false(visuals.has_visual(str((rows[12] as Array)[0])))
	assert_eq(visuals.region_rebuild_total, regions_before + 3)
	assert_eq(visuals.full_rebuild_total, full_before)
	assert_eq(visuals.label_count(), 0, "nothing is unfinished any more")
	# The same mirror drawn from nothing.
	var other_root: Node3D = Node3D.new()
	var fresh: StructureVisuals = StructureVisuals.new(other_root, mirror, catalog, ItemCatalog.load_directory(), grid, ClientPresentationSettings.new())
	assert_eq(visuals.count(), fresh.count())
	assert_eq(visuals.batch_instance_count(), fresh.batch_instance_count())
	assert_eq(visuals.door_count(), fresh.door_count())
	assert_eq(visuals.dressed_count(), fresh.dressed_count())
	assert_eq(visuals.completed_storage(), fresh.completed_storage())
	assert_eq(visuals.completed_storage().size(), 3)
	# How a box stands, for what hangs on its front: turned with the piece.
	var turned: Array = (rows[4] as Array).duplicate()
	turned[ClientStructureState.ROW_ROTATION] = 1
	assert_eq(mirror.apply_rows([turned]), 1)
	var home: Vector3 = grid.slot_home(mirror.slot_of(str(turned[0])))
	assert_true(visuals.completed_storage()[home].is_equal_approx(visuals.transform_of(str(turned[0]))), "%s, the box %s" % [visuals.completed_storage()[home], visuals.transform_of(str(turned[0]))])
	assert_true((visuals.completed_storage()[home].basis * Vector3.BACK).is_equal_approx(Vector3.LEFT), "its front faces -X")
	assert_eq(mirror.apply_rows([rows[4]]), 1)
	var names: PackedStringArray = []
	for child: Node in root.get_children():
		names.append("%s:%d" % [child.name, (child as MultiMeshInstance3D).multimesh.instance_count if child is MultiMeshInstance3D else -1])
	var fresh_names: PackedStringArray = []
	for child: Node in other_root.get_children():
		fresh_names.append("%s:%d" % [child.name, (child as MultiMeshInstance3D).multimesh.instance_count if child is MultiMeshInstance3D else -1])
	names.sort()
	fresh_names.sort()
	assert_eq(names, fresh_names, "the same batches with the same numbers of instances")
	for structure_id: String in mirror.structure_ids():
		assert_true(visuals.transform_of(structure_id).is_equal_approx(fresh.transform_of(structure_id)), structure_id)
	# The mirror is replaced as a whole (join): everything is rebuilt.
	assert_true(mirror.apply_join({}))
	assert_eq(visuals.count(), 0)
	assert_eq(root.get_child_count(), 0, "nothing is left")
	assert_eq(visuals.full_rebuild_total, full_before + 1)
	# The ground changed its heights: everything again.
	assert_eq(mirror.apply_rows(rows), rows.size())
	assert_eq(visuals.count(), rows.size())
	visuals.mark_stale()
	assert_eq(visuals.count(), rows.size())
	assert_eq(visuals.full_rebuild_total, full_before + 2)
	other_root.free()
	root.free()


func test_camera_target_requires_both_aim_and_local_reach() -> void:
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	assert_eq(mirror.apply_rows([_row("dev_wall", Vector2i.ZERO, 0, "completed")]), 1)
	var grid: StructureGrid = StructureGrid.new(1.0)
	var id: String = BuildModePolicy.target_structure(Vector3(0.5, 2.0, 3.0), Vector3(0.0, -0.55, -1.0), Vector3(0.5, 0.0, 0.5), mirror, grid, 100.0, 4.0, 0.8)
	assert_eq(id, STRUCTURE_ID)
	assert_eq(BuildModePolicy.target_structure(Vector3(0.5, 2.0, 3.0), Vector3(1.0, 0.0, 0.0), Vector3(0.5, 0.0, 0.5), mirror, grid, 100.0, 4.0, 0.8), "")
	assert_eq(BuildModePolicy.target_structure(Vector3(0.5, 2.0, 3.0), Vector3(0.0, -0.55, -1.0), Vector3(20.0, 0.0, 20.0), mirror, grid, 100.0, 4.0, 0.8), "")


## busan-phase0: the target is looked for among the slots within reach
## only. The answer is the one a look at every structure gives.
func test_the_target_among_thousands_is_the_one_a_full_search_finds() -> void:
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var grid: StructureGrid = StructureGrid.new(1.0)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261203
	var number: int = 0
	for tile_z: int in range(-30, 30):
		var rows: Array = []
		for tile_x: int in range(-30, 30):
			# One piece a tile, on its own -z or -x side: no slot is used twice.
			if rng.randi_range(0, 99) < 55:
				continue
			number += 1
			var row: Array = _row(["dev_wall", "dev_floor", "dev_door"][rng.randi_range(0, 2)], Vector2i(tile_x, tile_z), rng.randi_range(0, 1) * 3, "completed")
			row[0] = "structure_%06d" % number
			rows.append(row)
		mirror.apply_rows(rows)
	assert_true(mirror.structure_count() > 1000, "more structures than slots within reach (%d)" % mirror.structure_count())
	var found: int = 0
	for _try: int in range(400):
		var player: Vector3 = Vector3(rng.randf_range(-34.0, 34.0), 0.0, rng.randf_range(-34.0, 34.0))
		var yaw: float = rng.randf_range(-PI, PI)
		var origin: Vector3 = player + Vector3(sin(yaw) * 3.0, 2.2, cos(yaw) * 3.0)
		var direction: Vector3 = Vector3(-sin(yaw), rng.randf_range(-0.9, -0.2), -cos(yaw))
		var reach: float = [2.5, 4.0][_try % 2]
		var expected: String = ""
		var best: float = INF
		var ray: Vector3 = direction.normalized()
		for structure_id: String in mirror.structure_ids():
			var anchor: Vector3 = grid.slot_anchor(mirror.slot_of(structure_id))
			var along: float = (anchor - origin).dot(ray)
			if along < 0.0 or along > 100.0 or StructureGrid.flat_distance(player, anchor) > reach or ((anchor - origin) - ray * along).length() > 0.8:
				continue
			if along < best or (along == best and structure_id < expected):
				best = along
				expected = structure_id
		assert_eq(BuildModePolicy.target_structure(origin, direction, player, mirror, grid, 100.0, reach, 0.8), expected, "try %d" % _try)
		if not expected.is_empty():
			found += 1
	assert_true(found > 100, "many of the tries aim at something (%d)" % found)


func test_material_progress_and_every_building_reason_have_korean_text() -> void:
	var items: ItemCatalog = ItemCatalog.load_directory()
	var text: String = StructurePresentationFormatter.material_text({"dev_wood": 4, "dev_nails": 2}, {"dev_wood": 2}, items)
	assert_true(text.contains("2/4"))
	assert_true(text.contains("0/2"))
	var entry: Dictionary = {ClientStructureState.KEY_STATE: "constructing", ClientStructureState.KEY_PROGRESS: 0.35, ClientStructureState.KEY_REQUIRED: {"dev_wood": 4}, ClientStructureState.KEY_DELIVERED: {"dev_wood": 2}}
	var summary: String = StructurePresentationFormatter.structure_summary(entry, 2, items)
	assert_true(summary.contains("35%"))
	assert_true(summary.contains("작업자 2명"))
	var reasons: PackedStringArray = PackedStringArray([
		"unknown_structure_definition", "bad_rotation", "out_of_bounds", "too_far", "cell_not_loaded", "slot_occupied", "blocked_by_entity", "structure_limit", "structure_id_failed", "unknown_structure", "not_owner", "not_a_door", "structure_not_usable", "door_already_in_state", "building_unavailable", "structure_not_under_construction", "structure_under_construction", "materials_complete", "material_not_needed", "no_materials_carried", "item_not_in_inventory", "unknown_inventory", "nothing_to_move", "bad_offer", "duplicate_item", "unknown_item", "materials_missing", "already_working", "not_working", "too_many_workers", "refund_failed", "container_not_empty", "fire_full", "fire_out", "nothing_to_cook",
	])
	for reason: String in reasons:
		assert_true(StructurePresentationFormatter.REASONS.has(reason), reason)
		assert_false(StructurePresentationFormatter.result_text(false, reason).contains(reason), reason)


func test_structure_visuals_follow_add_change_work_and_remove_signals() -> void:
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	assert_eq(mirror.apply_rows([_row()]), 1)
	assert_eq(visuals.count(), 1)
	assert_not_null(visuals.label_of(STRUCTURE_ID))
	assert_eq(visuals.batch_instance_count(), 1)
	assert_true(mirror.apply_work_change("player_000001", STRUCTURE_ID, true, ""))
	assert_true(visuals.label_of(STRUCTURE_ID).text.contains("작업자 1명"))
	assert_eq(mirror.apply_rows([_row("dev_wall", Vector2i.ZERO, 0, "completed")]), 1)
	assert_null(visuals.label_of(STRUCTURE_ID))
	assert_true(visuals.has_visual(STRUCTURE_ID))
	assert_eq(mirror.apply_removed([STRUCTURE_ID]), 1)
	assert_eq(visuals.count(), 0)
	root.free()


func test_storage_box_visual_uses_its_data_size_and_blueprint_transparency() -> void:
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	assert_eq(mirror.apply_rows([_row(BuildPresentation.STORAGE_BOX_ID)]), 1)
	visuals.flush()
	var definition: StructureDefinition = catalog.get_definition(BuildPresentation.STORAGE_BOX_ID)
	var batch: MultiMeshInstance3D = root.get_node(StructureVisuals.BATCH_PREFIX + BuildPresentation.STORAGE_BOX_ID + "_blueprint") as MultiMeshInstance3D
	assert_eq((batch.multimesh.mesh as BoxMesh).size, definition.visual_size_m)
	assert_true((batch.material_override as StandardMaterial3D).albedo_color.a < 1.0)
	assert_eq(mirror.apply_rows([_row(BuildPresentation.STORAGE_BOX_ID, Vector2i.ZERO, 0, "completed")]), 1)
	visuals.flush()
	batch = root.get_node(StructureVisuals.BATCH_PREFIX + BuildPresentation.STORAGE_BOX_ID + "_solid") as MultiMeshInstance3D
	assert_eq(batch.multimesh.mesh, StyleAModels.mesh_for(BuildPresentation.STORAGE_BOX_ID))
	assert_null(batch.material_override, "the completed box keeps its face colors")
	var body: Transform3D = visuals.transform_of(STRUCTURE_ID)
	assert_true((batch.multimesh.mesh.get_aabb().size * body.basis.get_scale()).is_equal_approx(definition.visual_size_m))
	assert_eq(body.origin, Vector3(0.5, 0.0, 0.5))
	assert_null(visuals.label_of(STRUCTURE_ID))
	root.free()


## The fires StructureVisuals keeps under `root`.
func _fires(root: Node3D) -> Array[Node]:
	return root.find_children("Campfire_*", "CampfireView", false, false)


func _named(structure_id: String, row: Array) -> Array:
	row[0] = structure_id
	return row


## F-12: what stands on a tile is turned the way it was placed, and stands on
## the floor somebody laid there once that is finished.
func test_furniture_is_turned_and_stands_on_the_floor_of_its_tile() -> void:
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	var bench: String = "structure_000002"
	for state: String in ["blueprint", "completed"]:
		var ways: Array[Vector3] = []
		for rotation: int in range(StructureGrid.ROTATION_COUNT):
			assert_eq(mirror.apply_rows([_named(bench, _row(BuildPresentation.WORKBENCH_ID, Vector2i.ZERO, rotation, state))]), 1)
			ways.append(visuals.transform_of(bench).basis.z.normalized().round())
		assert_eq(ways, [Vector3.BACK, Vector3.LEFT, Vector3.FORWARD, Vector3.RIGHT] as Array[Vector3], state + ": a quarter clockwise each")
	assert_eq(visuals.transform_of(bench).origin, Vector3(0.5, 0.0, 0.5))
	assert_eq(mirror.apply_rows([_row("dev_floor", Vector2i.ZERO, 0, "constructing")]), 1)
	assert_eq(visuals.transform_of(bench).origin.y, 0.0, "the floor is not there yet")
	assert_eq(mirror.apply_rows([_row("dev_floor", Vector2i.ZERO, 0, "completed")]), 1)
	var top: float = visuals.floor_height_at(Vector3(0.5, 0.0, 0.5))
	assert_true(top > 0.01)
	assert_true(is_equal_approx(visuals.transform_of(bench).origin.y, top), "on the floor: %s, %f" % [visuals.transform_of(bench).origin, top])
	assert_eq(visuals.transform_of(STRUCTURE_ID).origin.y, 0.0, "the floor stays where it was")
	assert_eq(mirror.apply_removed([STRUCTURE_ID]), 1)
	assert_eq(visuals.transform_of(bench).origin.y, 0.0, "back on the ground")
	root.free()


## Both have the same place: the one that can be used or built is aimed at.
func test_of_a_floor_and_a_box_on_it_the_box_is_aimed_at() -> void:
	var catalog: StructureCatalog = _catalog()
	var grid: StructureGrid = StructureGrid.new(1.0)
	var box: String = "structure_000002"
	# [state of the floor, of the box, which is aimed at]
	for row: Array in [["completed", "completed", box], ["completed", "blueprint", box], ["constructing", "completed", STRUCTURE_ID], ["blueprint", "blueprint", box], ["completed", "", STRUCTURE_ID], ["", "completed", box]]:
		for crowd: int in [0, 80]:
			var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
			var rows: Array = []
			if row[0] != "":
				rows.append(_row("dev_floor", Vector2i.ZERO, 0, row[0]))
			if row[1] != "":
				rows.append(_named(box, _row(BuildPresentation.STORAGE_BOX_ID, Vector2i.ZERO, 0, row[1])))
			# With a few pieces the pieces are looked at, with many the tiles.
			for index: int in range(crowd * 4):
				rows.append(_named("structure_%06d" % (index + 10), _row("dev_floor", Vector2i(50 + index % 20, index / 20), 0, "completed")))
			for from: int in range(0, rows.size(), 20):
				mirror.apply_rows(rows.slice(from, from + 20))
			assert_eq(mirror.structure_count(), rows.size(), "setup")
			assert_eq(BuildModePolicy.target_structure(Vector3(0.5, 2.0, 3.0), Vector3(0.0, -2.0, -2.5), Vector3(0.5, 0.0, 1.5), mirror, grid, 100.0, 4.0, 0.8), row[2], "%s, %d others" % [row, crowd * 4])


## The piece in the hand: it stands on the ground whatever it is, furniture is
## seen the way it will face, and it is red where the server refuses it.
func test_the_preview_stands_turns_and_knows_what_fits_on_a_tile() -> void:
	var root: Node3D = Node3D.new()
	tree.root.add_child(root)
	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	var hud: Label = Label.new()
	var settings: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	ClientInputActions.register(CameraSettings.new(), settings)
	var catalog: StructureCatalog = _catalog()
	var module: StructureNetModule = StructureNetModule.new(StructureNetSettings.new(), catalog)
	var world: ClientWorldState = ClientWorldState.new()
	world.local_player_id = "player_000001"
	world.players[world.local_player_id] = {"position": Vector3(0.5, 0.0, 3.5), "yaw": 0.0}
	var presentation: BuildPresentation = BuildPresentation.new(root, hud, settings, BuildingSettings.load_or_default(), catalog, ItemCatalog.load_directory(), module, world)
	var map: ClientWorldMap = ClientWorldMap.new()
	assert_eq(map.apply({"cell_size_m": 10.0, "bounds_min_m": [-50.0, -50.0], "bounds_max_m": [50.0, 50.0]}), "")
	camera.position = Vector3(0.5, 2.0, 5.5)
	camera.look_at(Vector3(0.5, 0.0, 0.5))
	presentation._build_mode = true
	var ghost: MeshInstance3D = presentation._ghost
	for definition_id: String in ["dev_floor", "dev_wall", "dev_storage_box", "campfire", "workbench"]:
		presentation.select(definition_id)
		for _frame: int in 3:
			presentation._update_preview(camera, map)
		var box: AABB = ghost.transform * ghost.mesh.get_aabb()
		assert_true(absf(box.position.y) < 0.001, "%s stands on the ground in every frame: %s" % [definition_id, box])
		var size: Vector3 = catalog.get_definition(definition_id).visual_size_m
		assert_true(size == Vector3.ZERO or box.size.is_equal_approx(size), "%s in its size: %s" % [definition_id, box.size])
	assert_eq(ghost.mesh, StyleAModels.mesh_for("workbench"), "the bench itself")
	presentation._rotation_steps = 1
	presentation._update_preview(camera, map)
	assert_eq(ghost.basis.z.normalized().round(), Vector3.LEFT, "turned as it will stand")
	# On a floor it stands on the floor and is allowed, on a fire it is not.
	var tile: Vector2i = presentation._candidate["tile"]
	for case: Array in [["dev_floor", true], ["campfire", false], ["dev_storage_box", false]]:
		assert_eq(module.client_state.apply_rows([_row(case[0], tile, 0, "completed", 4 if case[0] == "campfire" else 0)]), 1)
		presentation._update_preview(camera, map)
		assert_eq([presentation._candidate["tile"], presentation._candidate_valid], [tile, case[1]], "a workbench on %s" % case[0])
		var top: float = presentation.visuals().floor_height_at(presentation._candidate["anchor"])
		assert_eq(top > 0.0, case[0] == "dev_floor", "setup")
		assert_true(is_equal_approx(ghost.position.y, top), str(ghost.position))
		assert_eq(module.client_state.apply_removed([STRUCTURE_ID]), 1)
	assert_eq(module.client_state.apply_rows([_row("workbench", tile, 0, "completed")]), 1)
	for case: Array in [["dev_floor", true], ["campfire", false], ["dev_wall", true], ["dev_storage_box", false]]:
		presentation.select(case[0])
		presentation._update_preview(camera, map)
		assert_eq([presentation._candidate["tile"], presentation._candidate_valid], [tile, case[1]], "%s on a workbench" % case[0])
	hud.free()
	module.free()
	root.free()


## Whether the window may offer guns: the same answer as BuildingService.nearest_workbench.
func test_a_finished_workbench_is_near_within_the_work_range() -> void:
	var root: Node3D = Node3D.new()
	var hud: Label = Label.new()
	var building: BuildingSettings = BuildingSettings.load_or_default()
	var module: StructureNetModule = StructureNetModule.new(StructureNetSettings.new(), _catalog())
	var world: ClientWorldState = ClientWorldState.new()
	world.local_player_id = "player_000001"
	var presentation: BuildPresentation = BuildPresentation.new(root, hud, ClientPresentationSettings.load_or_default(), building, _catalog(), ItemCatalog.load_directory(), module, world)
	# [state, how far, whether it is near]
	for row: Array in [["completed", 1.0, true], ["constructing", 1.0, false], ["completed", building.work_range_m - 0.01, true], ["completed", building.work_range_m + 0.01, false]]:
		assert_eq(module.client_state.apply_rows([_row("workbench", Vector2i.ZERO, 0, row[0])]), 1)
		world.players[world.local_player_id] = {"position": Vector3(0.5 + row[1], 0.0, 0.5), "yaw": 0.0}
		assert_eq(presentation.is_workbench_near(), row[2], str(row))
		assert_eq(presentation.bench_place(STRUCTURE_ID), Vector3(0.5, 0.0, 0.5) if row[0] == "completed" else null)
	assert_eq([presentation.is_burning_fire_near(), presentation.fire_place(STRUCTURE_ID), presentation.bench_place("")], [false, null, null])
	hud.free()
	module.free()
	root.free()


func test_a_campfire_burns_only_while_it_stands_completed() -> void:
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	var definition: StructureDefinition = catalog.get_definition(CampfireView.DEFINITION_ID)
	assert_eq(mirror.apply_rows([_row(CampfireView.DEFINITION_ID)]), 1)
	visuals.flush()
	assert_eq(_fires(root).size(), 0, "a blueprint does not burn")
	assert_eq(mirror.apply_rows([_row(CampfireView.DEFINITION_ID, Vector2i.ZERO, 0, "completed", 4)]), 1)
	visuals.flush()
	assert_eq(_fires(root).size(), 1, "the completed campfire burns")
	var fire: Node3D = _fires(root)[0] as Node3D
	assert_eq(fire.position, Vector3(0.5, 0.0, 0.5), "in the middle of its tile")
	assert_eq(fire.find_children("*", "MeshInstance3D", false, false).size(), 2, "flames and smoke")
	assert_eq(fire.find_children("*", "OmniLight3D", false, false).size(), 1, "one light")
	var body: MultiMeshInstance3D = root.get_node(StructureVisuals.BATCH_PREFIX + CampfireView.DEFINITION_ID + "_solid") as MultiMeshInstance3D
	assert_eq(body.multimesh.mesh, StyleAModels.mesh_for(CampfireView.DEFINITION_ID), "stones and logs")
	assert_true(body.multimesh.mesh.get_aabb().size.distance_to(definition.visual_size_m) < 0.02, "the preview is as large as the model")
	# Another piece of the region changes: the region is built again.
	var wall: Array = _row("dev_wall", Vector2i(3, 3), 0, "completed")
	wall[0] = "structure_000002"
	assert_eq(mirror.apply_rows([wall]), 1)
	visuals.flush()
	assert_eq(_fires(root).size(), 1, "still one fire")
	assert_eq(mirror.apply_removed([STRUCTURE_ID]), 1)
	visuals.flush()
	assert_eq(_fires(root).size(), 0, "a demolished campfire is out")
	assert_eq(root.find_children("*", "OmniLight3D", true, false).size(), 0)
	root.free()


func test_a_campfire_is_as_large_as_the_wood_that_burns_in_it() -> void:
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	var capacity: int = catalog.get_definition(CampfireView.DEFINITION_ID).fuel_capacity
	assert_eq(mirror.apply_rows([_row(CampfireView.DEFINITION_ID, Vector2i.ZERO, 0, "completed", 4)]), 1)
	visuals.flush()
	var fire: CampfireView = _fires(root)[0] as CampfireView
	assert_eq(fire.shown_size(), 1.0, "the wood it is built of: the size it was shown at first")
	for units: int in range(1, capacity + 1):
		assert_true(CampfireView.size_for(units) > CampfireView.size_for(units - 1), "%d pieces" % units)
	# Wood is added: the same fire grows, little by little.
	var rebuilds: int = visuals.region_rebuild_total
	assert_eq(mirror.apply_rows([_row(CampfireView.DEFINITION_ID, Vector2i.ZERO, 0, "completed", capacity)]), 1)
	visuals.flush()
	assert_eq(visuals.region_rebuild_total, rebuilds, "nothing is built again for it")
	assert_eq(_fires(root)[0], fire)
	fire._process(0.1)
	assert_true(fire.shown_size() > 1.0 and fire.shown_size() < CampfireView.size_for(capacity), "growing")
	fire._process(10.0)
	assert_eq(fire.shown_size(), CampfireView.size_for(capacity))
	var light: OmniLight3D = fire.find_children("*", "OmniLight3D", false, false)[0] as OmniLight3D
	assert_true(light.omni_range > CampfireView.LIGHT_RANGE_M, "a larger fire lights more ground")
	# The wood is burnt up: it dies down and is out; new wood lights it again.
	assert_eq(mirror.apply_rows([_row(CampfireView.DEFINITION_ID, Vector2i.ZERO, 0, "completed", 0)]), 1)
	assert_true(fire.visible)
	fire._process(10.0)
	assert_false(fire.visible, "no flames, no smoke, no light")
	assert_eq(mirror.apply_rows([_row(CampfireView.DEFINITION_ID, Vector2i.ZERO, 0, "completed", 1)]), 1)
	fire._process(10.0)
	assert_true(fire.visible)
	assert_eq(fire.shown_size(), CampfireView.size_for(1))
	root.free()


func test_a_campfire_is_heard_while_it_burns() -> void:
	var root: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	assert_eq(mirror.apply_rows([_row(CampfireView.DEFINITION_ID, Vector2i.ZERO, 0, "completed", 4)]), 1)
	visuals.flush()
	var fire: CampfireView = _fires(root)[0] as CampfireView
	fire._process(0.1)
	assert_true(fire._fire_sound.playing, "the fire")
	assert_false(fire._sizzle_sound.playing or fire._wood_sound.playing, "nobody cooks, no wood was added")
	assert_eq(fire._fire_sound.volume_db, CampfireView.FIRE_DB)
	for player: AudioStreamPlayer3D in [fire._fire_sound, fire._sizzle_sound]:
		assert_true((player.stream as AudioStreamOggVorbis).loop, "goes on for as long as it burns")
	# Somebody cooks: heard at once, and also when the region is built again.
	assert_true(mirror.apply_work_change("player_000001", STRUCTURE_ID, true, ""))
	fire._process(0.1)
	assert_true(fire._sizzle_sound.playing)
	var wall: Array = _row("dev_wall", Vector2i(3, 3), 0, "completed")
	wall[0] = "structure_000002"
	assert_eq(mirror.apply_rows([wall]), 1)
	visuals.flush()
	fire = _fires(root)[0] as CampfireView
	assert_true(fire.cooking)
	assert_false(fire._wood_sound.playing, "no wood was added")
	assert_true(mirror.apply_work_change("player_000001", STRUCTURE_ID, false, "stopped"))
	fire._process(10.0)
	assert_false(fire._sizzle_sound.playing)
	# Wood: a knock, and a louder fire. Burnt up: silence.
	assert_eq(mirror.apply_rows([_row(CampfireView.DEFINITION_ID, Vector2i.ZERO, 0, "completed", 12)]), 1)
	assert_true(fire._wood_sound.playing)
	fire._process(10.0)
	assert_true(fire._fire_sound.volume_db > CampfireView.FIRE_DB)
	fire._wood_sound.stop()
	assert_eq(mirror.apply_rows([_row(CampfireView.DEFINITION_ID, Vector2i.ZERO, 0, "completed", 0)]), 1)
	fire._process(10.0)
	assert_false(fire._fire_sound.playing or fire._wood_sound.playing)
	root.free()


func test_structure_nodes_are_freed_when_removed_or_dropped_by_a_join() -> void:
	var root: Node3D = Node3D.new()
	var catalog: StructureCatalog = _catalog()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: StructureVisuals = StructureVisuals.new(root, mirror, catalog, ItemCatalog.load_directory(), StructureGrid.new(1.0), ClientPresentationSettings.new())
	# Leaving the interest of the client arrives as `removed` ids (P3-057):
	# the node is freed, not only forgotten.
	assert_eq(mirror.apply_rows([_row()]), 1)
	var shown: Node3D = visuals.visual_of(STRUCTURE_ID)
	assert_true(is_instance_valid(shown))
	assert_eq(visuals.batch_instance_count(), 1)
	assert_eq(mirror.apply_removed([STRUCTURE_ID]), 1)
	visuals.flush()
	assert_false(is_instance_valid(shown), "the removed structure's node is freed")
	assert_eq(visuals.batch_instance_count(), 0)
	# A (re)join replaces the mirror without `structure_removed`: what it
	# no longer holds is freed as well.
	assert_eq(mirror.apply_rows([_row()]), 1)
	shown = visuals.visual_of(STRUCTURE_ID)
	assert_true(mirror.apply_join({}))
	visuals.flush()
	assert_false(is_instance_valid(shown), "a structure the join dropped is freed")
	assert_eq(visuals.count(), 0)
	assert_eq(visuals.batch_instance_count(), 0)
	root.free()


func test_build_hud_names_e_when_an_aimed_door_takes_it_from_the_pickup() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var root: Node3D = Node3D.new()
	tree.root.add_child(root)
	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	var hud: Label = Label.new()
	var settings: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	ClientInputActions.register(CameraSettings.new(), settings)
	var building: BuildingSettings = BuildingSettings.load_or_default()
	var catalog: StructureCatalog = _catalog()
	var module: StructureNetModule = StructureNetModule.new(StructureNetSettings.new(), catalog)
	var world: ClientWorldState = ClientWorldState.new()
	world.local_player_id = "player_000001"
	var presentation: BuildPresentation = BuildPresentation.new(root, hud, settings, building, catalog, ItemCatalog.load_directory(), module, world)
	var door: Array = _row("dev_door", Vector2i.ZERO, 0, "completed")
	assert_eq(module.client_state.apply_rows([door]), 1)
	assert_true(module.client_state.apply_work_change("player_000002", STRUCTURE_ID, true, ""))
	assert_eq(presentation.cooking_place("player_000002"), null, "work on another piece is not cooking")
	var anchor: Vector3 = StructureGrid.new(building.grid_module_m).slot_anchor(module.client_state.slot_of(STRUCTURE_ID))
	camera.position = anchor + Vector3(0.0, 1.5, 1.5)
	camera.look_at(anchor)
	world.players[world.local_player_id] = {"position": anchor + Vector3(0.0, 0.0, 1.0), "yaw": 0.0}
	presentation.tick(camera, null)
	assert_eq(presentation.target_id(), STRUCTURE_ID)
	assert_true(hud.text.contains("문 열기 [E] (줍기보다 먼저)"), hud.text)
	door[ClientStructureState.ROW_DOOR_OPEN] = true
	assert_eq(module.client_state.apply_rows([door]), 1)
	presentation.tick(camera, null)
	assert_true(hud.text.contains("문 닫기 [E]"), hud.text)
	# Out of the door reach (the pickup keeps E): no door line.
	world.players[world.local_player_id] = {"position": anchor + Vector3(0.0, 0.0, settings.structure_door_target_range_m + 0.5), "yaw": 0.0}
	presentation.tick(camera, null)
	assert_false(hud.text.contains("[E]"), hud.text)
	# A finished campfire: its wood, and what the two keys do there.
	var fire: Array = _row(CampfireView.DEFINITION_ID, Vector2i.ZERO, 0, "completed", 5)
	assert_eq(module.client_state.apply_removed([STRUCTURE_ID]), 1)
	assert_eq(module.client_state.apply_rows([fire]), 1)
	var home: Vector3 = StructureGrid.new(building.grid_module_m).slot_anchor(module.client_state.slot_of(STRUCTURE_ID))
	camera.position = home + Vector3(0.0, 1.5, 1.5)
	camera.look_at(home)
	world.players[world.local_player_id] = {"position": home + Vector3(0.0, 0.0, 1.0), "yaw": 0.0}
	presentation.tick(camera, null)
	assert_true(hud.text.contains("대상: 모닥불 | 장작 5/12 | 굽는 사람 0명"), hud.text)
	assert_true(hud.text.contains("굽기 [,] | 장작 넣기 [M] | 철거 [Delete]"), hud.text)
	assert_true(module.client_state.apply_work_change(world.local_player_id, STRUCTURE_ID, true, "", "raw_egg"))
	assert_true(module.client_state.apply_work_change("player_000002", STRUCTURE_ID, true, "", "raw_fish"))
	assert_true(hud.text.contains("굽는 중, 멈추기 [,]"), hud.text)
	assert_eq(presentation.cooking_place(world.local_player_id), home, "where the cook kneels")
	assert_eq([presentation.food_over_fire(world.local_player_id), presentation.food_over_fire("player_000002")], ["raw_egg", "raw_fish"], "each cook its own food")
	assert_true(module.client_state.apply_work_change(world.local_player_id, STRUCTURE_ID, false, "fire_out"))
	assert_eq(presentation.cooking_place(world.local_player_id), null)
	fire[ClientStructureState.ROW_FUEL] = 0
	assert_eq(module.client_state.apply_rows([fire]), 1)
	presentation.tick(camera, null)
	assert_true(hud.text.contains("꺼짐 · 장작 0/12"), hud.text)
	assert_true(hud.text.contains("모닥불이 꺼져 굽기를 멈췄습니다"), hud.text)
	# Standing at it is enough for the wood and the food, not to take it down.
	camera.look_at(camera.position + Vector3(0.0, 0.0, -1.0))
	presentation.tick(camera, null)
	assert_eq(presentation.target_id(), STRUCTURE_ID)
	assert_true(hud.text.contains("굽기 [,] | 장작 넣기 [M]"), hud.text)
	assert_false(hud.text.contains("철거"), hud.text)
	world.players[world.local_player_id] = {"position": home + Vector3(0.0, 0.0, settings.structure_work_target_range_m + 0.1), "yaw": 0.0}
	presentation.tick(camera, null)
	assert_eq(presentation.target_id(), "", "too far away")
	hud.free()
	module.free()
	root.free()
