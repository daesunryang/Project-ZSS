class_name SkillPresentationFormatter
extends RefCounted
## HUD text of the local player's skill levels (F-9). Pure: rows in, lines
## out. Rows are ClientSkillState.rows (SkillService.rows_of format): the
## server sends a row only for a skill that has experience, so a new
## character shows no skill line at all.

## Display names of the skills of SkillCatalog (notes/skills-traits.md).
const SKILL_NAMES: Dictionary[String, String] = {
	SkillCatalog.FITNESS: "체력",
	SkillCatalog.STRENGTH: "근력",
	SkillCatalog.RUNNING: "달리기",
	SkillCatalog.STEALTH: "은신",
	SkillCatalog.MELEE: "근접",
	SkillCatalog.SHOOTING: "사격",
	SkillCatalog.FORAGING: "채집",
	SkillCatalog.FISHING: "낚시",
	SkillCatalog.TRAPPING: "함정",
	SkillCatalog.TRACKING: "추적",
	SkillCatalog.BUTCHERY: "도축",
	SkillCatalog.HUSBANDRY: "축산",
	SkillCatalog.FARMING: "농사",
	SkillCatalog.CARPENTRY: "목공",
	SkillCatalog.CONSTRUCTION: "건축",
	SkillCatalog.WELDING: "금속용접",
	SkillCatalog.JEWELCRAFT: "세공",
	SkillCatalog.TAILORING: "재봉술",
	SkillCatalog.ELECTRICAL: "전기",
	SkillCatalog.VEHICLE_MECHANICS: "차량정비",
	SkillCatalog.REPAIR: "설비 수리",
	SkillCatalog.CRAFTING: "제작",
	SkillCatalog.COOKING: "요리",
	SkillCatalog.MEDICAL: "의료",
	SkillCatalog.SOCIAL: "사교",
}
const SEPARATOR: String = " | "
## Skills on one HUD line: with every skill trained the list is
## ceil(25 / 3) = 9 lines instead of one line nobody can read.
const SKILLS_PER_LINE: int = 3


## Display name of a skill (its id when it has none).
static func skill_name(skill_id: String) -> String:
	return SKILL_NAMES.get(skill_id, skill_id)


## The skills that have experience, SKILLS_PER_LINE to a line:
## "건축 Lv 3 (경험치 260/450) | 설비 수리 Lv 10 (최고)". Nothing while the
## server has told nothing or no skill has experience.
static func build_skill_lines(rows: Array[Dictionary]) -> PackedStringArray:
	var lines: PackedStringArray = []
	var parts: PackedStringArray = []
	for row: Dictionary in rows:
		if int(row.get(SkillService.KEY_XP, 0)) <= 0:
			continue
		parts.append(skill_text(row))
		if parts.size() == SKILLS_PER_LINE:
			lines.append(SEPARATOR.join(parts))
			parts = PackedStringArray()
	if not parts.is_empty():
		lines.append(SEPARATOR.join(parts))
	return lines


static func skill_text(row: Dictionary) -> String:
	var name_text: String = skill_name(str(row.get(SkillService.KEY_SKILL_ID, "")))
	var level: int = int(row.get(SkillService.KEY_LEVEL, SkillSettings.MIN_LEVEL))
	var next_xp: int = int(row.get(SkillService.KEY_NEXT_LEVEL_XP, SkillRules.NO_NEXT_LEVEL))
	if next_xp == SkillRules.NO_NEXT_LEVEL:
		return "%s Lv %d (최고)" % [name_text, level]
	return "%s Lv %d (경험치 %d/%d)" % [name_text, level, int(row.get(SkillService.KEY_XP, 0)), next_xp]
