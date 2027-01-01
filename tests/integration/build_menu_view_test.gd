extends TestCase
## The build menu inside a real (headless) client session (F-12, docs/11 §2.35):
## GameBootstrap with its ClientView against a real server. Keys and the mouse go through
## the engine's input. The menu alone: tests/unit/build_window_test.gd.

const WORLD: String = "build_menu_view_test_world"
const WAIT_MSEC: int = 8000
const SPAWN: Vector3 = Vector3(5.5, 0.0, 5.5)
const BARRICADE: String = "barricade"

var _cluster: NetTestCluster = null
var _world: ServerWorld = null
var _session_root: Node = null
var _view: ClientView = null
var _network: NetworkService = null
var _player_id: String = ""


func before_each() -> void:
	GameLogger.set_capture(true)
	var net_settings: NetworkSettings = NetworkSettings.new()
	net_settings.autosave_interval_sec = 0.0
	# from_defaults() returns cached, shared resources: replace, never edit.
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.gameplay = GameplaySettings.new()
	config.gameplay.player_spawn_position = SPAWN
	config.clock = WorldClockSettings.new()
	config.dev_seed = DevWorldSeed.new()
	config.survival = SurvivalSettings.new()
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.building = BuildingSettings.new()
	_cluster = NetTestCluster.new(tree, net_settings, config)
	_world = ServerComposition.create_world(WORLD, config)
	_world.seed_new_world(config.dev_seed)
	assert_eq(_cluster.start_server(_world, null), OK)
	_session_root = null


func after_each() -> void:
	for key: Key in [KEY_TAB, KEY_ESCAPE, KEY_L, KEY_8]:
		_send_key(key, false)
	_send_mouse(false)
	Input.flush_buffered_events()
	if _session_root != null and is_instance_valid(_session_root):
		var path: NodePath = _session_root.get_path()
		_session_root.free()
		tree.set_multiplayer(null, path)
	await _cluster.shutdown()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _wait(condition: Callable) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(WAIT_MSEC)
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


func _tap(key: Key) -> void:
	await tree.physics_frame
	_send_key(key, true)
	await _ticks(2)
	_send_key(key, false)
	await _ticks(2)


func _send_mouse(pressed: bool, double_click: bool = false) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.double_click = double_click
	Input.parse_input_event(event)


## A session whose player is in the world.
func _start() -> bool:
	var bootstrap: GameBootstrap = GameBootstrap.new()
	bootstrap.name = "BuildMenuSession_%d" % Time.get_ticks_usec()
	_session_root = bootstrap
	tree.root.add_child(bootstrap)
	tree.set_multiplayer(SceneMultiplayer.new(), bootstrap.get_path())
	var args: PackedStringArray = PackedStringArray(["--client", "--connect=%s:%d" % [NetTestCluster.HOST, _cluster.port], "--player-key=builder"])
	var launch: LaunchConfig = LaunchConfig.parse(args, false)
	if not launch.errors.is_empty() or bootstrap.start(launch, AppSettings.load_or_default()) != OK:
		fail("the client session did not start: %s" % "; ".join(launch.errors))
		return false
	_view = bootstrap.get_client_view() as ClientView
	_network = bootstrap.get_network()
	assert_true(await _wait(func() -> bool: return _network.client_state.players.has(_network.client_state.local_player_id)), "the session joined")
	_player_id = _network.client_state.local_player_id
	return not _player_id.is_empty()


func _build() -> BuildPresentation:
	return _view._build_presentation


func _row(definition_id: String) -> Button:
	return _view.build_window().find_child(BuildWindow.ROW_PREFIX + definition_id, true, false) as Button


func _open() -> Array[bool]:
	return [_view.build_window().is_open(), _view.crafting_window().is_open()]


func _pieces() -> int:
	return (_world.get_system(BuildingService.SYSTEM_ID) as BuildingService).structure_count()


# ------------------------------------------------------------ tests

func test_one_key_opens_the_menu_while_building_and_the_crafting_window_otherwise() -> void:
	if not await _start():
		return
	assert_contains(_view._survival_label.text, "제작 [Tab]")
	await _tap(KEY_TAB)
	assert_eq(_open(), [false, true] as Array[bool], "not building: what can be made")
	await _tap(KEY_TAB)
	await _tap(KEY_L)
	assert_true(_build().is_build_mode())
	assert_contains(_view._survival_label.text, "건축 메뉴 [Tab]")
	assert_eq(_open(), [false, false] as Array[bool], "the build mode opens nothing by itself")
	assert_false(bool(_view.crafting_window()._may_open.call()), "only one of the two wants the key, whichever gets it first")
	await _tap(KEY_TAB)
	assert_eq(_open(), [true, false] as Array[bool], "building: what can be built")
	assert_false(_view.is_game_input_enabled())
	# No game key does anything behind it.
	await _tap(KEY_8)
	await _tap(KEY_L)
	assert_eq([_build().selected_definition_id(), _build().is_build_mode()], ["dev_floor", true])
	await _tap(KEY_ESCAPE)
	assert_eq(_open(), [false, false] as Array[bool])
	assert_false(_view.settings_menu().is_open(), "Esc closed the menu and nothing else")
	assert_true(await _wait(_view.is_game_input_enabled))
	await _tap(KEY_8)
	assert_eq(_build().selected_definition_id(), "fence", "the number keys pick as before")


func test_what_is_picked_with_the_mouse_is_placed_by_the_next_click_only() -> void:
	if not await _start():
		return
	assert_true(_world.inventory.add_items(_world.get_player(_player_id).inventory_id, {"dev_wood": 4} as Dictionary[String, int]).ok)
	await _tap(KEY_L)
	await _tap(KEY_TAB)
	assert_true(await _wait(func() -> bool:
		_row(BARRICADE).pressed.emit()
		return (_view.build_window().find_child(BuildWindow.NODE_NEEDS, true, false).get_child(3) as Label).text == "목재 4/6  모자람"), "what is carried is told")
	var before: int = _pieces()
	# A double click on its row, the button held for a few ticks; the engine knows of the
	# mouse, the row is told by hand (the headless window is a few pixels large).
	_send_mouse(true, true)
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.double_click = true
	_row(BARRICADE).gui_input.emit(press)
	await _ticks(3)
	assert_true(_view.build_window().is_open())
	_send_mouse(false)
	_row(BARRICADE).pressed.emit()
	assert_eq([_view.build_window().is_open(), _build().selected_definition_id()], [false, BARRICADE])
	await _ticks(20)
	assert_eq(_pieces(), before, "the click that picked it placed nothing")
	_send_mouse(true)
	await _ticks(2)
	_send_mouse(false)
	assert_true(await _wait(func() -> bool: return _pieces() == before + 1), "the next one did: %s" % _view._build_label.text)
	var building: BuildingService = _world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	assert_true(Array(building.structure_ids()).any(func(id: String) -> bool: return building.get_structure(id).definition_id == BARRICADE))


func test_a_wound_closes_the_menu() -> void:
	if not await _start():
		return
	await _tap(KEY_L)
	await _tap(KEY_TAB)
	assert_true(_view.build_window().is_open())
	var survival: SurvivalService = _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	assert_true(survival.apply_damage(_player_id, DamageInput.create("zombie_000001", BodyPart.Part.LEFT_ARM, Wound.Type.BRUISE, 5.0)).ok, "setup: hurt")
	assert_true(await _wait(func() -> bool: return not _view.build_window().is_open()))
	assert_true(_build().is_build_mode(), "the piece stays in the hand")
