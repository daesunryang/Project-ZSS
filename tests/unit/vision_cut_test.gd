extends TestCase
## The cutaway while the local player stands inside a building (docs/11
## §2.22, 2026-12-06 "다듬어줘"): what of the building stands between the
## camera and the player is cut off at a height above its floor, by the
## shader (vision.gdshaderinc vision_cuts, VisionPresenter.cuts the same
## rule). Walls, doors and cladding are cut; furniture never is, nor squashed.

const FLOOR_Y: float = 12.5
const EYE: Vector3 = Vector3(10.5, 12.6, 20.5)
## The building's tiles (module 1 m): x 8 .. 13, z 18 .. 22.
const BUILDING: Rect2i = Rect2i(8, 18, 6, 5)
const MODULE_M: float = 1.0
const SHADERS: String = "res://assets/shaders/"


func _settings() -> VisionSettings:
	var settings: VisionSettings = VisionSettings.new()
	settings.cut_height_m = 1.0
	settings.cut_start_m = 0.4
	return settings


func test_the_cut_lies_the_cut_height_above_the_floor_toward_the_camera() -> void:
	var settings: VisionSettings = _settings()
	var cut: Vector4 = VisionPresenter.cut_of(FLOOR_Y, EYE, EYE + Vector3(0.0, 8.0, 6.0), settings)
	assert_true(is_equal_approx(cut.x, FLOOR_Y + settings.cut_height_m), "the floor and the cut height: %s" % str(cut))
	assert_true(Vector2(cut.y, cut.z).is_equal_approx(Vector2(0.0, 1.0)), "toward the camera along the ground")
	assert_true(is_equal_approx(cut.w, settings.cut_start_m), "from a little in front of the player")
	var turned: Vector4 = VisionPresenter.cut_of(FLOOR_Y, EYE, EYE + Vector3(-3.0, 8.0, -4.0), settings)
	assert_true(Vector2(turned.y, turned.z).is_equal_approx(Vector2(-0.6, -0.8)), "turns with the camera")
	assert_true(is_equal_approx(turned.x, cut.x), "the height does not depend on the camera")


func test_no_cut_with_the_camera_straight_above() -> void:
	assert_eq(VisionPresenter.cut_of(FLOOR_Y, EYE, EYE + Vector3(0.0, 10.0, 0.0), _settings()), VisionPresenter.NO_CUT)


func test_the_building_and_the_ring_of_its_outer_walls() -> void:
	assert_eq(VisionPresenter.own_of(BUILDING, 1.5), Vector4(7.0, 17.0, 15.0, 24.0) * 1.5)


func test_what_the_cut_takes_away() -> void:
	var cut: Vector4 = VisionPresenter.cut_of(FLOOR_Y, EYE, EYE + Vector3(0.0, 8.0, 6.0), _settings())
	var own: Vector4 = VisionPresenter.own_of(BUILDING, MODULE_M)
	var eye: Vector2 = Vector2(EYE.x, EYE.z)
	var top: float = FLOOR_Y + 2.4
	assert_true(VisionPresenter.cuts(Vector3(10.5, top, 23.0), cut, own, eye), "the top of the wall between the camera and the player")
	assert_true(VisionPresenter.cuts(Vector3(10.5, cut.x + 0.01, 21.5), cut, own, eye), "just above the cut")
	assert_false(VisionPresenter.cuts(Vector3(10.5, cut.x - 0.01, 23.0), cut, own, eye), "below the cut the wall stays")
	assert_false(VisionPresenter.cuts(Vector3(10.5, top, 18.0), cut, own, eye), "the far side of the room stays")
	assert_false(VisionPresenter.cuts(Vector3(10.5, top, 20.7), cut, own, eye), "right beside the player (cut_start_m)")
	assert_false(VisionPresenter.cuts(Vector3(10.5, top, 24.5), cut, own, eye), "beyond the ring of the outer walls: another building")
	assert_false(VisionPresenter.cuts(Vector3(10.5, top, 23.0), VisionPresenter.NO_CUT, own, eye), "outside a building nothing is cut")


func test_the_settings_cut_below_a_door_head_and_above_the_floor() -> void:
	var settings: VisionSettings = VisionSettings.load_or_default()
	assert_true(settings.cut_height_m > 0.3 and settings.cut_height_m < settings.ceiling_height_m, "something of the walls is left, the doors are open above it")
	assert_true(settings.cut_start_m >= 0.0, "nothing behind the player is cut")


## Only the surfaces that can stand between the camera and the player are
## cut (2026-12-06: furniture is never squashed; at most cut or left whole):
## the plain opaque surface (furniture, floors) is neither cut nor moved.
func test_furniture_is_never_cut_or_squashed() -> void:
	var plain: String = FileAccess.get_file_as_string(SHADERS + "realpilot_env.gdshader")
	assert_false(plain.contains("RP_CUT") or plain.contains("RP_WALL"), "the plain surface is not cut")
	var body: String = FileAccess.get_file_as_string(SHADERS + "realpilot_env.gdshaderinc")
	assert_false(body.is_empty())
	assert_false(body.contains("vision_cut.") or body.contains("vision_lowered"), "no vertex follows the cut height")
	for wrapper: String in ["realpilot_env_cut.gdshader", "realpilot_env_wall.gdshader", "realpilot_env_parts.gdshader", "realpilot_env_parts_cap.gdshader"]:
		assert_true(FileAccess.get_file_as_string(SHADERS + wrapper).contains("#define RP_CUT"), wrapper + " is cut")
	assert_true(FileAccess.get_file_as_string(SHADERS + "realpilot_env_wall.gdshader").contains("cull_disabled"), "a wall shows its dark top where it is cut")
	var cap: String = FileAccess.get_file_as_string(SHADERS + "realpilot_env_parts_cap.gdshader")
	assert_true(cap.contains("cull_disabled") and cap.contains("#define RP_CAP"), "the details of the building: a dark top where they are cut")
	# Two-sided costs every pixel: the material everywhere else stays one-sided.
	for wrapper: String in ["realpilot_env_parts.gdshader", "realpilot_env_cut.gdshader"]:
		assert_true(FileAccess.get_file_as_string(SHADERS + wrapper).contains("cull_back"), wrapper)


func test_the_shader_rule_reads_no_picture() -> void:
	# (Cut in the depth pass: a picture read there made every surface slower, notes/vision-los.md.)
	var include: String = FileAccess.get_file_as_string(SHADERS + "vision.gdshaderinc")
	var start: int = include.find("bool vision_in_cutaway(")
	var end: int = include.find("float vision_ceiling(")
	assert_true(start >= 0 and end > start, "the cutaway functions are there")
	if start >= 0 and end > start:
		assert_false(include.substr(start, end - start).contains("texture"), "vision_in_cutaway and vision_cuts read no texture")


## What the views are told while the player stands inside (cut_area_changed):
## only the walls, doors and cladding there get the materials the cutaway cuts.
func test_the_cut_area_is_the_building_and_the_ring_of_its_outer_walls() -> void:
	assert_eq(VisionPresenter.cut_area_of(BUILDING, 1.5), Rect2(Vector2(7.0, 17.0) * 1.5, Vector2(8.0, 7.0) * 1.5))
	var own: Vector4 = VisionPresenter.own_of(BUILDING, MODULE_M)
	var area: Rect2 = VisionPresenter.cut_area_of(BUILDING, MODULE_M)
	assert_true(area.has_point(Vector2(own.x + 0.01, own.y + 0.01)) and area.has_point(Vector2(own.z - 0.01, own.w - 0.01)), "the same as vision_own")


func test_the_cladding_of_the_cells_the_cut_area_touches_is_cut() -> void:
	var area: Rect2 = Rect2(48.0, 10.0, 6.0, 5.0)
	assert_true(BuildingDecorVisuals.cell_touches(Vector2i(0, 0), 50.0, area), "the cell of most of the building")
	assert_true(BuildingDecorVisuals.cell_touches(Vector2i(1, 0), 50.0, area), "and the next one, where the rest of it lies")
	assert_false(BuildingDecorVisuals.cell_touches(Vector2i(0, 1), 50.0, area))
	assert_false(BuildingDecorVisuals.cell_touches(Vector2i(-1, 0), 50.0, area))
	assert_false(BuildingDecorVisuals.cell_touches(Vector2i(0, 0), 50.0, Rect2()), "outside a building nothing is cut")


## Of those cells, only the batches of cladding with a piece in the cut area
## (2026-12-06: the cut material costs every pixel of a batch a pass).
func test_only_the_cladding_with_a_piece_in_the_cut_area_is_cut() -> void:
	var panel: BoxMesh = BoxMesh.new()
	panel.size = Vector3(1.0, 3.0, 0.1)
	var poses: Array[Transform3D] = [Transform3D(Basis(), Vector3(20.5, 1.5, 9.98)), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(30.0, 1.5, 40.0))]
	var boxes: PackedVector4Array = BuildingDecorVisuals.boxes_of(panel, poses)
	assert_eq(boxes.size(), 2)
	assert_true(boxes[0].is_equal_approx(Vector4(20.0, 9.93, 21.0, 10.03)), "the box of a piece on the ground: %s" % boxes[0])
	assert_true(boxes[1].is_equal_approx(Vector4(29.95, 39.5, 30.05, 40.5)), "turned: %s" % boxes[1])
	var area: Rect2 = Rect2(18.0, 10.0, 6.0, 5.0)
	assert_true(BuildingDecorVisuals.boxes_touch(boxes, area), "a piece on the edge of the building")
	assert_false(BuildingDecorVisuals.boxes_touch(boxes.slice(1), area), "only another building's pieces")
	assert_true(BuildingDecorVisuals.boxes_touch(boxes.slice(1), Rect2(29.0, 40.4, 2.0, 2.0)))
	assert_false(BuildingDecorVisuals.boxes_touch(boxes, Rect2()), "outside a building nothing is cut")
	assert_false(BuildingDecorVisuals.boxes_touch(PackedVector4Array(), area))
