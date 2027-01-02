class_name WoodBlow
extends PlayedOnce
## A zombie's blow against a door, a wall or a fence as it is heard, or the
## piece going to pieces (docs/11 §2.34). Add it where the zombie stands.
##
## The recordings are CC0 (CREDITS.md). Loudness and reach are PROVISIONAL
## (docs/15 §61).

const BLOWS: Array[AudioStream] = [
	preload("res://assets/audio/structure/blow_1.ogg"), preload("res://assets/audio/structure/blow_2.ogg"),
	preload("res://assets/audio/structure/blow_3.ogg"), preload("res://assets/audio/structure/blow_4.ogg"),
]
const BREAKS: Array[AudioStream] = [preload("res://assets/audio/structure/break_1.ogg"), preload("res://assets/audio/structure/break_2.ogg")]
## Where hands hit a door, metres above the ground.
const HEIGHT_M: float = 1.2
const SOUND_UNIT_M: float = 6.0
const SOUND_REACH_M: float = 50.0


## `place`: the zombie, on the ground.
func _init(place: Vector3, breaks: bool) -> void:
	super(place + Vector3.UP * HEIGHT_M, BREAKS if breaks else BLOWS, SOUND_UNIT_M, SOUND_REACH_M)
