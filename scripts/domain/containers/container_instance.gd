class_name ContainerInstance
extends RefCounted
## Runtime state of one container standing in the world (P3-3, docs/09
## §15.3, docs/14 §3 "ContainerInstance"). Its items are not stored here: they
## are ItemInstances of the world's InventoryService, carried in the
## inventory `inventory_id` (a detached inventory, which leaves memory and
## comes back together with this container). Serialized with `to_dict()` /
## `from_dict()`; no Node or Resource references.

const ENTITY_KIND: String = "container"

const KEY_CONTAINER_ID: String = "container_id"
const KEY_DEFINITION_ID: String = "definition_id"
const KEY_CELL_ID: String = "cell_id"
const KEY_POSITION: String = "position"
const KEY_INVENTORY_ID: String = "inventory_id"
const KEY_SLOT_COUNT: String = "slot_count"
const KEY_LOOT_TABLE_ID: String = "loot_table_id"
const KEY_SEARCHED: String = "searched"
const KEY_SOURCE_KEY: String = "source_key"
const KEY_CREATED_AT: String = "created_at"
const KEY_LOOT_SEED: String = "loot_seed"
const KEY_STRUCTURE_ID: String = "structure_id"
## Body containers (corpse-loot, docs/09 §15.3.6). Optional keys: a save
## written before them has neither (an ordinary container).
const KEY_BODY: String = "body"
const KEY_REMOVE_AT: String = "remove_at"
## Optional key too: a save written before the lock has it not (unlocked).
const KEY_LOCKED: String = "locked"
## Keys of `body`.
const BODY_KIND: String = "kind"
const BODY_OWNER_ID: String = "owner_id"
const BODY_YAW: String = "yaw"
## Player bodies only: the starting look (SurvivorLook, {} = 13 slots only),
## what was worn over it ({slot: [item_instance_id, option]}), the visible
## wear (SurvivorGrooming) and the 13-slot appearance selection.
const BODY_LOOK: String = "look"
const BODY_WORN: String = "worn"
const BODY_WEAR: String = "wear"
const BODY_APPEARANCE: String = "appearance"
const BODY_KIND_PLAYER: String = "player"
const BODY_KIND_NPC: String = "npc"
const BODY_KIND_ZOMBIE: String = "zombie"
const BODY_KINDS: PackedStringArray = [BODY_KIND_PLAYER, BODY_KIND_NPC, BODY_KIND_ZOMBIE]
## remove_at of a container that nothing removes by time.
const NO_REMOVE_TIME: float = -1.0
const CONTAINER_ID_PATTERN: String = "^container_[0-9]+$"
## Largest loot seed a save can carry exactly: saves are JSON, whose numbers
## are doubles (2^53 - 1).
const MAX_LOOT_SEED: int = 9007199254740991

## Stable id, unique in the world and never reused: `container_<number>`.
var container_id: String = ""
## ContainerDefinition.definition_id.
var definition_id: String = ""
## The world cell of `position` (decided again from the position when the
## container is restored).
var cell_id: String = ""
var position: Vector3 = Vector3.ZERO
## The inventory of the InventoryService that holds the content.
var inventory_id: String = ""
## Number of stacks it holds (the definition's value when it was created).
var slot_count: int = 1
## The table its loot is rolled from at the first search ("" = none).
var loot_table_id: String = ""
## true once the loot was rolled (or there never was any to roll). It never
## becomes false again: a container is filled at most once.
var searched: bool = false
## What placed it: map content uses "<map>/<building>/<index>" and a built
## storage box uses "structure/<structure id>"; "" for an unkeyed server
## rule. At most one container per key exists.
var source_key: String = ""
## Calendar world time at which it was created.
var created_at: float = 0.0
## The world's loot seed when the container was created
## (ContainerSettings.loot_seed). Its loot is rolled from this seed and its
## id (LootRoller.seed_for), so changing the setting later never changes what
## a container that exists already holds. 0..MAX_LOOT_SEED.
var loot_seed: int = 0
## Backlink to the structure whose lifecycle owns this container. Empty for
## seeded / map containers.
var structure_id: String = ""
## {} for an ordinary container. A body (the dead body of a player, an NPC
## or a zombie): {kind, owner_id, yaw} and, for a player, the BODY_LOOK /
## BODY_WORN / BODY_WEAR / BODY_APPEARANCE keys. Nobody can put into a body.
var body: Dictionary = {}
## Action time at which ContainerService removes it with whatever is left
## inside; NO_REMOVE_TIME = only its owner removes it (a zombie corpse, an
## NPC body) or nothing does.
var remove_at: float = NO_REMOVE_TIME
## Only the player who built the box opens it (ContainerService.try_set_lock).
var locked: bool = false


func is_body() -> bool:
	return not body.is_empty()


func to_dict() -> Dictionary:
	return {
		KEY_CONTAINER_ID: container_id,
		KEY_DEFINITION_ID: definition_id,
		KEY_CELL_ID: cell_id,
		KEY_POSITION: [position.x, position.y, position.z],
		KEY_INVENTORY_ID: inventory_id,
		KEY_SLOT_COUNT: slot_count,
		KEY_LOOT_TABLE_ID: loot_table_id,
		KEY_SEARCHED: searched,
		KEY_SOURCE_KEY: source_key,
		KEY_CREATED_AT: created_at,
		KEY_LOOT_SEED: loot_seed,
		KEY_STRUCTURE_ID: structure_id,
		KEY_BODY: body.duplicate(true),
		KEY_REMOVE_AT: remove_at,
		KEY_LOCKED: locked,
	}


## Builds an instance from saved data. Returns null when the data is
## malformed (the shape only: whether the definition exists and the content
## fits is checked by ContainerService).
static func from_dict(data: Dictionary) -> ContainerInstance:
	for key: String in [KEY_CONTAINER_ID, KEY_DEFINITION_ID, KEY_INVENTORY_ID, KEY_LOOT_TABLE_ID, KEY_SOURCE_KEY]:
		if typeof(data.get(key, null)) != TYPE_STRING:
			return null
	if str(data[KEY_CONTAINER_ID]).is_empty() or str(data[KEY_INVENTORY_ID]).is_empty():
		return null
	if not ItemInstance.is_valid_definition_id(str(data[KEY_DEFINITION_ID])):
		return null
	var linked_structure: Variant = data.get(KEY_STRUCTURE_ID, "")
	if typeof(linked_structure) != TYPE_STRING or (not str(linked_structure).is_empty() and not StructureInstance.is_valid_structure_id(str(linked_structure))):
		return null
	var raw_position: Variant = data.get(KEY_POSITION, null)
	if typeof(raw_position) != TYPE_ARRAY or (raw_position as Array).size() != 3:
		return null
	for component: Variant in (raw_position as Array):
		if not _is_number(component) or not is_finite(float(component)):
			return null
	if not ItemInstance.is_integer_value(data.get(KEY_SLOT_COUNT, null)) or int(data[KEY_SLOT_COUNT]) < 1:
		return null
	if typeof(data.get(KEY_SEARCHED, null)) != TYPE_BOOL:
		return null
	if not _is_number(data.get(KEY_CREATED_AT, null)) or not is_finite(float(data[KEY_CREATED_AT])):
		return null
	if not ItemInstance.is_integer_value(data.get(KEY_LOOT_SEED, null)) or not is_valid_loot_seed(int(data[KEY_LOOT_SEED])):
		return null
	var saved_body: Variant = data.get(KEY_BODY, {})
	if typeof(saved_body) != TYPE_DICTIONARY or not is_valid_body(saved_body as Dictionary):
		return null
	var saved_remove_at: Variant = data.get(KEY_REMOVE_AT, NO_REMOVE_TIME)
	if not _is_number(saved_remove_at) or not is_finite(float(saved_remove_at)):
		return null
	if typeof(data.get(KEY_LOCKED, false)) != TYPE_BOOL:
		return null
	var container: ContainerInstance = ContainerInstance.new()
	container.container_id = str(data[KEY_CONTAINER_ID])
	container.definition_id = str(data[KEY_DEFINITION_ID])
	container.cell_id = str(data.get(KEY_CELL_ID, ""))
	container.position = Vector3(float(raw_position[0]), float(raw_position[1]), float(raw_position[2]))
	container.inventory_id = str(data[KEY_INVENTORY_ID])
	container.slot_count = int(data[KEY_SLOT_COUNT])
	container.loot_table_id = str(data[KEY_LOOT_TABLE_ID])
	container.searched = bool(data[KEY_SEARCHED])
	container.source_key = str(data[KEY_SOURCE_KEY])
	container.created_at = float(data[KEY_CREATED_AT])
	container.loot_seed = int(data[KEY_LOOT_SEED])
	container.structure_id = str(linked_structure)
	container.body = (saved_body as Dictionary).duplicate(true)
	container.remove_at = float(saved_remove_at)
	container.locked = bool(data.get(KEY_LOCKED, false))
	return container


## True for {} (no body) and for a body of a known kind with an owner id
## and a finite yaw; the player keys, when present, are dictionaries (their
## content is checked where it is drawn: a look that no longer fits today's
## data is simply not composed).
static func is_valid_body(value: Dictionary) -> bool:
	if value.is_empty():
		return true
	if typeof(value.get(BODY_KIND, null)) != TYPE_STRING or not BODY_KINDS.has(str(value[BODY_KIND])):
		return false
	if typeof(value.get(BODY_OWNER_ID, null)) != TYPE_STRING or str(value[BODY_OWNER_ID]).is_empty():
		return false
	if not _is_number(value.get(BODY_YAW, null)) or not is_finite(float(value[BODY_YAW])):
		return false
	for key: String in [BODY_LOOK, BODY_WORN, BODY_WEAR, BODY_APPEARANCE]:
		if value.has(key) and typeof(value[key]) != TYPE_DICTIONARY:
			return false
	return true


## True for {} and for {look, worn} (both dictionaries): what a player body
## hands to its zombie and the zombie's body takes back (ZombieState.worn_look).
static func is_valid_worn_look(value: Dictionary) -> bool:
	if value.is_empty():
		return true
	return value.size() == 2 and typeof(value.get(BODY_LOOK, null)) == TYPE_DICTIONARY and typeof(value.get(BODY_WORN, null)) == TYPE_DICTIONARY


## Compiled once (F-37; see ItemInstance.is_valid_definition_id).
static var _container_id_regex: RegEx = RegEx.create_from_string(CONTAINER_ID_PATTERN)


static func is_valid_container_id(value: String) -> bool:
	return _container_id_regex.search(value) != null


## True when `value` can be a loot seed: a save carries it exactly.
static func is_valid_loot_seed(value: int) -> bool:
	return value >= 0 and value <= MAX_LOOT_SEED


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
