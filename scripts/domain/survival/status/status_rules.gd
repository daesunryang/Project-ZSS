class_name StatusRules
extends RefCounted
## Pure status rules (docs/02 "상태 지표"): value -> level, the movement of a
## stored value over time, and the values derived from wounds and vitals.
## No state, no nodes; StatusService and the tests use the same functions.

## Every indicator value is on this scale: 0 = fine ... VALUE_MAX = worst.
const VALUE_MAX: float = 100.0


## Level of a value against (caution, danger, critical) thresholds: a value
## AT a threshold already has that level.
static func level_for(value: float, thresholds: Vector3) -> StatusKind.Level:
	if value >= thresholds.z:
		return StatusKind.Level.CRITICAL
	if value >= thresholds.y:
		return StatusKind.Level.DANGER
	if value >= thresholds.x:
		return StatusKind.Level.CAUTION
	return StatusKind.Level.OK


## `value` after `elapsed` seconds of moving toward `target`: up at
## `rise_per_sec`, down at `fall_per_sec`, never past the target. Linear and
## clamped, so N small steps and one big step give the same result while the
## target does not change.
static func approach(value: float, target: float, rise_per_sec: float, fall_per_sec: float, elapsed: float) -> float:
	if elapsed <= 0.0:
		return value
	if value < target:
		return minf(value + maxf(rise_per_sec, 0.0) * elapsed, target)
	return maxf(value - maxf(fall_per_sec, 0.0) * elapsed, target)


static func clamp_value(value: float) -> float:
	return clampf(value, 0.0, VALUE_MAX) if is_finite(value) else 0.0


## A share (0 = none ... 1 = all) on the indicator scale.
static func value_of_fraction(fraction: float) -> float:
	return clamp_value(fraction * VALUE_MAX)


## Low stamina as an indicator value: 0 at full stamina, VALUE_MAX at none.
static func stamina_value(stamina: float, max_stamina: float) -> float:
	if max_stamina <= 0.0:
		return 0.0
	return value_of_fraction(1.0 - stamina / max_stamina)


## Injury: the summed severity of every wound against `full_severity_sum`.
static func injury_value(wounds: Array[Wound], full_severity_sum: float) -> float:
	if full_severity_sum <= 0.0:
		return 0.0
	var total: float = 0.0
	for wound: Wound in wounds:
		total += wound.severity
	return value_of_fraction(total / full_severity_sum)


## Pain: the summed severity of every wound, a bleeding wound counted
## `bleeding_weight` times, times `value_per_severity`.
static func pain_value(wounds: Array[Wound], value_per_severity: float, bleeding_weight: float) -> float:
	var total: float = 0.0
	for wound: Wound in wounds:
		total += wound.severity * (bleeding_weight if wound.is_bleeding else 1.0)
	return clamp_value(total * value_per_severity)


## Bleeding: the number of bleeding wounds against `full_count`.
static func bleeding_value(wounds: Array[Wound], full_count: int) -> float:
	if full_count <= 0:
		return 0.0
	var count: int = 0
	for wound: Wound in wounds:
		if wound.is_bleeding:
			count += 1
	return value_of_fraction(float(count) / float(full_count))


## A need (hunger, thirst, fatigue): the levels follow the categories the
## survival rules already use (caution, danger), and CRITICAL begins at
## `critical_fraction` of the need's maximum.
static func need_level(value: float, need_max: float, caution_threshold: float, danger_threshold: float, critical_fraction: float) -> StatusKind.Level:
	if need_max > 0.0 and value >= need_max * critical_fraction:
		return StatusKind.Level.CRITICAL
	match NeedKind.category_for(value, caution_threshold, danger_threshold):
		NeedKind.Category.DANGER:
			return StatusKind.Level.DANGER
		NeedKind.Category.CAUTION:
			return StatusKind.Level.CAUTION
	return StatusKind.Level.OK


## Infection: the stage decides. Nothing shows while the infection is latent
## (the character does not know yet).
static func infection_level(stage: InfectionState.Stage) -> StatusKind.Level:
	match stage:
		InfectionState.Stage.EARLY:
			return StatusKind.Level.CAUTION
		InfectionState.Stage.PROGRESSING:
			return StatusKind.Level.DANGER
		InfectionState.Stage.SEVERE, InfectionState.Stage.TERMINAL, InfectionState.Stage.ZOMBIFIED:
			return StatusKind.Level.CRITICAL
	return StatusKind.Level.OK


## Fear target for a number of living zombies near the player.
static func fear_target(zombie_count: int, value_per_zombie: float) -> float:
	return clamp_value(float(maxi(zombie_count, 0)) * value_per_zombie)
