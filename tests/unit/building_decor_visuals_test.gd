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
	assert_true(counts["props"] > 0 and counts["batches"] < counts["props"] + counts["floors"])
	var expected: int = 0
	for near: Vector2i in TerrainPresentation.wanted_cells(cell, 1, generator.min_cell(), generator.max_cell()):
		expected += generator.plan_cell(near).buildings.size()
	assert_eq(counts["floors"], expected)


func test_generated_roof_tracks_player_and_details_leave_near_range() -> void:
	var generator: ProceduralMapGenerator = _terrain.generator()
	var plan_cell: Vector2i = _town_center(generator)
	var building: ProceduralBuilding = _first_lot_near(plan_cell)
	var plot: Rect2 = BuildingDecorLayout.footprint_of(building.definition, MODULE_M)
	var center: Vector2 = plot.get_center()
	var inside: Vector3 = Vector3(center.x, 0.0, center.y)
	var visuals: BuildingDecorVisuals = BuildingDecorVisuals.new(_parent, TerrainPresentationSettings.new(),
		_map, _terrain, null, null, MODULE_M)
	_settle(visuals, inside)
	assert_eq(visuals.hidden_roof_id(), building.building_id())
	assert_eq(visuals.floor_height_at(inside), BuildingDecorLayout.FLOOR_TOP_M)
	visuals.update(inside + Vector3.UP * 4.0)
	assert_eq(visuals.hidden_roof_id(), "")
	var nearer: Vector3 = inside + Vector3(CELL_M * 2, 0, 0)
	_settle(visuals, nearer)
	assert_eq(visuals.floor_height_at(inside), 0.0)
	var root: Node = _parent.get_node("BuildingDecor")
	var original_roof: Node3D = root.find_child(building.building_id(), true, false) as Node3D
	assert_not_null(original_roof)
	assert_true(original_roof.visible)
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
		catalog.get_definition(store.door_definition_id).build_costs.duplicate()]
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


func test_real_plans_keep_entries_and_routes_clear_and_cover_the_kit() -> void:
	var generator: ProceduralMapGenerator = _terrain.generator()
	var bounds: Dictionary[String, AABB] = {}
	for asset: String in BuildingDecorLayout.asset_names():
		var mesh: Mesh = StyleAModels.mesh_for("buildings/" + asset)
		assert_not_null(mesh, asset)
		if mesh != null:
			bounds[asset] = mesh.get_aabb()
	var seen: Dictionary[String, bool] = {}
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
		if not asset.begins_with("roof_") and not asset.begins_with("floor_"):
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
		MODULE_M, BuildingDecorLayout.FLOOR_TOP_M, SEED)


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


func _first_lot_near(center: Vector2i) -> ProceduralBuilding:
	var generator: ProceduralMapGenerator = _terrain.generator()
	for cell: Vector2i in TerrainPresentation.wanted_cells(center, 2, generator.min_cell(), generator.max_cell()):
		var buildings: Array[ProceduralBuilding] = generator.plan_cell(cell).buildings
		if not buildings.is_empty():
			return buildings[0]
	assert_true(false, "expected a lot near the town centre")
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
	var roof: BuildingDecorLayout.Prop = BuildingDecorLayout.roof_for(definition, profile, MODULE_M, SEED)
	var scale: Vector3 = roof.pose.basis.get_scale()
	var angle: float = roof.pose.basis.orthonormalized().get_euler().y
	var roof_data: Array = [roof.asset, angle, scale.x, scale.z, scale.y]
	var poses: Array = []
	for prop: BuildingDecorLayout.Prop in props:
		var at: Vector3 = prop.pose.origin
		poses.append([prop.asset, at.x - origin.x, at.y, at.z - origin.y, prop.pose.basis.get_euler().y])
	return {"size": [definition.size_tiles.x, definition.size_tiles.y], "origin": [origin.x, origin.y],
		"edges": edges, "containers": containers, "props": poses, "roof": roof_data,
		"floor": BuildingDecorLayout.floor_for(definition, profile, MODULE_M).asset}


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
