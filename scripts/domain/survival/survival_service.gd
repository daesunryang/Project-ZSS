class_name SurvivalService
extends ServerSystem
## Server-authoritative player survival state (docs/02 §2-§3, §7).
## System id "survival"; registered by ServerComposition.
##
## Public API for other systems (combat, zombies). Callers never mutate the
## returned PlayerVitals; all changes go through these methods.
##   is_alive(player_id) -> bool
##   try_spend_stamina(player_id, amount) -> bool
##   handling_multiplier(player_id) -> float        (arms/hands wounds x fatigue)
##   rest_danger(player_id) -> String               (what wakes / keeps from lying down)
##   movement_speed_multiplier(player_id) -> float  (legs/feet wounds)
##   apply_damage(player_id, DamageInput) -> ActionResult
##   stop_bleeding(player_id, wound_id) -> ActionResult
##   bleeding_wound_ids(player_id) -> PackedStringArray  (worst first)
##   check_stop_worst_bleeding(player_id, wound_count) -> String  (preflight)
##   stop_worst_bleeding(player_id, wound_count, source_id) -> ActionResult
##   apply_infection_exposure(player_id, InfectionState.Exposure, source_id) -> ActionResult
##   check_infection_treatment(player_id) -> String   (preflight)
##   apply_infection_treatment(player_id, source_id) -> ActionResult
##   infection_stage(player_id) -> InfectionState.Stage
##   check_reduce_needs(player_id, hunger, thirst) -> String   (preflight)
##   reduce_needs(player_id, hunger, thirst, source_id) -> ActionResult
##   check_consume_food(player_id, hunger, thirst, fatigue, health, sickness_chance) -> String
##   consume_food(player_id, hunger, thirst, fatigue, health, sickness_chance, source_id) -> ActionResult
##                                                   (F-1: eating with fatigue, health, food sickness)
##   is_resting(player_id) -> bool
##   start_rest(player_id) -> ActionResult
##   stop_rest(player_id) -> ActionResult
##   drain_events() -> Array[Dictionary]             (network read surface)
##
##   need_category(player_id, NeedKind.Kind) -> NeedKind.Category
##   worst_need_category(player_id) -> NeedKind.Category
##
## B3 adds bleeding/recovery/death/respawn. B4 adds configured infection
## stages, effects and treatment. Time rules run only for online players.
##
## Permanent death (P2-T4, docs/00 ADR-007, docs/09 §14.19): a character
## that dies is finished. At the moment of death everything it carries is
## put down where it died (ServerWorld.drop_all_player_items). After
## `respawn_delay_sec` (action time, counted only while the player is
## online) the player starts a NEW character: ServerWorld.start_new_character
## (spawn point, empty inventory, next character generation) and initial
## vitals, no wounds, no infection. The event of that moment keeps the name
## "player_respawned" (existing replication contract) and carries the new
## `character_generation`. A dead character cannot pick up or put down
## items (player_action_block_reason).
##
## Created characters (P2-T9, docs/09 §14.24): where ServerWorld requires
## the player to create its characters (require_character_creation), the
## next character does not start by itself. The dead character stays dead
## after the delay until ServerWorld.create_character() is called; this
## system then resets the vitals in on_character_started(). It tells the
## world when that is allowed through new_character_block_reason():
## "character_alive" while the character lives, "respawn_wait" until the
## delay has passed.
##
## Rest (P2-T8, docs/09 §14.23): an online, living player may lie down
## (start_rest) and get up (stop_rest). While it rests its fatigue falls at
## the configured calendar-time rate (never below 0) instead of rising,
## hunger and thirst keep rising (SurvivalSettings.rest_*), it cannot move
## (player_movement_multiplier 0) and it cannot attack or handle items
## (player_action_block_reason "player_resting"). A hit (apply_damage) wakes
## it; death ends the rest; leaving ends it silently. Resting is session
## state: it is not saved, and nobody rests after a restart.
##
## Sleep tuning (P2-T10, docs/00 ADR-016, docs/09 §14.25):
##   - Nobody dies lying down. A sleeper wakes by itself at the instant it is
##     in danger (rest_danger): health at or below
##     SurvivalSettings.rest_wake_health(), thirst or hunger in the DANGER
##     category, the infection at the configured stage. The cause of
##     "player_rest_ended" is then the danger ("low_health", "thirst",
##     "hunger", "infection"). The instant is a boundary of the interval
##     integration, so the result does not depend on tick size. Time-based
##     damage above the health limit does not wake.
##   - A player in such a danger cannot lie down ("cannot_rest_<danger>"), so
##     lying down and waking never alternate tick by tick.
##   - A hit taken asleep hurts and wakes but leaves at least
##     SurvivalSettings.rest_hit_min_health; hits after waking kill as usual.
##   - The only death lying down that is left is turning at the end of the
##     terminal stage when SurvivalSettings.rest_wake_infection_stage is 0.
##   - Fatigue lowers work ability: handling_multiplier() is the wound factor
##     times the factor of the FATIGUE category.
##
## Two time axes (docs/00 ADR-006, docs/09 §14.16):
##   calendar time (world_delta, WorldClock.world_time_sec): needs (also the
##     fatigue recovered by resting), infection stages and their health loss,
##     bleeding, natural health/wound recovery, starvation and dehydration.
##   action time (action_delta, WorldClock.action_time_sec, real seconds):
##     stamina regeneration, the respawn delay and the interval that batches
##     "player_survival_damage" events.
## The integrator walks the calendar interval of a tick; inside one tick the
## two clocks advance linearly, so an action-time amount or deadline is
## converted with the ratio of that tick. The result does not depend on tick
## size. The `world_time` of every event and the `*_world_time` fields of
## wounds and infection are calendar time.

## A player died (P2-T5). Server-side hook for other systems, connected by
## ServerComposition; this system does not know who listens. Emitted once per
## death, after the belongings were put down and the "player_died" event was
## queued, synchronously, from wherever the death happens (the survival
## step, or apply_damage called by another system). `world` is the world
## this system is registered in; the dead player's position is still where
## it died. `cause` is the cause of the "player_died" event (is_infection_death
## tells whether the infection killed); `infection_stage` is the stage at the
## moment of death (NONE = not infected). Not emitted while this system is
## not registered in a world.
signal player_died(world: ServerWorld, player_id: String, cause: String, infection_stage: InfectionState.Stage)

## The same death as player_died, emitted just before it: the health is 0
## and the death is decided, but the belongings are still carried and no
## event of the death is queued yet (C plan step 5). Server-side hook for
## systems that must see what the character still wears (the wardrobe
## freezes the look of the dead body). Listeners must not change the
## inventory or the vitals. Same arguments and conditions as player_died.
signal player_dying(world: ServerWorld, player_id: String, cause: String, infection_stage: InfectionState.Stage)

## A player lay down (true) or its rest ended with an event (false): it got
## up, was woken or died (P2-T11). Server-side hook for other systems,
## connected by ServerComposition (the posture system). Emitted synchronously
## after the rest event was queued. Not emitted when a rest ends silently
## (the player left, a new character started).
signal rest_changed(player_id: String, resting: bool)

## A player was hit: apply_damage dealt damage to it (P3-3). Server-side hook
## for other systems, connected by ServerComposition (the container system
## interrupts a search). Emitted synchronously at the end of apply_damage,
## also for the hit that kills. Not emitted for damage over time (bleeding,
## hunger, thirst, infection).
signal player_damaged(player_id: String)

## A running step of this player was accepted and paid for (try_sprint):
## `action_sec` real seconds of running. Server-side hook for other systems,
## connected by ServerComposition (the skill system: running experience and
## fitness). Emitted synchronously from try_sprint.
signal player_sprinted(player_id: String, action_sec: float)

## One wound of the player stopped bleeding (stop_bleeding succeeded):
## `body_part` is its BodyPart.Part. Server-side hook for other systems,
## connected by ServerComposition (the grooming system starts the drying
## blood of that part at the stop itself, C plan step 4). Emitted
## synchronously after the event was queued; carries no wound details.
signal bleeding_stopped(player_id: String, body_part: int)

const SYSTEM_ID: String = "survival"
const ENTITY_KIND_WOUND: String = "wound"

const EVENT_PLAYER_WOUNDED: String = "player_wounded"
const EVENT_PLAYER_BLEEDING_STOPPED: String = "player_bleeding_stopped"
## Summary of one treatment that stopped one or more wounds (P2-T6). Returned
## and logged only; each wound is queued as "player_bleeding_stopped".
const EVENT_PLAYER_BLEEDING_TREATED: String = "player_bleeding_treated"
const EVENT_PLAYER_SURVIVAL_DAMAGE: String = "player_survival_damage"
const EVENT_PLAYER_DIED: String = "player_died"
const EVENT_PLAYER_RESPAWNED: String = "player_respawned"
## The dead body got up as its zombie (C plan step 5b, user decision
## 2026-12-18 "시체가 일어나게"): it is no longer drawn. Public.
const EVENT_PLAYER_BODY_ROSE: String = "player_body_rose"
const EVENT_PLAYER_INFECTED: String = "player_infected"
const EVENT_INFECTION_RESISTED: String = "infection_exposure_resisted"
const EVENT_PLAYER_INFECTION_STAGE_CHANGED: String = "player_infection_stage_changed"
const EVENT_PLAYER_INFECTION_CURED: String = "player_infection_cured"
const EVENT_NEED_CATEGORY_CHANGED: String = "need_category_changed"
## Hunger and/or thirst were lowered (eating, drinking; P2-T3).
const EVENT_PLAYER_NEEDS_REDUCED: String = "player_needs_reduced"
## A player lay down / is up again (P2-T8). The second carries `cause`.
const EVENT_PLAYER_REST_STARTED: String = "player_rest_started"
const EVENT_PLAYER_REST_ENDED: String = "player_rest_ended"
## Causes of "player_rest_ended".
const REST_END_REQUESTED: String = "requested"
const REST_END_DAMAGED: String = "damaged"
const REST_END_DIED: String = "died"
## Automatic waking (P2-T10): the sleeper is in danger. The same words are
## the danger a lie-down request is refused for (rest_refusal_reason).
const REST_END_LOW_HEALTH: String = "low_health"
const REST_END_THIRST: String = "thirst"
const REST_END_HUNGER: String = "hunger"
const REST_END_INFECTION: String = "infection"
const REST_END_CAUSES: PackedStringArray = [REST_END_REQUESTED, REST_END_DAMAGED, REST_END_DIED, REST_END_LOW_HEALTH, REST_END_THIRST, REST_END_HUNGER, REST_END_INFECTION]
## The dangers that wake a sleeper, in the order they are checked.
const REST_DANGERS: PackedStringArray = [REST_END_LOW_HEALTH, REST_END_THIRST, REST_END_HUNGER, REST_END_INFECTION]
## Value of "no danger" (rest_danger).
const NO_DANGER: String = ""

const REASON_UNKNOWN_PLAYER: String = "unknown_player"
## A need amount that is not finite, negative, or both amounts are 0.
const REASON_BAD_NEED_AMOUNT: String = "bad_need_amount"
const REASON_PLAYER_DEAD: String = "player_dead"
const REASON_ALREADY_INFECTED: String = "already_infected"
const REASON_BAD_EXPOSURE: String = "bad_exposure"
const REASON_UNKNOWN_WOUND: String = "unknown_wound"
const REASON_NOT_BLEEDING: String = "not_bleeding"
## A treatment that would stop fewer than one wound.
const REASON_BAD_WOUND_COUNT: String = "bad_wound_count"
const REASON_NOT_INFECTED: String = "not_infected"
const REASON_TOO_LATE: String = "too_late"
## Rest (P2-T8). `player_resting` is also the reason a resting player's
## attacks and item actions are refused (player_action_block_reason).
const REASON_PLAYER_RESTING: String = "player_resting"
const REASON_ALREADY_RESTING: String = "already_resting"
const REASON_NOT_RESTING: String = "not_resting"
## A player in danger cannot lie down (P2-T10): this prefix + the danger
## ("cannot_rest_low_health", "cannot_rest_thirst", "cannot_rest_hunger",
## "cannot_rest_infection").
const REASON_CANNOT_REST_PREFIX: String = "cannot_rest_"
const REASON_NOT_ONLINE: String = ServerWorld.REASON_NOT_ONLINE
## Why a player cannot create its next character yet (P2-T9): the current
## one is alive / the delay after its death has not passed.
const REASON_CHARACTER_ALIVE: String = "character_alive"
const REASON_RESPAWN_WAIT: String = "respawn_wait"
## Value of _new_character_world_time while no integration starts a character.
const NO_PENDING_TIME: float = -1.0

const CAUSE_COMBAT: String = "combat"
const CAUSE_BLEEDING: String = "bleeding"
const CAUSE_STARVATION: String = "starvation"
const CAUSE_DEHYDRATION: String = "dehydration"
const CAUSE_STARVATION_DEHYDRATION: String = "starvation_dehydration"
const CAUSE_INFECTION: String = "infection"
## Separator of combined causes ("bleeding_infection").
const CAUSE_SEPARATOR: String = "_"
const DEATH_SEARCH_ITERATIONS: int = 48
## Action time is a sum of tick lengths; a report interval that is due within
## this tolerance counts as elapsed.
const DAMAGE_REPORT_EPSILON_SEC: float = 0.000001

const FULL_MULTIPLIER: float = 1.0
const DEAD_MULTIPLIER: float = 0.0

## Optional (ServerComposition, corpse-loot): Callable(player_id: String) ->
## bool that puts everything the dying character carries into its body.
## true = done; false or none = the belongings go on the ground as before.
var belongings_sink: Callable = Callable()
var _settings: SurvivalSettings
var _ids: EntityIdGenerator
var _clock: WorldClock
## The world this system is registered in. Weak: the world owns its systems.
## Needed where no hook passes the world (a death inside apply_damage).
var _world_ref: WeakRef = null
var _vitals: Dictionary[String, PlayerVitals] = {}
var _online: Dictionary[String, bool] = {}
## Players that are lying down (P2-T8). Session state, never saved: a
## player is removed when it gets up, is hit, dies or goes offline.
var _resting: Dictionary[String, bool] = {}
var _events: Array[Dictionary] = []
## Events discarded because the configured pending queue was full.
var dropped_event_count: int = 0
## Time-based damage not yet reported, per player:
## {"since": action time of the first unreported tick, "bleeding", "starvation",
## "dehydration", "infection": accumulated damage}. Health is already applied;
## only the event/log is batched (docs/15 P2-88). Transient, not saved.
var _pending_damage: Dictionary[String, Dictionary] = {}
## Clock mapping of the tick being integrated (set by step()). Calendar and
## action time advance linearly inside one tick:
##   action = _step_action_start + (world - _step_world_start) * _step_action_per_world_sec
var _step_world_start: float = 0.0
var _step_action_start: float = 0.0
var _step_action_end: float = 0.0
## Action seconds per calendar second in this tick (1 / time scale; 0 when a
## caller passes no action time).
var _step_action_per_world_sec: float = 0.0
## Players whose run intent was accepted by authoritative movement before
## this system's current step. They spend stamina and do not regenerate it
## in the same tick; the set is cleared after the step.
var _sprinting_this_step: Dictionary[String, bool] = {}
## Whether the player being integrated rests (set by _advance_player before
## every living portion; selects the need rates, _need_rate).
var _step_resting: bool = false
## What the world's modifier systems say about the player being integrated
## (ServerWorld.player_modifier: character traits; set by _advance_player
## together with `_step_resting`, so they are constant inside every
## integrated portion and the result does not depend on tick size). 1.0
## where nothing answers.
var _step_hunger_factor: float = FULL_MULTIPLIER
var _step_fatigue_rate_factor: float = FULL_MULTIPLIER
var _step_fatigue_recovery_factor: float = FULL_MULTIPLIER
var _step_wound_healing_factor: float = FULL_MULTIPLIER
## Why the sleeper being integrated wakes (set by _rest_wake_offset).
var _rest_wake_cause: String = NO_DANGER
## Calendar instant of the character the integrator is starting right now
## (the exact respawn boundary inside a tick), for on_character_started().
var _new_character_world_time: float = NO_PENDING_TIME


func _init(settings: SurvivalSettings, ids: EntityIdGenerator, clock: WorldClock) -> void:
	_settings = settings
	_ids = ids
	_clock = clock


func get_system_id() -> String:
	return SYSTEM_ID


# ------------------------------------------------------------ public API

func has_player(player_id: String) -> bool:
	return _vitals.has(player_id)


## Read-only view of a player's vitals (null if unknown). Do not mutate.
func get_vitals(player_id: String) -> PlayerVitals:
	return _vitals.get(player_id, null)


## Returns and clears queued JSON-safe events in occurrence order.
func drain_events() -> Array[Dictionary]:
	var drained: Array[Dictionary] = _events
	_events = []
	return drained


func is_alive(player_id: String) -> bool:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	return vitals != null and vitals.is_alive()


## True while the dead body of `player_id` is gone because it got up as its
## zombie (mark_body_risen). False for the living and unknown players.
func is_body_risen(player_id: String) -> bool:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	return vitals != null and not vitals.is_alive() and vitals.body_risen


## ZombieService.player_zombie_spawned (wired by ServerComposition): the
## zombie stands where the body lay, so the body is gone until the next
## character. Queues "player_body_rose". Ignored (logged) for a living,
## unknown or already risen player. The body lies for a while before it
## gets up: when the player has started the next character since, nothing of
## that one changes.
func mark_body_risen(player_id: String, character_generation: int) -> void:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	var world: ServerWorld = _registered_world()
	var player: PlayerState = world.get_player(player_id) if world != null else null
	if player != null and player.character_generation != character_generation:
		GameLogger.info("survival", "the body of an earlier character rose", {"player_id": player_id, "character_generation": character_generation, "operation": "mark_body_risen"})
		return
	if vitals == null or vitals.is_alive() or vitals.body_risen:
		GameLogger.warning("survival", "body not marked risen", {"player_id": player_id, "operation": "mark_body_risen"})
		return
	vitals.body_risen = true
	var event: Dictionary = {"event_type": EVENT_PLAYER_BODY_ROSE, "player_id": player_id, "world_time": _clock.world_time_sec}
	_push_event(event)
	GameLogger.info("survival", "player body rose", event)


## True when `cause` (the cause of a "player_died" event) says the infection
## killed the player: turning at the end of the terminal stage, or health
## lost to the infection alone or together with other time-based damage
## ("bleeding_infection", ...; infection is always the last part). A hit
## ("combat") and bleeding / starvation / dehydration alone are not.
static func is_infection_death(cause: String) -> bool:
	return cause == CAUSE_INFECTION or cause.ends_with(CAUSE_SEPARATOR + CAUSE_INFECTION)


## Current server-authoritative infection stage; NONE for an unknown player.
func infection_stage(player_id: String) -> InfectionState.Stage:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	return InfectionState.Stage.NONE if vitals == null else vitals.infection.stage


## Spends stamina if the player is alive and has enough. Invalid amounts
## (negative, NaN) are refused.
func try_spend_stamina(player_id: String, amount: float) -> bool:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals == null or not vitals.is_alive() or not is_finite(amount) or amount < 0.0:
		return false
	if vitals.stamina < amount:
		return false
	vitals.stamina -= amount
	return true


## Accepts one authoritative running step and spends its action-time cost.
## Any positive stamina permits the step; a final partial cost reaches zero.
func try_sprint(player_id: String, action_delta: float) -> bool:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals == null or not vitals.is_alive() or _resting.has(player_id):
		return false
	if not is_finite(action_delta) or action_delta <= 0.0 or vitals.stamina <= 0.0:
		return false
	var cost: float = minf(_settings.sprint_stamina_cost_per_sec * _modifier(player_id, PlayerModifier.SPRINT_STAMINA_COST) * action_delta, vitals.stamina)
	if not try_spend_stamina(player_id, cost):
		return false
	_sprinting_this_step[player_id] = true
	player_sprinted.emit(player_id, action_delta)
	return true


## Work ability: how well the player handles a weapon or a tool (1.0 =
## unhurt and rested, 0 if dead, never below the configured floor). The
## product of the arm/hand wound factor and the fatigue factor (P2-T10:
## SurvivalSettings.fatigue_*_handling_multiplier, from the FATIGUE category
## alone). Melee damage uses it (CombatService); crafting, building and any
## other work added later must scale with this same value.
func handling_multiplier(player_id: String) -> float:
	var wound_factor: float = _wound_multiplier(player_id, true, _settings.handling_penalty_per_severity, _settings.min_handling_multiplier)
	if wound_factor <= DEAD_MULTIPLIER:
		return wound_factor
	var fatigue_factor: float = _settings.fatigue_handling_multiplier(need_category(player_id, NeedKind.Kind.FATIGUE))
	return clampf(wound_factor * fatigue_factor, _settings.min_handling_multiplier, FULL_MULTIPLIER)


## Movement speed factor from leg/foot wounds and the worst need category
## (1.0 = unhurt and well fed, 0 if dead, never below the configured floor).
func movement_speed_multiplier(player_id: String) -> float:
	var wound_factor: float = _wound_multiplier(player_id, false, _settings.movement_penalty_per_severity, _settings.min_movement_multiplier)
	if wound_factor <= DEAD_MULTIPLIER:
		return wound_factor
	var need_factor: float = _settings.need_movement_multiplier(worst_need_category(player_id))
	return clampf(wound_factor * need_factor, _settings.min_movement_multiplier, FULL_MULTIPLIER)


## Display category of one need (GOOD for unknown players or needs).
func need_category(player_id: String, kind: NeedKind.Kind) -> NeedKind.Category:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals == null or not NeedKind.is_valid_kind(kind):
		return NeedKind.Category.GOOD
	return NeedKind.category_for(_need_value(vitals, kind), _settings.need_caution_threshold, _settings.need_danger_threshold)


## Worst category across hunger, thirst and fatigue.
func worst_need_category(player_id: String) -> NeedKind.Category:
	var worst: NeedKind.Category = NeedKind.Category.GOOD
	for kind_index: int in NeedKind.KIND_NAMES.size():
		worst = maxi(worst, need_category(player_id, kind_index as NeedKind.Kind)) as NeedKind.Category
	return worst


## Applies server-computed damage: records a wound, reduces health and marks
## death at 0. A hit on a sleeping player never takes its health below
## SurvivalSettings.rest_hit_min_health (it does not die of that hit) and
## wakes it (P2-T10); `damage` in the event stays the amount dealt. Success
## event:
##   {event_type: "player_wounded", player_id, source_id, damage, health_after,
##    died: bool, world_time, wound: Wound.to_dict()}
## Failure reasons: DamageInput.REASON_*, unknown_player, player_dead.
func apply_damage(player_id: String, damage: DamageInput) -> ActionResult:
	var reason: String = damage.validate()
	if reason.is_empty():
		reason = _check_living(player_id)
	if not reason.is_empty():
		GameLogger.warning("survival", "damage rejected", {"player_id": player_id, "source_id": damage.source_id, "reason": reason, "operation": "apply_damage"})
		return ActionResult.failure(reason)
	var vitals: PlayerVitals = _vitals[player_id]
	var wound: Wound = Wound.new()
	wound.wound_id = _ids.next_id(ENTITY_KIND_WOUND)
	wound.body_part = damage.body_part
	wound.wound_type = damage.wound_type
	# The severity (not the health lost) follows the player's modifier
	# (PlayerModifier.WOUND_SEVERITY: tough or thin skin).
	wound.severity = clampf(damage.amount / _settings.wound_severity_reference_damage * _modifier(player_id, PlayerModifier.WOUND_SEVERITY), 0.0, Wound.MAX_SEVERITY)
	wound.is_bleeding = _settings.wound_starts_bleeding(wound.wound_type, wound.severity)
	wound.source_id = damage.source_id
	wound.created_at_world_time = _clock.world_time_sec
	if vitals.injuries.size() < _settings.max_wounds_per_player:
		vitals.injuries.append(wound)
	# A hit taken asleep hurts and wakes but does not kill (P2-T10): it leaves
	# the configured floor (never more than the sleeper had). The waking is
	# below; any later hit, also in this tick, follows the usual rule.
	var health_floor: float = minf(_settings.rest_hit_min_health, vitals.health) if _resting.has(player_id) else 0.0
	vitals.health = maxf(vitals.health - damage.amount, health_floor)
	var died: bool = not vitals.is_alive()
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_WOUNDED,
		"player_id": player_id,
		"source_id": damage.source_id,
		"damage": damage.amount,
		"health_after": vitals.health,
		"died": died,
		"world_time": _clock.world_time_sec,
		"wound": wound.to_dict(),
	}
	_push_event(event)
	if died:
		_mark_dead(player_id, vitals, _clock.world_time_sec, _clock.action_time_sec, CAUSE_COMBAT)
	elif _resting.has(player_id):
		# A hit wakes a resting player (P2-T8).
		_end_rest(player_id, REST_END_DAMAGED, _clock.world_time_sec)
	GameLogger.info("survival", "player wounded", {
		"player_id": player_id, "entity_id": wound.wound_id, "source_id": damage.source_id,
		"body_part": BodyPart.to_name(wound.body_part), "wound_type": Wound.type_name(wound.wound_type),
		"damage": damage.amount, "health": vitals.health, "died": died,
	})
	player_damaged.emit(player_id)
	return ActionResult.success(event)


## Stops one recorded wound from bleeding (the server-authoritative treatment
## seam). A bandage reaches it through stop_worst_bleeding (P2-T6).
func stop_bleeding(player_id: String, wound_id: String) -> ActionResult:
	var reason: String = _check_living(player_id)
	if not reason.is_empty():
		return ActionResult.failure(reason)
	var target: Wound = null
	for wound: Wound in _vitals[player_id].injuries:
		if wound.wound_id == wound_id:
			target = wound
			break
	if target == null:
		return ActionResult.failure(REASON_UNKNOWN_WOUND)
	if not target.is_bleeding:
		return ActionResult.failure(REASON_NOT_BLEEDING)
	target.is_bleeding = false
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_BLEEDING_STOPPED,
		"player_id": player_id,
		"wound_id": wound_id,
		"world_time": _clock.world_time_sec,
	}
	_push_event(event)
	GameLogger.info("survival", "player bleeding stopped", event)
	bleeding_stopped.emit(player_id, int(target.body_part))
	return ActionResult.success(event)


## Ids of the living player's bleeding wounds, worst first: the wound that
## costs the most health per second (type multiplier x severity) comes
## first, equal wounds in the order they were received. Empty for unknown
## and dead players.
func bleeding_wound_ids(player_id: String) -> PackedStringArray:
	var ids: PackedStringArray = []
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals == null or not vitals.is_alive():
		return ids
	# [health loss rate, position in the wound list, wound id]
	var rows: Array[Array] = []
	for index: int in vitals.injuries.size():
		var wound: Wound = vitals.injuries[index]
		if wound.is_bleeding:
			rows.append([_settings.bleeding_type_multiplier(wound.wound_type) * wound.severity, index, wound.wound_id])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	for row: Array in rows:
		ids.append(str(row[2]))
	return ids


## "" when stop_worst_bleeding() with these arguments would succeed now,
## otherwise its failure reason. Changes nothing: callers that must commit
## something else together with the treatment (ItemConsumption) check first.
func check_stop_worst_bleeding(player_id: String, wound_count: int) -> String:
	if wound_count < 1:
		return REASON_BAD_WOUND_COUNT
	var reason: String = _check_living(player_id)
	if not reason.is_empty():
		return reason
	return "" if _has_bleeding(_vitals[player_id]) else REASON_NOT_BLEEDING


## Stops up to `wound_count` bleeding wounds of the player, worst first
## (bleeding_wound_ids; server rule entry, e.g. a bandage, P2-T6). The wounds
## stay, only their bleeding ends. Every stopped wound is queued and logged as
## "player_bleeding_stopped" (stop_bleeding). Success event (returned and
## logged, not queued):
##   {event_type: "player_bleeding_treated", player_id, source_id,
##    wound_ids: Array of String (worst first),
##    remaining_bleeding_wounds: int, world_time}
## Failure reasons: bad_wound_count (< 1), unknown_player, player_dead,
## not_bleeding; a refused call changes nothing.
func stop_worst_bleeding(player_id: String, wound_count: int, source_id: String) -> ActionResult:
	var reason: String = check_stop_worst_bleeding(player_id, wound_count)
	if not reason.is_empty():
		return ActionResult.failure(reason)
	var bleeding: PackedStringArray = bleeding_wound_ids(player_id)
	var stopped: Array = []
	for index: int in mini(wound_count, bleeding.size()):
		var result: ActionResult = stop_bleeding(player_id, bleeding[index])
		if not result.ok:
			# Unreachable: the ids were just read from the bleeding wounds.
			GameLogger.error("survival", "bleeding wound could not be stopped", {"player_id": player_id, "entity_id": bleeding[index], "reason": result.reason, "operation": "stop_worst_bleeding"})
			continue
		stopped.append(bleeding[index])
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_BLEEDING_TREATED,
		"player_id": player_id,
		"source_id": source_id,
		"wound_ids": stopped,
		"remaining_bleeding_wounds": bleeding.size() - stopped.size(),
		"world_time": _clock.world_time_sec,
	}
	GameLogger.info("survival", "player bleeding treated", event)
	return ActionResult.success(event)


## Rolls an infection exposure with the player's saved RNG.
## Success events: "player_infected" (stage -> latent) or
## "infection_exposure_resisted"; both carry {player_id, exposure, source_id,
## chance, world_time}. Failure reasons: bad_exposure, unknown_player,
## player_dead, already_infected (callers may ignore that one).
func apply_infection_exposure(player_id: String, exposure: InfectionState.Exposure, source_id: String) -> ActionResult:
	var reason: String = "" if InfectionState.is_valid_exposure(exposure) else REASON_BAD_EXPOSURE
	if reason.is_empty():
		reason = _check_living(player_id)
	if reason.is_empty() and _vitals[player_id].infection.is_infected():
		reason = REASON_ALREADY_INFECTED
	if not reason.is_empty():
		return ActionResult.failure(reason)
	var vitals: PlayerVitals = _vitals[player_id]
	var chance: float = clampf(_settings.infection_chance(exposure) * _modifier(player_id, PlayerModifier.INFECTION_CHANCE), 0.0, 1.0)
	var infected: bool = vitals.rng.randf() < chance
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_INFECTED if infected else EVENT_INFECTION_RESISTED,
		"player_id": player_id,
		"exposure": InfectionState.EXPOSURE_NAMES[exposure],
		"source_id": source_id,
		"chance": chance,
		"world_time": _clock.world_time_sec,
	}
	if infected:
		vitals.infection.stage = InfectionState.Stage.LATENT
		vitals.infection.exposure = exposure
		vitals.infection.source_id = source_id
		vitals.infection.infected_at_world_time = _clock.world_time_sec
		vitals.infection.stage_entered_at_world_time = _clock.world_time_sec
		vitals.infection.stage_elapsed_world_sec = 0.0
		GameLogger.info("survival", "player infected", {"player_id": player_id, "source_id": source_id, "exposure": event["exposure"]})
	_push_event(event)
	return ActionResult.success(event)


## "" when apply_infection_treatment() for this player would succeed now,
## otherwise its failure reason (unknown_player, player_dead, not_infected,
## too_late). Changes nothing: callers that must commit something else
## together with the treatment (ItemConsumption) check first.
func check_infection_treatment(player_id: String) -> String:
	var reason: String = _check_living(player_id)
	if not reason.is_empty():
		return reason
	var infection: InfectionState = _vitals[player_id].infection
	if not infection.is_infected():
		return REASON_NOT_INFECTED
	if infection.stage > _settings.infection_treatment_max_stage:
		return REASON_TOO_LATE
	return ""


## Clears infection through the configured maximum treatable stage. A cure
## item reaches it through ItemConsumption (P2-T7); quality and medical-skill
## checks are intentionally left to a later ticket.
func apply_infection_treatment(player_id: String, source_id: String) -> ActionResult:
	var reason: String = check_infection_treatment(player_id)
	if not reason.is_empty():
		return ActionResult.failure(reason)
	var vitals: PlayerVitals = _vitals[player_id]
	var previous: InfectionState.Stage = vitals.infection.stage
	vitals.infection = InfectionState.new()
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_INFECTION_CURED,
		"player_id": player_id,
		"source_id": source_id,
		"from": InfectionState.stage_name(previous),
		"world_time": _clock.world_time_sec,
	}
	_push_event(event)
	GameLogger.info("survival", "player infection cured", event)
	return ActionResult.success(event)


## "" when reduce_needs() with these arguments would succeed now, otherwise
## its failure reason. Changes nothing: callers that must commit something
## else together with the reduction (ItemConsumption) check first.
func check_reduce_needs(player_id: String, hunger_amount: float, thirst_amount: float) -> String:
	return check_consume_food(player_id, hunger_amount, thirst_amount, 0.0, 0.0, 0.0)


## Lowers hunger and thirst by the given need units (server rule entry, e.g.
## eating and drinking; P2-T3). A need never drops below 0. Fatigue is not
## touched. consume_food() with no fatigue, health or sickness: the same
## event, refusals and queue.
func reduce_needs(player_id: String, hunger_amount: float, thirst_amount: float, source_id: String) -> ActionResult:
	return consume_food(player_id, hunger_amount, thirst_amount, 0.0, 0.0, 0.0, source_id)


## "" when consume_food() with these arguments would succeed now, otherwise
## its failure reason (bad_need_amount, unknown_player, player_dead).
## Changes nothing (ItemConsumption's preflight). Every amount must be
## finite and >= 0, at least one need amount (hunger, thirst, fatigue) > 0,
## and the sickness chance within [0, 1].
func check_consume_food(player_id: String, hunger_amount: float, thirst_amount: float, fatigue_amount: float, health_amount: float, sickness_chance: float) -> String:
	for amount: float in [hunger_amount, thirst_amount, fatigue_amount, health_amount]:
		if not is_finite(amount) or amount < 0.0:
			return REASON_BAD_NEED_AMOUNT
	if hunger_amount <= 0.0 and thirst_amount <= 0.0 and fatigue_amount <= 0.0:
		return REASON_BAD_NEED_AMOUNT
	if not is_finite(sickness_chance) or sickness_chance < 0.0 or sickness_chance > 1.0:
		return REASON_BAD_NEED_AMOUNT
	return _check_living(player_id)


## The effect of eating / drinking one unit (P2-T3, F-1 docs/09 §14.18.1):
## lowers hunger, thirst and fatigue by the given need units (never below
## 0), gives back `health_amount` health (never above max_health), then,
## when `sickness_chance` > 0, rolls food sickness with the player's saved
## survival RNG (one randf(); no roll and no RNG use at chance 0). A sick
## eater loses SurvivalSettings.food_sickness_health_loss health (never
## below food_sickness_min_health: food never kills) and gains
## food_sickness_thirst_gain thirst (never above need_max). There is no
## lasting sickness state.
## Success event (also queued and logged):
##   {event_type: "player_needs_reduced", player_id, source_id,
##    hunger_reduced, thirst_reduced, fatigue_reduced, health_restored (what
##    was actually changed), hunger_after, thirst_after, fatigue_after,
##    health_after, sickness_chance, sick (bool), sickness_health_lost,
##    sickness_thirst_added, world_time}
## followed in the queue by "need_category_changed" for every category that
## changed (before -> after the whole effect). Failure reasons:
## check_consume_food(); a refused call changes nothing.
func consume_food(player_id: String, hunger_amount: float, thirst_amount: float, fatigue_amount: float, health_amount: float, sickness_chance: float, source_id: String) -> ActionResult:
	var reason: String = check_consume_food(player_id, hunger_amount, thirst_amount, fatigue_amount, health_amount, sickness_chance)
	if not reason.is_empty():
		GameLogger.warning("survival", "need reduction rejected", {"player_id": player_id, "source_id": source_id, "reason": reason, "operation": "reduce_needs"})
		return ActionResult.failure(reason)
	var vitals: PlayerVitals = _vitals[player_id]
	var before: Array[NeedKind.Category] = []
	for kind_index: int in NeedKind.KIND_NAMES.size():
		before.append(need_category(player_id, kind_index as NeedKind.Kind))
	var hunger_reduced: float = minf(vitals.hunger, hunger_amount)
	var thirst_reduced: float = minf(vitals.thirst, thirst_amount)
	var fatigue_reduced: float = minf(vitals.fatigue, fatigue_amount)
	var health_restored: float = clampf(_settings.max_health - vitals.health, 0.0, health_amount)
	vitals.hunger = maxf(vitals.hunger - hunger_reduced, 0.0)
	vitals.thirst = maxf(vitals.thirst - thirst_reduced, 0.0)
	vitals.fatigue = maxf(vitals.fatigue - fatigue_reduced, 0.0)
	vitals.health = minf(vitals.health + health_restored, _settings.max_health)
	# The eater's modifier (PlayerModifier.FOOD_SICKNESS_CHANCE: an iron or a
	# sensitive gut). Food that cannot make anybody sick stays safe (no roll).
	sickness_chance = clampf(sickness_chance * _modifier(player_id, PlayerModifier.FOOD_SICKNESS_CHANCE), 0.0, 1.0)
	var sick: bool = sickness_chance > 0.0 and vitals.rng.randf() < sickness_chance
	var sickness_health_lost: float = 0.0
	var sickness_thirst_added: float = 0.0
	if sick:
		sickness_health_lost = clampf(vitals.health - _settings.food_sickness_min_health, 0.0, _settings.food_sickness_health_loss)
		sickness_thirst_added = clampf(_settings.need_max - vitals.thirst, 0.0, _settings.food_sickness_thirst_gain)
		vitals.health -= sickness_health_lost
		vitals.thirst = minf(vitals.thirst + sickness_thirst_added, _settings.need_max)
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_NEEDS_REDUCED,
		"player_id": player_id,
		"source_id": source_id,
		"hunger_reduced": hunger_reduced,
		"thirst_reduced": thirst_reduced,
		"fatigue_reduced": fatigue_reduced,
		"health_restored": health_restored,
		"hunger_after": vitals.hunger,
		"thirst_after": vitals.thirst,
		"fatigue_after": vitals.fatigue,
		"health_after": vitals.health,
		"sickness_chance": sickness_chance,
		"sick": sick,
		"sickness_health_lost": sickness_health_lost,
		"sickness_thirst_added": sickness_thirst_added,
		"world_time": _clock.world_time_sec,
	}
	_push_event(event)
	GameLogger.info("survival", "player needs reduced", event)
	if sick:
		GameLogger.info("survival", "player sick from food", {"player_id": player_id, "source_id": source_id, "health_lost": sickness_health_lost, "thirst_added": sickness_thirst_added})
	for kind_index: int in NeedKind.KIND_NAMES.size():
		_report_need_category_change(player_id, vitals, kind_index as NeedKind.Kind, before[kind_index])
	return ActionResult.success(event)


## True while the player is lying down to rest (P2-T8).
func is_resting(player_id: String) -> bool:
	return _resting.has(player_id)


## The danger that wakes this player when it sleeps and keeps it from lying
## down (P2-T10): one of REST_DANGERS, or NO_DANGER ("") when there is none
## (also for unknown and dead players).
func rest_danger(player_id: String) -> String:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals == null or not vitals.is_alive():
		return NO_DANGER
	return _rest_danger_of(vitals)


## The player lies down (P2-T8; see the header for what resting does).
## Success event (also queued and logged):
##   {event_type: "player_rest_started", player_id, world_time}
## Failure reasons: unknown_player, player_dead, not_online,
## already_resting, cannot_rest_<danger> (P2-T10: the player is in a danger
## that would wake it at once, rest_danger); a refused call changes nothing.
func start_rest(player_id: String) -> ActionResult:
	var reason: String = _check_living(player_id)
	if reason.is_empty() and not _online.has(player_id):
		reason = REASON_NOT_ONLINE
	if reason.is_empty() and _resting.has(player_id):
		reason = REASON_ALREADY_RESTING
	if reason.is_empty():
		var danger: String = _rest_danger_of(_vitals[player_id])
		if danger != NO_DANGER:
			reason = REASON_CANNOT_REST_PREFIX + danger
	if not reason.is_empty():
		return ActionResult.failure(reason)
	_resting[player_id] = true
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_REST_STARTED,
		"player_id": player_id,
		"world_time": _clock.world_time_sec,
	}
	_push_event(event)
	GameLogger.info("survival", "player rest started", event)
	rest_changed.emit(player_id, true)
	return ActionResult.success(event)


## The player gets up (P2-T8). Success event (also queued and logged):
##   {event_type: "player_rest_ended", player_id, cause: "requested",
##    world_time}
## Failure reasons: unknown_player, not_resting; a refused call changes
## nothing. (The same event with another cause of REST_END_CAUSES is queued
## when a hit or a danger wakes the player, or the player dies.)
func stop_rest(player_id: String) -> ActionResult:
	if not _vitals.has(player_id):
		return ActionResult.failure(REASON_UNKNOWN_PLAYER)
	if not _resting.has(player_id):
		return ActionResult.failure(REASON_NOT_RESTING)
	return ActionResult.success(_end_rest(player_id, REST_END_REQUESTED, _clock.world_time_sec))


# ------------------------------------------------------------ ServerSystem

func on_registered(world: ServerWorld) -> void:
	_world_ref = weakref(world)


## Server movement factor (ServerWorld.step_movement): wounds, needs, death.
## A resting player does not move at all (P2-T8).
func player_movement_multiplier(player_id: String) -> float:
	if _resting.has(player_id):
		return DEAD_MULTIPLIER
	return movement_speed_multiplier(player_id)


## A player that has a character may create the next one only when this one
## is dead and the delay has passed (P2-T9). Unknown players (no vitals yet:
## the first character) are not this system's business.
func new_character_block_reason(player_id: String) -> String:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals == null:
		return ""
	if vitals.is_alive():
		return REASON_CHARACTER_ALIVE
	# No action death time yet: the delay starts at the player's next online
	# instant (on_player_online).
	if vitals.died_at_action_time == PlayerVitals.NOT_DEAD_TIME:
		return REASON_RESPAWN_WAIT
	if _clock.action_time_sec < vitals.died_at_action_time + _settings.respawn_delay_sec:
		return REASON_RESPAWN_WAIT
	return ""


## The world started the player's next character (ServerWorld.start_new_character,
## reached from this system's own integration or from a creation request):
## initial vitals, no wounds, no infection. The infection RNG stream of the
## player continues. Queues "player_respawned".
func on_character_started(world: ServerWorld, player_id: String) -> void:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals == null:
		return
	var world_time: float = _new_character_world_time if _new_character_world_time >= 0.0 else _clock.world_time_sec
	vitals.health = _settings.max_health
	vitals.stamina = _settings.max_stamina
	vitals.hunger = _settings.respawn_hunger
	vitals.thirst = _settings.respawn_thirst
	vitals.fatigue = _settings.respawn_fatigue
	vitals.injuries.clear()
	vitals.infection = InfectionState.new()
	vitals.died_at_world_time = PlayerVitals.NOT_DEAD_TIME
	vitals.died_at_action_time = PlayerVitals.NOT_DEAD_TIME
	vitals.body_risen = false
	_pending_damage.erase(player_id)
	_resting.erase(player_id)
	var state: PlayerState = world.get_player(player_id)
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_RESPAWNED,
		"player_id": player_id,
		"position": [state.position.x, state.position.y, state.position.z],
		"character_generation": state.character_generation,
		"world_time": world_time,
	}
	_push_event(event)
	GameLogger.info("survival", "new character started", event)


## A dead character is finished: it can neither pick up nor put down items
## while the player waits for the new character (P2-T4). A resting player
## must get up first: it cannot attack or handle items (P2-T8).
func player_action_block_reason(player_id: String) -> String:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals != null and not vitals.is_alive():
		return REASON_PLAYER_DEAD
	return REASON_PLAYER_RESTING if _resting.has(player_id) else ""


## True for a player whose current character is dead (P2-T14; asked through
## ServerWorld.is_player_dead). False for a player this system does not know.
func player_is_dead(player_id: String) -> bool:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	return vitals != null and not vitals.is_alive()


func on_player_online(_world: ServerWorld, player_id: String) -> void:
	_online[player_id] = true
	if not _vitals.has(player_id):
		_vitals[player_id] = PlayerVitals.create_default(_settings, _seed_for(player_id))
	elif not _vitals[player_id].is_alive():
		# A dead player from an older fragment has no death timestamp (schema v1)
		# or no action death time (before v4). Start the new-character
		# delay on the first online instant after migration.
		var dead: PlayerVitals = _vitals[player_id]
		if dead.died_at_world_time == PlayerVitals.NOT_DEAD_TIME:
			dead.died_at_world_time = _clock.world_time_sec
		if dead.died_at_action_time == PlayerVitals.NOT_DEAD_TIME:
			dead.died_at_action_time = _clock.action_time_sec


func on_player_offline(_world: ServerWorld, player_id: String) -> void:
	_online.erase(player_id)
	# Leaving ends a rest without an event: the player is gone for everybody.
	_resting.erase(player_id)
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals != null:
		_flush_survival_damage(player_id, vitals, _clock.world_time_sec)


func step(world: ServerWorld, action_delta: float, world_delta: float) -> void:
	if world_delta <= 0.0:
		_sprinting_this_step.clear()
		return
	var action_elapsed: float = action_delta if is_finite(action_delta) and action_delta > 0.0 else 0.0
	# ServerWorld advances its clock before systems. The fallbacks also make
	# direct unit calls deterministic when the supplied test clock stayed at 0.
	var step_start: float = maxf(_clock.world_time_sec - world_delta, 0.0)
	var step_end: float = step_start + world_delta
	_step_world_start = step_start
	_step_action_end = maxf(_clock.action_time_sec, action_elapsed)
	_step_action_start = _step_action_end - action_elapsed
	_step_action_per_world_sec = action_elapsed / world_delta
	for player_id: String in _online:
		var vitals: PlayerVitals = _vitals.get(player_id, null)
		if vitals == null:
			continue
		_advance_player(world, player_id, vitals, step_start, step_end)
	_sprinting_this_step.clear()


func to_player_fragment(player_id: String) -> Dictionary:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	return {} if vitals == null else vitals.to_dict()


func restore_player_fragment(player_id: String, fragment: Dictionary) -> PackedStringArray:
	var parsed: Array = PlayerVitals.from_dict(fragment, _settings)
	var errors: PackedStringArray = parsed[1]
	if not errors.is_empty():
		var prefixed: PackedStringArray = []
		for error: String in errors:
			prefixed.append("%s: %s" % [player_id, error])
		return prefixed
	var vitals: PlayerVitals = parsed[0]
	for wound: Wound in vitals.injuries:
		_ids.reserve_existing_id(wound.wound_id)
	# A schema v1 fragment has no death time. Without one a dead player that
	# is saved again before coming online would be written as a current
	# fragment the next load refuses (health/death timestamp mismatch): stamp
	# the (already restored) calendar clock. The action death time stays
	# unset, so the new-character delay starts at the next login.
	if not vitals.is_alive() and vitals.died_at_world_time == PlayerVitals.NOT_DEAD_TIME:
		vitals.died_at_world_time = _clock.world_time_sec
	_vitals[player_id] = vitals
	return PackedStringArray()


# ------------------------------------------------------------ internals

## Advances alternating living/dead portions of one calendar interval (the
## tick set up by step()). This lets a large tick cross an exact death or
## respawn boundary with the same result as many small ticks. The respawn
## delay is action time: its deadline is mapped into the calendar interval
## of the tick.
func _advance_player(world: ServerWorld, player_id: String, vitals: PlayerVitals, start_time: float, end_time: float) -> void:
	var cursor: float = start_time
	while cursor < end_time:
		# Resting can end inside the tick (death), never start.
		_step_resting = _resting.has(player_id)
		# A new character can start inside the tick: asked again each round.
		_step_hunger_factor = world.player_modifier(player_id, PlayerModifier.HUNGER_RATE)
		_step_fatigue_rate_factor = world.player_modifier(player_id, PlayerModifier.FATIGUE_RATE)
		_step_fatigue_recovery_factor = world.player_modifier(player_id, PlayerModifier.FATIGUE_RECOVERY)
		_step_wound_healing_factor = world.player_modifier(player_id, PlayerModifier.WOUND_HEALING)
		if not vitals.is_alive():
			if vitals.died_at_world_time == PlayerVitals.NOT_DEAD_TIME:
				vitals.died_at_world_time = cursor
			if vitals.died_at_action_time == PlayerVitals.NOT_DEAD_TIME:
				vitals.died_at_action_time = _action_time_at(cursor)
			var respawn_action_at: float = vitals.died_at_action_time + _settings.respawn_delay_sec
			if respawn_action_at > _step_action_end:
				return
			# Where players create their characters themselves, the dead one
			# waits for that request (ServerWorld.create_character, P2-T9).
			if world.require_character_creation:
				return
			# A deadline that passed before this tick (offline) fires at once.
			var respawn_at: float = clampf(_world_time_at(respawn_action_at), cursor, end_time)
			if not _start_new_character(world, player_id, respawn_at):
				return
			cursor = respawn_at
			continue
		var remaining: float = end_time - cursor
		var infection_boundary: float = _infection_time_to_boundary(vitals)
		var crosses_infection_boundary: bool = infection_boundary >= 0.0 and infection_boundary <= remaining
		var segment: float = infection_boundary if crosses_infection_boundary else remaining
		if _step_resting:
			# A sleeper in danger wakes at the instant the danger begins (P2-T10):
			# that instant is a boundary of the interval, so the rest of the tick
			# is integrated awake and a big tick gives the result of small ones.
			var wake_offset: float = _rest_wake_offset(vitals, maxf(segment, 0.0))
			if wake_offset >= 0.0:
				_advance_living(player_id, vitals, wake_offset, cursor)
				cursor += wake_offset
				_wake_in_danger(player_id, vitals, _rest_wake_cause, cursor)
				continue
		if segment <= 0.0:
			_advance_infection_stage(player_id, vitals, cursor)
			if vitals.infection.stage == InfectionState.Stage.ZOMBIFIED:
				_mark_dead(player_id, vitals, cursor, _action_time_at(cursor), CAUSE_INFECTION)
			continue
		var death_offset: float = _survival_death_offset(vitals, segment)
		if death_offset < 0.0:
			_advance_living(player_id, vitals, segment, cursor)
			cursor += segment
			if crosses_infection_boundary:
				_advance_infection_stage(player_id, vitals, cursor)
				if vitals.infection.stage == InfectionState.Stage.ZOMBIFIED:
					_mark_dead(player_id, vitals, cursor, _action_time_at(cursor), CAUSE_INFECTION)
				continue
			return
		var cause: String = _survival_damage_cause(vitals, death_offset)
		_advance_living(player_id, vitals, death_offset, cursor)
		vitals.health = 0.0
		cursor += death_offset
		_mark_dead(player_id, vitals, cursor, _action_time_at(cursor), cause)


## Applies continuous living-player rules for exactly `elapsed` calendar
## seconds starting at calendar time `start_time` of the current tick.
func _advance_living(player_id: String, vitals: PlayerVitals, elapsed: float, start_time: float) -> void:
	if elapsed <= 0.0:
		return
	var recovery_duration: float = _natural_recovery_duration(vitals, elapsed)
	var recovery: float = _settings.health_recovery_per_world_sec * recovery_duration
	var bleeding_damage: float = _bleeding_rate(vitals) * elapsed
	var starvation_damage: float = _settings.starvation_health_loss_per_world_sec * _need_time_at_max(vitals, NeedKind.Kind.HUNGER, elapsed)
	var dehydration_damage: float = _settings.dehydration_health_loss_per_world_sec * _need_time_at_max(vitals, NeedKind.Kind.THIRST, elapsed)
	var infection_damage: float = _settings.infection_health_loss_per_world_sec(vitals.infection.stage) * elapsed
	var total_damage: float = bleeding_damage + starvation_damage + dehydration_damage + infection_damage
	if recovery > 0.0:
		vitals.health = minf(vitals.health + recovery, _settings.max_health)
	if recovery_duration > 0.0 and _settings.wound_recovery_per_world_sec > 0.0:
		_heal_wounds(vitals, recovery_duration)
	if total_damage > 0.0:
		vitals.health = maxf(vitals.health - total_damage, 0.0)
		_accumulate_survival_damage(player_id, vitals, start_time, start_time + elapsed, bleeding_damage, starvation_damage, dehydration_damage, infection_damage)
	var stamina_recovery: float = _stamina_recovery(player_id, vitals, elapsed)
	if stamina_recovery > 0.0:
		vitals.stamina = minf(vitals.stamina + stamina_recovery, _settings.max_stamina)
	_advance_needs(player_id, vitals, elapsed)
	if vitals.infection.is_infected() and vitals.infection.stage != InfectionState.Stage.ZOMBIFIED:
		vitals.infection.stage_elapsed_world_sec += elapsed


## -1 when survival damage cannot kill during elapsed; otherwise the first
## death offset. Bisection is deterministic and much tighter than gameplay's
## 1e-3 tolerance while handling different need-max crossing times.
func _survival_death_offset(vitals: PlayerVitals, elapsed: float) -> float:
	if _health_after_elapsed(vitals, elapsed) > 0.0:
		return -1.0
	var low: float = 0.0
	var high: float = elapsed
	for _iteration: int in DEATH_SEARCH_ITERATIONS:
		var middle: float = (low + high) * 0.5
		if _health_after_elapsed(vitals, middle) > 0.0:
			low = middle
		else:
			high = middle
	return high


func _health_after_elapsed(vitals: PlayerVitals, elapsed: float) -> float:
	var recovered: float = minf(
		vitals.health + _settings.health_recovery_per_world_sec * _natural_recovery_duration(vitals, elapsed),
		_settings.max_health
	)
	var damage: float = _bleeding_rate(vitals) * elapsed
	damage += _settings.starvation_health_loss_per_world_sec * _need_time_at_max(vitals, NeedKind.Kind.HUNGER, elapsed)
	damage += _settings.dehydration_health_loss_per_world_sec * _need_time_at_max(vitals, NeedKind.Kind.THIRST, elapsed)
	damage += _settings.infection_health_loss_per_world_sec(vitals.infection.stage) * elapsed
	return recovered - damage


## Duration within `elapsed` for which all needs are GOOD. Bleeding or an
## active infection health-loss effect makes it zero. A rising need ends the
## window when it reaches the caution threshold; a falling need (fatigue
## while resting, P2-T8) that starts at or above the threshold opens it when
## it drops below. Needs change linearly, so the window is one interval.
func _natural_recovery_duration(vitals: PlayerVitals, elapsed: float) -> float:
	if _has_bleeding(vitals) or _settings.infection_health_loss_per_world_sec(vitals.infection.stage) > 0.0:
		return 0.0
	var good_from: float = 0.0
	var good_until: float = elapsed
	for kind_index: int in NeedKind.KIND_NAMES.size():
		var kind: NeedKind.Kind = kind_index as NeedKind.Kind
		var value: float = _need_value(vitals, kind)
		var rate: float = _need_rate(kind)
		if value >= _settings.need_caution_threshold:
			if rate >= 0.0:
				return 0.0
			good_from = maxf(good_from, (value - _settings.need_caution_threshold) / -rate)
		elif rate > 0.0:
			good_until = minf(good_until, (_settings.need_caution_threshold - value) / rate)
	return maxf(good_until - good_from, 0.0)


func _need_time_at_max(vitals: PlayerVitals, kind: NeedKind.Kind, elapsed: float) -> float:
	var value: float = _need_value(vitals, kind)
	var rate: float = _need_rate(kind)
	if value >= _settings.need_max:
		# A need at its maximum stays there unless it is falling.
		return elapsed if rate >= 0.0 else 0.0
	if rate <= 0.0:
		return 0.0
	return maxf(elapsed - (_settings.need_max - value) / rate, 0.0)


func _bleeding_rate(vitals: PlayerVitals) -> float:
	var rate: float = 0.0
	for wound: Wound in vitals.injuries:
		if wound.is_bleeding:
			rate += _settings.bleeding_health_loss_per_severity_per_world_sec * _settings.bleeding_type_multiplier(wound.wound_type) * wound.severity
	return rate


func _has_bleeding(vitals: PlayerVitals) -> bool:
	for wound: Wound in vitals.injuries:
		if wound.is_bleeding:
			return true
	return false


func _heal_wounds(vitals: PlayerVitals, elapsed: float) -> void:
	var reduction: float = _settings.wound_recovery_per_world_sec * _step_wound_healing_factor * elapsed
	for index: int in range(vitals.injuries.size() - 1, -1, -1):
		var wound: Wound = vitals.injuries[index]
		wound.severity = maxf(wound.severity - reduction, 0.0)
		if wound.severity <= 0.0:
			vitals.injuries.remove_at(index)


## Stamina regained during `elapsed` calendar seconds of the current tick.
## The rate is per action second; the worst-need multiplier is integrated
## across every (calendar) threshold crossed during the interval instead of
## applying the end category to the whole tick.
func _stamina_recovery(player_id: String, vitals: PlayerVitals, elapsed: float) -> float:
	if _sprinting_this_step.has(player_id) or _settings.stamina_regen_per_sec <= 0.0:
		return 0.0
	var boundaries: Array[float] = [0.0, elapsed]
	for kind_index: int in NeedKind.KIND_NAMES.size():
		var kind: NeedKind.Kind = kind_index as NeedKind.Kind
		var value: float = _need_value(vitals, kind)
		# Negative while fatigue falls during rest: the crossing times below
		# hold for both directions.
		var rate: float = _need_rate(kind)
		if rate == 0.0:
			continue
		for threshold: float in [_settings.need_caution_threshold, _settings.need_danger_threshold]:
			var crossing: float = (threshold - value) / rate
			if crossing > 0.0 and crossing < elapsed:
				boundaries.append(crossing)
	boundaries.sort()
	var recovered: float = 0.0
	for index: int in range(boundaries.size() - 1):
		var segment_start: float = boundaries[index]
		var segment_end: float = boundaries[index + 1]
		var category: NeedKind.Category = _worst_need_category_at(vitals, (segment_start + segment_end) * 0.5)
		recovered += _settings.stamina_regen_per_sec * _settings.stamina_regen_multiplier(category) * (segment_end - segment_start)
	# `recovered` was summed over calendar seconds: convert to action seconds.
	return recovered * _step_action_per_world_sec * _settings.infection_stamina_regen_multiplier(vitals.infection.stage)


func _worst_need_category_at(vitals: PlayerVitals, elapsed: float) -> NeedKind.Category:
	var worst: NeedKind.Category = NeedKind.Category.GOOD
	for kind_index: int in NeedKind.KIND_NAMES.size():
		var kind: NeedKind.Kind = kind_index as NeedKind.Kind
		var projected: float = clampf(_need_value(vitals, kind) + _need_rate(kind) * elapsed, 0.0, _settings.need_max)
		var category: NeedKind.Category = NeedKind.category_for(projected, _settings.need_caution_threshold, _settings.need_danger_threshold)
		worst = maxi(worst, category) as NeedKind.Category
	return worst


func _survival_damage_cause(vitals: PlayerVitals, elapsed: float, bleeding_damage: float = -1.0, starvation_damage: float = -1.0, dehydration_damage: float = -1.0, infection_damage: float = -1.0) -> String:
	var has_bleeding: bool = bleeding_damage > 0.0 if bleeding_damage >= 0.0 else _bleeding_rate(vitals) * elapsed > 0.0
	var has_starvation: bool = starvation_damage > 0.0 if starvation_damage >= 0.0 else _settings.starvation_health_loss_per_world_sec * _need_time_at_max(vitals, NeedKind.Kind.HUNGER, elapsed) > 0.0
	var has_dehydration: bool = dehydration_damage > 0.0 if dehydration_damage >= 0.0 else _settings.dehydration_health_loss_per_world_sec * _need_time_at_max(vitals, NeedKind.Kind.THIRST, elapsed) > 0.0
	var has_infection: bool = infection_damage > 0.0 if infection_damage >= 0.0 else _settings.infection_health_loss_per_world_sec(vitals.infection.stage) * elapsed > 0.0
	var need_cause: String = ""
	if has_starvation and has_dehydration:
		need_cause = CAUSE_STARVATION_DEHYDRATION
	elif has_starvation:
		need_cause = CAUSE_STARVATION
	elif has_dehydration:
		need_cause = CAUSE_DEHYDRATION
	var cause: String = need_cause
	if has_bleeding:
		cause = CAUSE_BLEEDING if cause.is_empty() else "%s_%s" % [CAUSE_BLEEDING, cause]
	if has_infection:
		cause = CAUSE_INFECTION if cause.is_empty() else "%s_%s" % [cause, CAUSE_INFECTION]
	return cause


func _infection_time_to_boundary(vitals: PlayerVitals) -> float:
	var stage: InfectionState.Stage = vitals.infection.stage
	if stage < InfectionState.Stage.LATENT or stage > InfectionState.Stage.TERMINAL:
		return -1.0
	var duration: float = _settings.infection_stage_duration_world_sec(stage, vitals.infection.exposure)
	return maxf(duration - vitals.infection.stage_elapsed_world_sec, 0.0)


func _advance_infection_stage(player_id: String, vitals: PlayerVitals, world_time: float) -> void:
	var previous: InfectionState.Stage = vitals.infection.stage
	if previous < InfectionState.Stage.LATENT or previous >= InfectionState.Stage.ZOMBIFIED:
		return
	vitals.infection.stage = (int(previous) + 1) as InfectionState.Stage
	vitals.infection.stage_entered_at_world_time = world_time
	vitals.infection.stage_elapsed_world_sec = 0.0
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_INFECTION_STAGE_CHANGED,
		"player_id": player_id,
		"from": InfectionState.stage_name(previous),
		"to": InfectionState.stage_name(vitals.infection.stage),
		"world_time": world_time,
	}
	_push_event(event)
	GameLogger.info("survival", "player infection stage changed", event)
	# The configured stage wakes a sleeper (P2-T10). Turning itself is a death
	# and ends the rest there (_mark_dead).
	if _resting.has(player_id) and vitals.infection.stage != InfectionState.Stage.ZOMBIFIED and _infection_wakes(vitals):
		_end_rest(player_id, REST_END_INFECTION, world_time)


## The danger `vitals` is in now, as rest_danger() reports it: checked in the
## order of REST_DANGERS.
func _rest_danger_of(vitals: PlayerVitals) -> String:
	if vitals.health <= _settings.rest_wake_health():
		return REST_END_LOW_HEALTH
	if _settings.rest_wake_on_need_danger:
		if vitals.thirst >= _settings.need_danger_threshold:
			return REST_END_THIRST
		if vitals.hunger >= _settings.need_danger_threshold:
			return REST_END_HUNGER
	return REST_END_INFECTION if _infection_wakes(vitals) else NO_DANGER


func _infection_wakes(vitals: PlayerVitals) -> bool:
	return _settings.rest_wake_infection_stage != InfectionState.Stage.NONE and vitals.infection.stage >= _settings.rest_wake_infection_stage


## Calendar seconds from now until the resting player being integrated is in
## a danger that wakes it, when that happens within `elapsed`: 0 when it is
## in danger already, -1 when it sleeps on. Sets `_rest_wake_cause`. The
## infection stage is not looked ahead here: a stage change is a boundary of
## its own (_advance_infection_stage). Health is searched by bisection like a
## death (_survival_death_offset): after the natural recovery window, which
## can only raise it, the health of a sleeper never rises again.
func _rest_wake_offset(vitals: PlayerVitals, elapsed: float) -> float:
	_rest_wake_cause = _rest_danger_of(vitals)
	if _rest_wake_cause != NO_DANGER:
		return 0.0
	var offset: float = -1.0
	var wake_health: float = _settings.rest_wake_health()
	if _health_after_elapsed(vitals, elapsed) <= wake_health:
		var low: float = 0.0
		var high: float = elapsed
		for _iteration: int in DEATH_SEARCH_ITERATIONS:
			var middle: float = (low + high) * 0.5
			if _health_after_elapsed(vitals, middle) > wake_health:
				low = middle
			else:
				high = middle
		offset = high
		_rest_wake_cause = REST_END_LOW_HEALTH
	if _settings.rest_wake_on_need_danger:
		for kind: NeedKind.Kind in [NeedKind.Kind.THIRST, NeedKind.Kind.HUNGER]:
			var rate: float = _need_rate(kind)
			if rate <= 0.0:
				continue
			var crossing: float = (_settings.need_danger_threshold - _need_value(vitals, kind)) / rate
			if crossing <= elapsed and (offset < 0.0 or crossing < offset):
				offset = crossing
				_rest_wake_cause = REST_END_THIRST if kind == NeedKind.Kind.THIRST else REST_END_HUNGER
	return offset


## Wakes the sleeper at the instant `cause` began. The integration up to that
## instant can end a rounding error short of the limit: the value is put on
## it, so the danger is there for everything that asks afterwards (the next
## lie-down request is refused, not accepted and woken again).
func _wake_in_danger(player_id: String, vitals: PlayerVitals, cause: String, world_time: float) -> void:
	match cause:
		REST_END_LOW_HEALTH:
			vitals.health = minf(vitals.health, _settings.rest_wake_health())
		REST_END_THIRST, REST_END_HUNGER:
			var kind: NeedKind.Kind = NeedKind.Kind.THIRST if cause == REST_END_THIRST else NeedKind.Kind.HUNGER
			var before: NeedKind.Category = need_category(player_id, kind)
			vitals.set(NeedKind.kind_name(kind), maxf(_need_value(vitals, kind), _settings.need_danger_threshold))
			_report_need_category_change(player_id, vitals, kind, before)
	_end_rest(player_id, cause, world_time)


## Adds one tick's time-based damage to the player's unreported total and
## reports it once the configured interval (action time) has passed.
## `start_time`/`end_time` are calendar instants of the current tick. Health was already
## reduced by the caller; batching only limits events and log lines.
func _accumulate_survival_damage(player_id: String, vitals: PlayerVitals, start_time: float, end_time: float, bleeding: float, starvation: float, dehydration: float, infection: float) -> void:
	var pending: Dictionary = _pending_damage.get(player_id, {})
	if pending.is_empty():
		pending = {"since": _action_time_at(start_time), "bleeding": 0.0, "starvation": 0.0, "dehydration": 0.0, "infection": 0.0}
		_pending_damage[player_id] = pending
	pending["bleeding"] = float(pending["bleeding"]) + bleeding
	pending["starvation"] = float(pending["starvation"]) + starvation
	pending["dehydration"] = float(pending["dehydration"]) + dehydration
	pending["infection"] = float(pending["infection"]) + infection
	if _action_time_at(end_time) - float(pending["since"]) + DAMAGE_REPORT_EPSILON_SEC >= _settings.survival_damage_event_interval_sec:
		_flush_survival_damage(player_id, vitals, end_time)


## Reports and clears the player's unreported time-based damage, if any.
func _flush_survival_damage(player_id: String, vitals: PlayerVitals, world_time: float) -> void:
	var pending: Dictionary = _pending_damage.get(player_id, {})
	if pending.is_empty():
		return
	_pending_damage.erase(player_id)
	var bleeding: float = float(pending["bleeding"])
	var starvation: float = float(pending["starvation"])
	var dehydration: float = float(pending["dehydration"])
	var infection: float = float(pending["infection"])
	var total: float = bleeding + starvation + dehydration + infection
	if total <= 0.0:
		return
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_SURVIVAL_DAMAGE,
		"player_id": player_id,
		"cause": _survival_damage_cause(vitals, 0.0, bleeding, starvation, dehydration, infection),
		"damage": total,
		"health_after": vitals.health,
		"world_time": world_time,
	}
	_push_event(event)
	GameLogger.info("survival", "player survival damage", event)


## `world_time` (calendar) stamps the death and its events; `action_time`
## starts the new-character delay. The character's belongings stay with its
## body (corpse-loot; on the ground without one) before the death is
## reported (docs/00 ADR-007).
func _mark_dead(player_id: String, vitals: PlayerVitals, world_time: float, action_time: float, cause: String) -> void:
	vitals.health = 0.0
	vitals.died_at_world_time = world_time
	vitals.died_at_action_time = action_time
	# Report damage taken up to the death before the death itself.
	_flush_survival_damage(player_id, vitals, world_time)
	# A dead character does not rest (P2-T8).
	if _resting.has(player_id):
		_end_rest(player_id, REST_END_DIED, world_time)
	var dying_world: ServerWorld = _registered_world()
	if dying_world != null:
		player_dying.emit(dying_world, player_id, cause, vitals.infection.stage)
	_leave_belongings(player_id)
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_DIED,
		"player_id": player_id,
		"cause": cause,
		"world_time": world_time,
	}
	_push_event(event)
	GameLogger.info("survival", "player died", event)
	# Hook for other systems (P2-T5: a zombie where an infected player died).
	var world: ServerWorld = _registered_world()
	if world != null:
		player_died.emit(world, player_id, cause, vitals.infection.stage)


## The world this system is registered in (null before on_registered or
## after the world is gone).
func _registered_world() -> ServerWorld:
	return (_world_ref.get_ref() as ServerWorld) if _world_ref != null else null


## Everything the (dead) player carries goes into its body (belongings_sink,
## corpse-loot), or to the world where it is when no body is made. A
## failure is logged and left to ServerWorld.start_new_character, which
## drops again before the new character starts, so nothing is carried over.
func _leave_belongings(player_id: String) -> void:
	var world: ServerWorld = _registered_world()
	if world == null:
		GameLogger.error("survival", "dead player's items not dropped: system is not registered in a world", {"player_id": player_id, "operation": "leave_belongings"})
		return
	# corpse-loot (user: "전부 시체 안"): the body keeps everything. Only a
	# body that cannot be made leaves the belongings on the ground.
	if belongings_sink.is_valid() and bool(belongings_sink.call(player_id)):
		return
	var dropped: ActionResult = world.drop_all_player_items(player_id)
	if not dropped.ok:
		GameLogger.error("survival", "dead player's items not dropped", {"player_id": player_id, "reason": dropped.reason, "operation": "leave_belongings"})


## The player's next character starts by itself (docs/00 ADR-007; only
## where creation is not required, P2-T9): spawn point, empty inventory and
## the next character generation (ServerWorld.start_new_character), which
## calls on_character_started() to reset the vitals. `world_time` is the
## calendar instant of the start inside the tick.
func _start_new_character(world: ServerWorld, player_id: String, world_time: float) -> bool:
	_new_character_world_time = world_time
	var started: ActionResult = world.start_new_character(player_id)
	_new_character_world_time = NO_PENDING_TIME
	if not started.ok:
		GameLogger.error("survival", "new character rejected", {"player_id": player_id, "reason": started.reason, "operation": "start_new_character"})
		return false
	return true

## Action time at a calendar instant of the tick set up by step().
func _action_time_at(world_time: float) -> float:
	return _step_action_start + (world_time - _step_world_start) * _step_action_per_world_sec


## Calendar instant of the current tick at which the action clock reaches
## `action_time`: the tick start if that already passed, INF if action time
## does not advance in this tick.
func _world_time_at(action_time: float) -> float:
	var wait: float = action_time - _step_action_start
	if wait <= 0.0:
		return _step_world_start
	if _step_action_per_world_sec <= 0.0:
		return INF
	return _step_world_start + wait / _step_action_per_world_sec


## Moves each need by rate * world_delta (clamped to 0..need_max; the rate
## of fatigue is negative while the player rests) and logs category changes
## so balance problems are visible in server logs.
func _advance_needs(player_id: String, vitals: PlayerVitals, world_delta: float) -> void:
	for kind_index: int in NeedKind.KIND_NAMES.size():
		var kind: NeedKind.Kind = kind_index as NeedKind.Kind
		var before: NeedKind.Category = need_category(player_id, kind)
		var moved: float = clampf(_need_value(vitals, kind) + _need_rate(kind) * world_delta, 0.0, _settings.need_max)
		vitals.set(NeedKind.kind_name(kind), moved)
		_report_need_category_change(player_id, vitals, kind, before)


## Need units per calendar second of the player being integrated: the usual
## growth, or the resting rates (fatigue falls) while it rests (P2-T8). Only
## valid inside _advance_player, which sets `_step_resting` and the
## player's modifiers: hunger times its factor; fatigue times the recovery
## factor while it falls and the rate factor while it rises.
func _need_rate(kind: NeedKind.Kind) -> float:
	var rate: float = _settings.resting_need_rate_per_world_sec(kind) if _step_resting else _settings.need_rate_per_world_sec(kind)
	match kind:
		NeedKind.Kind.HUNGER:
			return rate * _step_hunger_factor
		NeedKind.Kind.FATIGUE:
			return rate * (_step_fatigue_recovery_factor if rate < 0.0 else _step_fatigue_rate_factor)
	return rate


## What the world's modifier systems say about one rule for this player
## (ServerWorld.player_modifier); 1.0 outside a world.
func _modifier(player_id: String, key: String) -> float:
	var world: ServerWorld = _registered_world()
	return world.player_modifier(player_id, key) if world != null else FULL_MULTIPLIER


## Ends the rest of `player_id` and queues / logs "player_rest_ended". The
## caller checked that the player rests. Returns the event.
func _end_rest(player_id: String, cause: String, world_time: float) -> Dictionary:
	_resting.erase(player_id)
	var event: Dictionary = {
		"event_type": EVENT_PLAYER_REST_ENDED,
		"player_id": player_id,
		"cause": cause,
		"world_time": world_time,
	}
	_push_event(event)
	GameLogger.info("survival", "player rest ended", event)
	rest_changed.emit(player_id, false)
	return event


## Queues and logs "need_category_changed" when the category of `kind`
## differs from `before`.
func _report_need_category_change(player_id: String, vitals: PlayerVitals, kind: NeedKind.Kind, before: NeedKind.Category) -> void:
	var after: NeedKind.Category = need_category(player_id, kind)
	if after == before:
		return
	var event: Dictionary = {
		"event_type": EVENT_NEED_CATEGORY_CHANGED,
		"player_id": player_id, "need": NeedKind.kind_name(kind),
		"category": NeedKind.category_name(after), "value": _need_value(vitals, kind),
		"world_time": _clock.world_time_sec,
	}
	_push_event(event)
	GameLogger.info("survival", "need category changed", event)


func _need_value(vitals: PlayerVitals, kind: NeedKind.Kind) -> float:
	return float(vitals.get(NeedKind.kind_name(kind)))


func _check_living(player_id: String) -> String:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals == null:
		return REASON_UNKNOWN_PLAYER
	if not vitals.is_alive():
		return REASON_PLAYER_DEAD
	return ""


func _wound_multiplier(player_id: String, handling: bool, penalty: float, minimum: float) -> float:
	var vitals: PlayerVitals = _vitals.get(player_id, null)
	if vitals == null:
		return FULL_MULTIPLIER
	if not vitals.is_alive():
		return DEAD_MULTIPLIER
	var total_severity: float = 0.0
	for wound: Wound in vitals.injuries:
		var relevant: bool = BodyPart.affects_handling(wound.body_part) if handling else BodyPart.affects_movement(wound.body_part)
		if relevant:
			total_severity += wound.severity
	return clampf(FULL_MULTIPLIER - penalty * total_severity, minimum, FULL_MULTIPLIER)


func _seed_for(player_id: String) -> int:
	return ("%d:%s" % [_settings.rng_seed, player_id]).hash()


func _push_event(event: Dictionary) -> void:
	_events.append(event.duplicate(true))
	while _events.size() > _settings.max_pending_events:
		_events.pop_front()
		dropped_event_count += 1
