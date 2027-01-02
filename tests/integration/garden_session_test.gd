extends TestCase
## The pickup key at a garden bed inside a real (headless) client session (F-7,
## docs/11 §2.36): GameBootstrap with its ClientView against a real server. Keys go
## through the engine's input. What the HUD says: tests/unit/garden_view_test.gd.

const WORLD: String = "garden_session_test_world"
const WAIT_MSEC: int = 8000
const SPAWN: Vector3 = Vector3(5.5, 0.0, 5.5)

var _cluster: NetTestCluster = null
var _world: ServerWorld = null
var _session_root: Node = null
var _view: ClientView = null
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


func after_each() -> void:
	_send_key(KEY_E, false)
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


func _send_key(key: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _tap(key: Key) -> void:
	for pressed: bool in [true, false]:
		await tree.physics_frame
		_send_key(key, pressed)
		await tree.physics_frame
		await tree.physics_frame


## A session whose player is in the world.
func _start() -> bool:
	var bootstrap: GameBootstrap = GameBootstrap.new()
	bootstrap.name = "GardenSession_%d" % Time.get_ticks_usec()
	_session_root = bootstrap
	tree.root.add_child(bootstrap)
	tree.set_multiplayer(SceneMultiplayer.new(), bootstrap.get_path())
	var launch: LaunchConfig = LaunchConfig.parse(PackedStringArray(["--client", "--connect=%s:%d" % [NetTestCluster.HOST, _cluster.port], "--player-key=gardener"]), false)
	if not launch.errors.is_empty() or bootstrap.start(launch, AppSettings.load_or_default()) != OK:
		fail("the client session did not start: %s" % "; ".join(launch.errors))
		return false
	_view = bootstrap.get_client_view() as ClientView
	var state: ClientWorldState = bootstrap.get_network().client_state
	assert_true(await _wait(func() -> bool: return state.players.has(state.local_player_id)), "the session joined")
	_player_id = state.local_player_id
	return not _player_id.is_empty()


func _hears(streams: Array[AudioStream]) -> bool:
	return _session_root.find_children("*", "AudioStreamPlayer3D", true, false).any(func(player: Node) -> bool: return player is GardenSound and (player as GardenSound).stream in streams)


func _crop(bed: StructureInstance) -> String:
	return bed.crop_id


# ------------------------------------------------------------ tests

func test_the_pickup_key_plants_waters_and_harvests() -> void:
	if not await _start():
		return
	var building: BuildingService = _world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var bed: StructureInstance = building.get_structure(str(building.place_completed_structure(_world, "garden_bed", Vector2i(5, 4), 0).event[BuildingService.KEY_STRUCTURE_ID]))
	var bag: String = _world.get_player(_player_id).inventory_id
	assert_true(_world.inventory.add_items(bag, {"lettuce_seeds": 1, "dirty_water": 1}).ok)
	var hud: Label = _view._build_label
	assert_true(await _wait(func() -> bool: return hud.text.contains("상추 심기 [E]")), hud.text)
	await _tap(KEY_E)
	# Everybody sees it kneel, turned to the bed.
	assert_true(await _wait(func() -> bool: return _view.crafting_window()._hud.visible), "the bar")
	assert_eq(_view.crafting_window()._hud_name.text, "심는 중")
	var actor: StyleAActor = _view._player_actors[_player_id]
	assert_true(await _wait(func() -> bool: return is_instance_valid(actor._cook) and actor._cook.by_hand))
	assert_eq(actor._cook.garden, GroundHeight.lifted(Vector3(5.5, 0.0, 4.5)))
	assert_true(await _wait(func() -> bool: return _hears(GardenSound.DIGS)), "the hand in the soil")
	assert_true(await _wait(func() -> bool: return _crop(bed) == "lettuce"), "planted")
	assert_true(await _wait(func() -> bool: return hud.text.contains("물 주기 [E]")), hud.text)
	await _tap(KEY_E)
	assert_true(await _wait(func() -> bool: return hud.text.contains("상추 0% · 1.0일 남음 · 물 1/2")), hud.text)
	assert_true(await _wait(func() -> bool: return _hears(GardenSound.POURS)), "the water")
	_world.clock.world_time_sec += float(FarmingService.DAY_SEC)
	assert_true(await _wait(func() -> bool: return hud.text.contains("거두기 [E]")), hud.text)
	await _tap(KEY_E)
	assert_true(await _wait(func() -> bool: return _hears(GardenSound.PICKS)), "the leaves")
	assert_true(await _wait(func() -> bool: return ConstructionTestKit.carried(_world, _world.get_player(_player_id), "lettuce") == 1), "harvested")
	assert_true(await _wait(func() -> bool: return hud.text.contains("텃밭 상자: 비어 있음")), hud.text)
