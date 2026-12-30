class_name GrenadeService
extends ServerSystem
## Server-authoritative grenades (docs/09 §14.32). System id "grenades";
## registered by ServerComposition right after "firearms". No networking
## here: GrenadeNetModule calls request_throw() and forwards drain_events().
##
## A request carries the thrower, an aim direction, a wished distance and
## which carried grenade. Validation order (first failure wins, nothing
## changes on failure):
##   grenade_unavailable - no world, or survival/zombie system not registered
##   bad_aim_yaw / bad_throw_distance (NaN, infinite, negative)
##   FirearmService.player_block_reason (unknown, offline, dead, resting...)
##   no_grenade          - the named item is no grenade this player carries
##   throw_on_cooldown
## An accepted throw takes one grenade. It lands at the wished distance (kept
## within the settings' ranges), or just before the first thing that blocks
## a shot on its way, and blows up there `fuse_sec` later, whatever became
## of the thrower.
##
## The blast hurts (user, 2026-12-28: "좀비, NPC, 던진 사람은 다치고 다른
## 플레이어는 다치지 않습니다") the zombies, what the target sources list
## (the NPCs) and the thrower within blast_radius_m that
## ServerWorld.is_line_blocked does not hide from it. Structures are not
## damaged. There is no chance in it: the damage follows the distance alone.
##
## Events (drain_events and ActionResult.event; JSON-safe): grenade_thrown /
## grenade_exploded {event_type, attacker_id, position: [x, y, z] (where it
## was thrown from), landing: [x, y, z], fuse_sec, world_time}.
##
## shortcut: grenades whose fuse burns are not saved, a server that stops
## within fuse_sec of a throw loses them; save them when fuses get long
## (docs/15 GR-06).

const SYSTEM_ID: String = "grenades"
const EVENT_THROWN: String = "grenade_thrown"
const EVENT_EXPLODED: String = "grenade_exploded"

const REASON_UNAVAILABLE: String = "grenade_unavailable"
const REASON_BAD_AIM_YAW: String = CombatService.REASON_BAD_AIM_YAW
const REASON_BAD_DISTANCE: String = "bad_throw_distance"
const REASON_NO_GRENADE: String = "no_grenade"
const REASON_ON_COOLDOWN: String = "throw_on_cooldown"

## Largest |aim_yaw| accepted from a request, radians (one full turn).
const MAX_ABS_AIM_YAW: float = TAU
## Halvings that find the wall a throw is stopped by.
const WALL_SEARCH_STEPS: int = 10
## Undrained events kept for the network layer; the oldest are dropped.
const MAX_PENDING_EVENTS: int = 256

var _settings: GrenadeSettings
var _clock: WorldClock
## Thrown and not blown up yet, oldest first: {event: the thrown event,
## player_id: String, at: Vector3, due_at: float (action time)}.
var _burning: Array[Dictionary] = []
## player_id -> action time at which the player may throw again.
var _ready_at: Dictionary[String, float] = {}
var _events: Array[Dictionary] = []
var _target_sources: Array[MeleeTargetSource] = []


func _init(settings: GrenadeSettings, clock: WorldClock) -> void:
	_settings = settings
	_clock = clock


func get_system_id() -> String:
	return SYSTEM_ID


## Lets the blast reach what `source` lists (the NPCs). Added once, by
## ServerComposition, before the world runs.
func add_target_source(source: MeleeTargetSource) -> Error:
	if source == null or _target_sources.has(source):
		return ERR_INVALID_PARAMETER
	_target_sources.append(source)
	return OK


func target_source_count() -> int:
	return _target_sources.size()


## `player_id` throws the carried grenade `item_instance_id` towards
## `aim_yaw` (radians, yaw 0 = -Z), `distance_m` far. See the header.
func request_throw(world: ServerWorld, player_id: String, aim_yaw: float, distance_m: float, item_instance_id: String) -> ActionResult:
	if world == null or world.get_system(ZombieService.SYSTEM_ID) == null or world.get_system(SurvivalService.SYSTEM_ID) == null:
		return _reject(player_id, item_instance_id, REASON_UNAVAILABLE)
	if not MeleeHitRules.is_valid_aim_yaw(aim_yaw, MAX_ABS_AIM_YAW):
		return _reject(player_id, item_instance_id, REASON_BAD_AIM_YAW)
	if not is_finite(distance_m) or distance_m < 0.0:
		return _reject(player_id, item_instance_id, REASON_BAD_DISTANCE)
	var blocked: String = FirearmService.player_block_reason(world, player_id)
	if not blocked.is_empty():
		return _reject(player_id, item_instance_id, blocked)
	var player: PlayerState = world.get_player(player_id)
	var item: ItemInstance = world.inventory.get_item(item_instance_id)
	if item == null or item.definition_id != _settings.item_id or item.location_type != ItemInstance.LOCATION_INVENTORY or item.location_id != player.inventory_id:
		return _reject(player_id, item_instance_id, REASON_NO_GRENADE)
	var now: float = _clock.action_time_sec
	if now < _ready_at.get(player_id, 0.0):
		return _reject(player_id, item_instance_id, REASON_ON_COOLDOWN)
	var taken: ActionResult = world.inventory.remove_item(player.inventory_id, item_instance_id, 1)
	if not taken.ok:
		return _reject(player_id, item_instance_id, taken.reason)

	_ready_at[player_id] = now + _settings.throw_interval_sec
	var at: Vector3 = FirearmService.free_path_end(world, player.position, wrapf(aim_yaw, -PI, PI), clampf(distance_m, _settings.min_range_m, _settings.max_range_m), WALL_SEARCH_STEPS)
	var event: Dictionary = {
		"event_type": EVENT_THROWN,
		"attacker_id": player_id,
		"position": [player.position.x, player.position.y, player.position.z],
		"landing": [at.x, at.y, at.z],
		"fuse_sec": _settings.fuse_sec,
		"world_time": _clock.world_time_sec,
	}
	_burning.append({"event": event, "player_id": player_id, "at": at, "due_at": now + _settings.fuse_sec})
	var status: StatusService = world.get_system(StatusService.SYSTEM_ID) as StatusService
	if status != null:
		status.record_attack(player_id)
	_push_event(event)
	GameLogger.info("grenades", "thrown", {"player_id": player_id, "entity_id": item_instance_id, "landing": event["landing"], "operation": "request_throw"})
	return ActionResult.success(event)


## Seconds until the player may throw again (0 = now).
func cooldown_remaining(player_id: String) -> float:
	return maxf(_ready_at.get(player_id, 0.0) - _clock.action_time_sec, 0.0)


## Returns and clears the events recorded since the previous call (oldest
## first). At most MAX_PENDING_EVENTS are kept between calls.
func drain_events() -> Array[Dictionary]:
	var drained: Array[Dictionary] = _events
	_events = []
	return drained


## Blows up what is due. Every fuse is as long, so the oldest is first.
func step(world: ServerWorld, _action_delta: float, _world_delta: float) -> void:
	while not _burning.is_empty() and _clock.action_time_sec >= float(_burning[0]["due_at"]):
		_explode(world, _burning.pop_front())


func _explode(world: ServerWorld, grenade: Dictionary) -> void:
	var at: Vector3 = grenade["at"]
	var thrower_id: String = grenade["player_id"]
	var hurt: int = 0
	var zombies: ZombieService = world.get_system(ZombieService.SYSTEM_ID) as ZombieService
	for zombie_id: String in zombies.zombie_ids():
		var zombie: ZombieState = zombies.get_zombie(zombie_id)
		var amount: float = _damage_at(world, at, zombie.position) if zombie != null and zombie.is_alive() else 0.0
		if amount > 0.0 and zombies.apply_damage_to_zombie(zombie_id, amount, thrower_id).ok:
			hurt += 1
	for source: MeleeTargetSource in _target_sources:
		for target_id: String in source.melee_target_ids():
			var amount: float = _damage_at(world, at, source.melee_target_position(target_id))
			if amount > 0.0 and source.apply_ranged_damage(target_id, amount, thrower_id).ok:
				hurt += 1
	# The only player it can hurt, and only while in the world and alive.
	var survival: SurvivalService = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	var thrower: PlayerState = world.get_player(thrower_id)
	if thrower != null and world.is_online(thrower_id) and survival.is_alive(thrower_id):
		var amount: float = _damage_at(world, at, thrower.position)
		if amount > 0.0 and survival.apply_damage(thrower_id, DamageInput.create(thrower_id, BodyPart.Part.TORSO, Wound.Type.LACERATION, amount)).ok:
			hurt += 1
	var noise: NoiseService = world.get_system(NoiseService.SYSTEM_ID) as NoiseService
	if noise != null and _settings.noise_loudness > 0.0:
		noise.emit(thrower_id, at, _settings.noise_loudness, _settings.noise_frequency_profile)
	var event: Dictionary = (grenade["event"] as Dictionary).duplicate()
	event["event_type"] = EVENT_EXPLODED
	event["world_time"] = _clock.world_time_sec
	_push_event(event)
	GameLogger.info("grenades", "exploded", {"player_id": thrower_id, "landing": event["landing"], "hurt": hurt, "operation": "explode"})


## What the blast at `at` does to somebody standing at `position` (0 = out
## of its reach, or something is in between).
func _damage_at(world: ServerWorld, at: Vector3, position: Vector3) -> float:
	var distance_m: float = ZombiePerception.flat_distance(at, position)
	if distance_m > _settings.blast_radius_m or world.is_line_blocked(at, position):
		return 0.0
	return lerpf(_settings.centre_damage, _settings.edge_damage, distance_m / _settings.blast_radius_m)


func _push_event(event: Dictionary) -> void:
	_events.append(event)
	while _events.size() > MAX_PENDING_EVENTS:
		_events.pop_front()


func _reject(player_id: String, item_instance_id: String, reason: String) -> ActionResult:
	GameLogger.debug("grenades", "request rejected", {"player_id": player_id, "entity_id": item_instance_id, "reason": reason, "operation": "request_throw"})
	return ActionResult.failure(reason)
