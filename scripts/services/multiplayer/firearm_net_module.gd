class_name FirearmNetModule
extends NetModule
## Fire, reload, fit and aim intents and firearm event replication (F-17, docs/09
## §14.31). Network only: every rule is in FirearmService. Same frame as
## CombatNetModule.
##
## RPC table (channel 0 = reliable ordered):
##   client -> server  _rpc_request_fire(request_id:int, aim_yaw:float, item_instance_id:String)
##   client -> server  _rpc_request_reload(request_id:int, item_instance_id:String)
##   client -> server  _rpc_request_fit(request_id:int, item_instance_id:String, firearm_item_id:String)
##   client -> server  _rpc_request_aim(request_id:int, aiming:bool, item_instance_id:String)
##   server -> owner   _rpc_fit_result(request_id:int, ok:bool, reason:String)
##   server -> owner   _rpc_fire_result(request_id:int, ok:bool, reason:String)
##   server -> owner   _rpc_reload_result(request_id:int, ok:bool, reason:String)
##   server -> clients _rpc_firearm_events(events:Array[Dictionary])
##
## Requests are intents: a request id, the aim and which carried gun ("" =
## the first one). There is no player, position, target or damage argument;
## the shooter is the player of the sending peer. Server checks, in order:
## joined (`not_joined`), argument types (`bad_type`), request id >= 0
## (`bad_sequence`), finite aim within the bound (`bad_aim_yaw`, fire only),
## item id length (`bad_item_id`), request rate (`rate_limited`), then
## FirearmService's own rules. Every refusal is counted and changes nothing.
##
## Results go to the requester only; `reason` is "" exactly when ok. An
## accepted reload request only started the reload: it ends with a
## `firearm_reloaded` or `firearm_reload_cancelled` event; a fit request ends
## the same way. An aim request has no result: it only tells the others.
##
## Events: every server tick this module empties FirearmService.drain_events()
## (it is the only consumer) and sends the public form of each event, in
## server order, numbered with a per-session sequence. An event goes to the
## player it is about, to the peers that are told about that player's cell
## and, for a shot, to the peers that were told about a zombie or an NPC it
## hit (_is_for). A request's result is sent before the event it caused.
## Events are not replayed to late joiners (join fragment: last sequence).

signal fire_result(request_id: int, ok: bool, reason: String)
signal reload_result(request_id: int, ok: bool, reason: String)
signal fit_result(request_id: int, ok: bool, reason: String)
## Client: one firearm event, in server order (a copy; see ClientFirearmState).
signal firearm_event(event: Dictionary)

const MODULE_NAME: String = "FirearmNet"
const INTENT_FIRE: String = "firearm_fire"
const INTENT_RELOAD: String = "firearm_reload"
const INTENT_FIT: String = "firearm_fit"
const INTENT_AIM: String = "firearm_aim"
const NO_REQUEST: int = 0
const MAX_EVENTS_PER_MESSAGE: int = 64
const REASON_MAX_LENGTH: int = 64
const FRAGMENT_LAST_SEQUENCE: String = "last_sequence"

## Client: validated mirror of the broadcast events. Server: record of what
## was broadcast. Never authoritative.
var events: ClientFirearmState
## Client: event payloads from the server that failed validation.
var rejected_event_count: int = 0

var _settings: FirearmNetSettings
var _max_abs_aim_yaw: float
# --- server state ---
var _world: ServerWorld = null
var _firearms: FirearmService = null
var _fire_limiter: RateLimiter = null
var _reload_limiter: RateLimiter = null
# --- client state ---
var _last_request_id: int = NO_REQUEST


## `max_abs_aim_yaw` is FirearmSettings.max_abs_aim_yaw, so the network
## check and the rule agree on the range.
func _init(settings: FirearmNetSettings, max_abs_aim_yaw: float) -> void:
	name = MODULE_NAME
	_settings = settings
	_max_abs_aim_yaw = max_abs_aim_yaw
	events = ClientFirearmState.new(settings.recent_event_capacity)


# ------------------------------------------------------------ pure rules

## "" when the arguments of a reload request are usable, otherwise a reason
## code. Types first, so wrongly typed input never reaches a conversion.
static func validate_reload_request(request_id: Variant, item_instance_id: Variant) -> String:
	if typeof(request_id) != TYPE_INT or typeof(item_instance_id) != TYPE_STRING:
		return IntentValidator.REASON_BAD_TYPE
	if int(request_id) < 0:
		return IntentValidator.REASON_BAD_SEQUENCE
	if str(item_instance_id).length() > IntentValidator.ENTITY_ID_MAX_LENGTH:
		return IntentValidator.REASON_BAD_ITEM_ID
	return ""


static func validate_fit_request(request_id: Variant, item_instance_id: Variant, firearm_item_id: Variant) -> String:
	var reason: String = validate_reload_request(request_id, item_instance_id)
	return reason if not reason.is_empty() else validate_reload_request(request_id, firearm_item_id)


static func validate_aim_request(request_id: Variant, aiming: Variant, item_instance_id: Variant) -> String:
	return IntentValidator.REASON_BAD_TYPE if typeof(aiming) != TYPE_BOOL else validate_reload_request(request_id, item_instance_id)


static func validate_fire_request(request_id: Variant, aim_yaw: Variant, item_instance_id: Variant, max_abs_aim_yaw: float) -> String:
	if typeof(aim_yaw) != TYPE_FLOAT or typeof(request_id) != TYPE_INT or typeof(item_instance_id) != TYPE_STRING:
		return IntentValidator.REASON_BAD_TYPE
	if int(request_id) < 0:
		return IntentValidator.REASON_BAD_SEQUENCE
	if not MeleeHitRules.is_valid_aim_yaw(float(aim_yaw), max_abs_aim_yaw):
		return FirearmService.REASON_BAD_AIM_YAW
	return validate_reload_request(request_id, item_instance_id)


## Public (broadcast) form of a FirearmService event, or {} for an event
## type this module does not replicate. Only the listed fields are copied,
## so a field added to the server event (the item id, the rounds left) is
## never sent by accident.
static func to_public_event(server_event: Dictionary, sequence: int, include_damage: bool) -> Dictionary:
	var event_type: String = str(server_event.get("event_type", ""))
	var is_shot: bool = event_type == FirearmService.EVENT_SHOT
	if not is_shot and not ClientFirearmState.HANDLING_EVENT_TYPES.has(event_type):
		return {}
	var public: Dictionary = {
		ClientFirearmState.KEY_SEQUENCE: sequence,
		ClientFirearmState.KEY_EVENT_TYPE: event_type,
		ClientFirearmState.KEY_ATTACKER_ID: str(server_event.get("attacker_id", "")),
		ClientFirearmState.KEY_FIREARM_ID: str(server_event.get("firearm_id", "")),
		ClientFirearmState.KEY_POSITION: _vector(server_event.get("position", null), 3),
		ClientFirearmState.KEY_WORLD_TIME: _number(server_event.get("world_time", null)),
	}
	# Whether the gun is empty, which everybody sees, not how many are left.
	if is_shot or event_type in [FirearmService.EVENT_RELOAD_STARTED, FirearmService.EVENT_RELOAD_CANCELLED, FirearmService.EVENT_AIMED]:
		public[ClientFirearmState.KEY_EMPTIED] = int(server_event.get("rounds_left" if is_shot else "loaded_rounds", 1)) == 0
	var attachments: Variant = server_event.get("attachments", null)
	if typeof(attachments) == TYPE_ARRAY and not (attachments as Array).is_empty():
		public[ClientFirearmState.KEY_ATTACHMENTS] = (attachments as Array).duplicate()
	if not is_shot:
		public[ClientFirearmState.KEY_DURATION] = _number(server_event.get("duration_sec", null))
		if server_event.has("rounds"):
			public[ClientFirearmState.KEY_ROUNDS] = int(server_event["rounds"])
		if server_event.has("attachment_id"):
			public[ClientFirearmState.KEY_ATTACHMENT_ID] = str(server_event["attachment_id"])
		return public
	public[ClientFirearmState.KEY_AIM_YAW] = _number(server_event.get("aim_yaw", null))
	var pellets: Array = []
	var rows: Variant = server_event.get("pellets", null)
	for row: Variant in (rows as Array) if typeof(rows) == TYPE_ARRAY else []:
		var pellet: Dictionary = row if typeof(row) == TYPE_DICTIONARY else {}
		var end: Vector3 = _vector(pellet.get("end", null), 2)
		var entry: Dictionary = {
			ClientFirearmState.PELLET_END: Vector2(end.x, end.y),
			ClientFirearmState.PELLET_TARGET_ID: str(pellet.get("target_id", "")),
			ClientFirearmState.PELLET_TARGET_DIED: pellet.get("target_died", false) == true,
		}
		if include_damage:
			entry[ClientFirearmState.PELLET_DAMAGE] = _number(pellet.get("damage", null))
		pellets.append(entry)
	public[ClientFirearmState.KEY_PELLETS] = pellets
	return public


## int/float as float; anything else NAN (fails the event validation).
static func _number(value: Variant) -> float:
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	return NAN


## An array of `size` (2 or 3) numbers as a Vector3 (z = 0 for 2); anything
## else a non-finite vector.
static func _vector(value: Variant, size: int) -> Vector3:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != size:
		return Vector3(NAN, NAN, NAN)
	var parts: Array = value
	return Vector3(_number(parts[0]), _number(parts[1]), _number(parts[2]) if size > 2 else 0.0)


# ------------------------------------------------------------ NetModule hooks

func on_server_started(world: ServerWorld) -> void:
	_world = world
	_firearms = world.get_system(FirearmService.SYSTEM_ID) as FirearmService
	_fire_limiter = RateLimiter.new(_settings.fire_intent_rate_per_sec, _settings.fire_intent_burst)
	_reload_limiter = RateLimiter.new(_settings.reload_intent_rate_per_sec, _settings.reload_intent_burst)
	if _firearms == null:
		GameLogger.warning("net", "firearm system not registered, fire requests will be refused", {"world_id": world.world_id, "module": MODULE_NAME, "operation": "on_server_started"})


func on_player_left(peer_id: int, _player_id: String) -> void:
	if _fire_limiter != null:
		_fire_limiter.forget(peer_id)
		_reload_limiter.forget(peer_id)


## Server: forwards the firearm events of this tick to the peers they are for.
func server_physics(_delta: float) -> void:
	if network == null or not network.is_server() or _firearms == null:
		return
	var drained: Array[Dictionary] = _firearms.drain_events()
	if drained.is_empty():
		return
	var batch: Array = []
	for server_event: Dictionary in drained:
		var public: Dictionary = to_public_event(server_event, events.last_sequence + 1, _settings.broadcast_damage_numbers)
		# The server holds its own output to the rule its clients apply.
		var reason: String = ClientFirearmState.REASON_UNKNOWN_EVENT if public.is_empty() else events.apply_event(public)
		if not reason.is_empty():
			GameLogger.error("net", "firearm event not replicated", {"event_type": str(server_event.get("event_type", "")), "reason": reason, "module": MODULE_NAME, "operation": "broadcast_events"})
			continue
		batch.append(public)
	_broadcast(batch)


func build_join_fragment(_player_id: String) -> Dictionary:
	return {FRAGMENT_LAST_SEQUENCE: events.last_sequence}


func apply_join_fragment(fragment: Dictionary) -> void:
	var baseline: Variant = fragment.get(FRAGMENT_LAST_SEQUENCE, ClientFirearmState.NO_SEQUENCE)
	events.reset(int(baseline) if typeof(baseline) == TYPE_INT else ClientFirearmState.NO_SEQUENCE)
	_last_request_id = NO_REQUEST


# ------------------------------------------------------------ server side

@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_fire(request_id: Variant, aim_yaw: Variant, item_instance_id: Variant) -> void:
	var player_id: String = _begin(INTENT_FIRE, request_id, validate_fire_request(request_id, aim_yaw, item_instance_id, _max_abs_aim_yaw), _fire_limiter)
	if not player_id.is_empty():
		_finish(INTENT_FIRE, int(request_id), _firearms.request_fire(_world, player_id, float(aim_yaw), str(item_instance_id)))


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_reload(request_id: Variant, item_instance_id: Variant) -> void:
	var player_id: String = _begin(INTENT_RELOAD, request_id, validate_reload_request(request_id, item_instance_id), _reload_limiter)
	if not player_id.is_empty():
		_finish(INTENT_RELOAD, int(request_id), _firearms.request_reload(_world, player_id, str(item_instance_id)))


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_fit(request_id: Variant, item_instance_id: Variant, firearm_item_id: Variant) -> void:
	var player_id: String = _begin(INTENT_FIT, request_id, validate_fit_request(request_id, item_instance_id, firearm_item_id), _reload_limiter)
	if not player_id.is_empty():
		_finish(INTENT_FIT, int(request_id), _firearms.request_fit(_world, player_id, str(item_instance_id), str(firearm_item_id)))


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_aim(request_id: Variant, aiming: Variant, item_instance_id: Variant) -> void:
	var player_id: String = _begin(INTENT_AIM, request_id, validate_aim_request(request_id, aiming, item_instance_id), _fire_limiter)
	if not player_id.is_empty():
		_finish(INTENT_AIM, int(request_id), _firearms.request_aim(_world, player_id, bool(aiming), str(item_instance_id)))


## The checks every request passes before the rules: returns the player of
## the sending peer, or "" when the request was refused (and answered).
func _begin(intent: String, request_id: Variant, argument_error: String, limiter: RateLimiter) -> String:
	if network == null or not network.is_server():
		return ""
	var peer_id: int = multiplayer.get_remote_sender_id()
	# The shooter is whoever owns the sending peer, never an argument.
	var player_id: String = network.sender_player_id()
	if player_id.is_empty():
		network.reject_intent(peer_id, intent, NetworkService.NOT_JOINED)
		return ""
	var reason: String = argument_error
	if reason.is_empty() and not limiter.allow(peer_id, Time.get_ticks_msec()):
		reason = NetworkService.RATE_LIMITED
	if reason.is_empty() and _firearms == null:
		reason = FirearmService.REASON_UNAVAILABLE
	if reason.is_empty():
		return player_id
	network.reject_intent(peer_id, intent, reason, player_id)
	if typeof(request_id) == TYPE_INT and int(request_id) >= 0:
		_send_result(intent, peer_id, int(request_id), false, reason)
	return ""


func _finish(intent: String, request_id: int, result: ActionResult) -> void:
	var peer_id: int = multiplayer.get_remote_sender_id()
	if not result.ok:
		# Cooldown, empty magazine: normal play, counted but not logged here.
		network.count_rejection(result.reason)
	_send_result(intent, peer_id, request_id, result.ok, result.reason)


func _send_result(intent: String, peer_id: int, request_id: int, ok: bool, reason: String) -> void:
	if not network.can_send_to(peer_id):
		return
	match intent:
		INTENT_FIRE:
			_rpc_fire_result.rpc_id(peer_id, request_id, ok, reason)
		INTENT_RELOAD:
			_rpc_reload_result.rpc_id(peer_id, request_id, ok, reason)
		INTENT_FIT:
			_rpc_fit_result.rpc_id(peer_id, request_id, ok, reason)


## Sends every joined peer the events of `batch` that are for it, in order,
## split into messages of at most `max_events_per_message` events.
func _broadcast(batch: Array) -> void:
	if batch.is_empty():
		return
	var per_message: int = clampi(_settings.max_events_per_message, 1, MAX_EVENTS_PER_MESSAGE)
	var zombie_net: ZombieNetModule = network.get_module(ZombieNetModule.MODULE_NAME) as ZombieNetModule
	var npc_net: NpcNetModule = network.get_module(NpcNetModule.MODULE_NAME) as NpcNetModule
	for peer_id: int in network.joined_peers():
		if not network.can_send_to(peer_id):
			continue
		var own: Array = []
		for event: Dictionary in batch:
			if _is_for(peer_id, event, zombie_net, npc_net):
				own.append(event)
		var offset: int = 0
		while offset < own.size():
			var message: Array = own.slice(offset, offset + per_message)
			offset += message.size()
			_rpc_firearm_events.rpc_id(peer_id, message)


## Who is sent a firearm event:
##   - the player it is about, always. Should it not have been told about a
##     zombie its shot hit, it is told first (ZombieNetModule.ensure_known);
##   - the peers that are told about the cell that player stands in, so a
##     shot that hit nothing is seen too;
##   - for a shot, the peers that were told about a zombie or an NPC it hit.
## The payload is the same for everybody: it may name targets a peer does
## not know (ClientFirearmState).
func _is_for(peer_id: int, event: Dictionary, zombie_net: ZombieNetModule, npc_net: NpcNetModule) -> bool:
	var own: bool = network.player_of_peer(peer_id) == str(event[ClientFirearmState.KEY_ATTACKER_ID])
	var knows_target: bool = false
	for pellet: Dictionary in event.get(ClientFirearmState.KEY_PELLETS, []) as Array:
		var target_id: String = str(pellet[ClientFirearmState.PELLET_TARGET_ID])
		if target_id.is_empty():
			continue
		if NpcState.is_valid_npc_id(target_id):
			knows_target = knows_target or (npc_net != null and npc_net.knows_npc(peer_id, target_id))
		elif zombie_net != null:
			if own:
				zombie_net.ensure_known(peer_id, target_id)
			knows_target = knows_target or zombie_net.knows_zombie(peer_id, target_id)
	return own or knows_target or network.is_cell_of_interest(peer_id, _world.cell_id_at(event[ClientFirearmState.KEY_POSITION] as Vector3))


# ------------------------------------------------------------ client side

## Asks the server for one shot aimed at `aim_yaw` (radians, yaw 0 = -Z)
## with the carried gun `item_instance_id` ("" = the first one). Returns the
## request id `fire_result` will carry, or NO_REQUEST when nothing was sent.
func request_fire(aim_yaw: float, item_instance_id: String = "") -> int:
	if network == null or not network.is_client() or network.client_state.local_player_id.is_empty():
		return NO_REQUEST
	_last_request_id += 1
	send_raw_fire_request(_last_request_id, aim_yaw, item_instance_id)
	return _last_request_id


## Asks the server to reload the carried gun `item_instance_id` ("" = the
## first one). Returns the request id `reload_result` will carry.
func request_reload(item_instance_id: String = "") -> int:
	if network == null or not network.is_client() or network.client_state.local_player_id.is_empty():
		return NO_REQUEST
	_last_request_id += 1
	send_raw_reload_request(_last_request_id, item_instance_id)
	return _last_request_id


## Asks the server to put the carried attachment `item_instance_id` on the gun
## `firearm_item_id` ("" = the first that takes it), or to take the last one off
## the gun `item_instance_id`. Returns the request id `fit_result` will carry.
func request_fit(item_instance_id: String, firearm_item_id: String = "") -> int:
	if network == null or not network.is_client() or network.client_state.local_player_id.is_empty():
		return NO_REQUEST
	_last_request_id += 1
	_rpc_request_fit.rpc_id(NetworkService.SERVER_PEER_ID, _last_request_id, item_instance_id, firearm_item_id)
	return _last_request_id


## Tells the server that the local player raises a gun or lowers it.
func request_aim(aiming: bool, item_instance_id: String = "") -> void:
	if network == null or not network.is_client() or network.client_state.local_player_id.is_empty():
		return
	_last_request_id += 1
	_rpc_request_aim.rpc_id(NetworkService.SERVER_PEER_ID, _last_request_id, aiming, item_instance_id)


## Send arbitrary requests without any client-side check (tests: malformed
## or premature input through the real RPC path).
func send_raw_fire_request(request_id: Variant, aim_yaw: Variant, item_instance_id: Variant) -> void:
	if network != null and network.is_client():
		_rpc_request_fire.rpc_id(NetworkService.SERVER_PEER_ID, request_id, aim_yaw, item_instance_id)


func send_raw_reload_request(request_id: Variant, item_instance_id: Variant) -> void:
	if network != null and network.is_client():
		_rpc_request_reload.rpc_id(NetworkService.SERVER_PEER_ID, request_id, item_instance_id)


## Copies of the newest firearm events, oldest first.
func recent_events() -> Array[Dictionary]:
	return events.recent_events()


func last_event_sequence() -> int:
	return events.last_sequence


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_fire_result(request_id: Variant, ok: Variant, reason: Variant) -> void:
	if _is_result(request_id, ok, reason):
		fire_result.emit(int(request_id), bool(ok), str(reason))


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_reload_result(request_id: Variant, ok: Variant, reason: Variant) -> void:
	if _is_result(request_id, ok, reason):
		reload_result.emit(int(request_id), bool(ok), str(reason))


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_fit_result(request_id: Variant, ok: Variant, reason: Variant) -> void:
	if _is_result(request_id, ok, reason):
		fit_result.emit(int(request_id), bool(ok), str(reason))


## True for a result from the server whose `reason` is "" exactly when ok.
func _is_result(request_id: Variant, ok: Variant, reason: Variant) -> bool:
	if network == null or not network.is_from_server():
		return false
	if typeof(request_id) != TYPE_INT or typeof(ok) != TYPE_BOOL or typeof(reason) != TYPE_STRING:
		return false
	return int(request_id) >= 0 and str(reason).length() <= REASON_MAX_LENGTH and bool(ok) == str(reason).is_empty()


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_firearm_events(payload: Variant) -> void:
	if network == null or not network.is_from_server():
		return
	if typeof(payload) != TYPE_ARRAY or (payload as Array).size() > MAX_EVENTS_PER_MESSAGE:
		_reject_payload(ClientFirearmState.REASON_BAD_EVENT)
		return
	for entry: Variant in payload as Array:
		var reason: String = events.apply_event(entry)
		if not reason.is_empty():
			_reject_payload(reason)
			continue
		firearm_event.emit(events.last_event())


func _reject_payload(reason: String) -> void:
	rejected_event_count += 1
	GameLogger.warning("net", "firearm event payload dropped", {"reason": reason, "module": MODULE_NAME, "operation": "apply_events"})
