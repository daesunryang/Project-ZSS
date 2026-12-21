class_name ZombieState
extends RefCounted
## Server-side state of one zombie (docs/02 §6.1). Plain data, saved in
## world_state.json `systems.zombie.zombies[]`. Other systems treat it as
## read-only; all changes go through ZombieService.
## Every timestamp here is action time (WorldClock.action_time_sec, real
## seconds, docs/09 §14.16). Saves written before P2-T1 stored them in the
## single real-time world clock; the world migration starts the action clock
## at that value, so they keep their meaning.

enum State { IDLE, INVESTIGATE, CHASE, ATTACK, SEARCH, DORMANT, DEAD, RISING }

## Save/network names, indexed by State.
##   idle        waiting / wandering around the home point
##   investigate walking to a heard noise (or to whoever hit it)
##   chase       pursuing a previously detected target
##   attack      in range of a visible target
##   search      looking around the last known position
##   dormant     inactive (field only; nothing enters it yet, docs/15 P2-29)
##   dead        corpse waiting for removal
##   rising      was a person and is getting up until state_until; does nothing
const STATE_NAMES: PackedStringArray = ["idle", "investigate", "chase", "attack", "search", "dormant", "dead", "rising"]
const ZOMBIE_ID_PATTERN: String = "^zombie_[0-9]+$"
const NO_TIME: float = -1.0

var zombie_id: String = ""
## F-2: ZombieTypeDefinition.type_id. Saves without it are normal zombies.
var type_id: String = ZombieTypeDefinition.NORMAL_ID
## Optional inherited cosmetics. Never a source identity.
var look: Dictionary = {}
var position: Vector3 = Vector3.ZERO
## Facing around Y, radians (ZombiePerception yaw convention).
var yaw: float = 0.0
var state: State = State.IDLE
var health: float = 0.0
## Centre of idle wandering.
var home_position: Vector3 = Vector3.ZERO
## Player being chased/attacked ("" = none).
var target_player_id: String = ""
## Whether the target was seen at the last AI decision. A false value does
## not end CHASE while the live target stays within the pursuit distance.
var target_visible: bool = false
## Last known target position, heard noise position or search centre.
var focus_position: Vector3 = Vector3.ZERO
## Current wander/search waypoint (valid while has_move_target).
var has_move_target: bool = false
var move_target: Vector3 = Vector3.ZERO
## Action time when investigate/search gives up, or rising is over.
var state_until: float = 0.0
## Action time of the earliest next attack.
var attack_ready_at: float = 0.0
## Action time of the earliest next wander step.
var next_wander_at: float = 0.0
## Newest noise event time (action time) already reacted to (NoiseService
## `since_time`).
var last_noise_time: float = NO_TIME
## Action time of death (NO_TIME while alive).
var died_at: float = NO_TIME
## Attacker to notice at the next AI decision ("" = none).
var alerted_by: String = ""
## Deterministic per-zombie RNG (wander, search, attack rolls). State saved.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## corpse-loot: the detached inventory (InventoryService) of what a person
## who turned still carries ("" = nothing). ZombieService saves its items
## with the zombie; when it dies they go into its body.
var inventory_id: String = ""
## corpse-loot (docs/15 CL-07): a player's body that got up hands over its
## starting look and worn items ({look, worn}, ContainerInstance keys), so
## the zombie's own body can lose a worn piece that is taken out. {} = none.
## Never changes how the living zombie looks.
var worn_look: Dictionary = {}


func is_alive() -> bool:
	return state != State.DEAD


static func state_name(value: State) -> String:
	return STATE_NAMES[value]


## `inventory_id` is written only when the zombie carries something (a save
## before corpse-loot has no such key).
func to_dict() -> Dictionary:
	var data: Dictionary = _fields()
	if not inventory_id.is_empty():
		data["inventory_id"] = inventory_id
	if not worn_look.is_empty():
		data["worn_look"] = worn_look.duplicate(true)
	return data


func _fields() -> Dictionary:
	return {
		"zombie_id": zombie_id,
		"type_id": type_id,
		"look": look.duplicate(true),
		"position": _vector_to_array(position),
		"yaw": yaw,
		"state": STATE_NAMES[state],
		"health": health,
		"home_position": _vector_to_array(home_position),
		"target_player_id": target_player_id,
		"target_visible": target_visible,
		"focus_position": _vector_to_array(focus_position),
		"has_move_target": has_move_target,
		"move_target": _vector_to_array(move_target),
		"state_until": state_until,
		"attack_ready_at": attack_ready_at,
		"next_wander_at": next_wander_at,
		"last_noise_time": last_noise_time,
		"died_at": died_at,
		"alerted_by": alerted_by,
		# 64-bit values are stored as strings: JSON numbers would lose precision.
		"rng_seed": str(rng.seed),
		"rng_state": str(rng.state),
	}


## Returns null when `data` is malformed. `max_health` bounds the health.
static func from_dict(data: Dictionary, max_health: float, catalog: AppearanceCatalog = null) -> ZombieState:
	var id: Variant = data.get("zombie_id", null)
	if typeof(id) != TYPE_STRING or RegEx.create_from_string(ZOMBIE_ID_PATTERN).search(str(id)) == null:
		return null
	var state_index: int = STATE_NAMES.find(str(data.get("state", "")))
	if state_index < 0:
		return null
	var zombie: ZombieState = ZombieState.new()
	zombie.zombie_id = str(id)
	var type_value: Variant = data.get("type_id", ZombieTypeDefinition.NORMAL_ID)
	if typeof(type_value) != TYPE_STRING or RegEx.create_from_string(ZombieTypeDefinition.ID_PATTERN).search(str(type_value)) == null:
		return null
	zombie.type_id = str(type_value)
	zombie.state = state_index as State
	for key: String in ["position", "home_position", "focus_position", "move_target"]:
		var vector: Variant = vector_from_array(data.get(key, null))
		if vector == null:
			return null
		zombie.set(key, vector)
	for key: String in ["yaw", "health", "state_until", "attack_ready_at", "next_wander_at", "last_noise_time", "died_at"]:
		var number: Variant = data.get(key, null)
		if not _is_number(number) or not is_finite(float(number)):
			return null
		zombie.set(key, float(number))
	if zombie.health < 0.0 or zombie.health > max_health:
		return null
	if (zombie.state == State.DEAD) != (zombie.health <= 0.0):
		return null
	for key: String in ["target_visible", "has_move_target"]:
		if typeof(data.get(key, null)) != TYPE_BOOL:
			return null
		zombie.set(key, bool(data[key]))
	for key: String in ["target_player_id", "alerted_by"]:
		if typeof(data.get(key, null)) != TYPE_STRING:
			return null
		zombie.set(key, str(data[key]))
	var seed_text: String = str(data.get("rng_seed", ""))
	var state_text: String = str(data.get("rng_state", ""))
	if not seed_text.is_valid_int() or not state_text.is_valid_int():
		return null
	zombie.rng.seed = seed_text.to_int()
	zombie.rng.state = state_text.to_int()
	var carried: Variant = data.get("inventory_id", "")
	if typeof(carried) != TYPE_STRING or str(carried).length() > 64:
		return null
	zombie.inventory_id = str(carried)
	var worn_look: Variant = data.get("worn_look", {})
	if typeof(worn_look) != TYPE_DICTIONARY or not ContainerInstance.is_valid_worn_look(worn_look):
		return null
	zombie.worn_look = (worn_look as Dictionary).duplicate(true)
	zombie.look =ZombieLook.restore(data.get("look", {}), zombie.zombie_id, catalog)
	return zombie


static func _vector_to_array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


## Vector3 for a saved [x, y, z] array, or null.
static func vector_from_array(value: Variant) -> Variant:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
		return null
	for component: Variant in (value as Array):
		if not _is_number(component) or not is_finite(float(component)):
			return null
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
