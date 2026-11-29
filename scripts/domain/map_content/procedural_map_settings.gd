class_name ProceduralMapSettings
extends Resource
## The generated part of the map (F-33, docs/09 §15.3.1, docs/15 §F-33):
## towns of different sizes, roads between them, farms along the roads, all
## made from one world seed. F-34 (docs/09 §15.3.2) adds rivers, bridges,
## forests and buildings of many kinds (the archetypes' F-34 values). Defaults in
## `res://data/tuning/procedural_map_settings.tres`. Every value is
## PROVISIONAL (docs/15 F33-001..) until play-tested.
##
## The layout is original: a town is a disc of world cells around a street
## crossing, every cell of it is one block between streets (the streets run
## along the cell borders), and a block is cut into lots with one building
## each. Nothing is copied from another game's map.

const DEFAULT_PATH: String = "res://data/tuning/procedural_map_settings.tres"
## Largest seed: exact in JSON and in a float.
const MAX_WORLD_SEED: int = 9007199254740991
const PERCENT_MAX: int = 100
const PER_10000_MAX: int = 10000
## A forest denser than this could wall a walker in.
const MAX_TREE_PERCENT: int = 30

@export_group("World")
## The seed of a NEW world's layout. 0 = a random seed per world. A world
## keeps the seed it was created with (it is in its save).
@export var world_seed: int = 20261123
## Nothing is generated in the cells that touch this square around the
## origin (metres): the hand-made starting town (the test map) and whatever
## players built there before the world grew.
@export_range(0.0, 100000.0) var reserved_half_extent_m: float = 250.0

@export_group("Towns")
## A town around the reserved square, so the first generated houses stand
## right outside the starting town (metres; 0 = none).
@export_range(0.0, 100000.0) var home_town_radius_m: float = 500.0
## How many more towns are tried. One that finds no free place is left out.
@export_range(0, 1000) var town_count: int = 12
@export_range(1.0, 100000.0) var town_min_radius_m: float = 120.0
@export_range(1.0, 100000.0) var town_max_radius_m: float = 450.0
## Free land between two towns, metres.
@export_range(0.0, 100000.0) var town_spacing_m: float = 250.0
## Tries per town to find a free place.
@export_range(1, 10000) var town_placement_attempts: int = 64
## Chance (percent) that a block is built on, at the town centre and at its
## edge; in between it changes evenly. The other blocks stay open land.
@export_range(0, 100) var town_center_block_percent: int = 95
@export_range(0, 100) var town_edge_block_percent: int = 60
## Chance (percent) that a lot of a built block has a building, at the
## centre and at the edge.
@export_range(0, 100) var town_center_lot_percent: int = 90
@export_range(0, 100) var town_edge_lot_percent: int = 60
## Blocks closer to the centre than this part of the town radius (percent)
## can be commercial, with this chance (percent).
@export_range(0, 100) var commercial_core_percent: int = 35
@export_range(0, 100) var commercial_block_percent: int = 50

@export_group("Countryside")
## Chance (percent) that a cell beside a road between towns has a farm.
@export_range(0, 100) var roadside_farm_percent: int = 22
## Chance (per ten thousand) that a cell away from every road has a lone
## building.
@export_range(0, 10000) var wild_building_per_10000: int = 120
## Chance (percent) of each further building of a farm (barn, shed).
@export_range(0, 100) var farm_extra_building_percent: int = 35

@export_group("Blocks")
## Half the width of a street: this strip along every cell border stays
## empty, metres.
@export_range(0.0, 1000.0) var road_half_width_m: float = 3.0
## Free tiles between a building and the edge of its lot.
@export_range(1, 100) var yard_margin_tiles: int = 2
## false = generated buildings get no floor pieces (walls, doors and
## containers only).
@export var place_floors: bool = false

@export_group("Rivers")
## How many rivers cross the map (each from one map edge to the other). A
## map too small to keep a river clear of the starting town has fewer.
@export_range(0, 8) var river_count: int = 2
## Water on each side of the middle of a river, tiles (width = 2 x + 1).
@export_range(1, 64) var river_half_width_tiles: int = 5
## How far a river swings to each side of its line, metres.
@export_range(0.0, 2000.0) var river_meander_m: float = 160.0
## Free land between a river and the reserved square, and between a river
## and the map edge, metres.
@export_range(0.0, 2000.0) var river_margin_m: float = 60.0
## A footbridge crosses every river about every this many metres along it
## (0 = none: a river is then crossed on road bridges only).
@export_range(0.0, 100000.0) var footbridge_spacing_m: float = 400.0
@export_range(1, 16) var footbridge_width_tiles: int = 3

@export_group("Forests")
## How many forests are tried. One whose middle would lie in the reserved
## square is left out. Forests may overlap each other and towns (a town
## cell gets no forest).
@export_range(0, 1000) var forest_count: int = 18
@export_range(1.0, 100000.0) var forest_min_radius_m: float = 150.0
@export_range(1.0, 100000.0) var forest_max_radius_m: float = 480.0
## Share of the tiles of a forest cell that hold a tree (percent), in the
## middle of a forest and at its edge. A tree takes one tile and nobody
## walks or looks through it.
@export_range(0, 60) var forest_center_tree_percent: int = 16
@export_range(0, 60) var forest_edge_tree_percent: int = 6
## The edge of a forest is moved in and out by up to this share of its
## radius, cell by cell (percent), so it is no circle.
@export_range(0, 90) var forest_edge_jitter_percent: int = 20
## Open land (a cell outside towns and forests) gets up to this many lone
## trees.
@export_range(0, 200) var field_trees_per_cell_max: int = 3
## Chance (percent) that a town block nobody built on is a park, and how
## many trees a park gets.
@export_range(0, 100) var park_percent: int = 40
@export_range(0, 400) var park_trees_min: int = 6
@export_range(0, 400) var park_trees_max: int = 18
## A built town block gets up to this many trees between its buildings.
@export_range(0, 100) var block_trees_max: int = 3
## Free tiles between a tree and a building.
@export_range(1, 16) var tree_building_margin_tiles: int = 2

@export_group("Zombies")
## A town cell gets up to this many zombies when it is generated, each with
## this chance (percent). They stand in the streets.
@export_range(0, 64) var town_zombies_per_cell_max: int = 2
@export_range(0, 100) var town_zombie_percent: int = 35
## Chance (percent) of one zombie in a cell beside a road.
@export_range(0, 100) var roadside_zombie_percent: int = 8
## Chance (per ten thousand) of one zombie in a cell away from every road.
@export_range(0, 10000) var wild_zombie_per_10000: int = 300

@export_group("Placement")
## Structure pieces placed per server tick for cells nobody is next to yet
## (measured: about 60 microseconds a piece, docs/15 F33-020). A cell that
## becomes ACTIVE with a player in it or beside it is finished at once.
@export_range(1, 1000000) var max_pieces_per_tick: int = 24

@export_group("F-35 wide world")
## The square around the origin that generator versions 1 and 2 laid out
## (half its side, metres: the 4 km world). Version 3 lays this square out
## exactly as they did (the same towns, roads, rivers and forests) and then
## fills the land outside it, so a world that was 4 km wide keeps its map
## and grows around it. A world no larger than this has no outer land.
@export_range(1.0, 100000.0) var core_half_extent_m: float = 2000.0
## How many towns are tried outside that square (each lies wholly outside).
@export_range(0, 1000) var outer_town_count: int = 40
@export_range(1.0, 100000.0) var outer_town_min_radius_m: float = 120.0
@export_range(1.0, 100000.0) var outer_town_max_radius_m: float = 550.0
## Rivers outside that square (besides river_count, whose rivers run on to
## the new map edge).
@export_range(0, 8) var outer_river_count: int = 2
## Forests tried on the whole map besides forest_count; one whose middle
## falls into that square is left out.
@export_range(0, 1000) var outer_forest_count: int = 72

@export_group("F-35 districts")
## A town with a smaller radius is a village: a few shops in the middle,
## single houses around them, maybe a trailer park (metres).
@export_range(0.0, 100000.0) var district_min_town_radius_m: float = 200.0
## Chance (percent) that a village has a trailer park.
@export_range(0, 100) var village_trailer_percent: int = 40
## Villa blocks reach this far from the centre (0 = centre, 1000 = edge).
@export_range(0, 1000) var villa_depth_max_permille: int = 750
## The trailer park and the industrial edge begin this far out.
@export_range(0, 1000) var trailer_depth_min_permille: int = 600
@export_range(0, 1000) var industrial_depth_min_permille: int = 600
## Chance (percent) that a centre block that is no shop block holds
## apartment blocks instead of villas (towns that have districts).
@export_range(0, 100) var apartment_block_percent: int = 35
## Chance (percent) that a villa, apartment or trailer block is built on,
## and that one of its lots holds a building.
@export_range(0, 100) var dense_block_percent: int = 95
@export_range(0, 100) var dense_lot_percent: int = 90
## Free tiles between a building of a dense block and the edge of its lot.
@export_range(1, 100) var dense_yard_margin_tiles: int = 1
## Chance (percent) that a place of a trailer park holds a trailer, and
## that it is a double-wide one.
@export_range(0, 100) var trailer_lot_percent: int = 85
@export_range(0, 100) var trailer_double_percent: int = 25
## Chance (percent) that a lot of single houses that is long enough also
## holds a garage or a shed.
@export_range(0, 100) var outbuilding_percent: int = 35
## Chance (per ten thousand) that a forest cell away from every road has a
## cabin.
@export_range(0, 10000) var forest_cabin_per_10000: int = 300
## A block stops getting buildings when its buildings have this many edge
## pieces (walls and doors): what one cell costs to build, save and load
## grows with them (docs/15 F35).
@export_range(1, 100000) var max_edge_pieces_per_cell: int = 320

@export_group("Archetypes")
@export var archetypes: Array[ProceduralBuildingArchetype] = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if world_seed < 0 or world_seed > MAX_WORLD_SEED:
		errors.append("procedural map world_seed must be within [0, %d]" % MAX_WORLD_SEED)
	for value: float in [reserved_half_extent_m, home_town_radius_m, town_spacing_m, road_half_width_m]:
		if not is_finite(value) or value < 0.0:
			errors.append("procedural map distances must be finite and >= 0")
			break
	if not is_finite(town_min_radius_m) or not is_finite(town_max_radius_m) or town_min_radius_m <= 0.0 or town_max_radius_m < town_min_radius_m:
		errors.append("procedural map town radii must be 0 < min <= max")
	if town_count < 0 or town_placement_attempts < 1:
		errors.append("procedural map town_count must be >= 0 and town_placement_attempts >= 1")
	for percent: int in [town_center_block_percent, town_edge_block_percent, town_center_lot_percent, town_edge_lot_percent, commercial_core_percent, commercial_block_percent, roadside_farm_percent, farm_extra_building_percent, town_zombie_percent, roadside_zombie_percent]:
		if percent < 0 or percent > PERCENT_MAX:
			errors.append("procedural map percentages must be within [0, 100]")
			break
	if wild_building_per_10000 < 0 or wild_building_per_10000 > PER_10000_MAX or wild_zombie_per_10000 < 0 or wild_zombie_per_10000 > PER_10000_MAX:
		errors.append("procedural map per-10000 chances must be within [0, 10000]")
	if yard_margin_tiles < 1:
		errors.append("procedural map yard_margin_tiles must be >= 1 (two buildings never share an edge)")
	if town_zombies_per_cell_max < 0:
		errors.append("procedural map town_zombies_per_cell_max must be >= 0")
	if max_pieces_per_tick < 1:
		errors.append("procedural map max_pieces_per_tick must be >= 1")
	for value: float in [river_meander_m, river_margin_m, footbridge_spacing_m]:
		if not is_finite(value) or value < 0.0:
			errors.append("procedural map river distances must be finite and >= 0")
			break
	if river_count < 0 or river_half_width_tiles < 1 or footbridge_width_tiles < 1:
		errors.append("procedural map river_count must be >= 0, river_half_width_tiles and footbridge_width_tiles >= 1")
	if forest_count < 0 or not is_finite(forest_min_radius_m) or not is_finite(forest_max_radius_m) or forest_min_radius_m <= 0.0 or forest_max_radius_m < forest_min_radius_m:
		errors.append("procedural map forests need forest_count >= 0 and radii 0 < min <= max")
	for percent: int in [forest_center_tree_percent, forest_edge_tree_percent]:
		if percent < 0 or percent > MAX_TREE_PERCENT:
			errors.append("procedural map forest tree percentages must be within [0, %d] (a forest stays walkable)" % MAX_TREE_PERCENT)
			break
	if forest_edge_jitter_percent < 0 or forest_edge_jitter_percent >= PERCENT_MAX or park_percent < 0 or park_percent > PERCENT_MAX:
		errors.append("procedural map forest_edge_jitter_percent must be within [0, 100) and park_percent within [0, 100]")
	if field_trees_per_cell_max < 0 or block_trees_max < 0 or park_trees_min < 0 or park_trees_max < park_trees_min:
		errors.append("procedural map tree counts must be >= 0 and park_trees_min <= park_trees_max")
	if tree_building_margin_tiles < 1:
		errors.append("procedural map tree_building_margin_tiles must be >= 1 (a door is never behind a tree)")
	for value: float in [core_half_extent_m, outer_town_min_radius_m, district_min_town_radius_m]:
		if not is_finite(value) or value < 0.0:
			errors.append("procedural map F-35 distances must be finite and >= 0")
			break
	if core_half_extent_m <= 0.0 or outer_town_min_radius_m <= 0.0 or not is_finite(outer_town_max_radius_m) or outer_town_max_radius_m < outer_town_min_radius_m:
		errors.append("procedural map core_half_extent_m must be > 0 and outer town radii 0 < min <= max")
	if outer_town_count < 0 or outer_river_count < 0 or outer_forest_count < 0:
		errors.append("procedural map outer counts must be >= 0")
	for percent: int in [village_trailer_percent, apartment_block_percent, dense_block_percent, dense_lot_percent, trailer_lot_percent, trailer_double_percent, outbuilding_percent]:
		if percent < 0 or percent > PERCENT_MAX:
			errors.append("procedural map district percentages must be within [0, 100]")
			break
	for permille: int in [villa_depth_max_permille, trailer_depth_min_permille, industrial_depth_min_permille]:
		if permille < 0 or permille > ProceduralBuildingArchetype.PERMILLE:
			errors.append("procedural map district depths must be within [0, 1000]")
			break
	if dense_yard_margin_tiles < 1 or max_edge_pieces_per_cell < 1 or forest_cabin_per_10000 < 0 or forest_cabin_per_10000 > PER_10000_MAX:
		errors.append("procedural map dense_yard_margin_tiles and max_edge_pieces_per_cell must be >= 1, forest_cabin_per_10000 within [0, 10000]")
	var seen: Dictionary[String, bool] = {}
	var zones: Dictionary[int, bool] = {}
	var district_zones: Dictionary[int, bool] = {}
	for archetype: ProceduralBuildingArchetype in archetypes:
		if archetype == null:
			errors.append("procedural map: an archetype entry is empty")
			continue
		errors.append_array(archetype.validate())
		if seen.has(archetype.archetype_id):
			errors.append("procedural map: duplicate archetype_id %s" % archetype.archetype_id)
		seen[archetype.archetype_id] = true
		if archetype.is_zone_placed():
			district_zones[archetype.zone] = true
		if archetype.is_zone_placed() and archetype.since_version <= ProceduralMapGenerator.FIRST_VERSION:
			zones[archetype.zone] = true
		elif not archetype.is_zone_placed() and archetype.since_version < ProceduralMapGenerator.FIRST_TERRAIN_VERSION:
			errors.append("procedural map: archetype %s has a place of its own and so needs since_version >= %d" % [archetype.archetype_id, ProceduralMapGenerator.FIRST_TERRAIN_VERSION])
	for zone: int in [ProceduralBuildingArchetype.Zone.RESIDENTIAL, ProceduralBuildingArchetype.Zone.COMMERCIAL, ProceduralBuildingArchetype.Zone.RURAL]:
		if not zones.has(zone):
			errors.append("procedural map: every zone (residential, commercial, rural) needs an archetype")
			break
	for zone: int in range(ProceduralBuildingArchetype.Zone.VILLA, ProceduralBuildingArchetype.Zone.CABIN + 1):
		if not district_zones.has(zone):
			errors.append("procedural map: every district zone (villa, detached, trailer, industrial, outbuilding, apartment, cabin) needs an archetype")
			break
	return errors


## Errors against the definitions and the world the map is generated in:
## every archetype names structure definitions of the right kind, container
## definitions and a loot table that exist; a block has room for a building;
## the hand-made map lies inside the reserved square.
func validate_against(structures: StructureCatalog, container_definitions: ContainerCatalog, loot_tables: LootTableCatalog, grid: StructureGrid, cell_size_m: float, map_content: MapContentDefinition) -> PackedStringArray:
	var errors: PackedStringArray = []
	for archetype: ProceduralBuildingArchetype in archetypes:
		if archetype == null:
			continue
		var label: String = "procedural archetype %s" % archetype.archetype_id
		var floor_definition: StructureDefinition = structures.get_definition(archetype.floor_definition_id)
		var wall_definition: StructureDefinition = structures.get_definition(archetype.wall_definition_id)
		var door_definition: StructureDefinition = structures.get_definition(archetype.door_definition_id)
		if floor_definition == null or floor_definition.is_edge():
			errors.append("%s: floor %s must be a tile piece" % [label, archetype.floor_definition_id])
		if wall_definition == null or not wall_definition.is_edge() or not wall_definition.blocks_movement or wall_definition.is_door:
			errors.append("%s: wall %s must be an edge piece that blocks movement" % [label, archetype.wall_definition_id])
		if door_definition == null or not door_definition.is_door:
			errors.append("%s: door %s must be a door" % [label, archetype.door_definition_id])
		for definition_id: String in archetype.container_definition_ids:
			if container_definitions.get_definition(definition_id) == null:
				errors.append("%s: unknown container %s" % [label, definition_id])
		if not archetype.loot_table_id.is_empty() and not loot_tables.has(archetype.loot_table_id):
			errors.append("%s: unknown loot table %s" % [label, archetype.loot_table_id])
		if not archetype.special_loot_table_id.is_empty() and not loot_tables.has(archetype.special_loot_table_id):
			errors.append("%s: unknown loot table %s" % [label, archetype.special_loot_table_id])
	var tiles_per_cell: float = cell_size_m / grid.module_m
	if absf(tiles_per_cell - roundf(tiles_per_cell)) > ProceduralMapGenerator.TILE_EPSILON:
		errors.append("procedural map: the cell size (%s m) must be a whole number of building tiles" % str(cell_size_m))
	var block_tiles: int = floori((cell_size_m - 2.0 * road_half_width_m) / grid.module_m)
	if block_tiles < 2 * yard_margin_tiles + ProceduralBuildingArchetype.MIN_SIDE_TILES:
		errors.append("procedural map: a cell of %s m leaves no room for a building between its streets" % str(cell_size_m))
	if map_content != null:
		for building: MapBuildingDefinition in map_content.buildings:
			if building == null:
				continue
			var footprint: Rect2i = MapBuildingPlan.footprint(building)
			if not grid.is_tile_inside(footprint.position, reserved_half_extent_m) or not grid.is_tile_inside(footprint.end - Vector2i.ONE, reserved_half_extent_m):
				errors.append("procedural map: building %s of map %s lies outside reserved_half_extent_m" % [building.building_id, map_content.map_id])
	return errors


## Archetypes of one zone that are drawn by weight for its lots, in the
## order of the settings. "generator_version": only those a generator of
## that version knew (a cell of an older world is planned as it was).
func archetypes_of(zone: int, generator_version: int = ProceduralMapGenerator.GENERATOR_VERSION) -> Array[ProceduralBuildingArchetype]:
	var found: Array[ProceduralBuildingArchetype] = []
	for archetype: ProceduralBuildingArchetype in archetypes:
		if archetype != null and archetype.zone == zone and archetype.is_zone_placed() and archetype.since_version <= generator_version:
			found.append(archetype)
	return found


## The archetypes that get places of their own (F-34), in the order of the
## settings; only those a generator of "generator_version" knew.
func landmark_archetypes(generator_version: int = ProceduralMapGenerator.GENERATOR_VERSION) -> Array[ProceduralBuildingArchetype]:
	var found: Array[ProceduralBuildingArchetype] = []
	for archetype: ProceduralBuildingArchetype in archetypes:
		if archetype != null and not archetype.is_zone_placed() and archetype.since_version <= generator_version:
			found.append(archetype)
	return found


## The numbers that decide rivers, forests and trees (the generator's
## layout fingerprint: a client with other numbers draws another map).
func terrain_numbers() -> Array:
	return [reserved_half_extent_m, road_half_width_m, yard_margin_tiles, river_count, river_half_width_tiles, river_meander_m, river_margin_m, footbridge_spacing_m, footbridge_width_tiles, forest_count, forest_min_radius_m, forest_max_radius_m, forest_center_tree_percent, forest_edge_tree_percent, forest_edge_jitter_percent, field_trees_per_cell_max, park_percent, park_trees_min, park_trees_max, block_trees_max, tree_building_margin_tiles, town_center_block_percent, town_edge_block_percent, town_center_lot_percent, town_edge_lot_percent, commercial_core_percent, commercial_block_percent, roadside_farm_percent, wild_building_per_10000, farm_extra_building_percent, town_zombies_per_cell_max, town_zombie_percent, roadside_zombie_percent, wild_zombie_per_10000, core_half_extent_m, outer_town_count, outer_town_min_radius_m, outer_town_max_radius_m, outer_river_count, outer_forest_count, district_min_town_radius_m, village_trailer_percent, villa_depth_max_permille, trailer_depth_min_permille, industrial_depth_min_permille, apartment_block_percent, dense_block_percent, dense_lot_percent, dense_yard_margin_tiles, trailer_lot_percent, trailer_double_percent, outbuilding_percent, forest_cabin_per_10000, max_edge_pieces_per_cell, home_town_radius_m, town_count, town_min_radius_m, town_max_radius_m, town_spacing_m, town_placement_attempts]


## The numbers of the archetypes that decide where buildings stand and how
## large they are (the generator's layout fingerprint).
func archetype_numbers() -> Array:
	var rows: Array = []
	for archetype: ProceduralBuildingArchetype in archetypes:
		if archetype != null:
			rows.append([archetype.archetype_id, archetype.zone, archetype.weight, archetype.min_size_tiles.x, archetype.min_size_tiles.y, archetype.max_size_tiles.x, archetype.max_size_tiles.y, archetype.since_version, archetype.layout, archetype.placement, archetype.landmark_min_town_radius_m, archetype.landmark_extra_per_radius_m, archetype.landmark_depth_min_permille, archetype.landmark_depth_max_permille, archetype.roadside_per_10000, archetype.landmark_lot_grid.x, archetype.landmark_lot_grid.y, archetype.shape, archetype.unit_span_tiles, archetype.back_door_percent, archetype.door_on_long_side, archetype.room_span_tiles, archetype.max_partitions, archetype.min_containers, archetype.max_containers, archetype.extra_doors])
	return rows


func archetype_by_id(archetype_id: String) -> ProceduralBuildingArchetype:
	for archetype: ProceduralBuildingArchetype in archetypes:
		if archetype != null and archetype.archetype_id == archetype_id:
			return archetype
	return null


## The settings at `path`, or null (logged) when there are none: the world
## then gets no generated map.
static func load_or_null(path: String = DEFAULT_PATH) -> ProceduralMapSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is ProceduralMapSettings:
		return loaded as ProceduralMapSettings
	GameLogger.warning("config", "procedural map settings missing; the world gets no generated buildings", {"path": path, "operation": "load_settings"})
	return null
