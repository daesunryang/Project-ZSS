class_name FirearmSettings
extends Resource
## Firearm tuning that is not part of one model (F-17, docs/09 §14.31).
## Defaults in `res://data/tuning/firearm_settings.tres`. Every value is
## PROVISIONAL (docs/15 §39). Model numbers live in FirearmDefinition.

const DEFAULT_PATH: String = "res://data/tuning/firearm_settings.tres"

## Radius of the circle a zombie or an NPC is for a pellet, metres (XZ).
@export_range(0.01, 10.0) var target_radius_m: float = 0.35
## Each pellet that hits multiplies its damage by a factor drawn uniformly
## from [damage_roll_min, damage_roll_max] with the saved firearm RNG.
@export_range(0.001, 100.0) var damage_roll_min: float = 0.9
@export_range(0.001, 100.0) var damage_roll_max: float = 1.1
## What a body leaves of the force of a pellet that goes on through it.
@export_range(0.001, 1.0) var pierced_damage_share: float = 0.7
## Requests of a held trigger come up to this much early or late (messages and
## ticks): the rate stays that of the gun, no shot is lost.
@export_range(0.0, 1.0) var fire_jitter_sec: float = 0.034
## Bloom (recoil) taken off per real second, and its upper bound.
@export_range(0.0, 1000.0) var bloom_recovery_per_sec: float = 1.5
@export_range(0.0, 100.0) var max_bloom: float = 2.0
## A magazine changed while a round is in the chamber: this much of reload_sec,
## nobody works the bolt.
@export_range(0.001, 1.0) var kept_round_reload_share: float = 0.8
## Pulling the trigger ends a reload round by round; closing the gun takes this.
@export_range(0.0, 100.0) var reload_stop_sec: float = 0.4
## Halvings of the pellet path when a miss is stopped by a wall: the end
## point drawn is within range / 2^steps of the wall.
@export_range(1, 32) var wall_search_steps: int = 8
## NoiseSettings.frequency_profiles entry of a shot.
@export var noise_frequency_profile: String = "broadband"
## Largest |aim_yaw| accepted from a request, radians (one full turn).
@export_range(0.001, 1000.0) var max_abs_aim_yaw: float = TAU
## Seed of the firearm RNG (spread and damage). Its state is saved.
@export var rng_seed: int = 0
## Undrained events kept for the network layer; the oldest are dropped.
@export_range(1, 1000000) var max_pending_events: int = 256


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not is_finite(target_radius_m) or target_radius_m <= 0.0:
		errors.append("firearm target_radius_m must be > 0")
	if not is_finite(damage_roll_min) or not is_finite(damage_roll_max) or damage_roll_min <= 0.0 or damage_roll_max < damage_roll_min:
		errors.append("firearm damage rolls must satisfy 0 < damage_roll_min <= damage_roll_max")
	if not is_finite(pierced_damage_share) or pierced_damage_share <= 0.0 or pierced_damage_share > 1.0:
		errors.append("firearm pierced_damage_share must be within ]0, 1]")
	if not is_finite(fire_jitter_sec) or fire_jitter_sec < 0.0:
		errors.append("firearm fire_jitter_sec must be >= 0")
	if not is_finite(bloom_recovery_per_sec) or bloom_recovery_per_sec < 0.0 or not is_finite(max_bloom) or max_bloom < 0.0:
		errors.append("firearm bloom_recovery_per_sec and max_bloom must be >= 0")
	if not is_finite(kept_round_reload_share) or kept_round_reload_share <= 0.0 or kept_round_reload_share > 1.0:
		errors.append("firearm kept_round_reload_share must be within ]0, 1]")
	if not is_finite(reload_stop_sec) or reload_stop_sec < 0.0:
		errors.append("firearm reload_stop_sec must be >= 0")
	if wall_search_steps < 1:
		errors.append("firearm wall_search_steps must be >= 1")
	if not is_finite(max_abs_aim_yaw) or max_abs_aim_yaw <= 0.0:
		errors.append("firearm max_abs_aim_yaw must be > 0")
	if max_pending_events < 1:
		errors.append("firearm max_pending_events must be >= 1")
	return errors


static func load_or_default(path: String = DEFAULT_PATH) -> FirearmSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is FirearmSettings:
		return loaded as FirearmSettings
	GameLogger.warning("config", "firearm settings missing, using defaults", {"path": path, "operation": "load_settings"})
	return FirearmSettings.new()
