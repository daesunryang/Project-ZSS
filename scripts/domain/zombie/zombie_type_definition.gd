class_name ZombieTypeDefinition
extends Resource
## One kind of zombie (F-2, docs/02 §6.6). ZombieSettings.types lists the
## kinds; a new zombie gets one by weighted roll. Values are PROVISIONAL
## (docs/15 §38).

## Kind every zombie has when the settings list no kinds, and the kind of
## zombies saved before F-2.
const NORMAL_ID: String = "normal"
const RUNNER_ID: String = "runner"
const ID_PATTERN: String = "^[a-z][a-z0-9_]{0,31}$"

## Saved with the zombie and sent to clients.
@export var type_id: String = NORMAL_ID
## Relative chance among ZombieSettings.types (0 = never spawned).
@export_range(0.0, 1000.0) var spawn_weight: float = 1.0
## Multiplies every ZombieSettings movement speed (wander, investigate,
## chase, search).
@export_range(0.01, 100.0) var speed_multiplier: float = 1.0
## Multiplies ZombieSettings.max_health.
@export_range(0.01, 100.0) var health_multiplier: float = 1.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if RegEx.create_from_string(ID_PATTERN).search(type_id) == null:
		errors.append("zombie type_id must match " + ID_PATTERN)
	if not is_finite(spawn_weight) or spawn_weight < 0.0:
		errors.append("zombie type %s spawn_weight must be finite and >= 0" % type_id)
	if not is_finite(speed_multiplier) or speed_multiplier <= 0.0:
		errors.append("zombie type %s speed_multiplier must be finite and > 0" % type_id)
	if not is_finite(health_multiplier) or health_multiplier <= 0.0:
		errors.append("zombie type %s health_multiplier must be finite and > 0" % type_id)
	return errors
