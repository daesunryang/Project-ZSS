extends TestCase
## VisionLos and VisionGrid: what the local player has a line of sight to
## (docs/11 §2.22). Pure math, no nodes.

const RADIUS: int = 30
const BINS: int = 720
const WALL_X: int = 3
const WALL_HALF_LENGTH: int = 12
const TIMED_ROUNDS: int = 20
const TIME_BOUND_MS: float = 1.0
const USEC_PER_MSEC: float = 1000.0
const RANDOM_SEED: int = 777
const RANDOM_WINDOWS: int = 12


func _los() -> VisionLos:
	return VisionLos.new(RADIUS, BINS)


## A wall along the low-x edge of the tiles x = WALL_X, with gaps at the given z.
func _grid_with_wall(gaps: Array[int]) -> VisionGrid:
	var grid: VisionGrid = VisionGrid.new()
	for z: int in range(-WALL_HALF_LENGTH, WALL_HALF_LENGTH + 1):
		if not gaps.has(z):
			grid.set_edge(Vector3i(WALL_X, z, StructureGrid.Layer.EDGE_LOW_X), true)
	return grid


func _sees(los: VisionLos, seen: PackedByteArray, offset: Vector2i) -> bool:
	var index: int = los.index_of(offset)
	return index >= 0 and seen[index] != 0


func test_open_ground_is_seen_up_to_the_radius() -> void:
	var los: VisionLos = _los()
	var seen: PackedByteArray = los.compute(VisionGrid.new().window(Vector2i.ZERO, los.window_radius()))
	assert_true(_sees(los, seen, Vector2i.ZERO), "own tile")
	assert_true(_sees(los, seen, Vector2i(RADIUS, 0)), "east at the radius")
	assert_true(_sees(los, seen, Vector2i(0, -RADIUS)), "north at the radius")
	assert_true(_sees(los, seen, Vector2i(-20, 20)), "diagonal inside the radius")
	assert_false(_sees(los, seen, Vector2i(RADIUS, RADIUS)), "the corner of the window is beyond the radius")
	assert_false(_sees(los, seen, Vector2i(RADIUS + 1, 0)), "the rim of the window is never reached")
	assert_eq(los.index_of(Vector2i(RADIUS + 2, 0)), -1, "outside the window")


func test_wall_blocks_what_is_behind_it() -> void:
	var los: VisionLos = _los()
	var seen: PackedByteArray = los.compute(_grid_with_wall([]).window(Vector2i.ZERO, los.window_radius()))
	assert_true(_sees(los, seen, Vector2i(WALL_X - 1, 0)), "the tile in front of the wall")
	assert_true(_sees(los, seen, Vector2i(WALL_X - 1, 5)), "along the wall on the near side")
	assert_false(_sees(los, seen, Vector2i(WALL_X, 0)), "the tile right behind the wall")
	assert_false(_sees(los, seen, Vector2i(WALL_X + 4, 2)), "deeper behind the wall")
	assert_false(_sees(los, seen, Vector2i(WALL_X + 1, -6)), "behind the wall at an angle")
	assert_true(_sees(los, seen, Vector2i(-8, 3)), "the other way stays open")
	assert_true(_sees(los, seen, Vector2i(WALL_X + 1, WALL_HALF_LENGTH + 8)), "past the end of the wall")


func test_wall_joints_do_not_leak() -> void:
	var los: VisionLos = _los()
	var seen: PackedByteArray = los.compute(_grid_with_wall([]).window(Vector2i.ZERO, los.window_radius()))
	for z: int in range(-WALL_HALF_LENGTH + 2, WALL_HALF_LENGTH - 1):
		for x: int in range(WALL_X, WALL_X + 6):
			var ends_z: float = absf(float(z)) / (float(x)) * (float(WALL_X) - 0.5)
			if ends_z < float(WALL_HALF_LENGTH) - 1.0:
				assert_false(_sees(los, seen, Vector2i(x, z)), "behind the wall at (%d, %d)" % [x, z])


func test_window_or_open_door_lets_sight_through() -> void:
	var los: VisionLos = _los()
	var seen: PackedByteArray = los.compute(_grid_with_wall([0]).window(Vector2i.ZERO, los.window_radius()))
	assert_true(_sees(los, seen, Vector2i(WALL_X, 0)), "the tile behind the opening")
	assert_true(_sees(los, seen, Vector2i(WALL_X + 6, 0)), "straight on through the opening")
	assert_true(_sees(los, seen, Vector2i(WALL_X + 6, 1)), "a little to the side through the opening")
	assert_false(_sees(los, seen, Vector2i(WALL_X + 1, 5)), "the room beside the opening stays hidden")
	assert_false(_sees(los, seen, Vector2i(WALL_X + 3, -6)), "the other side of the room too")


func test_looking_through_an_opening_from_close_shows_a_wide_fan() -> void:
	var los: VisionLos = VisionLos.new(RADIUS, BINS)
	var grid: VisionGrid = _grid_with_wall([0])
	# Standing right at the opening.
	var seen: PackedByteArray = los.compute(grid.window(Vector2i(WALL_X - 1, 0), los.window_radius()))
	assert_true(_sees(los, seen, Vector2i(3, 3)), "diagonally inside")
	assert_true(_sees(los, seen, Vector2i(4, -3)), "diagonally inside, the other way")
	assert_false(_sees(los, seen, Vector2i(1, 6)), "flat along the inside of the wall")


func test_structure_rule_walls_doors_windows() -> void:
	assert_true(VisionGrid.structure_stops_sight(true, false, "completed", false, false), "a standing wall")
	assert_true(VisionGrid.structure_stops_sight(true, false, "damaged", false, false), "a damaged wall")
	assert_false(VisionGrid.structure_stops_sight(true, false, "blueprint", false, false), "a wall not built yet")
	assert_true(VisionGrid.structure_stops_sight(true, true, "completed", false, false), "a closed door")
	assert_false(VisionGrid.structure_stops_sight(true, true, "completed", true, false), "an open door")
	assert_false(VisionGrid.structure_stops_sight(true, false, "completed", false, true), "a wall with a window")
	assert_false(VisionGrid.structure_stops_sight(false, false, "completed", false, false), "a floor")


func test_closed_door_blocks_and_open_door_passes_on_the_grid() -> void:
	var los: VisionLos = _los()
	var grid: VisionGrid = _grid_with_wall([0])
	var door: Vector3i = Vector3i(WALL_X, 0, StructureGrid.Layer.EDGE_LOW_X)
	grid.set_edge(door, VisionGrid.structure_stops_sight(true, true, "completed", false, false))
	var closed_revision: int = grid.revision()
	assert_false(_sees(los, los.compute(grid.window(Vector2i.ZERO, los.window_radius())), Vector2i(WALL_X + 2, 0)), "closed door")
	grid.set_edge(door, VisionGrid.structure_stops_sight(true, true, "completed", true, false))
	assert_true(grid.revision() > closed_revision, "opening the door is a change")
	assert_true(_sees(los, los.compute(grid.window(Vector2i.ZERO, los.window_radius())), Vector2i(WALL_X + 2, 0)), "open door")
	var open_revision: int = grid.revision()
	grid.set_edge(door, false)
	assert_eq(grid.revision(), open_revision, "setting the same again is no change")


func test_low_z_edges_block_too() -> void:
	var los: VisionLos = _los()
	var grid: VisionGrid = VisionGrid.new()
	for x: int in range(-6, 7):
		grid.set_edge(Vector3i(x, -2, StructureGrid.Layer.EDGE_LOW_Z), true)
	var seen: PackedByteArray = los.compute(grid.window(Vector2i.ZERO, los.window_radius()))
	assert_true(_sees(los, seen, Vector2i(0, -2)), "in front (the wall is on the far edge of this tile)")
	assert_false(_sees(los, seen, Vector2i(0, -3)), "behind")
	assert_false(_sees(los, seen, Vector2i(2, -7)), "behind at an angle")
	assert_true(_sees(los, seen, Vector2i(0, 5)), "the other way")


func test_closed_room_hides_everything_outside_it() -> void:
	var los: VisionLos = _los()
	var grid: VisionGrid = VisionGrid.new()
	for i: int in range(-2, 3):
		grid.set_edge(Vector3i(-2, i, StructureGrid.Layer.EDGE_LOW_X), true)
		grid.set_edge(Vector3i(3, i, StructureGrid.Layer.EDGE_LOW_X), true)
		grid.set_edge(Vector3i(i, -2, StructureGrid.Layer.EDGE_LOW_Z), true)
		grid.set_edge(Vector3i(i, 3, StructureGrid.Layer.EDGE_LOW_Z), true)
	var seen: PackedByteArray = los.compute(grid.window(Vector2i.ZERO, los.window_radius()))
	var inside: int = 0
	var outside: int = 0
	for z: int in range(-RADIUS, RADIUS + 1):
		for x: int in range(-RADIUS, RADIUS + 1):
			if not _sees(los, seen, Vector2i(x, z)):
				continue
			if absi(x) <= 2 and absi(z) <= 2:
				inside += 1
			else:
				outside += 1
	assert_eq(inside, 25, "the whole room")
	assert_eq(outside, 0, "nothing beyond its walls")


func test_view_keeps_the_front_and_a_little_behind() -> void:
	var los: VisionLos = _los()
	var all: PackedByteArray = los.compute(VisionGrid.new().window(Vector2i.ZERO, los.window_radius()))
	var north: Vector2 = VisionLos.forward_of_yaw(0.0)
	assert_eq(north, Vector2(0.0, -1.0), "yaw 0 looks toward -z")
	var view: PackedByteArray = los.in_view(all, north, deg_to_rad(80.0), 3.0)
	assert_true(_sees(los, view, Vector2i(0, -25)), "straight ahead, far")
	assert_true(_sees(los, view, Vector2i(20, -5)), "76 degrees to the side")
	assert_false(_sees(los, view, Vector2i(20, 5)), "104 degrees to the side")
	assert_false(_sees(los, view, Vector2i(0, 10)), "behind, far")
	assert_true(_sees(los, view, Vector2i(0, 3)), "behind, within three tiles")
	assert_true(_sees(los, view, Vector2i(2, 2)), "behind at an angle, within three tiles")
	assert_false(_sees(los, view, Vector2i(0, 4)), "behind, just too far")
	assert_true(_sees(los, view, Vector2i.ZERO), "own tile")
	var east: PackedByteArray = los.in_view(all, VisionLos.forward_of_yaw(-PI / 2.0), deg_to_rad(80.0), 3.0)
	assert_true(_sees(los, east, Vector2i(20, 0)), "turned east: east is in view")
	assert_false(_sees(los, east, Vector2i(-20, 0)), "turned east: west is not")


func test_view_never_adds_what_the_line_of_sight_lacks() -> void:
	var los: VisionLos = _los()
	var seen: PackedByteArray = los.compute(_grid_with_wall([]).window(Vector2i.ZERO, los.window_radius()))
	var view: PackedByteArray = los.in_view(seen, Vector2(1.0, 0.0), deg_to_rad(80.0), 3.0)
	assert_false(_sees(los, view, Vector2i(WALL_X + 2, 0)), "behind the wall, in front of the eyes")
	assert_false(_sees(los, view, Vector2i(WALL_X, 0)), "behind the wall and within the near circle")
	assert_true(_sees(los, view, Vector2i(WALL_X - 1, 0)), "in front of the wall")


func test_offset_in_view_matches_the_grid_rule() -> void:
	var forward: Vector2 = Vector2(0.0, -1.0)
	assert_true(VisionLos.offset_in_view(Vector2(0.0, -12.0), forward, deg_to_rad(80.0), 3.0), "ahead")
	assert_false(VisionLos.offset_in_view(Vector2(0.0, 12.0), forward, deg_to_rad(80.0), 3.0), "behind")
	assert_true(VisionLos.offset_in_view(Vector2(1.0, 2.5), forward, deg_to_rad(80.0), 3.0), "near behind")
	assert_true(VisionLos.offset_in_view(Vector2.ZERO, forward, deg_to_rad(80.0), 0.0), "the eye itself")


func test_grid_window_reads_across_chunks_and_negative_tiles() -> void:
	var grid: VisionGrid = VisionGrid.new()
	var tiles: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(0, 0), Vector2i(31, 32), Vector2i(-33, 5), Vector2i(40, -40)]
	for tile: Vector2i in tiles:
		grid.set_flag(tile, VisionLos.INTERIOR, true)
	var radius: int = 45
	var side: int = radius * 2 + 1
	var window: PackedByteArray = grid.window(Vector2i(2, -3), radius)
	assert_eq(window.size(), side * side, "window size")
	var found: int = 0
	for z: int in side:
		for x: int in side:
			var tile: Vector2i = Vector2i(2 - radius + x, -3 - radius + z)
			assert_eq(window[z * side + x], grid.flags_at(tile), "window matches flags_at")
			if window[z * side + x] != 0:
				found += 1
	assert_eq(found, tiles.size(), "every marked tile is in the window once")
	assert_true(grid.is_interior(Vector2i(-33, 5)), "interior flag")
	grid.set_flag(Vector2i(-33, 5), VisionLos.INTERIOR, false)
	assert_false(grid.is_interior(Vector2i(-33, 5)), "cleared")


func test_settings_file_is_valid_and_matches_defaults() -> void:
	var settings: VisionSettings = VisionSettings.load_or_default()
	assert_true(settings.validate().is_empty(), "settings validate")
	assert_true(settings.sight_radius_m > settings.behind_radius_m, "the radius reaches further than the near circle")
	var broken: VisionSettings = VisionSettings.new()
	broken.angle_bins = 0
	broken.view_half_angle_deg = 0.0
	assert_eq(broken.validate().size(), 2, "broken settings are reported")


## The faster compute and in_view (2026-12-06 "다듬어줘") answer exactly what the
## plain way answers: every edge into the ring, then every tile asks the ring.
func test_same_answers_as_asking_every_tile() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = RANDOM_SEED
	for bins: int in [BINS, 500]:
		var los: VisionLos = VisionLos.new(RADIUS, bins)
		var differ: int = 0
		var view_differ: int = 0
		for _trial: int in RANDOM_WINDOWS:
			var grid: VisionGrid = VisionGrid.new()
			var density: float = rng.randf_range(0.0, 0.45)
			for z: int in range(-RADIUS - 3, RADIUS + 4):
				for x: int in range(-RADIUS - 3, RADIUS + 4):
					if rng.randf() < density:
						grid.set_edge(Vector3i(x, z, StructureGrid.Layer.EDGE_LOW_X), true)
					if rng.randf() < density:
						grid.set_edge(Vector3i(x, z, StructureGrid.Layer.EDGE_LOW_Z), true)
					if rng.randf() < 0.3:
						grid.set_flag(Vector2i(x, z), VisionLos.INTERIOR, true)
					if rng.randf() < 0.1:
						grid.set_flag(Vector2i(x, z), VisionLos.SEEN, true)
			var flags: PackedByteArray = grid.window(Vector2i.ZERO, los.window_radius())
			var seen: PackedByteArray = los.compute(flags)
			if seen != _plain_compute(los, bins, flags):
				differ += 1
			var forward: Vector2 = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
			var half_angle: float = deg_to_rad(rng.randf_range(10.0, 180.0))
			var behind: float = rng.randf_range(0.0, 6.0)
			var fresh: PackedInt32Array = PackedInt32Array()
			var view: PackedByteArray = los.in_view(seen, forward, half_angle, behind, flags, fresh)
			var plain_fresh: PackedInt32Array = PackedInt32Array()
			var plain_view: PackedByteArray = _plain_in_view(los, seen, forward, half_angle, behind, flags, plain_fresh)
			if view != plain_view or fresh != plain_fresh:
				view_differ += 1
		assert_eq(differ, 0, "line of sight differs from the plain way (%d bins)" % bins)
		assert_eq(view_differ, 0, "view differs from the plain way (%d bins)" % bins)


func test_view_of_an_older_line_of_sight_is_still_right() -> void:
	var los: VisionLos = _los()
	var older: PackedByteArray = los.compute(_grid_with_wall([0]).window(Vector2i.ZERO, los.window_radius()))
	var expected: PackedByteArray = los.in_view(older, Vector2(1.0, 0.0), deg_to_rad(80.0), 3.0)
	los.compute(VisionGrid.new().window(Vector2i.ZERO, los.window_radius()))
	assert_eq(los.in_view(older, Vector2(1.0, 0.0), deg_to_rad(80.0), 3.0), expected, "same view after another compute")
	assert_true(_sees(los, expected, Vector2i(WALL_X + 5, 0)), "through the gap")
	assert_false(_sees(los, expected, Vector2i(WALL_X + 5, 4)), "behind the wall")


func _f32(value: float) -> float:
	return PackedFloat32Array([value])[0]


## The plain way, as VisionLos did it before 2026-12-06 (float32 where it kept float32).
func _plain_compute(los: VisionLos, bins: int, flags: PackedByteArray) -> PackedByteArray:
	var depth: PackedFloat32Array = PackedFloat32Array()
	depth.resize(bins)
	depth.fill(VisionLos.FAR)
	var tiles: Array[Vector2i] = _plain_tiles()
	for tile: Vector2i in tiles:
		var flag: int = flags[los.index_of(tile)]
		var low: Vector2 = Vector2(tile) - Vector2(VisionLos.HALF, VisionLos.HALF)
		if flag & VisionLos.BLOCK_LOW_X != 0:
			_plain_edge(depth, bins, low, low + Vector2(0.0, 1.0), low.x, true)
		if flag & VisionLos.BLOCK_LOW_Z != 0:
			_plain_edge(depth, bins, low, low + Vector2(1.0, 0.0), low.y, false)
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(los.side() * los.side())
	for tile: Vector2i in tiles:
		if tile == Vector2i.ZERO:
			seen[los.index_of(tile)] = VisionLos.REACHED
			continue
		var centre: Vector2 = Vector2(tile)
		var distance: float = _f32(centre.length())
		var side_step: Vector2 = Vector2(-centre.y, centre.x) / centre.length() * VisionLos.SIDE_RAY_TILES
		for ray: Vector2 in [centre, centre + side_step, centre - side_step]:
			if distance < depth[posmod(roundi(ray.angle() / TAU * float(bins)), bins)]:
				seen[los.index_of(tile)] = VisionLos.REACHED
				break
	return seen


func _plain_edge(depth: PackedFloat32Array, bins: int, from: Vector2, to: Vector2, plane: float, along_x: bool) -> void:
	var a: float = from.angle()
	var sweep: float = wrapf(to.angle() - a, -PI, PI)
	var low: float = a if sweep >= 0.0 else to.angle()
	var step: float = TAU / float(bins)
	var first: int = ceili(low / step - 1.0e-4)
	var last: int = floori((low + absf(sweep)) / step + 1.0e-4)
	for n: int in maxi(last - first + 1, 0):
		var bin: int = posmod(first + n, bins)
		var angle: float = float(bin) / float(bins) * TAU
		var c: float = cos(angle) if along_x else sin(angle)
		var inv: float = 0.0 if absf(c) < VisionLos.MIN_COS else _f32(1.0 / c)
		var reach: float = plane * inv
		if reach > 0.0 and reach < depth[bin]:
			depth[bin] = reach


func _plain_in_view(los: VisionLos, seen: PackedByteArray, forward: Vector2, half_angle: float, behind: float,
		flags: PackedByteArray, fresh: PackedInt32Array) -> PackedByteArray:
	var view: PackedByteArray = PackedByteArray()
	view.resize(los.side() * los.side())
	var facing: Vector2 = forward.normalized() if forward.length_squared() > 0.0 else Vector2(0.0, -1.0)
	var cos_half: float = cos(clampf(half_angle, 0.0, PI))
	for tile: Vector2i in _plain_tiles():
		var index: int = los.index_of(tile)
		if seen[index] == 0:
			continue
		var distance: float = -1.0 if tile == Vector2i.ZERO else _f32(Vector2(tile).length())
		if distance <= behind or _f32(float(tile.x)) * facing.x + _f32(float(tile.y)) * facing.y >= cos_half * distance:
			view[index] = VisionLos.REACHED
			if flags[index] & (VisionLos.INTERIOR | VisionLos.SEEN) == VisionLos.INTERIOR:
				fresh.append(index)
	return view


## The tiles within the radius, nearest first (ties: lower z, then lower x).
func _plain_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for dz: int in range(-RADIUS, RADIUS + 1):
		for dx: int in range(-RADIUS, RADIUS + 1):
			if Vector2(dx, dz).length() <= float(RADIUS) + VisionLos.HALF:
				tiles.append(Vector2i(dx, dz))
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = a.x * a.x + a.y * a.y
		var db: int = b.x * b.x + b.y * b.y
		if da != db:
			return da < db
		return a.y < b.y if a.y != b.y else a.x < b.x)
	return tiles


## A town-like window: recompute cost (docs/15: at most 1 ms a recompute, provisional).
func test_recompute_time_in_a_built_up_window() -> void:
	var los: VisionLos = _los()
	var grid: VisionGrid = VisionGrid.new()
	for block_z: int in range(-3, 4):
		for block_x: int in range(-3, 4):
			var origin: Vector2i = Vector2i(block_x * 12 + 2, block_z * 12 + 2)
			for i: int in 8:
				grid.set_edge(Vector3i(origin.x, origin.y + i, StructureGrid.Layer.EDGE_LOW_X), true)
				grid.set_edge(Vector3i(origin.x + 8, origin.y + i, StructureGrid.Layer.EDGE_LOW_X), true)
				grid.set_edge(Vector3i(origin.x + i, origin.y, StructureGrid.Layer.EDGE_LOW_Z), true)
				grid.set_edge(Vector3i(origin.x + i, origin.y + 8, StructureGrid.Layer.EDGE_LOW_Z), true)
				grid.set_edge(Vector3i(origin.x + 4, origin.y + i, StructureGrid.Layer.EDGE_LOW_X), i != 3)
	var started: int = Time.get_ticks_usec()
	var seen: PackedByteArray = []
	for _round: int in TIMED_ROUNDS:
		seen = los.in_view(los.compute(grid.window(Vector2i.ZERO, los.window_radius())), Vector2(0.0, -1.0), deg_to_rad(80.0), 3.0)
	var each_ms: float = float(Time.get_ticks_usec() - started) / USEC_PER_MSEC / float(TIMED_ROUNDS)
	print("[vision] window + line of sight + view, radius %d: %.3f ms a recompute" % [RADIUS, each_ms])
	assert_time_bound(each_ms, TIME_BOUND_MS, "vision recompute")
	assert_true(_sees(los, seen, Vector2i(0, -1)), "something is seen")
