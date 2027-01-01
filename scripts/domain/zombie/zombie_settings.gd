class_name ZombieSettings
extends Resource
## Common infected ("zombie") tuning (docs/02 §6). Defaults in
## `res://data/tuning/zombie_settings.tres`. Every value is PROVISIONAL
## (docs/15 §6.1 P2-24..P2-32) and must be balanced by play-testing.
## All times are real seconds and speeds are metres per real second (action
## time, docs/09 §14.16): the calendar time scale does not change them.

const DEFAULT_PATH: String = "res://data/tuning/zombie_settings.tres"

## Which player deaths leave a zombie where the player died (docs/00
## ADR-008, docs/15 P2-132).
##   NEVER              no player death leaves a zombie.
##   INFECTION_DEATH    the death was caused by the infection: the player
##                      turned at the end of the terminal stage, or the
##                      health loss of the infection killed (alone or
##                      together with bleeding / starvation / dehydration).
##   INFECTED_AT_DEATH  any death of a player who was infected at that
##                      moment, whatever killed it (also a hit).
enum PlayerDeathZombieRule { NEVER = 0, INFECTION_DEATH = 1, INFECTED_AT_DEATH = 2 }

@export_group("Population")
## Zombies (alive or corpses) that may be in memory at once in ONE area;
## spawns beyond fail. An area is the surroundings of the online players
## who are near each other (F-38, docs/09 §15.3.4, see
## area_link_distance_m). With one player, or with all players together,
## there is one area and this is the limit of the whole server, as it was
## before F-38.
@export_range(1, 100000) var max_active_zombies: int = 64
## F-38: how many separate areas get the full max_active_zombies. The
## ceiling of the whole server is max_active_zombies x this (zombie_ceiling):
## 64 x 4 = 256. With more separate areas than this each area gets an equal
## share of the ceiling (area_budget). PROVISIONAL (docs/15 F38-002).
@export_range(1, 1000) var full_budget_area_count: int = 4
## F-38: online players whose cells are at most this far apart (the larger
## of the x and z distance, rounded up to whole cells) share one area, and
## so does everybody linked through them. 400 m: the cells in memory around
## a player reach 175 m, so two areas never share a cell that is in memory.
## PROVISIONAL (docs/15 F38-003).
@export_range(0.0, 100000.0) var area_link_distance_m: float = 400.0
## F-38: how often (action time) the generated map looks whether the zombies
## it could not place for the limit have room now. PROVISIONAL (docs/15
## F38-005).
@export_range(0.01, 1000000.0) var deferred_spawn_retry_sec: float = 1.0
## Development zombies placed in a brand-new world (docs/13: 10~20).
@export_range(0, 100000) var dev_spawn_count: int = 12
## Dev zombies are placed on a ring around this point.
@export var dev_spawn_center: Vector3 = Vector3.ZERO
@export_range(0.0, 100000.0) var dev_spawn_min_radius_m: float = 40.0
@export_range(0.0, 100000.0) var dev_spawn_max_radius_m: float = 90.0
## Base seed: placement RNG and per-zombie RNG (hash("<seed>:<zombie_id>")).
@export var rng_seed: int = 0
## PlayerDeathZombieRule: which player deaths leave a zombie (P2-T5). The
## zombie counts against max_active_zombies; at the limit it is skipped.
@export_enum("Never:0", "Death by infection:1", "Any death while infected:2") var player_death_zombie_rule: int = PlayerDeathZombieRule.INFECTED_AT_DEATH

@export_group("Rising")
## Time from the death of a player to its zombie (0 = at once): it falls for
## 1.8 s (the die clip) and lies for 3 s. An NPC has its own delay
## (NpcHealthSettings.rise_delay_world_sec). PROVISIONAL (docs/15 ZR-01).
@export_range(0.0, 1000000.0) var player_rise_delay_sec: float = 4.8
## How long the zombie of a person gets up and does nothing else (0 = not
## at all). The length of the clip zombie_rise. PROVISIONAL (docs/15 ZR-02).
@export_range(0.0, 1000000.0) var rise_duration_sec: float = 3.1

@export_group("Kinds")
## F-2: kinds of zombie and their spawn weights (docs/02 §6.5). Empty = every
## zombie is a plain ZombieTypeDefinition.NORMAL_ID with multipliers 1.
@export var types: Array[ZombieTypeDefinition] = []

@export_group("Health")
## Health of a normal zombie; a kind multiplies it (max_health_of).
@export_range(1.0, 100000.0) var max_health: float = 100.0
## A dead zombie stays as a corpse this long (its body container with it),
## then is removed. 600 = PROVISIONAL (corpse-loot, docs/15 §48 CL-02,
## user: "더 오래 남김"; was 30).
@export_range(0.0, 1000000.0) var corpse_remove_delay_sec: float = 600.0

@export_group("Senses")
@export_range(0.0, 10000.0) var sight_range_m: float = 25.0
## Half of the field of view, degrees (60 = 120 degree cone).
@export_range(0.0, 180.0) var sight_half_angle_deg: float = 60.0
## Lighting factor applied to sight range (1 = daylight). Constant until a
## day/night and light model exists.
@export_range(0.0, 10.0) var light_sight_multiplier: float = 1.0
## Sight and the target's visibility (P2-T11, docs/09 §14.26): the sight
## range is multiplied by ServerWorld.player_visibility_multiplier of each
## player (posture, movement). For the target a zombie is chasing or
## attacking and saw at its last decision, the factor is never below this
## value: 1.0 = lying down in front of a zombie that already sees you does
## not make you unseen; 0.0 = a tracked target can become unseen like
## anybody else. Losing sight no longer ends pursuit; the separate pursuit
## distance below does (docs/00 ADR-028, docs/15 P2-192).
@export_range(0.0, 1.0) var tracked_target_min_visibility: float = 1.0
## An already engaged target is pursued through lost sight until its current
## server position is farther than this distance. This does not change first
## detection by sight, posture visibility or sound.
@export_range(0.0, 10000.0) var pursuit_break_distance_m: float = 30.0
## Passed to NoiseService.query_audible().
@export_range(0.0, 100.0) var hearing_multiplier: float = 1.0

@export_group("Movement")
@export_range(0.0, 100.0) var wander_speed_mps: float = 0.8
@export_range(0.0, 100.0) var investigate_speed_mps: float = 1.5
@export_range(0.0, 100.0) var chase_speed_mps: float = 3.2
@export_range(0.0, 100.0) var search_speed_mps: float = 1.2
## Distance at which a movement goal counts as reached.
@export_range(0.01, 100.0) var arrive_radius_m: float = 0.5
## Chasing zombies stop this close to the target (must be <= attack range).
@export_range(0.0, 100.0) var chase_stop_distance_m: float = 1.0
## Idle wandering stays within this radius of the zombie's home point.
@export_range(0.0, 10000.0) var wander_radius_m: float = 8.0
@export_range(0.0, 1000000.0) var wander_pause_min_sec: float = 3.0
@export_range(0.0, 1000000.0) var wander_pause_max_sec: float = 10.0
## Give up walking to a noise after this long.
@export_range(0.0, 1000000.0) var investigate_timeout_sec: float = 20.0
## How long a zombie searches around the last known position.
@export_range(0.0, 1000000.0) var search_duration_sec: float = 12.0
@export_range(0.0, 10000.0) var search_radius_m: float = 6.0

@export_group("Attack")
@export_range(0.0, 100.0) var attack_range_m: float = 1.5
## Delay between getting in range and the first hit.
@export_range(0.0, 1000.0) var attack_windup_sec: float = 0.5
@export_range(0.0, 1000.0) var attack_cooldown_sec: float = 1.5
## Chance that a hit is a bite; otherwise it is a scratch (docs/02 §7.1).
@export_range(0.0, 1.0) var bite_chance: float = 0.3
@export_range(0.001, 100000.0) var bite_damage: float = 15.0
@export_range(0.001, 100000.0) var scratch_damage: float = 8.0
## Body parts a hit can land on (BodyPart.NAMES), chosen uniformly.
@export var attack_body_parts: PackedStringArray = ["torso", "left_arm", "right_arm", "left_hand", "right_hand"]

## What one blow takes from the wall or door in the way of a zombie that has no
## other way to its prey (docs/09 §15.4.2); a blow comes every
## attack_cooldown_sec. 0 = zombies break nothing. PROVISIONAL (docs/15 §61).
@export_range(0.0, 100000.0) var structure_damage: float = 5.0
## NoiseService loudness of such a blow: about how many metres away other
## zombies hear it. PROVISIONAL (docs/15 §61).
@export_range(0.0, 100.0) var structure_hit_loudness: float = 15.0
@export var structure_hit_frequency_profile: String = "low"

@export_group("Scheduling")
## Every living zombie makes one AI decision per period (BucketScheduler).
@export_range(0.01, 1000.0) var ai_period_sec: float = 0.5
@export_range(1, 1000) var ai_bucket_count: int = 10
## AI decisions processed per server tick; the rest wait for the next tick.
@export_range(1, 100000) var max_ai_updates_per_tick: int = 8
## Undrained events kept for the network layer; the oldest are dropped.
@export_range(1, 1000000) var max_pending_events: int = 256


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if max_active_zombies < 1:
		errors.append("zombie max_active_zombies must be >= 1")
	if full_budget_area_count < 1:
		errors.append("zombie full_budget_area_count must be >= 1")
	if not is_finite(area_link_distance_m) or area_link_distance_m < 0.0:
		errors.append("zombie area_link_distance_m must be finite and >= 0")
	if not is_finite(deferred_spawn_retry_sec) or deferred_spawn_retry_sec <= 0.0:
		errors.append("zombie deferred_spawn_retry_sec must be finite and > 0")
	if dev_spawn_count < 0 or dev_spawn_count > max_active_zombies:
		errors.append("zombie dev_spawn_count must be within [0, max_active_zombies]")
	if not dev_spawn_center.is_finite():
		errors.append("zombie dev_spawn_center must be finite")
	if player_death_zombie_rule < PlayerDeathZombieRule.NEVER or player_death_zombie_rule > PlayerDeathZombieRule.INFECTED_AT_DEATH:
		errors.append("zombie player_death_zombie_rule must be a PlayerDeathZombieRule value")
	if dev_spawn_min_radius_m < 0.0 or dev_spawn_max_radius_m < dev_spawn_min_radius_m:
		errors.append("zombie dev spawn radii must satisfy 0 <= min <= max")
	if max_health <= 0.0:
		errors.append("zombie max_health must be > 0")
	for value: float in [player_rise_delay_sec, rise_duration_sec, corpse_remove_delay_sec, sight_range_m, light_sight_multiplier, pursuit_break_distance_m, hearing_multiplier, wander_speed_mps, investigate_speed_mps, chase_speed_mps, search_speed_mps, chase_stop_distance_m, wander_radius_m, wander_pause_min_sec, investigate_timeout_sec, search_duration_sec, search_radius_m, attack_range_m, attack_windup_sec, attack_cooldown_sec, structure_damage, structure_hit_loudness]:
		if not is_finite(value) or value < 0.0:
			errors.append("zombie distances, speeds and durations must be finite and >= 0")
			break
	if sight_half_angle_deg < 0.0 or sight_half_angle_deg > 180.0:
		errors.append("zombie sight_half_angle_deg must be within [0, 180]")
	if not is_finite(tracked_target_min_visibility) or tracked_target_min_visibility < 0.0 or tracked_target_min_visibility > 1.0:
		errors.append("zombie tracked_target_min_visibility must be within [0, 1]")
	if arrive_radius_m <= 0.0:
		errors.append("zombie arrive_radius_m must be > 0")
	if chase_stop_distance_m > attack_range_m:
		errors.append("zombie chase_stop_distance_m must be <= attack_range_m")
	if wander_pause_max_sec < wander_pause_min_sec:
		errors.append("zombie wander_pause_max_sec must be >= wander_pause_min_sec")
	if bite_chance < 0.0 or bite_chance > 1.0:
		errors.append("zombie bite_chance must be within [0, 1]")
	if bite_damage <= 0.0 or scratch_damage <= 0.0:
		errors.append("zombie bite_damage and scratch_damage must be > 0")
	if attack_body_parts.is_empty():
		errors.append("zombie attack_body_parts must not be empty")
	for part_name: String in attack_body_parts:
		if BodyPart.from_name(part_name) < 0:
			errors.append("zombie attack_body_parts has unknown body part " + part_name)
	if ai_period_sec <= 0.0 or ai_bucket_count < 1 or max_ai_updates_per_tick < 1:
		errors.append("zombie ai_period_sec, ai_bucket_count and max_ai_updates_per_tick must be > 0")
	if max_pending_events < 1:
		errors.append("zombie max_pending_events must be >= 1")
	var type_ids: Dictionary[String, bool] = {}
	var total_weight: float = 0.0
	for definition: ZombieTypeDefinition in types:
		if definition == null:
			errors.append("zombie types must not contain null")
			continue
		errors.append_array(definition.validate())
		if type_ids.has(definition.type_id):
			errors.append("zombie types has duplicate type_id " + definition.type_id)
		type_ids[definition.type_id] = true
		total_weight += maxf(definition.spawn_weight, 0.0)
	if not types.is_empty() and total_weight <= 0.0:
		errors.append("zombie types need a spawn_weight above 0")
	return errors


## F-2: the kind named `type_id`, or the first kind (a plain normal kind when
## there are none) for an unknown id.
func type_of(type_id: String) -> ZombieTypeDefinition:
	for definition: ZombieTypeDefinition in types:
		if definition != null and definition.type_id == type_id:
			return definition
	if not types.is_empty() and types[0] != null:
		return types[0]
	return _plain_type()


func has_type(type_id: String) -> bool:
	if types.is_empty():
		return type_id == ZombieTypeDefinition.NORMAL_ID
	for definition: ZombieTypeDefinition in types:
		if definition != null and definition.type_id == type_id:
			return true
	return false


## F-2: kind for a uniform `roll` in [0, 1), by spawn_weight.
func pick_type(roll: float) -> String:
	var total: float = 0.0
	for definition: ZombieTypeDefinition in types:
		total += maxf(definition.spawn_weight, 0.0) if definition != null else 0.0
	if total <= 0.0:
		return type_of("").type_id
	var left: float = clampf(roll, 0.0, 1.0) * total
	for definition: ZombieTypeDefinition in types:
		if definition == null or definition.spawn_weight <= 0.0:
			continue
		left -= definition.spawn_weight
		if left < 0.0:
			return definition.type_id
	return type_of("").type_id


func max_health_of(type_id: String) -> float:
	return max_health * type_of(type_id).health_multiplier


func speed_multiplier_of(type_id: String) -> float:
	return type_of(type_id).speed_multiplier


## Largest max_health_of over all kinds (bound for saved health).
func highest_max_health() -> float:
	var highest: float = max_health * _plain_type().health_multiplier if types.is_empty() else 0.0
	for definition: ZombieTypeDefinition in types:
		if definition != null:
			highest = maxf(highest, max_health * definition.health_multiplier)
	return highest


static var _plain: ZombieTypeDefinition = null


static func _plain_type() -> ZombieTypeDefinition:
	if _plain == null:
		_plain = ZombieTypeDefinition.new()
	return _plain


## F-38: the most zombies spawns may bring into memory on the whole server.
func zombie_ceiling() -> int:
	return max_active_zombies * full_budget_area_count


## F-38: the most zombies one area may hold while there are `area_count`
## separate areas: max_active_zombies, or an equal share of the ceiling when
## there are more areas than full_budget_area_count (never less than 1).
func area_budget(area_count: int) -> int:
	if area_count <= full_budget_area_count:
		return max_active_zombies
	@warning_ignore("integer_division")
	return maxi(zombie_ceiling() / area_count, 1)


## Sight range after the lighting factor.
func effective_sight_range_m() -> float:
	return sight_range_m * light_sight_multiplier


static func load_or_default(path: String = DEFAULT_PATH) -> ZombieSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is ZombieSettings:
		return loaded as ZombieSettings
	GameLogger.warning("config", "zombie settings missing, using defaults", {"path": path, "operation": "load_settings"})
	return ZombieSettings.new()
