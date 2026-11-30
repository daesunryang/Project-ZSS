extends TestCase
## busan-phase0: how a client learns the land of a Busan world
## (ClientTerrain, TerrainNetModule; notes/busan-phase0.md §3.3). The
## server names the kind of map and its region packs; the client works the
## land out from its OWN packs, and only when every one of them is the same
## file as the server's. Synthetic packs (BusanTestPacks).
## Behaviour under test:
##   - what a Busan server describes is a fragment a client accepts, also
##     after it went over the wire;
##   - a client with the same packs works out the same generator: the same
##     fingerprint, heights, blocked edges, trees and buildings;
##   - a client whose pack is another file, that lacks a region or has no
##     packs at all draws nothing and says why; so does a client with other
##     Busan settings (another fingerprint);
##   - over real ENet a join ends with a known Busan terrain.

const WORLD: String = "busan_terrain_net_world"
const NEVER: float = 1.0e9
const SEED: int = 20261130
const CELL_M: float = 50.0
const HALF_M: float = 4000.0
const TILES: int = BusanTestPacks.TILES
const OTHER_DIRECTORY: String = "user://test_busan/client_other"

var _cluster: NetTestCluster = null


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	if _cluster != null:
		await _cluster.shutdown()
		_cluster = null
	BusanTestPacks.remove(OTHER_DIRECTORY)
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _config(extra_regions: PackedStringArray = PackedStringArray()) -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.respawn_delay_sec = NEVER
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.dev_seed = DevWorldSeed.new()
	config.procedural_map = (ProceduralMapSettings.load_or_null() as ProceduralMapSettings).duplicate(true) as ProceduralMapSettings
	# (Only the seed differs from the shipped settings: a client works the
	# land out with the shipped ones, and the seed travels in the fragment.)
	config.procedural_map.world_seed = SEED
	config.busan_map = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	config.map_id = BusanMapSettings.MAP_ID_BUSAN
	config.map_region_ids = extra_regions
	return config


func _server(extra_regions: PackedStringArray = PackedStringArray()) -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config(extra_regions))
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(WorldCellStore.new())
	if world.seed_new_world(DevWorldSeed.new()) != OK:
		fail("test setup: the Busan world could not be seeded")
	return world


func _fragment(world: ServerWorld) -> Dictionary:
	return ClientTerrain.describe((world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService).describe_for_clients())


func _map() -> ClientWorldMap:
	var settings: WorldCellSettings = WorldCellSettings.new()
	settings.cell_size_m = CELL_M
	settings.bounds_min_m = Vector2(-HALF_M, -HALF_M)
	settings.bounds_max_m = Vector2(HALF_M, HALF_M)
	var map: ClientWorldMap = ClientWorldMap.new()
	map.apply(ClientWorldMap.describe(WorldCellGrid.new(settings)))
	return map


## A client terrain that reads its packs from `directory`.
func _client(directory: String = "", busan: BusanMapSettings = null) -> ClientTerrain:
	var terrain: ClientTerrain = ClientTerrain.new(null, busan if busan != null else BusanTestPacks.settings(directory if not directory.is_empty() else BusanTestPacks.standard_directory()))
	terrain.bind_map(_map())
	return terrain


# ------------------------------------------------------------ tests

func test_a_busan_server_describes_its_map_and_regions() -> void:
	var world: ServerWorld = _server(PackedStringArray([BusanTestPacks.REGION_B]))
	var fragment: Dictionary = _fragment(world)
	assert_eq(fragment.size(), ClientTerrain.FRAGMENT_KEY_COUNT)
	assert_eq(fragment[ClientTerrain.KEY_MAP_ID], BusanMapSettings.MAP_ID_BUSAN)
	var regions: Array = fragment[ClientTerrain.KEY_REGIONS]
	assert_eq(regions.size(), 2)
	assert_eq(regions[0][0], BusanTestPacks.REGION_A)
	assert_eq(regions[1][0], BusanTestPacks.REGION_B)
	assert_eq(typeof(regions[0][1]), TYPE_INT)
	assert_eq(regions[0][2], FileAccess.get_sha256(BusanTestPacks.standard_directory().path_join("test_a.lhmap")))
	assert_eq(fragment[ClientTerrain.KEY_LEGACY_CELLS], [])
	assert_eq(fragment[ClientTerrain.KEY_LEGACY_CELLS_2], [])
	assert_eq(ClientTerrain.fragment_error(fragment), "")
	assert_eq(ClientTerrain.fragment_error(bytes_to_var(var_to_bytes(fragment))), "", "what the wire does to it changes nothing")
	var too_many: Array = []
	for index: int in range(BusanMapSettings.MAX_REGIONS + 1):
		too_many.append(["region_%d" % index, 1, "a".repeat(64)])
	var crowded: Dictionary = fragment.duplicate(true)
	crowded[ClientTerrain.KEY_REGIONS] = too_many
	assert_eq(ClientTerrain.fragment_error(crowded), ClientTerrain.REASON_BAD_REGIONS, "more regions than a world can use")


func test_a_client_with_the_same_packs_works_out_the_same_land() -> void:
	var world: ServerWorld = _server(PackedStringArray([BusanTestPacks.REGION_B]))
	var server: BusanMapGenerator = (world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService).generator() as BusanMapGenerator
	var client: ClientTerrain = _client()
	assert_eq(client.apply(_fragment(world)), "")
	assert_true(client.is_known(), "the client knows the land (%s)" % client.reason())
	assert_true(client.generator() is BusanMapGenerator)
	assert_eq(client.fingerprint(), server.layout_fingerprint(), "the client's generator has the server's fingerprint")
	assert_eq(client.grid_module_m(), 1.0)
	var mine: BusanMapGenerator = client.generator() as BusanMapGenerator
	for cell: Vector2i in [Vector2i(2, 2), Vector2i(3, 3), Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 3), Vector2i(1, 2), Vector2i(0, 0)]:
		var here: BusanCellTerrain = client.terrain_of(cell) as BusanCellTerrain
		var there: BusanCellTerrain = server.terrain_of(cell) as BusanCellTerrain
		assert_not_null(here)
		assert_eq(here.walkable, there.walkable, "cell %s" % str(cell))
		assert_eq(here.surface, there.surface, "the streets of %s" % str(cell))
		assert_eq(here.corner_height_cm, there.corner_height_cm, "the heights of %s" % str(cell))
		assert_eq(here.pad, there.pad, "the levelled ground of %s" % str(cell))
		assert_eq(here.trees, there.trees, "the trees of %s" % str(cell))
		assert_eq(here.blocked_edge_keys(), there.blocked_edge_keys(), "the blocked edges of %s" % str(cell))
		assert_eq(JSON.stringify(mine.plan_cell(cell).summary()), JSON.stringify(server.plan_cell(cell).summary()), "the buildings of %s" % str(cell))
	assert_eq(mine.height_at(Vector3(185.5, 0.0, 164.5)), server.height_at(Vector3(185.5, 0.0, 164.5)))
	# The same description again builds nothing anew.
	var built: int = client.generator_build_count
	assert_eq(client.apply(_fragment(world)), "")
	assert_eq(client.generator_build_count, built)
	# A server without a map: unknown again, no error.
	assert_eq(client.apply({}), "")
	assert_false(client.is_known())
	assert_eq(client.reason(), ClientTerrain.REASON_NO_GENERATED_MAP)


func test_a_client_without_the_servers_packs_draws_nothing() -> void:
	var world: ServerWorld = _server(PackedStringArray([BusanTestPacks.REGION_B]))
	var fragment: Dictionary = _fragment(world)
	# Another file under the name of region test_a (its index is honest).
	var changed: Dictionary = BusanTestPacks.standard_spec_a()
	(changed[BusanTestPacks.KEY_LOTS] as Array).append([110, 180, 8, 8, 0, 0])
	assert_eq(BusanTestPacks.write_world(OTHER_DIRECTORY, [changed, BusanTestPacks.standard_spec_b()], PackedStringArray([BusanTestPacks.REGION_A])), OK)
	var logged: int = GameLogger.captured_lines().size()
	var other_file: ClientTerrain = _client(OTHER_DIRECTORY)
	assert_eq(other_file.apply(fragment), "", "the fragment itself is fine")
	assert_false(other_file.is_known(), "another pack file: no terrain")
	assert_eq(other_file.reason(), ClientTerrain.REASON_MAP_PACK_MISMATCH)
	assert_null(other_file.terrain_of(Vector2i(2, 2)))
	assert_eq(other_file.unusable_description_count, 1)
	assert_eq(GameLogger.captured_lines().size(), logged + 1, "one warning")
	assert_contains(GameLogger.captured_lines()[logged], ClientTerrain.REASON_MAP_PACK_MISMATCH)
	# The index of the client still names the old sha256, the file is another:
	# the file is hashed when it is opened.
	assert_eq(BusanTestPacks.write_world(OTHER_DIRECTORY, [BusanTestPacks.standard_spec_a(), BusanTestPacks.standard_spec_b()], PackedStringArray([BusanTestPacks.REGION_A])), OK)
	BusanTestPacks.write_bytes(OTHER_DIRECTORY.path_join("test_a.lhmap"), BusanTestPacks.pack_bytes(changed))
	var swapped: ClientTerrain = _client(OTHER_DIRECTORY)
	swapped.apply(fragment)
	assert_eq(swapped.reason(), ClientTerrain.REASON_MAP_PACK_MISMATCH, "a pack file that is not what the client's own index names")
	# A client that lacks the second region.
	assert_eq(BusanTestPacks.write_world(OTHER_DIRECTORY, [BusanTestPacks.standard_spec_a()], PackedStringArray([BusanTestPacks.REGION_A])), OK)
	var lacking: ClientTerrain = _client(OTHER_DIRECTORY)
	lacking.apply(fragment)
	assert_eq(lacking.reason(), ClientTerrain.REASON_MAP_PACK_MISMATCH, "a region the client does not have")
	# With only that region described, the same client knows the land.
	var small: ServerWorld = _server()
	assert_eq(lacking.apply(_fragment(small)), "")
	assert_true(lacking.is_known(), "the regions a client has are enough for a world that uses only those")
	# No packs at all.
	var none: ClientTerrain = _client("user://test_busan/no_such_directory")
	none.apply(fragment)
	assert_eq(none.reason(), ClientTerrain.REASON_NO_MAP_PACKS)
	# Another content version in the description.
	var newer: Dictionary = fragment.duplicate(true)
	newer[ClientTerrain.KEY_REGIONS][0][1] = 2
	var versioned: ClientTerrain = _client()
	versioned.apply(newer)
	assert_eq(versioned.reason(), ClientTerrain.REASON_MAP_PACK_MISMATCH)
	# Other Busan settings: the same packs, another fingerprint.
	var taller: BusanMapSettings = BusanTestPacks.settings(BusanTestPacks.standard_directory())
	taller.wall_step_cm = 60
	var tuned: ClientTerrain = _client("", taller)
	tuned.apply(fragment)
	assert_eq(tuned.reason(), ClientTerrain.REASON_FINGERPRINT_MISMATCH, "other settings, another map: nothing is drawn")
	# The terrain waits for the map layout like any other.
	var waiting: ClientTerrain = ClientTerrain.new(null, BusanTestPacks.settings(BusanTestPacks.standard_directory()))
	waiting.apply(fragment)
	assert_eq(waiting.reason(), ClientTerrain.REASON_WAITING_FOR_MAP)
	waiting.bind_map(_map())
	assert_true(waiting.is_known(), "and is worked out when the layout arrives")


func test_a_client_joins_a_busan_server_and_knows_the_land() -> void:
	var config: CompositionConfig = _config()
	var network_settings: NetworkSettings = NetworkSettings.new()
	network_settings.autosave_interval_sec = 0.0
	# Server and client get their network modules from the same composition:
	# the client reads the same synthetic packs.
	_cluster = NetTestCluster.new(tree, network_settings, config)
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	assert_eq(world.seed_new_world(DevWorldSeed.new()), OK)
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(WorldCellStore.new())
	assert_eq(_cluster.start_server(world, null), OK, "the Busan server starts")
	var server_map: ProceduralMapService = world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService
	var fragment: Dictionary = (_cluster.server.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule).build_join_fragment("anybody")
	assert_eq(ClientTerrain.fragment_error(fragment), "", "what the server sends is what a client accepts")
	assert_eq(fragment[ClientTerrain.KEY_MAP_ID], BusanMapSettings.MAP_ID_BUSAN)
	var client: NetworkService = await _cluster.join_client("busan_net_player")
	assert_not_null(client, "a client joins")
	if client == null:
		return
	var module: TerrainNetModule = client.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule
	assert_eq(module.rejected_fragment_count, 0)
	assert_true(module.client_terrain.is_known(), "the joined client knows the Busan land (%s)" % module.client_terrain.reason())
	assert_true(module.client_terrain.generator() is BusanMapGenerator)
	assert_eq(module.client_terrain.fingerprint(), server_map.generator().layout_fingerprint())
	var spawn: Vector3 = world.new_character_position()
	var cell: Vector2i = world.cell_grid.cell_of(spawn)
	assert_eq((module.client_terrain.terrain_of(cell) as BusanCellTerrain).corner_height_cm, (server_map.generator().terrain_of(cell) as BusanCellTerrain).corner_height_cm, "the heights of the cell the player starts in")
	assert_false((_cluster.server.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule).client_terrain.is_known(), "the server's own module never works anything out")
