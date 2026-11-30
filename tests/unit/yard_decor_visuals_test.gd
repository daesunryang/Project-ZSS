extends TestCase
## Checks the imported geometry and the layouts used by the streamed MultiMeshes.

const CELL: Vector2i = Vector2i(-2, 3)
const SIZE: int = 50
const FIRST: Vector2i = CELL * SIZE
const FENCES: Array[String] = ["wood_fence", "block_wall", "chain_fence"]
const SURFACES: Array[String] = ["lawn", "gravel_drive", "concrete_drive"]

var _bounds: Dictionary[String, AABB] = {}
var _settings: TerrainPresentationSettings


func before_each() -> void:
	_settings = TerrainPresentationSettings.new()
	for asset: String in YardDecorLayout.ASSETS:
		var mesh: Mesh = StyleAModels.mesh_for(YardDecorLayout.DIRECTORY + asset)
		assert_true(mesh != null, "yard mesh " + asset)
		if mesh != null:
			_bounds[asset] = mesh.get_aabb()


func test_detached_yard_keeps_cut_footprints_roads_and_gates_clear() -> void:
	var plan: ProceduralCellPlan = _plan(YardDecorLayout.DETACHED)
	var land: ProceduralCellTerrain = _land()
	land.road_sides = ProceduralCellTerrain.ROAD_LOW_Z
	land.road_tiles = 3
	land.river.resize(SIZE * SIZE)
	land.river[31 + 10 * SIZE] = ProceduralCellTerrain.BRIDGE
	land.river[32 + 10 * SIZE] = ProceduralCellTerrain.WATER
	var house: ProceduralBuilding = _building("house", Vector2i(5, 6), Vector2i(11, 8), 7)
	house.definition.cut_rects = [Rect2i(0, 0, 4, 3)]
	var neighbor: ProceduralBuilding = _building("house", Vector2i(20, 6), Vector2i(11, 8), 4)
	var garage: ProceduralBuilding = _building("garage", Vector2i(17, 7), Vector2i(2, 4), 1)
	plan.buildings.assign([house, neighbor, garage])
	var props: Array[BuildingDecorLayout.Prop] = _pieces(plan, land)
	var names: Dictionary[String, int] = _counts(props)
	assert_true(names.get("wood_fence", 0) >= 8)
	assert_true(names.get("mailbox", 0) >= 2)
	assert_true(names.get("gravel_drive", 0) + names.get("concrete_drive", 0) >= 2)
	var court: Vector2 = Vector2(FIRST + Vector2i(7, 7)) + Vector2.ONE * 0.5
	var lawn_in_court: bool = false
	var road: Rect2 = Rect2(Vector2(FIRST), Vector2(SIZE, 3))
	for prop: BuildingDecorLayout.Prop in props:
		var name: String = prop.asset.get_file()
		var area: Rect2 = _area(prop)
		assert_false(area.intersects(road), name + " stays off the street")
		for local: Vector2i in [Vector2i(31, 10), Vector2i(32, 10)]:
			assert_false(area.intersects(Rect2(Vector2(FIRST + local), Vector2.ONE)), name + " stays off water and bridge")
		lawn_in_court = lawn_in_court or (name == "lawn" and area.has_point(court))
	assert_true(lawn_in_court, "grass reaches the open cut")
	_check_buildings_and_gates(plan, props)
	var repeated: Array[BuildingDecorLayout.Prop] = _pieces(plan, land)
	assert_eq(repeated.size(), props.size())
	for index: int in range(mini(props.size(), repeated.size())):
		assert_eq(repeated[index].asset, props[index].asset)
		assert_eq(repeated[index].pose, props[index].pose)
		assert_eq(repeated[index].tint, props[index].tint)


func test_district_kits_villa_entries_and_trailer_lane() -> void:
	var land: ProceduralCellTerrain = _land()
	land.road_tiles = 3
	var villa: ProceduralCellPlan = _plan(YardDecorLayout.VILLA)
	var home: ProceduralBuilding = _building("villa", Vector2i(11, 11), Vector2i(12, 9), 3)
	home.extra_doors.append({
		MapBuildingPlan.KEY_TILE: home.definition.origin_tile + Vector2i(8, 0),
		MapBuildingPlan.KEY_ROTATION: MapBuildingPlan.SIDE_LOW_Z,
	})
	villa.buildings.append(home)
	var villas: Array[BuildingDecorLayout.Prop] = _pieces(villa, land)
	_assert_assets(villas, ["block_wall", "flowerbed", "bike_rack", "trash_bin"])
	assert_eq(_counts(villas).get("concrete_drive", 0), 2)
	_check_buildings_and_gates(villa, villas)

	var park: ProceduralCellPlan = _plan(YardDecorLayout.TRAILER)
	for offset: int in range(3):
		park.buildings.append(_building("trailer", Vector2i(11, 7 + offset * 13), Vector2i(12, 4), 3))
	var trailers: Array[BuildingDecorLayout.Prop] = _pieces(park, land)
	_assert_assets(trailers, ["chain_fence", "clothesline", "plastic_chair", "gas_cylinder"])
	var lane: Rect2i = TerrainVisuals.trailer_gravel_rect(park, SIZE, land.road_tiles)
	var world_lane: Rect2 = Rect2(Vector2(FIRST + lane.position), Vector2(lane.size))
	assert_true(world_lane.has_area())
	for prop: BuildingDecorLayout.Prop in trailers:
		assert_false(_area(prop).intersects(world_lane), prop.asset + " stays off the park's gravel lane")
	_check_buildings_and_gates(park, trailers)

	for district: int in [YardDecorLayout.CENTER, YardDecorLayout.INDUSTRIAL]:
		var service: ProceduralCellPlan = _plan(district)
		for offset: int in range(6):
			@warning_ignore("integer_division")
			var lot: ProceduralBuilding = _building("warehouse",
				Vector2i(7 + (offset % 3) * 13, 11 + (offset / 3) * 14), Vector2i(8, 8), 3)
			lot.definition.building_id = "service_%d" % offset
			service.buildings.append(lot)
		var goods: Array[BuildingDecorLayout.Prop] = _pieces(service, land)
		_assert_assets(goods, ["chain_fence", "cargo_container", "pallet_stack"])
		assert_true(goods.size() < 20, "commercial decor remains sparse")
		_check_buildings_and_gates(service, goods)


func test_cell_cap_and_missing_models() -> void:
	var plan: ProceduralCellPlan = _plan(YardDecorLayout.DETACHED)
	plan.buildings.assign([
		_building("house", Vector2i(8, 10), Vector2i(9, 8), 4),
		_building("house", Vector2i(24, 10), Vector2i(9, 8), 4),
	])
	_settings.yard_pieces_per_cell = 4
	assert_eq(_pieces(plan, _land()).size(), 4, "cap is shared by both lots and all asset types")
	_settings.yard_pieces_per_cell = 25
	var capped: Array[BuildingDecorLayout.Prop] = _pieces(plan, _land())
	assert_eq(capped.size(), 25)
	assert_eq(_counts(capped).get("mailbox", 0), 2, "a capped cell still decorates its later lots")
	_check_solid_overlap(capped)
	_settings.yard_pieces_per_cell = 0
	assert_eq(_pieces(plan, _land()).size(), 0)
	_settings.yard_pieces_per_cell = 8
	_bounds.clear()
	assert_eq(_pieces(plan, _land()).size(), 0)
	_bounds["mailbox"] = StyleAModels.mesh_for("yards/mailbox").get_aabb()
	var names: Dictionary[String, int] = _counts(_pieces(plan, _land()))
	assert_eq(names, {"mailbox": 2})


func _check_solid_overlap(props: Array[BuildingDecorLayout.Prop]) -> void:
	var occupied: Array[Rect2] = []
	for prop: BuildingDecorLayout.Prop in props:
		if prop.asset.get_file() in SURFACES:
			continue
		var area: Rect2 = _area(prop).grow(-0.002)
		for previous: Rect2 in occupied:
			assert_false(area.intersects(previous), "solid yard pieces do not overlap")
		occupied.append(area)


func _check_buildings_and_gates(plan: ProceduralCellPlan, props: Array[BuildingDecorLayout.Prop]) -> void:
	for prop: BuildingDecorLayout.Prop in props:
		var area: Rect2 = _area(prop)
		var name: String = prop.asset.get_file()
		if name in FENCES:
			assert_true(_bounds[name].size.y <= 0.9, name + " fence height")
		for building: ProceduralBuilding in plan.buildings:
			var definition: MapBuildingDefinition = building.definition
			for part: Rect2i in BuildingDecorLayout.footprint_parts(definition):
				var footprint: Rect2 = Rect2(Vector2(definition.origin_tile + part.position), Vector2(part.size))
				assert_false(area.intersects(footprint.grow(-0.002)), name + " stays off the building footprint")
				if name not in SURFACES:
					assert_false(area.intersects(footprint.grow(0.6)), name + " leaves a strip outside windows")
			if name in SURFACES:
				continue
			var doors: Array[Dictionary] = [MapBuildingPlan.door_piece(definition)]
			doors.append_array(building.extra_doors)
			for door: Dictionary in doors:
				var normal: Vector2 = Vector2(StructureGrid.SIDE_DIRECTIONS[door[MapBuildingPlan.KEY_ROTATION]])
				var center: Vector2 = Vector2(door[MapBuildingPlan.KEY_TILE]) + Vector2.ONE * 0.5 + normal * 2.5
				var size: Vector2 = normal.abs() * 3.95 + Vector2(absf(normal.y), absf(normal.x)) * 2.08
				assert_false(area.intersects(Rect2(center - size * 0.5, size)), name + " keeps the doorway and gate clear")


func _pieces(plan: ProceduralCellPlan, land: ProceduralCellTerrain) -> Array[BuildingDecorLayout.Prop]:
	var layout: YardDecorLayout = YardDecorLayout.new(plan, land, 1.0, _settings, _bounds)
	var output: Array[BuildingDecorLayout.Prop] = []
	for building: ProceduralBuilding in plan.buildings:
		output.append_array(layout.pieces_for(building))
	assert_eq(layout.piece_count, output.size())
	return output


func _area(prop: BuildingDecorLayout.Prop) -> Rect2:
	var box: AABB = prop.pose * _bounds[prop.asset.get_file()]
	return Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))


func _assert_assets(props: Array[BuildingDecorLayout.Prop], assets: Array[String]) -> void:
	var names: Dictionary[String, int] = _counts(props)
	for asset: String in assets:
		assert_true(names.has(asset), "expected district model " + asset)


func _counts(props: Array[BuildingDecorLayout.Prop]) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	for prop: BuildingDecorLayout.Prop in props:
		var name: String = prop.asset.get_file()
		counts[name] = counts.get(name, 0) + 1
	return counts


func _plan(district: int) -> ProceduralCellPlan:
	var plan: ProceduralCellPlan = ProceduralCellPlan.new()
	plan.cell = CELL
	plan.district = district
	return plan


func _land() -> ProceduralCellTerrain:
	var land: ProceduralCellTerrain = ProceduralCellTerrain.new()
	land.cell = CELL
	land.tiles_per_cell = SIZE
	return land


func _building(type: String, local: Vector2i, size: Vector2i, door_offset: int) -> ProceduralBuilding:
	var building: ProceduralBuilding = ProceduralBuilding.new()
	building.cell = CELL
	building.definition = MapBuildingDefinition.new()
	building.definition.building_id = "%s_%d_%d" % [type, local.x, local.y]
	building.definition.building_type = type
	building.definition.origin_tile = FIRST + local
	building.definition.size_tiles = size
	building.definition.door_side = MapBuildingPlan.SIDE_LOW_Z
	building.definition.door_offset = door_offset
	return building
