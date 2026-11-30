class_name StatusPresentationFormatter
extends RefCounted
## Text, colours and sizes of the status indicator icons on the HUD (docs/11
## "상태 지표 아이콘"). Pure: ClientView builds its icon nodes from
## build_icons(). The icons are placeholders (a rounded box with a short
## Korean label), not final art. The numbers here are look only and
## PROVISIONAL (docs/15 SS-012).

const STATUS_NAMES: Dictionary[String, String] = {
	StatusKind.HUNGER: "허기",
	StatusKind.THIRST: "갈증",
	StatusKind.FATIGUE: "피로",
	StatusKind.STAMINA: "지구력",
	StatusKind.TEMPERATURE: "체온",
	StatusKind.STRESS: "스트레스",
	StatusKind.INFECTION: "감염",
	StatusKind.INJURY: "부상",
	StatusKind.FEAR: "공포",
	StatusKind.DEPRESSION: "우울",
	StatusKind.BOREDOM: "지루함",
	StatusKind.PAIN: "통증",
	StatusKind.BLEEDING: "출혈",
	StatusKind.ENCUMBRANCE: "무거운 짐",
	StatusKind.WETNESS: "젖음",
	StatusKind.NAUSEA: "메스꺼움",
	StatusKind.DRUNKENNESS: "취함",
}
## The one or two letters inside an icon.
const STATUS_GLYPHS: Dictionary[String, String] = {
	StatusKind.HUNGER: "허기",
	StatusKind.THIRST: "갈증",
	StatusKind.FATIGUE: "피로",
	StatusKind.STAMINA: "지구",
	StatusKind.TEMPERATURE: "체온",
	StatusKind.STRESS: "긴장",
	StatusKind.INFECTION: "감염",
	StatusKind.INJURY: "부상",
	StatusKind.FEAR: "공포",
	StatusKind.DEPRESSION: "우울",
	StatusKind.BOREDOM: "지루",
	StatusKind.PAIN: "통증",
	StatusKind.BLEEDING: "출혈",
	StatusKind.ENCUMBRANCE: "짐",
	StatusKind.WETNESS: "젖음",
	StatusKind.NAUSEA: "메슥",
	StatusKind.DRUNKENNESS: "취함",
}
## Indexed by StatusKind.Level ("" for OK: such an icon is not shown).
const LEVEL_NAMES: PackedStringArray = ["", "주의", "위험", "심각"]
## Icon background, indexed by StatusKind.Level (OK is never drawn).
const LEVEL_COLORS: Array[Color] = [
	Color(0.0, 0.0, 0.0, 0.0),
	Color(0.80, 0.66, 0.10, 0.92),
	Color(0.86, 0.42, 0.08, 0.92),
	Color(0.78, 0.12, 0.12, 0.95),
]
const ICON_TEXT_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)
const ICON_MIN_SIZE_PX: Vector2 = Vector2(44.0, 26.0)
const ICON_CORNER_RADIUS_PX: int = 6
const ICON_FONT_SIZE_PX: int = 14
const ICON_SEPARATION_PX: int = 4

const KEY_STATUS_ID: String = "status_id"
const KEY_NAME: String = "name"
const KEY_GLYPH: String = "glyph"
const KEY_LEVEL: String = "level"
const KEY_LEVEL_NAME: String = "level_name"
const KEY_COLOR: String = "color"


static func status_name(status_id: String) -> String:
	return STATUS_NAMES.get(status_id, status_id)


static func level_name(level: int) -> String:
	return LEVEL_NAMES[level] if level >= 0 and level < LEVEL_NAMES.size() else ""


## One entry per indicator that is at caution or worse, in StatusKind.IDS
## order: {status_id, name, glyph, level, level_name, color}. `levels` is
## ClientStatusState.levels ({status id: 1..3}); anything else is skipped.
static func build_icons(levels: Dictionary) -> Array[Dictionary]:
	var icons: Array[Dictionary] = []
	for status_id: String in StatusKind.IDS:
		var level: int = int(levels.get(status_id, StatusKind.Level.OK))
		if level <= StatusKind.Level.OK or not StatusKind.is_valid_level(level):
			continue
		icons.append({
			KEY_STATUS_ID: status_id,
			KEY_NAME: status_name(status_id),
			KEY_GLYPH: str(STATUS_GLYPHS.get(status_id, status_id)),
			KEY_LEVEL: level,
			KEY_LEVEL_NAME: level_name(level),
			KEY_COLOR: LEVEL_COLORS[level],
		})
	return icons


## "공포 위험, 출혈 주의": the same icons as words (logs, tests, a later
## tooltip). "" when every indicator is fine.
static func summary(levels: Dictionary) -> String:
	var parts: PackedStringArray = []
	for icon: Dictionary in build_icons(levels):
		parts.append("%s %s" % [icon[KEY_NAME], icon[KEY_LEVEL_NAME]])
	return ", ".join(parts)
