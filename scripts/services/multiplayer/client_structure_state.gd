class_name ClientStructureState
extends RefCounted
## Client-side mirror of the server's structures (P3-4a, docs/09 §15.4) and
## of their construction (P3-5, docs/09 §15.5). Pure data: never
## authoritative, never sent back to the server. Owned by StructureNetModule
## (`module.client_state`); a presentation ticket (P3-4b) reads it. It has
## no send / RPC API.
##
## Read surface:
##   structures / structure_ids() / has_structure(id) / get_structure(id) /
##   structure_count()
##     structure_id -> {definition_id: String, tile: Vector2i,
##     rotation: int (quarter turns 0..3, StructureGrid), state: String
##     (StructureInstance.STATE_NAMES), door_open: bool,
##     health_fraction: float 0..1, progress: float 0..1 (share of the work
##     done), delivered: {item definition id: units put into it},
##     required: {item definition id: units it needs}, fuel: units of fuel
##     that still burn (a campfire; 0 = out)}, in the order they arrived. A
##     garden bed or a rain barrel also has crop: crop id ("" = nothing
##     grows), growth: 0..100 and water: units in it
##   slot_of(id), slots_of(id), structure_id_at(slot): the building-grid slot
##     a structure takes (a bed: two), and what stands in a slot
##   anchor_of(id, grid): the middle of a structure (StructureGrid.anchor_of)
##   workers / work_of(player_id) / workers_of(structure_id): who is working
##     on which structure right now (player_id -> structure_id)
##   food_of(player_id): the raw food it has over a fire right now
##   signals changed, structure_added(id), structure_changed(id),
##     structure_removed(id), work_changed(player_id, structure_id, working,
##     reason)
##
## Sources: the module's join fragment, then rows (a structure was added,
## or changed: one message for both, the mirror tells them apart by the id),
## removals and work changes, all on the reliable ordered channel, so the
## mirror follows the server's order. A row for a known id replaces its
## entry; a removal of an unknown id is ignored (counted, not an error), and
## so is a "stopped working" for a player the mirror does not have at that
## structure. A structure that is removed takes its workers with it.
##
## Wire format. One structure is a row, an Array of ROW_SIZE values (a piece
## that holds water: GARDEN_ROW_SIZE):
##   [structure_id: String, definition_id: String, x: int, z: int,
##    rotation: int, state: String, door_open: bool, health_fraction: float,
##    progress: float, delivered: Dictionary, required: Dictionary,
##    fuel: int] + [crop: String, growth: int, water: int]
## `required` maps item definition ids to units (1..StructureDefinition.
## MAX_COST_QUANTITY, at most MAX_COST_KINDS kinds); `delivered` is a part
## of it (the same kinds or fewer, never more units). `fuel` is 0..the
## definition's fuel_capacity, `water` 0..its water_capacity.
## Join fragment: {schema_version: 4, structures: [row, ...],
## workers: [[player_id, structure_id, food], ...]}; {} = the server has no
## building system. `food` is the item definition id of what a cook has
## over the fire, "" for any other work.
## Every payload is validated before anything changes; malformed input is
## counted, logged and leaves the mirror as it was.

signal changed
signal structure_added(structure_id: String)
signal structure_changed(structure_id: String)
signal structure_removed(structure_id: String)
## A player started (`working` true, `reason` "") or stopped working on a
## structure (`reason`: BuildingService stop reasons, e.g. "stopped",
## "too_far", "materials_missing", "work_finished"). A cook that goes on
## with another food starts again without a stop.
signal work_changed(player_id: String, structure_id: String, working: bool, reason: String)

## Join fragment format (2 since P3-5: longer rows, `workers`; 3: `fuel`;
## 4: the food of a worker).
const SCHEMA_VERSION: int = 4
const KEY_SCHEMA_VERSION: String = "schema_version"
const KEY_STRUCTURES: String = "structures"
const KEY_WORKERS: String = "workers"
## Mirror entry keys.
const KEY_DEFINITION_ID: String = "definition_id"
const KEY_TILE: String = "tile"
const KEY_ROTATION: String = "rotation"
const KEY_STATE: String = "state"
const KEY_DOOR_OPEN: String = "door_open"
const KEY_HEALTH_FRACTION: String = "health_fraction"
const KEY_PROGRESS: String = "progress"
const KEY_DELIVERED: String = "delivered"
const KEY_REQUIRED: String = "required"
const KEY_FUEL: String = "fuel"
const KEY_CROP: String = "crop"
const KEY_GROWTH: String = "growth"
const KEY_WATER: String = "water"
## Row layout.
const ROW_SIZE: int = 12
const GARDEN_ROW_SIZE: int = 15
const ROW_ID: int = 0
const ROW_DEFINITION: int = 1
const ROW_X: int = 2
const ROW_Z: int = 3
const ROW_ROTATION: int = 4
const ROW_STATE: int = 5
const ROW_DOOR_OPEN: int = 6
const ROW_HEALTH: int = 7
const ROW_PROGRESS: int = 8
const ROW_DELIVERED: int = 9
const ROW_REQUIRED: int = 10
const ROW_FUEL: int = 11
const ROW_CROP: int = 12
const ROW_GROWTH: int = 13
const ROW_WATER: int = 14
## A worker entry of the join fragment: [player_id, structure_id, food].
const WORKER_ROW_SIZE: int = 3
## Workers a join fragment may list.
const MAX_WORKER_ROWS: int = 4096
## Longest reason code accepted in a work change.
const REASON_MAX_LENGTH: int = 64
## The reason the mirror gives when a removed structure took a worker with
## it before the server's own "stopped" arrived.
const REASON_STRUCTURE_REMOVED: String = "structure_removed"
## Protocol limits: rows / removed ids in one message.
const MAX_ROWS_PER_MESSAGE: int = 256
const MAX_IDS_PER_MESSAGE: int = 256
## Defensive bound for server-generated ids.
const MAX_ID_LENGTH: int = 64

## structure_id -> mirror entry (see the header). Observation, never
## authority.
var structures: Dictionary[String, Dictionary] = {}
## Diagnostics: payloads / rows that failed validation; removals of ids the
## mirror did not have.
var rejected_payload_count: int = 0
var unknown_removal_count: int = 0
## player_id -> structure_id it is working on. Observation, never authority.
var workers: Dictionary[String, String] = {}
## player_id -> what it has over a fire; only those of `workers` who cook.
var _foods: Dictionary[String, String] = {}
## Diagnostics: "stopped working" messages for a player the mirror did not
## have at that structure.
var unknown_work_stop_count: int = 0

var _settings: StructureNetSettings
var _catalog: StructureCatalog
## StructureGrid.slot_key -> structure_id.
var _slots: Dictionary[int, String] = {}


func _init(settings: StructureNetSettings = null, catalog: StructureCatalog = null) -> void:
	_settings = settings if settings != null else StructureNetSettings.new()
	_catalog = catalog if catalog != null else StructureCatalog.new()


# ------------------------------------------------------------ read surface

func has_structure(structure_id: String) -> bool:
	return structures.has(structure_id)


## Mirror entry of one structure ({} if unknown). Do not mutate.
func get_structure(structure_id: String) -> Dictionary:
	return structures.get(structure_id, {})


## Mirrored structure ids in the order they arrived.
func structure_ids() -> PackedStringArray:
	return PackedStringArray(structures.keys())


func structure_count() -> int:
	return structures.size()


## The building-grid slot of a mirrored structure (Vector3i.ZERO if unknown).
func slot_of(structure_id: String) -> Vector3i:
	var entry: Dictionary = structures.get(structure_id, {})
	return _slot_of_entry(entry) if not entry.is_empty() else Vector3i.ZERO


## Every slot it takes, its own first ([] if unknown).
func slots_of(structure_id: String) -> Array[Vector3i]:
	var entry: Dictionary = structures.get(structure_id, {})
	return _slots_of_entry(entry) if not entry.is_empty() else ([] as Array[Vector3i])


## The middle of a mirrored structure, on the ground (Vector3.ZERO if unknown).
func anchor_of(structure_id: String, grid: StructureGrid) -> Vector3:
	var slots: Array[Vector3i] = slots_of(structure_id)
	return (grid.slot_anchor(slots[0]) + grid.slot_anchor(slots[-1])) * 0.5 if not slots.is_empty() else Vector3.ZERO


## Id of the mirrored structure in a slot, "" when the mirror has none there.
func structure_id_at(slot: Vector3i) -> String:
	return _slots.get(StructureGrid.slot_key(slot), "")


## The structure a player is working on, "" when it is not working.
func work_of(player_id: String) -> String:
	return workers.get(player_id, "")


## The raw food a player has over a fire (item definition id), "" when it
## does not cook.
func food_of(player_id: String) -> String:
	return _foods.get(player_id, "")


## The players working on a structure, in the order the mirror learned it.
func workers_of(structure_id: String) -> PackedStringArray:
	var result: PackedStringArray = []
	for player_id: String in workers:
		if workers[player_id] == structure_id:
			result.append(player_id)
	return result


# ------------------------------------------------------------ apply

## Replaces the mirror with the join fragment. An invalid fragment is
## refused as a whole and leaves the mirror empty. Returns true when the
## fragment was applied.
func apply_join(fragment: Dictionary) -> bool:
	var had_any: bool = not structures.is_empty() or not workers.is_empty()
	structures = {}
	workers = {}
	_foods = {}
	_slots = {}
	if fragment.is_empty():
		if had_any:
			changed.emit()
		return true
	if fragment.size() != 3 or not fragment.has(KEY_SCHEMA_VERSION) or not fragment.has(KEY_STRUCTURES) or not fragment.has(KEY_WORKERS):
		return _reject("join_fragment")
	if typeof(fragment[KEY_SCHEMA_VERSION]) != TYPE_INT or int(fragment[KEY_SCHEMA_VERSION]) != SCHEMA_VERSION:
		return _reject("join_schema")
	if typeof(fragment[KEY_STRUCTURES]) != TYPE_ARRAY or (fragment[KEY_STRUCTURES] as Array).size() > _settings.max_mirror_structures:
		return _reject("join_structures")
	var loaded: Dictionary[String, Dictionary] = {}
	for value: Variant in fragment[KEY_STRUCTURES] as Array:
		if not is_valid_row(value) or loaded.has(str((value as Array)[ROW_ID])):
			return _reject("join_row")
		loaded[str((value as Array)[ROW_ID])] = _entry_of(value as Array)
	if typeof(fragment[KEY_WORKERS]) != TYPE_ARRAY or (fragment[KEY_WORKERS] as Array).size() > MAX_WORKER_ROWS:
		return _reject("join_workers")
	var working: Dictionary[String, String] = {}
	var foods: Dictionary[String, String] = {}
	for value: Variant in fragment[KEY_WORKERS] as Array:
		if typeof(value) != TYPE_ARRAY or (value as Array).size() != WORKER_ROW_SIZE or not _is_valid_player_id((value as Array)[0]) or typeof((value as Array)[1]) != TYPE_STRING or not is_valid_food((value as Array)[2]):
			return _reject("join_worker")
		# Somebody works on a structure of the fragment, on one at a time.
		if working.has(str((value as Array)[0])) or not loaded.has(str((value as Array)[1])):
			return _reject("join_worker")
		working[str((value as Array)[0])] = str((value as Array)[1])
		if not str((value as Array)[2]).is_empty():
			foods[str((value as Array)[0])] = str((value as Array)[2])
	structures = loaded
	workers = working
	_foods = foods
	for structure_id: String in structures:
		_take_slots(structure_id)
	changed.emit()
	for structure_id: String in structures:
		structure_added.emit(structure_id)
	return true


## Applies one message of rows (structures that were added or changed).
## Each row is validated on its own; returns the number applied.
func apply_rows(rows: Variant) -> int:
	if typeof(rows) != TYPE_ARRAY or (rows as Array).size() > MAX_ROWS_PER_MESSAGE:
		_reject("rows")
		return 0
	var applied: int = 0
	for value: Variant in rows as Array:
		if not is_valid_row(value):
			_reject("row")
			continue
		var row: Array = value
		var structure_id: String = row[ROW_ID]
		var known: bool = structures.has(structure_id)
		if not known and structures.size() >= _settings.max_mirror_structures:
			_reject("mirror_full")
			continue
		if known:
			_free_slots(structure_id)
		structures[structure_id] = _entry_of(row)
		_take_slots(structure_id)
		applied += 1
		if known:
			structure_changed.emit(structure_id)
		else:
			structure_added.emit(structure_id)
	if applied > 0:
		changed.emit()
	return applied


## Applies one message of removed structure ids; returns the number removed.
func apply_removed(ids: Variant) -> int:
	if typeof(ids) != TYPE_ARRAY or (ids as Array).size() > MAX_IDS_PER_MESSAGE:
		_reject("removed")
		return 0
	var removed: int = 0
	for value: Variant in ids as Array:
		if typeof(value) != TYPE_STRING or not _is_valid_id(str(value)):
			_reject("removed_id")
			continue
		var structure_id: String = value
		if not structures.has(structure_id):
			unknown_removal_count += 1
			continue
		_free_slots(structure_id)
		structures.erase(structure_id)
		removed += 1
		# Nobody works on what is not there (the server sends its own
		# "stopped" first; this keeps the mirror right if it did not).
		for player_id: String in workers_of(structure_id):
			workers.erase(player_id)
			_foods.erase(player_id)
			work_changed.emit(player_id, structure_id, false, REASON_STRUCTURE_REMOVED)
		structure_removed.emit(structure_id)
	if removed > 0:
		changed.emit()
	return removed


## Applies one work change: `player_id` started (`working` true, `reason`
## "", `food` what it cooks or "") or stopped (`reason` says why, no food)
## working on `structure_id`. Returns true when the message was well formed.
## A start names a structure the mirror has; a stop for somebody the mirror
## does not have there is ignored (counted).
func apply_work_change(player_id: Variant, structure_id: Variant, working: Variant, reason: Variant, food: Variant = "") -> bool:
	if not _is_valid_player_id(player_id) or typeof(structure_id) != TYPE_STRING or typeof(working) != TYPE_BOOL or typeof(reason) != TYPE_STRING or not is_valid_food(food):
		return _reject("work_change")
	var player: String = player_id
	var structure: String = structure_id
	var why: String = reason
	# "" exactly when the work started; who stops has nothing over the fire.
	if not _is_valid_id(structure) or why.length() > REASON_MAX_LENGTH or bool(working) != why.is_empty() or not (bool(working) or str(food).is_empty()):
		return _reject("work_change")
	if bool(working):
		if not structures.has(structure):
			return _reject("work_unknown_structure")
		workers[player] = structure
		_foods.erase(player)
		if not str(food).is_empty():
			_foods[player] = food
	elif workers.get(player, "") == structure:
		workers.erase(player)
		_foods.erase(player)
	else:
		unknown_work_stop_count += 1
		return true
	work_changed.emit(player, structure, bool(working), why)
	changed.emit()
	return true


# ------------------------------------------------------------ wire format

## The wire row for a public structure row of BuildingService
## (BuildingService.public_row; events carry the same keys). [] when the
## row has no such keys.
static func encode_row(row: Dictionary) -> Array:
	for key: String in [BuildingService.KEY_STRUCTURE_ID, BuildingService.KEY_DEFINITION_ID, BuildingService.KEY_X, BuildingService.KEY_Z, BuildingService.KEY_ROTATION, BuildingService.KEY_STATE, BuildingService.KEY_DOOR_OPEN, BuildingService.KEY_HEALTH_FRACTION, BuildingService.KEY_PROGRESS, BuildingService.KEY_DELIVERED, BuildingService.KEY_REQUIRED, BuildingService.KEY_FUEL]:
		if not row.has(key):
			return []
	if typeof(row[BuildingService.KEY_DELIVERED]) != TYPE_DICTIONARY or typeof(row[BuildingService.KEY_REQUIRED]) != TYPE_DICTIONARY:
		return []
	var garden: Array = []
	if row.has(BuildingService.KEY_CROP):
		garden = [str(row[BuildingService.KEY_CROP]), int(row[BuildingService.KEY_GROWTH]), int(row[BuildingService.KEY_WATER])]
	return [
		str(row[BuildingService.KEY_STRUCTURE_ID]),
		str(row[BuildingService.KEY_DEFINITION_ID]),
		int(row[BuildingService.KEY_X]),
		int(row[BuildingService.KEY_Z]),
		int(row[BuildingService.KEY_ROTATION]),
		str(row[BuildingService.KEY_STATE]),
		bool(row[BuildingService.KEY_DOOR_OPEN]),
		float(row[BuildingService.KEY_HEALTH_FRACTION]),
		float(row[BuildingService.KEY_PROGRESS]),
		(row[BuildingService.KEY_DELIVERED] as Dictionary).duplicate(),
		(row[BuildingService.KEY_REQUIRED] as Dictionary).duplicate(),
		int(row[BuildingService.KEY_FUEL]),
	] + garden


## True when `value` is a structure row as the server sends it (see the
## header) for a definition this client has.
func is_valid_row(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() < ROW_SIZE:
		return false
	var row: Array = value
	if typeof(row[ROW_ID]) != TYPE_STRING or typeof(row[ROW_DEFINITION]) != TYPE_STRING or typeof(row[ROW_STATE]) != TYPE_STRING:
		return false
	if typeof(row[ROW_X]) != TYPE_INT or typeof(row[ROW_Z]) != TYPE_INT or typeof(row[ROW_ROTATION]) != TYPE_INT:
		return false
	if typeof(row[ROW_DOOR_OPEN]) != TYPE_BOOL or typeof(row[ROW_HEALTH]) != TYPE_FLOAT:
		return false
	if not _is_valid_id(str(row[ROW_ID])):
		return false
	var definition: StructureDefinition = _catalog.get_definition(str(row[ROW_DEFINITION]))
	if definition == null or row.size() != (GARDEN_ROW_SIZE if definition.holds_water() else ROW_SIZE):
		return false
	if definition.holds_water() and not _is_valid_garden(definition, row[ROW_CROP], row[ROW_GROWTH], row[ROW_WATER]):
		return false
	if not StructureGrid.is_valid_tile(Vector2i(int(row[ROW_X]), int(row[ROW_Z]))) or not StructureGrid.is_valid_rotation(int(row[ROW_ROTATION])):
		return false
	if StructureInstance.state_from_name(str(row[ROW_STATE])) < 0:
		return false
	if bool(row[ROW_DOOR_OPEN]) and not definition.is_door:
		return false
	var health: float = row[ROW_HEALTH]
	if not is_finite(health) or health < 0.0 or health > 1.0:
		return false
	if typeof(row[ROW_PROGRESS]) != TYPE_FLOAT or typeof(row[ROW_DELIVERED]) != TYPE_DICTIONARY or typeof(row[ROW_REQUIRED]) != TYPE_DICTIONARY:
		return false
	var progress: float = row[ROW_PROGRESS]
	if not is_finite(progress) or progress < StructureInstance.NO_PROGRESS or progress > StructureInstance.FULL_PROGRESS:
		return false
	if typeof(row[ROW_FUEL]) != TYPE_INT or int(row[ROW_FUEL]) < 0 or int(row[ROW_FUEL]) > definition.fuel_capacity:
		return false
	var required: Dictionary = row[ROW_REQUIRED]
	var delivered: Dictionary = row[ROW_DELIVERED]
	if required.size() > StructureDefinition.MAX_COST_KINDS or delivered.size() > required.size():
		return false
	for item_id: Variant in required:
		if not _is_valid_material(item_id, required[item_id], StructureDefinition.MAX_COST_QUANTITY):
			return false
	# What was delivered is a part of what is needed.
	for item_id: Variant in delivered:
		if not required.has(item_id) or not _is_valid_material(item_id, delivered[item_id], int(required[item_id])):
			return false
	return true


## Something grows in a bed only, and nothing has not grown.
static func _is_valid_garden(definition: StructureDefinition, crop: Variant, growth: Variant, water: Variant) -> bool:
	if not is_valid_food(crop) or typeof(growth) != TYPE_INT or typeof(water) != TYPE_INT:
		return false
	if str(crop).is_empty() and int(growth) != 0 or not str(crop).is_empty() and not definition.grows_crops:
		return false
	return int(growth) >= 0 and int(growth) <= FarmRules.RIPE_PERCENT and int(water) >= 0 and int(water) <= definition.water_capacity


## True when `item_id` -> `units` is one material entry of a row: an item
## definition id of bounded length and 1..`most` units.
static func _is_valid_material(item_id: Variant, units: Variant, most: int) -> bool:
	if typeof(item_id) != TYPE_STRING or typeof(units) != TYPE_INT:
		return false
	if str(item_id).length() > MAX_ID_LENGTH or not ItemInstance.is_valid_definition_id(str(item_id)):
		return false
	return int(units) >= 1 and int(units) <= most


## True for "" and for an item definition id of bounded length.
static func is_valid_food(food: Variant) -> bool:
	return typeof(food) == TYPE_STRING and (str(food).is_empty() or _is_valid_material(food, 1, 1))


func _is_valid_id(structure_id: String) -> bool:
	return structure_id.length() <= MAX_ID_LENGTH and StructureInstance.is_valid_structure_id(structure_id)


static func _is_valid_player_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and str(value).length() <= MAX_ID_LENGTH and PlayerState.is_valid_player_id(str(value))


func _entry_of(row: Array) -> Dictionary:
	var entry: Dictionary = {
		KEY_DEFINITION_ID: str(row[ROW_DEFINITION]),
		KEY_TILE: Vector2i(int(row[ROW_X]), int(row[ROW_Z])),
		KEY_ROTATION: int(row[ROW_ROTATION]),
		KEY_STATE: str(row[ROW_STATE]),
		KEY_DOOR_OPEN: bool(row[ROW_DOOR_OPEN]),
		KEY_HEALTH_FRACTION: float(row[ROW_HEALTH]),
		KEY_PROGRESS: float(row[ROW_PROGRESS]),
		KEY_DELIVERED: (row[ROW_DELIVERED] as Dictionary).duplicate(),
		KEY_REQUIRED: (row[ROW_REQUIRED] as Dictionary).duplicate(),
		KEY_FUEL: int(row[ROW_FUEL]),
	}
	if row.size() == GARDEN_ROW_SIZE:
		entry.merge({KEY_CROP: str(row[ROW_CROP]), KEY_GROWTH: int(row[ROW_GROWTH]), KEY_WATER: int(row[ROW_WATER])})
	return entry


func _slot_of_entry(entry: Dictionary) -> Vector3i:
	var definition: StructureDefinition = _catalog.get_definition(str(entry[KEY_DEFINITION_ID]))
	var placement: int = definition.placement if definition != null else StructureDefinition.Placement.TILE
	return StructureGrid.slot_of(placement, entry[KEY_TILE] as Vector2i, int(entry[KEY_ROTATION]))


func _slots_of_entry(entry: Dictionary) -> Array[Vector3i]:
	var definition: StructureDefinition = _catalog.get_definition(str(entry[KEY_DEFINITION_ID]))
	return StructureGrid.slots_of(definition, entry[KEY_TILE] as Vector2i, int(entry[KEY_ROTATION])) if definition != null else ([_slot_of_entry(entry)] as Array[Vector3i])


func _take_slots(structure_id: String) -> void:
	for slot: Vector3i in slots_of(structure_id):
		_slots[StructureGrid.slot_key(slot)] = structure_id


func _free_slots(structure_id: String) -> void:
	for slot: Vector3i in slots_of(structure_id):
		if structure_id_at(slot) == structure_id:
			_slots.erase(StructureGrid.slot_key(slot))


func _reject(kind: String) -> bool:
	rejected_payload_count += 1
	GameLogger.warning("structure_net", "invalid client structure payload ignored", {"kind": kind, "operation": "apply_payload"})
	return false
