class_name TraitPresentationFormatter
extends RefCounted
## Texts of the trait picker on the character creation screen (docs/11
## "특성 고르기"). Pure: no nodes. The names and descriptions of traits come
## from the data (TraitDefinition); this class only builds the lines around
## them.

const GROUP_TITLES: Dictionary[String, String] = {
	TraitDefinition.KIND_GOOD: "좋은 특성",
	TraitDefinition.KIND_SKILL: "능력 특성",
	TraitDefinition.KIND_BAD: "나쁜 특성",
}
## Minus sign (U+2212) for a trait that costs points, plus for one that
## gives points.
const COST_SIGN: String = "−"
const GAIN_SIGN: String = "+"
## The HUD line of the own traits.
const HUD_PREFIX: String = "특성: "
const HUD_INDENT: String = "      "
const NAME_SEPARATOR: String = ", "
const TRAITS_PER_LINE: int = 4
const HANGUL_FIRST: int = 0xAC00
const HANGUL_LAST: int = 0xD7A3
const HANGUL_FINALS: int = 28


## Title of a group of the picker (the kind itself for an unknown kind).
static func group_title(kind: String) -> String:
	return GROUP_TITLES.get(kind, kind)


## What choosing the trait does to the points: "−3" for a trait that costs
## 3, "+2" for a trait that gives 2.
static func format_cost(point_cost: int) -> String:
	if point_cost > 0:
		return "%s%d" % [COST_SIGN, point_cost]
	return "%s%d" % [GAIN_SIGN, -point_cost]


## The line with the points that are left.
static func format_points(remaining: int) -> String:
	return "남은 포인트: %d" % remaining


## Why the character cannot be created with this many points ("" when it
## can).
static func format_points_problem(remaining: int) -> String:
	if remaining >= 0:
		return ""
	return "포인트가 %d 모자랍니다. 나쁜 특성을 더 고르거나 좋은 특성을 빼세요." % -remaining


## Why a trait cannot be chosen now: it excludes a chosen trait
## (`other_name` is that trait's name), e.g. "새가슴과 함께 고를 수 없음".
static func format_conflict(other_name: String) -> String:
	return "%s%s 함께 고를 수 없음" % [other_name, _with_particle(other_name)]


## Why no more traits can be chosen.
static func format_too_many(max_traits: int) -> String:
	return "특성은 %d개까지 고를 수 있음" % max_traits


## Text for a trait reason code of a refused creation ("" for a code that
## is not about traits).
static func format_reason(reason: String) -> String:
	match reason:
		TraitRules.REASON_POINTS_NEGATIVE:
			return "특성 포인트가 모자랍니다."
		TraitRules.REASON_CONFLICT:
			return "함께 고를 수 없는 특성이 있습니다."
		TraitRules.REASON_TOO_MANY:
			return "특성을 너무 많이 골랐습니다."
		TraitRules.REASON_DUPLICATE:
			return "같은 특성을 두 번 골랐습니다."
		TraitRules.REASON_UNKNOWN:
			return "서버가 모르는 특성입니다. 게임 버전을 확인하세요."
	return ""


## The HUD lines of the own character's traits: "특성: 손맛, 담력, 새가슴",
## TRAITS_PER_LINE names to a line. Nothing for a character without traits.
## A trait the data does not know is shown by its id.
static func build_trait_lines(trait_ids: PackedStringArray, catalog: TraitCatalog) -> PackedStringArray:
	var lines: PackedStringArray = []
	var names: PackedStringArray = []
	for trait_id: String in trait_ids:
		var definition: TraitDefinition = catalog.get_definition(trait_id) if catalog != null else null
		names.append(definition.display_name if definition != null else trait_id)
		if names.size() == TRAITS_PER_LINE:
			lines.append((HUD_PREFIX if lines.is_empty() else HUD_INDENT) + NAME_SEPARATOR.join(names))
			names = PackedStringArray()
	if not names.is_empty():
		lines.append((HUD_PREFIX if lines.is_empty() else HUD_INDENT) + NAME_SEPARATOR.join(names))
	return lines


## "과" after a final consonant, "와" after a vowel (Hangul syllables only;
## anything else gets "와").
static func _with_particle(word: String) -> String:
	if word.is_empty():
		return "와"
	var last: int = word.unicode_at(word.length() - 1)
	if last < HANGUL_FIRST or last > HANGUL_LAST:
		return "와"
	return "와" if (last - HANGUL_FIRST) % HANGUL_FINALS == 0 else "과"
