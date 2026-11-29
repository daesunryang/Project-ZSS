class_name ProceduralHouseLayout
extends RefCounted
## The homes of generator version 3 (F-35, docs/09 §15.3.3): footprints
## that are no plain rectangle, rooms cut again and again, and buildings of
## several households. Pure: the building, its archetype and the random
## numbers it is given decide everything. Original layouts, taken from no
## other game.
##
## A footprint is the building's rectangle without the rectangles of
## MapBuildingDefinition.cut_rects (cut_rects() here makes them):
##   L  one corner is cut away;
##   T  both corners of one long side (a bar and a stem);
##   U  the middle of one long side (two wings around a court);
##   Z  two opposite corners (two bars that overlap in the middle).
## Every arm that is left is at least ProceduralBuildingArchetype
## .MIN_ARM_TILES wide.
##
## HOUSE: the rectangle is cut into rooms: the largest room that is long
## enough is cut across its long side, as often as the archetype allows. A
## wall stands only between two tiles of the footprint and has one door.
## UNITS: households side by side along the long side, each with an outer
## door of its own in the front and (when deep enough) a back room; the
## walls between households have no door.
##
## Whatever the cuts gave, every tile of the footprint can be walked to
## from an outer door: a wall that closes a part off gets a door (see
## _open_closed_rooms).

## Tiles between the outer wall of the footprint and the edge of a cut-out
## along the long side, at least.
const MIN_ARM: int = ProceduralBuildingArchetype.MIN_ARM_TILES
## A cut-out is at least this deep and this long.
const MIN_CUT: int = 2
## A household at least this deep gets a back room.
const UNIT_BACK_ROOM_FROM: int = 5
const MAX_UNITS: int = 6

## Interior edge pieces ({definition_id, tile, rotation}, MapBuildingPlan
## keys).
var interior: Array[Dictionary] = []
## Outer edges that hold a door besides the first outer door.
var extra_doors: Array[Dictionary] = []


## The rectangles (tiles counted from the building's first tile) a footprint
## of `shape` leaves out of a building of `size`. `along_x`: its long side
## lies on the world's x axis.
@warning_ignore("integer_division")
static func cut_rects(rng: RandomNumberGenerator, shape: int, size: Vector2i, along_x: bool) -> Array[Rect2i]:
	var length: int = size.x if along_x else size.y
	var depth: int = size.y if along_x else size.x
	# Cuts in the frame (u along the long side, v along the short side).
	var cuts: Array[Rect2i] = []
	var flip_u: bool = rng.randi_range(0, 1) == 1
	var flip_v: bool = rng.randi_range(0, 1) == 1
	match shape:
		ProceduralBuildingArchetype.Shape.L:
			var cut_u: int = rng.randi_range(maxi(length / 3, MIN_CUT), length - MIN_ARM)
			var cut_v: int = rng.randi_range(maxi(depth / 3, MIN_CUT), depth - MIN_ARM)
			cuts.append(Rect2i(length - cut_u, depth - cut_v, cut_u, cut_v))
		ProceduralBuildingArchetype.Shape.T:
			var cut_u: int = rng.randi_range(MIN_CUT, (length - MIN_ARM) / 2)
			var cut_v: int = rng.randi_range(MIN_CUT, depth - MIN_ARM)
			cuts.append(Rect2i(0, depth - cut_v, cut_u, cut_v))
			cuts.append(Rect2i(length - cut_u, depth - cut_v, cut_u, cut_v))
		ProceduralBuildingArchetype.Shape.U:
			var cut_u: int = rng.randi_range(MIN_CUT, length - 2 * MIN_ARM)
			var cut_v: int = rng.randi_range(MIN_CUT, depth - MIN_ARM)
			var from: int = rng.randi_range(MIN_ARM, length - MIN_ARM - cut_u)
			cuts.append(Rect2i(from, depth - cut_v, cut_u, cut_v))
		ProceduralBuildingArchetype.Shape.Z:
			var low_v: int = rng.randi_range(MIN_CUT, depth - MIN_ARM - MIN_CUT)
			var high_v: int = rng.randi_range(MIN_CUT, depth - MIN_ARM - low_v)
			var low_u: int = rng.randi_range(MIN_CUT, length - MIN_ARM)
			var high_u: int = rng.randi_range(MIN_CUT, length - MIN_ARM)
			cuts.append(Rect2i(0, 0, low_u, low_v))
			cuts.append(Rect2i(length - high_u, depth - high_v, high_u, high_v))
	var real: Array[Rect2i] = []
	for cut: Rect2i in cuts:
		var u: int = length - cut.end.x if flip_u else cut.position.x
		var v: int = depth - cut.end.y if flip_v else cut.position.y
		real.append(Rect2i(u, v, cut.size.x, cut.size.y) if along_x else Rect2i(v, u, cut.size.y, cut.size.x))
	return real


## The tiles along the side `side` of a building (counted from its low end)
## an outer door can be in: tiles of the footprint, not the two ends.
static func door_offsets(definition: MapBuildingDefinition, side: int) -> PackedInt32Array:
	var offsets: PackedInt32Array = []
	var along_x: bool = side == MapBuildingPlan.SIDE_LOW_Z or side == MapBuildingPlan.SIDE_HIGH_Z
	var count: int = definition.size_tiles.x if along_x else definition.size_tiles.y
	for at: int in range(1, count - 1):
		if definition.has_tile(_side_tile(definition, side, at)):
			offsets.append(at)
	return offsets


## The rooms of a house (Layout.HOUSE) whose first outer door is decided.
@warning_ignore("integer_division")
static func make_house(rng: RandomNumberGenerator, archetype: ProceduralBuildingArchetype, definition: MapBuildingDefinition) -> ProceduralHouseLayout:
	var layout: ProceduralHouseLayout = ProceduralHouseLayout.new()
	var span: int = maxi(archetype.unit_span_tiles, ProceduralBuildingArchetype.MIN_ROOM_SPAN_TILES)
	var rooms: Array[Rect2i] = [Rect2i(Vector2i.ZERO, definition.size_tiles)]
	var wanted: int = rng.randi_range(archetype.max_partitions / 2, archetype.max_partitions)
	for _cut: int in range(wanted):
		# The largest room that is long enough to give two rooms.
		var chosen: int = -1
		for index: int in range(rooms.size()):
			var candidate: Rect2i = rooms[index]
			if maxi(candidate.size.x, candidate.size.y) >= 2 * span and (chosen < 0 or candidate.get_area() > rooms[chosen].get_area()):
				chosen = index
		if chosen < 0:
			break
		var room: Rect2i = rooms[chosen]
		var across_x: bool = room.size.x >= room.size.y
		var long_side: int = room.size.x if across_x else room.size.y
		var at: int = rng.randi_range(span, long_side - span)
		var first: Rect2i = Rect2i(room.position, Vector2i(at, room.size.y) if across_x else Vector2i(room.size.x, at))
		var second: Rect2i = Rect2i(room.position + (Vector2i(at, 0) if across_x else Vector2i(0, at)), room.size - (Vector2i(at, 0) if across_x else Vector2i(0, at)))
		rooms[chosen] = first
		rooms.append(second)
		# The wall: between the tiles of both rooms that are in the footprint.
		var pairs: Array[Vector2i] = []
		for across: int in range(room.size.y if across_x else room.size.x):
			var tile: Vector2i = second.position + (Vector2i(0, across) if across_x else Vector2i(across, 0))
			if definition.has_tile(tile) and definition.has_tile(tile - (Vector2i(1, 0) if across_x else Vector2i(0, 1))):
				pairs.append(tile)
		if pairs.is_empty():
			continue
		var door: Vector2i = pairs[rng.randi_range(0, pairs.size() - 1)]
		for tile: Vector2i in pairs:
			layout._piece(layout.interior, definition, definition.door_definition_id if tile == door else definition.wall_definition_id, tile, MapBuildingPlan.SIDE_LOW_X if across_x else MapBuildingPlan.SIDE_LOW_Z)
	if archetype.back_door_percent > 0 and rng.randi_range(1, 100) <= archetype.back_door_percent:
		# Any other side; the side opposite the first door when it has room.
		var side: int = (definition.door_side + 1 + rng.randi_range(0, 2)) % StructureGrid.ROTATION_COUNT
		var offsets: PackedInt32Array = door_offsets(definition, side)
		if not offsets.is_empty():
			layout._piece(layout.extra_doors, definition, definition.door_definition_id, _side_tile(definition, side, offsets[rng.randi_range(0, offsets.size() - 1)]), side)
	# A whole rectangle is cut into rooms that all have a door; a cut-out can
	# take the place of one.
	if not definition.cut_rects.is_empty():
		layout._open_closed_rooms(definition)
	return layout


## The households of a building of several (Layout.UNITS). Its first outer
## door is in a long side: the front. `along_x`: the long side lies on x.
@warning_ignore("integer_division")
static func make_units(rng: RandomNumberGenerator, archetype: ProceduralBuildingArchetype, definition: MapBuildingDefinition, along_x: bool) -> ProceduralHouseLayout:
	var layout: ProceduralHouseLayout = ProceduralHouseLayout.new()
	var length: int = definition.size_tiles.x if along_x else definition.size_tiles.y
	var depth: int = definition.size_tiles.y if along_x else definition.size_tiles.x
	var units: int = clampi(length / maxi(archetype.unit_span_tiles, ProceduralBuildingArchetype.MIN_ROOM_SPAN_TILES), 1, MAX_UNITS)
	var front_low: bool = definition.door_side == MapBuildingPlan.SIDE_LOW_Z or definition.door_side == MapBuildingPlan.SIDE_LOW_X
	# The back room: the half of a household away from the front.
	var back: int = depth / 2 if depth >= UNIT_BACK_ROOM_FROM else 0
	var wall_row: int = depth - back if front_low else back
	for unit: int in range(units):
		var from: int = length * unit / units
		var to: int = length * (unit + 1) / units
		if unit > 0:
			for across: int in range(depth):
				layout._piece(layout.interior, definition, definition.wall_definition_id, Vector2i(from, across) if along_x else Vector2i(across, from), MapBuildingPlan.SIDE_LOW_X if along_x else MapBuildingPlan.SIDE_LOW_Z)
		# Every household draws its door, also the one that has the first door.
		var door_at: int = rng.randi_range(from, to - 1)
		if definition.door_offset < from or definition.door_offset >= to:
			layout._piece(layout.extra_doors, definition, definition.door_definition_id, _side_tile(definition, definition.door_side, door_at), definition.door_side)
		if back > 0:
			var room_door: int = rng.randi_range(from, to - 1)
			for along: int in range(from, to):
				layout._piece(layout.interior, definition, definition.door_definition_id if along == room_door else definition.wall_definition_id, Vector2i(along, wall_row) if along_x else Vector2i(wall_row, along), MapBuildingPlan.SIDE_LOW_Z if along_x else MapBuildingPlan.SIDE_LOW_X)
	return layout


## The tiles of a building's footprint that can be walked to from its outer
## doors (the first one and `extra_doors`), through its interior doors:
## {tile counted from the building's first tile: true}. Used here to open
## closed rooms, and by tests.
static func reached_tiles(definition: MapBuildingDefinition, interior_pieces: Array[Dictionary], outer_doors: Array[Dictionary]) -> Dictionary[Vector2i, bool]:
	# Interior walls: the low-x or low-z edge of a tile.
	var walls: Dictionary[Vector3i, bool] = {}
	for piece: Dictionary in interior_pieces:
		if str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) == definition.wall_definition_id:
			var tile: Vector2i = (piece[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile
			walls[Vector3i(tile.x, tile.y, int(piece[MapBuildingPlan.KEY_ROTATION]))] = true
	var reached: Dictionary[Vector2i, bool] = {}
	var open: Array[Vector2i] = [(MapBuildingPlan.door_piece(definition)[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile]
	for door: Dictionary in outer_doors:
		open.append((door[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile)
	for door_tile: Vector2i in open:
		if definition.has_tile(door_tile):
			reached[door_tile] = true
	while not open.is_empty():
		var tile: Vector2i = open.pop_back()
		if not reached.has(tile):
			continue
		for side: int in range(StructureGrid.ROTATION_COUNT):
			var next: Vector2i = tile + StructureGrid.SIDE_DIRECTIONS[side]
			if reached.has(next) or not definition.has_tile(next):
				continue
			# The edge between the two belongs to the one with the larger x or z.
			var edge_tile: Vector2i = Vector2i(maxi(tile.x, next.x), maxi(tile.y, next.y))
			if walls.has(Vector3i(edge_tile.x, edge_tile.y, MapBuildingPlan.SIDE_LOW_X if tile.y == next.y else MapBuildingPlan.SIDE_LOW_Z)):
				continue
			reached[next] = true
			open.append(next)
	return reached


# ------------------------------------------------------------ internals

## Gives a door to interior walls until every tile of the footprint can be
## walked to from an outer door (a cut can leave a room whose only door
## fell into a cut-out, or no wall tile for a door at all).
func _open_closed_rooms(definition: MapBuildingDefinition) -> void:
	var tiles: int = definition.tile_count()
	for _round: int in range(interior.size() + 1):
		var reached: Dictionary[Vector2i, bool] = reached_tiles(definition, interior, extra_doors)
		if reached.size() >= tiles:
			return
		var opened: bool = false
		for piece: Dictionary in interior:
			if str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) != definition.wall_definition_id:
				continue
			var tile: Vector2i = (piece[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile
			var other: Vector2i = tile - (Vector2i(1, 0) if int(piece[MapBuildingPlan.KEY_ROTATION]) == MapBuildingPlan.SIDE_LOW_X else Vector2i(0, 1))
			if reached.has(tile) != reached.has(other):
				piece[MapBuildingPlan.KEY_DEFINITION_ID] = definition.door_definition_id
				opened = true
				break
		if not opened:
			return


## The tile (counted from the building's first tile) at `at` along a side.
static func _side_tile(definition: MapBuildingDefinition, side: int, at: int) -> Vector2i:
	match side:
		MapBuildingPlan.SIDE_LOW_Z:
			return Vector2i(at, 0)
		MapBuildingPlan.SIDE_HIGH_Z:
			return Vector2i(at, definition.size_tiles.y - 1)
		MapBuildingPlan.SIDE_LOW_X:
			return Vector2i(0, at)
	return Vector2i(definition.size_tiles.x - 1, at)


func _piece(pieces: Array[Dictionary], definition: MapBuildingDefinition, definition_id: String, offset: Vector2i, rotation: int) -> void:
	pieces.append({MapBuildingPlan.KEY_DEFINITION_ID: definition_id, MapBuildingPlan.KEY_TILE: definition.origin_tile + offset, MapBuildingPlan.KEY_ROTATION: rotation})
