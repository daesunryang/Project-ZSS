class_name FirearmHitRules
extends RefCounted
## Pure firearm hit rules (F-17, docs/09 §14.31): where a pellet flies and
## what stands on its path. No nodes, no world state; everything is on the
## XZ plane and uses the shared yaw convention (yaw 0 faces -Z).

const HALF: float = 0.5
const NOT_ON_PATH: float = -1.0


## Yaw of one pellet: the aim plus `roll` x the spread, where `roll` is
## uniform in [-0.5, 0.5] and `spread_deg` the full opening angle.
static func pellet_yaw(aim_yaw: float, spread_deg: float, roll: float) -> float:
	return wrapf(aim_yaw + deg_to_rad(spread_deg) * roll, -PI, PI)


## Spread of the next shot, degrees: the model's spread widened by bloom.
static func current_spread_deg(spread_deg: float, bloom: float) -> float:
	return spread_deg * (1.0 + maxf(bloom, 0.0))


## Bloom after `elapsed_sec` without a shot.
static func recovered_bloom(bloom: float, elapsed_sec: float, recovery_per_sec: float) -> float:
	return maxf(bloom - maxf(elapsed_sec, 0.0) * recovery_per_sec, 0.0)


## The point `distance_m` along a pellet path from `origin` (same height).
static func point_along(origin: Vector3, yaw: float, distance_m: float) -> Vector3:
	return origin + ZombiePerception.forward_of(yaw) * distance_m


## Distance along the path at which a pellet flying from `origin` towards
## `yaw` for `range_m` enters the circle of `radius_m` around `target`, or
## NOT_ON_PATH. A circle the origin is inside is entered at 0.
static func entry_distance(origin: Vector3, yaw: float, range_m: float, target: Vector3, radius_m: float) -> float:
	if not origin.is_finite() or not target.is_finite() or not is_finite(yaw) or range_m <= 0.0 or radius_m <= 0.0:
		return NOT_ON_PATH
	var forward: Vector3 = ZombiePerception.forward_of(yaw)
	var to_x: float = target.x - origin.x
	var to_z: float = target.z - origin.z
	var along: float = to_x * forward.x + to_z * forward.z
	var off_squared: float = to_x * to_x + to_z * to_z - along * along
	var reach_squared: float = radius_m * radius_m - off_squared
	if reach_squared < 0.0:
		return NOT_ON_PATH
	var reach: float = sqrt(reach_squared)
	# Behind the shooter, or beyond the range.
	if along + reach < 0.0 or along - reach > range_m:
		return NOT_ON_PATH
	return maxf(along - reach, 0.0)


## Indexes of the candidates on the path, nearest first (equal distances:
## the smaller id), independent of the list order. `candidate_ids` and
## `candidate_positions` are parallel lists.
static func candidates_on_path(origin: Vector3, yaw: float, range_m: float, radius_m: float, candidate_ids: PackedStringArray, candidate_positions: PackedVector3Array) -> PackedInt32Array:
	var rows: Array[Array] = []
	if candidate_ids.size() != candidate_positions.size():
		return PackedInt32Array()
	for index: int in range(candidate_ids.size()):
		var distance: float = entry_distance(origin, yaw, range_m, candidate_positions[index], radius_m)
		if distance != NOT_ON_PATH:
			rows.append([distance, candidate_ids[index], index])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var ordered: PackedInt32Array = []
	for row: Array in rows:
		ordered.append(int(row[2]))
	return ordered
