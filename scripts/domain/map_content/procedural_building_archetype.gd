class_name ProceduralBuildingArchetype
extends Resource
## One kind of building the procedural map makes (F-33, docs/09 §15.3.1): a
## size range, the loot table and the containers of its type, and how often
## it is cut into rooms. Data only; ProceduralMapGenerator turns it into
## buildings. Part of ProceduralMapSettings.

## Where an archetype is used.
## F-35 adds the pools of the districts of a town (their archetypes need
## since_version >= 3): VILLA (dense multi-unit blocks), DETACHED (single
## houses on lots of their own), TRAILER (a trailer park), INDUSTRIAL (the
## industrial edge), OUTBUILDING (a garage or shed beside a detached house),
## APARTMENT (large multi-unit blocks near the centre), CABIN (lone cabins
## in a forest).
enum Zone { RESIDENTIAL = 0, COMMERCIAL = 1, RURAL = 2, VILLA = 3, DETACHED = 4, TRAILER = 5, INDUSTRIAL = 6, OUTBUILDING = 7, APARTMENT = 8, CABIN = 9 }
## How a building is cut into rooms (F-34, ProceduralBuildingLayout).
## ROOMS is the F-33 layout: walls across the long side, a door in each.
## F-35 (ProceduralHouseLayout): HOUSE cuts the footprint into rooms again
## and again (any number of rooms, any footprint shape); UNITS puts
## households side by side, each with an outer door of its own.
enum Layout { ROOMS = 0, BACKROOM = 1, MARKET = 2, CORRIDOR = 3, BAYS = 4, HALL_OFFICES = 5, OPEN_AISLES = 6, HOUSE = 7, UNITS = 8 }
## The footprint of its buildings (F-35): the whole rectangle, or the
## rectangle without one or two rectangles cut out of it (HOUSE only).
## L: one corner. T: both corners of one long side. U: the middle of one
## long side (a court). Z: two opposite corners.
enum Shape { RECTANGLE = 0, L = 1, T = 2, U = 3, Z = 4 }
## How its buildings get their place (F-34). ZONE: drawn by weight for the
## lots of a block of its zone (F-33). TOWN_LANDMARK: a set number per town,
## by the size of the town, each on a block of its own. ROADSIDE_LANDMARK:
## in cells beside the roads between towns. TOWN_AND_ROADSIDE: both.
enum Placement { ZONE = 0, TOWN_LANDMARK = 1, ROADSIDE_LANDMARK = 2, TOWN_AND_ROADSIDE = 3 }

## Smallest side of a building: a tile in the middle and one on each side.
const MIN_SIDE_TILES: int = 3
## Smallest room an interior wall may leave.
const MIN_ROOM_SPAN_TILES: int = 2
const PERMILLE: int = 1000
const PER_10000_MAX: int = 10000
## Smallest (long side, short side) a layout can be cut into.
const LAYOUT_MIN_SIZES: Dictionary[int, Vector2i] = {
	Layout.ROOMS: Vector2i(3, 3),
	Layout.BACKROOM: Vector2i(6, 3),
	Layout.MARKET: Vector2i(12, 9),
	Layout.CORRIDOR: Vector2i(8, 8),
	Layout.BAYS: Vector2i(10, 6),
	Layout.HALL_OFFICES: Vector2i(12, 6),
	Layout.OPEN_AISLES: Vector2i(6, 6),
	Layout.HOUSE: Vector2i(3, 3),
	Layout.UNITS: Vector2i(6, 3),
}
## Every arm a cut-out leaves is at least this wide.
const MIN_ARM_TILES: int = 3
## Smallest (long side, short side) of a footprint with a cut-out.
const SHAPE_MIN_SIZES: Dictionary[int, Vector2i] = {
	Shape.RECTANGLE: Vector2i(3, 3),
	Shape.L: Vector2i(7, 6),
	Shape.T: Vector2i(9, 6),
	Shape.U: Vector2i(9, 7),
	Shape.Z: Vector2i(8, 7),
}

## Stable snake_case id, unique in the settings.
@export var archetype_id: String = ""
## MapBuildingDefinition.building_type of the buildings it makes.
@export var building_type: String = "house"
@export_enum("residential", "commercial", "rural", "villa", "detached", "trailer", "industrial", "outbuilding", "apartment", "cabin") var zone: int = Zone.RESIDENTIAL
## How often it is chosen among the archetypes of its zone that fit a lot.
@export_range(1, 1000) var weight: int = 10
## Smallest and largest size in tiles: x = the long side, y = the short side.
## Which world axis the long side lies on is rolled per building.
@export var min_size_tiles: Vector2i = Vector2i(5, 4)
@export var max_size_tiles: Vector2i = Vector2i(7, 6)
## An interior wall with one door cuts the long side into rooms of about
## this many tiles (0 = one room).
@export_range(0, 1000) var room_span_tiles: int = 0
## The most interior walls one building gets.
@export_range(0, 16) var max_partitions: int = 2
## Loot table of its containers (LootTableDefinition.table_id).
@export var loot_table_id: String = ""
## Container definitions its containers are chosen from.
@export var container_definition_ids: PackedStringArray = []
@export_range(0, 64) var min_containers: int = 1
@export_range(0, 64) var max_containers: int = 2
@export var floor_definition_id: String = "dev_floor"
@export var wall_definition_id: String = "dev_wall"
@export var door_definition_id: String = "dev_door"

@export_group("F-34")
## The generator version that knows this archetype. A cell that was planned
## by an older generator (a world made before it) is planned without it, so
## its buildings stay the ones that stand there.
@export_range(1, 1000) var since_version: int = 1
@export_enum("rooms", "backroom", "market", "corridor", "bays", "hall_offices", "open_aisles", "house", "units") var layout: int = Layout.ROOMS
@export_enum("zone", "town_landmark", "roadside_landmark", "town_and_roadside") var placement: int = Placement.ZONE
## A town with at least this radius gets one (metres).
@export_range(0.0, 100000.0) var landmark_min_town_radius_m: float = 0.0
## One more for each this many metres of town radius above the smallest
## (0 = one per town).
@export_range(0.0, 100000.0) var landmark_extra_per_radius_m: float = 0.0
## Where in its town it stands: 0 = the centre, 1000 = the edge.
@export_range(0, 1000) var landmark_depth_min_permille: int = 0
@export_range(0, 1000) var landmark_depth_max_permille: int = 1000
## Chance (per ten thousand) that a cell beside a road between towns holds
## one (roadside placements).
@export_range(0, 10000) var roadside_per_10000: int = 0
## The lot grid of a landmark block. The landmark takes the first lot; the
## other lots get buildings of the commercial zone.
@export var landmark_lot_grid: Vector2i = Vector2i.ONE
## The first containers of a building stand in its locked-away room
## (back room, office, armoury) and roll this table ("" = none). The hook
## for later loot: F-17 adds guns and ammunition to such a table and every
## container of this kind that nobody searched yet gets them.
@export var special_loot_table_id: String = ""
@export_range(0, 64) var special_containers: int = 0
## Outer doors besides the first one (back door, loading door, bay doors).
@export_range(0, 8) var extra_doors: int = 0

@export_group("F-35")
@export_enum("rectangle", "l", "t", "u", "z") var shape: int = Shape.RECTANGLE
## HOUSE: the smallest side of a room. UNITS: the width of one household
## along the long side.
@export_range(2, 64) var unit_span_tiles: int = 3
## HOUSE: chance (percent) of a back door in another outer wall.
@export_range(0, 100) var back_door_percent: int = 0
## Its first outer door is in a long side (a trailer, a row of households).
@export var door_on_long_side: bool = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	var label: String = "procedural archetype %s" % archetype_id
	if not ItemInstance.is_valid_definition_id(archetype_id):
		errors.append("procedural archetype_id '%s' must be snake_case" % archetype_id)
	if building_type.is_empty():
		errors.append("%s: building_type must not be empty" % label)
	if zone < Zone.RESIDENTIAL or zone > Zone.CABIN:
		errors.append("%s: unknown zone" % label)
	elif zone > Zone.RURAL and since_version < ProceduralMapGenerator.FIRST_DISTRICT_VERSION:
		errors.append("%s: a district zone needs since_version >= %d" % [label, ProceduralMapGenerator.FIRST_DISTRICT_VERSION])
	if weight < 1:
		errors.append("%s: weight must be >= 1" % label)
	if min_size_tiles.x < MIN_SIDE_TILES or min_size_tiles.y < MIN_SIDE_TILES:
		errors.append("%s: min_size_tiles must be at least %d x %d" % [label, MIN_SIDE_TILES, MIN_SIDE_TILES])
	if min_size_tiles.y > min_size_tiles.x or max_size_tiles.y > max_size_tiles.x:
		errors.append("%s: sizes are (long side, short side)" % label)
	if max_size_tiles.x < min_size_tiles.x or max_size_tiles.y < min_size_tiles.y:
		errors.append("%s: max_size_tiles must be >= min_size_tiles" % label)
	if room_span_tiles != 0 and room_span_tiles < MIN_ROOM_SPAN_TILES:
		errors.append("%s: room_span_tiles must be 0 or >= %d" % [label, MIN_ROOM_SPAN_TILES])
	if max_partitions < 0:
		errors.append("%s: max_partitions must be >= 0" % label)
	if min_containers < 0 or max_containers < min_containers:
		errors.append("%s: container counts must be 0 <= min <= max" % label)
	if max_containers > 0 and container_definition_ids.is_empty():
		errors.append("%s: containers need container_definition_ids" % label)
	if max_containers > wall_tile_count(min_size_tiles) - 1:
		errors.append("%s: more containers than wall tiles of its smallest size" % label)
	for definition_id: String in [floor_definition_id, wall_definition_id, door_definition_id]:
		if not ItemInstance.is_valid_definition_id(definition_id):
			errors.append("%s: floor, wall and door must name structure definitions" % label)
			break
	if since_version < 1:
		errors.append("%s: since_version must be >= 1" % label)
	if not LAYOUT_MIN_SIZES.has(layout):
		errors.append("%s: unknown layout" % label)
	elif min_size_tiles.x < LAYOUT_MIN_SIZES[layout].x or min_size_tiles.y < LAYOUT_MIN_SIZES[layout].y:
		errors.append("%s: min_size_tiles is too small for its layout (%s)" % [label, str(LAYOUT_MIN_SIZES[layout])])
	if placement < Placement.ZONE or placement > Placement.TOWN_AND_ROADSIDE:
		errors.append("%s: unknown placement" % label)
	if not is_finite(landmark_min_town_radius_m) or landmark_min_town_radius_m < 0.0 or not is_finite(landmark_extra_per_radius_m) or landmark_extra_per_radius_m < 0.0:
		errors.append("%s: landmark radii must be finite and >= 0" % label)
	if landmark_depth_min_permille < 0 or landmark_depth_max_permille > PERMILLE or landmark_depth_max_permille < landmark_depth_min_permille:
		errors.append("%s: landmark depth must be 0 <= min <= max <= 1000" % label)
	if roadside_per_10000 < 0 or roadside_per_10000 > PER_10000_MAX:
		errors.append("%s: roadside_per_10000 must be within [0, 10000]" % label)
	if landmark_lot_grid.x < 1 or landmark_lot_grid.y < 1:
		errors.append("%s: landmark_lot_grid must be at least 1 x 1" % label)
	if special_containers < 0 or special_containers > max_containers:
		errors.append("%s: special_containers must be within its containers" % label)
	if special_containers > 0 and not ItemInstance.is_valid_definition_id(special_loot_table_id):
		errors.append("%s: special containers need special_loot_table_id" % label)
	if extra_doors < 0:
		errors.append("%s: extra_doors must be >= 0" % label)
	if not SHAPE_MIN_SIZES.has(shape):
		errors.append("%s: unknown shape" % label)
	elif shape != Shape.RECTANGLE:
		if layout != Layout.HOUSE:
			errors.append("%s: a footprint with a cut-out needs the house layout" % label)
		if min_size_tiles.x < SHAPE_MIN_SIZES[shape].x or min_size_tiles.y < SHAPE_MIN_SIZES[shape].y:
			errors.append("%s: min_size_tiles is too small for its shape (%s)" % [label, str(SHAPE_MIN_SIZES[shape])])
	if (layout == Layout.HOUSE or layout == Layout.UNITS or door_on_long_side) and since_version < ProceduralMapGenerator.FIRST_DISTRICT_VERSION:
		errors.append("%s: the house and units layouts need since_version >= %d" % [label, ProceduralMapGenerator.FIRST_DISTRICT_VERSION])
	if layout == Layout.UNITS and not door_on_long_side:
		errors.append("%s: the units layout needs door_on_long_side" % label)
	if unit_span_tiles < MIN_ROOM_SPAN_TILES:
		errors.append("%s: unit_span_tiles must be >= %d" % [label, MIN_ROOM_SPAN_TILES])
	if back_door_percent < 0 or back_door_percent > 100:
		errors.append("%s: back_door_percent must be within [0, 100]" % label)
	return errors


## True when its buildings are drawn by weight for the lots of its zone.
func is_zone_placed() -> bool:
	return placement == Placement.ZONE


func is_town_landmark() -> bool:
	return placement == Placement.TOWN_LANDMARK or placement == Placement.TOWN_AND_ROADSIDE


func is_roadside_landmark() -> bool:
	return placement == Placement.ROADSIDE_LANDMARK or placement == Placement.TOWN_AND_ROADSIDE


## How many of it a town of this radius gets.
func landmark_count(town_radius_m: float) -> int:
	if not is_town_landmark() or town_radius_m < landmark_min_town_radius_m:
		return 0
	if landmark_extra_per_radius_m <= 0.0:
		return 1
	return 1 + floori((town_radius_m - landmark_min_town_radius_m) / landmark_extra_per_radius_m)


## Number of tiles of a building that touch its outer wall.
static func wall_tile_count(size: Vector2i) -> int:
	if size.x <= 2 or size.y <= 2:
		return size.x * size.y
	return 2 * (size.x + size.y) - 4
