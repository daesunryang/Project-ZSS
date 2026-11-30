class_name StatusService
extends ServerSystem
## Server-authoritative status indicators of player characters (docs/02
## "상태 지표", notes/skills-traits.md §4). System id "status". No networking
## here (StatusNetModule), no nodes.
##
## What it owns: the stored status values of every player's current
## character (PlayerStatus: fear, stress, depression, boredom, nausea,
## drunkenness, and wetness / temperature which nothing raises yet), saved
## as the player file fragment "status", and the LEVEL (StatusKind.Level) of
## all 17 indicators. The levels of hunger, thirst, fatigue, stamina,
## infection, injury, pain and bleeding are read from SurvivalService every
## tick; nothing is stored for them. The survival rules themselves are not
## touched: this system only reads them.
##
## Public API:
##   level_of(player_id, status_id) -> StatusKind.Level
##   levels_of(player_id) -> Dictionary     {status id: level 1..3}; an
##                                          indicator at OK has no entry
##   value_of(player_id, status_id) -> float   stored value (server only)
##   set_stored_value(player_id, status_id, value) -> ActionResult
##       server-side seam for other rules and tests; reasons: unknown_status,
##       not_stored, bad_value, unknown_player
##   record_consumed(player_id, sick, mood_change, causes_hand_tremor)
##       an item was eaten / drunk (ItemConsumption): nausea when it made the
##       eater sick, drunkenness for a tremor drink, the mood change
##   record_attack(player_id)     the character made an attack (activity,
##                                and the stress of a pacifist)
##   record_activity(player_id)   the character did something (boredom)
##   drain_changed_players()      players whose levels changed since the
##                                last call (StatusNetModule)
##
## Rules (every number is StatusSettings, PROVISIONAL, docs/15 §34.2):
##   fear        moves toward (living zombies within fear_radius_m x
##               fear_value_per_zombie): up fast, down slowly, in action
##               time. The zombies are counted every fear_check_interval_sec
##               through the cell index, not every tick.
##   stress      rises while fear or pain is at DANGER or worse, else falls.
##   boredom     rises while the character is awake and idle, falls while it
##               is active (PostureService.is_moving, or record_activity
##               within boredom_activity_memory_sec); it does not change
##               while the character rests.
##   depression  rises while boredom, pain or hunger is at DANGER or worse,
##               else falls.
##   nausea, drunkenness   jump on record_consumed, then fall.
##   wetness, temperature, encumbrance   nothing causes them yet: always 0.
## Stress, boredom, depression, nausea and drunkenness use calendar time.
## Values move linearly and are clamped, so the result does not depend on
## the tick size while the conditions hold; a condition that changes (a
## level crossing a threshold, the zombie count) is noticed at the next tick
## / count.
##
## Only online, living characters advance. A dead character shows no
## indicator; a new character starts with every stored value at 0
## (on_character_started).
##
## Penalties: pain and drunkenness (and encumbrance, once something raises
## it) at DANGER / CRITICAL slow movement a little through
## player_movement_multiplier. Nothing else has a penalty yet.
##
## Per-player modifiers (ServerWorld.player_modifier / player_bonus; today
## character traits answer): every amount a status GAINS passes through
## _gain_scale(player_id, status_id) = the modifier "<status id>_gain"; an
## attack adds the bonus "attack_stress" (record_attack); a bleeding
## character with "blood_fear" / "blood_nausea" gains those per real second
## (_advance_blood_reaction).

const SYSTEM_ID: String = "status"

const REASON_UNKNOWN_STATUS: String = "unknown_status"
const REASON_NOT_STORED: String = "not_stored"
const REASON_BAD_VALUE: String = "bad_value"
const REASON_UNKNOWN_PLAYER: String = "unknown_player"

const FULL_MULTIPLIER: float = 1.0
## Value of _active_at for a character that has not acted.
const NEVER_ACTIVE: float = -1.0e18

var _settings: StatusSettings
var _survival_settings: SurvivalSettings
var _clock: WorldClock
## The world this system is registered in. Weak: the world owns its systems.
var _world_ref: WeakRef = null
var _survival: SurvivalService = null
var _posture: PostureService = null
var _zombies: ZombieService = null
## player id -> stored values of its current character.
var _status: Dictionary[String, PlayerStatus] = {}
var _online: Dictionary[String, bool] = {}
## player id -> {status id: level 1..3} as last computed (session state).
var _levels: Dictionary[String, Dictionary] = {}
## player id -> fear target of the last zombie count (session state).
var _fear_targets: Dictionary[String, float] = {}
## Action time since the zombies were last counted.
var _fear_check_elapsed: float = 0.0
## player id -> action time of its last recorded activity (session state).
var _active_at: Dictionary[String, float] = {}
## player id -> true: levels changed since drain_changed_players().
var _changed: Dictionary[String, bool] = {}


func _init(settings: StatusSettings, survival_settings: SurvivalSettings, clock: WorldClock) -> void:
	_settings = settings
	_survival_settings = survival_settings
	_clock = clock


func get_system_id() -> String:
	return SYSTEM_ID


func settings() -> StatusSettings:
	return _settings


# ------------------------------------------------------------ public API

## Level of one indicator of a player (OK for an unknown player or id).
func level_of(player_id: String, status_id: String) -> StatusKind.Level:
	var levels: Dictionary = _levels.get(player_id, {})
	return int(levels.get(status_id, StatusKind.Level.OK)) as StatusKind.Level


## {status id: level 1..3} of every indicator that is not OK (a copy).
## JSON- and RPC-safe; this is all a client is ever told.
func levels_of(player_id: String) -> Dictionary:
	return (_levels.get(player_id, {}) as Dictionary).duplicate()


## Stored value of a status (0 for a derived or unknown one). Server only.
func value_of(player_id: String, status_id: String) -> float:
	var status: PlayerStatus = _status.get(player_id, null)
	return status.value_of(status_id) if status != null else 0.0


## Sets a stored value directly (clamped to the scale) and refreshes the
## levels. For server rules that are not part of this system, and tests.
func set_stored_value(player_id: String, status_id: String, value: float) -> ActionResult:
	if not StatusKind.is_valid(status_id):
		return ActionResult.failure(REASON_UNKNOWN_STATUS)
	if not StatusKind.is_stored(status_id):
		return ActionResult.failure(REASON_NOT_STORED)
	if not is_finite(value) or value < 0.0:
		return ActionResult.failure(REASON_BAD_VALUE)
	var status: PlayerStatus = _status.get(player_id, null)
	if status == null:
		return ActionResult.failure(REASON_UNKNOWN_PLAYER)
	status.set_value(status_id, value)
	_refresh_levels(player_id)
	return ActionResult.success({"player_id": player_id, "status_id": status_id, "value": status.value_of(status_id)})


## An item was eaten or drunk by this player (ItemConsumption, after the
## survival effect was applied). `sick`: the food made the eater sick.
## `mood_change` / `causes_hand_tremor`: the item's definition fields.
func record_consumed(player_id: String, sick: bool, mood_change: float, causes_hand_tremor: bool) -> void:
	var status: PlayerStatus = _status.get(player_id, null)
	if status == null:
		return
	if sick:
		_gain(player_id, status, StatusKind.NAUSEA, _settings.nausea_per_food_sickness)
	if causes_hand_tremor:
		_gain(player_id, status, StatusKind.DRUNKENNESS, _settings.drunkenness_per_drink)
	if is_finite(mood_change) and mood_change != 0.0:
		var amount: float = absf(mood_change) * _settings.mood_change_value_per_point
		if mood_change > 0.0:
			status.set_value(StatusKind.DEPRESSION, status.value_of(StatusKind.DEPRESSION) - amount)
			status.set_value(StatusKind.BOREDOM, status.value_of(StatusKind.BOREDOM) - amount)
		else:
			_gain(player_id, status, StatusKind.DEPRESSION, amount)
	record_activity(player_id)
	_refresh_levels(player_id)


## The character did something now: it is not idle for
## StatusSettings.boredom_activity_memory_sec.
func record_activity(player_id: String) -> void:
	if _status.has(player_id):
		_active_at[player_id] = _clock.action_time_sec


## The player made an attack (CombatService, one melee swing): an activity,
## and for a character with such a modifier (PlayerModifier.ATTACK_STRESS:
## a pacifist) that much stress.
func record_attack(player_id: String) -> void:
	var status: PlayerStatus = _status.get(player_id, null)
	if status == null:
		return
	record_activity(player_id)
	var world: ServerWorld = (_world_ref.get_ref() as ServerWorld) if _world_ref != null else null
	var stress: float = world.player_bonus(player_id, PlayerModifier.ATTACK_STRESS) if world != null else 0.0
	if stress > 0.0:
		_gain(player_id, status, StatusKind.STRESS, stress)
		_refresh_levels(player_id)


## SurvivalService.player_damaged: being hit is an activity.
func on_player_damaged(player_id: String) -> void:
	record_activity(player_id)


func drain_changed_players() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(_changed.keys())
	_changed.clear()
	return ids


# ------------------------------------------------------------ ServerSystem hooks

func on_registered(world: ServerWorld) -> void:
	_world_ref = weakref(world)
	_survival = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	_posture = world.get_system(PostureService.SYSTEM_ID) as PostureService
	_zombies = world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func on_player_online(_world: ServerWorld, player_id: String) -> void:
	_online[player_id] = true
	if not _status.has(player_id):
		_status[player_id] = PlayerStatus.new()
	_refresh_levels(player_id)
	_changed[player_id] = true


func on_player_offline(_world: ServerWorld, player_id: String) -> void:
	_online.erase(player_id)
	_fear_targets.erase(player_id)
	_active_at.erase(player_id)
	_levels.erase(player_id)
	_changed.erase(player_id)


func on_character_started(_world: ServerWorld, player_id: String) -> void:
	if not _status.has(player_id):
		return
	_status[player_id] = PlayerStatus.new()
	_fear_targets.erase(player_id)
	_active_at.erase(player_id)
	_refresh_levels(player_id)
	_changed[player_id] = true
	GameLogger.info("status", "status reset for a new character", {"player_id": player_id})


func step(world: ServerWorld, action_delta: float, world_delta: float) -> void:
	if action_delta <= 0.0 and world_delta <= 0.0:
		return
	_fear_check_elapsed += action_delta
	var count_now: bool = _fear_check_elapsed >= _settings.fear_check_interval_sec
	if count_now:
		_fear_check_elapsed = fmod(_fear_check_elapsed, _settings.fear_check_interval_sec)
	for player_id: String in _online:
		var status: PlayerStatus = _status.get(player_id, null)
		if status == null:
			continue
		# The conditions of this tick's rules are the levels as they are now
		# (a wound or a meal since the last tick counts from this tick on).
		_refresh_levels(player_id)
		if _survival != null and not _survival.is_alive(player_id):
			continue
		if count_now or not _fear_targets.has(player_id):
			_fear_targets[player_id] = _fear_target_now(world, player_id)
		_advance(player_id, status, action_delta, world_delta)
		_refresh_levels(player_id)


## Pain and drunkenness (and encumbrance) slow a character a little.
func player_movement_multiplier(player_id: String) -> float:
	if not _levels.has(player_id):
		return FULL_MULTIPLIER
	var factor: float = FULL_MULTIPLIER
	factor *= _level_factor(player_id, StatusKind.PAIN, _settings.pain_danger_movement_multiplier, _settings.pain_critical_movement_multiplier)
	factor *= _level_factor(player_id, StatusKind.DRUNKENNESS, _settings.drunkenness_danger_movement_multiplier, _settings.drunkenness_critical_movement_multiplier)
	factor *= _level_factor(player_id, StatusKind.ENCUMBRANCE, _settings.encumbrance_danger_movement_multiplier, _settings.encumbrance_critical_movement_multiplier)
	return factor


func to_player_fragment(player_id: String) -> Dictionary:
	var status: PlayerStatus = _status.get(player_id, null)
	return {} if status == null or status.is_blank() else status.to_dict()


func restore_player_fragment(player_id: String, fragment: Dictionary) -> PackedStringArray:
	var parsed: Array = PlayerStatus.from_dict(fragment)
	var errors: PackedStringArray = parsed[1]
	if not errors.is_empty():
		var prefixed: PackedStringArray = []
		for error: String in errors:
			prefixed.append("%s: %s" % [player_id, error])
		return prefixed
	_status[player_id] = parsed[0]
	return PackedStringArray()


# ------------------------------------------------------------ rules

## Scale on an amount a status gains for this player (1.0 = no effect).
## The one place a trait modifier (stage 3) plugs into: fear rise, stress /
## boredom / depression rise, the nausea and drunkenness jumps.
func _gain_scale(player_id: String, status_id: String) -> float:
	var world: ServerWorld = (_world_ref.get_ref() as ServerWorld) if _world_ref != null else null
	return world.player_modifier(player_id, PlayerModifier.status_gain(status_id)) if world != null else FULL_MULTIPLIER


## Adds a one-time amount to a stored status.
func _gain(player_id: String, status: PlayerStatus, status_id: String, amount: float) -> void:
	status.set_value(status_id, status.value_of(status_id) + amount * _gain_scale(player_id, status_id))


## Moves one stored status toward 100 (`rising`) or 0 for `elapsed` seconds.
func _drift(player_id: String, status: PlayerStatus, status_id: String, rising: bool, rise_per_sec: float, fall_per_sec: float, elapsed: float) -> void:
	var target: float = StatusRules.VALUE_MAX if rising else 0.0
	status.set_value(status_id, StatusRules.approach(status.value_of(status_id), target, rise_per_sec * _gain_scale(player_id, status_id), fall_per_sec, elapsed))


func _advance(player_id: String, status: PlayerStatus, action_delta: float, world_delta: float) -> void:
	# Fear: action time, toward the target of the last zombie count.
	var fear_target: float = float(_fear_targets.get(player_id, 0.0))
	var fear_before: float = status.value_of(StatusKind.FEAR)
	status.set_value(StatusKind.FEAR, StatusRules.approach(fear_before, fear_target, _settings.fear_rise_per_sec * _gain_scale(player_id, StatusKind.FEAR), _settings.fear_fall_per_sec, action_delta))
	_advance_blood_reaction(player_id, status, fear_before, action_delta)
	if world_delta <= 0.0:
		return
	# The conditions are the levels at the start of this tick.
	var stressed: bool = _at_least_danger(player_id, StatusKind.FEAR) or _at_least_danger(player_id, StatusKind.PAIN)
	_drift(player_id, status, StatusKind.STRESS, stressed, StatusSettings.per_sec(_settings.stress_rise_per_world_hour), StatusSettings.per_sec(_settings.stress_fall_per_world_hour), world_delta)
	if _survival == null or not _survival.is_resting(player_id):
		_drift(player_id, status, StatusKind.BOREDOM, not _is_active(player_id), StatusSettings.per_sec(_settings.boredom_rise_per_world_hour), StatusSettings.per_sec(_settings.boredom_fall_per_world_hour), world_delta)
	var low: bool = _at_least_danger(player_id, StatusKind.BOREDOM) or _at_least_danger(player_id, StatusKind.PAIN) or _at_least_danger(player_id, StatusKind.HUNGER)
	_drift(player_id, status, StatusKind.DEPRESSION, low, StatusSettings.per_sec(_settings.depression_rise_per_world_hour), StatusSettings.per_sec(_settings.depression_fall_per_world_hour), world_delta)
	_drift(player_id, status, StatusKind.NAUSEA, false, 0.0, StatusSettings.per_sec(_settings.nausea_fall_per_world_hour), world_delta)
	_drift(player_id, status, StatusKind.DRUNKENNESS, false, 0.0, StatusSettings.per_sec(_settings.drunkenness_fall_per_world_hour), world_delta)


## The sight of its own blood (PlayerModifier.BLOOD_FEAR / BLOOD_NAUSEA: a
## blood-squeamish character): while the character's bleeding indicator is
## at CAUTION or worse, fear and nausea rise by that many points per real
## second. Fear then does not fall below where this rise takes it, whatever
## the zombies nearby say. Linear, so the tick size does not matter while
## the bleeding level holds.
func _advance_blood_reaction(player_id: String, status: PlayerStatus, fear_before: float, action_delta: float) -> void:
	if action_delta <= 0.0 or level_of(player_id, StatusKind.BLEEDING) < StatusKind.Level.CAUTION:
		return
	var world: ServerWorld = (_world_ref.get_ref() as ServerWorld) if _world_ref != null else null
	if world == null:
		return
	var fear_rate: float = world.player_bonus(player_id, PlayerModifier.BLOOD_FEAR)
	if fear_rate > 0.0:
		status.set_value(StatusKind.FEAR, maxf(status.value_of(StatusKind.FEAR), fear_before + fear_rate * _gain_scale(player_id, StatusKind.FEAR) * action_delta))
	var nausea_rate: float = world.player_bonus(player_id, PlayerModifier.BLOOD_NAUSEA)
	if nausea_rate > 0.0:
		status.set_value(StatusKind.NAUSEA, status.value_of(StatusKind.NAUSEA) + nausea_rate * _gain_scale(player_id, StatusKind.NAUSEA) * action_delta)


func _fear_target_now(world: ServerWorld, player_id: String) -> float:
	var state: PlayerState = world.get_player(player_id)
	if _zombies == null or state == null:
		return 0.0
	return StatusRules.fear_target(_zombies.living_count_near(world, state.position, _settings.fear_radius_m), _settings.fear_value_per_zombie)


func _is_active(player_id: String) -> bool:
	if _posture != null and _posture.is_moving(player_id):
		return true
	return _clock.action_time_sec - float(_active_at.get(player_id, NEVER_ACTIVE)) <= _settings.boredom_activity_memory_sec


func _at_least_danger(player_id: String, status_id: String) -> bool:
	return level_of(player_id, status_id) >= StatusKind.Level.DANGER


func _level_factor(player_id: String, status_id: String, danger_factor: float, critical_factor: float) -> float:
	match level_of(player_id, status_id):
		StatusKind.Level.DANGER:
			return danger_factor
		StatusKind.Level.CRITICAL:
			return critical_factor
	return FULL_MULTIPLIER


## Recomputes every level of a player; marks it changed when one differs.
func _refresh_levels(player_id: String) -> void:
	var levels: Dictionary = _compute_levels(player_id)
	if _levels.has(player_id) and _levels[player_id] == levels:
		return
	_levels[player_id] = levels
	if _online.has(player_id):
		_changed[player_id] = true


## {status id: level 1..3}; nothing for a dead or unknown character.
func _compute_levels(player_id: String) -> Dictionary:
	var levels: Dictionary = {}
	var status: PlayerStatus = _status.get(player_id, null)
	if status == null:
		return levels
	var vitals: PlayerVitals = _survival.get_vitals(player_id) if _survival != null else null
	if vitals != null and not vitals.is_alive():
		return levels
	if vitals != null:
		for kind_index: int in NeedKind.KIND_NAMES.size():
			var need_value: float = float(vitals.get(NeedKind.KIND_NAMES[kind_index]))
			_put(levels, NeedKind.KIND_NAMES[kind_index], StatusRules.need_level(need_value, _survival_settings.need_max, _survival_settings.need_caution_threshold, _survival_settings.need_danger_threshold, _settings.need_critical_fraction))
		_put_value(levels, StatusKind.STAMINA, StatusRules.stamina_value(vitals.stamina, _survival_settings.max_stamina))
		_put(levels, StatusKind.INFECTION, StatusRules.infection_level(vitals.infection.stage))
		_put_value(levels, StatusKind.INJURY, StatusRules.injury_value(vitals.injuries, _settings.injury_full_severity_sum))
		_put_value(levels, StatusKind.PAIN, StatusRules.pain_value(vitals.injuries, _settings.pain_value_per_severity, _settings.pain_bleeding_weight))
		_put_value(levels, StatusKind.BLEEDING, StatusRules.bleeding_value(vitals.injuries, _settings.bleeding_full_count))
	for status_id: String in StatusKind.STORED_IDS:
		_put_value(levels, status_id, status.value_of(status_id))
	return levels


func _put_value(levels: Dictionary, status_id: String, value: float) -> void:
	_put(levels, status_id, StatusRules.level_for(value, _settings.thresholds_of(status_id)))


static func _put(levels: Dictionary, status_id: String, level: StatusKind.Level) -> void:
	if level != StatusKind.Level.OK:
		levels[status_id] = int(level)
