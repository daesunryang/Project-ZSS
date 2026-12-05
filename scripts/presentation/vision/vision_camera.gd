class_name VisionCamera
extends RefCounted
## Keeps the orbit camera out of buildings the player is not in (docs/11
## §2.22): the camera is pulled toward the player along its own line until it
## stands in front of the wall. Pure math on the tile grid.


## Where the camera may stand on the line from `target` (the point it looks
## at, by the player) to `wanted`. `blocked` is asked for every tile the line
## enters, with the height of the line there: func(tile: Vector2i, y: float) -> bool.
## The camera stops `margin_m` before the first tile that answers true and
## never comes nearer to the target than `min_distance_m`.
static func pulled_position(target: Vector3, wanted: Vector3, module_m: float, blocked: Callable, margin_m: float, min_distance_m: float) -> Vector3:
	var along: Vector3 = wanted - target
	var length: float = along.length()
	if length <= min_distance_m or module_m <= 0.0:
		return wanted
	var free: float = free_length(target, wanted, module_m, blocked)
	if free >= length:
		return wanted
	return target + along / length * clampf(free - margin_m, min_distance_m, length)


## How far (metres) the line from `target` to `wanted` runs before it enters a
## tile that `blocked` refuses; the whole length when none does.
static func free_length(target: Vector3, wanted: Vector3, module_m: float, blocked: Callable) -> float:
	var along: Vector3 = wanted - target
	var length: float = along.length()
	var from: Vector2 = Vector2(target.x, target.z) / module_m
	var run: Vector2 = Vector2(along.x, along.z) / module_m
	var tile: Vector2i = Vector2i(floori(from.x), floori(from.y))
	var last: Vector2i = Vector2i(floori(from.x + run.x), floori(from.y + run.y))
	var step_x: int = 1 if run.x > 0.0 else -1
	var step_z: int = 1 if run.y > 0.0 else -1
	# Fractions of the line at which it crosses the next x and the next z tile border.
	var next_x: float = INF if run.x == 0.0 else (float(tile.x + (1 if step_x > 0 else 0)) - from.x) / run.x
	var next_z: float = INF if run.y == 0.0 else (float(tile.y + (1 if step_z > 0 else 0)) - from.y) / run.y
	var pace_x: float = INF if run.x == 0.0 else absf(1.0 / run.x)
	var pace_z: float = INF if run.y == 0.0 else absf(1.0 / run.y)
	for _crossing: int in absi(last.x - tile.x) + absi(last.y - tile.y):
		var at: float
		if next_x < next_z:
			at = next_x
			tile.x += step_x
			next_x += pace_x
		else:
			at = next_z
			tile.y += step_z
			next_z += pace_z
		if blocked.call(tile, target.y + along.y * at):
			return length * at
	return length
