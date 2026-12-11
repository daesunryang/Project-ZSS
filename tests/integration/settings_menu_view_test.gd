extends TestCase
## The settings screen inside a real (headless) client session (docs/11
## §22.1): GameBootstrap with its ClientView against a real server. Esc is
## sent through the engine's input (Input.parse_input_event), so the view's
## own input paths decide:
##   - Esc opens the screen; while it is open no game input is sent and a
##     walking character stops; the world keeps running;
##   - Esc closes it, and the same press does not reach the game;
##   - during a conversation Esc ends the conversation first and the screen
##     stays closed; the next Esc opens it;
##   - headless: no settings file, the window and the mouse are untouched.
## What a real window shows: art/samples/settings/ (tools/capture_walk.gd).

const WORLD: String = "settings_menu_view_test_world"
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 20
const WALK_TICKS: int = 20
const NEAR: Vector3 = Vector3(0.0, 0.0, -1.5)
const FRIENDLY: String = "settings_view_friendly"
const FRIENDLY_NAME: String = "설정 시험 상대"

var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _session_root: Node = null
var _held_actions: Array[StringName] = []
var _presentation: ClientPresentationSettings = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_cluster = null
	_session_root = null
	_world = null
	_held_actions = []
	_presentation = ClientPresentationSettings.load_or_default()


func after_each() -> void:
	for action: StringName in _held_actions:
		if InputMap.has_action(action):
			Input.action_release(action)
	_send_key(KEY_ESCAPE, false)
	Input.flush_buffered_events()
	if _session_root != null and is_instance_valid(_session_root):
		var path: NodePath = _session_root.get_path()
		_session_root.free()
		tree.set_multiplayer(null, path)
	if _cluster != null:
		await _cluster.shutdown()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _wait(condition: Callable, timeout_msec: int = WAIT_MSEC) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(timeout_msec)
	while Engine.get_physics_frames() < last_tick:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


func _ticks(count: int) -> void:
	for tick: int in range(count):
		await tree.physics_frame


func _send_key(key: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


## One press of a key through the engine's input, as a player would: pressed
## at the start of a physics frame, held for two frames, released.
func _tap(key: Key) -> void:
	await tree.physics_frame
	_send_key(key, true)
	await tree.physics_frame
	await tree.physics_frame
	_send_key(key, false)
	await tree.physics_frame
	await tree.physics_frame


func _press_action(action: StringName) -> void:
	await tree.physics_frame
	Input.action_press(action)
	_held_actions.append(action)
	await tree.physics_frame
	await tree.physics_frame
	Input.action_release(action)
	_held_actions.erase(action)
	await tree.physics_frame


func _definition() -> NpcDefinition:
	var definition: NpcDefinition = NpcDefinition.new()
	definition.definition_id = FRIENDLY
	definition.display_name = FRIENDLY_NAME
	definition.appearance = _config.appearance.default_selection()
	definition.extraversion = 1.0
	definition.agreeableness = 1.0
	definition.courage = 1.0
	definition.risk_tolerance = 1.0
	definition.neuroticism = 0.0
	return definition


func _start_server() -> bool:
	var net_settings: NetworkSettings = NetworkSettings.new()
	net_settings.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.survival = SurvivalSettings.new()
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.npc = NpcSettings.new()
	_config.npc_definitions = NpcCatalog.new()
	_config.npc_definitions.add(_definition())
	_config.npc_behaviour = null
	_config.npc_health = null
	_config.npc_social = NpcSocialSettings.new()
	_config.npc_dialogue_net = NpcDialogueNetSettings.new()
	_cluster = NetTestCluster.new(tree, net_settings, _config)
	_world = ServerComposition.create_world(WORLD, _config)
	if _world == null:
		return false
	_world.seed_new_world(_config.dev_seed)
	return _cluster.start_server(_world, null) == OK


func _start_session(player_key: String) -> GameBootstrap:
	var bootstrap: GameBootstrap = GameBootstrap.new()
	bootstrap.name = "SettingsMenuViewSession_%d" % Time.get_ticks_usec()
	_session_root = bootstrap
	tree.root.add_child(bootstrap)
	tree.set_multiplayer(SceneMultiplayer.new(), bootstrap.get_path())
	var args: PackedStringArray = PackedStringArray(["--client", "--connect=%s:%d" % [NetTestCluster.HOST, _cluster.port], "--player-key=" + player_key])
	var launch: LaunchConfig = LaunchConfig.parse(args, false)
	if not launch.errors.is_empty() or bootstrap.start(launch, AppSettings.load_or_default()) != OK:
		fail("the client session did not start: %s" % "; ".join(launch.errors))
		return null
	return bootstrap


# ------------------------------------------------------------ the screen in the view

func test_esc_opens_the_screen_stops_game_input_and_waits_for_a_conversation() -> void:
	assert_true(_start_server(), "server started")
	var bootstrap: GameBootstrap = _start_session("settings_viewer")
	if bootstrap == null:
		return
	var view: ClientView = bootstrap.get_client_view() as ClientView
	var network: NetworkService = bootstrap.get_network()
	assert_true(await _wait(func() -> bool: return not network.client_state.local_player_id.is_empty()), "the session joined")
	var player_id: String = network.client_state.local_player_id
	var menu: SettingsMenu = view.settings_menu()
	assert_not_null(menu, "the view made the settings screen")
	assert_eq(view.user_settings().path, "", "headless: no settings file")
	var window_mode: Window.Mode = view.get_window().mode
	var content_scale: float = view.get_window().content_scale_factor
	assert_false(menu.is_open())
	assert_true(view.is_game_input_enabled())

	# Walk, then open the screen while the key is still held: the character stops.
	var start: Vector3 = _world.get_player(player_id).position
	Input.action_press(ClientInputActions.MOVE_FORWARD)
	_held_actions.append(ClientInputActions.MOVE_FORWARD)
	assert_true(await _wait(func() -> bool: return _world.get_player(player_id).position.distance_to(start) > 0.3), "the character walks")
	await _tap(KEY_ESCAPE)
	assert_true(menu.is_open(), "Esc opened the settings screen")
	assert_false(view.is_game_input_enabled(), "no game input while it is open")
	await _ticks(SETTLE_TICKS)
	var stopped: Vector3 = _world.get_player(player_id).position
	await _ticks(WALK_TICKS)
	assert_eq(_world.get_player(player_id).position, stopped, "the character stopped although the key is held")
	# The world keeps running: the server clock still moves.
	var time_before: float = _world.clock.action_time_sec
	await _ticks(SETTLE_TICKS)
	assert_true(_world.clock.action_time_sec > time_before, "the world keeps running")
	Input.action_release(ClientInputActions.MOVE_FORWARD)
	_held_actions.erase(ClientInputActions.MOVE_FORWARD)

	# Esc closes; game input comes back once it is released.
	await tree.physics_frame
	_send_key(KEY_ESCAPE, true)
	await tree.physics_frame
	await tree.physics_frame
	assert_false(menu.is_open(), "Esc closed the screen")
	assert_false(view.is_game_input_enabled(), "the closing press does not reach the game")
	_send_key(KEY_ESCAPE, false)
	await tree.physics_frame
	await tree.physics_frame
	assert_true(view.is_game_input_enabled(), "game input is back")
	assert_eq(view.get_window().mode, window_mode, "headless: the window is untouched")
	assert_eq(view.get_window().content_scale_factor, content_scale)

	# A conversation: Esc ends it first, the screen stays closed.
	var npcs: NpcService = _world.get_system(NpcService.SYSTEM_ID) as NpcService
	var spawned: ActionResult = npcs.spawn_npc(_world, FRIENDLY, _world.get_player(player_id).position + NEAR)
	assert_true(spawned.ok, "test setup: NPC spawned")
	var npc_id: String = str(spawned.event[NpcService.KEY_NPC_ID])
	var mirror: ClientDialogueState = (network.get_module(NpcDialogueNetModule.MODULE_NAME) as NpcDialogueNetModule).client_state
	assert_true(await _wait(func() -> bool: return view.talk_candidate_id() == npc_id), "the NPC is the talk candidate")
	await _press_action(ClientInputActions.NPC_TALK)
	assert_true(await _wait(func() -> bool: return mirror.open), "the conversation opened")
	assert_eq(_presentation.npc_talk_end_key, KEY_ESCAPE, "the shipped end key is Esc")
	# Longer than the client's flood guard between two talk keys.
	await tree.create_timer(_presentation.npc_talk_min_interval_sec + 0.1).timeout
	await _tap(KEY_ESCAPE)
	assert_true(await _wait(func() -> bool: return not mirror.open), "Esc ended the conversation")
	assert_false(menu.is_open(), "the screen stayed closed")
	await _tap(KEY_ESCAPE)
	assert_true(menu.is_open(), "the next Esc opens the screen")
	await _tap(KEY_ESCAPE)
	assert_false(menu.is_open())
