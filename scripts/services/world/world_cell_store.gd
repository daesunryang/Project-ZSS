class_name WorldCellStore
extends RefCounted
## Where the entities of unloaded world cells are kept (P3-1, docs/09
## §15.1). WorldCellService saves a cell here before it releases it and
## reads it back when the cell is loaded again (docs/03 §3.2).
##
## This base class keeps the cell documents in memory: for tests and tools.
## Nothing here survives the process. A dedicated server uses
## SaveWorldCellStore, whose cell documents are files of the world save. A
## WorldCellService without any store never releases a cell.
##
## Documents are WorldCellDocument dictionaries. They are stored after a
## JSON round trip, so a memory store hands back exactly what a file would
## (whole numbers come back as floats).

const KEY_ERROR: String = "error"
const KEY_DOCUMENT: String = "document"
## Problems a read met and survived (a file restored from its backup), for
## the server thread to log (log_load_warnings).
const KEY_WARNINGS: String = "warnings"


## The half of load_cell() that may run on a worker thread (F-36): made on
## the server thread by load_cell_reader(), then read() is called once on a
## worker. A reader holds everything it needs itself and touches nothing
## that the server thread changes.
class Reader extends RefCounted:
	var _loaded: Dictionary = {}

	func _init(loaded: Dictionary = {}) -> void:
		_loaded = loaded

	## {"error": Error, "document": Dictionary, "warnings": PackedStringArray}.
	func read() -> Dictionary:
		return _loaded


## cell_id -> saved document (cells that hold nothing are not kept).
var _documents: Dictionary[String, Dictionary] = {}


## True when every cell that is in memory is written to this store with
## every world save (the store is the world save itself). Then the world
## document holds no entity of a loaded cell. False: the world document
## holds the entities that are in memory and this store only the cells that
## were released.
func saves_loaded_cells() -> bool:
	return false


## The saved document of a cell: {"error": Error, "document": Dictionary}.
## OK with an empty document = nothing was ever saved for this cell (an
## empty cell). An error = the cell cannot be loaded now.
func load_cell(cell_id: String) -> Dictionary:
	var document: Dictionary = _documents.get(cell_id, {})
	return {KEY_ERROR: OK, KEY_DOCUMENT: document.duplicate(true)}


## What a worker thread needs to read the saved document of a cell (F-36).
## This default asks load_cell() now, on the server thread, and hands the
## answer over: right for every store whose load_cell() is cheap or cannot
## run on another thread. The store of a saved world reads the file on the
## worker instead.
func load_cell_reader(cell_id: String) -> Reader:
	return Reader.new(load_cell(cell_id))


## Logs the warnings a Reader returned (server thread).
func log_load_warnings(_cell_id: String, _warnings: PackedStringArray) -> void:
	return


## A JSON round trip of `document`, as a save file would give it back, with
## floats at full precision: the default 14 significant digits made a
## released cell come back with slightly different numbers, enough for an
## NPC to decide differently at a need threshold (P4-4).
static func json_copy(document: Dictionary) -> Variant:
	return JSON.parse_string(JSON.stringify(document, "", false, true))


## Saves these cells of `world` (they are in memory) so that they can be
## released. All or nothing: on an error no saved document changed.
func save_cells(world: ServerWorld, cell_ids: PackedStringArray) -> Error:
	var saved: Dictionary[String, Dictionary] = {}
	for cell_id: String in cell_ids:
		var document: Dictionary = world.cell_document(cell_id)
		if not SaveService.is_json_safe(document):
			GameLogger.error("cells", "cell document contains non-JSON values", {"world_id": world.world_id, "cell_id": cell_id, "operation": "save_cells"})
			return ERR_INVALID_DATA
		var copy: Variant = json_copy(document)
		if typeof(copy) != TYPE_DICTIONARY:
			return ERR_INVALID_DATA
		saved[cell_id] = copy as Dictionary
	for cell_id: String in saved:
		if WorldCellDocument.is_empty(saved[cell_id]):
			_documents.erase(cell_id)
		else:
			_documents[cell_id] = saved[cell_id]
	return OK


## Starts saving cells and calls `completed(error)` on the main thread when
## the save is durable. The in-memory store completes immediately; the saved
## world store overrides this with WorldPersistence's background request.
func request_save_cells(world: ServerWorld, cell_ids: PackedStringArray, completed: Callable) -> void:
	completed.call(save_cells(world, cell_ids))


## True while the next world save must replace every saved cell document
## (only a store of a saved world can ask for that, after the cell grid
## changed).
func replaces_saved_cells() -> bool:
	return false


## The world save that replaced every cell document succeeded.
func saved_cells_replaced() -> void:
	return


## Ids of the cells this store has a document for, sorted.
func saved_cell_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(_documents.keys())
	ids.sort()
	return ids


## Copy of the stored document of a cell ({} = none).
func document_of(cell_id: String) -> Dictionary:
	return (_documents.get(cell_id, {}) as Dictionary).duplicate(true)


## Replaces the stored documents ({cell_id: document}; used when a world
## is restored from documents that were taken with a memory store).
func replace_documents(documents: Dictionary) -> void:
	_documents.clear()
	for key: Variant in documents:
		if typeof(documents[key]) == TYPE_DICTIONARY and not WorldCellDocument.is_empty(documents[key] as Dictionary):
			_documents[str(key)] = (documents[key] as Dictionary).duplicate(true)
