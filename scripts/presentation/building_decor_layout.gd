class_name BuildingDecorLayout
extends RefCounted
## Turns one shipped or generated floor plan into cosmetic transforms.
## Door swings and a connected route to doors and containers stay clear.

const FLOOR_BASE_M: float = 0.03
const FLOOR_TOP_M: float = FLOOR_BASE_M + 0.046
const ROOF_EAVE_M: float = 2.60
const EAVE_OVERHANG_M: float = 0.19
const PROP_PADDING_M: float = 0.12
const GABLE_TYPES: Array[String] = ["house", "farmhouse", "barn", "shed", "church"]
const TILED_TYPES: Array[String] = ["clinic", "hospital", "pharmacy", "supermarket", "store"]

enum Placement { WALL, ROOM, ROW, NEAR_PREVIOUS }

# Entries are [model, placement, maximum count]. Repeated rows are spaced
# on the plan's long axis. The bounds used for fitting come from the GLBs.
const FURNITURE: Dictionary = {
	"house": [["kitchen", Placement.WALL, 1], ["bed", Placement.WALL, 1], ["sofa", Placement.WALL, 1],
		["table", Placement.ROOM, 1], ["chair", Placement.NEAR_PREVIOUS, 2]],
	"farmhouse": [["kitchen", Placement.WALL, 1], ["bed", Placement.WALL, 1],
		["table", Placement.ROOM, 1], ["chair", Placement.NEAR_PREVIOUS, 2],
		["hay_bales", Placement.WALL, 2], ["pen", Placement.WALL, 1]],
	"barn": [["hay_bales", Placement.WALL, 5], ["pen", Placement.ROW, 4],
		["lumber", Placement.WALL, 1]],
	"shed": [["shelf", Placement.WALL, 1], ["stacked_boxes", Placement.WALL, 2]],
	"store": [["counter", Placement.WALL, 1], ["market_shelf", Placement.ROW, 3]],
	"garage": [["shelf", Placement.WALL, 1], ["drums", Placement.WALL, 2]],
	"supermarket": [["checkout", Placement.ROW, 3], ["market_shelf", Placement.ROW, 15],
		["cart", Placement.WALL, 3], ["shelf", Placement.WALL, 4]],
	"gun_store": [["wall_display", Placement.WALL, 3], ["counter", Placement.ROOM, 1],
		["display_case", Placement.ROW, 3]],
	"police_station": [["bars", Placement.WALL, 3], ["desk", Placement.ROW, 6],
		["lockers", Placement.WALL, 4]],
	"fire_station": [["fire_engine", Placement.ROOM, 2], ["hose_rack", Placement.WALL, 3],
		["lockers", Placement.WALL, 3]],
	"factory": [["conveyor", Placement.ROW, 6], ["machine", Placement.ROW, 8],
		["drums", Placement.WALL, 6]],
	"materials_warehouse": [["lumber", Placement.ROW, 7], ["bricks", Placement.ROW, 7],
		["shelf", Placement.WALL, 8]],
	"warehouse": [["shelf", Placement.ROW, 6], ["stacked_boxes", Placement.WALL, 5]],
	"pharmacy": [["medicine_shelf", Placement.WALL, 4], ["pharmacy_counter", Placement.ROOM, 1]],
	"gas_station": [["counter", Placement.ROOM, 1], ["market_shelf", Placement.WALL, 2]],
	"school": [["board", Placement.WALL, 6], ["school_desk", Placement.ROW, 32]],
	"church": [["altar", Placement.WALL, 1], ["pew", Placement.ROW, 8]],
	"hospital": [["clinic_bed", Placement.WALL, 12], ["curtain", Placement.WALL, 10]],
	"clinic": [["clinic_bed", Placement.WALL, 2], ["curtain", Placement.WALL, 2]],
}


class Prop:
	var asset: String
	var pose: Transform3D
	## World tiles covered by the padded footprint, for interior props.
	var tiles: Rect2i

	func _init(model: String, transform: Transform3D, footprint: Rect2i = Rect2i()) -> void:
		asset = model
		pose = transform
		tiles = footprint


var _building: MapBuildingDefinition
var _size: Vector2i
var _module_m: float
var _floor_m: float
var _seed: int
var _walls: PackedByteArray
var _edges: PackedByteArray
var _reserved: PackedByteArray
var _occupied: PackedByteArray
var _entries: Array[Vector2i] = []
var _containers: Array[Vector2i] = []
var _wall_starts: Array[Vector3i] = []


## Resolves farm and barn archetypes whose base building types are shared.
static func profile_of(building: MapBuildingDefinition, archetype: String = "") -> String:
	if archetype in ["farmhouse", "barn"]:
		return archetype
	# F-35 homes without art of their own yet are drawn as houses.
	if building.building_type in ["villa", "trailer", "apartment", "cabin"]:
		return "house"
	if building.building_type == "workshop":
		return "garage"
	return building.building_type


## Horizontal footprint in metres, with the same half-open boundary as the grid.
static func footprint_of(building: MapBuildingDefinition, module_m: float) -> Rect2:
	return Rect2(Vector2(building.origin_tile) * module_m, Vector2(building.size_tiles) * module_m)


## A roof's ridge follows the long axis. The hash varies the residential palette.
static func roof_for(building: MapBuildingDefinition, profile: String, module_m: float, seed_value: int) -> Prop:
	var plot: Rect2 = footprint_of(building, module_m)
	var span: Vector2 = plot.size + Vector2.ONE * (EAVE_OVERHANG_M * 2.0)
	var gable: bool = profile in GABLE_TYPES
	var crosswise: bool = gable and span.y > span.x
	var width: float = span.y if crosswise else span.x
	var depth: float = span.x if crosswise else span.y
	var rise: float = clampf(depth * 0.21, 0.75, 2.45) if gable else 1.0
	var asset: String = "roof_flat"
	if gable:
		asset = "roof_gable_slate" if (seed_value ^ building.building_id.hash()) & 3 == 0 else "roof_gable"
	var center: Vector2 = plot.get_center()
	var basis: Basis = Basis(Vector3.UP, PI * 0.5 if crosswise else 0.0).scaled_local(Vector3(width, rise, depth))
	return Prop.new(asset, Transform3D(basis, Vector3(center.x, ROOF_EAVE_M, center.y)))


## One slab per generated building, overlapping the inner face of the walls.
static func floor_for(building: MapBuildingDefinition, profile: String, module_m: float) -> Prop:
	var plot: Rect2 = footprint_of(building, module_m)
	var asset: String = "floor_concrete"
	if profile in ["house", "farmhouse", "church", "barn"]:
		asset = "floor_wood"
	elif profile in TILED_TYPES:
		asset = "floor_tile"
	var center: Vector2 = plot.get_center()
	var basis: Basis = Basis.from_scale(Vector3(plot.size.x, 1.0, plot.size.y))
	return Prop.new(asset, Transform3D(basis, Vector3(center.x, FLOOR_BASE_M, center.y)))


## Asset names needed by the streamer, with slab and roof meshes first.
static func asset_names() -> Array[String]:
	var names: Array[String] = ["roof_gable", "roof_gable_slate", "roof_flat",
		"floor_wood", "floor_tile", "floor_concrete", "pump", "canopy"]
	for profile: String in FURNITURE:
		for spec: Array in FURNITURE[profile]:
			var asset: String = spec[0]
			if asset not in names:
				names.append(asset)
	return names


func _init(building: MapBuildingDefinition, interior: Array[Dictionary], extra_doors: Array[Dictionary],
		module_m: float, floor_m: float, seed_value: int) -> void:
	_building = building
	_size = building.size_tiles
	_module_m = module_m
	_floor_m = floor_m
	_seed = (seed_value ^ building.building_id.hash()) & 0x7fffffff
	var area: int = _size.x * _size.y
	_walls.resize(area)
	_edges.resize(area)
	_reserved.resize(area)
	_occupied.resize(area)
	for side: int in range(StructureGrid.ROTATION_COUNT):
		var horizontal: bool = side % 2 == 0
		for along: int in range(_size.x if horizontal else _size.y):
			var tile: Vector2i = Vector2i(along, 0 if side == 0 else _size.y - 1) if horizontal else Vector2i(0 if side == 3 else _size.x - 1, along)
			_edges[_index(tile)] |= 1 << side
			_walls[_index(tile)] |= 1 << side
	_mark_piece(MapBuildingPlan.door_piece(building))
	for piece: Dictionary in extra_doors:
		_mark_piece(piece)
	for piece: Dictionary in interior:
		_mark_piece(piece)
	# F-35: no furniture on the tiles a footprint leaves out (cut_rects).
	for cut: Rect2i in building.cut_rects:
		for x: int in range(cut.position.x, cut.end.x):
			for z: int in range(cut.position.y, cut.end.y):
				if _inside(Vector2i(x, z)):
					_occupied[_index(Vector2i(x, z))] = 1
	for placement: MapContainerPlacement in building.containers:
		if placement != null and _inside(placement.tile_offset):
			_containers.append(placement.tile_offset)
			_occupied[_index(placement.tile_offset)] = 1
	_reserve_routes()
	if building.building_type in ["police_station", "school", "hospital"]:
		_reserve_corridor()
	for z: int in range(_size.y):
		for x: int in range(_size.x):
			var tile: Vector2i = Vector2i(x, z)
			var walls: int = _walls[_index(tile)]
			for side: int in range(StructureGrid.ROTATION_COUNT):
				if walls & (1 << side):
					_wall_starts.append(Vector3i(x, z, side))


## Builds deterministic, non-intersecting props in the remaining floor area.
## Missing models leave their space empty.
func props_for(profile: String, bounds: Dictionary[String, AABB]) -> Array[Prop]:
	var props: Array[Prop] = []
	var previous: Rect2i = Rect2i()
	for spec: Array in FURNITURE.get(profile, []):
		var asset: String = spec[0]
		if not bounds.has(asset):
			previous = Rect2i()
			continue
		var placement: int = spec[1]
		var repeat: int = spec[2]
		var neighbor: Rect2i = previous
		previous = Rect2i()
		for index: int in range(repeat):
			var prop: Prop = _place(asset, bounds[asset], placement, index, neighbor)
			if prop == null:
				break
			props.append(prop)
			previous = prop.tiles
	if profile == "gas_station":
		_add_forecourt(props, bounds)
	return props


## Floor tiles kept open by the access paths, in world tile coordinates.
func access_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for index: int in range(_reserved.size()):
		if _reserved[index] != 0:
			tiles.append(_tile(index) + _building.origin_tile)
	return tiles


func _mark_piece(piece: Dictionary) -> void:
	var tile: Vector2i = (piece[MapBuildingPlan.KEY_TILE] as Vector2i) - _building.origin_tile
	var side: int = piece[MapBuildingPlan.KEY_ROTATION]
	var direction: Vector2i = StructureGrid.SIDE_DIRECTIONS[side]
	var door: bool = piece[MapBuildingPlan.KEY_DEFINITION_ID] == _building.door_definition_id
	_mark_edge(tile, side, door)
	_mark_edge(tile + direction, (side + 2) % StructureGrid.ROTATION_COUNT, door)


func _mark_edge(tile: Vector2i, side: int, door: bool) -> void:
	if not _inside(tile):
		return
	var index: int = _index(tile)
	_edges[index] |= 1 << side
	if door:
		_walls[index] &= ~(1 << side)
		_entries.append(tile)
		_reserved[index] = 1
		var approach: Vector2i = tile - StructureGrid.SIDE_DIRECTIONS[side]
		if _inside(approach) and _walls[index] & (1 << ((side + 2) % 4)) == 0:
			_reserved[_index(approach)] = 1
	else:
		_walls[index] |= 1 << side


func _reserve_routes() -> void:
	# A single breadth-first tree through open edges, rooted at the front
	# door. Trace back from each door and the nearest side of each container.
	if _entries.is_empty():
		return
	var parents: PackedInt32Array = []
	parents.resize(_reserved.size())
	parents.fill(-1)
	var distance: PackedInt32Array = []
	distance.resize(parents.size())
	var root: int = _index(_entries[0])
	var queue: PackedInt32Array = [root]
	parents[root] = root
	var visited: int = 0
	while visited < queue.size():
		var index: int = queue[visited]
		var tile: Vector2i = _tile(index)
		visited += 1
		for side: int in range(StructureGrid.ROTATION_COUNT):
			var next: Vector2i = tile + StructureGrid.SIDE_DIRECTIONS[side]
			if _walls[index] & (1 << side) != 0 or not _inside(next):
				continue
			var step: int = _index(next)
			if parents[step] == -1 and _occupied[step] == 0:
				parents[step] = index
				distance[step] = distance[index] + 1
				queue.append(step)
	var connected: PackedByteArray = []
	connected.resize(parents.size())
	for entry: Vector2i in _entries:
		_reserve_path(_index(entry), parents, connected)
	for tile: Vector2i in _containers:
		var walls: int = _walls[_index(tile)]
		var chosen: int = -1
		# Keep the four immediate approaches clear, with one connected route
		# per container. Tracing all four could fill whole rooms with paths.
		for side: int in range(StructureGrid.ROTATION_COUNT):
			var next: Vector2i = tile + StructureGrid.SIDE_DIRECTIONS[side]
			if walls & (1 << side) != 0 or not _inside(next):
				continue
			var index: int = _index(next)
			_reserved[index] = 1
			if parents[index] >= 0 and (chosen < 0 or connected[index] > connected[chosen]
					or (connected[index] == connected[chosen] and distance[index] < distance[chosen])):
				chosen = index
		_reserve_path(chosen, parents, connected)
	# Furniture must never occupy an enclosed or inaccessible tile.
	for index: int in range(parents.size()):
		if parents[index] < 0:
			_reserved[index] = 1


func _reserve_corridor() -> void:
	# The corridor archetype's paired partitions are two tiles apart.
	# Include the partition's door edges so a doorway never breaks the strip.
	var along_x: bool = _size.x >= _size.y
	var across: Vector2i = Vector2i.DOWN if along_x else Vector2i.RIGHT
	var low_side: int = 0 if along_x else 3
	var high_side: int = 2 if along_x else 1
	for index: int in range(_edges.size()):
		if _edges[index] & (1 << low_side) == 0:
			continue
		var other: Vector2i = _tile(index) + across
		if _inside(other) and _edges[_index(other)] & (1 << high_side) != 0:
			_reserved[index] = 1
			_reserved[_index(other)] = 1


func _reserve_path(index: int, parents: PackedInt32Array, connected: PackedByteArray) -> void:
	while index >= 0 and connected[index] == 0:
		_reserved[index] = 1
		connected[index] = 1
		index = parents[index]


func _place(asset: String, bounds: AABB, placement: int, repeat: int, neighbor: Rect2i) -> Prop:
	var preferred_side: int = 0 if _size.x >= _size.y else 3
	if asset == "fire_engine":
		preferred_side = (_building.door_side + 2) % 4
	var local_size: Vector2 = Vector2(bounds.size.x, bounds.size.z) + Vector2.ONE * PROP_PADDING_M
	var tile_size: Vector2i = Vector2i(ceilf(local_size.x / _module_m), ceilf(local_size.y / _module_m))
	var chosen: Vector3i = Vector3i(-1, -1, preferred_side)
	var fit: Rect2i = Rect2i()
	var start_index: int = (_seed ^ asset.hash()) + repeat * 83
	var twice_near: Vector2i = (neighbor.position - _building.origin_tile) * 2 + neighbor.size
	if placement == Placement.WALL:
		for offset: int in range(_wall_starts.size()):
			var edge: Vector3i = _wall_starts[posmod(start_index + offset, _wall_starts.size())]
			var side: int = edge.z
			var turned: Vector2i = tile_size if side % 2 == 0 else Vector2i(tile_size.y, tile_size.x)
			var tile: Vector2i = Vector2i(edge.x, edge.y)
			# For high walls, the checked edge is at the upper extent of the model.
			var start: Vector2i = tile
			if side == 1:
				start.x -= turned.x - 1
			elif side == 2:
				start.y -= turned.y - 1
			if _fits(Rect2i(start, turned)) and _wall_run(tile, turned, side):
				chosen = Vector3i(start.x, start.y, side)
				fit = Rect2i(start, turned)
				break
		if not fit.has_area():
			return _place(asset, bounds, Placement.ROOM, repeat, neighbor)
	else:
		var turned: Vector2i = tile_size if preferred_side % 2 == 0 else Vector2i(tile_size.y, tile_size.x)
		var room: Vector2i = _size - turned + Vector2i.ONE
		if room.x <= 0 or room.y <= 0:
			return null
		var area: int = room.x * room.y
		var best: int = 2147483647
		for offset: int in range(area):
			var index: int = posmod(start_index + offset, area)
			@warning_ignore("integer_division")
			var at: Vector2i = Vector2i(index % room.x, index / room.x)
			if placement == Placement.ROW:
				# Keep repeated fixtures in lanes with a full tile between rows.
				var lane: int = at.y if preferred_side % 2 == 0 else at.x
				var depth: int = turned.y if preferred_side % 2 == 0 else turned.x
				if posmod(lane - _seed, depth + 1) != 0:
					continue
			var candidate: Rect2i = Rect2i(at, turned)
			if not _fits(candidate):
				continue
			if placement != Placement.NEAR_PREVIOUS or not neighbor.has_area():
				fit = candidate
				break
			var delta: Vector2i = at * 2 + turned - twice_near
			var distance: int = absi(delta.x) + absi(delta.y)
			if distance < best:
				best = distance
				fit = candidate
		if placement == Placement.ROW and not fit.has_area() and repeat == 0:
			return _place(asset, bounds, Placement.ROOM, repeat, neighbor)
	if not fit.has_area():
		return null
	for z: int in range(fit.position.y, fit.end.y):
		for x: int in range(fit.position.x, fit.end.x):
			_occupied[_index(Vector2i(x, z))] = 1
	fit.position += _building.origin_tile
	var basis: Basis = Basis(Vector3.UP, -float(chosen.z) * PI * 0.5)
	var center: Vector2 = Rect2(fit).get_center() * _module_m
	var origin: Vector3 = Vector3(center.x, _floor_m, center.y)
	# Center the actual asymmetric model (for example desk + chair) inside
	# the tested tile rectangle and stand its lowest point on the floor.
	var measured: Vector3 = bounds.get_center()
	origin -= basis * Vector3(measured.x, bounds.position.y, measured.z)
	return Prop.new(asset, Transform3D(basis, origin), fit)


func _fits(rect: Rect2i) -> bool:
	if not _inside(rect.position) or not _inside(rect.end - Vector2i.ONE):
		return false
	for z: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			var index: int = _index(Vector2i(x, z))
			if _reserved[index] != 0 or _occupied[index] != 0:
				return false
			if x + 1 < rect.end.x and _edges[index] & (1 << 1) != 0:
				return false
			if z + 1 < rect.end.y and _edges[index] & (1 << 2) != 0:
				return false
	return true


func _wall_run(tile: Vector2i, size: Vector2i, side: int) -> bool:
	var along: Vector2i = Vector2i.RIGHT if side % 2 == 0 else Vector2i.DOWN
	for step: int in range(size.x if side % 2 == 0 else size.y):
		if _walls[_index(tile + along * step)] & (1 << side) == 0:
			return false
	return true


func _add_forecourt(props: Array[Prop], bounds: Dictionary[String, AABB]) -> void:
	if not bounds.has("canopy") and not bounds.has("pump"):
		return
	var plot: Rect2 = footprint_of(_building, _module_m)
	var side: int = _building.door_side
	var normal: Vector2 = Vector2(StructureGrid.SIDE_DIRECTIONS[side])
	var along: Vector2 = Vector2(normal.y, normal.x).abs()
	var length: float = plot.size.dot(along)
	var depth: float = plot.size.dot(normal.abs())
	var door_at: float = (float(_building.door_offset) + 0.5) * _module_m
	var low_side: bool = door_at > length * 0.5
	# Leave the front door lane clear and keep the canopy within the lot's
	# two-tile yard. Small non-standard grids omit this exterior set.
	var canopy_size: Vector2 = Vector2(3.62, 1.77)
	var room: float = door_at if low_side else length - door_at
	if room < canopy_size.x + _module_m * 0.5 or 2.0 * _module_m < canopy_size.y + 0.12:
		return
	var shift: float = (canopy_size.x * 0.5 + 0.06 - length * 0.5) * (1.0 if low_side else -1.0)
	var at: Vector2 = plot.get_center() + along * shift + normal * (depth * 0.5 + canopy_size.y * 0.5 + 0.06)
	var yaw: float = float(2 - side) * PI * 0.5
	if bounds.has("canopy"):
		props.append(Prop.new("canopy", Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, FLOOR_BASE_M, at.y))))
	if bounds.has("pump"):
		for offset: float in [-0.73, 0.73]:
			var pump_at: Vector2 = at + along * offset
			props.append(Prop.new("pump", Transform3D(Basis(Vector3.UP, yaw), Vector3(pump_at.x, FLOOR_BASE_M, pump_at.y))))


func _inside(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < _size.x and tile.y < _size.y


func _index(tile: Vector2i) -> int:
	return tile.x + tile.y * _size.x


@warning_ignore("integer_division")
func _tile(index: int) -> Vector2i:
	return Vector2i(index % _size.x, index / _size.x)
