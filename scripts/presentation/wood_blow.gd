class_name WoodBlow
extends AudioStreamPlayer3D
## A zombie's blow against a door, a wall or a fence as it is heard, or the
## piece going to pieces (docs/11 §2.34). Presentation only. Add it where the
## zombie stands; it plays once and frees itself.
##
## The recordings are CC0 (CREDITS.md). Loudness and reach are PROVISIONAL
## (docs/15 §61).

const BLOWS: Array[AudioStream] = [
	preload("res://assets/audio/structure/blow_1.ogg"), preload("res://assets/audio/structure/blow_2.ogg"),
	preload("res://assets/audio/structure/blow_3.ogg"), preload("res://assets/audio/structure/blow_4.ogg"),
]
const BREAKS: Array[AudioStream] = [preload("res://assets/audio/structure/break_1.ogg"), preload("res://assets/audio/structure/break_2.ogg")]
const SOUND_BUS: StringName = &"SFX"
## Where hands hit a door, metres above the ground.
const HEIGHT_M: float = 1.2
const SOUND_UNIT_M: float = 6.0
const SOUND_REACH_M: float = 50.0
const PITCH_SPREAD: float = 0.08


## `place`: the zombie, on the ground.
func _init(place: Vector3, breaks: bool) -> void:
	position = place + Vector3.UP * HEIGHT_M
	stream = (BREAKS if breaks else BLOWS).pick_random()
	pitch_scale = randf_range(1.0 - PITCH_SPREAD, 1.0 + PITCH_SPREAD)
	bus = SOUND_BUS
	unit_size = SOUND_UNIT_M
	max_distance = SOUND_REACH_M
	autoplay = true
	finished.connect(queue_free)
