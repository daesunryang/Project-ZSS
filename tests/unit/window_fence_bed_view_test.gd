extends TestCase
## F-12 (docs/09 §15.4.1, docs/11 §2.33): the window wall, the fence, its gate
## and the bed on the client: the mirror, the preview, what is drawn, who lies
## in a bed and what the HUD says. The server side: window_fence_bed_test.gd.

const SELF: String = "player_000001"
const PIECE: String = "structure_000001"
const OTHER: String = "structure_000002"
const FURNITURE: int = StructureGrid.Layer.FURNITURE
const STYLE_A: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A
const PILOT: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT
## Ticks a sleeper is watched for: the pose may not drift.
const WATCHED_FRAMES: int = 30

var _root: Node3D = null
var _hud: Label = null
var _module: StructureNetModule = null
var _mirror: ClientStructureState = null
var _view: BuildPresentation = null
var _state: ClientWorldState = null


func before_each() -> void:
	_root = Node3D.new()
	tree.root.add_child(_root)
	_hud = Label.new()
	var settings: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	ClientInputActions.register(CameraSettings.new(), settings)
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	_module = StructureNetModule.new(StructureNetSettings.new(), catalog)
	_mirror = _module.client_state
	_state = ClientWorldState.new()
	_state.local_player_id = SELF
	_view = BuildPresentation.new(_root, _hud, settings, BuildingSettings.load_or_default(), catalog, ItemCatalog.load_directory(), _module, _state)


func after_each() -> void:
	StyleAModels.use_environment_model_set(STYLE_A)
	_hud.free()
	_module.free()
	_root.free()
	for action: StringName in InputMap.get_actions():
		if not str(action).begins_with("ui_"):
			InputMap.erase_action(action)


func _put(structure_id: String, definition_id: String, tile: Vector2i, rotation: int = 0, state: String = "completed", door_open: bool = false) -> void:
	assert_eq(_mirror.apply_rows([[structure_id, definition_id, tile.x, tile.y, rotation, state, door_open, 1.0, 1.0, {}, {}, 0]]), 1, definition_id)


func test_the_mirror_knows_both_tiles_of_a_bed() -> void:
	var grid: StructureGrid = StructureGrid.new(1.0)
	var head: Vector3i = Vector3i(3, 4, FURNITURE)
	var foot: Vector3i = Vector3i(2, 4, FURNITURE)
	_put(PIECE, "bed", Vector2i(3, 4), 1)
	assert_eq(_mirror.slots_of(PIECE), [head, foot] as Array[Vector3i])
	assert_eq(_mirror.anchor_of(PIECE, grid), Vector3(3.0, 0.0, 4.5))
	assert_eq([_mirror.structure_id_at(head), _mirror.structure_id_at(foot)], [PIECE, PIECE])
	# Said again with another turn, and taken away.
	_put(PIECE, "bed", Vector2i(3, 4), 3)
	assert_eq([_mirror.structure_id_at(foot), _mirror.structure_id_at(Vector3i(4, 4, FURNITURE))], ["", PIECE])
	assert_eq(_mirror.apply_removed([PIECE]), 1)
	assert_eq([_mirror.structure_id_at(head), _mirror.structure_id_at(Vector3i(4, 4, FURNITURE))], ["", ""])
	assert_eq(_mirror.slots_of(PIECE), [] as Array[Vector3i])


func test_the_preview_of_a_bed_knows_what_stands_in_its_way() -> void:
	var grid: StructureGrid = StructureGrid.new(1.0)
	var bed: Dictionary = BuildModePolicy.placement_at(Vector3(3.5, 0.0, 4.5), StructureCatalog.load_directory().get_definition("bed"), grid, 0)
	assert_eq([bed["tile"], bed["anchor"]], [Vector2i(3, 4), Vector3(3.5, 0.0, 5.0)])
	var low: Vector2 = Vector2(-10.0, -10.0)
	var at: Vector3 = Vector3(3.5, 0.0, 3.0)
	assert_true(BuildModePolicy.preview_is_valid(bed, _mirror, at, low, Vector2(10.0, 10.0), 4.0, 1.0))
	assert_false(BuildModePolicy.preview_is_valid(bed, _mirror, at, low, Vector2(10.0, 5.0), 4.0, 1.0), "its foot is off the map")
	# [what stands there, tile, rotation, whether the bed fits]
	for row: Array in [["workbench", Vector2i(3, 5), 0, false], ["dev_wall", Vector2i(3, 4), 2, false], ["fence", Vector2i(3, 5), 0, false], ["dev_wall", Vector2i(3, 4), 0, true], ["dev_floor", Vector2i(3, 5), 0, true]]:
		_put(PIECE, row[0], row[1], row[2])
		assert_eq(BuildModePolicy.preview_is_valid(bed, _mirror, at, low, Vector2(10.0, 10.0), 4.0, 1.0), row[3], str(row))
		assert_eq(_mirror.apply_removed([PIECE]), 1)
	# And no wall through a bed that stands.
	_put(PIECE, "bed", Vector2i(3, 4), 0)
	for row: Array in [[Vector3(3.5, 0.0, 4.9), false], [Vector3(3.5, 0.0, 4.1), true]]:
		var wall: Dictionary = BuildModePolicy.placement_at(row[0], StructureCatalog.load_directory().get_definition("dev_wall"), grid, 0)
		assert_eq(BuildModePolicy.preview_is_valid(wall, _mirror, at, low, Vector2(10.0, 10.0), 4.0, 1.0), row[1], str(row))


func test_the_ghost_of_each_piece_has_its_size_and_stands() -> void:
	var camera: Camera3D = Camera3D.new()
	_root.add_child(camera)
	_state.players[SELF] = {"position": Vector3(0.5, 0.0, 3.5), "yaw": 0.0}
	var map: ClientWorldMap = ClientWorldMap.new()
	assert_eq(map.apply({"cell_size_m": 10.0, "bounds_min_m": [-50.0, -50.0], "bounds_max_m": [50.0, 50.0]}), "")
	camera.position = Vector3(0.5, 2.0, 5.5)
	camera.look_at(Vector3(0.5, 0.0, 0.5))
	_view._build_mode = true
	for definition_id: String in ["window_wall", "fence", "fence_gate", "barricade", "bed"]:
		_view.select(definition_id)
		_view._update_preview(camera, map)
		var box: AABB = _view._ghost.transform * _view._ghost.mesh.get_aabb()
		assert_true(_view._candidate_valid, definition_id)
		assert_true(absf(box.position.y) < 0.03, "%s stands on the ground: %s" % [definition_id, box])
		var size: Vector3 = StructureCatalog.load_directory().get_definition(definition_id).visual_size_m
		assert_true(size == Vector3.ZERO or box.size.distance_to(size) < 0.08, "%s in its size: %s" % [definition_id, box.size])
		assert_true(Vector2(box.get_center().x, box.get_center().z).distance_to(Vector2(_view._candidate["anchor"].x, _view._candidate["anchor"].z)) < 0.08, "%s in its place" % definition_id)


func test_finished_pieces_are_drawn_from_their_models_in_both_sets() -> void:
	for set_name: String in [STYLE_A, PILOT]:
		StyleAModels.use_environment_model_set(set_name)
		for definition_id: String in ["window_wall", "fence", "fence_gate", "barricade", "bed"]:
			assert_not_null(StructureVisuals.model_of(definition_id), "%s %s" % [set_name, definition_id])
		# One sees through the window: nothing is in the middle of its opening.
		var faces: PackedVector3Array = StructureVisuals.model_of("window_wall").get_faces()
		for index: int in range(0, faces.size(), 3):
			assert_null(Geometry3D.segment_intersects_triangle(Vector3(0.0, 1.4, 1.0), Vector3(0.0, 1.4, -1.0), faces[index], faces[index + 1], faces[index + 2]), set_name)
		var bed: AABB = StructureVisuals.model_of("bed").get_aabb()
		assert_true(bed.size.x <= 1.0 and bed.size.z <= 2.0 and bed.size.z > 1.8 and absf(bed.get_center().z) < 0.05, "%s: a bed fills two tiles: %s" % [set_name, bed])
	# A bed stands in the middle of its two tiles, turned, on the higher floor.
	_put(OTHER, "dev_floor", Vector2i(2, 4))
	_put(PIECE, "bed", Vector2i(3, 4), 1)
	var pose: Transform3D = _view.visuals().transform_of(PIECE)
	var floor_m: float = _view.visuals().floor_height_at(Vector3(2.5, 0.0, 4.5))
	assert_true(floor_m > 0.0)
	assert_true(pose.origin.is_equal_approx(Vector3(3.0, floor_m, 4.5)), str(pose.origin))
	assert_eq(pose.basis.z.round(), Vector3.LEFT, "its foot is where it faces")


func test_the_leaf_of_a_gate_swings_at_its_post() -> void:
	_put(PIECE, "fence_gate", Vector2i(3, 4))
	assert_eq(_view.visuals().door_count(), 1)
	var shut: Transform3D = _view.visuals().transform_of(PIECE)
	_put(PIECE, "fence_gate", Vector2i(3, 4), 0, "completed", true)
	var open: Transform3D = _view.visuals().transform_of(PIECE)
	assert_eq(open.origin, shut.origin, "the hinge stays")
	assert_true(absf(open.basis.x.dot(shut.basis.x)) < 0.001, "a quarter turn")
	# Shut, the leaf fills the opening between the posts.
	var leaf: AABB = shut * StyleAModels.mesh_for("fence_gate_leaf").get_aabb()
	assert_true(leaf.position.x > 3.05 and leaf.end.x < 3.95 and leaf.size.x > 0.7, str(leaf))


func test_sight_passes_windows_and_fences_on_the_client_too() -> void:
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	for row: Array in [["dev_wall", true], ["dev_door", true], ["window_wall", false], ["fence", false], ["fence_gate", false], ["barricade", false]]:
		_put(PIECE, row[0], Vector2i.ZERO)
		assert_eq(BuildModePolicy.wall_between(Vector3(0.5, 0.0, -0.5), Vector3(0.5, 0.0, 0.5), 1.0, _mirror, catalog), row[1], row[0])
		var piece: StructureDefinition = catalog.get_definition(row[0])
		assert_eq(VisionGrid.structure_stops_sight(piece.blocks_movement, piece.is_door, "completed", false, piece.see_through), row[1], row[0])


# ------------------------------------------------------------ in the bed

func test_who_sleeps_in_the_middle_of_a_finished_bed_lies_in_it() -> void:
	var middle: Vector3 = Vector3(3.0, 0.0, 4.5)
	assert_null(_view.bed_under(middle), "no bed")
	_put(PIECE, "bed", Vector2i(3, 4), 1, "constructing")
	assert_null(_view.bed_under(middle), "not finished")
	_put(PIECE, "bed", Vector2i(3, 4), 1)
	var bed: Transform3D = _view.bed_under(middle)
	assert_true(bed.origin.is_equal_approx(middle + Vector3.UP * BuildPresentation.MATTRESS_M), str(bed.origin))
	assert_eq(bed.basis.z.round(), Vector3.LEFT)
	assert_null(_view.bed_under(middle + Vector3(0.3, 0.0, 0.0)), "beside its middle one sleeps on the ground")
	assert_eq(_mirror.apply_removed([PIECE]), 1)
	_put(PIECE, "workbench", Vector2i(3, 4))
	assert_null(_view.bed_under(Vector3(3.5, 0.0, 4.5)), "not on a workbench")


## The body of a sleeper, measured on the skeleton of the real people.
func test_a_sleeper_lies_on_the_mattress_with_the_head_on_the_pillow() -> void:
	for sex: String in ["male", "female"]:
		var parts: SurvivorParts = SurvivorParts.create(sex)
		_root.add_child(parts.actor)
		parts.follow_clips()
		var skeleton: Skeleton3D = parts.actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for frame: int in range(WATCHED_FRAMES):
			parts.actor.sync_pose(Vector3.ZERO, PI, frame, 20.0, INF, StyleAActor.SLEEP)
			await tree.process_frame
		parts.actor.position = StyleAActor.SLEEP_SOLES_M
		# In the frame of the bed: its middle on the mattress, the pillow at -Z.
		var head: Vector3 = _bone(skeleton, "mixamorig_Head")
		assert_true(head.z < -0.5 and head.z > -0.85 and absf(head.x) < 0.1, "%s: the head at %s" % [sex, head])
		for bone: String in ["mixamorig_Head", "mixamorig_Hips", "mixamorig_LeftFoot", "mixamorig_RightFoot", "mixamorig_LeftHand", "mixamorig_RightHand"]:
			var at: Vector3 = _bone(skeleton, bone)
			assert_true(at.y > 0.0 and at.y < 0.35 and absf(at.x) < 0.48 and absf(at.z) < 0.98, "%s: %s at %s" % [sex, bone, at])
		# Up again: the actor stands as before.
		parts.actor.sync_pose(Vector3.ZERO, 0.0, WATCHED_FRAMES, 20.0, INF)
		assert_eq(parts.actor.rotation.x, 0.0)
		parts.actor.queue_free()


func _bone(skeleton: Skeleton3D, bone: String) -> Vector3:
	return (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin


func test_the_hud_says_what_a_bed_is_for_and_who_lies_in_one() -> void:
	_put(PIECE, "bed", Vector2i(3, 4))
	_view._target_id = PIECE
	_view._refresh_hud()
	assert_contains(_hud.text, "침대 옆에서 눕기 [R]: 피로가 1.5배 빨리 풀립니다")
	_put(PIECE, "bed", Vector2i(3, 4), 0, "constructing")
	_view._refresh_hud()
	assert_false(_hud.text.contains("침대 옆에서"), "not while it is being built")
	assert_eq(_mirror.apply_removed([PIECE]), 1)
	_put(PIECE, "workbench", Vector2i(3, 4))
	_view._target_id = PIECE
	_view._refresh_hud()
	assert_false(_hud.text.contains("침대 옆에서"), "nobody sleeps on a workbench")
	var settings: ClientPresentationSettings = ClientPresentationSettings.new()
	assert_eq(ClientPresentationFormatter.build_rest_lines({"alive": true, "resting": true, "in_bed": true}, settings), PackedStringArray(["침대에서 휴식 중 (피로가 더 빨리 회복) | 일어나기 [R]"]))
	assert_eq(ClientPresentationFormatter.build_rest_lines({"alive": true, "resting": false, "in_bed": true}, settings), PackedStringArray(["눕기 [R]"]))
