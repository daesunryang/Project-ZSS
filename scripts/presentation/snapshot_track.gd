class_name SnapshotTrack
extends RefCounted
## Where a body is drawn between two position snapshots (docs/09 §14.15): it
## moves from where it is drawn to the newest snapshot in the time between
## that snapshot and the one before, and waits there. No extrapolation.
## Presentation only: never read for a game decision.

var position: Vector3
var yaw: float
var _from_position: Vector3
var _from_yaw: float
var _to_position: Vector3
var _to_yaw: float
var _elapsed_sec: float = 0.0
var _duration_sec: float = 0.0


func _init(at: Vector3, facing: float) -> void:
	snap(at, facing)


## Drawn there now: first sight, a teleport, a death.
func snap(at: Vector3, facing: float) -> void:
	position = at
	yaw = facing
	_to_position = at
	_to_yaw = facing
	_duration_sec = 0.0


## A new snapshot. Farther than `snap_distance_m` from the last one is a
## teleport.
func move_to(at: Vector3, facing: float, duration_sec: float, snap_distance_m: float) -> void:
	if at == _to_position and facing == _to_yaw:
		return
	if duration_sec <= 0.0 or _to_position.distance_to(at) > snap_distance_m:
		snap(at, facing)
		return
	_from_position = position
	_from_yaw = yaw
	_to_position = at
	_to_yaw = facing
	_elapsed_sec = 0.0
	_duration_sec = duration_sec


## One drawn frame. False when the body already waits at the last snapshot.
func step(delta: float) -> bool:
	if _duration_sec <= 0.0:
		return false
	_elapsed_sec += delta
	if _elapsed_sec >= _duration_sec:
		snap(_to_position, _to_yaw)
		return true
	var weight: float = _elapsed_sec / _duration_sec
	position = _from_position.lerp(_to_position, weight)
	yaw = lerp_angle(_from_yaw, _to_yaw, weight)
	return true
