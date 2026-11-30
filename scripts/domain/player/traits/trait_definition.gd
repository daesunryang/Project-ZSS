class_name TraitDefinition
extends Resource
## Static definition of one character trait (docs/14 "TraitDefinition",
## notes/skills-traits.md §5). Data only: one `.tres` per trait in
## `res://resources/definitions/traits/`, loaded by TraitCatalog. A
## character stores the ids of its traits (CharacterProfile.traits), never
## the Resource.
##
## A trait is chosen when a character is created: a good or skill trait
## costs points, a bad trait gives points, and the total must not be
## negative (TraitRules). Every cost and every effect value is PROVISIONAL
## (docs/15 §34.3).

const KIND_GOOD: String = "good"
const KIND_SKILL: String = "skill"
const KIND_BAD: String = "bad"
## Display order of the kinds.
const KINDS: PackedStringArray = [KIND_GOOD, KIND_SKILL, KIND_BAD]
const NAME_MAX_LENGTH: int = 24
const DESCRIPTION_MAX_LENGTH: int = 80
## Longest id a request or a save may carry.
const ID_MAX_LENGTH: int = 48
const MAX_ABS_POINT_COST: int = 20
## A multiplier outside this range is a typing error, not a tuning value.
const MIN_MULTIPLIER: float = 0.1
const MAX_MULTIPLIER: float = 4.0
const MAX_ABS_AMOUNT: float = 100.0

## Stable snake_case id. Saved with every character that has the trait:
## never rename it.
@export var trait_id: String = ""
## The trait's name, as shown to players.
@export var display_name: String = ""
## One short sentence for the creation screen.
@export var description: String = ""
## One of KINDS. "skill" traits are good traits that raise skills.
@export var kind: String = KIND_GOOD
## Points the trait costs (> 0: good and skill traits) or gives (< 0: bad
## traits).
@export var point_cost: int = 0
## Traits that cannot be chosen together with this one. The catalog checks
## that every pair is listed on both sides.
@export var excludes: PackedStringArray = []
## {TraitEffect key: float}. See TraitEffect for the unit of each key.
@export var effects: Dictionary = {}
## {SkillCatalog id: level a new character starts that skill at}.
@export var skill_start_levels: Dictionary = {}
## {SkillCatalog id: multiplier on the experience that skill gains}.
@export var skill_xp_multipliers: Dictionary = {}
## Jobs that have this trait from the start. Players have no job system
## yet: the field is data only and nothing reads it (docs/15 §34.3).
@export var job_ids: PackedStringArray = []


func is_bad() -> bool:
	return kind == KIND_BAD


## The value of one effect key (the key's neutral value when absent).
func effect(key: String) -> float:
	return float(effects.get(key, TraitEffect.neutral_value(key)))


## Errors of this definition alone (references to other traits are checked
## by TraitCatalog.validate).
func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not ItemInstance.is_valid_definition_id(trait_id) or trait_id.length() > ID_MAX_LENGTH:
		errors.append("trait_id '%s' must be snake_case of at most %d characters" % [trait_id, ID_MAX_LENGTH])
	if display_name.strip_edges().is_empty() or display_name.length() > NAME_MAX_LENGTH:
		errors.append("trait %s: display_name must have 1..%d characters" % [trait_id, NAME_MAX_LENGTH])
	if description.strip_edges().is_empty() or description.length() > DESCRIPTION_MAX_LENGTH:
		errors.append("trait %s: description must have 1..%d characters" % [trait_id, DESCRIPTION_MAX_LENGTH])
	if not KINDS.has(kind):
		errors.append("trait %s: unknown kind '%s'" % [trait_id, kind])
	elif (kind == KIND_BAD and point_cost >= 0) or (kind != KIND_BAD and point_cost <= 0):
		errors.append("trait %s: a bad trait gives points (< 0), the others cost points (> 0)" % trait_id)
	if absi(point_cost) > MAX_ABS_POINT_COST:
		errors.append("trait %s: point_cost must be within -%d..%d" % [trait_id, MAX_ABS_POINT_COST, MAX_ABS_POINT_COST])
	var seen: Dictionary[String, bool] = {}
	for other_id: String in excludes:
		if other_id == trait_id or seen.has(other_id) or not ItemInstance.is_valid_definition_id(other_id):
			errors.append("trait %s: excludes must be different ids of other traits ('%s')" % [trait_id, other_id])
		seen[other_id] = true
	for key: Variant in effects:
		var value: Variant = effects[key]
		if typeof(key) != TYPE_STRING or not TraitEffect.is_known(key as String):
			errors.append("trait %s: unknown effect key '%s'" % [trait_id, str(key)])
			continue
		if not _is_number(value):
			errors.append("trait %s: effect %s must be a finite number" % [trait_id, key])
		elif TraitEffect.is_multiplier(key as String) and not _is_multiplier(float(value)):
			errors.append("trait %s: effect %s must be within %s..%s" % [trait_id, key, MIN_MULTIPLIER, MAX_MULTIPLIER])
		elif absf(float(value)) > MAX_ABS_AMOUNT:
			errors.append("trait %s: effect %s is out of range" % [trait_id, key])
	for key: Variant in skill_start_levels:
		var level: Variant = skill_start_levels[key]
		if typeof(key) != TYPE_STRING or not SkillCatalog.has_skill(key as String):
			errors.append("trait %s: unknown skill '%s' in skill_start_levels" % [trait_id, str(key)])
		elif not ItemInstance.is_integer_value(level) or int(level) <= SkillSettings.MIN_LEVEL:
			errors.append("trait %s: start level of %s must be an integer above %d" % [trait_id, key, SkillSettings.MIN_LEVEL])
	for key: Variant in skill_xp_multipliers:
		var factor: Variant = skill_xp_multipliers[key]
		if typeof(key) != TYPE_STRING or not SkillCatalog.has_skill(key as String):
			errors.append("trait %s: unknown skill '%s' in skill_xp_multipliers" % [trait_id, str(key)])
		elif not _is_number(factor) or not _is_multiplier(float(factor)):
			errors.append("trait %s: xp multiplier of %s must be within %s..%s" % [trait_id, key, MIN_MULTIPLIER, MAX_MULTIPLIER])
	for job_id: String in job_ids:
		if not ItemInstance.is_valid_definition_id(job_id):
			errors.append("trait %s: job id '%s' must be snake_case" % [trait_id, job_id])
	return errors


static func _is_number(value: Variant) -> bool:
	return (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) and is_finite(float(value))


static func _is_multiplier(value: float) -> bool:
	return value >= MIN_MULTIPLIER and value <= MAX_MULTIPLIER
