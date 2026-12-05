class_name VisionGrid
extends RefCounted
## What stops sight on the local player's screen, tile by tile (docs/11 §2.22).
## Pure: fed by VisionField from the structure mirror and the building plans.
## Every tile has VisionLos flags: its low-x edge stops sight, its low-z edge
## stops sight, it lies inside a building.

const CHUNK_TILES: int = 32
const STATE_COMPLETED: String = "completed"
const STATE_DAMAGED: String = "damaged"

var _chunks: Dictionary[Vector2i, PackedByteArray] = {}
var _revision: int = 0


## Whether a structure on an edge stops sight: a standing wall or a closed
## door does; an open door, a wall with a window in it (`glazed`) and anything
## still being built do not.
static func structure_stops_sight(blocks_movement: bool, is_door: bool, state: String, door_open: bool, glazed: bool) -> bool:
	if not blocks_movement or glazed:
		return false
	if state != STATE_COMPLETED and state != STATE_DAMAGED:
		return false
	return not (is_door and door_open)


## Counts up whenever an edge or the inside of a building really changes.
func revision() -> int:
	return _revision


func flags_at(tile: Vector2i) -> int:
	var chunk: PackedByteArray = _chunks.get(chunk_of(tile), PackedByteArray())
	return 0 if chunk.is_empty() else chunk[_index_in_chunk(tile)]


## Sets or clears flag bits (VisionLos.BLOCK_LOW_X, BLOCK_LOW_Z, INTERIOR) of a tile.
func set_flag(tile: Vector2i, flag: int, on: bool) -> void:
	var key: Vector2i = chunk_of(tile)
	var chunk: PackedByteArray = _chunks.get(key, PackedByteArray())
	if chunk.is_empty():
		if not on:
			return
		chunk.resize(CHUNK_TILES * CHUNK_TILES)
	var index: int = _index_in_chunk(tile)
	var before: int = chunk[index]
	var after: int = (before | flag) if on else (before & ~flag)
	if after == before:
		return
	chunk[index] = after
	_chunks[key] = chunk
	# Remembering a tile (VisionLos.SEEN) changes nothing about what stops sight.
	if (before ^ after) & (VisionLos.EDGE_MASK | VisionLos.INTERIOR) != 0:
		_revision += 1


## An edge slot of the building grid (StructureGrid: x, z, layer) stops sight or not.
func set_edge(slot: Vector3i, blocks: bool) -> void:
	if slot.z == StructureGrid.Layer.EDGE_LOW_X:
		set_flag(Vector2i(slot.x, slot.y), VisionLos.BLOCK_LOW_X, blocks)
	elif slot.z == StructureGrid.Layer.EDGE_LOW_Z:
		set_flag(Vector2i(slot.x, slot.y), VisionLos.BLOCK_LOW_Z, blocks)


func is_interior(tile: Vector2i) -> bool:
	return flags_at(tile) & VisionLos.INTERIOR != 0


## The flags of the square of tiles `radius` around `centre`, rows along z: what VisionLos.compute reads.
func window(centre: Vector2i, radius: int) -> PackedByteArray:
	var side: int = radius * 2 + 1
	var out: PackedByteArray = PackedByteArray()
	var low: Vector2i = centre - Vector2i(radius, radius)
	var first_chunk_x: int = chunk_of(low).x
	var last_chunk_x: int = chunk_of(low + Vector2i(side - 1, 0)).x
	var empty: PackedByteArray = PackedByteArray()
	empty.resize(CHUNK_TILES)
	# Row by row, a slice of every chunk the row crosses.
	for z: int in range(low.y, low.y + side):
		var chunk_z: int = floori(float(z) / float(CHUNK_TILES))
		var row: int = (z - chunk_z * CHUNK_TILES) * CHUNK_TILES
		for chunk_x: int in range(first_chunk_x, last_chunk_x + 1):
			var from_x: int = maxi(chunk_x * CHUNK_TILES, low.x) - chunk_x * CHUNK_TILES
			var to_x: int = mini((chunk_x + 1) * CHUNK_TILES, low.x + side) - chunk_x * CHUNK_TILES
			var chunk: PackedByteArray = _chunks.get(Vector2i(chunk_x, chunk_z), empty)
			if chunk.size() == CHUNK_TILES:
				out.append_array(chunk.slice(from_x, to_x))
			else:
				out.append_array(chunk.slice(row + from_x, row + to_x))
	return out


func clear() -> void:
	_chunks.clear()
	_revision += 1


static func chunk_of(tile: Vector2i) -> Vector2i:
	return Vector2i(floori(float(tile.x) / float(CHUNK_TILES)), floori(float(tile.y) / float(CHUNK_TILES)))


static func _index_in_chunk(tile: Vector2i) -> int:
	return posmod(tile.y, CHUNK_TILES) * CHUNK_TILES + posmod(tile.x, CHUNK_TILES)
