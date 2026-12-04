class_name YardDecorLayout
extends RefCounted
## Places cosmetic pieces against the actual outline of every lot in one cell.
## All rectangles are world X/Z metres. The flat layers can sit under props.

const DIRECTORY: String = "yards/"
const ASSETS: Array[String] = [
	"wood_fence", "block_wall", "chain_fence", "lawn", "gravel_drive", "concrete_drive",
	"mailbox", "shrub", "small_tree", "flowerbed", "bike_rack", "trash_bin",
	"clothesline", "plastic_chair", "gas_cylinder", "cargo_container", "pallet_stack",
]
const DETACHED: int = ProceduralMapGenerator.District.DETACHED
const VILLA: int = ProceduralMapGenerator.District.VILLA
const TRAILER: int = ProceduralMapGenerator.District.TRAILER
const CENTER: int = ProceduralMapGenerator.District.CENTER
const INDUSTRIAL: int = ProceduralMapGenerator.District.INDUSTRIAL

const PANEL_M: float = 2.0
const MIN_PANEL_M: float = 0.9
const WALL_CLEARANCE_M: float = 0.65
const GATE_WIDTH_M: float = 2.1
const MAX_APPROACH_M: float = 6.0
const HOUSE_FRONT_M: float = 2.55
const HOUSE_SIDE_M: float = 1.35
const EPSILON_M: float = 0.015
const LAWN_TINTS: Array[Color] = [Color.WHITE, Color(0.95, 0.98, 0.90), Color(0.93, 0.97, 0.96)]

var piece_count: int = 0
var _plan: ProceduralCellPlan
## Busan map with the photo-textured set: a detached house has a block wall
## around its yard, no picket fence, lawn or mailbox.
var korean: bool = false
var _module_m: float
var _land: Rect2
var _bounds: Dictionary[String, AABB]
var _cell_limit: int
var _limit: int
var _houses_left: int = 0
var _grass_y: float
var _drive_y: float
var _drive_scale_y: float
var _terrain_blocks: Array[Rect2] = []
var _buildings: Array[Rect2] = []
var _walls: Array[Rect2] = []
var _doors: Dictionary[String, Array] = {}
var _door_lanes: Array[Rect2] = []
var _lawn: Array[Rect2] = []
var _objects: Array[Rect2] = []


func _init(plan: ProceduralCellPlan, land: ProceduralCellTerrain, module_m: float,
		settings: TerrainPresentationSettings, bounds: Dictionary[String, AABB],
		hand_buildings: Array[MapBuildingDefinition] = [], hand_module_m: float = 1.0) -> void:
	_plan = plan
	_module_m = module_m
	_bounds = bounds
	_cell_limit = settings.yard_pieces_per_cell
	_limit = _cell_limit
	_grass_y = lerpf(settings.ground_tint_height_m, settings.road_height_m, 0.3)
	_drive_y = lerpf(settings.ground_tint_height_m, settings.road_height_m, 0.6)
	_drive_scale_y = minf(1.0, (settings.road_height_m - _drive_y) * 40.0)
	var size: int = land.tiles_per_cell
	var first: Vector2i = plan.cell * size
	_land = _metres(Rect2i(first, Vector2i(size, size)), module_m).grow(-EPSILON_M)
	for road: Rect2i in TerrainPresentation.road_rects(land.road_sides, land.road_tiles, size):
		_terrain_blocks.append(_metres(Rect2i(first + road.position, road.size), module_m))
	if plan.district == TRAILER:
		var lane: Rect2i = trailer_lane(plan, size, land.road_tiles)
		if lane.has_area():
			_terrain_blocks.append(_metres(Rect2i(first + lane.position, lane.size), module_m))
	if land.has_river():
		for kind: int in [ProceduralCellTerrain.WATER, ProceduralCellTerrain.BRIDGE]:
			for strip: Rect2i in TerrainPresentation.kind_rects(land.river, size, kind):
				_terrain_blocks.append(_metres(Rect2i(first + strip.position, strip.size), module_m))
	for index: int in land.trees:
		_terrain_blocks.append(_metres(Rect2i(land.tile_of_index(index), Vector2i.ONE), module_m))
	for building: ProceduralBuilding in plan.buildings:
		_houses_left += int(building.definition.building_type == "house")
		_reserve_building(building.definition, building.extra_doors, module_m)
	for definition: MapBuildingDefinition in hand_buildings:
		if _land.grow(MAX_APPROACH_M).intersects(BuildingDecorLayout.footprint_of(definition, hand_module_m)):
			_reserve_building(definition, [], hand_module_m)


## The long axis of a generated trailer runs across the park's lane.
@warning_ignore("integer_division")
static func trailer_lane(plan: ProceduralCellPlan, size: int, road_tiles: int) -> Rect2i:
	var inner: int = size - 2 * road_tiles
	var width: int = ProceduralMapGenerator.TRAILER_LANE_TILES
	if inner <= width:
		return Rect2i()
	for building: ProceduralBuilding in plan.buildings:
		var definition: MapBuildingDefinition = building.definition
		if definition.building_type != "trailer":
			continue
		var center: int = road_tiles + (inner - width) / 2
		if definition.size_tiles.x > definition.size_tiles.y:
			return Rect2i(center, road_tiles, width, inner)
		return Rect2i(road_tiles, center, inner, width)
	return Rect2i()


## Append one lot in plan order so neighbors share the same clearance and cap.
func pieces_for(building: ProceduralBuilding) -> Array[BuildingDecorLayout.Prop]:
	var output: Array[BuildingDecorLayout.Prop] = []
	if piece_count >= _cell_limit:
		return output
	var definition: MapBuildingDefinition = building.definition
	var plot: Rect2 = BuildingDecorLayout.footprint_of(definition, _module_m)
	var side: int = definition.door_side
	var variant: int = ("%d,%d:%s" % [_plan.cell.x, _plan.cell.y, definition.building_id]).hash()
	match _plan.district:
		DETACHED:
			if definition.building_type != "house":
				return output
			# Share the remaining panel budget so the last house still has a yard.
			_limit = piece_count + ceili(float(_cell_limit - piece_count) / float(_houses_left))
			_houses_left -= 1
			var normal: Vector2 = _normal(side)
			var yard: Rect2 = plot.grow(HOUSE_SIDE_M).expand(_edge(plot, normal) + normal * HOUSE_FRONT_M)
			if korean:
				_add_drives(output, definition, "concrete_drive", 4.0, 1.38)
				for offset: int in [0, 1, 3, 2]:
					_add_fence(output, "block_wall", yard, (side + offset) % 4, 0.0, 1.0)
				_place_near(output, "gas_cylinder" if variant % 3 == 0 else "shrub", plot, side, variant >> 5, 1.3)
				_place_near(output, "trash_bin", plot, side, variant >> 3, 1.35)
				return output
			_add_drives(output, definition, "gravel_drive" if variant % 2 == 0 else "concrete_drive", 6.0, 1.58)
			_place_near(output, "mailbox", plot, side, variant, HOUSE_FRONT_M + 0.42)
			_add_lawn(output, yard, LAWN_TINTS[(variant >> 4) % LAWN_TINTS.size()])
			if variant % 4 != 0:
				_place_near(output, "small_tree" if variant % 7 == 0 else "shrub",
					plot, side, variant >> 5, 1.56)
			for offset: int in [0, 1, 3, 2]:
				_add_fence(output, "wood_fence", yard, (side + offset) % 4, 0.0, 1.0)
		VILLA:
			if definition.building_type != "villa":
				return output
			_add_drives(output, definition, "concrete_drive", 4.0, 1.38)
			_add_fence(output, "block_wall", plot, side, 2.05, 0.93)
			_add_fence(output, "block_wall", plot, (side + 1 + 2 * (variant % 2)) % 4, 1.16, 0.75)
			_place_near(output, "flowerbed", plot, side, variant, 1.24)
			_place_near(output, "bike_rack", plot, side, variant >> 3, 1.27)
			_place_near(output, "trash_bin", plot, side, variant >> 5, 1.35)
		TRAILER:
			if definition.building_type != "trailer":
				return output
			_add_drives(output, definition, "gravel_drive", 4.6, 1.28)
			var flank: int = (side + 1 + 2 * (variant % 2)) % 4
			if variant % 4 != 0:
				_add_fence(output, "chain_fence", plot, flank, 1.1, 0.75)
			_place_near(output, "clothesline", plot, side, variant, 1.55)
			_place_near(output, "plastic_chair", plot, side, variant >> 3, 1.25)
			_place_near(output, "gas_cylinder", plot, flank, variant >> 4, 0.98)
		CENTER, INDUSTRIAL:
			if variant % 3 == 0 and definition.building_type in [
					"store", "supermarket", "warehouse", "materials_warehouse", "workshop", "garage", "factory"]:
				var back: int = (side + 2) % 4
				_place_near(output, "cargo_container", plot, back, variant, 2.0)
				_place_near(output, "pallet_stack", plot, back, variant >> 4, 1.24)
				_add_fence(output, "chain_fence", plot, (side + 1) % 4, 1.64, 0.66)
	return output


func _reserve_building(definition: MapBuildingDefinition, extras: Array[Dictionary], module_m: float) -> void:
	for part: Rect2i in BuildingDecorLayout.footprint_parts(definition):
		var area: Rect2 = _metres(Rect2i(definition.origin_tile + part.position, part.size), module_m)
		_buildings.append(area)
		# This strip covers all exterior windows, including in recessed walls.
		_walls.append(area.grow(WALL_CLEARANCE_M))
	var doors: Array[Dictionary] = [MapBuildingPlan.door_piece(definition)]
	doors.append_array(extras)
	_doors[definition.building_id] = doors
	for door: Dictionary in doors:
		var normal: Vector2 = _normal(door[MapBuildingPlan.KEY_ROTATION])
		var at: Vector2 = _threshold(door, normal, module_m)
		var length: float = MAX_APPROACH_M
		if definition.building_type == "gas_station":
			length *= 2.0
		_door_lanes.append(_oriented_rect(at + normal * length * 0.5, normal, maxf(GATE_WIDTH_M, module_m), length))


func _add_drives(output: Array[BuildingDecorLayout.Prop], definition: MapBuildingDefinition,
		asset: String, max_length: float, desired_width: float) -> void:
	if not _bounds.has(asset):
		return
	var width: float = minf(desired_width, _module_m * 1.6)
	for door: Dictionary in _doors[definition.building_id]:
		if piece_count == _limit:
			return
		var side: int = door[MapBuildingPlan.KEY_ROTATION]
		var normal: Vector2 = _normal(side)
		var at: Vector2 = _threshold(door, normal, _module_m) + normal * EPSILON_M
		var probe: Rect2 = _oriented_rect(at + normal * max_length * 0.5, normal, width, max_length)
		var length: float = max_length
		var allowed: Rect2 = probe.intersection(_land)
		if not allowed.has_area() or not allowed.grow(EPSILON_M * 0.5).has_point(at):
			continue
		length = (allowed.get_center() - at).dot(normal) * 2.0
		for blocks: Array[Rect2] in [_terrain_blocks, _buildings, _objects]:
			for block: Rect2 in blocks:
				var overlap: Rect2 = probe.intersection(block)
				if overlap.has_area():
					var near: float = (overlap.get_center() - at).dot(normal) - overlap.size.dot(normal.abs()) * 0.5
					length = minf(length, near - EPSILON_M)
		var area: Rect2 = _oriented_rect(at + normal * length * 0.5, normal, width, length)
		if length < 0.5 or not _land.encloses(area.grow(-EPSILON_M * 0.5)):
			continue
		var scale: Vector3 = Vector3(width, _drive_scale_y, length)
		_emit(output, asset, area.get_center(), _yaw(side), scale, _drive_y)
		_objects.append(area)


func _add_lawn(output: Array[BuildingDecorLayout.Prop], plot: Rect2, tint: Color) -> void:
	if not _bounds.has("lawn"):
		return
	var patches: Array[Rect2] = [plot.intersection(_land)]
	for blocks: Array[Rect2] in [_terrain_blocks, _buildings, _lawn]:
		for block: Rect2 in blocks:
			if plot.intersects(block):
				patches = _subtract(patches, block)
	for patch: Rect2 in patches:
		if piece_count == _limit:
			return
		if patch.size.x < 0.18 or patch.size.y < 0.18:
			continue
		_emit(output, "lawn", patch.get_center(), 0.0, Vector3(patch.size.x, 1.0, patch.size.y), _grass_y, tint)
		_lawn.append(patch)


func _add_fence(output: Array[BuildingDecorLayout.Prop], asset: String, plot: Rect2,
		side: int, offset: float, coverage: float) -> void:
	if not _bounds.has(asset) or piece_count == _limit:
		return
	var normal: Vector2 = _normal(side)
	var tangent: Vector2 = _tangent(normal)
	var at: Vector2 = _edge(plot, normal) + normal * offset
	var depth: float = _bounds[asset].size.z
	var length: float = plot.size.dot(tangent) * coverage - depth
	if length < MIN_PANEL_M:
		return
	var strip: Rect2 = _oriented_rect(at, normal, length, depth)
	var allowed: Rect2 = strip.intersection(_land)
	if allowed.size.dot(normal.abs()) < depth - EPSILON_M:
		return
	var spans: Array[Rect2] = [allowed]
	for blocks: Array[Rect2] in [_terrain_blocks, _walls, _door_lanes, _objects]:
		for block: Rect2 in blocks:
			var overlap: Rect2 = strip.intersection(block)
			if overlap.has_area():
				var cross_cut: Rect2 = _oriented_rect(overlap.get_center(), normal,
					overlap.size.dot(tangent) + EPSILON_M * 2.0, depth * 3.0)
				spans = _subtract(spans, cross_cut)
	for span: Rect2 in spans:
		var span_length: float = span.size.dot(tangent)
		if span_length < MIN_PANEL_M:
			continue
		var count: int = maxi(1, roundi(span_length / PANEL_M))
		var panel: float = span_length / count
		var placed: int = mini(count, _limit - piece_count)
		for i: int in range(placed):
			var center: Vector2 = span.get_center() + tangent * ((i + 0.5) * panel - span_length * 0.5)
			_emit(output, asset, center, _yaw(side), Vector3(panel / PANEL_M, 1.0, 1.0))
		var placed_length: float = panel * placed
		var placed_at: Vector2 = span.get_center() + tangent * (placed_length - span_length) * 0.5
		_objects.append(_oriented_rect(placed_at, normal, placed_length, depth))
		if piece_count == _limit:
			return


func _place_near(output: Array[BuildingDecorLayout.Prop], asset: String, plot: Rect2,
		side: int, variant: int, distance: float) -> void:
	if not _bounds.has(asset) or piece_count == _limit:
		return
	# Prefer the front, but try the two flanks and the back in tight lots.
	var direction: int = 1 if variant % 2 == 0 else -1
	for turn: int in [0, direction, -direction, 2]:
		var face: int = posmod(side + turn, 4)
		var normal: Vector2 = _normal(face)
		var tangent: Vector2 = _tangent(normal)
		var scale: Vector3 = Vector3.ONE
		if asset == "small_tree":
			scale *= 0.78
		var basis: Basis = Basis(Vector3.UP, _yaw(face)).scaled_local(scale)
		var reach: float = plot.size.dot(tangent) * 0.5
		var edge: Vector2 = _edge(plot, normal)
		for depth: float in [distance, distance + 0.65, maxf(0.92, distance - 0.48)]:
			for spread: float in [0.24, -0.24, 0.66, -0.66, 0.0]:
				var at: Vector2 = edge + normal * depth + tangent * reach * spread * direction
				var box: AABB = Transform3D(basis, Vector3(at.x, 0, at.y)) * _bounds[asset]
				var area: Rect2 = Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
				if _object_fits(area):
					_emit(output, asset, at, _yaw(face), scale)
					_objects.append(area.grow(EPSILON_M))
					return


func _object_fits(area: Rect2) -> bool:
	if not _land.encloses(area):
		return false
	for blocks: Array[Rect2] in [_terrain_blocks, _walls, _door_lanes, _objects]:
		for block: Rect2 in blocks:
			if area.intersects(block):
				return false
	return true


func _emit(output: Array[BuildingDecorLayout.Prop], asset: String, at: Vector2, yaw: float,
		scale: Vector3, height: float = 0.0, tint: Color = Color.WHITE) -> void:
	var pose: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled_local(scale), Vector3(at.x, height, at.y))
	output.append(BuildingDecorLayout.Prop.new(DIRECTORY + asset, pose, Rect2i(), tint))
	piece_count += 1


static func _subtract(source: Array[Rect2], block: Rect2) -> Array[Rect2]:
	var result: Array[Rect2] = []
	for area: Rect2 in source:
		var cut: Rect2 = area.intersection(block)
		if not cut.has_area():
			result.append(area)
			continue
		for remainder: Rect2 in [
			Rect2(area.position, Vector2(area.size.x, cut.position.y - area.position.y)),
			Rect2(Vector2(area.position.x, cut.end.y), Vector2(area.size.x, area.end.y - cut.end.y)),
			Rect2(Vector2(area.position.x, cut.position.y), Vector2(cut.position.x - area.position.x, cut.size.y)),
			Rect2(Vector2(cut.end.x, cut.position.y), Vector2(area.end.x - cut.end.x, cut.size.y)),
		]:
			if remainder.has_area():
				result.append(remainder)
	return result


static func _metres(area: Rect2i, module_m: float) -> Rect2:
	return Rect2(Vector2(area.position) * module_m, Vector2(area.size) * module_m)


static func _normal(side: int) -> Vector2:
	return Vector2(StructureGrid.SIDE_DIRECTIONS[side])


static func _tangent(normal: Vector2) -> Vector2:
	return Vector2(absf(normal.y), absf(normal.x))


static func _edge(plot: Rect2, normal: Vector2) -> Vector2:
	return plot.get_center() + normal * plot.size.dot(normal.abs()) * 0.5


static func _threshold(door: Dictionary, normal: Vector2, module_m: float) -> Vector2:
	return (Vector2(door[MapBuildingPlan.KEY_TILE]) + Vector2.ONE * 0.5 + normal * 0.5) * module_m


static func _oriented_rect(at: Vector2, normal: Vector2, width: float, depth: float) -> Rect2:
	var size: Vector2 = _tangent(normal) * width + normal.abs() * depth
	return Rect2(at - size * 0.5, size)


static func _yaw(side: int) -> float:
	return float(2 - side) * PI * 0.5
