class_name SkillCatalog
extends RefCounted
## The one list of skills of the game (notes/skills-traits.md, docs/14
## "SkillCatalog"). NPC definitions (NpcDefinition.skill_values, 0..1) and
## player skills (PlayerSkills, experience) name their skills with these
## ids. Static data, no state: an id is a save and network key, so it is
## never renamed without an entry in the legacy maps below.
##
## Kinds:
##   trained      gains experience from actions and never loses it.
##   conditioned  fitness and strength: they drift up with exercise and work
##                and down with hunger (SkillService.change_condition).
##
## A skill being listed here does not mean the game uses it yet: which
## skills have an action that gives experience is in docs/15 §34.1.

const GROUP_BODY: String = "body"
const GROUP_COMBAT: String = "combat"
const GROUP_SURVIVAL: String = "survival"
const GROUP_HANDCRAFT: String = "handcraft"
const GROUP_PEOPLE: String = "people"
const GROUPS: PackedStringArray = [GROUP_BODY, GROUP_COMBAT, GROUP_SURVIVAL, GROUP_HANDCRAFT, GROUP_PEOPLE]

const KIND_TRAINED: String = "trained"
const KIND_CONDITIONED: String = "conditioned"

const FITNESS: String = "fitness"
const STRENGTH: String = "strength"
const RUNNING: String = "running"
const STEALTH: String = "stealth"
const MELEE: String = "melee"
const SHOOTING: String = "shooting"
const FORAGING: String = "foraging"
const FISHING: String = "fishing"
const TRAPPING: String = "trapping"
const TRACKING: String = "tracking"
const BUTCHERY: String = "butchery"
const HUSBANDRY: String = "husbandry"
const FARMING: String = "farming"
const CARPENTRY: String = "carpentry"
const CONSTRUCTION: String = "construction"
const WELDING: String = "welding"
const JEWELCRAFT: String = "jewelcraft"
const TAILORING: String = "tailoring"
const ELECTRICAL: String = "electrical"
const VEHICLE_MECHANICS: String = "vehicle_mechanics"
const REPAIR: String = "repair"
const CRAFTING: String = "crafting"
const COOKING: String = "cooking"
const MEDICAL: String = "medical"
const SOCIAL: String = "social"

## Every skill in display order: [id, group, kind].
const ENTRIES: Array[Array] = [
	[FITNESS, GROUP_BODY, KIND_CONDITIONED],
	[STRENGTH, GROUP_BODY, KIND_CONDITIONED],
	[RUNNING, GROUP_BODY, KIND_TRAINED],
	[STEALTH, GROUP_BODY, KIND_TRAINED],
	[MELEE, GROUP_COMBAT, KIND_TRAINED],
	[SHOOTING, GROUP_COMBAT, KIND_TRAINED],
	[FORAGING, GROUP_SURVIVAL, KIND_TRAINED],
	[FISHING, GROUP_SURVIVAL, KIND_TRAINED],
	[TRAPPING, GROUP_SURVIVAL, KIND_TRAINED],
	[TRACKING, GROUP_SURVIVAL, KIND_TRAINED],
	[BUTCHERY, GROUP_SURVIVAL, KIND_TRAINED],
	[HUSBANDRY, GROUP_SURVIVAL, KIND_TRAINED],
	[FARMING, GROUP_SURVIVAL, KIND_TRAINED],
	[CARPENTRY, GROUP_HANDCRAFT, KIND_TRAINED],
	[CONSTRUCTION, GROUP_HANDCRAFT, KIND_TRAINED],
	[WELDING, GROUP_HANDCRAFT, KIND_TRAINED],
	[JEWELCRAFT, GROUP_HANDCRAFT, KIND_TRAINED],
	[TAILORING, GROUP_HANDCRAFT, KIND_TRAINED],
	[ELECTRICAL, GROUP_HANDCRAFT, KIND_TRAINED],
	[VEHICLE_MECHANICS, GROUP_HANDCRAFT, KIND_TRAINED],
	[REPAIR, GROUP_HANDCRAFT, KIND_TRAINED],
	[CRAFTING, GROUP_HANDCRAFT, KIND_TRAINED],
	[COOKING, GROUP_HANDCRAFT, KIND_TRAINED],
	[MEDICAL, GROUP_HANDCRAFT, KIND_TRAINED],
	[SOCIAL, GROUP_PEOPLE, KIND_TRAINED],
]
const ENTRY_ID: int = 0
const ENTRY_GROUP: int = 1
const ENTRY_KIND: int = 2

## Ids a player's saved skills had before this list (PlayerSkills schema 1)
## -> today's id.
const LEGACY_PLAYER_IDS: Dictionary[String, String] = {
	"building": CONSTRUCTION,
}
## Ids the NPC definitions had before this list (NpcDefinition "skill_" +
## name properties) -> today's id. NPC skills are definition data, never
## saved, so this map documents the move and serves tools and tests.
const LEGACY_NPC_IDS: Dictionary[String, String] = {
	"combat": MELEE,
	"maintenance": REPAIR,
}


## Every skill id, in display order.
static func ids() -> PackedStringArray:
	var result: PackedStringArray = []
	for entry: Array in ENTRIES:
		result.append(str(entry[ENTRY_ID]))
	return result


static func has_skill(skill_id: String) -> bool:
	return _entry_of(skill_id).size() > 0


## Group of a skill ("" for an unknown id).
static func group_of(skill_id: String) -> String:
	var entry: Array = _entry_of(skill_id)
	return "" if entry.is_empty() else str(entry[ENTRY_GROUP])


## Kind of a skill ("" for an unknown id).
static func kind_of(skill_id: String) -> String:
	var entry: Array = _entry_of(skill_id)
	return "" if entry.is_empty() else str(entry[ENTRY_KIND])


## True for fitness and strength: no action "trains" them directly.
static func is_conditioned(skill_id: String) -> bool:
	return kind_of(skill_id) == KIND_CONDITIONED


## The skill ids of one group, in display order.
static func ids_of_group(group: String) -> PackedStringArray:
	var result: PackedStringArray = []
	for entry: Array in ENTRIES:
		if str(entry[ENTRY_GROUP]) == group:
			result.append(str(entry[ENTRY_ID]))
	return result


## Today's id of a skill id found in a player's schema 1 fragment.
static func current_player_id(saved_id: String) -> String:
	return LEGACY_PLAYER_IDS.get(saved_id, saved_id)


## Today's id of a skill name of the old NPC definitions.
static func current_npc_id(old_name: String) -> String:
	return LEGACY_NPC_IDS.get(old_name, old_name)


static func _entry_of(skill_id: String) -> Array:
	for entry: Array in ENTRIES:
		if str(entry[ENTRY_ID]) == skill_id:
			return entry
	return []
