extends TestCase
## F-34 (docs/09 §15.3.2): the land of the generated map in a world. A
## cell that comes into memory gives its river banks and trees to
## BuildingService and takes them back when it leaves; players, zombies and
## path searches are stopped by water and trees and pass over bridges;
## nothing is built on them; a player who stands where the land now has
## water or a tree is moved; a world made by generator version 1 keeps its
## explored cells exactly as they are and gets the new map everywhere else;
## NPC homes and searches keep to one bank. Server rules only, a memory
## cell store, no nodes. The pure generator: procedural_map_variety_test.gd.

const WORLD: String = "procedural_terrain_world"
const TICK: float = 0.1
const NEVER: float = 1.0e9
const SEED: int = 20261123
const CELL_M: float = 50.0
const TILES: int = 50
const DRAIN_TICKS: int = 8000
const KIND_PLAYER: String = ServerWorld.ENTITY_KIND_PLAYER
const KIND_ZOMBIE: String = ZombieService.ENTITY_KIND_ZOMBIE
const KIND_STRUCTURE: String = BuildingService.ENTITY_KIND_STRUCTURE


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _config() -> CompositionConfig:
	var config: CompositionConfig = CompositionConfig.from_defaults()
	# from_defaults() returns cached, shared resources: replace, never edit.
	config.clock = WorldClockSettings.new()
	config.survival = SurvivalSettings.new()
	config.survival.health_recovery_per_world_sec = 0.0
	config.survival.respawn_delay_sec = NEVER
	config.zombie = ZombieSettings.new()
	config.zombie.dev_spawn_count = 0
	config.dev_seed = DevWorldSeed.new()
	config.world_cells = WorldCellSettings.new()
	config.world_cells.refresh_period_sec = 0.0
	config.world_cells.preload_lookahead_sec = 0.0
	config.world_cells.deactivate_delay_sec = 0.0
	config.world_cells.unload_delay_sec = 0.0
	config.world_cells.max_preload_loads_per_refresh = 1000
	config.procedural_map = (ProceduralMapSettings.load_or_null() as ProceduralMapSettings).duplicate(true) as ProceduralMapSettings
	config.procedural_map.world_seed = SEED
	config.procedural_map.town_zombies_per_cell_max = 0
	config.procedural_map.roadside_zombie_percent = 0
	config.procedural_map.wild_zombie_per_10000 = 0
	return config


## The same server on plain land: the kinds of buildings generator version
## 1 had, no river, no tree.
func _plain_land_config() -> CompositionConfig:
	var config: CompositionConfig = _config()
	var settings: ProceduralMapSettings = config.procedural_map
	var old: Array[ProceduralBuildingArchetype] = []
	for archetype: ProceduralBuildingArchetype in settings.archetypes:
		if archetype.since_version <= ProceduralMapGenerator.FIRST_VERSION:
			old.append(archetype)
	settings.archetypes = old
	settings.river_count = 0
	settings.forest_count = 0
	settings.field_trees_per_cell_max = 0
	settings.park_percent = 0
	settings.block_trees_max = 0
	return config


func _world(config: CompositionConfig = null, store: WorldCellStore = WorldCellStore.new(), seed_it: bool = true) -> ServerWorld:
	var world: ServerWorld = ServerComposition.create_world(WORLD, config if config != null else _config())
	(world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService).set_store(store)
	if seed_it and world.seed_new_world(DevWorldSeed.new()) != OK:
		fail("test setup: the world could not be seeded")
	return world


func _map(world: ServerWorld) -> ProceduralMapService:
	return world.get_system(ProceduralMapService.SYSTEM_ID) as ProceduralMapService


## A new world whose cells of `area` are planned as generator version 1
## planned them: what a world made by that generator holds there. (The
## service has no switch for an older generator; naming the cells as legacy
## cells is how it plans as one.)
func _world_planned_as_version_1(config: CompositionConfig, store: WorldCellStore, area: Rect2i) -> ServerWorld:
	var world: ServerWorld = _world(config, store)
	var ids: Array = []
	for x: int in range(area.position.x, area.end.x):
		for z: int in range(area.position.y, area.end.y):
			ids.append(WorldCellGrid.id_of(Vector2i(x, z)))
	var document: Dictionary = _map(world).to_world_document()
	document[ProceduralMapService.KEY_LEGACY_CELLS] = ids
	if not _map(world).restore_world_document(document).is_empty():
		fail("test setup: the world document with the legacy cells was refused")
	return world


func _building(world: ServerWorld) -> BuildingService:
	return world.get_system(BuildingService.SYSTEM_ID) as BuildingService


func _cells(world: ServerWorld) -> WorldCellService:
	return world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService


func _navigation(world: ServerWorld) -> NavigationService:
	return world.get_system(NavigationService.SYSTEM_ID) as NavigationService


func _move(world: ServerWorld, player_id: String, position: Vector3) -> void:
	world.get_player(player_id).position = position
	_cells(world).refresh(world)


func _drain(world: ServerWorld) -> void:
	for _tick: int in range(DRAIN_TICKS):
		if _map(world).pending_cell_count() == 0:
			return
		world.step_systems(TICK)
	fail("the generated cells were not finished in %d ticks" % DRAIN_TICKS)


func _center(tile: Vector2i) -> Vector3:
	return Vector3(float(tile.x) + 0.5, 0.0, float(tile.y) + 0.5)


## A wild cell the first river (the one along z) runs through the middle
## of, without a footbridge / with one.
func _river_cell(generator: ProceduralMapGenerator, with_bridge: bool) -> Vector2i:
	var rivers: ProceduralRivers = generator.rivers()
	var river: int = 0 if rivers.axis_of(0) == ProceduralRivers.AXIS_Z else 1
	for along_cell: int in range(-38, 38):
		var middle: int = rivers.middle_at(river, along_cell * TILES + 25)
		var cell: Vector2i = Vector2i(floori(float(middle) / float(TILES)), along_cell)
		var local: int = middle - cell.x * TILES
		var wild: bool = local > 15 and local < 35
		for x: int in range(-1, 2):
			for z: int in range(-1, 2):
				wild = wild and generator.cell_kind(cell + Vector2i(x, z)) == ProceduralMapGenerator.CellKind.WILD
		var terrain: ProceduralCellTerrain = generator.terrain_of(cell)
		if wild and terrain.water_tile_count() > 300 and (terrain.bridge_tile_count() > 0) == with_bridge and absi(rivers.middle_at(1 - river, middle) - along_cell * TILES) > 400:
			return cell
	fail("test setup: no such river cell")
	return Vector2i.ZERO


## The first and the last water tile of row `z` (a local row) of a river
## cell: (x of the first, x of the last), world tiles.
func _water_span(generator: ProceduralMapGenerator, cell: Vector2i, row: int, kind: int = ProceduralRivers.WATER) -> Vector2i:
	var mask: PackedByteArray = generator.river_mask(cell)
	var first: int = -1
	var last: int = -1
	for x: int in range(TILES):
		if mask[x + row * TILES] == kind:
			first = x if first < 0 else first
			last = x
	return Vector2i(cell.x * TILES + first, cell.x * TILES + last)


## A cell of the densest kind of forest, away from every river.
func _forest_cell(generator: ProceduralMapGenerator) -> Vector2i:
	var best: Vector2i = Vector2i.ZERO
	var most: int = 0
	for x: int in range(-38, 38):
		for z: int in range(-38, 38):
			var cell: Vector2i = Vector2i(x, z)
			if generator.cell_kind(cell) != ProceduralMapGenerator.CellKind.WILD or not generator.river_mask(cell).is_empty():
				continue
			var trees: int = generator.terrain_of(cell).trees.size()
			if trees > most:
				most = trees
				best = cell
	return best


func _no_errors() -> void:
	assert_false(" | ".join(GameLogger.captured_lines()).contains("[ERROR]"), "no error was logged")


# ------------------------------------------------------------ BuildingService

func test_static_blockers_block_like_walls_and_are_counted_by_owner() -> void:
	var world: ServerWorld = _world(_plain_land_config())
	var building: BuildingService = _building(world)
	var player_id: String = world.join("alice").player_id
	_move(world, player_id, Vector3(300.5, 0.0, 300.5))
	_drain(world)
	var tile: Vector2i = Vector2i(301, 301)
	var east: Vector3i = Vector3i(tile.x + 1, tile.y, StructureGrid.Layer.EDGE_LOW_X)
	var north: Vector3i = Vector3i(tile.x, tile.y, StructureGrid.Layer.EDGE_LOW_Z)
	assert_false(building.is_edge_blocked(east))
	var before: int = building.blocking_edge_count()
	building.set_static_blockers("a", PackedInt64Array([StructureGrid.slot_key(east), StructureGrid.slot_key(east), StructureGrid.slot_key(north)]), PackedInt64Array([StructureGrid.slot_key(Vector3i(tile.x, tile.y, StructureGrid.Layer.TILE))]))
	building.set_static_blockers("b", PackedInt64Array([StructureGrid.slot_key(east)]), PackedInt64Array())
	assert_eq(building.blocking_edge_count(), before + 2, "an edge named twice is one edge")
	assert_true(building.is_edge_blocked(east) and building.is_static_edge(east) and building.is_static_tile(tile))
	assert_eq(building.static_edge_count(), 2)
	var from: Vector3 = _center(tile)
	var to: Vector3 = _center(tile + Vector2i(1, 0))
	assert_true(world.resolve_movement(KIND_PLAYER, from, to).x < float(tile.x + 1), "a player is stopped at the edge")
	assert_true(world.resolve_movement(KIND_ZOMBIE, from, to).x < float(tile.x + 1), "and so is a zombie")
	assert_true(world.is_line_blocked(from, to), "and a line of sight")
	# Nothing is built on the tile or on its edges.
	assert_eq(building.place_structure(world, "dev_floor", tile, 0).reason, BuildingService.REASON_TERRAIN)
	assert_eq(building.place_structure(world, "dev_wall", tile, 1).reason, BuildingService.REASON_TERRAIN, "the blocked edge itself")
	assert_eq(building.place_structure(world, "dev_wall", tile, 2).reason, BuildingService.REASON_TERRAIN, "another edge of the blocked tile")
	assert_true(building.place_structure(world, "dev_floor", tile + Vector2i(3, 0), 0).ok, "free ground can be built on")
	# One owner lets go: the other still holds the shared edge.
	building.clear_static_blockers("a")
	assert_true(building.is_edge_blocked(east) and not building.is_edge_blocked(north) and not building.is_static_tile(tile))
	building.clear_static_blockers("b")
	assert_eq(building.blocking_edge_count(), before)
	assert_eq(building.static_edge_count(), 0)
	# A wall and a static blocker on one edge: taking either away leaves the other.
	var wall: ActionResult = building.place_completed_structure(world, "dev_wall", tile, 1)
	assert_true(wall.ok, wall.reason)
	building.set_static_blockers("a", PackedInt64Array([StructureGrid.slot_key(east)]), PackedInt64Array())
	building.clear_static_blockers("a")
	assert_true(building.is_edge_blocked(east), "the wall still stands")
	building.set_static_blockers("a", PackedInt64Array([StructureGrid.slot_key(east)]), PackedInt64Array())
	var wall_id: String = building.structure_id_at(east)
	assert_true(building.remove_structure(world, wall_id).ok)
	assert_true(building.is_edge_blocked(east), "the static blocker stays when the wall is gone")
	# The nearest free tile of somebody on a blocked tile.
	building.set_static_blockers("c", PackedInt64Array(), PackedInt64Array([StructureGrid.slot_key(Vector3i(tile.x, tile.y, StructureGrid.Layer.TILE))]))
	var free: Vector3 = building.nearest_free_position(from, 4)
	assert_true(building.grid.tile_of(free) != tile and free.distance_to(from) < 1.5)
	assert_eq(building.nearest_free_position(to, 4), to, "a free place is kept")
	_no_errors()


# ------------------------------------------------------------ rivers

func test_a_river_stops_everybody_and_a_bridge_lets_them_over() -> void:
	var world: ServerWorld = _world()
	var generator: ProceduralMapGenerator = _map(world).generator()
	var building: BuildingService = _building(world)
	var player_id: String = world.join("alice").player_id
	# A stretch without a bridge.
	var cell: Vector2i = _river_cell(generator, false)
	var row: int = cell.y * TILES + 25
	var span: Vector2i = _water_span(generator, cell, 25)
	var west: Vector3 = _center(Vector2i(span.x - 3, row))
	var east: Vector3 = _center(Vector2i(span.y + 3, row))
	_move(world, player_id, west)
	_drain(world)
	assert_true(_map(world).terrain_cells_installed > 0, "the land of the loaded cells was installed")
	assert_true(building.static_edge_count() > 100)
	assert_eq(building.structure_count(), 0, "a river is no structure")
	for kind: String in [KIND_PLAYER, KIND_ZOMBIE]:
		var stopped: Vector3 = world.resolve_movement(kind, west, east)
		assert_true(stopped.x < float(span.x), "%s is stopped at the bank: %s" % [kind, str(stopped)])
		assert_false(building.is_static_tile(building.grid.tile_of(stopped)))
		var back: Vector3 = world.resolve_movement(kind, east, west)
		assert_true(back.x > float(span.y + 1), "and from the other bank")
	assert_true(world.is_line_blocked(west, east))
	assert_false(world.is_line_blocked(west, west + Vector3(-5.0, 0.0, 0.0)), "open ground is open")
	# Along the bank a player slides instead of stopping dead.
	var slid: Vector3 = world.resolve_movement(KIND_PLAYER, _center(Vector2i(span.x - 1, row)), _center(Vector2i(span.x + 1, row + 2)))
	assert_true(slid.x < float(span.x) and slid.z > float(row) + 0.5, "a player slides along the bank: %s" % str(slid))
	# No path: the nearest bridge is farther than a search reaches.
	var no_way: GridPathResult = _navigation(world).find_path(west, east)
	assert_false(no_way.found, "no way across without a bridge")
	assert_false(generator.same_bank(west, east))
	# Nothing is built in the water or on its bank.
	assert_eq(building.place_structure(world, "dev_floor", Vector2i(span.x + 2, row), 0).reason, BuildingService.REASON_TERRAIN)
	assert_eq(building.place_structure(world, "dev_wall", Vector2i(span.x, row), 3).reason, BuildingService.REASON_TERRAIN)
	# A stretch with a footbridge.
	var bridge_cell: Vector2i = _river_cell(generator, true)
	var mask: PackedByteArray = generator.river_mask(bridge_cell)
	var bridge_row: int = -1
	for z: int in range(TILES):
		if mask.slice(z * TILES, (z + 1) * TILES).has(ProceduralRivers.BRIDGE) and not mask.slice(z * TILES, (z + 1) * TILES).has(ProceduralRivers.WATER):
			bridge_row = z
			break
	assert_true(bridge_row >= 0, "a row of the cell is a bridge from bank to bank")
	if bridge_row < 0:
		return
	var deck: Vector2i = _water_span(generator, bridge_cell, bridge_row, ProceduralRivers.BRIDGE)
	var z_tile: int = bridge_cell.y * TILES + bridge_row
	var near: Vector3 = _center(Vector2i(deck.x - 2, z_tile))
	var far: Vector3 = _center(Vector2i(deck.y + 2, z_tile))
	_move(world, player_id, near)
	_drain(world)
	assert_eq(world.resolve_movement(KIND_PLAYER, near, far), far, "straight over the bridge")
	assert_eq(world.resolve_movement(KIND_ZOMBIE, far, near), near)
	assert_false(world.is_line_blocked(near, far))
	# Off the side of the bridge is water.
	var deck_middle: Vector3 = _center(Vector2i((deck.x + deck.y) / 2, z_tile))
	var off: Vector3 = world.resolve_movement(KIND_PLAYER, deck_middle, deck_middle + Vector3(0.0, 0.0, -6.0))
	var off_other: Vector3 = world.resolve_movement(KIND_PLAYER, deck_middle, deck_middle + Vector3(0.0, 0.0, 6.0))
	assert_true(deck_middle.z - off.z < 3.0 and off_other.z - deck_middle.z < 3.0, "nobody walks off the side of a bridge into the water")
	assert_true(minf(deck_middle.z - off.z, off_other.z - deck_middle.z) < 1.0, "water begins right beside the deck on one side at least")
	# A path search from 20 m up the bank finds the bridge.
	var start: Vector3 = _center(Vector2i(deck.x - 4, z_tile + 20))
	var goal: Vector3 = _center(Vector2i(deck.y + 4, z_tile + 20))
	start = building.nearest_free_position(start, 4)
	goal = building.nearest_free_position(goal, 4)
	var way: GridPathResult = _navigation(world).find_path(start, goal)
	assert_true(way.found, "a way over the bridge: expanded %d" % way.expanded_nodes)
	var on_deck: int = 0
	var here: Vector3 = start
	for waypoint: Vector3 in way.waypoints:
		assert_eq(world.resolve_movement(KIND_ZOMBIE, here, waypoint), waypoint, "every step of the way can be walked")
		assert_false(building.is_static_tile(building.grid.tile_of(waypoint)), "no waypoint in water or in a tree")
		if generator.river_kind_at(building.grid.tile_of(waypoint)) == ProceduralRivers.BRIDGE:
			on_deck += 1
		here = waypoint
	assert_true(on_deck >= 5, "the way leads over the deck: %d waypoints" % on_deck)
	_no_errors()


# ------------------------------------------------------------ forests

func test_trees_block_and_are_walked_around_and_leave_with_their_cell() -> void:
	var world: ServerWorld = _world()
	var generator: ProceduralMapGenerator = _map(world).generator()
	var building: BuildingService = _building(world)
	var player_id: String = world.join("alice").player_id
	var cell: Vector2i = _forest_cell(generator)
	var terrain: ProceduralCellTerrain = generator.terrain_of(cell)
	assert_true(terrain.trees.size() > 250)
	# A tree with free tiles to its west and east.
	var tree: Vector2i = Vector2i.ZERO
	for index: int in terrain.trees:
		var local: Vector2i = Vector2i(index % TILES, index / TILES)
		if local.x > 2 and local.x < TILES - 3 and local.y > 2 and local.y < TILES - 3 and terrain.kind_at(local - Vector2i(1, 0)) == ProceduralCellTerrain.LAND and terrain.kind_at(local + Vector2i(1, 0)) == ProceduralCellTerrain.LAND:
			tree = terrain.tile_of_index(index)
			break
	var west: Vector3 = _center(tree - Vector2i(1, 0))
	var east: Vector3 = _center(tree + Vector2i(1, 0))
	_move(world, player_id, west)
	_drain(world)
	assert_true(building.is_static_tile(tree))
	assert_true(world.resolve_movement(KIND_PLAYER, west, east).x < float(tree.x), "nobody walks through a tree")
	assert_true(world.resolve_movement(KIND_ZOMBIE, east, west).x > float(tree.x + 1))
	assert_true(world.is_line_blocked(west, east), "nor looks through it")
	assert_eq(building.place_structure(world, "dev_floor", tree, 0).reason, BuildingService.REASON_TERRAIN)
	var around: GridPathResult = _navigation(world).find_path(west, east)
	assert_true(around.found, "the way around the tree")
	assert_true(around.waypoints.size() >= 3)
	var here: Vector3 = west
	for waypoint: Vector3 in around.waypoints:
		assert_eq(world.resolve_movement(KIND_ZOMBIE, here, waypoint), waypoint)
		here = waypoint
	# Right through the forest, 40 m.
	var from: Vector3 = building.nearest_free_position(_center(cell * TILES + Vector2i(5, 25)), 4)
	var to: Vector3 = building.nearest_free_position(_center(cell * TILES + Vector2i(45, 25)), 4)
	var through: GridPathResult = _navigation(world).find_path(from, to)
	assert_true(through.found, "a way through the forest: expanded %d" % through.expanded_nodes)
	here = from
	for waypoint: Vector3 in through.waypoints:
		if world.resolve_movement(KIND_ZOMBIE, here, waypoint) != waypoint:
			fail("a step of the way through the forest is blocked")
			break
		here = waypoint
	# The forest leaves memory with its cells.
	assert_true(building.static_edge_count() > 1000)
	_move(world, player_id, Vector3(0.5, 0.0, 0.5))
	for _tick: int in range(5):
		world.step_systems(TICK)
		_cells(world).refresh(world)
	assert_false(world.is_cell_loaded(WorldCellGrid.id_of(cell)))
	assert_false(building.is_static_tile(tree), "the trees of a released cell block nothing")
	assert_eq(building.static_edge_count(), 0, "around the starting town there is no river and no tree")
	assert_eq(building.blocking_edge_count(), _blocking_structures(world), "only walls and closed doors are left")
	# And comes back the same.
	_move(world, player_id, west)
	assert_true(building.is_static_tile(tree))
	assert_true(world.resolve_movement(KIND_PLAYER, west, east).x < float(tree.x))
	assert_true((_cells(world).get_store() as WorldCellStore).saved_cell_ids().is_empty() or not (_cells(world).get_store() as WorldCellStore).saved_cell_ids().has(WorldCellGrid.id_of(cell)), "a cell of trees alone leaves no document")
	_no_errors()


func _blocking_structures(world: ServerWorld) -> int:
	var building: BuildingService = _building(world)
	var count: int = 0
	for structure_id: String in building.structure_ids():
		if building.is_edge_blocked(building.slot_of_structure(structure_id)) and building.slot_of_structure(structure_id).z != StructureGrid.Layer.TILE:
			count += 1
	return count


func test_a_player_who_stands_where_a_tree_or_water_now_is_gets_moved() -> void:
	var world: ServerWorld = _world()
	var generator: ProceduralMapGenerator = _map(world).generator()
	var building: BuildingService = _building(world)
	var cell: Vector2i = _forest_cell(generator)
	var terrain: ProceduralCellTerrain = generator.terrain_of(cell)
	var tree: Vector2i = terrain.tile_of_index(terrain.trees[terrain.trees.size() / 2])
	var player_id: String = world.join("alice").player_id
	_move(world, player_id, _center(tree))
	var moved: Vector3 = world.get_player(player_id).position
	assert_false(building.is_static_tile(building.grid.tile_of(moved)), "the player stands on free ground")
	assert_true(moved.distance_to(_center(tree)) < 3.0, "next to where it was")
	assert_eq(_map(world).players_moved_off_terrain, 1)
	# In water (the cell is in memory already when the player comes online).
	var river_cell: Vector2i = _river_cell(generator, false)
	var span: Vector2i = _water_span(generator, river_cell, 25)
	var wet: Vector3 = _center(Vector2i(span.x + 1, river_cell.y * TILES + 25))
	_move(world, player_id, _center(Vector2i(span.x - 4, river_cell.y * TILES + 25)))
	world.get_player(player_id).position = wet
	world.leave(player_id)
	var again: PlayerState = world.join("alice")
	assert_false(building.is_static_tile(building.grid.tile_of(again.position)), "a player who comes back in the water is put on the bank")
	assert_true(again.position.distance_to(wet) < 4.0)
	assert_eq(_map(world).players_moved_off_terrain, 2)
	_no_errors()


# ------------------------------------------------------------ worlds of generator version 1

func test_a_world_of_generator_version_1_keeps_its_cells_and_gets_the_new_map_elsewhere() -> void:
	# The old world: a player explored the middle of the first town away
	# from the start. One cell was released half-built.
	var store: WorldCellStore = WorldCellStore.new()
	var old_config: CompositionConfig = _config()
	old_config.procedural_map.max_pieces_per_tick = 7
	var crossing: Vector2i = Vector2i(17, -19)
	var old_area: Rect2i = Rect2i(crossing - Vector2i(8, 8), Vector2i(16, 16))
	var old_world: ServerWorld = _world_planned_as_version_1(old_config, store, old_area)
	var old_map: ProceduralMapService = _map(old_world)
	assert_eq(old_map.generator().towns()[1][ProceduralMapGenerator.KEY_TOWN_CORNER], crossing)
	var player_id: String = old_world.join("alice").player_id
	_move(old_world, player_id, Vector3(float(crossing.x) * CELL_M + 0.5, 0.0, float(crossing.y) * CELL_M + 0.5))
	for _tick: int in range(40):
		old_world.step_systems(TICK)
	assert_true(old_map.pending_cell_count() > 0, "some cells are still half-built")
	var explored: PackedStringArray = _cells(old_world).loaded_cell_ids()
	var old_pieces: Dictionary[String, PackedStringArray] = {}
	_move(old_world, player_id, Vector3(0.5, 0.0, 0.5))
	for _tick: int in range(5):
		old_world.step_systems(TICK)
		_cells(old_world).refresh(old_world)
	var saved: PackedStringArray = store.saved_cell_ids()
	assert_true(saved.size() >= 9, "the explored cells were saved: %d" % saved.size())
	# What generator version 1 wrote: version 1 in every record and in the
	# world document, and no list of legacy cells.
	var half_built: String = ""
	for cell_id: String in saved:
		assert_true(old_area.has_point(WorldCellGrid.parse_id(cell_id) as Vector2i), "test setup: %s was planned as version 1" % cell_id)
		var document: Dictionary = store.document_of(cell_id)
		var record: Variant = (document[WorldCellDocument.KEY_SYSTEMS] as Dictionary).get(ProceduralMapService.SYSTEM_ID, null)
		if record != null:
			assert_eq(int((record as Dictionary)[ProceduralMapService.KEY_GENERATOR_VERSION]), 1, "the record of %s is a version 1 record" % cell_id)
			if not bool((record as Dictionary)[ProceduralMapService.KEY_COMPLETE]) and half_built.is_empty() and old_map.generator().plan_cell(WorldCellGrid.parse_id(cell_id) as Vector2i).buildings.size() > 0:
				half_built = cell_id
	assert_false(half_built.is_empty(), "a cell was released half-built")
	var world_document: Dictionary = old_map.to_world_document()
	world_document[ProceduralMapService.KEY_GENERATOR_VERSION] = 1
	world_document.erase(ProceduralMapService.KEY_LEGACY_CELLS)
	world_document.erase(ProceduralMapService.KEY_LEGACY_CELLS_2)
	# What stood in the old world, had it been finished (the plan of version 1).
	for cell_id: String in saved:
		var rows: PackedStringArray = []
		for building: ProceduralBuilding in old_map.generator().plan_cell(WorldCellGrid.parse_id(cell_id) as Vector2i).buildings:
			for piece: Dictionary in building.pieces(false):
				var tile: Vector2i = piece[MapBuildingPlan.KEY_TILE]
				rows.append("%s|%d|%d|%d" % [str(piece[MapBuildingPlan.KEY_DEFINITION_ID]), tile.x, tile.y, int(piece[MapBuildingPlan.KEY_ROTATION])])
		rows.sort()
		old_pieces[cell_id] = rows
	old_world = null
	# The same save under this version.
	var world: ServerWorld = _world(_config(), store, false)
	var map: ProceduralMapService = _map(world)
	assert_eq(map.restore_world_document(world_document).size(), 0)
	var generator: ProceduralMapGenerator = map.generator()
	assert_eq(map.world_seed(), SEED)
	assert_eq(map.legacy_cell_ids(), saved, "every saved cell of the old world is a legacy cell")
	assert_true(map.legacy_cell_ids(ProceduralMapGenerator.FIRST_TERRAIN_VERSION).is_empty(), "of version 1: none is taken for a cell of version 2")
	assert_eq(Array(map.to_world_document()[ProceduralMapService.KEY_LEGACY_CELLS]), Array(saved), "and the world document keeps the list")
	assert_eq(Array(map.to_world_document()[ProceduralMapService.KEY_LEGACY_CELLS_2]), [])
	assert_eq(int(map.to_world_document()[ProceduralMapService.KEY_GENERATOR_VERSION]), ProceduralMapGenerator.GENERATOR_VERSION)
	assert_eq(Array(map.describe_for_clients()[ProceduralMapService.KEY_LEGACY_CELLS]), Array(saved), "clients are told")
	assert_eq(Array(map.describe_for_clients()[ProceduralMapService.KEY_LEGACY_CELLS_2]), [])
	player_id = world.join("alice").player_id
	_move(world, player_id, Vector3(float(crossing.x) * CELL_M + 0.5, 0.0, float(crossing.y) * CELL_M + 0.5))
	_drain(world)
	var building: BuildingService = _building(world)
	var landmarks_in_old_cells: int = 0
	for cell_id: String in saved:
		var cell: Vector2i = WorldCellGrid.parse_id(cell_id)
		if not world.is_cell_loaded(cell_id):
			continue
		var rows: PackedStringArray = []
		for structure_id: String in world.cell_index.entities_in_cell(cell_id, KIND_STRUCTURE):
			var structure: StructureInstance = building.get_structure(structure_id)
			rows.append("%s|%d|%d|%d" % [structure.definition_id, structure.tile.x, structure.tile.y, structure.rotation])
		rows.sort()
		assert_eq(rows, old_pieces[cell_id], "old cell %s holds exactly what generator version 1 planned" % cell_id)
		assert_true(generator.terrain_of(cell).is_plain(), "and no tree and no water")
		assert_eq(int(map.to_cell_document(cell_id).get(ProceduralMapService.KEY_GENERATOR_VERSION, 1)), 1, "its record stays a version 1 record")
		landmarks_in_old_cells += 1 if generator.landmark_cells().has(cell) else 0
		for building_plan: ProceduralBuilding in generator.plan_cell(cell).buildings:
			assert_eq(_config().procedural_map.archetype_by_id(building_plan.archetype_id).since_version, 1, "no new kind of building in an old cell")
	assert_true(map.is_cell_complete(half_built), "the half-built cell was finished as it was begun")
	assert_eq(map.skipped_structures + map.refused_structures, 0, "nothing was placed twice or refused")
	# New cells around them are of this version: records, and somewhere a new kind.
	var new_records: int = 0
	for cell_id: String in _cells(world).loaded_cell_ids():
		if not saved.has(cell_id) and not map.to_cell_document(cell_id).is_empty():
			assert_eq(int(map.to_cell_document(cell_id)[ProceduralMapService.KEY_GENERATOR_VERSION]), ProceduralMapGenerator.GENERATOR_VERSION)
			new_records += 1
	assert_true(new_records > 0 or explored.size() >= _cells(world).loaded_cell_ids().size(), "cells beyond the explored ones were generated by this version")
	# A document of this version is read back as it was written.
	var again: ServerWorld = _world(_config(), store, false)
	assert_eq(_map(again).restore_world_document(map.to_world_document()).size(), 0)
	assert_eq(_map(again).legacy_cell_ids(), saved)
	assert_eq(_map(again).generator().layout_fingerprint(), generator.layout_fingerprint())
	# Bad lists are refused.
	var bad: Dictionary = map.to_world_document()
	bad[ProceduralMapService.KEY_LEGACY_CELLS] = ["not a cell"]
	assert_true(_map(_world(_config(), WorldCellStore.new(), false)).restore_world_document(bad).size() > 0)
	bad[ProceduralMapService.KEY_LEGACY_CELLS] = "cell_1_1"
	assert_true(_map(_world(_config(), WorldCellStore.new(), false)).restore_world_document(bad).size() > 0)
	bad = map.to_world_document()
	bad[ProceduralMapService.KEY_LEGACY_CELLS_2] = ["not a cell"]
	assert_true(_map(_world(_config(), WorldCellStore.new(), false)).restore_world_document(bad).size() > 0)
	bad[ProceduralMapService.KEY_LEGACY_CELLS_2] = {"cell_1_1": true}
	assert_true(_map(_world(_config(), WorldCellStore.new(), false)).restore_world_document(bad).size() > 0)
	_no_errors()


func test_a_new_world_has_no_legacy_cells_and_tells_clients_its_seed() -> void:
	var world: ServerWorld = _world()
	var map: ProceduralMapService = _map(world)
	assert_true(map.legacy_cell_ids().is_empty())
	var described: Dictionary = map.describe_for_clients()
	assert_eq(described[ProceduralMapService.KEY_WORLD_SEED], str(SEED))
	assert_eq(described[ProceduralMapService.KEY_FINGERPRINT], map.generator().layout_fingerprint())
	assert_eq(Array(map.to_world_document()[ProceduralMapService.KEY_LEGACY_CELLS]), [])
	assert_eq(Array(map.to_world_document()[ProceduralMapService.KEY_LEGACY_CELLS_2]), [])
	assert_eq(described.size(), ClientTerrain.FRAGMENT_KEY_COUNT, "what clients are told has both lists of legacy cells")
	assert_eq(Array(described[ProceduralMapService.KEY_LEGACY_CELLS_2]), [])
	assert_eq(described[ProceduralMapService.KEY_HALF_EXTENT], 4000.0, "the shipped world is 8 km wide (F-35)")
	var none: CompositionConfig = _config()
	none.procedural_map = null
	assert_true(_map(_world(none)).describe_for_clients().is_empty(), "a server without a generated map describes none")


# ------------------------------------------------------------ NPCs

func test_npc_homes_stand_on_dry_land_and_searches_keep_to_one_bank() -> void:
	var world: ServerWorld = _world()
	var generator: ProceduralMapGenerator = _map(world).generator()
	var picker: NpcHomePicker = NpcHomePicker.new(generator, NpcHomeSettings.new())
	var taken: Dictionary = {}
	for index: int in range(25):
		var home: ProceduralBuilding = picker.pick("npc_%02d" % index, taken)
		assert_not_null(home, "NPC %d finds a home" % index)
		if home == null:
			return
		taken[home.building_id()] = true
		var footprint: Rect2i = home.footprint().grow(1)
		for x: int in range(footprint.position.x, footprint.end.x):
			for z: int in range(footprint.position.y, footprint.end.y):
				if generator.river_kind_at(Vector2i(x, z)) != ProceduralRivers.LAND:
					fail("the home %s stands in or at a river" % home.building_id())
		var layout: NpcHomeLayout = NpcHomeLayout.of(home.definition)
		assert_true(layout.is_valid())
		assert_false(generator.is_water_at(_center(layout.origin_tile + layout.home_offset)))
	# A town the river runs through: buildings on both banks; the ones a
	# search or a move may choose from one of them are all on its bank.
	var first: Vector3 = Vector3.ZERO
	var same: int = 0
	var across: int = 0
	var scavenging_centers: Array[Vector3] = []
	for x: int in range(10, 24):
		for z: int in range(-26, -12):
			for building: ProceduralBuilding in generator.plan_cell(Vector2i(x, z)).buildings:
				scavenging_centers.append(_center(building.definition.origin_tile + building.definition.size_tiles / 2))
	first = scavenging_centers[0]
	for center: Vector3 in scavenging_centers:
		if generator.same_bank(first, center):
			same += 1
		else:
			across += 1
	assert_true(same > 20 and across > 20, "the town has buildings on both banks: %d and %d" % [same, across])
	_no_errors()
