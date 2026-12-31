extends TestCase
## F-34 (docs/09 §15.3.2): the generated map as pure data, version 2.
## Buildings of many kinds stand in every larger town and along the roads,
## each with rooms that can all be reached and loot that fits its kind;
## rivers cross the map, block every way except bridges, and no building
## stands in them; forests are made of trees that keep clear of streets,
## doors and buildings; everything comes from the seed alone. A legacy cell
## (a world made by generator version 1) is planned exactly as version 1
## planned it. No world, no nodes. In a world:
## procedural_terrain_service_test.gd.
##
## Since F-35 (generator version 3) the shipped world is 8 km wide. The
## world of these tests is the 4 km square version 2 laid out (HALF_M): a
## world of that size has no land around the square, so its towns, roads,
## rivers, forests and landmarks are the ones described here. Its homes are
## the ones of version 3 (procedural_map_housing_test.gd describes them and
## the land outside the square).

const SEED: int = 20261123
const OTHER_SEED: int = 777
const CELL_M: float = 50.0
const HALF_M: float = 2000.0
const MODULE_M: float = 1.0
const TILES: int = 50
const ROAD_TILES: int = 3
## SHA-256 of the JSON of every cell plan's summary (x, then z) as generator
## version 1 made them, taken on main before F-34 (commit a1abdcc).
const V1_PLAN_HASHES: Dictionary[int, String] = {
	20261123: "85e169ead5210b82ba5c3885c7ddfb175f96cd5a2c07ea00af7fb6460801733c",
	777: "67ee267a3e9da584bb6df27ff0d2df98fa14d984ba5999eea6438137aa89fdeb",
}
## The kinds the user asked for (2026-11-25) and the ones added with them.
const ASKED_TYPES: PackedStringArray = ["supermarket", "gun_store", "police_station", "fire_station", "factory", "materials_warehouse"]
const ADDED_TYPES: PackedStringArray = ["pharmacy", "gas_station", "school", "church", "hospital"]
## The layouts of homes (F-35): several households, several outer doors.
const HOME_LAYOUTS: Array[int] = [ProceduralBuildingArchetype.Layout.HOUSE, ProceduralBuildingArchetype.Layout.UNITS]
## What the loot of a kind must be able to give, and must mostly be.
const FOOD_AND_DRINK: PackedStringArray = ["dev_food_ration", "dev_water_bottle", "canned_beans", "canned_tuna", "canned_fruit", "instant_ramen", "snack_chips", "chocolate_bar", "bread", "rice", "flour", "raw_meat", "raw_egg", "raw_potato", "vegetable", "fruit", "juice", "soda", "coffee", "tea", "milk", "energy_drink", "alcohol"]
const MATERIALS: PackedStringArray = ["dev_wood", "dev_nails", "wire", "scrap_metal"]


func _settings() -> ProceduralMapSettings:
	return (ProceduralMapSettings.load_or_null() as ProceduralMapSettings).duplicate(true) as ProceduralMapSettings


func _generator(seed_value: int = SEED, legacy: Dictionary = {}, settings: ProceduralMapSettings = null) -> ProceduralMapGenerator:
	return ProceduralMapGenerator.new(settings if settings != null else _settings(), seed_value, CELL_M, Vector2(-HALF_M, -HALF_M), Vector2(HALF_M, HALF_M), HALF_M, MODULE_M, legacy)


func _all_cells(generator: ProceduralMapGenerator) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x: int in range(generator.min_cell().x, generator.max_cell().x + 1):
		for z: int in range(generator.min_cell().y, generator.max_cell().y + 1):
			cells.append(Vector2i(x, z))
	return cells


## Share of the weight of a loot table (and of its sub-tables' part) that
## the items of `wanted` (or, with a prefix, the items that begin with it)
## take; "nothing" is not counted.
func _loot_share(tables: LootTableCatalog, table_id: String, wanted: PackedStringArray, prefix: String = "") -> float:
	var table: LootTable = tables.get_table(table_id)
	if table == null:
		fail("no loot table %s" % table_id)
		return 0.0
	var total: float = 0.0
	var hit: float = 0.0
	for index: int in range(table.entry_count()):
		total += table.weights[index]
		var item_id: String = table.item_definition_ids[index]
		if wanted.has(item_id) or (not prefix.is_empty() and item_id.begins_with(prefix)):
			hit += table.weights[index]
	return hit / total if total > 0.0 else 0.0


## Every tile of a building that can be walked to from outside its first
## outer door (`every_door`: from any of its outer doors), through doors
## only (walls block). Only tiles of the footprint count (F-35: a footprint
## can have cut-outs).
func _reached_tiles(building: ProceduralBuilding, structures: StructureCatalog, every_door: bool = false) -> int:
	var walls: Dictionary[int, bool] = {}
	for piece: Dictionary in building.pieces(false):
		var definition: StructureDefinition = structures.get_definition(str(piece[MapBuildingPlan.KEY_DEFINITION_ID]))
		if definition.is_edge() and not definition.is_door:
			walls[StructureGrid.slot_key(StructureGrid.slot_of(definition.placement, piece[MapBuildingPlan.KEY_TILE] as Vector2i, int(piece[MapBuildingPlan.KEY_ROTATION])))] = true
	var origin: Vector2i = building.definition.origin_tile
	var start: Vector2i = MapBuildingPlan.door_piece(building.definition)[MapBuildingPlan.KEY_TILE]
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var open: Array[Vector2i] = [start]
	if every_door:
		for door: Dictionary in building.extra_doors:
			seen[door[MapBuildingPlan.KEY_TILE] as Vector2i] = true
			open.append(door[MapBuildingPlan.KEY_TILE] as Vector2i)
	while not open.is_empty():
		var tile: Vector2i = open.pop_back()
		for side: int in range(StructureGrid.ROTATION_COUNT):
			var next: Vector2i = tile + StructureGrid.SIDE_DIRECTIONS[side]
			if seen.has(next) or not building.definition.has_tile(next - origin):
				continue
			if walls.has(StructureGrid.slot_key(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, tile, side))):
				continue
			seen[next] = true
			open.append(next)
	return seen.size()


# ------------------------------------------------------------ data

func test_the_shipped_settings_and_loot_tables_are_valid() -> void:
	var settings: ProceduralMapSettings = ProceduralMapSettings.load_or_null()
	assert_eq(settings.validate().size(), 0, "; ".join(settings.validate()))
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.map_content = MapContentDefinition.load_or_null()
	config.procedural_map = settings
	assert_eq(config.validate().size(), 0, "; ".join(config.validate()))
	assert_eq(ProceduralMapGenerator.FIRST_TERRAIN_VERSION, 2, "F-34 is generator version 2")
	assert_eq(ProceduralMapGenerator.GENERATOR_VERSION, 3, "F-35 is generator version 3")
	var types: Dictionary[String, bool] = {}
	var of_f34: int = 0
	for archetype: ProceduralBuildingArchetype in settings.archetypes:
		types[archetype.building_type] = true
		# The kinds F-34 added (F-35 added sheds and garages of plain rooms).
		if archetype.since_version == ProceduralMapGenerator.FIRST_TERRAIN_VERSION:
			of_f34 += 1
			assert_ne(archetype.layout, ProceduralBuildingArchetype.Layout.ROOMS, "%s has a layout of its own" % archetype.archetype_id)
	assert_eq(of_f34, ASKED_TYPES.size() + ADDED_TYPES.size(), "the kinds of F-34 are still shipped")
	for building_type: String in ASKED_TYPES + ADDED_TYPES:
		assert_true(types.has(building_type), "an archetype for %s" % building_type)


func test_settings_that_cannot_work_are_refused() -> void:
	var settings: ProceduralMapSettings = _settings()
	settings.forest_center_tree_percent = ProceduralMapSettings.MAX_TREE_PERCENT + 1
	assert_true(settings.validate().size() > 0, "a forest that could wall a walker in")
	settings = _settings()
	settings.river_half_width_tiles = 0
	assert_true(settings.validate().size() > 0)
	settings = _settings()
	settings.archetype_by_id("supermarket").min_size_tiles = Vector2i(8, 6)
	assert_true(settings.validate().size() > 0, "a market too small for its layout")
	settings = _settings()
	settings.archetype_by_id("police_station").since_version = 1
	assert_true(settings.validate().size() > 0, "a landmark an old generator could not have known")
	settings = _settings()
	settings.archetype_by_id("police_station").special_loot_table_id = "no_such_table"
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.procedural_map = settings
	assert_true(config.validate().size() > 0, "an unknown special loot table")


func test_loot_fits_the_kind_of_building() -> void:
	var tables: LootTableCatalog = CompositionConfig.from_defaults().loot_tables
	var settings: ProceduralMapSettings = _settings()
	var table_of: Dictionary[String, String] = {}
	for archetype: ProceduralBuildingArchetype in settings.archetypes:
		table_of[archetype.building_type] = archetype.loot_table_id
	assert_true(_loot_share(tables, table_of["supermarket"], FOOD_AND_DRINK) >= 0.9, "a supermarket is food and drink, and a few things to cook with")
	assert_true(tables.get_table(table_of["supermarket"]).rolls_min >= 3, "and a lot of it")
	assert_true(_loot_share(tables, table_of["police_station"], [], "melee_") >= 0.15, "a police station has weapons")
	assert_true(_loot_share(tables, table_of["police_station"], ["dev_bandage"]) >= 0.15, "and bandages")
	assert_true(_loot_share(tables, table_of["fire_station"], ["melee_fire_axe", "melee_hatchet"]) >= 0.25, "a fire station has axes")
	assert_true(_loot_share(tables, table_of["fire_station"], ["dev_bandage", "dev_cure"]) >= 0.2, "and medical supplies")
	assert_true(_loot_share(tables, table_of["materials_warehouse"], MATERIALS) >= 0.7, "a materials warehouse is wood, nails, wire and scrap metal")
	assert_true(_loot_share(tables, table_of["factory"], MATERIALS) >= 0.3, "a factory has materials")
	assert_true(_loot_share(tables, table_of["factory"], [], "melee_") >= 0.3, "and tools")
	assert_true(_loot_share(tables, table_of["gun_store"], ["gunpowder", "bullet_casings", "firearm_parts"], "melee_") >= 0.8, "a gun store sells weapons and what guns are made of")
	assert_true(_loot_share(tables, table_of["pharmacy"], ["dev_bandage", "dev_cure", "alcohol"]) >= 0.6, "a pharmacy is medical")
	assert_true(_loot_share(tables, table_of["hospital"], ["dev_bandage", "dev_cure", "alcohol"]) >= 0.6)
	# The hook for F-17: the armoury table of police stations and gun stores.
	for archetype_id: String in ["police_station", "gun_store"]:
		var archetype: ProceduralBuildingArchetype = settings.archetype_by_id(archetype_id)
		assert_eq(archetype.special_loot_table_id, "gen_armory", "%s keeps an armoury" % archetype_id)
		assert_true(archetype.special_containers >= 2)
	assert_true(_loot_share(tables, "gen_armory", [], "melee_") >= 0.5)
	# No table gives an item that does not exist (no invented guns).
	var items: ItemCatalog = CompositionConfig.from_defaults().catalog
	for archetype: ProceduralBuildingArchetype in settings.archetypes:
		for table_id: String in [archetype.loot_table_id, archetype.special_loot_table_id]:
			if table_id.is_empty():
				continue
			for item_id: String in tables.get_table(table_id).item_definition_ids:
				assert_true(items.has(item_id), "%s gives %s" % [table_id, item_id])


# ------------------------------------------------------------ determinism

func test_the_same_seed_gives_the_same_land_and_buildings_in_any_order() -> void:
	var first: ProceduralMapGenerator = _generator()
	var second: ProceduralMapGenerator = _generator()
	assert_eq(first.layout_fingerprint(), second.layout_fingerprint())
	assert_ne(first.layout_fingerprint(), _generator(OTHER_SEED).layout_fingerprint(), "another seed, another map")
	assert_eq(JSON.stringify(first.rivers().summary()), JSON.stringify(second.rivers().summary()))
	var cells: Array[Vector2i] = []
	for cell: Vector2i in first.landmark_cells():
		cells.append(cell)
	for x: int in range(-40, 40, 3):
		cells.append(Vector2i(x, 25))
		cells.append(Vector2i(15, x))
		cells.append(Vector2i(x, x))
	var compared: int = 0
	var backwards: Array[Vector2i] = cells.duplicate()
	backwards.reverse()
	var later: Dictionary[Vector2i, Array] = {}
	for cell: Vector2i in backwards:
		var terrain: ProceduralCellTerrain = second.terrain_of(cell)
		later[cell] = [JSON.stringify(second.plan_cell(cell).summary()), terrain.river, terrain.trees, terrain.ground, terrain.road_sides, terrain.blocked_edge_keys()]
	for cell: Vector2i in cells:
		var terrain: ProceduralCellTerrain = first.terrain_of(cell)
		var now: Array = [JSON.stringify(first.plan_cell(cell).summary()), terrain.river, terrain.trees, terrain.ground, terrain.road_sides, terrain.blocked_edge_keys()]
		if now != later[cell]:
			fail("cell %s differs between two generators of one seed" % str(cell))
		compared += 1
	assert_true(compared > 150)
	var other: ProceduralMapGenerator = _generator(OTHER_SEED)
	assert_ne(JSON.stringify(first.rivers().summary()), JSON.stringify(other.rivers().summary()), "another seed, other rivers")
	assert_ne(JSON.stringify(first.forests()), JSON.stringify(other.forests()))


func test_towns_and_roads_are_where_version_1_put_them() -> void:
	var generator: ProceduralMapGenerator = _generator()
	var towns: Array[Dictionary] = generator.towns()
	assert_eq(towns.size(), 12)
	assert_eq(towns[1][ProceduralMapGenerator.KEY_TOWN_CORNER], Vector2i(17, -19), "the first town away from the start did not move")
	assert_eq(towns[6][ProceduralMapGenerator.KEY_TOWN_CORNER], Vector2i(-28, -3))
	assert_eq(generator.roads().size(), 22)


func test_a_legacy_cell_is_planned_exactly_as_version_1_planned_it() -> void:
	for seed_value: int in V1_PLAN_HASHES:
		var probe: ProceduralMapGenerator = _generator(seed_value)
		var all: Dictionary = {}
		for cell: Vector2i in _all_cells(probe):
			all[cell] = true
		var legacy: ProceduralMapGenerator = _generator(seed_value, all)
		var context: HashingContext = HashingContext.new()
		context.start(HashingContext.HASH_SHA256)
		var trees: int = 0
		var rivers: int = 0
		for cell: Vector2i in _all_cells(legacy):
			context.update(JSON.stringify(legacy.plan_cell(cell).summary()).to_utf8_buffer())
			if cell.x % 4 == 0 and cell.y % 4 == 0:
				var terrain: ProceduralCellTerrain = legacy.terrain_of(cell)
				trees += terrain.trees.size()
				rivers += terrain.river.size()
		assert_eq(context.finish().hex_encode(), V1_PLAN_HASHES[seed_value], "seed %d: every plan is the one generator version 1 gave" % seed_value)
		assert_eq(trees + rivers, 0, "a legacy cell has no tree and no river")


func test_a_legacy_cell_beside_new_cells() -> void:
	var fresh: ProceduralMapGenerator = _generator()
	# A river cell and a landmark cell that become legacy cells.
	var river_cell: Vector2i = Vector2i.ZERO
	for cell: Vector2i in _all_cells(fresh):
		if fresh.terrain_of(cell).water_tile_count() > 200:
			river_cell = cell
			break
	var landmark_cell: Vector2i = fresh.landmark_cells().keys()[0]
	var mixed: ProceduralMapGenerator = _generator(SEED, {river_cell: true, landmark_cell: true})
	assert_true(mixed.is_legacy_cell(river_cell))
	assert_eq(mixed.generator_version_of(river_cell), 1)
	assert_eq(mixed.plan_cell(river_cell).generator_version, 1)
	assert_true(mixed.terrain_of(river_cell).is_plain(), "the river stops at a legacy cell")
	assert_true(mixed.plan_cell(landmark_cell).landmark_archetype_id.is_empty(), "a legacy cell holds no landmark")
	assert_ne(mixed.layout_fingerprint(), fresh.layout_fingerprint(), "the legacy cells are part of what a client must agree on")
	# Everything else is what a fresh world has: towns, roads, the other cells.
	assert_eq(JSON.stringify(mixed.towns()), JSON.stringify(fresh.towns()))
	var neighbour: Vector2i = river_cell + Vector2i(1, 0)
	assert_eq(JSON.stringify(mixed.plan_cell(neighbour).summary()), JSON.stringify(fresh.plan_cell(neighbour).summary()))
	assert_eq(mixed.terrain_of(neighbour).river, fresh.terrain_of(neighbour).river)
	# The border between the legacy cell and water next to it is a bank: the
	# same edges from both cells.
	for side: int in range(StructureGrid.ROTATION_COUNT):
		var other: Vector2i = river_cell + StructureGrid.SIDE_DIRECTIONS[side]
		if mixed.terrain_of(other).water_tile_count() == 0:
			continue
		var mine: Dictionary[int, bool] = {}
		for key: int in mixed.terrain_of(river_cell).blocked_edge_keys():
			mine[key] = true
		assert_true(mine.size() > 0, "the legacy cell blocks its border towards the water")
		var shared: int = 0
		for key: int in mixed.terrain_of(other).blocked_edge_keys():
			if mine.has(key):
				shared += 1
		assert_true(shared > 0)


# ------------------------------------------------------------ buildings

func test_every_kind_stands_on_the_map_and_is_spread_over_it() -> void:
	for seed_value: int in [SEED, OTHER_SEED]:
		var generator: ProceduralMapGenerator = _generator(seed_value)
		var towns_of: Dictionary[String, Dictionary] = {}
		var quadrants_of: Dictionary[String, Dictionary] = {}
		var count_of: Dictionary[String, int] = {}
		var roadside_of: Dictionary[String, int] = {}
		for cell: Vector2i in _all_cells(generator):
			for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
				var building_type: String = building.definition.building_type
				count_of[building_type] = int(count_of.get(building_type, 0)) + 1
				if not towns_of.has(building_type):
					towns_of[building_type] = {}
					quadrants_of[building_type] = {}
				var town: int = generator.town_of(cell)
				if town >= 0:
					towns_of[building_type][town] = true
				else:
					roadside_of[building_type] = int(roadside_of.get(building_type, 0)) + 1
				quadrants_of[building_type][Vector2i(signi(cell.x * 2 + 1), signi(cell.y * 2 + 1))] = true
		print("[f34] seed %d buildings by type: %s" % [seed_value, JSON.stringify(count_of)])
		for building_type: String in ASKED_TYPES + ADDED_TYPES:
			assert_true(int(count_of.get(building_type, 0)) >= 1, "seed %d: a %s stands on the map" % [seed_value, building_type])
		for building_type: String in ASKED_TYPES:
			assert_true(int(count_of.get(building_type, 0)) >= 5, "seed %d: several of %s: %d" % [seed_value, building_type, int(count_of.get(building_type, 0))])
			assert_true((towns_of[building_type] as Dictionary).size() >= 3, "seed %d: %s stands in several towns: %d" % [seed_value, building_type, (towns_of[building_type] as Dictionary).size()])
			assert_true((quadrants_of[building_type] as Dictionary).size() >= 3, "seed %d: %s is spread over the map" % [seed_value, building_type])
		for building_type: String in ["factory", "materials_warehouse", "gas_station"]:
			assert_true(int(roadside_of.get(building_type, 0)) >= 1, "seed %d: a %s stands along a road between towns" % [seed_value, building_type])
		# F-35: a home is a house, a villa, a trailer, an apartment block or a cabin.
		var homes: int = 0
		for home_type: String in NpcHomeSettings.new().home_building_types:
			homes += int(count_of.get(home_type, 0))
		assert_true(homes >= 2500, "seed %d: still a great many homes: %d" % [seed_value, homes])
		assert_true(int(count_of.get("house", 0)) >= 1500, "seed %d: most of them single houses: %d" % [seed_value, int(count_of.get("house", 0))])
		# The home town (the largest) holds every landmark kind.
		for building_type: String in ASKED_TYPES:
			assert_true((towns_of[building_type] as Dictionary).has(0), "seed %d: the home town has a %s" % [seed_value, building_type])


func test_every_new_building_fits_its_block_and_all_its_rooms_can_be_reached() -> void:
	var generator: ProceduralMapGenerator = _generator()
	var structures: StructureCatalog = CompositionConfig.from_defaults().structures
	var settings: ProceduralMapSettings = _settings()
	var checked: Dictionary[String, int] = {}
	var with_special: int = 0
	var extra_doors: int = 0
	var cells: Array[Vector2i] = []
	for cell: Vector2i in generator.landmark_cells():
		cells.append(cell)
	for town_cell: Vector2i in _all_cells(generator):
		if generator.cell_kind(town_cell) == ProceduralMapGenerator.CellKind.TOWN and absi(town_cell.x) < 10 and absi(town_cell.y) < 10:
			cells.append(town_cell)
	for cell: Vector2i in cells:
		var inner: Rect2i = Rect2i(cell * TILES + Vector2i(ROAD_TILES, ROAD_TILES), Vector2i(TILES - 2 * ROAD_TILES, TILES - 2 * ROAD_TILES))
		var footprints: Array[Rect2i] = []
		for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
			var definition: MapBuildingDefinition = building.definition
			var archetype: ProceduralBuildingArchetype = settings.archetype_by_id(building.archetype_id)
			var footprint: Rect2i = building.footprint()
			if not inner.encloses(footprint):
				fail("%s lies in a street or outside its cell" % building.building_id())
			for other: Rect2i in footprints:
				if footprint.grow(1).intersects(other):
					fail("%s touches another building" % building.building_id())
			footprints.append(footprint)
			assert_eq(definition.validate().size(), 0, "; ".join(definition.validate()))
			if archetype.layout == ProceduralBuildingArchetype.Layout.ROOMS:
				continue
			checked[building.archetype_id] = int(checked.get(building.archetype_id, 0)) + 1
			# A home (F-35) can be several households, each with a door of its
			# own: every tile is reached from one of its outer doors.
			var is_home: bool = HOME_LAYOUTS.has(archetype.layout)
			var reached: int = _reached_tiles(building, structures, is_home)
			if reached != definition.tile_count():
				fail("%s (%s): %d of %d tiles can be reached from its door" % [building.building_id(), building.archetype_id, reached, definition.tile_count()])
			if is_home and building.reached_tiles().size() != reached:
				fail("%s (%s): the building says %d tiles are reached, walking gives %d" % [building.building_id(), building.archetype_id, building.reached_tiles().size(), reached])
			# Every piece is in the building; no two pieces share a slot.
			var slots: Dictionary[int, bool] = {}
			var doors: int = 0
			for piece: Dictionary in building.pieces(true):
				var piece_definition: StructureDefinition = structures.get_definition(str(piece[MapBuildingPlan.KEY_DEFINITION_ID]))
				var key: int = StructureGrid.slot_key(StructureGrid.slot_of(piece_definition.placement, piece[MapBuildingPlan.KEY_TILE] as Vector2i, int(piece[MapBuildingPlan.KEY_ROTATION])))
				if slots.has(key) or not definition.has_tile((piece[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile):
					fail("%s: two pieces in one slot, or a piece outside the building" % building.building_id())
				slots[key] = true
				if piece_definition.is_door:
					doors += 1
			assert_eq(doors, building.outer_door_count() + building.interior_door_count(), "%s: its doors are its outer and its interior doors" % building.building_id())
			if not is_home:
				assert_eq(building.extra_doors.size() <= archetype.extra_doors, true)
				extra_doors += building.extra_doors.size()
			assert_true(definition.containers.size() >= archetype.min_containers, "%s has its containers" % building.building_id())
			var special: int = 0
			for placement: MapContainerPlacement in definition.containers:
				if not placement.loot_table_id.is_empty():
					assert_eq(placement.loot_table_id, archetype.special_loot_table_id)
					special += 1
			assert_eq(special, archetype.special_containers, "%s: its locked-away containers" % building.building_id())
			with_special += 1 if special > 0 else 0
			assert_true(NpcHomeLayout.of(definition).is_valid(), "%s gives an NPC a place to stand, sleep and drink" % building.building_id())
	print("[f34] buildings with a layout of their own that were walked: %s" % JSON.stringify(checked))
	for building_type: String in ASKED_TYPES + ADDED_TYPES:
		assert_true(int(checked.get(building_type, 0)) >= 1, "a %s was walked" % building_type)
	assert_true(with_special >= 10 and extra_doors >= 10)


# ------------------------------------------------------------ rivers

func test_rivers_cross_the_map_and_keep_clear_of_the_starting_town() -> void:
	var generator: ProceduralMapGenerator = _generator()
	var rivers: ProceduralRivers = generator.rivers()
	assert_eq(rivers.count(), 2, "the shipped map has two rivers")
	assert_ne(rivers.axis_of(0), rivers.axis_of(1), "one along each axis")
	var summary: Dictionary = generator.terrain_summary()
	print("[f34] shipped terrain: %s; forests %d" % [JSON.stringify(summary), generator.forests().size()])
	assert_true(int(summary[ProceduralMapGenerator.KEY_TERRAIN_WATER_TILES]) > 40000, "kilometres of water")
	assert_true(int(summary[ProceduralMapGenerator.KEY_TERRAIN_BRIDGE_TILES]) > 500)
	for river: int in range(rivers.count()):
		var reserved_tiles: int = roundi(_settings().reserved_half_extent_m / MODULE_M)
		for along: int in range(-2000, 2000):
			var middle: int = rivers.middle_at(river, along)
			assert_true(absi(middle) > reserved_tiles + 5 or absi(along) > reserved_tiles + 5, "the river keeps out of the starting town")
			if absi(middle) <= reserved_tiles + 5 and absi(along) <= reserved_tiles + 5:
				return
			var tile: Vector2i = Vector2i(middle, along) if rivers.axis_of(river) == ProceduralRivers.AXIS_Z else Vector2i(along, middle)
			if rivers.kind_at(tile) == ProceduralRivers.LAND:
				fail("river %d has no water in its middle at line %d" % [river, along])
				return
	# The mask of a cell, the tile query and the pure river agree.
	var compared: int = 0
	for cell: Vector2i in [Vector2i(15, -20), Vector2i(14, 3), Vector2i(-20, 25), Vector2i(16, 25)]:
		var mask: PackedByteArray = generator.river_mask(cell)
		for x: int in range(0, TILES, 7):
			for z: int in range(0, TILES, 7):
				var kind: int = mask[x + z * TILES] if not mask.is_empty() else ProceduralRivers.LAND
				assert_eq(generator.river_kind_at(cell * TILES + Vector2i(x, z)), kind)
				compared += 1
	assert_true(compared > 100)


func test_no_building_and_no_zombie_stands_in_a_river_and_no_tree_blocks_a_door() -> void:
	var generator: ProceduralMapGenerator = _generator()
	var river_cells_with_buildings: int = 0
	var trees: int = 0
	for cell: Vector2i in _all_cells(generator):
		var kind: int = generator.cell_kind(cell)
		if kind == ProceduralMapGenerator.CellKind.OUTSIDE or kind == ProceduralMapGenerator.CellKind.RESERVED:
			assert_true(generator.terrain_of(cell).is_plain(), "nothing in the starting town or outside the map")
			continue
		if posmod(cell.x + cell.y, 3) != 0 and generator.river_mask(cell).is_empty():
			continue
		var plan: ProceduralCellPlan = generator.plan_cell(cell)
		var terrain: ProceduralCellTerrain = generator.terrain_of(cell, plan)
		var first: Vector2i = cell * TILES
		if terrain.has_river() and not plan.buildings.is_empty():
			river_cells_with_buildings += 1
		var tree_at: Dictionary[int, bool] = {}
		for index: int in terrain.trees:
			if tree_at.has(index):
				fail("two trees on one tile in %s" % str(cell))
			tree_at[index] = true
			if terrain.has_river() and terrain.river[index] != ProceduralRivers.LAND:
				fail("a tree in the river in %s" % str(cell))
			var local: Vector2i = Vector2i(index % TILES, index / TILES)
			if kind != ProceduralMapGenerator.CellKind.WILD and (local.x < ROAD_TILES or local.y < ROAD_TILES or local.x >= TILES - ROAD_TILES or local.y >= TILES - ROAD_TILES):
				fail("a tree in a street in %s" % str(cell))
		trees += terrain.trees.size()
		for building: ProceduralBuilding in plan.buildings:
			var around: Rect2i = building.footprint().grow(1)
			for x: int in range(around.position.x, around.end.x):
				for z: int in range(around.position.y, around.end.y):
					var local: Vector2i = Vector2i(x, z) - first
					var index: int = local.x + local.y * TILES
					if terrain.has_river() and terrain.river[index] != ProceduralRivers.LAND:
						fail("%s stands in or at a river" % building.building_id())
					if tree_at.has(index):
						fail("a tree stands against %s" % building.building_id())
		for position: Vector3 in plan.zombie_positions:
			var local: Vector2i = generator.tile_at(position) - first
			if tree_at.has(local.x + local.y * TILES) or (terrain.has_river() and terrain.river[local.x + local.y * TILES] != ProceduralRivers.LAND):
				fail("a zombie of %s stands in a tree or a river" % str(cell))
	assert_true(river_cells_with_buildings >= 5, "a river runs through towns: %d cells" % river_cells_with_buildings)
	assert_true(trees > 50000)


## Walks from tile to tile over everything that is not blocked (the same
## edges the server blocks) inside a window of cells; returns the tiles
## reached.
func _flood(generator: ProceduralMapGenerator, from: Vector2i, low_cell: Vector2i, high_cell: Vector2i) -> Dictionary[Vector2i, bool]:
	var blocked: Dictionary[int, bool] = {}
	for x: int in range(low_cell.x, high_cell.x + 1):
		for z: int in range(low_cell.y, high_cell.y + 1):
			for key: int in generator.terrain_of(Vector2i(x, z)).blocked_edge_keys():
				blocked[key] = true
	var window: Rect2i = Rect2i(low_cell * TILES, (high_cell - low_cell + Vector2i.ONE) * TILES)
	var seen: Dictionary[Vector2i, bool] = {from: true}
	var open: Array[Vector2i] = [from]
	while not open.is_empty():
		var tile: Vector2i = open.pop_back()
		for side: int in range(StructureGrid.ROTATION_COUNT):
			var next: Vector2i = tile + StructureGrid.SIDE_DIRECTIONS[side]
			if seen.has(next) or not window.has_point(next) or blocked.has(StructureGrid.slot_key(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, tile, side))):
				continue
			seen[next] = true
			open.append(next)
	return seen


func test_a_river_is_crossed_on_bridges_only() -> void:
	var settings: ProceduralMapSettings = _settings()
	var generator: ProceduralMapGenerator = _generator(SEED, {}, settings)
	var rivers: ProceduralRivers = generator.rivers()
	# A window of the open country around the first river, between two of its
	# footbridges... and one with a footbridge in it.
	var river: int = 0 if rivers.axis_of(0) == ProceduralRivers.AXIS_Z else 1
	var crossed: int = 0
	var uncrossed: int = 0
	for along_cell: int in range(-38, 38):
		var middle: int = rivers.middle_at(river, along_cell * TILES + 25)
		var cell: Vector2i = Vector2i(floori(float(middle) / float(TILES)), along_cell)
		var low: Vector2i = cell - Vector2i(2, 0)
		var high: Vector2i = cell + Vector2i(2, 0)
		# Not where the other river comes near (its water is no way across).
		var other_middle: int = rivers.middle_at(1 - river, middle)
		var wild: bool = absi(floori(float(other_middle) / float(TILES)) - along_cell) > 3
		var bridges: int = 0
		for x: int in range(low.x, high.x + 1):
			wild = wild and generator.cell_kind(Vector2i(x, along_cell)) == ProceduralMapGenerator.CellKind.WILD
			bridges += generator.terrain_of(Vector2i(x, along_cell)).bridge_tile_count()
		if not wild:
			continue
		var west: Vector2i = Vector2i(middle - 40, along_cell * TILES + 25)
		var east: Vector2i = Vector2i(middle + 40, along_cell * TILES + 25)
		assert_false(generator.same_bank(Vector3(west.x, 0.0, west.y), Vector3(east.x, 0.0, east.y)), "the two sides are two banks")
		assert_true(generator.same_bank(Vector3(west.x, 0.0, west.y), Vector3(west.x - 60.0, 0.0, west.y)), "two places on one side are on one bank")
		var reached: Dictionary[Vector2i, bool] = _flood(generator, _free_near(generator, west), low, high)
		var over: bool = reached.has(_free_near(generator, east))
		if bridges > 0:
			assert_true(over, "row %d: the footbridge leads across" % along_cell)
			crossed += 1
		else:
			assert_false(over, "row %d: without a bridge nobody crosses the river" % along_cell)
			uncrossed += 1
		for tile: Vector2i in reached:
			if generator.river_kind_at(tile) == ProceduralRivers.WATER:
				fail("row %d: a walker reached a water tile" % along_cell)
				return
	assert_true(crossed >= 2 and uncrossed >= 5, "rows with and without a bridge were walked: %d, %d" % [crossed, uncrossed])
	# Where a street of a town crosses a river there is a bridge as wide as
	# the street, on both sides of the cell border.
	var street_bridges: int = 0
	for cell: Vector2i in _all_cells(generator):
		if generator.cell_kind(cell) != ProceduralMapGenerator.CellKind.TOWN:
			continue
		var mask: PackedByteArray = generator.river_mask(cell)
		if mask.is_empty():
			continue
		for strip: int in range(ROAD_TILES):
			for along: int in range(TILES):
				for index: int in [along + strip * TILES, along + (TILES - 1 - strip) * TILES, strip + along * TILES, TILES - 1 - strip + along * TILES]:
					if mask[index] == ProceduralRivers.WATER:
						fail("water in a street of town cell %s" % str(cell))
						return
					street_bridges += 1 if mask[index] == ProceduralRivers.BRIDGE else 0
	assert_true(street_bridges > 200, "streets cross the river on bridges: %d tiles" % street_bridges)


## A tile without a tree at or next to `tile`.
func _free_near(generator: ProceduralMapGenerator, tile: Vector2i) -> Vector2i:
	for offset: int in range(0, 6):
		var candidate: Vector2i = tile + Vector2i(0, offset)
		var cell: Vector2i = Vector2i(floori(float(candidate.x) / float(TILES)), floori(float(candidate.y) / float(TILES)))
		var local: Vector2i = candidate - cell * TILES
		if generator.terrain_of(cell).kind_at(local) == ProceduralCellTerrain.LAND:
			return candidate
	return tile


# ------------------------------------------------------------ forests

func test_forests_are_dense_but_can_be_walked_through() -> void:
	var generator: ProceduralMapGenerator = _generator()
	var settings: ProceduralMapSettings = _settings()
	assert_true(generator.forests().size() >= 10)
	var forest_cells: Array[Vector2i] = []
	var open_trees: int = 0
	var open_cells: int = 0
	var parks: int = 0
	for cell: Vector2i in _all_cells(generator):
		var terrain: ProceduralCellTerrain = generator.terrain_of(cell)
		var kind: int = generator.cell_kind(cell)
		if terrain.ground == ProceduralCellTerrain.Ground.FOREST:
			assert_ne(kind, ProceduralMapGenerator.CellKind.TOWN, "no forest in a town")
			forest_cells.append(cell)
			assert_true(terrain.trees.size() * 100 <= TILES * TILES * settings.forest_center_tree_percent, "never denser than the setting")
		elif kind == ProceduralMapGenerator.CellKind.WILD:
			open_cells += 1
			open_trees += terrain.trees.size()
			assert_true(terrain.trees.size() <= settings.field_trees_per_cell_max, "open land has a few lone trees")
		elif kind == ProceduralMapGenerator.CellKind.TOWN and terrain.trees.size() >= settings.park_trees_min and generator.plan_cell(cell).buildings.is_empty():
			parks += 1
	assert_true(forest_cells.size() >= 400, "forests cover a good part of the map: %d cells" % forest_cells.size())
	assert_true(forest_cells.size() <= 3200, "but not most of it")
	assert_true(open_cells >= 1000, "and there is open land: %d cells" % open_cells)
	assert_true(parks >= 10, "some empty town blocks are parks: %d" % parks)
	# The densest forest cell and the cells around it: every free tile of the
	# middle cell can be walked to from its first free tile, and so can the
	# cells around it (nobody is walled in by trees).
	var densest: Vector2i = forest_cells[0]
	for cell: Vector2i in forest_cells:
		if generator.terrain_of(cell).trees.size() > generator.terrain_of(densest).trees.size() and generator.river_mask(cell).is_empty():
			densest = cell
	var terrain: ProceduralCellTerrain = generator.terrain_of(densest)
	assert_true(terrain.trees.size() >= 250, "a dense forest cell: %d trees" % terrain.trees.size())
	var start: Vector2i = _free_near(generator, densest * TILES + Vector2i(25, 25))
	var reached: Dictionary[Vector2i, bool] = _flood(generator, start, densest - Vector2i.ONE, densest + Vector2i.ONE)
	var free_tiles: int = 0
	var walled_in: int = 0
	for x: int in range(-1, 2):
		for z: int in range(-1, 2):
			var cell: Vector2i = densest + Vector2i(x, z)
			var around: ProceduralCellTerrain = generator.terrain_of(cell)
			if around.has_river():
				continue
			for index: int in range(TILES * TILES):
				if around.trees.has(index):
					continue
				free_tiles += 1
				if not reached.has(around.tile_of_index(index)):
					walled_in += 1
	assert_true(free_tiles > 15000)
	assert_true(walled_in * 1000 <= free_tiles, "at most one free tile in a thousand is walled in by trees: %d of %d" % [walled_in, free_tiles])
	# A tree tile blocks all four of its sides and is a tile nothing is built on.
	var tree_tile: Vector2i = terrain.tile_of_index(terrain.trees[0])
	var edges: PackedInt64Array = terrain.blocked_edge_keys()
	for side: int in range(StructureGrid.ROTATION_COUNT):
		assert_true(edges.has(StructureGrid.slot_key(StructureGrid.slot_of(StructureDefinition.Placement.EDGE, tree_tile, side))))
	assert_true(terrain.blocked_tile_keys().has(StructureGrid.slot_key(Vector3i(tree_tile.x, tree_tile.y, StructureGrid.Layer.TILE))))
	assert_eq(terrain.kind_at(tree_tile - densest * TILES), ProceduralCellTerrain.TREE)


func test_a_small_map_has_no_river_but_still_works() -> void:
	var small: ProceduralMapGenerator = ProceduralMapGenerator.new(_settings(), SEED, CELL_M, Vector2(-500.0, -500.0), Vector2(500.0, 500.0), 500.0, MODULE_M)
	assert_true(small.is_usable())
	assert_eq(small.rivers().count(), 0, "no room to keep a river clear of the starting town")
	assert_true(small.same_bank(Vector3(-400.0, 0.0, 0.0), Vector3(400.0, 0.0, 0.0)))
	var buildings: int = 0
	for cell: Vector2i in _all_cells(small):
		buildings += small.plan_cell(cell).buildings.size()
		assert_false(small.terrain_of(cell).has_river())
	assert_true(buildings > 50)
