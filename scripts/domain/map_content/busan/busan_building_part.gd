class_name BusanBuildingPart
extends ProceduralBuilding
## The part of a building of the real Busan map that one world cell places
## (busan-phase0, notes/busan-phase0.md §3.3 E3). A real building can cross
## cell borders; a structure and a container belong to exactly one cell
## (StructureGrid.slot_home, the container's tile), and a cell can only
## place what belongs to it. So every cell the building has slots in gets a
## part: the pieces whose slot lies in the cell and the containers that
## stand in it. All parts together are the whole building, every piece and
## every container exactly once, whichever cell is loaded first.
##
## `definition`, `interior_pieces` and `extra_doors` are those of the whole
## building (the same objects), so building_id() is the building's id and a
## container keeps the source key of the whole building
## (placed_container_indices gives its index there).

## The cell this part is placed in is `cell`.
var _whole: ProceduralBuilding = null
var _tiles_per_cell: int = 1
## The pieces of this part, each list worked out once when it is first
## asked for: with their floors and without (read-only lists).
var _pieces: Array[Dictionary] = []
var _pieces_known: bool = false
var _edge_pieces: Array[Dictionary] = []
var _edge_pieces_known: bool = false


func _init(whole: ProceduralBuilding, part_cell: Vector2i, tiles_per_cell: int) -> void:
	_whole = whole
	_tiles_per_cell = tiles_per_cell
	cell = part_cell
	archetype_id = whole.archetype_id
	definition = whole.definition
	interior_pieces = whole.interior_pieces
	extra_doors = whole.extra_doors
	sealed_door_definition_id = whole.sealed_door_definition_id
	blocking_pieces = whole.blocking_pieces


## The whole building this is a part of.
func whole() -> ProceduralBuilding:
	return _whole


## The pieces of the whole building whose slot belongs to this cell, in the
## order of the whole building.
func pieces(place_floors: bool = true) -> Array[Dictionary]:
	if place_floors:
		if not _pieces_known:
			_pieces = pieces_in_cell(_whole, cell, _tiles_per_cell, true)
			_pieces.make_read_only()
			_pieces_known = true
		return _pieces
	# (Without floors the floors of the whole building are never made.)
	if not _edge_pieces_known:
		_edge_pieces = pieces_in_cell(_whole, cell, _tiles_per_cell, false)
		_edge_pieces.make_read_only()
		_edge_pieces_known = true
	return _edge_pieces


## True when this part has a piece at all (with floors). The same as
## `not pieces(true).is_empty()`, without making the floors of a building
## that has tiles in this cell.
func has_pieces() -> bool:
	if definition.cut_rects.is_empty():
		var first: Vector2i = cell * _tiles_per_cell
		if Rect2i(first, Vector2i(_tiles_per_cell, _tiles_per_cell)).intersects(MapBuildingPlan.footprint(definition)):
			return true
		return not pieces(false).is_empty()
	return not pieces(true).is_empty()


## Number of pieces of this part that are no floors.
func edge_piece_count() -> int:
	return pieces(false).size()


func placed_container_indices() -> PackedInt32Array:
	var indices: PackedInt32Array = []
	for index: int in range(definition.containers.size()):
		if cell_of_tile(definition.origin_tile + definition.containers[index].tile_offset, _tiles_per_cell) == cell:
			indices.append(index)
	return indices


## The pieces of `building` whose slot belongs to `part_cell`.
static func pieces_in_cell(building: ProceduralBuilding, part_cell: Vector2i, tiles_per_cell: int, place_floors: bool = true) -> Array[Dictionary]:
	var mine: Array[Dictionary] = []
	for piece: Dictionary in building.pieces(place_floors):
		if cell_of_piece(building.definition, piece, tiles_per_cell) == part_cell:
			mine.append(piece)
	return mine


## The cell the slot of a piece belongs to: the cell of the tile its slot
## is named after (StructureGrid.slot_home; an edge on a cell border belongs
## to the cell on its high side), which is where BuildingService puts it.
static func cell_of_piece(definition: MapBuildingDefinition, piece: Dictionary, tiles_per_cell: int) -> Vector2i:
	var placement: int = StructureDefinition.Placement.TILE if str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) == definition.floor_definition_id else StructureDefinition.Placement.EDGE
	var slot: Vector3i = StructureGrid.slot_of(placement, piece[MapBuildingPlan.KEY_TILE] as Vector2i, int(piece[MapBuildingPlan.KEY_ROTATION]))
	return cell_of_tile(Vector2i(slot.x, slot.y), tiles_per_cell)


static func cell_of_tile(tile: Vector2i, tiles_per_cell: int) -> Vector2i:
	return Vector2i(floori(float(tile.x) / float(tiles_per_cell)), floori(float(tile.y) / float(tiles_per_cell)))
