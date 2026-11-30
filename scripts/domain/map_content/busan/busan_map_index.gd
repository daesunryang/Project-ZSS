class_name BusanMapIndex
extends RefCounted
## The list of baked regions of the real Busan map: `index.json` beside the
## region packs (notes/busan-phase0.md §3.1). Pure and read-only.
##
##   {"map_id": "busan_namgu", "format_version": 1,
##    "regions": [{"id": "namgu_yongho_p0", "file": "namgu_yongho_p0.lhmap",
##                 "content_version": 1, "sha256": "<64 hex digits>",
##                 "cell_min": [5, 9], "cell_max": [14, 18],
##                 "default": true}, ...]}
## Other keys are ignored (the converter may write its margin, projection
## and attribution there). A region is one pack file; its `sha256` is the
## hash of the whole file and is checked when the pack is opened
## (BusanRegionSet). The walkable cell rectangles of two regions never
## overlap: an index where they do is refused as a whole.
##
## Adding a region = one more pack file and one more row. A row that is
## there stays as it is: a world remembers the sha256 of every region it
## uses and refuses to start when one of them changed.

const FILE_NAME: String = "index.json"
const PACK_EXTENSION: String = ".lhmap"
const KEY_MAP_ID: String = "map_id"
const KEY_FORMAT_VERSION: String = "format_version"
const KEY_REGIONS: String = "regions"
const KEY_ID: String = "id"
const KEY_FILE: String = "file"
const KEY_CONTENT_VERSION: String = "content_version"
const KEY_SHA256: String = "sha256"
const KEY_CELL_MIN: String = "cell_min"
const KEY_CELL_MAX: String = "cell_max"
const KEY_DEFAULT: String = "default"
const SHA256_LENGTH: int = 64
const MAX_INDEX_REGIONS: int = 4096
const MAX_FILE_NAME_LENGTH: int = 96
const FILE_PATTERN: String = "^[a-z0-9_]+\\.lhmap$"
const SHA_PATTERN: String = "^[0-9a-f]{64}$"

## "" for a usable index, otherwise why it was refused.
var error: String = ""
var map_id: String = ""
## The directory the index was read from (the packs lie beside it).
var base_path: String = ""
## One row per region, in the order of the file: {id, file,
## content_version, sha256, cell_min: Vector2i, cell_max: Vector2i,
## default: bool}.
var regions: Array[Dictionary] = []

var _by_id: Dictionary[String, int] = {}


## The index of the directory `directory`; look at `error`.
static func load_directory(directory: String) -> BusanMapIndex:
	var path: String = directory.path_join(FILE_NAME)
	if not FileAccess.file_exists(path):
		var missing: BusanMapIndex = BusanMapIndex.new()
		missing.base_path = directory
		missing.error = "no %s in %s" % [FILE_NAME, directory]
		return missing
	return parse(FileAccess.get_file_as_string(path), directory)


## The index a JSON text holds; look at `error`.
static func parse(text: String, directory: String) -> BusanMapIndex:
	var index: BusanMapIndex = BusanMapIndex.new()
	index.base_path = directory
	index.error = index._read(text)
	if not index.error.is_empty():
		index.regions.clear()
		index._by_id.clear()
	return index


func is_usable() -> bool:
	return error.is_empty()


static func is_region_id(text: String) -> bool:
	return RegEx.create_from_string(BusanMapPack.ID_PATTERN).search(text) != null


static func is_sha256(text: String) -> bool:
	return RegEx.create_from_string(SHA_PATTERN).search(text) != null


func has_region(region_id: String) -> bool:
	return _by_id.has(region_id)


## The row of a region ({} = the index has none with this id).
func region(region_id: String) -> Dictionary:
	return regions[_by_id[region_id]] if _by_id.has(region_id) else {}


## The ids of the regions a new world uses without being told more.
func default_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for row: Dictionary in regions:
		if bool(row[KEY_DEFAULT]):
			ids.append(str(row[KEY_ID]))
	return ids


## The path of a region's pack file.
func pack_path(region_id: String) -> String:
	return base_path.path_join(str(region(region_id).get(KEY_FILE, "")))


func _read(text: String) -> String:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return "index is no JSON object"
	var document: Dictionary = json.data
	if typeof(document.get(KEY_MAP_ID, null)) != TYPE_STRING or not is_region_id(str(document[KEY_MAP_ID])):
		return "map_id must be a snake_case id"
	map_id = str(document[KEY_MAP_ID])
	if not ItemInstance.is_integer_value(document.get(KEY_FORMAT_VERSION, null)) or int(document[KEY_FORMAT_VERSION]) != BusanMapPack.FORMAT_VERSION:
		return "unsupported format_version"
	var listed: Variant = document.get(KEY_REGIONS, null)
	if typeof(listed) != TYPE_ARRAY or (listed as Array).size() > MAX_INDEX_REGIONS:
		return "regions must be a list"
	var file_regex: RegEx = RegEx.create_from_string(FILE_PATTERN)
	for raw: Variant in (listed as Array):
		if typeof(raw) != TYPE_DICTIONARY:
			return "a region row is no object"
		var row: Dictionary = raw
		if typeof(row.get(KEY_ID, null)) != TYPE_STRING or not is_region_id(str(row[KEY_ID])):
			return "a region id is no snake_case id"
		var region_id: String = str(row[KEY_ID])
		if _by_id.has(region_id):
			return "region %s is listed twice" % region_id
		var file_name: Variant = row.get(KEY_FILE, null)
		if typeof(file_name) != TYPE_STRING or (file_name as String).length() > MAX_FILE_NAME_LENGTH or file_regex.search(file_name as String) == null:
			return "region %s: file must be a plain *.lhmap name" % region_id
		if not ItemInstance.is_integer_value(row.get(KEY_CONTENT_VERSION, null)) or int(row[KEY_CONTENT_VERSION]) < 1:
			return "region %s: content_version must be a whole number >= 1" % region_id
		if typeof(row.get(KEY_SHA256, null)) != TYPE_STRING or not is_sha256(str(row[KEY_SHA256])):
			return "region %s: sha256 must be 64 lower-case hex digits" % region_id
		var low: Variant = BusanMapPack._pair(row.get(KEY_CELL_MIN, null))
		var high: Variant = BusanMapPack._pair(row.get(KEY_CELL_MAX, null))
		if low == null or high == null or (high as Vector2i).x < (low as Vector2i).x or (high as Vector2i).y < (low as Vector2i).y:
			return "region %s: cell_min .. cell_max is no cell rectangle" % region_id
		if typeof(row.get(KEY_DEFAULT, false)) != TYPE_BOOL:
			return "region %s: default must be true or false" % region_id
		for other: Dictionary in regions:
			if rects_overlap(low as Vector2i, high as Vector2i, other[KEY_CELL_MIN] as Vector2i, other[KEY_CELL_MAX] as Vector2i):
				return "regions %s and %s overlap" % [str(other[KEY_ID]), region_id]
		_by_id[region_id] = regions.size()
		regions.append({KEY_ID: region_id, KEY_FILE: str(file_name), KEY_CONTENT_VERSION: int(row[KEY_CONTENT_VERSION]), KEY_SHA256: str(row[KEY_SHA256]), KEY_CELL_MIN: low, KEY_CELL_MAX: high, KEY_DEFAULT: bool(row.get(KEY_DEFAULT, false))})
	return ""


## True when two cell rectangles (both ends are part of them) share a cell.
static func rects_overlap(low_a: Vector2i, high_a: Vector2i, low_b: Vector2i, high_b: Vector2i) -> bool:
	return low_a.x <= high_b.x and low_b.x <= high_a.x and low_a.y <= high_b.y and low_b.y <= high_a.y
