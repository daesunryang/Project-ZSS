class_name PlayerStatus
extends RefCounted
## The stored status values of one player's current character (docs/02
## "상태 지표"): status id -> value, 0..StatusRules.VALUE_MAX. Only the ids of
## StatusKind.STORED_IDS; an id without an entry is 0. Saved as the "status"
## fragment of the player file (StatusService.to_player_fragment).
##
## Fragment format (schema 1): {"schema_version": 1, "values": {status id:
## number}}. Values at 0 are not written.

const SCHEMA_VERSION: int = 1
const KEY_VALUES: String = "values"

var values: Dictionary[String, float] = {}


func value_of(status_id: String) -> float:
	return float(values.get(status_id, 0.0))


## Sets a stored value (clamped); 0 removes the entry.
func set_value(status_id: String, value: float) -> void:
	var clamped: float = StatusRules.clamp_value(value)
	if clamped <= 0.0:
		values.erase(status_id)
	else:
		values[status_id] = clamped


func is_blank() -> bool:
	return values.is_empty()


func to_dict() -> Dictionary:
	var saved: Dictionary = {}
	for status_id: String in values:
		saved[status_id] = values[status_id]
	return {"schema_version": SCHEMA_VERSION, KEY_VALUES: saved}


## [PlayerStatus or null, errors]. An id that is not a stored status today
## is dropped with a warning (a removed status must not make a save
## unloadable); a value above the scale is lowered to it.
static func from_dict(data: Dictionary) -> Array:
	var errors: PackedStringArray = []
	if not data.has("schema_version") or not ItemInstance.is_integer_value(data["schema_version"]) or int(data["schema_version"]) != SCHEMA_VERSION:
		errors.append("unsupported status schema_version")
		return [null, errors]
	if typeof(data.get(KEY_VALUES, null)) != TYPE_DICTIONARY:
		errors.append("status values must be an object")
		return [null, errors]
	var status: PlayerStatus = PlayerStatus.new()
	var saved: Dictionary = data[KEY_VALUES]
	for key: Variant in saved:
		var status_id: String = str(key)
		var value: Variant = saved[key]
		if not (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) or not is_finite(float(value)) or float(value) < 0.0:
			errors.append("status %s must be a number >= 0" % status_id)
			continue
		if not StatusKind.is_stored(status_id):
			GameLogger.warning("status", "saved value of an unknown status dropped", {"status_id": status_id, "operation": "restore_status"})
			continue
		status.set_value(status_id, float(value))
	if not errors.is_empty():
		return [null, errors]
	return [status, errors]
