class_name BuildingDecorLayout
extends RefCounted
## Turns one shipped or generated floor plan into cosmetic transforms.
## Door swings and a connected route to doors and containers stay clear.

const FLOOR_BASE_M: float = 0.03
const FLOOR_TOP_M: float = FLOOR_BASE_M + 0.046
const ROOF_EAVE_M: float = 2.60
const EAVE_OVERHANG_M: float = 0.19
const PROP_PADDING_M: float = 0.12
const GABLE_TYPES: Array[String] = ["house", "duplex", "farmhouse", "barn", "shed", "church", "cabin"]
const TILED_TYPES: Array[String] = ["clinic", "hospital", "pharmacy", "supermarket", "store", "villa"]
const UNIT_TYPES: Array[String] = ["duplex", "villa", "apartment"]
const CORRIDOR_TYPES: Array[String] = ["police_station", "school", "hospital", "apartment"]
const ROOF_ASSETS: Array[String] = ["roof_gable", "roof_gable_slate", "roof_flat",
	"roof_trailer", "roof_villa", "roof_apartment", "villa_parapet"]
const FACADES: Dictionary = {
	"house": "house_siding", "duplex": "house_siding", "villa": "villa_brick",
	"apartment": "apartment_panel", "trailer": "trailer_metal", "cabin": "cabin_logs",
	"workshop": "workshop_metal", "repair_garage": "workshop_metal",
}
const EXTERIOR_ASSETS: Array[String] = ["trailer_running_gear", "trailer_step", "repair_roller_door"]
const FURNITURE_FALLBACKS: Dictionary = {
	"trailer_bed": "bed", "trailer_kitchen": "kitchen", "trailer_table": "table",
	"tool_rack": "shelf", "workbench": "table",
}
const WALL_TINTS: Array[Color] = [Color.WHITE, Color(0.86, 0.94, 1.0), Color(1.0, 0.87, 0.76)]
const ROOF_TINTS: Array[Color] = [Color.WHITE, Color(0.88, 0.95, 1.0), Color(0.83, 0.78, 0.72)]
const WINDOW_SPACING_TILES: int = 3
## Step 2 pilot only (no Style A piece has these names, so Style A skips them):
## a post that closes the notch where two cladding runs meet at an outer
## corner, the cladding around a door, and material variants of some pieces.
const CORNER_SUFFIX: String = "_corner"
const DOOR_SUFFIX: String = "_door"
const WINDOW_SUFFIX: String = "_window"
const FACADE_VARIANTS: Dictionary = {"villa_brick": "~tile", "apartment_panel": "~dryvit"}
const ROOF_VARIANTS: Dictionary = {"roof_villa": "~green", "roof_apartment": "~green", "roof_flat": "~green"}
const PARAPET_VARIANT: String = "~tile"
## exterior_for: the variant follows from the building's id (the generated map).
const VARIANT_BY_ID: String = "?"
const CORNER_QUADRANTS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(-1, 1)]
const GARAGE_PANEL_TILES: int = 3

enum Placement { WALL, ROOM, ROW, NEAR_PREVIOUS }

# Entries are [model, placement, maximum count]. Repeated rows are spaced
# on the plan's long axis. The bounds used for fitting come from the GLBs.
const FURNITURE: Dictionary = {
	"house": [["kitchen", Placement.WALL, 1], ["bed", Placement.WALL, 1], ["sofa", Placement.WALL, 1],
		["table", Placement.ROOM, 1], ["chair", Placement.NEAR_PREVIOUS, 2]],
	"trailer": [["trailer_bed", Placement.WALL, 1], ["trailer_kitchen", Placement.WALL, 1],
		["trailer_table", Placement.WALL, 1]],
	"cabin": [["cabin_stove", Placement.WALL, 1], ["bed", Placement.WALL, 1],
		["kitchen", Placement.WALL, 1], ["table", Placement.ROOM, 1], ["chair", Placement.NEAR_PREVIOUS, 2]],
	"workshop": [["workbench", Placement.WALL, 2], ["tool_rack", Placement.WALL, 2]],
	"repair_garage": [["repair_car", Placement.ROOM, 1], ["workbench", Placement.WALL, 1],
		["tool_rack", Placement.WALL, 1], ["drums", Placement.WALL, 2]],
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
	var tint: Color
	## World tiles covered by the padded footprint, for interior props.
	var tiles: Rect2i

	func _init(model: String, transform: Transform3D, footprint: Rect2i = Rect2i(), color: Color = Color.WHITE) -> void:
		asset = model
		pose = transform
		tint = color
		tiles = footprint


class Household:
	var bounds: Rect2i
	var wall_starts: Array[Vector3i] = []

	func _init(tile: Vector2i) -> void:
		bounds = Rect2i(tile, Vector2i.ONE)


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
var _outer_entries: Array[Vector2i] = []
var _corridor: PackedByteArray
var _units: PackedInt32Array
var _households: Array[Household] = []
var _containers: Array[Vector2i] = []
var _wall_starts: Array[Vector3i] = []


## Resolves archetypes that share a gameplay building type.
static func profile_of(building: MapBuildingDefinition, archetype: String = "") -> String:
	if archetype in ["farmhouse", "barn", "duplex", "repair_garage"]:
		return archetype
	return building.building_type


## Horizontal bounds in metres, with the same half-open boundary as the grid.
static func footprint_of(building: MapBuildingDefinition, module_m: float) -> Rect2:
	return Rect2(Vector2(building.origin_tile) * module_m, Vector2(building.size_tiles) * module_m)


## Disjoint local rectangles that cover the footprint exactly.
static func footprint_parts(building: MapBuildingDefinition) -> Array[Rect2i]:
	var parts: Array[Rect2i] = [Rect2i(Vector2i.ZERO, building.size_tiles)]
	for cut: Rect2i in building.cut_rects:
		var remaining: Array[Rect2i] = []
		for part: Rect2i in parts:
			var hole: Rect2i = part.intersection(cut)
			if not hole.has_area():
				remaining.append(part)
				continue
			# Take the full-width strips first so the main roof can run past
			# the ends of an L, T or U wing without an extra transverse seam.
			if building.size_tiles.y > building.size_tiles.x:
				_append_rect(remaining, part.position, Vector2i(hole.position.x, part.end.y))
				_append_rect(remaining, Vector2i(hole.end.x, part.position.y), part.end)
				_append_rect(remaining, Vector2i(hole.position.x, part.position.y), Vector2i(hole.end.x, hole.position.y))
				_append_rect(remaining, Vector2i(hole.position.x, hole.end.y), Vector2i(hole.end.x, part.end.y))
			else:
				_append_rect(remaining, part.position, Vector2i(part.end.x, hole.position.y))
				_append_rect(remaining, Vector2i(part.position.x, hole.end.y), part.end)
				_append_rect(remaining, Vector2i(part.position.x, hole.position.y), Vector2i(hole.position.x, hole.end.y))
				_append_rect(remaining, Vector2i(hole.end.x, hole.position.y), Vector2i(part.end.x, hole.end.y))
		parts = remaining
	return parts


static func _append_rect(parts: Array[Rect2i], low: Vector2i, high: Vector2i) -> void:
	var rect: Rect2i = Rect2i(low, high - low)
	if rect.has_area():
		parts.append(rect)


## The legacy kit is also used when an archetype-specific model is unavailable.
static func fallback_profile(profile: String) -> String:
	if profile in ["villa", "apartment", "trailer", "cabin", "duplex"]:
		return "house"
	if profile in ["workshop", "repair_garage"]:
		return "garage"
	return profile


static func roof_asset_for(building: MapBuildingDefinition, profile: String, seed_value: int) -> String:
	match profile:
		"villa": return "roof_villa"
		"apartment": return "roof_apartment"
		"trailer": return "roof_trailer"
	if profile in GABLE_TYPES:
		return "roof_gable_slate" if (seed_value ^ building.building_id.hash()) & 3 == 0 else "roof_gable"
	return "roof_flat"


## Parts share an eave level and pitch. Cut footprints have flush edges at
## their joins and courtyards, so roof pieces never overlap on those edges.
static func roofs_for(building: MapBuildingDefinition, profile: String, module_m: float,
		seed_value: int, parts: Array[Rect2i], use_parapet: bool = true,
		roof_variant: String = "", parapet_variant: String = "") -> Array[Prop]:
	var asset: String = roof_asset_for(building, profile, seed_value) + roof_variant
	var gable: bool = profile in GABLE_TYPES
	var roofs: Array[Prop] = []
	var overhang: float = EAVE_OVERHANG_M if building.cut_rects.is_empty() and profile != "villa" else 0.0
	var tint: Color = ROOF_TINTS[building.building_id.hash() % ROOF_TINTS.size()] if FACADES.has(profile) else Color.WHITE
	for part: Rect2i in parts:
		var span: Vector2 = Vector2(part.size) * module_m + Vector2.ONE * (overhang * 2.0)
		var crosswise: bool = (gable or profile == "trailer") and building.size_tiles.y > building.size_tiles.x
		var width: float = span.y if crosswise else span.x
		var depth: float = span.x if crosswise else span.y
		var rise: float = clampf(depth * 0.21, 0.75, 2.45) if gable else 1.0
		var basis: Basis = Basis(Vector3.UP, PI * 0.5 if crosswise else 0.0).scaled_local(Vector3(width, rise, depth))
		roofs.append(Prop.new(asset, Transform3D(basis, _part_center(building, part, module_m, ROOF_EAVE_M)), Rect2i(), tint))
	if profile == "villa" and use_parapet:
		for edge: EdgeRun in _boundary_runs(building):
			roofs.append(_edge_prop("villa_parapet" + parapet_variant, edge, building, module_m, ROOF_EAVE_M, tint))
	return roofs


## Pilot material variant of a building's cladding ("~tile") or "" (about half
## of the buildings of a kind). The caller checks that the variant exists.
static func facade_variant_for(building: MapBuildingDefinition, profile: String) -> String:
	var variant: String = FACADE_VARIANTS.get(FACADES.get(profile, ""), "")
	return variant if (building.building_id.hash() >> 5) & 1 == 1 else ""


static func roof_variant_for(building: MapBuildingDefinition, roof_asset: String) -> String:
	var variant: String = ROOF_VARIANTS.get(roof_asset, "")
	return variant if (building.building_id.hash() >> 7) & 1 == 1 else ""


## Names the pilot streamer loads on top of asset_names(): roof variants first.
static func pilot_roof_asset_names() -> Array[String]:
	var names: Array[String] = []
	for roof: String in ROOF_VARIANTS:
		names.append(roof + str(ROOF_VARIANTS[roof]))
	names.append("villa_parapet" + PARAPET_VARIANT)
	# Busan map: the parapet in every cladding of BusanBuildingLook.
	for variant: String in BusanBuildingLook.BRICK_VARIANTS:
		if not variant.is_empty() and not names.has("villa_parapet" + variant):
			names.append("villa_parapet" + variant)
	return names


static func pilot_shell_asset_names() -> Array[String]:
	var names: Array[String] = []
	for asset: String in FACADES.values():
		if asset + CORNER_SUFFIX in names:
			continue
		var variants: Array[String] = [""]
		if FACADE_VARIANTS.has(asset):
			variants.append(str(FACADE_VARIANTS[asset]))
		for variant: String in variants:
			for suffix: String in [CORNER_SUFFIX, DOOR_SUFFIX]:
				names.append(asset + suffix + variant)
			if not variant.is_empty():
				names.append(asset + variant)
				names.append(asset + WINDOW_SUFFIX + variant)
	return names


## Names the pilot streamer loads for the Busan map (BusanBuildingLook): every
## variant of the two claddings Korean buildings wear, and of the parapet.
static func busan_shell_asset_names() -> Array[String]:
	var names: Array[String] = []
	var variants: Dictionary[String, PackedStringArray] = BusanBuildingLook.facade_variants()
	for asset: String in variants:
		for variant: String in variants[asset]:
			for suffix: String in ["", WINDOW_SUFFIX, CORNER_SUFFIX, DOOR_SUFFIX]:
				names.append(asset + suffix + variant)
	return names


## Outer corners of the footprint: where a tile has no neighbour on two
## adjacent sides. The pose puts a piece's +X +Z quadrant outside the corner.
static func _corner_props(asset: String, building: MapBuildingDefinition, module_m: float, tint: Color) -> Array[Prop]:
	var props: Array[Prop] = []
	for x: int in range(building.size_tiles.x):
		for z: int in range(building.size_tiles.y):
			var tile: Vector2i = Vector2i(x, z)
			if not building.has_tile(tile):
				continue
			for index: int in range(CORNER_QUADRANTS.size()):
				var quadrant: Vector2i = CORNER_QUADRANTS[index]
				if building.has_tile(tile + Vector2i(quadrant.x, 0)) or building.has_tile(tile + Vector2i(0, quadrant.y)):
					continue
				var at: Vector2 = Vector2(building.origin_tile + tile + Vector2i(maxi(quadrant.x, 0), maxi(quadrant.y, 0))) * module_m
				props.append(Prop.new(asset, Transform3D(Basis(Vector3.UP, float(index) * PI * 0.5), Vector3(at.x, 0.0, at.y)), Rect2i(), tint))
	return props


## Slabs use the same disjoint partition as the roofs.
static func floor_asset_for(profile: String) -> String:
	if profile in ["house", "farmhouse", "church", "barn", "cabin", "duplex", "trailer", "apartment"]:
		return "floor_wood"
	return "floor_tile" if profile in TILED_TYPES else "floor_concrete"


static func floors_for(building: MapBuildingDefinition, asset: String, module_m: float, parts: Array[Rect2i]) -> Array[Prop]:
	var floors: Array[Prop] = []
	for part: Rect2i in parts:
		var span: Vector2 = Vector2(part.size) * module_m
		var basis: Basis = Basis.from_scale(Vector3(span.x, 1, span.y))
		floors.append(Prop.new(asset, Transform3D(basis, _part_center(building, part, module_m, FLOOR_BASE_M))))
	return floors


static func _part_center(building: MapBuildingDefinition, part: Rect2i, module_m: float, height: float) -> Vector3:
	var center: Vector2 = (Rect2(part).get_center() + Vector2(building.origin_tile)) * module_m
	return Vector3(center.x, height, center.y)


class EdgeRun:
	var tile: Vector2i
	var side: int
	var length: int

	func _init(start: Vector2i, facing: int, tiles: int) -> void:
		tile = start
		side = facing
		length = tiles


## Extracts perimeter runs, including the walls along an inset courtyard.
## Pass the outer door slots when the pieces must leave those slots open.
static func _boundary_runs(building: MapBuildingDefinition, doors: Dictionary[Vector3i, bool] = {}) -> Array[EdgeRun]:
	var runs: Array[EdgeRun] = []
	for side: int in range(StructureGrid.ROTATION_COUNT):
		var horizontal: bool = side % 2 == 0
		var along: Vector2i = Vector2i.RIGHT if horizontal else Vector2i.DOWN
		var across: Vector2i = Vector2i.DOWN if horizontal else Vector2i.RIGHT
		var length: int = building.size_tiles.x if horizontal else building.size_tiles.y
		var depth: int = building.size_tiles.y if horizontal else building.size_tiles.x
		var direction: Vector2i = StructureGrid.SIDE_DIRECTIONS[side]
		var rows: Array[int] = [0 if side in [0, 3] else depth - 1]
		if not building.cut_rects.is_empty():
			rows.assign(range(depth))
		for row: int in rows:
			var start: int = -1
			for step: int in range(length + 1):
				var tile: Vector2i = along * step + across * row
				var edge: bool = (step < length and building.has_tile(tile) and not building.has_tile(tile + direction)
					and not doors.has(Vector3i(tile.x, tile.y, side)))
				if edge and start < 0:
					start = step
				elif not edge and start >= 0:
					runs.append(EdgeRun.new(along * start + across * row, side, step - start))
					start = -1
	return runs


static func _edge_prop(asset: String, edge: EdgeRun, building: MapBuildingDefinition,
		module_m: float, height: float = 0.0, tint: Color = Color.WHITE, stretch: bool = true) -> Prop:
	var normal: Vector2 = Vector2(StructureGrid.SIDE_DIRECTIONS[edge.side])
	var along: Vector2 = Vector2(normal.y, normal.x).abs()
	var at: Vector2 = (Vector2(building.origin_tile + edge.tile) + Vector2(0.5, 0.5)
		+ normal * 0.5 + along * (float(edge.length - 1) * 0.5)) * module_m
	var basis: Basis = Basis(Vector3.UP, float(2 - edge.side) * PI * 0.5)
	if stretch:
		basis = basis.scaled_local(Vector3(edge.length * module_m, 1.0, 1.0))
	return Prop.new(asset, Transform3D(basis, Vector3(at.x, height, at.y)), Rect2i(), tint)


## Whether an asset is the piece of a cladding that has a window in it (exterior_for).
static func is_window_asset(asset: String) -> bool:
	for profile: String in FACADES:
		if asset.begins_with(str(FACADES[profile]) + WINDOW_SUFFIX):
			return true
	return false


## The slots of the building grid of edges given as (tile x, tile z, side).
static func slots_of_edges(edges: Array[Vector3i]) -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	for edge: Vector3i in edges:
		slots.append(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, Vector2i(edge.x, edge.y), edge.z))
	return slots


## Edges (tile x, tile z, side) that get no cladding, like the doors: the
## glass of a shop front stands there (BusanKitCell).
static func _leave_open(door_slots: Dictionary[Vector3i, bool], building: MapBuildingDefinition, open_edges: Array[Vector3i]) -> void:
	for edge: Vector3i in open_edges:
		door_slots[Vector3i(edge.x - building.origin_tile.x, edge.y - building.origin_tile.y, edge.z)] = true


## Where along a run of wall (tiles from its start) the cladding has a window;
## `start`: the first tile that is free (after a garage door).
static func window_steps(start: int, length: int) -> PackedInt32Array:
	return PackedInt32Array(range(start + 1, length, WINDOW_SPACING_TILES))


## The edges of the building grid (StructureGrid slots) on which the cladding
## of `exterior_for` has a window, for a `profile` it has a facade for.
static func window_slots(building: MapBuildingDefinition, profile: String, extra_doors: Array[Dictionary], open_edges: Array[Vector3i] = []) -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	if not FACADES.has(profile):
		return slots
	var outer_doors: Array[Dictionary] = [MapBuildingPlan.door_piece(building)]
	outer_doors.append_array(extra_doors)
	var door_slots: Dictionary[Vector3i, bool] = {}
	for door: Dictionary in outer_doors:
		var tile: Vector2i = (door[MapBuildingPlan.KEY_TILE] as Vector2i) - building.origin_tile
		door_slots[Vector3i(tile.x, tile.y, door[MapBuildingPlan.KEY_ROTATION])] = true
	_leave_open(door_slots, building, open_edges)
	var runs: Array[EdgeRun] = _boundary_runs(building, door_slots)
	var bay: EdgeRun = null
	if profile == "repair_garage":
		for edge: EdgeRun in runs:
			if edge.side == building.door_side and edge.length >= GARAGE_PANEL_TILES and (bay == null or edge.length > bay.length):
				bay = edge
	for edge: EdgeRun in runs:
		var along: Vector2i = Vector2i.RIGHT if edge.side % 2 == 0 else Vector2i.DOWN
		for at: int in window_steps(GARAGE_PANEL_TILES if edge == bay else 0, edge.length):
			slots.append(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, building.origin_tile + edge.tile + along * at, edge.side))
	return slots


## Plan-aligned cladding and exterior fixtures, with every real door left
## open, and the edges of `open_edges` (tile x, tile z, side) too.
static func exterior_for(building: MapBuildingDefinition, profile: String, module_m: float,
		extra_doors: Array[Dictionary], available: Dictionary[String, AABB], wanted_variant: String = VARIANT_BY_ID, open_edges: Array[Vector3i] = []) -> Array[Prop]:
	var props: Array[Prop] = []
	if not FACADES.has(profile):
		return props
	var base: String = FACADES[profile]
	var variant: String = facade_variant_for(building, profile) if wanted_variant == VARIANT_BY_ID else wanted_variant
	if not available.has(base + variant):
		variant = ""
	var asset: String = base + variant
	var tint: Color = WALL_TINTS[(building.building_id.hash() >> 3) % WALL_TINTS.size()]
	var outer_doors: Array[Dictionary] = [MapBuildingPlan.door_piece(building)]
	outer_doors.append_array(extra_doors)
	var door_slots: Dictionary[Vector3i, bool] = {}
	for door: Dictionary in outer_doors:
		var tile: Vector2i = (door[MapBuildingPlan.KEY_TILE] as Vector2i) - building.origin_tile
		var side: int = door[MapBuildingPlan.KEY_ROTATION]
		door_slots[Vector3i(tile.x, tile.y, side)] = true
		if profile == "trailer" and available.has("trailer_step"):
			props.append(_edge_prop("trailer_step", EdgeRun.new(tile, side, 1), building, module_m, 0.0, Color.WHITE, false))
		if available.has(base + DOOR_SUFFIX + variant):
			props.append(_edge_prop(base + DOOR_SUFFIX + variant, EdgeRun.new(tile, side, 1), building, module_m, 0.0, tint, false))
	_leave_open(door_slots, building, open_edges)
	var runs: Array[EdgeRun] = _boundary_runs(building, door_slots) if available.has(asset) else []
	var bay: EdgeRun = null
	if profile == "repair_garage" and available.has("repair_roller_door"):
		for edge: EdgeRun in runs:
			if edge.side == building.door_side and edge.length >= GARAGE_PANEL_TILES and (bay == null or edge.length > bay.length):
				bay = edge
	for edge: EdgeRun in runs:
		var along: Vector2i = Vector2i.RIGHT if edge.side % 2 == 0 else Vector2i.DOWN
		var start: int = 0
		if edge == bay:
			var panel: EdgeRun = EdgeRun.new(edge.tile, edge.side, GARAGE_PANEL_TILES)
			props.append(_edge_prop("repair_roller_door", panel, building, module_m))
			start = GARAGE_PANEL_TILES
		var window_asset: String = base + WINDOW_SUFFIX + variant
		if available.has(window_asset):
			for at: int in window_steps(start, edge.length):
				var blank: EdgeRun = EdgeRun.new(edge.tile + along * start, edge.side, at - start)
				props.append(_edge_prop(asset, blank, building, module_m, 0.0, tint))
				var window: EdgeRun = EdgeRun.new(edge.tile + along * at, edge.side, 1)
				props.append(_edge_prop(window_asset, window, building, module_m, 0.0, tint))
				start = at + 1
		if start < edge.length:
			var blank: EdgeRun = EdgeRun.new(edge.tile + along * start, edge.side, edge.length - start)
			props.append(_edge_prop(asset, blank, building, module_m, 0.0, tint))
	if profile == "trailer" and available.has("trailer_running_gear"):
		_add_running_gear(props, building, module_m)
	if available.has(asset) and available.has(base + CORNER_SUFFIX + variant):
		props.append_array(_corner_props(base + CORNER_SUFFIX + variant, building, module_m, tint))
	return props


static func _add_running_gear(props: Array[Prop], building: MapBuildingDefinition, module_m: float) -> void:
	var along_x: bool = building.size_tiles.x >= building.size_tiles.y
	var plot: Rect2 = footprint_of(building, module_m)
	var across: Vector2 = Vector2.DOWN if along_x else Vector2.RIGHT
	var center: Vector2 = plot.get_center()
	var half_depth: float = 0.5 * plot.size.dot(across)
	for side: float in [-1.0, 1.0]:
		var yaw: float = (0.0 if along_x else PI * 0.5) + (PI if side < 0.0 else 0.0)
		var at: Vector2 = center + across * side * half_depth
		props.append(Prop.new("trailer_running_gear",
			Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, 0, at.y))))


## The roofs load first, followed by the other shell modules.
static func shell_asset_names() -> Array[String]:
	var names: Array[String] = ROOF_ASSETS.duplicate()
	for asset: String in FACADES.values():
		if asset not in names:
			names.append(asset)
			names.append(asset + WINDOW_SUFFIX)
	names.append_array(EXTERIOR_ASSETS)
	return names


## All models used by the streamer.
static func asset_names() -> Array[String]:
	var names: Array[String] = shell_asset_names()
	names.append_array(["floor_wood", "floor_tile", "floor_concrete", "pump", "canopy"])
	for profile: String in FURNITURE:
		for spec: Array in FURNITURE[profile]:
			var asset: String = spec[0]
			if asset not in names:
				names.append(asset)
	return names


func _init(building: MapBuildingDefinition, interior: Array[Dictionary], extra_doors: Array[Dictionary],
		module_m: float, floor_m: float, seed_value: int, profile: String = "") -> void:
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
	for edge: EdgeRun in _boundary_runs(building):
		var along: Vector2i = Vector2i.RIGHT if edge.side % 2 == 0 else Vector2i.DOWN
		for step: int in range(edge.length):
			var index: int = _index(edge.tile + along * step)
			_edges[index] |= 1 << edge.side
			_walls[index] |= 1 << edge.side
	var entry: Dictionary = MapBuildingPlan.door_piece(building)
	_mark_piece(entry)
	_outer_entries.append((entry[MapBuildingPlan.KEY_TILE] as Vector2i) - building.origin_tile)
	for piece: Dictionary in extra_doors:
		_mark_piece(piece)
		_outer_entries.append((piece[MapBuildingPlan.KEY_TILE] as Vector2i) - building.origin_tile)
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
	if profile.is_empty():
		profile = profile_of(building)
	_reserve_routes(profile == "villa" or profile == "duplex")
	if profile in UNIT_TYPES or profile in CORRIDOR_TYPES:
		_corridor.resize(area)
	if profile in CORRIDOR_TYPES:
		_reserve_corridor()
	if profile in UNIT_TYPES:
		_label_units()
	for z: int in range(_size.y):
		for x: int in range(_size.x):
			var tile: Vector2i = Vector2i(x, z)
			var index: int = _index(tile)
			var walls: int = _walls[index]
			var starts: Array[Vector3i] = _wall_starts
			if not _households.is_empty() and _units[index] > 0:
				starts = _households[_units[index] - 1].wall_starts
			for side: int in range(StructureGrid.ROTATION_COUNT):
				if walls & (1 << side):
					starts.append(Vector3i(x, z, side))


## Builds deterministic props while keeping the access routes clear.
func props_for(profile: String, bounds: Dictionary[String, AABB]) -> Array[Prop]:
	var props: Array[Prop] = []
	if profile in UNIT_TYPES:
		for unit: int in range(1, _households.size() + 1):
			_place_set(props, FURNITURE["house"], bounds, unit)
	else:
		_place_set(props, _furniture_for(profile, bounds), bounds, 0)
	if profile == "gas_station":
		_add_forecourt(props, bounds)
	return props


func _furniture_for(profile: String, bounds: Dictionary[String, AABB]) -> Array:
	match profile:
		"cabin":
			if not bounds.has("cabin_stove"):
				profile = "house"
		"trailer":
			if not bounds.has("trailer_bed") and not bounds.has("trailer_kitchen") and not bounds.has("trailer_table"):
				profile = "house"
		"workshop", "repair_garage":
			if not bounds.has("workbench") and not bounds.has("tool_rack") and not bounds.has("repair_car"):
				profile = "garage"
	return FURNITURE.get(profile, [])


func _place_set(props: Array[Prop], specs: Array, bounds: Dictionary[String, AABB], unit: int) -> void:
	var previous: Rect2i = Rect2i()
	for spec: Array in specs:
		var asset: String = spec[0]
		if not bounds.has(asset):
			asset = FURNITURE_FALLBACKS.get(asset, "")
		if not bounds.has(asset):
			previous = Rect2i()
			continue
		var placement: int = spec[1]
		var repeat: int = spec[2]
		var neighbor: Rect2i = previous
		previous = Rect2i()
		for index: int in range(repeat):
			var prop: Prop = _place(asset, bounds[asset], placement, index, neighbor, unit)
			if prop == null:
				break
			props.append(prop)
			previous = prop.tiles


## Finds households from walls and walkable doors. The corridor's tiles
## separate apartment units while interior doors connect rooms in a villa.
func _label_units() -> void:
	_units.resize(_reserved.size())
	for start: int in range(_units.size()):
		if _units[start] != 0 or _corridor[start] != 0 or not _building.has_tile(_tile(start)):
			continue
		var household: Household = Household.new(_tile(start))
		_households.append(household)
		var unit: int = _households.size()
		_units[start] = unit
		var queue: PackedInt32Array = [start]
		var cursor: int = 0
		while cursor < queue.size():
			var index: int = queue[cursor]
			cursor += 1
			for side: int in range(StructureGrid.ROTATION_COUNT):
				var next: Vector2i = _tile(index) + StructureGrid.SIDE_DIRECTIONS[side]
				if _walls[index] & (1 << side) != 0 or not _building.has_tile(next):
					continue
				var step: int = _index(next)
				if _units[step] == 0 and _corridor[step] == 0:
					_units[step] = unit
					household.bounds = household.bounds.merge(Rect2i(next, Vector2i.ONE))
					queue.append(step)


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
	if not _building.has_tile(tile):
		return
	var index: int = _index(tile)
	_edges[index] |= 1 << side
	if door:
		_walls[index] &= ~(1 << side)
		_entries.append(tile)
		_reserved[index] = 1
		var approach: Vector2i = tile - StructureGrid.SIDE_DIRECTIONS[side]
		if _building.has_tile(approach) and _walls[index] & (1 << ((side + 2) % 4)) == 0:
			_reserved[_index(approach)] = 1
	else:
		_walls[index] |= 1 << side


func _reserve_routes(separate_entries: bool) -> void:
	# Trace paths through open edges back to the front door, or to each
	# household's own entrance when the building has independent units.
	if _entries.is_empty():
		return
	var parents: PackedInt32Array = []
	parents.resize(_reserved.size())
	parents.fill(-1)
	var distance: PackedInt32Array = []
	distance.resize(parents.size())
	var starts: Array[Vector2i] = [_entries[0]]
	if separate_entries:
		starts = _outer_entries
	var queue: PackedInt32Array = []
	for entry: Vector2i in starts:
		var root: int = _index(entry)
		if parents[root] < 0:
			parents[root] = root
			queue.append(root)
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
			_corridor[index] = 1
			_corridor[_index(other)] = 1


func _reserve_path(index: int, parents: PackedInt32Array, connected: PackedByteArray) -> void:
	while index >= 0 and connected[index] == 0:
		_reserved[index] = 1
		connected[index] = 1
		index = parents[index]


func _place(asset: String, bounds: AABB, placement: int, repeat: int, neighbor: Rect2i,
		unit: int, alternate_axis: bool = false) -> Prop:
	var preferred_side: int = 0 if _size.x >= _size.y else 3
	if asset == "fire_engine":
		preferred_side = (_building.door_side + 2) % 4
	if alternate_axis:
		preferred_side = 3 if preferred_side == 0 else 0
	var local_size: Vector2 = Vector2(bounds.size.x, bounds.size.z) + Vector2.ONE * PROP_PADDING_M
	var tile_size: Vector2i = Vector2i(ceilf(local_size.x / _module_m), ceilf(local_size.y / _module_m))
	var chosen: Vector3i = Vector3i(-1, -1, preferred_side)
	var fit: Rect2i = Rect2i()
	var start_index: int = (_seed ^ asset.hash()) + repeat * 83
	var twice_near: Vector2i = (neighbor.position - _building.origin_tile) * 2 + neighbor.size
	if placement == Placement.WALL:
		var wall_starts: Array[Vector3i] = _households[unit - 1].wall_starts if unit > 0 else _wall_starts
		for offset: int in range(wall_starts.size()):
			var edge: Vector3i = wall_starts[posmod(start_index + offset, wall_starts.size())]
			var side: int = edge.z
			var turned: Vector2i = tile_size if side % 2 == 0 else Vector2i(tile_size.y, tile_size.x)
			var tile: Vector2i = Vector2i(edge.x, edge.y)
			# For high walls, the checked edge is at the upper extent of the model.
			var start: Vector2i = tile
			if side == 1:
				start.x -= turned.x - 1
			elif side == 2:
				start.y -= turned.y - 1
			if _fits(Rect2i(start, turned), unit) and _wall_run(tile, turned, side):
				chosen = Vector3i(start.x, start.y, side)
				fit = Rect2i(start, turned)
				break
		if not fit.has_area():
			return _place(asset, bounds, Placement.ROOM, repeat, neighbor, unit)
	else:
		var turned: Vector2i = tile_size if preferred_side % 2 == 0 else Vector2i(tile_size.y, tile_size.x)
		var search: Rect2i = _households[unit - 1].bounds if unit > 0 else Rect2i(Vector2i.ZERO, _size)
		var room: Vector2i = search.size - turned + Vector2i.ONE
		if room.x <= 0 or room.y <= 0:
			return null
		var area: int = room.x * room.y
		var best: int = 2147483647
		for offset: int in range(area):
			var index: int = posmod(start_index + offset, area)
			@warning_ignore("integer_division")
			var at: Vector2i = search.position + Vector2i(index % room.x, index / room.x)
			if placement == Placement.ROW:
				# Keep repeated fixtures in lanes with a full tile between rows.
				var lane: int = at.y if preferred_side % 2 == 0 else at.x
				var depth: int = turned.y if preferred_side % 2 == 0 else turned.x
				if posmod(lane - _seed, depth + 1) != 0:
					continue
			var candidate: Rect2i = Rect2i(at, turned)
			if not _fits(candidate, unit):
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
			return _place(asset, bounds, Placement.ROOM, repeat, neighbor, unit)
	if not fit.has_area():
		if asset == "repair_car" and not alternate_axis:
			return _place(asset, bounds, placement, repeat, neighbor, unit, true)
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


func _fits(rect: Rect2i, unit: int) -> bool:
	if not _inside(rect.position) or not _inside(rect.end - Vector2i.ONE):
		return false
	for z: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			var index: int = _index(Vector2i(x, z))
			if _reserved[index] != 0 or _occupied[index] != 0 or (unit != 0 and _units[index] != unit):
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
