class_name GroomingService
extends ServerSystem
## Growing hair, dirt and drying blood of detailed survivors (C plan step 4,
## docs/09 §14.24 "자라는 머리와 오염"). System id "grooming". User decisions
## (2026-12-17): "게임 속 생존 시간에 따라 조금씩 자라고, 다듬으면 원래 길이로
## 복원", "먼지와 흙은 씻으면 사라지고 혈흔은 지혈 후 점차 옅어짐".
##
## - Only a living, online character with a detailed look counts calendar
##   time (world_delta): hair, a man's beard and soil grow towards their
##   longest / dirtiest (CharacterSettings.grooming_*_full_world_sec) and
##   stop there. Nothing runs while the character is dead or its player is
##   away. A new character starts trimmed and washed.
## - Trimming puts hair and beard back to the starting length at once;
##   washing takes soil away (blood stays). Both are looks only: no item,
##   no cost, no healing. The starting look (CharacterProfile.look) and the
##   worn items are not touched, so a change of clothes keeps all of this.
## - Marks come from the survival system's wounds and change nothing there:
##   a bleeding wound shows fresh blood; when the last bleeding wound of a
##   body part stops (SurvivalService.bleeding_stopped, so the fresh blood
##   exists at the stop itself and a save, a leave or a restart before the
##   next step keeps it), its blood dries away in SurvivorGrooming.BLOOD_STEPS
##   steps over grooming_blood_fade_world_sec of the same living online
##   time; bleeding again shows fresh blood and starts that over. Without
##   blood, a part with a wound shows a closed cut (a bruise for bruises).
## - Times are integer milliseconds. Saved per player as an optional
##   fragment {schema_version, character_generation, hair_ms, beard_ms,
##   soil_ms, blood: {body part name: ms since the bleeding stopped}}; a
##   clean survivor saves none (earlier files are unchanged).
## - What anybody may see is visible_document(): steps only
##   (SurvivorGrooming), never times, wounds, severities or sources.
##   `visible_changed` fires only when those steps change.
## Server-only. Requests return an ActionResult; a failed request changes
## nothing.

## The steps visible_document() gives for `player_id` changed.
signal visible_changed(player_id: String)

const SYSTEM_ID: String = "grooming"
const FRAGMENT_SCHEMA_VERSION: int = 1
const KEY_GENERATION: String = "character_generation"
const KEY_HAIR_MS: String = "hair_ms"
const KEY_BEARD_MS: String = "beard_ms"
const KEY_SOIL_MS: String = "soil_ms"
const KEY_BLOOD: String = "blood"
const MS_PER_SEC: float = 1000.0

const ACTION_TRIM: String = "trim"
const ACTION_WASH: String = "wash"
## {player_id, action}
const EVENT_GROOMED: String = "groomed"

const REASON_UNKNOWN_PLAYER: String = "unknown_player"
const REASON_NO_DETAILED_LOOK: String = "no_detailed_look"
const REASON_NOTHING_TO_TRIM: String = "nothing_to_trim"
const REASON_NOTHING_TO_WASH: String = "nothing_to_wash"
const REASON_TOO_SOON: String = "too_soon"

var _settings: CharacterSettings
var _world_ref: WeakRef = null
## player_id -> State. Only players whose state is not clean, plus online
## players being followed.
var _states: Dictionary[String, State] = {}
var _online: Dictionary[String, bool] = {}
## player_id -> the visible document last announced.
var _shown: Dictionary[String, Dictionary] = {}
## player_id -> action time of the last accepted request.
var _last_request_at: Dictionary[String, float] = {}


class State:
	var hair_ms: int = 0
	var beard_ms: int = 0
	var soil_ms: int = 0
	## BodyPart index -> ms since its bleeding stopped.
	var blood: Dictionary[int, int] = {}
	## Calendar milliseconds not yet counted (below 1 ms).
	var carry: float = 0.0

	func is_clean() -> bool:
		return hair_ms == 0 and beard_ms == 0 and soil_ms == 0 and blood.is_empty()


func _init(settings: CharacterSettings) -> void:
	_settings = settings if settings != null else CharacterSettings.new()


func get_system_id() -> String:
	return SYSTEM_ID


func on_registered(world: ServerWorld) -> void:
	_world_ref = weakref(world)


func on_player_online(_world_arg: ServerWorld, player_id: String) -> void:
	_online[player_id] = true


func on_player_offline(_world_arg: ServerWorld, player_id: String) -> void:
	_online.erase(player_id)
	_last_request_at.erase(player_id)
	# A rejoin gets its row in the join fragment; the next step compares anew.
	_shown.erase(player_id)
	var state: State = _states.get(player_id, null)
	if state != null:
		state.carry = 0.0
		if state.is_clean():
			_states.erase(player_id)


func on_character_started(_world_arg: ServerWorld, player_id: String) -> void:
	_states.erase(player_id)
	_shown.erase(player_id)


## SurvivalService.bleeding_stopped: when no wound of `body_part` bleeds any
## more, its blood starts drying now, fresh (0 ms); it ages by calendar time
## from the next step on. Online or not, the state is saved with it.
func on_bleeding_stopped(player_id: String, body_part: int) -> void:
	var world: ServerWorld = _world()
	if world == null or not _has_detailed_look(world, player_id) or body_part < 0 or body_part >= SurvivorGrooming.PART_COUNT:
		return
	if _bleeding_parts(world, player_id).has(body_part):
		return
	var state: State = _states.get(player_id, null)
	if state == null:
		state = State.new()
		_states[player_id] = state
	state.blood[body_part] = 0
	_announce_if_changed(player_id)


func step(world: ServerWorld, _action_delta: float, world_delta: float) -> void:
	if world_delta <= 0.0 or not is_finite(world_delta):
		return
	for player_id: String in _online:
		if not _counts(world, player_id):
			continue
		var state: State = _states.get(player_id, null)
		if state == null:
			state = State.new()
			_states[player_id] = state
		state.carry += world_delta * MS_PER_SEC
		var elapsed: int = int(state.carry)
		state.carry -= elapsed
		_advance(world, player_id, state, elapsed)
		_announce_if_changed(player_id)


## Trims hair and beard back to the starting length. Failure reasons:
## unknown_player, no_detailed_look, a player_action_block_reason,
## too_soon, nothing_to_trim.
func try_trim(player_id: String) -> ActionResult:
	var reason: String = _check_request(player_id)
	var state: State = _states.get(player_id, null)
	# Judged on the visible steps, as the hint is: unseen stubble or dust is "nothing".
	if reason.is_empty() and (state == null or (_step_of(state.hair_ms, _settings.grooming_hair_full_world_sec, SurvivorGrooming.GROWTH_STEPS) == 0
			and _step_of(state.beard_ms, _settings.grooming_beard_full_world_sec, SurvivorGrooming.GROWTH_STEPS) == 0)):
		reason = REASON_NOTHING_TO_TRIM
	if not reason.is_empty():
		return _reject(reason, player_id, ACTION_TRIM)
	state.hair_ms = 0
	state.beard_ms = 0
	return _accept(player_id, ACTION_TRIM)


## Washes soil off (blood and wounds stay). Failure reasons as try_trim,
## nothing_to_wash instead of nothing_to_trim.
func try_wash(player_id: String) -> ActionResult:
	var reason: String = _check_request(player_id)
	var state: State = _states.get(player_id, null)
	if reason.is_empty() and (state == null or _step_of(state.soil_ms, _settings.grooming_soil_full_world_sec, SurvivorGrooming.SOIL_STEPS) == 0):
		reason = REASON_NOTHING_TO_WASH
	if not reason.is_empty():
		return _reject(reason, player_id, ACTION_WASH)
	state.soil_ms = 0
	return _accept(player_id, ACTION_WASH)


## What anybody may see of `player_id` now (SurvivorGrooming steps, {} when
## nothing shows or the character has no detailed look).
func visible_document(player_id: String) -> Dictionary:
	var world: ServerWorld = _world()
	if world == null or not _has_detailed_look(world, player_id):
		return {}
	var state: State = _states.get(player_id, null)
	var marks: Array = _marks(world, player_id, state)
	if state == null:
		return SurvivorGrooming.document(0, 0, 0, marks)
	return SurvivorGrooming.document(
		_step_of(state.hair_ms, _settings.grooming_hair_full_world_sec, SurvivorGrooming.GROWTH_STEPS),
		_step_of(state.beard_ms, _settings.grooming_beard_full_world_sec, SurvivorGrooming.GROWTH_STEPS),
		_step_of(state.soil_ms, _settings.grooming_soil_full_world_sec, SurvivorGrooming.SOIL_STEPS),
		marks)


## The saved numbers (tests and tools): {hair_ms, beard_ms, soil_ms,
## blood: {part name: ms}}; zeros for a clean survivor.
func raw_state(player_id: String) -> Dictionary:
	var state: State = _states.get(player_id, null)
	if state == null:
		return {KEY_HAIR_MS: 0, KEY_BEARD_MS: 0, KEY_SOIL_MS: 0, KEY_BLOOD: {}}
	return {KEY_HAIR_MS: state.hair_ms, KEY_BEARD_MS: state.beard_ms, KEY_SOIL_MS: state.soil_ms, KEY_BLOOD: _blood_by_name(state)}


func to_player_fragment(player_id: String) -> Dictionary:
	var state: State = _states.get(player_id, null)
	var world: ServerWorld = _world()
	var player: PlayerState = world.get_player(player_id) if world != null else null
	if state == null or state.is_clean() or player == null:
		return {}
	return {
		"schema_version": FRAGMENT_SCHEMA_VERSION,
		KEY_GENERATION: player.character_generation,
		KEY_HAIR_MS: state.hair_ms,
		KEY_BEARD_MS: state.beard_ms,
		KEY_SOIL_MS: state.soil_ms,
		KEY_BLOOD: _blood_by_name(state),
	}


## A malformed fragment is an error (the file is damaged). A fragment of
## another character is dropped with a warning. Values above today's
## longest growth are kept at that end.
func restore_player_fragment(player_id: String, fragment: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	var version: Variant = fragment.get("schema_version", null)
	if not ItemInstance.is_integer_value(version) or int(version) != FRAGMENT_SCHEMA_VERSION:
		errors.append("grooming fragment of %s has an unsupported schema_version" % player_id)
		return errors
	var generation: Variant = fragment.get(KEY_GENERATION, null)
	if not ItemInstance.is_integer_value(generation) or int(generation) < PlayerState.FIRST_CHARACTER_GENERATION:
		errors.append("grooming fragment of %s has an invalid character_generation" % player_id)
	for key: String in [KEY_HAIR_MS, KEY_BEARD_MS, KEY_SOIL_MS]:
		var value: Variant = fragment.get(key, null)
		if not ItemInstance.is_integer_value(value) or float(value) < 0.0:
			errors.append("grooming fragment of %s: %s must be an integer >= 0" % [player_id, key])
	var blood: Variant = fragment.get(KEY_BLOOD, null)
	if typeof(blood) != TYPE_DICTIONARY or (blood as Dictionary).size() > SurvivorGrooming.PART_COUNT:
		errors.append("grooming fragment of %s: blood must map at most %d body parts" % [player_id, SurvivorGrooming.PART_COUNT])
	else:
		for part: Variant in blood:
			var ms: Variant = (blood as Dictionary)[part]
			if typeof(part) != TYPE_STRING or BodyPart.from_name(part as String) < 0 or not ItemInstance.is_integer_value(ms) or float(ms) < 0.0:
				errors.append("grooming fragment of %s: blood must map body part names to integers >= 0" % player_id)
				break
	if not errors.is_empty():
		return errors
	var world: ServerWorld = _world()
	var player: PlayerState = world.get_player(player_id) if world != null else null
	if player == null or player.character_generation != int(generation):
		GameLogger.warning("grooming", "grooming of another character dropped", {"player_id": player_id, "operation": "restore_fragment"})
		return errors
	var state := State.new()
	state.hair_ms = mini(int(fragment[KEY_HAIR_MS]), _full_ms(_settings.grooming_hair_full_world_sec))
	state.beard_ms = mini(int(fragment[KEY_BEARD_MS]), _full_ms(_settings.grooming_beard_full_world_sec))
	state.soil_ms = mini(int(fragment[KEY_SOIL_MS]), _full_ms(_settings.grooming_soil_full_world_sec))
	for part: String in blood:
		var ms: int = int((blood as Dictionary)[part])
		if ms < _full_ms(_settings.grooming_blood_fade_world_sec):
			state.blood[BodyPart.from_name(part)] = ms
	_states[player_id] = state
	_shown.erase(player_id)
	return errors


# ------------------------------------------------------------ internals

func _world() -> ServerWorld:
	return _world_ref.get_ref() as ServerWorld if _world_ref != null else null


func _has_detailed_look(world: ServerWorld, player_id: String) -> bool:
	var player: PlayerState = world.get_player(player_id)
	return player != null and player.has_character() and player.character.has_look()


## Living online time counts only for a living character with a detailed look.
func _counts(world: ServerWorld, player_id: String) -> bool:
	return _has_detailed_look(world, player_id) and not world.is_player_dead(player_id)


func _is_male(world: ServerWorld, player_id: String) -> bool:
	var player: PlayerState = world.get_player(player_id)
	return player != null and player.has_character() and str(player.character.look.get(SurvivorLook.KEY_SEX, "")) == "male"


func _advance(world: ServerWorld, player_id: String, state: State, elapsed: int) -> void:
	state.hair_ms = mini(state.hair_ms + elapsed, _full_ms(_settings.grooming_hair_full_world_sec))
	if _is_male(world, player_id):
		state.beard_ms = mini(state.beard_ms + elapsed, _full_ms(_settings.grooming_beard_full_world_sec))
	state.soil_ms = mini(state.soil_ms + elapsed, _full_ms(_settings.grooming_soil_full_world_sec))
	var bleeding: Dictionary[int, bool] = _bleeding_parts(world, player_id)
	var fade: int = _full_ms(_settings.grooming_blood_fade_world_sec)
	# Drying starts at the stop (on_bleeding_stopped); bleeding again ends it.
	for part: int in state.blood.keys():
		if bleeding.has(part):
			state.blood.erase(part)
			continue
		state.blood[part] += elapsed
		if state.blood[part] >= fade:
			state.blood.erase(part)


func _bleeding_parts(world: ServerWorld, player_id: String) -> Dictionary[int, bool]:
	var parts: Dictionary[int, bool] = {}
	for wound: Wound in _wounds(world, player_id):
		if wound.is_bleeding:
			parts[int(wound.body_part)] = true
	return parts


func _wounds(world: ServerWorld, player_id: String) -> Array[Wound]:
	var survival: SurvivalService = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	var vitals: PlayerVitals = survival.get_vitals(player_id) if survival != null else null
	return vitals.injuries if vitals != null else ([] as Array[Wound])


func _marks(world: ServerWorld, player_id: String, state: State) -> Array:
	var marks: Array = SurvivorGrooming.no_marks()
	for wound: Wound in _wounds(world, player_id):
		var part: int = int(wound.body_part)
		if wound.is_bleeding:
			marks[part] = SurvivorGrooming.MARK_BLEEDING
		elif marks[part] != SurvivorGrooming.MARK_BLEEDING:
			var mark: int = SurvivorGrooming.MARK_BRUISE if wound.wound_type == Wound.Type.BRUISE else SurvivorGrooming.MARK_CLOSED
			# A cut shows over a bruise on the same part.
			marks[part] = mini(int(marks[part]), mark) if int(marks[part]) < 0 else mark
	if state != null:
		var fade: int = _full_ms(_settings.grooming_blood_fade_world_sec)
		for part: int in state.blood:
			if marks[part] == SurvivorGrooming.MARK_BLEEDING:
				continue
			var left: float = 1.0 - float(state.blood[part]) / fade
			var blood_step: int = ceili(left * SurvivorGrooming.BLOOD_STEPS)
			if blood_step > 0:
				marks[part] = mini(blood_step, SurvivorGrooming.BLOOD_STEPS)
	return marks


static func _step_of(ms: int, full_sec: float, steps: int) -> int:
	var full: int = _full_ms(full_sec)
	return clampi(floori(float(ms) * steps / full), 0, steps)


static func _full_ms(seconds: float) -> int:
	return maxi(int(round(seconds * MS_PER_SEC)), 1)


func _blood_by_name(state: State) -> Dictionary:
	var named: Dictionary = {}
	for part: int in state.blood:
		named[BodyPart.NAMES[part]] = state.blood[part]
	return named


func _check_request(player_id: String) -> String:
	var world: ServerWorld = _world()
	var player: PlayerState = world.get_player(player_id) if world != null else null
	if player == null:
		return REASON_UNKNOWN_PLAYER
	if not _has_detailed_look(world, player_id):
		return REASON_NO_DETAILED_LOOK
	var blocked: String = world.player_action_block_reason(player_id)
	if not blocked.is_empty():
		return blocked
	if _last_request_at.has(player_id) and world.clock.action_time_sec - _last_request_at[player_id] < _settings.grooming_cooldown_sec:
		return REASON_TOO_SOON
	return ""


func _accept(player_id: String, action: String) -> ActionResult:
	var world: ServerWorld = _world()
	_last_request_at[player_id] = world.clock.action_time_sec
	var state: State = _states.get(player_id, null)
	if state != null and state.is_clean() and not _online.has(player_id):
		_states.erase(player_id)
	GameLogger.info("grooming", "groomed", {"player_id": player_id, "operation": action})
	_announce_if_changed(player_id)
	return ActionResult.success({"event_type": EVENT_GROOMED, "player_id": player_id, "action": action})


func _announce_if_changed(player_id: String) -> void:
	var shown: Dictionary = visible_document(player_id)
	if _shown.get(player_id, {}) == shown:
		return
	if shown.is_empty():
		_shown.erase(player_id)
	else:
		_shown[player_id] = shown
	visible_changed.emit(player_id)


func _reject(reason: String, player_id: String, operation: String) -> ActionResult:
	GameLogger.info("grooming", "grooming request rejected", {"player_id": player_id, "reason": reason, "operation": operation})
	return ActionResult.failure(reason)
