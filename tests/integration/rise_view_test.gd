extends TestCase
## The body of the dead and its zombie are never drawn together, and neither
## leaves an empty frame, on a real ClientView over real ENet: a survivor who
## dies infected (rises at once, or lies first), an NPC that lies first.
## User report people-link-6 (2026-12-21): both were drawn at the same place.

const WORLD: String = "rise_view_test_world"
const HERE: Vector3 = Vector3(1.0, 0.0, 2.0)
const LETHAL_DAMAGE: float = 100000.0
## Long enough for the fall (1.8 s) and the lying body, short for a test.
const LIE_SEC: float = 2.5
const RISE_SEC: float = 1.0
const FRAMES_AFTER: int = 30
const WAIT_FRAMES: int = 900
const NEVER: float = 1.0e9
const NPC_ID: String = "rise_view_npc"
const LOOK: Dictionary = {"sex": "female", "base": {"height": -70, "skin": -45, "hair": "long", "hair_color": "brown"}, "outfit": {"outer": "none", "top": "tee", "bottom": "shorts", "hat": "none"}}

var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _session: GameBootstrap = null
var _view: ClientView = null
var _probe: _Probe = null
var _model_set: String = ""


## Reads what is drawn after every _process of the frame, right before the
## engine draws it.
class _Probe extends Node:
	var sample: Callable = Callable()

	func _init() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		if sample.is_valid():
			sample.call()


func before_each() -> void:
	GameLogger.set_capture(true)
	_model_set = StyleAModels.actor_model_set()


func after_each() -> void:
	StyleAModels.use_actor_model_set(_model_set)
	if _probe != null:
		_probe.free()
		_probe = null
	if _session != null:
		var path: NodePath = _session.get_path()
		_session.free()
		tree.set_multiplayer(null, path)
		_session = null
	if _cluster != null:
		await _cluster.shutdown()
		_cluster = null
	GameLogger.set_capture(false)


func _start(lie_sec: float = 0.0, rise_sec: float = 0.0) -> bool:
	var net: NetworkSettings = NetworkSettings.new()
	net.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
	_config.gameplay.player_spawn_position = HERE
	_config.clock = WorldClockSettings.new()
	_config.survival = SurvivalSettings.new()
	_config.survival.respawn_delay_sec = NEVER
	_config.survival.infection_chance_bite = 1.0
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	# At once and on its feet: tests/unit/zombie_rise_test.gd has the rise.
	_config.zombie.player_rise_delay_sec = lie_sec
	_config.zombie.rise_duration_sec = rise_sec
	_config.zombie.sight_range_m = 0.0
	_config.zombie.hearing_multiplier = 0.0
	_config.zombie.corpse_remove_delay_sec = 0.1
	_config.zombie.wander_pause_min_sec = NEVER
	_config.zombie.wander_pause_max_sec = NEVER
	_config.npc_behaviour = null
	_config.npc_spots = null
	_config.npc_health = NpcHealthSettings.new()
	_config.npc_health.self_treat_enabled = false
	_config.npc_health.rise_delay_world_sec = 24.0
	_config.npc_definitions = NpcCatalog.new()
	var definition: NpcDefinition = NpcDefinition.new()
	definition.definition_id = NPC_ID
	definition.display_name = "일어나는 검사원"
	definition.appearance = _config.appearance.default_selection()
	_config.npc_definitions.add(definition)
	_config.require_character_creation = true
	_cluster = NetTestCluster.new(tree, net, _config)
	_world = ServerComposition.create_world(WORLD, _config)
	return _world != null and _world.seed_new_world(DevWorldSeed.new()) == OK and _cluster.start_server(_world, null) == OK


func _survivor(key: String, at: Vector3) -> String:
	var player: PlayerState = _world.join(key)
	assert_eq(_world.create_character(player.player_id, key.capitalize(), {"sex": LOOK["sex"]}, [], LOOK).reason, "", "create " + key)
	player.position = at
	return player.player_id


func _join_watcher() -> bool:
	_world.leave(_survivor("watcher", HERE))
	_session = GameBootstrap.new()
	_session.name = "RiseViewSession_%d" % Time.get_ticks_usec()
	tree.root.add_child(_session)
	tree.set_multiplayer(SceneMultiplayer.new(), _session.get_path())
	var launch: LaunchConfig = LaunchConfig.parse(PackedStringArray(["--client", "--connect=%s:%d" % [NetTestCluster.HOST, _cluster.port], "--player-key=watcher"]), false)
	if not launch.errors.is_empty() or _session.start(launch, AppSettings.load_or_default()) != OK:
		return false
	_view = _session.get_client_view() as ClientView
	_probe = _Probe.new()
	tree.root.add_child(_probe)
	return await _cluster.wait_until(func() -> bool: return not _session.get_network().client_state.local_player_id.is_empty())


func _zombies() -> ZombieService:
	return _world.get_system(ZombieService.SYSTEM_ID) as ZombieService


func _zombie_shown() -> bool:
	for actor: StyleAActor in _view._zombie_actors.values():
		if actor != null and actor.is_visible_in_tree():
			return true
	return false


func _player_shown(player_id: String) -> bool:
	var visual: Node3D = _view._player_visuals.get(player_id, null)
	if visual != null and visual.is_visible_in_tree():
		return true
	for actor: StyleAActor in _view._body_visuals._actors.values():
		if actor.is_visible_in_tree():
			return true
	return false


func _npc_shown(npc_id: String) -> bool:
	var actor: StyleAActor = _view._npc_visuals._actors.get(npc_id, null)
	return actor != null and actor.is_visible_in_tree()


## Starts reading every drawn frame: [person shown, zombie shown].
func _record(person: Callable) -> Array[Array]:
	var frames: Array[Array] = []
	_probe.sample = func() -> void:
		var row: Array = [bool(person.call()), _zombie_shown()]
		if OS.get_environment("ZSS_RISE_TRACE") == "1":
			print("[rise] frame=%d tick=%d draw person=%s zombie=%s" % [Engine.get_process_frames(), Engine.get_physics_frames(), row[0], row[1]])
		frames.append(row)
	return frames


func _check(frames: Array[Array], what: String) -> void:
	var both: int = 0
	var none: int = 0
	for frame: Array in frames:
		both += int(frame[0] and frame[1])
		none += int(not frame[0] and not frame[1])
	assert_true(frames.size() >= FRAMES_AFTER, "%s: %d frames read" % [what, frames.size()])
	assert_true(frames[0][0] and not frames[0][1], "%s: starts as the person" % what)
	assert_true(not frames[-1][0] and frames[-1][1], "%s: ends as the zombie" % what)
	assert_eq(both, 0, "%s: frames that draw the person and its zombie" % what)
	assert_eq(none, 0, "%s: frames that draw neither" % what)


func _trace() -> void:
	if OS.get_environment("ZSS_RISE_TRACE") != "1":
		return
	var say: Callable = func(text: String) -> void: print("[rise] frame=%d tick=%d %s" % [Engine.get_process_frames(), Engine.get_physics_frames(), text])
	_view._zombie_state.event_received.connect(func(event: Dictionary) -> void: say.call("client zombie " + str(event["event_type"])))
	_view._survival_state.event_received.connect(func(event: Dictionary) -> void: say.call("client survival " + str(event["event_type"])))
	_view._survival_state.changed.connect(func() -> void: say.call("client survival changed risen=%s" % str(_view._survival_state.risen_by_player)))
	_view._container_state.changed.connect(func() -> void: say.call("client containers=%d" % _view._container_state.container_ids().size()))
	_view._npc_state.event_received.connect(func(event: Dictionary) -> void: say.call("client npc " + str(event["event_type"])))
	(_cluster.server.get_module(ZombieNetModule.MODULE_NAME) as ZombieNetModule).server_events_drained.connect(func(events: Array[Dictionary]) -> void:
		for event: Dictionary in events:
			say.call("SERVER drained zombie " + str(event["event_type"])))


func test_a_survivor_who_dies_infected_is_replaced_by_its_zombie_in_one_frame() -> void:
	for connected: bool in [false, true]:
		assert_true(_start(), "server started")
		var jisu: String = _survivor("jisu", HERE + Vector3(2.0, 0.0, -2.0))
		assert_true(await _join_watcher(), "the watcher joined")
		if connected:
			_world.leave(jisu)
			assert_not_null(await _cluster.join_client("jisu"))
			_world.get_player(jisu).position = HERE + Vector3(2.0, 0.0, -2.0)
		_trace()
		assert_true(await _cluster.wait_until(func() -> bool: return _player_shown(jisu), WAIT_FRAMES), "jisu is drawn alive")
		await _cluster.wait_frames(20)
		var frames: Array[Array] = _record(_player_shown.bind(jisu))
		await _cluster.wait_frames(3)
		var survival: SurvivalService = _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
		survival.apply_infection_exposure(jisu, InfectionState.Exposure.BITE, "zombie_000001")
		assert_true(survival.apply_damage(jisu, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BITE, LETHAL_DAMAGE)).ok)
		assert_eq(_zombies().zombie_count(), 1)
		await _cluster.wait_frames(FRAMES_AFTER)
		_check(frames, "survivor, own client %s" % connected)
		assert_eq((_cluster.server.get_module(ContainerNetModule.MODULE_NAME) as ContainerNetModule).sent_removed_message_count, 0, "a body that is gone within its own tick is never told")
		await after_each()
		before_each()


func _body_actor() -> StyleAActor:
	for actor: StyleAActor in _view._body_visuals._actors.values():
		return actor
	return null


## zombie-rise: the survivor falls, lies, and its zombie takes its place in
## one frame and gets up. `next`: it plays its next character by then, so no
## "body rose" is sent and only the body tells the client.
func test_a_survivor_who_lies_first_falls_lies_and_is_replaced_by_its_rising_zombie() -> void:
	for next: bool in [false, true]:
		assert_true(_start(LIE_SEC, RISE_SEC), "server started")
		_config.survival.respawn_delay_sec = 0.1 if next else NEVER
		var jisu: String = _survivor("jisu", HERE + Vector3(2.0, 0.0, -2.0))
		assert_true(await _join_watcher(), "the watcher joined")
		_trace()
		assert_true(await _cluster.wait_until(func() -> bool: return _player_shown(jisu), WAIT_FRAMES), "jisu is drawn alive")
		await _cluster.wait_frames(20)
		var frames: Array[Array] = _record(_player_shown.bind(jisu))
		await _cluster.wait_frames(3)
		_survival().apply_infection_exposure(jisu, InfectionState.Exposure.BITE, "zombie_000001")
		assert_true(_survival().apply_damage(jisu, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BITE, LETHAL_DAMAGE)).ok)
		assert_true(await _cluster.wait_until(func() -> bool: return _body_actor() != null, WAIT_FRAMES), "the body is drawn")
		assert_true(_body_actor()._combat_falling, "it falls, it is not suddenly down")
		var figure: StyleAActor = _view._player_actors[jisu]
		assert_eq(_body_actor()._animation.assigned_animation, StyleAActor.DIE)
		assert_true(figure._animation.current_animation_position > 0.0)
		assert_true(absf(_body_actor()._animation.current_animation_position - figure._animation.current_animation_position) < 0.05, "it goes on where the player's figure is")
		assert_true(absf(_body_actor()._shade.r - figure._shade.r) < 0.03, "as dark as that one")
		assert_true(await _cluster.wait_until(func() -> bool: return _body_actor() != null and not _body_actor()._combat_falling, WAIT_FRAMES), "and lies")
		assert_eq(_body_actor()._animation.assigned_animation, StyleAActor.LIE)
		assert_eq(_zombies().zombie_count(), 0, "while the server still waits")
		if next:
			# The next character is drawn as well: only the body counts from here.
			frames = _record(func() -> bool: return _body_actor() != null and _body_actor().is_visible_in_tree())
			assert_true(await _cluster.wait_until(func() -> bool: return _world.create_character(jisu, "Second", {"sex": LOOK["sex"]}, [], LOOK).ok, WAIT_FRAMES), "the next character starts")
			assert_eq(_zombies().zombie_count(), 0, "before the first one got up")
		assert_true(await _cluster.wait_until(func() -> bool: return _zombie_shown(), WAIT_FRAMES), "the zombie is drawn")
		var zombie: StyleAActor = _view._zombie_actors.values()[0]
		assert_eq(zombie._one_shot, StyleAActor.RISE, "a detailed survivor keeps its own model in either set")
		await _cluster.wait_frames(FRAMES_AFTER)
		_check(frames, "survivor, lying first, next character %s" % next)
		assert_true(await _cluster.wait_until(func() -> bool: return str(_view._zombie_state.get_zombie(_zombies().zombie_ids()[0]).get("state", "")) == ClientZombieState.STATE_IDLE, WAIT_FRAMES), "then it is a zombie like any other")
		await after_each()
		before_each()


func _survival() -> SurvivalService:
	return _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService


## A throttled link delivers one tick's messages over several frames (seen in a
## real window, build/zombie-smooth logs): the zombie comes, a frame is drawn,
## then the rest of the tick comes.
func test_messages_of_one_tick_that_arrive_in_different_frames_draw_one_of_the_two() -> void:
	assert_true(_start(), "server started")
	var jisu: String = _survivor("jisu", HERE + Vector3(2.0, 0.0, -2.0))
	assert_true(await _join_watcher(), "the watcher joined")
	_trace()
	assert_true(await _cluster.wait_until(func() -> bool: return _player_shown(jisu), WAIT_FRAMES), "jisu is drawn alive")
	var npcs: NpcService = _world.get_system(NpcService.SYSTEM_ID) as NpcService
	var npc_id: String = str(npcs.spawn_npc(_world, NPC_ID, HERE + Vector3(-3.0, 0.0, -2.0)).event.get(NpcService.KEY_NPC_ID, ""))
	assert_true(await _cluster.wait_until(func() -> bool: return _npc_shown(npc_id), WAIT_FRAMES), "the NPC is drawn")
	var frames: Array[Array] = _record(_player_shown.bind(jisu))
	await _cluster.wait_frames(2)
	var survival: SurvivalService = _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	survival.apply_infection_exposure(jisu, InfectionState.Exposure.BITE, "zombie_000001")
	assert_true(survival.apply_damage(jisu, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BITE, LETHAL_DAMAGE)).ok)
	await _deliver_the_zombie_alone()
	await _cluster.wait_frames(FRAMES_AFTER)
	_probe.sample = Callable()
	_check(frames, "survivor, split")
	assert_eq((_cluster.server.get_module(ContainerNetModule.MODULE_NAME) as ContainerNetModule).sent_removed_message_count, 0, "a body that is gone within its own tick is never told")
	assert_true(_npc_shown(npc_id), "the living NPC stays")


## Sends only the zombie events of this tick and draws a few frames before the
## server goes on.
func _deliver_the_zombie_alone() -> void:
	(_cluster.server.get_module(ZombieNetModule.MODULE_NAME) as ZombieNetModule).server_physics(0.0)
	_cluster.server.set_physics_process(false)
	assert_true(await _cluster.wait_until(func() -> bool: return _view._zombie_state.zombie_count() > 0, WAIT_FRAMES), "the zombie arrived first")
	await _cluster.wait_frames(3)
	_cluster.server.set_physics_process(true)


func test_an_npc_that_lies_and_rises_is_replaced_by_its_zombie_in_one_frame() -> void:
	assert_true(_start(), "server started")
	assert_true(await _join_watcher(), "the watcher joined")
	_trace()
	# Several phases of the 10 Hz replication against the rise.
	for turn: int in 4:
		var npcs: NpcService = _world.get_system(NpcService.SYSTEM_ID) as NpcService
		var npc_id: String = str(npcs.spawn_npc(_world, NPC_ID, HERE + Vector3(2.0, 0.0, -2.0)).event.get(NpcService.KEY_NPC_ID, ""))
		assert_true(await _cluster.wait_until(func() -> bool: return _npc_shown(npc_id), WAIT_FRAMES), "the NPC is drawn")
		await _cluster.wait_frames(turn)
		var health: NpcHealth = NpcHealth.of_world(_world)
		health.apply_infection_exposure(npc_id, InfectionState.Exposure.BITE, "zombie_000001")
		var frames: Array[Array] = _record(_npc_shown.bind(npc_id))
		await _cluster.wait_frames(2)
		assert_true(health.apply_damage(npc_id, DamageInput.create("zombie_000001", BodyPart.Part.TORSO, Wound.Type.BITE, LETHAL_DAMAGE)).ok)
		assert_true(await _cluster.wait_until(func() -> bool: return _view._npc_visuals._actors[npc_id]._combat_falling, WAIT_FRAMES), "it falls, nobody hit it with a weapon")
		assert_true(await _cluster.wait_until(func() -> bool: return _zombies().zombie_count() == 1, WAIT_FRAMES), "it rose")
		await _cluster.wait_frames(FRAMES_AFTER)
		_probe.sample = Callable()
		_check(frames, "NPC, phase %d" % turn)
		for zombie_id: String in _zombies().zombie_ids():
			_zombies().apply_damage_to_zombie(zombie_id, LETHAL_DAMAGE, "test")
		assert_true(await _cluster.wait_until(func() -> bool: return not _zombie_shown(), WAIT_FRAMES), "cleared")
