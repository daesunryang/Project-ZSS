class_name ProceduralBuildingLayout
extends RefCounted
## Cuts one generated building into rooms (F-34, docs/09 §15.3.2): the
## interior walls and doors, the outer doors besides the first one, and where
## its shelves and its locked-away room are. Pure: the building, its
## archetype and the random numbers it is given decide everything.
##
## The layouts are original and simple (every room can be reached from the
## outer door; procedural_map_variety_test.gd walks them):
##   BACKROOM      one wall across the far end: a shop and its back room
##                 (gun store, pharmacy, gas station, church and vestry).
##   MARKET        a hall with rows of shelves, a storage strip along the
##                 back with two doors, an office at its end, a back door
##                 (supermarket).
##   CORRIDOR      a corridor along the middle, rooms on both sides with a
##                 door each (police station, school, hospital).
##   BAYS          a garage with several doors in its front and quarters of
##                 two rooms behind a wall (fire station).
##   HALL_OFFICES  a hall with rows of machines, offices across one end,
##                 a loading door (factory).
##   OPEN_AISLES   one hall with rows of racks and a loading door (building
##                 materials warehouse).
## ROOMS, the F-33 layout, is made by ProceduralMapGenerator itself and
## never comes here.
##
## Everything is worked out in the building's own frame: u runs along its
## long side (0 .. length - 1), v along its short side (0 .. depth - 1),
## mirrored so that the first outer door is in the low half of both. So
## "the far end" and "the back" are always away from that door.

const SIDE_U_LOW: int = 0
const SIDE_U_HIGH: int = 1
const SIDE_V_LOW: int = 2
const SIDE_V_HIGH: int = 3
## Tiles between two rows of shelves (a row, then two free tiles).
const SHELF_ROW_STEP: int = 3
## Free tiles between the outer wall and the shelves.
const SHELF_MARGIN: int = 2
const CORRIDOR_WIDTH: int = 2
const MARKET_STORAGE_DEPTH: int = 4
const MARKET_SMALL_STORAGE_DEPTH: int = 3
## A market at least this deep gets the deeper storage strip.
const MARKET_DEEP_FROM: int = 12
## Tiles between two bay doors of a garage.
const BAY_DOOR_STEP: int = 3

## Interior edge pieces ({definition_id, tile, rotation}, MapBuildingPlan
## keys).
var interior: Array[Dictionary] = []
## Outer edge pieces that are a door instead of the wall MapBuildingPlan
## puts there ({definition_id, tile, rotation}).
var extra_doors: Array[Dictionary] = []
## Tiles (counted from the building's first tile) of its rows of shelves,
## row by row. Empty = its containers stand along the outer wall.
var shelf_offsets: Array[Vector2i] = []
## Tiles of its locked-away room (back room, office, armoury).
var secure_offsets: Array[Vector2i] = []

var _origin: Vector2i = Vector2i.ZERO
var _along_x: bool = true
var _length: int = 0
var _depth: int = 0
var _mirror_u: bool = false
var _mirror_v: bool = false
var _wall_id: String = ""
var _door_id: String = ""
var _main_door_tile: Vector2i = Vector2i.ZERO
var _main_door_rotation: int = 0


## The layout of `definition` (whose outer door is decided already).
## `along_x`: its long side lies on the world's x axis.
static func make(rng: RandomNumberGenerator, archetype: ProceduralBuildingArchetype, definition: MapBuildingDefinition, along_x: bool) -> ProceduralBuildingLayout:
	var layout: ProceduralBuildingLayout = ProceduralBuildingLayout.new()
	layout._begin(definition, along_x)
	match archetype.layout:
		ProceduralBuildingArchetype.Layout.BACKROOM:
			layout._backroom(rng)
		ProceduralBuildingArchetype.Layout.MARKET:
			layout._market(rng, archetype.extra_doors)
		ProceduralBuildingArchetype.Layout.CORRIDOR:
			layout._corridor(rng, archetype.room_span_tiles)
		ProceduralBuildingArchetype.Layout.BAYS:
			layout._bays(rng, archetype.extra_doors)
		ProceduralBuildingArchetype.Layout.HALL_OFFICES:
			layout._hall_offices(rng, archetype.extra_doors)
		ProceduralBuildingArchetype.Layout.OPEN_AISLES:
			layout._open_aisles(rng, archetype.extra_doors)
	return layout


# ------------------------------------------------------------ the layouts

@warning_ignore("integer_division")
func _backroom(rng: RandomNumberGenerator) -> void:
	var back: int = clampi(_length / 3, 2, 4)
	_cross_wall(_length - back, 0, _depth, [rng.randi_range(0, _depth - 1)])
	_add_rect(secure_offsets, _length - back, 0, _length, _depth)


@warning_ignore("integer_division")
func _market(rng: RandomNumberGenerator, back_doors: int) -> void:
	var storage: int = MARKET_STORAGE_DEPTH if _depth >= MARKET_DEEP_FROM else MARKET_SMALL_STORAGE_DEPTH
	var office: int = clampi(_length / 5, 3, 6)
	var strip: int = _depth - storage
	_long_wall(strip, 0, _length, [rng.randi_range(1, _length / 2 - 1), rng.randi_range(_length / 2, _length - office - 1)])
	_cross_wall(_length - office, strip, _depth, [rng.randi_range(strip, _depth - 1)])
	_add_rect(secure_offsets, _length - office, strip, _length, _depth)
	if back_doors > 0:
		_outer_door(SIDE_V_HIGH, rng.randi_range(1, _length - office - 2))
	_shelves(0, _length, strip)


@warning_ignore("integer_division")
func _corridor(rng: RandomNumberGenerator, room_span: int) -> void:
	var low: int = (_depth - CORRIDOR_WIDTH) / 2
	var high: int = low + CORRIDOR_WIDTH
	var rooms: int = maxi(_length / maxi(room_span, ProceduralBuildingArchetype.MIN_ROOM_SPAN_TILES), 1)
	var low_doors: Array[int] = []
	var high_doors: Array[int] = []
	for room: int in range(rooms):
		var from: int = _length * room / rooms
		var to: int = _length * (room + 1) / rooms
		low_doors.append(rng.randi_range(from, to - 1))
		high_doors.append(rng.randi_range(from, to - 1))
		if room > 0:
			_cross_wall(from, 0, low, [])
			_cross_wall(from, high, _depth, [])
	_long_wall(low, 0, _length, low_doors)
	_long_wall(high, 0, _length, high_doors)
	# The room at the far end of the far side: away from the outer door.
	_add_rect(secure_offsets, _length * (rooms - 1) / rooms, high, _length, _depth)


@warning_ignore("integer_division")
func _bays(rng: RandomNumberGenerator, bay_doors: int) -> void:
	var garage: int = _length * 3 / 5
	_cross_wall(garage, 0, _depth, [rng.randi_range(0, _depth - 1)])
	_long_wall(_depth / 2, garage, _length, [rng.randi_range(garage, _length - 1)])
	var at: int = 1
	for _door: int in range(bay_doors):
		if at >= garage - 1:
			break
		_outer_door(SIDE_V_LOW, at)
		at += BAY_DOOR_STEP


@warning_ignore("integer_division")
func _hall_offices(rng: RandomNumberGenerator, loading_doors: int) -> void:
	var offices_depth: int = clampi(_length / 6, 3, 6)
	var hall: int = _length - offices_depth
	var offices: int = clampi(_depth / 5, 1, 3)
	var doors: Array[int] = []
	for office: int in range(offices):
		var from: int = _depth * office / offices
		var to: int = _depth * (office + 1) / offices
		doors.append(rng.randi_range(from, to - 1))
		if office > 0:
			_long_wall(from, hall, _length, [])
	_cross_wall(hall, 0, _depth, doors)
	_add_rect(secure_offsets, hall, _depth * (offices - 1) / offices, _length, _depth)
	if loading_doors > 0:
		_outer_door(SIDE_V_HIGH, rng.randi_range(1, hall - 2))
	_shelves(0, hall, _depth)


func _open_aisles(rng: RandomNumberGenerator, loading_doors: int) -> void:
	if loading_doors > 0:
		_outer_door(SIDE_V_HIGH, rng.randi_range(1, _length - 2))
	_shelves(0, _length, _depth)


# ------------------------------------------------------------ the frame

func _begin(definition: MapBuildingDefinition, along_x: bool) -> void:
	_origin = definition.origin_tile
	_along_x = along_x
	_length = definition.size_tiles.x if along_x else definition.size_tiles.y
	_depth = definition.size_tiles.y if along_x else definition.size_tiles.x
	_wall_id = definition.wall_definition_id
	_door_id = definition.door_definition_id
	var door: Dictionary = MapBuildingPlan.door_piece(definition)
	_main_door_tile = door[MapBuildingPlan.KEY_TILE]
	_main_door_rotation = int(door[MapBuildingPlan.KEY_ROTATION])
	var offset: Vector2i = _main_door_tile - _origin
	var door_u: int = offset.x if along_x else offset.y
	var door_v: int = offset.y if along_x else offset.x
	# The first outer door ends up in the low half of both axes.
	_mirror_u = 2 * door_u >= _length
	_mirror_v = 2 * door_v >= _depth


## The tile offset (from the building's first tile) of a tile of the frame.
func _offset(u: int, v: int) -> Vector2i:
	var real_u: int = _length - 1 - u if _mirror_u else u
	var real_v: int = _depth - 1 - v if _mirror_v else v
	return Vector2i(real_u, real_v) if _along_x else Vector2i(real_v, real_u)


## A wall across the long side between the tiles at_u - 1 and at_u, from
## v_from to v_to - 1, with a door at each v of `doors`.
func _cross_wall(at_u: int, v_from: int, v_to: int, doors: Array[int]) -> void:
	# The low side of the tile with the larger real u: every edge has one slot.
	var u: int = at_u - 1 if _mirror_u else at_u
	for v: int in range(v_from, v_to):
		_piece(interior, _door_id if doors.has(v) else _wall_id, _offset(u, v), MapBuildingPlan.SIDE_LOW_X if _along_x else MapBuildingPlan.SIDE_LOW_Z)


## A wall along the long side between the tiles at_v - 1 and at_v, from
## u_from to u_to - 1, with a door at each u of `doors`.
func _long_wall(at_v: int, u_from: int, u_to: int, doors: Array[int]) -> void:
	var v: int = at_v - 1 if _mirror_v else at_v
	for u: int in range(u_from, u_to):
		_piece(interior, _door_id if doors.has(u) else _wall_id, _offset(u, v), MapBuildingPlan.SIDE_LOW_Z if _along_x else MapBuildingPlan.SIDE_LOW_X)


## One more outer door in the side `side` of the frame, at tile `at` along
## it. Left out where the first outer door is.
func _outer_door(side: int, at: int) -> void:
	var offset: Vector2i = Vector2i.ZERO
	var real_side: int = side
	match side:
		SIDE_V_LOW:
			offset = _offset(at, 0)
			real_side = SIDE_V_HIGH if _mirror_v else SIDE_V_LOW
		SIDE_V_HIGH:
			offset = _offset(at, _depth - 1)
			real_side = SIDE_V_LOW if _mirror_v else SIDE_V_HIGH
		SIDE_U_LOW:
			offset = _offset(0, at)
			real_side = SIDE_U_HIGH if _mirror_u else SIDE_U_LOW
		_:
			offset = _offset(_length - 1, at)
			real_side = SIDE_U_LOW if _mirror_u else SIDE_U_HIGH
	var rotation: int = _rotation_of(real_side)
	var tile: Vector2i = _origin + offset
	if tile == _main_door_tile and rotation == _main_door_rotation:
		return
	extra_doors.append({MapBuildingPlan.KEY_DEFINITION_ID: _door_id, MapBuildingPlan.KEY_TILE: tile, MapBuildingPlan.KEY_ROTATION: rotation})


## The edge rotation of a real side of the frame.
func _rotation_of(real_side: int) -> int:
	match real_side:
		SIDE_U_LOW:
			return MapBuildingPlan.SIDE_LOW_X if _along_x else MapBuildingPlan.SIDE_LOW_Z
		SIDE_U_HIGH:
			return MapBuildingPlan.SIDE_HIGH_X if _along_x else MapBuildingPlan.SIDE_HIGH_Z
		SIDE_V_LOW:
			return MapBuildingPlan.SIDE_LOW_Z if _along_x else MapBuildingPlan.SIDE_LOW_X
		_:
			return MapBuildingPlan.SIDE_HIGH_Z if _along_x else MapBuildingPlan.SIDE_HIGH_X


func _piece(pieces: Array[Dictionary], definition_id: String, offset: Vector2i, rotation: int) -> void:
	pieces.append({MapBuildingPlan.KEY_DEFINITION_ID: definition_id, MapBuildingPlan.KEY_TILE: _origin + offset, MapBuildingPlan.KEY_ROTATION: rotation})


func _add_rect(offsets: Array[Vector2i], u_from: int, v_from: int, u_to: int, v_to: int) -> void:
	for u: int in range(u_from, u_to):
		for v: int in range(v_from, v_to):
			offsets.append(_offset(u, v))


## Rows of shelves in the hall u_from .. u_to - 1, v 0 .. v_to - 1: a row
## every SHELF_ROW_STEP tiles, clear of the walls, with a way across in the
## middle.
@warning_ignore("integer_division")
func _shelves(u_from: int, u_to: int, v_to: int) -> void:
	var middle: int = (u_from + u_to) / 2
	var v: int = SHELF_MARGIN
	while v < v_to - SHELF_MARGIN:
		for u: int in range(u_from + SHELF_MARGIN, u_to - SHELF_MARGIN):
			if u != middle and u != middle - 1:
				shelf_offsets.append(_offset(u, v))
		v += SHELF_ROW_STEP
