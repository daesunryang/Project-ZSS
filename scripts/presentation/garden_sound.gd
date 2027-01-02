class_name GardenSound
extends PlayedOnce
## What is heard at a garden bed and a rain barrel (docs/11 §2.36): every
## stroke of the hand that plants (DIGS) or harvests (PICKS), water on the soil
## (POURS) and out of the barrel (DRAWS).
##
## The recordings are CC0 (CREDITS.md). Loudness and reach are PROVISIONAL
## (docs/15 §63).

const DIGS: Array[AudioStream] = [
	preload("res://assets/audio/garden/dig_1.ogg"), preload("res://assets/audio/garden/dig_2.ogg"),
	preload("res://assets/audio/garden/dig_3.ogg"), preload("res://assets/audio/garden/dig_4.ogg"),
]
const PICKS: Array[AudioStream] = [
	preload("res://assets/audio/garden/pick_1.ogg"), preload("res://assets/audio/garden/pick_2.ogg"), preload("res://assets/audio/garden/pick_3.ogg"),
]
const POURS: Array[AudioStream] = [preload("res://assets/audio/garden/pour_1.ogg"), preload("res://assets/audio/garden/pour_2.ogg")]
const DRAWS: Array[AudioStream] = [preload("res://assets/audio/garden/draw_1.ogg"), preload("res://assets/audio/garden/draw_2.ogg")]
const SOUND_UNIT_M: float = 4.0
const SOUND_REACH_M: float = 25.0


## `place`: the bed or the barrel, on the ground.
func _init(place: Vector3, streams: Array[AudioStream]) -> void:
	super(place + Vector3.UP * StructureVisuals.SOIL_M, streams, SOUND_UNIT_M, SOUND_REACH_M)
