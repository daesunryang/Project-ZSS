extends TestCase
## VisionField and VisionCamera (docs/11 §2.22): who is drawn for the local
## player, what is remembered, and where the camera may stand.

const MODULE_M: float = 1.0
const FLOOR_Y: float = 5.0
const TOP_Y: float = 11.0
const HOUSE_ORIGIN: Vector2i = Vector2i(10, 0)
const HOUSE_SIZE: Vector2i = Vector2i(8, 6)
const DOOR_Z: int = 2
const WINDOW_Z: int = 4
const INNER_WALL_X: int = 14
const INNER_DOOR_Z: int = 1
const LOOK_EAST: float = -PI / 2.0
const LOOK_WEST: float = PI / 2.0


func _house() -> MapBuildingDefinition:
	var definition: MapBuildingDefinition = MapBuildingDefinition.new()
	definition.building_id = "test_house"
	definition.origin_tile = HOUSE_ORIGIN
	definition.size_tiles = HOUSE_SIZE
	return definition


## A house of two rooms (a wall at x = INNER_WALL_X with a door in it), its
## west wall with a door (DOOR_Z) and a window (WINDOW_Z).
func _field(door_open: bool, inner_door_open: bool = false, with_window: bool = true) -> VisionField:
	var field: VisionField = VisionField.new(VisionSettings.new(), MODULE_M)
	var window: Vector3i = Vector3i(HOUSE_ORIGIN.x, WINDOW_Z, StructureGrid.Layer.EDGE_LOW_X)
	var glazed: Array[Vector3i] = []
	if with_window:
		glazed.append(window)
	field.add_building(_house(), FLOOR_Y, TOP_Y, glazed)
	var end: Vector2i = HOUSE_ORIGIN + HOUSE_SIZE
	for z: int in range(HOUSE_ORIGIN.y, end.y):
		field.set_edge(Vector3i(HOUSE_ORIGIN.x, z, StructureGrid.Layer.EDGE_LOW_X), z != DOOR_Z or not door_open)
		field.set_edge(Vector3i(end.x, z, StructureGrid.Layer.EDGE_LOW_X), true)
		field.set_edge(Vector3i(INNER_WALL_X, z, StructureGrid.Layer.EDGE_LOW_X), z != INNER_DOOR_Z or not inner_door_open)
	for x: int in range(HOUSE_ORIGIN.x, end.x):
		field.set_edge(Vector3i(x, HOUSE_ORIGIN.y, StructureGrid.Layer.EDGE_LOW_Z), true)
		field.set_edge(Vector3i(x, end.y, StructureGrid.Layer.EDGE_LOW_Z), true)
	return field


func _at(tile: Vector2i) -> Vector3:
	return Vector3(float(tile.x) + 0.5, 0.0, float(tile.y) + 0.5)


func test_outside_the_inside_is_hidden_and_the_open_is_not() -> void:
	var field: VisionField = _field(false)
	field.update(_at(Vector2i(5, 1)), LOOK_EAST)
	assert_false(field.is_inside(), "the player stands outside")
	assert_false(field.shows(_at(Vector2i(12, 1))), "a zombie in the closed house is not drawn")
	assert_true(field.shows(_at(Vector2i(3, -8))), "a zombie in the open is drawn")
	assert_true(field.shows(_at(Vector2i(-20, 1))), "also behind the camera: out of doors nothing changes")
	assert_true(field.shows(_at(Vector2i(60, 1))), "and far away in the open")


func test_window_shows_what_stands_behind_it() -> void:
	var field: VisionField = _field(false)
	field.update(_at(Vector2i(6, WINDOW_Z)), LOOK_EAST)
	assert_true(field.shows(_at(Vector2i(11, WINDOW_Z))), "straight behind the window")
	assert_false(field.shows(_at(Vector2i(11, 0))), "the corner of the room the window does not show")
	assert_false(field.shows(_at(Vector2i(16, WINDOW_Z))), "the next room behind its wall")
	var blind: VisionField = _field(false, false, false)
	blind.update(_at(Vector2i(6, WINDOW_Z)), LOOK_EAST)
	assert_false(blind.shows(_at(Vector2i(11, WINDOW_Z))), "the same wall without a window hides it")


func test_open_door_shows_and_closed_door_hides() -> void:
	var closed: VisionField = _field(false)
	closed.update(_at(Vector2i(6, DOOR_Z)), LOOK_EAST)
	assert_false(closed.shows(_at(Vector2i(12, DOOR_Z))), "closed door")
	var open: VisionField = _field(true)
	open.update(_at(Vector2i(6, DOOR_Z)), LOOK_EAST)
	assert_true(open.shows(_at(Vector2i(12, DOOR_Z))), "open door")
	# The door closes while the player stands still: the sight is worked out again.
	var before: int = open.recompute_count()
	open.set_edge(Vector3i(HOUSE_ORIGIN.x, DOOR_Z, StructureGrid.Layer.EDGE_LOW_X), true)
	open.update(_at(Vector2i(6, DOOR_Z)), LOOK_EAST)
	assert_eq(open.recompute_count(), before + 1, "a door that moved asks for a new line of sight")
	assert_false(open.shows(_at(Vector2i(12, DOOR_Z))), "closed again")


func test_sight_is_worked_out_only_when_something_changed() -> void:
	var field: VisionField = _field(true)
	var here: Vector3 = _at(Vector2i(6, DOOR_Z))
	assert_eq(field.update(here, LOOK_EAST) & VisionField.SIGHT_CHANGED, VisionField.SIGHT_CHANGED, "the first update")
	var count: int = field.recompute_count()
	assert_eq(field.update(here + Vector3(0.2, 0.0, 0.1), LOOK_EAST), 0, "a step within the tile changes nothing")
	assert_eq(field.update(here, LOOK_EAST + deg_to_rad(1.0)), 0, "nor does a small turn")
	field.update(here, LOOK_WEST)
	assert_eq(field.recompute_count(), count, "turning does not work out the line of sight again")
	field.update(here + Vector3(1.0, 0.0, 0.0), LOOK_EAST)
	assert_eq(field.recompute_count(), count + 1, "the next tile does")
	field.set_edge(Vector3i(500, 500, StructureGrid.Layer.EDGE_LOW_X), true)
	field.update(here + Vector3(1.0, 0.0, 0.0), LOOK_EAST)
	assert_eq(field.recompute_count(), count + 1, "a wall far away does not")


func test_inside_only_what_is_in_view_is_drawn() -> void:
	var field: VisionField = _field(false, false)
	var here: Vector3 = _at(Vector2i(11, WINDOW_Z))
	field.update(here, LOOK_EAST)
	assert_true(field.is_inside(), "the player stands inside")
	assert_eq(field.building_id(field.own_building()), "test_house")
	assert_true(field.shows(_at(Vector2i(13, WINDOW_Z))), "in the same room, in front")
	assert_false(field.shows(_at(Vector2i(16, 3))), "in the next room behind the closed door")
	assert_false(field.shows(_at(Vector2i(3, 3))), "outside behind the wall")
	assert_false(field.shows(_at(Vector2i(6, WINDOW_Z))), "outside behind the player and far: not drawn")
	field.update(here, LOOK_WEST)
	assert_true(field.shows(_at(Vector2i(6, WINDOW_Z))), "turned to the window: outside through the glass")
	assert_false(field.shows(_at(Vector2i(6, 0))), "outside, where the wall is in the way")
	assert_true(field.shows(_at(Vector2i(12, WINDOW_Z))), "one tile behind the player: near enough")
	assert_false(field.shows(_at(Vector2i(13, 5)) + Vector3(0.0, 3.0, 0.0), 3.0), "one storey up is another floor")


func test_same_zombie_shows_once_the_inner_door_opens() -> void:
	var zombie: Vector3 = _at(Vector2i(16, INNER_DOOR_Z))
	var shut: VisionField = _field(false, false)
	shut.update(_at(Vector2i(12, INNER_DOOR_Z)), LOOK_EAST)
	assert_false(shut.shows(zombie), "behind the closed inner door")
	shut.set_edge(Vector3i(INNER_WALL_X, INNER_DOOR_Z, StructureGrid.Layer.EDGE_LOW_X), false)
	shut.update(_at(Vector2i(12, INNER_DOOR_Z)), LOOK_EAST)
	assert_true(shut.shows(zombie), "through the open inner door")
	assert_false(shut.shows(_at(Vector2i(16, 4))), "the rest of that room stays hidden")


func test_rooms_are_remembered_dim_and_unseen_ones_dark() -> void:
	var settings: VisionSettings = VisionSettings.new()
	var field: VisionField = _field(false, false)
	field.update(_at(Vector2i(11, 3)), LOOK_EAST)
	var near_room: Vector2i = Vector2i(13, 3)
	var far_room: Vector2i = Vector2i(16, 3)
	var open: Vector2i = Vector2i(4, 3)
	assert_true(field.was_seen(near_room), "the room in view is remembered")
	assert_false(field.was_seen(far_room), "the room behind the door is not")
	assert_true(is_equal_approx(field.map_value(near_room, VisionField.CHANNEL_BRIGHTNESS), settings.remembered_brightness), "seen: remembered dim")
	assert_true(is_equal_approx(field.map_value(far_room, VisionField.CHANNEL_BRIGHTNESS), settings.unseen_brightness), "never seen: dark")
	assert_eq(field.map_value(open, VisionField.CHANNEL_OPEN), 1.0, "the open is marked as open")
	assert_eq(field.map_value(near_room, VisionField.CHANNEL_OPEN), 0.0, "the room is marked as inside")
	assert_eq(field.map_value(near_room, VisionField.CHANNEL_OWN), 1.0, "the player's own building")
	assert_eq(field.map_value(Vector2i(9, 3), VisionField.CHANNEL_OWN), 1.0, "and the ring around it (its outer walls)")
	assert_eq(field.map_value(open, VisionField.CHANNEL_OWN), 0.0, "not the open beyond")
	assert_true(is_equal_approx(field.map_value(near_room, VisionField.CHANNEL_CEILING), FLOOR_Y + settings.ceiling_height_m), "the ceiling of the ground floor")
	assert_true(is_equal_approx(field.map_value(Vector2i(9, 3), VisionField.CHANNEL_CEILING), FLOOR_Y + settings.ceiling_height_m), "the ring carries the same ceiling")
	# Walking out: the room stays remembered, the building is no longer the player's own.
	var changes: int = field.update(_at(Vector2i(5, 3)), LOOK_WEST)
	assert_eq(changes & VisionField.MAP_CHANGED, VisionField.MAP_CHANGED, "leaving changes the map picture")
	assert_false(field.is_inside())
	assert_eq(field.map_value(near_room, VisionField.CHANNEL_OWN), 0.0, "own mark cleared")
	assert_true(field.was_seen(near_room), "still remembered from outside")
	assert_false(field.shows(_at(near_room)), "but nobody in it is drawn now")


func test_pictures_have_the_sizes_the_shaders_expect() -> void:
	var field: VisionField = _field(false)
	field.update(_at(Vector2i(5, 1)), LOOK_EAST)
	assert_eq(field.sight_bytes().size(), field.sight_side() * field.sight_side(), "sight picture")
	assert_eq(field.map_floats().size(), field.map_side() * field.map_side() * VisionField.MAP_CHANNELS, "map picture")
	assert_eq(field.sight_origin_tile(), Vector2i(5, 1) - Vector2i.ONE * floori(float(field.sight_side()) * 0.5), "the eye tile is the middle of the sight picture")
	assert_true(field.sight_bytes()[floori(float(field.sight_side() * field.sight_side()) * 0.5)] == VisionLos.REACHED, "the eye tile is reached")
	# A long walk moves the middle of the map picture; what was seen stays.
	field.update(_at(Vector2i(11, 3)), LOOK_EAST)
	field.update(_at(Vector2i(11, 3)) + Vector3(0.0, 0.0, 0.0), LOOK_WEST)
	var first_origin: Vector2i = field.map_origin_tile()
	field.update(_at(Vector2i(40, 30)), LOOK_EAST)
	assert_true(field.map_origin_tile() != first_origin, "the map picture moved along")
	assert_true(is_equal_approx(field.map_value(Vector2i(13, 3), VisionField.CHANNEL_BRIGHTNESS), VisionSettings.new().remembered_brightness), "the remembered room is drawn in the new picture")


func test_disabled_settings_show_everything() -> void:
	var settings: VisionSettings = VisionSettings.new()
	settings.enabled = false
	var field: VisionField = VisionField.new(settings, MODULE_M)
	field.add_building(_house(), FLOOR_Y, TOP_Y)
	field.update(_at(Vector2i(5, 1)), LOOK_EAST)
	assert_true(field.shows(_at(Vector2i(12, 1))), "switched off: everybody is drawn")


func test_camera_is_pulled_in_front_of_a_building() -> void:
	var field: VisionField = _field(false)
	field.update(_at(Vector2i(8, 3)), LOOK_WEST)
	var blocked: Callable = func(tile: Vector2i, y: float) -> bool:
		var number: int = field.building_at(tile)
		return number != VisionField.NO_BUILDING and number != field.own_building() and y < field.building_top_y(number)
	var target: Vector3 = Vector3(8.5, FLOOR_Y + 1.5, 3.5)
	# Looking west: the camera wants to stand 6 m east of the player, inside the house.
	var wanted: Vector3 = target + Vector3(6.0, 2.0, 0.0)
	var margin: float = 0.35
	var pulled: Vector3 = VisionCamera.pulled_position(target, wanted, MODULE_M, blocked, margin, 0.8)
	assert_true(pulled.x < float(HOUSE_ORIGIN.x), "the camera stays outside the wall: x %.2f" % pulled.x)
	assert_true(is_equal_approx(VisionCamera.free_length(target, wanted, MODULE_M, blocked), (wanted - target).length() * 1.5 / 6.0), "the line is free up to the wall")
	assert_true(absf((pulled - target).normalized().dot((wanted - target).normalized()) - 1.0) < 0.0001, "pulled along its own line")
	assert_true(is_equal_approx(pulled.distance_to(target), (wanted - target).length() * 1.5 / 6.0 - margin), "it stops the margin before the wall")
	# Away from the house the camera is left alone.
	var free: Vector3 = target + Vector3(-6.0, 2.0, 0.0)
	assert_eq(VisionCamera.pulled_position(target, free, MODULE_M, blocked, margin, 0.8), free, "nothing in the way")
	# Right at the wall it keeps its smallest distance.
	var close_target: Vector3 = Vector3(9.9, FLOOR_Y + 1.5, 3.5)
	var close: Vector3 = VisionCamera.pulled_position(close_target, close_target + Vector3(6.0, 2.0, 0.0), MODULE_M, blocked, margin, 0.8)
	assert_true(is_equal_approx(close.distance_to(close_target), 0.8), "never nearer than the smallest distance")
	# Above the roof the line is free.
	var high: Vector3 = target + Vector3(3.0, 20.0, 0.0)
	assert_eq(VisionCamera.pulled_position(target, high, MODULE_M, blocked, margin, 0.8), high, "over the building")
	# Diagonal lines and negative directions.
	var diagonal: Vector3 = Vector3(8.5, FLOOR_Y + 1.5, -2.5)
	var diagonal_pulled: Vector3 = VisionCamera.pulled_position(diagonal, diagonal + Vector3(5.0, 1.0, 5.0), MODULE_M, blocked, margin, 0.8)
	assert_eq(field.building_at(field.tile_of(diagonal_pulled)), VisionField.NO_BUILDING, "a slanted line stops outside as well")


func test_camera_may_stay_inside_the_players_own_building() -> void:
	var field: VisionField = _field(false)
	field.update(_at(Vector2i(11, 3)), LOOK_WEST)
	var blocked: Callable = func(tile: Vector2i, y: float) -> bool:
		var number: int = field.building_at(tile)
		return number != VisionField.NO_BUILDING and number != field.own_building() and y < field.building_top_y(number)
	var target: Vector3 = Vector3(11.5, FLOOR_Y + 1.5, 3.5)
	var wanted: Vector3 = target + Vector3(4.0, 2.0, 0.0)
	assert_eq(VisionCamera.pulled_position(target, wanted, MODULE_M, blocked, 0.35, 0.8), wanted, "inside its own building the camera is free")
