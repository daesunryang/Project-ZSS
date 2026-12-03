extends TestCase
## busan-phase0 measurements (plan §3.7, §6 Phase 0): what the real Busan
## map costs, beside the generated map built the same way. Reading the
## packs, planning a cell, working out its land, and through a ServerWorld
## loading and building the densest cell (structures, containers, time).
## The shipped packs when they are there (res://data/maps/busan), otherwise
## the synthetic ones. The numbers are printed; real time only warns
## (docs/12 §1.1, assert_time_bound).

const WORLD: String = "busan_measure_world"
const NEVER: float = 1.0e9
const SEED: int = 20261123
## The shipped setting: generated buildings get no floor pieces.
const FLOORS: bool = false
const CELL_M: float = 50.0
const TILES: int = BusanTestPacks.TILES
const USEC_PER_MSEC: float = 1000.0
const SHIPPED: String = BusanMapSettings.DEFAULT_PACKS_PATH
## Cells built through a world, the densest first.
const BUILT_CELLS: int = 12
## Cells asked for a second time (fewer than the generator keeps).
const KEPT_CELLS: int = 3
## Provisional bounds: one tick is 16.7 ms.
const PLAN_CELL_BOUND_MS: float = 4.0
const TERRAIN_CELL_BOUND_MS: float = 8.0
const BUILD_CELL_BOUND_MS: float = 60.0


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _has_shipped() -> bool:
	return FileAccess.file_exists(SHIPPED.path_join(BusanMapIndex.FILE_NAME))


func _directory() -> String:
	return SHIPPED if _has_shipped() else BusanTestPacks.standard_directory()


func _label() -> String:
	return "shipped packs" if _has_shipped() else "SYNTHETIC packs (no shipped packs here)"


func _config(map_id: String) -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.respawn_delay_sec = NEVER
	config.zombie = (ZombieSettings.load_or_default() as ZombieSettings).duplicate() as ZombieSettings
	config.zombie.dev_spawn_count = 0
	config.dev_seed = DevWorldSeed.new()
	config.procedural_map = (ProceduralMapSettings.load_or_null() as ProceduralMapSettings).duplicate(true) as ProceduralMapSettings
	config.procedural_map.world_seed = SEED
	config.busan_map = BusanTestPacks.settings(_directory())
	config.map_id = map_id
	return config


func _world(map_id: String) -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, _config(map_id))
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(WorldCellStore.new())
	if world.seed_new_world(DevWorldSeed.new()) != OK:
		fail("test setup: the world could not be seeded")
	return world


func _map(world: ServerWorld) -> ProceduralMapService:
	return world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService


func _cells(world: ServerWorld) -> WorldCellService:
	return world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService


func _drain_events(world: ServerWorld) -> void:
	(world.get_system(BuildingService.SYSTEM_ID) as BuildingService).drain_events()
	(world.get_system(ContainerService.SYSTEM_ID) as ContainerService).drain_events()
	(world.get_system(ZombieService.SYSTEM_ID) as ZombieService).drain_events()


func _stats(samples: Array[float]) -> String:
	if samples.is_empty():
		return "no samples"
	var sorted: Array[float] = samples.duplicate()
	sorted.sort()
	@warning_ignore("integer_division")
	var median: float = sorted[sorted.size() / 2]
	@warning_ignore("integer_division")
	var p95: float = sorted[mini(sorted.size() - 1, sorted.size() * 95 / 100)]
	return "median %.3f ms, p95 %.3f ms, max %.3f ms (%d samples)" % [median, p95, sorted[sorted.size() - 1], sorted.size()]


func _median(samples: Array[float]) -> float:
	var sorted: Array[float] = samples.duplicate()
	sorted.sort()
	@warning_ignore("integer_division")
	return sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0


func _placed_pieces(plan: ProceduralCellPlan) -> int:
	var total: int = 0
	for part: ProceduralBuilding in plan.placed_buildings():
		total += part.pieces(FLOORS).size()
	return total


## Loads and builds `cells` one by one; returns the time of each (ms).
func _build_cells(world: ServerWorld, cells: Array[Vector2i]) -> Array[float]:
	var times: Array[float] = []
	for cell: Vector2i in cells:
		var started: int = Time.get_ticks_usec()
		_cells(world).load_cell_now(world, WorldCellGrid.id_of(cell))
		_map(world).finish_cell_now(world, WorldCellGrid.id_of(cell))
		_drain_events(world)
		times.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
	return times


# ------------------------------------------------------------ tests

func test_measure_the_busan_map_beside_the_generated_map() -> void:
	# --- reading the packs
	var started: int = Time.get_ticks_usec()
	var index: BusanMapIndex = BusanMapIndex.load_directory(_directory())
	var regions: BusanRegionSet = BusanRegionSet.open(index, index.default_ids())
	var open_ms: float = float(Time.get_ticks_usec() - started) / USEC_PER_MSEC
	assert_eq(regions.error, "")
	if not regions.is_usable():
		return
	var pack: BusanMapPack = regions.packs[0]
	print("[measure] busan (%s): index and %d default pack(s) read and checked (sha256, every tile run) in %.1f ms; region %s, %d x %d cells, %d real buildings, %d lots" % [_label(), regions.size(), open_ms, pack.region_id, pack.cell_max.x - pack.cell_min.x + 1, pack.cell_max.y - pack.cell_min.y + 1, pack.building_count, pack.lot_count])
	# --- planning cells and working out their land (pure)
	var world: ServerWorld = _world(BusanMapSettings.MAP_ID_BUSAN)
	var map: ProceduralMapService = _map(world)
	started = Time.get_ticks_usec()
	var generator: BusanMapGenerator = map.generator() as BusanMapGenerator
	print("[measure] busan generator made in %.3f ms (nothing of the whole map is worked out)" % (float(Time.get_ticks_usec() - started) / USEC_PER_MSEC))
	assert_true(generator != null and generator.is_usable())
	var cells: Array[Vector2i] = []
	for x: int in range(pack.cell_min.x, pack.cell_max.x + 1):
		for z: int in range(pack.cell_min.y, pack.cell_max.y + 1):
			cells.append(Vector2i(x, z))
	var plan_ms: Array[float] = []
	var terrain_ms: Array[float] = []
	var pieces_of: Dictionary[Vector2i, int] = {}
	var buildings: int = 0
	var containers: int = 0
	var zombies: int = 0
	var trees: int = 0
	var edges: int = 0
	var walls: int = 0
	var most_edge_pieces: int = 0
	for cell: Vector2i in cells:
		started = Time.get_ticks_usec()
		var plan: ProceduralCellPlan = generator.plan_cell(cell)
		plan_ms.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
		started = Time.get_ticks_usec()
		var terrain: BusanCellTerrain = generator.terrain_of(cell, plan) as BusanCellTerrain
		var keys: PackedInt64Array = terrain.blocked_edge_keys()
		terrain_ms.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
		pieces_of[cell] = _placed_pieces(plan)
		buildings += plan.buildings.size()
		containers += plan.container_count()
		zombies += plan.zombie_positions.size()
		trees += terrain.trees.size()
		edges += keys.size()
		walls += terrain.wall_edge_keys.size()
		most_edge_pieces = maxi(most_edge_pieces, plan.edge_pieces)
	print("[measure] busan plan one cell (pure, first time): %s" % _stats(plan_ms))
	print("[measure] busan land of one cell (heights, levelled ground, trees, blocked edges; first time): %s" % _stats(terrain_ms))
	# (The generator keeps the last cells it worked out: the last few.)
	var again: Array[float] = []
	for cell: Vector2i in cells.slice(maxi(cells.size() - KEPT_CELLS, 0)):
		started = Time.get_ticks_usec()
		generator.terrain_of(cell)
		generator.plan_cell(cell)
		again.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
	print("[measure] busan plan + land of one cell again (kept): %s" % _stats(again))
	print("[measure] busan region %s: %d cells, %d buildings (%.1f per cell), %d containers, %d first zombies, %d trees, %d blocked edges (%d of them steps around levelled ground); most edge pieces planned in one cell %d (limit for filling lots %d)" % [pack.region_id, cells.size(), buildings, float(buildings) / float(cells.size()), containers, zombies, trees, edges, walls, most_edge_pieces, ProceduralMapSettings.load_or_null().max_edge_pieces_per_cell])
	# --- building the densest cells through a world
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return pieces_of[a] > pieces_of[b] or (pieces_of[a] == pieces_of[b] and a < b))
	var densest: Array[Vector2i] = cells.slice(0, mini(BUILT_CELLS, cells.size()))
	var busan_ms: Array[float] = _build_cells(world, densest)
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var worst: Vector2i = densest[0]
	var worst_id: String = WorldCellGrid.id_of(worst)
	print("[measure] busan densest cell %s: %d structures (limit %d per cell), %d containers, %d zombies; load + build at once %.3f ms; land given to the building service in %.3f ms (slowest cell)" % [str(worst), world.cell_index.count_in_cell(worst_id, BuildingService.ENTITY_KIND_STRUCTURE), 4000, world.cell_index.count_in_cell(worst_id, ContainerService.ENTITY_KIND_CONTAINER), world.cell_index.count_in_cell(worst_id, ZombieService.ENTITY_KIND_ZOMBIE), busan_ms[0], float(map.max_terrain_usec) / USEC_PER_MSEC])
	print("[measure] busan load + build one cell at once, the %d densest: %s; %d structures in all, %.1f us per piece, refused %d, skipped %d" % [densest.size(), _stats(busan_ms), building.structure_count(), float(map.placing_usec) / float(maxi(map.structures_placed, 1)), map.refused_structures, map.skipped_structures])
	assert_eq(map.refused_structures, 0, "no piece of the Busan map is refused")
	assert_eq(world.cell_index.count_in_cell(worst_id, BuildingService.ENTITY_KIND_STRUCTURE), pieces_of[worst], "every piece of the densest cell stands")
	assert_true(pieces_of[worst] <= 4000, "the densest cell stays under max_structures_per_cell")
	# --- the generated map, built the same way: the densest cells of its largest town
	var other: ServerWorld = _world(BusanMapSettings.MAP_ID_PROCEDURAL)
	var procedural: ProceduralMapGenerator = _map(other).generator()
	var town: Dictionary = {}
	for row: Dictionary in procedural.towns():
		if not bool(row[ProceduralMapGenerator.KEY_TOWN_HOME]) and (town.is_empty() or float(row[ProceduralMapGenerator.KEY_TOWN_RADIUS_M]) > float(town[ProceduralMapGenerator.KEY_TOWN_RADIUS_M])):
			town = row
	var corner: Vector2i = town[ProceduralMapGenerator.KEY_TOWN_CORNER]
	var reach: int = ceili(float(town[ProceduralMapGenerator.KEY_TOWN_RADIUS_M]) / CELL_M)
	var town_cells: Array[Vector2i] = []
	var town_pieces: Dictionary[Vector2i, int] = {}
	var town_plan_ms: Array[float] = []
	for x: int in range(corner.x - reach, corner.x + reach):
		for z: int in range(corner.y - reach, corner.y + reach):
			started = Time.get_ticks_usec()
			var plan: ProceduralCellPlan = procedural.plan_cell(Vector2i(x, z))
			town_plan_ms.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
			if not plan.buildings.is_empty():
				town_cells.append(Vector2i(x, z))
				town_pieces[Vector2i(x, z)] = plan.piece_count(FLOORS)
	town_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return town_pieces[a] > town_pieces[b] or (town_pieces[a] == town_pieces[b] and a < b))
	var town_densest: Array[Vector2i] = town_cells.slice(0, mini(BUILT_CELLS, town_cells.size()))
	var town_ms: Array[float] = _build_cells(other, town_densest)
	print("[measure] generated map, for comparison: plan one town cell %s" % _stats(town_plan_ms))
	print("[measure] generated map densest town cell %s: %d structures; load + build at once %.3f ms; the %d densest: %s; %.1f us per piece" % [str(town_densest[0]), town_pieces[town_densest[0]], town_ms[0], town_densest.size(), _stats(town_ms), float(_map(other).placing_usec) / float(maxi(_map(other).structures_placed, 1))])
	print("[measure] densest cell, Busan vs generated: %d vs %d structures, %.3f vs %.3f ms" % [pieces_of[worst], town_pieces[town_densest[0]], busan_ms[0], town_ms[0]])
	assert_time_bound(_median(plan_ms), PLAN_CELL_BOUND_MS, "planning a Busan cell (median)")
	assert_time_bound(_median(terrain_ms), TERRAIN_CELL_BOUND_MS, "working out the land of a Busan cell (median)")
	assert_time_bound(busan_ms[0], BUILD_CELL_BOUND_MS, "loading and building the densest Busan cell at once")


## Where the NPCs of the roster live, and paths in the real alleys with the
## bounds zombies and NPCs search with (NavigationSettings). Numbers for the
## report (busan-phase0, docs/15 §35). Checked: every NPC has a home, stands
## in it and can be reached; most searches within a zombie's sight end.
const PATH_SAMPLES: int = 300
## Distance bands, metres: within a zombie's sight (25 m), up to where it
## gives up a pursuit (30 m), and on to the search radius (60 m).
const PATH_BANDS_M: Array[float] = [5.0, 25.0, 30.0, 45.0, 60.0]
const PATH_TRIES: int = 64
## How far from a home a way tile is looked for, tiles (under the search
## radius of a path, 60 m).
const WAY_SEARCH_TILES: int = 40

func test_measure_paths_in_the_alleys_and_the_homes_of_the_roster() -> void:
	if not _has_shipped():
		print("[measure] busan paths and homes: no shipped packs here, nothing measured")
		assert_true(true)
		return
	var config: CompositionConfig = _config(BusanMapSettings.MAP_ID_BUSAN)
	config.npc_roster = NpcRoster.load_or_null()
	assert_not_null(config.npc_roster, "test setup: the dev roster")
	var world: ServerWorld = ServerComposition.create_world(WORLD, config)
	_cells(world).set_store(WorldCellStore.new())
	if world.seed_new_world(DevWorldSeed.new()) != OK:
		fail("test setup: the world could not be seeded")
		return
	var generator: BusanMapGenerator = _map(world).generator() as BusanMapGenerator
	var navigation: NavigationService = world.get_system(NavigationService.SYSTEM_ID) as NavigationService
	var npcs: NpcService = world.get_system(NpcService.SYSTEM_ID) as NpcService
	var size: int = roundi(CELL_M)
	# --- the homes of the roster
	var with_home: int = 0
	var in_memory: int = 0
	var standing_inside: int = 0
	var blocked_homes: int = 0
	var crossing: int = 0
	var reached: int = 0
	var door_reached: int = 0
	var way_m: Array[float] = []
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var roster: PackedStringArray = config.npc_roster.npc_definition_ids
	for definition_id: String in roster:
		var home: ProceduralBuilding = generator.building_by_id(npcs.seeded_home(config.npc_roster.roster_id, definition_id))
		if home == null:
			continue
		with_home += 1
		# Seeding the roster lets go of the cells it loaded (nobody is near):
		# an NPC is in memory only while its cell is. Load the cells of the
		# home and the ones around it before asking where it stands.
		var footprint: Rect2i = home.footprint()
		var low: Vector2i = Vector2i(floori(float(footprint.position.x) / float(size)), floori(float(footprint.position.y) / float(size)))
		var high: Vector2i = Vector2i(floori(float(footprint.end.x - 1) / float(size)), floori(float(footprint.end.y - 1) / float(size)))
		if low != high:
			crossing += 1
		var cells: Array[Vector2i] = []
		for z: int in range(low.y - 1, high.y + 2):
			for x: int in range(low.x - 1, high.x + 2):
				if generator.is_walkable_cell(Vector2i(x, z)):
					cells.append(Vector2i(x, z))
		_build_cells(world, cells)
		if generator.is_entrance_blocked(home):
			blocked_homes += 1
		var npc: NpcState = npcs.get_npc(npcs.seeded_npc_id(config.npc_roster.roster_id, definition_id))
		if npc == null:
			continue
		in_memory += 1
		var tile: Vector2i = Vector2i(floori(npc.position.x), floori(npc.position.z))
		if home.definition.has_tile(tile - home.definition.origin_tile):
			standing_inside += 1
		# From the nearest way outside: a zombie's search (closed doors
		# block) to the tile in front of the door, and a walker's search
		# (doors are passable, as NpcExecutor asks) to where the NPC stands.
		var way: Vector2i = _way_near(generator, home, tile)
		if way != Vector2i.MAX:
			var from: Vector3 = Vector3(float(way.x) + 0.5, 0.0, float(way.y) + 0.5)
			var door: Dictionary = MapBuildingPlan.door_piece(home.definition)
			var front: Vector2i = (door[MapBuildingPlan.KEY_TILE] as Vector2i) + StructureGrid.SIDE_DIRECTIONS[int(door[MapBuildingPlan.KEY_ROTATION])]
			way_m.append(Vector2(way - front).length())
			if navigation.find_path(from, building.grid.tile_center(front)).found:
				door_reached += 1
			var walker: GridPathSearch = navigation.begin_search(from, npc.position)
			walker.set_door_query(func(slot: Vector3i) -> bool: return _is_door(building, config.structures, slot))
			if walker.advance(navigation.settings.max_expanded_nodes).found:
				reached += 1
	print("[measure] busan (%s) roster: %d NPCs, %d with a generated home, %d in memory once the cell of the home is loaded, %d stand inside it, %d homes with a blocked entrance, %d homes across a cell border; from the nearest way tile outside (%d homes have one within %d m, median %.0f m from the door): %d front doors reached by a zombie's search, %d NPCs reached by a walker's search (doors passable)" % [_label(), roster.size(), with_home, in_memory, standing_inside, blocked_homes, crossing, way_m.size(), WAY_SEARCH_TILES, _median(way_m), door_reached, reached])
	assert_eq(with_home, roster.size(), "every NPC of the roster has a home")
	assert_eq(in_memory, with_home, "is there once the cell of its home is loaded")
	assert_eq(standing_inside, with_home, "and stands in it")
	assert_eq(blocked_homes, 0, "never a building nobody enters")
	assert_eq(door_reached, with_home, "every home has a front door a way leads to")
	assert_eq(reached, with_home, "and somebody who opens doors gets to the NPC")
	# --- paths: from where the first zombies of the whole region stand to
	# a way tile (where a player may stand), by distance as the crow flies
	var pack: BusanMapPack = generator.regions().packs[0]
	var all: Array[Vector2i] = []
	for x: int in range(pack.cell_min.x, pack.cell_max.x + 1):
		for z: int in range(pack.cell_min.y, pack.cell_max.y + 1):
			all.append(Vector2i(x, z))
	_build_cells(world, all)
	var zombies: Array[Vector3] = []
	for cell: Vector2i in all:
		for position: Vector3 in generator.plan_cell(cell).zombie_positions:
			zombies.append(position)
	assert_true(zombies.size() > 0, "test setup: first zombies in the region")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var low_tile: Vector2i = pack.cell_min * size
	var high_tile: Vector2i = (pack.cell_max + Vector2i.ONE) * size
	for band: int in range(PATH_BANDS_M.size() - 1):
		var near_m: float = PATH_BANDS_M[band]
		var far_m: float = PATH_BANDS_M[band + 1]
		var found: int = 0
		var bound: int = 0
		var none: int = 0
		var asked: int = 0
		var nodes: Array[float] = []
		var times: Array[float] = []
		for sample: int in range(PATH_SAMPLES):
			if zombies.is_empty():
				break
			var from: Vector3 = zombies[rng.randi_range(0, zombies.size() - 1)]
			var target: Vector2i = Vector2i.MAX
			for attempt: int in range(PATH_TRIES):
				var angle: float = rng.randf_range(0.0, TAU)
				var apart: float = rng.randf_range(near_m, far_m)
				var at: Vector2i = Vector2i(floori(from.x + cos(angle) * apart), floori(from.z + sin(angle) * apart))
				if at.x < low_tile.x or at.y < low_tile.y or at.x >= high_tile.x or at.y >= high_tile.y:
					continue
				if BusanMapPack.is_way(generator.surface_at(at)) and not building.is_static_tile(at):
					target = at
					break
			if target == Vector2i.MAX:
				continue
			asked += 1
			var started: int = Time.get_ticks_usec()
			var result: GridPathResult = navigation.find_path(from, Vector3(float(target.x) + 0.5, 0.0, float(target.y) + 0.5))
			times.append(float(Time.get_ticks_usec() - started) / USEC_PER_MSEC)
			nodes.append(float(result.expanded_nodes))
			if result.found:
				found += 1
			elif result.bound_hit:
				bound += 1
			else:
				none += 1
		print("[measure] busan paths, a first zombie (%d in the region) to a way tile %.0f-%.0f m away (bounds %d nodes, %.0f m): %d asked, %d found (%.1f %%), %d stopped at a bound (%.1f %%), %d without any way (%.1f %%); nodes expanded median %.0f; %s" % [zombies.size(), near_m, far_m, navigation.settings.max_expanded_nodes, navigation.settings.max_search_radius_m, asked, found, 100.0 * float(found) / float(maxi(asked, 1)), bound, 100.0 * float(bound) / float(maxi(asked, 1)), none, 100.0 * float(none) / float(maxi(asked, 1)), _median(nodes), _stats(times)])
		assert_true(asked > 0, "test setup: way tiles %.0f-%.0f m from the zombies" % [near_m, far_m])
		if band == 0:
			# The one hard check: within a zombie's sight most searches end.
			assert_true(found * 2 > asked, "most zombies find the way to somebody they can see (%d of %d)" % [found, asked])


## True when the edge slot holds a standing door (what a walker opens).
func _is_door(building: BuildingService, catalog: StructureCatalog, slot: Vector3i) -> bool:
	var structure_id: String = building.structure_id_at(slot)
	if structure_id.is_empty():
		return false
	var structure: StructureInstance = building.get_structure(structure_id)
	var definition: StructureDefinition = catalog.get_definition(structure.definition_id) if structure != null else null
	return definition != null and definition.is_door and structure.is_standing()


## The way tile nearest to a tile, outside the building (Vector2i.MAX: none
## within WAY_SEARCH_TILES).
func _way_near(generator: BusanMapGenerator, home: ProceduralBuilding, tile: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i.MAX
	var best_distance: int = 1 << 30
	var footprint: Rect2i = home.footprint().grow(WAY_SEARCH_TILES)
	for z: int in range(footprint.position.y, footprint.end.y):
		for x: int in range(footprint.position.x, footprint.end.x):
			var at: Vector2i = Vector2i(x, z)
			if home.footprint().has_point(at) or not BusanMapPack.is_way(generator.surface_at(at)):
				continue
			var distance: int = (at - tile).length_squared()
			if distance < best_distance:
				best_distance = distance
				best = at
	return best
