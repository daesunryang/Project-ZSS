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

var _radius: int = 0
var _half: int = 0
var _side: int = 0
var _bins: int = 0
## Tiles within the radius, nearest first: index into the window.
var _tile_index: PackedInt32Array = []
var _tile_dx: PackedFloat32Array = []
var _tile_dz: PackedFloat32Array = []
var _tile_distance: PackedFloat32Array = []
var _tile_bin: PackedInt32Array = []
var _tile_bin_left: PackedInt32Array = []
var _tile_bin_right: PackedInt32Array = []
## For the low-x and the low-z edge of each of those tiles: first bin, bin count, plane distance.
var _edge_x_start: PackedInt32Array = []
var _edge_x_count: PackedInt32Array = []
var _edge_x_plane: PackedFloat32Array = []
var _edge_z_start: PackedInt32Array = []
var _edge_z_count: PackedInt32Array = []
var _edge_z_plane: PackedFloat32Array = []
var _inv_cos: PackedFloat32Array = []
var _inv_sin: PackedFloat32Array = []
var _depth: PackedFloat32Array = []
var _clear_depth: PackedFloat32Array = []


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
	if flags.size() != _side * _side:
		return seen
	var depth: PackedFloat32Array = _clear_depth.duplicate()
	var bins: int = _bins
	var count: int = _tile_index.size()
	for i: int in count:
		var flag: int = flags[_tile_index[i]] & EDGE_MASK
		if flag == 0:
			continue
		if flag & BLOCK_LOW_X != 0:
			var plane: float = _edge_x_plane[i]
			var bin: int = _edge_x_start[i]
			for _n: int in _edge_x_count[i]:
				var reach: float = plane * _inv_cos[bin]
				if reach > 0.0 and reach < depth[bin]:
					depth[bin] = reach
				bin += 1
				if bin == bins:
					bin = 0
		if flag & BLOCK_LOW_Z != 0:
			var plane_z: float = _edge_z_plane[i]
			var bin_z: int = _edge_z_start[i]
			for _n: int in _edge_z_count[i]:
				var reach_z: float = plane_z * _inv_sin[bin_z]
				if reach_z > 0.0 and reach_z < depth[bin_z]:
					depth[bin_z] = reach_z
				bin_z += 1
				if bin_z == bins:
					bin_z = 0
	for i: int in count:
		var distance: float = _tile_distance[i]
		if distance < depth[_tile_bin[i]] or distance < depth[_tile_bin_left[i]] or distance < depth[_tile_bin_right[i]]:
			seen[_tile_index[i]] = REACHED
	_depth = depth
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
	for i: int in _tile_index.size():
		var index: int = _tile_index[i]
		if los[index] == 0:
			continue
		var distance: float = _tile_distance[i]
		if distance <= behind_tiles or _tile_dx[i] * facing.x + _tile_dz[i] * facing.y >= cos_half * distance:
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
	_inv_cos.resize(_bins)
	_inv_sin.resize(_bins)
	_clear_depth.resize(_bins)
	for bin: int in _bins:
		var angle: float = float(bin) / float(_bins) * TAU
		var c: float = cos(angle)
		var s: float = sin(angle)
		_inv_cos[bin] = 0.0 if absf(c) < MIN_COS else 1.0 / c
		_inv_sin[bin] = 0.0 if absf(s) < MIN_COS else 1.0 / s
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
		_append_edge(Vector2(low_x, low_z), Vector2(low_x, low_z + 1.0), _edge_x_start, _edge_x_count)
		_edge_x_plane.append(low_x)
		_append_edge(Vector2(low_x, low_z), Vector2(low_x + 1.0, low_z), _edge_z_start, _edge_z_count)
		_edge_z_plane.append(low_z)
	# The eye's own tile is always reached.
	_tile_distance[0] = -1.0


## The bins whose middle direction lies between the two ends of an edge (ends included).
func _append_edge(from: Vector2, to: Vector2, starts: PackedInt32Array, counts: PackedInt32Array) -> void:
	var a: float = from.angle()
	var b: float = to.angle()
	var sweep: float = wrapf(b - a, -PI, PI)
	var low: float = a if sweep >= 0.0 else b
	var step: float = TAU / float(_bins)
	var first: int = ceili(low / step - 1.0e-4)
	var last: int = floori((low + absf(sweep)) / step + 1.0e-4)
	starts.append(posmod(first, _bins))
	counts.append(maxi(last - first + 1, 0))
