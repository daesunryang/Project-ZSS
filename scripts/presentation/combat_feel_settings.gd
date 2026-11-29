class_name CombatFeelSettings
extends Resource
## Client-only tuning for confirmed combat impacts.

const DEFAULT_PATH: String = "res://data/tuning/combat_feel_settings.tres"

@export_group("Hit reaction")
@export_range(0.01, 1.0) var flash_sec: float = 0.12
@export var flash_color: Color = Color(1.0, 0.74, 0.67, 0.85)
@export_range(0.01, 1.0) var recoil_sec: float = 0.10
@export_range(0.0, 1.0) var recoil_m: float = 0.20
@export_range(0.01, 0.5) var hitstop_sec: float = 0.06
@export_range(0.0, 0.58) var swing_contact_sec: float = 0.33333333
@export_range(0.01, 1.0) var fall_sec: float = 0.26

@export_group("Camera shake")
@export var shake_enabled: bool = true
@export_range(0.01, 1.0) var shake_sec: float = 0.20
@export_range(0.0, 0.5) var shake_hit_m: float = 0.035
@export_range(0.0, 0.5) var shake_hurt_m: float = 0.075
@export_range(0.0, 0.5) var shake_kill_m: float = 0.10
@export_range(0.1, 30.0) var shake_hz: float = 12.0
@export_range(0.0, 1.0) var shake_vertical_ratio: float = 0.65

@export_group("Impact shards")
@export_range(0, 32) var burst_pool_size: int = 8
@export_range(1, 32) var shard_count: int = 7
@export_range(1, 32) var lethal_shard_count: int = 12
@export_range(0.01, 1.0) var shard_lifetime_sec: float = 0.32
@export var shard_color: Color = Color(0.32, 0.09, 0.065, 1.0)
@export var shard_size_m: Vector3 = Vector3(0.055, 0.033, 0.043)
@export_range(1.0, 3.0) var lethal_shard_scale: float = 1.35
@export_range(0.0, 3.0) var impact_height_m: float = 1.12
@export_range(0.0, 1.0) var impact_surface_offset_m: float = 0.32
@export_range(0.0, 2.0) var shard_lift: float = 0.65
@export_range(0.0, 180.0) var shard_spread_deg: float = 55.0
@export_range(0.0, 10.0) var shard_speed_min_mps: float = 1.0
@export_range(0.0, 10.0) var shard_speed_max_mps: float = 2.7
@export_range(0.0, 20.0) var shard_gravity_mps2: float = 7.0

@export_group("Damage numbers")
@export var damage_numbers_enabled: bool = false
@export_range(0, 32) var damage_number_pool_size: int = 8
@export_range(0.01, 2.0) var damage_number_sec: float = 0.65
@export_range(0.0, 3.0) var damage_number_height_m: float = 1.92
@export_range(0.0, 2.0) var damage_number_rise_m: float = 0.32
@export var damage_number_color: Color = Color(1.0, 0.84, 0.62, 1.0)
@export var damage_number_outline_color: Color = Color(0.17, 0.07, 0.05, 1.0)
@export_range(1, 128) var damage_number_font_size: int = 44
@export_range(0, 20) var damage_number_outline_size: int = 7
@export_range(0.0001, 0.03) var damage_number_pixel_size: float = 0.005


## Keep defaults available if the tuning resource is missing.
static func load_or_default() -> CombatFeelSettings:
	var settings: CombatFeelSettings = load(DEFAULT_PATH) as CombatFeelSettings if ResourceLoader.exists(DEFAULT_PATH) else null
	return settings if settings != null else CombatFeelSettings.new()
