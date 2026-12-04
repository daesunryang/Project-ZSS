class_name TerrainPresentation
extends RefCounted
## Pure geometry of the client's placeholder terrain (F-34, docs/09
## §15.3.2): which cells are drawn around a position, how the water, bridge
## and street tiles of a cell become a few rectangles, and where a tree
## stands. No nodes. TerrainVisuals turns the results into meshes.
##
## Tiles: tile (x, z) of a cell covers [x, x + 1) x [z, z + 1) tiles from the
## cell's low corner; a tile index is x + z * tiles_per_cell
## (ProceduralCellTerrain). Rectangles are in tiles of the cell.

## Corners and index steps of one flat rectangle.
const QUAD_VERTICES: int = 4
const PAVEMENT_MIN_ROAD_TILES: int = 3
const QUAD_INDICES: PackedInt32Array = [0, 1, 2, 0, 2, 3]
## Numbers of the hash that varies a tree by its cell and tile.
const HASH_CELL_X: int = 73856093
const HASH_CELL_Z: int = 19349663
const HASH_TILE: int = 83492791
const HASH_MASK: int = 0x7fffffff
## Steps of a tree's turn and of its size.
const YAW_STEPS: int = 64
const SCALE_STEPS: int = 32


## The cell a position is in, for cells of `cell_size_m`.
static func cell_of(position: Vector3, cell_size_m: float) -> Vector2i:
	if cell_size_m <= 0.0:
		return Vector2i.ZERO
	return Vector2i(floori(position.x / cell_size_m), floori(position.z / cell_size_m))


## Cells apart on the axis they are farther apart on.
static func cell_distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## The cells drawn around `center`: those at most `radius_cells` away that
## lie within [min_cell, max_cell], the nearest first (then by x, then z).
static func wanted_cells(center: Vector2i, radius_cells: int, min_cell: Vector2i, max_cell: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if radius_cells < 0:
		return cells
	for x: int in range(maxi(center.x - radius_cells, min_cell.x), mini(center.x + radius_cells, max_cell.x) + 1):
		for z: int in range(maxi(center.y - radius_cells, min_cell.y), mini(center.y + radius_cells, max_cell.y) + 1):
			cells.append(Vector2i(x, z))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var near_a: int = cell_distance(a, center)
		var near_b: int = cell_distance(b, center)
		return near_a < near_b if near_a != near_b else a < b
	)
	return cells


## True when a cell has anything to draw: a river, trees, a ground that is
## not plain grass, or a street along a border.
static func has_anything(terrain: ProceduralCellTerrain) -> bool:
	return terrain != null and terrain.tiles_per_cell > 0 and (not terrain.is_plain() or terrain.ground != ProceduralCellTerrain.Ground.GRASS or terrain.road_sides != 0)


## Rectangles that cover exactly the tiles of `mask` (one byte per tile of a
## cell of `size` tiles a side) that are `kind`: every run of such tiles in
## a row is one rectangle, and equal runs in the rows below it are the same
## rectangle. No two rectangles overlap. Empty for a mask of another size.
static func kind_rects(mask: PackedByteArray, size: int, kind: int) -> Array[Rect2i]:
	var rects: Array[Rect2i] = []
	if size <= 0 or mask.size() != size * size:
		return rects
	var first: int = mask.find(kind)
	if first < 0:
		return rects
	# The rectangles that reach the row above, by their run (from, to).
	var open: Dictionary[Vector2i, int] = {}
	@warning_ignore("integer_division")
	for z: int in range(first / size, size):
		var reached: Dictionary[Vector2i, int] = {}
		var row: int = z * size
		var x: int = 0
		while x < size:
			if mask[row + x] != kind:
				x += 1
				continue
			var from: int = x
			while x < size and mask[row + x] == kind:
				x += 1
			var run: Vector2i = Vector2i(from, x)
			if open.has(run):
				var index: int = open[run]
				rects[index] = Rect2i(rects[index].position, rects[index].size + Vector2i(0, 1))
				reached[run] = index
			else:
				reached[run] = rects.size()
				rects.append(Rect2i(from, z, x - from, 1))
		open = reached
	return rects


## Tiles covered by rectangles that do not overlap.
static func rects_area(rects: Array[Rect2i]) -> int:
	var area: int = 0
	for rect: Rect2i in rects:
		area += rect.get_area()
	return area


## The street strips of a cell: one rectangle per border that is a street
## (`road_sides`: ProceduralCellTerrain.ROAD_* bits), `road_tiles` wide and
## never more than half the cell. The strips along z end where the strips
## along x begin, so no two rectangles overlap.
static func road_rects(road_sides: int, road_tiles: int, size: int) -> Array[Rect2i]:
	var rects: Array[Rect2i] = []
	@warning_ignore("integer_division")
	var width: int = clampi(road_tiles, 0, size / 2)
	if size <= 0 or width <= 0:
		return rects
	var from: int = 0
	var to: int = size
	if road_sides & ProceduralCellTerrain.ROAD_LOW_Z != 0:
		rects.append(Rect2i(0, 0, size, width))
		from = width
	if road_sides & ProceduralCellTerrain.ROAD_HIGH_Z != 0:
		rects.append(Rect2i(0, size - width, size, width))
		to = size - width
	if to <= from:
		return rects
	if road_sides & ProceduralCellTerrain.ROAD_LOW_X != 0:
		rects.append(Rect2i(0, from, width, to - from))
	if road_sides & ProceduralCellTerrain.ROAD_HIGH_X != 0:
		rects.append(Rect2i(size - width, from, width, to - from))
	return rects


## Step 2 pilot: one tile of pavement along the inner edge of every street
## strip that is at least PAVEMENT_MIN_ROAD_TILES wide. Looks only.
static func pavement_rects(road_sides: int, road_tiles: int, size: int) -> Array[Rect2i]:
	var rects: Array[Rect2i] = []
	if road_tiles < PAVEMENT_MIN_ROAD_TILES:
		return rects
	for road: Rect2i in road_rects(road_sides, road_tiles, size):
		if road.size.x >= road.size.y:
			var row: int = road.end.y - 1 if road.position.y == 0 else road.position.y
			rects.append(Rect2i(road.position.x, row, road.size.x, 1))
		else:
			var column: int = road.end.x - 1 if road.position.x == 0 else road.position.x
			rects.append(Rect2i(column, road.position.y, 1, road.size.y))
	return rects


## Mesh arrays (Mesh.ARRAY_*) of flat rectangles facing up at `height_m`:
## four corners and two triangles each, in metres from the cell's low
## corner (`module_m` = edge of a tile). Empty array for no rectangle.
static func quad_arrays(rects: Array[Rect2i], module_m: float, height_m: float) -> Array:
	if rects.is_empty():
		return []
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var indices: PackedInt32Array = []
	for rect: Rect2i in rects:
		var base: int = vertices.size()
		var low: Vector2 = Vector2(rect.position) * module_m
		var high: Vector2 = Vector2(rect.end) * module_m
		vertices.append(Vector3(low.x, height_m, low.y))
		vertices.append(Vector3(high.x, height_m, low.y))
		vertices.append(Vector3(high.x, height_m, high.y))
		vertices.append(Vector3(low.x, height_m, high.y))
		for corner: int in range(QUAD_VERTICES):
			normals.append(Vector3.UP)
		for step: int in QUAD_INDICES:
			indices.append(base + step)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## The low corner of a cell in the world (y = 0).
static func cell_origin(cell: Vector2i, cell_size_m: float) -> Vector3:
	return Vector3(float(cell.x) * cell_size_m, 0.0, float(cell.y) * cell_size_m)


## The middle of a tile, metres from its cell's low corner (y = 0).
static func tile_center(index: int, size: int, module_m: float) -> Vector3:
	if size <= 0:
		return Vector3.ZERO
	@warning_ignore("integer_division")
	return Vector3((float(index % size) + 0.5) * module_m, 0.0, (float(index / size) + 0.5) * module_m)


## The middle of a tile in the world (y = 0).
static func tile_position(cell: Vector2i, index: int, size: int, module_m: float) -> Vector3:
	return cell_origin(cell, float(size) * module_m) + tile_center(index, size, module_m)


## A whole number that depends on the cell and the tile only: what makes one
## tree look different from the next, the same on every client and run.
static func tile_hash(cell: Vector2i, index: int) -> int:
	return ((cell.x * HASH_CELL_X) ^ (cell.y * HASH_CELL_Z) ^ (index * HASH_TILE)) & HASH_MASK


## Where the tree of a tile stands, from its cell's low corner: in the
## middle of the tile, turned and scaled (between the two factors) by
## tile_hash().
static func tree_transform(cell: Vector2i, index: int, size: int, module_m: float, scale_min: float, scale_max: float) -> Transform3D:
	var varied: int = tile_hash(cell, index)
	var yaw: float = TAU * float(varied % YAW_STEPS) / float(YAW_STEPS)
	@warning_ignore("integer_division")
	var factor: float = lerpf(scale_min, scale_max, float((varied / YAW_STEPS) % SCALE_STEPS) / float(SCALE_STEPS - 1))
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * factor), tile_center(index, size, module_m))
