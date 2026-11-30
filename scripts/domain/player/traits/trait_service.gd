class_name TraitService
extends ServerSystem
## The effects of player character traits (notes/skills-traits.md §6,
## docs/02 "특성 효과", docs/14 "TraitService"). System id "traits". No
## networking, no nodes, no saved state: a character's traits live in
## PlayerState.character.traits and this system only answers what they do.
##
## How the effects reach the rules: the systems that own a rule (survival,
## skills, status, zombies, containers, building) ask the WORLD for a
## per-player value (ServerWorld.player_modifier / player_bonus, or the
## older dedicated hooks) and do not know that traits exist. This system
## answers those questions from the trait definitions (TraitCatalog).
##
## Public API:
##   effect(player_id, key) -> float   the combined value of one TraitEffect
##       key over the traits of the player's current character (the key's
##       neutral value for a player without a character or traits)
##   traits_of(player_id) -> PackedStringArray
##
## What it answers:
##   player_modifier   hunger_rate, fatigue_rate, fatigue_recovery,
##                     food_sickness_chance, wound_severity, wound_healing,
##                     infection_chance, sprint_stamina_cost, search_speed,
##                     work_speed, fear_gain (the status gain of fear),
##                     zombie_sight_reach (zombie_visibility above 1),
##                     skill_xp:<skill> = xp_gain x combat_xp_gain (melee,
##                     shooting) x the traits' multiplier of that skill
##   player_bonus      attack_stress, blood_fear, blood_nausea
##   player_visibility_multiplier          zombie_visibility below 1
##   player_footstep_loudness_multiplier   footstep_loudness
## When a character is created (on_character_created) it applies what a
## trait gives once: the start levels of skills (SkillService.
## set_start_level) and the extra inventory slots (inventory_capacity).
## A character that starts by itself (no creation request) has no traits:
## its inventory goes back to the configured capacity.
##
## Not answered by anything yet (data only, docs/15 §34.3): trip_chance,
## panic_speed, enclosed_fear, night_vision, view_angle, far_vision,
## hearing_range.
##
## Values are cached per player and forgotten whenever the character can
## have changed (online, offline, a new character).

const SYSTEM_ID: String = "traits"
## The skills combat_xp_gain applies to.
const COMBAT_SKILLS: PackedStringArray = [SkillCatalog.MELEE, SkillCatalog.SHOOTING]
## Modifier keys answered with the trait effect of the same name.
const DIRECT_MODIFIERS: PackedStringArray = [
	PlayerModifier.HUNGER_RATE, PlayerModifier.FATIGUE_RATE, PlayerModifier.FATIGUE_RECOVERY,
	PlayerModifier.FOOD_SICKNESS_CHANCE, PlayerModifier.WOUND_SEVERITY, PlayerModifier.WOUND_HEALING,
	PlayerModifier.INFECTION_CHANCE, PlayerModifier.SPRINT_STAMINA_COST, PlayerModifier.SEARCH_SPEED,
	PlayerModifier.WORK_SPEED, TraitEffect.FEAR_GAIN,
]
## Bonus keys answered with the trait effect of the same name.
const DIRECT_BONUSES: PackedStringArray = [PlayerModifier.ATTACK_STRESS, PlayerModifier.BLOOD_FEAR, PlayerModifier.BLOOD_NAUSEA]

var _catalog: TraitCatalog
## Inventory slots of a character without traits (GameplaySettings).
var _base_inventory_capacity: int
## The world this system is registered in. Weak: the world owns its systems.
var _world_ref: WeakRef = null
## player id -> {key: value} already worked out (session state).
var _cache: Dictionary[String, Dictionary] = {}


func _init(catalog: TraitCatalog, base_inventory_capacity: int) -> void:
	_catalog = catalog if catalog != null else TraitCatalog.new()
	_base_inventory_capacity = base_inventory_capacity


func get_system_id() -> String:
	return SYSTEM_ID


# ------------------------------------------------------------ public API

## The traits of the player's current character (empty without one).
func traits_of(player_id: String) -> PackedStringArray:
	var world: ServerWorld = _world()
	var state: PlayerState = world.get_player(player_id) if world != null else null
	if state == null or not state.has_character():
		return PackedStringArray()
	return state.character.traits


## Combined value of one TraitEffect key for this player.
func effect(player_id: String, key: String) -> float:
	var values: Dictionary = _cache.get(player_id, {})
	if values.has(key):
		return float(values[key])
	var value: float = _catalog.combined_effect(traits_of(player_id), key)
	_remember(player_id, key, value)
	return value


# ------------------------------------------------------------ ServerSystem hooks

func on_registered(world: ServerWorld) -> void:
	_world_ref = weakref(world)


func provides_player_modifiers() -> bool:
	return true


func player_modifier(player_id: String, key: String) -> float:
	if DIRECT_MODIFIERS.has(key):
		return effect(player_id, key)
	if key == PlayerModifier.ZOMBIE_SIGHT_REACH:
		return maxf(effect(player_id, TraitEffect.ZOMBIE_VISIBILITY), TraitEffect.NO_MULTIPLIER)
	if key.begins_with(PlayerModifier.SKILL_XP_PREFIX):
		return _skill_xp_factor(player_id, key)
	return TraitEffect.NO_MULTIPLIER


func player_bonus(player_id: String, key: String) -> float:
	return effect(player_id, key) if DIRECT_BONUSES.has(key) else TraitEffect.NO_AMOUNT


## A trait can only hide here (the world clamps to 1): the part of
## zombie_visibility above 1 is answered as zombie_sight_reach.
func player_visibility_multiplier(player_id: String) -> float:
	return minf(effect(player_id, TraitEffect.ZOMBIE_VISIBILITY), TraitEffect.NO_MULTIPLIER)


func player_footstep_loudness_multiplier(player_id: String) -> float:
	return effect(player_id, TraitEffect.FOOTSTEP_LOUDNESS)


func on_player_online(_world: ServerWorld, player_id: String) -> void:
	_cache.erase(player_id)


func on_player_offline(_world: ServerWorld, player_id: String) -> void:
	_cache.erase(player_id)


## A character that follows another: the old one's traits are gone. The
## inventory is empty now (everything was put down), so it can take the
## capacity of the new character.
func on_character_started(world: ServerWorld, player_id: String) -> void:
	_cache.erase(player_id)
	_apply_inventory_capacity(world, player_id)


## A character was created with a request: what its traits give once.
func on_character_created(world: ServerWorld, player_id: String) -> void:
	_cache.erase(player_id)
	_apply_inventory_capacity(world, player_id)
	var skills: SkillService = world.get_system(SkillService.SYSTEM_ID) as SkillService
	if skills == null:
		return
	var levels: Dictionary[String, int] = _catalog.skill_start_levels(traits_of(player_id))
	for skill_id: String in levels:
		var started: ActionResult = skills.set_start_level(player_id, skill_id, levels[skill_id])
		if not started.ok:
			GameLogger.warning("traits", "start level refused", {"player_id": player_id, "skill_id": skill_id, "reason": started.reason, "operation": "on_character_created"})


# ------------------------------------------------------------ helpers

func _world() -> ServerWorld:
	return (_world_ref.get_ref() as ServerWorld) if _world_ref != null else null


func _remember(player_id: String, key: String, value: float) -> void:
	if not _cache.has(player_id):
		_cache[player_id] = {}
	_cache[player_id][key] = value


## xp_gain x combat_xp_gain (fighting skills) x the traits' own multiplier
## of the skill named by `key` (PlayerModifier.SKILL_XP_PREFIX + skill id).
func _skill_xp_factor(player_id: String, key: String) -> float:
	var values: Dictionary = _cache.get(player_id, {})
	if values.has(key):
		return float(values[key])
	var skill_id: String = key.trim_prefix(PlayerModifier.SKILL_XP_PREFIX)
	var factor: float = effect(player_id, TraitEffect.XP_GAIN)
	if COMBAT_SKILLS.has(skill_id):
		factor *= effect(player_id, TraitEffect.COMBAT_XP_GAIN)
	factor *= _catalog.skill_xp_multiplier(traits_of(player_id), skill_id)
	_remember(player_id, key, factor)
	return factor


## The player's inventory gets the configured capacity plus the slots its
## traits add. An inventory that still holds something in a slot the new
## capacity would not have keeps its capacity (logged).
func _apply_inventory_capacity(world: ServerWorld, player_id: String) -> void:
	var state: PlayerState = world.get_player(player_id)
	if state == null or world.inventory == null:
		return
	var capacity: int = maxi(_base_inventory_capacity + int(round(effect(player_id, TraitEffect.INVENTORY_CAPACITY))), 1)
	if world.inventory.capacity_of(state.inventory_id) == capacity:
		return
	var changed: ActionResult = world.inventory.set_capacity(state.inventory_id, capacity)
	if not changed.ok:
		GameLogger.warning("traits", "inventory capacity not changed", {"player_id": player_id, "entity_id": state.inventory_id, "capacity": capacity, "reason": changed.reason, "operation": "apply_inventory_capacity"})
