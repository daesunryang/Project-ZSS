class_name ZombieRiseHold
extends RefCounted
## Zombies of the dead that are not drawn yet, because the person they were is
## still drawn. The server sends the new zombie first and the end of the person
## after it, in order, but a throttled link delivers them in different frames.
## Presentation only: the client is never told which person a zombie was
## (docs/00 ADR-009), so a person who disappears frees the nearest zombie of
## the same origin.

class Held:
	var origin: String
	var position: Vector3
	var left_sec: float

var _held: Dictionary[String, Held] = {}


func hold(zombie_id: String, origin: String, position: Vector3, max_sec: float) -> void:
	var entry: Held = Held.new()
	entry.origin = origin
	entry.position = position
	entry.left_sec = max_sec
	_held[zombie_id] = entry


func is_held(zombie_id: String) -> bool:
	return _held.has(zombie_id)


func release(zombie_id: String) -> void:
	_held.erase(zombie_id)


## A person of `origin` at `position` is no longer drawn. True when a zombie
## may be drawn now.
func release_nearest(origin: String, position: Vector3) -> bool:
	var nearest: String = ""
	var nearest_distance: float = INF
	for zombie_id: String in _held:
		var distance: float = _held[zombie_id].position.distance_squared_to(position)
		if _held[zombie_id].origin == origin and (nearest.is_empty() or distance < nearest_distance):
			nearest = zombie_id
			nearest_distance = distance
	return _held.erase(nearest)


## Counts the time limit down, so no zombie stays invisible when its message
## never comes. True when a zombie may be drawn now.
func step(delta: float) -> bool:
	var expired: bool = false
	for zombie_id: String in _held.keys():
		_held[zombie_id].left_sec -= delta
		if _held[zombie_id].left_sec <= 0.0:
			expired = _held.erase(zombie_id) or expired
	return expired
