class_name PlayerSkills
extends RefCounted
## The skill experience of one player's current character (F-9): skill id ->
## experience, 0..SkillSettings.max_xp(). A skill without an entry has 0
## (level 1). Saved as the "skills" fragment of the player file
## (SkillService.to_player_fragment).
##
## Fragment format (schema 2): {"schema_version": 2, "xp": {skill id: int}}.
## Schema 1 (F-9) had the same shape with the skill ids of that time; it is
## still read: its ids are moved to today's (SkillCatalog.LEGACY_PLAYER_IDS,
## "building" -> "construction"). When a fragment holds both the old and
## the new id of one skill their experience is added.

const SCHEMA_VERSION: int = 2
const LEGACY_SCHEMA_VERSION: int = 1
const KEY_XP: String = "xp"

var xp: Dictionary[String, int] = {}


func xp_of(skill_id: String) -> int:
	return int(xp.get(skill_id, 0))


func to_dict() -> Dictionary:
	var saved: Dictionary = {}
	for skill_id: String in xp:
		saved[skill_id] = xp[skill_id]
	return {"schema_version": SCHEMA_VERSION, KEY_XP: saved}


## [PlayerSkills or null, errors]. Skills the settings no longer list are
## dropped with a warning (a removed skill must not make a save unloadable);
## experience above the cap is lowered to it.
static func from_dict(data: Dictionary, settings: SkillSettings) -> Array:
	var errors: PackedStringArray = []
	if not data.has("schema_version") or not ItemInstance.is_integer_value(data["schema_version"]) or int(data["schema_version"]) not in [LEGACY_SCHEMA_VERSION, SCHEMA_VERSION]:
		errors.append("unsupported skills schema_version")
		return [null, errors]
	var legacy: bool = int(data["schema_version"]) == LEGACY_SCHEMA_VERSION
	if typeof(data.get(KEY_XP, null)) != TYPE_DICTIONARY:
		errors.append("skills xp must be an object")
		return [null, errors]
	var skills: PlayerSkills = PlayerSkills.new()
	var saved: Dictionary = data[KEY_XP]
	for key: Variant in saved:
		var saved_id: String = str(key)
		var value: Variant = saved[key]
		if not ItemInstance.is_integer_value(value) or int(value) < 0:
			errors.append("skill %s xp must be an integer >= 0" % saved_id)
			continue
		var skill_id: String = SkillCatalog.current_player_id(saved_id) if legacy else saved_id
		if not settings.has_skill(skill_id):
			GameLogger.warning("skills", "saved experience of an unknown skill dropped", {"skill_id": saved_id, "operation": "restore_skills"})
			continue
		# Capped before the sum, so two huge values cannot overflow.
		skills.xp[skill_id] = mini(skills.xp_of(skill_id) + mini(int(value), settings.max_xp()), settings.max_xp())
	if not errors.is_empty():
		return [null, errors]
	return [skills, errors]
