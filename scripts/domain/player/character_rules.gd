class_name CharacterRules
extends RefCounted
## The rules of "a character with this name, this appearance and these
## traits" (docs/00 ADR-015, docs/09 §14.24, notes/skills-traits.md §5):
## CharacterSettings (name rules), the AppearanceCatalog (what can be
## chosen) and TraitRules (which traits go together and what they cost).
## Pure: no nodes, no world.
## ServerWorld uses it to decide a creation request, the creation screen
## uses the same object to check what the player typed before sending.

const REASON_BAD_TYPE: String = "bad_type"
const REASON_BEARD_NOT_ALLOWED: String = "beard_not_allowed"
## The detailed look and the 13-slot appearance name different sexes.
const REASON_LOOK_SEX_MISMATCH: String = "look_sex_mismatch"

var settings: CharacterSettings
var catalog: AppearanceCatalog
## Never null. Rules built without trait data (tests, tools) know no trait:
## only an empty trait list passes.
var traits: TraitRules


func _init(character_settings: CharacterSettings, appearance_catalog: AppearanceCatalog, trait_rules: TraitRules = null) -> void:
	settings = character_settings
	catalog = appearance_catalog
	traits = trait_rules if trait_rules != null else TraitRules.new()


## Checks an untrusted creation request. Success event:
##   {"name": cleaned name, "appearance": {slot_id: option_id} for every slot,
##    "traits": PackedStringArray of trait ids, sorted}
## Failure: bad_type (name is not a String / appearance is not a Dictionary
## of Strings / traits is not an Array of Strings), then the name's reason
## (CharacterNameRules.REASON_*), then the appearance's
## (AppearanceCatalog.REASON_* or beard_not_allowed), then the traits' (TraitRules.REASON_*).
## A request without traits (the default) asks for none.
## `raw_look` (C plan 3B) is an optional SurvivorLook document: null (the
## default, every earlier request) creates a character with the 13 slots
## only. Otherwise it is checked strictly after the appearance
## (SurvivorLook.REASON_*, then look_sex_mismatch when its sex is not the
## appearance's) and the event carries "look": the complete document.
func check_request(raw_name: Variant, raw_appearance: Variant, raw_traits: Variant = [], raw_look: Variant = null) -> ActionResult:
	if typeof(raw_name) != TYPE_STRING or typeof(raw_appearance) != TYPE_DICTIONARY:
		return ActionResult.failure(REASON_BAD_TYPE)
	if typeof(raw_traits) != TYPE_ARRAY and typeof(raw_traits) != TYPE_PACKED_STRING_ARRAY:
		return ActionResult.failure(REASON_BAD_TYPE)
	var name_result: ActionResult = CharacterNameRules.check(raw_name as String, settings)
	if not name_result.ok:
		return name_result
	var appearance_result: ActionResult = catalog.check_selection(raw_appearance)
	if not appearance_result.ok:
		return appearance_result
	if AppearanceCatalog.has_disallowed_beard(appearance_result.event["appearance"]):
		return ActionResult.failure(REASON_BEARD_NOT_ALLOWED)
	var look: Dictionary = {}
	if raw_look != null:
		var look_result: ActionResult = SurvivorLook.check_document(raw_look)
		if not look_result.ok:
			return look_result
		look = look_result.event["look"]
		if look[SurvivorLook.KEY_SEX] != appearance_result.event["appearance"].get("sex", look[SurvivorLook.KEY_SEX]):
			return ActionResult.failure(REASON_LOOK_SEX_MISMATCH)
	var trait_result: ActionResult = traits.check_selection(raw_traits)
	if not trait_result.ok:
		return trait_result
	return ActionResult.success({
		CharacterProfile.KEY_NAME: name_result.event["name"],
		CharacterProfile.KEY_APPEARANCE: appearance_result.event["appearance"],
		CharacterProfile.KEY_TRAITS: trait_result.event[TraitRules.KEY_TRAITS],
		CharacterProfile.KEY_LOOK: look,
	})


## The profile described by a successful check_request() result.
static func profile_of(result: ActionResult) -> CharacterProfile:
	return CharacterProfile.create(str(result.event[CharacterProfile.KEY_NAME]), result.event[CharacterProfile.KEY_APPEARANCE] as Dictionary, PackedStringArray(result.event.get(CharacterProfile.KEY_TRAITS, PackedStringArray())), result.event.get(CharacterProfile.KEY_LOOK, {}) as Dictionary)


## The character of a player that never chose: the default name, the
## default option of every slot and no traits.
func default_profile() -> CharacterProfile:
	return CharacterProfile.create(settings.default_name, catalog.default_selection())


## A loaded profile brought in line with today's appearance and trait data
## (see AppearanceCatalog.restore_selection, TraitRules.restore_selection:
## a trait that no longer exists is dropped with a warning). The saved name
## is kept as it is, even if the name rules changed since.
func restore_profile(saved: CharacterProfile) -> CharacterProfile:
	var kept: PackedStringArray = traits.restore_selection(saved.traits)
	if kept.size() != saved.traits.size():
		GameLogger.warning("character", "saved traits that no longer exist were dropped", {"character_name": saved.name, "saved": ",".join(saved.traits), "kept": ",".join(kept), "operation": "restore_profile"})
	var appearance: Dictionary = catalog.restore_selection(saved.appearance)
	var look: Dictionary = _restore_look(saved, appearance)
	if AppearanceCatalog.has_disallowed_beard(appearance):
		GameLogger.warning("character", "saved beard not allowed (reset to none)", {"character_name": saved.name, "beard": appearance["beard"], "operation": "restore_profile"})
		appearance["beard"] = AppearanceCatalog.NO_BEARD
	return CharacterProfile.create(saved.name, appearance, kept, look)


## The saved detailed look, read back as the complete integer document. A
## character without one stays without one: nothing is derived from the 13
## slots. A look today's data no longer accepts is kept exactly as saved
## (never replaced by defaults) and logged; the presentation decides.
## A slot "sex" the save did not name takes the look's sex (CharacterProfile
## refuses a save where the two disagree).
func _restore_look(saved: CharacterProfile, appearance: Dictionary) -> Dictionary:
	if not saved.has_look():
		return {}
	var checked: ActionResult = SurvivorLook.check_document(saved.look)
	if not checked.ok:
		GameLogger.warning("character", "saved look is no longer valid (kept unchanged)", {"character_name": saved.name, "reason": checked.reason, "operation": "restore_profile"})
		return saved.look.duplicate(true)
	var look: Dictionary = checked.event["look"]
	if not saved.appearance.has("sex"):
		appearance["sex"] = look[SurvivorLook.KEY_SEX]
	return look


## The same character without its traits: the next character of a player
## where nobody creates characters (the name and look carry over, the traits
## end with the character that had them).
static func without_traits(profile: CharacterProfile) -> CharacterProfile:
	return CharacterProfile.create(profile.name, profile.appearance, PackedStringArray(), profile.look)
