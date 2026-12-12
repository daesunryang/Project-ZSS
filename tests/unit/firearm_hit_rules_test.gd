extends TestCase
## F-17: FirearmHitRules — the pure pellet rules: spread, bloom and what
## stands on a pellet's path, in which order.

const ORIGIN: Vector3 = Vector3(10.0, 0.0, 10.0)
## Yaw 0 faces -Z; -PI/2 faces +X.
const AIM_MINUS_Z: float = 0.0
const AIM_PLUS_X: float = -PI / 2.0
const RANGE_M: float = 30.0
const RADIUS_M: float = 0.35
const TOLERANCE: float = 0.00001


func _near(actual: float, expected: float, message: String) -> void:
	assert_true(absf(actual - expected) <= TOLERANCE, "%s: %s, expected %s" % [message, str(actual), str(expected)])


func _entry(target: Vector3, yaw: float = AIM_MINUS_Z, range_m: float = RANGE_M) -> float:
	return FirearmHitRules.entry_distance(ORIGIN, yaw, range_m, target, RADIUS_M)


func test_a_pellet_enters_the_circle_of_a_target_on_its_path() -> void:
	_near(_entry(ORIGIN + Vector3(0, 0, -10)), 10.0 - RADIUS_M, "straight ahead: the near edge")
	_near(_entry(ORIGIN + Vector3(10, 0, 0), AIM_PLUS_X), 10.0 - RADIUS_M, "the yaw convention of the game")
	assert_true(_entry(ORIGIN + Vector3(0.3, 0, -10)) > 10.0 - RADIUS_M, "off centre: entered later")
	assert_ne(_entry(ORIGIN + Vector3(RADIUS_M - 0.01, 0, -10)), FirearmHitRules.NOT_ON_PATH, "its edge is enough")
	assert_eq(_entry(ORIGIN + Vector3(RADIUS_M + 0.01, 0, -10)), FirearmHitRules.NOT_ON_PATH, "beside the path")
	assert_eq(_entry(ORIGIN + Vector3(0, 0, 10)), FirearmHitRules.NOT_ON_PATH, "behind the shooter")
	assert_eq(_entry(ORIGIN + Vector3(0, 0, -(RANGE_M + RADIUS_M + 0.01))), FirearmHitRules.NOT_ON_PATH, "beyond the range")
	assert_ne(_entry(ORIGIN + Vector3(0, 0, -(RANGE_M + RADIUS_M - 0.01))), FirearmHitRules.NOT_ON_PATH, "its near edge is in range")
	assert_eq(_entry(ORIGIN + Vector3(0, 0, 0.1)), 0.0, "a target the shooter stands in is hit at once")
	assert_eq(_entry(ORIGIN + Vector3(0, 50.0, -10)), _entry(ORIGIN + Vector3(0, 0, -10)), "height is ignored")
	for bad: Vector3 in [Vector3(NAN, 0, 0), Vector3(INF, 0, 0)]:
		assert_eq(_entry(bad), FirearmHitRules.NOT_ON_PATH)
	assert_eq(FirearmHitRules.entry_distance(ORIGIN, NAN, RANGE_M, ORIGIN, RADIUS_M), FirearmHitRules.NOT_ON_PATH)
	assert_eq(FirearmHitRules.entry_distance(ORIGIN, 0.0, 0.0, ORIGIN, RADIUS_M), FirearmHitRules.NOT_ON_PATH)
	assert_eq(FirearmHitRules.entry_distance(ORIGIN, 0.0, RANGE_M, ORIGIN, 0.0), FirearmHitRules.NOT_ON_PATH)


func test_candidates_come_nearest_first_whatever_the_list_order() -> void:
	var ids: PackedStringArray = ["far", "beside", "near", "twin_b", "twin_a", "behind"]
	var positions: PackedVector3Array = [
		ORIGIN + Vector3(0, 0, -20), ORIGIN + Vector3(3, 0, -5), ORIGIN + Vector3(0, 0, -4),
		ORIGIN + Vector3(0, 0, -12), ORIGIN + Vector3(0, 0, -12), ORIGIN + Vector3(0, 0, 6),
	]
	var ordered: Array[String] = []
	for index: int in FirearmHitRules.candidates_on_path(ORIGIN, AIM_MINUS_Z, RANGE_M, RADIUS_M, ids, positions):
		ordered.append(ids[index])
	var expected: Array[String] = ["near", "twin_a", "twin_b", "far"]
	assert_eq(ordered, expected, "nearest first; equal distances by id")
	ids.reverse()
	positions.reverse()
	var again: Array[String] = []
	for index: int in FirearmHitRules.candidates_on_path(ORIGIN, AIM_MINUS_Z, RANGE_M, RADIUS_M, ids, positions):
		again.append(ids[index])
	assert_eq(again, expected, "independent of the list order")
	assert_eq(FirearmHitRules.candidates_on_path(ORIGIN, AIM_MINUS_Z, RANGE_M, RADIUS_M, ["a"], PackedVector3Array()).size(), 0, "lists of different length")


func test_spread_bloom_and_end_points() -> void:
	_near(FirearmHitRules.pellet_yaw(0.2, 10.0, 0.0), 0.2, "roll 0 = the aim")
	_near(FirearmHitRules.pellet_yaw(0.0, 10.0, 0.5), deg_to_rad(5.0), "roll 1/2 = half the spread to one side")
	_near(FirearmHitRules.pellet_yaw(0.0, 10.0, -0.5), -deg_to_rad(5.0), "and to the other")
	_near(FirearmHitRules.pellet_yaw(PI - 0.01, 10.0, 0.5), -PI - 0.01 + deg_to_rad(5.0), "wrapped to [-PI, PI]")
	_near(FirearmHitRules.current_spread_deg(4.0, 0.0), 4.0, "steady")
	_near(FirearmHitRules.current_spread_deg(4.0, 0.5), 6.0, "bloom widens")
	_near(FirearmHitRules.current_spread_deg(4.0, -1.0), 4.0, "never narrower than the model")
	_near(FirearmHitRules.recovered_bloom(1.0, 0.4, 1.5), 0.4, "recovers with time")
	_near(FirearmHitRules.recovered_bloom(1.0, 10.0, 1.5), 0.0, "down to nothing")
	_near(FirearmHitRules.recovered_bloom(1.0, -5.0, 1.5), 1.0, "time does not run backwards")
	var end: Vector3 = FirearmHitRules.point_along(ORIGIN, AIM_PLUS_X, 7.0)
	assert_true(end.is_equal_approx(ORIGIN + Vector3(7, 0, 0)), str(end))
