extends TestCase
## F-34 measurements: what the client's terrain costs on the CPU. Working
## the land out at the join (the client's own generator and its
## fingerprint), one forest cell, one river cell, and everything within the
## shipped radius. Headless: nodes, meshes and MultiMeshes are made, nothing
## is rendered, so GPU and frame cost are NOT measured here. The numbers
## are printed; real time only warns (docs/12 §1.1, assert_time_bound).

const SEED: int = 20261123
const CELL_M: float = 50.0
## The shipped world: 8 km x 8 km (F-35).
const HALF_M: float = 4000.0
const MODULE_M: float = 1.0
const USEC_PER_MSEC: float = 1000.0
const MAX_UPDATES: int = 1000
## Cells around a forest that are looked at for the one with most trees.
const FOREST_SEARCH_CELLS: int = 2
## Provisional bounds: one frame at 60 Hz is 16.7 ms.
const JOIN_BOUND_MS: float = 250.0
const CELL_BOUND_MS: float = 8.0
const UPDATE_BOUND_MS: float = 8.0

var _parent: Node3D = null


func before_each() -> void:
	GameLogger.set_capture(true)
	_parent = Node3D.new()


func after_each() -> void:
	if is_instance_valid(_parent):
		_parent.free()
	_parent = null
	GameLogger.set_capture(false)


func _ms_since(started_usec: int) -> float:
	return float(Time.get_ticks_usec() - started_usec) / USEC_PER_MSEC


func _server_generator() -> ProceduralMapGenerator:
	return ProceduralMapGenerator.new(ProceduralMapSettings.load_or_null(), SEED, CELL_M, Vector2(-HALF_M, -HALF_M), Vector2(HALF_M, HALF_M), HALF_M, MODULE_M)


func _fragment(generator: ProceduralMapGenerator) -> Dictionary:
	return ClientTerrain.describe({
		ProceduralMapService.KEY_WORLD_SEED: str(generator.world_seed),
		ProceduralMapService.KEY_GENERATOR_VERSION: ProceduralMapGenerator.GENERATOR_VERSION,
		ProceduralMapService.KEY_LEGACY_CELLS: PackedStringArray(),
		ProceduralMapService.KEY_LEGACY_CELLS_2: PackedStringArray(),
		"world_half_extent_m": HALF_M,
		"grid_module_m": MODULE_M,
		"fingerprint": generator.layout_fingerprint(),
		ClientTerrain.KEY_MAP_ID: BusanMapSettings.MAP_ID_PROCEDURAL,
		ClientTerrain.KEY_REGIONS: [],
	})


func _map() -> ClientWorldMap:
	var settings: WorldCellSettings = WorldCellSettings.new()
	settings.cell_size_m = CELL_M
	settings.bounds_min_m = Vector2(-HALF_M, -HALF_M)
	settings.bounds_max_m = Vector2(HALF_M, HALF_M)
	var map: ClientWorldMap = ClientWorldMap.new()
	map.apply(ClientWorldMap.describe(WorldCellGrid.new(settings)))
	return map


func _middle(cell: Vector2i) -> Vector3:
	return Vector3((float(cell.x) + 0.5) * CELL_M, 0.0, (float(cell.y) + 0.5) * CELL_M)


## The forest cell with most trees near the middle of a forest.
func _densest_forest_cell(generator: ProceduralMapGenerator) -> Vector2i:
	var best: Vector2i = Vector2i.MAX
	var most: int = 0
	for forest: Dictionary in generator.forests():
		var corner: Vector2i = forest[ProceduralMapGenerator.KEY_FOREST_CORNER]
		for x: int in range(corner.x - FOREST_SEARCH_CELLS, corner.x + FOREST_SEARCH_CELLS):
			for z: int in range(corner.y - FOREST_SEARCH_CELLS, corner.y + FOREST_SEARCH_CELLS):
				var trees: int = generator.terrain_of(Vector2i(x, z)).trees.size()
				if trees > most:
					most = trees
					best = Vector2i(x, z)
	return best


## The river cell with most water and bridge tiles in a few rows of the map.
func _widest_river_cell(generator: ProceduralMapGenerator) -> Vector2i:
	var best: Vector2i = Vector2i.MAX
	var most: int = 0
	for z: int in range(generator.min_cell().y + 4, generator.max_cell().y - 3):
		for x: int in range(generator.min_cell().x + 4, generator.max_cell().x - 3):
			var mask: PackedByteArray = generator.river_mask(Vector2i(x, z))
			var wet: int = mask.size() - mask.count(ProceduralCellTerrain.LAND) if not mask.is_empty() else 0
			if wet > most:
				most = wet
				best = Vector2i(x, z)
	return best


## Builds one cell alone (radius 0) `rounds` times; the median in ms.
func _one_cell_ms(terrain: ClientTerrain, cell: Vector2i, rounds: int) -> float:
	var looks: TerrainPresentationSettings = TerrainPresentationSettings.load_or_default().duplicate() as TerrainPresentationSettings
	looks.radius_cells = 0
	looks.keep_margin_cells = 0
	looks.cells_built_per_frame = 1
	var samples: Array[float] = []
	for round_index: int in range(rounds):
		var visuals: TerrainVisuals = TerrainVisuals.new(_parent, looks)
		visuals.bind(terrain)
		var started: int = Time.get_ticks_usec()
		visuals.update(_middle(cell))
		samples.append(_ms_since(started))
		visuals.root().free()
	samples.sort()
	@warning_ignore("integer_division")
	return samples[samples.size() / 2]


## Builds everything around `cell` with the shipped looks and prints it.
func _measure_radius(terrain: ClientTerrain, cell: Vector2i, what: String) -> void:
	var looks: TerrainPresentationSettings = TerrainPresentationSettings.load_or_default()
	var visuals: TerrainVisuals = TerrainVisuals.new(_parent, looks)
	visuals.bind(terrain)
	var total: float = 0.0
	var worst: float = 0.0
	var updates: int = 0
	for attempt: int in range(MAX_UPDATES):
		var started: int = Time.get_ticks_usec()
		var built: int = visuals.update(_middle(cell))
		if built == 0:
			break
		var took: float = _ms_since(started)
		total += took
		worst = maxf(worst, took)
		updates += 1
	print("[measure] f34 visuals, full radius %d (%d cells) around %s: %.3f ms in %d updates of %d cells (worst update %.3f ms); %d nodes, %d tree instances, %d rectangles" % [looks.radius_cells, visuals.cell_count(), what, total, updates, looks.cells_built_per_frame, worst, visuals.node_count(), visuals.tree_instance_count(), visuals.quad_count()])
	assert_time_bound(worst, UPDATE_BOUND_MS, "f34 worst terrain update around %s" % what)
	# Walking one cell on: what one step over a cell border costs.
	var started_step: int = Time.get_ticks_usec()
	var stepped: int = 0
	for attempt: int in range(MAX_UPDATES):
		var built: int = visuals.update(_middle(cell + Vector2i(1, 0)))
		if built == 0:
			break
		stepped += built
	print("[measure] f34 visuals, one cell further from %s: %.3f ms for %d new cells" % [what, _ms_since(started_step), stepped])
	visuals.root().free()


func test_measure_the_clients_terrain() -> void:
	var server: ProceduralMapGenerator = _server_generator()
	var started: int = Time.get_ticks_usec()
	var text: String = server.layout_fingerprint()
	print("[measure] f34 layout fingerprint (the server makes one per join, the client one per description): %.3f ms" % _ms_since(started))
	assert_eq(text.length(), ClientTerrain.FINGERPRINT_LENGTH)
	var fragment: Dictionary = _fragment(server)
	print("[measure] f34 join fragment TerrainNet: %d bytes as a Variant" % var_to_bytes(fragment).size())
	var terrain: ClientTerrain = ClientTerrain.new()
	terrain.bind_map(_map())
	started = Time.get_ticks_usec()
	terrain.apply(fragment)
	var join_ms: float = _ms_since(started)
	assert_true(terrain.is_known())
	print("[measure] f34 client works the terrain out at the join (settings, generator of the 8 km map, fingerprint), once: %.3f ms" % join_ms)
	assert_time_bound(join_ms, JOIN_BOUND_MS, "f34 terrain at the join")
	var generator: ProceduralMapGenerator = terrain.generator()

	var forest: Vector2i = _densest_forest_cell(generator)
	assert_ne(forest, Vector2i.MAX)
	started = Time.get_ticks_usec()
	var forest_land: ProceduralCellTerrain = terrain.terrain_of(forest)
	var forest_land_ms: float = _ms_since(started)
	var forest_ms: float = _one_cell_ms(terrain, forest, 9)
	print("[measure] f34 visuals, one forest cell (%d trees): %.3f ms (median of 9; the land alone, first time: %.3f ms)" % [forest_land.trees.size(), forest_ms, forest_land_ms])
	assert_time_bound(forest_ms, CELL_BOUND_MS, "f34 one forest cell")

	var river: Vector2i = _widest_river_cell(generator)
	assert_ne(river, Vector2i.MAX)
	started = Time.get_ticks_usec()
	var river_land: ProceduralCellTerrain = terrain.terrain_of(river)
	var river_land_ms: float = _ms_since(started)
	var river_rects: int = TerrainPresentation.kind_rects(river_land.river, river_land.tiles_per_cell, ProceduralCellTerrain.WATER).size() + TerrainPresentation.kind_rects(river_land.river, river_land.tiles_per_cell, ProceduralCellTerrain.BRIDGE).size()
	var river_ms: float = _one_cell_ms(terrain, river, 9)
	print("[measure] f34 visuals, one river cell (%d water and %d bridge tiles in %d rectangles, %d trees): %.3f ms (median of 9; the land alone, first time: %.3f ms)" % [river_land.water_tile_count(), river_land.bridge_tile_count(), river_rects, river_land.trees.size(), river_ms, river_land_ms])
	assert_time_bound(river_ms, CELL_BOUND_MS, "f34 one river cell")

	_measure_radius(terrain, forest, "the densest forest cell")
	_measure_radius(terrain, river, "the widest river cell")
	var town: Dictionary = generator.towns()[0] if not generator.towns().is_empty() else {}
	if not town.is_empty():
		_measure_radius(terrain, town[ProceduralMapGenerator.KEY_TOWN_CORNER] as Vector2i, "a town crossing")
