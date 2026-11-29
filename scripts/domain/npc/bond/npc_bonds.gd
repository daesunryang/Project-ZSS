class_name NpcBonds
extends NpcStage
## Server-owned companions, orders and grudges. Per-NPC state is saved in
## the cell. The world document indexes owners, including unloaded NPCs.

const STAGE_ID: String = "bonds"
const ACTION_MOVE: String = "bond_move"
const ACTION_ATTACK: String = "bond_attack"
const TARGET_MODE: String = "mode"
const MODE_DEFEND: String = "defend"
const MODE_HOSTILE: String = "hostile"
const REASON: String = "bond_update"

var settings: NpcBondSettings
var _social: NpcSocial
var _scheduler_ref: WeakRef
var _world_ref: WeakRef
var _npcs_ref: WeakRef
var _owners: Dictionary[String, String] = {}
var _wait_on_load: Dictionary[String, bool] = {}
var _bases: Dictionary[String, Vector3i] = {}
var _pursuits: Dictionary[String, Dictionary] = {}
var _events: Array[Dictionary] = []
var _check_left_sec: float = 0.0


func _init(tuning: NpcBondSettings, social: NpcSocial, scheduler: NpcScheduler) -> void:
	settings = tuning
	_social = social
	_scheduler_ref = weakref(scheduler) if scheduler != null else null


static func of(npcs: NpcService) -> NpcBonds:
	return npcs.get_stage(STAGE_ID) as NpcBonds if npcs != null else null


func is_owner(npc_id: String, player_id: String) -> bool:
	return _owners.get(npc_id, "") == player_id and not player_id.is_empty()


func stage_id() -> String:
	return STAGE_ID


func on_npc_entered(world: ServerWorld, npc: NpcState) -> void:
	_world_ref = weakref(world)
	_npcs_ref = weakref(world.get_system(NpcService.SYSTEM_ID))
	var bond: NpcBondState = NpcBondState.of(npc)
	if bond != null and bond.is_companion() and _alive(npc):
		_owners[npc.npc_id] = bond.owner_id
		_update_base(npc, bond)
		if _wait_on_load.has(npc.npc_id):
			_wait_after_disconnect(npc, bond)
	else:
		_owners.erase(npc.npc_id)
	_wait_on_load.erase(npc.npc_id)


func on_npc_left(_world: ServerWorld, npc: NpcState, retired: bool) -> void:
	_pursuits.erase(npc.npc_id)
	if retired:
		_owners.erase(npc.npc_id)
		_wait_on_load.erase(npc.npc_id)


func on_npc_slept(_world: ServerWorld, npc: NpcState) -> void:
	_pursuits.erase(npc.npc_id)


func on_npc_woke(_world_now: ServerWorld, npc: NpcState) -> void:
	var bond: NpcBondState = NpcBondState.of(npc)
	if bond != null and bond.stance() != NpcBondState.STANCE_NONE:
		_poke(npc.npc_id)


func on_player_offline(npcs: NpcService, player_id: String) -> void:
	for npc_id: String in _owners:
		if _owners[npc_id] != player_id:
			continue
		var npc: NpcState = npcs.get_npc(npc_id)
		var bond: NpcBondState = NpcBondState.of(npc)
		if bond != null:
			_wait_after_disconnect(npc, bond)
		else:
			_wait_on_load[npc_id] = true


func _wait_after_disconnect(npc: NpcState, bond: NpcBondState) -> void:
	if bond.order != NpcBondState.ORDER_FOLLOW:
		return
	bond.order = NpcBondState.ORDER_WAIT
	bond.set_wait_position(npc.position)
	bond.touch()
	_poke(npc.npc_id)


func to_world_document() -> Dictionary:
	var bases: Dictionary = {}
	for owner_id: String in _bases:
		var point: Vector3i = _bases[owner_id]
		bases[owner_id] = [point.x, point.y, point.z]
	var document: Dictionary = {"schema_version": 1, "owners": _owners.duplicate(), "wait_on_load": _wait_on_load.duplicate(), "bases": bases}
	return document if not _owners.is_empty() or not bases.is_empty() else {}


func restore_world_document(document: Dictionary) -> PackedStringArray:
	var raw: Variant = document.get("owners")
	if not ItemInstance.is_integer_value(document.get("schema_version")) or int(document["schema_version"]) != 1 or typeof(raw) != TYPE_DICTIONARY:
		return ["npc bonds: invalid owner index"]
	var owners: Dictionary[String, String] = {}
	var pattern: RegEx = RegEx.create_from_string(RelationshipState.PLAYER_ID_PATTERN)
	for npc_id: Variant in (raw as Dictionary):
		var owner: Variant = raw[npc_id]
		if typeof(npc_id) != TYPE_STRING or not NpcState.is_valid_npc_id(str(npc_id)) or typeof(owner) != TYPE_STRING or pattern.search(str(owner)) == null:
			return ["npc bonds: invalid companion or owner id"]
		owners[str(npc_id)] = str(owner)
	var pending: Variant = document.get("wait_on_load", {})
	if typeof(pending) != TYPE_DICTIONARY:
		return ["npc bonds: invalid pending wait orders"]
	var wait_on_load: Dictionary[String, bool] = {}
	for npc_id: Variant in (pending as Dictionary):
		if not owners.has(npc_id) or pending[npc_id] != true:
			return ["npc bonds: invalid pending wait order"]
		wait_on_load[str(npc_id)] = true
	var raw_bases: Variant = document.get("bases", {})
	if typeof(raw_bases) != TYPE_DICTIONARY:
		return ["npc bonds: invalid bases"]
	var bases: Dictionary[String, Vector3i] = {}
	for player_id: Variant in (raw_bases as Dictionary):
		var point: Variant = raw_bases[player_id]
		if typeof(player_id) != TYPE_STRING or pattern.search(str(player_id)) == null or not NpcBondState.valid_coordinates(point):
			return ["npc bonds: invalid base owner or position"]
		bases[str(player_id)] = NpcBondState.read_coordinates(point)
	_owners = owners
	_wait_on_load = wait_on_load
	_bases = bases
	return []


## Applies the actual decision to a validated dialogue request.
func recruit(world: ServerWorld, npcs: NpcService, npc: NpcState, player_id: String, view: NpcReactionRules.View, record: NpcSocialState.Record) -> String:
	var bond: NpcBondState = NpcBondState.of(npc)
	if bond == null or not _alive(npc) or not _player_available(world, player_id):
		return "join_no"
	if bond.is_companion():
		return "join_taken"
	var now: int = floori(world.clock.world_time_sec)
	if bond.left_owner_id == player_id and now < bond.left_at_sec + ceili(settings.rejoin_after_world_sec):
		return "join_left"
	var grudge: NpcBondState.Grudge = bond.grudge_against(player_id)
	if (grudge != null and now < grudge.until_sec) or NpcReactionRules.fear(view, _social.settings) >= settings.recruit_refuse_fear:
		return "join_unsafe"
	var count: int = _owners.values().count(player_id)
	if count >= settings.max_companions:
		return "join_full"
	if NpcReactionRules.trust(view, _social.settings) < settings.recruit_min_trust:
		return "join_distrust"
	var needs: NpcNeeds = npc.component(NpcNeeds.COMPONENT_ID) as NpcNeeds
	var urgency: float = 0.0
	if needs != null:
		needs.advance_to(maxf(needs.last_updated_world_time(), world.clock.world_time_sec))
		urgency = float(maxi(needs.category(NpcNeedKind.HUNGER), needs.category(NpcNeedKind.THIRST))) / float(NpcNeedKind.Category.DANGER)
	var vitals: NpcVitals = NpcVitals.of(npc)
	if vitals != null:
		urgency = maxf(urgency, 1.0 - vitals.health / vitals.max_health())
	var score: float = NpcBondRules.recruit_score(view, _social.settings, settings, urgency, record.gifts_total, count)
	if score < settings.recruit_accept_score:
		return "join_later" if score >= settings.recruit_accept_score - settings.recruit_later_margin else "join_no"

	var relocation: NpcRelocationState = NpcRelocationState.of(npc)
	if relocation != null:
		relocation.clear_move()
		relocation.attacked = false
		npcs.release_home_claims(npc.npc_id)
	bond.drop_grudge(player_id)
	bond.owner_id = player_id
	bond.recruited_at_sec = now
	bond.order = NpcBondState.ORDER_HOME
	bond.returning = true
	if not _bases.has(player_id):
		_bases[player_id] = NpcBondState.position_mm(world.get_player(player_id).position)
	bond.base_at_mm = _bases[player_id]
	_owners[npc.npc_id] = player_id
	bond.touch()
	_social.adjust_relationship(world, npcs, npc, player_id, {"trust": settings.recruit_trust, "liking": settings.recruit_liking})
	_poke(npc.npc_id)
	return "join_yes"


## Orders are only available to the current owner of a living companion.
func order(world: ServerWorld, npc: NpcState, player_id: String, choice: String, view: NpcReactionRules.View) -> String:
	var bond: NpcBondState = NpcBondState.of(npc)
	if bond == null or not bond.is_companion_of(player_id) or not _alive(npc) or not _player_available(world, player_id):
		return "order_not_owner"
	if NpcBondRules.obedience(view, _social.settings) < settings.command_obey_score:
		return "order_refused"
	match choice:
		NpcDialogue.CHOICE_FOLLOW:
			bond.order = NpcBondState.ORDER_FOLLOW
		NpcDialogue.CHOICE_WAIT:
			bond.order = NpcBondState.ORDER_WAIT
			bond.set_wait_position(npc.position)
		NpcDialogue.CHOICE_GO_HOME:
			bond.order = NpcBondState.ORDER_HOME
		NpcDialogue.CHOICE_SET_BASE:
			bond.order = NpcBondState.ORDER_HOME
			_set_base(player_id, world.get_player(player_id).position)
		_:
			return "order_refused"
	bond.returning = bond.order == NpcBondState.ORDER_HOME
	bond.touch()
	_poke(npc.npc_id)
	return "order_" + choice


func _set_base(player_id: String, position: Vector3) -> void:
	_bases[player_id] = NpcBondState.position_mm(position)
	for npc_id: String in _owners:
		if _owners[npc_id] == player_id:
			var npc: NpcState = _npcs().get_npc(npc_id)
			var bond: NpcBondState = NpcBondState.of(npc)
			if bond != null:
				_update_base(npc, bond)


func _update_base(npc: NpcState, bond: NpcBondState) -> void:
	var current: Vector3i = _bases.get(bond.owner_id, bond.base_at_mm)
	if current == bond.base_at_mm:
		return
	bond.base_at_mm = current
	if bond.order == NpcBondState.ORDER_HOME:
		bond.returning = true
	bond.touch()
	_poke(npc.npc_id)


## Receives the existing F-31 damage record after it has been updated.
func on_harmed(npc_id: String, player_id: String) -> void:
	var world: ServerWorld = _world()
	var npcs: NpcService = _npcs()
	var npc: NpcState = npcs.get_npc(npc_id) if npcs != null else null
	var bond: NpcBondState = NpcBondState.of(npc)
	if world == null or bond == null:
		return
	var view: NpcReactionRules.View = _social.view_of(world, npcs, npc, player_id)
	if bond.is_companion_of(player_id):
		bond.owner_hits += 1
		bond.touch()
		if _abused(bond, view.relationship):
			_leave(npc, bond, floori(world.clock.world_time_sec), NpcBondState.LEFT_ABUSED)
		return
	if not bond.is_companion():
		var home: Variant = _social.homes().home_position(npc, npcs.definition_of(npc_id))
		if home != null and _distance(npc.position, home as Vector3) <= settings.attacked_at_home_radius_m:
			var behaviours: NpcBehaviours = npcs.get_stage(NpcBehaviours.STAGE_ID) as NpcBehaviours
			if behaviours != null and behaviours.relocation() != null:
				behaviours.relocation().note_attacked(npcs, npc)
	if NpcBondRules.retaliation(view) >= settings.retaliate_score:
		_hold(world, npc, bond, player_id, NpcBondState.GRUDGE_RETALIATION)


func on_bad_talk(npc_id: String, player_id: String, reason: String) -> void:
	var world: ServerWorld = _world()
	var npcs: NpcService = _npcs()
	var npc: NpcState = npcs.get_npc(npc_id) if npcs != null else null
	var bond: NpcBondState = NpcBondState.of(npc)
	if world == null or bond == null or bond.is_companion_of(player_id):
		return
	var view: NpcReactionRules.View = _social.view_of(world, npcs, npc, player_id)
	var record: NpcSocialState.Record = NpcSocialState.of(npc).record_of(player_id)
	var bonus: float = settings.provoked_by_pestering
	if reason == NpcSocialState.BAD_THREATENED:
		bonus = settings.provoked_by_threat
	elif reason == NpcSocialState.BAD_WOKEN:
		bonus = settings.provoked_by_waking
	if record != null:
		bonus += settings.bad_talk_repeat_bonus * float(clampi(record.bad_talks - 1, 0, settings.bad_talk_repeats_counted))
	if NpcBondRules.aggression(view) + bonus >= settings.provoked_attack_score:
		_hold(world, npc, bond, player_id, NpcBondState.GRUDGE_PROVOKED)


func on_died(npc_id: String, _cause: String, _killer_id: String) -> void:
	_owners.erase(npc_id)
	_pursuits.erase(npc_id)


## Called only for players the existing social look can see.
func observe(world: ServerWorld, npc: NpcState, player_id: String, view: NpcReactionRules.View, distance: float, reaction: String, now_usec: int) -> void:
	var bond: NpcBondState = NpcBondState.of(npc)
	if bond == null or bond.is_companion_of(player_id) or bond.grudge_against(player_id) != null or _social.dialogue().partner_of(npc.npc_id) == player_id:
		return
	var aggression: float = NpcBondRules.aggression(view)
	if not bond.is_companion() and view.armed and distance <= settings.territorial_range_m and aggression >= settings.territorial_aggression and NpcReactionRules.trust(view, _social.settings) < settings.territorial_max_trust:
		_hold(world, npc, bond, player_id, NpcBondState.GRUDGE_TERRITORIAL)
		return
	if reaction != NpcReactionRules.AFRAID or distance > settings.cornered_range_m or aggression < settings.cornered_aggression:
		return
	var decision: NpcDecisionComponent = npc.component(NpcDecisionComponent.COMPONENT_ID) as NpcDecisionComponent
	if decision == null:
		return
	var blocked: bool = decision.is_on_cooldown(NpcBehaviours.ACTION_FLEE, now_usec)
	var still_followed: bool = decision.action_id == NpcBehaviours.ACTION_FLEE and str(decision.target.get(NpcActionExecutor.TARGET_THREAT_ID, "")) == player_id and now_usec - decision.action_started_at_usec >= NpcScheduleSettings.to_usec(settings.cornered_after_fleeing_sec)
	if blocked or still_followed:
		_hold(world, npc, bond, player_id, NpcBondState.GRUDGE_CORNERED)


func step(world: ServerWorld, npcs: NpcService, action_delta: float, _world_delta: float) -> void:
	if action_delta <= 0.0:
		return
	_check_left_sec -= action_delta
	if _check_left_sec > 0.0:
		return
	_check_left_sec = settings.bond_check_period_sec
	var now: int = floori(world.clock.world_time_sec)
	for npc_id: String in npcs.awake_npc_ids():
		var npc: NpcState = npcs.get_npc(npc_id)
		var bond: NpcBondState = NpcBondState.of(npc)
		if bond == null or not _alive(npc):
			continue
		for player_id: String in bond.grudge_player_ids():
			if now >= bond.grudge_against(player_id).until_sec:
				bond.drop_grudge(player_id)
				_poke(npc_id)
		if bond.is_companion():
			_check_companion(world, npcs, npc, bond, now)


func _check_companion(world: ServerWorld, npcs: NpcService, npc: NpcState, bond: NpcBondState, now: int) -> void:
	var needs: NpcNeeds = npc.component(NpcNeeds.COMPONENT_ID) as NpcNeeds
	var view: NpcReactionRules.View = _social.view_of(world, npcs, npc, bond.owner_id)
	if _abused(bond, view.relationship):
		_leave(npc, bond, now, NpcBondState.LEFT_ABUSED)
		return
	if world.is_online(bond.owner_id) and not _player_available(world, bond.owner_id):
		_wait_after_disconnect(npc, bond)
	if needs == null:
		return
	needs.advance_to(maxf(needs.last_updated_world_time(), world.clock.world_time_sec))
	var hungry: bool = needs.category(NpcNeedKind.HUNGER) == NpcNeedKind.Category.DANGER or needs.category(NpcNeedKind.THIRST) == NpcNeedKind.Category.DANGER
	if not hungry:
		if bond.starving_since_sec != NpcBondState.NEVER:
			bond.starving_since_sec = NpcBondState.NEVER
			bond.touch()
		return
	if bond.starving_since_sec == NpcBondState.NEVER:
		bond.starving_since_sec = now
		bond.touch()
	if now - bond.starving_since_sec >= ceili(settings.leave_starving_world_sec):
		_leave(npc, bond, now, NpcBondState.LEFT_STARVING)


func _abused(bond: NpcBondState, relationship: RelationshipState) -> bool:
	return bond.owner_hits >= settings.leave_after_owner_hits or (relationship != null and (relationship.fear >= settings.leave_fear or relationship.resentment >= settings.leave_resentment))


func _leave(npc: NpcState, bond: NpcBondState, now: int, reason: String) -> void:
	bond.left_owner_id = bond.owner_id
	bond.left_at_sec = now
	bond.left_reason = reason
	bond.clear_companion()
	_owners.erase(npc.npc_id)
	_poke(npc.npc_id)


func _hold(world: ServerWorld, npc: NpcState, bond: NpcBondState, player_id: String, reason: String) -> void:
	if bond.is_companion_of(player_id) or not _alive(npc):
		return
	var now: int = floori(world.clock.world_time_sec)
	bond.hold_grudge(player_id, reason, now, now + ceili(settings.grudge_world_sec))
	_poke(npc.npc_id)


## The current hostile target, or a player to escape from when losing.
func combat_directive(world: ServerWorld, npcs: NpcService, npc: NpcState, now_usec: int, reach: float) -> Dictionary:
	var bond: NpcBondState = NpcBondState.of(npc)
	if bond == null or not _alive(npc):
		return {}
	var now: int = floori(world.clock.world_time_sec)
	var pursuit: Dictionary = _pursuits.get(npc.npc_id, {})
	var target: PlayerState = null
	var best: float = INF
	for player_id: String in bond.grudge_player_ids():
		var grudge: NpcBondState.Grudge = bond.grudge_against(player_id)
		if now >= grudge.until_sec or bond.is_companion_of(player_id) or not _player_available(world, player_id):
			continue
		var player: PlayerState = world.get_player(player_id)
		var distance: float = _distance(npc.position, player.position)
		if distance < best and distance <= _social.sight_range_m() and not world.is_line_blocked(npc.position, player.position):
			target = player
			best = distance
	if target == null:
		if not pursuit.is_empty() and now_usec - int(pursuit["seen"]) >= NpcScheduleSettings.to_usec(settings.chase_lost_sec):
			_pursuits.erase(npc.npc_id)
		return {}
	var grudge: NpcBondState.Grudge = bond.grudge_against(target.player_id)
	var courage: float = _social.view_of(world, npcs, npc, target.player_id).trait_of("courage")
	if now >= grudge.rest_until_sec and (_health(npc) <= settings.losing_health_fraction * (1.5 - courage) or (str(pursuit.get("id", "")) == target.player_id and _distance(npc.position, pursuit["from"]) >= settings.chase_max_m)):
		grudge.rest_until_sec = now + maxi(ceili(settings.retreat_world_sec), 1)
		bond.touch()
		_pursuits.erase(npc.npc_id)
	if now < grudge.rest_until_sec:
		return directive(NpcBehaviours.ACTION_FLEE, target.position, target.player_id, "retreat")
	if str(pursuit.get("id", "")) != target.player_id:
		pursuit = {"id": target.player_id, "from": npc.position}
	pursuit["seen"] = now_usec
	_pursuits[npc.npc_id] = pursuit
	return directive(ACTION_ATTACK if best <= reach else ACTION_MOVE, target.position, target.player_id, MODE_HOSTILE)


## A follower fights zombies around its owner so long as it can stand.
func defends(world: ServerWorld, npcs: NpcService, npc: NpcState, zombie_position: Vector3) -> bool:
	var bond: NpcBondState = NpcBondState.of(npc)
	if bond == null or bond.order != NpcBondState.ORDER_FOLLOW or not _player_available(world, bond.owner_id):
		return false
	var owner: PlayerState = world.get_player(bond.owner_id)
	var courage: float = _social.view_of(world, npcs, npc, bond.owner_id).trait_of("courage")
	return _health(npc) > settings.defend_min_health_fraction * (1.5 - courage) and _distance(owner.position, zombie_position) <= settings.defend_range_m and _distance(npc.position, owner.position) <= settings.defend_range_m + settings.follow_run_beyond_m


## Requested travel is subordinate to survival and dialogue.
func travel_directive(world: ServerWorld, npc: NpcState) -> Dictionary:
	var bond: NpcBondState = NpcBondState.of(npc)
	if bond == null or not bond.is_companion():
		return {}
	if bond.order == NpcBondState.ORDER_FOLLOW:
		if not _player_available(world, bond.owner_id):
			return {}
		var player: PlayerState = world.get_player(bond.owner_id)
		var gap: float = _distance(npc.position, player.position)
		var decision: NpcDecisionComponent = npc.component(NpcDecisionComponent.COMPONENT_ID) as NpcDecisionComponent
		var already_following: bool = decision != null and decision.action_id == ACTION_MOVE and decision.target.get(TARGET_MODE) == NpcBondState.ORDER_FOLLOW
		var threshold: float = settings.follow_distance_m if already_following else settings.follow_start_m
		if gap > threshold and gap <= settings.follow_lost_m:
			var goal: Vector3 = player.position.lerp(npc.position, settings.follow_distance_m / gap)
			return directive(ACTION_MOVE, goal, player.player_id, NpcBondState.ORDER_FOLLOW)
		return {}
	var destination: Vector3 = bond.wait_position() if bond.order == NpcBondState.ORDER_WAIT else bond.base_position()
	var tolerance: float = settings.wait_slack_m if bond.order == NpcBondState.ORDER_WAIT else settings.home_arrive_m
	if _distance(destination, npc.position) <= tolerance:
		if bond.returning:
			bond.returning = false
			bond.touch()
		return {}
	if not bond.returning and bond.order == NpcBondState.ORDER_HOME:
		return {}
	return directive(ACTION_MOVE, destination, "", bond.order)


func action_clock_usec() -> int:
	return _social.now_usec()


func schedule_check(npc_id: String) -> void:
	var scheduler: NpcScheduler = _scheduler_ref.get_ref() as NpcScheduler if _scheduler_ref != null else null
	if scheduler != null:
		scheduler.schedule_interrupt(npc_id, REASON, settings.chase_check_period_sec)


func note_swing(world: ServerWorld, npc: NpcState) -> void:
	_events.append({"npc_id": npc.npc_id, "yaw": npc.yaw, "world_time": world.clock.world_time_sec})
	if _events.size() > settings.max_pending_events:
		_events.pop_front()


func drain_swings() -> Array[Dictionary]:
	var drained: Array[Dictionary] = _events
	_events = []
	return drained


static func directive(action: String, point: Vector3, id: String, mode: String) -> Dictionary:
	return {NpcSocial.KEY_ACTION: action, NpcSocial.KEY_CODE: REASON, NpcSocial.KEY_TARGET: {
		TARGET_MODE: mode,
		NpcActionExecutor.TARGET_THREAT_ID: id,
		NpcActionExecutor.TARGET_THREAT_POSITION: [point.x, point.y, point.z],
	}}


func _poke(npc_id: String) -> void:
	var scheduler: NpcScheduler = _scheduler_ref.get_ref() as NpcScheduler if _scheduler_ref != null else null
	if scheduler != null:
		scheduler.request_interrupt(npc_id, REASON)


func _world() -> ServerWorld:
	return _world_ref.get_ref() as ServerWorld if _world_ref != null else null


func _npcs() -> NpcService:
	return _npcs_ref.get_ref() as NpcService if _npcs_ref != null else null


static func _player_available(world: ServerWorld, player_id: String) -> bool:
	var survival: SurvivalService = world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	return world.is_online(player_id) and world.get_player(player_id) != null and (survival == null or survival.is_alive(player_id))


static func _alive(npc: NpcState) -> bool:
	var vitals: NpcVitals = NpcVitals.of(npc)
	return npc != null and (vitals == null or vitals.is_alive())


static func _health(npc: NpcState) -> float:
	var vitals: NpcVitals = NpcVitals.of(npc)
	return vitals.health / vitals.max_health() if vitals != null else 1.0


static func _distance(a: Vector3, b: Vector3) -> float:
	return ZombiePerception.flat_distance(a, b)
