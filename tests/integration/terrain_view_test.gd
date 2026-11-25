extends TestCase
## F-34 client view (docs/09 §15.3.2) in a real (headless) client session:
## GameBootstrap with its ClientView against a real server.
##   - against a server with the generated map the view draws the terrain
##     around the local player: exactly the nodes the land of those cells
##     asks for, under a node of its own;
##   - against a server without a generated map it draws nothing.
## What a real window shows cannot be checked here.

const WORLD: String = "land_view_test_world"
const WAIT_MSEC: int = 8000
const NEVER: float = 1.0e9

var _cluster: NetTestCluster = null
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
	var deadline: int = Time.get_ticks_msec() + timeout_msec
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


## The shipped map (4 km, 50 m cells), with or without the generated part.
func _start_server(with_map: bool) -> bool:
	var net_settings: NetworkSettings = NetworkSettings.new()
	net_settings.autosave_interval_sec = 0.0
	# from_defaults() returns cached, shared resources: replace, never edit.
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.clock = WorldClockSettings.new()
	config.dev_seed = DevWorldSeed.new()
	config.survival = SurvivalSettings.new()
	config.survival.respawn_delay_sec = NEVER
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.procedural_map = ProceduralMapSettings.load_or_null() if with_map else null
	_cluster = NetTestCluster.new(tree, net_settings, config)
	_world = ServerComposition.create_world(WORLD, config)
	if _world == null:
		return false
	_world.seed_new_world(config.dev_seed)
	(_world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(WorldCellStore.new())
	return _cluster.start_server(_world, null) == OK


## A real client session (GameBootstrap with its ClientView) connected to
## the test server; it loads the shipped settings for itself.
func _start_session(player_key: String) -> GameBootstrap:
	var bootstrap: GameBootstrap = GameBootstrap.new()
	bootstrap.name = "TerrainViewSession_%d" % Time.get_ticks_usec()
	_session_root = bootstrap
	tree.root.add_child(bootstrap)
	tree.set_multiplayer(SceneMultiplayer.new(), bootstrap.get_path())
	var args: PackedStringArray = PackedStringArray(["--client", "--connect=%s:%d" % [NetTestCluster.HOST, _cluster.port], "--player-key=" + player_key])
	var launch: LaunchConfig = LaunchConfig.parse(args, false)
	if not launch.errors.is_empty() or bootstrap.start(launch, AppSettings.load_or_default()) != OK:
		fail("the client session did not start: %s" % "; ".join(launch.errors))
		return null
	return bootstrap


func _terrain_root(view: ClientView) -> Node3D:
	return view.get_node_or_null(TerrainVisuals.ROOT_NODE) as Node3D


## Names of the nodes the land around `position` asks for.
func _expected_nodes(terrain: ClientTerrain, position: Vector3, radius: int) -> PackedStringArray:
	var names: PackedStringArray = []
	var generator: ProceduralMapGenerator = terrain.generator()
	var center: Vector2i = TerrainPresentation.cell_of(position, generator.cell_size_m())
	for cell: Vector2i in TerrainPresentation.wanted_cells(center, radius, generator.min_cell(), generator.max_cell()):
		var land: ProceduralCellTerrain = terrain.terrain_of(cell)
		if land.has_river() or land.ground != ProceduralCellTerrain.Ground.GRASS or land.road_sides != 0:
			names.append(TerrainVisuals.FLAT_PREFIX + WorldCellGrid.id_of(cell))
		if not land.trees.is_empty():
			names.append(TerrainVisuals.TREES_PREFIX + WorldCellGrid.id_of(cell))
	names.sort()
	return names


func test_the_view_draws_the_land_around_the_local_player() -> void:
	assert_true(_start_server(true), "server started")
	var bootstrap: GameBootstrap = _start_session("viewer")
	if bootstrap == null:
		return
	var network: NetworkService = bootstrap.get_network()
	var view: ClientView = bootstrap.get_client_view() as ClientView
	assert_not_null(view)
	assert_not_null(_terrain_root(view), "the terrain has a node of its own under the view")
	assert_eq(_terrain_root(view).get_child_count(), 0, "nothing before the server described its map")
	assert_true(await _wait(func() -> bool: return not network.client_state.local_player_id.is_empty()), "the session joined")
	var viewer_id: String = network.client_state.local_player_id
	var module: TerrainNetModule = network.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule
	assert_not_null(module)
	assert_eq(module.rejected_fragment_count, 0)
	var terrain: ClientTerrain = module.client_terrain
	assert_true(terrain.is_known(), "the session works out the server's land (reason: %s)" % terrain.reason())
	var server: ProceduralMapGenerator = (_world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService).generator()
	assert_eq(terrain.fingerprint(), server.layout_fingerprint())
	assert_true(await _wait(func() -> bool: return network.client_state.players.has(viewer_id)), "the local player is in the world")
	var looks: TerrainPresentationSettings = TerrainPresentationSettings.load_or_default()
	var expected: PackedStringArray = _expected_nodes(terrain, network.client_state.position_of(viewer_id), looks.radius_cells)
	assert_true(expected.size() > 0, "there is something to draw around the spawn")
	assert_true(await _wait(func() -> bool: return _terrain_root(view).get_child_count() == expected.size()), "the view built %d of %d terrain nodes" % [_terrain_root(view).get_child_count(), expected.size()])
	var names: PackedStringArray = []
	for child: Node in _terrain_root(view).get_children():
		names.append(str(child.name))
	names.sort()
	assert_eq(names, expected, "one flat mesh and one batch of trees per cell that has them")
	# The map of the world (ground, edges) is still there beside it.
	assert_not_null((view.get_node("%WorldMap") as Node3D).get_node_or_null(WorldMapVisuals.GROUND_NODE))
	# Nothing more is built while the player stands still.
	for frame: int in range(10):
		await tree.physics_frame
	assert_eq(_terrain_root(view).get_child_count(), expected.size())


func test_the_view_draws_no_terrain_on_a_server_without_a_generated_map() -> void:
	assert_true(_start_server(false), "server started")
	var bootstrap: GameBootstrap = _start_session("viewer")
	if bootstrap == null:
		return
	var network: NetworkService = bootstrap.get_network()
	var view: ClientView = bootstrap.get_client_view() as ClientView
	assert_true(await _wait(func() -> bool: return not network.client_state.local_player_id.is_empty()), "the session joined")
	var viewer_id: String = network.client_state.local_player_id
	assert_true(await _wait(func() -> bool: return network.client_state.players.has(viewer_id)), "the local player is in the world")
	assert_true(await _wait(func() -> bool: return (view.get_node("%WorldMap") as Node3D).get_node_or_null(WorldMapVisuals.GROUND_NODE) != null), "the ground was built")
	for frame: int in range(10):
		await tree.physics_frame
	var module: TerrainNetModule = network.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule
	assert_false(module.client_terrain.is_known())
	assert_eq(module.client_terrain.reason(), ClientTerrain.REASON_NO_GENERATED_MAP)
	assert_eq(module.rejected_fragment_count, 0)
	assert_eq(_terrain_root(view).get_child_count(), 0)
