class_name VisionLos
extends RefCounted
## Line of sight on the tile grid, for the local player's own screen only
## (docs/11 §2.22). Pure: no nodes, no world, no time.
##
## The eye stands in the middle of the centre tile of a square window of
## tiles. Every tile of the window carries flags: its low-x edge stops sight,
## its low-z edge stops sight, it lies inside a building. `compute` answers,
## for every tile within the radius, whether a straight line from the eye
## reaches it.
##
## How: the edges that stop sight are written into a ring of directions (how
## far one can see that way), then every tile asks the ring. A tile counts as
## seen when the ray to its middle or one of two rays a little to either side
## gets there, so the tile just beside a door jamb is not lost.
##
## Fast enough to redo on every tile step (2026-12-06 "다듬어줘"): the edges
## are found with PackedByteArray.find, how far each edge reaches along each
## of its directions is worked out once in _build_tables, and the tiles beyond
## the nearest few are asked a sector of directions at a time, nearest first,
## stopping where no direction of the sector reaches further. The answers are
## the same as asking every tile (tests/unit/vision_los_test.gd).

const BLOCK_LOW_X: int = 1
const BLOCK_LOW_Z: int = 2
const INTERIOR: int = 4
## The tile has been in view before (VisionField keeps it in the same flags).
const SEEN: int = 8
const EDGE_MASK: int = 3
## What `compute` writes for a tile that is reached (a texture reads it as 1.0).
const REACHED: int = 255
## The window is one tile wider than the radius on every side: a rim never reached.
const RIM_TILES: int = 1

const HALF: float = 0.5
## The two side rays aim this far (tiles) beside the middle of a tile.
const SIDE_RAY_TILES: float = 0.35
const FAR: float = 1.0e9
const MIN_COS: float = 1.0e-4
## Directions of a sector (at most; the largest count that divides the bins).
const SECTOR_BINS: int = 8
## Ints _append_runs keeps a tile: for each edge (low x, low z) two runs (first, end, offset).
const RUN_INTS: int = 12
## Every flag byte with BLOCK_LOW_X (BLOCK_LOW_Z) set. The flags use the four bits above only.
const X_VALUES: PackedInt32Array = [1, 3, 5, 7, 9, 11, 13, 15]
const Z_VALUES: PackedInt32Array = [2, 3, 6, 7, 10, 11, 14, 15]

var _radius: int = 0
var _half: int = 0
var _side: int = 0
var _bins: int = 0
var _tile_index: PackedInt32Array = []
var _tile_dx: PackedFloat32Array = []
var _tile_dz: PackedFloat32Array = []
var _tile_distance: PackedFloat32Array = []
var _tile_bin: PackedInt32Array = []
var _tile_bin_left: PackedInt32Array = []
var _tile_bin_right: PackedInt32Array = []
var _runs: PackedInt32Array = []
## By window index, for the low-x edge: first bin, end bin, offset into _reach,
## and how many bins wrap past the last bin (they start at bin 0). The same for low z.
var _xa: PackedInt32Array = []
var _xb: PackedInt32Array = []
var _xo: PackedInt32Array = []
var _xw: PackedInt32Array = []
var _za: PackedInt32Array = []
var _zb: PackedInt32Array = []
var _zo: PackedInt32Array = []
var _zw: PackedInt32Array = []
## How far each edge reaches along each of its bins (FAR when it never does).
var _reach: PackedFloat32Array = []
var _clear_depth: PackedFloat32Array = []
## The nearest tiles, whose side rays may leave the sectors beside their own: always asked.
var _near_count: int = 0
var _sectors: int = 0
var _sector_bins: int = SECTOR_BINS
## The other tiles by sector of their middle ray, nearest first.
var _sector_first: PackedInt32Array = []
var _sector_tiles: PackedInt32Array = []
var _sector_max: PackedFloat32Array = []
## What the last compute reached: its tiles (table indices), and the answer itself.
var _reached: PackedInt32Array = []
var _reached_count: int = 0
var _last: PackedByteArray = []
var _depth: PackedFloat32Array = []


func _init(radius_tiles: int, angle_bins: int) -> void:
	_radius = maxi(radius_tiles, 1)
	_half = _radius + RIM_TILES
	_side = _half * 2 + 1
	_bins = maxi(angle_bins, 8)
	_build_tables()


func radius() -> int:
	return _radius


## Tiles from the eye tile to the edge of the window (the radius and the rim).
func window_radius() -> int:
	return _half


## Tiles along one side of the window.
func side() -> int:
	return _side


## Index of the tile `offset` tiles from the eye tile in the window arrays, or -1.
func index_of(offset: Vector2i) -> int:
	if absi(offset.x) > _half or absi(offset.y) > _half:
		return -1
	return (offset.y + _half) * _side + offset.x + _half


## `flags`: side() * side() bytes, rows along z, the eye tile in the middle.
## Returns the same layout: REACHED where a straight line from the eye reaches
## the tile, 0 elsewhere (also beyond the radius).
func compute(flags: PackedByteArray) -> PackedByteArray:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(_side * _side)
	_reached_count = 0
	if flags.size() != _side * _side:
		_last = seen
		return seen
	var depth: PackedFloat32Array = _clear_depth.duplicate()
	var reach: PackedFloat32Array = _reach
	var xa: PackedInt32Array = _xa
	var xb: PackedInt32Array = _xb
	var xo: PackedInt32Array = _xo
	var xw: PackedInt32Array = _xw
	var za: PackedInt32Array = _za
	var zb: PackedInt32Array = _zb
	var zo: PackedInt32Array = _zo
	var zw: PackedInt32Array = _zw
	# The edges that stop sight, wherever they lie in the window (the nearest wins in
	# any order). Edges beyond the radius have empty runs.
	for value: int in X_VALUES:
		var at: int = flags.find(value)
		while at >= 0:
			var off: int = xo[at]
			var e: int = xb[at]
			for b: int in range(xa[at], e):
				var r: float = reach[b + off]
				if r < depth[b]:
					depth[b] = r
			var rest: int = xw[at]
			if rest > 0:
				off += e
				for b: int in rest:
					var r: float = reach[b + off]
					if r < depth[b]:
						depth[b] = r
			at = flags.find(value, at + 1)
	for value: int in Z_VALUES:
		var at: int = flags.find(value)
		while at >= 0:
			var off: int = zo[at]
			var e: int = zb[at]
			for b: int in range(za[at], e):
				var r: float = reach[b + off]
				if r < depth[b]:
					depth[b] = r
			var rest: int = zw[at]
			if rest > 0:
				off += e
				for b: int in rest:
					var r: float = reach[b + off]
					if r < depth[b]:
						depth[b] = r
			at = flags.find(value, at + 1)
	var dist: PackedFloat32Array = _tile_distance
	var bin_c: PackedInt32Array = _tile_bin
	var bin_l: PackedInt32Array = _tile_bin_left
	var bin_r: PackedInt32Array = _tile_bin_right
	var tile_index: PackedInt32Array = _tile_index
	var reached: PackedInt32Array = _reached
	var count: int = 0
	for i: int in _near_count:
		var distance: float = dist[i]
		if distance < depth[bin_c[i]] or distance < depth[bin_l[i]] or distance < depth[bin_r[i]]:
			seen[tile_index[i]] = REACHED
			reached[count] = i
			count += 1
	# The rest a sector at a time: nearest first, until the deepest bin a tile there may use.
	var sector_max: PackedFloat32Array = _sector_max
	var bins: int = _bins
	var s: int = 0
	var b0: int = 0
	while b0 < bins:
		var top: float = depth[b0]
		for b: int in range(b0 + 1, mini(b0 + _sector_bins, bins)):
			if depth[b] > top:
				top = depth[b]
		sector_max[s] = top
		s += 1
		b0 += _sector_bins
	var sectors: int = _sectors
	var first: PackedInt32Array = _sector_first
	var tiles: PackedInt32Array = _sector_tiles
	for sector: int in sectors:
		var bound: float = maxf(sector_max[sector], maxf(sector_max[(sector + sectors - 1) % sectors], sector_max[(sector + 1) % sectors]))
		for k: int in range(first[sector], first[sector + 1]):
			var i: int = tiles[k]
			var distance: float = dist[i]
			if distance >= bound:
				break
			if distance < depth[bin_c[i]] or distance < depth[bin_l[i]] or distance < depth[bin_r[i]]:
				seen[tile_index[i]] = REACHED
				reached[count] = i
				count += 1
	_reached_count = count
	_depth = depth
	_last = seen
	return seen


## Narrows `los` (from `compute`) to what the eye looks at: everything within
## `half_angle_rad` of `forward` (a direction on the ground, x and z), and
## everything nearer than `behind_tiles` whichever way it lies.
## With `flags` (the window `compute` read), `fresh` gets the window index of
## every tile inside a building that is in view and not marked SEEN yet.
func in_view(los: PackedByteArray, forward: Vector2, half_angle_rad: float, behind_tiles: float,
		flags: PackedByteArray = PackedByteArray(), fresh: PackedInt32Array = PackedInt32Array()) -> PackedByteArray:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(_side * _side)
	if los.size() != _side * _side:
		return seen
	var remember: bool = flags.size() == _side * _side
	var facing: Vector2 = forward.normalized() if forward.length_squared() > 0.0 else Vector2(0.0, -1.0)
	var cos_half: float = cos(clampf(half_angle_rad, 0.0, PI))
	var fx: float = facing.x
	var fz: float = facing.y
	var dist: PackedFloat32Array = _tile_distance
	var dx: PackedFloat32Array = _tile_dx
	var dz: PackedFloat32Array = _tile_dz
	var tile_index: PackedInt32Array = _tile_index
	if los == _last:
		# Only the tiles the last compute reached, nearest first as below.
		var picked: PackedInt32Array = _reached.slice(0, _reached_count)
		picked.sort()
		for i: int in picked:
			var distance: float = dist[i]
			if distance <= behind_tiles or dx[i] * fx + dz[i] * fz >= cos_half * distance:
				var index: int = tile_index[i]
				seen[index] = REACHED
				if remember and flags[index] & (INTERIOR | SEEN) == INTERIOR:
					fresh.append(index)
		return seen
	for i: int in tile_index.size():
		var index: int = tile_index[i]
		if los[index] == 0:
			continue
		var distance: float = dist[i]
		if distance <= behind_tiles or dx[i] * fx + dz[i] * fz >= cos_half * distance:
			seen[index] = REACHED
			if remember and flags[index] & (INTERIOR | SEEN) == INTERIOR:
				fresh.append(index)
	return seen


## Whether a point `offset` (any unit) from the eye is inside the view: within
## `half_angle_rad` of `forward`, or nearer than `behind` (the same unit).
static func offset_in_view(offset: Vector2, forward: Vector2, half_angle_rad: float, behind: float) -> bool:
	var distance: float = offset.length()
	if distance <= behind:
		return true
	var facing: Vector2 = forward.normalized() if forward.length_squared() > 0.0 else Vector2(0.0, -1.0)
	return offset.dot(facing) >= cos(clampf(half_angle_rad, 0.0, PI)) * distance


## The way the orbit camera looks along the ground (x, z) for a yaw.
static func forward_of_yaw(yaw: float) -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


func _bin_of(angle: float) -> int:
	return posmod(roundi(angle / TAU * float(_bins)), _bins)


func _build_tables() -> void:
	var inv_cos: PackedFloat32Array = []
	var inv_sin: PackedFloat32Array = []
	inv_cos.resize(_bins)
	inv_sin.resize(_bins)
	_clear_depth.resize(_bins)
	for bin: int in _bins:
		var angle: float = float(bin) / float(_bins) * TAU
		var c: float = cos(angle)
		var s: float = sin(angle)
		inv_cos[bin] = 0.0 if absf(c) < MIN_COS else 1.0 / c
		inv_sin[bin] = 0.0 if absf(s) < MIN_COS else 1.0 / s
		_clear_depth[bin] = FAR
	var order: Array[Vector2i] = []
	var limit: float = float(_radius) + HALF
	for dz: int in range(-_radius, _radius + 1):
		for dx: int in range(-_radius, _radius + 1):
			if Vector2(dx, dz).length() <= limit and maxi(absi(dx), absi(dz)) <= _radius:
				order.append(Vector2i(dx, dz))
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = a.x * a.x + a.y * a.y
		var db: int = b.x * b.x + b.y * b.y
		if da != db:
			return da < db
		return a.y < b.y if a.y != b.y else a.x < b.x)
	for offset: Vector2i in order:
		var centre: Vector2 = Vector2(offset)
		var distance: float = centre.length()
		_tile_index.append(index_of(offset))
		_tile_dx.append(centre.x)
		_tile_dz.append(centre.y)
		_tile_distance.append(distance)
		if offset == Vector2i.ZERO:
			_tile_bin.append(0)
			_tile_bin_left.append(0)
			_tile_bin_right.append(0)
		else:
			var side_step: Vector2 = Vector2(-centre.y, centre.x) / distance * SIDE_RAY_TILES
			_tile_bin.append(_bin_of(centre.angle()))
			_tile_bin_left.append(_bin_of((centre + side_step).angle()))
			_tile_bin_right.append(_bin_of((centre - side_step).angle()))
		var low_x: float = centre.x - HALF
		var low_z: float = centre.y - HALF
		_append_runs(Vector2(low_x, low_z), Vector2(low_x, low_z + 1.0), low_x, inv_cos)
		_append_runs(Vector2(low_x, low_z), Vector2(low_x + 1.0, low_z), low_z, inv_sin)
	# The eye's own tile is always reached.
	_tile_distance[0] = -1.0
	_reached.resize(_tile_index.size())
	for table: PackedInt32Array in [_xa, _xb, _xo, _xw, _za, _zb, _zo, _zw]:
		table.resize(_side * _side)
	for i: int in _tile_index.size():
		var w: int = _tile_index[i]
		var j: int = i * RUN_INTS
		_xa[w] = _runs[j]
		_xb[w] = _runs[j + 1]
		_xo[w] = _runs[j + 2]
		_xw[w] = _runs[j + 4]
		_za[w] = _runs[j + 6]
		_zb[w] = _runs[j + 7]
		_zo[w] = _runs[j + 8]
		_zw[w] = _runs[j + 10]
	# Sectors of equal size: the largest that divides the bins.
	_sector_bins = SECTOR_BINS
	while _bins % _sector_bins != 0:
		_sector_bins -= 1
	# Tiles whose side rays may leave the sectors beside their own are always tried one by one.
	var count: int = _tile_index.size()
	var near_end: int = 1
	for i: int in range(1, count):
		var spread: int = maxi(_bin_gap(_tile_bin[i], _tile_bin_left[i]), _bin_gap(_tile_bin[i], _tile_bin_right[i]))
		if spread > _sector_bins:
			near_end = i + 1
	_near_count = near_end
	_sectors = ceili(float(_bins) / float(_sector_bins))
	_sector_max.resize(_sectors)
	var lists: Array[PackedInt32Array] = []
	lists.resize(_sectors)
	for i: int in range(_near_count, count):
		@warning_ignore("integer_division")
		lists[_tile_bin[i] / _sector_bins].append(i)
	_sector_first.append(0)
	for list: PackedInt32Array in lists:
		_sector_tiles.append_array(list)
		_sector_first.append(_sector_tiles.size())


func _bin_gap(a: int, b: int) -> int:
	var gap: int = absi(a - b)
	return mini(gap, _bins - gap)


## The bins whose middle direction lies between the two ends of an edge (ends
## included), as one or two runs that do not wrap, with how far each bin reaches.
func _append_runs(from: Vector2, to: Vector2, plane: float, inv: PackedFloat32Array) -> void:
	var a: float = from.angle()
	var b: float = to.angle()
	var sweep: float = wrapf(b - a, -PI, PI)
	var low: float = a if sweep >= 0.0 else b
	var step: float = TAU / float(_bins)
	var first: int = ceili(low / step - 1.0e-4)
	var last: int = floori((low + absf(sweep)) / step + 1.0e-4)
	var start: int = posmod(first, _bins)
	var count: int = maxi(last - first + 1, 0)
	var base: int = _reach.size()
	for n: int in count:
		var bin: int = (start + n) % _bins
		var r: float = plane * inv[bin]
		_reach.append(r if r > 0.0 else FAR)
	var end: int = mini(start + count, _bins)
	_runs.append(start)
	_runs.append(end)
	_runs.append(base - start)
	var rest: int = start + count - end
	_runs.append(0)
	_runs.append(rest)
	_runs.append(base + (end - start))
