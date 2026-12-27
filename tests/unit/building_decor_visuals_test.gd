extends TestCase
## Exercises the shipped plans, loaded geometry, and real decoration streaming.

const SEED: int = 777
const CELL_M: float = 50.0
## A 4 km world: the old middle square of the shipped 8 km world (F-35),
## with nothing around it. Its largest town has farms beside its roads.
const HALF_M: float = 2000.0
const MODULE_M: float = 1.0
const MAX_UPDATES: int = 200

var _parent: Node3D
var _map: ClientWorldMap
var _terrain: ClientTerrain


func before_each() -> void:
	_parent = Node3D.new()
	var settings: WorldCellSettings = WorldCellSettings.new()
	settings.cell_size_m = CELL_M
	settings.bounds_min_m = Vector2.ONE * -HALF_M
	settings.bounds_max_m = Vector2.ONE * HALF_M
	_map = ClientWorldMap.new()
	_map.apply(ClientWorldMap.describe(WorldCellGrid.new(settings)))
	var source: ProceduralMapGenerator = ProceduralMapGenerator.new(ProceduralMapSettings.load_or_null(), SEED,
		CELL_M, settings.bounds_min_m, settings.bounds_max_m, HALF_M, MODULE_M)
	_terrain = ClientTerrain.new()
	_terrain.bind_map(_map)
	_terrain.apply(ClientTerrain.describe({
		ClientTerrain.KEY_WORLD_SEED: str(SEED),
		ClientTerrain.KEY_GENERATOR_VERSION: ProceduralMapGenerator.GENERATOR_VERSION,
		ClientTerrain.KEY_LEGACY_CELLS: PackedStringArray(),
		ClientTerrain.KEY_LEGACY_CELLS_2: PackedStringArray(),
		ClientTerrain.KEY_HALF_EXTENT: HALF_M,
		ClientTerrain.KEY_MODULE: MODULE_M,
		ClientTerrain.KEY_FINGERPRINT: source.layout_fingerprint(),
		ClientTerrain.KEY_MAP_ID: BusanMapSettings.MAP_ID_PROCEDURAL,
		ClientTerrain.KEY_REGIONS: [],
	}))


func after_each() -> void:
	_parent.free()


func test_cpu_town_radius() -> void:
	var generator: ProceduralMapGenerator = _terrain.generator()
	# Centre of a generated town outside the hand map's reserved area.
	var cell: Vector2i = _town_center(generator)
	var focus: Vector3 = TerrainPresentation.cell_origin(cell, CELL_M) + Vector3(25, 0, 25)
	var looks: TerrainPresentationSettings = TerrainPresentationSettings.load_or_default()
	var visuals: BuildingDecorVisuals = BuildingDecorVisuals.new(_parent, looks, _map, _terrain, null, null, MODULE_M)
	var total: int = 0
	var worst: int = 0
	var updates: int = 0
	for _frame: int in range(MAX_UPDATES):
		var started: int = Time.get_ticks_usec()
		visuals.update(focus)
		var elapsed: int = Time.get_ticks_usec() - started
		total += elapsed
		worst = maxi(worst, elapsed)
		updates += 1
		if visuals.pending_count() == 0:
			break
	var counts: Dictionary[String, int] = visuals.counts()
	print("[measure] building decor seed %d, town cell %s, radius %d: %.3f ms in %d updates, worst %.3f ms; %s" %
		[SEED, cell, looks.radius_cells, total / 1000.0, updates, worst / 1000.0, counts])
	assert_time_bound(worst / 1000.0, 8.0, "worst town building decoration update")
	assert_eq(visuals.pending_count(), 0)
	assert_eq(counts["cells"], 49)
	assert_true(counts["roofs"] > counts["floors"] and counts["floors"] > 0)
	assert_true(counts["roof_batches"] < counts["roofs"])
	assert_true(counts["roof_parts"] >= counts["roofs"] and counts["exterior"] > 0)
	assert_true(counts["props"] > 0 and counts["batches"] < counts["props"] + counts["floors"])
	var expected: int = 0
	for near: Vector2i in TerrainPresentation.wanted_cells(cell, 1, generator.min_cell(), generator.max_cell()):
		expected += generator.plan_cell(near).buildings.size()
	assert_eq(counts["floors"], expected)


func test_yards_stream_in_cell_batches_and_measure_cell_entry() -> void:
	var generator: ProceduralMapGenerator = _terrain.generator()
	var center: Vector2i = _town_center(generator)
	var cell: Vector2i = center
	var houses: int = 0
	for candidate: Vector2i in TerrainPresentation.wanted_cells(center, 8, generator.min_cell(), generator.max_cell()):
		if generator.district_of(candidate) != YardDecorLayout.DETACHED:
			continue
		var count: int = 0
		for lot: ProceduralBuilding in generator.plan_cell(candidate).buildings:
			count += int(lot.definition.building_type == "house")
		if count > houses:
			cell = candidate
			houses = count
	assert_true(houses >= 4, "measure a populated detached cell")
	var focus: Vector3 = TerrainPresentation.cell_origin(cell, CELL_M) + Vector3(25, 4, 25)
	var baseline: int = 0
	# Warm all imported meshes before comparing presentation costs.
	for asset: String in BuildingDecorLayout.asset_names():
		StyleAModels.mesh_for("buildings/" + asset)
	for asset: String in YardDecorLayout.ASSETS:
		StyleAModels.mesh_for("yards/" + asset)
	var looks: TerrainPresentationSettings = TerrainPresentationSettings.new()
	looks.radius_cells = 0
	for cap: int in [0, 96, looks.yard_pieces_per_cell, TerrainPresentationSettings.MAX_YARD_PIECES_PER_CELL]:
		looks.yard_pieces_per_cell = cap
		var timings: Array[int] = []
		var counts: Dictionary[String, int] = {}
		var worst: int = 0
		var visuals: BuildingDecorVisuals = BuildingDecorVisuals.new(_parent, looks, _map, _terrain, null, null, MODULE_M)
		for trial: int in range(8):
			visuals.clear()
			var elapsed: int = 0
			for _frame: int in range(MAX_UPDATES):
				var started: int = Time.get_ticks_usec()
				visuals.update(focus)
				var frame_elapsed: int = Time.get_ticks_usec() - started
				elapsed += frame_elapsed
				if trial > 0:
					worst = maxi(worst, frame_elapsed)
				if visuals.pending_count() == 0:
					break
			assert_eq(visuals.pending_count(), 0)
			if trial > 0:
				timings.append(elapsed)
		timings.sort()
		var median: int = timings[3]
		counts = visuals.counts()
		if cap == 0:
			baseline = median
			assert_eq(counts["yards"], 0)
		else:
			assert_true(counts["yards"] > 0 and counts["yards"] <= cap)
			assert_true(counts["yard_batches"] < counts["yards"])
		assert_eq(counts["cells"], 1)
		assert_eq(counts["max_yards_per_cell"], counts["yards"])
		print("[measure] yard entry seed %d cell %s (%d houses), cap %d: %d pieces / %d batches, median %.3f ms (%+.3f ms vs disabled), worst update %.3f ms" %
			[SEED, cell, houses, cap, counts["yards"], counts["yard_batches"], median / 1000.0,
			(median - baseline) / 1000.0, worst / 1000.0])
		visuals.update(focus + Vector3(CELL_M, 0.0, 0.0), false)
		assert_eq(visuals.counts()["yards"], 0)
		_settle(visuals, focus)
		assert_eq(visuals.counts()["yards"], counts["yards"], "cell re-entry repeats the same count")
		visuals.clear()

	var missing_yards: Callable = func(asset: String) -> Mesh:
		return null if asset.begins_with(YardDecorLayout.DIRECTORY) else StyleAModels.mesh_for(asset)
	var without_models: BuildingDecorVisuals = BuildingDecorVisuals.new(
		_parent, looks, _map, _terrain, null, null, MODULE_M, missing_yards)
	_settle(without_models, focus)
	assert_eq(without_models.counts()["yards"], 0)
	assert_true(without_models.counts()["roofs"] > 0 and without_models.counts()["floors"] > 0)


func test_generated_roof_tracks_player_and_details_leave_near_range() -> void:
	var generator: ProceduralMapGenerator = _terrain.generator()
	var plan_cell: Vector2i = _town_center(generator)
	var building: ProceduralBuilding = _shaped_lot_near(plan_cell)
	if building == null:
		return
	var definition: MapBuildingDefinition = building.definition
	var parts: Array[Rect2i] = BuildingDecorLayout.footprint_parts(definition)
	var center: Vector2 = Vector2(definition.origin_tile) + Rect2(parts[0]).get_center()
	var inside: Vector3 = Vector3(center.x, 0.0, center.y) * MODULE_M
	var visuals: BuildingDecorVisuals = BuildingDecorVisuals.new(_parent, TerrainPresentationSettings.new(),
		_map, _terrain, null, null, MODULE_M)
	_settle(visuals, inside)
	assert_eq(visuals.hidden_roof_id(), building.building_id())
	assert_eq(visuals.floor_height_at(inside), BuildingDecorLayout.FLOOR_TOP_M)
	var excluded: Vector2 = Vector2(definition.origin_tile) + Rect2(definition.cut_rects[0]).get_center()
	var court: Vector3 = Vector3(excluded.x, 0, excluded.y) * MODULE_M
	visuals.update(court)
	assert_eq(visuals.hidden_roof_id(), "")
	assert_eq(visuals.floor_height_at(court), 0.0)
	visuals.update(inside + Vector3.UP * 4.0)
	assert_eq(visuals.hidden_roof_id(), "")
	var nearer: Vector3 = inside + Vector3(CELL_M * 2, 0, 0)
	_settle(visuals, nearer)
	assert_eq(visuals.floor_height_at(inside), 0.0)
	var root: Node = _parent.get_node("BuildingDecor")
	var shell: Node3D = root.get_node_or_null("Shells_" + WorldCellGrid.id_of(building.cell)) as Node3D
	assert_not_null(shell)
	if shell != null:
		for child: Node in shell.get_children():
			assert_true(child is MultiMeshInstance3D)
		assert_true(shell.visible)
	_settle(visuals, inside)
	assert_eq(visuals.floor_height_at(inside), BuildingDecorLayout.FLOOR_TOP_M)
	assert_eq(visuals.hidden_roof_id(), building.building_id())
	_terrain.clear()
	assert_eq(root.get_child_count(), 0)


func test_hand_map_roof_hides_across_cell_boundary_and_missing_art_is_safe() -> void:
	var starter: MapContentDefinition = MapContentDefinition.load_or_null()
	var store: MapBuildingDefinition
	for definition: MapBuildingDefinition in starter.buildings:
		if definition.building_id == "store":
			store = definition
	var focus: Vector3 = Vector3(store.origin_tile.x + 1.5, 0.0, 0.5)
	var catalog: StructureCatalog = StructureCatalog.load_directory()
	var mirror: ClientStructureState = ClientStructureState.new(StructureNetSettings.new(), catalog)
	var visuals: BuildingDecorVisuals = BuildingDecorVisuals.new(_parent, TerrainPresentationSettings.new(),
		_map, null, mirror, starter, MODULE_M)
	_settle(visuals, focus)
	assert_eq(visuals.counts()["roofs"], 0, "the shipped map has not been confirmed")
	var door: Dictionary = MapBuildingPlan.door_piece(store)
	var tile: Vector2i = door[MapBuildingPlan.KEY_TILE]
	var row: Array = ["structure_000001", store.door_definition_id, tile.x, tile.y,
		int(door[MapBuildingPlan.KEY_ROTATION]), "completed", false, 1.0, 1.0, {},
		catalog.get_definition(store.door_definition_id).build_costs.duplicate(), 0]
	assert_eq(mirror.apply_rows([row]), 1)
	_settle(visuals, focus)
	assert_eq(visuals.hidden_roof_id(), store.building_id)
	assert_eq(visuals.counts()["roofs"], 1)
	assert_eq(visuals.counts()["floors"], 0)
	visuals.update(focus + Vector3(0, 0, 4))
	assert_eq(visuals.hidden_roof_id(), "")
	var unknown_assets: Callable = func(_path: String) -> Mesh: return null
	var fallback: BuildingDecorVisuals = BuildingDecorVisuals.new(_parent, TerrainPresentationSettings.new(),
		_map, _terrain, null, starter, MODULE_M, unknown_assets)
	_settle(fallback, focus)
	assert_eq(fallback.counts()["roofs"], 0)
	assert_eq(fallback.counts()["batches"], 0)
	assert_eq(fallback.hidden_roof_id(), "")
	assert_eq(fallback.floor_height_at(focus), 0.0)


func test_cut_roofs_and_slabs_cover_every_occupied_tile_once() -> void:
	var cuts: Array[Array] = [
		[Rect2i(7, 5, 4, 3)],
		[Rect2i(0, 5, 3, 3), Rect2i(8, 5, 3, 3)],
		[Rect2i(3, 4, 4, 4)],
		[Rect2i(0, 0, 5, 2), Rect2i(6, 5, 5, 3)],
	]
	var module_m: float = 1.5
	for transposed: bool in [false, true]:
		for shape: Array in cuts:
			var building: MapBuildingDefinition = MapBuildingDefinition.new()
			building.origin_tile = Vector2i(-19, 12)
			building.size_tiles = Vector2i(8, 11) if transposed else Vector2i(11, 8)
			for cut: Rect2i in shape:
				building.cut_rects.append(Rect2i(cut.position.y, cut.position.x, cut.size.y, cut.size.x) if transposed else cut)
			var parts: Array[Rect2i] = BuildingDecorLayout.footprint_parts(building)
			var roofs: Array[BuildingDecorLayout.Prop] = BuildingDecorLayout.roofs_for(building, "house", module_m, SEED, parts)
			var floors: Array[BuildingDecorLayout.Prop] = BuildingDecorLayout.floors_for(building, "floor_wood", module_m, parts)
			assert_true(parts.size() > 1)
			assert_eq(roofs.size(), parts.size())
			assert_eq(floors.size(), parts.size())
			var roof_rects: Array[Rect2] = _unit_mesh_rects(roofs)
			var floor_rects: Array[Rect2] = _unit_mesh_rects(floors)
			for z: int in range(building.size_tiles.y):
				for x: int in range(building.size_tiles.x):
					var offset: Vector2i = Vector2i(x, z)
					var at: Vector2 = (Vector2(building.origin_tile + offset) + Vector2(0.5, 0.5)) * module_m
					for rects: Array in [roof_rects, floor_rects]:
						var covering: int = 0
						for rect: Rect2 in rects:
							covering += int(rect.has_point(at))
						assert_eq(covering, int(building.has_tile(offset)), str(offset))


func _unit_mesh_rects(props: Array[BuildingDecorLayout.Prop]) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for prop: BuildingDecorLayout.Prop in props:
		var box: AABB = prop.pose * AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 1, 1))
		rects.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
	return rects


func test_shaped_lot_only_hides_its_roof_on_occupied_tiles_and_uses_legacy_meshes() -> void:
	var starter: MapContentDefinition = MapContentDefinition.new()
	var villa: MapBuildingDefinition = MapBuildingDefinition.new()
	villa.building_id = "cut_villa"
	villa.building_type = "villa"
	villa.origin_tile = Vector2i(1, 1)
	villa.size_tiles = Vector2i(10, 8)
	villa.cut_rects = [Rect2i(3, 3, 4, 5)]
	starter.buildings.append(villa)
	var legacy_loader: Callable = func(path: String) -> Mesh:
		return StyleAModels.mesh_for(path) if path.get_file() in ["roof_gable", "roof_gable_slate", "floor_wood"] else null
	var visuals: BuildingDecorVisuals = BuildingDecorVisuals.new(_parent, TerrainPresentationSettings.new(),
		_map, null, null, starter, MODULE_M, legacy_loader)
	var court: Vector3 = Vector3(5.5, 0.0, 6.5)
	_settle(visuals, court)
	assert_eq(visuals.counts()["roofs"], 1)
	assert_eq(visuals.counts()["roof_parts"], 3)
	assert_eq(visuals.counts()["roof_batches"], 1)
	assert_eq(visuals.hidden_roof_id(), "")
	visuals.update(Vector3(2.5, 0.0, 6.5))
	assert_eq(visuals.hidden_roof_id(), "cut_villa")
	visuals.update(Vector3(9.5, 0.0, 6.5))
	assert_eq(visuals.hidden_roof_id(), "cut_villa", "all wings belong to a single roof")
	visuals.update(court)
	assert_eq(visuals.hidden_roof_id(), "")


func test_separate_villa_entries_and_apartment_corridor_each_get_a_furnished_unit() -> void:
	var bounds: Dictionary[String, AABB] = {}
	for asset: String in ["bed", "kitchen", "table", "chair", "sofa"]:
		var mesh: Mesh = StyleAModels.mesh_for("buildings/" + asset)
		assert_not_null(mesh, asset)
		if mesh != null:
			bounds[asset] = mesh.get_aabb()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var villa: ProceduralBuilding = ProceduralBuilding.new()
	villa.definition = MapBuildingDefinition.new()
	villa.definition.building_type = "villa"
	villa.definition.size_tiles = Vector2i(12, 8)
	villa.definition.door_side = MapBuildingPlan.SIDE_LOW_Z
	villa.definition.door_offset = 1
	var archetype: ProceduralBuildingArchetype = ProceduralBuildingArchetype.new()
	archetype.unit_span_tiles = 4
	var villa_plan: ProceduralHouseLayout = ProceduralHouseLayout.make_units(rng, archetype, villa.definition, true)
	villa.interior_pieces = villa_plan.interior
	villa.extra_doors = villa_plan.extra_doors
	var villa_beds: Dictionary[int, bool] = {}
	for prop: BuildingDecorLayout.Prop in _layout(villa).props_for("villa", bounds):
		if prop.asset == "bed":
			villa_beds[floori(prop.pose.origin.x / 4.0)] = true
	assert_eq(villa_beds.size(), 3)

	var apartment: ProceduralBuilding = ProceduralBuilding.new()
	apartment.definition = MapBuildingDefinition.new()
	apartment.definition.building_type = "apartment"
	apartment.definition.size_tiles = Vector2i(20, 10)
	apartment.definition.door_side = MapBuildingPlan.SIDE_LOW_X
	apartment.definition.door_offset = 4
	archetype.layout = ProceduralBuildingArchetype.Layout.CORRIDOR
	archetype.room_span_tiles = 5
	var apartment_plan: ProceduralBuildingLayout = ProceduralBuildingLayout.make(rng, archetype, apartment.definition, true)
	apartment.interior_pieces = apartment_plan.interior
	var apartment_beds: Dictionary[Vector2i, bool] = {}
	var corridor: Rect2i = Rect2i(0, 4, 20, 2)
	for prop: BuildingDecorLayout.Prop in _layout(apartment).props_for("apartment", bounds):
		assert_false(corridor.intersects(prop.tiles))
		if prop.asset == "bed":
			var unit: Vector2i = Vector2i(floori(prop.pose.origin.x / 5.0), int(prop.tiles.position.y >= corridor.end.y))
			apartment_beds[unit] = true
	assert_eq(apartment_beds.size(), 8)


func test_real_plans_keep_entries_and_routes_clear_and_cover_the_kit() -> void:
	var generator: ProceduralMapGenerator = _terrain.generator()
	var bounds: Dictionary[String, AABB] = {}
	var shell_assets: Array[String] = BuildingDecorLayout.shell_asset_names()
	for asset: String in BuildingDecorLayout.asset_names():
		var mesh: Mesh = StyleAModels.mesh_for("buildings/" + asset)
		assert_not_null(mesh, asset)
		if mesh != null:
			bounds[asset] = mesh.get_aabb()
	var seen: Dictionary[String, bool] = {}
	var missing_hearths: bool = true
	var representative: Dictionary[String, Dictionary] = {}
	# The starting town includes all landmarks. The roads outside it
	# contribute farms, and later towns give alternate plan orientations.
	var cells: Array[Vector2i] = TerrainPresentation.wanted_cells(Vector2i.ZERO, 16, generator.min_cell(), generator.max_cell())
	cells.append_array(TerrainPresentation.wanted_cells(_town_center(generator), 3, generator.min_cell(), generator.max_cell()))
	# F-35: the farms nearest to the start no longer include a barn. Every
	# cell beside a road between towns is looked at (a farm, or nothing).
	for x: int in range(generator.min_cell().x, generator.max_cell().x + 1):
		for z: int in range(generator.min_cell().y, generator.max_cell().y + 1):
			var roadside: Vector2i = Vector2i(x, z)
			if generator.cell_kind(roadside) == ProceduralMapGenerator.CellKind.ROADSIDE and TerrainPresentation.cell_distance(roadside, Vector2i.ZERO) > 16:
				cells.append(roadside)
	# Cabins are wilderness-only in the new generator. Add forest cells
	# until we have a real cabin plan for the stove and furnishing checks.
	for forest: Dictionary in generator.forests():
		if not missing_hearths:
			break
		var corner: Vector2i = forest[ProceduralMapGenerator.KEY_FOREST_CORNER]
		for cell: Vector2i in TerrainPresentation.wanted_cells(corner, 12, generator.min_cell(), generator.max_cell()):
			var cabin_found: bool = false
			for lot: ProceduralBuilding in generator.plan_cell(cell).buildings:
				if lot.definition.building_type == "cabin":
					cells.append(cell)
					cabin_found = true
			if cabin_found:
				missing_hearths = false
				break
	for cell: Vector2i in cells:
		for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
			var definition: MapBuildingDefinition = building.definition
			var profile: String = BuildingDecorLayout.profile_of(definition, building.archetype_id)
			var layout: BuildingDecorLayout = _layout(building)
			var props: Array[BuildingDecorLayout.Prop] = layout.props_for(profile, bounds)
			var reserved: Dictionary[Vector2i, bool] = {}
			for tile: Vector2i in layout.access_tiles():
				reserved[tile] = true
			for container: MapContainerPlacement in definition.containers:
				reserved[definition.origin_tile + container.tile_offset] = true
			var repeated: Array[BuildingDecorLayout.Prop] = _layout(building).props_for(profile, bounds)
			var types: Dictionary[String, bool] = {}
			assert_eq(props.size(), repeated.size(), definition.building_id)
			for index: int in range(props.size()):
				var prop: BuildingDecorLayout.Prop = props[index]
				seen[prop.asset] = true
				types[prop.asset] = true
				assert_eq(prop.pose, repeated[index].pose, definition.building_id)
				assert_eq(prop.asset, repeated[index].asset, definition.building_id)
				if not prop.tiles.has_area():
					continue
				assert_true(building.footprint().encloses(prop.tiles), definition.building_id)
				for z: int in range(prop.tiles.position.y, prop.tiles.end.y):
					for x: int in range(prop.tiles.position.x, prop.tiles.end.x):
						var tile: Vector2i = Vector2i(x, z)
						assert_false(reserved.has(tile), definition.building_id + " " + prop.asset + " " + str(tile))
						reserved[tile] = true
			var score: int = types.size() * 100 + props.size()
			if score > int(representative.get(profile, {}).get("score", -1)):
				representative[profile] = _sample(building, profile, props)
				representative[profile]["score"] = score
	for asset: String in BuildingDecorLayout.asset_names():
		if asset not in shell_assets and not asset.begins_with("floor_"):
			assert_true(seen.has(asset), "no example of " + asset)
	for profile: String in BuildingDecorLayout.FURNITURE:
		if profile != "garage":
			assert_true(representative.has(profile), profile)
	var sample_path: String = OS.get_environment("ZSS_BUILDING_DECOR_LAYOUTS")
	if not sample_path.is_empty():
		var starter: MapContentDefinition = MapContentDefinition.load_or_null()
		for definition: MapBuildingDefinition in starter.buildings:
			if definition.building_type == "garage":
				var garage: ProceduralBuilding = ProceduralBuilding.new()
				garage.definition = definition
				representative["garage"] = _sample(garage, "garage", _layout(garage).props_for("garage", bounds))
		_write_samples(sample_path, representative, generator, bounds)


func _layout(building: ProceduralBuilding) -> BuildingDecorLayout:
	return BuildingDecorLayout.new(building.definition, building.interior_pieces, building.extra_doors,
		MODULE_M, BuildingDecorLayout.FLOOR_TOP_M, SEED,
		BuildingDecorLayout.profile_of(building.definition, building.archetype_id))


func _town_center(generator: ProceduralMapGenerator) -> Vector2i:
	var center: Vector2i = Vector2i.ZERO
	var largest: float = 0.0
	for town: Dictionary in generator.towns():
		var radius: float = town[ProceduralMapGenerator.KEY_TOWN_RADIUS_M]
		if not town[ProceduralMapGenerator.KEY_TOWN_HOME] and radius > largest:
			largest = radius
			center = town[ProceduralMapGenerator.KEY_TOWN_CORNER]
	return center


func _settle(visuals: BuildingDecorVisuals, focus: Vector3) -> void:
	for _frame: int in range(MAX_UPDATES):
		visuals.update(focus)
		if visuals.pending_count() == 0:
			return
	assert_eq(visuals.pending_count(), 0, "decor not settled")


func _shaped_lot_near(center: Vector2i) -> ProceduralBuilding:
	var generator: ProceduralMapGenerator = _terrain.generator()
	for cell: Vector2i in TerrainPresentation.wanted_cells(center, 2, generator.min_cell(), generator.max_cell()):
		for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
			if not building.definition.cut_rects.is_empty():
				return building
	assert_true(false, "expected a shaped lot near the town centre")
	return null


func _sample(building: ProceduralBuilding, profile: String, props: Array[BuildingDecorLayout.Prop]) -> Dictionary:
	var definition: MapBuildingDefinition = building.definition
	var origin: Vector2i = definition.origin_tile
	var edges: Array = []
	for piece: Dictionary in building.pieces(false):
		var tile: Vector2i = piece[MapBuildingPlan.KEY_TILE] - origin
		edges.append([tile.x, tile.y, piece[MapBuildingPlan.KEY_ROTATION],
			piece[MapBuildingPlan.KEY_DEFINITION_ID] == definition.door_definition_id])
	var containers: Array = []
	for placement: MapContainerPlacement in definition.containers:
		containers.append([placement.tile_offset.x, placement.tile_offset.y])
	# The older Blender sample format stores one roof for the whole plan.
	var envelope: Array[Rect2i] = [Rect2i(Vector2i.ZERO, definition.size_tiles)]
	var roof: BuildingDecorLayout.Prop = BuildingDecorLayout.roofs_for(definition, profile, MODULE_M, SEED, envelope, false)[0]
	var scale: Vector3 = roof.pose.basis.get_scale()
	var angle: float = roof.pose.basis.orthonormalized().get_euler().y
	var roof_data: Array = [roof.asset, angle, scale.x, scale.z, scale.y]
	var poses: Array = []
	for prop: BuildingDecorLayout.Prop in props:
		var at: Vector3 = prop.pose.origin
		poses.append([prop.asset, at.x - origin.x, at.y, at.z - origin.y, prop.pose.basis.get_euler().y])
	return {"size": [definition.size_tiles.x, definition.size_tiles.y], "origin": [origin.x, origin.y],
		"edges": edges, "containers": containers, "props": poses, "roof": roof_data,
		"floor": BuildingDecorLayout.floor_asset_for(profile)}


func _write_samples(path: String, interiors: Dictionary[String, Dictionary], generator: ProceduralMapGenerator,
		bounds: Dictionary[String, AABB]) -> void:
	var center: Vector2i = _town_center(generator)
	var chosen: Vector2i = center
	var cell_plans: Dictionary[Vector2i, ProceduralCellPlan] = {}
	var best: int = -1
	# Find a four-block view with both residential and public roofs.
	for x: int in range(center.x - 3, center.x + 4):
		for z: int in range(center.y - 3, center.y + 4):
			cell_plans[Vector2i(x, z)] = generator.plan_cell(Vector2i(x, z))
	for x: int in range(center.x - 2, center.x + 3):
		for z: int in range(center.y - 2, center.y + 3):
			var types: Dictionary[String, bool] = {}
			var count: int = 0
			for dx: int in range(-1, 1):
				for dz: int in range(-1, 1):
					for building: ProceduralBuilding in cell_plans[Vector2i(x + dx, z + dz)].buildings:
						types[building.definition.building_type] = true
						count += 1
			var score: int = types.size() * 3 + count
			if score > best:
				best = score
				chosen = Vector2i(x, z)
	var town: Array[Dictionary] = []
	var trees: Array[Array] = []
	for x: int in range(chosen.x - 1, chosen.x + 1):
		for z: int in range(chosen.y - 1, chosen.y + 1):
			var cell: Vector2i = Vector2i(x, z)
			var plan: ProceduralCellPlan = cell_plans[cell]
			for building: ProceduralBuilding in plan.buildings:
				var profile: String = BuildingDecorLayout.profile_of(building.definition, building.archetype_id)
				var sample: Dictionary = _sample(building, profile, _layout(building).props_for(profile, bounds))
				sample["origin"][0] -= int(chosen.x * CELL_M)
				sample["origin"][1] -= int(chosen.y * CELL_M)
				town.append(sample)
			var ground: ProceduralCellTerrain = generator.terrain_of(cell, plan)
			for index: int in ground.trees:
				var tree: Vector3 = TerrainPresentation.tile_position(cell - chosen, index, ground.tiles_per_cell, MODULE_M)
				trees.append([tree.x, tree.z])
	var output: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(output, path)
	if output != null:
		output.store_string(JSON.stringify({"interiors": interiors, "town": town, "trees": trees}))
