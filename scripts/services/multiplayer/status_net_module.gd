class_name StatusNetModule
extends NetModule
## Status indicator replication (docs/02 "상태 지표"). Network only: every
## rule is in StatusService.
##
## RPC table (channel 0 = reliable ordered):
##   server -> owner   _rpc_status_snapshot(snapshot:Dictionary)   reliable, ch0
##
## Replication: a player's indicators are owner-only (nobody else is told
## them), and the owner is told LEVELS only: the values behind them
## (fear 37.5, ...) never leave the server. The owner gets its levels in the
## join snapshot ("StatusNet" fragment) and again whenever a level changed
## (also when its character died or a new one started) or its player
## entered the world. Snapshot = {"schema_version": 1, "levels":
## StatusService.levels_of(player)} = {status id: 1..3} for every indicator
## that is not OK. No client -> server RPC: a client never sends a status.
##
## Client surface (presentation): the mirror `client_state`. No authority.

const MODULE_NAME: String = "StatusNet"
const SCHEMA_VERSION: int = ClientStatusState.SCHEMA_VERSION

var client_state: ClientStatusState = ClientStatusState.new()

# --- server state ---
var _status: StatusService = null


func _init() -> void:
	name = MODULE_NAME


# ------------------------------------------------------------ NetModule hooks

func on_server_started(world: ServerWorld) -> void:
	_status = world.get_system(StatusService.SYSTEM_ID) as StatusService


func on_player_joined(peer_id: int, player_id: String) -> void:
	_send_snapshot(peer_id, player_id)


func build_join_fragment(player_id: String) -> Dictionary:
	if _status == null:
		return {}
	return make_snapshot(player_id)


func apply_join_fragment(fragment: Dictionary) -> void:
	if fragment.is_empty():
		client_state.clear()
		return
	client_state.apply_snapshot(fragment)


func server_physics(_delta: float) -> void:
	if _status == null:
		return
	for player_id: String in _status.drain_changed_players():
		var peer_id: int = network.peer_of_player(player_id)
		if peer_id != 0:
			_send_snapshot(peer_id, player_id)


## The owner snapshot of one player (server).
func make_snapshot(player_id: String) -> Dictionary:
	var levels: Dictionary = {}
	if _status != null:
		levels = _status.levels_of(player_id)
	return {"schema_version": SCHEMA_VERSION, ClientStatusState.KEY_LEVELS: levels}


# ------------------------------------------------------------ server side

func _send_snapshot(peer_id: int, player_id: String) -> void:
	if _status == null or not network.can_send_to(peer_id):
		return
	_rpc_status_snapshot.rpc_id(peer_id, make_snapshot(player_id))


# ------------------------------------------------------------ client side

@rpc("authority", "call_remote", "reliable", 0)
func _rpc_status_snapshot(snapshot: Variant) -> void:
	if network == null or not network.is_from_server():
		return
	if typeof(snapshot) != TYPE_DICTIONARY:
		client_state.rejected_count += 1
		return
	client_state.apply_snapshot(snapshot as Dictionary)
