class_name GrenadeNetModule
extends NetModule
## Throw intents and grenade event replication (docs/09 §14.32). Network
## only: every rule is in GrenadeService.
##
## RPC table (channel 0 = reliable ordered):
##   client -> server  _rpc_request_throw(request_id:int, aim_yaw:float, distance_m:float, item_instance_id:String)
##   server -> owner   _rpc_throw_result(request_id:int, ok:bool, reason:String)
##   server -> clients _rpc_grenade_event(event:Dictionary)
##
## A request is an intent: the thrower is the player of the sending peer, and
## where the grenade lands and whom it hurts is the server's. Checks, in
## order: joined (`not_joined`), argument types (`bad_type`), request id >= 0
## (`bad_sequence`), aim and distance, item id length (`bad_item_id`), request
## rate (`rate_limited`), then GrenadeService's own rules. Every refusal is
## counted and changes nothing. `reason` is "" exactly when ok.
##
## Every server tick this module empties GrenadeService.drain_events() (it is
## the only consumer) and sends each event, in server order, to the thrower
## and to the peers that are told about the cell it was thrown from or the
## cell it lies in. Whoever comes later is not told about a burning fuse.
## A public event has exactly these keys:
##   event_type: String   grenade_thrown / grenade_exploded
##   attacker_id: String  player id of the thrower
##   position: Vector3    where it was thrown from (server position, feet)
##   landing: Vector3     where it lies and blows up
##   fuse_sec: float      from the throw to the blast

signal throw_result(request_id: int, ok: bool, reason: String)
## Client: one checked grenade event, in server order.
signal grenade_event(event: Dictionary)

const MODULE_NAME: String = "GrenadeNet"
const INTENT_THROW: String = "grenade_throw"
const NO_REQUEST: int = 0
const REASON_MAX_LENGTH: int = 64
const EVENT_TYPES: PackedStringArray = [GrenadeService.EVENT_THROWN, GrenadeService.EVENT_EXPLODED]
const KEY_EVENT_TYPE: String = "event_type"
const KEY_ATTACKER_ID: String = "attacker_id"
const KEY_POSITION: String = "position"
const KEY_LANDING: String = "landing"
const KEY_FUSE: String = "fuse_sec"
const EVENT_KEY_COUNT: int = 5

## Client: event payloads from the server that failed validation.
var rejected_event_count: int = 0

var _settings: GrenadeSettings
var _world: ServerWorld = null
var _grenades: GrenadeService = null
var _limiter: RateLimiter = null
var _last_request_id: int = NO_REQUEST


func _init(settings: GrenadeSettings) -> void:
	name = MODULE_NAME
	_settings = settings


# ------------------------------------------------------------ pure rules

## "" when the arguments of a request are usable, otherwise a reason code.
## Types first, so wrongly typed input never reaches a conversion.
static func validate_request(request_id: Variant, aim_yaw: Variant, distance_m: Variant, item_instance_id: Variant) -> String:
	if typeof(request_id) != TYPE_INT or typeof(aim_yaw) != TYPE_FLOAT or typeof(distance_m) != TYPE_FLOAT or typeof(item_instance_id) != TYPE_STRING:
		return IntentValidator.REASON_BAD_TYPE
	if int(request_id) < 0:
		return IntentValidator.REASON_BAD_SEQUENCE
	if not MeleeHitRules.is_valid_aim_yaw(float(aim_yaw), GrenadeService.MAX_ABS_AIM_YAW):
		return GrenadeService.REASON_BAD_AIM_YAW
	if not is_finite(float(distance_m)) or float(distance_m) < 0.0:
		return GrenadeService.REASON_BAD_DISTANCE
	if str(item_instance_id).length() > IntentValidator.ENTITY_ID_MAX_LENGTH:
		return IntentValidator.REASON_BAD_ITEM_ID
	return ""


## What the clients are told of a GrenadeService event.
static func to_public_event(server_event: Dictionary) -> Dictionary:
	var from: Array = server_event["position"]
	var at: Array = server_event["landing"]
	return {
		KEY_EVENT_TYPE: server_event["event_type"],
		KEY_ATTACKER_ID: server_event["attacker_id"],
		KEY_POSITION: Vector3(from[0], from[1], from[2]),
		KEY_LANDING: Vector3(at[0], at[1], at[2]),
		KEY_FUSE: server_event["fuse_sec"],
	}


static func is_event(payload: Variant) -> bool:
	if typeof(payload) != TYPE_DICTIONARY or (payload as Dictionary).size() != EVENT_KEY_COUNT:
		return false
	var event: Dictionary = payload
	var thrower: Variant = event.get(KEY_ATTACKER_ID)
	var fuse_sec: Variant = event.get(KEY_FUSE)
	if typeof(event.get(KEY_EVENT_TYPE)) != TYPE_STRING or not EVENT_TYPES.has(str(event[KEY_EVENT_TYPE])):
		return false
	if typeof(thrower) != TYPE_STRING or str(thrower).is_empty() or str(thrower).length() > IntentValidator.ENTITY_ID_MAX_LENGTH:
		return false
	for key: String in [KEY_POSITION, KEY_LANDING]:
		if typeof(event.get(key)) != TYPE_VECTOR3 or not (event[key] as Vector3).is_finite():
			return false
	return typeof(fuse_sec) == TYPE_FLOAT and is_finite(float(fuse_sec)) and float(fuse_sec) >= 0.0


# ------------------------------------------------------------ server side

func on_server_started(world: ServerWorld) -> void:
	_world = world
	_grenades = world.get_system(GrenadeService.SYSTEM_ID) as GrenadeService
	_limiter = RateLimiter.new(_settings.throw_intent_rate_per_sec, _settings.throw_intent_burst)
	if _grenades == null:
		GameLogger.warning("net", "grenade system not registered, throws will be refused", {"world_id": world.world_id, "module": MODULE_NAME, "operation": "on_server_started"})


func on_player_left(peer_id: int, _player_id: String) -> void:
	if _limiter != null:
		_limiter.forget(peer_id)


func server_physics(_delta: float) -> void:
	if network == null or not network.is_server() or _grenades == null:
		return
	for server_event: Dictionary in _grenades.drain_events():
		var event: Dictionary = to_public_event(server_event)
		var cells: PackedStringArray = [_world.cell_id_at(event[KEY_POSITION]), _world.cell_id_at(event[KEY_LANDING])]
		for peer_id: int in network.joined_peers():
			var told: bool = network.player_of_peer(peer_id) == str(event[KEY_ATTACKER_ID]) or network.is_cell_of_interest(peer_id, cells[0]) or network.is_cell_of_interest(peer_id, cells[1])
			if told and network.can_send_to(peer_id):
				_rpc_grenade_event.rpc_id(peer_id, event)


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_throw(request_id: Variant, aim_yaw: Variant, distance_m: Variant, item_instance_id: Variant) -> void:
	if network == null or not network.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	# The thrower is whoever owns the sending peer, never an argument.
	var player_id: String = network.sender_player_id()
	if player_id.is_empty():
		network.reject_intent(peer_id, INTENT_THROW, NetworkService.NOT_JOINED)
		return
	var reason: String = validate_request(request_id, aim_yaw, distance_m, item_instance_id)
	if reason.is_empty() and not _limiter.allow(peer_id, Time.get_ticks_msec()):
		reason = NetworkService.RATE_LIMITED
	if reason.is_empty() and _grenades == null:
		reason = GrenadeService.REASON_UNAVAILABLE
	if not reason.is_empty():
		network.reject_intent(peer_id, INTENT_THROW, reason, player_id)
	else:
		reason = _grenades.request_throw(_world, player_id, float(aim_yaw), float(distance_m), str(item_instance_id)).reason
		if not reason.is_empty():
			# No grenade left, the interval: normal play, counted but not logged here.
			network.count_rejection(reason)
	if typeof(request_id) == TYPE_INT and int(request_id) >= 0 and network.can_send_to(peer_id):
		_rpc_throw_result.rpc_id(peer_id, request_id, reason.is_empty(), reason)


# ------------------------------------------------------------ client side

## Asks the server to throw the carried grenade `item_instance_id` towards
## `aim_yaw` (radians, yaw 0 = -Z), `distance_m` far. Returns the request id
## `throw_result` will carry, or NO_REQUEST when nothing was sent.
func request_throw(aim_yaw: float, distance_m: float, item_instance_id: String) -> int:
	if network == null or not network.is_client() or network.client_state.local_player_id.is_empty():
		return NO_REQUEST
	_last_request_id += 1
	send_raw_request(_last_request_id, aim_yaw, distance_m, item_instance_id)
	return _last_request_id


## Sends arbitrary arguments without any client-side check (tests).
func send_raw_request(request_id: Variant, aim_yaw: Variant, distance_m: Variant, item_instance_id: Variant) -> void:
	if network != null and network.is_client():
		_rpc_request_throw.rpc_id(NetworkService.SERVER_PEER_ID, request_id, aim_yaw, distance_m, item_instance_id)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_throw_result(request_id: Variant, ok: Variant, reason: Variant) -> void:
	if network == null or not network.is_from_server():
		return
	if typeof(request_id) != TYPE_INT or typeof(ok) != TYPE_BOOL or typeof(reason) != TYPE_STRING:
		return
	if int(request_id) >= 0 and str(reason).length() <= REASON_MAX_LENGTH and bool(ok) == str(reason).is_empty():
		throw_result.emit(int(request_id), bool(ok), str(reason))


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_grenade_event(payload: Variant) -> void:
	if network == null or not network.is_from_server():
		return
	if not is_event(payload):
		rejected_event_count += 1
		GameLogger.warning("net", "grenade event payload dropped", {"module": MODULE_NAME, "operation": "apply_event"})
		return
	grenade_event.emit(payload)
