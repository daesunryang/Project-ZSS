class_name ClientStatusState
extends RefCounted
## Non-authoritative client mirror of the local player's status indicator
## levels (docs/02 "상태 지표"). Filled only by StatusNetModule; every
## incoming DTO is validated before it changes anything. It has no send API
## and decides nothing. It never holds a value behind a level: the server
## does not send one.

signal changed

## Same value as StatusNetModule.SCHEMA_VERSION.
const SCHEMA_VERSION: int = 1
const KEY_LEVELS: String = "levels"

## {status id: level 1..3} exactly as the server sent it: only indicators
## that are not OK. Empty until the first valid message, for a character
## that is fine and for a dead one.
var levels: Dictionary = {}
## Messages that failed validation.
var rejected_count: int = 0


## Level of one indicator as last told (OK when it has no entry).
func level_of(status_id: String) -> StatusKind.Level:
	return int(levels.get(status_id, StatusKind.Level.OK)) as StatusKind.Level


## Applies {"schema_version", "levels": {status id: 1..3}}. False (and
## nothing changes) when anything is malformed.
func apply_snapshot(snapshot: Dictionary) -> bool:
	if snapshot.size() != 2 or not snapshot.has("schema_version") or not snapshot.has(KEY_LEVELS):
		return _reject("keys")
	if typeof(snapshot["schema_version"]) != TYPE_INT or int(snapshot["schema_version"]) != SCHEMA_VERSION:
		return _reject("schema")
	if typeof(snapshot[KEY_LEVELS]) != TYPE_DICTIONARY or (snapshot[KEY_LEVELS] as Dictionary).size() > StatusKind.IDS.size():
		return _reject("levels")
	var parsed: Dictionary = {}
	var sent: Dictionary = snapshot[KEY_LEVELS]
	for key: Variant in sent:
		if typeof(key) != TYPE_STRING or not StatusKind.is_valid(key as String):
			return _reject("status_id")
		var level: Variant = sent[key]
		# OK is never sent: an indicator at OK has no entry.
		if typeof(level) != TYPE_INT or not StatusKind.is_valid_level(int(level)) or int(level) == StatusKind.Level.OK:
			return _reject("level")
		parsed[key as String] = int(level)
	if parsed == levels:
		return true
	levels = parsed
	changed.emit()
	return true


func clear() -> void:
	if levels.is_empty():
		return
	levels = {}
	changed.emit()


func _reject(what: String) -> bool:
	rejected_count += 1
	GameLogger.warning("status_net", "status snapshot dropped", {"part": what, "operation": "apply_payload"})
	return false
