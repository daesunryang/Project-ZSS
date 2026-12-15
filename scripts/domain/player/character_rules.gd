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
func check_request(raw_name: Variant, raw_appearance: Variant, raw_traits: Variant = []) -> ActionResult:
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
	var trait_result: ActionResult = traits.check_selection(raw_traits)
	if not trait_result.ok:
		return trait_result
	return ActionResult.success({
		CharacterProfile.KEY_NAME: name_result.event["name"],
		CharacterProfile.KEY_APPEARANCE: appearance_result.event["appearance"],
		CharacterProfile.KEY_TRAITS: trait_result.event[TraitRules.KEY_TRAITS],
	})


## The profile described by a successful check_request() result.
static func profile_of(result: ActionResult) -> CharacterProfile:
	return CharacterProfile.create(str(result.event[CharacterProfile.KEY_NAME]), result.event[CharacterProfile.KEY_APPEARANCE] as Dictionary, PackedStringArray(result.event.get(CharacterProfile.KEY_TRAITS, PackedStringArray())))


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
	if AppearanceCatalog.has_disallowed_beard(appearance):
		GameLogger.warning("character", "saved beard not allowed (reset to none)", {"character_name": saved.name, "beard": appearance["beard"], "operation": "restore_profile"})
		appearance["beard"] = AppearanceCatalog.NO_BEARD
	return CharacterProfile.create(saved.name, appearance, kept)


## The same character without its traits: the next character of a player
## where nobody creates characters (the name and look carry over, the traits
## end with the character that had them).
static func without_traits(profile: CharacterProfile) -> CharacterProfile:
	return CharacterProfile.create(profile.name, profile.appearance)
