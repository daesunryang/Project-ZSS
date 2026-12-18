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

## randomize_look(): sliders stay within this share of their range so a
## random survivor looks like a person rather than a caricature.
const LOOK_RANDOM_SPAN: float = 0.6

var rules: CharacterRules

## slot id -> option id; always a complete, valid selection.
var _selection: Dictionary = {}
## The detailed survivor look (C plan 3D, SurvivorLook) is the main way to
## create a character; off, only the 13 slots are sent (the older path).
var _detail: bool = true
## The detailed look's sex. While _detail is on, the "sex" slot follows it
## (the server refuses a request whose two sexes differ).
var _look_sex: String = SurvivorLook.DEFAULT_SEX
## sex -> sparse values {key: float or option id}. Each sex keeps its own
## edits, so trying the other preset and back loses nothing.
var _look_values: Dictionary = {}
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
	_look_values = {}
	for sex: String in SurvivorLook.SEXES:
		_look_values[sex] = {}
	_look_sex = str(_selection.get("sex", SurvivorLook.DEFAULT_SEX))
	if not SurvivorLook.SEXES.has(_look_sex):
		_look_sex = SurvivorLook.DEFAULT_SEX
	_follow_look_sex()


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
	if slot_id == "sex" and SurvivorLook.SEXES.has(wanted_option_id):
		_look_sex = wanted_option_id
	return option_id(slot_id) == wanted_option_id


## Keep the slot in the payload even while its row is hidden.
func _normalize_beard() -> void:
	if AppearanceCatalog.has_disallowed_beard(_selection):
		_selection["beard"] = AppearanceCatalog.NO_BEARD


## Only offer options that apply to the current character.
func is_slot_visible(slot_id: String) -> bool:
	return slot_id != "beard" or option_id("sex") != "female"


## Every slot back to its default (the reset button on the 13-slot path).
## Traits and the detailed look stay.
func reset_selection() -> void:
	_selection = rules.catalog.default_selection()
	_normalize_beard()
	if SurvivorLook.SEXES.has(option_id("sex")):
		_look_sex = option_id("sex")


## A random option for every slot (the random button). Traits stay.
func randomize_selection(rng: RandomNumberGenerator) -> void:
	_selection = rules.catalog.random_selection(rng)
	if SurvivorLook.SEXES.has(option_id("sex")):
		_look_sex = option_id("sex")


# ------------------------------------------------------------ detailed look (C plan 3D)

func is_detail_enabled() -> bool:
	return _detail


## Switches between the detailed look and the 13 slots. Both keep their
## choices; the sex carries over in both directions.
func set_detail_enabled(enabled: bool) -> void:
	_detail = enabled
	_follow_look_sex()


## The detailed look's sex ("male" or "female").
func look_sex() -> String:
	return _look_sex


## The male / female preset: the model and the edits made for that sex.
## False for an unknown sex.
func select_look_sex(sex: String) -> bool:
	if not SurvivorLook.SEXES.has(sex):
		return false
	_look_sex = sex
	_follow_look_sex()
	return true


## The current value of a detailed key (its default when never edited);
## null for an unknown key.
func look_value(key: String) -> Variant:
	var values: Dictionary = _look_values[_look_sex]
	if values.has(key):
		return values[key]
	if SurvivorLook.SLIDERS.has(key):
		return 0.0
	var options: PackedStringArray = SurvivorLook.options_of(key)
	return options[0] if not options.is_empty() else null


## Sets one detailed value. False (no change) for an unknown key, a value
## out of range or a beard on a woman. A top other than the jacket's tee
## takes the jacket off, and putting the jacket on brings the tee back,
## so the look always passes SurvivorLook's combination rule.
func set_look_value(key: String, value: Variant) -> bool:
	if not SurvivorLook.is_valid_value(key, value):
		return false
	if key == "beard" and _look_sex == "female" and value != SurvivorLook.NO_BEARD:
		return false
	var values: Dictionary = _look_values[_look_sex]
	values[key] = value
	if key == "top" and value != SurvivorLook.JACKET_TOP:
		values["outer"] = "none"
	elif key == "outer" and value == SurvivorLook.JACKET:
		values["top"] = SurvivorLook.JACKET_TOP
	return true


## The current sex back to the scanned survivor (every value at its default).
func reset_look() -> void:
	_look_values[_look_sex] = {}


## A random face, body, hair and outfit for the current sex (the sex stays:
## the presets choose it). Traits and the name stay.
func randomize_look(rng: RandomNumberGenerator) -> void:
	var values: Dictionary = {}
	for key: String in SurvivorLook.SLIDERS:
		var lowest: float = SurvivorLook.SLIDERS[key] * LOOK_RANDOM_SPAN
		values[key] = snappedf(rng.randf_range(lowest, LOOK_RANDOM_SPAN), 1.0 / SurvivorLook.SLIDER_STEPS)
	for key: String in SurvivorLook.FEATURES.keys() + SurvivorLook.OUTFIT.keys():
		var options: PackedStringArray = SurvivorLook.options_of(key)
		values[key] = options[rng.randi_range(0, options.size() - 1)]
	if _look_sex == "female":
		values["beard"] = SurvivorLook.NO_BEARD
	if values["outer"] == SurvivorLook.JACKET:
		values["top"] = SurvivorLook.JACKET_TOP
	_look_values[_look_sex] = values


## A copy of the current sex's values in SurvivorParts' form (sparse).
func look_values() -> Dictionary:
	return (_look_values[_look_sex] as Dictionary).duplicate()


## The checked document that is sent and shown ({} while the detailed look
## is off). The preview shows SurvivorLook.to_values() of exactly this, so
## it matches what every client shows after the server accepts it.
func look_document() -> Dictionary:
	if not _detail:
		return {}
	var checked: ActionResult = SurvivorLook.from_values(_look_sex, _look_values[_look_sex])
	if not checked.ok:
		GameLogger.error("character", "creation look invalid", {"entity_id": _look_sex, "operation": "look_document", "reason": checked.reason})
		return {}
	return checked.event["look"]


func _follow_look_sex() -> void:
	if _detail and rules.catalog.get_slot("sex") != null and rules.catalog.get_slot("sex").has_option(_look_sex):
		_selection["sex"] = _look_sex
		_normalize_beard()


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
## chosen trait ids, sorted, "look": look_document() ({} = 13 slots only)}.
func check(raw_name: String) -> ActionResult:
	return rules.check_request(raw_name, _selection, _traits, look_document() if _detail else null)
