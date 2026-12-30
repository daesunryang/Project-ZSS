class_name SkillService
extends ServerSystem
## Server-authoritative player skill levels (F-9, FD-3, FD-8). System id
## "skills". No networking here (SkillNetModule), no nodes.
##
## What it owns: the experience of every player's current character
## (PlayerSkills), saved as the player file fragment "skills". Only server
## rules add experience: a client never sends experience, a level or a cost.
##
## Public API:
##   add_xp(player_id, skill_id, amount) -> ActionResult
##       reasons: unknown_skill, conditioned_skill, bad_amount, invalid_player
##   change_condition(player_id, skill_id, delta) -> ActionResult
##       fitness / strength up or down, 0..max_xp; reasons: unknown_skill,
##       not_conditioned, bad_amount, invalid_player
##   record_structure_built(player_id)   construction experience (and
##                                       strength) for one finished structure
##                                       (BuildingService)
##   record_repair_done(player_id)       repair experience for one finished
##                                       repair (hook for F-10)
##   record_melee_swing(player_id, hit)  melee experience for a swing that
##                                       hit, strength for any swing
##                                       (CombatService)
##   record_crafted(player_id, skill, n) experience for something it made
##   record_treatment(player_id)         medical experience for a treatment
##                                       that worked (ItemConsumption)
##   record_sprint(player_id, sec)       running experience and fitness for
##                                       accepted running time
##                                       (SurvivalService.player_sprinted)
##   record_crawl(player_id, sec)        stealth experience for moving prone
##                                       (PostureService.player_crawled)
##   level_of(player_id, skill_id), xp_of(player_id, skill_id)
##   reduced_costs(player_id, skill_id, costs)  the material costs a player
##       pays with its level of `skill_id` (SkillRules.reduced_costs);
##       BuildingService uses "construction", F-10 uses "repair"
##   rows_of(player_id)                  one row per skill that has
##                                       experience, for the owner HUD
##   drain_changed_players()             players whose skills changed since
##                                       the last call (SkillNetModule)
##
## The skill list is SkillCatalog (one list for players and NPCs). Only
## construction and repair levels change anything (material costs); the
## levels of every other skill, fitness and strength included, have no
## effect yet (docs/15 §34.1).
##
## Fitness and strength (SkillCatalog.KIND_CONDITIONED) are stored like the
## other skills but nothing "trains" them: running raises fitness, work
## (a finished structure, a melee swing) raises strength, and both fall
## slowly while the character starves: every
## SkillSettings.condition_check_period_world_hours of calendar time, each
## online living player whose hunger is in the DANGER category loses
## condition_loss_xp_per_check of both. The time towards the next check and
## the running / crawling seconds not yet turned into experience are session
## state (not saved). PROVISIONAL (docs/15 SK-004).
##
## Characters (docs/00 ADR-007, permanent death): skills belong to the
## character. A new character after a death starts at level 1 in every
## skill (on_character_started). PROVISIONAL (docs/15 F9-005).

const SYSTEM_ID: String = "skills"
const SKILL_CONSTRUCTION: String = SkillCatalog.CONSTRUCTION
const SKILL_REPAIR: String = SkillCatalog.REPAIR
const SECONDS_PER_HOUR: float = 3600.0
## A modifier that changes nothing.
const NO_MODIFIER: float = 1.0
## Tolerance when whole points are taken out of a modified amount (2 x 1.25
## x 2 must be 5, not 4 with 0.9999999 left over).
const XP_CARRY_EPSILON: float = 0.000001

const REASON_UNKNOWN_SKILL: String = "unknown_skill"
## add_xp on fitness or strength: only change_condition moves those.
const REASON_CONDITIONED_SKILL: String = "conditioned_skill"
## change_condition on a skill that is not fitness or strength.
const REASON_NOT_CONDITIONED: String = "not_conditioned"
const REASON_BAD_AMOUNT: String = "bad_amount"
const REASON_INVALID_PLAYER: String = "invalid_player"

## Row keys (rows_of, SkillNetModule, ClientSkillState).
const KEY_SKILL_ID: String = "skill_id"
const KEY_LEVEL: String = "level"
const KEY_XP: String = "xp"
const KEY_LEVEL_START_XP: String = "level_start_xp"
const KEY_NEXT_LEVEL_XP: String = "next_level_xp"

var _settings: SkillSettings
## player id -> skills of its current character.
var _skills: Dictionary[String, PlayerSkills] = {}
## player id -> true: changed since drain_changed_players().
var _changed: Dictionary[String, bool] = {}
## Players in the world (the starving check looks at these only).
var _online: Dictionary[String, bool] = {}
## player id -> seconds of running / crawling not yet turned into
## experience. Session state, never saved.
var _running_sec: Dictionary[String, float] = {}
var _fitness_sec: Dictionary[String, float] = {}
var _crawl_sec: Dictionary[String, float] = {}
## Calendar seconds since the last starving check. Session state.
var _condition_elapsed_world_sec: float = 0.0
## The world this system is registered in. Weak: the world owns its systems.
var _world_ref: WeakRef = null
## player id -> {skill id: the fraction of a point a modified experience
## amount left over}. Session state, never saved.
var _xp_carry: Dictionary[String, Dictionary] = {}


func _init(settings: SkillSettings) -> void:
	_settings = settings


func get_system_id() -> String:
	return SYSTEM_ID


func settings() -> SkillSettings:
	return _settings


# ------------------------------------------------------------ rules

## Adds experience to one skill of a player, up to the cap. Success event:
## {player_id, skill_id, xp, level, level_before}.
func add_xp(player_id: String, skill_id: String, amount: int) -> ActionResult:
	if not _settings.has_skill(skill_id):
		return ActionResult.failure(REASON_UNKNOWN_SKILL)
	if SkillCatalog.is_conditioned(skill_id):
		return ActionResult.failure(REASON_CONDITIONED_SKILL)
	if amount <= 0:
		return ActionResult.failure(REASON_BAD_AMOUNT)
	if not PlayerState.is_valid_player_id(player_id):
		return ActionResult.failure(REASON_INVALID_PLAYER)
	return _change(player_id, skill_id, amount)


## Raises (delta > 0) or lowers (delta < 0) fitness or strength, within
## 0..max_xp. Same success event as add_xp.
func change_condition(player_id: String, skill_id: String, delta: int) -> ActionResult:
	if not _settings.has_skill(skill_id):
		return ActionResult.failure(REASON_UNKNOWN_SKILL)
	if not SkillCatalog.is_conditioned(skill_id):
		return ActionResult.failure(REASON_NOT_CONDITIONED)
	if delta == 0:
		return ActionResult.failure(REASON_BAD_AMOUNT)
	if not PlayerState.is_valid_player_id(player_id):
		return ActionResult.failure(REASON_INVALID_PLAYER)
	return _change(player_id, skill_id, delta)


## Brings a skill of a NEW character up to `level` (never down): what a
## trait gives at creation (TraitService, through
## ServerSystem.on_character_created). Works for trained and conditioned
## skills alike. Same success event as add_xp. Failure reasons:
## unknown_skill, bad_amount (a level outside 1..max_level), invalid_player.
func set_start_level(player_id: String, skill_id: String, level: int) -> ActionResult:
	if not _settings.has_skill(skill_id):
		return ActionResult.failure(REASON_UNKNOWN_SKILL)
	if level < SkillSettings.MIN_LEVEL or level > _settings.max_level:
		return ActionResult.failure(REASON_BAD_AMOUNT)
	if not PlayerState.is_valid_player_id(player_id):
		return ActionResult.failure(REASON_INVALID_PLAYER)
	return _change(player_id, skill_id, maxi(SkillRules.xp_to_reach(level, _settings) - xp_of(player_id, skill_id), 0))


## Construction experience for one structure whose work this player
## finished, and the strength the work gave.
func record_structure_built(player_id: String) -> ActionResult:
	_condition(player_id, SkillCatalog.STRENGTH, _settings.strength_xp_per_structure)
	var amount: int = _modified_xp(player_id, SKILL_CONSTRUCTION, _settings.building_xp_per_structure)
	if amount <= 0:
		return ActionResult.success()
	return add_xp(player_id, SKILL_CONSTRUCTION, amount)


## One melee swing of this player: strength for the effort, melee
## experience when it hit something.
func record_melee_swing(player_id: String, hit: bool) -> void:
	_condition(player_id, SkillCatalog.STRENGTH, _settings.strength_xp_per_swing)
	if hit:
		_train(player_id, SkillCatalog.MELEE, _settings.melee_xp_per_hit)


## One treatment by this player that worked (bleeding stopped, infection
## cured), on itself or on somebody else.
func record_treatment(player_id: String) -> void:
	_train(player_id, SkillCatalog.MEDICAL, _settings.medical_xp_per_treatment)


## Something this player made (F-8): `amount` experience of the recipe's
## skill, or cooking experience for food grilled at a fire.
func record_crafted(player_id: String, skill_id: String, amount: int) -> void:
	_train(player_id, skill_id, amount)


## `action_sec` of running the server accepted for this player: running
## experience and fitness, one point per configured number of seconds. The
## rest is kept, so the result does not depend on tick size.
func record_sprint(player_id: String, action_sec: float) -> void:
	_train(player_id, SkillCatalog.RUNNING, _whole_points(_running_sec, player_id, action_sec, _settings.sprint_sec_per_running_xp))
	_condition(player_id, SkillCatalog.FITNESS, _whole_points(_fitness_sec, player_id, action_sec, _settings.sprint_sec_per_fitness_xp))


## `action_sec` of moving while lying prone: stealth experience.
func record_crawl(player_id: String, action_sec: float) -> void:
	_train(player_id, SkillCatalog.STEALTH, _whole_points(_crawl_sec, player_id, action_sec, _settings.crawl_sec_per_stealth_xp))


## Repair experience for one finished repair. Hook for F-10 (weapon repair);
## nothing calls it yet.
func record_repair_done(player_id: String) -> ActionResult:
	var amount: int = _modified_xp(player_id, SKILL_REPAIR, _settings.repair_xp_per_repair)
	if amount <= 0:
		return ActionResult.success()
	return add_xp(player_id, SKILL_REPAIR, amount)


func xp_of(player_id: String, skill_id: String) -> int:
	var skills: PlayerSkills = _skills.get(player_id, null)
	return skills.xp_of(skill_id) if skills != null else 0


## Level 1..max_level (1 for an unknown player or skill).
func level_of(player_id: String, skill_id: String) -> int:
	return SkillRules.level_for_xp(xp_of(player_id, skill_id), _settings)


## The material costs `player_id` pays with its level of `skill_id`. An
## unknown skill or player pays the full costs (level 1).
func reduced_costs(player_id: String, skill_id: String, costs: Dictionary[String, int]) -> Dictionary[String, int]:
	return SkillRules.reduced_costs(costs, level_of(player_id, skill_id), _settings)


## One row per skill that has experience, in settings order: {skill_id,
## level, xp, level_start_xp, next_level_xp}. A skill without a row is at
## level 1 with no experience. JSON- and RPC-safe.
func rows_of(player_id: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for skill_id: String in _settings.skill_ids:
		var xp: int = xp_of(player_id, skill_id)
		if xp <= 0:
			continue
		var progress: Dictionary = SkillRules.progress_of(xp, _settings)
		rows.append({
			KEY_SKILL_ID: skill_id,
			KEY_LEVEL: int(progress["level"]),
			KEY_XP: int(progress["xp"]),
			KEY_LEVEL_START_XP: int(progress["level_start_xp"]),
			KEY_NEXT_LEVEL_XP: int(progress["next_level_xp"]),
		})
	return rows


func drain_changed_players() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(_changed.keys())
	_changed.clear()
	return ids


# ------------------------------------------------------------ ServerSystem hooks

func on_registered(world: ServerWorld) -> void:
	_world_ref = weakref(world)


func on_player_online(_world: ServerWorld, player_id: String) -> void:
	_online[player_id] = true


func on_player_offline(_world: ServerWorld, player_id: String) -> void:
	_online.erase(player_id)
	_forget_effort(player_id)


## The starving check of fitness and strength (see the header).
func step(world: ServerWorld, _action_delta: float, world_delta: float) -> void:
	var period: float = _settings.condition_check_period_world_hours * SECONDS_PER_HOUR
	if period <= 0.0 or _settings.condition_loss_xp_per_check <= 0 or world_delta <= 0.0:
		return
	_condition_elapsed_world_sec += world_delta
	if _condition_elapsed_world_sec < period:
		return
	var checks: int = int(floor(_condition_elapsed_world_sec / period))
	_condition_elapsed_world_sec -= float(checks) * period
	var survival: SurvivalService = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	if survival == null:
		return
	var loss: int = -_settings.condition_loss_xp_per_check * checks
	for player_id: String in _online:
		if not survival.is_alive(player_id) or survival.need_category(player_id, NeedKind.Kind.HUNGER) != NeedKind.Category.DANGER:
			continue
		_condition(player_id, SkillCatalog.FITNESS, loss)
		_condition(player_id, SkillCatalog.STRENGTH, loss)


func on_character_started(_world: ServerWorld, player_id: String) -> void:
	_forget_effort(player_id)
	if _skills.has(player_id):
		_skills.erase(player_id)
		_changed[player_id] = true
		GameLogger.info("skills", "skills reset for a new character", {"player_id": player_id})


func to_player_fragment(player_id: String) -> Dictionary:
	var skills: PlayerSkills = _skills.get(player_id, null)
	return {} if skills == null or skills.xp.is_empty() else skills.to_dict()


func restore_player_fragment(player_id: String, fragment: Dictionary) -> PackedStringArray:
	var parsed: Array = PlayerSkills.from_dict(fragment, _settings)
	var errors: PackedStringArray = parsed[1]
	if not errors.is_empty():
		var prefixed: PackedStringArray = []
		for error: String in errors:
			prefixed.append("%s: %s" % [player_id, error])
		return prefixed
	_skills[player_id] = parsed[0]
	return PackedStringArray()


# ------------------------------------------------------------ helpers

## Applies a checked change of one skill, within 0..max_xp.
func _change(player_id: String, skill_id: String, delta: int) -> ActionResult:
	var skills: PlayerSkills = _skills.get(player_id, null)
	if skills == null:
		skills = PlayerSkills.new()
		_skills[player_id] = skills
	var before: int = skills.xp_of(skill_id)
	var level_before: int = SkillRules.level_for_xp(before, _settings)
	var after: int = clampi(before + delta, 0, _settings.max_xp())
	if after > 0:
		skills.xp[skill_id] = after
	else:
		skills.xp.erase(skill_id)
	var level: int = SkillRules.level_for_xp(after, _settings)
	if after != before:
		_changed[player_id] = true
	if level != level_before:
		GameLogger.info("skills", "skill level changed", {"player_id": player_id, "skill_id": skill_id, "level": level, "level_before": level_before, "xp": after})
	return ActionResult.success({"player_id": player_id, "skill_id": skill_id, "xp": after, "level": level, "level_before": level_before})


## Experience from a server rule. An amount of 0 (switched off in the
## settings) or a skill players do not have does nothing; anything else that
## fails is logged.
func _train(player_id: String, skill_id: String, amount: int) -> void:
	if amount <= 0 or not _settings.has_skill(skill_id):
		return
	amount = _modified_xp(player_id, skill_id, amount)
	if amount <= 0:
		return
	var result: ActionResult = add_xp(player_id, skill_id, amount)
	if not result.ok:
		GameLogger.warning("skills", "experience refused", {"player_id": player_id, "skill_id": skill_id, "reason": result.reason, "operation": "train"})


## The same for fitness and strength (the amount may be negative).
func _condition(player_id: String, skill_id: String, delta: int) -> void:
	if delta == 0 or not _settings.has_skill(skill_id):
		return
	var result: ActionResult = change_condition(player_id, skill_id, delta)
	if not result.ok:
		GameLogger.warning("skills", "condition change refused", {"player_id": player_id, "skill_id": skill_id, "reason": result.reason, "operation": "condition"})


## Adds `seconds` to a player's entry of `store` and takes out the whole
## points it now holds (one per `sec_per_point`). 0 when switched off.
func _whole_points(store: Dictionary[String, float], player_id: String, seconds: float, sec_per_point: float) -> int:
	if sec_per_point <= 0.0 or not is_finite(seconds) or seconds <= 0.0:
		return 0
	var total: float = store.get(player_id, 0.0) + seconds
	var points: int = int(floor(total / sec_per_point))
	store[player_id] = total - float(points) * sec_per_point
	return points


## The experience a server rule's `amount` is worth for this player: times
## the world's modifier of the skill (PlayerModifier.skill_xp: traits). A
## fraction of a point is kept for the next time, so a factor of 1.25 on
## amounts of 1 is not lost. Without a world or a modifier: `amount`.
func _modified_xp(player_id: String, skill_id: String, amount: int) -> int:
	var world: ServerWorld = (_world_ref.get_ref() as ServerWorld) if _world_ref != null else null
	if amount <= 0 or world == null:
		return amount
	var factor: float = world.player_modifier(player_id, PlayerModifier.skill_xp(skill_id))
	if factor == NO_MODIFIER:
		return amount
	if not _xp_carry.has(player_id):
		_xp_carry[player_id] = {}
	var total: float = float(amount) * factor + float(_xp_carry[player_id].get(skill_id, 0.0))
	var whole: int = int(floor(total + XP_CARRY_EPSILON))
	_xp_carry[player_id][skill_id] = maxf(total - float(whole), 0.0)
	return whole


func _forget_effort(player_id: String) -> void:
	_xp_carry.erase(player_id)
	_running_sec.erase(player_id)
	_fitness_sec.erase(player_id)
	_crawl_sec.erase(player_id)
