class_name WorldCellLoadJob
extends RefCounted
## One world cell that is read on a worker thread (F-36, docs/09 §15.1.2).
## WorldCellService makes a job when it sends a cell of the outer preload
## ring to LOADING and applies its result on the server thread.
##
## The worker does the part of a load that looks at nothing in the world:
## the store's Reader reads and parses what was saved for the cell, then
## every system's decoder turns its part into plain objects
## (WorldCellDocument.decode_systems). The result waits here under a mutex
## until the server thread takes it; the worker itself changes nothing else
## and logs nothing.
##
## Every job is waited for exactly once (take_result), so no
## WorkerThreadPool task is left behind. The task holds the job, so a job
## whose owner went away is still valid while its worker runs.

## Key of the result: {system_id: decoded}, beside the keys of
## WorldCellStore.Reader.read().
const KEY_DECODED: String = "decoded"
const NO_TASK: int = -1

var cell_id: String = ""

var _reader: WorldCellStore.Reader
var _decoders: Dictionary = {}
var _task_id: int = NO_TASK
var _mutex: Mutex = Mutex.new()
var _done: bool = false
var _result: Dictionary = {}


## `reader`: WorldCellStore.load_cell_reader(). `decoders`:
## ServerWorld.cell_document_decoders(). Both made on the server thread.
func _init(id: String, reader: WorldCellStore.Reader, decoders: Dictionary) -> void:
	cell_id = id
	_reader = reader
	_decoders = decoders


## Hands the job to WorkerThreadPool. Call once.
func start() -> void:
	if _task_id != NO_TASK:
		return
	_task_id = WorkerThreadPool.add_task(Callable(WorldCellLoadJob, "_run").bind(self), false, "cell load " + cell_id)


## True once the worker has finished (take_result() will not wait).
func is_done() -> bool:
	_mutex.lock()
	var done: bool = _done
	_mutex.unlock()
	return done


## Waits for the worker when it still runs and returns what it made:
## {"error": Error, "document": Dictionary, "warnings": PackedStringArray,
## "decoded": Dictionary}. FAILED when the worker left nothing.
func take_result() -> Dictionary:
	if _task_id != NO_TASK:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = NO_TASK
	_mutex.lock()
	var result: Dictionary = _result
	_mutex.unlock()
	if result.is_empty():
		return {WorldCellStore.KEY_ERROR: FAILED, WorldCellStore.KEY_DOCUMENT: {}, WorldCellStore.KEY_WARNINGS: PackedStringArray(["the worker returned no result"]), KEY_DECODED: {}}
	return result


## What a worker does for one cell. Pure but for the reader's file access.
## Also what the same load costs on one thread (measurements).
static func execute(reader: WorldCellStore.Reader, decoders: Dictionary) -> Dictionary:
	var loaded: Dictionary = reader.read() if reader != null else {WorldCellStore.KEY_ERROR: OK, WorldCellStore.KEY_DOCUMENT: {}}
	var result: Dictionary = {
		WorldCellStore.KEY_ERROR: int(loaded.get(WorldCellStore.KEY_ERROR, FAILED)),
		WorldCellStore.KEY_DOCUMENT: {},
		WorldCellStore.KEY_WARNINGS: loaded.get(WorldCellStore.KEY_WARNINGS, PackedStringArray()),
		KEY_DECODED: {},
	}
	var document: Variant = loaded.get(WorldCellStore.KEY_DOCUMENT, null)
	if int(result[WorldCellStore.KEY_ERROR]) == OK and typeof(document) == TYPE_DICTIONARY:
		result[WorldCellStore.KEY_DOCUMENT] = document
		result[KEY_DECODED] = WorldCellDocument.decode_systems(document as Dictionary, decoders)
	return result


static func _run(job: WorldCellLoadJob) -> void:
	var result: Dictionary = execute(job._reader, job._decoders)
	job._mutex.lock()
	job._result = result
	job._done = true
	job._mutex.unlock()
