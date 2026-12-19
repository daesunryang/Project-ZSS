class_name WardrobeService
extends ServerSystem
## What a character wears over its starting outfit (C plan 3E-1, docs/09
## §14.24 "추가 착용"). System id "wardrobe". User decision (2026-12-16):
## "시작 복장은 기본으로 보관하고, 추가로 획득한 옷만 아이템으로 교체".
##
## - The starting outfit is CharacterProfile.look and never changes here: it
##   grants no item and takes no inventory slot.
## - A worn item is a reference, per outfit slot, to one item instance the
##   character carries in its own inventory (WearableCatalog says which slot
##   and option). The item stays in its inventory slot.
## - The look shown is display_look(): the starting look with the worn
##   options on top. The scanned jacket goes over the tee only
##   (SurvivorLook.JACKET_TOP): a worn top other than the tee hides a
##   starting jacket and takes a worn one off with it; a jacket cannot be put
##   on over another top. Taking a worn item off shows the start again.
## - When a worn item leaves the inventory in any way (dropped, traded,
##   stored, used up, the death drop) its reference goes at once; picking the
##   item up again does not put it back on. A new character starts with
##   nothing worn.
## - The dead body keeps what it wore (C plan step 5): on_player_dying
##   freezes display_look() before the death drop, and it is shown until the
##   next character starts. Memory only: after a restart a dead body shows
##   its starting look.
## - Saved per player as a fragment {schema_version, character_generation,
##   worn: {slot: item_instance_id}}; a player without worn items saves no
##   fragment (earlier files are unchanged). References that do not name a
##   wearable item carried by that character are dropped when loaded: no item
##   is ever created or copied.
## Server-only. Requests return an ActionResult whose event carries the new
## look; a failed request changes nothing. CharacterNetModule (3E-2) sends
## the requests and resends a character row on `worn_changed`.

## What `player_id` wears changed (worn, taken off, restored, or taken off
## because the item left the inventory, also while a save is loaded). Not
## emitted when a new character forgets the old references (its row is sent
## for the new generation anyway).
signal worn_changed(player_id: String)

const SYSTEM_ID: String = "wardrobe"
const FRAGMENT_SCHEMA_VERSION: int = 1
const KEY_GENERATION: String = "character_generation"
const KEY_WORN: String = "worn"
## Longest item id a saved reference may hold (shape check only).
const ITEM_ID_MAX_LENGTH: int = 64

## {player_id, slot, item_instance_id, replaced_item_instance_id ("" = the
##  slot showed the start), also_removed: Array of {slot, item_instance_id}
##  (a worn jacket the new top took off), look}
const EVENT_WORN: String = "wearable_worn"
## {player_id, removed: Array of {slot, item_instance_id}, look}
const EVENT_REMOVED: String = "wearables_removed"

const REASON_UNKNOWN_PLAYER: String = "unknown_player"
## The character has only the 13 slots (or none): there is no outfit to
## dress over.
const REASON_NO_DETAILED_LOOK: String = "no_detailed_look"
const REASON_NOT_WEARABLE: String = "not_wearable"
const REASON_ALREADY_WORN: String = "already_worn"
const REASON_UNKNOWN_SLOT: String = "unknown_slot"
const REASON_NOTHING_WORN: String = "nothing_worn"
const REASON_JACKET_NEEDS_TEE: String = SurvivorLook.REASON_JACKET_NEEDS_TEE

const OUTER: String = "outer"
const TOP: String = "top"
const NO_OUTER: String = "none"

var _catalog: WearableCatalog
var _world_ref: WeakRef = null
## player_id -> {slot: item_instance_id}. Only players wearing something.
var _worn: Dictionary[String, Dictionary] = {}
## player_id -> the look shown at death (on_player_dying), until the next
## character starts. Only dead characters with a detailed look.
var _death_looks: Dictionary[String, Dictionary] = {}


func _init(catalog: WearableCatalog) -> void:
	_catalog = catalog if catalog != null else WearableCatalog.new()


func get_system_id() -> String:
	return SYSTEM_ID


func on_registered(world: ServerWorld) -> void:
	_world_ref = weakref(world)


## The starting look with `worn_options` ({slot: option}) on top. A starting
## jacket stays only over the tee. `base` must be a complete SurvivorLook
## document; it is not changed.
static func compose_look(base: Dictionary, worn_options: Dictionary) -> Dictionary:
	var look: Dictionary = base.duplicate(true)
	var outfit: Dictionary = look[SurvivorLook.KEY_OUTFIT]
	for slot: String in worn_options:
		outfit[slot] = worn_options[slot]
	if outfit[OUTER] == SurvivorLook.JACKET and outfit[TOP] != SurvivorLook.JACKET_TOP and not worn_options.has(OUTER):
		outfit[OUTER] = NO_OUTER
	return look


## Puts on a carried wearable item. Failure reasons: unknown_player,
## no_detailed_look, a player_action_block_reason ("player_dead", ...),
## unknown_item, item_not_in_inventory, not_wearable, already_worn,
## jacket_needs_tee.
func try_wear(player_id: String, item_instance_id: String) -> ActionResult:
	var world: ServerWorld = _world()
	var base: Variant = _checked_base(world, player_id)
	if base is String:
		return _reject(base as String, player_id, item_instance_id, "wear")
	var item: ItemInstance = world.inventory.get_item(item_instance_id)
	if item == null:
		return _reject(InventoryService.REASON_UNKNOWN_ITEM, player_id, item_instance_id, "wear")
	if not _carries(world, player_id, item):
		return _reject(InventoryService.REASON_NOT_IN_INVENTORY, player_id, item_instance_id, "wear")
	var wearable: WearableDefinition = _catalog.for_item(item.definition_id)
	if wearable == null:
		return _reject(REASON_NOT_WEARABLE, player_id, item_instance_id, "wear")
	var worn: Dictionary = _worn.get(player_id, {})
	if worn.values().has(item_instance_id):
		return _reject(REASON_ALREADY_WORN, player_id, item_instance_id, "wear")
	var next: Dictionary = worn.duplicate()
	next[wearable.slot] = item_instance_id
	var also_removed: Array = []
	var options: Dictionary = _options_of(world, next)
	var top: String = options.get(TOP, (base as Dictionary)[SurvivorLook.KEY_OUTFIT][TOP])
	if wearable.slot == OUTER and top != SurvivorLook.JACKET_TOP:
		return _reject(REASON_JACKET_NEEDS_TEE, player_id, item_instance_id, "wear")
	if wearable.slot == TOP and top != SurvivorLook.JACKET_TOP and next.has(OUTER):
		also_removed.append({"slot": OUTER, "item_instance_id": next[OUTER]})
		next.erase(OUTER)
	_set_worn(player_id, next)
	GameLogger.info("wardrobe", "wearable worn", {"player_id": player_id, "entity_id": item_instance_id, "slot": wearable.slot, "operation": "wear"})
	return ActionResult.success({
		"event_type": EVENT_WORN,
		"player_id": player_id,
		"slot": wearable.slot,
		"item_instance_id": item_instance_id,
		"replaced_item_instance_id": str(worn.get(wearable.slot, "")),
		"also_removed": also_removed,
		"look": display_look(player_id),
	})


## Takes off what is worn in `slot`; the slot shows the start again. Taking
## off a worn tee takes a worn jacket with it when the starting top is not
## the tee. Failure reasons: unknown_player, no_detailed_look, a
## player_action_block_reason, unknown_slot, nothing_worn.
func try_take_off(player_id: String, slot: String) -> ActionResult:
	var world: ServerWorld = _world()
	var base: Variant = _checked_base(world, player_id)
	if base is String:
		return _reject(base as String, player_id, slot, "take_off")
	if not WearableDefinition.SLOTS.has(slot):
		return _reject(REASON_UNKNOWN_SLOT, player_id, slot, "take_off")
	var worn: Dictionary = _worn.get(player_id, {})
	if not worn.has(slot):
		return _reject(REASON_NOTHING_WORN, player_id, slot, "take_off")
	var next: Dictionary = worn.duplicate()
	next.erase(slot)
	next = _without_conflicts(world, base as Dictionary, next)
	return _commit_removal(player_id, worn, next, "take_off")


## Takes everything off: the starting outfit shows again. Failure reasons:
## unknown_player, no_detailed_look, a player_action_block_reason,
## nothing_worn.
func try_restore_start(player_id: String) -> ActionResult:
	var base: Variant = _checked_base(_world(), player_id)
	if base is String:
		return _reject(base as String, player_id, "", "restore_start")
	var worn: Dictionary = _worn.get(player_id, {})
	if worn.is_empty():
		return _reject(REASON_NOTHING_WORN, player_id, "", "restore_start")
	return _commit_removal(player_id, worn, {}, "restore_start")


## {slot: item_instance_id} the player wears now (a copy).
func worn_items(player_id: String) -> Dictionary:
	return (_worn.get(player_id, {}) as Dictionary).duplicate()


## {slot: [item_instance_id, option]} of what the player wears now
## (corpse-loot: the body keeps which carried item shows which option, so
## its look loses a piece when that item is taken out).
func worn_pairs(player_id: String) -> Dictionary:
	var world: ServerWorld = _world()
	var worn: Dictionary = _worn.get(player_id, {})
	var options: Dictionary = _options_of(world, worn) if world != null else {}
	var pairs: Dictionary = {}
	for slot: String in options:
		pairs[slot] = [str(worn[slot]), str(options[slot])]
	return pairs


## The look to show for the player: the starting look with what is worn.
## {} for a player without a detailed look; the stored look unchanged when
## today's data does not accept it.
func display_look(player_id: String) -> Dictionary:
	var world: ServerWorld = _world()
	var state: PlayerState = world.get_player(player_id) if world != null else null
	if state == null or not state.has_character() or not state.character.has_look():
		return {}
	if _death_looks.has(player_id) and world.is_player_dead(player_id):
		return _death_looks[player_id].duplicate(true)
	var checked: ActionResult = SurvivorLook.check_document(state.character.look)
	if not checked.ok:
		return state.character.look.duplicate(true)
	return compose_look(checked.event["look"] as Dictionary, _options_of(world, _worn.get(player_id, {})))


## InventoryService.transaction_committed (wired by ServerComposition): a
## worn item that is no longer carried by its wearer is taken off at once.
func on_inventory_transaction(_event: Dictionary) -> void:
	for player_id: String in _worn.keys():
		_prune(player_id, "item_left_inventory")


## SurvivalService.player_dying (wired by ServerComposition): the look of
## the dead body is what the character wears now, before the death drop
## takes the items off.
func on_player_dying(_world_arg: ServerWorld, player_id: String, _cause: String, _infection_stage: InfectionState.Stage) -> void:
	_death_looks.erase(player_id)
	var shown: Dictionary = display_look(player_id)
	if not shown.is_empty():
		_death_looks[player_id] = shown


func on_character_started(_world_arg: ServerWorld, player_id: String) -> void:
	_death_looks.erase(player_id)
	if _worn.erase(player_id):
		GameLogger.info("wardrobe", "worn items forgotten for a new character", {"player_id": player_id, "operation": "character_started"})


func to_player_fragment(player_id: String) -> Dictionary:
	var worn: Dictionary = _worn.get(player_id, {})
	var world: ServerWorld = _world()
	var state: PlayerState = world.get_player(player_id) if world != null else null
	if worn.is_empty() or state == null:
		return {}
	return {"schema_version": FRAGMENT_SCHEMA_VERSION, KEY_GENERATION: state.character_generation, KEY_WORN: worn.duplicate()}


## A malformed fragment is an error (the file is damaged). References that
## are well formed but wrong today (another character's, an item that is
## gone, lies elsewhere or is no longer wearable) are dropped with a warning.
func restore_player_fragment(player_id: String, fragment: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	var version: Variant = fragment.get("schema_version", null)
	if not ItemInstance.is_integer_value(version) or int(version) != FRAGMENT_SCHEMA_VERSION:
		errors.append("wardrobe fragment of %s has an unsupported schema_version" % player_id)
		return errors
	var generation: Variant = fragment.get(KEY_GENERATION, null)
	if not ItemInstance.is_integer_value(generation) or int(generation) < PlayerState.FIRST_CHARACTER_GENERATION:
		errors.append("wardrobe fragment of %s has an invalid character_generation" % player_id)
	var raw: Variant = fragment.get(KEY_WORN, null)
	if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).size() > WearableDefinition.SLOTS.size():
		errors.append("wardrobe fragment of %s must map at most %d slots" % [player_id, WearableDefinition.SLOTS.size()])
		return errors
	for slot: Variant in (raw as Dictionary):
		var item_id: Variant = (raw as Dictionary)[slot]
		if typeof(slot) != TYPE_STRING or not WearableDefinition.SLOTS.has(slot as String) \
				or typeof(item_id) != TYPE_STRING or (item_id as String).is_empty() or (item_id as String).length() > ITEM_ID_MAX_LENGTH:
			errors.append("wardrobe fragment of %s must map outfit slots to item ids" % player_id)
			break
	if not errors.is_empty():
		return errors
	var world: ServerWorld = _world()
	var state: PlayerState = world.get_player(player_id) if world != null else null
	if state == null or state.character_generation != int(generation):
		GameLogger.warning("wardrobe", "worn items of another character dropped", {"player_id": player_id, "operation": "restore_fragment"})
		return errors
	_worn[player_id] = (raw as Dictionary).duplicate()
	_prune(player_id, "invalid_saved_reference")
	return errors


# ------------------------------------------------------------ internals

func _world() -> ServerWorld:
	return _world_ref.get_ref() as ServerWorld if _world_ref != null else null


## The player's complete starting look, or a reason code (String).
func _checked_base(world: ServerWorld, player_id: String) -> Variant:
	var state: PlayerState = world.get_player(player_id) if world != null else null
	if state == null:
		return REASON_UNKNOWN_PLAYER
	if not state.has_character() or not state.character.has_look():
		return REASON_NO_DETAILED_LOOK
	var blocked: String = world.player_action_block_reason(player_id)
	if not blocked.is_empty():
		return blocked
	var checked: ActionResult = SurvivorLook.check_document(state.character.look)
	if not checked.ok:
		return REASON_NO_DETAILED_LOOK
	return checked.event["look"]


func _carries(world: ServerWorld, player_id: String, item: ItemInstance) -> bool:
	var state: PlayerState = world.get_player(player_id)
	return state != null and item.location_type == ItemInstance.LOCATION_INVENTORY and item.location_id == state.inventory_id


## {slot: option} of worn references (references assumed valid).
func _options_of(world: ServerWorld, worn: Dictionary) -> Dictionary:
	var options: Dictionary = {}
	for slot: String in worn:
		var item: ItemInstance = world.inventory.get_item(str(worn[slot]))
		var wearable: WearableDefinition = _catalog.for_item(item.definition_id) if item != null else null
		if wearable != null:
			options[slot] = wearable.option
	return options


## A worn jacket needs the tee shown under it (worn or starting).
func _without_conflicts(world: ServerWorld, base: Dictionary, worn: Dictionary) -> Dictionary:
	if not worn.has(OUTER):
		return worn
	var top: String = _options_of(world, worn).get(TOP, base[SurvivorLook.KEY_OUTFIT][TOP])
	if top == SurvivorLook.JACKET_TOP:
		return worn
	var result: Dictionary = worn.duplicate()
	result.erase(OUTER)
	return result


func _commit_removal(player_id: String, before: Dictionary, after: Dictionary, operation: String) -> ActionResult:
	var removed: Array = []
	for slot: String in WearableDefinition.SLOTS:
		if before.has(slot) and not after.has(slot):
			removed.append({"slot": slot, "item_instance_id": before[slot]})
	_set_worn(player_id, after)
	GameLogger.info("wardrobe", "wearables taken off", {"player_id": player_id, "count": removed.size(), "operation": operation})
	return ActionResult.success({"event_type": EVENT_REMOVED, "player_id": player_id, "removed": removed, "look": display_look(player_id)})


func _set_worn(player_id: String, worn: Dictionary) -> void:
	var before: Dictionary = _worn.get(player_id, {})
	if worn.is_empty():
		_worn.erase(player_id)
	else:
		_worn[player_id] = worn
	if before != worn:
		worn_changed.emit(player_id)


## Drops references that no longer name a wearable item carried by the
## player in the slot of its definition, then a jacket left without its tee.
func _prune(player_id: String, cause: String) -> void:
	var world: ServerWorld = _world()
	var worn: Dictionary = _worn.get(player_id, {})
	var kept: Dictionary = {}
	for slot: String in worn:
		var item: ItemInstance = world.inventory.get_item(str(worn[slot])) if world != null else null
		var wearable: WearableDefinition = _catalog.for_item(item.definition_id) if item != null else null
		if wearable != null and wearable.slot == slot and _carries(world, player_id, item):
			kept[slot] = worn[slot]
	var state: PlayerState = world.get_player(player_id) if world != null else null
	if not kept.is_empty() and state != null and state.has_character() and state.character.has_look():
		var checked: ActionResult = SurvivorLook.check_document(state.character.look)
		kept = _without_conflicts(world, checked.event["look"], kept) if checked.ok else {}
	else:
		kept = {}
	if kept.size() == worn.size():
		return
	_set_worn(player_id, kept)
	GameLogger.info("wardrobe", "worn items taken off", {"player_id": player_id, "count": worn.size() - kept.size(), "cause": cause, "operation": "prune"})


func _reject(reason: String, player_id: String, target: String, operation: String) -> ActionResult:
	GameLogger.info("wardrobe", "wardrobe request rejected", {"player_id": player_id, "entity_id": target, "reason": reason, "operation": operation})
	return ActionResult.failure(reason)
