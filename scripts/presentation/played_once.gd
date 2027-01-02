class_name PlayedOnce
extends AudioStreamPlayer3D
## A sound somewhere in the world: one of a few recordings, a little higher or
## lower every time. Presentation only. Add it anywhere in the tree: its place is
## in the world, whatever moves its parent. It plays once and frees itself.

const SOUND_BUS: StringName = &"SFX"
const PITCH_SPREAD: float = 0.08


## `unit_m`: how far away it is heard as loud as it was recorded; nothing of it
## is heard beyond `reach_m`.
func _init(place: Vector3, streams: Array[AudioStream], unit_m: float, reach_m: float) -> void:
	top_level = true
	position = place
	stream = streams.pick_random()
	pitch_scale = randf_range(1.0 - PITCH_SPREAD, 1.0 + PITCH_SPREAD)
	bus = SOUND_BUS
	unit_size = unit_m
	max_distance = reach_m
	autoplay = true
	finished.connect(queue_free)
