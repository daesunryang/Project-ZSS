extends TestCase
## F-35 (docs/09 §15.3.3): the generated map as pure data, version 3. The
## world is 8 km wide; the 4 km square of versions 1 and 2 keeps its towns,
## roads, rivers and landmarks and new land lies around it; towns have
## districts (centre, villa blocks, single houses, a trailer park, an
## industrial edge); homes have many footprints and room plans, every tile
## of each can be walked to from an outer door; a cell made by version 2 is
## planned exactly as version 2 planned it. No world, no nodes. In a world:
## procedural_map_wide_world_test.gd.

const SEED: int = 20261123
const OTHER_SEED: int = 777
const CELL_M: float = 50.0
const HALF_M: float = 4000.0
const CORE_HALF_M: float = 2000.0
const MODULE_M: float = 1.0
const TILES: int = 50
const ROAD_TILES: int = 3
## Every plan (and the land) of generator version 2, hashed on main before
## F-35 (commit dcf90bd) for a 4 km world: sha256 over the JSON of
## plan_cell(cell).summary() of every cell, x then z; and over
## [x, z, ground, road_sides, trees] plus the river mask of every cell.
const V2_PLAN_HASHES: Dictionary[int, String] = {
	20261123: "8bcdc449a36c7ae30b6943c90aeb07d3a7af21bdc2fc17b0b42f85eb5a7c289a",
	777: "2a49a593fa266bc0241f0920a4f347e6565f383bbc98b692b11ab08648bf839a",
}
const V2_LAND_HASHES: Dictionary[int, String] = {
	20261123: "83d6db7166bb22d4fe8dd4a166d966ab9155444e7bf0812d1cf3bf4edbe7eb79",
	777: "184eecdd1b4af226d4350aa51a56c0961fc655f60462fc4fd76d73b56812c7de",
}
const HOME_TYPES: PackedStringArray = ["house", "villa", "trailer", "apartment", "cabin"]
const NEW_HOME_ARCHETYPES: PackedStringArray = ["starter_house", "bungalow", "ranch_house", "narrow_house", "wide_house", "l_house", "t_house", "u_house", "z_house", "duplex", "villa_pair", "villa_row", "villa_l", "villa_block", "apartment_block", "apartment_slab", "trailer_single", "trailer_double", "forest_cabin", "hunting_lodge", "farmhouse_l"]
const OTHER_NEW_ARCHETYPES: PackedStringArray = ["garage", "yard_shed", "workshop", "storage_depot", "repair_garage"]
## The kinds that must stand in every quarter of the map.
const SPREAD_ARCHETYPES: PackedStringArray = ["trailer_single", "trailer_double", "villa_pair", "villa_row", "apartment_block", "l_house", "t_house", "u_house", "z_house", "duplex", "garage", "forest_cabin"]

## One scan of the whole default map, shared by the tests of this file.
var _scan: Dictionary = {}


func _settings() -> ProceduralMapSettings:
	return (ProceduralMapSettings.load_or_null() as ProceduralMapSettings).duplicate(true) as ProceduralMapSettings


func _generator(seed_value: int = SEED, legacy: Dictionary = {}, half_m: float = HALF_M, as_version: int = ProceduralMapGenerator.GENERATOR_VERSION) -> ProceduralMapGenerator:
	return ProceduralMapGenerator.new(_settings(), seed_value, CELL_M, Vector2(-half_m, -half_m), Vector2(half_m, half_m), half_m, MODULE_M, legacy, as_version)


func _all_cells(generator: ProceduralMapGenerator) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x: int in range(generator.min_cell().x, generator.max_cell().x + 1):
		for z: int in range(generator.min_cell().y, generator.max_cell().y + 1):
			cells.append(Vector2i(x, z))
	return cells


## {generator, plans: {cell: plan} of the cells that hold a building}.
func _scanned() -> Dictionary:
	if _scan.is_empty():
		var generator: ProceduralMapGenerator = _generator()
		var plans: Dictionary[Vector2i, ProceduralCellPlan] = {}
		for cell: Vector2i in _all_cells(generator):
			var plan: ProceduralCellPlan = generator.plan_cell(cell)
			if not plan.buildings.is_empty():
				plans[cell] = plan
		_scan = {"generator": generator, "plans": plans}
	return _scan


func _archetype_zone(settings: ProceduralMapSettings, archetype_id: String) -> int:
	return settings.archetype_by_id(archetype_id).zone


func test_the_shipped_world_is_8_km_wide_and_its_settings_are_valid() -> void:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	assert_eq(config.gameplay.world_half_extent_m, HALF_M, "the shipped world is 8 km x 8 km")
	assert_eq(config.world_cells.bounds_max_m - config.world_cells.bounds_min_m, Vector2(2.0 * HALF_M, 2.0 * HALF_M))
	assert_eq(ProceduralMapGenerator.GENERATOR_VERSION, 3)
	var settings: ProceduralMapSettings = _settings()
	assert_eq(settings.validate(), PackedStringArray())
	assert_eq(settings.core_half_extent_m, CORE_HALF_M, "the square of versions 1 and 2")
	for archetype_id: String in NEW_HOME_ARCHETYPES + OTHER_NEW_ARCHETYPES:
		var archetype: ProceduralBuildingArchetype = settings.archetype_by_id(archetype_id)
		assert_true(archetype != null, "archetype %s is shipped" % archetype_id)
		if archetype != null:
			assert_eq(archetype.since_version, 3, "%s is new in version 3" % archetype_id)
			if NEW_HOME_ARCHETYPES.has(archetype_id):
				assert_true(HOME_TYPES.has(archetype.building_type), "%s is a home" % archetype_id)
	var homes: NpcHomeSettings = config.npc_homes
	for home_type: String in HOME_TYPES:
		assert_true(homes.home_building_types.has(home_type), "an NPC can live in a %s" % home_type)
	var generator: ProceduralMapGenerator = _scanned()["generator"]
	assert_eq(generator.min_cell(), Vector2i(-80, -80))
	assert_eq(generator.max_cell(), Vector2i(79, 79))
	assert_eq(generator.core_min_cell(), Vector2i(-40, -40))
	assert_eq(generator.core_max_cell(), Vector2i(39, 39))


func test_settings_that_cannot_work_are_refused() -> void:
	var settings: ProceduralMapSettings = _settings()
	settings.archetype_by_id("l_house").layout = ProceduralBuildingArchetype.Layout.ROOMS
	assert_true(not settings.validate().is_empty(), "a cut-out needs the house layout")
	settings = _settings()
	settings.archetype_by_id("t_house").min_size_tiles = Vector2i(7, 6)
	assert_true(not settings.validate().is_empty(), "too small for a T")
	settings = _settings()
	settings.archetype_by_id("villa_pair").since_version = 2
	assert_true(not settings.validate().is_empty(), "a district zone is unknown to version 2")
	settings = _settings()
	settings.archetype_by_id("duplex").door_on_long_side = false
	assert_true(not settings.validate().is_empty())
	settings = _settings()
	settings.max_edge_pieces_per_cell = 0
	assert_true(not settings.validate().is_empty())
	settings = _settings()
	var kept: Array[ProceduralBuildingArchetype] = []
	for archetype: ProceduralBuildingArchetype in settings.archetypes:
		if archetype.zone != ProceduralBuildingArchetype.Zone.TRAILER:
			kept.append(archetype)
	settings.archetypes = kept
	assert_true(not settings.validate().is_empty(), "every district zone needs an archetype")


func test_the_same_seed_gives_the_same_map_in_any_order() -> void:
	var first: ProceduralMapGenerator = _generator()
	var second: ProceduralMapGenerator = _generator()
	assert_eq(first.layout_fingerprint(), second.layout_fingerprint())
	assert_true(first.layout_fingerprint() != _generator(OTHER_SEED).layout_fingerprint())
	var cells: Array[Vector2i] = []
	for town: Dictionary in first.towns():
		var corner: Vector2i = town[ProceduralMapGenerator.KEY_TOWN_CORNER]
		for offset: Vector2i in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-2, -2), Vector2i(2, -1), Vector2i(0, 3)]:
			cells.append(corner + offset)
	var forward: Array[String] = []
	for cell: Vector2i in cells:
		forward.append(JSON.stringify(first.plan_cell(cell).summary()) + JSON.stringify(Array(first.terrain_of(cell).trees)))
	for index: int in range(cells.size() - 1, -1, -1):
		var cell: Vector2i = cells[index]
		assert_eq(JSON.stringify(second.plan_cell(cell).summary()) + JSON.stringify(Array(second.terrain_of(cell).trees)), forward[index], "cell %s" % str(cell))
	var other: ProceduralMapGenerator = _generator(OTHER_SEED)
	var different: int = 0
	for index: int in range(cells.size()):
		if JSON.stringify(other.plan_cell(cells[index]).summary()) != forward[index].substr(0, forward[index].rfind("[")):
			different += 1
	assert_true(different > cells.size() / 2, "another seed is another map")


func test_a_generator_that_works_as_version_2_gives_what_version_2_gave() -> void:
	for seed_value: int in V2_PLAN_HASHES:
		var old: ProceduralMapGenerator = _generator(seed_value, {}, CORE_HALF_M, 2)
		assert_eq(old.version(), 2)
		var plans: HashingContext = HashingContext.new()
		plans.start(HashingContext.HASH_SHA256)
		var land: HashingContext = HashingContext.new()
		land.start(HashingContext.HASH_SHA256)
		for cell: Vector2i in _all_cells(old):
			var plan: ProceduralCellPlan = old.plan_cell(cell)
			plans.update(JSON.stringify(plan.summary()).to_utf8_buffer())
			var terrain: ProceduralCellTerrain = old.terrain_of(cell, plan)
			land.update(JSON.stringify([cell.x, cell.y, terrain.ground, terrain.road_sides, Array(terrain.trees)]).to_utf8_buffer())
			if not terrain.river.is_empty():
				land.update(terrain.river)
		assert_eq(plans.finish().hex_encode(), V2_PLAN_HASHES[seed_value], "seed %d: every plan is the one generator version 2 gave" % seed_value)
		assert_eq(land.finish().hex_encode(), V2_LAND_HASHES[seed_value], "seed %d: so are the rivers and the trees" % seed_value)


func test_a_legacy_cell_of_version_2_is_planned_exactly_as_version_2_planned_it() -> void:
	for seed_value: int in V2_PLAN_HASHES:
		var old: ProceduralMapGenerator = _generator(seed_value, {}, CORE_HALF_M, 2)
		var all: Dictionary = {}
		for cell: Vector2i in _all_cells(old):
			all[cell] = 2
		var wide: ProceduralMapGenerator = _generator(seed_value, all)
		assert_eq(wide.version(), 3)
		var plans: HashingContext = HashingContext.new()
		plans.start(HashingContext.HASH_SHA256)
		var same_land: bool = true
		for cell: Vector2i in _all_cells(old):
			assert_eq(wide.generator_version_of(cell), 2)
			plans.update(JSON.stringify(wide.plan_cell(cell).summary()).to_utf8_buffer())
			if (cell.x + cell.y) % 5 == 0:
				var was: ProceduralCellTerrain = old.terrain_of(cell)
				var now: ProceduralCellTerrain = wide.terrain_of(cell)
				same_land = same_land and was.trees == now.trees and was.river == now.river and was.ground == now.ground
		assert_eq(plans.finish().hex_encode(), V2_PLAN_HASHES[seed_value], "seed %d: the 4 km world of version 2, cell by cell, in the 8 km world" % seed_value)
		assert_true(same_land, "seed %d: with the rivers and the trees it had" % seed_value)
		# Outside the old square the world is new.
		assert_eq(wide.generator_version_of(Vector2i(60, 60)), 3)
		assert_eq(wide.district_of(Vector2i(0, 6)), ProceduralMapGenerator.District.NONE, "a legacy cell has no district")


func test_legacy_cells_of_both_older_versions_side_by_side() -> void:
	var probe: ProceduralMapGenerator = _generator()
	var corner: Vector2i = probe.towns()[1][ProceduralMapGenerator.KEY_TOWN_CORNER]
	var first: Vector2i = corner
	var second: Vector2i = corner + Vector2i(1, 0)
	var third: Vector2i = corner + Vector2i(-1, 0)
	var wide: ProceduralMapGenerator = _generator(SEED, {first: 1, second: 2})
	assert_eq(wide.legacy_versions(), {first: 1, second: 2})
	assert_eq(wide.plan_cell(first).generator_version, 1)
	assert_eq(wide.plan_cell(second).generator_version, 2)
	assert_eq(wide.plan_cell(third).generator_version, 3)
	var only_first: ProceduralMapGenerator = _generator(SEED, {first: true}, CORE_HALF_M, 2)
	assert_eq(JSON.stringify(wide.plan_cell(first).summary()), JSON.stringify(only_first.plan_cell(first).summary()))
	assert_eq(JSON.stringify(wide.plan_cell(second).summary()), JSON.stringify(only_first.plan_cell(second).summary()))
	assert_true(wide.terrain_of(first).trees.is_empty(), "a cell of version 1 has no tree")
	assert_true(wide.layout_fingerprint() != probe.layout_fingerprint(), "the legacy cells are part of the fingerprint")
	assert_true(wide.layout_fingerprint() != _generator(SEED, {first: 2, second: 2}).layout_fingerprint(), "and so are their versions")


func test_the_old_square_keeps_its_towns_roads_and_landmarks_and_new_land_lies_around_it() -> void:
	var old: ProceduralMapGenerator = _generator(SEED, {}, CORE_HALF_M, 2)
	var wide: ProceduralMapGenerator = _scanned()["generator"]
	var old_towns: Array[Dictionary] = old.towns()
	var towns: Array[Dictionary] = wide.towns()
	assert_true(towns.size() >= old_towns.size() + 15, "many more towns (%d, %d of them in the old square)" % [towns.size(), old_towns.size()])
	for index: int in range(old_towns.size()):
		assert_eq(towns[index], old_towns[index], "town %d is where it was" % index)
	for index: int in range(old_towns.size(), towns.size()):
		var corner: Vector2i = towns[index][ProceduralMapGenerator.KEY_TOWN_CORNER]
		var reach: int = ceili(float(towns[index][ProceduralMapGenerator.KEY_TOWN_RADIUS_M]) / CELL_M)
		assert_true(absi(corner.x) + 0 >= 40 or absi(corner.y) >= 40, "town %d lies outside the old square" % index)
		assert_true(corner.x - reach >= -80 and corner.x + reach <= 80 and corner.y - reach >= -80 and corner.y + reach <= 80, "and inside the map")
	var old_roads: Array[Dictionary] = old.roads()
	var roads: Array[Dictionary] = wide.roads()
	assert_true(roads.size() > old_roads.size())
	for index: int in range(old_roads.size()):
		assert_eq(roads[index], old_roads[index])
	for x: int in range(-40, 40):
		for z: int in range(-40, 40):
			assert_eq(wide.town_of(Vector2i(x, z)), old.town_of(Vector2i(x, z)))
	var old_landmarks: Dictionary = old.landmark_cells()
	var landmarks: Dictionary = wide.landmark_cells()
	for cell: Vector2i in old_landmarks:
		assert_eq(landmarks.get(cell, ""), old_landmarks[cell], "the landmark of %s is where it was" % str(cell))
	assert_true(landmarks.size() > old_landmarks.size() * 2, "the new towns have landmarks of their own")
	# The rivers of the old square run on to the new edge; new rivers lie outside it.
	assert_eq(old.rivers().count(), 2)
	assert_eq(wide.rivers().count(), 4)
	for river: int in range(2):
		assert_eq(wide.rivers().middle_at(river, 1234), old.rivers().middle_at(river, 1234))
		var far: int = wide.rivers().middle_at(river, 3990)
		var tile: Vector2i = Vector2i(far, 3990) if wide.rivers().axis_of(river) == ProceduralRivers.AXIS_Z else Vector2i(3990, far)
		assert_eq(wide.rivers().kind_at(tile) != ProceduralRivers.LAND, true, "river %d reaches the new edge" % river)
	for river: int in range(2, 4):
		for along: int in range(-4000, 4000, 37):
			assert_true(absi(wide.rivers().middle_at(river, along)) > 2000, "a new river stays outside the old square")
	var forests_outside: int = 0
	for forest: Dictionary in wide.forests():
		var corner: Vector2i = forest[ProceduralMapGenerator.KEY_FOREST_CORNER]
		if absi(corner.x) > 40 or absi(corner.y) > 40:
			forests_outside += 1
	assert_eq(wide.forests().size() - forests_outside, old.forests().size())
	assert_true(forests_outside >= 30, "forests outside the old square (%d)" % forests_outside)


func test_the_map_has_far_more_buildings_and_homes_of_every_kind_in_every_quarter() -> void:
	var plans: Dictionary[Vector2i, ProceduralCellPlan] = _scanned()["plans"]
	var by_archetype: Dictionary[String, int] = {}
	var by_type: Dictionary[String, int] = {}
	var quarters: Dictionary[String, int] = {}
	var buildings: int = 0
	for cell: Vector2i in plans:
		for building: ProceduralBuilding in plans[cell].buildings:
			buildings += 1
			by_archetype[building.archetype_id] = int(by_archetype.get(building.archetype_id, 0)) + 1
			by_type[building.definition.building_type] = int(by_type.get(building.definition.building_type, 0)) + 1
			quarters[building.archetype_id] = int(quarters.get(building.archetype_id, 0)) | (1 << ((1 if cell.x >= 0 else 0) + (2 if cell.y >= 0 else 0)))
	print("[f35] buildings %d in %d cells; by type %s" % [buildings, plans.size(), JSON.stringify(by_type)])
	print("[f35] by archetype %s" % JSON.stringify(by_archetype))
	assert_true(buildings >= 12000, "far more buildings than the 4 km map had (%d)" % buildings)
	var homes: int = 0
	for home_type: String in HOME_TYPES:
		homes += int(by_type.get(home_type, 0))
	assert_true(homes >= 9000, "homes (%d)" % homes)
	assert_true(int(by_type.get("trailer", 0)) >= 300, "trailers (%d)" % int(by_type.get("trailer", 0)))
	assert_true(int(by_type.get("villa", 0)) >= 1000, "villas (%d)" % int(by_type.get("villa", 0)))
	assert_true(int(by_type.get("apartment", 0)) >= 20, "apartment blocks (%d)" % int(by_type.get("apartment", 0)))
	assert_true(int(by_type.get("cabin", 0)) >= 20, "cabins (%d)" % int(by_type.get("cabin", 0)))
	for archetype_id: String in NEW_HOME_ARCHETYPES + OTHER_NEW_ARCHETYPES:
		assert_true(int(by_archetype.get(archetype_id, 0)) >= 10, "%s stands on the map (%d)" % [archetype_id, int(by_archetype.get(archetype_id, 0))])
	for archetype_id: String in SPREAD_ARCHETYPES:
		assert_eq(int(quarters.get(archetype_id, 0)), 15, "%s stands in every quarter of the map" % archetype_id)
	# The kinds of F-34 are still there.
	for landmark: String in ["supermarket", "gun_store", "police_station", "fire_station", "factory", "materials_warehouse", "pharmacy", "gas_station", "school", "church", "hospital"]:
		assert_true(int(by_archetype.get(landmark, 0)) >= 3, "%s (%d)" % [landmark, int(by_archetype.get(landmark, 0))])


func test_homes_stand_in_their_districts() -> void:
	var generator: ProceduralMapGenerator = _scanned()["generator"]
	var plans: Dictionary[Vector2i, ProceduralCellPlan] = _scanned()["plans"]
	var settings: ProceduralMapSettings = _settings()
	var district_cells: Dictionary[int, int] = {}
	var towns_with: Dictionary[int, Dictionary] = {}
	for cell: Vector2i in _all_cells(generator):
		var district: int = generator.district_of(cell)
		if district == ProceduralMapGenerator.District.NONE:
			assert_true(generator.cell_kind(cell) != ProceduralMapGenerator.CellKind.TOWN, "every town cell has a district")
			continue
		district_cells[district] = int(district_cells.get(district, 0)) + 1
		var town: int = generator.town_of(cell)
		if not towns_with.has(district):
			towns_with[district] = {}
		towns_with[district][town] = true
	print("[f35] district cells %s" % JSON.stringify(district_cells))
	var large_towns: int = 0
	for town: Dictionary in generator.towns():
		if float(town[ProceduralMapGenerator.KEY_TOWN_RADIUS_M]) >= settings.district_min_town_radius_m:
			large_towns += 1
			var index: int = int(town[ProceduralMapGenerator.KEY_TOWN_INDEX])
			for district: int in [ProceduralMapGenerator.District.VILLA, ProceduralMapGenerator.District.DETACHED, ProceduralMapGenerator.District.TRAILER, ProceduralMapGenerator.District.INDUSTRIAL]:
				assert_true((towns_with[district] as Dictionary).has(index), "town %d has district %d" % [index, district])
	assert_true(large_towns >= 10)
	assert_true((towns_with[ProceduralMapGenerator.District.TRAILER] as Dictionary).size() > large_towns, "some villages have a trailer park too")
	# What stands where.
	var allowed: Dictionary[int, PackedInt32Array] = {
		ProceduralBuildingArchetype.Zone.TRAILER: [ProceduralMapGenerator.District.TRAILER],
		ProceduralBuildingArchetype.Zone.VILLA: [ProceduralMapGenerator.District.VILLA, ProceduralMapGenerator.District.CENTER],
		ProceduralBuildingArchetype.Zone.APARTMENT: [ProceduralMapGenerator.District.CENTER],
		ProceduralBuildingArchetype.Zone.DETACHED: [ProceduralMapGenerator.District.DETACHED, ProceduralMapGenerator.District.CENTER],
		ProceduralBuildingArchetype.Zone.OUTBUILDING: [ProceduralMapGenerator.District.DETACHED, ProceduralMapGenerator.District.CENTER],
		ProceduralBuildingArchetype.Zone.INDUSTRIAL: [ProceduralMapGenerator.District.INDUSTRIAL],
	}
	var trailer_cells: Array[int] = []
	var villa_cells: Array[int] = []
	for cell: Vector2i in plans:
		var plan: ProceduralCellPlan = plans[cell]
		assert_eq(plan.district, generator.district_of(cell))
		var trailers: int = 0
		var villas: int = 0
		for building: ProceduralBuilding in plan.buildings:
			var archetype: ProceduralBuildingArchetype = settings.archetype_by_id(building.archetype_id)
			if allowed.has(archetype.zone) and plan.landmark_archetype_id.is_empty():
				assert_true(allowed[archetype.zone].has(plan.district), "%s of %s stands in district %d" % [building.archetype_id, str(cell), plan.district])
			if archetype.zone == ProceduralBuildingArchetype.Zone.CABIN:
				assert_eq(plan.kind, ProceduralMapGenerator.CellKind.WILD, "a cabin stands away from every road")
				assert_eq(generator.terrain_of(cell, plan).ground, ProceduralCellTerrain.Ground.FOREST, "in a forest")
			if building.definition.building_type == "trailer":
				trailers += 1
			elif building.definition.building_type == "villa":
				villas += 1
		if plan.district == ProceduralMapGenerator.District.TRAILER and trailers > 0:
			trailer_cells.append(trailers)
		if plan.district == ProceduralMapGenerator.District.VILLA and villas > 0:
			villa_cells.append(villas)
	trailer_cells.sort()
	villa_cells.sort()
	print("[f35] trailer parks %d (median %d trailers), villa blocks %d (median %d villas)" % [trailer_cells.size(), trailer_cells[trailer_cells.size() / 2], villa_cells.size(), villa_cells[villa_cells.size() / 2]])
	assert_true(trailer_cells.size() >= 40, "trailer park blocks (%d)" % trailer_cells.size())
	assert_true(trailer_cells[trailer_cells.size() / 2] >= 6, "a trailer park is many trailers close together")
	assert_true(villa_cells.size() >= 150, "villa blocks (%d)" % villa_cells.size())
	assert_true(villa_cells[villa_cells.size() / 2] >= 4, "a villa block is dense")


func test_every_home_fits_its_block_and_every_tile_can_be_walked_to_from_an_outer_door() -> void:
	var plans: Dictionary[Vector2i, ProceduralCellPlan] = _scanned()["plans"]
	var settings: ProceduralMapSettings = _settings()
	var shapes: Dictionary[int, int] = {}
	var room_counts: Dictionary[int, int] = {}
	var checked: int = 0
	var most_pieces: int = 0
	for cell: Vector2i in plans:
		var plan: ProceduralCellPlan = plans[cell]
		if plan.generator_version < 3:
			continue
		most_pieces = maxi(most_pieces, plan.piece_count(false))
		var block: Rect2i = Rect2i(cell * TILES + Vector2i(ROAD_TILES, ROAD_TILES), Vector2i(TILES - 2 * ROAD_TILES, TILES - 2 * ROAD_TILES))
		var footprints: Array[Rect2i] = []
		for building: ProceduralBuilding in plan.buildings:
			var definition: MapBuildingDefinition = building.definition
			var archetype: ProceduralBuildingArchetype = settings.archetype_by_id(building.archetype_id)
			if archetype.since_version < 3:
				footprints.append(building.footprint())
				continue
			checked += 1
			var label: String = "%s (%s)" % [definition.building_id, building.archetype_id]
			assert_eq(definition.validate(), PackedStringArray(), label)
			assert_true(block.encloses(building.footprint()), "%s lies between the streets of its block" % label)
			for other: Rect2i in footprints:
				assert_true(not other.grow(1).intersects(building.footprint()), "%s keeps clear of its neighbours" % label)
			footprints.append(building.footprint())
			# Every tile of the footprint can be walked to.
			var tiles: int = definition.tile_count()
			assert_eq(building.reached_tiles().size(), tiles, "%s: every tile can be walked to from an outer door" % label)
			# The pieces: on the footprint, no two in one slot, a closed outer wall.
			var slots: Dictionary[Vector3i, bool] = {}
			var doors: int = 0
			var outer: int = 0
			for piece: Dictionary in building.pieces(false):
				var tile: Vector2i = (piece[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile
				var rotation: int = int(piece[MapBuildingPlan.KEY_ROTATION])
				assert_true(definition.has_tile(tile), "%s: a piece outside the footprint" % label)
				# One name for an edge, whichever of its two tiles it was written on.
				var other_tile: Vector2i = tile + StructureGrid.SIDE_DIRECTIONS[rotation]
				var slot: Vector3i = Vector3i(maxi(tile.x, other_tile.x), maxi(tile.y, other_tile.y), rotation % 2)
				assert_true(not slots.has(slot), "%s: two pieces in one slot" % label)
				slots[slot] = true
				if not definition.has_tile(other_tile):
					outer += 1
				if str(piece[MapBuildingPlan.KEY_DEFINITION_ID]) == definition.door_definition_id:
					doors += 1
			var perimeter: int = 0
			for x: int in range(definition.size_tiles.x):
				for z: int in range(definition.size_tiles.y):
					if definition.has_tile(Vector2i(x, z)):
						for side: int in range(StructureGrid.ROTATION_COUNT):
							if not definition.has_tile(Vector2i(x, z) + StructureGrid.SIDE_DIRECTIONS[side]):
								perimeter += 1
			assert_eq(outer, perimeter, "%s: the outer wall is closed" % label)
			assert_eq(doors, building.outer_door_count() + building.interior_door_count(), label)
			var door_tile: Vector2i = (MapBuildingPlan.door_piece(definition)[MapBuildingPlan.KEY_TILE] as Vector2i) - definition.origin_tile
			assert_true(definition.has_tile(door_tile), "%s: the door is in the footprint" % label)
			for placement: MapContainerPlacement in definition.containers:
				assert_true(definition.has_tile(placement.tile_offset) and placement.tile_offset != door_tile, "%s: a container stands in the footprint, not behind the door" % label)
				if archetype.layout != ProceduralBuildingArchetype.Layout.HOUSE and archetype.layout != ProceduralBuildingArchetype.Layout.UNITS:
					continue
				assert_true(definition.is_wall_tile(placement.tile_offset), "%s: a container stands along a wall, not behind the door" % label)
			if archetype.layout == ProceduralBuildingArchetype.Layout.UNITS:
				assert_true(building.outer_door_count() >= 2, "%s: every household has a door of its own" % label)
				assert_true(definition.door_side_length() == maxi(definition.size_tiles.x, definition.size_tiles.y), "%s: its doors are in a long side" % label)
			if definition.building_type == "trailer":
				assert_true(mini(definition.size_tiles.x, definition.size_tiles.y) <= 7 and maxi(definition.size_tiles.x, definition.size_tiles.y) >= 10, "%s is long and narrow" % label)
				assert_true(definition.door_side_length() >= 10, "%s: the door of a trailer is in a long side" % label)
			if not definition.cut_rects.is_empty():
				assert_true(tiles < definition.size_tiles.x * definition.size_tiles.y)
			shapes[archetype.shape] = int(shapes.get(archetype.shape, 0)) + 1
			if HOME_TYPES.has(definition.building_type):
				# Rooms: one more than the interior doors of a house (each wall has one door).
				var rooms: int = building.interior_door_count() + 1
				room_counts[rooms] = int(room_counts.get(rooms, 0)) + 1
				# An NPC can live in it: a bed, water and a place to stand, all in the footprint.
				var home: NpcHomeLayout = NpcHomeLayout.of(definition)
				assert_true(home.is_valid(), "%s can be lived in" % label)
				if home.is_valid():
					assert_true(definition.has_tile(home.bed_offset) and definition.has_tile(home.water_offset) and definition.has_tile(home.home_offset), "%s: bed, water and home tile are in the footprint" % label)
	print("[f35] new buildings checked %d; shapes %s; rooms %s; most edge pieces in a cell %d" % [checked, JSON.stringify(shapes), JSON.stringify(room_counts), most_pieces])
	assert_true(checked >= 8000)
	for shape: int in [ProceduralBuildingArchetype.Shape.L, ProceduralBuildingArchetype.Shape.T, ProceduralBuildingArchetype.Shape.U, ProceduralBuildingArchetype.Shape.Z]:
		assert_true(int(shapes.get(shape, 0)) >= 100, "footprint %d is common (%d)" % [shape, int(shapes.get(shape, 0))])
	assert_true(int(room_counts.get(1, 0)) > 0 and int(room_counts.get(2, 0)) > 0 and int(room_counts.get(4, 0)) > 0 and int(room_counts.get(6, 0)) > 0, "from one room to many")
	assert_true(most_pieces <= settings.max_edge_pieces_per_cell + 160, "a dense block stays near the limit of edge pieces (%d)" % most_pieces)


func test_two_neighbouring_houses_rarely_look_the_same() -> void:
	var plans: Dictionary[Vector2i, ProceduralCellPlan] = _scanned()["plans"]
	var pairs: int = 0
	var same: int = 0
	var looks: Dictionary[String, bool] = {}
	for cell: Vector2i in plans:
		var plan: ProceduralCellPlan = plans[cell]
		if plan.district != ProceduralMapGenerator.District.DETACHED:
			continue
		var seen: Array[String] = []
		for building: ProceduralBuilding in plan.buildings:
			if building.definition.building_type != "house":
				continue
			var definition: MapBuildingDefinition = building.definition
			var long_side: int = maxi(definition.size_tiles.x, definition.size_tiles.y)
			var short_side: int = mini(definition.size_tiles.x, definition.size_tiles.y)
			var look: String = "%s|%d|%d|%s|%d" % [building.archetype_id, long_side, short_side, str(definition.cut_rects.size()), building.interior_door_count()]
			looks[look] = true
			for other: String in seen:
				pairs += 1
				if other == look:
					same += 1
			seen.append(look)
	print("[f35] houses: %d different looks; %d of %d pairs in one block look the same" % [looks.size(), same, pairs])
	assert_true(pairs > 2000)
	assert_true(looks.size() >= 150, "many different houses (%d)" % looks.size())
	assert_true(same * 20 < pairs, "fewer than one pair in twenty in a block looks the same (%d of %d)" % [same, pairs])


func test_a_world_no_larger_than_the_old_square_has_districts_but_no_outer_land() -> void:
	var small: ProceduralMapGenerator = _generator(SEED, {}, CORE_HALF_M)
	var old: ProceduralMapGenerator = _generator(SEED, {}, CORE_HALF_M, 2)
	assert_eq(small.towns(), old.towns())
	assert_eq(small.roads(), old.roads())
	assert_eq(small.rivers().count(), old.rivers().count())
	assert_eq(small.forests(), old.forests())
	assert_eq(small.landmark_cells(), old.landmark_cells())
	var corner: Vector2i = small.towns()[1][ProceduralMapGenerator.KEY_TOWN_CORNER]
	assert_true(small.district_of(corner) != ProceduralMapGenerator.District.NONE)
	assert_eq(old.district_of(corner), ProceduralMapGenerator.District.NONE)
