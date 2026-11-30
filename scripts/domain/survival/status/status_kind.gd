class_name StatusKind
extends RefCounted
## The status indicators of a player character and their four display
## levels (notes/skills-traits.md §4, docs/02 "상태 지표"). Static data: an id
## is a save and network key and is never renamed.
##
## Two kinds of indicator:
##   derived  read from state another system owns (SurvivalService vitals);
##            StatusService stores nothing for them.
##   stored   a value 0..StatusRules.VALUE_MAX that StatusService keeps and
##            saves (PlayerStatus).
## The owner of a character is told the LEVEL of each indicator only, never
## the value behind it.

## 0 = fine ... 3 = worst. The integer is the network value.
enum Level { OK, CAUTION, DANGER, CRITICAL }

const LEVEL_NAMES: PackedStringArray = ["ok", "caution", "danger", "critical"]

const HUNGER: String = "hunger"
const THIRST: String = "thirst"
const FATIGUE: String = "fatigue"
const STAMINA: String = "stamina"
const TEMPERATURE: String = "temperature"
const STRESS: String = "stress"
const INFECTION: String = "infection"
const INJURY: String = "injury"
const FEAR: String = "fear"
const DEPRESSION: String = "depression"
const BOREDOM: String = "boredom"
const PAIN: String = "pain"
const BLEEDING: String = "bleeding"
const ENCUMBRANCE: String = "encumbrance"
const WETNESS: String = "wetness"
const NAUSEA: String = "nausea"
const DRUNKENNESS: String = "drunkenness"

## Every indicator, in display order.
const IDS: PackedStringArray = [
	HUNGER, THIRST, FATIGUE, STAMINA, TEMPERATURE, STRESS, INFECTION, INJURY,
	FEAR, DEPRESSION, BOREDOM, PAIN, BLEEDING, ENCUMBRANCE, WETNESS, NAUSEA, DRUNKENNESS,
]
## The indicators StatusService keeps a value for (saved).
const STORED_IDS: PackedStringArray = [FEAR, STRESS, DEPRESSION, BOREDOM, WETNESS, NAUSEA, DRUNKENNESS, TEMPERATURE]
## Indicators whose level is always OK today because the game has nothing
## that causes them (docs/15 SS-010): no weather (wetness, temperature), no
## item weight (encumbrance).
const NO_CAUSE_IDS: PackedStringArray = [TEMPERATURE, WETNESS, ENCUMBRANCE]


static func is_valid(status_id: String) -> bool:
	return IDS.has(status_id)


static func is_stored(status_id: String) -> bool:
	return STORED_IDS.has(status_id)


static func is_valid_level(value: int) -> bool:
	return value >= Level.OK and value <= Level.CRITICAL


static func level_name(level: Level) -> String:
	return LEVEL_NAMES[level]
