class_name StatusSettings
extends Resource
## Status indicators (docs/02 "상태 지표", notes/skills-traits.md §4): the
## thresholds of the four levels, how the stored values rise and fall and
## the small penalties. Defaults in `res://data/tuning/status_settings.tres`.
## Every number is PROVISIONAL (docs/15 §34.2, SS-001..).
##
## Every indicator value is 0..StatusRules.VALUE_MAX (100). Thresholds are
## Vector3(caution, danger, critical): a value at a threshold has that level.
## "per world hour" is calendar time (WorldClock.world_time_sec); "per sec"
## is action time (real seconds).

const DEFAULT_PATH: String = "res://data/tuning/status_settings.tres"
const SECONDS_PER_HOUR: float = 3600.0

@export_group("Levels")
## Thresholds of every indicator that has none of its own below.
@export var default_thresholds: Vector3 = Vector3(25.0, 50.0, 75.0)
## Low stamina (value = 100 x share of stamina that is spent).
@export var stamina_thresholds: Vector3 = Vector3(60.0, 80.0, 95.0)
@export var injury_thresholds: Vector3 = Vector3(10.0, 40.0, 70.0)
@export var pain_thresholds: Vector3 = Vector3(15.0, 45.0, 75.0)
## Hunger, thirst and fatigue are CRITICAL from this share of the need's
## maximum; caution and danger are the categories of SurvivalSettings.
@export_range(0.0, 1.0) var need_critical_fraction: float = 0.95

@export_group("Wounds")
## The summed wound severity that is an injury value of 100.
@export_range(0.01, 100.0) var injury_full_severity_sum: float = 3.0
## Pain value per point of wound severity.
@export_range(0.0, 1000.0) var pain_value_per_severity: float = 30.0
## How many times a bleeding wound counts for pain.
@export_range(1.0, 10.0) var pain_bleeding_weight: float = 1.5
## The number of bleeding wounds that is a bleeding value of 100.
@export_range(1, 64) var bleeding_full_count: int = 4

@export_group("Fear")
## Living zombies within this distance of the player count.
@export_range(0.0, 200.0, 0.1, "suffix:m") var fear_radius_m: float = 15.0
## Fear moves toward (zombies near x this), at most 100.
@export_range(0.0, 100.0) var fear_value_per_zombie: float = 20.0
@export_range(0.0, 1000.0) var fear_rise_per_sec: float = 20.0
@export_range(0.0, 1000.0) var fear_fall_per_sec: float = 4.0
## How often (action time) the zombies near a player are counted.
@export_range(0.05, 60.0, 0.05, "suffix:s") var fear_check_interval_sec: float = 0.5

@export_group("Stress, boredom, depression")
## Stress rises while fear or pain is at DANGER or worse, falls otherwise.
@export_range(0.0, 1000.0) var stress_rise_per_world_hour: float = 10.0
@export_range(0.0, 1000.0) var stress_fall_per_world_hour: float = 5.0
## Boredom rises while the character is awake and does nothing, falls while
## it is active (moving, or it acted within boredom_activity_memory_sec).
@export_range(0.0, 1000.0) var boredom_rise_per_world_hour: float = 4.0
@export_range(0.0, 1000.0) var boredom_fall_per_world_hour: float = 20.0
@export_range(0.0, 3600.0, 0.1, "suffix:s") var boredom_activity_memory_sec: float = 30.0
## Depression rises while boredom, pain or hunger is at DANGER or worse,
## falls otherwise.
@export_range(0.0, 1000.0) var depression_rise_per_world_hour: float = 2.0
@export_range(0.0, 1000.0) var depression_fall_per_world_hour: float = 1.0
## Depression and boredom lost per point of an item's positive
## consume_mood_change (a negative one adds depression).
@export_range(0.0, 100.0) var mood_change_value_per_point: float = 1.0

@export_group("Nausea, drunkenness")
## Nausea added when food made the character sick.
@export_range(0.0, 100.0) var nausea_per_food_sickness: float = 60.0
@export_range(0.0, 1000.0) var nausea_fall_per_world_hour: float = 15.0
## Drunkenness added by one unit of a drink that causes hand tremor
## (ItemDefinition.consume_causes_hand_tremor: alcohol).
@export_range(0.0, 100.0) var drunkenness_per_drink: float = 35.0
@export_range(0.0, 1000.0) var drunkenness_fall_per_world_hour: float = 12.0

@export_group("Penalties (movement speed factor, 1 = none)")
@export_range(0.0, 1.0) var pain_danger_movement_multiplier: float = 0.95
@export_range(0.0, 1.0) var pain_critical_movement_multiplier: float = 0.9
@export_range(0.0, 1.0) var drunkenness_danger_movement_multiplier: float = 0.95
@export_range(0.0, 1.0) var drunkenness_critical_movement_multiplier: float = 0.85
## Not reachable yet: nothing raises encumbrance (docs/15 SS-010).
@export_range(0.0, 1.0) var encumbrance_danger_movement_multiplier: float = 0.9
@export_range(0.0, 1.0) var encumbrance_critical_movement_multiplier: float = 0.75


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	for row: Array in [["default_thresholds", default_thresholds], ["stamina_thresholds", stamina_thresholds], ["injury_thresholds", injury_thresholds], ["pain_thresholds", pain_thresholds]]:
		var thresholds: Vector3 = row[1]
		if not thresholds.is_finite() or thresholds.x <= 0.0 or thresholds.y <= thresholds.x or thresholds.z <= thresholds.y or thresholds.z > StatusRules.VALUE_MAX:
			errors.append("status %s must be 0 < caution < danger < critical <= %d" % [row[0], int(StatusRules.VALUE_MAX)])
	if need_critical_fraction <= 0.0 or need_critical_fraction > 1.0:
		errors.append("status need_critical_fraction must be within (0, 1]")
	if injury_full_severity_sum <= 0.0 or bleeding_full_count < 1 or pain_bleeding_weight < 1.0:
		errors.append("status wound scales must be positive (pain_bleeding_weight >= 1)")
	if fear_check_interval_sec <= 0.0 or fear_radius_m < 0.0:
		errors.append("status fear_check_interval_sec must be > 0 and fear_radius_m >= 0")
	for value: float in [
		pain_value_per_severity, fear_value_per_zombie, fear_rise_per_sec, fear_fall_per_sec,
		stress_rise_per_world_hour, stress_fall_per_world_hour, boredom_rise_per_world_hour,
		boredom_fall_per_world_hour, boredom_activity_memory_sec, depression_rise_per_world_hour,
		depression_fall_per_world_hour, mood_change_value_per_point, nausea_per_food_sickness,
		nausea_fall_per_world_hour, drunkenness_per_drink, drunkenness_fall_per_world_hour,
	]:
		if not is_finite(value) or value < 0.0:
			errors.append("status rates and amounts must be finite and >= 0")
			break
	for value: float in [
		pain_danger_movement_multiplier, pain_critical_movement_multiplier,
		drunkenness_danger_movement_multiplier, drunkenness_critical_movement_multiplier,
		encumbrance_danger_movement_multiplier, encumbrance_critical_movement_multiplier,
	]:
		if not is_finite(value) or value < 0.0 or value > 1.0:
			errors.append("status movement multipliers must be within 0..1")
			break
	return errors


## (caution, danger, critical) of one indicator.
func thresholds_of(status_id: String) -> Vector3:
	match status_id:
		StatusKind.STAMINA:
			return stamina_thresholds
		StatusKind.INJURY:
			return injury_thresholds
		StatusKind.PAIN:
			return pain_thresholds
	return default_thresholds


static func per_sec(per_world_hour: float) -> float:
	return per_world_hour / SECONDS_PER_HOUR


static func load_or_default(path: String = DEFAULT_PATH) -> StatusSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is StatusSettings:
		return loaded as StatusSettings
	GameLogger.warning("config", "status settings missing, using defaults", {"path": path, "operation": "load_settings"})
	return StatusSettings.new()
