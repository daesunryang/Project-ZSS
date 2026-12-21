extends TestCase
## Where a body is drawn between two snapshots, without a node.

const PERIOD: float = 0.1
const SNAP_M: float = 3.0


func test_it_moves_evenly_to_the_newest_snapshot_and_waits_there() -> void:
	var track: SnapshotTrack = SnapshotTrack.new(Vector3.ZERO, 0.0)
	assert_eq(track.position, Vector3.ZERO, "drawn at once at first sight")
	assert_false(track.step(0.02))
	track.move_to(Vector3(1.0, 0.0, 0.0), 0.0, PERIOD, SNAP_M)
	assert_eq(track.position, Vector3.ZERO, "a snapshot alone moves nothing")
	assert_true(track.step(0.025))
	assert_true(absf(track.position.x - 0.25) < 0.0001)
	assert_true(track.step(0.025))
	assert_true(absf(track.position.x - 0.5) < 0.0001)
	assert_true(track.step(0.06))
	assert_eq(track.position, Vector3(1.0, 0.0, 0.0), "exactly the snapshot, never past it")
	assert_false(track.step(0.5), "a late snapshot: it waits")
	assert_eq(track.position, Vector3(1.0, 0.0, 0.0))


func test_a_snapshot_that_comes_early_does_not_jump() -> void:
	var track: SnapshotTrack = SnapshotTrack.new(Vector3.ZERO, 0.0)
	track.move_to(Vector3(1.0, 0.0, 0.0), 0.0, PERIOD, SNAP_M)
	track.step(0.08)
	var before: Vector3 = track.position
	track.move_to(Vector3(2.0, 0.0, 0.0), 0.0, PERIOD, SNAP_M)
	assert_eq(track.position, before)
	track.step(0.05)
	assert_true(absf(track.position.x - 1.4) < 0.0001)
	# The same snapshot again (another part of its message, an event).
	track.move_to(Vector3(2.0, 0.0, 0.0), 0.0, PERIOD, SNAP_M)
	track.step(0.05)
	assert_eq(track.position, Vector3(2.0, 0.0, 0.0), "told twice, it does not start again")


func test_yaw_takes_the_short_way() -> void:
	var track: SnapshotTrack = SnapshotTrack.new(Vector3.ZERO, deg_to_rad(170.0))
	track.move_to(Vector3.ZERO, deg_to_rad(-170.0), PERIOD, SNAP_M)
	track.step(PERIOD * 0.5)
	assert_true(absf(absf(angle_difference(track.yaw, PI)) - 0.0) < 0.0001, "over 180 degrees, not through 0")
	track.step(PERIOD)
	assert_eq(track.yaw, deg_to_rad(-170.0))


func test_teleports_deaths_and_no_time_are_drawn_at_once() -> void:
	var track: SnapshotTrack = SnapshotTrack.new(Vector3.ZERO, 0.0)
	track.move_to(Vector3(SNAP_M + 0.01, 0.0, 0.0), 1.0, PERIOD, SNAP_M)
	assert_eq(track.position, Vector3(SNAP_M + 0.01, 0.0, 0.0), "farther than the limit")
	assert_eq(track.yaw, 1.0)
	track.move_to(Vector3(2.0, 0.0, 0.0), 1.0, 0.0, SNAP_M)
	assert_eq(track.position, Vector3(2.0, 0.0, 0.0), "no time between the snapshots")
	track.move_to(Vector3(1.0, 0.0, 0.0), 1.0, PERIOD, SNAP_M)
	track.snap(Vector3(0.9, 0.0, 0.0), 0.5)
	assert_false(track.step(PERIOD), "the old way is dropped")
	assert_eq(track.position, Vector3(0.9, 0.0, 0.0))
