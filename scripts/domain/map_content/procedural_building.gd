class_name ProceduralBuilding
extends RefCounted
## One building of the generated map (F-33, docs/09 §15.3.1): the outer
## shell and the containers as a MapBuildingDefinition (so MapBuildingPlan
## and everything that reads map buildings works on it), plus the interior
## walls and doors that cut it into rooms. Made by ProceduralMapGenerator;
## pure data.

## Keys of summary().
const KEY_BUILDING_ID: String = "building_id"
const KEY_ARCHETYPE_ID: String = "archetype_id"
const KEY_BUILDING_TYPE: String = "building_type"
const KEY_ORIGIN: String = "origin"
const KEY_SIZE: String = "size"
const KEY_DOOR_SIDE: String = "door_side"
const KEY_DOOR_OFFSET: String = "door_offset"
const KEY_LOOT_TABLE_ID: String = "loot_table_id"
const KEY_CONTAINERS: String = "containers"
const KEY_INTERIOR: String = "interior"
const KEY_EXTRA_DOORS: String = "extra_doors"
const KEY_CUT_RECTS: String = "cut_rects"
const KEY_SEALED: String = "sealed"
const KEY_BLOCKING: String = "blocking"

## The cell the whole building lies in.
var cell: Vector2i = Vector2i.ZERO
var archetype_id: String = ""
## Outer shell (floors, outer walls, one outer door) and containers.
var definition: MapBuildingDefinition = null
## Interior edge pieces ({definition_id, tile, rotation}, MapBuildingPlan
## keys): walls and one door per interior wall.
var interior_pieces: Array[Dictionary] = []
## Outer edges that hold a door instead of a wall, besides the first outer
## door (F-34: back doors, loading doors, garage doors); the same keys.
var extra_doors: Array[Dictionary] = []
## Not empty: a building nobody can enter. Every outer door (the first and
## the extra ones) is placed as this structure definition, which blocks and
## cannot be opened, instead of a door (the real Busan map, docs/15 §35
## BSN-11: a tall building closed at the entrance).
var sealed_door_definition_id: String = ""
## Edge pieces placed after the interior, besides its walls and doors (the
## same keys): what closes a tile off from the rooms (the real Busan map: a
## pile of furniture on blocked stairs).
var blocking_pieces: Array[Dictionary] = []
## keep_pieces(): the lists pieces() gave, by `place_floors` (read-only).
var _kept_pieces: Dictionary[bool, Array] = {}
var _keeps_pieces: bool = false


func building_id() -> String:
	return definition.building_id if definition != null else ""


## The tiles the building covers.
func footprint() -> Rect2i:
	return MapBuildingPlan.footprint(definition)


## Every structure piece in placing order: the floors (when wanted), the
## outer edges, then the interior edges.
func pieces(place_floors: bool = true) -> Array[Dictionary]:
	if _keeps_pieces and _kept_pieces.has(place_floors):
		var kept: Array[Dictionary] = _kept_pieces[place_floors]
		return kept
	var all: Array[Dictionary] = []
	for piece: Dictionary in MapBuildingPlan.structure_pieces(definition, place_floors):
		if place_floors or str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) != definition.floor_definition_id:
			all.append(_sealed(_extra_door_at(piece) if not extra_doors.is_empty() else piece))
	all.append_array(interior_pieces)
	all.append_array(blocking_pieces)
	if _keeps_pieces:
		all.make_read_only()
		_kept_pieces[place_floors] = all
	return all


## Says that the building is not changed any more: from now on pieces()
## works its lists out once and gives the same read-only lists again (the
## real Busan map asks several times for the pieces of a building: every
## cell it reaches into, the plan, the land and the placing).
func keep_pieces() -> void:
	_keeps_pieces = true
	_kept_pieces.clear()


## True when no outer door of the building can be walked through.
func is_sealed() -> bool:
	return not sealed_door_definition_id.is_empty()


## The outer doors as they are placed: the first one and the extra ones, as
## blocked doors when the building is sealed.
func outer_door_pieces() -> Array[Dictionary]:
	var doors: Array[Dictionary] = [_sealed(MapBuildingPlan.door_piece(definition))]
	for door: Dictionary in extra_doors:
		doors.append(_sealed(door))
	return doors


## The piece that is placed for an outer piece: a blocked door where a
## sealed building has a door, otherwise the piece itself.
func _sealed(piece: Dictionary) -> Dictionary:
	if sealed_door_definition_id.is_empty() or str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) != definition.door_definition_id:
		return piece
	return {MapBuildingPlan.KEY_DEFINITION_ID: sealed_door_definition_id, MapBuildingPlan.KEY_TILE: piece[MapBuildingPlan.KEY_TILE], MapBuildingPlan.KEY_ROTATION: piece[MapBuildingPlan.KEY_ROTATION]}


## The containers of `definition.containers` (their indices) that are
## placed together with pieces(): all of them. A part of a building that
## crosses a cell border (BusanBuildingPart) places only those that stand
## in its cell; the index stays the one of the whole building, so the
## source key of a container never depends on which cell placed it.
func placed_container_indices() -> PackedInt32Array:
	var indices: PackedInt32Array = []
	for index: int in range(definition.containers.size()):
		indices.append(index)
	return indices


## The extra door that stands where this outer wall piece would, or the
## piece itself.
func _extra_door_at(piece: Dictionary) -> Dictionary:
	if str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) != definition.wall_definition_id:
		return piece
	for door: Dictionary in extra_doors:
		if door[MapBuildingPlan.KEY_TILE] == piece[MapBuildingPlan.KEY_TILE] and int(door[MapBuildingPlan.KEY_ROTATION]) == int(piece[MapBuildingPlan.KEY_ROTATION]):
			return door
	return piece


## The tiles of the footprint that can be walked to from the outer doors:
## {tile counted from the first tile: true} (tests). None of a sealed
## building; `blocking_pieces` stop like walls.
func reached_tiles() -> Dictionary[Vector2i, bool]:
	if is_sealed():
		var none: Dictionary[Vector2i, bool] = {}
		return none
	if blocking_pieces.is_empty():
		return ProceduralHouseLayout.reached_tiles(definition, interior_pieces, extra_doors)
	var stopping: Array[Dictionary] = interior_pieces.duplicate()
	for piece: Dictionary in blocking_pieces:
		stopping.append({MapBuildingPlan.KEY_DEFINITION_ID: definition.wall_definition_id, MapBuildingPlan.KEY_TILE: piece[MapBuildingPlan.KEY_TILE], MapBuildingPlan.KEY_ROTATION: piece[MapBuildingPlan.KEY_ROTATION]})
	return ProceduralHouseLayout.reached_tiles(definition, stopping, extra_doors)


## Number of outer doors: the first one and the extra ones.
func outer_door_count() -> int:
	return 1 + extra_doors.size()


## Number of interior doors.
func interior_door_count() -> int:
	var doors: int = 0
	for piece: Dictionary in interior_pieces:
		if str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) == definition.door_definition_id:
			doors += 1
	return doors


## Everything that decides what is placed, JSON-safe: two buildings with
## the same summary are the same building.
func summary() -> Dictionary:
	var containers: Array = []
	for placement: MapContainerPlacement in definition.containers:
		var row: Array = [placement.definition_id, placement.tile_offset.x, placement.tile_offset.y]
		if not placement.loot_table_id.is_empty():
			row.append(placement.loot_table_id)
		containers.append(row)
	var interior: Array = []
	for piece: Dictionary in interior_pieces:
		var tile: Vector2i = piece[MapBuildingPlan.KEY_TILE]
		interior.append([str(piece[MapBuildingPlan.KEY_DEFINITION_ID]), tile.x, tile.y, int(piece[MapBuildingPlan.KEY_ROTATION])])
	var all: Dictionary = {
		KEY_BUILDING_ID: definition.building_id,
		KEY_ARCHETYPE_ID: archetype_id,
		KEY_BUILDING_TYPE: definition.building_type,
		KEY_ORIGIN: [definition.origin_tile.x, definition.origin_tile.y],
		KEY_SIZE: [definition.size_tiles.x, definition.size_tiles.y],
		KEY_DOOR_SIDE: definition.door_side,
		KEY_DOOR_OFFSET: definition.door_offset,
		KEY_LOOT_TABLE_ID: definition.loot_table_id,
		KEY_CONTAINERS: containers,
		KEY_INTERIOR: interior,
	}
	# A building without them keeps the summary generator version 1 gave.
	if not definition.cut_rects.is_empty():
		var cuts: Array = []
		for cut: Rect2i in definition.cut_rects:
			cuts.append([cut.position.x, cut.position.y, cut.size.x, cut.size.y])
		all[KEY_CUT_RECTS] = cuts
	if not extra_doors.is_empty():
		var doors: Array = []
		for piece: Dictionary in extra_doors:
			var tile: Vector2i = piece[MapBuildingPlan.KEY_TILE]
			doors.append([tile.x, tile.y, int(piece[MapBuildingPlan.KEY_ROTATION])])
		all[KEY_EXTRA_DOORS] = doors
	if is_sealed():
		all[KEY_SEALED] = sealed_door_definition_id
	if not blocking_pieces.is_empty():
		var blocking: Array = []
		for piece: Dictionary in blocking_pieces:
			var tile: Vector2i = piece[MapBuildingPlan.KEY_TILE]
			blocking.append([str(piece[MapBuildingPlan.KEY_DEFINITION_ID]), tile.x, tile.y, int(piece[MapBuildingPlan.KEY_ROTATION])])
		all[KEY_BLOCKING] = blocking
	return all
