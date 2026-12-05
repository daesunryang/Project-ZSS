class_name BusanGroundDetail
extends RefCounted
## What the ground of a cell of the real Busan map shows in the
## photo-textured set besides its kinds of ground (branch art-real-busan,
## notes/art-real-busan.md "건물 2차"): painted lines on the roads, and
## bare ground that is a pavement beside a road, a concrete yard between
## the houses or a gravel lot, instead of earth and grass everywhere.
## Presentation only, the same on every client: everything follows from the
## tiles of the map (BusanMapPack.tiles_of) and the heights of the
## cell. Nothing is drawn here: the result goes into the cell's own ground
## texture (BusanTerrainGeometry.ground_image_bytes) and the shader
## assets/shaders/busan_ground_real.gdshader reads it. No draw call more.
##
## Roads. Lines are painted only where the map says which way a road runs
## and how wide it is: on a stretch that is straight along x or z, at most
## MAX_ROAD_TILES wide and clearly longer than wide. A junction, a bend and
## a road that runs askew have none. Before a junction a stretch has a
## crossing (CROSSING_TILES long, CROSSING_FROM tiles from the junction),
## no lines up to there and a stop line behind it.

## Tiles of the neighbouring cells that are looked at around the cell.
const MARGIN: int = 18
const MAX_ROAD_TILES: int = 16
## A stretch is this many tiles longer than wide, or it is a junction.
const LONGER_BY: int = 6
const MIN_PAINTED_TILES: int = 5
const CROSSING_FROM: int = 1
const CROSSING_TILES: int = 3
const STOP_AT: int = 5
const NO_LINES_TO: int = 4
const FAR: int = 255
## Kinds of ground beyond BusanTerrainGeometry.GroundKind, only in the
## photo-textured set: bare ground beside the houses and the ways (a
## concrete yard) and a little farther from them (a gravel lot).
const KIND_YARD: int = 13
const KIND_LOT: int = 14
## Bare ground along a road: its pavement.
const KIND_PAVEMENT: int = 15
## The yards and the lots do not end along a ruler: how near is near enough
## varies by this many tiles from place to place, over ROUGH_TILES tiles.
const ROUGH_YARD: float = 3.0
const ROUGH_LOT: float = 5.0
const ROUGH_TILES: int = 6
## Bare ground this near a road is its pavement (tiles; a large road, a small one).
const PAVEMENT_MAJOR_TILES: int = 3
const PAVEMENT_MINOR_TILES: int = 2
## Bare ground this near a way or a building is a yard (concrete), this
## near a lot (gravel); farther off it stays earth and grass.
const YARD_TILES: int = 2
const LOT_TILES: int = 6
## A tile whose corners differ by this much (cm) is a bank: earth and grass.
const BANK_CM: int = 25
## The second mark of a tile (see Detail.second).
const MARK_PAINTED: int = 1
const MARK_ALONG_X: int = 2
const MARK_CROSSING: int = 4
const MARK_NO_LINES: int = 8
const MARK_STOP: int = 16
const MARK_JUNCTION_HIGH: int = 32
const WIDTH_SHIFT: int = 4


## What the ground texture of a cell carries, a value a tile, row first.
class Detail:
	extends RefCounted
	## The kind of ground a tile is drawn as (GroundKind, KIND_YARD, KIND_LOT).
	var kinds: PackedByteArray = []
	## A tile of a painted stretch: how many tiles it lies from the low edge
	## of its road (bits 0-3) and the width of the road less one (bits 4-7).
	var first: PackedByteArray = []
	## MARK_* of a tile.
	var second: PackedByteArray = []
	var painted_tiles: int = 0
	var crossing_tiles: int = 0


## The detail of a cell. `tiles_of`: (cell) -> the tile bytes of a cell of
## the map (BusanMapPack.tiles_of; empty: bare ground), asked for the eight
## cells around this one.
static func of(terrain: BusanCellTerrain, tiles_of: Callable) -> Detail:
	var detail: Detail = Detail.new()
	var size: int = terrain.tiles_per_cell
	detail.kinds.resize(size * size)
	detail.first.resize(size * size)
	detail.second.resize(size * size)
	if terrain.surface.is_empty():
		return detail
	var side: int = size + MARGIN * 2
	var around: Array[PackedByteArray] = []
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var tiles: PackedByteArray = []
			if (dx != 0 or dz != 0) and tiles_of.is_valid():
				tiles = tiles_of.call(terrain.cell + Vector2i(dx, dz))
			around.append(tiles if tiles.size() >= size * size else PackedByteArray())
	var has_pads: bool = terrain.pad.size() >= size * size
	# The surfaces of the cell and of a margin around it, and for the large
	# roads, the small roads and everything built (a way, the levelled ground
	# of a building of this cell) how many tiles of them lie before a tile in
	# both directions: how many lie in a square is four of these numbers.
	var surface: PackedByteArray = []
	surface.resize(side * side)
	var stride: int = side + 1
	var major: PackedInt32Array = []
	var minor: PackedInt32Array = []
	var built: PackedInt32Array = []
	major.resize(stride * stride)
	minor.resize(stride * stride)
	built.resize(stride * stride)
	for z: int in range(side):
		var inner_z: bool = z >= MARGIN and z < MARGIN + size
		var cell_z: int = 0 if z < MARGIN else (1 if inner_z else 2)
		var local_z: int = (z - MARGIN + size) % size
		var row_major: int = 0
		var row_minor: int = 0
		var row_built: int = 0
		for x: int in range(side):
			var value: int = 0
			if inner_z and x >= MARGIN and x < MARGIN + size:
				var tile: int = (x - MARGIN) + (z - MARGIN) * size
				value = terrain.surface[tile]
				if has_pads and terrain.pad[tile] != 0:
					row_built += 1
			else:
				var other: PackedByteArray = around[(0 if x < MARGIN else (1 if x < MARGIN + size else 2)) + cell_z * 3]
				if not other.is_empty():
					value = other[(x - MARGIN + size) % size + local_z * size] & BusanMapPack.SURFACE_MASK
			if value != 0:
				surface[x + z * side] = value
				if value == BusanCellTerrain.SURFACE_ROAD_MAJOR:
					row_major += 1
				elif value == BusanCellTerrain.SURFACE_ROAD_MINOR:
					row_minor += 1
				if value != BusanCellTerrain.SURFACE_SAND:
					row_built += 1
			var at: int = (x + 1) + (z + 1) * stride
			major[at] = major[at - stride] + row_major
			minor[at] = minor[at - stride] + row_minor
			built[at] = built[at - stride] + row_built
	var last: int = stride * stride - 1
	if major[last] + minor[last] > 0:
		_paint_roads(detail, surface, side, size)
	# What every tile of bare ground is drawn as.
	var has_major: bool = major[last] > 0
	var has_minor: bool = minor[last] > 0
	var has_built: bool = built[last] > 0
	var row: int = size + 1
	var has_heights: bool = terrain.corner_height_cm.size() >= row * row
	var world_x: int = terrain.cell.x * size
	var world_z: int = terrain.cell.y * size
	# The slow change of _rough at the points around the cell it is spread between.
	var rough_x: int = floori(float(world_x) / float(ROUGH_TILES))
	var rough_z: int = floori(float(world_z) / float(ROUGH_TILES))
	@warning_ignore("integer_division")
	var rough_side: int = size / ROUGH_TILES + 3
	var rough_at: PackedFloat32Array = []
	rough_at.resize(rough_side * rough_side)
	for z: int in range(rough_side):
		for x: int in range(rough_side):
			rough_at[x + z * rough_side] = float(BusanTerrainGeometry.pixel_hash(rough_x + x, rough_z + z) % BusanTerrainGeometry.HASH_LEVELS) / float(BusanTerrainGeometry.HASH_LEVELS)
	for z: int in range(size):
		for x: int in range(size):
			var tile: int = x + z * size
			var kind: int = BusanTerrainGeometry.tile_kind(terrain, tile)
			if kind == BusanTerrainGeometry.GroundKind.GROUND and has_built:
				var at_x: int = x + MARGIN
				var at_z: int = z + MARGIN
				if (has_major and _any(major, stride, at_x, at_z, PAVEMENT_MAJOR_TILES)) or (has_minor and _any(minor, stride, at_x, at_z, PAVEMENT_MINOR_TILES)):
					kind = KIND_PAVEMENT
				else:
					var bank: bool = false
					if has_heights:
						var corner: int = x + z * row
						var a: int = terrain.corner_height_cm[corner]
						var b: int = terrain.corner_height_cm[corner + 1]
						var c: int = terrain.corner_height_cm[corner + row]
						var d: int = terrain.corner_height_cm[corner + row + 1]
						bank = maxi(maxi(a, b), maxi(c, d)) - mini(mini(a, b), mini(c, d)) >= BANK_CM
					if not bank:
						var in_x: int = world_x + x - rough_x * ROUGH_TILES
						var in_z: int = world_z + z - rough_z * ROUGH_TILES
						@warning_ignore("integer_division")
						var low: int = in_x / ROUGH_TILES + (in_z / ROUGH_TILES) * rough_side
						var part_x: float = float(in_x % ROUGH_TILES) / float(ROUGH_TILES)
						var rough: float = lerpf(lerpf(rough_at[low], rough_at[low + 1], part_x), lerpf(rough_at[low + rough_side], rough_at[low + rough_side + 1], part_x), float(in_z % ROUGH_TILES) / float(ROUGH_TILES))
						if _any(built, stride, at_x, at_z, floori(float(YARD_TILES) + rough * ROUGH_YARD)):
							kind = KIND_YARD
						elif _any(built, stride, at_x, at_z, floori(float(LOT_TILES) + rough * ROUGH_LOT)):
							kind = KIND_LOT
			detail.kinds[tile] = kind
	return detail


## True when a tile that counts in `sums` lies at most `reach` tiles from a
## tile (the larger of the two differences). `reach` at most MARGIN.
static func _any(sums: PackedInt32Array, stride: int, x: int, z: int, reach: int) -> bool:
	var low_x: int = x - reach
	var low_z: int = z - reach
	var high_x: int = x + reach + 1
	var high_z: int = z + reach + 1
	return sums[high_x + high_z * stride] - sums[low_x + high_z * stride] - sums[high_x + low_z * stride] + sums[low_x + low_z * stride] > 0


static func _is_road(value: int) -> bool:
	return value == BusanCellTerrain.SURFACE_ROAD_MAJOR or value == BusanCellTerrain.SURFACE_ROAD_MINOR


## Finds the straight stretches of road and writes their marks.
static func _paint_roads(detail: Detail, surface: PackedByteArray, side: int, size: int) -> void:
	var count: int = side * side
	# How many road tiles lie before a tile in its row and in its column, and after it.
	var before_x: PackedInt32Array = []
	var after_x: PackedInt32Array = []
	var before_z: PackedInt32Array = []
	var after_z: PackedInt32Array = []
	before_x.resize(count)
	after_x.resize(count)
	before_z.resize(count)
	after_z.resize(count)
	for z: int in range(side):
		for x: int in range(side):
			var at: int = x + z * side
			if not _is_road(surface[at]):
				continue
			before_x[at] = before_x[at - 1] + 1 if x > 0 and _is_road(surface[at - 1]) else 0
			before_z[at] = before_z[at - side] + 1 if z > 0 and _is_road(surface[at - side]) else 0
	for z: int in range(side - 1, -1, -1):
		for x: int in range(side - 1, -1, -1):
			var at: int = x + z * side
			if not _is_road(surface[at]):
				continue
			after_x[at] = after_x[at + 1] + 1 if x < side - 1 and _is_road(surface[at + 1]) else 0
			after_z[at] = after_z[at + side] + 1 if z < side - 1 and _is_road(surface[at + side]) else 0
	# The stretch a tile is part of: 0 none (no road, a junction, askew),
	# 1 it runs along z, 2 along x; the tile's place across it and its width.
	var way: PackedByteArray = []
	var across: PackedByteArray = []
	var width: PackedByteArray = []
	way.resize(count)
	across.resize(count)
	width.resize(count)
	for z: int in range(side):
		for x: int in range(side):
			var at: int = x + z * side
			if not _is_road(surface[at]):
				continue
			# A run that reaches the rim of what is known may go on: long.
			var wide_x: int = before_x[at] + after_x[at] + 1
			if x - before_x[at] == 0 or x + after_x[at] == side - 1:
				wide_x = FAR
			var wide_z: int = before_z[at] + after_z[at] + 1
			if z - before_z[at] == 0 or z + after_z[at] == side - 1:
				wide_z = FAR
			if wide_x <= MAX_ROAD_TILES and wide_z >= wide_x + LONGER_BY:
				way[at] = 1
				across[at] = before_x[at]
				width[at] = wide_x
			elif wide_z <= MAX_ROAD_TILES and wide_x >= wide_z + LONGER_BY:
				way[at] = 2
				across[at] = before_z[at]
				width[at] = wide_z
	# How far along its stretch the next junction is (FAR: none: the stretch
	# ends, bends or leaves what is known), toward low and toward high.
	var low: PackedByteArray = _junction_distance(surface, way, across, width, side, -1)
	var high: PackedByteArray = _junction_distance(surface, way, across, width, side, 1)
	for z: int in range(size):
		for x: int in range(size):
			var at: int = (x + MARGIN) + (z + MARGIN) * side
			if way[at] == 0 or width[at] < MIN_PAINTED_TILES:
				continue
			var step: int = side if way[at] == 1 else 1
			# Straight: the tiles before and after it along the stretch lie as it does.
			if way[at - step] != way[at] or way[at + step] != way[at] or across[at - step] != across[at] or across[at + step] != across[at] or width[at - step] != width[at] or width[at + step] != width[at]:
				continue
			var marks: int = MARK_PAINTED
			if way[at] == 2:
				marks |= MARK_ALONG_X
			var near: int = mini(low[at], high[at])
			if near >= CROSSING_FROM and near < CROSSING_FROM + CROSSING_TILES:
				marks |= MARK_CROSSING
				detail.crossing_tiles += 1
			if near <= NO_LINES_TO:
				marks |= MARK_NO_LINES
			if near == STOP_AT:
				marks |= MARK_STOP
			if high[at] <= low[at] and high[at] != FAR:
				marks |= MARK_JUNCTION_HIGH
			var tile: int = x + z * size
			detail.first[tile] = across[at] | ((width[at] - 1) << WIDTH_SHIFT)
			detail.second[tile] = marks
			detail.painted_tiles += 1


## For every tile of a stretch: how many tiles of the stretch lie between it
## and the junction it runs into toward `direction` (FAR: no junction there).
static func _junction_distance(surface: PackedByteArray, way: PackedByteArray, across: PackedByteArray, width: PackedByteArray, side: int, direction: int) -> PackedByteArray:
	var found: PackedByteArray = []
	found.resize(side * side)
	found.fill(FAR)
	var order: Array = range(side - 1, -1, -1) if direction > 0 else range(side)
	for z: int in order:
		for x: int in order:
			var at: int = x + z * side
			if way[at] == 0:
				continue
			var next_x: int = x + (direction if way[at] == 2 else 0)
			var next_z: int = z + (direction if way[at] == 1 else 0)
			if next_x < 0 or next_z < 0 or next_x >= side or next_z >= side:
				continue
			var next: int = next_x + next_z * side
			if way[next] == way[at] and absi(int(across[next]) - int(across[at])) <= 1 and absi(int(width[next]) - int(width[at])) <= 1:
				found[at] = mini(found[next] + 1, FAR) if found[next] != FAR else FAR
			elif way[next] == 0 and _is_road(surface[next]):
				found[at] = 0
	return found
