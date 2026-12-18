class_name CharacterProfile
extends RefCounted
## Who a character is: its name, its appearance selection (docs/00 ADR-015,
## docs/09 §14.24) and the traits it was created with (notes/skills-traits.md
## §5). Part of PlayerState; saved in the player file as
## {"name": String, "appearance": {slot_id: option_id}, "traits": [trait_id]}.
## A profile saved before traits existed has no "traits" key: no traits.
## A character created with the detailed look (C plan 3B) also has "look":
## a SurvivorLook document with integer sliders. Characters without it keep
## only their 13 slots: the look is never derived from them, and the
## document is saved without the key (the earlier shape, unchanged).
##
## This class checks the document's shape only. Whether the name satisfies
## the name rules and the ids exist in the appearance data is decided by
## CharacterRules when a character is created; a saved profile is repaired
## against today's data when it is loaded (CharacterRules.restore_profile).

const KEY_NAME: String = "name"
const KEY_APPEARANCE: String = "appearance"
const KEY_TRAITS: String = "traits"
const KEY_LOOK: String = "look"
## Shape limit of a saved look (its content is checked by SurvivorLook).
const LOOK_MAX_ENTRIES: int = 64

var name: String = ""
## slot id -> option id.
var appearance: Dictionary = {}
## Trait ids (TraitDefinition.trait_id), sorted. Chosen at creation and
## fixed for the character's life; a character nobody created has none.
var traits: PackedStringArray = []
## SurvivorLook document ({"sex", "base", "outfit"}), or {} for a character
## that has only the 13 slots. Choosing outfit options grants no item.
var look: Dictionary = {}


static func create(character_name: String, selection: Dictionary, trait_ids: PackedStringArray = PackedStringArray(), survivor_look: Dictionary = {}) -> CharacterProfile:
	var profile: CharacterProfile = CharacterProfile.new()
	profile.name = character_name
	profile.appearance = selection.duplicate()
	profile.traits = trait_ids.duplicate()
	# Deep: "base" and "outfit" are nested and must not be shared.
	profile.look = survivor_look.duplicate(true)
	return profile


func copy() -> CharacterProfile:
	return create(name, appearance, traits, look)


func has_trait(trait_id: String) -> bool:
	return traits.has(trait_id)


func has_look() -> bool:
	return not look.is_empty()


func to_dict() -> Dictionary:
	var document: Dictionary = {KEY_NAME: name, KEY_APPEARANCE: appearance.duplicate(), KEY_TRAITS: Array(traits)}
	if has_look():
		document[KEY_LOOK] = look.duplicate(true)
	return document


## Returns null when `data` is malformed.
static func from_dict(data: Variant) -> CharacterProfile:
	if not validate_dict(data).is_empty():
		return null
	var document: Dictionary = data
	var trait_ids: PackedStringArray = []
	for trait_id: Variant in (document.get(KEY_TRAITS, []) as Array):
		trait_ids.append(str(trait_id))
	return create(str(document[KEY_NAME]), document[KEY_APPEARANCE] as Dictionary, trait_ids, document.get(KEY_LOOK, {}) as Dictionary)


static func validate_dict(data: Variant) -> PackedStringArray:
	var errors: PackedStringArray = []
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("character must be an object")
		return errors
	var document: Dictionary = data
	var character_name: Variant = document.get(KEY_NAME, null)
	if typeof(character_name) != TYPE_STRING or (character_name as String).is_empty() or (character_name as String).length() > CharacterNameRules.HARD_MAX_LENGTH:
		errors.append("character name must be a string of 1..%d characters" % CharacterNameRules.HARD_MAX_LENGTH)
	var selection: Variant = document.get(KEY_APPEARANCE, null)
	if typeof(selection) != TYPE_DICTIONARY:
		errors.append("character appearance must be an object")
		return errors
	if (selection as Dictionary).size() > AppearanceCatalog.MAX_SLOTS:
		errors.append("character appearance has too many entries")
		return errors
	for key: Variant in (selection as Dictionary):
		var value: Variant = (selection as Dictionary)[key]
		if typeof(key) != TYPE_STRING or typeof(value) != TYPE_STRING:
			errors.append("character appearance must map strings to strings")
			break
		if (key as String).length() > AppearanceSlot.ID_MAX_LENGTH or (value as String).length() > AppearanceSlot.ID_MAX_LENGTH:
			errors.append("character appearance ids are too long")
			break
	# Optional: characters without the detailed look do not have the key.
	if document.has(KEY_LOOK):
		errors.append_array(_validate_look(document[KEY_LOOK], selection as Dictionary))
	# Optional: profiles saved before traits existed do not have the key.
	if document.has(KEY_TRAITS):
		var trait_ids: Variant = document[KEY_TRAITS]
		if typeof(trait_ids) != TYPE_ARRAY or (trait_ids as Array).size() > TraitSettings.HARD_MAX_TRAITS:
			errors.append("character traits must be an array of at most %d ids" % TraitSettings.HARD_MAX_TRAITS)
			return errors
		for trait_id: Variant in (trait_ids as Array):
			if typeof(trait_id) != TYPE_STRING or (trait_id as String).is_empty() or (trait_id as String).length() > TraitDefinition.ID_MAX_LENGTH:
				errors.append("character traits must be ids of 1..%d characters" % TraitDefinition.ID_MAX_LENGTH)
				break
	return errors


## The shape of a saved look and its agreement with the 13 slots. Whether
## every key and option exists is SurvivorLook's check (CharacterRules), so
## a later data change does not make the player file unreadable.
static func _validate_look(raw: Variant, selection: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).is_empty() or (raw as Dictionary).size() > 3:
		errors.append("character look must be a non-empty object of at most 3 entries")
		return errors
	var look: Dictionary = raw
	var sex: Variant = look.get(SurvivorLook.KEY_SEX, null)
	if typeof(sex) != TYPE_STRING or (sex as String).length() > AppearanceSlot.ID_MAX_LENGTH:
		errors.append("character look must name its sex")
		return errors
	# Both fields describe one body: they must not disagree.
	if selection.get("sex", sex) != sex:
		errors.append("character look and appearance disagree on sex")
	for part: String in [SurvivorLook.KEY_BASE, SurvivorLook.KEY_OUTFIT]:
		var entries: Variant = look.get(part, {})
		if typeof(entries) != TYPE_DICTIONARY or (entries as Dictionary).size() > LOOK_MAX_ENTRIES:
			errors.append("character look %s must be an object of at most %d entries" % [part, LOOK_MAX_ENTRIES])
			continue
		for key: Variant in (entries as Dictionary):
			var value: Variant = (entries as Dictionary)[key]
			var number: bool = typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
			if typeof(key) != TYPE_STRING or (key as String).length() > AppearanceSlot.ID_MAX_LENGTH \
					or not (number or (typeof(value) == TYPE_STRING and (value as String).length() <= AppearanceSlot.ID_MAX_LENGTH)):
				errors.append("character look %s must map ids to ids or numbers" % part)
				break
	for key: Variant in look:
		if not (str(key) in [SurvivorLook.KEY_SEX, SurvivorLook.KEY_BASE, SurvivorLook.KEY_OUTFIT]):
			errors.append("character look has an unknown entry")
			break
	return errors
