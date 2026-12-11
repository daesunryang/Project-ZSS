extends TestCase
## Status indicator icons (docs/11 "상태 지표 아이콘") in a real (headless)
## client session: GameBootstrap with its ClientView against a real server.
## An indicator the server reports at caution or worse gets a small icon
## under the survival text; one that is fine has none. What a real window
## shows (sizes, colours on screen) cannot be checked here.

const WORLD: String = "status_view_test_world"
const WAIT_MSEC: int = 8000
const NEVER: float = 1.0e9
const FROZEN_NEED_HOURS: float = 100000.0
const SLOW_FALL_PER_HOUR: float = 0.001

var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _session_root: Node = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_cluster = null
	_session_root = null
	_world = null


func after_each() -> void:
	if _session_root != null and is_instance_valid(_session_root):
		var path: NodePath = _session_root.get_path()
		_session_root.free()
		tree.set_multiplayer(null, path)
	if _cluster != null:
		await _cluster.shutdown()
	GameLogger.set_capture(false)


func _wait(condition: Callable, timeout_msec: int = WAIT_MSEC) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(timeout_msec)
	while Engine.get_physics_frames() < last_tick:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


func _start_server() -> bool:
	var net_settings: NetworkSettings = NetworkSettings.new()
	net_settings.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	_config.gameplay = GameplaySettings.new()
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.survival = SurvivalSettings.new()
	_config.survival.hunger_hours_to_max = FROZEN_NEED_HOURS
	_config.survival.thirst_hours_to_max = FROZEN_NEED_HOURS
	_config.survival.fatigue_hours_to_max = FROZEN_NEED_HOURS
	_config.survival.respawn_delay_sec = NEVER
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.status = StatusSettings.new()
	_config.status.nausea_fall_per_world_hour = SLOW_FALL_PER_HOUR
	_config.status.stress_fall_per_world_hour = SLOW_FALL_PER_HOUR
	_config.status.boredom_rise_per_world_hour = 0.0
	_cluster = NetTestCluster.new(tree, net_settings, _config)
	_world = ServerComposition.create_world(WORLD, _config)
	if _world == null:
		return false
	_world.seed_new_world(_config.dev_seed)
	return _cluster.start_server(_world, null) == OK


## Starts a real client session (GameBootstrap with its ClientView) that
## connects to the test server.
func _start_session(player_key: String) -> GameBootstrap:
	var bootstrap: GameBootstrap = GameBootstrap.new()
	bootstrap.name = "StatusViewSession_%d" % Time.get_ticks_usec()
	_session_root = bootstrap
	tree.root.add_child(bootstrap)
	tree.set_multiplayer(SceneMultiplayer.new(), bootstrap.get_path())
	var args: PackedStringArray = PackedStringArray(["--client", "--connect=%s:%d" % [NetTestCluster.HOST, _cluster.port], "--player-key=" + player_key])
	var launch: LaunchConfig = LaunchConfig.parse(args, false)
	if not launch.errors.is_empty() or bootstrap.start(launch, AppSettings.load_or_default()) != OK:
		fail("the client session did not start: %s" % "; ".join(launch.errors))
		return null
	return bootstrap


func test_the_hud_shows_an_icon_for_every_indicator_that_is_not_fine() -> void:
	if not _start_server():
		fail("the server did not start")
		return
	var bootstrap: GameBootstrap = _start_session("viewer")
	if bootstrap == null:
		return
	var network: NetworkService = bootstrap.get_network()
	var view: ClientView = bootstrap.get_client_view() as ClientView
	assert_not_null(view)
	assert_true(await _wait(func() -> bool: return not network.client_state.local_player_id.is_empty()), "the session joined")
	var viewer_id: String = network.client_state.local_player_id
	var status: StatusService = _world.get_system(StatusService.SYSTEM_ID) as StatusService
	var survival_label: Label = view.get_node("%SurvivalLabel") as Label
	assert_true(await _wait(func() -> bool: return survival_label.visible), "the survival text is up")
	assert_eq(view.status_icon_ids().size(), 0, "a character that is fine has no icon")

	assert_true(status.set_stored_value(viewer_id, StatusKind.NAUSEA, 80.0).ok)
	assert_true(status.set_stored_value(viewer_id, StatusKind.STRESS, 30.0).ok)
	assert_true(await _wait(func() -> bool: return view.status_icon_ids().size() == 2), "two icons appear")
	assert_eq(view.status_icon_ids(), PackedStringArray([StatusKind.STRESS, StatusKind.NAUSEA]), "in display order")
	var row: Node = survival_label.get_parent().get_node("StatusIconRow")
	assert_eq(row.get_index(), survival_label.get_index() + 1, "right under the survival text")
	assert_eq(row.get_child_count(), 2)
	var nausea_icon: PanelContainer = row.get_node("StatusIcon_nausea") as PanelContainer
	var stress_icon: PanelContainer = row.get_node("StatusIcon_stress") as PanelContainer
	assert_eq((nausea_icon.get_child(0) as Label).text, StatusPresentationFormatter.STATUS_GLYPHS[StatusKind.NAUSEA])
	assert_eq((nausea_icon.get_theme_stylebox(&"panel") as StyleBoxFlat).bg_color, StatusPresentationFormatter.LEVEL_COLORS[StatusKind.Level.CRITICAL], "critical colour")
	assert_eq((stress_icon.get_theme_stylebox(&"panel") as StyleBoxFlat).bg_color, StatusPresentationFormatter.LEVEL_COLORS[StatusKind.Level.CAUTION], "caution colour")
	assert_contains(nausea_icon.tooltip_text, "메스꺼움")
	assert_contains(nausea_icon.tooltip_text, "심각")
	# No number behind a level reaches the screen.
	assert_not_contains((nausea_icon.get_child(0) as Label).text, "80")

	# Back to fine: the icons go away.
	assert_true(status.set_stored_value(viewer_id, StatusKind.NAUSEA, 0.0).ok)
	assert_true(await _wait(func() -> bool: return view.status_icon_ids() == PackedStringArray([StatusKind.STRESS])), "one icon left")
	assert_true(status.set_stored_value(viewer_id, StatusKind.STRESS, 0.0).ok)
	assert_true(await _wait(func() -> bool: return view.status_icon_ids().is_empty()), "no icon when everything is fine")
	assert_false((row as Control).visible)
