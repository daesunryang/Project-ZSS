class_name ClientFirearmState
extends RefCounted
## Bounded list of the newest public firearm events (F-17, docs/09 §14.31).
## Pure data: never authoritative, never sent back to the server, never read
## by game rules. The client's mirror of what the server broadcast
## (FirearmNetModule fills it); the server's module keeps one as the record
## of what it sent. This class owns the wire format and its validation: only
## a well-formed event with a newer sequence number gets in, and only the
## known keys are kept.
##
## Every public event (Dictionary, String keys):
##   sequence: int >= 1          server counter, +1 per broadcast event
##   event_type: String          one of EVENT_TYPES
##   attacker_id: String         player id (the shooter / who reloads)
##   firearm_id: String          FirearmDefinition id
##   position: Vector3           that player's server position
##   world_time: float >= 0      server world time, seconds
## `firearm_shot` also:
##   aim_yaw: float              radians, [-PI, PI]
##   pellets: Array (1..FirearmDefinition.MAX_PELLETS) of
##     {end: Vector2 (x, z), target_id: String ("" = hit nobody),
##      target_died: bool (only with a target),
##      damage: float >= 0 (optional; all pellets or none, server setting)}
##   A target id may name a zombie or an NPC this client was not told about.
## The others (reload, fit: started, ended, cancelled; aimed, lowered) also:
##   duration_sec: float >= 0    how long it takes (started), else 0
## Optional, for the picture only (docs/11 §2.27):
##   emptied: bool               (shot, reload started, aimed) no round is left in it
##   attachments: Array          the ids of what is on the gun (ItemInstance)
##   rounds: int >= 0            (reload started) how many go in
##   attachment_id: String       (fit started) what is put on, or taken off when
##                               it is one of `attachments`

signal changed

const EVENT_SHOT: String = FirearmService.EVENT_SHOT
const EVENT_RELOAD_STARTED: String = FirearmService.EVENT_RELOAD_STARTED
const EVENT_RELOADED: String = FirearmService.EVENT_RELOADED
const EVENT_RELOAD_CANCELLED: String = FirearmService.EVENT_RELOAD_CANCELLED
const EVENT_FIT_STARTED: String = FirearmService.EVENT_FIT_STARTED
const EVENT_FITTED: String = FirearmService.EVENT_FITTED
const EVENT_FIT_CANCELLED: String = FirearmService.EVENT_FIT_CANCELLED
const EVENT_AIMED: String = FirearmService.EVENT_AIMED
const EVENT_LOWERED: String = FirearmService.EVENT_LOWERED
## Every event that is no shot.
const HANDLING_EVENT_TYPES: PackedStringArray = [EVENT_RELOAD_STARTED, EVENT_RELOADED, EVENT_RELOAD_CANCELLED, EVENT_FIT_STARTED, EVENT_FITTED, EVENT_FIT_CANCELLED, EVENT_AIMED, EVENT_LOWERED]

const KEY_SEQUENCE: String = "sequence"
const KEY_EVENT_TYPE: String = "event_type"
const KEY_ATTACKER_ID: String = "attacker_id"
const KEY_FIREARM_ID: String = "firearm_id"
const KEY_POSITION: String = "position"
const KEY_WORLD_TIME: String = "world_time"
const KEY_AIM_YAW: String = "aim_yaw"
const KEY_PELLETS: String = "pellets"
const KEY_DURATION: String = "duration_sec"
const KEY_EMPTIED: String = "emptied"
const KEY_ROUNDS: String = "rounds"
const KEY_ATTACHMENTS: String = ItemInstance.KEY_ATTACHMENTS
const KEY_ATTACHMENT_ID: String = "attachment_id"
const PELLET_END: String = "end"
const PELLET_TARGET_ID: String = "target_id"
const PELLET_TARGET_DIED: String = "target_died"
const PELLET_DAMAGE: String = "damage"
const COMMON_KEYS: PackedStringArray = [KEY_SEQUENCE, KEY_EVENT_TYPE, KEY_ATTACKER_ID, KEY_FIREARM_ID, KEY_POSITION, KEY_WORLD_TIME]

const REASON_BAD_EVENT: String = "bad_firearm_event"
const REASON_UNKNOWN_EVENT: String = "unknown_firearm_event"
const REASON_STALE_EVENT: String = "stale_firearm_event"

const FIRST_SEQUENCE: int = 1
const NO_SEQUENCE: int = 0
const ID_MAX_LENGTH: int = IntentValidator.ENTITY_ID_MAX_LENGTH
const MIN_CAPACITY: int = 1

## Sequence number of the newest applied event (NO_SEQUENCE = none yet).
var last_sequence: int = NO_SEQUENCE

var _capacity: int
var _events: Array[Dictionary] = []


func _init(capacity: int) -> void:
	_capacity = maxi(capacity, MIN_CAPACITY)


## Forgets every event. `baseline_sequence` is the newest sequence number
## the server had already sent (join snapshot); older ones are never applied.
func reset(baseline_sequence: int = NO_SEQUENCE) -> void:
	_events.clear()
	last_sequence = maxi(baseline_sequence, NO_SEQUENCE)
	changed.emit()


## Validates `payload` and appends a cleaned copy. Returns "" when it was
## applied, otherwise a REASON_* code (nothing changes then).
func apply_event(payload: Variant) -> String:
	var reason: String = validate_event(payload)
	if not reason.is_empty():
		return reason
	var event: Dictionary = payload
	if int(event[KEY_SEQUENCE]) <= last_sequence:
		return REASON_STALE_EVENT
	_events.append(_clean_copy(event))
	while _events.size() > _capacity:
		_events.pop_front()
	last_sequence = int(event[KEY_SEQUENCE])
	changed.emit()
	return ""


## Copies of the kept events, oldest first.
func recent_events() -> Array[Dictionary]:
	var copies: Array[Dictionary] = []
	for event: Dictionary in _events:
		copies.append(event.duplicate(true))
	return copies


## Copy of the newest kept event ({} when there is none).
func last_event() -> Dictionary:
	return {} if _events.is_empty() else _events[_events.size() - 1].duplicate(true)


## "" when `payload` is a well-formed public firearm event, otherwise
## REASON_BAD_EVENT or REASON_UNKNOWN_EVENT. Does not look at the sequence
## order.
static func validate_event(payload: Variant) -> String:
	if typeof(payload) != TYPE_DICTIONARY:
		return REASON_BAD_EVENT
	var event: Dictionary = payload
	var event_type: Variant = event.get(KEY_EVENT_TYPE, null)
	if typeof(event_type) != TYPE_STRING:
		return REASON_BAD_EVENT
	var is_shot: bool = str(event_type) == EVENT_SHOT
	if not is_shot and not HANDLING_EVENT_TYPES.has(str(event_type)):
		return REASON_UNKNOWN_EVENT
	var sequence: Variant = event.get(KEY_SEQUENCE, null)
	var position: Variant = event.get(KEY_POSITION, null)
	if typeof(sequence) != TYPE_INT or int(sequence) < FIRST_SEQUENCE:
		return REASON_BAD_EVENT
	if not _is_id(event.get(KEY_ATTACKER_ID, null), false) or not _is_id(event.get(KEY_FIREARM_ID, null), false):
		return REASON_BAD_EVENT
	if typeof(position) != TYPE_VECTOR3 or not (position as Vector3).is_finite() or not _is_amount(event.get(KEY_WORLD_TIME, null)):
		return REASON_BAD_EVENT
	if typeof(event.get(KEY_EMPTIED, false)) != TYPE_BOOL or typeof(event.get(KEY_ROUNDS, 0)) != TYPE_INT or int(event.get(KEY_ROUNDS, 0)) < 0:
		return REASON_BAD_EVENT
	if event.has(KEY_ATTACHMENTS) and not ItemInstance.are_attachments(event[KEY_ATTACHMENTS]):
		return REASON_BAD_EVENT
	if event.has(KEY_ATTACHMENT_ID) and not _is_id(event[KEY_ATTACHMENT_ID], false):
		return REASON_BAD_EVENT
	if not is_shot:
		return "" if _is_amount(event.get(KEY_DURATION, null)) else REASON_BAD_EVENT
	var aim_yaw: Variant = event.get(KEY_AIM_YAW, null)
	if typeof(aim_yaw) != TYPE_FLOAT or not is_finite(float(aim_yaw)) or absf(float(aim_yaw)) > PI:
		return REASON_BAD_EVENT
	return "" if _are_pellets(event.get(KEY_PELLETS, null)) else REASON_BAD_EVENT


static func _are_pellets(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty() or (value as Array).size() > FirearmDefinition.MAX_PELLETS:
		return false
	var with_damage: bool = typeof((value as Array)[0]) == TYPE_DICTIONARY and ((value as Array)[0] as Dictionary).has(PELLET_DAMAGE)
	for entry: Variant in value as Array:
		if typeof(entry) != TYPE_DICTIONARY:
			return false
		var pellet: Dictionary = entry
		var end: Variant = pellet.get(PELLET_END, null)
		var target_id: Variant = pellet.get(PELLET_TARGET_ID, null)
		var died: Variant = pellet.get(PELLET_TARGET_DIED, null)
		if typeof(end) != TYPE_VECTOR2 or not (end as Vector2).is_finite() or not _is_id(target_id, true) or typeof(died) != TYPE_BOOL:
			return false
		# Nobody dies of a pellet that hit nobody.
		if bool(died) and str(target_id).is_empty():
			return false
		if pellet.has(PELLET_DAMAGE) != with_damage or (with_damage and not _is_amount(pellet[PELLET_DAMAGE])):
			return false
	return true


## A String of at most ID_MAX_LENGTH characters (empty only if allowed).
static func _is_id(value: Variant, allow_empty: bool) -> bool:
	return typeof(value) == TYPE_STRING and str(value).length() <= ID_MAX_LENGTH and (allow_empty or not str(value).is_empty())


## A finite float >= 0.
static func _is_amount(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT and is_finite(float(value)) and float(value) >= 0.0


## Copy with the known keys only (validated before).
static func _clean_copy(event: Dictionary) -> Dictionary:
	var copy: Dictionary = {}
	for key: String in COMMON_KEYS:
		copy[key] = event[key]
	for key: String in [KEY_EMPTIED, KEY_ROUNDS, KEY_ATTACHMENTS, KEY_ATTACHMENT_ID]:
		if event.has(key):
			copy[key] = event[key]
	if str(event[KEY_EVENT_TYPE]) != EVENT_SHOT:
		copy[KEY_DURATION] = event[KEY_DURATION]
		return copy
	copy[KEY_AIM_YAW] = event[KEY_AIM_YAW]
	var pellets: Array = []
	for pellet: Dictionary in event[KEY_PELLETS] as Array:
		var row: Dictionary = {PELLET_END: pellet[PELLET_END], PELLET_TARGET_ID: pellet[PELLET_TARGET_ID], PELLET_TARGET_DIED: pellet[PELLET_TARGET_DIED]}
		if pellet.has(PELLET_DAMAGE):
			row[PELLET_DAMAGE] = pellet[PELLET_DAMAGE]
		pellets.append(row)
	copy[KEY_PELLETS] = pellets
	return copy
