class_name FirearmService
extends ServerSystem
## Server-authoritative firearms (F-17, F-26, docs/09 §14.31): firing,
## reloading, wear, attachments. System id "firearms"; registered by ServerComposition
## right after "combat". No networking here: FirearmNetModule calls
## request_fire() / request_reload() from its RPC handlers and forwards
## drain_events().
##
## Public API:
##   request_fire(world, player_id, aim_yaw, item_instance_id) -> ActionResult
##   request_reload(world, player_id, item_instance_id) -> ActionResult
##   request_fit(world, player_id, item_instance_id, firearm_item_id) -> ActionResult
##   add_target_source(source)            what a shot can hit besides zombies
##   cooldown_remaining(player_id) / bloom_of(player_id) / is_reloading(player_id)
##   is_fitting(player_id)
##   contents_of(item) / give_back(world, player, quantities)  when a gun is taken apart (F-18)
##   request_aim(world, player_id, aiming, item_instance_id) -> ActionResult
##   drain_events() -> Array[Dictionary]  (network read surface)
##
## A request carries the shooter, an aim direction and which carried gun.
## `item_instance_id` "" = the gun in the lowest inventory slot (numeric
## order). Position, rounds, spread, targets, damage and wear are decided
## here from server state.
##
## Fire: validation order (first failure wins, nothing changes on failure):
##   combat_unavailable - no world, or survival/zombie system not registered
##   bad_aim_yaw        - NaN, infinite or |aim_yaw| > max_abs_aim_yaw
##   unknown_player / not_online / player_dead
##   player_resting ... - ServerWorld.player_attack_block_reason
##   no_firearm         - no gun is carried, or the named item is not carried
##   not_a_firearm      - the named carried item is no gun
##   firearm_fitting    - the player puts an attachment on or takes one off
##   firearm_reloading  - the player is reloading (any gun); a gun loaded one
##                        by one that has a round in it stops doing so then
##   fire_on_cooldown   - the previous shot's interval is still running (a
##                        request up to fire_jitter_sec early is taken; the
##                        next interval starts where this one ends)
##   magazine_empty     - no round is loaded
## Reload: the same up to firearm_reloading, then
##   magazine_full      - nothing to load
##   no_ammo            - no round of the gun's ammunition is carried
## Fit: the same player checks, firearm_fitting, firearm_reloading, then
##   no_attachment      - the named carried item is neither an attachment nor a gun
##   nothing_fitted     - a gun is named and nothing is on it
##   no_firearm         - the gun named for an attachment is not carried
##   no_fitting_gun     - that gun (or, for "", no carried one) takes it
##
## Every number of a gun is the one with its attachments on
## (FirearmCatalog.fitted). Fitting: an attachment goes on the named gun, or for
## "" on the first carried one it fits, one with that slot free before others;
## the one it replaces comes back. A gun named instead loses the one put on
## last. It takes the attachment's fit_sec in step(), under the conditions of a
## reload. What comes off (also rounds a smaller magazine does not hold, and
## everything on a gun that breaks) goes into the inventory, else at the feet.
##
## An accepted shot takes one round and one use off the gun (uses left live
## in ItemInstance.condition like a melee weapon's, F-3; at 0 the gun breaks
## and is removed), starts the interval, adds the model's recoil to the
## shooter's bloom, makes noise and flies `pellets` pellets.
##
## One pellet: yaw = aim + uniform(-1/2, +1/2) x spread_deg x (1 + bloom)
## (saved RNG), a flat (XZ) segment of range_m from the shooter. Candidates
## are the living zombies and what the target sources list (the NPCs), each
## a circle of FirearmSettings.target_radius_m. The pellet hits the nearest
## candidate on its path that ServerWorld.is_line_blocked(shooter, target)
## does not hide, and goes on through `pierce` bodies to the ones behind. Players are no candidates (PvP is off): a pellet passes
## them. An NPC nearer than a zombie is hit (user: "맞힘").
##   damage = base_damage x damage_share_at(distance) x
##     pierced_damage_share ^ bodies passed x
##     uniform(damage_roll_min, damage_roll_max)
## A pellet that nothing stops ends at its range, or about where the first
## blocked point of its path is (wall_search_steps halvings).
##
## Bloom is per player, falls by bloom_recovery_per_sec (action time) and is
## capped at max_bloom. A reload goes on in step(): rounds leave the carried
## stacks of the gun's ammunition (lowest slot first) and enter the gun, all
## when it ends, or one after the other (FirearmDefinition.Loading). It takes
## reload_sec from empty, less with a round left in the chamber, and one by one
## as long as there are rounds to put in. It is cancelled when meanwhile the
## player is gone, dead, lying or otherwise may not attack, or does not carry
## the gun or any round any more.
##
## Events (drain_events and ActionResult.event; JSON-safe):
##   Every one has `attachments`: Array of the ids on that gun.
##   firearm_shot {event_type, attacker_id, firearm_id, aim_yaw, position:
##     [x, y, z], pellets: [{end: [x, z], target_id ("" = none), damage,
##     target_died}] (one row per body a pellet hits, nearest first, and one
##     without a target where it ends if none stopped it), world_time, item_instance_id, rounds_left,
##     durability_left, firearm_broke}       (the last four: server only)
##   firearm_reload_started / firearm_reloaded / firearm_reload_cancelled
##     {event_type, attacker_id, firearm_id, position, world_time,
##      duration_sec (started, else 0), item_instance_id, loaded_rounds,
##      reason (cancelled, else "")}         (the last three: server only)
##   firearm_fit_started / firearm_fitted / firearm_fit_cancelled: the same keys
##   firearm_aimed (when a player raises a gun and every AIM_REPEAT_SEC while it
##     is up) / firearm_lowered: the same keys. For the picture of the others
##     only: no rule asks who aims.
##
## Save: world_state.json `systems.firearms` =
##   {schema_version, rng_seed, rng_state}  (64-bit values as strings).
## Not saved: intervals, bloom and running reloads (a few real seconds each;
## after a restart a reload is asked for again, docs/15 F17-008).

const SYSTEM_ID: String = "firearms"
const SCHEMA_VERSION: int = 1

const EVENT_SHOT: String = "firearm_shot"
const EVENT_RELOAD_STARTED: String = "firearm_reload_started"
const EVENT_RELOADED: String = "firearm_reloaded"
const EVENT_RELOAD_CANCELLED: String = "firearm_reload_cancelled"
const EVENT_FIT_STARTED: String = "firearm_fit_started"
const EVENT_FITTED: String = "firearm_fitted"
const EVENT_FIT_CANCELLED: String = "firearm_fit_cancelled"
const EVENT_AIMED: String = "firearm_aimed"
const EVENT_LOWERED: String = "firearm_lowered"
## Real seconds between two reports of a gun that stays up.
const AIM_REPEAT_SEC: float = 1.0

const REASON_UNAVAILABLE: String = CombatService.REASON_UNAVAILABLE
const REASON_BAD_AIM_YAW: String = CombatService.REASON_BAD_AIM_YAW
const REASON_UNKNOWN_PLAYER: String = SurvivalService.REASON_UNKNOWN_PLAYER
const REASON_NOT_ONLINE: String = ServerWorld.REASON_NOT_ONLINE
const REASON_PLAYER_DEAD: String = SurvivalService.REASON_PLAYER_DEAD
const REASON_NO_FIREARM: String = "no_firearm"
const REASON_NOT_A_FIREARM: String = "not_a_firearm"
const REASON_RELOADING: String = "firearm_reloading"
const REASON_ON_COOLDOWN: String = "fire_on_cooldown"
const REASON_MAGAZINE_EMPTY: String = "magazine_empty"
const REASON_MAGAZINE_FULL: String = "magazine_full"
const REASON_NO_AMMO: String = "no_ammo"
const REASON_FITTING: String = "firearm_fitting"
const REASON_NO_ATTACHMENT: String = "no_attachment"
const REASON_NOTHING_FITTED: String = "nothing_fitted"
const REASON_NO_FITTING_GUN: String = "no_fitting_gun"
## The player pulled the trigger while rounds went in one by one.
const REASON_RELOAD_STOPPED: String = "reload_stopped"
## A running reload ended because the gun is not carried any more.
const REASON_FIREARM_GONE: String = "firearm_gone"

const NO_TARGET: String = ""
const NO_ITEM: String = ""
const READY: float = 0.0
const HALF: float = 0.5

## Diagnostics (tests / profiling).
var dropped_event_count: int = 0

var _settings: FirearmSettings
var _firearms: FirearmCatalog
var _clock: WorldClock
## player_id -> action time at which the player may fire again.
var _ready_at: Dictionary[String, float] = {}
## player_id -> [bloom, action time it was that much].
var _bloom: Dictionary[String, Array] = {}
## player_id -> {item_id, firearm_id: String, done_at: float (action time)}, one
## by one also {next_at, each_sec: float, rounds: int (still to go in)}.
var _reloads: Dictionary[String, Dictionary] = {}
## player_id -> {gun_id, firearm_id, attachment_item_id ("" = it comes off),
## attachment_id: String, done_at: float (action time)}.
var _fits: Dictionary[String, Dictionary] = {}
## player_id -> {item_id, firearm_id: String, next_at: float (action time)}.
var _aims: Dictionary[String, Dictionary] = {}
var _events: Array[Dictionary] = []
## Spread and damage rolls. One RNG for all shots; its state is saved.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _target_sources: Array[MeleeTargetSource] = []
## Why the last _firearm_item() call found nothing.
var _item_reason: String = ""


func _init(settings: FirearmSettings, firearms: FirearmCatalog, clock: WorldClock) -> void:
	_settings = settings
	_firearms = firearms
	_clock = clock
	_rng.seed = settings.rng_seed


func get_system_id() -> String:
	return SYSTEM_ID


# ------------------------------------------------------------ public API

## Lets pellets hit what `source` lists (F-25: the NPCs). Added once, by
## ServerComposition, before the world runs.
func add_target_source(source: MeleeTargetSource) -> Error:
	if source == null or _target_sources.has(source):
		return ERR_INVALID_PARAMETER
	_target_sources.append(source)
	return OK


## One shot by `player_id` aimed at `aim_yaw` (radians, yaw 0 = -Z) with the
## carried gun `item_instance_id` ("" = the first one). See the header.
func request_fire(world: ServerWorld, player_id: String, aim_yaw: float, item_instance_id: String) -> ActionResult:
	const OPERATION: String = "request_fire"
	var zombies: ZombieService = (world.get_system(ZombieService.SYSTEM_ID) as ZombieService) if world != null else null
	if zombies == null or world.get_system(SurvivalService.SYSTEM_ID) == null:
		return _reject(player_id, item_instance_id, REASON_UNAVAILABLE, OPERATION)
	if not MeleeHitRules.is_valid_aim_yaw(aim_yaw, _settings.max_abs_aim_yaw):
		return _reject(player_id, item_instance_id, REASON_BAD_AIM_YAW, OPERATION)
	var blocked: String = player_block_reason(world, player_id)
	if not blocked.is_empty():
		return _reject(player_id, item_instance_id, blocked, OPERATION)
	var player: PlayerState = world.get_player(player_id)
	var item: ItemInstance = _firearm_item(world, player, item_instance_id)
	if item == null:
		return _reject(player_id, item_instance_id, _item_reason, OPERATION)
	if _fits.has(player_id):
		return _reject(player_id, item.item_instance_id, REASON_FITTING, OPERATION)
	if _reloads.has(player_id):
		_stop_loading(player, item)
		return _reject(player_id, item.item_instance_id, REASON_RELOADING, OPERATION)
	var now: float = _clock.action_time_sec
	var ready_at: float = _ready_at.get(player_id, -INF)
	if now < ready_at - _settings.fire_jitter_sec:
		return _reject(player_id, item.item_instance_id, REASON_ON_COOLDOWN, OPERATION)
	if item.loaded_rounds < 1:
		return _reject(player_id, item.item_instance_id, REASON_MAGAZINE_EMPTY, OPERATION)

	var firearm: FirearmDefinition = _firearms.fitted(item.definition_id, item.attachments)
	_ready_at[player_id] = (ready_at if now - ready_at <= _settings.fire_jitter_sec else now) + firearm.fire_interval_sec
	var bloom: float = bloom_of(player_id)
	var spread_deg: float = FirearmHitRules.current_spread_deg(firearm.spread_deg, bloom)
	_bloom[player_id] = [minf(bloom + firearm.recoil, _settings.max_bloom), now]
	var yaw: float = wrapf(aim_yaw, -PI, PI)
	var rounds_left: int = item.loaded_rounds - 1
	var uses_left: int = maxi(firearm.uses_left(item.condition) - 1, 0)
	var event: Dictionary = {
		"event_type": EVENT_SHOT,
		"attacker_id": player_id,
		"firearm_id": firearm.firearm_id,
		"aim_yaw": yaw,
		"position": [player.position.x, player.position.y, player.position.z],
		"pellets": _fly_pellets(world, zombies, player, firearm, yaw, spread_deg),
		"world_time": _clock.world_time_sec,
		"item_instance_id": item.item_instance_id,
		"rounds_left": rounds_left,
		"durability_left": uses_left,
		"firearm_broke": false,
		"attachments": Array(item.attachments),
	}
	_spend(world, player, firearm, item, rounds_left, uses_left, event)
	_make_noise(world, player, firearm)
	var status: StatusService = world.get_system(StatusService.SYSTEM_ID) as StatusService
	if status != null:
		status.record_attack(player_id)
	_push_event(event)
	GameLogger.info("firearms", "shot", {"player_id": player_id, "entity_id": item.item_instance_id, "firearm_id": firearm.firearm_id, "rounds_left": rounds_left, "durability_left": uses_left, "operation": OPERATION})
	return ActionResult.success(event)


## Starts reloading the carried gun `item_instance_id` ("" = the first one).
## The rounds move when the reload ends (step()). See the header.
func request_reload(world: ServerWorld, player_id: String, item_instance_id: String) -> ActionResult:
	const OPERATION: String = "request_reload"
	if world == null or world.get_system(ZombieService.SYSTEM_ID) == null or world.get_system(SurvivalService.SYSTEM_ID) == null:
		return _reject(player_id, item_instance_id, REASON_UNAVAILABLE, OPERATION)
	var blocked: String = player_block_reason(world, player_id)
	if not blocked.is_empty():
		return _reject(player_id, item_instance_id, blocked, OPERATION)
	var player: PlayerState = world.get_player(player_id)
	var item: ItemInstance = _firearm_item(world, player, item_instance_id)
	if item == null:
		return _reject(player_id, item_instance_id, _item_reason, OPERATION)
	if _fits.has(player_id):
		return _reject(player_id, item.item_instance_id, REASON_FITTING, OPERATION)
	if _reloads.has(player_id):
		return _reject(player_id, item.item_instance_id, REASON_RELOADING, OPERATION)
	var firearm: FirearmDefinition = _firearms.fitted(item.definition_id, item.attachments)
	var missing: int = firearm.capacity(item.loaded_rounds) - item.loaded_rounds
	if missing < 1:
		return _reject(player_id, item.item_instance_id, REASON_MAGAZINE_FULL, OPERATION)
	var spare: int = 0
	for stack: ItemInstance in _ammo_stacks(world, player, firearm):
		spare += stack.quantity
	if spare < 1:
		return _reject(player_id, item.item_instance_id, REASON_NO_AMMO, OPERATION)

	var rounds: int = mini(missing, spare)
	var duration_sec: float = firearm.reload_sec
	_reloads[player_id] = {"item_id": item.item_instance_id, "firearm_id": firearm.firearm_id}
	if firearm.loading() == FirearmDefinition.Loading.ONE_BY_ONE:
		var fixed_sec: float = firearm.reload_sec * firearm.reload_fixed_share
		var each_sec: float = (firearm.reload_sec - fixed_sec) / firearm.magazine_size
		duration_sec = fixed_sec + each_sec * rounds
		_reloads[player_id].merge({"next_at": _clock.action_time_sec + fixed_sec * HALF + each_sec, "each_sec": each_sec, "rounds": rounds})
	elif firearm.loading() == FirearmDefinition.Loading.MAGAZINE and item.loaded_rounds > 0:
		duration_sec *= _settings.kept_round_reload_share
	_reloads[player_id]["done_at"] = _clock.action_time_sec + duration_sec
	var event: Dictionary = _reload_event(EVENT_RELOAD_STARTED, player, firearm.firearm_id, item.item_instance_id, item, "")
	event["duration_sec"] = duration_sec
	event["rounds"] = rounds
	_push_event(event)
	GameLogger.info("firearms", "reload started", {"player_id": player_id, "entity_id": item.item_instance_id, "firearm_id": firearm.firearm_id, "operation": OPERATION})
	return ActionResult.success(event)


## Starts putting the carried attachment `item_instance_id` on the gun
## `firearm_item_id` ("" = the first that takes it), or, when it names a gun,
## taking off what was put on it last. See the header.
func request_fit(world: ServerWorld, player_id: String, item_instance_id: String, firearm_item_id: String) -> ActionResult:
	const OPERATION: String = "request_fit"
	if world == null or world.get_system(SurvivalService.SYSTEM_ID) == null:
		return _reject(player_id, item_instance_id, REASON_UNAVAILABLE, OPERATION)
	var blocked: String = player_block_reason(world, player_id)
	if blocked.is_empty() and _fits.has(player_id):
		blocked = REASON_FITTING
	if blocked.is_empty() and _reloads.has(player_id):
		blocked = REASON_RELOADING
	if not blocked.is_empty():
		return _reject(player_id, item_instance_id, blocked, OPERATION)
	var player: PlayerState = world.get_player(player_id)
	var item: ItemInstance = _carried(world, player, item_instance_id)
	if item == null or not (_firearms.has(item.definition_id) or _firearms.get_attachment(item.definition_id) != null):
		return _reject(player_id, item_instance_id, REASON_NO_ATTACHMENT, OPERATION)
	var gun: ItemInstance = item
	var attachment_id: String = item.definition_id
	var attachment_item_id: String = item.item_instance_id
	if _firearms.has(item.definition_id):
		if item.attachments.is_empty():
			return _reject(player_id, item_instance_id, REASON_NOTHING_FITTED, OPERATION)
		attachment_id = item.attachments[item.attachments.size() - 1]
		attachment_item_id = NO_ITEM
	else:
		if not firearm_item_id.is_empty() and _firearm_item(world, player, firearm_item_id) == null:
			return _reject(player_id, item_instance_id, _item_reason, OPERATION)
		gun = _gun_for(world, player, attachment_id, firearm_item_id)
		if gun == null:
			return _reject(player_id, item_instance_id, REASON_NO_FITTING_GUN, OPERATION)
	var attachment: AttachmentDefinition = _firearms.get_attachment(attachment_id)
	var duration_sec: float = attachment.fit_sec if attachment != null else 0.0
	_fits[player_id] = {"gun_id": gun.item_instance_id, "firearm_id": gun.definition_id, "attachment_item_id": attachment_item_id, "attachment_id": attachment_id, "done_at": _clock.action_time_sec + duration_sec}
	var event: Dictionary = _reload_event(EVENT_FIT_STARTED, player, gun.definition_id, gun.item_instance_id, gun, "")
	event["duration_sec"] = duration_sec
	event["attachment_id"] = attachment_id
	_push_event(event)
	GameLogger.info("firearms", "fitting started", {"player_id": player_id, "entity_id": gun.item_instance_id, "attachment_id": attachment_id, "off": attachment_item_id.is_empty(), "operation": OPERATION})
	return ActionResult.success(event)


## The player raises (`aiming`) the carried gun `item_instance_id` ("" = the
## first one), or lowers it.
func request_aim(world: ServerWorld, player_id: String, aiming: bool, item_instance_id: String) -> ActionResult:
	const OPERATION: String = "request_aim"
	if world == null or world.get_system(SurvivalService.SYSTEM_ID) == null:
		return _reject(player_id, item_instance_id, REASON_UNAVAILABLE, OPERATION)
	var player: PlayerState = world.get_player(player_id)
	if player == null:
		return _reject(player_id, item_instance_id, REASON_UNKNOWN_PLAYER, OPERATION)
	if not aiming:
		_lower(world, player)
		return ActionResult.success({})
	var blocked: String = player_block_reason(world, player_id)
	if not blocked.is_empty():
		return _reject(player_id, item_instance_id, blocked, OPERATION)
	var item: ItemInstance = _firearm_item(world, player, item_instance_id)
	if item == null:
		return _reject(player_id, item_instance_id, _item_reason, OPERATION)
	_aims[player_id] = {"item_id": item.item_instance_id, "firearm_id": item.definition_id, "next_at": _clock.action_time_sec + AIM_REPEAT_SEC}
	var event: Dictionary = _reload_event(EVENT_AIMED, player, item.definition_id, item.item_instance_id, item, "")
	_push_event(event)
	return ActionResult.success(event)


## Real seconds (action time) until `player_id` may fire again (0 = ready).
func cooldown_remaining(player_id: String) -> float:
	return maxf(_ready_at.get(player_id, READY) - _clock.action_time_sec, READY)


## The player's bloom now (0 = steady).
func bloom_of(player_id: String) -> float:
	var row: Array = _bloom.get(player_id, [])
	if row.is_empty():
		return 0.0
	return FirearmHitRules.recovered_bloom(float(row[0]), _clock.action_time_sec - float(row[1]), _settings.bloom_recovery_per_sec)


func is_reloading(player_id: String) -> bool:
	return _reloads.has(player_id)


func is_fitting(player_id: String) -> bool:
	return _fits.has(player_id)


## Returns and clears the events recorded since the previous call (oldest
## first). At most `max_pending_events` are kept between calls.
func drain_events() -> Array[Dictionary]:
	var drained: Array[Dictionary] = _events
	_events = []
	return drained


# ------------------------------------------------------------ ServerSystem

## Ends or cancels the running reloads and fittings (sorted by player id: the order of
## the events and of the inventory changes does not depend on who asked first).
func step(world: ServerWorld, _action_delta: float, _world_delta: float) -> void:
	var player_ids: Array = _reloads.keys()
	player_ids.sort()
	for player_id: String in player_ids:
		_step_reload(world, player_id)
	player_ids = _fits.keys()
	player_ids.sort()
	for player_id: String in player_ids:
		_step_fit(world, player_id)
	player_ids = _aims.keys()
	player_ids.sort()
	for player_id: String in player_ids:
		_step_aim(world, player_id)


func to_world_document() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		# 64-bit values are stored as strings: JSON numbers would lose precision.
		"rng_seed": str(_rng.seed),
		"rng_state": str(_rng.state),
	}


func restore_world_document(document: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not ItemInstance.is_integer_value(document.get("schema_version", null)) or int(document["schema_version"]) != SCHEMA_VERSION:
		errors.append("firearms: unsupported schema_version")
		return errors
	var seed_text: String = str(document.get("rng_seed", ""))
	var state_text: String = str(document.get("rng_state", ""))
	if not seed_text.is_valid_int() or not state_text.is_valid_int():
		errors.append("firearms: invalid rng seed/state")
		return errors
	_rng.seed = seed_text.to_int()
	_rng.state = state_text.to_int()
	return errors


# ------------------------------------------------------------ internals

## "" when the player exists, is connected, alive and may attack. Shared
## with GrenadeService.
static func player_block_reason(world: ServerWorld, player_id: String) -> String:
	var survival: SurvivalService = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	if world.get_player(player_id) == null:
		return REASON_UNKNOWN_PLAYER
	if not world.is_online(player_id):
		return REASON_NOT_ONLINE
	if survival == null or not survival.has_player(player_id):
		return REASON_UNKNOWN_PLAYER
	if not survival.is_alive(player_id):
		return REASON_PLAYER_DEAD
	return world.player_attack_block_reason(player_id)


## The carried gun a request means: the named item, or for "" the gun in the
## lowest slot. Null (and _item_reason) when there is none. A broken gun (F-10)
## is none.
func _firearm_item(world: ServerWorld, player: PlayerState, item_instance_id: String) -> ItemInstance:
	_item_reason = REASON_NO_FIREARM
	if not item_instance_id.is_empty():
		var named: ItemInstance = world.inventory.get_item(item_instance_id)
		if named == null or named.location_type != ItemInstance.LOCATION_INVENTORY or named.location_id != player.inventory_id or named.is_broken():
			return null
		if not _firearms.has(named.definition_id):
			_item_reason = REASON_NOT_A_FIREARM
			return null
		return named
	var best: ItemInstance = null
	for item: ItemInstance in world.inventory.items_in_inventory(player.inventory_id):
		if _firearms.has(item.definition_id) and not item.is_broken() and (best == null or InventoryService.slot_index_of(item.slot_id) < InventoryService.slot_index_of(best.slot_id)):
			best = item
	return best


## The item `item_instance_id` when `player` carries it, else null.
func _carried(world: ServerWorld, player: PlayerState, item_instance_id: String) -> ItemInstance:
	var item: ItemInstance = world.inventory.get_item(item_instance_id)
	return item if item != null and item.location_type == ItemInstance.LOCATION_INVENTORY and item.location_id == player.inventory_id else null


## The carried gun `attachment_id` goes on: `firearm_item_id` only, or for ""
## the one in the lowest slot, those whose place is free first. Null = none.
func _gun_for(world: ServerWorld, player: PlayerState, attachment_id: String, firearm_item_id: String) -> ItemInstance:
	var slot: String = _firearms.get_attachment(attachment_id).slot
	var best: ItemInstance = null
	var best_rank: Array = []
	for item: ItemInstance in world.inventory.items_in_inventory(player.inventory_id):
		if item.is_broken() or not _firearms.can_fit(item.definition_id, attachment_id) or not (firearm_item_id.is_empty() or item.item_instance_id == firearm_item_id):
			continue
		var rank: Array = [0 if _firearms.attachment_in(item.attachments, slot).is_empty() else 1, InventoryService.slot_index_of(item.slot_id)]
		if best == null or rank < best_rank:
			best = item
			best_rank = rank
	return best


## The carried stacks of the gun's ammunition, lowest slot first.
func _ammo_stacks(world: ServerWorld, player: PlayerState, firearm: FirearmDefinition) -> Array[ItemInstance]:
	var stacks: Array[ItemInstance] = []
	for item: ItemInstance in world.inventory.items_in_inventory(player.inventory_id):
		if item.definition_id == firearm.ammo_item_id:
			stacks.append(item)
	stacks.sort_custom(func(a: ItemInstance, b: ItemInstance) -> bool: return InventoryService.slot_index_of(a.slot_id) < InventoryService.slot_index_of(b.slot_id))
	return stacks


## Flies every pellet of one shot and applies its damage. Returns the
## pellet rows of the event.
func _fly_pellets(world: ServerWorld, zombies: ZombieService, player: PlayerState, firearm: FirearmDefinition, aim_yaw: float, spread_deg: float) -> Array:
	var origin: Vector3 = player.position
	var ids: PackedStringArray = []
	var positions: PackedVector3Array = []
	var source_of: Dictionary[String, MeleeTargetSource] = {}
	var reach: float = firearm.range_m + _settings.target_radius_m
	for zombie_id: String in zombies.zombie_ids():
		var zombie: ZombieState = zombies.get_zombie(zombie_id)
		if zombie != null and zombie.is_alive() and ZombiePerception.flat_distance(origin, zombie.position) <= reach:
			ids.append(zombie_id)
			positions.append(zombie.position)
	for source: MeleeTargetSource in _target_sources:
		for target_id: String in source.melee_target_ids():
			var at: Vector3 = source.melee_target_position(target_id)
			if not source_of.has(target_id) and ZombiePerception.flat_distance(origin, at) <= reach:
				source_of[target_id] = source
				ids.append(target_id)
				positions.append(at)
	var dead: Dictionary[String, bool] = {}
	var rows: Array = []
	for pellet: int in range(firearm.pellets):
		var yaw: float = FirearmHitRules.pellet_yaw(aim_yaw, spread_deg, _rng.randf_range(-HALF, HALF))
		var force: float = firearm.base_damage
		var passes: int = firearm.pierce
		for index: int in FirearmHitRules.candidates_on_path(origin, yaw, firearm.range_m, _settings.target_radius_m, ids, positions):
			var target_id: String = ids[index]
			if dead.has(target_id) or world.is_line_blocked(origin, positions[index]):
				continue
			var amount: float = force * firearm.damage_share_at(ZombiePerception.flat_distance(origin, positions[index])) * _rng.randf_range(_settings.damage_roll_min, _settings.damage_roll_max)
			var applied: ActionResult = source_of[target_id].apply_ranged_damage(target_id, amount, player.player_id) if source_of.has(target_id) else zombies.apply_damage_to_zombie(target_id, amount, player.player_id)
			if not applied.ok:
				GameLogger.warning("firearms", "hit rejected by the target", {"player_id": player.player_id, "entity_id": target_id, "reason": applied.reason, "operation": "request_fire"})
				continue
			var died: bool = bool(applied.event.get("died", false))
			if died:
				dead[target_id] = true
			var end: Vector3 = FirearmHitRules.point_along(origin, yaw, FirearmHitRules.entry_distance(origin, yaw, firearm.range_m, positions[index], _settings.target_radius_m))
			rows.append({"end": [end.x, end.z], "target_id": target_id, "damage": amount, "target_died": died})
			force *= _settings.pierced_damage_share
			passes -= 1
			if passes < 0:
				break
		if passes >= 0:
			var stop: Vector3 = free_path_end(world, origin, yaw, firearm.range_m, _settings.wall_search_steps)
			rows.append({"end": [stop.x, stop.z], "target_id": NO_TARGET, "damage": 0.0, "target_died": false})
	return rows


## Where something that flies from `origin` towards `yaw` ends when it hits
## nobody (a pellet, a grenade): at `range_m`, or about where its path is
## first blocked (`search_steps` halvings).
static func free_path_end(world: ServerWorld, origin: Vector3, yaw: float, range_m: float, search_steps: int) -> Vector3:
	if not world.is_line_blocked(origin, FirearmHitRules.point_along(origin, yaw, range_m)):
		return FirearmHitRules.point_along(origin, yaw, range_m)
	var free_m: float = 0.0
	var blocked_m: float = range_m
	for step_index: int in range(search_steps):
		var middle: float = (free_m + blocked_m) * HALF
		if world.is_line_blocked(origin, FirearmHitRules.point_along(origin, yaw, middle)):
			blocked_m = middle
		else:
			free_m = middle
	return FirearmHitRules.point_along(origin, yaw, free_m)


## Takes the round and the use of an accepted shot off the gun; at 0 uses
## the gun is broken and what was on it comes back. A refused inventory change
## is logged and loses only that change.
func _spend(world: ServerWorld, player: PlayerState, firearm: FirearmDefinition, item: ItemInstance, rounds_left: int, uses_left: int, event: Dictionary) -> void:
	var log_data: Dictionary = {"player_id": player.player_id, "entity_id": item.item_instance_id, "firearm_id": firearm.firearm_id, "operation": "fire_spend"}
	var changed: ActionResult = world.inventory.set_item_firearm_state(player.inventory_id, item.item_instance_id, rounds_left, firearm.condition_for_uses(uses_left))
	if not changed.ok:
		log_data["reason"] = changed.reason
		GameLogger.error("firearms", "firearm state change rejected", log_data)
		return
	if uses_left > 0:
		return
	event["firearm_broke"] = true
	var back: Dictionary[String, int] = {}
	for attachment_id: String in item.attachments:
		back[attachment_id] = 1
	_refit(world, player, item, [], back)
	GameLogger.info("firearms", "firearm broke", log_data)


## What is in a gun and on it: item definition id -> units.
func contents_of(item: ItemInstance) -> Dictionary[String, int]:
	var contents: Dictionary[String, int] = {}
	for attachment_id: String in item.attachments:
		contents[attachment_id] = 1
	if item.loaded_rounds > 0:
		contents[_firearms.get_definition(item.definition_id).ammo_item_id] = item.loaded_rounds
	return contents


## What came off a gun goes to the player: into the inventory, and what finds no
## room there to the ground at the feet.
func give_back(world: ServerWorld, player: PlayerState, quantities: Dictionary[String, int]) -> void:
	if quantities.is_empty():
		return
	var added: ActionResult = world.inventory.add_items(player.inventory_id, quantities)
	var left: Dictionary = added.event["left"] if added.ok else quantities
	if left.is_empty():
		return
	var at: Vector3 = world.clamp_to_world(player.position)
	var placed: ActionResult = world.inventory.place_world_items(left, world.cell_id_at(at), at)
	if not placed.ok:
		GameLogger.error("firearms", "items of a gun are lost", {"player_id": player.player_id, "items": str(left), "reason": placed.reason, "operation": "give_back"})


## Every shot is heard (FD-9). A missing noise system only loses the noise.
func _make_noise(world: ServerWorld, player: PlayerState, firearm: FirearmDefinition) -> void:
	var noise: NoiseService = world.get_system(NoiseService.SYSTEM_ID) as NoiseService
	if noise == null or firearm.noise_loudness <= 0.0:
		return
	var emitted: ActionResult = noise.emit(player.player_id, player.position, firearm.noise_loudness, _settings.noise_frequency_profile)
	if not emitted.ok:
		GameLogger.warning("firearms", "shot noise rejected", {"player_id": player.player_id, "firearm_id": firearm.firearm_id, "reason": emitted.reason, "operation": "request_fire"})


## One running reload: cancelled when its conditions are gone, finished when
## its time has come.
func _step_reload(world: ServerWorld, player_id: String) -> void:
	var reload: Dictionary = _reloads[player_id]
	var item_id: String = str(reload["item_id"])
	var player: PlayerState = world.get_player(player_id)
	var reason: String = REASON_UNKNOWN_PLAYER if player == null else player_block_reason(world, player_id)
	var item: ItemInstance = _firearm_item(world, player, item_id) if reason.is_empty() else null
	if reason.is_empty() and item == null:
		reason = REASON_FIREARM_GONE
	var firearm: FirearmDefinition = _firearms.fitted(item.definition_id, item.attachments) if item != null else null
	var one_by_one: bool = reload.has("next_at")
	while reason.is_empty() and one_by_one and int(reload["rounds"]) > 0 and _clock.action_time_sec >= float(reload["next_at"]):
		if _load_rounds(world, player, firearm, item, 1) < 1:
			reason = REASON_NO_AMMO
		reload["rounds"] = int(reload["rounds"]) - 1
		reload["next_at"] = float(reload["next_at"]) + float(reload["each_sec"])
	if reason.is_empty() and _clock.action_time_sec < float(reload["done_at"]):
		return
	_reloads.erase(player_id)
	if reason.is_empty() and not one_by_one and _load_rounds(world, player, firearm, item, firearm.magazine_size) < 1:
		reason = REASON_NO_AMMO
	if not reason.is_empty():
		if player != null:
			_push_event(_reload_event(EVENT_RELOAD_CANCELLED, player, str(reload["firearm_id"]), item_id, item, reason))
		GameLogger.info("firearms", "reload cancelled", {"player_id": player_id, "entity_id": item_id, "reason": reason, "operation": "step_reload"})
		return
	_push_event(_reload_event(EVENT_RELOADED, player, firearm.firearm_id, item_id, item, ""))
	GameLogger.info("firearms", "reloaded", {"player_id": player_id, "entity_id": item_id, "firearm_id": firearm.firearm_id, "loaded_rounds": item.loaded_rounds, "operation": "step_reload"})


## One running fitting: cancelled when its conditions are gone, done when its
## time has come.
func _step_fit(world: ServerWorld, player_id: String) -> void:
	var fit: Dictionary = _fits[player_id]
	var gun_id: String = fit["gun_id"]
	var attachment_item_id: String = fit["attachment_item_id"]
	var attachment_id: String = fit["attachment_id"]
	var player: PlayerState = world.get_player(player_id)
	var reason: String = REASON_UNKNOWN_PLAYER if player == null else player_block_reason(world, player_id)
	var gun: ItemInstance = _carried(world, player, gun_id) if player != null else null
	if reason.is_empty() and gun == null:
		reason = REASON_FIREARM_GONE
	if reason.is_empty() and not attachment_item_id.is_empty() and _carried(world, player, attachment_item_id) == null:
		reason = REASON_NO_ATTACHMENT
	if reason.is_empty() and _clock.action_time_sec < float(fit["done_at"]):
		return
	_fits.erase(player_id)
	if reason.is_empty():
		var kept: PackedStringArray = gun.attachments.duplicate()
		var off: String = attachment_id if attachment_item_id.is_empty() else _firearms.attachment_in(kept, _firearms.get_attachment(attachment_id).slot)
		var back: Dictionary[String, int] = {}
		if kept.has(off):
			kept.remove_at(kept.find(off))
			back[off] = 1
		if not attachment_item_id.is_empty():
			kept.append(attachment_id)
			var used: ActionResult = world.inventory.remove_item(player.inventory_id, attachment_item_id, 1)
			reason = used.reason if not used.ok else ""
		if reason.is_empty():
			_refit(world, player, gun, kept, back)
	if not reason.is_empty():
		if player != null:
			_push_event(_reload_event(EVENT_FIT_CANCELLED, player, str(fit["firearm_id"]), gun_id, gun, reason))
		GameLogger.info("firearms", "fitting cancelled", {"player_id": player_id, "entity_id": gun_id, "reason": reason, "operation": "step_fit"})
		return
	_push_event(_reload_event(EVENT_FITTED, player, gun.definition_id, gun_id, gun, ""))
	GameLogger.info("firearms", "fitted", {"player_id": player_id, "entity_id": gun_id, "attachments": ",".join(gun.attachments), "operation": "step_fit"})


## A gun that stays up is reported again; one that is gone or broken, or whose owner may
## not fight any more, is lowered.
func _step_aim(world: ServerWorld, player_id: String) -> void:
	var player: PlayerState = world.get_player(player_id)
	if player == null:
		_aims.erase(player_id)
	elif _firearm_item(world, player, str(_aims[player_id]["item_id"])) == null or not player_block_reason(world, player_id).is_empty():
		_lower(world, player)
	elif _clock.action_time_sec >= float(_aims[player_id]["next_at"]):
		request_aim(world, player_id, true, str(_aims[player_id]["item_id"]))


func _lower(world: ServerWorld, player: PlayerState) -> void:
	if not _aims.has(player.player_id):
		return
	var aim: Dictionary = _aims[player.player_id]
	_aims.erase(player.player_id)
	_push_event(_reload_event(EVENT_LOWERED, player, str(aim["firearm_id"]), str(aim["item_id"]), _carried(world, player, str(aim["item_id"])), ""))


## Gives the gun the attachments `kept` and the player `back`, with the rounds
## the magazine it has now does not hold.
func _refit(world: ServerWorld, player: PlayerState, gun: ItemInstance, kept: PackedStringArray, back: Dictionary[String, int]) -> void:
	var fitted: FirearmDefinition = _firearms.fitted(gun.definition_id, kept)
	var surplus: int = gun.loaded_rounds - fitted.capacity(gun.loaded_rounds)
	if surplus > 0:
		back[fitted.ammo_item_id] = surplus
		world.inventory.set_item_firearm_state(player.inventory_id, gun.item_instance_id, gun.loaded_rounds - surplus, gun.condition)
	world.inventory.set_item_attachments(player.inventory_id, gun.item_instance_id, kept)
	give_back(world, player, back)


## The trigger was pulled during a reload: one that goes round by round ends, if
## the gun has something to fire. The next shot has to wait until it is closed.
func _stop_loading(player: PlayerState, item: ItemInstance) -> void:
	var reload: Dictionary = _reloads[player.player_id]
	if not reload.has("next_at") or str(reload["item_id"]) != item.item_instance_id or item.loaded_rounds < 1:
		return
	_reloads.erase(player.player_id)
	_ready_at[player.player_id] = _clock.action_time_sec + _settings.reload_stop_sec
	_push_event(_reload_event(EVENT_RELOAD_CANCELLED, player, str(reload["firearm_id"]), item.item_instance_id, item, REASON_RELOAD_STOPPED))
	GameLogger.info("firearms", "reload stopped", {"player_id": player.player_id, "entity_id": item.item_instance_id, "loaded": item.loaded_rounds, "operation": "request_fire"})


## Moves rounds from the carried ammunition into the gun: as many as fit and are
## there, `most` at most, from the lowest slot on. Returns how many (0 = none,
## nothing changed).
func _load_rounds(world: ServerWorld, player: PlayerState, firearm: FirearmDefinition, item: ItemInstance, most: int) -> int:
	var wanted: int = mini(firearm.capacity(item.loaded_rounds) - item.loaded_rounds, most)
	var takes: Array = []
	var loaded: int = 0
	for stack: ItemInstance in _ammo_stacks(world, player, firearm):
		var units: int = mini(stack.quantity, wanted - loaded)
		if units < 1:
			break
		takes.append({InventoryService.OFFER_ITEM_ID: stack.item_instance_id, InventoryService.OFFER_QUANTITY: units})
		loaded += units
	if loaded < 1:
		return 0
	var log_data: Dictionary = {"player_id": player.player_id, "entity_id": item.item_instance_id, "firearm_id": firearm.firearm_id, "operation": "load_rounds"}
	var taken: ActionResult = world.inventory.take_items(player.inventory_id, takes)
	if not taken.ok:
		log_data["reason"] = taken.reason
		GameLogger.error("firearms", "ammunition not taken", log_data)
		return 0
	var filled: ActionResult = world.inventory.set_item_firearm_state(player.inventory_id, item.item_instance_id, item.loaded_rounds + loaded, item.condition)
	if not filled.ok:
		log_data["reason"] = filled.reason
		GameLogger.error("firearms", "taken rounds not loaded", log_data)
	return loaded


## The event of a reload or a fitting; `item` null: the gun is gone.
func _reload_event(event_type: String, player: PlayerState, firearm_id: String, item_id: String, item: ItemInstance, reason: String) -> Dictionary:
	return {
		"event_type": event_type,
		"attacker_id": player.player_id,
		"firearm_id": firearm_id,
		"position": [player.position.x, player.position.y, player.position.z],
		"world_time": _clock.world_time_sec,
		"duration_sec": 0.0,
		"item_instance_id": item_id,
		"loaded_rounds": item.loaded_rounds if item != null else 0,
		"reason": reason,
		"attachments": Array(item.attachments) if item != null else [],
	}


func _push_event(event: Dictionary) -> void:
	_events.append(event)
	while _events.size() > _settings.max_pending_events:
		_events.pop_front()
		dropped_event_count += 1


func _reject(player_id: String, item_instance_id: String, reason: String, operation: String) -> ActionResult:
	GameLogger.debug("firearms", "request rejected", {"player_id": player_id, "entity_id": item_instance_id, "reason": reason, "operation": operation})
	return ActionResult.failure(reason)
