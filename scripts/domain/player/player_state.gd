class_name PlayerState
extends RefCounted
## Persistent player state (docs/14 §3 PlayerState, Phase 1 subset).
##
## Phase 1 fields only: identity, position, facing, inventory. health /
## injuries / needs / infection / shelter_membership arrive in Phase 2+.
## `peer_id` is runtime connection info and is never saved.

## v2 (Phase 2): the player file may carry "systems" fragments written by
## ServerWorld; PlayerState itself ignores that key.
## v3 (P2-T4): adds "character_generation".
## v4 (P2-T9): adds "character" (name and appearance; null = none yet).
## v5: remaps retired hair styles, leaving new slots to profile restoration.
const SCHEMA_VERSION: int = 5
const PLAYER_ID_PATTERN: String = "^player_[0-9]+$"
## Generation of a player's first character.
const FIRST_CHARACTER_GENERATION: int = 1
const KEY_CHARACTER_GENERATION: String = "character_generation"
const KEY_CHARACTER: String = "character"

var player_id: String = ""
## PROVISIONAL client-chosen identity key used to find the same player on
## reconnect (no authentication yet, docs/15 P1-1).
var player_key: String = ""
var position: Vector3 = Vector3.ZERO
## Facing around the Y axis, radians.
var yaw: float = 0.0
var inventory_id: String = ""
## Which character of this player this is (docs/00 ADR-007, permanent death):
## 1 for the first one, +1 every time a new character starts after a death.
## `player_id` is the connection identity and stays the same; the pair
## (player_id, character_generation) names one character. PROVISIONAL
## (docs/15 P2-128): the minimum needed so later systems (NPC relationships)
## can attach to a character instead of a player.
var character_generation: int = FIRST_CHARACTER_GENERATION
## The name and appearance of the player's current character (docs/00
## ADR-015, docs/09 §14.24), or null while the player has not created its
## first character. Without a character a connected player is not in the
## world (ServerWorld.is_online is false). A dead character stays here until
## the next one is created; then `character_generation` goes up. Null is only
## possible at generation 1.
var character: CharacterProfile = null
## Real-time (UTC unix seconds) of the last save. Not world time (docs/14 §2).
var last_saved_at_utc: int = 0


## True once the player has created a character (alive or dead).
func has_character() -> bool:
	return character != null


func to_dict() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"player_id": player_id,
		"player_key": player_key,
		"position": [position.x, position.y, position.z],
		"yaw": yaw,
		"inventory_id": inventory_id,
		KEY_CHARACTER_GENERATION: character_generation,
		KEY_CHARACTER: character.to_dict() if character != null else null,
		"last_saved_at_utc": last_saved_at_utc,
	}


## Returns null (and logs) when `data` is malformed.
static func from_dict(data: Dictionary) -> PlayerState:
	var errors: PackedStringArray = validate_dict(data)
	if not errors.is_empty():
		GameLogger.error("player", "invalid player data", {"player_id": str(data.get("player_id", "")), "errors": "; ".join(errors), "operation": "player_from_dict"})
		return null
	var state: PlayerState = PlayerState.new()
	state.player_id = str(data["player_id"])
	state.player_key = str(data["player_key"])
	var p: Array = data["position"]
	state.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	state.yaw = float(data["yaw"])
	state.inventory_id = str(data["inventory_id"])
	state.character_generation = int(data[KEY_CHARACTER_GENERATION])
	state.character = CharacterProfile.from_dict(data[KEY_CHARACTER]) if data[KEY_CHARACTER] != null else null
	state.last_saved_at_utc = int(data.get("last_saved_at_utc", 0))
	return state


static func validate_dict(data: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	for key: String in ["schema_version", "player_id", "player_key", "position", "yaw", "inventory_id", KEY_CHARACTER_GENERATION, KEY_CHARACTER]:
		if not data.has(key):
			errors.append("missing " + key)
	if not errors.is_empty():
		return errors
	if not ItemInstance.is_integer_value(data["schema_version"]) or int(data["schema_version"]) != SCHEMA_VERSION:
		errors.append("unsupported schema_version")
	if typeof(data["player_id"]) != TYPE_STRING or not is_valid_player_id(str(data["player_id"])):
		errors.append("invalid player_id")
	if typeof(data["player_key"]) != TYPE_STRING or str(data["player_key"]).is_empty():
		errors.append("invalid player_key")
	var p: Variant = data["position"]
	if typeof(p) != TYPE_ARRAY or (p as Array).size() != 3:
		errors.append("position must be [x, y, z]")
	else:
		for component: Variant in (p as Array):
			if not (typeof(component) == TYPE_FLOAT or typeof(component) == TYPE_INT) or not is_finite(float(component)):
				errors.append("position components must be finite numbers")
				break
	if not (typeof(data["yaw"]) == TYPE_FLOAT or typeof(data["yaw"]) == TYPE_INT) or not is_finite(float(data["yaw"])):
		errors.append("yaw must be a finite number")
	if typeof(data["inventory_id"]) != TYPE_STRING or str(data["inventory_id"]).is_empty():
		errors.append("invalid inventory_id")
	var generation: Variant = data[KEY_CHARACTER_GENERATION]
	if not ItemInstance.is_integer_value(generation) or int(generation) < FIRST_CHARACTER_GENERATION:
		errors.append("character_generation must be an integer >= %d" % FIRST_CHARACTER_GENERATION)
	if data[KEY_CHARACTER] == null:
		# Only the first character can still be missing: a later generation
		# exists because an earlier character died.
		if ItemInstance.is_integer_value(generation) and int(generation) > FIRST_CHARACTER_GENERATION:
			errors.append("a player without a character must be at generation %d" % FIRST_CHARACTER_GENERATION)
	else:
		errors.append_array(CharacterProfile.validate_dict(data[KEY_CHARACTER]))
	return errors


static func is_valid_player_id(id: String) -> bool:
	return RegEx.create_from_string(PLAYER_ID_PATTERN).search(id) != null
