class_name PlayerModifier
extends RefCounted
## The keys of the per-player modifiers a server rule may ask the world for
## (ServerWorld.player_modifier / player_bonus, docs/14 "플레이어 보정 훅").
## Static names only. A rule asks "how much is THIS player's value changed"
## and does not know who answers: today only TraitService does (character
## traits), later a job, an illness or equipment may. A key nobody answers
## is 1.0 (modifier) or 0.0 (bonus), so a world without such a system
## behaves exactly as before.
##
## MODIFIER keys are factors (ServerWorld multiplies the answers, never
## below 0); BONUS keys are amounts (ServerWorld adds the answers).

# --- modifiers (factor, 1.0 = no effect)
## How fast hunger rises (SurvivalService).
const HUNGER_RATE: String = "hunger_rate"
## How fast fatigue rises while awake (SurvivalService).
const FATIGUE_RATE: String = "fatigue_rate"
## How fast fatigue falls while resting (SurvivalService).
const FATIGUE_RECOVERY: String = "fatigue_recovery"
## The chance that food makes the eater sick (SurvivalService.consume_food).
const FOOD_SICKNESS_CHANCE: String = "food_sickness_chance"
## The severity of a new wound (SurvivalService.apply_damage).
const WOUND_SEVERITY: String = "wound_severity"
## How fast wounds heal (SurvivalService).
const WOUND_HEALING: String = "wound_healing"
## The chance that an exposure infects (SurvivalService).
const INFECTION_CHANCE: String = "infection_chance"
## The stamina one second of running costs (SurvivalService.try_sprint).
const SPRINT_STAMINA_COST: String = "sprint_stamina_cost"
## How far a zombie's sight reaches this player BEYOND the usual range
## (>= 1.0; ZombieService). What makes a player harder to see goes through
## ServerSystem.player_visibility_multiplier instead.
const ZOMBIE_SIGHT_REACH: String = "zombie_sight_reach"
## How fast a container is searched (ContainerService; 1.25 = a quarter
## faster).
const SEARCH_SPEED: String = "search_speed"
## How fast timed work goes (BuildingService construction work).
const WORK_SPEED: String = "work_speed"
## Prefix of the experience factor of one skill: SKILL_XP_PREFIX + skill id
## (SkillService).
const SKILL_XP_PREFIX: String = "skill_xp:"
## Suffix of the gain factor of one status: status id + STATUS_GAIN_SUFFIX
## ("fear_gain", StatusService).
const STATUS_GAIN_SUFFIX: String = "_gain"

# --- bonuses (amount, 0.0 = no effect)
## Stress added by one attack the player makes (StatusService.record_attack).
const ATTACK_STRESS: String = "attack_stress"
## Fear per real second while the player itself bleeds (StatusService).
const BLOOD_FEAR: String = "blood_fear"
## Nausea per real second while the player itself bleeds (StatusService).
const BLOOD_NAUSEA: String = "blood_nausea"


## The modifier key of one skill's experience.
static func skill_xp(skill_id: String) -> String:
	return SKILL_XP_PREFIX + skill_id


## The modifier key of what one status gains.
static func status_gain(status_id: String) -> String:
	return status_id + STATUS_GAIN_SUFFIX
