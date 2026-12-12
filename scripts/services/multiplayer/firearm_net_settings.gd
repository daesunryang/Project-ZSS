class_name FirearmNetSettings
extends Resource
## Network tuning of the firearm module (FirearmNetModule, docs/09 §14.31).
## Defaults in `res://data/tuning/firearm_net_settings.tres`. Every value is
## PROVISIONAL (docs/15 §39 F17-010) and must be tuned by measurement.

const DEFAULT_PATH: String = "res://data/tuning/firearm_net_settings.tres"

## Fire requests accepted per second per peer (token bucket rate / burst).
## The fastest model fires every 0.065 s (15.4 shots/s); the bucket must not
## get in its way, so it sits a little above that. How often a player may
## really fire is the model's interval, decided by FirearmService.
@export_range(0.01, 240.0) var fire_intent_rate_per_sec: float = 18.0
@export_range(1, 240) var fire_intent_burst: int = 18
## Reload requests accepted per second per peer.
@export_range(0.01, 240.0) var reload_intent_rate_per_sec: float = 4.0
@export_range(1, 240) var reload_intent_burst: int = 4
## Events packed into one broadcast message (at most
## FirearmNetModule.MAX_EVENTS_PER_MESSAGE, the limit clients accept).
@export_range(1, 64) var max_events_per_message: int = 32
## Newest events kept for `FirearmNetModule.recent_events()`.
@export_range(1, 100000) var recent_event_capacity: int = 64
## Whether the damage of each pellet is sent (the melee rule, docs/15 P2-62).
@export var broadcast_damage_numbers: bool = true


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not is_finite(fire_intent_rate_per_sec) or fire_intent_rate_per_sec <= 0.0 or fire_intent_burst < 1:
		errors.append("firearm net fire intent rate must be > 0 and burst >= 1")
	if not is_finite(reload_intent_rate_per_sec) or reload_intent_rate_per_sec <= 0.0 or reload_intent_burst < 1:
		errors.append("firearm net reload intent rate must be > 0 and burst >= 1")
	if max_events_per_message < 1 or max_events_per_message > FirearmNetModule.MAX_EVENTS_PER_MESSAGE:
		errors.append("firearm net max_events_per_message must be 1..%d" % FirearmNetModule.MAX_EVENTS_PER_MESSAGE)
	if recent_event_capacity < 1:
		errors.append("firearm net recent_event_capacity must be >= 1")
	return errors


static func load_or_default(path: String = DEFAULT_PATH) -> FirearmNetSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is FirearmNetSettings:
		return loaded as FirearmNetSettings
	GameLogger.warning("config", "firearm net settings missing, using defaults", {"path": path, "operation": "load_settings"})
	return FirearmNetSettings.new()
