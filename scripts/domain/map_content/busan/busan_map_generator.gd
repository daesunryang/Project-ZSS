class_name BusanMapGenerator
extends ProceduralMapGenerator
## The real Busan map (busan-phase0, notes/busan-phase0.md §3; plan §3.9
## E1): the same questions ProceduralMapGenerator answers, answered from
## baked region packs (BusanRegionSet) instead of a layout made from the
## seed. Everything that reads a ProceduralMapGenerator (NPC homes,
## scavenging, zombies, the client's terrain) keeps its type; only the two
## places that make a generator (ProceduralMapService.generator(),
## ClientTerrain) choose this class for a Busan world.
##
## What comes from the packs, the same for every world: which cells can be
## walked in, their streets, water, heights, real buildings (rectangle,
## kind, storeys) and the lots between them. What comes from the world
## seed: the rooms, doors and containers of every building, which building
## stands on a lot, where the first zombies stand, the trees, shop names.
##
## Cells are global (cx, cz). A cell of a region in use is a town cell
## (CellKind.TOWN, town_of = index of its region); every other cell is
## empty (CellKind.WILD, nothing placed, no zombies), whether it is in the
## backdrop margin of a pack or in no pack at all. The edge of the baked
## area cannot be crossed (BusanCellTerrain); it opens where a region that
## is added later continues the map.
##
## Buildings keep the id format of the generated map ("gen_<cx>_<cz>_<n>").
## The cell of a building's first tile owns it: its real buildings come
## first (pack order), then the buildings generated on its lots. A real
## building can cross cell borders: plan_cell() lists it in its owner cell
## only, and every cell it has structure slots in places its own part
## (BusanCellPlan.placed, BusanBuildingPart).
##
## A real building is left out when it is not wholly inside the walkable
## cells of its own region with a tile to spare, when water lies within one
## tile of it, or when no archetype gives it rooms that can all be walked
## to. Leaving one out never depends on another region, so adding a region
## changes no cell that was there.
##
## How far people get into a building (BusanBuildingAccess, docs/15 §35
## BSN-11, BSN-15..19): a tall real building is either closed at the
## entrance (its outer doors are blocked doors, it has no rooms and no
## containers) or it has a stair tile closed off by a pile of furniture.
## Decided from the pack and BusanMapSettings alone. access_of(),
## is_entrance_blocked(), enterable_levels_of() and levels_of() answer for
## one building.
##
## Heights ("H1", shown only): see BusanCellTerrain. The ground under a
## building is level: every tile corner of its footprint gets the height of
## the ground at its first outer door.
##
## Not answered from packs: rivers() is null (water is in the tiles),
## forests(), roads() and landmark_cells() are empty, same_bank() is always
## true, there are no legacy cells. version() stays GENERATOR_VERSION: it
## names the archetypes this build knows.

## The generator version of the plan of a Busan cell (the cell record of
## ProceduralMapService keeps it): CELL_VERSION_BASE + the content version
## of the cell's region. Procedural versions are 1 ..
## ProceduralMapGenerator.GENERATOR_VERSION, far below it, so a record can
## never be taken for one of the other map.
const CELL_VERSION_BASE: int = 1000000
## Tiles around a cell that are looked at for its border edges.
const RING: int = 1
## A real building keeps this many tiles to the edge of its region.
const REGION_INSET_TILES: int = 1
## Bits of a tile's class while the edges of a cell are worked out.
const CLASS_WAY: int = 1
const CLASS_WATER: int = 2
const CLASS_PAD: int = 4
const CLASS_WALKABLE: int = 8
const CORNERS_PER_TILE: int = 4
const NEIGHBOURHOOD: int = 3
## Entries of a row of _owned.
const OWNED_BUILDINGS: int = 0
const OWNED_INDICES: int = 1

var _busan: BusanMapSettings
var _regions: BusanRegionSet
var _names: BusanNames = null
var _plans: Dictionary[Vector2i, BusanCellPlan] = {}
var _terrains: Dictionary[Vector2i, BusanCellTerrain] = {}
## owner cell -> [its real buildings (Array[ProceduralBuilding]), their
## pack indices (PackedInt32Array)].
var _owned: Dictionary[Vector2i, Array] = {}
## building id -> storeys of a real building, as its pack gives them.
var _real_levels: Dictionary[String, int] = {}
## building id -> how far people get into a real building.
var _access: Dictionary[String, BusanBuildingAccess] = {}
## CLASS_WAY and CLASS_WATER of every tile byte.
var _class_table: PackedByteArray = []


func _init(settings: ProceduralMapSettings, busan_settings: BusanMapSettings, regions: BusanRegionSet, seed_value: int, cell_size_m: float, bounds_min_m: Vector2, bounds_max_m: Vector2, world_half_extent_m: float, grid_module_m: float) -> void:
	super(settings, seed_value, cell_size_m, bounds_min_m, bounds_max_m, world_half_extent_m, grid_module_m)
	_busan = busan_settings if busan_settings != null else BusanMapSettings.new()
	_regions = regions
	_class_table.resize(BusanMapPack.FLAG_RESERVED * 2)
	for value: int in range(_class_table.size()):
		_class_table[value] = _class_of(value)


func _lays_out_procedural_map() -> bool:
	return false


# ------------------------------------------------------------ what is new here

func map_id() -> String:
	return BusanMapSettings.MAP_ID_BUSAN


func regions() -> BusanRegionSet:
	return _regions


func busan_settings() -> BusanMapSettings:
	return _busan


## True when people walk in the cell: a cell of a region in use, inside the
## world.
func is_walkable_cell(cell: Vector2i) -> bool:
	return _in_bounds(cell) and _regions != null and _regions.region_of_cell(cell) >= 0


## Index of the region (BusanRegionSet.packs) a cell can be walked in, -1.
func region_of(cell: Vector2i) -> int:
	return _regions.region_of_cell(cell) if is_walkable_cell(cell) else -1


## Where a new character starts: the middle of the first spawn tile of the
## first region.
func spawn_position() -> Vector3:
	var tile: Vector2i = _regions.first_spawn_tile()
	return Vector3((float(tile.x) + 0.5) * _module_m, 0.0, (float(tile.y) + 0.5) * _module_m)


## The height of the ground at a world position, metres (0.0 outside the
## baked area). Shown only: the server's rules are flat.
func height_at(position: Vector3) -> float:
	if not is_usable():
		return 0.0
	var tile: Vector2i = tile_at(position)
	var cell: Vector2i = _cell_of_tile(tile)
	var terrain: BusanCellTerrain = terrain_of(cell) as BusanCellTerrain
	return terrain.height_m_at(Vector2(position.x / _module_m - float(cell.x * _tiles_per_cell), position.z / _module_m - float(cell.y * _tiles_per_cell)))


## The surveyed height of a tile corner of the world, metres, without the
## levelling under buildings, and whether any pack has a height there:
## Vector2(height, 1.0), or Vector2(0.0, 0.0) outside what was baked. Shown
## only (the far ground of BusanTerrainVisuals). No cell is worked out.
@warning_ignore("integer_division")
func surveyed_height_at_corner(corner: Vector2i) -> Vector2:
	if not is_usable():
		return Vector2.ZERO
	var chosen: int = -1
	for dz: int in range(-1, 1):
		for dx: int in range(-1, 1):
			chosen = _first_region(chosen, _height_source(_cell_of_tile(corner + Vector2i(dx, dz))))
	if chosen < 0:
		return Vector2.ZERO
	return Vector2(float(_regions.packs[chosen].height_cm_at(corner) * _busan.height_scale_permille / PERMILLE) / BusanCellTerrain.CM_PER_M, 1.0)


## The height of a tile of the world (the mean of its corners), metres.
func tile_height_m(tile: Vector2i) -> float:
	if not is_usable():
		return 0.0
	var cell: Vector2i = _cell_of_tile(tile)
	return (terrain_of(cell) as BusanCellTerrain).tile_height_m(tile - cell * _tiles_per_cell)


## The surface class (BusanMapPack.SURFACE_*) of a tile of the world.
func surface_at(tile: Vector2i) -> int:
	if not is_usable():
		return BusanMapPack.SURFACE_GROUND
	var cell: Vector2i = _cell_of_tile(tile)
	var tiles: PackedByteArray = _tile_bytes(cell)
	if tiles.is_empty():
		return BusanMapPack.SURFACE_GROUND
	var local: Vector2i = tile - cell * _tiles_per_cell
	return BusanMapPack.surface_of(tiles[local.x + local.y * _tiles_per_cell])


## The shop sign of a building: "" for a home, an invented name for a
## building of BusanMapSettings.sign_building_types (BusanNames).
func sign_of(building: ProceduralBuilding) -> String:
	if building == null or building.definition == null or not _busan.sign_building_types.has(building.definition.building_type):
		return ""
	if _names == null:
		_names = BusanNames.new(BusanNameTable.load_or_default())
	return _names.sign_of(world_seed, building.building_id(), building.definition.building_type, _busan.chain_sign_percent)


## The name table signs are made from (tests give their own).
func set_name_table(table: BusanNameTable) -> void:
	_names = BusanNames.new(table)


## True for a building the pack names (not one generated on a lot).
func is_real_building(building: ProceduralBuilding) -> bool:
	if building == null:
		return false
	if not _real_levels.has(building.building_id()):
		building_by_id(building.building_id())
	return _real_levels.has(building.building_id())


## The storeys of a building (shown only; the server builds one): what the
## pack says for a real building, otherwise a number drawn from the world
## seed and its id (BusanMapSettings: low and tall building types).
func levels_of(building: ProceduralBuilding) -> int:
	if building == null or building.definition == null:
		return 1
	if is_real_building(building) and _real_levels[building.building_id()] > 0:
		return _real_levels[building.building_id()]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_of("busan|levels|%s" % building.building_id())
	if _busan.low_building_types.has(building.definition.building_type):
		return rng.randi_range(_busan.low_levels_min, _busan.low_levels_max)
	return rng.randi_range(_busan.tall_levels_min, _busan.tall_levels_max)


## How far people get into a building (never null): the rule of
## BusanBuildingAccess for a real building, "open" for a building generated
## on a lot. `shown_levels` is levels_of().
func access_of(building: ProceduralBuilding) -> BusanBuildingAccess:
	if building == null or building.definition == null:
		return BusanBuildingAccess.open_building(1)
	if is_real_building(building) and _access.has(building.building_id()):
		return _access[building.building_id()]
	return BusanBuildingAccess.open_building(levels_of(building))


## True when every outer door of the building is blocked.
func is_entrance_blocked(building: ProceduralBuilding) -> bool:
	return access_of(building).entrance_blocked


## The storeys of a building people can walk in: 0 for a building closed at
## the entrance, otherwise BusanBuildingAccess.BUILT_LEVELS (the engine
## builds one storey; access_of().open_levels is what the rule leaves open).
func enterable_levels_of(building: ProceduralBuilding) -> int:
	return access_of(building).enterable_levels()


# ------------------------------------------------------------ the public API of the generated map

func is_usable() -> bool:
	return super.is_usable() and _regions != null and _regions.is_usable() and _regions.tiles_per_cell == _tiles_per_cell and absf(_module_m - float(_regions.packs[0].tile_m)) <= TILE_EPSILON


## One row per region in use: {index, corner: the cell corner in the middle
## of its rectangle, radius_m: half its diagonal, home: the first region}.
@warning_ignore("integer_division")
func towns() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not is_usable():
		return rows
	for index: int in range(_regions.size()):
		var pack: BusanMapPack = _regions.packs[index]
		var cells: Vector2i = pack.cell_max - pack.cell_min + Vector2i.ONE
		rows.append({KEY_TOWN_INDEX: index, KEY_TOWN_CORNER: pack.cell_min + Vector2i(cells.x / 2, cells.y / 2), KEY_TOWN_RADIUS_M: Vector2(cells).length() * _cell_size_m * 0.5, KEY_TOWN_HOME: index == 0})
	return rows


func roads() -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	return none


func cell_kind(cell: Vector2i) -> int:
	if not is_usable() or not _in_bounds(cell):
		return CellKind.OUTSIDE
	return CellKind.TOWN if _regions.region_of_cell(cell) >= 0 else CellKind.WILD


func town_of(cell: Vector2i) -> int:
	return region_of(cell) if is_usable() else -1


## VILLA for a cell most of whose lots are villa lots, CENTER when most are
## commercial, DETACHED otherwise; NONE outside the regions. (Only ground
## tints and NPC logic read it.)
func district_of(cell: Vector2i) -> int:
	var region: int = town_of(cell)
	if region < 0:
		return District.NONE
	var pack: BusanMapPack = _regions.packs[region]
	var lots: PackedInt32Array = pack.lots_of(cell)
	var villa: int = 0
	var commercial: int = 0
	for lot: int in lots:
		if pack.lot_zone(lot) == BusanMapPack.ZONE_VILLA:
			villa += 1
		elif pack.lot_zone(lot) == BusanMapPack.ZONE_COMMERCIAL:
			commercial += 1
	if villa * 2 > lots.size():
		return District.VILLA
	return District.CENTER if commercial * 2 > lots.size() else District.DETACHED


## CELL_VERSION_BASE + the content version of the cell's region; 0 for a
## cell nothing is generated in.
func generator_version_of(cell: Vector2i) -> int:
	var region: int = town_of(cell)
	return CELL_VERSION_BASE + _regions.packs[region].content_version if region >= 0 else 0


func plan_cell(cell: Vector2i) -> ProceduralCellPlan:
	if _plans.has(cell):
		return _plans[cell]
	var plan: BusanCellPlan = BusanCellPlan.new()
	plan.cell = cell
	plan.kind = cell_kind(cell)
	if plan.kind != CellKind.TOWN:
		return plan
	var region: int = _regions.region_of_cell(cell)
	var pack: BusanMapPack = _regions.packs[region]
	plan.region_index = region
	plan.town_index = region
	plan.generator_version = generator_version_of(cell)
	plan.district = district_of(cell)
	plan.river = river_mask(cell)
	var size: int = _tiles_per_cell
	var first: Vector2i = cell * size
	var own: Array[ProceduralBuilding] = _owned_buildings(region, cell)[OWNED_BUILDINGS]
	plan.buildings.append_array(own)
	# What this cell places of the real buildings: its own and its
	# neighbours' that reach into it.
	var inner: Rect2i = Rect2i(first, Vector2i(size - 1, size - 1))
	for building: ProceduralBuilding in _real_buildings_near(cell, false):
		var footprint: Rect2i = building.footprint()
		if inner.encloses(footprint):
			# Every slot of it (also its high walls) lies in this cell.
			plan.placed.append(building)
			plan.edge_pieces += 2 * (footprint.size.x + footprint.size.y) + building.interior_pieces.size()
			continue
		var part: BusanBuildingPart = BusanBuildingPart.new(building, cell, size)
		if part.has_pieces() or not part.placed_container_indices().is_empty():
			plan.placed.append(part)
			plan.edge_pieces += part.edge_piece_count()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_of("busan|cell|%d|%d" % [cell.x, cell.y])
	for lot_index: int in pack.lots_of(cell):
		if plan.edge_pieces >= _settings.max_edge_pieces_per_cell:
			break
		var rect: Rect2i = pack.lot_rect(lot_index)
		var before: int = plan.buildings.size()
		_fill_lot(plan, rng, pack.lot_zone(lot_index), {"rect": Rect2i(rect.position - first, rect.size), "sides": pack.lot_sides(lot_index), LOT_MARGIN: _busan.lot_margin_tiles})
		for index: int in range(before, plan.buildings.size()):
			plan.placed.append(plan.buildings[index])
	_add_way_zombies(plan, rng, pack)
	_keep(_plans, cell, plan, _busan.plan_cache_cells)
	return plan


## [] for a cell without water, otherwise one byte per tile:
## ProceduralRivers.LAND, WATER or BRIDGE (the pack's water bits).
func river_mask(cell: Vector2i) -> PackedByteArray:
	if _river_cache.has(cell):
		return _river_cache[cell]
	var tiles: PackedByteArray = _tile_bytes(cell)
	var mask: PackedByteArray = []
	if not tiles.is_empty():
		for index: int in range(tiles.size()):
			var water: int = (tiles[index] >> BusanMapPack.WATER_SHIFT) & BusanMapPack.WATER_MASK
			if water != BusanMapPack.WATER_LAND:
				if mask.is_empty():
					mask.resize(tiles.size())
				mask[index] = water
	if _river_cache.size() >= RIVER_CACHE_CELLS:
		_river_cache.clear()
	_river_cache[cell] = mask
	return mask


func river_kind_at(tile: Vector2i) -> int:
	if not is_usable():
		return ProceduralRivers.LAND
	var cell: Vector2i = _cell_of_tile(tile)
	var tiles: PackedByteArray = _tile_bytes(cell)
	if tiles.is_empty():
		return ProceduralRivers.LAND
	var local: Vector2i = tile - cell * _tiles_per_cell
	return BusanMapPack.water_of(tiles[local.x + local.y * _tiles_per_cell])


## Streets are tiles here (BusanCellTerrain.surface), never cell borders.
func has_road(_cell: Vector2i, _side: int) -> bool:
	return false


func terrain_of(cell: Vector2i, plan: ProceduralCellPlan = null) -> ProceduralCellTerrain:
	if _terrains.has(cell):
		return _terrains[cell]
	var terrain: BusanCellTerrain = BusanCellTerrain.new()
	terrain.cell = cell
	terrain.tiles_per_cell = _tiles_per_cell
	if not is_usable() or not _in_bounds(cell):
		return terrain
	var source: int = _regions.source_of_cell(cell)
	if source < 0:
		return terrain
	var size: int = _tiles_per_cell
	var tiles: PackedByteArray = _regions.packs[source].tiles_of(cell)
	terrain.region_index = source
	terrain.walkable = _regions.region_of_cell(cell) >= 0
	terrain.backdrop = not terrain.walkable
	var surface: PackedByteArray = []
	surface.resize(size * size)
	var flags: PackedByteArray = []
	flags.resize(size * size)
	var river: PackedByteArray = []
	river.resize(size * size)
	var wet: bool = false
	var forest: int = 0
	var green: int = 0
	for index: int in range(size * size):
		var value: int = tiles[index]
		if value == 0:
			continue
		surface[index] = value & BusanMapPack.SURFACE_MASK
		var water: int = (value >> BusanMapPack.WATER_SHIFT) & BusanMapPack.WATER_MASK
		if water != BusanMapPack.WATER_LAND:
			river[index] = water
			wet = true
		if value & (BusanMapPack.FLAG_FOREST | BusanMapPack.FLAG_GREEN) != 0:
			flags[index] = value & (BusanMapPack.FLAG_FOREST | BusanMapPack.FLAG_GREEN)
			green += 1
			if value & BusanMapPack.FLAG_FOREST != 0:
				forest += 1
	terrain.surface = surface
	terrain.flags = flags
	if wet:
		terrain.river = river
	terrain.ground = ProceduralCellTerrain.Ground.FOREST if forest * 2 > size * size else (ProceduralCellTerrain.Ground.TOWN if terrain.walkable else ProceduralCellTerrain.Ground.GRASS)
	var pad: PackedByteArray = []
	pad.resize(size * size)
	terrain.pad = pad
	if not terrain.walkable:
		terrain.corner_height_cm = _base_lattice(cell, 0)
		_keep(_terrains, cell, terrain, _busan.terrain_cache_cells)
		return terrain
	if plan == null:
		plan = plan_cell(cell)
	_shape_walkable(terrain, plan, tiles, green > 0)
	_keep(_terrains, cell, terrain, _busan.terrain_cache_cells)
	return terrain


## A server and a client whose texts are equal work out the same map: the
## map id, the pack format, the projection, the regions in use (id, content
## version, sha256, in the world's order), the world seed, the numbers of
## BusanMapSettings that change what stands where, the cell grid and the
## archetype and terrain numbers of the generated map.
func layout_fingerprint() -> String:
	var projection: Dictionary = _regions.packs[0].projection if _regions != null and _regions.is_usable() else {}
	var parts: Array = [map_id(), BusanMapPack.FORMAT_VERSION, [str(projection.get("kind", "")), projection.get("lat0", 0.0), projection.get("lon0", 0.0), projection.get("radius_m", 0.0)], _regions.rows() if _regions != null else [], world_seed, _busan.geometry_numbers(), _tiles_per_cell, [_min_cell.x, _min_cell.y, _max_cell.x, _max_cell.y], _settings.terrain_numbers(), _settings.archetype_numbers()]
	return JSON.stringify(parts).sha256_text()


# ------------------------------------------------------------ buildings

## The real buildings a cell owns, in pack order, without those that are
## left out (see the header), and their pack indices.
func _owned_buildings(region: int, owner_cell: Vector2i) -> Array:
	if _owned.has(owner_cell):
		return _owned[owner_cell]
	var kept: Array[ProceduralBuilding] = []
	var indices: PackedInt32Array = []
	var pack: BusanMapPack = _regions.packs[region]
	if _regions.region_of_cell(owner_cell) == region and _in_bounds(owner_cell):
		for index: int in pack.buildings_owned_by(owner_cell):
			var building: ProceduralBuilding = _make_real_building(region, pack, index, owner_cell, building_id_of(owner_cell, kept.size()))
			if building != null:
				kept.append(building)
				indices.append(index)
				_real_levels[building.building_id()] = pack.building_levels(index)
				_access[building.building_id()] = _apply_access(building, pack.building_rect(index), pack.building_levels(index))
				# Nothing changes it after this: its piece lists are made once.
				building.keep_pieces()
	var row: Array = [kept, indices]
	_keep(_owned, owner_cell, row, _busan.building_cache_size)
	return row


## The real buildings whose footprint comes within BusanMapPack.NEAR_TILES
## of a cell: those of the cell's own region, in pack order, and (with
## `all_regions`) behind them those of the regions of the cells around it.
func _real_buildings_near(cell: Vector2i, all_regions: bool) -> Array[ProceduralBuilding]:
	var found: Array[ProceduralBuilding] = []
	var seen: PackedInt32Array = []
	for dz: int in range(-RING, RING + 1):
		for dx: int in range(-RING, RING + 1):
			if not all_regions and (dx != 0 or dz != 0):
				continue
			var region: int = region_of(cell + Vector2i(dx, dz))
			if region < 0 or seen.has(region):
				continue
			seen.append(region)
			var pack: BusanMapPack = _regions.packs[region]
			for index: int in pack.buildings_near(cell):
				var row: Array = _owned_buildings(region, _cell_of_tile(pack.building_rect(index).position))
				var at: int = (row[OWNED_INDICES] as PackedInt32Array).find(index)
				if at >= 0:
					var kept: Array[ProceduralBuilding] = row[OWNED_BUILDINGS]
					found.append(kept[at])
	return found


## The building a real building of a pack becomes, or null when it is left
## out (see the header). Its rooms come from a random stream of its own
## (the world seed and its first tile), so every cell that asks gets the
## same building.
func _make_real_building(region: int, pack: BusanMapPack, index: int, owner_cell: Vector2i, building_id: String) -> ProceduralBuilding:
	var rect: Rect2i = pack.building_rect(index)
	var around: Rect2i = rect.grow(REGION_INSET_TILES)
	if region_of(_cell_of_tile(around.position)) != region or region_of(_cell_of_tile(around.end - Vector2i.ONE)) != region:
		return null
	for x: int in range(around.position.x, around.end.x):
		for z: int in range(around.position.y, around.end.y):
			if BusanMapPack.water_of(pack.tile_byte(Vector2i(x, z))) != BusanMapPack.WATER_LAND:
				return null
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_of("busan|bldg|%d|%d" % [rect.position.x, rect.position.y])
	var along_x: bool = rect.size.x >= rect.size.y
	var long_side: int = maxi(rect.size.x, rect.size.y)
	var short_side: int = mini(rect.size.x, rect.size.y)
	var of_kind: Array[ProceduralBuildingArchetype] = _fitting_archetypes(_busan.archetypes_of_kind(pack.building_kind(index)), long_side, short_side)
	var candidates: Array[ProceduralBuildingArchetype] = []
	if not of_kind.is_empty():
		# The list is "first choice first": the first archetype that fits says
		# what the building is (an apartment stays an apartment). Among the
		# archetypes of that building type one is drawn, so buildings of one
		# kind differ; the others follow in the order of the list.
		var same_type: Array[ProceduralBuildingArchetype] = []
		var others: Array[ProceduralBuildingArchetype] = []
		for archetype: ProceduralBuildingArchetype in of_kind:
			if archetype.building_type == of_kind[0].building_type:
				same_type.append(archetype)
			else:
				others.append(archetype)
		var start: int = rng.randi_range(0, same_type.size() - 1)
		for step: int in range(same_type.size()):
			candidates.append(same_type[(start + step) % same_type.size()])
		candidates.append_array(others)
	candidates.append_array(_fitting_archetypes(_busan.fallback_archetypes, long_side, short_side))
	var sides: Array[int] = pack.building_sides(index)
	for archetype: ProceduralBuildingArchetype in candidates:
		var exact: ProceduralBuilding = _make_building(owner_cell, building_id, rng, archetype, rect.position, rect.size, along_x, sides)
		if _is_sound(exact):
			return exact
		# Too large for the rooms of this archetype: its largest size, in the
		# middle of the rectangle.
		var clamped_long: int = mini(long_side, archetype.max_size_tiles.x)
		var clamped_short: int = mini(short_side, archetype.max_size_tiles.y)
		if clamped_long == long_side and clamped_short == short_side:
			continue
		var size: Vector2i = Vector2i(clamped_long, clamped_short) if along_x else Vector2i(clamped_short, clamped_long)
		@warning_ignore("integer_division")
		var smaller: ProceduralBuilding = _make_building(owner_cell, building_id, rng, archetype, rect.position + (rect.size - size) / 2, size, along_x, sides)
		if _is_sound(smaller):
			return smaller
	return null


## Decides how far people get into a real building that was just made
## (BusanBuildingAccess.decide) and changes the building to match: a
## building closed at the entrance gets blocked doors and loses its rooms
## and containers; one with blocked stairs gets a stair tile and a pile.
func _apply_access(building: ProceduralBuilding, pack_rect: Rect2i, levels: int) -> BusanBuildingAccess:
	var access: BusanBuildingAccess = BusanBuildingAccess.decide(pack_rect, levels, _busan)
	if access.entrance_blocked:
		building.sealed_door_definition_id = _busan.blocked_door_definition_id
		var no_pieces: Array[Dictionary] = []
		building.interior_pieces = no_pieces
		var no_containers: Array[MapContainerPlacement] = []
		building.definition.containers = no_containers
	elif access.stairs_blocked:
		_block_stairs(building, access, pack_rect)
	return access


## Finds the stair tile of a building with blocked stairs and closes it off
## from the rooms with pile pieces. The tile lies by the outer wall (a
## corner first), holds no container and nothing an NPC of the house walks
## to (NpcHomeLayout), touches no door, and every other tile of the
## building is still walked to from an outer door. A building without such
## a tile keeps its rooms as they are (access.stair_tile stays NO_TILE).
func _block_stairs(building: ProceduralBuilding, access: BusanBuildingAccess, pack_rect: Rect2i) -> void:
	var definition: MapBuildingDefinition = building.definition
	var size: Vector2i = definition.size_tiles
	var taken: Dictionary[Vector2i, bool] = {}
	for placement: MapContainerPlacement in definition.containers:
		if placement != null:
			taken[placement.tile_offset] = true
	var home: NpcHomeLayout = NpcHomeLayout.of(definition)
	for offset: Vector2i in [home.home_offset, home.bed_offset, home.water_offset]:
		taken[offset] = true
	for door: Dictionary in building.outer_door_pieces():
		taken[(door[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile] = true
	# Interior edges: true for a door (both tiles beside it are left alone).
	var edges: Dictionary[Vector3i, bool] = {}
	for piece: Dictionary in building.interior_pieces:
		var tile: Vector2i = (piece[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile
		var rotation: int = int(piece[MapBuildingPlan.KEY_ROTATION])
		var is_door: bool = str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) == definition.door_definition_id
		edges[Vector3i(tile.x, tile.y, rotation)] = is_door
		if is_door:
			taken[tile] = true
			taken[tile + StructureGrid.SIDE_DIRECTIONS[rotation]] = true
	var candidates: Array[Vector2i] = []
	var corners: Array[Vector2i] = [Vector2i.ZERO, Vector2i(size.x - 1, 0), size - Vector2i.ONE, Vector2i(0, size.y - 1)]
	var drawn: int = BusanBuildingAccess.draw(pack_rect, BusanBuildingAccess.DRAW_STAIR_TILE)
	for step: int in range(corners.size()):
		candidates.append(corners[(drawn + step) % corners.size()])
	# Then tiles along the outer wall, clockwise from a drawn one.
	var ring: Array[Vector2i] = []
	for x: int in range(1, size.x - 1):
		ring.append(Vector2i(x, 0))
	for z: int in range(1, size.y - 1):
		ring.append(Vector2i(size.x - 1, z))
	for x: int in range(size.x - 2, 0, -1):
		ring.append(Vector2i(x, size.y - 1))
	for z: int in range(size.y - 2, 0, -1):
		ring.append(Vector2i(0, z))
	@warning_ignore("integer_division")
	var first: int = (drawn / corners.size()) % maxi(ring.size(), 1)
	for step: int in range(mini(_busan.stair_tile_tries, ring.size())):
		candidates.append(ring[(first + step) % ring.size()])
	var wanted: int = definition.tile_count() - 1
	for candidate: Vector2i in candidates:
		if taken.has(candidate) or not definition.has_tile(candidate):
			continue
		var pile: Array[Dictionary] = []
		for side: int in range(StructureGrid.ROTATION_COUNT):
			var next: Vector2i = candidate + StructureGrid.SIDE_DIRECTIONS[side]
			if not definition.has_tile(next):
				continue
			# The edge between two tiles is named after the one with the larger x or z.
			var edge_tile: Vector2i = Vector2i(maxi(candidate.x, next.x), maxi(candidate.y, next.y))
			var rotation: int = MapBuildingPlan.SIDE_LOW_X if candidate.y == next.y else MapBuildingPlan.SIDE_LOW_Z
			if not edges.has(Vector3i(edge_tile.x, edge_tile.y, rotation)):
				pile.append({MapBuildingPlan.KEY_DEFINITION_ID: _busan.stair_pile_definition_id, MapBuildingPlan.KEY_TILE: definition.origin_tile + edge_tile, MapBuildingPlan.KEY_ROTATION: rotation})
		if pile.is_empty():
			continue
		building.blocking_pieces = pile
		var reached: Dictionary[Vector2i, bool] = building.reached_tiles()
		if reached.size() == wanted and not reached.has(candidate):
			access.stair_tile = definition.origin_tile + candidate
			access.pile_pieces = pile
			return
	var none: Array[Dictionary] = []
	building.blocking_pieces = none


## The archetypes of a list a rectangle is large enough for.
func _fitting_archetypes(archetype_ids: PackedStringArray, long_side: int, short_side: int) -> Array[ProceduralBuildingArchetype]:
	var fitting: Array[ProceduralBuildingArchetype] = []
	for archetype_id: String in archetype_ids:
		var archetype: ProceduralBuildingArchetype = _settings.archetype_by_id(archetype_id)
		if archetype != null and archetype.shape == ProceduralBuildingArchetype.Shape.RECTANGLE and archetype.min_size_tiles.x <= long_side and archetype.min_size_tiles.y <= short_side:
			fitting.append(archetype)
	return fitting


## True when a building can be placed as it is: a valid definition, and
## every tile of it can be walked to from an outer door.
static func _is_sound(building: ProceduralBuilding) -> bool:
	return building != null and building.definition.validate().is_empty() and building.reached_tiles().size() == building.definition.tile_count()


## One lot of the pack: a building of its zone, or of a zone with smaller
## buildings when none of its own fits.
func _fill_lot(plan: BusanCellPlan, rng: RandomNumberGenerator, zone: int, lot: Dictionary) -> void:
	var zones: Array[int] = [ProceduralBuildingArchetype.Zone.DETACHED, ProceduralBuildingArchetype.Zone.RESIDENTIAL, ProceduralBuildingArchetype.Zone.OUTBUILDING]
	match zone:
		BusanMapPack.ZONE_VILLA:
			zones.push_front(ProceduralBuildingArchetype.Zone.VILLA)
		BusanMapPack.ZONE_COMMERCIAL:
			zones.push_front(ProceduralBuildingArchetype.Zone.VILLA)
			zones.push_front(ProceduralBuildingArchetype.Zone.COMMERCIAL)
	var before: int = plan.buildings.size()
	for archetype_zone: int in zones:
		if archetype_zone == ProceduralBuildingArchetype.Zone.DETACHED:
			_fill_house_lot(plan, rng, lot)
		else:
			_add_building(plan, rng, archetype_zone, lot)
		if plan.buildings.size() > before:
			return


## A lot of single houses: a house, and on a lot that is long enough maybe
## a garage or a shed on a strip at one end (as _plan_house_lot, with the
## lot's own margin).
func _fill_house_lot(plan: BusanCellPlan, rng: RandomNumberGenerator, lot: Dictionary) -> void:
	var rect: Rect2i = lot["rect"]
	var along_x: bool = rect.size.x >= rect.size.y
	if maxi(rect.size.x, rect.size.y) < OUTBUILDING_LOT_FROM or _roll_percent(rng) > _settings.outbuilding_percent:
		_add_building(plan, rng, ProceduralBuildingArchetype.Zone.DETACHED, lot)
		return
	var at_low_end: bool = rng.randi_range(0, 1) == 0
	var strip: Vector2i = Vector2i(OUTBUILDING_STRIP_TILES, 0) if along_x else Vector2i(0, OUTBUILDING_STRIP_TILES)
	var strip_rect: Rect2i = Rect2i(rect.position if at_low_end else rect.end - strip - (Vector2i(0, rect.size.y) if along_x else Vector2i(rect.size.x, 0)), Vector2i(OUTBUILDING_STRIP_TILES, rect.size.y) if along_x else Vector2i(rect.size.x, OUTBUILDING_STRIP_TILES))
	var house_rect: Rect2i = Rect2i(rect.position + (strip if at_low_end else Vector2i.ZERO), rect.size - strip)
	var before: int = plan.buildings.size()
	_add_building(plan, rng, ProceduralBuildingArchetype.Zone.DETACHED, {"rect": house_rect, "sides": lot["sides"], LOT_MARGIN: lot[LOT_MARGIN]})
	if plan.buildings.size() > before:
		_add_building(plan, rng, ProceduralBuildingArchetype.Zone.OUTBUILDING, {"rect": strip_rect, "sides": lot["sides"], LOT_MARGIN: lot[LOT_MARGIN]})
	else:
		_add_building(plan, rng, ProceduralBuildingArchetype.Zone.DETACHED, lot)


## The first zombies of a cell: on tiles of streets, alleys and footpaths
## (not steps, not bridges), never inside a building; how many as in a town
## block of the generated map. None nearer than `spawn_safe_radius_m` to
## where a new character starts (BSN-20): such tiles are no place for them,
## and a cell whose every free way tile is that near gets none.
func _add_way_zombies(plan: BusanCellPlan, rng: RandomNumberGenerator, pack: BusanMapPack) -> void:
	var wanted: int = 0
	for _zombie: int in range(_settings.town_zombies_per_cell_max):
		if _roll_percent(rng) <= _settings.town_zombie_percent:
			wanted += 1
	if wanted <= 0:
		return
	var size: int = _tiles_per_cell
	var first: Vector2i = plan.cell * size
	var tiles: PackedByteArray = pack.tiles_of(plan.cell)
	var built: PackedByteArray = []
	built.resize(size * size)
	var standing: Array[ProceduralBuilding] = _real_buildings_near(plan.cell, false)
	standing.append_array(plan.buildings)
	for building: ProceduralBuilding in standing:
		_mark(built, building.footprint(), first, size, 0)
	var ways: PackedInt32Array = []
	var start: Vector2i = _regions.first_spawn_tile()
	var safe_tiles: float = _busan.spawn_safe_radius_m / _module_m
	var safe_sq: float = safe_tiles * safe_tiles
	for index: int in range(size * size):
		var surface: int = tiles[index] & BusanMapPack.SURFACE_MASK
		if surface >= BusanMapPack.SURFACE_ROAD_MAJOR and surface <= BusanMapPack.SURFACE_FOOTPATH and BusanMapPack.water_of(tiles[index]) == BusanMapPack.WATER_LAND and built[index] == 0:
			@warning_ignore("integer_division")
			var offset: Vector2i = first + Vector2i(index % size, index / size) - start
			if safe_sq > 0.0 and float(offset.length_squared()) < safe_sq:
				continue
			ways.append(index)
	if ways.is_empty():
		return
	for _zombie: int in range(wanted):
		var index: int = ways[rng.randi_range(0, ways.size() - 1)]
		@warning_ignore("integer_division")
		var tile: Vector2i = first + Vector2i(index % size, index / size)
		plan.zombie_positions.append(Vector3((float(tile.x) + 0.5) * _module_m, 0.0, (float(tile.y) + 0.5) * _module_m))


# ------------------------------------------------------------ the land of a walkable cell

## Heights, levelled ground, trees and blocked edges of a cell people walk
## in. Everything on the cell's border is worked out from what both cells
## of the border know: the packs and the real buildings (a building
## generated on a lot never comes within two tiles of the border), so both
## give the same heights and the same edges.
@warning_ignore("integer_division")
func _shape_walkable(terrain: BusanCellTerrain, plan: ProceduralCellPlan, tiles: PackedByteArray, has_green: bool) -> void:
	var cell: Vector2i = terrain.cell
	var size: int = _tiles_per_cell
	var first: Vector2i = cell * size
	var wide: int = size + 2 * RING
	var corner_row: int = wide + 1
	# Corners and tiles of the cell and a ring of one tile around it.
	var corners: PackedInt32Array = _base_lattice(cell, RING)
	var classes: PackedByteArray = []
	classes.resize(wide * wide)
	for z: int in range(size):
		for x: int in range(size):
			classes[x + RING + (z + RING) * wide] = _class_table[tiles[x + z * size]] | CLASS_WALKABLE
	for side: int in range(StructureGrid.ROTATION_COUNT):
		var other: Vector2i = cell + StructureGrid.SIDE_DIRECTIONS[side]
		var theirs: PackedByteArray = _tile_bytes(other)
		if theirs.is_empty():
			continue
		var walkable: int = CLASS_WALKABLE if is_walkable_cell(other) else 0
		for along: int in range(size):
			match side:
				MapBuildingPlan.SIDE_LOW_Z:
					classes[along + RING] = _class_table[theirs[along + (size - 1) * size]] | walkable
				MapBuildingPlan.SIDE_HIGH_Z:
					classes[along + RING + (wide - 1) * wide] = _class_table[theirs[along]] | walkable
				MapBuildingPlan.SIDE_LOW_X:
					classes[(along + RING) * wide] = _class_table[theirs[size - 1 + along * size]] | walkable
				_:
					classes[wide - 1 + (along + RING) * wide] = _class_table[theirs[along * size]] | walkable
	# Levelled ground: the real buildings first (every cell around knows
	# them), then the buildings of this cell's lots.
	var standing: Array[ProceduralBuilding] = _real_buildings_near(cell, true)
	for building: ProceduralBuilding in plan.buildings:
		if not standing.has(building):
			standing.append(building)
	var doors: Dictionary[int, bool] = {}
	var low: Vector2i = first - Vector2i(RING, RING)
	for building: ProceduralBuilding in standing:
		var footprint: Rect2i = building.footprint()
		var height: int = _pad_height_cm(building)
		for z: int in range(maxi(footprint.position.y, low.y), mini(footprint.end.y, low.y + wide) + 1):
			for x: int in range(maxi(footprint.position.x, low.x), mini(footprint.end.x, low.x + wide) + 1):
				corners[x - low.x + (z - low.y) * corner_row] = height
		_mark(classes, footprint, low, wide, CLASS_PAD)
		doors[_slot_key_of(MapBuildingPlan.door_piece(building.definition))] = true
		for door: Dictionary in building.extra_doors:
			doors[_slot_key_of(door)] = true
	var heights: PackedInt32Array = []
	heights.resize(wide * wide)
	for z: int in range(wide):
		for x: int in range(wide):
			var at: int = x + z * corner_row
			heights[x + z * wide] = (corners[at] + corners[at + 1] + corners[at + corner_row] + corners[at + corner_row + 1]) / CORNERS_PER_TILE
	var own_corners: PackedInt32Array = []
	own_corners.resize((size + 1) * (size + 1))
	var pad: PackedByteArray = terrain.pad
	for z: int in range(size + 1):
		for x: int in range(size + 1):
			own_corners[x + z * (size + 1)] = corners[x + RING + (z + RING) * corner_row]
			if x < size and z < size and classes[x + RING + (z + RING) * wide] & CLASS_PAD != 0:
				pad[x + z * size] = 1
	terrain.corner_height_cm = own_corners
	terrain.pad = pad
	# Edges: the low sides of every tile of the cell, and the high sides of
	# its last row and column.
	var edge_keys: PackedInt64Array = []
	var wall_keys: PackedInt64Array = []
	var wall_step: int = _busan.wall_step_cm
	var cliff_step: int = _busan.cliff_step_cm
	# Most edges lie between two tiles of one class on even ground: those
	# are open, and are not looked at any closer.
	var least_step: int = mini(wall_step, cliff_step)
	var open_class: int = CLASS_WAY | CLASS_WATER
	for z: int in range(size):
		for x: int in range(size):
			var at: int = x + RING + (z + RING) * wide
			var mine: int = classes[at]
			var height: int = heights[at]
			var open: bool = mine & open_class != 0
			if mine != classes[at - 1] or not (open or absi(height - heights[at - 1]) < least_step):
				_judge_edge(edge_keys, wall_keys, doors, mine, classes[at - 1], height - heights[at - 1], Vector3i(first.x + x, first.y + z, StructureGrid.Layer.EDGE_LOW_X), wall_step, cliff_step)
			if mine != classes[at - wide] or not (open or absi(height - heights[at - wide]) < least_step):
				_judge_edge(edge_keys, wall_keys, doors, mine, classes[at - wide], height - heights[at - wide], Vector3i(first.x + x, first.y + z, StructureGrid.Layer.EDGE_LOW_Z), wall_step, cliff_step)
			if x == size - 1:
				_judge_edge(edge_keys, wall_keys, doors, mine, classes[at + 1], height - heights[at + 1], Vector3i(first.x + x + 1, first.y + z, StructureGrid.Layer.EDGE_LOW_X), wall_step, cliff_step)
			if z == size - 1:
				_judge_edge(edge_keys, wall_keys, doors, mine, classes[at + wide], height - heights[at + wide], Vector3i(first.x + x, first.y + z + 1, StructureGrid.Layer.EDGE_LOW_Z), wall_step, cliff_step)
	terrain.edge_keys = edge_keys
	terrain.wall_edge_keys = wall_keys
	if has_green:
		_plant_trees(terrain, tiles, standing)


## Looks at the edge between a tile of the cell (class `mine`) and the tile
## beside it (`theirs`), `step` centimetres higher or lower, and puts it
## into `edge_keys` (water, the edge of the baked area, a cliff) or into
## `wall_keys` (a step around levelled ground).
static func _judge_edge(edge_keys: PackedInt64Array, wall_keys: PackedInt64Array, doors: Dictionary[int, bool], mine: int, theirs: int, step: int, slot: Vector3i, wall_step: int, cliff_step: int) -> void:
	if (mine ^ theirs) & (CLASS_WATER | CLASS_WALKABLE) != 0:
		edge_keys.append(StructureGrid.slot_key(slot))
		return
	if mine & theirs & (CLASS_WAY | CLASS_WATER) != 0:
		return
	var rise: int = absi(step)
	if (mine | theirs) & CLASS_PAD != 0:
		if rise >= wall_step and not doors.has(StructureGrid.slot_key(slot)):
			wall_keys.append(StructureGrid.slot_key(slot))
	elif rise >= cliff_step and (mine | theirs) & CLASS_WAY == 0:
		edge_keys.append(StructureGrid.slot_key(slot))


## Trees of a walkable cell: on forest tiles and (fewer) on grass and park
## tiles, by a hash of the tile and the world seed. Never on a way, sand or
## pavement, in water, on a lot, or within tree_building_margin_tiles of a
## real building.
func _plant_trees(terrain: BusanCellTerrain, tiles: PackedByteArray, standing: Array[ProceduralBuilding]) -> void:
	var size: int = _tiles_per_cell
	var first: Vector2i = terrain.cell * size
	var taken: PackedByteArray = []
	taken.resize(size * size)
	for building: ProceduralBuilding in standing:
		_mark(taken, building.footprint().grow(_settings.tree_building_margin_tiles), first, size, 0)
	var region: int = _regions.region_of_cell(terrain.cell)
	if region >= 0:
		var pack: BusanMapPack = _regions.packs[region]
		for lot: int in pack.lots_of(terrain.cell):
			_mark(taken, pack.lot_rect(lot), first, size, 0)
	for index: int in range(size * size):
		var value: int = tiles[index]
		if value & (BusanMapPack.FLAG_FOREST | BusanMapPack.FLAG_GREEN) == 0 or value & (BusanMapPack.SURFACE_MASK | (BusanMapPack.WATER_MASK << BusanMapPack.WATER_SHIFT)) != 0 or taken[index] != 0:
			continue
		var share: int = _busan.forest_tree_per_10000 if value & BusanMapPack.FLAG_FOREST != 0 else _busan.green_tree_per_10000
		@warning_ignore("integer_division")
		if _cell_hash(first + Vector2i(index % size, index / size)) % PER_10000_MAX < share:
			terrain.trees.append(index)


## The surveyed heights (times BusanMapSettings.height_scale_permille) of
## the tile corners of a cell and of `ring` tiles around it: (tiles + 1 + 2
## * ring)^2 values, row first. A corner on a border of cells takes the
## pack of the region that comes first in the world's order among the
## cells that meet there, so every cell around it gets the same height and
## a region added later moves no height of the regions before it.
@warning_ignore("integer_division")
func _base_lattice(cell: Vector2i, ring: int) -> PackedInt32Array:
	var size: int = _tiles_per_cell
	var row: int = size + 1 + 2 * ring
	var lattice: PackedInt32Array = []
	lattice.resize(row * row)
	var around: PackedInt32Array = []
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			around.append(_height_source(cell + Vector2i(dx, dz)))
	var first: Vector2i = cell * size
	var scale: int = _busan.height_scale_permille
	var own: int = around[NEIGHBOURHOOD + 1]
	var corner_low: Vector2i = first - Vector2i(ring, ring)
	# The heights of the cell's own pack for all of it; a corner on the
	# cell's border or beyond can belong to another pack.
	if own >= 0:
		lattice = _regions.packs[own].heights_block(corner_low, Vector2i(row, row))
	var mixed: bool = false
	for source: int in around:
		if source != own:
			mixed = true
	if mixed:
		var blocks: Dictionary[int, PackedInt32Array] = {}
		for lz: int in range(-ring, size + ring + 1):
			# The cells (rows of `around`) of the tiles above and below the corner.
			var z_low: int = 0 if lz <= 0 else (2 if lz > size else 1)
			var z_high: int = 0 if lz < 0 else (2 if lz >= size else 1)
			var inner_row: bool = lz > 0 and lz < size
			for lx: int in range(-ring, size + ring + 1):
				if inner_row and lx > 0 and lx < size:
					continue
				var x_low: int = 0 if lx <= 0 else (2 if lx > size else 1)
				var x_high: int = 0 if lx < 0 else (2 if lx >= size else 1)
				var chosen: int = _first_region(_first_region(around[x_low + z_low * NEIGHBOURHOOD], around[x_high + z_low * NEIGHBOURHOOD]), _first_region(around[x_low + z_high * NEIGHBOURHOOD], around[x_high + z_high * NEIGHBOURHOOD]))
				if chosen == own:
					continue
				var at: int = lx + ring + (lz + ring) * row
				if chosen < 0:
					lattice[at] = 0
					continue
				if not blocks.has(chosen):
					blocks[chosen] = _regions.packs[chosen].heights_block(corner_low, Vector2i(row, row))
				lattice[at] = blocks[chosen][at]
	if scale != PERMILLE:
		for at: int in range(lattice.size()):
			lattice[at] = lattice[at] * scale / PERMILLE
	return lattice


## The height of one tile corner of the world as _base_lattice gives it.
@warning_ignore("integer_division")
func _corner_base_cm(corner: Vector2i) -> int:
	var chosen: int = -1
	for dz: int in range(-1, 1):
		for dx: int in range(-1, 1):
			chosen = _first_region(chosen, _height_source(_cell_of_tile(corner + Vector2i(dx, dz))))
	return _regions.packs[chosen].height_cm_at(corner) * _busan.height_scale_permille / PERMILLE if chosen >= 0 else 0


## The region whose pack gives the heights of a cell (-1 = none).
func _height_source(cell: Vector2i) -> int:
	return _regions.source_of_cell(cell) if _in_bounds(cell) else -1


## The smaller of two region indices that is one (-1 = none).
static func _first_region(a: int, b: int) -> int:
	if a < 0:
		return b
	return a if b < 0 else mini(a, b)


## The height of the level ground under a building: the ground in the
## middle of the edge its first outer door stands on.
@warning_ignore("integer_division")
func _pad_height_cm(building: ProceduralBuilding) -> int:
	var door: Dictionary = MapBuildingPlan.door_piece(building.definition)
	var slot: Vector3i = StructureGrid.slot_of(StructureDefinition.Placement.EDGE, door[MapBuildingPlan.KEY_TILE] as Vector2i, int(door[MapBuildingPlan.KEY_ROTATION]))
	var from: Vector2i = Vector2i(slot.x, slot.y)
	var to: Vector2i = from + (Vector2i(0, 1) if slot.z == StructureGrid.Layer.EDGE_LOW_X else Vector2i(1, 0))
	return (_corner_base_cm(from) + _corner_base_cm(to)) / 2


static func _slot_key_of(piece: Dictionary) -> int:
	return StructureGrid.slot_key(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, piece[MapBuildingPlan.KEY_TILE] as Vector2i, int(piece[MapBuildingPlan.KEY_ROTATION])))


## CLASS_WAY and CLASS_WATER of a tile byte.
static func _class_of(value: int) -> int:
	var surface: int = value & BusanMapPack.SURFACE_MASK
	var bits: int = CLASS_WAY if surface >= BusanMapPack.SURFACE_ROAD_MAJOR and surface <= BusanMapPack.SURFACE_STEPS else 0
	return bits | CLASS_WATER if (value >> BusanMapPack.WATER_SHIFT) & BusanMapPack.WATER_MASK == BusanMapPack.WATER_WATER else bits


## Marks the tiles of a rectangle (tiles of the world) in a square of
## `side` tiles whose first tile is `first`: sets them to 1, or (with
## `bits`) sets those bits.
static func _mark(squares: PackedByteArray, rect: Rect2i, first: Vector2i, side: int, bits: int) -> void:
	for z: int in range(maxi(rect.position.y - first.y, 0), mini(rect.end.y - first.y, side)):
		for x: int in range(maxi(rect.position.x - first.x, 0), mini(rect.end.x - first.x, side)):
			if bits == 0:
				squares[x + z * side] = 1
			else:
				squares[x + z * side] |= bits


# ------------------------------------------------------------ small things

func _in_bounds(cell: Vector2i) -> bool:
	return cell.x >= _min_cell.x and cell.y >= _min_cell.y and cell.x <= _max_cell.x and cell.y <= _max_cell.y


func _cell_of_tile(tile: Vector2i) -> Vector2i:
	return Vector2i(floori(float(tile.x) / float(_tiles_per_cell)), floori(float(tile.y) / float(_tiles_per_cell)))


## The tile bytes of a cell from the pack that has them ([] = none).
func _tile_bytes(cell: Vector2i) -> PackedByteArray:
	if not _in_bounds(cell):
		return PackedByteArray()
	var source: int = _regions.source_of_cell(cell)
	return _regions.packs[source].tiles_of(cell) if source >= 0 else PackedByteArray()


## Puts a value into a bounded cache (the cache is emptied when it is full).
static func _keep(cache: Dictionary, key: Vector2i, value: Variant, limit: int) -> void:
	if cache.size() >= limit:
		cache.clear()
	cache[key] = value
