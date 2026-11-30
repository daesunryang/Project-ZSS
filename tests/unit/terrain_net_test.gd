extends TestCase
## F-34 (docs/09 §15.3.2): how a client learns the land of the generated
## map. The join fragment of TerrainNetModule (what the server describes,
## what a client accepts, what it refuses), ClientTerrain (the client's own
## generator gives the same rivers and trees as the server's, the two
## fragments in either order, another settings file means no terrain) and,
## over real ENet, a join that ends with a known terrain.

const SEED: int = 20261123
const CELL_M: float = 50.0
## The shipped world: 8 km x 8 km (F-35).
const HALF_M: float = 4000.0
const VERSION_2: int = ProceduralMapGenerator.FIRST_TERRAIN_VERSION
const MODULE_M: float = 1.0
const WORLD: String = "terrain_net_world"
const NEVER: float = 1.0e9

var _cluster: NetTestCluster = null


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	if _cluster != null:
		await _cluster.shutdown()
		_cluster = null
	GameLogger.set_capture(false)


func _settings() -> ProceduralMapSettings:
	return ProceduralMapSettings.load_or_null()


## The generator a server of the shipped 8 km world would have. `legacy`:
## {cell: generator version}; a value that is no version means version 1.
func _server_generator(legacy: Dictionary = {}) -> ProceduralMapGenerator:
	return ProceduralMapGenerator.new(_settings(), SEED, CELL_M, Vector2(-HALF_M, -HALF_M), Vector2(HALF_M, HALF_M), HALF_M, MODULE_M, legacy)


## What ProceduralMapService.describe_for_clients() gives for `generator`,
## as the join fragment.
func _fragment(generator: ProceduralMapGenerator) -> Dictionary:
	var ids: PackedStringArray = []
	var ids_2: PackedStringArray = []
	for cell: Vector2i in generator.legacy_cells():
		if generator.generator_version_of(cell) == VERSION_2:
			ids_2.append(WorldCellGrid.id_of(cell))
		else:
			ids.append(WorldCellGrid.id_of(cell))
	return ClientTerrain.describe({
		ProceduralMapService.KEY_WORLD_SEED: str(generator.world_seed),
		ProceduralMapService.KEY_GENERATOR_VERSION: ProceduralMapGenerator.GENERATOR_VERSION,
		ProceduralMapService.KEY_LEGACY_CELLS: ids,
		ProceduralMapService.KEY_LEGACY_CELLS_2: ids_2,
		"world_half_extent_m": HALF_M,
		"grid_module_m": MODULE_M,
		"fingerprint": generator.layout_fingerprint(),
		ClientTerrain.KEY_MAP_ID: BusanMapSettings.MAP_ID_PROCEDURAL,
		ClientTerrain.KEY_REGIONS: [],
	})


func _map(cell_m: float = CELL_M, half_m: float = HALF_M) -> ClientWorldMap:
	var settings: WorldCellSettings = WorldCellSettings.new()
	settings.cell_size_m = cell_m
	settings.bounds_min_m = Vector2(-half_m, -half_m)
	settings.bounds_max_m = Vector2(half_m, half_m)
	var map: ClientWorldMap = ClientWorldMap.new()
	map.apply(ClientWorldMap.describe(WorldCellGrid.new(settings)))
	return map


## A terrain bound to the shipped map layout, with the shipped settings.
func _terrain(settings: ProceduralMapSettings = null) -> ClientTerrain:
	var terrain: ClientTerrain = ClientTerrain.new(settings)
	terrain.bind_map(_map())
	return terrain


func _with(fragment: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy: Dictionary = fragment.duplicate(true)
	copy[key] = value
	return copy


## The first `count` cells with a river, looking along rows of the map.
func _river_cells(generator: ProceduralMapGenerator, count: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for z: int in range(generator.min_cell().y, generator.max_cell().y + 1):
		for x: int in range(generator.min_cell().x, generator.max_cell().x + 1):
			if not generator.river_mask(Vector2i(x, z)).is_empty():
				found.append(Vector2i(x, z))
				if found.size() >= count:
					return found
	return found


## A cell of a forest that has trees (Vector2i.MAX when there is none).
func _forest_cell(generator: ProceduralMapGenerator) -> Vector2i:
	for forest: Dictionary in generator.forests():
		var corner: Vector2i = forest[ProceduralMapGenerator.KEY_FOREST_CORNER]
		var terrain: ProceduralCellTerrain = generator.terrain_of(corner)
		if terrain.ground == ProceduralCellTerrain.Ground.FOREST and not terrain.trees.is_empty():
			return corner
	return Vector2i.MAX


func _assert_same_land(mine: ProceduralCellTerrain, theirs: ProceduralCellTerrain, what: String) -> void:
	assert_not_null(mine, what)
	if mine == null:
		return
	assert_eq(mine.cell, theirs.cell, what)
	assert_eq(mine.tiles_per_cell, theirs.tiles_per_cell, what)
	assert_eq(mine.ground, theirs.ground, what + ": ground")
	assert_eq(mine.road_sides, theirs.road_sides, what + ": streets")
	assert_eq(mine.road_tiles, theirs.road_tiles, what + ": street width")
	assert_true(mine.river == theirs.river, what + ": river and bridge tiles")
	assert_true(mine.trees == theirs.trees, what + ": trees")


# ------------------------------------------------------------ the fragment

func test_the_fragment_is_the_servers_description_with_the_legacy_cells_as_plain_lists() -> void:
	assert_eq(ClientTerrain.describe({}), {}, "no generated map, nothing to describe")
	var fragment: Dictionary = _fragment(_server_generator({Vector2i(3, -4): true, Vector2i(-7, 12): VERSION_2, Vector2i(60, -70): VERSION_2}))
	assert_eq(fragment.size(), ClientTerrain.FRAGMENT_KEY_COUNT)
	assert_eq(ClientTerrain.FRAGMENT_KEY_COUNT, 9, "F-35: the cells of generator version 2 have a list of their own; busan-phase0: the kind of map and its regions")
	assert_eq(fragment[ClientTerrain.KEY_MAP_ID], BusanMapSettings.MAP_ID_PROCEDURAL)
	assert_eq(fragment[ClientTerrain.KEY_REGIONS], [], "a procedural world has no region packs")
	assert_eq(fragment[ClientTerrain.KEY_WORLD_SEED], "20261123", "the seed travels as text: it does not fit a wire float")
	assert_eq(typeof(fragment[ClientTerrain.KEY_LEGACY_CELLS]), TYPE_ARRAY)
	assert_eq(fragment[ClientTerrain.KEY_LEGACY_CELLS], ["cell_3_-4"], "the cells that keep the plan of version 1")
	assert_eq(typeof(fragment[ClientTerrain.KEY_LEGACY_CELLS_2]), TYPE_ARRAY)
	assert_eq(fragment[ClientTerrain.KEY_LEGACY_CELLS_2], ["cell_-7_12", "cell_60_-70"], "the cells that keep the plan of version 2")
	assert_eq(ClientTerrain.fragment_error(fragment), "")
	# What the wire does to it changes nothing.
	assert_eq(ClientTerrain.fragment_error(bytes_to_var(var_to_bytes(fragment))), "")


func test_a_client_works_out_the_same_land_as_the_server() -> void:
	var plain: ProceduralMapGenerator = _server_generator()
	var rivers: Array[Vector2i] = _river_cells(plain, 2)
	assert_eq(rivers.size(), 2, "the shipped map has rivers")
	var forest: Vector2i = _forest_cell(plain)
	assert_ne(forest, Vector2i.MAX, "the shipped map has a forest with trees")
	if rivers.size() < 2 or forest == Vector2i.MAX:
		return
	# The second river cell is a legacy cell of this world: no river there.
	var server: ProceduralMapGenerator = _server_generator({rivers[1]: true})
	var terrain: ClientTerrain = _terrain()
	var changes: Array[int] = [0]
	terrain.changed.connect(func() -> void: changes[0] += 1)
	assert_false(terrain.is_known())
	assert_null(terrain.terrain_of(rivers[0]), "no terrain, no land")
	assert_eq(terrain.reason(), ClientTerrain.REASON_NO_GENERATED_MAP)
	assert_eq(terrain.apply(_fragment(server)), "")
	assert_true(terrain.is_known())
	assert_eq(terrain.reason(), "")
	assert_eq(changes[0], 1)
	assert_eq(terrain.fingerprint(), server.layout_fingerprint())
	assert_eq(terrain.grid_module_m(), MODULE_M)
	assert_true(terrain.generator() != server, "the client has a generator of its own")
	assert_true(server.terrain_of(rivers[0]).has_river())
	assert_true(server.terrain_of(rivers[0]).water_tile_count() > 0)
	_assert_same_land(terrain.terrain_of(rivers[0]), server.terrain_of(rivers[0]), "a river cell")
	_assert_same_land(terrain.terrain_of(forest), server.terrain_of(forest), "a forest cell")
	assert_true(plain.terrain_of(rivers[1]).has_river(), "without the legacy list the cell has a river")
	assert_false(terrain.terrain_of(rivers[1]).has_river(), "a legacy cell has none")
	assert_true(terrain.generator().is_legacy_cell(rivers[1]))
	_assert_same_land(terrain.terrain_of(rivers[1]), server.terrain_of(rivers[1]), "a legacy cell")
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(-40, -40), Vector2i(-80, -80), Vector2i(79, 79), Vector2i(12, 7), Vector2i(-63, 55), rivers[0] + Vector2i(1, 0), Vector2i(500, 500)]:
		_assert_same_land(terrain.terrain_of(cell), server.terrain_of(cell), "cell %s" % str(cell))
	# The same description again: nothing is worked out twice.
	assert_eq(terrain.apply(_fragment(server)), "")
	assert_eq(terrain.generator_build_count, 1)
	assert_eq(changes[0], 1)
	# A world made by generator version 2: its cells keep the land of version 2
	# (F-35), and the client learns which cells they are.
	var old_cells: Dictionary = {rivers[0]: VERSION_2, forest: VERSION_2, Vector2i(12, 7): VERSION_2, rivers[1]: true}
	var old_server: ProceduralMapGenerator = _server_generator(old_cells)
	var old_terrain: ClientTerrain = _terrain()
	assert_eq(old_terrain.apply(_fragment(old_server)), "")
	assert_true(old_terrain.is_known(), "reason: %s" % old_terrain.reason())
	assert_eq(old_terrain.fingerprint(), old_server.layout_fingerprint())
	assert_ne(old_server.layout_fingerprint(), server.layout_fingerprint(), "other legacy cells, another map")
	for cell: Vector2i in old_cells:
		var made_by: int = VERSION_2 if typeof(old_cells[cell]) == TYPE_INT else ProceduralMapGenerator.FIRST_VERSION
		assert_eq(old_terrain.generator().generator_version_of(cell), made_by, "cell %s keeps its version" % str(cell))
		_assert_same_land(old_terrain.terrain_of(cell), old_server.terrain_of(cell), "legacy cell %s" % str(cell))
	assert_eq(old_terrain.generator().generator_version_of(Vector2i(-63, 55)), ProceduralMapGenerator.GENERATOR_VERSION, "every other cell is of this version")


func test_an_empty_fragment_means_no_generated_map_and_is_no_error() -> void:
	var terrain: ClientTerrain = _terrain()
	assert_eq(terrain.apply({}), "")
	assert_false(terrain.is_known())
	assert_eq(terrain.reason(), ClientTerrain.REASON_NO_GENERATED_MAP)
	assert_eq(terrain.apply(_fragment(_server_generator())), "")
	assert_true(terrain.is_known())
	var changes: Array[int] = [0]
	terrain.changed.connect(func() -> void: changes[0] += 1)
	assert_eq(terrain.apply({}), "", "another server, without a generated map")
	assert_false(terrain.is_known())
	assert_null(terrain.generator())
	assert_eq(changes[0], 1)
	assert_eq(terrain.unusable_description_count, 0)


func test_a_fragment_that_is_not_a_description_is_refused() -> void:
	var good: Dictionary = _fragment(_server_generator())
	var missing: Dictionary = good.duplicate(true)
	missing.erase(ClientTerrain.KEY_FINGERPRINT)
	# What a server of protocol 23 sent: one list of legacy cells.
	var one_list: Dictionary = good.duplicate(true)
	one_list.erase(ClientTerrain.KEY_LEGACY_CELLS_2)
	# What a server of protocol 24 sent: no kind of map, no regions.
	var no_map: Dictionary = good.duplicate(true)
	no_map.erase(ClientTerrain.KEY_MAP_ID)
	no_map.erase(ClientTerrain.KEY_REGIONS)
	var sha: String = "a".repeat(64)
	var cases: Dictionary[String, Array] = {
		ClientTerrain.REASON_BAD_FRAGMENT: [missing, one_list, no_map, _with(good, "extra", 1), {"world_seed": "5"}],
		ClientTerrain.REASON_BAD_MAP: [
			_with(good, ClientTerrain.KEY_MAP_ID, "atlantis"),
			_with(good, ClientTerrain.KEY_MAP_ID, ""),
			_with(good, ClientTerrain.KEY_MAP_ID, 3),
		],
		ClientTerrain.REASON_BAD_REGIONS: [
			_with(good, ClientTerrain.KEY_REGIONS, [["some_region", 1, sha]]),
			_with(good, ClientTerrain.KEY_REGIONS, "none"),
			_with(_with(good, ClientTerrain.KEY_MAP_ID, BusanMapSettings.MAP_ID_BUSAN), ClientTerrain.KEY_REGIONS, []),
			_with(_with(good, ClientTerrain.KEY_MAP_ID, BusanMapSettings.MAP_ID_BUSAN), ClientTerrain.KEY_REGIONS, [["some_region", 1]]),
			_with(_with(good, ClientTerrain.KEY_MAP_ID, BusanMapSettings.MAP_ID_BUSAN), ClientTerrain.KEY_REGIONS, [["Some Region", 1, sha]]),
			_with(_with(good, ClientTerrain.KEY_MAP_ID, BusanMapSettings.MAP_ID_BUSAN), ClientTerrain.KEY_REGIONS, [["some_region", 0, sha]]),
			_with(_with(good, ClientTerrain.KEY_MAP_ID, BusanMapSettings.MAP_ID_BUSAN), ClientTerrain.KEY_REGIONS, [["some_region", 1.0, sha]]),
			_with(_with(good, ClientTerrain.KEY_MAP_ID, BusanMapSettings.MAP_ID_BUSAN), ClientTerrain.KEY_REGIONS, [["some_region", 1, "abc"]]),
			_with(_with(good, ClientTerrain.KEY_MAP_ID, BusanMapSettings.MAP_ID_BUSAN), ClientTerrain.KEY_REGIONS, [["some_region", 1, sha.to_upper()]]),
			_with(_with(good, ClientTerrain.KEY_MAP_ID, BusanMapSettings.MAP_ID_BUSAN), ClientTerrain.KEY_REGIONS, [["some_region", 1, sha], ["some_region", 1, sha]]),
			_with(_with(good, ClientTerrain.KEY_MAP_ID, BusanMapSettings.MAP_ID_BUSAN), ClientTerrain.KEY_REGIONS, [{"id": "some_region"}]),
		],
		ClientTerrain.REASON_BAD_SEED: [
			_with(good, ClientTerrain.KEY_WORLD_SEED, SEED),
			_with(good, ClientTerrain.KEY_WORLD_SEED, float(SEED)),
			_with(good, ClientTerrain.KEY_WORLD_SEED, ""),
			_with(good, ClientTerrain.KEY_WORLD_SEED, "0"),
			_with(good, ClientTerrain.KEY_WORLD_SEED, "-5"),
			_with(good, ClientTerrain.KEY_WORLD_SEED, "+5"),
			_with(good, ClientTerrain.KEY_WORLD_SEED, "007"),
			_with(good, ClientTerrain.KEY_WORLD_SEED, " 7"),
			_with(good, ClientTerrain.KEY_WORLD_SEED, "1e3"),
			_with(good, ClientTerrain.KEY_WORLD_SEED, "12.0"),
			_with(good, ClientTerrain.KEY_WORLD_SEED, "seed"),
			_with(good, ClientTerrain.KEY_WORLD_SEED, str(ProceduralMapSettings.MAX_WORLD_SEED + 1)),
			_with(good, ClientTerrain.KEY_WORLD_SEED, "99999999999999999999999999"),
			_with(good, ClientTerrain.KEY_WORLD_SEED, null),
		],
		ClientTerrain.REASON_BAD_VERSION: [
			_with(good, ClientTerrain.KEY_GENERATOR_VERSION, 0),
			_with(good, ClientTerrain.KEY_GENERATOR_VERSION, -2),
			_with(good, ClientTerrain.KEY_GENERATOR_VERSION, 2.0),
			_with(good, ClientTerrain.KEY_GENERATOR_VERSION, "2"),
		],
		ClientTerrain.REASON_BAD_SIZE: [
			_with(good, ClientTerrain.KEY_HALF_EXTENT, 0.0),
			_with(good, ClientTerrain.KEY_HALF_EXTENT, -2000.0),
			_with(good, ClientTerrain.KEY_HALF_EXTENT, NAN),
			_with(good, ClientTerrain.KEY_HALF_EXTENT, INF),
			_with(good, ClientTerrain.KEY_HALF_EXTENT, "2000"),
			_with(good, ClientTerrain.KEY_MODULE, 0.0),
			_with(good, ClientTerrain.KEY_MODULE, -1.0),
			_with(good, ClientTerrain.KEY_MODULE, NAN),
			_with(good, ClientTerrain.KEY_MODULE, [1.0]),
		],
		ClientTerrain.REASON_BAD_FINGERPRINT: [
			_with(good, ClientTerrain.KEY_FINGERPRINT, ""),
			_with(good, ClientTerrain.KEY_FINGERPRINT, "abc"),
			_with(good, ClientTerrain.KEY_FINGERPRINT, "z".repeat(ClientTerrain.FINGERPRINT_LENGTH)),
			_with(good, ClientTerrain.KEY_FINGERPRINT, 12),
		],
		ClientTerrain.REASON_BAD_LEGACY_CELLS: [
			_with(good, ClientTerrain.KEY_LEGACY_CELLS, "cell_0_0"),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS, PackedStringArray(["cell_0_0"])),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS, [7]),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS, [Vector2i(0, 0)]),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS, ["cell_01_2"]),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS, ["cell_1"]),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS, ["cell_1_2", "cell_1_2"]),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS, null),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS_2, "cell_0_0"),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS_2, PackedStringArray(["cell_0_0"])),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS_2, [7]),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS_2, ["cell_1"]),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS_2, ["cell_1_2", "cell_1_2"]),
			_with(good, ClientTerrain.KEY_LEGACY_CELLS_2, null),
			# A cell is made by one version: not in both lists.
			_with(_with(good, ClientTerrain.KEY_LEGACY_CELLS, ["cell_1_2", "cell_3_4"]), ClientTerrain.KEY_LEGACY_CELLS_2, ["cell_5_6", "cell_1_2"]),
		],
	}
	assert_eq(ClientTerrain.fragment_error("not a dictionary"), ClientTerrain.REASON_BAD_FRAGMENT)
	for expected: String in cases:
		for index: int in range(cases[expected].size()):
			var bad: Dictionary = cases[expected][index]
			var what: String = "%s #%d" % [expected, index]
			assert_eq(ClientTerrain.fragment_error(bad), expected, what)
			var terrain: ClientTerrain = _terrain()
			assert_eq(terrain.apply(bad), expected, what)
			assert_false(terrain.is_known(), what)
			assert_eq(terrain.reason(), expected, what)
			assert_eq(terrain.generator_build_count, 0, what + ": nothing is worked out from a refused fragment")
	# A refused fragment after a good one: the terrain is unknown again.
	var known: ClientTerrain = _terrain()
	assert_eq(known.apply(good), "")
	assert_true(known.is_known())
	assert_eq(known.apply(_with(good, ClientTerrain.KEY_WORLD_SEED, "0")), ClientTerrain.REASON_BAD_SEED)
	assert_false(known.is_known())
	assert_null(known.terrain_of(Vector2i(0, 0)))


func test_too_many_legacy_cells_are_refused_before_any_is_read() -> void:
	var good: Dictionary = _fragment(_server_generator())
	var many: Array = []
	many.resize(ClientTerrain.MAX_LEGACY_CELLS + 1)
	many.fill("cell_0_0")
	assert_eq(ClientTerrain.fragment_error(_with(good, ClientTerrain.KEY_LEGACY_CELLS, many)), ClientTerrain.REASON_BAD_LEGACY_CELLS)
	assert_eq(ClientTerrain.fragment_error(_with(good, ClientTerrain.KEY_LEGACY_CELLS_2, many)), ClientTerrain.REASON_BAD_LEGACY_CELLS)
	# The limit is for both lists together.
	var side: int = ceili(sqrt(float(ClientTerrain.MAX_LEGACY_CELLS)))
	var most: Array = []
	for index: int in range(ClientTerrain.MAX_LEGACY_CELLS - 1):
		@warning_ignore("integer_division")
		most.append(WorldCellGrid.id_of(Vector2i(index % side, index / side)))
	# (Not _with(): it would copy the long list.)
	var full: Dictionary = good.duplicate()
	full[ClientTerrain.KEY_LEGACY_CELLS] = most
	full[ClientTerrain.KEY_LEGACY_CELLS_2] = ["cell_-1_-1"]
	assert_eq(ClientTerrain.fragment_error(full), "", "as many as the limit, in two lists")
	full[ClientTerrain.KEY_LEGACY_CELLS_2] = ["cell_-1_-1", "cell_-1_-2"]
	assert_eq(ClientTerrain.fragment_error(full), ClientTerrain.REASON_BAD_LEGACY_CELLS, "one more than the limit, counted over both lists")


# ------------------------------------------------------------ a map that may be wrong is not drawn

func test_another_settings_file_or_another_build_means_no_terrain() -> void:
	var server: ProceduralMapGenerator = _server_generator()
	var fragment: Dictionary = _fragment(server)
	# A client whose shipped settings differ in one number of the land.
	var other: ProceduralMapSettings = _settings().duplicate() as ProceduralMapSettings
	other.forest_center_tree_percent += 1
	var terrain: ClientTerrain = _terrain(other)
	var logged_before: int = GameLogger.captured_lines().size()
	assert_eq(terrain.apply(fragment), "", "the fragment itself is fine")
	assert_false(terrain.is_known())
	assert_eq(terrain.reason(), ClientTerrain.REASON_FINGERPRINT_MISMATCH)
	assert_null(terrain.generator())
	assert_null(terrain.terrain_of(Vector2i(0, 0)))
	assert_eq(terrain.unusable_description_count, 1)
	var lines: PackedStringArray = GameLogger.captured_lines().slice(logged_before)
	assert_eq(lines.size(), 1, "one warning")
	if lines.size() == 1:
		assert_contains(lines[0], ClientTerrain.REASON_FINGERPRINT_MISMATCH)
	# The same description again: no second warning, nothing worked out twice.
	assert_eq(terrain.apply(fragment), "")
	assert_false(terrain.is_known())
	# A server whose generator says something else about the same seed.
	var same: ClientTerrain = _terrain()
	assert_eq(same.apply(_with(fragment, ClientTerrain.KEY_FINGERPRINT, "0".repeat(ClientTerrain.FINGERPRINT_LENGTH))), "")
	assert_eq(same.reason(), ClientTerrain.REASON_FINGERPRINT_MISMATCH)
	# A server of a later generator version: not even tried.
	assert_eq(same.apply(_with(fragment, ClientTerrain.KEY_GENERATOR_VERSION, ProceduralMapGenerator.GENERATOR_VERSION + 1)), "")
	assert_eq(same.reason(), ClientTerrain.REASON_VERSION_MISMATCH)
	assert_eq(same.generator_build_count, 1)
	# Another seed, another size of the play area, other legacy cells.
	for changed: Dictionary in [_with(fragment, ClientTerrain.KEY_WORLD_SEED, str(SEED + 1)), _with(fragment, ClientTerrain.KEY_HALF_EXTENT, HALF_M - CELL_M), _with(fragment, ClientTerrain.KEY_LEGACY_CELLS, ["cell_5_5"]), _with(fragment, ClientTerrain.KEY_LEGACY_CELLS_2, ["cell_5_5"])]:
		assert_eq(same.apply(changed), "")
		assert_eq(same.reason(), ClientTerrain.REASON_FINGERPRINT_MISMATCH)
	assert_eq(same.apply(fragment), "")
	assert_true(same.is_known(), "and the right description is taken afterwards")
	# The same legacy cell said to be of another version: another map.
	var as_version_1: Dictionary = _fragment(_server_generator({Vector2i(5, 5): true}))
	assert_eq(same.apply(as_version_1), "")
	assert_true(same.is_known())
	var moved: Dictionary = _with(_with(as_version_1, ClientTerrain.KEY_LEGACY_CELLS, []), ClientTerrain.KEY_LEGACY_CELLS_2, ["cell_5_5"])
	assert_eq(same.apply(moved), "")
	assert_eq(same.reason(), ClientTerrain.REASON_FINGERPRINT_MISMATCH)


func test_a_description_the_client_could_not_afford_is_not_worked_out() -> void:
	var fragment: Dictionary = _fragment(_server_generator())
	# Tiles of a centimetre: 5000 x 5000 bytes per river cell.
	var tiny: ClientTerrain = _terrain()
	assert_eq(tiny.apply(_with(fragment, ClientTerrain.KEY_MODULE, 0.01)), "")
	assert_eq(tiny.reason(), ClientTerrain.REASON_BAD_TILE_SIZE)
	assert_eq(tiny.generator_build_count, 0)
	# A map of 600 x 600 cells.
	var vast: ClientTerrain = ClientTerrain.new()
	vast.bind_map(_map(CELL_M, CELL_M * 300.0))
	assert_eq(vast.apply(fragment), "")
	assert_eq(vast.reason(), ClientTerrain.REASON_MAP_TOO_LARGE)
	assert_eq(vast.generator_build_count, 0)
	# More legacy cells than the map has cells.
	var small: ClientTerrain = ClientTerrain.new()
	small.bind_map(_map(CELL_M, CELL_M))
	assert_eq(small.apply(_with(fragment, ClientTerrain.KEY_LEGACY_CELLS, ["cell_0_0", "cell_0_1", "cell_1_0", "cell_1_1", "cell_2_2"])), "")
	assert_eq(small.reason(), ClientTerrain.REASON_TOO_MANY_LEGACY_CELLS)
	# The two lists are counted together.
	var both: ClientTerrain = ClientTerrain.new()
	both.bind_map(_map(CELL_M, CELL_M))
	assert_eq(both.apply(_with(_with(fragment, ClientTerrain.KEY_LEGACY_CELLS, ["cell_0_0", "cell_0_1", "cell_1_0"]), ClientTerrain.KEY_LEGACY_CELLS_2, ["cell_1_1", "cell_2_2"])), "")
	assert_eq(both.reason(), ClientTerrain.REASON_TOO_MANY_LEGACY_CELLS)
	assert_eq(both.generator_build_count, 0)
	# A cell size that is no whole number of tiles: the generator places nothing.
	var odd: ClientTerrain = ClientTerrain.new()
	odd.bind_map(_map(12.5, 100.0))
	assert_eq(odd.apply(_with(fragment, ClientTerrain.KEY_MODULE, 2.0)), "")
	assert_eq(odd.reason(), ClientTerrain.REASON_GENERATOR_UNUSABLE)
	assert_false(odd.is_known())


# ------------------------------------------------------------ the two fragments

func test_the_description_and_the_map_layout_may_come_in_either_order() -> void:
	var fragment: Dictionary = _fragment(_server_generator())
	var layout: Dictionary = ClientWorldMap.describe(_map().grid)
	# The description first: it waits for the layout.
	var map: ClientWorldMap = ClientWorldMap.new()
	var terrain: ClientTerrain = ClientTerrain.new()
	terrain.bind_map(map)
	var changes: Array[int] = [0]
	terrain.changed.connect(func() -> void: changes[0] += 1)
	assert_eq(terrain.apply(fragment), "")
	assert_false(terrain.is_known())
	assert_eq(terrain.reason(), ClientTerrain.REASON_WAITING_FOR_MAP)
	assert_eq(terrain.unusable_description_count, 0, "waiting is no failure")
	assert_eq(map.apply(layout), "")
	assert_true(terrain.is_known(), "the layout arrived: the terrain is worked out")
	assert_eq(terrain.generator_build_count, 1)
	# The same layout again (a second join of the same server): nothing new.
	var before: int = changes[0]
	assert_eq(map.apply(layout), "")
	assert_eq(terrain.apply(fragment), "")
	assert_true(terrain.is_known())
	assert_eq(terrain.generator_build_count, 1)
	assert_eq(changes[0], before)
	# Another layout under the same description: that is another map.
	assert_eq(map.apply(ClientWorldMap.describe(_map(CELL_M, HALF_M - CELL_M * 4.0).grid)), "")
	assert_false(terrain.is_known(), "the old terrain is never kept for a new layout")
	assert_eq(terrain.reason(), ClientTerrain.REASON_FINGERPRINT_MISMATCH)
	# The layout is withdrawn: the description waits again.
	map.clear()
	assert_eq(terrain.reason(), ClientTerrain.REASON_WAITING_FOR_MAP)
	assert_eq(map.apply(layout), "")
	assert_true(terrain.is_known())
	# The layout first, then the description (the order of a real join).
	var second: ClientTerrain = ClientTerrain.new()
	second.bind_map(_map())
	assert_eq(second.apply(fragment), "")
	assert_true(second.is_known())
	# No layout at all: nothing is ever worked out.
	var alone: ClientTerrain = ClientTerrain.new()
	assert_eq(alone.apply(fragment), "")
	assert_eq(alone.reason(), ClientTerrain.REASON_WAITING_FOR_MAP)
	assert_eq(alone.generator_build_count, 0)


# ------------------------------------------------------------ the module

func test_the_module_counts_refused_fragments_and_not_empty_ones() -> void:
	var module: TerrainNetModule = TerrainNetModule.new()
	assert_eq(str(module.name), "TerrainNet")
	assert_eq(module.build_join_fragment("anybody"), {}, "no server world, no description")
	module.apply_join_fragment({})
	assert_eq(module.rejected_fragment_count, 0)
	var logged_before: int = GameLogger.captured_lines().size()
	module.apply_join_fragment({"world_seed": "1"})
	assert_eq(module.rejected_fragment_count, 1)
	assert_eq(GameLogger.captured_lines().size(), logged_before + 1, "a refused fragment is logged")
	assert_false(module.client_terrain.is_known())
	module.apply_join_fragment(_fragment(_server_generator()))
	assert_eq(module.rejected_fragment_count, 1)
	assert_eq(module.client_terrain.reason(), ClientTerrain.REASON_WAITING_FOR_MAP, "outside a network service there is no map layout")
	module.free()


## The shipped composition with the generated map; nothing that could hurt
## or move while the test runs.
func _config(with_map: bool) -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.respawn_delay_sec = NEVER
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.dev_seed = DevWorldSeed.new()
	config.procedural_map = _settings() if with_map else null
	return config


func _start(config: CompositionConfig) -> ServerWorld:
	var network_settings: NetworkSettings = NetworkSettings.new()
	network_settings.autosave_interval_sec = 0.0
	_cluster = NetTestCluster.new(tree, network_settings, config)
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	if world == null:
		return null
	world.seed_new_world(DevWorldSeed.new())
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(WorldCellStore.new())
	return world if _cluster.start_server(world, null) == OK else null


func test_a_client_that_joins_works_out_the_servers_land() -> void:
	var world: ServerWorld = _start(_config(true))
	assert_not_null(world)
	if world == null:
		return
	var service: ProceduralMapService = world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService
	var server: ProceduralMapGenerator = service.generator()
	assert_not_null(server)
	var fragment: Dictionary = (_cluster.server.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule).build_join_fragment("anybody")
	assert_eq(ClientTerrain.fragment_error(fragment), "", "what the server sends is what a client accepts")
	assert_eq(fragment[ClientTerrain.KEY_WORLD_SEED], str(service.world_seed()))
	assert_eq(fragment[ClientTerrain.KEY_FINGERPRINT], server.layout_fingerprint())
	var client: NetworkService = await _cluster.join_client("alice")
	assert_not_null(client)
	if client == null:
		return
	var module: TerrainNetModule = client.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule
	assert_not_null(module)
	assert_eq(module.rejected_fragment_count, 0)
	var terrain: ClientTerrain = module.client_terrain
	assert_true(terrain.is_known(), "reason: %s" % terrain.reason())
	assert_eq(terrain.fingerprint(), server.layout_fingerprint())
	assert_eq(terrain.generator_build_count, 1)
	assert_eq(terrain.unusable_description_count, 0)
	assert_true((client.get_module(WorldCellNetModule.MODULE_NAME) as WorldCellNetModule).client_map.is_known())
	var rivers: Array[Vector2i] = _river_cells(server, 1)
	assert_eq(rivers.size(), 1)
	assert_eq(server.max_cell(), Vector2i(79, 79), "the shipped world is 8 km wide")
	for cell: Vector2i in rivers + [Vector2i(0, 0), Vector2i(20, -13), Vector2i(-72, 66)]:
		_assert_same_land(terrain.terrain_of(cell), server.terrain_of(cell), "cell %s" % str(cell))
	# The server's own module never works anything out.
	assert_false((_cluster.server.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule).client_terrain.is_known())


func test_a_server_without_a_generated_map_leaves_the_terrain_unknown() -> void:
	var world: ServerWorld = _start(_config(false))
	assert_not_null(world)
	if world == null:
		return
	assert_eq((_cluster.server.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule).build_join_fragment("anybody"), {})
	var logged_before: int = GameLogger.captured_lines().size()
	var client: NetworkService = await _cluster.join_client("alice")
	assert_not_null(client)
	if client == null:
		return
	var module: TerrainNetModule = client.get_module(TerrainNetModule.MODULE_NAME) as TerrainNetModule
	assert_false(module.client_terrain.is_known())
	assert_eq(module.client_terrain.reason(), ClientTerrain.REASON_NO_GENERATED_MAP)
	assert_eq(module.rejected_fragment_count, 0)
	assert_eq(module.client_terrain.generator_build_count, 0)
	for line: String in GameLogger.captured_lines().slice(logged_before):
		assert_not_contains(line, TerrainNetModule.MODULE_NAME, "no generated map is nothing to warn about")
		assert_not_contains(line, "client_terrain_build", "no generated map is nothing to warn about")
