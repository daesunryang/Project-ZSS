class_name WorldCellService
extends ServerSystem
## Cell lifecycle of the world on the server (P3-1, docs/03 §3, docs/00
## ADR-023, docs/09 §15.1). System id "world_cells"; registered FIRST by
## ServerComposition, so every other system sees this tick's cells.
##
## What it decides, from the SERVER positions of the online players only
## (nothing a client sends reaches this class):
##   ACTIVE     cells within `active_radius_cells` of a player's cell:
##              their entities are simulated.
##   PRELOADED  cells within `preload_radius_cells`, and around the place
##              a player is heading for (look-ahead): in memory, frozen.
##   UNLOADED   everything else: saved and out of memory.
## States and transitions are WorldCellLifecycle. A saved-world store writes
## in the background; a cell stays SAVING until that generation completed.
## Every step is announced through `cell_state_changed`.
##
## Rules:
##   - A cell a player needs now (the active area and one ring around it)
##     is loaded at once; cells of the outer preload ring are loaded at most
##     `max_preload_loads_per_refresh` per look, nearest first.
##   - Hysteresis: an active cell that is no longer wanted stays active for
##     `deactivate_delay_sec`, then a preloaded cell that is no longer
##     wanted stays in memory for `unload_delay_sec` (action time). Coming
##     back in time cancels the wait, so walking along a border changes
##     nothing.
##   - A cell is released only after its store saved it (CLAUDE.md §6). When
##     the save fails the cell stays in memory and is tried again after
##     `retry_delay_sec`. Without a store no cell is ever released.
##   - A cell next to an ACTIVE cell is never released, so a simulated
##     entity cannot step into a cell that is not in memory.
##   - A failed load leaves the cell UNLOADED (not activated), logs the cell
##     id and is tried again after `retry_delay_sec`.
##   - Entities that are in memory in a cell that is not loaded ("strays":
##     a save from before cells existed, a new world's seed, a spawn far
##     from every player) get their cell loaded at the next look, merged
##     with what was saved for it.
##   - Nothing happens while the world clock is paused, except that a
##     player entering the world is looked at at once.
## Players are not unloaded with a cell.
##
## Background loading (F-36, docs/09 §15.1.2; set_background_loading, on on
## a dedicated server, off in tests and tools): a cell of the OUTER preload
## ring is read, parsed and decoded on a worker thread (WorldCellLoadJob)
## and stays LOADING meanwhile: not in memory, nothing in it, nothing may
## enter it. Its entities come into the world in one step of one tick
## (never half of them), at most `max_load_applies_per_tick` cells a tick.
##   - Loads are applied in the order they were asked for, whatever the
##     workers finish first, and a load on this thread waits for every load
##     asked for before it. So the cells come into memory in the same order
##     as without background loading; only the tick differs.
##   - A cell that must be in memory now while it is LOADING (a player
##     stands in it or within `sync_load_radius_cells` of it,
##     load_cell_now, an entity turned up in it, a save found a stray in it)
##     is finished at once: this thread waits for the worker.
##   - A LOADING cell is never saved or released; its file stays as it is.
##   - A read that failed on the worker is reported exactly like a failed
##     load on this thread (logged with the cell id, UNLOADED, retried).
##   - cancel_pending_loads() (shutdown) waits for every worker and drops
##     what it read; nothing of those cells was in memory yet.
##
## Arriving (F-37, docs/09 §15.1.3; with background loading only): a player
## who comes into the world, starts a new character or is moved far away
## finds most of the cells it needs UNLOADED. Loading all of them in that
## look stops the server for as long as it takes (dozens of town cells).
## So only the cells within `sync_load_radius_cells` of the player (0: the
## cell it stands in) are loaded in that look, on this thread. The other
## needed cells go to workers, the nearest first, and come in at the usual
## `max_load_applies_per_tick`. Until they are in:
##   - a cell that should be ACTIVE stays PRELOADED (frozen) while one of
##     its neighbours is LOADING, and becomes ACTIVE in the tick the last of
##     them came in. So an active cell still never borders a cell that is
##     not in memory;
##   - the player is held where it stands (player_movement_multiplier 0,
##     is_player_arriving) while a cell next to its own is LOADING, so it
##     cannot step into a cell that is not in memory or through a wall that
##     is not there yet. Everything else goes on: the server ticks, the
##     other players play, the arriving player's needs run.
## Without background loading nothing of this applies: every needed cell is
## loaded in the look, as before.
##
## The systems are told through ServerWorld: on_cell_activated /
## on_cell_deactivated, restore_cell_document, to_cell_document,
## release_cell (ServerSystem). Network code listens to `cell_loaded` and
## `cell_unloading`.

## A cell changed its state (WorldCellLifecycle.State values).
signal cell_state_changed(cell_id: String, from: int, to: int)
## The cell's entities are in memory now (it is PRELOADED).
signal cell_loaded(cell_id: String)
## The cell was saved and its entities are about to leave memory; they can
## still be read (ServerWorld.cell_index).
signal cell_unloading(cell_id: String)
## The cell's entities left memory.
signal cell_unloaded(cell_id: String)

const SYSTEM_ID: String = "world_cells"
const SCHEMA_VERSION: int = 1
## World document key: the WorldCellGrid.signature() the save was cut with.
const KEY_GRID: String = "grid"
## Float tolerance for delays measured in summed tick lengths.
const TIME_EPSILON_SEC: float = 0.000001
## Float tolerance when a saved grid is compared with the current one.
const GRID_EPSILON_M: float = 0.0001
## F-37: a player is held while a cell this near to its own is LOADING (its
## own cell and the eight around it: one step can reach no other cell).
const ARRIVAL_HOLD_RADIUS_CELLS: int = 1

## Diagnostics (tests / profiling).
var load_count: int = 0
var unload_count: int = 0
var failed_load_count: int = 0
var failed_save_count: int = 0
var refresh_count: int = 0
var last_save_cells_built: int = 0
var last_save_cells_reused: int = 0
## F-36: loads that were given to a worker thread, and how many of them had
## to be waited for because their cell was needed before they were applied.
var background_load_count: int = 0
var forced_load_count: int = 0
## What the last load cost THIS thread, microseconds (real time; profiling
## only): the whole load when it ran here, else taking the worker's result
## (waiting for it when it was forced) and bringing it into the world.
var last_load_main_usec: int = 0
## F-37: needed cells that were given to a worker instead of being loaded in
## the look, cells whose activation had to wait for a LOADING neighbour, and
## how often a player was held while its nearest cells came in.
var spread_load_count: int = 0
var deferred_activation_count: int = 0
var arrival_hold_count: int = 0

var _settings: WorldCellSettings
var _store: WorldCellStore = null
## cell_id -> WorldCellLifecycle.State; a cell that is not listed is UNLOADED.
var _states: Dictionary[String, int] = {}
## cell_id -> action time since which the cell is not wanted in its state.
var _idle_since: Dictionary[String, float] = {}
## cell_id -> action time before which a failed load / save is not retried.
var _retry_at: Dictionary[String, float] = {}
## Cells wanted again while their background save is running stay in memory.
var _keep_after_save: Dictionary[String, bool] = {}
## player_id -> server position at the previous look (look-ahead).
var _last_positions: Dictionary[String, Vector3] = {}
var _last_refresh_time: float = 0.0
var _since_refresh: float = 0.0
var _refreshing: bool = false
## WorldCellGrid.signature() of the world this system is registered with.
var _grid_signature: Dictionary = {}
## The restored save was cut with another grid (see needs_repartition).
var _repartition_needed: bool = false
## Cached documents are immutable and become reusable only after the
## generation containing them completed successfully.
var _cell_revisions: Dictionary[String, int] = {}
var _saved_cell_documents: Dictionary[String, Dictionary] = {}
var _saved_cell_revisions: Dictionary[String, int] = {}
var _save_cache_updates: Dictionary[String, Dictionary] = {}
var _save_document_cache_enabled: bool = true
## F-36: see "Background loading" in the header.
var _background_loading: bool = false
## The loads that are on a worker or wait to be applied, oldest first.
var _load_jobs: Array[WorldCellLoadJob] = []
## F-37: cells that should be ACTIVE and wait for a neighbour that is
## LOADING (sorted; made again by every look).
var _waiting_active: PackedStringArray = []
## F-37: the players that are held where they stand (is_player_arriving).
var _arriving: Dictionary[String, bool] = {}


func _init(settings: WorldCellSettings) -> void:
	_settings = settings


func get_system_id() -> String:
	return SYSTEM_ID


# ------------------------------------------------------------ public API

## Sets where released cells are kept (null = never release a cell). Set it
## before any cell was released.
func set_store(store: WorldCellStore) -> void:
	_store = store


func get_store() -> WorldCellStore:
	return _store


## Turns background loading on or off (see the header). Loads that are on a
## worker already are still applied.
func set_background_loading(enabled: bool) -> void:
	_background_loading = enabled


func is_background_loading() -> bool:
	return _background_loading


## Cells that are LOADING on a worker or wait for their turn to be applied.
func pending_load_count() -> int:
	return _load_jobs.size()


## How many of them the next ticks can apply without waiting: the oldest
## loads whose workers are done (the order is kept, so a load behind one
## that still runs does not count).
func ready_load_count() -> int:
	var ready: int = 0
	for job: WorldCellLoadJob in _load_jobs:
		if not job.is_done():
			break
		ready += 1
	return ready


## Brings every cell that is LOADING into memory now (this thread waits
## for the workers). For tools and tests that must see a settled world.
func finish_pending_loads(world: ServerWorld) -> void:
	_finish_load_jobs(world, world.clock.action_time_sec, _load_jobs.size())
	_settle_arrivals(world)


## True while the player is held where it stands because a cell next to its
## own is still LOADING (F-37, see "Arriving" in the header). Server state;
## a client is not told (it sees its character stand still for a moment).
func is_player_arriving(player_id: String) -> bool:
	return _arriving.has(player_id)


## Ids of the cells that should be ACTIVE and wait for a LOADING neighbour.
func waiting_active_cell_ids() -> PackedStringArray:
	return _waiting_active.duplicate()


## Waits for every worker and forgets what it read: the cells are UNLOADED
## again, as they are in the save (shutdown; nothing of them was in memory).
func cancel_pending_loads() -> void:
	var jobs: Array[WorldCellLoadJob] = _load_jobs
	_load_jobs = []
	_waiting_active = []
	_arriving = {}
	for job: WorldCellLoadJob in jobs:
		job.take_result()
		_set_state(job.cell_id, WorldCellLifecycle.State.UNLOADED)


func set_save_document_cache_enabled(enabled: bool) -> void:
	_save_document_cache_enabled = enabled


func mark_cell_dirty(cell_id: String) -> void:
	if cell_id.is_empty():
		return
	_cell_revisions[cell_id] = int(_cell_revisions.get(cell_id, 0)) + 1


## Metadata from the immediately preceding cell_documents_for_save() call.
## The persistence request owns this dictionary after taking it.
func take_save_cache_updates() -> Dictionary:
	var updates: Dictionary = _save_cache_updates
	_save_cache_updates = {}
	return updates


## WorldCellLifecycle.State of a cell.
func state_of(cell_id: String) -> int:
	return _states.get(cell_id, WorldCellLifecycle.State.UNLOADED)


## True when the cell's entities are in memory and complete.
func is_loaded(cell_id: String) -> bool:
	return WorldCellLifecycle.is_loaded(state_of(cell_id))


## True when the cell's entities are simulated now.
func is_simulated(cell_id: String) -> bool:
	return state_of(cell_id) == WorldCellLifecycle.State.ACTIVE


## Ids of the cells that are in memory, sorted.
func loaded_cell_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for cell_id: String in _states:
		if WorldCellLifecycle.is_loaded(_states[cell_id]):
			ids.append(cell_id)
	ids.sort()
	return ids


## Ids of the ACTIVE cells, sorted.
func active_cell_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for cell_id: String in _states:
		if _states[cell_id] == WorldCellLifecycle.State.ACTIVE:
			ids.append(cell_id)
	ids.sort()
	return ids


## Looks at the players now and moves every cell towards the state it
## should have (see the header). Called by step() every
## `refresh_period_sec` and at once when a player enters the world or
## starts a new character.
func refresh(world: ServerWorld) -> void:
	if _refreshing:
		return
	_refreshing = true
	refresh_count += 1
	var now: float = world.clock.action_time_sec
	var grid: WorldCellGrid = world.cell_grid
	var wanted_active: Dictionary[String, bool] = {}
	# cell_id -> 0 for a cell that is needed now, else its distance in cells.
	var wanted_loaded: Dictionary[String, int] = {}
	# cell_id -> distance in cells to the nearest player that needs it now.
	var needed_distance: Dictionary[String, int] = {}
	_collect_wanted(world, now, wanted_active, wanted_loaded, needed_distance)
	_load_wanted(world, now, wanted_loaded, needed_distance)
	var activate: PackedStringArray = PackedStringArray(wanted_active.keys())
	activate.sort()
	var waiting: PackedStringArray = []
	for cell_id: String in activate:
		var state: int = state_of(cell_id)
		if state == WorldCellLifecycle.State.PRELOADED and not _has_loading_neighbour(grid, cell_id):
			_set_active(world, cell_id, true)
		elif state == WorldCellLifecycle.State.PRELOADED or state == WorldCellLifecycle.State.LOADING:
			# F-37: it becomes ACTIVE when it and its neighbours are in
			# (_settle_arrivals, in the tick the last of them came in).
			if not _waiting_active.has(cell_id):
				deferred_activation_count += 1
			waiting.append(cell_id)
	_waiting_active = waiting
	_update_arriving(world)
	var unload: PackedStringArray = []
	for cell_id: String in _states.keys():
		if _states[cell_id] == WorldCellLifecycle.State.SAVING and wanted_loaded.has(cell_id):
			_keep_after_save[cell_id] = true
		if _states[cell_id] == WorldCellLifecycle.State.ACTIVE:
			if wanted_active.has(cell_id):
				_idle_since.erase(cell_id)
			elif _waited(cell_id, now, _settings.deactivate_delay_sec):
				_set_active(world, cell_id, false)
		if _states[cell_id] == WorldCellLifecycle.State.PRELOADED:
			if wanted_loaded.has(cell_id):
				_idle_since.erase(cell_id)
			elif _waited(cell_id, now, _settings.unload_delay_sec) and _store != null and _may_try(cell_id, now) and not _has_active_neighbour(grid, cell_id):
				unload.append(cell_id)
	if not unload.is_empty():
		unload.sort()
		_unload(world, unload, now)
	_last_refresh_time = now
	_refreshing = false


## Brings every cell the store has a document for into memory (tools,
## tests, anything that must look at the whole world at once). The cells
## become PRELOADED and are released again by the normal rules. Returns the
## ids of the cells that could not be loaded.
func load_all_saved_cells(world: ServerWorld) -> PackedStringArray:
	var failed: PackedStringArray = []
	if _store == null:
		return failed
	var now: float = world.clock.action_time_sec
	_finish_load_jobs(world, now, _load_jobs.size())
	for cell_id: String in _store.saved_cell_ids():
		if state_of(cell_id) == WorldCellLifecycle.State.UNLOADED and not _load(world, cell_id, now):
			failed.append(cell_id)
	return failed


## Brings one cell into memory now (it becomes PRELOADED), whether or not a
## player is near (P3-3: a server rule that places entities in a cell nobody
## stands in, like the seeding of the map content). True when the cell is in
## memory afterwards. A cell loaded this way is released by the normal rules,
## or at once by release_cells_now().
func load_cell_now(world: ServerWorld, cell_id: String) -> bool:
	if is_loaded(cell_id):
		return true
	if _finish_load_of(world, cell_id, world.clock.action_time_sec):
		return is_loaded(cell_id)
	if state_of(cell_id) != WorldCellLifecycle.State.UNLOADED or not world.cell_grid.is_valid_cell_id(cell_id):
		return false
	return _load(world, cell_id, world.clock.action_time_sec)


## Saves and releases these cells now, without waiting for the unload delay
## (P3-3; the counterpart of load_cell_now). Only cells that are PRELOADED
## and not next to an ACTIVE cell are released: a cell a player needs stays.
## Without a store nothing is released (a world without one never releases a
## cell) and OK is returned. Returns the error of the save when it failed;
## the cells then stay in memory.
func release_cells_now(world: ServerWorld, cell_ids: PackedStringArray) -> Error:
	if _store == null:
		return OK
	var releasable: PackedStringArray = []
	for cell_id: String in cell_ids:
		if state_of(cell_id) == WorldCellLifecycle.State.PRELOADED and not _has_active_neighbour(world.cell_grid, cell_id) and not releasable.has(cell_id):
			releasable.append(cell_id)
	if releasable.is_empty():
		return OK
	releasable.sort()
	var failed_before: int = failed_save_count
	_unload(world, releasable, world.clock.action_time_sec, true)
	return OK if failed_save_count == failed_before else ERR_CANT_CREATE


## Loads the cell of every entity that is in memory in a cell that is not
## loaded (see "strays" in the header). Part of every look; also called
## before a save, so that a save never writes a cell without what was
## saved for it before.
func adopt_strays(world: ServerWorld) -> void:
	var now: float = world.clock.action_time_sec
	for cell_id: String in world.cell_index.occupied_cell_ids():
		if state_of(cell_id) == WorldCellLifecycle.State.LOADING:
			# What was saved for it is on its way: it is merged in now.
			_finish_load_of(world, cell_id, now)
		elif state_of(cell_id) == WorldCellLifecycle.State.UNLOADED and _may_try(cell_id, now):
			_load(world, cell_id, now)


# ------------------------------------------------------------ saving

## True when a world save made now writes the entities of this cell into
## the cell's own document, so they must not be in the world document too:
## the cell is in memory and the store is the world save. With a memory
## store (or none) every entity in memory is saved in the world document.
func saves_cell_document(cell_id: String) -> bool:
	return _store != null and _store.saves_loaded_cells() and is_loaded(cell_id)


## True when every in-memory cell entity belongs in a cell document. This
## lets systems avoid scanning all of their entities merely to skip them.
func saves_all_loaded_entities_in_cells() -> bool:
	return _store != null and _store.saves_loaded_cells()


## The cell documents of a world save made now ({cell_id: document}):
##   - store of a saved world: every cell that is in memory (the files of
##     the other cells are already in the save);
##   - memory store: every cell that is NOT in memory (the released ones),
##     so the returned documents are the whole world;
##   - no store: none.
## Strays get their cell loaded first, so a cell document is never written
## without what was saved for that cell before.
func cell_documents_for_save(world: ServerWorld) -> Dictionary:
	adopt_strays(world)
	var documents: Dictionary = {}
	_save_cache_updates = {}
	last_save_cells_built = 0
	last_save_cells_reused = 0
	if _store == null:
		return documents
	if _store.saves_loaded_cells():
		for cell_id: String in loaded_cell_ids():
			var revision: int = int(_cell_revisions.get(cell_id, 0))
			if _save_document_cache_enabled and _saved_cell_documents.has(cell_id) and int(_saved_cell_revisions.get(cell_id, -1)) == revision:
				documents[cell_id] = _saved_cell_documents[cell_id]
				last_save_cells_reused += 1
			else:
				var document: Dictionary = world.cell_document(cell_id)
				documents[cell_id] = document
				_save_cache_updates[cell_id] = {"revision": revision, "document": document}
				last_save_cells_built += 1
	else:
		for cell_id: String in _store.saved_cell_ids():
			if not is_loaded(cell_id):
				documents[cell_id] = _store.document_of(cell_id)
	return documents


## True when the world save being made must replace every saved cell file
## (the world was partitioned again).
func replaces_saved_cells() -> bool:
	return _store != null and _store.replaces_saved_cells()


## A world save succeeded.
func on_world_saved(cache_updates: Dictionary = {}) -> void:
	for cell_id: String in cache_updates:
		var update: Dictionary = cache_updates[cell_id]
		_saved_cell_documents[cell_id] = update["document"]
		_saved_cell_revisions[cell_id] = int(update["revision"])
	if _store != null and _store.replaces_saved_cells():
		_store.saved_cells_replaced()


## True when the restored save was cut with another cell grid (the cell
## size or the map bounds changed since): its cell documents do not match
## this world's cells. Whoever restores the world must then bring every
## saved cell into memory (ServerWorld.repartition_from) before the cell
## store is used.
func needs_repartition() -> bool:
	return _repartition_needed


## Takes the cell documents that came with restored world documents
## (ServerWorld.restore_documents). Returns errors.
func restore_cell_documents(world: ServerWorld, documents: Dictionary) -> PackedStringArray:
	if documents.is_empty():
		return PackedStringArray()
	if _repartition_needed:
		var errors: PackedStringArray = world.repartition_from(documents)
		if errors.is_empty():
			_repartition_needed = false
		return errors
	if _store == null or _store.saves_loaded_cells():
		return PackedStringArray(["cell documents can only be restored into a memory cell store"])
	_store.replace_documents(documents)
	return PackedStringArray()


## Every saved cell was brought into memory for the new grid.
func repartition_done() -> void:
	_repartition_needed = false


# ------------------------------------------------------------ ServerSystem

func on_registered(world: ServerWorld) -> void:
	_grid_signature = world.cell_grid.signature()


func to_world_document() -> Dictionary:
	return {"schema_version": SCHEMA_VERSION, KEY_GRID: _grid_signature.duplicate(true)}


func restore_world_document(document: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not ItemInstance.is_integer_value(document.get("schema_version", null)) or int(document["schema_version"]) != SCHEMA_VERSION:
		errors.append("world_cells: unsupported schema_version")
		return errors
	var saved: Variant = document.get(KEY_GRID, null)
	if typeof(saved) != TYPE_DICTIONARY:
		errors.append("world_cells: grid must be an object")
		return errors
	_repartition_needed = not _same_grid(saved as Dictionary, _grid_signature)
	if _repartition_needed:
		GameLogger.warning("cells", "the save was cut with another cell grid; its cells are sorted again", {"saved": str(saved), "current": str(_grid_signature), "operation": "restore_world"})
	return errors


func step(world: ServerWorld, action_delta: float, _world_delta: float) -> void:
	if action_delta <= 0.0:
		return
	var applied: int = _apply_finished_loads(world)
	if applied > 0 or (_load_jobs.is_empty() and not (_waiting_active.is_empty() and _arriving.is_empty())):
		_settle_arrivals(world)
	_since_refresh += action_delta
	if _since_refresh + TIME_EPSILON_SEC < _settings.refresh_period_sec:
		return
	_since_refresh = 0.0
	refresh(world)


func on_player_online(world: ServerWorld, _player_id: String) -> void:
	refresh(world)


func on_player_offline(_world: ServerWorld, player_id: String) -> void:
	_last_positions.erase(player_id)
	_arriving.erase(player_id)


## F-37: a player whose nearest cells are still coming in stands still.
func player_movement_multiplier(player_id: String) -> float:
	return 0.0 if _arriving.has(player_id) else 1.0


## A new character starts at the spawn point: its cells must be there now.
func on_character_started(world: ServerWorld, player_id: String) -> void:
	_last_positions.erase(player_id)
	refresh(world)


# ------------------------------------------------------------ internals

## Fills the cells the online players want active / in memory, and for the
## cells that are needed now how far the nearest of those players is.
func _collect_wanted(world: ServerWorld, now: float, wanted_active: Dictionary[String, bool], wanted_loaded: Dictionary[String, int], needed_distance: Dictionary[String, int]) -> void:
	var grid: WorldCellGrid = world.cell_grid
	var needed_radius: int = mini(_settings.active_radius_cells + 1, _settings.preload_radius_cells)
	var online: PackedStringArray = world.online_player_ids()
	for player_id: String in online:
		var position: Vector3 = world.get_player(player_id).position
		var cell: Vector2i = grid.cell_of(position)
		for near: Vector2i in grid.cells_within(cell, _settings.preload_radius_cells):
			var distance: int = WorldCellGrid.distance(near, cell)
			var cell_id: String = WorldCellGrid.id_of(near)
			if distance <= _settings.active_radius_cells:
				wanted_active[cell_id] = true
			var rank: int = 0 if distance <= needed_radius else distance
			if not wanted_loaded.has(cell_id) or rank < wanted_loaded[cell_id]:
				wanted_loaded[cell_id] = rank
			if rank == 0 and (not needed_distance.has(cell_id) or distance < needed_distance[cell_id]):
				needed_distance[cell_id] = distance
		var ahead: Vector2i = grid.cell_of(_position_ahead(player_id, position, now, grid.cell_size_m))
		if ahead != cell:
			for near: Vector2i in grid.cells_within(ahead, _settings.preload_radius_cells):
				var cell_id: String = WorldCellGrid.id_of(near)
				if not wanted_loaded.has(cell_id):
					wanted_loaded[cell_id] = maxi(WorldCellGrid.distance(near, cell), needed_radius + 1)
		_last_positions[player_id] = position
	for player_id: String in _last_positions.keys():
		if not online.has(player_id):
			_last_positions.erase(player_id)


## Where the player will be in `preload_lookahead_sec` if it keeps moving
## as it did since the previous look (server positions only). The look-ahead
## reaches at most one cell, so a teleport cannot preload half the map.
func _position_ahead(player_id: String, position: Vector3, now: float, cell_size_m: float) -> Vector3:
	var elapsed: float = now - _last_refresh_time
	if _settings.preload_lookahead_sec <= 0.0 or elapsed <= 0.0 or not _last_positions.has(player_id):
		return position
	var moved: Vector3 = position - _last_positions[player_id]
	var ahead: Vector3 = Vector3(moved.x, 0.0, moved.z) / elapsed * _settings.preload_lookahead_sec
	return position + ahead.limit_length(cell_size_m)


## Loads wanted cells that are not in memory. Strays at once. Needed cells
## at once too, except that with background loading (F-37) only those within
## `sync_load_radius_cells` of a player are loaded here and the others go
## to workers, nearest first. Cells of the outer ring nearest first within
## the budget.
func _load_wanted(world: ServerWorld, now: float, wanted_loaded: Dictionary[String, int], needed_distance: Dictionary[String, int]) -> void:
	adopt_strays(world)
	var spread: bool = _background_loading and _store != null
	var needed: PackedStringArray = []
	var later: Array[Array] = []  # [distance, cell_id]: needed, read on a worker
	var outer: Array[Array] = []  # [rank, cell_id]
	# Loads on a worker whose cell must be in memory now: finished at once,
	# with every load asked for before them.
	var forced: int = 0
	for cell_id: String in wanted_loaded:
		var is_needed: bool = wanted_loaded[cell_id] == 0
		var at_once: bool = is_needed and (not spread or int(needed_distance.get(cell_id, 0)) <= _settings.sync_load_radius_cells)
		if at_once and state_of(cell_id) == WorldCellLifecycle.State.LOADING:
			forced = maxi(forced, _load_job_index(cell_id) + 1)
			continue
		if state_of(cell_id) != WorldCellLifecycle.State.UNLOADED or not _may_try(cell_id, now):
			continue
		if at_once:
			needed.append(cell_id)
		elif is_needed:
			later.append([int(needed_distance.get(cell_id, 0)), cell_id])
		else:
			outer.append([wanted_loaded[cell_id], cell_id])
	_finish_load_jobs(world, now, forced)
	needed.sort()
	for cell_id: String in needed:
		_load(world, cell_id, now)
	var nearer_first: Callable = func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]) if a[0] != b[0] else str(a[1]) < str(b[1])
	# Needed cells are never held back by `max_loads_in_flight`: the worker
	# pool queues what it cannot start yet.
	later.sort_custom(nearer_first)
	for entry: Array in later:
		spread_load_count += 1
		_request_load(world, str(entry[1]))
	outer.sort_custom(nearer_first)
	for index: int in range(mini(outer.size(), _settings.max_preload_loads_per_refresh)):
		var cell_id: String = str(outer[index][1])
		if not _background_loading or _store == null:
			_load(world, cell_id, now)
		elif _load_jobs.size() < _settings.max_loads_in_flight:
			_request_load(world, cell_id)


## UNLOADED -> LOADING -> PRELOADED, or back to UNLOADED when the cell
## cannot be loaded (logged with the cell id; retried later). On this
## thread, now; the loads that are on a worker are finished first, so cells
## always come into memory in the order they were asked for.
func _load(world: ServerWorld, cell_id: String, now: float) -> bool:
	_finish_load_jobs(world, now, _load_jobs.size())
	if is_loaded(cell_id):
		return true
	if not _set_state(cell_id, WorldCellLifecycle.State.LOADING):
		return false
	var started_usec: int = Time.get_ticks_usec()
	var loaded: Dictionary = {WorldCellStore.KEY_ERROR: OK, WorldCellStore.KEY_DOCUMENT: {}}
	if _store != null:
		loaded = _store.load_cell(cell_id)
	var ok: bool = _finish_load(world, cell_id, loaded, {}, now)
	last_load_main_usec = Time.get_ticks_usec() - started_usec
	return ok


## UNLOADED -> LOADING, and a worker thread reads and decodes what was
## saved for the cell (F-36). It becomes PRELOADED in _apply_finished_loads
## or, when it is needed before that, in _finish_load_jobs.
func _request_load(world: ServerWorld, cell_id: String) -> void:
	if not _set_state(cell_id, WorldCellLifecycle.State.LOADING):
		return
	var job: WorldCellLoadJob = WorldCellLoadJob.new(cell_id, _store.load_cell_reader(cell_id), world.cell_document_decoders(cell_id))
	_load_jobs.append(job)
	background_load_count += 1
	job.start()


## Brings the cells whose worker is done into the world, oldest first, at
## most `max_load_applies_per_tick` of them. A cell whose turn it is but
## whose worker still runs holds the later ones back (the order is kept).
## Returns how many cells came in.
func _apply_finished_loads(world: ServerWorld) -> int:
	var applied: int = 0
	while applied < _settings.max_load_applies_per_tick and not _load_jobs.is_empty() and _load_jobs[0].is_done():
		_complete_load_job(world, _load_jobs.pop_front() as WorldCellLoadJob, world.clock.action_time_sec)
		applied += 1
	return applied


## F-37: after cells came in, the cells that waited for them become ACTIVE
## (in the order of their ids, like in a look) and the players whose nearest
## cells are all in are let go.
func _settle_arrivals(world: ServerWorld) -> void:
	if not _waiting_active.is_empty():
		var still_waiting: PackedStringArray = []
		for cell_id: String in _waiting_active:
			var state: int = state_of(cell_id)
			if state == WorldCellLifecycle.State.PRELOADED and not _has_loading_neighbour(world.cell_grid, cell_id):
				_set_active(world, cell_id, true)
			elif state == WorldCellLifecycle.State.PRELOADED or state == WorldCellLifecycle.State.LOADING:
				still_waiting.append(cell_id)
		_waiting_active = still_waiting
	if not _arriving.is_empty():
		_update_arriving(world)


## F-37: works out again which players are held: those with a LOADING cell
## within ARRIVAL_HOLD_RADIUS_CELLS of their own.
func _update_arriving(world: ServerWorld) -> void:
	var held: Dictionary[String, bool] = {}
	if not _load_jobs.is_empty():
		var grid: WorldCellGrid = world.cell_grid
		for player_id: String in world.online_player_ids():
			for near: Vector2i in grid.cells_within(grid.cell_of(world.get_player(player_id).position), ARRIVAL_HOLD_RADIUS_CELLS):
				if state_of(WorldCellGrid.id_of(near)) == WorldCellLifecycle.State.LOADING:
					held[player_id] = true
					if not _arriving.has(player_id):
						arrival_hold_count += 1
						GameLogger.debug("cells", "player held while its nearest cells come in", {"world_id": world.world_id, "player_id": player_id, "loading": _load_jobs.size(), "operation": "arrive"})
					break
	_arriving = held


## Finishes the `count` oldest loads now: this thread waits for their
## workers. They were needed before their turn came.
func _finish_load_jobs(world: ServerWorld, now: float, count: int) -> void:
	for _index: int in range(count):
		if _load_jobs.is_empty():
			return
		forced_load_count += 1
		_complete_load_job(world, _load_jobs.pop_front() as WorldCellLoadJob, now)


## Finishes the load of this cell now, with every load asked for before
## it. False when the cell is not on a worker.
func _finish_load_of(world: ServerWorld, cell_id: String, now: float) -> bool:
	var index: int = _load_job_index(cell_id)
	if index < 0:
		return false
	_finish_load_jobs(world, now, index + 1)
	return true


## Place of a cell in `_load_jobs`, -1 when it is not there.
func _load_job_index(cell_id: String) -> int:
	for index: int in range(_load_jobs.size()):
		if _load_jobs[index].cell_id == cell_id:
			return index
	return -1


func _complete_load_job(world: ServerWorld, job: WorldCellLoadJob, now: float) -> bool:
	var started_usec: int = Time.get_ticks_usec()
	var result: Dictionary = job.take_result()
	if _store != null:
		_store.log_load_warnings(job.cell_id, result.get(WorldCellStore.KEY_WARNINGS, PackedStringArray()) as PackedStringArray)
	var ok: bool = _finish_load(world, job.cell_id, result, result.get(WorldCellLoadJob.KEY_DECODED, {}) as Dictionary, now)
	last_load_main_usec = Time.get_ticks_usec() - started_usec
	return ok


## The end of a load, on this thread: LOADING -> PRELOADED with what was
## read for the cell (`loaded`: {"error", "document"} of the store;
## `decoded`: what a worker made of the document ahead, {} = nothing), or
## back to UNLOADED when it cannot be loaded.
func _finish_load(world: ServerWorld, cell_id: String, loaded: Dictionary, decoded: Dictionary, now: float) -> bool:
	var errors: PackedStringArray = []
	if int(loaded.get(WorldCellStore.KEY_ERROR, FAILED)) != OK:
		errors.append("store error: " + error_string(int(loaded.get(WorldCellStore.KEY_ERROR, FAILED))))
	else:
		errors = world.restore_cell_document(cell_id, loaded.get(WorldCellStore.KEY_DOCUMENT, {}) as Dictionary, decoded)
	if not errors.is_empty():
		failed_load_count += 1
		_retry_at[cell_id] = now + _settings.retry_delay_sec
		GameLogger.error("cells", "cell could not be loaded and stays inactive", {"world_id": world.world_id, "cell_id": cell_id, "errors": "; ".join(errors), "retry_in_sec": _settings.retry_delay_sec, "operation": "load_cell"})
		_set_state(cell_id, WorldCellLifecycle.State.UNLOADED)
		return false
	_retry_at.erase(cell_id)
	_idle_since.erase(cell_id)
	load_count += 1
	_set_state(cell_id, WorldCellLifecycle.State.PRELOADED)
	GameLogger.debug("cells", "cell loaded", {"world_id": world.world_id, "cell_id": cell_id, "entities": world.cell_index.count_in_cell(cell_id)})
	cell_loaded.emit(cell_id)
	return true


## PRELOADED <-> ACTIVE, telling every system.
func _set_active(world: ServerWorld, cell_id: String, active: bool) -> void:
	if not _set_state(cell_id, WorldCellLifecycle.State.ACTIVE if active else WorldCellLifecycle.State.PRELOADED):
		return
	_idle_since.erase(cell_id)
	world.notify_cell_active(cell_id, active)


## PRELOADED -> SAVING -> UNLOADING -> UNLOADED for every cell of the
## batch, or back to PRELOADED when the save failed: nothing is released
## that was not saved. A batch in which no cell holds an entity and no cell
## has a saved document has nothing to save: its cells go through the same
## states without the store being asked (most cells of a map are empty, and
## a save writes the whole world).
func _unload(world: ServerWorld, cell_ids: PackedStringArray, now: float, wait: bool = false) -> void:
	var saved_ids: PackedStringArray = _store.saved_cell_ids()
	var anything_to_save: bool = false
	for cell_id: String in cell_ids:
		_set_state(cell_id, WorldCellLifecycle.State.SAVING)
		if world.cell_index.count_in_cell(cell_id) > 0 or saved_ids.has(cell_id):
			anything_to_save = true
	if not anything_to_save:
		_finish_unload(OK, world, cell_ids, now)
	elif wait:
		_finish_unload(_store.save_cells(world, cell_ids), world, cell_ids, now)
	else:
		_store.request_save_cells(world, cell_ids, _finish_unload.bind(world, cell_ids, now))


## Main-thread completion of the save that contains these cells' latest
## state. On failure no entity is released. If a player wanted a cell again
## during the write, the successful save leaves it PRELOADED.
func _finish_unload(error: Error, world: ServerWorld, cell_ids: PackedStringArray, now: float) -> void:
	if error != OK:
		failed_save_count += 1
		GameLogger.error("cells", "cells could not be saved and stay in memory", {"world_id": world.world_id, "cell_ids": ", ".join(cell_ids), "error": error_string(error), "retry_in_sec": _settings.retry_delay_sec, "operation": "unload_cells"})
		for cell_id: String in cell_ids:
			_keep_after_save.erase(cell_id)
			_retry_at[cell_id] = now + _settings.retry_delay_sec
			_set_state(cell_id, WorldCellLifecycle.State.PRELOADED)
		return
	for cell_id: String in cell_ids:
		if _keep_after_save.erase(cell_id) or _player_wants_cell_now(world, cell_id):
			_idle_since.erase(cell_id)
			_retry_at.erase(cell_id)
			_set_state(cell_id, WorldCellLifecycle.State.PRELOADED)
			continue
		_set_state(cell_id, WorldCellLifecycle.State.UNLOADING)
		cell_unloading.emit(cell_id)
		var released: int = world.cell_index.count_in_cell(cell_id)
		world.release_cell(cell_id)
		_saved_cell_documents.erase(cell_id)
		_saved_cell_revisions.erase(cell_id)
		_idle_since.erase(cell_id)
		_retry_at.erase(cell_id)
		unload_count += 1
		_set_state(cell_id, WorldCellLifecycle.State.UNLOADED)
		GameLogger.debug("cells", "cell unloaded", {"world_id": world.world_id, "cell_id": cell_id, "entities": released})
		cell_unloaded.emit(cell_id)


## Current server positions are checked again at write completion because a
## player can enter the cell between periodic refreshes while the worker runs.
func _player_wants_cell_now(world: ServerWorld, cell_id: String) -> bool:
	var cell: Variant = WorldCellGrid.parse_id(cell_id)
	if cell == null:
		return false
	for player_id: String in world.online_player_ids():
		var player_cell: Vector2i = world.cell_grid.cell_of(world.get_player(player_id).position)
		if WorldCellGrid.distance(player_cell, cell as Vector2i) <= _settings.preload_radius_cells:
			return true
	return false


## Applies one transition of WorldCellLifecycle; refuses (and logs) any
## other change of state.
func _set_state(cell_id: String, to: int) -> bool:
	var from: int = state_of(cell_id)
	if not WorldCellLifecycle.can_transition(from, to):
		GameLogger.error("cells", "cell state transition refused", {"cell_id": cell_id, "from": WorldCellLifecycle.state_name(from), "to": WorldCellLifecycle.state_name(to), "operation": "set_cell_state"})
		return false
	if to == WorldCellLifecycle.State.UNLOADED:
		_states.erase(cell_id)
	else:
		_states[cell_id] = to
	cell_state_changed.emit(cell_id, from, to)
	return true


## True once the cell has been unwanted for `delay` seconds without a break
## (the wait starts with the first call).
func _waited(cell_id: String, now: float, delay: float) -> bool:
	if not _idle_since.has(cell_id):
		_idle_since[cell_id] = now
	return now - _idle_since[cell_id] + TIME_EPSILON_SEC >= delay


## True when two WorldCellGrid signatures describe the same grid.
static func _same_grid(a: Dictionary, b: Dictionary) -> bool:
	var numbers_a: Array = _grid_numbers(a)
	var numbers_b: Array = _grid_numbers(b)
	if numbers_a.is_empty() or numbers_a.size() != numbers_b.size():
		return false
	for index: int in range(numbers_a.size()):
		if absf(float(numbers_a[index]) - float(numbers_b[index])) > GRID_EPSILON_M:
			return false
	return true


## The numbers of a grid signature in a fixed order; [] when it is malformed.
static func _grid_numbers(signature: Dictionary) -> Array:
	var numbers: Array = [signature.get(WorldCellGrid.KEY_CELL_SIZE, null)]
	for key: String in [WorldCellGrid.KEY_BOUNDS_MIN, WorldCellGrid.KEY_BOUNDS_MAX]:
		var corner: Variant = signature.get(key, null)
		if typeof(corner) != TYPE_ARRAY or (corner as Array).size() != 2:
			return []
		numbers.append_array(corner as Array)
	for value: Variant in numbers:
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return []
	return numbers


## A world that goes away with loads on workers waits for them: every
## WorkerThreadPool task is waited for, here or when its cell is applied.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for job: WorldCellLoadJob in _load_jobs:
			job.take_result()


func _may_try(cell_id: String, now: float) -> bool:
	return not _retry_at.has(cell_id) or now + TIME_EPSILON_SEC >= _retry_at[cell_id]


## F-37: true when a cell next to this one is on a worker or waits to be
## applied, so this cell may not be ACTIVE yet.
func _has_loading_neighbour(grid: WorldCellGrid, cell_id: String) -> bool:
	if _load_jobs.is_empty():
		return false
	var cell: Variant = WorldCellGrid.parse_id(cell_id)
	if cell == null:
		return false
	for near: Vector2i in grid.neighbours(cell as Vector2i):
		if state_of(WorldCellGrid.id_of(near)) == WorldCellLifecycle.State.LOADING:
			return true
	return false


func _has_active_neighbour(grid: WorldCellGrid, cell_id: String) -> bool:
	var cell: Variant = WorldCellGrid.parse_id(cell_id)
	if cell == null:
		return false
	for near: Vector2i in grid.neighbours(cell as Vector2i):
		if state_of(WorldCellGrid.id_of(near)) == WorldCellLifecycle.State.ACTIVE:
			return true
	return false
