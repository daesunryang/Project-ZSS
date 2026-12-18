class_name CharacterNetModule
extends NetModule
## Character creation intent and replication of names and appearance
## (P2-T9, docs/00 ADR-015, docs/09 §14.24). Network only: every rule is in
## ServerWorld.create_character / CharacterRules / SurvivalService.
##
## RPC table (channel 0 = reliable ordered):
##   client -> server  _rpc_request_create_character(request_id:int, name:String, appearance:Dictionary, traits:Array[String], look:Variant)  reliable, ch0
##   server -> owner   _rpc_create_result(request_id:int, ok:bool, reason:String)                         reliable, ch0
##   server -> clients _rpc_character_rows(rows:Array[Dictionary])                                        reliable, ch0
##   server -> owner   _rpc_creation_state(can_create:bool, reason:String)                                reliable, ch0
##   client -> server  _rpc_request_wardrobe(request_id:int, action:String, target:String)                reliable, ch0
##   server -> owner   _rpc_wardrobe_result(request_id:int, ok:bool, reason:String)                       reliable, ch0
##   (protocol 32: the wardrobe intent also carries "trim" and "wash", target "", GroomingService;
##    a row with a look may carry "grooming", the visible wear steps, for every viewer)
##
## Request: "I want a character with this name, this appearance and these
## traits". There is no player argument: the actor is the player of the
## sending peer. `appearance` is {slot_id: option_id}; colours are palette
## ids, never RGB. `traits` is a list of trait ids (notes/skills-traits.md
## §5); the client sends ids only, never points or effects.
## Server checks, in order: joined (`not_joined`), argument types
## (`bad_type`), request id >= 0 (`bad_sequence`), size (`payload_too_large`:
## a name longer than the protocol limit, more entries than the protocol
## allows, an id longer than an id can be), request rate (`rate_limited`),
## then ServerWorld.create_character: the player's state (`character_alive`,
## `respawn_wait`), the name (`name_empty`, `name_too_short`, `name_too_long`,
## `name_bad_characters`, `name_banned`), the appearance
## (`appearance_too_large`, `unknown_appearance_slot`,
## `unknown_appearance_option`), the traits (`trait_too_many`,
## `trait_unknown`, `trait_duplicate`, `trait_conflict`,
## `trait_points_negative`) and `name_taken`. A trait list that is not an
## Array of Strings is `bad_type`; more ids than the protocol allows or an
## id longer than an id can be is `payload_too_large`. Every refusal is counted
## (NetworkService.rejected_intent_count) and changes nothing. The result
## goes to the requester only, for every request of a joined peer whose
## request id is usable (int >= 0); `reason` is "" exactly when ok.
##
## Replication (docs/00 ADR-009: a name and an appearance are what anybody
## looking at a character sees, so they are public):
##   - Every joined peer gets a row {player_id, name, appearance,
##     character_generation} for every player in the world: in the join
##     fragment, when a player enters the world, and when a player's next
##     character starts (created by request, or started by the server where
##     creation is not required: the module compares generations every
##     server tick). The generation is the real one for the owner
##     and 0 for everybody else unless
##     CharacterSettings.share_character_generation is on.
##   - Traits are owner-only: the row a peer gets of ITS OWN character
##     carries one more key, `traits` (Array of trait ids). The rows of
##     other players never have it, and a client refuses a foreign row that
##     does.
##   - A player without a character is not in the world and appears in no
##     row. A joined peer without a character still receives the rows of the
##     others.
##   - Each peer is told, for itself only, whether it may create a character
##     now (`_rpc_creation_state`), in the join fragment and whenever that
##     changes (checked every server tick: the wait after a death ends by
##     time).
##   - An accepted request is replicated before its result is sent (same
##     ordered channel): rows, then the requester's creation state, then the
##     result. The survival side of a new character after a death
##     ("player_respawned", alive again) follows with SurvivalNet's next tick.
##
## Detailed look (C plan 3C, protocol 30, PROVISIONAL): the request's 5th
## argument is null (a 13-slot request, as before) or a SurvivorLook
## document, shape-checked here (`bad_type`, `payload_too_large`) and
## checked by ServerWorld.create_character (SurvivorLook.REASON_*,
## `look_sex_mismatch`). A row carries "look" (the complete checked
## document) when the character has one that today's data accepts and whose
## sex is the appearance's; it is public like the appearance. A saved look
## today's data refuses is left in the save and not sent (the row is the
## 13-slot row). Rows are sent on the same events as before, never per tick.
##
## Wardrobe (C plan 3E-2, protocol 31, PROVISIONAL): "I want to wear this
## carried item" (action "wear", target = item_instance_id), "take off what
## I wear in this slot" ("take_off", target = an outfit slot) or "back to my
## starting outfit" ("restore_start", target ""). The actor is the sending
## peer's player, never an argument. Server checks: joined (not_joined),
## types (bad_type), request id >= 0 (bad_sequence), a known action and a
## target of a possible length (bad_action, payload_too_large), the rate
## (rate_limited, CharacterSettings.wardrobe_intent_*), then
## WardrobeService (ownership, slot, state, the jacket rule). A refusal is
## counted and changes nothing; the result goes to the requester only.
## Rows: every row carries the look to SHOW (WardrobeService.display_look):
## the starting look with what is worn on top. Only the owner's own row also
## carries "worn" {slot: item_instance_id}, and only while something is
## worn; nobody else learns which item instance is worn. A row is resent
## to everybody whenever what a player wears changes (WardrobeService
## worn_changed: a request, or an item that left the inventory by a drop,
## trade, container, use or the death drop), never per tick. Late joiners
## and reconnects get the current look in the join fragment.
##
## Saving: an accepted creation saves the world before the result is sent
## (CharacterSettings.save_after_create), an accepted wardrobe request too
## (save_after_wardrobe).
##
## Client surface (presentation): request_create_character(), the
## `create_result` signal, the mirror `client_state`, and set_auto_create()
## for clients that have no creation screen (headless, `--character-name=`).

## Client: answer to one of this client's own creation requests.
signal create_result(request_id: int, ok: bool, reason: String)
## Client: answer to one of this client's own wardrobe requests.
signal wardrobe_result(request_id: int, action: String, ok: bool, reason: String)

const MODULE_NAME: String = "CharacterNet"
## Join fragment format (same value as ClientCharacterState).
const SCHEMA_VERSION: int = 1
## Intent name in rejection logs.
const INTENT_CREATE: String = "create_character"
## Returned by request_create_character() when nothing was sent.
const NO_REQUEST: int = 0
## Longest reason code a client accepts.
const REASON_MAX_LENGTH: int = ClientCharacterState.REASON_MAX_LENGTH
## Protocol limit on the rows of one message (a server never has more
## players than this).
const MAX_ROWS_PER_MESSAGE: int = ClientCharacterState.MAX_ROWS_PER_MESSAGE
## The request is bigger than any valid request can be.
const REASON_PAYLOAD_TOO_LARGE: String = "payload_too_large"
## Save reason (logs only).
const SAVE_REASON_CREATE: String = "character_created"
const SAVE_REASON_WARDROBE: String = "wardrobe_changed"
const SAVE_REASON_GROOMING: String = "groomed"
## Wardrobe intent (C plan 3E-2): its name in rejection logs and its actions.
const INTENT_WARDROBE: String = "wardrobe"
const ACTION_WEAR: String = "wear"
const ACTION_TAKE_OFF: String = "take_off"
const ACTION_RESTORE_START: String = "restore_start"
## Grooming (C plan step 4, protocol 32) rides the same intent: trim hair
## and beard back, wash the soil off (target ""). GroomingService decides.
const ACTION_TRIM: String = GroomingService.ACTION_TRIM
const ACTION_WASH: String = GroomingService.ACTION_WASH
const WARDROBE_ACTIONS: PackedStringArray = [ACTION_WEAR, ACTION_TAKE_OFF, ACTION_RESTORE_START, ACTION_TRIM, ACTION_WASH]
## Actions that take no target.
const UNTARGETED_ACTIONS: PackedStringArray = [ACTION_RESTORE_START, ACTION_TRIM, ACTION_WASH]
const REASON_BAD_ACTION: String = "bad_action"

var client_state: ClientCharacterState
## Client: results from the server that failed validation.
var rejected_payload_count: int = 0

var _settings: CharacterSettings
var _catalog: AppearanceCatalog
var _trait_rules: TraitRules
# --- server state ---
var _world: ServerWorld = null
var _limiter: RateLimiter = null
var _wardrobe_limiter: RateLimiter = null
## The world's WardrobeService (null in a world without one: rows then show
## the starting look and wardrobe requests are refused as unknown_player).
var _wardrobe: WardrobeService = null
## The world's GroomingService (null: rows carry no wear and grooming
## requests are refused as unknown_player).
var _grooming: GroomingService = null
## player_id -> the creation block reason last sent to that player's peer.
var _sent_creation_reasons: Dictionary[String, String] = {}
## player_id -> the character generation of the row last sent to everybody.
var _sent_generations: Dictionary[String, int] = {}
# --- client state ---
var _last_request_id: int = NO_REQUEST
var _last_wardrobe_request_id: int = NO_REQUEST
## request id -> action of this client's wardrobe requests still unanswered.
var _wardrobe_pending: Dictionary[int, String] = {}
## Client without a creation screen: the character to create whenever the
## server allows it ("" = off). Such a character has no traits.
var _auto_name: String = ""
var _auto_appearance: Dictionary = {}
var _auto_look: Dictionary = {}
## Request id of the automatic request that is waiting for its answer.
var _auto_request_id: int = NO_REQUEST


func _init(settings: CharacterSettings, catalog: AppearanceCatalog, trait_rules: TraitRules = null) -> void:
	name = MODULE_NAME
	_settings = settings
	_catalog = catalog
	_trait_rules = trait_rules if trait_rules != null else TraitRules.new()
	client_state = ClientCharacterState.new(settings, catalog)
	client_state.creation_state_changed.connect(_on_creation_state_changed)


func _ready() -> void:
	if network != null and not network.player_left.is_connected(_on_network_player_left):
		network.player_left.connect(_on_network_player_left)


## The rules this module was built with (name rules, appearance data and
## trait data): the creation screen builds its widgets from them and checks
## what the player chose with them.
func character_rules() -> CharacterRules:
	return CharacterRules.new(_settings, _catalog, _trait_rules)


# ------------------------------------------------------------ pure rules

## "" when the arguments of a creation request are usable, otherwise a
## reason code. Types first, so wrongly typed input never reaches a
## conversion; then the sizes, so nothing huge reaches the rules. The name
## rules, the appearance ids and the trait rules are checked by
## ServerWorld.create_character.
static func validate_create_request(request_id: Variant, character_name: Variant, appearance: Variant, traits: Variant = [], look: Variant = null) -> String:
	if typeof(request_id) != TYPE_INT or typeof(character_name) != TYPE_STRING or typeof(appearance) != TYPE_DICTIONARY:
		return IntentValidator.REASON_BAD_TYPE
	if typeof(traits) != TYPE_ARRAY and typeof(traits) != TYPE_PACKED_STRING_ARRAY:
		return IntentValidator.REASON_BAD_TYPE
	if int(request_id) < 0:
		return IntentValidator.REASON_BAD_SEQUENCE
	var selection: Dictionary = appearance
	if (character_name as String).length() > CharacterNameRules.HARD_MAX_LENGTH or selection.size() > AppearanceCatalog.MAX_SLOTS:
		return REASON_PAYLOAD_TOO_LARGE
	for key: Variant in selection:
		var value: Variant = selection[key]
		if typeof(key) != TYPE_STRING or typeof(value) != TYPE_STRING:
			return IntentValidator.REASON_BAD_TYPE
		if (key as String).length() > AppearanceSlot.ID_MAX_LENGTH or (value as String).length() > AppearanceSlot.ID_MAX_LENGTH:
			return REASON_PAYLOAD_TOO_LARGE
	if traits.size() > TraitSettings.HARD_MAX_TRAITS:
		return REASON_PAYLOAD_TOO_LARGE
	for trait_id: Variant in traits:
		if typeof(trait_id) != TYPE_STRING:
			return IntentValidator.REASON_BAD_TYPE
		if (trait_id as String).length() > TraitDefinition.ID_MAX_LENGTH:
			return REASON_PAYLOAD_TOO_LARGE
	return _validate_look_shape(look)


## "" when the arguments of a wardrobe request are usable, otherwise a
## reason code. Ownership, slot names and state are WardrobeService's.
static func validate_wardrobe_request(request_id: Variant, action: Variant, target: Variant) -> String:
	if typeof(request_id) != TYPE_INT or typeof(action) != TYPE_STRING or typeof(target) != TYPE_STRING:
		return IntentValidator.REASON_BAD_TYPE
	if int(request_id) < 0:
		return IntentValidator.REASON_BAD_SEQUENCE
	if not WARDROBE_ACTIONS.has(action as String):
		return REASON_BAD_ACTION
	if (target as String).length() > WardrobeService.ITEM_ID_MAX_LENGTH:
		return REASON_PAYLOAD_TOO_LARGE
	if UNTARGETED_ACTIONS.has(action as String) and not (target as String).is_empty():
		return REASON_BAD_ACTION
	if not UNTARGETED_ACTIONS.has(action as String) and (target as String).is_empty():
		return REASON_BAD_ACTION
	return ""


## Wire shape of the optional look: null, or at most 3 entries whose "base"
## and "outfit" (when objects) hold at most CharacterProfile.LOOK_MAX_ENTRIES
## short ids. Content is SurvivorLook's check on the server.
static func _validate_look_shape(look: Variant) -> String:
	if look == null:
		return ""
	if typeof(look) != TYPE_DICTIONARY:
		return IntentValidator.REASON_BAD_TYPE
	if (look as Dictionary).size() > 3:
		return REASON_PAYLOAD_TOO_LARGE
	for key: Variant in (look as Dictionary):
		var value: Variant = (look as Dictionary)[key]
		if typeof(key) != TYPE_STRING:
			return IntentValidator.REASON_BAD_TYPE
		if (key as String).length() > AppearanceSlot.ID_MAX_LENGTH:
			return REASON_PAYLOAD_TOO_LARGE
		if typeof(value) == TYPE_STRING:
			if (value as String).length() > AppearanceSlot.ID_MAX_LENGTH:
				return REASON_PAYLOAD_TOO_LARGE
			continue
		if typeof(value) != TYPE_DICTIONARY:
			return IntentValidator.REASON_BAD_TYPE
		if (value as Dictionary).size() > CharacterProfile.LOOK_MAX_ENTRIES:
			return REASON_PAYLOAD_TOO_LARGE
		for entry: Variant in (value as Dictionary):
			var choice: Variant = (value as Dictionary)[entry]
			if typeof(entry) != TYPE_STRING or not (typeof(choice) in [TYPE_STRING, TYPE_INT, TYPE_FLOAT]):
				return IntentValidator.REASON_BAD_TYPE
			if (entry as String).length() > AppearanceSlot.ID_MAX_LENGTH or (typeof(choice) == TYPE_STRING and (choice as String).length() > AppearanceSlot.ID_MAX_LENGTH):
				return REASON_PAYLOAD_TOO_LARGE
	return ""


# ------------------------------------------------------------ NetModule hooks

func on_server_started(world: ServerWorld) -> void:
	_world = world
	_limiter = RateLimiter.new(_settings.create_intent_rate_per_sec, _settings.create_intent_burst)
	_wardrobe_limiter = RateLimiter.new(_settings.wardrobe_intent_rate_per_sec, _settings.wardrobe_intent_burst)
	_sent_creation_reasons.clear()
	_sent_generations.clear()
	_wardrobe = world.get_system(WardrobeService.SYSTEM_ID) as WardrobeService
	if _wardrobe != null and not _wardrobe.worn_changed.is_connected(_on_worn_changed):
		_wardrobe.worn_changed.connect(_on_worn_changed)
	_grooming = world.get_system(GroomingService.SYSTEM_ID) as GroomingService
	if _grooming != null and not _grooming.visible_changed.is_connected(_on_worn_changed):
		_grooming.visible_changed.connect(_on_worn_changed)


## A player is in the world now (joined with a character, or created its
## first one): everybody learns its name and appearance. The player's own
## peer is included: after a first creation it has not seen its row yet.
func on_player_joined(_peer_id: int, player_id: String) -> void:
	_send_row_to_everybody(player_id)


func on_player_left(peer_id: int, player_id: String) -> void:
	_sent_creation_reasons.erase(player_id)
	_sent_generations.erase(player_id)
	if _limiter != null:
		_limiter.forget(peer_id)
	if _wardrobe_limiter != null:
		_wardrobe_limiter.forget(peer_id)


func build_join_fragment(player_id: String) -> Dictionary:
	if _world == null:
		return {}
	var rows: Array[Dictionary] = []
	for online_id: String in _world.online_player_ids():
		var row: Dictionary = _make_row(online_id, player_id)
		if not row.is_empty():
			rows.append(row)
	var reason: String = _world.character_creation_block_reason(player_id)
	_sent_creation_reasons[player_id] = reason
	return {
		"schema_version": SCHEMA_VERSION,
		"characters": rows,
		"self": {ClientCharacterState.KEY_CAN_CREATE: reason.is_empty(), ClientCharacterState.KEY_REASON: reason},
	}


func apply_join_fragment(fragment: Dictionary) -> void:
	_last_request_id = NO_REQUEST
	_auto_request_id = NO_REQUEST
	_wardrobe_pending.clear()
	client_state.apply_join(network.client_state.local_player_id, fragment)


## Server: tells every peer whose creation state changed (a character died,
## the wait after a death ended, a character was created), and everybody
## about a character that started without a request (the next character of
## a dead player where creation is not required).
func server_physics(_delta: float) -> void:
	if _world == null:
		return
	for player_id: String in _world.online_player_ids():
		var state: PlayerState = _world.get_player(player_id)
		if state.has_character() and _sent_generations.get(player_id, 0) != state.character_generation:
			_send_row_to_everybody(player_id)
	for peer_id: int in network.joined_peers():
		_send_creation_state_if_changed(peer_id, network.player_of_peer(peer_id))


# ------------------------------------------------------------ server side

@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_create_character(request_id: Variant, character_name: Variant, appearance: Variant, traits: Variant, look: Variant) -> void:
	if network == null or not network.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	# The actor is whoever owns the sending peer, never an argument.
	var player_id: String = network.sender_player_id()
	if player_id.is_empty():
		network.reject_intent(peer_id, INTENT_CREATE, NetworkService.NOT_JOINED)
		return
	var reason: String = validate_create_request(request_id, character_name, appearance, traits, look)
	if not reason.is_empty():
		network.reject_intent(peer_id, INTENT_CREATE, reason, player_id)
		if typeof(request_id) == TYPE_INT and int(request_id) >= 0:
			_send_result(peer_id, int(request_id), false, reason)
		return
	if not _limiter.allow(peer_id, Time.get_ticks_msec()):
		network.reject_intent(peer_id, INTENT_CREATE, NetworkService.RATE_LIMITED, player_id)
		_send_result(peer_id, int(request_id), false, NetworkService.RATE_LIMITED)
		return
	var was_in_world: bool = _world.is_online(player_id)
	var result: ActionResult = _world.create_character(player_id, character_name, appearance, traits, look)
	if not result.ok:
		# Refusals by the rules are normal play (a name that is too short, a
		# request while the wait still runs): counted, not logged as warnings.
		network.count_rejection(result.reason)
		_send_result(peer_id, int(request_id), false, result.reason)
		return
	# Replicate first, so everybody learns the character before the requester
	# gets the answer (same ordered channel).
	if was_in_world:
		_send_row_to_everybody(player_id)
	else:
		# First character: the player enters the world. NetworkService tells
		# every peer and runs the module hooks (this module's on_player_joined
		# sends the row, SurvivalNet the public status).
		network.announce_player_entered(player_id)
	_send_creation_state_if_changed(peer_id, player_id)
	if _settings.save_after_create:
		network.persist(SAVE_REASON_CREATE)
	_send_result(peer_id, int(request_id), true, "")
	GameLogger.info("net", "character created", {"peer_id": peer_id, "player_id": player_id, "request_id": int(request_id), "character_generation": int(result.event.get("character_generation", 0)), "first_character": bool(result.event.get("first_character", false))})


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_wardrobe(request_id: Variant, action: Variant, target: Variant) -> void:
	if network == null or not network.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	# The actor is whoever owns the sending peer, never an argument.
	var player_id: String = network.sender_player_id()
	if player_id.is_empty():
		network.reject_intent(peer_id, INTENT_WARDROBE, NetworkService.NOT_JOINED)
		return
	var reason: String = validate_wardrobe_request(request_id, action, target)
	if not reason.is_empty():
		network.reject_intent(peer_id, INTENT_WARDROBE, reason, player_id)
		if typeof(request_id) == TYPE_INT and int(request_id) >= 0:
			_send_wardrobe_result(peer_id, int(request_id), false, reason)
		return
	if not _wardrobe_limiter.allow(peer_id, Time.get_ticks_msec()):
		network.reject_intent(peer_id, INTENT_WARDROBE, NetworkService.RATE_LIMITED, player_id)
		_send_wardrobe_result(peer_id, int(request_id), false, NetworkService.RATE_LIMITED)
		return
	var result: ActionResult
	if action == ACTION_TRIM or action == ACTION_WASH:
		if _grooming == null:
			result = ActionResult.failure(GroomingService.REASON_UNKNOWN_PLAYER)
		else:
			result = _grooming.try_trim(player_id) if action == ACTION_TRIM else _grooming.try_wash(player_id)
	elif _wardrobe == null:
		result = ActionResult.failure(WardrobeService.REASON_UNKNOWN_PLAYER)
	elif action == ACTION_WEAR:
		result = _wardrobe.try_wear(player_id, target)
	elif action == ACTION_TAKE_OFF:
		result = _wardrobe.try_take_off(player_id, target)
	else:
		result = _wardrobe.try_restore_start(player_id)
	if not result.ok:
		# Refusals by the rules are normal play: counted, not warnings.
		network.count_rejection(result.reason)
		_send_wardrobe_result(peer_id, int(request_id), false, result.reason)
		return
	# The rows went out on worn_changed already (same ordered channel), so
	# everybody sees the new look before the requester gets the answer.
	if _settings.save_after_wardrobe:
		network.persist(SAVE_REASON_GROOMING if action == ACTION_TRIM or action == ACTION_WASH else SAVE_REASON_WARDROBE)
	_send_wardrobe_result(peer_id, int(request_id), true, "")


## Row of `player_id` as `viewer_id` may see it ({} when that player has no
## character). The server holds its own output to the rule its clients apply.
func _make_row(player_id: String, viewer_id: String) -> Dictionary:
	var state: PlayerState = _world.get_player(player_id)
	if state == null or not state.has_character():
		return {}
	var shared: bool = viewer_id == player_id or _settings.share_character_generation
	var row: Dictionary = {
		ClientCharacterState.KEY_PLAYER_ID: player_id,
		ClientCharacterState.KEY_NAME: state.character.name,
		ClientCharacterState.KEY_APPEARANCE: state.character.appearance.duplicate(),
		ClientCharacterState.KEY_GENERATION: state.character_generation if shared else ClientCharacterState.GENERATION_NOT_SHARED,
	}
	var look: Dictionary = sendable_look(state.character)
	if not look.is_empty():
		# What is shown: the starting look with what is worn (3E-2).
		row[ClientCharacterState.KEY_LOOK] = _wardrobe.display_look(player_id) if _wardrobe != null else look
		# Visible wear steps only (step 4): everybody may see them.
		var wear: Dictionary = _grooming.visible_document(player_id) if _grooming != null else {}
		if not wear.is_empty():
			row[ClientCharacterState.KEY_GROOMING] = wear
	# Traits and worn item ids are owner-only: nobody else is told what a
	# character is made of or which item instances it wears.
	if viewer_id == player_id:
		row[ClientCharacterState.KEY_TRAITS] = Array(state.character.traits)
		var worn: Dictionary = _wardrobe.worn_items(player_id) if _wardrobe != null and not look.is_empty() else {}
		if not worn.is_empty():
			row[ClientCharacterState.KEY_WORN] = worn
	return row


## The look a row carries: the complete checked document, or {} when the
## character has none, or has one today's data refuses (kept in the save,
## not sent: the client shows the 13 slots).
static func sendable_look(profile: CharacterProfile) -> Dictionary:
	if profile == null or not profile.has_look():
		return {}
	var checked: ActionResult = SurvivorLook.check_document(profile.look)
	if not checked.ok or checked.event["look"][SurvivorLook.KEY_SEX] != profile.appearance.get("sex", ""):
		return {}
	return checked.event["look"]


func _send_row_to_everybody(player_id: String) -> void:
	if _world == null:
		return
	var state: PlayerState = _world.get_player(player_id)
	if state == null or not state.has_character():
		return
	_sent_generations[player_id] = state.character_generation
	for peer_id: int in network.joined_peers():
		if not network.can_send_to(peer_id):
			continue
		var row: Dictionary = _make_row(player_id, network.player_of_peer(peer_id))
		if not row.is_empty():
			_rpc_character_rows.rpc_id(peer_id, [row])


func _send_creation_state_if_changed(peer_id: int, player_id: String) -> void:
	if player_id.is_empty():
		return
	var reason: String = _world.character_creation_block_reason(player_id)
	if _sent_creation_reasons.get(player_id, null) == reason:
		return
	_sent_creation_reasons[player_id] = reason
	if network.can_send_to(peer_id):
		_rpc_creation_state.rpc_id(peer_id, reason.is_empty(), reason)


func _send_result(peer_id: int, request_id: int, ok: bool, reason: String) -> void:
	if network.can_send_to(peer_id):
		_rpc_create_result.rpc_id(peer_id, request_id, ok, reason)


func _send_wardrobe_result(peer_id: int, request_id: int, ok: bool, reason: String) -> void:
	if network.can_send_to(peer_id):
		_rpc_wardrobe_result.rpc_id(peer_id, request_id, ok, reason)


## WardrobeService.worn_changed and GroomingService.visible_changed:
## everybody sees the new look at once (an offline player's look does not
## change; its row waits for its next join).
func _on_worn_changed(player_id: String) -> void:
	if _world != null and _world.is_online(player_id):
		_send_row_to_everybody(player_id)


func _on_network_player_left(player_id: String) -> void:
	if network != null and network.is_client():
		client_state.remove_player(player_id)


# ------------------------------------------------------------ client side

## Asks the server to create the local player's character. Returns the
## request id the `create_result` signal will carry, or NO_REQUEST when
## nothing was sent (not a joined client). `traits` are the chosen trait
## ids (none by default). `look` is the detailed look (a SurvivorLook
## document, e.g. from SurvivorLook.from_values) or {} for a 13-slot
## request. Nothing is decided here.
func request_create_character(character_name: String, appearance: Dictionary, traits: PackedStringArray = PackedStringArray(), look: Dictionary = {}) -> int:
	if network == null or not network.is_client() or network.client_state.local_player_id.is_empty():
		return NO_REQUEST
	_last_request_id += 1
	send_raw_create_request(_last_request_id, character_name, appearance, Array(traits), look.duplicate(true) if not look.is_empty() else null)
	return _last_request_id


## Asks the server to put on a carried wearable item. Returns the request id
## `wardrobe_result` will carry, or NO_REQUEST when nothing was sent.
func request_wear(item_instance_id: String) -> int:
	return _request_wardrobe(ACTION_WEAR, item_instance_id)


## Asks the server to trim hair and beard back / wash the soil off.
func request_trim() -> int:
	return _request_wardrobe(ACTION_TRIM, "")


func request_wash() -> int:
	return _request_wardrobe(ACTION_WASH, "")


## Asks the server to take off what is worn in `slot` (an outfit slot).
func request_take_off(slot: String) -> int:
	return _request_wardrobe(ACTION_TAKE_OFF, slot)


## Asks the server to take everything off: the starting outfit shows again.
func request_restore_start() -> int:
	return _request_wardrobe(ACTION_RESTORE_START, "")


func _request_wardrobe(action: String, target: String) -> int:
	if network == null or not network.is_client() or network.client_state.local_player_id.is_empty():
		return NO_REQUEST
	_last_wardrobe_request_id += 1
	_wardrobe_pending[_last_wardrobe_request_id] = action
	send_raw_wardrobe_request(_last_wardrobe_request_id, action, target)
	return _last_wardrobe_request_id


## Sends an arbitrary wardrobe request without any client-side check (tests).
func send_raw_wardrobe_request(request_id: Variant, action: Variant, target: Variant) -> void:
	if network != null and network.is_client():
		_rpc_request_wardrobe.rpc_id(NetworkService.SERVER_PEER_ID, request_id, action, target)


## Sends an arbitrary request without any client-side check (tests:
## malformed or premature input through the real RPC path).
func send_raw_create_request(request_id: Variant, character_name: Variant, appearance: Variant, traits: Variant = [], look: Variant = null) -> void:
	if network != null and network.is_client():
		_rpc_request_create_character.rpc_id(NetworkService.SERVER_PEER_ID, request_id, character_name, appearance, traits, look)


## Client without a creation screen (headless clients, `--character-name=`):
## from now on this character is requested whenever the server says the
## local player may create one: after the join, and after every death once
## the wait is over. `appearance` may name only some slots (the rest is the
## default). A request the server refuses turns this off again (logged), so
## a bad name cannot become a request loop. Call before the client joins.
func set_auto_create(character_name: String, appearance: Dictionary = {}, look: Dictionary = {}) -> void:
	_auto_name = character_name
	_auto_appearance = appearance.duplicate()
	_auto_look = look.duplicate(true)
	_auto_request_id = NO_REQUEST
	if client_state.can_create_character():
		_send_auto_request()


## True while set_auto_create() is in effect.
func is_auto_create_enabled() -> bool:
	return not _auto_name.is_empty()


func _on_creation_state_changed(can_create: bool, _reason: String) -> void:
	if can_create and is_auto_create_enabled():
		_send_auto_request()


func _send_auto_request() -> void:
	if _auto_request_id != NO_REQUEST:
		return  # still waiting for the answer to the last one
	_auto_request_id = request_create_character(_auto_name, _auto_appearance, PackedStringArray(), _auto_look)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_create_result(request_id: Variant, ok: Variant, reason: Variant) -> void:
	if network == null or not network.is_from_server():
		return
	if typeof(request_id) != TYPE_INT or typeof(ok) != TYPE_BOOL or typeof(reason) != TYPE_STRING:
		_reject_result()
		return
	var reason_code: String = reason
	# "" exactly when the request was accepted.
	if int(request_id) < 0 or reason_code.length() > REASON_MAX_LENGTH or bool(ok) != reason_code.is_empty():
		_reject_result()
		return
	if int(request_id) == _auto_request_id:
		_auto_request_id = NO_REQUEST
		if bool(ok):
			GameLogger.info("character_net", "character created without a creation screen", {"player_id": network.client_state.local_player_id, "character_name": _auto_name})
		else:
			GameLogger.error("character_net", "automatic character creation refused; turned off", {"player_id": network.client_state.local_player_id, "reason": reason_code, "operation": "auto_create"})
			_auto_name = ""
	create_result.emit(int(request_id), bool(ok), reason_code)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_wardrobe_result(request_id: Variant, ok: Variant, reason: Variant) -> void:
	if network == null or not network.is_from_server():
		return
	if typeof(request_id) != TYPE_INT or typeof(ok) != TYPE_BOOL or typeof(reason) != TYPE_STRING:
		_reject_result()
		return
	var reason_code: String = reason
	if int(request_id) < 0 or reason_code.length() > REASON_MAX_LENGTH or bool(ok) != reason_code.is_empty():
		_reject_result()
		return
	var action: String = str(_wardrobe_pending.get(int(request_id), ""))
	_wardrobe_pending.erase(int(request_id))
	wardrobe_result.emit(int(request_id), action, bool(ok), reason_code)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_character_rows(rows: Variant) -> void:
	if network == null or not network.is_from_server() or typeof(rows) != TYPE_ARRAY:
		return
	client_state.apply_rows(rows as Array)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_creation_state(can_create: Variant, reason: Variant) -> void:
	if network == null or not network.is_from_server():
		return
	client_state.apply_creation_state(can_create, reason)


func _reject_result() -> void:
	rejected_payload_count += 1
	GameLogger.warning("character_net", "creation result dropped", {"module": MODULE_NAME, "operation": "apply_payload"})
