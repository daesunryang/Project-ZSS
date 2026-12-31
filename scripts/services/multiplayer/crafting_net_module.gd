class_name CraftingNetModule
extends NetModule
## The intents to make or repair something and to stop, and who is making
## what (F-8, F-10, docs/09 §14.33). Network only: every rule is in CraftingService.
##
## RPC table (channel 0 = reliable ordered):
##   client -> server  _rpc_request_start(request_id:int, recipe_id:String,
##                     item_id:String, "" = nothing is repaired)
##   client -> server  _rpc_request_stop(request_id:int)
##   server -> owner   _rpc_result(request_id:int, ok:bool, reason:String)
##   server -> clients _rpc_rows(rows:Array of CraftingService rows)
##
## A request names a recipe and the item it repairs; the server finds the
## fire and the materials. Server checks, in order: joined (`not_joined`), argument
## types (`bad_type`), request id >= 0 (`bad_sequence`), request rate
## (`rate_limited`), then CraftingService. Every refusal is counted and
## changes nothing; `reason` is "" exactly when ok.
##
## Everybody can see somebody work (docs/00 ADR-009), so every joined peer
## gets every row and a joining peer the works that go on. The items a work
## takes and gives reach the owner through InventoryNet.

## Client: the answer to one of this client's own requests.
signal craft_result(request_id: int, ok: bool, reason: String)

const MODULE_NAME: String = "CraftingNet"
const INTENT_START: String = "craft_start"
const INTENT_STOP: String = "craft_stop"
## Returned by the request functions when nothing was sent.
const NO_REQUEST: int = 0
## Requests a peer may send. PROVISIONAL (docs/15 §56).
const RATE_PER_SEC: float = 5.0
const BURST: int = 5

var client_state: ClientCraftingState = ClientCraftingState.new()
## Client: results from the server that failed validation.
var rejected_payload_count: int = 0

var _world: ServerWorld = null
var _crafting: CraftingService = null
var _limiter: RateLimiter = null
var _last_request_id: int = NO_REQUEST


func _init() -> void:
	name = MODULE_NAME


# ------------------------------------------------------------ NetModule hooks

func on_server_started(world: ServerWorld) -> void:
	_world = world
	_crafting = world.get_system(CraftingService.SYSTEM_ID) as CraftingService
	_limiter = RateLimiter.new(RATE_PER_SEC, BURST)


func on_player_left(peer_id: int, _player_id: String) -> void:
	if _limiter != null:
		_limiter.forget(peer_id)


func build_join_fragment(_player_id: String) -> Dictionary:
	return {"schema_version": ClientCraftingState.SCHEMA_VERSION, "players": _crafting.rows()} if _crafting != null else {}


func apply_join_fragment(fragment: Dictionary) -> void:
	_last_request_id = NO_REQUEST
	client_state.apply_join(fragment)


func server_physics(_delta: float) -> void:
	if _crafting != null:
		_send_rows(_crafting.drain_events())


# ------------------------------------------------------------ server side

@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_start(request_id: Variant, recipe_id: Variant, item_id: Variant) -> void:
	if _is_accepted(INTENT_START, request_id, typeof(recipe_id) == TYPE_STRING and typeof(item_id) == TYPE_STRING):
		_answer(int(request_id), _crafting.try_start(_world, network.sender_player_id(), str(recipe_id), str(item_id)))


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_stop(request_id: Variant) -> void:
	if _is_accepted(INTENT_STOP, request_id, true):
		_answer(int(request_id), _crafting.try_stop(_world, network.sender_player_id()))


## The checks both requests share; a refused one is answered here. The actor
## is whoever owns the sending peer, never an argument.
func _is_accepted(intent: String, request_id: Variant, types_ok: bool) -> bool:
	if network == null or not network.is_server() or _crafting == null:
		return false
	var peer_id: int = multiplayer.get_remote_sender_id()
	var player_id: String = network.sender_player_id()
	var reason: String = ""
	if player_id.is_empty():
		network.reject_intent(peer_id, intent, NetworkService.NOT_JOINED)
		return false
	if typeof(request_id) != TYPE_INT or not types_ok:
		reason = IntentValidator.REASON_BAD_TYPE
	elif int(request_id) < 0:
		reason = IntentValidator.REASON_BAD_SEQUENCE
	elif not _limiter.allow(peer_id, Time.get_ticks_msec()):
		reason = NetworkService.RATE_LIMITED
	if reason.is_empty():
		return true
	network.reject_intent(peer_id, intent, reason, player_id)
	if typeof(request_id) == TYPE_INT and int(request_id) >= 0:
		_send_result(peer_id, int(request_id), reason)
	return false


## Refusals by game state are normal play: counted, not logged as warnings.
## An accepted request is told to everybody before the requester gets its
## answer (same ordered channel).
func _answer(request_id: int, result: ActionResult) -> void:
	if result.ok:
		_send_rows(_crafting.drain_events())
	else:
		network.count_rejection(result.reason)
	_send_result(multiplayer.get_remote_sender_id(), request_id, result.reason)


func _send_result(peer_id: int, request_id: int, reason: String) -> void:
	if network.can_send_to(peer_id):
		_rpc_result.rpc_id(peer_id, request_id, reason.is_empty(), reason)


func _send_rows(rows: Array[Dictionary]) -> void:
	if rows.is_empty():
		return
	for peer_id: int in network.joined_peers():
		if network.can_send_to(peer_id):
			_rpc_rows.rpc_id(peer_id, rows)


# ------------------------------------------------------------ client side

## Asks the server to make something, or to repair `item_id`. Returns the request id `craft_result`
## will carry, or NO_REQUEST when nothing was sent (not a joined client).
func request_start(recipe_id: String, item_id: String = "") -> int:
	if not _can_ask():
		return NO_REQUEST
	_last_request_id += 1
	send_raw_start(_last_request_id, recipe_id, item_id)
	return _last_request_id


## Asks the server to stop this player's work.
func request_stop() -> int:
	if not _can_ask():
		return NO_REQUEST
	_last_request_id += 1
	_rpc_request_stop.rpc_id(NetworkService.SERVER_PEER_ID, _last_request_id)
	return _last_request_id


## Sends any arguments without a client-side check (tests: malformed input
## through the real RPC path).
func send_raw_start(request_id: Variant, recipe_id: Variant, item_id: Variant = "") -> void:
	if network != null and network.is_client():
		_rpc_request_start.rpc_id(NetworkService.SERVER_PEER_ID, request_id, recipe_id, item_id)


func _can_ask() -> bool:
	return network != null and network.is_client() and not network.client_state.local_player_id.is_empty()


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_result(request_id: Variant, ok: Variant, reason: Variant) -> void:
	if network == null or not network.is_from_server():
		return
	if typeof(request_id) != TYPE_INT or typeof(ok) != TYPE_BOOL or typeof(reason) != TYPE_STRING or str(reason).length() > ClientCraftingState.TEXT_MAX_LENGTH or bool(ok) != str(reason).is_empty():
		rejected_payload_count += 1
		GameLogger.warning("crafting_net", "crafting result dropped", {"module": MODULE_NAME, "operation": "apply_payload"})
		return
	craft_result.emit(int(request_id), bool(ok), str(reason))


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_rows(rows: Variant) -> void:
	if network != null and network.is_from_server() and typeof(rows) == TYPE_ARRAY:
		client_state.apply_rows(rows as Array)
