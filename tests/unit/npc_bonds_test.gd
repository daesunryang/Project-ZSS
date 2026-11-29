extends TestCase
## F-32 rule, server behaviour, cell storage and restart coverage.

const WORLD: String = "npc_bonds_world"
const TICK: float = 0.05
const HOME: Vector3 = Vector3(9.0, 0.0, 5.0)
const NEAR: Vector3 = Vector3(8.0, 0.0, 5.0)
const WAYPOINT: Vector3 = Vector3(15.0, 0.0, 5.0)
const FRIENDLY: String = "f32_friendly"
const HOSTILE: String = "f32_hostile"
const PIPE: String = "dev_melee_pipe"
const FOOD: String = "dev_food_ration"

var _config: CompositionConfig
var _world: ServerWorld
var _player: PlayerState


func before_each() -> void:
	GameLogger.set_capture(true)
	_config = CompositionConfig.from_defaults()
	_config.gameplay = GameplaySettings.new()
	_config.gameplay.world_half_extent_m = 80.0
	_config.gameplay.player_spawn_position = HOME
	_config.map_content = null
	_config.npc_roster = null
	_config.procedural_map = null
	_config.npc_spots = null
	_config.world_cells = WorldCellSettings.new()
	_config.world_cells.cell_size_m = 10.0
	_config.world_cells.bounds_min_m = Vector2(-80.0, -80.0)
	_config.world_cells.bounds_max_m = Vector2(80.0, 80.0)
	_config.world_cells.active_radius_cells = 1
	_config.world_cells.preload_radius_cells = 1
	_config.world_cells.preload_lookahead_sec = 0.0
	_config.world_cells.refresh_period_sec = 0.0
	_config.world_cells.deactivate_delay_sec = 0.0
	_config.world_cells.unload_delay_sec = TICK
	_config.world_cells.max_preload_loads_per_refresh = 1000
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.survival = SurvivalSettings.new()
	_config.survival.health_recovery_per_world_sec = 0.0
	_config.npc_health = NpcHealthSettings.new()
	_config.npc_social = NpcSocialSettings.new()
	_config.npc_bond = NpcBondSettings.new()
	_config.npc_definitions = NpcCatalog.new()
	_config.npc_definitions.add(_definition(FRIENDLY, true))
	_config.npc_definitions.add(_definition(HOSTILE, false))


func after_each() -> void:
	_world = null
	_player = null
	_config = null
	GameLogger.set_capture(false)


func _definition(id: String, friendly: bool) -> NpcDefinition:
	var definition: NpcDefinition = NpcDefinition.new()
	definition.definition_id = id
	definition.display_name = id
	definition.appearance = _config.appearance.default_selection()
	definition.agreeableness = 1.0 if friendly else 0.0
	definition.extraversion = 1.0 if friendly else 0.0
	definition.self_interest = 0.0 if friendly else 1.0
	definition.impulsivity = 0.0 if friendly else 1.0
	definition.courage = 1.0
	definition.risk_tolerance = 1.0
	definition.neuroticism = 0.0 if friendly else 1.0
	return definition


func _new_world() -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config)
	assert_not_null(world)
	var cells: WorldCellService = world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService
	cells.set_store(WorldCellStore.new())
	return world


func _start() -> void:
	_world = _new_world()
	_player = _world.join("alice")
	_tick(0.2)


func _tick(seconds: float) -> void:
	for index: int in range(roundi(seconds / TICK)):
		_world.step_systems(TICK)


func _npcs() -> NpcService:
	return _world.get_system(NpcService.SYSTEM_ID) as NpcService


func _social() -> NpcSocial:
	return NpcSocial.of_world(_world)


func _survival() -> SurvivalService:
	return _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


func _spawn(id: String, point: Vector3 = NEAR) -> NpcState:
	var result: ActionResult = _npcs().spawn_npc(_world, id, point)
	assert_true(result.ok, result.reason)
	return _npcs().get_npc(str(result.event[NpcService.KEY_NPC_ID]))


func _move_player(point: Vector3) -> void:
	_player.position = point
	_tick(0.2)


func _begin(npc: NpcState) -> Dictionary:
	var result: ActionResult = _social().dialogue().start(_world, _player.player_id, npc.npc_id)
	assert_true(result.ok, result.reason)
	assert_true(bool(result.event.get(NpcDialogue.KEY_OPEN, false)), str(result.event))
	return result.event


func _choose(npc: NpcState, view: Dictionary, choice: String) -> Dictionary:
	var result: ActionResult = _social().dialogue().choose(_world, _player.player_id, npc.npc_id, int(view.get(NpcDialogue.KEY_TURN, -1)), choice)
	assert_true(result.ok, result.reason)
	return result.event


func _choose_order(npc: NpcState, view: Dictionary, order: String) -> Dictionary:
	return _choose(npc, _choose(npc, view, NpcDialogue.CHOICE_COMPANION), order)


func _end() -> void:
	assert_true(_social().dialogue().end(_world, _player.player_id).ok)


func _pickup(definition: String) -> void:
	var item: String = _world.inventory.spawn_world_item(definition, 1, _world.cell_id_at(_player.position), _player.position)
	assert_true(_world.try_pickup(_player.player_id, item).ok)


func _hurt(npc: NpcState, damage: float) -> void:
	var health: NpcHealth = _world.get_system(NpcService.SYSTEM_ID).get_stage(NpcHealth.STAGE_ID) as NpcHealth
	assert_true(health.apply_damage(npc.npc_id, DamageInput.create(_player.player_id, BodyPart.Part.TORSO, Wound.Type.BRUISE, damage)).ok)


func _recruit(npc: NpcState) -> Dictionary:
	var view: Dictionary = _choose(npc, _begin(npc), NpcDialogue.CHOICE_JOIN)
	assert_eq(NpcBondState.of(npc).owner_id, _player.player_id, str(view))
	return view


func test_f32_personality_and_a_real_gift_affect_recruitment() -> void:
	_start()
	var friendly: NpcState = _spawn(FRIENDLY)
	var aggressive: NpcState = _spawn(HOSTILE)
	var social: NpcSocialSettings = _config.npc_social
	var tuning: NpcBondSettings = _config.npc_bond
	var friendly_view: NpcReactionRules.View = _social().view_of(_world, _npcs(), friendly, _player.player_id)
	var aggressive_view: NpcReactionRules.View = _social().view_of(_world, _npcs(), aggressive, _player.player_id)
	var score: float = NpcBondRules.recruit_score(friendly_view, social, tuning, 0.0, 0, 0)
	assert_true(score > NpcBondRules.recruit_score(aggressive_view, social, tuning, 0.0, 0, 0) + 0.3)
	var offered: Dictionary = _choose(aggressive, _begin(aggressive), NpcDialogue.CHOICE_JOIN)
	assert_false(str(offered[NpcDialogue.KEY_LINE]).is_empty())
	assert_false(NpcBondState.of(aggressive).is_companion())
	_end()

	# Set the threshold inside one gift's contribution, with a neutral gift
	# relationship adjustment so this test detects the actual gift input.
	_config.npc_social.gift_trust = 0.0
	_config.npc_social.gift_liking = 0.0
	_config.npc_social.gift_dependence = 0.0
	_config.npc_social.gift_fear_relief = 0.0
	tuning.recruit_accept_score = score + tuning.recruit_gift_bonus / (2.0 * float(tuning.recruit_gifts_counted))
	var view: Dictionary = _choose(friendly, _begin(friendly), NpcDialogue.CHOICE_JOIN)
	assert_false(NpcBondState.of(friendly).is_companion())
	_pickup(FOOD)
	view = _choose(friendly, _choose(friendly, view, NpcDialogue.CHOICE_GIVE), "give:0")
	var record: NpcSocialState.Record = NpcSocialState.of(friendly).record_of(_player.player_id)
	assert_eq(record.gifts_total, 1)
	_choose(friendly, view, NpcDialogue.CHOICE_JOIN)
	assert_eq(NpcBondState.of(friendly).owner_id, _player.player_id)


func test_f32_companion_follows_across_cells_waits_and_returns_home() -> void:
	_start()
	var npc: NpcState = _spawn(FRIENDLY)
	var first_cell: String = _world.cell_index.cell_of(npc.npc_id)
	var bond: NpcBondState = NpcBondState.of(npc)
	var view: Dictionary = _recruit(npc)
	assert_eq(bond.base_position(), HOME)
	assert_eq(_social().homes().home_position(npc, _npcs().definition_of(npc.npc_id)), HOME)
	_choose_order(npc, view, NpcDialogue.CHOICE_FOLLOW)
	_end()
	_move_player(WAYPOINT)
	_tick(5.0)
	assert_ne(_world.cell_index.cell_of(npc.npc_id), first_cell, "the movement executor crossed the cell border")
	assert_true(ZombiePerception.flat_distance(npc.position, _player.position) <= _config.npc_bond.follow_start_m, "follow gap at " + str(npc.position))
	_choose_order(npc, _begin(npc), NpcDialogue.CHOICE_WAIT)
	_end()
	var wait_at: Vector3 = bond.wait_position()
	_move_player(Vector3(18.0, 0.0, 5.0))
	_tick(2.0)
	assert_true(npc.position.distance_to(wait_at) <= _config.npc_bond.wait_slack_m, "remains near the wait point: " + str(npc.position))
	_move_player(wait_at + Vector3.RIGHT)
	_choose_order(npc, _begin(npc), NpcDialogue.CHOICE_GO_HOME)
	_end()
	for index: int in range(roundi(4.0 / TICK)):
		if not bond.returning:
			break
		_tick(TICK)
	assert_false(bond.returning, "the return order finished")
	assert_true(npc.position.distance_to(HOME) <= _config.npc_bond.home_arrive_m + 0.1, "home reached at " + str(npc.position))
	assert_false((_npcs().get_stage(NpcBehaviours.STAGE_ID) as NpcBehaviours).relocation().wants_to_move(npc))


func test_f32_abuse_and_hunger_make_companions_leave() -> void:
	_config.npc_bond.leave_starving_world_sec = 0.0
	_config.npc_bond.bond_check_period_sec = 0.5
	_config.npc_needs = NpcNeedSettings.new()
	_config.npc_needs.hunger_hours_to_max = 0.01
	_start()
	var abused: NpcState = _spawn(FRIENDLY)
	_recruit(abused)
	_end()
	var health_before: float = _survival().get_vitals(_player.player_id).health
	_hurt(abused, 1.0)
	assert_true(NpcBondState.of(abused).is_companion())
	_tick(1.0)
	assert_eq(_survival().get_vitals(_player.player_id).health, health_before, "a companion never retaliates against its own player")
	_hurt(abused, 1.0)
	assert_eq(NpcBondState.of(abused).left_reason, NpcBondState.LEFT_ABUSED)
	assert_null(NpcBondState.of(abused).grudge_against(_player.player_id))
	var hungry: NpcState = _spawn(FRIENDLY)
	_recruit(hungry)
	_end()
	_tick(4.0)
	assert_eq(NpcBondState.of(hungry).left_reason, NpcBondState.LEFT_STARVING)


func test_f32_armed_stranger_is_attacked_then_low_health_npc_retreats() -> void:
	_start()
	_pickup(PIPE)
	var npc: NpcState = _spawn(HOSTILE)
	var health_before: float = _survival().get_vitals(_player.player_id).health
	_tick(1.5)
	var bond: NpcBondState = NpcBondState.of(npc)
	var grudge: NpcBondState.Grudge = bond.grudge_against(_player.player_id)
	assert_not_null(grudge)
	if grudge == null:
		return
	assert_eq(grudge.reason, NpcBondState.GRUDGE_TERRITORIAL)
	assert_true(_survival().get_vitals(_player.player_id).health < health_before)
	var swings: Array[Dictionary] = NpcBonds.of(_npcs()).drain_swings()
	assert_true(not swings.is_empty() and swings[0].get("npc_id") == npc.npc_id)
	NpcVitals.of(npc).health = 5.0
	var health_after_hit: float = _survival().get_vitals(_player.player_id).health
	_tick(1.5)
	assert_true(grudge.rest_until_sec > floori(_world.clock.world_time_sec))
	assert_eq(_survival().get_vitals(_player.player_id).health, health_after_hit)
	assert_eq(NpcDecisionComponent.label_of(npc), "flee")


func test_f32_bad_conversation_depends_on_personality_and_damage_can_trigger_retaliation() -> void:
	_start()
	var calm: NpcState = _spawn(FRIENDLY)
	_choose(calm, _begin(calm), NpcDialogue.CHOICE_THREATEN)
	assert_null(NpcBondState.of(calm).grudge_against(_player.player_id))
	var enemy: NpcState = _spawn(HOSTILE)
	_choose(enemy, _begin(enemy), NpcDialogue.CHOICE_THREATEN)
	var grudge: NpcBondState.Grudge = NpcBondState.of(enemy).grudge_against(_player.player_id)
	assert_not_null(grudge)
	if grudge != null:
		assert_eq(grudge.reason, NpcBondState.GRUDGE_PROVOKED)
	var health_before: float = _survival().get_vitals(_player.player_id).health
	_tick(1.3)
	assert_true(_survival().get_vitals(_player.player_id).health < health_before)
	_npcs().remove_npc(_world, enemy.npc_id)

	var hit: NpcState = _spawn(HOSTILE)
	_hurt(hit, 1.0)
	grudge = NpcBondState.of(hit).grudge_against(_player.player_id)
	assert_not_null(grudge)
	if grudge != null:
		assert_eq(grudge.reason, NpcBondState.GRUDGE_RETALIATION)
	assert_eq(NpcSocialState.of(hit).record_of(_player.player_id).harmed, 1)
	health_before = _survival().get_vitals(_player.player_id).health
	_tick(1.3)
	assert_true(_survival().get_vitals(_player.player_id).health < health_before)


func test_f32_saved_bond_survives_restart_cell_release_and_disconnect() -> void:
	_start()
	var npc: NpcState = _spawn(FRIENDLY)
	var npc_id: String = npc.npc_id
	var player_id: String = _player.player_id
	_choose_order(npc, _recruit(npc), NpcDialogue.CHOICE_FOLLOW)
	_end()
	var grudge_player: PlayerState = _world.join("bob")
	NpcBondState.of(npc).hold_grudge(grudge_player.player_id, NpcBondState.GRUDGE_RETALIATION, 0, 60000)
	var before: Dictionary = NpcBondState.of(npc).to_document()
	var save: Dictionary = JSON.parse_string(JSON.stringify(_world.to_documents(), "", true, true)) as Dictionary
	var restored: ServerWorld = _new_world()
	assert_eq(restored.restore_documents(save["world_state"], save["players"], save["cells"]), PackedStringArray())
	_world = restored
	_player = _world.join("alice")
	_tick(0.2)
	npc = _npcs().get_npc(npc_id)
	assert_eq(NpcBondState.of(npc).to_document(), before)
	assert_true(NpcBonds.of(_npcs()).is_owner(npc_id, player_id))

	_move_player(Vector3(65.0, 0.0, 5.0))
	_tick(0.3)
	assert_null(_npcs().get_npc(npc_id), "the NPC's cell was released")
	assert_true(NpcBonds.of(_npcs()).is_owner(npc_id, player_id), "unloaded companions still count")
	_config.npc_bond.max_companions = 1
	var candidate: NpcState = _spawn(FRIENDLY, _player.position + Vector3.LEFT)
	_choose(candidate, _begin(candidate), NpcDialogue.CHOICE_JOIN)
	assert_false(NpcBondState.of(candidate).is_companion(), "the cap includes the unloaded companion")
	_end()
	_world.leave(player_id)
	_player = _world.join("alice")
	_move_player(HOME)
	npc = _npcs().get_npc(npc_id)
	assert_not_null(npc)
	if npc == null:
		return
	var bond: NpcBondState = NpcBondState.of(npc)
	assert_eq(bond.owner_id, player_id)
	assert_eq(bond.base_position(), HOME)
	assert_not_null(bond.grudge_against(grudge_player.player_id))
	assert_eq(bond.order, NpcBondState.ORDER_WAIT, "disconnect while unloaded is applied on reload")


func test_f32_the_player_can_move_the_shared_base_and_witnesses_remember_a_kill() -> void:
	_start()
	var one: NpcState = _spawn(FRIENDLY)
	var two: NpcState = _spawn(FRIENDLY, NEAR - Vector3.FORWARD)
	_recruit(one)
	_end()
	var moved: Vector3 = HOME + Vector3.BACK
	_move_player(moved)
	var view: Dictionary = _recruit(two)
	assert_eq(NpcBondState.of(two).base_position(), HOME, "joining an established group keeps its base")
	_choose_order(two, view, NpcDialogue.CHOICE_SET_BASE)
	_end()
	assert_eq(NpcBondState.of(one).base_position(), moved)
	assert_eq(NpcBondState.of(two).base_position(), moved)
	var victim: NpcState = _spawn(HOSTILE)
	_tick(TICK)
	_hurt(victim, 500.0)
	assert_eq(_social().view_of(_world, _npcs(), one, _player.player_id).kills_seen, 1)
	assert_null(NpcBondState.of(one).grudge_against(_player.player_id))


func test_f32_follower_fights_the_zombie_near_its_owner() -> void:
	_start()
	var npc: NpcState = _spawn(FRIENDLY)
	_choose_order(npc, _recruit(npc), NpcDialogue.CHOICE_FOLLOW)
	_end()
	var inventory_id: String = NpcSurvivalSense.inventory_of(npc)
	assert_false(_world.inventory.spawn_detached_item(inventory_id, PIPE, 1).is_empty())
	var zombies: ZombieService = _world.get_system(ZombieService.SYSTEM_ID) as ZombieService
	var spawned: ActionResult = zombies.spawn_zombie(_world, HOME + 2.0 * Vector3.RIGHT)
	assert_true(spawned.ok)
	var zombie_id: String = str(spawned.event["zombie_id"])
	var zombie: ZombieState = zombies.get_zombie(zombie_id)
	assert_not_null(zombie)
	if zombie == null:
		return
	var health: float = zombie.health
	_tick(3.0)
	assert_true(zombie.health < health, "the companion defended its owner")
	var swings: Array[Dictionary] = NpcBonds.of(_npcs()).drain_swings()
	assert_true(not swings.is_empty() and swings[0].get("npc_id") == npc.npc_id)
