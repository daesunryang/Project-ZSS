class_name ClientCraftingState
extends RefCounted
## Non-authoritative client mirror of who is making what (F-8, docs/09
## §14.33). Anybody can see somebody work, so it is kept for every player.
## Between two messages the progress goes on by itself; that something is
## done only the server says. Every incoming row is validated.

## A player's work began, goes on at another speed, or ended.
signal crafting_changed(player_id: String)
## `reason`: CraftingService.STOP_* or a reason code of a start.
signal crafting_ended(player_id: String, recipe_id: String, reason: String)

const SCHEMA_VERSION: int = 1
const TEXT_KEYS: Array[String] = ["player_id", "recipe_id", "place_id", "reason"]
const NUMBER_KEYS: Array[String] = ["done", "left_sec"]
## Protocol limits.
const MAX_ROWS: int = 256
const TEXT_MAX_LENGTH: int = IntentValidator.ENTITY_ID_MAX_LENGTH

## player_id -> its row plus "at_msec", when it arrived.
var _works: Dictionary[String, Dictionary] = {}


## Replaces everything with the module's join fragment {schema_version,
## players: [rows]}. An invalid fragment leaves nobody at work.
func apply_join(fragment: Dictionary, now_msec: int = Time.get_ticks_msec()) -> bool:
	for player_id: String in _works.keys():
		remove_player(player_id)
	if fragment.size() != 2 or typeof(fragment.get("schema_version")) != TYPE_INT or int(fragment["schema_version"]) != SCHEMA_VERSION or typeof(fragment.get("players")) != TYPE_ARRAY:
		return _reject("join_fragment")
	return apply_rows(fragment["players"] as Array, now_msec) == (fragment["players"] as Array).size()


## Applies a batch of rows, each validated on its own. Returns how many were
## accepted.
func apply_rows(rows: Array, now_msec: int = Time.get_ticks_msec()) -> int:
	if rows.size() > MAX_ROWS:
		_reject("rows_size")
		return 0
	var accepted: int = 0
	for value: Variant in rows:
		if not is_valid_row(value):
			_reject("row")
			continue
		accepted += 1
		var row: Dictionary = (value as Dictionary).duplicate()
		var player_id: String = row["player_id"]
		var was_making: String = recipe_of(player_id)
		if str(row["recipe_id"]).is_empty():
			remove_player(player_id)
			if not was_making.is_empty():
				crafting_ended.emit(player_id, was_making, str(row["reason"]))
			continue
		row["at_msec"] = now_msec
		_works[player_id] = row
		crafting_changed.emit(player_id)
	return accepted


func remove_player(player_id: String) -> void:
	if _works.erase(player_id):
		crafting_changed.emit(player_id)


## What a player is making, "" = nothing.
func recipe_of(player_id: String) -> String:
	return str(_works.get(player_id, {}).get("recipe_id", ""))


## The fire or workbench it works at (a structure this client may not know),
## "" = none.
func place_of(player_id: String) -> String:
	return str(_works.get(player_id, {}).get("place_id", ""))


## How far the work is now, 0..1.
func share_of(player_id: String, now_msec: int = Time.get_ticks_msec()) -> float:
	var row: Dictionary = _works.get(player_id, {})
	if row.is_empty():
		return 0.0
	var passed_sec: float = float(now_msec - int(row["at_msec"])) / 1000.0
	return lerpf(float(row["done"]), 1.0, clampf(passed_sec / maxf(float(row["left_sec"]), 0.001), 0.0, 1.0))


## True when `value` is a row as CraftingService makes it.
static func is_valid_row(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var row: Dictionary = value
	if row.size() != TEXT_KEYS.size() + NUMBER_KEYS.size() or not row.has_all(TEXT_KEYS + NUMBER_KEYS):
		return false
	for key: String in TEXT_KEYS:
		if typeof(row[key]) != TYPE_STRING or str(row[key]).length() > TEXT_MAX_LENGTH:
			return false
	for key: String in NUMBER_KEYS:
		if typeof(row[key]) != TYPE_FLOAT or not is_finite(float(row[key])) or float(row[key]) < 0.0:
			return false
	# A work that goes on has no reason, one that ended has one.
	return not str(row["player_id"]).is_empty() and str(row["recipe_id"]).is_empty() != str(row["reason"]).is_empty() and float(row["done"]) <= 1.0


func _reject(kind: String) -> bool:
	GameLogger.warning("crafting_net", "invalid crafting payload ignored", {"kind": kind, "operation": "apply_payload"})
	return false
