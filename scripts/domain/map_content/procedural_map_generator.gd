class_name ProceduralMapGenerator
extends RefCounted
## Makes the generated part of the map from one world seed (F-33, docs/09
## §15.3.1). Pure: no world, no nodes, no clock. The same seed, settings and
## world size give the same towns, roads and buildings, whichever cell is
## asked for first and whenever.
##
## Layout (original, not taken from any other game's map):
##   - A town is a disc of world cells around a street crossing (a cell
##     corner). Towns have different radii and keep free land between them.
##     One "home" town lies around the reserved square of the hand-made
##     starting town.
##   - Every cell border is a street: a strip of `road_half_width_m` on each
##     side of it stays empty, so a cell is one block and no building ever
##     crosses a cell border (a cell is generated without its neighbours).
##   - A built block is cut into a grid of lots; a lot gets one building of
##     an archetype of the block's zone that fits it, with a yard around it,
##     its door towards a street, interior walls with a door each, and
##     containers along its walls.
##   - Roads between towns run along cell borders too (an L from a town to
##     the nearest town made before it). Cells beside such a road can have
##     a farm; cells away from everything rarely have a lone building.
##   - Nothing is generated in the cells that touch the reserved square, nor
##     in a cell that is not wholly inside the play area.
##
## Whole-map work here is only the town list and the road cells (a few
## thousand dictionary entries); buildings are made per cell, on demand.
##
## F-34 (docs/09 §15.3.2), generator version 2, adds without moving a town
## or a road:
##   - Rivers (ProceduralRivers): each crosses the whole map; its water
##     cannot be walked through. Where a street or a road between towns
##     crosses it there is a bridge as wide as the street, and a footbridge
##     every few hundred metres. A building that would touch a river is
##     left out.
##   - Forests: discs with a rough edge outside the towns; a share of the
##     tiles of a forest cell holds a tree (a tile nobody walks or looks
##     through). Open land has a few lone trees, a town block nobody built
##     on can be a park.
##   - Buildings of many kinds: archetypes with a place of their own
##     (ProceduralBuildingArchetype.Placement). A town gets a set number of
##     each by its size, each on a block of its own; cells beside the roads
##     between towns can hold one instead of a farm. Their rooms come from
##     ProceduralBuildingLayout.
## The terrain of a cell (terrain_of) is worked out, never saved.
##
## Worlds made by generator version 1: the cells that had a saved document
## when the world was first started with version 2 are "legacy cells"
## (ProceduralMapService finds them once and keeps the list in the world
## document). A legacy cell is planned exactly as version 1 planned it (the
## same buildings with the same ids, none of the new kinds) and has no
## river and no tree, so what stands there and what this generator says
## stands there stay the same thing. Towns and roads are the same in both
## versions, so old and new cells fit together; a river simply stops at a
## legacy cell and goes on behind it.
##
## F-35 (docs/09 §15.3.3), generator version 3: a much wider world and
## homes of many kinds, again without moving anything that was there.
##   - The square of ProceduralMapSettings.core_half_extent_m around the
##     origin (the 4 km world of versions 1 and 2) is laid out exactly as
##     version 2 laid it out: the same towns, roads, rivers, forests and
##     places of landmarks. The land outside it gets towns, roads, rivers
##     and forests of its own from other random streams; a river of the
##     square runs on to the new map edge.
##   - A town has districts (district_of): shops, villas and apartment
##     blocks in the centre, villa blocks and blocks of single houses
##     around it, a trailer park and an industrial edge on the outskirts.
##     A village is single houses around a few shops, maybe with a
##     trailer park.
##   - Homes have footprints that are no plain rectangle (L, T, U, Z),
##     rooms cut again and again, garages and sheds of their own,
##     households side by side (ProceduralHouseLayout).
## Worlds made by version 1 or 2: a legacy cell keeps the version it was
## made by (the list now names it). A generator of version 3 holds a
## generator that works as version 2 did, for the square alone, and asks
## it for everything about a legacy cell: its plan, its river, its trees.
## That generator in turn plans its own legacy cells as version 1 did.

## Raised when the same seed would give another map. A cell that was
## generated keeps what it got (ProceduralMapService records it).
const GENERATOR_VERSION: int = 3
const FIRST_VERSION: int = 1
## The first version with rivers, trees and buildings with a place of
## their own.
const FIRST_TERRAIN_VERSION: int = 2
## The first version with districts, the homes of ProceduralHouseLayout and
## land outside the square of versions 1 and 2.
const FIRST_DISTRICT_VERSION: int = 3
## The version in the seeds of towns, roads and cells. It stays what it
## was, so every version puts the towns and the roads in the same places.
const LAYOUT_SEED_VERSION: int = 1
## The map id in the source keys of generated containers.
const MAP_ID: String = "procedural"
const BUILDING_ID_PREFIX: String = "gen"

enum CellKind { OUTSIDE = 0, RESERVED = 1, TOWN = 2, ROADSIDE = 3, WILD = 4 }
## What part of its town a town cell is (F-35, district_of). CENTER: shops,
## villas, apartment blocks. VILLA: dense blocks of small buildings of
## several households. DETACHED: single houses on lots of their own.
## TRAILER: a trailer park. INDUSTRIAL: workshops and depots.
enum District { NONE = 0, CENTER = 1, VILLA = 2, DETACHED = 3, TRAILER = 4, INDUSTRIAL = 5 }

## Keys of a town row (towns()).
const KEY_TOWN_INDEX: String = "index"
## The street crossing in the middle, in cells (a cell corner).
const KEY_TOWN_CORNER: String = "corner"
const KEY_TOWN_RADIUS_M: String = "radius_m"
const KEY_TOWN_HOME: String = "home"
## Keys of a road segment (roads()): two cell corners on one line.
const KEY_ROAD_FROM: String = "from"
const KEY_ROAD_TO: String = "to"
## Keys of a forest row (forests()): the middle (a cell corner) and the
## radius.
const KEY_FOREST_CORNER: String = "corner"
const KEY_FOREST_RADIUS_M: String = "radius_m"
## Keys of terrain_summary().
const KEY_TERRAIN_FOREST_CELLS: String = "forest_cells"
const KEY_TERRAIN_RIVER_CELLS: String = "river_cells"
const KEY_TERRAIN_TREES: String = "trees"
const KEY_TERRAIN_WATER_TILES: String = "water_tiles"
const KEY_TERRAIN_BRIDGE_TILES: String = "bridge_tiles"
const KEY_TERRAIN_BLOCKED_EDGES: String = "blocked_edges"
const KEY_TERRAIN_MAX_TREES_PER_CELL: String = "max_trees_per_cell"
## Keys of count_summary().
const KEY_COUNT_CELLS: String = "cells"
const KEY_COUNT_TOWN_CELLS: String = "town_cells"
const KEY_COUNT_ROADSIDE_CELLS: String = "roadside_cells"
const KEY_COUNT_CELLS_WITH_BUILDINGS: String = "cells_with_buildings"
const KEY_COUNT_BUILDINGS: String = "buildings"
const KEY_COUNT_BY_TYPE: String = "buildings_by_type"
const KEY_COUNT_PIECES: String = "structure_pieces"
const KEY_COUNT_MAX_PIECES_PER_CELL: String = "max_pieces_per_cell"
const KEY_COUNT_CONTAINERS: String = "containers"
const KEY_COUNT_ZOMBIES: String = "zombies"
const KEY_COUNT_BY_ARCHETYPE: String = "buildings_by_archetype"
const KEY_COUNT_LANDMARK_CELLS: String = "landmark_cells"
## Keys of parse_building_id().
const KEY_PARSED_CELL: String = "cell"
const KEY_PARSED_INDEX: String = "index"

## Hex digits of a hash used as a seed: 60 bits, always a positive int.
const SEED_HEX_DIGITS: int = 15
const PERCENT_MAX: int = 100
const PER_10000_MAX: int = 10000
const PERMILLE: int = 1000
const TILE_EPSILON: float = 0.0001
## Lot grids (columns, rows) a block is cut into, by zone.
const RESIDENTIAL_LOT_GRIDS: Array[Vector2i] = [Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3)]
const COMMERCIAL_LOT_GRIDS: Array[Vector2i] = [Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)]
## F-35: the lot grids of the district blocks.
const VILLA_LOT_GRIDS: Array[Vector2i] = [Vector2i(3, 3), Vector2i(4, 3), Vector2i(3, 4), Vector2i(3, 2), Vector2i(2, 3)]
const APARTMENT_LOT_GRIDS: Array[Vector2i] = [Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, 2)]
const DETACHED_LOT_GRIDS: Array[Vector2i] = [Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 2), Vector2i(2, 4), Vector2i(4, 3), Vector2i(3, 4)]
## A lot of single houses at least this long can give a strip of this many
## tiles to a garage or a shed.
const OUTBUILDING_LOT_FROM: int = 16
const OUTBUILDING_STRIP_TILES: int = 6
const OUTBUILDING_MARGIN_TILES: int = 1
## A trailer park: two rows of places on both sides of a lane through the
## middle of the block. A place is this wide (a single-wide and a
## double-wide trailer); the trailer lies across the row.
const TRAILER_LANE_TILES: int = 4
const TRAILER_SINGLE_PLACE_TILES: int = 6
const TRAILER_DOUBLE_PLACE_TILES: int = 9
## The short side of a single-wide trailer is at most this; a double-wide
## one is wider.
const TRAILER_SINGLE_MAX_SHORT: int = 4
## Keys a lot can have besides "rect" and "sides": free tiles around its
## building, and the smallest and largest short side of the archetypes
## that may stand on it.
const LOT_MARGIN: String = "margin"
const LOT_SHORT_MIN: String = "short_min"
const LOT_SHORT_MAX: String = "short_max"
## A town is cut into this many sectors around its middle; each town turns
## them by a number of its own (district_of).
const SECTORS: int = 16
## tan(22.5 degrees) as a fraction of whole numbers.
const SECTOR_TAN_NUMERATOR: int = 29
const SECTOR_TAN_DENOMINATOR: int = 70
const TRAILER_SECTORS: PackedInt32Array = [0]
const INDUSTRIAL_SECTORS: PackedInt32Array = [8, 9]
const VILLA_SECTORS: PackedInt32Array = [3, 4, 5, 6, 11, 12, 13]
const FARM_LOT_GRID: Vector2i = Vector2i(2, 2)
const LONE_LOT_GRID: Vector2i = Vector2i(1, 1)
## River masks kept (a cell and its four neighbours ask for the same one).
const RIVER_CACHE_CELLS: int = 256
## Blind draws for the block of a landmark before every block is looked at.
const LANDMARK_DRAWS: int = 24
## Numbers of the cell hash that moves the edge of a forest.
const HASH_MODULUS: int = 2147483647
const HASH_MULTIPLIER: int = 48271
const HASH_OFFSET: int = 100000
const HASH_PRIME_X: int = 7919
const HASH_PRIME_Z: int = 104729
const JITTER_STEPS: int = 2001

var world_seed: int = 0

var _settings: ProceduralMapSettings
var _cell_size_m: float = 50.0
var _module_m: float = 1.0
## Tiles along one side of a cell; 0 = the cell size is no whole number of
## tiles and nothing is generated.
var _tiles_per_cell: int = 0
var _road_tiles: int = 0
var _reserved_m: float = 0.0
## The cells that lie wholly inside the map bounds and the play area.
var _min_cell: Vector2i = Vector2i.ZERO
var _max_cell: Vector2i = Vector2i(-1, -1)
var _towns: Array[Dictionary] = []
var _roads: Array[Dictionary] = []
var _roadside: Dictionary[Vector2i, bool] = {}
## Cell borders a road between towns runs along: (x, z, 0) = the low-z
## border of cell (x, z), (x, z, 1) = its low-x border.
var _road_borders: Dictionary[Vector3i, bool] = {}
## The legacy cells and the generator version each is planned as (see the
## header).
var _legacy: Dictionary[Vector2i, int] = {}
## The version this generator works as (GENERATOR_VERSION, or 2 for the
## generator a version 3 generator keeps for its legacy cells).
var _version: int = GENERATOR_VERSION
## The cells of the square versions 1 and 2 laid out (all cells for a
## generator that works as one of them, or in a world no larger).
var _core_min: Vector2i = Vector2i.ZERO
var _core_max: Vector2i = Vector2i(-1, -1)
var _core_low_m: Vector2 = Vector2.ZERO
var _core_high_m: Vector2 = Vector2.ZERO
var _core_half_m: float = 0.0
## Towns of that square (the first rows of _towns).
var _core_town_count: int = 0
## The generator that works as version 2 (made when a legacy cell is asked
## for).
var _older: ProceduralMapGenerator = null
## cell -> index of its town.
var _town_cells: Dictionary[Vector2i, int] = {}
## Per town: how far its sectors are turned, and whether it (a village) has
## a trailer park.
var _town_sector_turn: PackedInt32Array = []
var _town_trailer_park: PackedByteArray = []
## (zone, generator version) -> the archetypes drawn for its lots.
var _pools: Dictionary[Vector2i, Array] = {}
var _rivers: ProceduralRivers = null
var _forests: Array[Dictionary] = []
## Cells that hold a building with a place of its own.
var _landmarks: Dictionary[Vector2i, ProceduralBuildingArchetype] = {}
var _river_cache: Dictionary[Vector2i, PackedByteArray] = {}


## `legacy_cells`: {Vector2i: generator version}, the cells of a world made
## by an older generator that keep its plan (see the header); a value that
## is no older version counts as version 1. `as_version`: the version this
## generator works as (2 = as version 2 did; the bounds are then the square
## that version laid out).
func _init(settings: ProceduralMapSettings, seed_value: int, cell_size_m: float, bounds_min_m: Vector2, bounds_max_m: Vector2, world_half_extent_m: float, grid_module_m: float, legacy_cells: Dictionary = {}, as_version: int = GENERATOR_VERSION) -> void:
	_settings = settings
	_version = clampi(as_version, FIRST_TERRAIN_VERSION, GENERATOR_VERSION)
	world_seed = seed_value
	_cell_size_m = cell_size_m
	_module_m = grid_module_m
	_reserved_m = settings.reserved_half_extent_m
	var tiles: float = cell_size_m / grid_module_m
	if absf(tiles - roundf(tiles)) > TILE_EPSILON or tiles < 1.0:
		return
	_tiles_per_cell = roundi(tiles)
	_road_tiles = ceili(settings.road_half_width_m / grid_module_m - TILE_EPSILON)
	var low: Vector2 = Vector2(maxf(bounds_min_m.x, -world_half_extent_m), maxf(bounds_min_m.y, -world_half_extent_m))
	var high: Vector2 = Vector2(minf(bounds_max_m.x, world_half_extent_m), minf(bounds_max_m.y, world_half_extent_m))
	_min_cell = Vector2i(ceili(low.x / cell_size_m - TILE_EPSILON), ceili(low.y / cell_size_m - TILE_EPSILON))
	_max_cell = Vector2i(floori(high.x / cell_size_m + TILE_EPSILON) - 1, floori(high.y / cell_size_m + TILE_EPSILON) - 1)
	_core_half_m = world_half_extent_m if _version < FIRST_DISTRICT_VERSION else minf(world_half_extent_m, settings.core_half_extent_m)
	_core_low_m = Vector2(maxf(low.x, -_core_half_m), maxf(low.y, -_core_half_m))
	_core_high_m = Vector2(minf(high.x, _core_half_m), minf(high.y, _core_half_m))
	_core_min = Vector2i(ceili(_core_low_m.x / cell_size_m - TILE_EPSILON), ceili(_core_low_m.y / cell_size_m - TILE_EPSILON))
	_core_max = Vector2i(floori(_core_high_m.x / cell_size_m + TILE_EPSILON) - 1, floori(_core_high_m.y / cell_size_m + TILE_EPSILON) - 1)
	for cell: Variant in legacy_cells:
		if typeof(cell) == TYPE_VECTOR2I:
			var made_by: Variant = legacy_cells[cell]
			_legacy[cell as Vector2i] = int(made_by) if typeof(made_by) == TYPE_INT and int(made_by) > FIRST_VERSION and int(made_by) < _version else FIRST_VERSION
	if not _lays_out_procedural_map():
		return
	_build_towns()
	_build_roads()
	if not is_usable():
		return
	var river_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	river_rng.seed = _seed_of("rivers")
	var core_usable_m: float = minf(minf(-_core_low_m.x, -_core_low_m.y), minf(_core_high_m.x, _core_high_m.y))
	_rivers = ProceduralRivers.new(settings, river_rng, grid_module_m, _tiles_per_cell, core_usable_m)
	if _has_outer_land() and settings.outer_river_count > 0:
		var outer_rng: RandomNumberGenerator = RandomNumberGenerator.new()
		outer_rng.seed = _seed_of("rivers_outer")
		_rivers.add_outer(settings, outer_rng, grid_module_m, settings.outer_river_count, core_usable_m, minf(minf(-low.x, -low.y), minf(high.x, high.y)))
	_build_forests()
	_build_landmarks()


## False for a generator whose map comes from somewhere else (a subclass:
## BusanMapGenerator reads baked region packs). It then makes no towns,
## roads, rivers, forests or landmarks here and answers every question of
## the public API itself; the archetype machinery (_add_building, _build)
## stays in use.
func _lays_out_procedural_map() -> bool:
	return true


# ------------------------------------------------------------ public API

## True when this generator can place anything at all.
func is_usable() -> bool:
	return _tiles_per_cell > 0 and _max_cell.x >= _min_cell.x and _max_cell.y >= _min_cell.y


## The towns, in the order they were made ({index, corner, radius_m, home}).
func towns() -> Array[Dictionary]:
	return _towns.duplicate(true)


## The road segments between towns ({from, to}: cell corners).
func roads() -> Array[Dictionary]:
	return _roads.duplicate(true)


## The cells something can be generated in (smallest and largest cell).
func min_cell() -> Vector2i:
	return _min_cell


func max_cell() -> Vector2i:
	return _max_cell


## The side of a world cell, metres.
func cell_size_m() -> float:
	return _cell_size_m


func cell_kind(cell: Vector2i) -> int:
	if not is_usable() or cell.x < _min_cell.x or cell.y < _min_cell.y or cell.x > _max_cell.x or cell.y > _max_cell.y:
		return CellKind.OUTSIDE
	if _is_reserved(cell):
		return CellKind.RESERVED
	if town_of(cell) >= 0:
		return CellKind.TOWN
	return CellKind.ROADSIDE if _roadside.has(cell) else CellKind.WILD


## Index of the town a cell belongs to (its centre lies in the town's disc),
## -1 for none.
func town_of(cell: Vector2i) -> int:
	return _town_cells.get(cell, -1)


## The district of a cell (District): NONE outside the towns, in a legacy
## cell and for a generator that works as an older version.
##
## A town with districts (its radius is at least district_min_town_radius_m):
## the middle is CENTER; around it the town is cut into SECTORS sectors,
## turned by a number of the town's own: one sector of the
## outskirts is the TRAILER park, two on the other side the INDUSTRIAL
## edge, seven sectors of the ring around the centre are VILLA blocks;
## everything else is DETACHED. A village: CENTER in the middle, DETACHED
## around it, and (some villages) a trailer park in one sector.
func district_of(cell: Vector2i) -> int:
	if _version < FIRST_DISTRICT_VERSION or _legacy.has(cell) or cell_kind(cell) != CellKind.TOWN:
		return District.NONE
	var index: int = town_of(cell)
	var town: Dictionary = _towns[index]
	var depth: int = _depth_in_town(cell, town)
	var corner: Vector2i = town[KEY_TOWN_CORNER]
	var sector: int = posmod(_sector_of(2 * (cell.x - corner.x) + 1, 2 * (cell.y - corner.y) + 1) + _town_sector_turn[index], SECTORS)
	if float(town[KEY_TOWN_RADIUS_M]) < _settings.district_min_town_radius_m:
		if _town_trailer_park[index] != 0 and depth >= _settings.trailer_depth_min_permille and TRAILER_SECTORS.has(sector):
			return District.TRAILER
		return District.CENTER if depth * PERCENT_MAX <= _settings.commercial_core_percent * PERMILLE else District.DETACHED
	if depth * PERCENT_MAX <= _settings.commercial_core_percent * PERMILLE:
		return District.CENTER
	if depth >= _settings.trailer_depth_min_permille and TRAILER_SECTORS.has(sector):
		return District.TRAILER
	if depth >= _settings.industrial_depth_min_permille and INDUSTRIAL_SECTORS.has(sector):
		return District.INDUSTRIAL
	if depth <= _settings.villa_depth_max_permille and VILLA_SECTORS.has(sector):
		return District.VILLA
	return District.DETACHED


## The generator version a cell is planned with: the version of a legacy
## cell (see the header), otherwise the version this generator works as.
func generator_version_of(cell: Vector2i) -> int:
	return _legacy.get(cell, _version)


## The version this generator works as.
func version() -> int:
	return _version


## {Vector2i: generator version} of the legacy cells.
func legacy_versions() -> Dictionary:
	return _legacy.duplicate()


## The cells of the square generator versions 1 and 2 laid out (smallest
## and largest cell); every cell when the world is no larger.
func core_min_cell() -> Vector2i:
	return _core_min


func core_max_cell() -> Vector2i:
	return _core_max


func is_legacy_cell(cell: Vector2i) -> bool:
	return _legacy.has(cell)


## The legacy cells, sorted (x, then z).
func legacy_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in _legacy:
		cells.append(cell)
	cells.sort()
	return cells


## What the generated map puts in one cell. Never null; empty for a cell
## that gets nothing. (Its trees are not in it: terrain_of().)
func plan_cell(cell: Vector2i) -> ProceduralCellPlan:
	if _is_planned_by_older(cell):
		return _older_generator().plan_cell(cell)
	var plan: ProceduralCellPlan = ProceduralCellPlan.new()
	plan.cell = cell
	plan.kind = cell_kind(cell)
	if plan.kind == CellKind.OUTSIDE or plan.kind == CellKind.RESERVED:
		return plan
	plan.generator_version = generator_version_of(cell)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_of("cell|%d|%d" % [cell.x, cell.y])
	var landmark: ProceduralBuildingArchetype = null
	if plan.generator_version >= FIRST_TERRAIN_VERSION:
		plan.river = river_mask(cell)
		landmark = _landmarks.get(cell, null)
	match plan.kind:
		CellKind.TOWN:
			plan.town_index = town_of(cell)
			if plan.generator_version >= FIRST_DISTRICT_VERSION:
				plan.district = district_of(cell)
			if landmark != null:
				_plan_landmark(plan, rng, landmark)
			elif plan.generator_version >= FIRST_DISTRICT_VERSION:
				_plan_district_block(plan, rng)
			else:
				_plan_town_block(plan, rng)
		CellKind.ROADSIDE:
			if landmark != null:
				_plan_landmark(plan, rng, landmark)
			else:
				_plan_farm(plan, rng)
		_:
			_plan_wild(plan, rng)
	if not plan.river.is_empty():
		_drop_zombies_on_river(plan)
	return plan


# ------------------------------------------------------------ terrain (F-34)

## The forests ({corner, radius_m}), in the order they were made.
func forests() -> Array[Dictionary]:
	return _forests.duplicate(true)


## The rivers (never null for a usable generator; it may hold none).
func rivers() -> ProceduralRivers:
	return _rivers


## The cells that hold a building with a place of its own:
## {Vector2i: archetype_id}. (A legacy cell among them holds none.)
func landmark_cells() -> Dictionary:
	var cells: Dictionary = {}
	for cell: Vector2i in _landmarks:
		cells[cell] = _landmarks[cell].archetype_id
	return cells


## The river and bridge tiles of a cell: [] when it has none, otherwise one
## byte per tile (x + z * tiles per cell): ProceduralRivers.LAND, WATER or
## BRIDGE (a footbridge, or a street or a road that crosses the river).
func river_mask(cell: Vector2i) -> PackedByteArray:
	if _is_planned_by_older(cell):
		return _older_generator().river_mask(cell)
	if _rivers == null or _rivers.count() == 0 or not _rivers.may_touch_cell(cell) or not _has_terrain(cell):
		return PackedByteArray()
	if _river_cache.has(cell):
		return _river_cache[cell]
	var mask: PackedByteArray = _rivers.cell_mask(cell)
	if not mask.is_empty():
		var size: int = _tiles_per_cell
		for side: int in range(StructureGrid.ROTATION_COUNT):
			if not _has_road(cell, side):
				continue
			for strip: int in range(_road_tiles):
				for along: int in range(size):
					var index: int = _strip_index(side, strip, along)
					if mask[index] == ProceduralRivers.WATER:
						mask[index] = ProceduralRivers.BRIDGE
	if _river_cache.size() >= RIVER_CACHE_CELLS:
		_river_cache.clear()
	_river_cache[cell] = mask
	return mask


## ProceduralRivers.LAND, WATER or BRIDGE for one tile of the world (trees
## are not looked at: terrain_of()).
func river_kind_at(tile: Vector2i) -> int:
	if _rivers == null or _rivers.count() == 0 or _tiles_per_cell <= 0:
		return ProceduralRivers.LAND
	var cell: Vector2i = Vector2i(floori(float(tile.x) / float(_tiles_per_cell)), floori(float(tile.y) / float(_tiles_per_cell)))
	var mask: PackedByteArray = river_mask(cell)
	if mask.is_empty():
		return ProceduralRivers.LAND
	var local: Vector2i = tile - cell * _tiles_per_cell
	return mask[local.x + local.y * _tiles_per_cell]


## The tile of a world position.
func tile_at(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / _module_m), floori(position.z / _module_m))


## True when a position is on water (not on a bridge).
func is_water_at(position: Vector3) -> bool:
	return river_kind_at(tile_at(position)) == ProceduralRivers.WATER


## True when no river lies between two positions: one can be walked to from
## the other without a bridge. (A river is not looked at where it is
## interrupted by legacy cells: the answer is then false, never wrongly
## true.)
func same_bank(from: Vector3, to: Vector3) -> bool:
	return _rivers == null or _rivers.same_bank(tile_at(from), tile_at(to))


## True when the border of a cell on side `side` (an edge rotation) is a
## street of a town or a road between towns.
func has_road(cell: Vector2i, side: int) -> bool:
	return _has_road(cell, side)


## The land of one cell (never null). `plan`: the plan of the same cell
## when the caller has it (it is made otherwise).
@warning_ignore("integer_division")
func terrain_of(cell: Vector2i, plan: ProceduralCellPlan = null) -> ProceduralCellTerrain:
	if _is_planned_by_older(cell):
		# Its land as it was; its streets and its neighbours as they are now.
		var old: ProceduralCellTerrain = _older_generator().terrain_of(cell)
		old.road_sides = 0
		for side: int in range(StructureGrid.ROTATION_COUNT):
			if _has_road(cell, side):
				old.road_sides |= 1 << side
			old.neighbour_rivers[side] = river_mask(cell + StructureGrid.SIDE_DIRECTIONS[side])
		return old
	var terrain: ProceduralCellTerrain = ProceduralCellTerrain.new()
	terrain.cell = cell
	terrain.tiles_per_cell = _tiles_per_cell
	terrain.road_tiles = _road_tiles
	var kind: int = cell_kind(cell)
	if kind == CellKind.OUTSIDE:
		return terrain
	for side: int in range(StructureGrid.ROTATION_COUNT):
		if _has_road(cell, side):
			terrain.road_sides |= 1 << side
		terrain.neighbour_rivers[side] = river_mask(cell + StructureGrid.SIDE_DIRECTIONS[side])
	terrain.ground = ProceduralCellTerrain.Ground.TOWN if kind == CellKind.TOWN or kind == CellKind.RESERVED else ProceduralCellTerrain.Ground.GRASS
	if not _has_terrain(cell):
		return terrain
	if plan == null:
		plan = plan_cell(cell)
	terrain.river = plan.river
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_of("terrain|%d|%d" % [cell.x, cell.y])
	var size: int = _tiles_per_cell
	# Streets stay clear: trees keep to the block where the cell has streets.
	var low: int = 0 if kind == CellKind.WILD else _road_tiles
	var high: int = size - low
	var wanted: int = 0
	if kind == CellKind.TOWN:
		if not plan.buildings.is_empty():
			wanted = rng.randi_range(0, _settings.block_trees_max)
		elif _roll_percent(rng) <= _settings.park_percent:
			wanted = rng.randi_range(_settings.park_trees_min, _settings.park_trees_max)
	else:
		var percent: int = _forest_percent(cell)
		if percent > 0:
			terrain.ground = ProceduralCellTerrain.Ground.FOREST
			wanted = (high - low) * (high - low) * percent / PERCENT_MAX
		else:
			if kind == CellKind.ROADSIDE and not plan.buildings.is_empty():
				terrain.ground = ProceduralCellTerrain.Ground.FIELD
			wanted = rng.randi_range(0, _settings.field_trees_per_cell_max)
	if wanted <= 0 or high <= low:
		return terrain
	# Tiles no tree stands on: the river, the buildings and a strip around
	# them (their doors stay free), where the first zombies stand.
	var taken: PackedByteArray = []
	taken.resize(size * size)
	if not plan.river.is_empty():
		for kind_on_river: int in [ProceduralRivers.WATER, ProceduralRivers.BRIDGE]:
			var wet: int = plan.river.find(kind_on_river)
			while wet >= 0:
				taken[wet] = 1
				wet = plan.river.find(kind_on_river, wet + 1)
	var first: Vector2i = cell * size
	var margin: int = _settings.tree_building_margin_tiles
	for building: ProceduralBuilding in plan.buildings:
		var footprint: Rect2i = building.footprint().grow(margin)
		for x: int in range(maxi(footprint.position.x - first.x, 0), mini(footprint.end.x - first.x, size)):
			for z: int in range(maxi(footprint.position.y - first.y, 0), mini(footprint.end.y - first.y, size)):
				taken[x + z * size] = 1
	for position: Vector3 in plan.zombie_positions:
		var local: Vector2i = tile_at(position) - first
		if local.x >= 0 and local.y >= 0 and local.x < size and local.y < size:
			taken[local.x + local.y * size] = 1
	if kind == CellKind.WILD:
		# A wild cell beside a town: its half of that street stays clear.
		for side: int in range(StructureGrid.ROTATION_COUNT):
			if terrain.road_sides & (1 << side) == 0:
				continue
			for strip: int in range(_road_tiles):
				for along: int in range(size):
					taken[_strip_index(side, strip, along)] = 1
	for _tree: int in range(wanted):
		var index: int = rng.randi_range(low, high - 1) + rng.randi_range(low, high - 1) * size
		if taken[index] == 0:
			taken[index] = 1
			terrain.trees.append(index)
	return terrain


## Counts of the terrain of the whole map (tests, tools). It makes the
## terrain of every cell, so it is not for a server tick.
func terrain_summary() -> Dictionary:
	var summary: Dictionary = {KEY_TERRAIN_FOREST_CELLS: 0, KEY_TERRAIN_RIVER_CELLS: 0, KEY_TERRAIN_TREES: 0, KEY_TERRAIN_WATER_TILES: 0, KEY_TERRAIN_BRIDGE_TILES: 0, KEY_TERRAIN_BLOCKED_EDGES: 0, KEY_TERRAIN_MAX_TREES_PER_CELL: 0}
	if not is_usable():
		return summary
	for x: int in range(_min_cell.x, _max_cell.x + 1):
		for z: int in range(_min_cell.y, _max_cell.y + 1):
			var terrain: ProceduralCellTerrain = terrain_of(Vector2i(x, z))
			if terrain.ground == ProceduralCellTerrain.Ground.FOREST:
				summary[KEY_TERRAIN_FOREST_CELLS] = int(summary[KEY_TERRAIN_FOREST_CELLS]) + 1
			if terrain.has_river():
				summary[KEY_TERRAIN_RIVER_CELLS] = int(summary[KEY_TERRAIN_RIVER_CELLS]) + 1
			summary[KEY_TERRAIN_TREES] = int(summary[KEY_TERRAIN_TREES]) + terrain.trees.size()
			summary[KEY_TERRAIN_MAX_TREES_PER_CELL] = maxi(int(summary[KEY_TERRAIN_MAX_TREES_PER_CELL]), terrain.trees.size())
			summary[KEY_TERRAIN_WATER_TILES] = int(summary[KEY_TERRAIN_WATER_TILES]) + terrain.water_tile_count()
			summary[KEY_TERRAIN_BRIDGE_TILES] = int(summary[KEY_TERRAIN_BRIDGE_TILES]) + terrain.bridge_tile_count()
			summary[KEY_TERRAIN_BLOCKED_EDGES] = int(summary[KEY_TERRAIN_BLOCKED_EDGES]) + terrain.blocked_edge_keys().size()
	return summary


## One text for everything that decides the map besides the cells
## themselves: the version, the seed, the world size, the towns, roads,
## rivers, forests, the places of the landmarks and the legacy cells. A
## server and a client whose texts are equal draw the same map.
func layout_fingerprint() -> String:
	var forest_rows: Array = []
	for forest: Dictionary in _forests:
		var corner: Vector2i = forest[KEY_FOREST_CORNER]
		forest_rows.append([corner.x, corner.y, float(forest[KEY_FOREST_RADIUS_M])])
	var town_rows: Array = []
	for town: Dictionary in _towns:
		var corner: Vector2i = town[KEY_TOWN_CORNER]
		town_rows.append([corner.x, corner.y, float(town[KEY_TOWN_RADIUS_M])])
	var landmark_rows: Array = []
	for cell: Vector2i in _landmarks:
		landmark_rows.append([cell.x, cell.y, _landmarks[cell].archetype_id])
	var legacy_rows: Array = []
	for cell: Vector2i in legacy_cells():
		legacy_rows.append([cell.x, cell.y, _legacy[cell]])
	var parts: Array = [[_core_min.x, _core_min.y, _core_max.x, _core_max.y, _core_town_count], Array(_town_sector_turn), Array(_town_trailer_park), _version, world_seed, _tiles_per_cell, _road_tiles, [_min_cell.x, _min_cell.y, _max_cell.x, _max_cell.y], _reserved_m, town_rows, _roads.size(), _rivers.summary() if _rivers != null else [], forest_rows, landmark_rows, legacy_rows, _settings.terrain_numbers(), _settings.archetype_numbers()]
	return JSON.stringify(parts).sha256_text()


## Counts of the whole map (tests, tools, the log line of a new world). It
## plans every cell, so it is not for a server tick.
func count_summary() -> Dictionary:
	var by_type: Dictionary = {}
	var by_archetype: Dictionary = {}
	var summary: Dictionary = {KEY_COUNT_BY_ARCHETYPE: by_archetype, KEY_COUNT_LANDMARK_CELLS: 0, KEY_COUNT_CELLS: 0, KEY_COUNT_TOWN_CELLS: 0, KEY_COUNT_ROADSIDE_CELLS: 0, KEY_COUNT_CELLS_WITH_BUILDINGS: 0, KEY_COUNT_BUILDINGS: 0, KEY_COUNT_BY_TYPE: by_type, KEY_COUNT_PIECES: 0, KEY_COUNT_MAX_PIECES_PER_CELL: 0, KEY_COUNT_CONTAINERS: 0, KEY_COUNT_ZOMBIES: 0}
	if not is_usable():
		return summary
	for x: int in range(_min_cell.x, _max_cell.x + 1):
		for z: int in range(_min_cell.y, _max_cell.y + 1):
			var plan: ProceduralCellPlan = plan_cell(Vector2i(x, z))
			summary[KEY_COUNT_CELLS] = int(summary[KEY_COUNT_CELLS]) + 1
			if plan.kind == CellKind.TOWN:
				summary[KEY_COUNT_TOWN_CELLS] = int(summary[KEY_COUNT_TOWN_CELLS]) + 1
			elif plan.kind == CellKind.ROADSIDE:
				summary[KEY_COUNT_ROADSIDE_CELLS] = int(summary[KEY_COUNT_ROADSIDE_CELLS]) + 1
			if not plan.buildings.is_empty():
				summary[KEY_COUNT_CELLS_WITH_BUILDINGS] = int(summary[KEY_COUNT_CELLS_WITH_BUILDINGS]) + 1
			var pieces: int = plan.piece_count(_settings.place_floors)
			summary[KEY_COUNT_BUILDINGS] = int(summary[KEY_COUNT_BUILDINGS]) + plan.buildings.size()
			summary[KEY_COUNT_PIECES] = int(summary[KEY_COUNT_PIECES]) + pieces
			summary[KEY_COUNT_MAX_PIECES_PER_CELL] = maxi(int(summary[KEY_COUNT_MAX_PIECES_PER_CELL]), pieces)
			summary[KEY_COUNT_CONTAINERS] = int(summary[KEY_COUNT_CONTAINERS]) + plan.container_count()
			summary[KEY_COUNT_ZOMBIES] = int(summary[KEY_COUNT_ZOMBIES]) + plan.zombie_positions.size()
			if not plan.landmark_archetype_id.is_empty():
				summary[KEY_COUNT_LANDMARK_CELLS] = int(summary[KEY_COUNT_LANDMARK_CELLS]) + 1
			for building: ProceduralBuilding in plan.buildings:
				by_type[building.definition.building_type] = int(by_type.get(building.definition.building_type, 0)) + 1
				by_archetype[building.archetype_id] = int(by_archetype.get(building.archetype_id, 0)) + 1
	return summary


## The id of the building at `index` of a cell: stable, snake_case, unique
## in the world ("gen_n12_p3_0" = cell (-12, 3), building 0).
static func building_id_of(cell: Vector2i, index: int) -> String:
	return "%s_%s_%s_%d" % [BUILDING_ID_PREFIX, _coordinate_label(cell.x), _coordinate_label(cell.y), index]


## The cell and the index a generated building id names ({} = not such an
## id): {"cell": Vector2i, "index": int}. The opposite of building_id_of.
static func parse_building_id(building_id: String) -> Dictionary:
	var parts: PackedStringArray = building_id.split("_")
	if parts.size() != 4 or parts[0] != BUILDING_ID_PREFIX or not parts[3].is_valid_int() or parts[3].to_int() < 0:
		return {}
	var x: Variant = _coordinate_of(parts[1])
	var z: Variant = _coordinate_of(parts[2])
	if x == null or z == null:
		return {}
	var parsed: Dictionary = {KEY_PARSED_CELL: Vector2i(int(x), int(z)), KEY_PARSED_INDEX: parts[3].to_int()}
	# Only the one spelling building_id_of writes ("n0", "p007" are no ids).
	return parsed if building_id_of(parsed[KEY_PARSED_CELL] as Vector2i, int(parsed[KEY_PARSED_INDEX])) == building_id else {}


## The generated building with this id, or null (not a generated id, or the
## cell has no such building). Plans the building's cell.
func building_by_id(building_id: String) -> ProceduralBuilding:
	var parsed: Dictionary = parse_building_id(building_id)
	if parsed.is_empty():
		return null
	var plan: ProceduralCellPlan = plan_cell(parsed[KEY_PARSED_CELL] as Vector2i)
	var index: int = int(parsed[KEY_PARSED_INDEX])
	return plan.buildings[index] if index < plan.buildings.size() else null


# ------------------------------------------------------------ towns and roads

func _build_towns() -> void:
	if not is_usable():
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_of("towns")
	if _settings.home_town_radius_m > 0.0:
		_towns.append({KEY_TOWN_INDEX: 0, KEY_TOWN_CORNER: Vector2i.ZERO, KEY_TOWN_RADIUS_M: _settings.home_town_radius_m, KEY_TOWN_HOME: true})
	for _town: int in range(_settings.town_count):
		# More small towns than large ones: the square of an even roll.
		var roll: float = float(rng.randi_range(0, PERMILLE)) / float(PERMILLE)
		var radius_m: float = lerpf(_settings.town_min_radius_m, _settings.town_max_radius_m, roll * roll)
		var radius_cells: int = ceili(radius_m / _cell_size_m)
		var low: Vector2i = _core_min + Vector2i(radius_cells, radius_cells)
		var high: Vector2i = _core_max + Vector2i.ONE - Vector2i(radius_cells, radius_cells)
		if high.x < low.x or high.y < low.y:
			continue
		for _attempt: int in range(_settings.town_placement_attempts):
			var corner: Vector2i = Vector2i(rng.randi_range(low.x, high.x), rng.randi_range(low.y, high.y))
			if _is_town_place_free(corner, radius_m):
				_towns.append({KEY_TOWN_INDEX: _towns.size(), KEY_TOWN_CORNER: corner, KEY_TOWN_RADIUS_M: radius_m, KEY_TOWN_HOME: false})
				break
	_core_town_count = _towns.size()
	if _has_outer_land():
		_build_outer_towns()
	for town: Dictionary in _towns:
		var index: int = int(town[KEY_TOWN_INDEX])
		var corner: Vector2i = town[KEY_TOWN_CORNER]
		var radius_m: float = town[KEY_TOWN_RADIUS_M]
		var reach: int = ceili(radius_m / _cell_size_m) + 1
		for x: int in range(corner.x - reach, corner.x + reach):
			for z: int in range(corner.y - reach, corner.y + reach):
				if not _town_cells.has(Vector2i(x, z)) and (Vector2(float(x) + 0.5, float(z) + 0.5) - Vector2(corner)).length() * _cell_size_m <= radius_m:
					_town_cells[Vector2i(x, z)] = index
		var district_rng: RandomNumberGenerator = RandomNumberGenerator.new()
		district_rng.seed = _seed_of("districts|%d" % index)
		_town_sector_turn.append(district_rng.randi_range(0, SECTORS - 1))
		_town_trailer_park.append(1 if _roll_percent(district_rng) <= _settings.village_trailer_percent else 0)


## True when this generator has land outside the square versions 1 and 2
## laid out.
func _has_outer_land() -> bool:
	return _version >= FIRST_DISTRICT_VERSION and (_core_min != _min_cell or _core_max != _max_cell)


## The towns of the land outside that square (F-35): each lies wholly
## outside it, so no cell of the square changes its town.
func _build_outer_towns() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_of("towns_outer")
	for _town: int in range(_settings.outer_town_count):
		var roll: float = float(rng.randi_range(0, PERMILLE)) / float(PERMILLE)
		var radius_m: float = lerpf(_settings.outer_town_min_radius_m, _settings.outer_town_max_radius_m, roll * roll)
		var radius_cells: int = ceili(radius_m / _cell_size_m)
		var low: Vector2i = _min_cell + Vector2i(radius_cells, radius_cells)
		var high: Vector2i = _max_cell + Vector2i.ONE - Vector2i(radius_cells, radius_cells)
		if high.x < low.x or high.y < low.y:
			continue
		for _attempt: int in range(_settings.town_placement_attempts):
			var corner: Vector2i = Vector2i(rng.randi_range(low.x, high.x), rng.randi_range(low.y, high.y))
			# How far the crossing is from the square, in cells.
			var away: Vector2i = Vector2i(maxi(maxi(_core_min.x - corner.x, corner.x - _core_max.x - 1), 0), maxi(maxi(_core_min.y - corner.y, corner.y - _core_max.y - 1), 0))
			if Vector2(away).length() * _cell_size_m >= radius_m and _is_town_place_free(corner, radius_m):
				_towns.append({KEY_TOWN_INDEX: _towns.size(), KEY_TOWN_CORNER: corner, KEY_TOWN_RADIUS_M: radius_m, KEY_TOWN_HOME: false})
				break


## The sector (0 .. SECTORS - 1) a direction lies in, from whole numbers
## alone (the same on every machine).
func _sector_of(dx: int, dz: int) -> int:
	var ax: int = absi(dx)
	var az: int = absi(dz)
	var step: int = 3
	if az * SECTOR_TAN_DENOMINATOR < ax * SECTOR_TAN_NUMERATOR:
		step = 0
	elif az < ax:
		step = 1
	elif az * SECTOR_TAN_NUMERATOR < ax * SECTOR_TAN_DENOMINATOR:
		step = 2
	if dx > 0 and dz >= 0:
		return step
	if dx <= 0 and dz > 0:
		return 7 - step
	if dx < 0 and dz <= 0:
		return 8 + step
	return 15 - step


## True when a cell is planned by the generator this one keeps for its
## legacy cells.
func _is_planned_by_older(cell: Vector2i) -> bool:
	return _version > FIRST_TERRAIN_VERSION and _legacy.has(cell)


## The generator that works as version 2 did, for the square that version
## laid out; the legacy cells of version 1 are its legacy cells.
func _older_generator() -> ProceduralMapGenerator:
	if _older == null:
		var first: Dictionary = {}
		for cell: Vector2i in _legacy:
			if _legacy[cell] == FIRST_VERSION:
				first[cell] = FIRST_VERSION
		_older = ProceduralMapGenerator.new(_settings, world_seed, _cell_size_m, _core_low_m, _core_high_m, _core_half_m, _module_m, first, FIRST_TERRAIN_VERSION)
	return _older


func _is_town_place_free(corner: Vector2i, radius_m: float) -> bool:
	for town: Dictionary in _towns:
		var distance_m: float = Vector2(corner - (town[KEY_TOWN_CORNER] as Vector2i)).length() * _cell_size_m
		if distance_m < radius_m + float(town[KEY_TOWN_RADIUS_M]) + _settings.town_spacing_m:
			return false
	return true


## Every town after the first is joined to the nearest town made before it
## by an L of two road segments along cell borders.
func _build_roads() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_of("roads")
	for index: int in range(1, _towns.size()):
		if index == _core_town_count:
			# The towns outside the square draw from a stream of their own.
			rng.seed = _seed_of("roads_outer")
		var from: Vector2i = _towns[index][KEY_TOWN_CORNER]
		var nearest: Vector2i = _towns[0][KEY_TOWN_CORNER]
		var best: int = -1
		for earlier: int in range(index):
			var corner: Vector2i = _towns[earlier][KEY_TOWN_CORNER]
			var distance: int = (corner - from).length_squared()
			if best < 0 or distance < best:
				best = distance
				nearest = corner
		var bend: Vector2i = Vector2i(nearest.x, from.y) if rng.randi_range(0, 1) == 0 else Vector2i(from.x, nearest.y)
		_add_road(from, bend)
		_add_road(bend, nearest)


## A straight road between two cell corners on one line; the cells on both
## sides of it are roadside cells.
func _add_road(from: Vector2i, to: Vector2i) -> void:
	if from == to:
		return
	_roads.append({KEY_ROAD_FROM: from, KEY_ROAD_TO: to})
	if from.y == to.y:
		for x: int in range(mini(from.x, to.x), maxi(from.x, to.x)):
			_roadside[Vector2i(x, from.y - 1)] = true
			_roadside[Vector2i(x, from.y)] = true
			_road_borders[Vector3i(x, from.y, 0)] = true
	else:
		for z: int in range(mini(from.y, to.y), maxi(from.y, to.y)):
			_roadside[Vector2i(from.x - 1, z)] = true
			_roadside[Vector2i(from.x, z)] = true
			_road_borders[Vector3i(from.x, z, 1)] = true


## True when the cell touches the reserved square around the origin.
func _is_reserved(cell: Vector2i) -> bool:
	if _reserved_m <= 0.0:
		return false
	var low: Vector2 = Vector2(cell) * _cell_size_m
	var high: Vector2 = low + Vector2(_cell_size_m, _cell_size_m)
	return low.x < _reserved_m - TILE_EPSILON and high.x > -_reserved_m + TILE_EPSILON and low.y < _reserved_m - TILE_EPSILON and high.y > -_reserved_m + TILE_EPSILON


# ------------------------------------------------------------ forests, landmarks (F-34)

func _build_forests() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_of("forests")
	for _forest: int in range(_settings.forest_count):
		var radius_m: float = lerpf(_settings.forest_min_radius_m, _settings.forest_max_radius_m, float(rng.randi_range(0, PERMILLE)) / float(PERMILLE))
		var corner: Vector2i = Vector2i(rng.randi_range(_core_min.x, _core_max.x + 1), rng.randi_range(_core_min.y, _core_max.y + 1))
		if absf(float(corner.x) * _cell_size_m) < _reserved_m and absf(float(corner.y) * _cell_size_m) < _reserved_m:
			continue
		_forests.append({KEY_FOREST_CORNER: corner, KEY_FOREST_RADIUS_M: radius_m})
	if not _has_outer_land():
		return
	# F-35: the forests of the land outside the square.
	var outer_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	outer_rng.seed = _seed_of("forests_outer")
	for _forest: int in range(_settings.outer_forest_count):
		var radius_m: float = lerpf(_settings.forest_min_radius_m, _settings.forest_max_radius_m, float(outer_rng.randi_range(0, PERMILLE)) / float(PERMILLE))
		var corner: Vector2i = Vector2i(outer_rng.randi_range(_min_cell.x, _max_cell.x + 1), outer_rng.randi_range(_min_cell.y, _max_cell.y + 1))
		if corner.x >= _core_min.x and corner.x <= _core_max.x + 1 and corner.y >= _core_min.y and corner.y <= _core_max.y + 1:
			continue
		_forests.append({KEY_FOREST_CORNER: corner, KEY_FOREST_RADIUS_M: radius_m})


## Share of the tiles of a cell that hold a tree because of the forests
## (percent; 0 = the cell is in no forest). Town cells are not asked.
func _forest_percent(cell: Vector2i) -> int:
	var best: int = 0
	var center: Vector2 = Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)
	var jitter: float = -1.0
	var widest: float = 1.0 + float(_settings.forest_edge_jitter_percent) / float(PERCENT_MAX)
	for forest: Dictionary in _forests:
		var radius_m: float = forest[KEY_FOREST_RADIUS_M]
		var distance_m: float = (center - Vector2(forest[KEY_FOREST_CORNER] as Vector2i)).length() * _cell_size_m
		if distance_m >= radius_m * widest:
			continue
		if jitter < 0.0:
			jitter = float(_cell_hash(cell) % JITTER_STEPS) / float(JITTER_STEPS - 1)
		# The edge of the forest in this cell: its radius, moved in or out.
		var edge_m: float = radius_m * (1.0 + (2.0 * jitter - 1.0) * float(_settings.forest_edge_jitter_percent) / float(PERCENT_MAX))
		if distance_m >= edge_m:
			continue
		best = maxi(best, _between(_settings.forest_center_tree_percent, _settings.forest_edge_tree_percent, clampi(int(distance_m * float(PERMILLE) / edge_m), 0, PERMILLE)))
	return best


## A number for a cell from the world seed, without a hash of text (it is
## asked for every cell near a forest). Whole numbers below 2^47 only.
func _cell_hash(cell: Vector2i) -> int:
	var value: int = ((cell.x + HASH_OFFSET) * HASH_PRIME_X + (cell.y + HASH_OFFSET) * HASH_PRIME_Z + world_seed % HASH_MODULUS) % HASH_MODULUS
	value = (value * HASH_MULTIPLIER + 1) % HASH_MODULUS
	return (value * HASH_MULTIPLIER + 1) % HASH_MODULUS


## Gives the buildings with a place of their own their cells: for every
## town a set number of each kind by the size of the town, on free blocks
## at the right depth of the town; for the cells beside the roads between
## towns one roll each. A cell a river runs through gets none.
func _build_landmarks() -> void:
	var kinds: Array[ProceduralBuildingArchetype] = _settings.landmark_archetypes(_version)
	if kinds.is_empty():
		return
	for town: Dictionary in _towns:
		var index: int = int(town[KEY_TOWN_INDEX])
		var corner: Vector2i = town[KEY_TOWN_CORNER]
		var radius_m: float = town[KEY_TOWN_RADIUS_M]
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = _seed_of("landmarks|%d" % index)
		var cells: Array[Vector2i] = []
		var depths: PackedInt32Array = []
		var reach: int = ceili(radius_m / _cell_size_m)
		for x: int in range(corner.x - reach, corner.x + reach):
			for z: int in range(corner.y - reach, corner.y + reach):
				var cell: Vector2i = Vector2i(x, z)
				# Towns never overlap: a cell in this town's disc is its cell.
				var distance_m: float = (Vector2(float(x) + 0.5, float(z) + 0.5) - Vector2(corner)).length() * _cell_size_m
				if distance_m > radius_m or x < _min_cell.x or z < _min_cell.y or x > _max_cell.x or z > _max_cell.y or _is_reserved(cell) or _landmarks.has(cell) or _cell_has_river(cell):
					continue
				cells.append(cell)
				depths.append(clampi(int(distance_m * float(PERMILLE) / radius_m), 0, PERMILLE))
		# Indices of the cells that are still free.
		var free: PackedInt32Array = []
		for at: int in range(cells.size()):
			free.append(at)
		for archetype: ProceduralBuildingArchetype in kinds:
			for _one: int in range(archetype.landmark_count(radius_m)):
				if free.is_empty():
					break
				# A few blind draws find a block at the right depth nearly
				# always; only then is every free block looked at.
				var chosen: int = -1
				for _attempt: int in range(LANDMARK_DRAWS):
					var drawn: int = rng.randi_range(0, free.size() - 1)
					if depths[free[drawn]] >= archetype.landmark_depth_min_permille and depths[free[drawn]] <= archetype.landmark_depth_max_permille:
						chosen = drawn
						break
				if chosen < 0:
					var wanted: PackedInt32Array = []
					for at: int in range(free.size()):
						if depths[free[at]] >= archetype.landmark_depth_min_permille and depths[free[at]] <= archetype.landmark_depth_max_permille:
							wanted.append(at)
					chosen = wanted[rng.randi_range(0, wanted.size() - 1)] if not wanted.is_empty() else rng.randi_range(0, free.size() - 1)
				_landmarks[cells[free[chosen]]] = archetype
				free[chosen] = free[free.size() - 1]
				free.resize(free.size() - 1)
	var roadside_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	roadside_rng.seed = _seed_of("roadside_landmarks")
	for cell: Vector2i in _roadside:
		# Every cell draws its number, whatever it then gets.
		var roll: int = roadside_rng.randi_range(1, PER_10000_MAX)
		if cell_kind(cell) != CellKind.ROADSIDE or _cell_has_river(cell):
			continue
		var reached: int = 0
		for archetype: ProceduralBuildingArchetype in kinds:
			if not archetype.is_roadside_landmark():
				continue
			reached += archetype.roadside_per_10000
			if roll <= reached:
				_landmarks[cell] = archetype
				break


## 0 at the centre of the town, 1000 at its edge.
func _depth_in_town(cell: Vector2i, town: Dictionary) -> int:
	var center: Vector2 = Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5)
	var distance_m: float = (center - Vector2(town[KEY_TOWN_CORNER] as Vector2i)).length() * _cell_size_m
	return clampi(int(distance_m * float(PERMILLE) / float(town[KEY_TOWN_RADIUS_M])), 0, PERMILLE)


## True when a river (water or bridge) lies in the cell, whether or not the
## cell is a legacy cell.
func _cell_has_river(cell: Vector2i) -> bool:
	return _rivers != null and _rivers.count() > 0 and _rivers.touches_cell(cell)


## True when a cell has rivers and trees at all: inside the map, outside
## the reserved square, and no legacy cell.
func _has_terrain(cell: Vector2i) -> bool:
	if _legacy.has(cell) or not is_usable() or cell.x < _min_cell.x or cell.y < _min_cell.y or cell.x > _max_cell.x or cell.y > _max_cell.y:
		return false
	return not _is_reserved(cell)


## The tile index (x + z * tiles per cell) of a tile of the street strip
## along one side of a cell: row "strip" from the border, tile "along".
func _strip_index(side: int, strip: int, along: int) -> int:
	match side:
		MapBuildingPlan.SIDE_HIGH_Z:
			return along + (_tiles_per_cell - 1 - strip) * _tiles_per_cell
		MapBuildingPlan.SIDE_LOW_X:
			return strip + along * _tiles_per_cell
		MapBuildingPlan.SIDE_HIGH_X:
			return _tiles_per_cell - 1 - strip + along * _tiles_per_cell
	return along + strip * _tiles_per_cell


func _has_road(cell: Vector2i, side: int) -> bool:
	var border: Vector3i = Vector3i(cell.x, cell.y, 0)
	match side:
		MapBuildingPlan.SIDE_HIGH_Z:
			border = Vector3i(cell.x, cell.y + 1, 0)
		MapBuildingPlan.SIDE_LOW_X:
			border = Vector3i(cell.x, cell.y, 1)
		MapBuildingPlan.SIDE_HIGH_X:
			border = Vector3i(cell.x + 1, cell.y, 1)
	if _road_borders.has(border):
		return true
	return cell_kind(cell) == CellKind.TOWN or cell_kind(cell + StructureGrid.SIDE_DIRECTIONS[side]) == CellKind.TOWN


# ------------------------------------------------------------ cells

## A block that holds a building with a place of its own (F-34): it takes
## one lot of the block's grid; the other lots get what the place gives
## otherwise (shops in a town, farm buildings beside a road).
func _plan_landmark(plan: ProceduralCellPlan, rng: RandomNumberGenerator, archetype: ProceduralBuildingArchetype) -> void:
	plan.landmark_archetype_id = archetype.archetype_id
	var lots: Array[Dictionary] = _lots(archetype.landmark_lot_grid)
	var main_lot: int = rng.randi_range(0, lots.size() - 1)
	var in_town: bool = plan.kind == CellKind.TOWN
	var lot_percent: int = _settings.farm_extra_building_percent
	if in_town:
		lot_percent = _between(_settings.town_center_lot_percent, _settings.town_edge_lot_percent, _depth_in_town(plan.cell, _towns[plan.town_index]))
	_build(plan, rng, archetype, lots[main_lot])
	for index: int in range(lots.size()):
		if index != main_lot and _roll_percent(rng) <= lot_percent:
			_add_building(plan, rng, ProceduralBuildingArchetype.Zone.COMMERCIAL if in_town else ProceduralBuildingArchetype.Zone.RURAL, lots[index])
	if in_town:
		for _zombie: int in range(_settings.town_zombies_per_cell_max):
			if _roll_percent(rng) <= _settings.town_zombie_percent:
				plan.zombie_positions.append(_street_position(plan.cell, rng))
	elif _roll_percent(rng) <= _settings.roadside_zombie_percent:
		plan.zombie_positions.append(_street_position(plan.cell, rng))


## The first zombies of a cell never stand in a river or on a bridge.
func _drop_zombies_on_river(plan: ProceduralCellPlan) -> void:
	var kept: PackedVector3Array = []
	var first: Vector2i = plan.cell * _tiles_per_cell
	for position: Vector3 in plan.zombie_positions:
		var local: Vector2i = tile_at(position) - first
		if plan.river[local.x + local.y * _tiles_per_cell] == ProceduralRivers.LAND:
			kept.append(position)
	plan.zombie_positions = kept


@warning_ignore("integer_division")
func _plan_town_block(plan: ProceduralCellPlan, rng: RandomNumberGenerator) -> void:
	var town: Dictionary = _towns[plan.town_index]
	var center: Vector2 = Vector2(float(plan.cell.x) + 0.5, float(plan.cell.y) + 0.5)
	var distance_m: float = (center - Vector2(town[KEY_TOWN_CORNER] as Vector2i)).length() * _cell_size_m
	# 0 at the centre, 1000 at the edge.
	var depth: int = clampi(int(distance_m * float(PERMILLE) / float(town[KEY_TOWN_RADIUS_M])), 0, PERMILLE)
	var built: bool = _roll_percent(rng) <= _between(_settings.town_center_block_percent, _settings.town_edge_block_percent, depth)
	var commercial: bool = _roll_percent(rng) <= _settings.commercial_block_percent and depth * PERCENT_MAX <= _settings.commercial_core_percent * PERMILLE
	var grids: Array[Vector2i] = COMMERCIAL_LOT_GRIDS if commercial else RESIDENTIAL_LOT_GRIDS
	var lot_grid: Vector2i = grids[rng.randi_range(0, grids.size() - 1)]
	var lot_percent: int = _between(_settings.town_center_lot_percent, _settings.town_edge_lot_percent, depth)
	var zone: int = ProceduralBuildingArchetype.Zone.COMMERCIAL if commercial else ProceduralBuildingArchetype.Zone.RESIDENTIAL
	if built:
		for lot: Dictionary in _lots(lot_grid):
			if _roll_percent(rng) <= lot_percent:
				_add_building(plan, rng, zone, lot)
	for _zombie: int in range(_settings.town_zombies_per_cell_max):
		if _roll_percent(rng) <= _settings.town_zombie_percent:
			plan.zombie_positions.append(_street_position(plan.cell, rng))


## A town block of generator version 3 (F-35): what its district gives.
func _plan_district_block(plan: ProceduralCellPlan, rng: RandomNumberGenerator) -> void:
	var town: Dictionary = _towns[plan.town_index]
	var depth: int = _depth_in_town(plan.cell, town)
	var zone: int = ProceduralBuildingArchetype.Zone.DETACHED
	var grids: Array[Vector2i] = DETACHED_LOT_GRIDS
	var dense: bool = false
	match plan.district:
		District.CENTER:
			if _roll_percent(rng) <= _settings.commercial_block_percent:
				zone = ProceduralBuildingArchetype.Zone.COMMERCIAL
				grids = COMMERCIAL_LOT_GRIDS
			elif float(town[KEY_TOWN_RADIUS_M]) >= _settings.district_min_town_radius_m:
				dense = true
				zone = ProceduralBuildingArchetype.Zone.VILLA
				grids = VILLA_LOT_GRIDS
				if _roll_percent(rng) <= _settings.apartment_block_percent:
					zone = ProceduralBuildingArchetype.Zone.APARTMENT
					grids = APARTMENT_LOT_GRIDS
		District.VILLA:
			dense = true
			zone = ProceduralBuildingArchetype.Zone.VILLA
			grids = VILLA_LOT_GRIDS
		District.INDUSTRIAL:
			zone = ProceduralBuildingArchetype.Zone.INDUSTRIAL
			grids = COMMERCIAL_LOT_GRIDS
		District.TRAILER:
			if _roll_percent(rng) <= _settings.dense_block_percent:
				_plan_trailer_park(plan, rng)
			_add_town_zombies(plan, rng)
			return
	var block_percent: int = _settings.dense_block_percent if dense else _between(_settings.town_center_block_percent, _settings.town_edge_block_percent, depth)
	var lot_percent: int = _settings.dense_lot_percent if dense else _between(_settings.town_center_lot_percent, _settings.town_edge_lot_percent, depth)
	var lot_grid: Vector2i = grids[rng.randi_range(0, grids.size() - 1)]
	if _roll_percent(rng) <= block_percent:
		for lot: Dictionary in _lots(lot_grid):
			if plan.edge_pieces >= _settings.max_edge_pieces_per_cell:
				break
			if _roll_percent(rng) > lot_percent:
				continue
			if dense:
				lot[LOT_MARGIN] = _settings.dense_yard_margin_tiles
			if zone == ProceduralBuildingArchetype.Zone.DETACHED:
				_plan_house_lot(plan, rng, lot)
			else:
				_add_building(plan, rng, zone, lot)
	_add_town_zombies(plan, rng)


func _add_town_zombies(plan: ProceduralCellPlan, rng: RandomNumberGenerator) -> void:
	for _zombie: int in range(_settings.town_zombies_per_cell_max):
		if _roll_percent(rng) <= _settings.town_zombie_percent:
			plan.zombie_positions.append(_street_position(plan.cell, rng))


## A lot of single houses: a house, and on a lot that is long enough maybe
## a garage or a shed on a strip at one end of it.
func _plan_house_lot(plan: ProceduralCellPlan, rng: RandomNumberGenerator, lot: Dictionary) -> void:
	var rect: Rect2i = lot["rect"]
	var along_x: bool = rect.size.x >= rect.size.y
	var long_side: int = maxi(rect.size.x, rect.size.y)
	if long_side < OUTBUILDING_LOT_FROM or _roll_percent(rng) > _settings.outbuilding_percent:
		_add_building(plan, rng, ProceduralBuildingArchetype.Zone.DETACHED, lot)
		return
	var at_low_end: bool = rng.randi_range(0, 1) == 0
	var strip: Vector2i = Vector2i(OUTBUILDING_STRIP_TILES, 0) if along_x else Vector2i(0, OUTBUILDING_STRIP_TILES)
	var strip_rect: Rect2i = Rect2i(rect.position if at_low_end else rect.end - strip - (Vector2i(0, rect.size.y) if along_x else Vector2i(rect.size.x, 0)), Vector2i(OUTBUILDING_STRIP_TILES, rect.size.y) if along_x else Vector2i(rect.size.x, OUTBUILDING_STRIP_TILES))
	var house_rect: Rect2i = Rect2i(rect.position + (strip if at_low_end else Vector2i.ZERO), rect.size - strip)
	_add_building(plan, rng, ProceduralBuildingArchetype.Zone.DETACHED, {"rect": house_rect, "sides": lot["sides"]})
	_add_building(plan, rng, ProceduralBuildingArchetype.Zone.OUTBUILDING, {"rect": strip_rect, "sides": lot["sides"], LOT_MARGIN: OUTBUILDING_MARGIN_TILES})


## A trailer park (F-35): a lane through the middle of the block, a row of
## places on each side of it, a trailer across most places: single-wide
## ones close together, here and there a double-wide one.
@warning_ignore("integer_division")
func _plan_trailer_park(plan: ProceduralCellPlan, rng: RandomNumberGenerator) -> void:
	var inner: int = _tiles_per_cell - 2 * _road_tiles
	var row_depth: int = (inner - TRAILER_LANE_TILES) / 2
	var lane_along_x: bool = rng.randi_range(0, 1) == 0
	var margin: int = _settings.dense_yard_margin_tiles
	var no_sides: Array[int] = []
	for row: int in range(2):
		var across: int = _road_tiles + (0 if row == 0 else inner - row_depth)
		var at: int = 0
		while at + TRAILER_SINGLE_PLACE_TILES <= inner and plan.edge_pieces < _settings.max_edge_pieces_per_cell:
			var double: bool = _roll_percent(rng) <= _settings.trailer_double_percent and at + TRAILER_DOUBLE_PLACE_TILES <= inner
			var width: int = TRAILER_DOUBLE_PLACE_TILES if double else TRAILER_SINGLE_PLACE_TILES
			if _roll_percent(rng) <= _settings.trailer_lot_percent:
				var rect: Rect2i = Rect2i(_road_tiles + at, across, width, row_depth) if lane_along_x else Rect2i(across, _road_tiles + at, row_depth, width)
				var lot: Dictionary = {"rect": rect, "sides": no_sides, LOT_MARGIN: margin}
				if double:
					lot[LOT_SHORT_MIN] = TRAILER_SINGLE_MAX_SHORT + 1
				else:
					lot[LOT_SHORT_MAX] = TRAILER_SINGLE_MAX_SHORT
				_add_building(plan, rng, ProceduralBuildingArchetype.Zone.TRAILER, lot)
			at += width


func _plan_farm(plan: ProceduralCellPlan, rng: RandomNumberGenerator) -> void:
	var built: bool = _roll_percent(rng) <= _settings.roadside_farm_percent
	var lots: Array[Dictionary] = _lots(FARM_LOT_GRID)
	var main_lot: int = rng.randi_range(0, lots.size() - 1)
	if built:
		for index: int in range(lots.size()):
			var extra: bool = _roll_percent(rng) <= _settings.farm_extra_building_percent
			if index == main_lot or extra:
				_add_building(plan, rng, ProceduralBuildingArchetype.Zone.RURAL, lots[index])
	if _roll_percent(rng) <= _settings.roadside_zombie_percent:
		plan.zombie_positions.append(_street_position(plan.cell, rng))


func _plan_wild(plan: ProceduralCellPlan, rng: RandomNumberGenerator) -> void:
	if plan.generator_version >= FIRST_DISTRICT_VERSION and _forest_percent(plan.cell) > 0:
		# F-35: a cabin in the forest.
		if rng.randi_range(1, PER_10000_MAX) <= _settings.forest_cabin_per_10000:
			_add_building(plan, rng, ProceduralBuildingArchetype.Zone.CABIN, _lots(LONE_LOT_GRID)[0])
	elif rng.randi_range(1, PER_10000_MAX) <= _settings.wild_building_per_10000:
		_add_building(plan, rng, ProceduralBuildingArchetype.Zone.RURAL, _lots(LONE_LOT_GRID)[0])
	if rng.randi_range(1, PER_10000_MAX) <= _settings.wild_zombie_per_10000:
		plan.zombie_positions.append(_street_position(plan.cell, rng))


## The lots of a block cut into `lot_grid` columns and rows:
## {rect: Rect2i in tiles of the cell, sides: the outer sides (edge
## rotations) of the lot that face a street}.
@warning_ignore("integer_division")
func _lots(lot_grid: Vector2i) -> Array[Dictionary]:
	var lots: Array[Dictionary] = []
	var inner: int = _tiles_per_cell - 2 * _road_tiles
	for column: int in range(lot_grid.x):
		for row: int in range(lot_grid.y):
			var low: Vector2i = Vector2i(_road_tiles + inner * column / lot_grid.x, _road_tiles + inner * row / lot_grid.y)
			var high: Vector2i = Vector2i(_road_tiles + inner * (column + 1) / lot_grid.x, _road_tiles + inner * (row + 1) / lot_grid.y)
			var sides: Array[int] = []
			if row == 0:
				sides.append(MapBuildingPlan.SIDE_LOW_Z)
			if column == lot_grid.x - 1:
				sides.append(MapBuildingPlan.SIDE_HIGH_X)
			if row == lot_grid.y - 1:
				sides.append(MapBuildingPlan.SIDE_HIGH_Z)
			if column == 0:
				sides.append(MapBuildingPlan.SIDE_LOW_X)
			lots.append({"rect": Rect2i(low, high - low), "sides": sides})
	return lots


## Puts one building of `zone` into a lot, when an archetype fits it.
func _add_building(plan: ProceduralCellPlan, rng: RandomNumberGenerator, zone: int, lot: Dictionary) -> void:
	var rect: Rect2i = lot["rect"]
	var margin: int = int(lot.get(LOT_MARGIN, _settings.yard_margin_tiles))
	var room: Vector2i = rect.size - Vector2i(2 * margin, 2 * margin)
	var fitting: Array[ProceduralBuildingArchetype] = []
	var total_weight: int = 0
	for archetype: ProceduralBuildingArchetype in _pool(zone, plan.generator_version):
		if lot.has(LOT_SHORT_MIN) and archetype.min_size_tiles.y < int(lot[LOT_SHORT_MIN]):
			continue
		if lot.has(LOT_SHORT_MAX) and archetype.min_size_tiles.y > int(lot[LOT_SHORT_MAX]):
			continue
		if _fits(archetype, room, true) or _fits(archetype, room, false):
			fitting.append(archetype)
			total_weight += archetype.weight
	if fitting.is_empty():
		return
	var pick: int = rng.randi_range(1, total_weight)
	var chosen: ProceduralBuildingArchetype = fitting[0]
	for archetype: ProceduralBuildingArchetype in fitting:
		pick -= archetype.weight
		if pick <= 0:
			chosen = archetype
			break
	_build(plan, rng, chosen, lot)


## The archetypes of a zone a generator version draws from (kept: a block
## asks for them once per lot).
func _pool(zone: int, generator_version: int) -> Array[ProceduralBuildingArchetype]:
	var key: Vector2i = Vector2i(zone, generator_version)
	if not _pools.has(key):
		_pools[key] = _settings.archetypes_of(zone, generator_version)
	return _pools[key]


## Puts one building of the archetype `chosen` into a lot (nothing when it
## does not fit, or when it would touch a river).
func _build(plan: ProceduralCellPlan, rng: RandomNumberGenerator, chosen: ProceduralBuildingArchetype, lot: Dictionary) -> void:
	var rect: Rect2i = lot["rect"]
	var margin: int = int(lot.get(LOT_MARGIN, _settings.yard_margin_tiles))
	var room: Vector2i = rect.size - Vector2i(2 * margin, 2 * margin)
	if not _fits(chosen, room, true) and not _fits(chosen, room, false):
		return
	var along_x: bool = _fits(chosen, room, true)
	if along_x and _fits(chosen, room, false):
		along_x = rng.randi_range(0, 1) == 0
	var long_room: int = room.x if along_x else room.y
	var short_room: int = room.y if along_x else room.x
	var long_side: int = rng.randi_range(chosen.min_size_tiles.x, mini(chosen.max_size_tiles.x, long_room))
	var short_side: int = rng.randi_range(chosen.min_size_tiles.y, mini(chosen.max_size_tiles.y, short_room))
	var size: Vector2i = Vector2i(long_side, short_side) if along_x else Vector2i(short_side, long_side)
	var local: Vector2i = rect.position + Vector2i(margin + rng.randi_range(0, room.x - size.x), margin + rng.randi_range(0, room.y - size.y))
	if not plan.river.is_empty() and _touches_river(plan.river, Rect2i(local, size).grow(1)):
		return
	var lot_sides: Array[int] = lot["sides"]
	var building: ProceduralBuilding = _make_building(plan.cell, building_id_of(plan.cell, plan.buildings.size()), rng, chosen, plan.cell * _tiles_per_cell + local, size, along_x, lot_sides)
	plan.buildings.append(building)
	plan.edge_pieces += 2 * (size.x + size.y) + building.interior_pieces.size()


## One building of the archetype `chosen` whose place is decided: its first
## tile (a tile of the world), its size and which axis its long side lies
## on. `sides`: the outer sides (edge rotations) that face a street. Draws
## the door, the rooms and the containers from `rng`.
func _make_building(cell: Vector2i, building_id: String, rng: RandomNumberGenerator, chosen: ProceduralBuildingArchetype, origin_tile: Vector2i, size: Vector2i, along_x: bool, lot_sides: Array[int]) -> ProceduralBuilding:
	var sides: Array[int] = lot_sides
	if chosen.layout == ProceduralBuildingArchetype.Layout.MARKET or chosen.layout == ProceduralBuildingArchetype.Layout.BAYS or chosen.door_on_long_side:
		# Its front is a long side, when the lot has a street on one.
		var fronts: Array[int] = []
		for side: int in sides:
			if (side == MapBuildingPlan.SIDE_LOW_Z or side == MapBuildingPlan.SIDE_HIGH_Z) == along_x:
				fronts.append(side)
		if not fronts.is_empty():
			sides = fronts
		elif chosen.door_on_long_side:
			sides = []
			sides.append(MapBuildingPlan.SIDE_LOW_Z if along_x else MapBuildingPlan.SIDE_HIGH_X)
			sides.append(MapBuildingPlan.SIDE_HIGH_Z if along_x else MapBuildingPlan.SIDE_LOW_X)
	var definition: MapBuildingDefinition = MapBuildingDefinition.new()
	definition.building_id = building_id
	definition.building_type = chosen.building_type
	definition.origin_tile = origin_tile
	definition.size_tiles = size
	definition.floor_definition_id = chosen.floor_definition_id
	definition.wall_definition_id = chosen.wall_definition_id
	definition.door_definition_id = chosen.door_definition_id
	if chosen.shape != ProceduralBuildingArchetype.Shape.RECTANGLE:
		definition.cut_rects = ProceduralHouseLayout.cut_rects(rng, chosen.shape, size, along_x)
	definition.door_side = sides[rng.randi_range(0, sides.size() - 1)] if not sides.is_empty() else rng.randi_range(0, StructureGrid.ROTATION_COUNT - 1)
	# Not in a corner: the door of a side of 3 or more tiles keeps a wall on
	# both sides of it.
	definition.door_offset = rng.randi_range(1, definition.door_side_length() - 2)
	if not definition.cut_rects.is_empty():
		# On a tile of the footprint.
		var offsets: PackedInt32Array = ProceduralHouseLayout.door_offsets(definition, definition.door_side)
		if not offsets.is_empty():
			definition.door_offset = offsets[rng.randi_range(0, offsets.size() - 1)]
	definition.loot_table_id = chosen.loot_table_id
	var building: ProceduralBuilding = ProceduralBuilding.new()
	building.cell = cell
	building.archetype_id = chosen.archetype_id
	building.definition = definition
	if chosen.layout == ProceduralBuildingArchetype.Layout.ROOMS:
		building.interior_pieces = _interior(rng, chosen, definition, along_x)
		definition.containers = _containers(rng, chosen, definition)
	elif chosen.layout == ProceduralBuildingArchetype.Layout.HOUSE or chosen.layout == ProceduralBuildingArchetype.Layout.UNITS:
		var house: ProceduralHouseLayout = ProceduralHouseLayout.make_house(rng, chosen, definition) if chosen.layout == ProceduralBuildingArchetype.Layout.HOUSE else ProceduralHouseLayout.make_units(rng, chosen, definition, along_x)
		building.interior_pieces = house.interior
		building.extra_doors = house.extra_doors
		definition.containers = _house_containers(rng, chosen, definition, house.extra_doors)
	else:
		var layout: ProceduralBuildingLayout = ProceduralBuildingLayout.make(rng, chosen, definition, along_x)
		building.interior_pieces = layout.interior
		building.extra_doors = layout.extra_doors
		definition.containers = _layout_containers(rng, chosen, definition, layout)
	return building


## The containers of a home of ProceduralHouseLayout: on tiles of the
## footprint along its outer wall, never on the tile behind an outer door.
func _house_containers(rng: RandomNumberGenerator, archetype: ProceduralBuildingArchetype, definition: MapBuildingDefinition, outer_doors: Array[Dictionary]) -> Array[MapContainerPlacement]:
	var placements: Array[MapContainerPlacement] = []
	var count: int = rng.randi_range(archetype.min_containers, archetype.max_containers)
	if count <= 0 or archetype.container_definition_ids.is_empty():
		return placements
	var used: Dictionary[Vector2i, bool] = {}
	used[(MapBuildingPlan.door_piece(definition)[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile] = true
	for door: Dictionary in outer_doors:
		used[(door[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile] = true
	var free: Array[Vector2i] = []
	var plain: bool = definition.cut_rects.is_empty()
	var last: Vector2i = definition.size_tiles - Vector2i.ONE
	for x: int in range(definition.size_tiles.x):
		for z: int in range(definition.size_tiles.y):
			if plain and x != 0 and z != 0 and x != last.x and z != last.y:
				continue
			if (plain or definition.is_wall_tile(Vector2i(x, z))) and not used.has(Vector2i(x, z)):
				free.append(Vector2i(x, z))
	for _container: int in range(mini(count, free.size())):
		var at: int = rng.randi_range(0, free.size() - 1)
		placements.append(_container_at(rng, archetype, free[at], ""))
		free.remove_at(at)
	return placements


## True when a rectangle of tiles of a cell (it may reach beyond the cell)
## holds a river or bridge tile of the cell.
func _touches_river(mask: PackedByteArray, rect: Rect2i) -> bool:
	for x: int in range(maxi(rect.position.x, 0), mini(rect.end.x, _tiles_per_cell)):
		for z: int in range(maxi(rect.position.y, 0), mini(rect.end.y, _tiles_per_cell)):
			if mask[x + z * _tiles_per_cell] != ProceduralRivers.LAND:
				return true
	return false


## The containers of a building with a layout of its own (F-34): the first
## `special_containers` in its locked-away room with the special loot
## table, the others evenly along its rows of shelves, or (without shelves)
## on tiles along the outer wall. Never on the tile behind an outer door.
@warning_ignore("integer_division")
func _layout_containers(rng: RandomNumberGenerator, archetype: ProceduralBuildingArchetype, definition: MapBuildingDefinition, layout: ProceduralBuildingLayout) -> Array[MapContainerPlacement]:
	var placements: Array[MapContainerPlacement] = []
	var count: int = rng.randi_range(archetype.min_containers, archetype.max_containers)
	if count <= 0 or archetype.container_definition_ids.is_empty():
		return placements
	var used: Dictionary[Vector2i, bool] = {}
	used[(MapBuildingPlan.door_piece(definition)[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile] = true
	for door: Dictionary in layout.extra_doors:
		used[(door[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile] = true
	var secure: Array[Vector2i] = []
	for offset: Vector2i in layout.secure_offsets:
		if not used.has(offset):
			secure.append(offset)
	for _special: int in range(mini(archetype.special_containers, mini(count, secure.size()))):
		var at: int = rng.randi_range(0, secure.size() - 1)
		placements.append(_container_at(rng, archetype, secure[at], archetype.special_loot_table_id))
		used[secure[at]] = true
		secure.remove_at(at)
	var shelves: Array[Vector2i] = []
	for offset: Vector2i in layout.shelf_offsets:
		if not used.has(offset):
			shelves.append(offset)
	var rest: int = count - placements.size()
	if not shelves.is_empty():
		rest = mini(rest, shelves.size())
		if rest > 0:
			var stride: int = maxi(shelves.size() / rest, 1)
			var start: int = rng.randi_range(0, stride - 1)
			for index: int in range(rest):
				placements.append(_container_at(rng, archetype, shelves[start + index * stride], ""))
		return placements
	var free: Array[Vector2i] = []
	for x: int in range(definition.size_tiles.x):
		for z: int in range(definition.size_tiles.y):
			var offset: Vector2i = Vector2i(x, z)
			if (x == 0 or z == 0 or x == definition.size_tiles.x - 1 or z == definition.size_tiles.y - 1) and not used.has(offset):
				free.append(offset)
	for _container: int in range(mini(rest, free.size())):
		var at: int = rng.randi_range(0, free.size() - 1)
		placements.append(_container_at(rng, archetype, free[at], ""))
		free.remove_at(at)
	return placements


func _container_at(rng: RandomNumberGenerator, archetype: ProceduralBuildingArchetype, offset: Vector2i, loot_table_id: String) -> MapContainerPlacement:
	var placement: MapContainerPlacement = MapContainerPlacement.new()
	placement.definition_id = archetype.container_definition_ids[rng.randi_range(0, archetype.container_definition_ids.size() - 1)]
	placement.tile_offset = offset
	placement.loot_table_id = loot_table_id
	return placement


func _fits(archetype: ProceduralBuildingArchetype, room: Vector2i, along_x: bool) -> bool:
	var long_room: int = room.x if along_x else room.y
	var short_room: int = room.y if along_x else room.x
	return archetype.min_size_tiles.x <= long_room and archetype.min_size_tiles.y <= short_room


## Interior walls across the long side, each with one door.
@warning_ignore("integer_division")
func _interior(rng: RandomNumberGenerator, archetype: ProceduralBuildingArchetype, definition: MapBuildingDefinition, along_x: bool) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	var long_side: int = definition.size_tiles.x if along_x else definition.size_tiles.y
	var short_side: int = definition.size_tiles.y if along_x else definition.size_tiles.x
	if archetype.room_span_tiles <= 0:
		return pieces
	var partitions: int = clampi(long_side / archetype.room_span_tiles - 1, 0, archetype.max_partitions)
	for index: int in range(1, partitions + 1):
		var at: int = long_side * index / (partitions + 1)
		var door_at: int = rng.randi_range(0, short_side - 1)
		for across: int in range(short_side):
			var definition_id: String = definition.door_definition_id if across == door_at else definition.wall_definition_id
			var tile: Vector2i = definition.origin_tile + (Vector2i(at, across) if along_x else Vector2i(across, at))
			pieces.append({MapBuildingPlan.KEY_DEFINITION_ID: definition_id, MapBuildingPlan.KEY_TILE: tile, MapBuildingPlan.KEY_ROTATION: MapBuildingPlan.SIDE_LOW_X if along_x else MapBuildingPlan.SIDE_LOW_Z})
	return pieces


## Containers on tiles along the outer wall, never on the tile behind the
## outer door.
func _containers(rng: RandomNumberGenerator, archetype: ProceduralBuildingArchetype, definition: MapBuildingDefinition) -> Array[MapContainerPlacement]:
	var placements: Array[MapContainerPlacement] = []
	var count: int = rng.randi_range(archetype.min_containers, archetype.max_containers)
	if count <= 0 or archetype.container_definition_ids.is_empty():
		return placements
	var door_tile: Vector2i = (MapBuildingPlan.door_piece(definition)[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile
	var free: Array[Vector2i] = []
	for x: int in range(definition.size_tiles.x):
		for z: int in range(definition.size_tiles.y):
			var offset: Vector2i = Vector2i(x, z)
			if (x == 0 or z == 0 or x == definition.size_tiles.x - 1 or z == definition.size_tiles.y - 1) and offset != door_tile:
				free.append(offset)
	for _container: int in range(mini(count, free.size())):
		var placement: MapContainerPlacement = MapContainerPlacement.new()
		placement.definition_id = archetype.container_definition_ids[rng.randi_range(0, archetype.container_definition_ids.size() - 1)]
		var at: int = rng.randi_range(0, free.size() - 1)
		placement.tile_offset = free[at]
		free.remove_at(at)
		placements.append(placement)
	return placements


## A place in the street strip along one border of the cell (the centre of
## a tile no building can stand on).
func _street_position(cell: Vector2i, rng: RandomNumberGenerator) -> Vector3:
	var side: int = rng.randi_range(0, StructureGrid.ROTATION_COUNT - 1)
	var along: int = rng.randi_range(0, _tiles_per_cell - 1)
	var strip: int = mini(1, maxi(_road_tiles - 1, 0))
	var local: Vector2i = Vector2i(along, strip)
	match side:
		MapBuildingPlan.SIDE_HIGH_X:
			local = Vector2i(_tiles_per_cell - 1 - strip, along)
		MapBuildingPlan.SIDE_HIGH_Z:
			local = Vector2i(along, _tiles_per_cell - 1 - strip)
		MapBuildingPlan.SIDE_LOW_X:
			local = Vector2i(strip, along)
	var tile: Vector2i = cell * _tiles_per_cell + local
	return Vector3((float(tile.x) + 0.5) * _module_m, 0.0, (float(tile.y) + 0.5) * _module_m)


# ------------------------------------------------------------ numbers

## A seed for one part of the map: a hash of the layout seed version, the
## world seed and a label. Always the same for the same input.
func _seed_of(label: String) -> int:
	return ("f33|%d|%d|%s" % [LAYOUT_SEED_VERSION, world_seed, label]).sha256_text().substr(0, SEED_HEX_DIGITS).hex_to_int()


static func _roll_percent(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(1, PERCENT_MAX)


## `at_center` at depth 0, `at_edge` at depth 1000, evenly in between
## (whole numbers only).
@warning_ignore("integer_division")
static func _between(at_center: int, at_edge: int, depth: int) -> int:
	return at_center + (at_edge - at_center) * depth / PERMILLE


static func _coordinate_label(value: int) -> String:
	return ("n%d" % -value) if value < 0 else ("p%d" % value)


## The number a coordinate label names, or null.
static func _coordinate_of(label: String) -> Variant:
	if label.length() < 2 or not label.substr(1).is_valid_int() or label.substr(1).to_int() < 0:
		return null
	if label[0] == "n":
		return -label.substr(1).to_int()
	return label.substr(1).to_int() if label[0] == "p" else null
