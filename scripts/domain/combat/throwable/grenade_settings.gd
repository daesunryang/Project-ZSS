class_name GrenadeSettings
extends Resource
## The hand grenade (docs/09 §14.32): the throw, the blast and how often a
## client may ask. Defaults in `res://data/tuning/grenade_settings.tres`.
## Every number is PROVISIONAL (docs/15 §55).

const DEFAULT_PATH: String = "res://data/tuning/grenade_settings.tres"

## The item one throw uses up.
@export var item_id: String = "grenade"
## The distance a client asks for is kept between these, metres.
@export_range(0.1, 100.0) var min_range_m: float = 3.0
@export_range(0.1, 100.0) var max_range_m: float = 20.0
## Real seconds between two throws of one player.
@export_range(0.0, 60.0) var throw_interval_sec: float = 1.0
## Real seconds from the throw to the blast.
@export_range(0.1, 60.0) var fuse_sec: float = 3.0
## Whoever is within `blast_radius_m` of the blast (XZ, nothing in between)
## loses `centre_damage` in its middle, evenly less down to `edge_damage`.
@export_range(0.1, 100.0) var blast_radius_m: float = 6.0
@export_range(0.1, 100000.0) var centre_damage: float = 180.0
@export_range(0.1, 100000.0) var edge_damage: float = 20.0
## Louder than every gun (user: "총보다 소리가 크고"; the loudest has 80).
@export_range(0.0, 1000.0) var noise_loudness: float = 100.0
## NoiseSettings.frequency_profiles entry of the blast.
@export var noise_frequency_profile: String = "broadband"
## Throw requests accepted per second per peer (token bucket rate / burst).
@export_range(0.01, 240.0) var throw_intent_rate_per_sec: float = 4.0
@export_range(1, 240) var throw_intent_burst: int = 4


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not is_finite(min_range_m) or not is_finite(max_range_m) or min_range_m <= 0.0 or max_range_m < min_range_m:
		errors.append("grenade ranges must satisfy 0 < min_range_m <= max_range_m")
	if not is_finite(fuse_sec) or fuse_sec <= 0.0 or not is_finite(throw_interval_sec) or throw_interval_sec < 0.0:
		errors.append("grenade fuse_sec must be > 0 and throw_interval_sec >= 0")
	if not is_finite(blast_radius_m) or blast_radius_m <= 0.0:
		errors.append("grenade blast_radius_m must be > 0")
	if not is_finite(centre_damage) or not is_finite(edge_damage) or edge_damage <= 0.0 or centre_damage < edge_damage:
		errors.append("grenade damage must satisfy 0 < edge_damage <= centre_damage")
	if not is_finite(throw_intent_rate_per_sec) or throw_intent_rate_per_sec <= 0.0 or throw_intent_burst < 1:
		errors.append("grenade throw intent rate must be > 0 and burst >= 1")
	return errors


func validate_against(items: ItemCatalog, noise: NoiseSettings) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not items.has(item_id):
		errors.append("grenade item %s is unknown" % item_id)
	if not is_finite(noise_loudness) or noise_loudness < 0.0 or noise_loudness > noise.max_loudness:
		errors.append("grenade noise_loudness must be 0..noise max_loudness")
	if not noise.is_valid_profile(noise_frequency_profile):
		errors.append("grenade noise_frequency_profile %s is unknown" % noise_frequency_profile)
	return errors


static func load_or_default(path: String = DEFAULT_PATH) -> GrenadeSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is GrenadeSettings:
		return loaded as GrenadeSettings
	GameLogger.warning("config", "grenade settings missing, using defaults", {"path": path, "operation": "load_settings"})
	return GrenadeSettings.new()
