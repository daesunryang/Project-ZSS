class_name TraitEffect
extends RefCounted
## The effect keys a trait may carry in TraitDefinition.effects (docs/14
## "TraitDefinition", notes/skills-traits.md §5). Static names only: what a
## key DOES is implemented by the system that owns the rule (survival,
## skills, status, zombies, inventory), which asks for the product (or sum)
## of the key over a character's traits. A key being listed here does not
## mean a system reads it yet (docs/15 §34.3).
##
## Units: a MULTIPLIER key is a factor (1.0 = no effect, several traits
## multiply); an ADDITIVE key is an amount (0.0 = no effect, several traits
## add up).

## Multiplier: how fast hunger rises.
const HUNGER_RATE: String = "hunger_rate"
## Multiplier: how fast fatigue rises while awake (a long sleeper tires
## sooner).
const FATIGUE_RATE: String = "fatigue_rate"
## Multiplier: how fast fatigue falls while resting.
const FATIGUE_RECOVERY: String = "fatigue_recovery"
## Multiplier: the chance that food makes the eater sick.
const FOOD_SICKNESS_CHANCE: String = "food_sickness_chance"
## Multiplier: how fast fear rises.
const FEAR_GAIN: String = "fear_gain"
## Multiplier: the severity of a new wound.
const WOUND_SEVERITY: String = "wound_severity"
## Multiplier: how fast wounds heal.
const WOUND_HEALING: String = "wound_healing"
## Multiplier: the chance that an exposure infects.
const INFECTION_CHANCE: String = "infection_chance"
## Multiplier: the distance at which a zombie's sight reaches the character.
const ZOMBIE_VISIBILITY: String = "zombie_visibility"
## Multiplier: the loudness of one footstep.
const FOOTSTEP_LOUDNESS: String = "footstep_loudness"
## Multiplier: experience gained by every skill.
const XP_GAIN: String = "xp_gain"
## Multiplier: experience gained by the fighting skills (melee, shooting).
const COMBAT_XP_GAIN: String = "combat_xp_gain"
## Multiplier: the stamina one second of running costs.
const SPRINT_STAMINA_COST: String = "sprint_stamina_cost"
## Multiplier: how fast a container is searched and items are moved.
const SEARCH_SPEED: String = "search_speed"
## Multiplier: how fast crafting, repairing and building work goes.
const WORK_SPEED: String = "work_speed"
## Multiplier: the width of what the character sees. Presentation.
const VIEW_ANGLE: String = "view_angle"
## Multiplier: the distance at which things stay sharp. Presentation.
const FAR_VISION: String = "far_vision"
## Multiplier: the distance at which the character hears sounds.
## Presentation.
const HEARING_RANGE: String = "hearing_range"
## Additive: the chance (0..1) per stride of a stumble that makes a noise.
const TRIP_CHANCE: String = "trip_chance"
## Additive: stress added by one attack the character makes.
const ATTACK_STRESS: String = "attack_stress"
## Additive: inventory slots on top of the configured capacity.
const INVENTORY_CAPACITY: String = "inventory_capacity"
## Additive: fear per real second while the character itself bleeds.
const BLOOD_FEAR: String = "blood_fear"
## Additive: nausea per real second while the character itself bleeds.
const BLOOD_NAUSEA: String = "blood_nausea"
## Additive: fear per real second inside a small closed room.
const ENCLOSED_FEAR: String = "enclosed_fear"
## Additive: share of extra movement speed at full fear (0.1 = +10%).
const PANIC_SPEED: String = "panic_speed"
## Additive: how much of the night's darkness the character sees through
## (0..1). Presentation of the owner's own view.
const NIGHT_VISION: String = "night_vision"

const MULTIPLIER_KEYS: PackedStringArray = [HUNGER_RATE, FATIGUE_RATE, FATIGUE_RECOVERY, FOOD_SICKNESS_CHANCE, FEAR_GAIN, WOUND_SEVERITY, WOUND_HEALING, INFECTION_CHANCE, ZOMBIE_VISIBILITY, FOOTSTEP_LOUDNESS, XP_GAIN, COMBAT_XP_GAIN, SPRINT_STAMINA_COST, SEARCH_SPEED, WORK_SPEED, VIEW_ANGLE, FAR_VISION, HEARING_RANGE]
const ADDITIVE_KEYS: PackedStringArray = [TRIP_CHANCE, ATTACK_STRESS, INVENTORY_CAPACITY, BLOOD_FEAR, BLOOD_NAUSEA, ENCLOSED_FEAR, PANIC_SPEED, NIGHT_VISION]
## Value of a key no trait carries.
const NO_MULTIPLIER: float = 1.0
const NO_AMOUNT: float = 0.0


static func is_known(key: String) -> bool:
	return MULTIPLIER_KEYS.has(key) or ADDITIVE_KEYS.has(key)


static func is_multiplier(key: String) -> bool:
	return MULTIPLIER_KEYS.has(key)


## Every key, multipliers first.
static func keys() -> PackedStringArray:
	var all: PackedStringArray = MULTIPLIER_KEYS.duplicate()
	all.append_array(ADDITIVE_KEYS)
	return all


## The value of a key that no trait changes (1.0 or 0.0).
static func neutral_value(key: String) -> float:
	return NO_MULTIPLIER if is_multiplier(key) else NO_AMOUNT
