class_name BusanRegionSet
extends RefCounted
## The region packs one world uses, in the world's own order (the regions
## it was made with first, regions added later behind them;
## notes/busan-phase0.md §3.1). open() reads every pack, checks its sha256
## against the index and that pack and index say the same; any mismatch
## refuses the whole set (`error`).
##
## Cells are global: a cell belongs to the walkable rectangle of at most one
## region (region_of_cell). A cell that is in no walkable rectangle can
## still lie in the backdrop margin of a pack: source_of_cell() then names
## the first region whose pack has tiles and heights for it.

## Keys of a row of describe() / the world document.
const KEY_ID: String = "id"
const KEY_CONTENT_VERSION: String = "content_version"
const KEY_SHA256: String = "sha256"

## "" for a usable set, otherwise why it was refused.
var error: String = ""
var map_id: String = ""
var packs: Array[BusanMapPack] = []
## Per pack: its sha256 as the index gives it (and as the file has it).
var hashes: PackedStringArray = []
var tiles_per_cell: int = 0


## The set of the regions `region_ids` (in this order) of an index.
static func open(index: BusanMapIndex, region_ids: PackedStringArray, tile_cache_cells: int = BusanMapPack.DEFAULT_TILE_CACHE_CELLS) -> BusanRegionSet:
	var regions: BusanRegionSet = BusanRegionSet.new()
	regions.error = regions._open(index, region_ids, tile_cache_cells)
	if not regions.error.is_empty():
		regions.packs.clear()
		regions.hashes.clear()
	return regions


## The ids a world uses: the saved ones first (their order stays), then
## the default regions of the index and `extra_ids` that are not among
## them yet.
static func ordered_ids(index: BusanMapIndex, saved_ids: PackedStringArray, extra_ids: PackedStringArray) -> PackedStringArray:
	var ids: PackedStringArray = saved_ids.duplicate()
	var more: PackedStringArray = index.default_ids() if index != null else PackedStringArray()
	more.append_array(extra_ids)
	for region_id: String in more:
		if not ids.has(region_id):
			ids.append(region_id)
	return ids


func is_usable() -> bool:
	return error.is_empty() and not packs.is_empty()


func size() -> int:
	return packs.size()


## Index (into `packs`) of the region a cell can be walked in, -1 for none.
func region_of_cell(cell: Vector2i) -> int:
	for index: int in range(packs.size()):
		var pack: BusanMapPack = packs[index]
		if cell.x >= pack.cell_min.x and cell.y >= pack.cell_min.y and cell.x <= pack.cell_max.x and cell.y <= pack.cell_max.y:
			return index
	return -1


## Index of the region whose pack gives the tiles and heights of a cell:
## the region it can be walked in, otherwise the first whose backdrop
## margin holds it; -1 for a cell no pack has.
func source_of_cell(cell: Vector2i) -> int:
	var owner: int = region_of_cell(cell)
	if owner >= 0:
		return owner
	for index: int in range(packs.size()):
		if packs[index].has_cell(cell):
			return index
	return -1


## The first tile a new character starts on (a road tile of the first
## region).
func first_spawn_tile() -> Vector2i:
	return packs[0].spawns[0] if is_usable() else Vector2i.ZERO


## [{id, content_version, sha256}, ...] in the world's order (the world
## document).
func describe() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for index: int in range(packs.size()):
		rows.append({KEY_ID: packs[index].region_id, KEY_CONTENT_VERSION: packs[index].content_version, KEY_SHA256: hashes[index]})
	return rows


## [[id, content_version, sha256], ...] (what clients are told, and the
## layout fingerprint).
func rows() -> Array:
	var all: Array = []
	for index: int in range(packs.size()):
		all.append([packs[index].region_id, packs[index].content_version, hashes[index]])
	return all


func region_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for pack: BusanMapPack in packs:
		ids.append(pack.region_id)
	return ids


func _open(index: BusanMapIndex, region_ids: PackedStringArray, tile_cache_cells: int) -> String:
	if index == null or not index.is_usable():
		return "no usable region index (%s)" % (index.error if index != null else "none")
	if region_ids.is_empty():
		return "no region to use (the index names no default region)"
	if region_ids.size() > BusanMapSettings.MAX_REGIONS:
		return "more than %d regions" % BusanMapSettings.MAX_REGIONS
	map_id = index.map_id
	for region_id: String in region_ids:
		if not index.has_region(region_id):
			return "region %s is not in the index" % region_id
		for pack: BusanMapPack in packs:
			if pack.region_id == region_id:
				return "region %s is named twice" % region_id
		var row: Dictionary = index.region(region_id)
		var path: String = index.pack_path(region_id)
		if not FileAccess.file_exists(path):
			return "region %s: pack file %s is missing" % [region_id, path]
		if FileAccess.get_sha256(path) != str(row[BusanMapIndex.KEY_SHA256]):
			return "region %s: sha256 mismatch (the pack file is not the one the index names)" % region_id
		var pack: BusanMapPack = BusanMapPack.load_file(path, tile_cache_cells)
		if not pack.is_usable():
			return "region %s: %s" % [region_id, pack.error]
		if pack.map_id != map_id or pack.region_id != region_id or pack.content_version != int(row[BusanMapIndex.KEY_CONTENT_VERSION]) or pack.cell_min != (row[BusanMapIndex.KEY_CELL_MIN] as Vector2i) or pack.cell_max != (row[BusanMapIndex.KEY_CELL_MAX] as Vector2i):
			return "region %s: the pack and the index do not say the same" % region_id
		if not packs.is_empty():
			if JSON.stringify(pack.projection) != JSON.stringify(packs[0].projection) or pack.tiles_per_cell != packs[0].tiles_per_cell or pack.tile_m != packs[0].tile_m or pack.lattice_m != packs[0].lattice_m:
				return "region %s: another projection or tile size than region %s" % [region_id, packs[0].region_id]
			for other: BusanMapPack in packs:
				if BusanMapIndex.rects_overlap(pack.cell_min, pack.cell_max, other.cell_min, other.cell_max):
					return "regions %s and %s overlap" % [other.region_id, region_id]
		packs.append(pack)
		hashes.append(str(row[BusanMapIndex.KEY_SHA256]))
	tiles_per_cell = packs[0].tiles_per_cell
	return ""
