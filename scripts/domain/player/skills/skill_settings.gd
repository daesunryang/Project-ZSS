class_name SkillSettings
extends Resource
## Player skill levels (F-9, notes/feature-plan-2026-11-20.md FD-3, FD-8):
## which skills exist, how much experience each level takes, how much a
## level lowers material costs and how much experience an action gives.
## Defaults in `res://data/tuning/skill_settings.tres`. Every number is
## PROVISIONAL (docs/15 §19, F9-001..F9-006) except the reduction rule the
## user set: "10레벨, 최대 50% 감소", "소수점은 올림".
##
## Every skill uses the same level curve. The skills themselves are listed
## once for the whole game in SkillCatalog (NPC definitions use the same
## ids); `skill_ids` says which of them players have, by default all.
## Saves and the network carry skills by id.
##
## Skills of this list (notes/skills-traits.md, 2026-11-30): the numbers of
## the experience per action and of fitness and strength are PROVISIONAL
## (docs/15 §34.1, SK-001..). A level of a skill other than construction and
## repair changes nothing yet.

const DEFAULT_PATH: String = "res://data/tuning/skill_settings.tres"
const SKILL_ID_PATTERN: String = "^[a-z][a-z0-9_]*$"
const MIN_LEVEL: int = 1

## The skills a player has, by stable id (save and network key).
## Every id must be one of SkillCatalog; by default every skill of it.
@export var skill_ids: PackedStringArray = SkillCatalog.ids()
## Highest level of every skill (FD-8: 10).
@export_range(2, 100) var max_level: int = 10
## Total experience needed to REACH level 2, 3, ... max_level (so
## max_level - 1 values, strictly increasing). Experience never goes above
## the last value. PROVISIONAL (docs/15 F9-001).
@export var level_xp: PackedInt32Array = PackedInt32Array([100, 250, 450, 700, 1000, 1400, 1900, 2500, 3200])
## Material reduction at max_level in whole percent (FD-8: 50). Level 1 has
## none; every level between adds the same share (50 / 9 = about 5.6% per
## level with 10 levels). Each reduced quantity is rounded UP and never
## drops below 1 (SkillRules.reduced_quantity).
@export_range(0, 99) var max_cost_reduction_percent: int = 50
## Experience of the construction skill for each worker who finishes the
## work on a structure. PROVISIONAL (docs/15 F9-003).
@export_range(0, 100000) var building_xp_per_structure: int = 10
## Experience of the repair skill for one finished repair (F-10 calls
## SkillService.record_repair_done). PROVISIONAL (docs/15 F9-004).
@export_range(0, 100000) var repair_xp_per_repair: int = 10

@export_group("Experience per action (docs/15 SK-003, PROVISIONAL)")
## Melee experience for a swing that hits something.
@export_range(0, 100000) var melee_xp_per_hit: int = 2
## Medical experience for one treatment that worked (a bandage that stopped
## bleeding, a cure), on oneself, another player or an NPC.
@export_range(0, 100000) var medical_xp_per_treatment: int = 5
## Cooking experience for one piece of food cooked at a fire (docs/15 §56;
## what a recipe gives is in its RecipeDefinition).
@export_range(0, 100000) var cooking_xp_per_grilled_item: int = 2
## Seconds of accepted running (action time) that give 1 running
## experience. 0 = running gives none.
@export_range(0.0, 86400.0, 0.1, "suffix:s") var sprint_sec_per_running_xp: float = 10.0
## Seconds of moving while lying prone (action time) that give 1 stealth
## experience. 0 = crawling gives none.
@export_range(0.0, 86400.0, 0.1, "suffix:s") var crawl_sec_per_stealth_xp: float = 10.0

@export_group("Fitness and strength (docs/15 SK-004, PROVISIONAL)")
## Seconds of accepted running (action time) that raise fitness by 1.
## 0 = running does not raise it.
@export_range(0.0, 86400.0, 0.1, "suffix:s") var sprint_sec_per_fitness_xp: float = 30.0
## Strength gained by each worker who finishes the work on a structure.
@export_range(0, 100000) var strength_xp_per_structure: int = 2
## Strength gained by one melee swing (hit or miss: the effort counts).
@export_range(0, 100000) var strength_xp_per_swing: int = 1
## How often (calendar hours) the server looks at every online player's
## hunger for the loss below. 0 = fitness and strength never fall.
@export_range(0.0, 240.0, 0.25, "suffix:h") var condition_check_period_world_hours: float = 1.0
## Fitness and strength each lose this much at a check at which the
## player's hunger is in the DANGER category (1 per hour = 24 per day).
@export_range(0, 100000) var condition_loss_xp_per_check: int = 1


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if skill_ids.is_empty():
		errors.append("skill settings need at least one skill id")
	var seen: Dictionary[String, bool] = {}
	var pattern: RegEx = RegEx.create_from_string(SKILL_ID_PATTERN)
	for skill_id: String in skill_ids:
		if pattern.search(skill_id) == null:
			errors.append("skill id '%s' must be snake_case" % skill_id)
		elif not SkillCatalog.has_skill(skill_id):
			errors.append("skill id '%s' is not in the skill catalog" % skill_id)
		if seen.has(skill_id):
			errors.append("skill id '%s' is listed twice" % skill_id)
		seen[skill_id] = true
	if max_level < 2:
		errors.append("skill max_level must be >= 2")
	elif level_xp.size() != max_level - 1:
		errors.append("skill level_xp needs max_level - 1 = %d values (has %d)" % [max_level - 1, level_xp.size()])
	var previous: int = 0
	for value: int in level_xp:
		if value <= previous:
			errors.append("skill level_xp must be > 0 and strictly increasing")
			break
		previous = value
	if max_cost_reduction_percent < 0 or max_cost_reduction_percent > 99:
		errors.append("skill max_cost_reduction_percent must be 0..99")
	for amount: int in [building_xp_per_structure, repair_xp_per_repair, melee_xp_per_hit, medical_xp_per_treatment, cooking_xp_per_grilled_item, strength_xp_per_structure, strength_xp_per_swing, condition_loss_xp_per_check]:
		if amount < 0:
			errors.append("skill experience per action must be >= 0")
			break
	for seconds: float in [sprint_sec_per_running_xp, crawl_sec_per_stealth_xp, sprint_sec_per_fitness_xp, condition_check_period_world_hours]:
		if not is_finite(seconds) or seconds < 0.0:
			errors.append("skill time amounts must be finite and >= 0")
			break
	return errors


func has_skill(skill_id: String) -> bool:
	return skill_ids.has(skill_id)


## Experience at which a skill is at max_level (the experience cap).
func max_xp() -> int:
	return level_xp[level_xp.size() - 1] if not level_xp.is_empty() else 0


static func load_or_default(path: String = DEFAULT_PATH) -> SkillSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is SkillSettings:
		return loaded as SkillSettings
	GameLogger.warning("config", "skill settings missing, using defaults", {"path": path, "operation": "load_settings"})
	return SkillSettings.new()
