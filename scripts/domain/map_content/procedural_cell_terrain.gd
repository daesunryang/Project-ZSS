class_name ProceduralCellTerrain
extends RefCounted
## The land of one world cell of the generated map (F-34, docs/09 §15.3.2):
## its river and bridge tiles, its trees, what kind of ground it is and
## which of its borders are streets. Made by
## ProceduralMapGenerator.terrain_of(); pure data, the same for the same
## world seed on the server and on every client. Nothing of it is saved or
## sent: both sides work it out.
##
## What blocks: a mover cannot cross the edge between a water tile and a
## tile that is not water (land or bridge), nor any edge of a tree tile.
## Bridges and everything else are open ground. blocked_edge_keys() gives
## those edges as StructureGrid slot keys.

enum Ground { GRASS = 0, FOREST = 1, FIELD = 2, TOWN = 3 }

const LAND: int = ProceduralRivers.LAND
const WATER: int = ProceduralRivers.WATER
const BRIDGE: int = ProceduralRivers.BRIDGE
const TREE: int = 3
## Bits of `road_sides`, by edge rotation (StructureGrid.SIDE_DIRECTIONS).
const ROAD_LOW_Z: int = 1
const ROAD_HIGH_X: int = 2
const ROAD_HIGH_Z: int = 4
const ROAD_LOW_X: int = 8

var cell: Vector2i = Vector2i.ZERO
var tiles_per_cell: int = 0
var ground: int = Ground.GRASS
## The borders of the cell that are a street (ROAD_* bits).
var road_sides: int = 0
## Width of the street strip along such a border, tiles.
var road_tiles: int = 0
## Empty when the cell has no river; otherwise one byte per tile
## (x + z * tiles_per_cell): LAND, WATER or BRIDGE.
var river: PackedByteArray = []
## The tiles trees stand on (x + z * tiles_per_cell), in the order they
## were drawn.
var trees: PackedInt32Array = []
## The edges this cell blocks towards its neighbours' tiles and the other
## way round were worked out with these: the river masks of the four
## neighbours ([] = none), by edge rotation. Filled by the generator.
var neighbour_rivers: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray(), PackedByteArray(), PackedByteArray()]


## True when nothing in the cell blocks and nothing is drawn but ground.
func is_plain() -> bool:
	return river.is_empty() and trees.is_empty()


func has_river() -> bool:
	return not river.is_empty()


## LAND, WATER, BRIDGE or TREE for a tile of this cell (x, z from the cell's
## first tile).
func kind_at(local: Vector2i) -> int:
	var index: int = local.x + local.y * tiles_per_cell
	if not river.is_empty() and river[index] != LAND:
		return river[index]
	return TREE if trees.has(index) else LAND


func water_tile_count() -> int:
	return river.count(WATER) if not river.is_empty() else 0


func bridge_tile_count() -> int:
	return river.count(BRIDGE) if not river.is_empty() else 0


## The world tile of a tile index of this cell.
func tile_of_index(index: int) -> Vector2i:
	@warning_ignore("integer_division")
	return cell * tiles_per_cell + Vector2i(index % tiles_per_cell, index / tiles_per_cell)


## StructureGrid tile keys (layer TILE) of the tiles nothing can be built on
## and nobody can stand on: water and trees.
func blocked_tile_keys() -> PackedInt64Array:
	var keys: PackedInt64Array = []
	var size: int = tiles_per_cell
	if not river.is_empty():
		var water: int = river.find(WATER)
		while water >= 0:
			var tile: Vector2i = tile_of_index(water)
			keys.append(StructureGrid.slot_key(Vector3i(tile.x, tile.y, StructureGrid.Layer.TILE)))
			water = river.find(WATER, water + 1)
	for index: int in trees:
		@warning_ignore("integer_division")
		var tile: Vector2i = cell * size + Vector2i(index % size, index / size)
		keys.append(StructureGrid.slot_key(Vector3i(tile.x, tile.y, StructureGrid.Layer.TILE)))
	return keys


## Of blocked_edge_keys(): the edges a structure may stand on all the same
## (BuildingService.set_static_blockers). None here: nothing is built in
## water or in a tree. BusanCellTerrain gives the steps in the ground.
func buildable_edge_keys() -> PackedInt64Array:
	return PackedInt64Array()


## StructureGrid edge slot keys of every edge of this cell's tiles that
## cannot be crossed (see the header). Edges on the cell border are worked
## out with the neighbours' rivers, so both cells of a border give the same
## edge.
func blocked_edge_keys() -> PackedInt64Array:
	var keys: PackedInt64Array = []
	var size: int = tiles_per_cell
	var first: Vector2i = cell * size
	for index: int in trees:
		@warning_ignore("integer_division")
		var tile: Vector2i = first + Vector2i(index % size, index / size)
		keys.append(StructureGrid.slot_key(Vector3i(tile.x, tile.y, StructureGrid.Layer.EDGE_LOW_X)))
		keys.append(StructureGrid.slot_key(Vector3i(tile.x + 1, tile.y, StructureGrid.Layer.EDGE_LOW_X)))
		keys.append(StructureGrid.slot_key(Vector3i(tile.x, tile.y, StructureGrid.Layer.EDGE_LOW_Z)))
		keys.append(StructureGrid.slot_key(Vector3i(tile.x, tile.y + 1, StructureGrid.Layer.EDGE_LOW_Z)))
	var has_own: bool = not river.is_empty()
	if has_own:
		# Inside the cell: every side of a water tile whose neighbour is no
		# water (only the water tiles are walked).
		var index: int = river.find(WATER)
		while index >= 0:
			var x: int = index % size
			@warning_ignore("integer_division")
			var z: int = index / size
			if x > 0 and river[index - 1] != WATER:
				keys.append(StructureGrid.slot_key(Vector3i(first.x + x, first.y + z, StructureGrid.Layer.EDGE_LOW_X)))
			if x < size - 1 and river[index + 1] != WATER:
				keys.append(StructureGrid.slot_key(Vector3i(first.x + x + 1, first.y + z, StructureGrid.Layer.EDGE_LOW_X)))
			if z > 0 and river[index - size] != WATER:
				keys.append(StructureGrid.slot_key(Vector3i(first.x + x, first.y + z, StructureGrid.Layer.EDGE_LOW_Z)))
			if z < size - 1 and river[index + size] != WATER:
				keys.append(StructureGrid.slot_key(Vector3i(first.x + x, first.y + z + 1, StructureGrid.Layer.EDGE_LOW_Z)))
			index = river.find(WATER, index + 1)
	# The four borders, against the neighbours.
	for side: int in range(StructureGrid.ROTATION_COUNT):
		var other: PackedByteArray = neighbour_rivers[side]
		if not has_own and other.is_empty():
			continue
		for along: int in range(size):
			var mine: int = 0
			var theirs: int = 0
			var slot: Vector3i = Vector3i.ZERO
			match side:
				MapBuildingPlan.SIDE_LOW_Z:
					mine = along
					theirs = along + (size - 1) * size
					slot = Vector3i(first.x + along, first.y, StructureGrid.Layer.EDGE_LOW_Z)
				MapBuildingPlan.SIDE_HIGH_Z:
					mine = along + (size - 1) * size
					theirs = along
					slot = Vector3i(first.x + along, first.y + size, StructureGrid.Layer.EDGE_LOW_Z)
				MapBuildingPlan.SIDE_LOW_X:
					mine = along * size
					theirs = size - 1 + along * size
					slot = Vector3i(first.x, first.y + along, StructureGrid.Layer.EDGE_LOW_X)
				_:
					mine = size - 1 + along * size
					theirs = along * size
					slot = Vector3i(first.x + size, first.y + along, StructureGrid.Layer.EDGE_LOW_X)
			var my_water: bool = has_own and river[mine] == WATER
			var their_water: bool = not other.is_empty() and other[theirs] == WATER
			if my_water != their_water:
				keys.append(StructureGrid.slot_key(slot))
	return keys
