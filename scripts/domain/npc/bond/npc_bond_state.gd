class_name NpcBondState
extends NpcComponent
## Whose companion an NPC is and whom it holds a grudge against (F-32,
## docs/09 §17.17 "저장"). Saved with the NPC; only NpcBonds changes it.
## What the NPC thinks of a player in numbers (trust, fear, ...) is in
## RelationshipStore, and what happened between them (talks, gifts, hits)
## in NpcSocialState: this component holds only what follows from them.
##
## Companion: `owner_id` is the player it threw in its lot with ("" = it
## lives for itself). `order` is what that player last asked of it:
##   "home"    it lives at its home (the base); `returning` while it is
##             still on its way back there after "go home";
##   "follow"  it keeps near the player;
##   "wait"    it stays at `wait_at_mm` (millimetres, whole numbers).
## A companion uses a saved player base anchor; NpcHome keeps its own shelter.
##
## Grudges: one per player it will attack on sight. A grudge fades at
## `until_sec`; until `rest_until_sec` the NPC, which lost a fight, keeps
## away instead of attacking.
##
## Whole numbers and names only (calendar world seconds, floored): a save
## never rounds any of it. A document names only what is not its default,
## so an NPC nothing happened to saves an empty one.

const COMPONENT_ID: String = "bond"
const SCHEMA_VERSION: int = 1

const ORDER_HOME: String = "home"
const ORDER_FOLLOW: String = "follow"
const ORDER_WAIT: String = "wait"
const ORDERS: PackedStringArray = [ORDER_HOME, ORDER_FOLLOW, ORDER_WAIT]

## What everybody sees of an NPC's standing towards players.
const STANCE_NONE: String = "none"
const STANCE_COMPANION: String = "companion"
const STANCE_HOSTILE: String = "hostile"
const STANCES: PackedStringArray = [STANCE_NONE, STANCE_COMPANION, STANCE_HOSTILE]

## Why an NPC holds a grudge.
const GRUDGE_TERRITORIAL: String = "territorial"
const GRUDGE_CORNERED: String = "cornered"
const GRUDGE_PROVOKED: String = "provoked"
const GRUDGE_RETALIATION: String = "retaliation"
const GRUDGE_REASONS: PackedStringArray = [GRUDGE_TERRITORIAL, GRUDGE_CORNERED, GRUDGE_PROVOKED, GRUDGE_RETALIATION]

## Why a companion left.
const LEFT_ABUSED: String = "abused"
const LEFT_STARVING: String = "starving"
const LEFT_DISMISSED: String = "dismissed"
const LEFT_REASONS: PackedStringArray = [LEFT_ABUSED, LEFT_STARVING, LEFT_DISMISSED]

const NEVER: int = -1
const MAX_SAFE_INT: int = 9007199254740991
const MAX_GRUDGES: int = 64
## Largest coordinate (millimetres) a document may name.
const MAX_MM: int = 2000000000

const KEY_BASE: String = "base_at_mm"
const KEY_OWNER: String = "owner_id"
const KEY_ORDER: String = "order"
const KEY_RETURNING: String = "returning"
const KEY_WAIT_AT: String = "wait_at_mm"
const KEY_RECRUITED_AT: String = "recruited_at_sec"
const KEY_STARVING_SINCE: String = "starving_since_sec"
const KEY_OWNER_HITS: String = "owner_hits"
const KEY_GRUDGES: String = "grudges"
const KEY_LEFT_OWNER: String = "left_owner_id"
const KEY_LEFT_AT: String = "left_at_sec"
const KEY_LEFT_REASON: String = "left_reason"
const KEY_REASON: String = "reason"
const KEY_SINCE: String = "since_sec"
const KEY_UNTIL: String = "until_sec"
const KEY_REST_UNTIL: String = "rest_until_sec"


## One grudge (see the header).
class Grudge extends RefCounted:
	var reason: String = GRUDGE_RETALIATION
	var since_sec: int = 0
	var until_sec: int = 0
	var rest_until_sec: int = 0

	func to_document() -> Dictionary:
		return {KEY_REASON: reason, KEY_SINCE: since_sec, KEY_UNTIL: until_sec, KEY_REST_UNTIL: rest_until_sec}


var owner_id: String = ""
var order: String = ORDER_HOME
var returning: bool = false
var base_at_mm: Vector3i = Vector3i.ZERO
var wait_at_mm: Vector3i = Vector3i.ZERO
var recruited_at_sec: int = NEVER
## Calendar second since which a need of the companion is in danger without
## a break (NEVER = it is not).
var starving_since_sec: int = NEVER
## Times its own player hurt it since it joined.
var owner_hits: int = 0
## Action clock microseconds at which the next player swing is allowed.
var swing_ready_usec: int = 0
## The player it last left, when and why ("" = it never left anybody).
var left_owner_id: String = ""
var left_at_sec: int = NEVER
var left_reason: String = ""

var _grudges: Dictionary[String, Grudge] = {}
var _service_ref: WeakRef = null
var _npc_id: String = ""


static func make() -> NpcComponent:
	return NpcBondState.new()


static func of(npc: NpcState) -> NpcBondState:
	return npc.component(COMPONENT_ID) as NpcBondState if npc != null else null


static func is_companion_npc(npc: NpcState) -> bool:
	var bond: NpcBondState = of(npc)
	return bond != null and bond.is_companion()


func component_id() -> String:
	return COMPONENT_ID


func schema_version() -> int:
	return SCHEMA_VERSION


func on_attached(world: ServerWorld, npc: NpcState) -> void:
	var service: NpcService = world.get_system(NpcService.SYSTEM_ID) as NpcService
	_service_ref = weakref(service) if service != null else null
	_npc_id = npc.npc_id


func on_detached(_world: ServerWorld, _npc: NpcState, _retired: bool) -> void:
	_service_ref = null


func is_companion() -> bool:
	return not owner_id.is_empty()


func is_companion_of(player_id: String) -> bool:
	return not player_id.is_empty() and owner_id == player_id


## True while the companion is not living at home: it follows, waits
## somewhere, or is on its way back.
func is_away() -> bool:
	return is_companion() and (order != ORDER_HOME or returning)


## "hostile" while it holds a grudge, else "companion" for a companion.
func stance() -> String:
	if not _grudges.is_empty():
		return STANCE_HOSTILE
	return STANCE_COMPANION if is_companion() else STANCE_NONE


func base_position() -> Vector3:
	return Vector3(base_at_mm) / 1000.0


func wait_position() -> Vector3:
	return Vector3(float(wait_at_mm.x), float(wait_at_mm.y), float(wait_at_mm.z)) / 1000.0


func set_wait_position(position: Vector3) -> void:
	wait_at_mm = position_mm(position)


static func position_mm(position: Vector3) -> Vector3i:
	return Vector3i(roundi(position.x * 1000.0), roundi(position.y * 1000.0), roundi(position.z * 1000.0))


func grudge_against(player_id: String) -> Grudge:
	return _grudges.get(player_id, null)


func grudge_player_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(_grudges.keys())
	ids.sort()
	return ids


## Writes a grudge down (a new one, or the old one made longer). At most
## MAX_GRUDGES are kept: the one that fades first goes.
func hold_grudge(player_id: String, reason: String, now_sec: int, until_sec: int) -> Grudge:
	var grudge: Grudge = _grudges.get(player_id, null)
	if grudge == null:
		while _grudges.size() >= MAX_GRUDGES:
			var first: String = ""
			for known_id: String in grudge_player_ids():
				if first.is_empty() or _grudges[known_id].until_sec < _grudges[first].until_sec:
					first = known_id
			_grudges.erase(first)
		grudge = Grudge.new()
		grudge.since_sec = now_sec
		grudge.reason = reason
		_grudges[player_id] = grudge
	grudge.until_sec = maxi(grudge.until_sec, until_sec)
	touch()
	return grudge


func drop_grudge(player_id: String) -> bool:
	if not _grudges.erase(player_id):
		return false
	touch()
	return true


## Makes the NPC nobody's companion (its grudges stay).
func clear_companion() -> void:
	owner_id = ""
	order = ORDER_HOME
	returning = false
	base_at_mm = Vector3i.ZERO
	wait_at_mm = Vector3i.ZERO
	recruited_at_sec = NEVER
	starving_since_sec = NEVER
	owner_hits = 0
	touch()


## Tells the NPC service that what is saved changed.
func touch() -> void:
	var service: NpcService = _service_ref.get_ref() as NpcService if _service_ref != null else null
	if service != null and not _npc_id.is_empty():
		service.mark_npc_dirty(_npc_id)


func to_document() -> Dictionary:
	var document: Dictionary = {}
	if is_companion():
		document[KEY_OWNER] = owner_id
		document[KEY_BASE] = [base_at_mm.x, base_at_mm.y, base_at_mm.z]
		document[KEY_ORDER] = order
		document[KEY_RECRUITED_AT] = recruited_at_sec
		if returning:
			document[KEY_RETURNING] = true
		if order == ORDER_WAIT:
			document[KEY_WAIT_AT] = [wait_at_mm.x, wait_at_mm.y, wait_at_mm.z]
		if starving_since_sec != NEVER:
			document[KEY_STARVING_SINCE] = starving_since_sec
		if owner_hits != 0:
			document[KEY_OWNER_HITS] = owner_hits
	if swing_ready_usec != 0:
		document["swing_ready_usec"] = swing_ready_usec
	if not left_owner_id.is_empty():
		document[KEY_LEFT_OWNER] = left_owner_id
		document[KEY_LEFT_AT] = left_at_sec
		document[KEY_LEFT_REASON] = left_reason
	if not _grudges.is_empty():
		var grudges: Dictionary = {}
		for player_id: String in grudge_player_ids():
			grudges[player_id] = _grudges[player_id].to_document()
		document[KEY_GRUDGES] = grudges
	return document


func restore_document(document: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not ItemInstance.is_integer_value(document.get(KEY_SCHEMA_VERSION, null)) or int(document[KEY_SCHEMA_VERSION]) != SCHEMA_VERSION:
		errors.append("unsupported schema_version")
		return errors
	var player_pattern: RegEx = RegEx.create_from_string(RelationshipState.PLAYER_ID_PATTERN)
	# A key that is not there has its default (see to_document).
	var saved_owner: Variant = document.get(KEY_OWNER, "")
	if typeof(saved_owner) != TYPE_STRING or (not str(saved_owner).is_empty() and player_pattern.search(str(saved_owner)) == null):
		errors.append("owner_id must be a player id or empty")
		return errors
	var companion: bool = not str(saved_owner).is_empty()
	var saved_order: Variant = document.get(KEY_ORDER, ORDER_HOME)
	if typeof(saved_order) != TYPE_STRING or not ORDERS.has(str(saved_order)) or (not companion and str(saved_order) != ORDER_HOME):
		errors.append("order is unknown, or an order without an owner")
	var saved_base: Variant = document.get(KEY_BASE, null)
	if companion and not valid_coordinates(saved_base):
		errors.append("base_at_mm must be three whole numbers")
	var saved_wait: Variant = document.get(KEY_WAIT_AT, [0, 0, 0])
	if not valid_coordinates(saved_wait):
		errors.append("wait_at_mm must be three whole numbers")
	if typeof(document.get(KEY_RETURNING, false)) != TYPE_BOOL:
		errors.append("returning must be true or false")
	for key: String in [KEY_RECRUITED_AT, KEY_STARVING_SINCE, KEY_LEFT_AT]:
		if not _is_whole(document.get(key, NEVER), NEVER):
			errors.append("%s must be a whole number >= -1" % key)
	if not _is_whole(document.get("swing_ready_usec", 0), 0):
		errors.append("swing_ready_usec must be a nonnegative integer")
	if not _is_whole(document.get(KEY_OWNER_HITS, 0), 0):
		errors.append("owner_hits must be a whole number >= 0")
	var saved_left: Variant = document.get(KEY_LEFT_OWNER, "")
	var saved_left_reason: Variant = document.get(KEY_LEFT_REASON, "")
	if typeof(saved_left) != TYPE_STRING or (not str(saved_left).is_empty() and player_pattern.search(str(saved_left)) == null):
		errors.append("left_owner_id must be a player id or empty")
	elif typeof(saved_left_reason) != TYPE_STRING or (str(saved_left).is_empty() != str(saved_left_reason).is_empty()) or (not str(saved_left_reason).is_empty() and not LEFT_REASONS.has(str(saved_left_reason))):
		errors.append("left_reason is unknown, or does not agree with left_owner_id")
	var raw_grudges: Variant = document.get(KEY_GRUDGES, {})
	var restored: Dictionary[String, Grudge] = {}
	if typeof(raw_grudges) != TYPE_DICTIONARY or (raw_grudges as Dictionary).size() > MAX_GRUDGES:
		errors.append("grudges must be an object of at most %d players" % MAX_GRUDGES)
	else:
		for player_id: Variant in (raw_grudges as Dictionary):
			var grudge: Grudge = _grudge_from((raw_grudges as Dictionary)[player_id])
			if typeof(player_id) != TYPE_STRING or player_pattern.search(str(player_id)) == null or grudge == null:
				errors.append("invalid grudge")
				continue
			restored[str(player_id)] = grudge
	if not errors.is_empty():
		return errors
	owner_id = str(saved_owner)
	base_at_mm = read_coordinates(saved_base) if companion else Vector3i.ZERO
	order = str(saved_order)
	returning = bool(document.get(KEY_RETURNING, false)) and companion
	wait_at_mm = read_coordinates(saved_wait) if order == ORDER_WAIT else Vector3i.ZERO
	recruited_at_sec = int(document.get(KEY_RECRUITED_AT, NEVER)) if companion else NEVER
	starving_since_sec = int(document.get(KEY_STARVING_SINCE, NEVER)) if companion else NEVER
	owner_hits = int(document.get(KEY_OWNER_HITS, 0)) if companion else 0
	left_owner_id = str(saved_left)
	left_at_sec = int(document.get(KEY_LEFT_AT, NEVER)) if not left_owner_id.is_empty() else NEVER
	left_reason = str(saved_left_reason)
	swing_ready_usec = int(document.get("swing_ready_usec", 0))
	_grudges = restored
	return errors


static func valid_coordinates(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
		return false
	for coordinate: Variant in (value as Array):
		if not _is_whole(coordinate, -MAX_MM) or float(coordinate) > float(MAX_MM):
			return false
	return true


static func read_coordinates(values: Array) -> Vector3i:
	return Vector3i(int(values[0]), int(values[1]), int(values[2]))


static func _grudge_from(raw: Variant) -> Grudge:
	if typeof(raw) != TYPE_DICTIONARY:
		return null
	var row: Dictionary = raw
	var reason: Variant = row.get(KEY_REASON, null)
	if typeof(reason) != TYPE_STRING or not GRUDGE_REASONS.has(str(reason)):
		return null
	for key: String in [KEY_SINCE, KEY_UNTIL, KEY_REST_UNTIL]:
		if not _is_whole(row.get(key, null), 0):
			return null
	var grudge: Grudge = Grudge.new()
	grudge.reason = str(reason)
	grudge.since_sec = int(row[KEY_SINCE])
	grudge.until_sec = int(row[KEY_UNTIL])
	grudge.rest_until_sec = int(row[KEY_REST_UNTIL])
	return grudge if grudge.until_sec >= grudge.since_sec else null


static func _is_whole(value: Variant, least: int) -> bool:
	return ItemInstance.is_integer_value(value) and float(value) >= float(least) and float(value) <= float(MAX_SAFE_INT)
