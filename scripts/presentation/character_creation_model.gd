class_name CharacterCreationModel
extends RefCounted
## What the character creation screen holds while the player chooses
## (docs/09 §14.24): one option per appearance slot and the chosen traits
## (notes/skills-traits.md §5). Pure: no nodes, so the cycling, the random
## button, the trait toggles and the local checks are unit tested. Nothing
## here is authoritative: the server checks the request again with the same
## CharacterRules.

## trait_block_reason(): the trait is not in the data.
const BLOCK_UNKNOWN: String = "unknown"
## trait_block_reason(): a chosen trait excludes it (blocking_trait()).
const BLOCK_CONFLICT: String = "conflict"
## trait_block_reason(): the character already has as many traits as it may.
const BLOCK_TOO_MANY: String = "too_many"

var rules: CharacterRules

## slot id -> option id; always a complete, valid selection.
var _selection: Dictionary = {}
## Chosen trait ids, in the order they were chosen. Never holds an unknown
## id, the same id twice or two traits that exclude each other; the points
## may be below 0 (the screen then does not let the player start).
var _traits: PackedStringArray = []


func _init(character_rules: CharacterRules) -> void:
	rules = character_rules
	reset()


## Back to the default option of every slot and no traits.
func reset() -> void:
	_selection = rules.catalog.default_selection()
	_normalize_beard()
	_traits = PackedStringArray()


## A copy of the current selection {slot_id: option_id}.
func selection() -> Dictionary:
	return _selection.duplicate()


## The chosen option id of a slot ("" for an unknown slot).
func option_id(slot_id: String) -> String:
	return str(_selection.get(slot_id, ""))


## The chosen option of a slot (null for an unknown slot).
func option(slot_id: String) -> AppearanceOption:
	var slot: AppearanceSlot = rules.catalog.get_slot(slot_id)
	return slot.get_option(option_id(slot_id)) if slot != null else null


## Moves the choice of a slot by `step` options (wrapping around both
## ends). Returns the new option id ("" for an unknown slot).
func cycle(slot_id: String, step: int) -> String:
	var slot: AppearanceSlot = rules.catalog.get_slot(slot_id)
	if slot == null:
		return ""
	var index: int = posmod(slot.index_of(option_id(slot_id)) + step, slot.options.size())
	select(slot_id, slot.options[index].option_id)
	return option_id(slot_id)


## Returns false if the option is unknown or cannot be kept for this look.
func select(slot_id: String, wanted_option_id: String) -> bool:
	var slot: AppearanceSlot = rules.catalog.get_slot(slot_id)
	if slot == null or not slot.has_option(wanted_option_id):
		return false
	_selection[slot_id] = wanted_option_id
	_normalize_beard()
	return option_id(slot_id) == wanted_option_id


## Keep the slot in the payload even while its row is hidden.
func _normalize_beard() -> void:
	if AppearanceCatalog.has_disallowed_beard(_selection):
		_selection["beard"] = AppearanceCatalog.NO_BEARD


## Only offer options that apply to the current character.
func is_slot_visible(slot_id: String) -> bool:
	return slot_id != "beard" or option_id("sex") != "female"


## A random option for every slot (the random button). Traits stay.
func randomize_selection(rng: RandomNumberGenerator) -> void:
	_selection = rules.catalog.random_selection(rng)


# ------------------------------------------------------------ traits

## A copy of the chosen trait ids, in the order they were chosen.
func chosen_traits() -> PackedStringArray:
	return _traits.duplicate()


func is_trait_chosen(trait_id: String) -> bool:
	return _traits.has(trait_id)


## Points left with the current choice (below 0 = cannot start).
func remaining_points() -> int:
	return rules.traits.remaining_points(_traits)


## True while the points allow the character to be created.
func has_enough_points() -> bool:
	return remaining_points() >= 0


## Why a trait that is not chosen cannot be chosen now: "" (it can),
## BLOCK_UNKNOWN, BLOCK_CONFLICT or BLOCK_TOO_MANY. Always "" for a chosen
## trait: it can be taken off. Points never block: a good trait may be
## chosen first and paid for with a bad one afterwards.
func trait_block_reason(trait_id: String) -> String:
	if not rules.traits.catalog.has(trait_id):
		return BLOCK_UNKNOWN
	if is_trait_chosen(trait_id):
		return ""
	if not blocking_trait(trait_id).is_empty():
		return BLOCK_CONFLICT
	if _traits.size() >= rules.traits.max_traits():
		return BLOCK_TOO_MANY
	return ""


## The chosen trait that excludes `trait_id` ("" = none).
func blocking_trait(trait_id: String) -> String:
	return rules.traits.conflicting_trait(trait_id, _traits)


## Chooses a trait or takes it off again. False (no change) when the trait
## cannot be chosen now (trait_block_reason).
func toggle_trait(trait_id: String) -> bool:
	if is_trait_chosen(trait_id):
		_traits.remove_at(_traits.find(trait_id))
		return true
	if not trait_block_reason(trait_id).is_empty():
		return false
	_traits.append(trait_id)
	return true


## Takes every trait off.
func clear_traits() -> void:
	_traits = PackedStringArray()


## Checks what would be sent with the rules the server applies. Success
## event: {"name": cleaned name, "appearance": the selection, "traits": the
## chosen trait ids, sorted}.
func check(raw_name: String) -> ActionResult:
	return rules.check_request(raw_name, _selection, _traits)
