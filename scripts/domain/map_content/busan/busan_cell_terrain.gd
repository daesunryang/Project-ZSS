class_name BusanCellTerrain
extends ProceduralCellTerrain
## The land of one world cell of the real Busan map (busan-phase0,
## notes/busan-phase0.md §3.3 E6, "H1"): what its tiles are (streets,
## alleys, steps, sand, water), how high its ground is, where buildings
## level it, and which edges nobody crosses. Made by
## BusanMapGenerator.terrain_of(); pure data, the same on the server and on
## every client that has the same region packs. Nothing of it is saved or
## sent.
##
## Heights are shown only: the server's rules stay flat (x, z). A height
## decides two things: what clients draw, and which edges are blocked.
##
## What blocks (blocked_edge_keys; a mover cannot cross these edges):
##   - water: the edge between a water tile and a tile that is no water;
##   - the edge of the baked area: between a tile of a walkable cell and a
##     tile of a cell that cannot be walked in (it opens when a region that
##     holds the other cell joins the world);
##   - a step ("retaining wall"): two tiles whose heights differ by at
##     least BusanMapSettings.wall_step_cm, one of them levelled for a
##     building (`pad`). Never the edge of an outer door, never between two
##     tiles of a way. These are buildable_edge_keys(): the wall of the
##     building stands on such an edge;
##   - a cliff: two tiles of plain ground whose heights differ by at least
##     cliff_step_cm;
##   - a tree: every edge of its tile.
## Streets, alleys, footpaths and steps are always open among themselves,
## so the street network stays in one piece whatever the slope.
##
## A cell that cannot be walked in (`walkable` false) blocks nothing by
## itself: `backdrop` cells have tiles and heights to be drawn, cells of no
## region have nothing at all.

const SURFACE_GROUND: int = BusanMapPack.SURFACE_GROUND
const SURFACE_ROAD_MAJOR: int = BusanMapPack.SURFACE_ROAD_MAJOR
const SURFACE_ROAD_MINOR: int = BusanMapPack.SURFACE_ROAD_MINOR
const SURFACE_ALLEY: int = BusanMapPack.SURFACE_ALLEY
const SURFACE_FOOTPATH: int = BusanMapPack.SURFACE_FOOTPATH
const SURFACE_STEPS: int = BusanMapPack.SURFACE_STEPS
const SURFACE_SAND: int = BusanMapPack.SURFACE_SAND
const SURFACE_PAVED: int = BusanMapPack.SURFACE_PAVED
const FLAG_FOREST: int = BusanMapPack.FLAG_FOREST
const FLAG_GREEN: int = BusanMapPack.FLAG_GREEN
const CM_PER_M: float = 100.0
const CORNERS_PER_TILE: int = 4

## True for a cell of a region in use: people walk here.
var walkable: bool = false
## True for a cell of the margin around a region: drawn, never entered.
var backdrop: bool = false
## Index into BusanRegionSet.packs of the pack the tiles come from, -1 for
## a cell no pack has.
var region_index: int = -1
## Per tile (x + z * tiles_per_cell): the pack's surface class (SURFACE_*).
## Empty for a cell no pack has.
var surface: PackedByteArray = []
## Per tile: FLAG_FOREST and FLAG_GREEN bits.
var flags: PackedByteArray = []
## Per tile: 1 = the tile lies in the footprint of a building (its ground
## is level).
var pad: PackedByteArray = []
## The height of every tile corner, centimetres: (tiles_per_cell + 1)^2
## values, index x + z * (tiles_per_cell + 1). Empty for a cell no pack has.
var corner_height_cm: PackedInt32Array = []
## Edge slot keys nobody crosses besides the trees' edges: water, the edge
## of the baked area, cliffs (worked out by the generator with the
## neighbouring cells, so both cells of a border give the same edge).
var edge_keys: PackedInt64Array = []
## Edge slot keys of the steps around levelled ground (see the header).
var wall_edge_keys: PackedInt64Array = []


## True when nothing is known about the cell at all (no pack has it).
func is_plain() -> bool:
	return surface.is_empty() and river.is_empty() and trees.is_empty()


## The surface class of a tile of this cell (SURFACE_GROUND for a cell no
## pack has).
func surface_at(local: Vector2i) -> int:
	return surface[local.x + local.y * tiles_per_cell] if not surface.is_empty() else SURFACE_GROUND


## True when the tile is a street, an alley, a footpath or steps.
func is_way_at(local: Vector2i) -> bool:
	return BusanMapPack.is_way(surface_at(local))


func is_pad_at(local: Vector2i) -> bool:
	return not pad.is_empty() and pad[local.x + local.y * tiles_per_cell] != 0


## The height of a tile corner of this cell (0 .. tiles_per_cell on both
## axes), centimetres.
func corner_cm(corner: Vector2i) -> int:
	return corner_height_cm[corner.x + corner.y * (tiles_per_cell + 1)] if not corner_height_cm.is_empty() else 0


## The height of a tile: the mean of its four corners, centimetres.
@warning_ignore("integer_division")
func tile_height_cm(local: Vector2i) -> int:
	if corner_height_cm.is_empty():
		return 0
	var row: int = tiles_per_cell + 1
	var at: int = local.x + local.y * row
	return (corner_height_cm[at] + corner_height_cm[at + 1] + corner_height_cm[at + row] + corner_height_cm[at + row + 1]) / CORNERS_PER_TILE


func tile_height_m(local: Vector2i) -> float:
	return float(tile_height_cm(local)) / CM_PER_M


## The height of the ground at a place of this cell, metres. `local_tiles`:
## the place counted from the cell's first tile corner, in tiles (0 ..
## tiles_per_cell on both axes; clamped). Evenly between the four corners
## of the tile, so it is continuous across tiles and cells.
func height_m_at(local_tiles: Vector2) -> float:
	if corner_height_cm.is_empty():
		return 0.0
	var limit: float = float(tiles_per_cell)
	var x: float = clampf(local_tiles.x, 0.0, limit)
	var z: float = clampf(local_tiles.y, 0.0, limit)
	var tile_x: int = mini(int(x), tiles_per_cell - 1)
	var tile_z: int = mini(int(z), tiles_per_cell - 1)
	var along_x: float = x - float(tile_x)
	var along_z: float = z - float(tile_z)
	var row: int = tiles_per_cell + 1
	var at: int = tile_x + tile_z * row
	var low: float = lerpf(float(corner_height_cm[at]), float(corner_height_cm[at + 1]), along_x)
	var high: float = lerpf(float(corner_height_cm[at + row]), float(corner_height_cm[at + row + 1]), along_x)
	return lerpf(low, high, along_z) / CM_PER_M


func blocked_tile_keys() -> PackedInt64Array:
	return super.blocked_tile_keys() if walkable else PackedInt64Array()


func buildable_edge_keys() -> PackedInt64Array:
	return wall_edge_keys if walkable else PackedInt64Array()


## Every edge of this cell's tiles that cannot be crossed (see the header).
func blocked_edge_keys() -> PackedInt64Array:
	var keys: PackedInt64Array = []
	if not walkable:
		return keys
	keys.append_array(edge_keys)
	keys.append_array(wall_edge_keys)
	var first: Vector2i = cell * tiles_per_cell
	for index: int in trees:
		@warning_ignore("integer_division")
		var tile: Vector2i = first + Vector2i(index % tiles_per_cell, index / tiles_per_cell)
		keys.append(StructureGrid.slot_key(Vector3i(tile.x, tile.y, StructureGrid.Layer.EDGE_LOW_X)))
		keys.append(StructureGrid.slot_key(Vector3i(tile.x + 1, tile.y, StructureGrid.Layer.EDGE_LOW_X)))
		keys.append(StructureGrid.slot_key(Vector3i(tile.x, tile.y, StructureGrid.Layer.EDGE_LOW_Z)))
		keys.append(StructureGrid.slot_key(Vector3i(tile.x, tile.y + 1, StructureGrid.Layer.EDGE_LOW_Z)))
	return keys
