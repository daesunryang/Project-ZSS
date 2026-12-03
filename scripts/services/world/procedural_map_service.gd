class_name ProceduralMapService
extends ServerSystem
## Places the generated part of the map (ProceduralMapGenerator: towns,
## farms, their containers and first zombies) in a world, cell by cell, the
## first time each cell comes into memory (F-33, docs/09 §15.3.1). System id
## "procedural_map".
##
## Never the whole map: a world of 80 x 80 cells is not generated when it is
## created. When WorldCellService brought a cell into memory (LOADING ->
## PRELOADED) this system asks the generator what the cell holds. A cell
## that holds nothing costs one plan and leaves no trace. Any other cell is
## queued and built in step(): `max_pieces_per_tick` structure pieces per
## server tick, in the order the cells arrived (a cell that becomes ACTIVE
## goes to the front). A cell that becomes ACTIVE with a player in it or next
## to it is finished at once (a wall never appears around somebody); the
## preload ring is one cell wider than the active area, so cells a walking
## player comes to were finished long before.
##
## Once per cell: the cell document records how many buildings of the cell
## were placed, how many pieces of the building that is being placed, and
## whether the cell is complete (`systems.procedural_map` =
## {schema_version, generator_version, buildings_done, pieces_done,
## complete}). The record is saved in the same generation as
## the structures it describes, so neither a restart nor a cell that is
## loaded again places anything twice, and what players changed (a
## demolished wall, an emptied container) stays changed. A cell that was
## released half-built goes on with its next piece when it is loaded
## again. A complete cell keeps what it has when the generator or its
## settings change later.
##
## The seed: a new world takes ProceduralMapSettings.world_seed (0 = a
## random one) and keeps it in its world document. A world that was saved
## before it had a generated map takes the configured seed the first time it
## is started and keeps it from then on.
##
## The land (F-34, docs/09 §15.3.2): rivers and trees are no entities. When
## a cell comes into memory this system asks the generator for its terrain
## and gives the edges nobody crosses (river banks, trees) and the tiles
## nothing is built on to BuildingService.set_static_blockers, under the
## cell's id; when the cell leaves memory it takes them back. Nothing of the
## land is saved or sent: the server and every client work it out from the
## world seed (TerrainNetModule sends the seed). A player who stands in
## water or in a tree when the land of a cell arrives (a world made before
## the land existed) is moved to the nearest free tile.
##
## Worlds made by generator version 1 (F-33): the first time such a world
## is started with this version, the cells that have a saved document
## become its "legacy cells" (the world document keeps the list). The
## generator plans a legacy cell as version 1 did and gives it no river and
## no tree, so nothing that stands there changes and a half-built cell is
## finished as it was begun. Every other cell is planned by the current
## version. A cell whose record names an older version and that is not in
## the list (a save that was put together by hand) joins it when it is
## loaded.
##
## Worlds made by generator version 2 (F-34), started with version 3
## (F-35): the same once more. The cells that have a saved document and are
## not legacy cells of version 1 become legacy cells of version 2 (the
## world document keeps them in a list of their own). The generator plans
## them, and works out their rivers and trees, exactly as version 2 did.
## The world itself grows: its cell grid now reaches as far as the
## configured play area (WorldPersistence sorts the saved cells into the
## wider grid once; their ids stay the same), and the land outside the old
## 4 km square is new. Towns, roads and rivers of the old square stay where
## they were.
##
## The real Busan map (busan-phase0, notes/busan-phase0.md §3): a world is
## made as ONE kind of map and stays that kind. configure_map() says what a
## NEW world becomes ("procedural", or "busan_namgu" with its region
## packs); the world document then keeps `map_id` (a document without it is
## a procedural world) and, for Busan, the regions it uses as
## [{id, content_version, sha256}]. On restore the saved kind wins over
## what was asked for: a procedural world never becomes Busan and the other
## way round. A Busan world starts only when every saved region is still in
## the index with the same content version and sha256 (otherwise the
## restore fails with an error); regions that are in use now and not in the
## save are added behind the saved ones and saved from then on. A Busan
## world has no legacy cells. Its generator is a BusanMapGenerator; its
## cells place BusanCellPlan.placed_buildings() (a building can cross cell
## borders, each cell places its own part), new characters start on the
## pack's spawn tile (spawn_position_or_null, a seam ServerWorld asks), and
## the hand-made start town is not placed (has_hand_made_start).
##
## Everything is placed through the server rules of the systems that own
## the entities: BuildingService.place_completed_structure,
## ContainerService.create_container (with a source key, so one placement is
## never two containers) and ZombieService.spawn_zombie. A piece whose slot
## is taken or whose edge somebody stands in is left out and counted.
##
## Zombies and the zombie limit (F-38, docs/09 §15.3.4). A cell gets all of
## its zombies at once or none of them yet. When the area of the cell
## (ZombieService.spawn_room_at) has no room for all of them, the cell is
## built but stays "not complete" in its record and waits:
##   - while it is in memory, this system looks again every
##     ZombieSettings.deferred_spawn_retry_sec, the cells in the order they
##     began to wait, and places the zombies of a waiting cell when there is
##     room AND the cell is not simulated (no player within the active
##     radius: nobody sees a zombie appear);
##   - a waiting cell that leaves memory is saved as built but not complete
##     (the record that always existed; nothing new is saved), so it tries
##     again when it is loaded the next time, like a cell whose last
##     building was just finished.
## Nothing is placed twice: a cell is marked complete in the same step that
## gives it its zombies. A cell that asks for more zombies than one area can
## ever hold gets as many as an area holds; the rest is counted in
## `skipped_zombies`.
##
## Cells near a player on the Busan map (busan-phase0, docs/15 §35.3
## BSN-25). A Busan cell holds several hundred structure pieces, and a
## player who joins, comes back to life or is moved far has nine cells
## around it that become ACTIVE in one tick: finishing them all then cost
## most of a second in that one tick (measured, docs/15 §35.3). So a Busan
## cell that comes into memory unbuilt with a player in it or next to it is
## built whole right then. WorldCellService brings cells in one per tick
## and holds the player until they are in (F-37), so the nine cells are
## built over nine ticks instead of one. (A world whose cells are loaded on
## the server thread brings them all in within one look: nothing changes
## for it, the same cells are built in the same order in the same tick.)
## The rule above still holds: whatever is unbuilt when the cell becomes
## ACTIVE near a player is finished at once. The generated map is built as
## before.

const SYSTEM_ID: String = "procedural_map"
const SCHEMA_VERSION: int = 1
const CELL_SCHEMA_VERSION: int = 1
const KEY_WORLD_SEED: String = "world_seed"
const KEY_GENERATOR_VERSION: String = "generator_version"
const KEY_BUILDINGS_DONE: String = "buildings_done"
## Structure pieces placed of the building that is being placed.
const KEY_PIECES_DONE: String = "pieces_done"
const KEY_COMPLETE: String = "complete"
## World document: the ids of the legacy cells (see the header), sorted.
const KEY_LEGACY_CELLS: String = "legacy_cells"
## World document: the ids of the cells that are planned as generator
## version 2 planned them (F-35), sorted. KEY_LEGACY_CELLS names those of
## version 1.
const KEY_LEGACY_CELLS_2: String = "legacy_cells_2"
## World document and describe_for_clients(): what kind of map the world is
## (BusanMapSettings.MAP_IDS; absent = "procedural") and, for Busan, its
## regions in the world's order.
const KEY_MAP_ID: String = "map_id"
const KEY_REGIONS: String = "regions"
## describe_for_clients(): the play area, the size of a building tile and
## the generator's layout fingerprint.
const KEY_HALF_EXTENT: String = "world_half_extent_m"
const KEY_GRID_MODULE: String = "grid_module_m"
const KEY_FINGERPRINT: String = "fingerprint"
## A player in water or in a tree is moved to a free tile at most this many
## tiles away.
const FREE_TILE_SEARCH_RINGS: int = 12
## A cell that becomes ACTIVE with an online player this many cells away or
## closer is finished at once.
const FINISH_NOW_RADIUS_CELLS: int = 1
## Refusals of a structure piece that are expected and only counted.
const SKIPPABLE_STRUCTURE_REASONS: PackedStringArray = [BuildingService.REASON_SLOT_OCCUPIED, BuildingService.REASON_BLOCKED_BY_ENTITY]
const UNKNOWN_SEED: int = -1
const NO_BUDGET_LIMIT: int = -1

## Diagnostics (tests / profiling), since this system was created.
var cells_completed: int = 0
var cells_finished_at_once: int = 0
## Busan cells built whole when they came into memory because a player was
## near (see the header).
var cells_built_ahead: int = 0
var buildings_placed: int = 0
var structures_placed: int = 0
var containers_placed: int = 0
var zombies_placed: int = 0
var skipped_structures: int = 0
var refused_structures: int = 0
var skipped_containers: int = 0
var skipped_zombies: int = 0
## F-38: times a cell had to wait for its zombies (the area was full), and
## zombies that were placed after such a wait.
var deferred_zombie_cells: int = 0
var deferred_zombies_placed: int = 0
## Wall-clock microseconds spent placing, and the longest single step().
var placing_usec: int = 0
var max_step_usec: int = 0
## Cells whose land was given to BuildingService, the time that took and
## the slowest cell (microseconds); players moved out of water or a tree.
var terrain_cells_installed: int = 0
var terrain_usec: int = 0
var max_terrain_usec: int = 0
var players_moved_off_terrain: int = 0

var _settings: ProceduralMapSettings
var _grid_module_m: float = 1.0
var _world_ref: WeakRef = null
var _seed: int = UNKNOWN_SEED
var _generator: ProceduralMapGenerator = null
## cell_id -> {buildings_done: int, pieces_done: int, complete: bool,
## generator_version: int} of the cells in memory that have a record.
var _records: Dictionary[String, Dictionary] = {}
## cell_id -> the plan of a cell that is in memory and not complete.
var _plans: Dictionary[String, ProceduralCellPlan] = {}
## Ids of those cells in the order they are built.
var _queue: Array[String] = []
## cell_id -> the structure pieces of the building that is being placed.
var _pieces: Dictionary[String, Array] = {}
## The legacy cells of this world and the generator version each keeps
## (see the header).
var _legacy_cells: Dictionary[Vector2i, int] = {}
## F-38: built cells in memory that wait for room for their zombies, in the
## order they began to wait, and what they wait for.
var _zombie_waiting: Array[String] = []
var _zombie_waiting_positions: Dictionary[String, PackedVector3Array] = {}
var _zombie_retry_wait_sec: float = 0.0
## False until this world knows its legacy cells: a new world has none, a
## saved one has them in its document or finds them once in its cell store.
var _legacy_known: bool = false
## The generator version the saved cells this world has not listed yet were
## made by (the version of its world document).
var _unlisted_cells_version: int = ProceduralMapGenerator.FIRST_VERSION
## The Busan map (see the header): its settings (null = this server has
## none), what a new world is made as, the kind this world is ("" = not
## decided: neither seeded nor restored with a map), and its region packs.
var _busan: BusanMapSettings = null
var _new_world_map_id: String = BusanMapSettings.MAP_ID_PROCEDURAL
var _new_world_extra_regions: PackedStringArray = []
var _map_id: String = ""
var _regions: BusanRegionSet = null


## `settings` null = this world gets no generated map (tests, tools).
func _init(settings: ProceduralMapSettings, grid_module_m: float) -> void:
	_settings = settings
	_grid_module_m = grid_module_m


func get_system_id() -> String:
	return SYSTEM_ID


# ------------------------------------------------------------ public API

## What a NEW world of this server is made as (before it is seeded or
## restored; ServerComposition). `map_id`: one of BusanMapSettings.MAP_IDS,
## "" = what `busan_settings.enabled` says. `extra_region_ids`: regions
## used besides the default ones of the index and the settings' own.
func configure_map(busan_settings: BusanMapSettings, map_id: String = "", extra_region_ids: PackedStringArray = PackedStringArray()) -> void:
	_busan = busan_settings
	_new_world_map_id = map_id
	if map_id.is_empty():
		_new_world_map_id = BusanMapSettings.MAP_ID_BUSAN if busan_settings != null and busan_settings.enabled else BusanMapSettings.MAP_ID_PROCEDURAL
	_new_world_extra_regions = extra_region_ids.duplicate()
	if busan_settings != null:
		for region_id: String in busan_settings.extra_region_ids:
			if not _new_world_extra_regions.has(region_id):
				_new_world_extra_regions.append(region_id)


## The kind of map this world is (BusanMapSettings.MAP_IDS).
func map_id() -> String:
	return _map_id if not _map_id.is_empty() else BusanMapSettings.MAP_ID_PROCEDURAL


func is_busan() -> bool:
	return _map_id == BusanMapSettings.MAP_ID_BUSAN


## The region packs of a Busan world (null otherwise).
func regions() -> BusanRegionSet:
	return _regions


## False for a world whose map has nothing at the origin (Busan): the
## hand-made start town is not placed there (MapContentService) and nobody
## is put on its spots (NpcService).
func has_hand_made_start() -> bool:
	return not is_busan()


## The same for a world that is being made right now and is not seeded yet
## (MapContentService is seeded before this system).
func new_world_has_hand_made_start() -> bool:
	return _new_world_map_id != BusanMapSettings.MAP_ID_BUSAN


## Where a new character starts when the map says so (Vector3), or null:
## the configured spawn position then (ServerWorld.new_character_position).
func spawn_position_or_null() -> Variant:
	if not is_busan():
		return null
	var maker: BusanMapGenerator = generator() as BusanMapGenerator
	return maker.spawn_position() if maker != null and maker.is_usable() else null

func is_enabled() -> bool:
	return _settings != null


## The seed of this world's layout (UNKNOWN_SEED before it was decided:
## no settings, or a world that was not seeded or restored yet).
func world_seed() -> int:
	return _seed


## The generator of this world (null without settings or a world). Other
## server systems ask it where the generated buildings are without loading
## a cell (F-28: where an NPC can live).
func generator() -> ProceduralMapGenerator:
	var world: ServerWorld = _world()
	if _settings == null or world == null:
		return null
	if _generator == null:
		_ensure_seed()
		if not _legacy_known:
			_find_legacy_cells(world)
		var signature: Dictionary = world.cell_grid.signature()
		var low: Array = signature[WorldCellGrid.KEY_BOUNDS_MIN]
		var high: Array = signature[WorldCellGrid.KEY_BOUNDS_MAX]
		if is_busan():
			_generator = BusanMapGenerator.new(_settings, _busan, _regions, _seed, world.cell_grid.cell_size_m, Vector2(float(low[0]), float(low[1])), Vector2(float(high[0]), float(high[1])), world.gameplay.world_half_extent_m, _grid_module_m)
			if not _generator.is_usable():
				GameLogger.error("map", "the Busan map cannot be used in this world (region packs, cell size or tile size do not fit)", {"world_id": world.world_id, "regions": ",".join(_regions.region_ids()) if _regions != null else "", "operation": "make_generator"})
			return _generator
		_generator = ProceduralMapGenerator.new(_settings, _seed, world.cell_grid.cell_size_m, Vector2(float(low[0]), float(low[1])), Vector2(float(high[0]), float(high[1])), world.gameplay.world_half_extent_m, _grid_module_m, _legacy_cells)
	return _generator


## The ids of the legacy cells of this world that keep the plan of one
## generator version, sorted (see the header).
func legacy_cell_ids(generator_version: int = ProceduralMapGenerator.FIRST_VERSION) -> PackedStringArray:
	var ids: PackedStringArray = []
	for cell: Vector2i in _legacy_cells:
		if _legacy_cells[cell] == generator_version:
			ids.append(WorldCellGrid.id_of(cell))
	ids.sort()
	return ids


## What a client needs to work out the same map (TerrainNetModule): the
## seed as text, the legacy cells, the size of the play area and of a
## building tile, and the generator's fingerprint. {} without a map.
func describe_for_clients() -> Dictionary:
	var maker: ProceduralMapGenerator = generator()
	var world: ServerWorld = _world()
	if maker == null or world == null:
		return {}
	return {KEY_WORLD_SEED: str(_seed), KEY_GENERATOR_VERSION: ProceduralMapGenerator.GENERATOR_VERSION, KEY_LEGACY_CELLS: legacy_cell_ids(), KEY_LEGACY_CELLS_2: legacy_cell_ids(ProceduralMapGenerator.FIRST_TERRAIN_VERSION), KEY_HALF_EXTENT: world.gameplay.world_half_extent_m, KEY_GRID_MODULE: _grid_module_m, KEY_FINGERPRINT: maker.layout_fingerprint(), KEY_MAP_ID: map_id(), KEY_REGIONS: _regions.rows() if is_busan() and _regions != null else []}


## Number of cells that are in memory and still being built.
func pending_cell_count() -> int:
	return _queue.size()


## True when the cell is in memory and everything the generator gives it was
## placed (also true for a loaded cell that gets nothing, and for a built
## cell that only waits for room for its zombies, F-38).
func is_cell_complete(cell_id: String) -> bool:
	return not _plans.has(cell_id)


## Built cells in memory that wait for room for their zombies (F-38).
func waiting_zombie_cell_count() -> int:
	return _zombie_waiting.size()


## True while the built cell waits for room for its zombies (F-38).
func is_cell_waiting_for_zombies(cell_id: String) -> bool:
	return _zombie_waiting_positions.has(cell_id)


## Builds everything that is queued and can be built now (tests, tools).
func finish_pending(world: ServerWorld) -> void:
	var cell_id: String = _next_buildable(world)
	while not cell_id.is_empty():
		_advance(world, cell_id, NO_BUDGET_LIMIT)
		cell_id = _next_buildable(world)


## Builds everything that is still to be built in one cell that is in memory
## (F-28: an NPC is put into a house of the cell right now). True when the
## cell is in memory and complete afterwards. A cell that is being saved is
## left alone (false).
func finish_cell_now(world: ServerWorld, cell_id: String) -> bool:
	if world == null or not world.is_cell_loaded(cell_id):
		return false
	if _plans.has(cell_id):
		var cells: WorldCellService = world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService
		if cells != null and cells.state_of(cell_id) == WorldCellLifecycle.State.SAVING:
			return false
		_advance(world, cell_id, NO_BUDGET_LIMIT)
	return not _plans.has(cell_id)


# ------------------------------------------------------------ ServerSystem

func on_registered(world: ServerWorld) -> void:
	_world_ref = weakref(world)
	world.set_spawn_position_source(Callable(self, "spawn_position_or_null"))
	var cells: WorldCellService = world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService
	if _settings != null and cells != null:
		cells.cell_state_changed.connect(_on_cell_state_changed)


## A new world decides its seed now; nothing is placed.
func seed_new_world(world: ServerWorld) -> Error:
	if _settings == null:
		return OK
	_ensure_seed()
	# A new world has no cell of an older generator.
	_legacy_known = true
	_map_id = _new_world_map_id if BusanMapSettings.is_map_id(_new_world_map_id) else BusanMapSettings.MAP_ID_PROCEDURAL
	_generator = null
	if is_busan():
		var problem: String = _open_regions(PackedStringArray())
		if not problem.is_empty():
			GameLogger.error("map", "a new world cannot be made as the Busan map", {"world_id": world.world_id, "reason": problem, "operation": "seed_world"})
			return ERR_INVALID_DATA
	GameLogger.info("map", "generated map: seed decided", {"world_id": world.world_id, "world_seed": str(_seed), "generator_version": ProceduralMapGenerator.GENERATOR_VERSION, "map_id": map_id(), "regions": ",".join(_regions.region_ids()) if _regions != null else ""})
	return OK


func step(world: ServerWorld, action_delta: float, _world_delta: float) -> void:
	if not _zombie_waiting.is_empty():
		_step_waiting_zombies(world, action_delta)
	if _queue.is_empty():
		return
	var started_usec: int = Time.get_ticks_usec()
	var budget: int = _settings.max_pieces_per_tick
	while budget > 0:
		var cell_id: String = _next_buildable(world)
		if cell_id.is_empty():
			break
		budget -= _advance(world, cell_id, budget)
	max_step_usec = maxi(max_step_usec, Time.get_ticks_usec() - started_usec)


## A player who comes into the world in water or in a tree (its cell was
## in memory already) is moved to free ground.
func on_player_online(world: ServerWorld, player_id: String) -> void:
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	if _settings != null and building != null:
		_move_off_terrain(world, building, player_id)


func on_character_started(world: ServerWorld, player_id: String) -> void:
	on_player_online(world, player_id)


func on_cell_activated(world: ServerWorld, cell_id: String) -> void:
	if not _plans.has(cell_id):
		return
	if _is_player_near(world, cell_id):
		cells_finished_at_once += 1
		_advance(world, cell_id, NO_BUDGET_LIMIT)
	else:
		# Somebody will see it soon: it goes to the front.
		_queue.erase(cell_id)
		_queue.push_front(cell_id)


func to_cell_document(cell_id: String) -> Dictionary:
	if not _records.has(cell_id):
		return {}
	var record: Dictionary = _records[cell_id]
	return {"schema_version": CELL_SCHEMA_VERSION, KEY_GENERATOR_VERSION: int(record[KEY_GENERATOR_VERSION]), KEY_BUILDINGS_DONE: int(record[KEY_BUILDINGS_DONE]), KEY_PIECES_DONE: int(record[KEY_PIECES_DONE]), KEY_COMPLETE: bool(record[KEY_COMPLETE])}


func restore_cell_document(_world_arg: ServerWorld, cell_id: String, document: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not ItemInstance.is_integer_value(document.get("schema_version", null)) or int(document["schema_version"]) != CELL_SCHEMA_VERSION:
		errors.append("procedural_map: cell %s: unsupported schema_version" % cell_id)
		return errors
	if not ItemInstance.is_integer_value(document.get(KEY_GENERATOR_VERSION, null)) or not ItemInstance.is_integer_value(document.get(KEY_BUILDINGS_DONE, null)) or int(document[KEY_BUILDINGS_DONE]) < 0 or not ItemInstance.is_integer_value(document.get(KEY_PIECES_DONE, null)) or int(document[KEY_PIECES_DONE]) < 0 or typeof(document.get(KEY_COMPLETE, null)) != TYPE_BOOL:
		errors.append("procedural_map: cell %s: invalid record" % cell_id)
		return errors
	_records[cell_id] = {KEY_GENERATOR_VERSION: int(document[KEY_GENERATOR_VERSION]), KEY_BUILDINGS_DONE: int(document[KEY_BUILDINGS_DONE]), KEY_PIECES_DONE: int(document[KEY_PIECES_DONE]), KEY_COMPLETE: bool(document[KEY_COMPLETE])}
	return errors


func release_cell(world_arg: ServerWorld, cell_id: String) -> void:
	var building: BuildingService = world_arg.get_system(BuildingService.SYSTEM_ID) as BuildingService if world_arg != null else null
	if building != null:
		building.clear_static_blockers(cell_id)
	_records.erase(cell_id)
	_pieces.erase(cell_id)
	if _zombie_waiting_positions.erase(cell_id):
		_zombie_waiting.erase(cell_id)
	if _plans.erase(cell_id):
		_queue.erase(cell_id)


## The seed of this world ({} while there is none to remember).
func to_world_document() -> Dictionary:
	if _seed == UNKNOWN_SEED:
		if _settings == null:
			return {}
		_ensure_seed()
	if not _legacy_known and _world() != null:
		_find_legacy_cells(_world())
	var document: Dictionary = {"schema_version": SCHEMA_VERSION, KEY_WORLD_SEED: str(_seed), KEY_GENERATOR_VERSION: ProceduralMapGenerator.GENERATOR_VERSION, KEY_LEGACY_CELLS: Array(legacy_cell_ids()), KEY_LEGACY_CELLS_2: Array(legacy_cell_ids(ProceduralMapGenerator.FIRST_TERRAIN_VERSION)), KEY_MAP_ID: map_id()}
	if is_busan() and _regions != null:
		document[KEY_REGIONS] = Array(_regions.describe())
	return document


func restore_world_document(document: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not ItemInstance.is_integer_value(document.get("schema_version", null)) or int(document["schema_version"]) != SCHEMA_VERSION:
		errors.append("procedural_map: unsupported schema_version")
		return errors
	var seed_text: Variant = document.get(KEY_WORLD_SEED, null)
	if typeof(seed_text) != TYPE_STRING or not (seed_text as String).is_valid_int() or (seed_text as String).to_int() < 1 or (seed_text as String).to_int() > ProceduralMapSettings.MAX_WORLD_SEED:
		errors.append("procedural_map: world_seed must be a whole number as text")
		return errors
	# The legacy cells: a document of this version names them (maybe none); a
	# document of generator version 1 does not, and they are found in the
	# cell store the first time the generator is asked for.
	var legacy: Variant = document.get(KEY_LEGACY_CELLS, null)
	var cells: Dictionary[Vector2i, int] = {}
	# The lists of versions 1 and 2. A document of version 2 has only the
	# first one: its other saved cells are found in the cell store below.
	var lists: Dictionary[String, int] = {KEY_LEGACY_CELLS_2: ProceduralMapGenerator.FIRST_TERRAIN_VERSION, KEY_LEGACY_CELLS: ProceduralMapGenerator.FIRST_VERSION}
	for key: String in lists:
		var listed: Variant = document.get(key, null)
		if listed == null:
			continue
		if typeof(listed) != TYPE_ARRAY:
			errors.append("procedural_map: %s must be a list of cell ids" % key)
			return errors
		for cell_id: Variant in (listed as Array):
			var cell: Variant = WorldCellGrid.parse_id(str(cell_id)) if typeof(cell_id) == TYPE_STRING else null
			if cell == null:
				errors.append("procedural_map: %s holds something that is no cell id" % key)
				return errors
			cells[cell as Vector2i] = lists[key]
	var saved_version: Variant = document.get(KEY_GENERATOR_VERSION, null)
	var document_version: int = int(saved_version) if ItemInstance.is_integer_value(saved_version) else ProceduralMapGenerator.FIRST_VERSION
	if legacy == null:
		document_version = ProceduralMapGenerator.FIRST_VERSION
	# What kind of map the world is: the saved kind, whatever a new world
	# of this server would be. A document without it is a procedural world.
	var saved_map_id: Variant = document.get(KEY_MAP_ID, BusanMapSettings.MAP_ID_PROCEDURAL)
	if typeof(saved_map_id) != TYPE_STRING or not BusanMapSettings.is_map_id(str(saved_map_id)):
		errors.append("procedural_map: unknown map_id")
		return errors
	if str(saved_map_id) == BusanMapSettings.MAP_ID_BUSAN:
		var problem: String = _restore_regions(document.get(KEY_REGIONS, null))
		if not problem.is_empty():
			errors.append("procedural_map: " + problem)
			return errors
		cells.clear()
		document_version = ProceduralMapGenerator.GENERATOR_VERSION
	else:
		_regions = null
	if str(saved_map_id) != _new_world_map_id:
		GameLogger.info("map", "the world keeps the kind of map it was made as", {"map_id": str(saved_map_id), "asked_for": _new_world_map_id, "operation": "restore_world"})
	_map_id = str(saved_map_id)
	_seed = (seed_text as String).to_int()
	_legacy_cells = cells
	_unlisted_cells_version = clampi(document_version, ProceduralMapGenerator.FIRST_VERSION, ProceduralMapGenerator.GENERATOR_VERSION)
	_legacy_known = document_version >= ProceduralMapGenerator.GENERATOR_VERSION
	_generator = null
	# Now, while the cell store still lists what the older generator saved (a
	# world whose grid grew is sorted into the new grid right after this).
	if not _legacy_known and _world() != null:
		var cell_service: WorldCellService = _world().get_system(WorldCellService.SYSTEM_ID) as WorldCellService
		if cell_service != null and cell_service.get_store() != null:
			_find_legacy_cells(_world())
	return errors


# ------------------------------------------------------------ internals

func _world() -> ServerWorld:
	return _world_ref.get_ref() as ServerWorld if _world_ref != null else null


## Opens the region packs of a Busan world: the saved regions (their order
## stays), then the default regions of the index and the configured extra
## ones that are not among them. "" or why the map cannot be used.
func _open_regions(saved_ids: PackedStringArray) -> String:
	_regions = null
	if _busan == null:
		return "this server has no Busan map settings"
	var index: BusanMapIndex = BusanMapIndex.load_directory(_busan.packs_path)
	if not index.is_usable():
		return "region index of %s: %s" % [_busan.packs_path, index.error]
	var opened: BusanRegionSet = BusanRegionSet.open(index, BusanRegionSet.ordered_ids(index, saved_ids, _new_world_extra_regions), _busan.tile_cache_cells)
	if not opened.is_usable():
		return opened.error
	_regions = opened
	return ""


## The regions of a saved Busan world ([{id, content_version, sha256}]):
## every one of them must be in the index as it was saved. "" or what is
## wrong.
func _restore_regions(saved: Variant) -> String:
	if typeof(saved) != TYPE_ARRAY or (saved as Array).is_empty() or (saved as Array).size() > BusanMapSettings.MAX_REGIONS:
		return "regions must list the regions of a Busan world"
	var ids: PackedStringArray = []
	for raw: Variant in (saved as Array):
		if typeof(raw) != TYPE_DICTIONARY:
			return "a saved region is no object"
		var row: Dictionary = raw
		var region_id: Variant = row.get(BusanRegionSet.KEY_ID, null)
		var sha256: Variant = row.get(BusanRegionSet.KEY_SHA256, null)
		if typeof(region_id) != TYPE_STRING or not BusanMapIndex.is_region_id(str(region_id)) or ids.has(str(region_id)) or typeof(sha256) != TYPE_STRING or not BusanMapIndex.is_sha256(str(sha256)) or not ItemInstance.is_integer_value(row.get(BusanRegionSet.KEY_CONTENT_VERSION, null)):
			return "a saved region needs id, content_version and sha256"
		ids.append(str(region_id))
	var problem: String = _open_regions(ids)
	if not problem.is_empty():
		return "the Busan map this world was made with cannot be opened (%s)" % problem
	for index: int in range(ids.size()):
		var row: Dictionary = (saved as Array)[index]
		if _regions.hashes[index] != str(row[BusanRegionSet.KEY_SHA256]) or _regions.packs[index].content_version != int(row[BusanRegionSet.KEY_CONTENT_VERSION]):
			var changed: String = ids[index]
			_regions = null
			return "region %s is not the one this world was made with (its content version or sha256 changed)" % changed
	if _regions.size() > ids.size():
		GameLogger.info("map", "regions joined the Busan map of this world", {"regions": ",".join(_regions.region_ids().slice(ids.size())), "operation": "restore_world"})
	return ""


## Decides the seed of a world that has none yet: the configured one, or a
## random one when the settings say 0.
func _ensure_seed() -> void:
	if _seed != UNKNOWN_SEED:
		return
	if _settings != null and _settings.world_seed > 0:
		_seed = _settings.world_seed
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	# One draw, exact in JSON, never 0 (the settings' "random" sentinel).
	_seed = int(rng.randi()) + 1


func _on_cell_state_changed(cell_id: String, from: int, to: int) -> void:
	if from != WorldCellLifecycle.State.LOADING or to != WorldCellLifecycle.State.PRELOADED:
		return
	var world: ServerWorld = _world()
	if world == null or _plans.has(cell_id):
		return
	var record: Dictionary = _records.get(cell_id, {})
	var cell: Variant = WorldCellGrid.parse_id(cell_id)
	var maker: ProceduralMapGenerator = generator()
	if cell == null or maker == null:
		return
	# (A Busan world has no legacy cells: its cell versions are of another
	# kind, BusanMapGenerator.CELL_VERSION_BASE.)
	if not is_busan() and not record.is_empty() and int(record[KEY_GENERATOR_VERSION]) < ProceduralMapGenerator.GENERATOR_VERSION and not maker.is_legacy_cell(cell as Vector2i):
		# A cell of an older generator the list did not name: it joins it.
		_legacy_cells[cell as Vector2i] = maxi(int(record[KEY_GENERATOR_VERSION]), ProceduralMapGenerator.FIRST_VERSION)
		_generator = null
		maker = generator()
		GameLogger.info("map", "a cell of an older generator version joined the legacy cells", {"world_id": world.world_id, "cell_id": cell_id, "generator_version": int(record[KEY_GENERATOR_VERSION]), "operation": "generate_cell"})
	var plan: ProceduralCellPlan = maker.plan_cell(cell as Vector2i)
	_install_terrain(world, cell_id, maker.terrain_of(cell as Vector2i, plan))
	if bool(record.get(KEY_COMPLETE, false)):
		return
	if not record.is_empty() and int(record[KEY_GENERATOR_VERSION]) != plan.generator_version:
		# Half-built by another generator: its plan is gone. It keeps what it has.
		GameLogger.warning("map", "a cell half-built by another generator version keeps what it has", {"world_id": world.world_id, "cell_id": cell_id, "generator_version": int(record[KEY_GENERATOR_VERSION]), "operation": "generate_cell"})
		record[KEY_COMPLETE] = true
		mark_cell_save_dirty(cell_id)
		return
	if plan.is_empty():
		return
	_plans[cell_id] = plan
	_queue.append(cell_id)
	if is_busan() and _is_player_near(world, cell_id):
		# Busan: built now, in the tick it came in (see the header).
		cells_built_ahead += 1
		_advance(world, cell_id, NO_BUDGET_LIMIT)


## Gives the land of a cell that came into memory to BuildingService (see
## the header) and moves players out of its water and trees.
func _install_terrain(world: ServerWorld, cell_id: String, terrain: ProceduralCellTerrain) -> void:
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	if building == null:
		return
	var started_usec: int = Time.get_ticks_usec()
	var edges: PackedInt64Array = terrain.blocked_edge_keys()
	if edges.is_empty() and terrain.is_plain():
		building.clear_static_blockers(cell_id)
		return
	building.set_static_blockers(cell_id, edges, terrain.blocked_tile_keys(), terrain.buildable_edge_keys())
	terrain_cells_installed += 1
	for player_id: String in world.online_player_ids():
		if world.get_player(player_id) != null and world.cell_id_at(world.get_player(player_id).position) == cell_id:
			_move_off_terrain(world, building, player_id)
	var spent: int = Time.get_ticks_usec() - started_usec
	terrain_usec += spent
	max_terrain_usec = maxi(max_terrain_usec, spent)


## Moves a player who stands in water or in a tree to the nearest free tile.
func _move_off_terrain(world: ServerWorld, building: BuildingService, player_id: String) -> void:
	var player: PlayerState = world.get_player(player_id)
	if player == null or not building.is_static_tile(building.grid.tile_of(player.position)):
		return
	GameLogger.info("map", "a player stood in water or in a tree and was moved to free ground", {"world_id": world.world_id, "player_id": player_id, "operation": "install_terrain"})
	player.position = building.nearest_free_position(player.position, FREE_TILE_SEARCH_RINGS)
	players_moved_off_terrain += 1


## Finds the legacy cells of a world that does not know them yet (a world
## saved by generator version 1, or before there was a generated map): every
## cell its cell store has a document for. A world without such a store has
## none (its cells join the list as they are restored, by their records).
func _find_legacy_cells(world: ServerWorld) -> void:
	_legacy_known = true
	if is_busan():
		return
	var cells: WorldCellService = world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService
	var store: WorldCellStore = cells.get_store() if cells != null else null
	if store == null:
		return
	for cell_id: String in store.saved_cell_ids():
		var cell: Variant = WorldCellGrid.parse_id(cell_id)
		if cell != null and not _legacy_cells.has(cell as Vector2i):
			_legacy_cells[cell as Vector2i] = _unlisted_cells_version
	if not _legacy_cells.is_empty():
		GameLogger.info("map", "a world of an older generator version keeps its saved cells as they are", {"world_id": world.world_id, "legacy_cells": _legacy_cells.size(), "generator_version": ProceduralMapGenerator.GENERATOR_VERSION, "operation": "find_legacy_cells"})


## The first queued cell that may be built now ("" = none). A cell that is
## being saved (SAVING) is left alone until the save is done: what was placed
## after its document was cut would leave memory unsaved. It then either
## stays in memory and is built on, or comes back with its record and goes on
## where the saved record says.
func _next_buildable(world: ServerWorld) -> String:
	var cells: WorldCellService = world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService
	for cell_id: String in _queue:
		if cells == null or cells.state_of(cell_id) != WorldCellLifecycle.State.SAVING:
			return cell_id
	return ""


## Places the next structure pieces of a cell, building by building, until
## `budget` pieces were handled (NO_BUDGET_LIMIT = all of them); a building
## whose last piece was placed gets its containers. After the last building
## the cell gets its zombies and is marked complete. Returns the number of
## pieces it handled (at least 1, so a caller with a budget always ends).
func _advance(world: ServerWorld, cell_id: String, budget: int) -> int:
	var plan: ProceduralCellPlan = _plans.get(cell_id, null)
	if plan == null or not world.is_cell_loaded(cell_id):
		_plans.erase(cell_id)
		_pieces.erase(cell_id)
		_queue.erase(cell_id)
		return 1
	var started_usec: int = Time.get_ticks_usec()
	if not _records.has(cell_id):
		_records[cell_id] = {KEY_GENERATOR_VERSION: plan.generator_version, KEY_BUILDINGS_DONE: 0, KEY_PIECES_DONE: 0, KEY_COMPLETE: false}
	var record: Dictionary = _records[cell_id]
	var building: BuildingService = world.get_system(BuildingService.SYSTEM_ID) as BuildingService
	var containers: ContainerService = world.get_system(ContainerService.SYSTEM_ID) as ContainerService
	var used: int = 0
	# What this cell places (a building that crosses a cell border: its part).
	var placing: Array[ProceduralBuilding] = plan.placed_buildings()
	while int(record[KEY_BUILDINGS_DONE]) < placing.size() and (budget == NO_BUDGET_LIMIT or used < budget):
		var current: ProceduralBuilding = placing[int(record[KEY_BUILDINGS_DONE])]
		if not _pieces.has(cell_id):
			_pieces[cell_id] = current.pieces(_settings.place_floors)
		var pieces: Array = _pieces[cell_id]
		var from: int = mini(int(record[KEY_PIECES_DONE]), pieces.size())
		var to: int = pieces.size() if budget == NO_BUDGET_LIMIT else mini(pieces.size(), from + budget - used)
		if building != null:
			_place_pieces(world, building, current, pieces, from, to)
		used += to - from
		record[KEY_PIECES_DONE] = to
		if to >= pieces.size():
			if building != null and containers != null:
				_place_containers(world, building, containers, current)
			buildings_placed += 1
			record[KEY_BUILDINGS_DONE] = int(record[KEY_BUILDINGS_DONE]) + 1
			record[KEY_PIECES_DONE] = 0
			_pieces.erase(cell_id)
	if int(record[KEY_BUILDINGS_DONE]) >= placing.size():
		_plans.erase(cell_id)
		_pieces.erase(cell_id)
		_queue.erase(cell_id)
		if _place_zombies(world, PackedVector3Array(plan.zombie_positions)):
			record[KEY_COMPLETE] = true
			cells_completed += 1
			GameLogger.debug("map", "generated cell complete", {"world_id": world.world_id, "cell_id": cell_id, "buildings": plan.buildings.size(), "zombies": plan.zombie_positions.size()})
		else:
			# F-38: built, but its area is full. It stays "not complete".
			_zombie_waiting.append(cell_id)
			_zombie_waiting_positions[cell_id] = PackedVector3Array(plan.zombie_positions)
			deferred_zombie_cells += 1
			GameLogger.debug("map", "generated cell waits for room for its zombies", {"world_id": world.world_id, "cell_id": cell_id, "zombies": plan.zombie_positions.size()})
	mark_cell_save_dirty(cell_id)
	placing_usec += Time.get_ticks_usec() - started_usec
	return maxi(used, 1)


## Places the structure pieces `from` .. `to` - 1 of one building.
func _place_pieces(world: ServerWorld, building: BuildingService, plan: ProceduralBuilding, pieces: Array, from: int, to: int) -> void:
	var refused_reason: String = ""
	for index: int in range(from, to):
		var piece: Dictionary = pieces[index]
		var placed: ActionResult = building.place_completed_structure(world, str(piece[MapBuildingPlan.KEY_DEFINITION_ID]), piece[MapBuildingPlan.KEY_TILE] as Vector2i, int(piece[MapBuildingPlan.KEY_ROTATION]))
		if placed.ok:
			structures_placed += 1
		elif SKIPPABLE_STRUCTURE_REASONS.has(placed.reason):
			skipped_structures += 1
		else:
			refused_structures += 1
			refused_reason = placed.reason
	if not refused_reason.is_empty():
		GameLogger.error("map", "pieces of a generated building were refused", {"world_id": world.world_id, "building_id": plan.building_id(), "reason": refused_reason, "operation": "generate_cell"})


## Places the containers of one building whose structure pieces stand.
func _place_containers(world: ServerWorld, building: BuildingService, containers: ContainerService, plan: ProceduralBuilding) -> void:
	var definition: MapBuildingDefinition = plan.definition
	for index: int in plan.placed_container_indices():
		var placement: MapContainerPlacement = definition.containers[index]
		var created: ActionResult = containers.create_container(world, placement.definition_id, MapBuildingPlan.container_position(definition, placement, building.grid), definition.loot_table_of(placement), MapBuildingPlan.container_source_key(ProceduralMapGenerator.MAP_ID, definition.building_id, index))
		if created.ok:
			containers_placed += 1
		else:
			skipped_containers += 1
			if created.reason != ContainerService.REASON_SOURCE_EXISTS:
				GameLogger.error("map", "a container of a generated building was refused", {"world_id": world.world_id, "building_id": definition.building_id, "definition_id": placement.definition_id, "reason": created.reason, "operation": "generate_cell"})


## Gives a built cell its zombies: all of them, or none when the area has
## no room for all of them yet (F-38; false = the cell has to wait). A cell
## that asks for more than an area can ever hold gets what an area holds.
func _place_zombies(world: ServerWorld, positions: PackedVector3Array) -> bool:
	var zombies: ZombieService = world.get_system(ZombieService.SYSTEM_ID) as ZombieService
	if zombies == null:
		skipped_zombies += positions.size()
		return true
	if positions.is_empty():
		return true
	var wanted: int = mini(positions.size(), zombies.area_budget_now(world))
	if zombies.spawn_room_at(world, positions[0]) < wanted:
		return false
	for index: int in range(positions.size()):
		if index < wanted and zombies.spawn_zombie(world, positions[index]).ok:
			zombies_placed += 1
		else:
			skipped_zombies += 1
	return true


## F-38: looks every deferred_spawn_retry_sec whether the waiting cells
## have room now (see the header). A cell that is simulated, or being
## saved, waits on.
func _step_waiting_zombies(world: ServerWorld, action_delta: float) -> void:
	var zombies: ZombieService = world.get_system(ZombieService.SYSTEM_ID) as ZombieService
	if zombies == null:
		return
	_zombie_retry_wait_sec += action_delta
	if _zombie_retry_wait_sec < zombies.deferred_spawn_retry_sec():
		return
	_zombie_retry_wait_sec = 0.0
	var cells: WorldCellService = world.get_system(WorldCellService.SYSTEM_ID) as WorldCellService
	for cell_id: String in _zombie_waiting.duplicate():
		if not world.is_cell_loaded(cell_id) or not _records.has(cell_id):
			_zombie_waiting.erase(cell_id)
			_zombie_waiting_positions.erase(cell_id)
			continue
		if world.is_cell_simulated(cell_id) or (cells != null and cells.state_of(cell_id) == WorldCellLifecycle.State.SAVING):
			continue
		var positions: PackedVector3Array = _zombie_waiting_positions[cell_id]
		var placed_before: int = zombies_placed
		if not _place_zombies(world, positions):
			continue
		deferred_zombies_placed += zombies_placed - placed_before
		_records[cell_id][KEY_COMPLETE] = true
		_zombie_waiting.erase(cell_id)
		_zombie_waiting_positions.erase(cell_id)
		cells_completed += 1
		mark_cell_save_dirty(cell_id)
		GameLogger.debug("map", "generated cell got its zombies after waiting", {"world_id": world.world_id, "cell_id": cell_id, "zombies": positions.size()})


## True when an online player's cell is at most FINISH_NOW_RADIUS_CELLS
## cells from this cell.
func _is_player_near(world: ServerWorld, cell_id: String) -> bool:
	var cell: Variant = WorldCellGrid.parse_id(cell_id)
	if cell == null:
		return false
	for player_id: String in world.online_player_ids():
		if WorldCellGrid.distance(world.cell_grid.cell_of(world.get_player(player_id).position), cell as Vector2i) <= FINISH_NOW_RADIUS_CELLS:
			return true
	return false
