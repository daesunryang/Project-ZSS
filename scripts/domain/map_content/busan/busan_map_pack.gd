class_name BusanMapPack
extends RefCounted
## One baked region of the real Busan map: a `.lhmap` file, format `LHMP`
## version 1 (notes/busan-phase0.md §3.2; the converter is tools/busan/).
## Pure and read-only: parse() checks everything once and refuses the whole
## file on the first thing that is not as the format says (`error`); nothing
## of a refused pack is used.
##
## Binary, little-endian:
##   "LHMP", u16 format_version = 1, u16 0, u32 header_len, header (UTF-8
##   JSON), then the sections HGT1, CELL, TILE, BLDG, LOTS in this order,
##   each a 4-byte tag, a u32 length and its content. Nothing follows LOTS.
##   HGT1  size.x * size.y u16 heights in centimetres, row first
##         (ix + iz * size.x); lattice point (ix, iz) is the tile corner
##         origin_tile + (ix, iz) * lattice_m.
##   CELL  u32 count, then per cell i16 cx, i16 cz, u8 flags, u8 0,
##         u32 offset, u32 length (into TILE; 14 bytes), (cz, cx) ascending: every cell
##         of the region and of its backdrop margin.
##   TILE  per cell 2500 tiles (x + z * 50) as (u8 count 1..255, u8 value).
##   BLDG  u32 count, then per real building i32 x, i32 z, u8 w, u8 d,
##         u8 kind, u8 levels, u8 sides_mask, u8 basement levels (0..15),
##         u16 use code (0 = none; the five digits of the land register's
##         "building use code" as a number, 2000 = flats), (z, x) ascending.
##         The last two were zero in packs baked before 2026-12-03.
##   LOTS  u32 count, then per lot i32 x, i32 z, u8 w, u8 d, u8 zone,
##         u8 sides_mask, (cz, cx, z, x) ascending.
## A tile byte: bits 0-2 the surface (SURFACE_*), bits 3-4 LAND / WATER /
## BRIDGE, bit 5 forest, bit 6 grass or park, bit 7 zero.
##
## Kept in memory: the file's bytes and small indices. The tiles of a cell
## are decoded when they are asked for and a bounded number of decoded
## cells is kept.

const MAGIC: String = "LHMP"
const FORMAT_VERSION: int = 1
const PROJECTION_KIND: String = "equirect_v1"
const TAG_HEIGHTS: String = "HGT1"
const TAG_CELLS: String = "CELL"
const TAG_TILES: String = "TILE"
const TAG_BUILDINGS: String = "BLDG"
const TAG_LOTS: String = "LOTS"
const SECTION_TAGS: PackedStringArray = [TAG_HEIGHTS, TAG_CELLS, TAG_TILES, TAG_BUILDINGS, TAG_LOTS]
const PREAMBLE_BYTES: int = 12
const TAG_BYTES: int = 4
const SECTION_HEAD_BYTES: int = 8
const COUNT_BYTES: int = 4
const HEIGHT_BYTES: int = 2
## i16 cx, i16 cz, u8 flags, u8 0, u32 offset, u32 length: 14 bytes (the
## notes say "12 bytes" beside this field list; the fields are what both
## writers write).
const CELL_ROW_BYTES: int = 14
const BUILDING_ROW_BYTES: int = 16
const BUILDING_BASEMENT_MAX: int = 15
const BUILDING_USE_MAX: int = 33999
const LOT_ROW_BYTES: int = 12
const RLE_PAIR_BYTES: int = 2
const MAX_HEADER_BYTES: int = 1048576
## Bits of a cell's flags.
const CELL_WALKABLE: int = 1
const CELL_ALL_WATER: int = 2
const CELL_BACKDROP: int = 4
const CELL_FLAG_MASK: int = 7
## A tile byte.
const SURFACE_MASK: int = 7
const WATER_SHIFT: int = 3
const WATER_MASK: int = 3
const FLAG_FOREST: int = 32
const FLAG_GREEN: int = 64
const FLAG_RESERVED: int = 128
const SURFACE_GROUND: int = 0
const SURFACE_ROAD_MAJOR: int = 1
const SURFACE_ROAD_MINOR: int = 2
const SURFACE_ALLEY: int = 3
const SURFACE_FOOTPATH: int = 4
const SURFACE_STEPS: int = 5
const SURFACE_SAND: int = 6
const SURFACE_PAVED: int = 7
const WATER_LAND: int = 0
const WATER_WATER: int = 1
const WATER_BRIDGE: int = 2
## Real buildings: side lengths and kinds; lots: zones.
const BUILDING_MIN_SIDE: int = 4
const BUILDING_MAX_SIDE: int = 80
const BUILDING_KIND_MAX: int = 7
const SIDES_MASK_MAX: int = 15
const ZONE_VILLA: int = 0
const ZONE_DETACHED: int = 1
const ZONE_COMMERCIAL: int = 2
const ZONE_MAX: int = 2
## buildings_near(): how far around a real building a cell counts as near.
const NEAR_TILES: int = 2
## A lot keeps this many tiles to the border of its cell.
const LOT_CELL_INSET: int = 1
const MAX_MARGIN_CELLS: int = 64
const MAX_REGION_CELLS_PER_SIDE: int = 1024
const MAX_SPAWNS: int = 4096
const MAX_CELL_COORD: int = 32767
const ID_PATTERN: String = "^[a-z0-9_]{1,64}$"
const DEFAULT_TILE_CACHE_CELLS: int = 128

## "" for a usable pack, otherwise why it was refused.
var error: String = ""
var map_id: String = ""
var region_id: String = ""
var content_version: int = 0
## {kind, lat0, lon0, radius_m} as the header gives it.
var projection: Dictionary = {}
var cell_size_m: int = 0
var tile_m: int = 0
var tiles_per_cell: int = 0
## The cells that can be walked in (both ends are part of it).
var cell_min: Vector2i = Vector2i.ZERO
var cell_max: Vector2i = Vector2i(-1, -1)
## Backdrop cells around them: tiles and heights only.
var margin_cells: int = 0
var lattice_m: int = 0
var height_origin_tile: Vector2i = Vector2i.ZERO
var height_size: Vector2i = Vector2i.ZERO
## Road tiles a new character can start on (tiles of the world).
var spawns: Array[Vector2i] = []
## The header's `sources` (attribution; not checked further).
var sources: Array = []
var building_count: int = 0
var lot_count: int = 0
## Diagnostics: cells decoded since the pack was read.
var decoded_cell_count: int = 0

var _data: PackedByteArray = []
var _heights_at: int = 0
var _tiles_at: int = 0
var _tiles_length: int = 0
## cell -> Vector3i(flags, offset, length).
var _cells: Dictionary[Vector2i, Vector3i] = {}
var _tile_cache: Dictionary[Vector2i, PackedByteArray] = {}
var _tile_cache_cells: int = DEFAULT_TILE_CACHE_CELLS
## Real buildings, one entry each.
var _building_x: PackedInt32Array = []
var _building_z: PackedInt32Array = []
var _building_w: PackedByteArray = []
var _building_d: PackedByteArray = []
var _building_kind: PackedByteArray = []
var _building_levels: PackedByteArray = []
var _building_sides: PackedByteArray = []
var _building_basement: PackedByteArray = []
var _building_use: PackedInt32Array = []
## cell -> the real buildings whose first tile lies in it (BLDG order).
var _owned: Dictionary[Vector2i, PackedInt32Array] = {}
## cell -> the real buildings whose footprint, grown by NEAR_TILES tiles,
## touches it (BLDG order).
var _near: Dictionary[Vector2i, PackedInt32Array] = {}
var _lot_x: PackedInt32Array = []
var _lot_z: PackedInt32Array = []
var _lot_w: PackedByteArray = []
var _lot_d: PackedByteArray = []
var _lot_zone: PackedByteArray = []
var _lot_sides: PackedByteArray = []
## cell -> its lots (LOTS order).
var _lots: Dictionary[Vector2i, PackedInt32Array] = {}


## The pack in the file at `path`; look at `error`.
static func load_file(path: String, tile_cache_cells: int = DEFAULT_TILE_CACHE_CELLS) -> BusanMapPack:
	if not FileAccess.file_exists(path):
		var missing: BusanMapPack = BusanMapPack.new()
		missing.error = "pack file not found"
		return missing
	return parse(FileAccess.get_file_as_bytes(path), tile_cache_cells)


## The pack these bytes hold; look at `error`.
static func parse(bytes: PackedByteArray, tile_cache_cells: int = DEFAULT_TILE_CACHE_CELLS) -> BusanMapPack:
	var pack: BusanMapPack = BusanMapPack.new()
	pack._tile_cache_cells = maxi(tile_cache_cells, 1)
	pack._data = bytes
	pack.error = pack._read()
	if not pack.error.is_empty():
		pack._forget()
	return pack


func is_usable() -> bool:
	return error.is_empty() and tiles_per_cell > 0


# ------------------------------------------------------------ cells and tiles

## True when the pack has the cell (walkable or backdrop).
func has_cell(cell: Vector2i) -> bool:
	return _cells.has(cell)


func is_walkable_cell(cell: Vector2i) -> bool:
	return cell.x >= cell_min.x and cell.y >= cell_min.y and cell.x <= cell_max.x and cell.y <= cell_max.y and error.is_empty()


## The CELL_* flags of a cell (0 for a cell the pack does not have).
func cell_flags(cell: Vector2i) -> int:
	return _cells[cell].x if _cells.has(cell) else 0


## The cells the pack covers with its backdrop (smallest and largest).
func covered_min() -> Vector2i:
	return cell_min - Vector2i(margin_cells, margin_cells)


func covered_max() -> Vector2i:
	return cell_max + Vector2i(margin_cells, margin_cells)


## The tile bytes of a cell (x + z * tiles_per_cell), [] for a cell the
## pack does not have. The array is shared: never change it.
func tiles_of(cell: Vector2i) -> PackedByteArray:
	if _tile_cache.has(cell):
		return _tile_cache[cell]
	if not _cells.has(cell):
		return PackedByteArray()
	var row: Vector3i = _cells[cell]
	var tiles: PackedByteArray = _decode(row.y, row.z)
	decoded_cell_count += 1
	if _tile_cache.size() >= _tile_cache_cells:
		_tile_cache.clear()
	_tile_cache[cell] = tiles
	return tiles


## The tile byte of a tile of the world (0 outside the pack).
func tile_byte(tile: Vector2i) -> int:
	var cell: Vector2i = Vector2i(floori(float(tile.x) / float(tiles_per_cell)), floori(float(tile.y) / float(tiles_per_cell)))
	var tiles: PackedByteArray = tiles_of(cell)
	if tiles.is_empty():
		return 0
	return tiles[tile.x - cell.x * tiles_per_cell + (tile.y - cell.y * tiles_per_cell) * tiles_per_cell]


static func surface_of(tile_value: int) -> int:
	return tile_value & SURFACE_MASK


static func water_of(tile_value: int) -> int:
	return (tile_value >> WATER_SHIFT) & WATER_MASK


## True for the surfaces people walk along: streets, alleys, footpaths and
## steps.
static func is_way(surface: int) -> bool:
	return surface >= SURFACE_ROAD_MAJOR and surface <= SURFACE_STEPS


# ------------------------------------------------------------ heights

## The surveyed height (centimetres) at a tile corner of the world: the
## pack's lattice, evenly in between (whole numbers only, so every machine
## gets the same). A corner outside the lattice gets the nearest edge.
@warning_ignore("integer_division")
func height_cm_at(corner: Vector2i) -> int:
	var step: int = lattice_m
	var fx: int = clampi(corner.x - height_origin_tile.x, 0, (height_size.x - 1) * step)
	var fz: int = clampi(corner.y - height_origin_tile.y, 0, (height_size.y - 1) * step)
	var ix: int = mini(fx / step, height_size.x - 1)
	var iz: int = mini(fz / step, height_size.y - 1)
	var rx: int = fx - ix * step
	var rz: int = fz - iz * step
	var ix2: int = mini(ix + 1, height_size.x - 1)
	var iz2: int = mini(iz + 1, height_size.y - 1)
	var low: int = _lattice(ix, iz) * (step - rx) + _lattice(ix2, iz) * rx
	var high: int = _lattice(ix, iz2) * (step - rx) + _lattice(ix2, iz2) * rx
	return (low * (step - rz) + high * rz) / (step * step)


## height_cm_at() for every corner of a rectangle of corners at once
## (`size.x * size.y` values, row first): the same numbers, without a call
## per corner (a cell asks for some 2800 of them).
@warning_ignore("integer_division")
func heights_block(first_corner: Vector2i, size: Vector2i) -> PackedInt32Array:
	var block: PackedInt32Array = []
	block.resize(size.x * size.y)
	var step: int = lattice_m
	var area: int = step * step
	var limit_x: int = (height_size.x - 1) * step
	var limit_z: int = (height_size.y - 1) * step
	var last_x: int = height_size.x - 1
	var last_z: int = height_size.y - 1
	var width: int = height_size.x
	var at: int = 0
	for row: int in range(size.y):
		var fz: int = clampi(first_corner.y + row - height_origin_tile.y, 0, limit_z)
		var iz: int = mini(fz / step, last_z)
		var rz: int = fz - iz * step
		var low_row: int = _heights_at + iz * width * HEIGHT_BYTES
		var high_row: int = _heights_at + mini(iz + 1, last_z) * width * HEIGHT_BYTES
		# The four lattice points around the corner; read again only when the
		# corner moves into the next lattice square.
		var square: int = -1
		var h00: int = 0
		var h10: int = 0
		var h01: int = 0
		var h11: int = 0
		for column: int in range(size.x):
			var fx: int = clampi(first_corner.x + column - height_origin_tile.x, 0, limit_x)
			var ix: int = mini(fx / step, last_x)
			if ix != square:
				square = ix
				var ix2: int = mini(ix + 1, last_x)
				h00 = _data.decode_u16(low_row + ix * HEIGHT_BYTES)
				h10 = _data.decode_u16(low_row + ix2 * HEIGHT_BYTES)
				h01 = _data.decode_u16(high_row + ix * HEIGHT_BYTES)
				h11 = _data.decode_u16(high_row + ix2 * HEIGHT_BYTES)
			var rx: int = fx - ix * step
			block[at] = ((h00 * (step - rx) + h10 * rx) * (step - rz) + (h01 * (step - rx) + h11 * rx) * rz) / area
			at += 1
	return block


func _lattice(ix: int, iz: int) -> int:
	return _data.decode_u16(_heights_at + (ix + iz * height_size.x) * HEIGHT_BYTES)


# ------------------------------------------------------------ buildings and lots

## The real buildings whose first tile lies in a cell (indices, BLDG order).
func buildings_owned_by(cell: Vector2i) -> PackedInt32Array:
	return _owned.get(cell, PackedInt32Array())


## The real buildings whose footprint, grown by NEAR_TILES tiles, touches a
## cell: every building that has a wall on the cell's border or that levels
## the ground a tile beyond it.
func buildings_near(cell: Vector2i) -> PackedInt32Array:
	return _near.get(cell, PackedInt32Array())


func building_rect(index: int) -> Rect2i:
	return Rect2i(_building_x[index], _building_z[index], _building_w[index], _building_d[index])


func building_kind(index: int) -> int:
	return _building_kind[index]


func building_levels(index: int) -> int:
	return _building_levels[index]


## Storeys below the ground of a real building (0 = none or not known).
func building_basement_levels(index: int) -> int:
	return _building_basement[index]


## The use code of a real building (0 = none): the five digits of the
## register's code as a number, e.g. 1000 single houses, 2000 flats, 3000
## and 4000 neighbourhood shops, 10000 schools.
func building_use_code(index: int) -> int:
	return _building_use[index]


## The sides (edge rotations) of a real building that face a way.
func building_sides(index: int) -> Array[int]:
	return sides_of_mask(_building_sides[index])


## The lots of a cell (indices, LOTS order).
func lots_of(cell: Vector2i) -> PackedInt32Array:
	return _lots.get(cell, PackedInt32Array())


func lot_rect(index: int) -> Rect2i:
	return Rect2i(_lot_x[index], _lot_z[index], _lot_w[index], _lot_d[index])


func lot_zone(index: int) -> int:
	return _lot_zone[index]


func lot_sides(index: int) -> Array[int]:
	return sides_of_mask(_lot_sides[index])


## The edge rotations whose bit is set (bit 0 = -Z, 1 = +X, 2 = +Z, 3 = -X).
static func sides_of_mask(mask: int) -> Array[int]:
	var sides: Array[int] = []
	for side: int in range(StructureGrid.ROTATION_COUNT):
		if mask & (1 << side) != 0:
			sides.append(side)
	return sides


# ------------------------------------------------------------ reading

func _forget() -> void:
	_data = PackedByteArray()
	_cells.clear()
	_owned.clear()
	_near.clear()
	_lots.clear()
	spawns.clear()
	tiles_per_cell = 0


## Reads and checks everything; "" or what is wrong.
func _read() -> String:
	if _data.size() < PREAMBLE_BYTES:
		return "truncated: no preamble"
	if _data.slice(0, TAG_BYTES).get_string_from_ascii() != MAGIC:
		return "bad magic"
	if _data.decode_u16(4) != FORMAT_VERSION:
		return "unsupported format_version %d" % _data.decode_u16(4)
	if _data.decode_u16(6) != 0:
		return "reserved bytes of the preamble are not zero"
	var header_length: int = _data.decode_u32(8)
	if header_length < 2 or header_length > MAX_HEADER_BYTES or PREAMBLE_BYTES + header_length > _data.size():
		return "truncated: header"
	var json: JSON = JSON.new()
	if json.parse(_data.slice(PREAMBLE_BYTES, PREAMBLE_BYTES + header_length).get_string_from_utf8()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return "header is no JSON object"
	var header_error: String = _read_header(json.data as Dictionary)
	if not header_error.is_empty():
		return "header: " + header_error
	var at: int = PREAMBLE_BYTES + header_length
	var starts: Dictionary[String, int] = {}
	var lengths: Dictionary[String, int] = {}
	for tag: String in SECTION_TAGS:
		if at + SECTION_HEAD_BYTES > _data.size():
			return "truncated: section %s is missing" % tag
		if _data.slice(at, at + TAG_BYTES).get_string_from_ascii() != tag:
			return "section %s expected" % tag
		var length: int = _data.decode_u32(at + TAG_BYTES)
		if at + SECTION_HEAD_BYTES + length > _data.size():
			return "truncated: section %s" % tag
		starts[tag] = at + SECTION_HEAD_BYTES
		lengths[tag] = length
		at += SECTION_HEAD_BYTES + length
	if at != _data.size():
		return "bytes after the last section"
	if lengths[TAG_HEIGHTS] != height_size.x * height_size.y * HEIGHT_BYTES:
		return "HGT1 has the wrong length"
	_heights_at = starts[TAG_HEIGHTS]
	_tiles_at = starts[TAG_TILES]
	_tiles_length = lengths[TAG_TILES]
	var problem: String = _read_cells(starts[TAG_CELLS], lengths[TAG_CELLS])
	if problem.is_empty():
		problem = _read_buildings(starts[TAG_BUILDINGS], lengths[TAG_BUILDINGS])
	if problem.is_empty():
		problem = _read_lots(starts[TAG_LOTS], lengths[TAG_LOTS])
	if problem.is_empty():
		for spawn: Vector2i in spawns:
			if not is_walkable_cell(_cell_of_tile(spawn)):
				return "a spawn tile lies outside the walkable cells"
	return problem


func _read_header(header: Dictionary) -> String:
	var id_regex: RegEx = RegEx.create_from_string(ID_PATTERN)
	for key: String in ["map_id", "region_id"]:
		if typeof(header.get(key, null)) != TYPE_STRING or id_regex.search(str(header[key])) == null:
			return "%s must be a snake_case id" % key
	map_id = str(header["map_id"])
	region_id = str(header["region_id"])
	if not _is_whole(header.get("content_version", null)) or int(header["content_version"]) < 1:
		return "content_version must be a whole number >= 1"
	content_version = int(header["content_version"])
	var given: Variant = header.get("projection", null)
	if typeof(given) != TYPE_DICTIONARY or str((given as Dictionary).get("kind", "")) != PROJECTION_KIND:
		return "projection must be %s" % PROJECTION_KIND
	for key: String in ["lat0", "lon0", "radius_m"]:
		var number: Variant = (given as Dictionary).get(key, null)
		if (typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT) or not is_finite(float(number)):
			return "projection.%s must be a number" % key
	projection = (given as Dictionary).duplicate(true)
	for key: String in ["cell_size_m", "tile_m", "margin_cells"]:
		if not _is_whole(header.get(key, null)) or int(header[key]) < 0:
			return "%s must be a whole number" % key
	cell_size_m = int(header["cell_size_m"])
	tile_m = int(header["tile_m"])
	margin_cells = int(header["margin_cells"])
	if tile_m < 1 or cell_size_m < tile_m or cell_size_m % tile_m != 0 or margin_cells > MAX_MARGIN_CELLS:
		return "cell_size_m, tile_m or margin_cells out of range"
	tiles_per_cell = cell_size_m / tile_m
	var low: Variant = _pair(header.get("cell_min", null))
	var high: Variant = _pair(header.get("cell_max", null))
	if low == null or high == null:
		return "cell_min and cell_max must be two whole numbers each"
	cell_min = low
	cell_max = high
	if cell_max.x < cell_min.x or cell_max.y < cell_min.y or cell_max.x - cell_min.x >= MAX_REGION_CELLS_PER_SIDE or cell_max.y - cell_min.y >= MAX_REGION_CELLS_PER_SIDE or absi(cell_min.x) + margin_cells > MAX_CELL_COORD or absi(cell_min.y) + margin_cells > MAX_CELL_COORD or absi(cell_max.x) + margin_cells > MAX_CELL_COORD or absi(cell_max.y) + margin_cells > MAX_CELL_COORD:
		return "cell_min .. cell_max is no cell rectangle"
	var height: Variant = header.get("height", null)
	if typeof(height) != TYPE_DICTIONARY:
		return "height must be an object"
	var origin: Variant = _pair((height as Dictionary).get("origin_tile", null))
	var size: Variant = _pair((height as Dictionary).get("size", null))
	if origin == null or size == null or not _is_whole((height as Dictionary).get("lattice_m", null)) or str((height as Dictionary).get("unit", "")) != "cm":
		return "height needs lattice_m, unit cm, origin_tile and size"
	lattice_m = int((height as Dictionary)["lattice_m"])
	height_origin_tile = origin
	height_size = size
	if lattice_m < 1 or height_size.x < 2 or height_size.y < 2:
		return "height lattice is too small"
	var covered_low: Vector2i = covered_min() * tiles_per_cell
	var covered_high: Vector2i = (covered_max() + Vector2i.ONE) * tiles_per_cell
	var lattice_high: Vector2i = height_origin_tile + (height_size - Vector2i.ONE) * lattice_m
	if height_origin_tile.x > covered_low.x or height_origin_tile.y > covered_low.y or lattice_high.x < covered_high.x or lattice_high.y < covered_high.y:
		return "the height lattice does not cover the region and its margin"
	var listed: Variant = header.get("spawns", null)
	if typeof(listed) != TYPE_ARRAY or (listed as Array).is_empty() or (listed as Array).size() > MAX_SPAWNS:
		return "spawns must name at least one tile"
	for raw: Variant in (listed as Array):
		var spawn: Variant = _pair(raw)
		if spawn == null:
			return "a spawn must be two whole numbers"
		spawns.append(spawn as Vector2i)
	if typeof(header.get("sources", [])) == TYPE_ARRAY:
		sources = (header.get("sources", []) as Array).duplicate(true)
	var counts: Variant = header.get("counts", null)
	if typeof(counts) != TYPE_DICTIONARY:
		return "counts must be an object"
	for key: String in ["cells", "buildings", "lots"]:
		if not _is_whole((counts as Dictionary).get(key, null)) or int((counts as Dictionary)[key]) < 0:
			return "counts.%s must be a whole number" % key
	if int((counts as Dictionary)["cells"]) != (cell_max.x - cell_min.x + 1) * (cell_max.y - cell_min.y + 1):
		return "counts.cells is not the number of walkable cells"
	building_count = int((counts as Dictionary)["buildings"])
	lot_count = int((counts as Dictionary)["lots"])
	return ""


func _read_cells(start: int, length: int) -> String:
	if length < COUNT_BYTES:
		return "truncated: CELL"
	var count: int = _data.decode_u32(start)
	var low: Vector2i = covered_min()
	var high: Vector2i = covered_max()
	var width: int = high.x - low.x + 1
	if count != width * (high.y - low.y + 1):
		return "CELL does not hold every cell of the region and its margin"
	if length != COUNT_BYTES + count * CELL_ROW_BYTES:
		return "CELL has the wrong length"
	var tile_count: int = tiles_per_cell * tiles_per_cell
	for index: int in range(count):
		var at: int = start + COUNT_BYTES + index * CELL_ROW_BYTES
		@warning_ignore("integer_division")
		var expected: Vector2i = Vector2i(low.x + index % width, low.y + index / width)
		if _data.decode_s16(at) != expected.x or _data.decode_s16(at + 2) != expected.y:
			return "CELL rows are not in (cz, cx) order"
		var flags: int = _data.decode_u8(at + 4)
		var walkable: bool = is_walkable_cell(expected)
		if flags & ~CELL_FLAG_MASK != 0 or _data.decode_u8(at + 5) != 0 or (flags & CELL_WALKABLE != 0) != walkable or (flags & CELL_BACKDROP != 0) == walkable:
			return "cell %s has wrong flags" % str(expected)
		var offset: int = _data.decode_u32(at + 6)
		var size: int = _data.decode_u32(at + 10)
		if size < RLE_PAIR_BYTES or size % RLE_PAIR_BYTES != 0 or offset + size > _tiles_length:
			return "cell %s: its tiles lie outside TILE" % str(expected)
		var total: int = 0
		for pair: int in range(_tiles_at + offset, _tiles_at + offset + size, RLE_PAIR_BYTES):
			var run: int = _data[pair]
			if run == 0 or _data[pair + 1] & FLAG_RESERVED != 0 or water_of(_data[pair + 1]) > WATER_BRIDGE:
				return "cell %s: bad tile run" % str(expected)
			total += run
		if total != tile_count:
			return "cell %s: its runs give %d tiles, not %d" % [str(expected), total, tile_count]
		_cells[expected] = Vector3i(flags, offset, size)
	return ""


func _read_buildings(start: int, length: int) -> String:
	if length < COUNT_BYTES:
		return "truncated: BLDG"
	var count: int = _data.decode_u32(start)
	if count != building_count:
		return "BLDG count is not counts.buildings"
	if length != COUNT_BYTES + count * BUILDING_ROW_BYTES:
		return "BLDG has the wrong length"
	var before: Vector2i = Vector2i.ZERO
	for index: int in range(count):
		var at: int = start + COUNT_BYTES + index * BUILDING_ROW_BYTES
		var x: int = _data.decode_s32(at)
		var z: int = _data.decode_s32(at + 4)
		var w: int = _data.decode_u8(at + 8)
		var d: int = _data.decode_u8(at + 9)
		var kind: int = _data.decode_u8(at + 10)
		var sides: int = _data.decode_u8(at + 12)
		var basement: int = _data.decode_u8(at + 13)
		var use_code: int = _data.decode_u16(at + 14)
		if w < BUILDING_MIN_SIDE or w > BUILDING_MAX_SIDE or d < BUILDING_MIN_SIDE or d > BUILDING_MAX_SIDE or kind > BUILDING_KIND_MAX or sides > SIDES_MASK_MAX or basement > BUILDING_BASEMENT_MAX or use_code > BUILDING_USE_MAX:
			return "building %d is out of range" % index
		if index > 0 and (z < before.y or (z == before.y and x <= before.x)):
			return "BLDG rows are not in (z, x) order"
		before = Vector2i(x, z)
		_building_x.append(x)
		_building_z.append(z)
		_building_w.append(w)
		_building_d.append(d)
		_building_kind.append(kind)
		_building_levels.append(_data.decode_u8(at + 11))
		_building_sides.append(sides)
		_building_basement.append(basement)
		_building_use.append(use_code)
		var owner_cell: Vector2i = _cell_of_tile(Vector2i(x, z))
		_append_index(_owned, owner_cell, index)
		var low: Vector2i = _cell_of_tile(Vector2i(x - NEAR_TILES, z - NEAR_TILES))
		var high: Vector2i = _cell_of_tile(Vector2i(x + w - 1 + NEAR_TILES, z + d - 1 + NEAR_TILES))
		for cx: int in range(low.x, high.x + 1):
			for cz: int in range(low.y, high.y + 1):
				_append_index(_near, Vector2i(cx, cz), index)
	return ""


func _read_lots(start: int, length: int) -> String:
	if length < COUNT_BYTES:
		return "truncated: LOTS"
	var count: int = _data.decode_u32(start)
	if count != lot_count:
		return "LOTS count is not counts.lots"
	if length != COUNT_BYTES + count * LOT_ROW_BYTES:
		return "LOTS has the wrong length"
	var before: Array[int] = []
	for index: int in range(count):
		var at: int = start + COUNT_BYTES + index * LOT_ROW_BYTES
		var x: int = _data.decode_s32(at)
		var z: int = _data.decode_s32(at + 4)
		var w: int = _data.decode_u8(at + 8)
		var d: int = _data.decode_u8(at + 9)
		var zone: int = _data.decode_u8(at + 10)
		var sides: int = _data.decode_u8(at + 11)
		var cell: Vector2i = _cell_of_tile(Vector2i(x, z))
		var local: Vector2i = Vector2i(x, z) - cell * tiles_per_cell
		if w < 1 or d < 1 or zone > ZONE_MAX or sides > SIDES_MASK_MAX or not is_walkable_cell(cell) or local.x < LOT_CELL_INSET or local.y < LOT_CELL_INSET or local.x + w > tiles_per_cell - LOT_CELL_INSET or local.y + d > tiles_per_cell - LOT_CELL_INSET:
			return "lot %d is out of range or not inside one walkable cell" % index
		var order: Array[int] = [cell.y, cell.x, z, x]
		if index > 0 and order <= before:
			return "LOTS rows are not in (cz, cx, z, x) order"
		before = order
		_lot_x.append(x)
		_lot_z.append(z)
		_lot_w.append(w)
		_lot_d.append(d)
		_lot_zone.append(zone)
		_lot_sides.append(sides)
		_append_index(_lots, cell, index)
	return ""


static func _append_index(index: Dictionary[Vector2i, PackedInt32Array], cell: Vector2i, value: int) -> void:
	var list: PackedInt32Array = index.get(cell, PackedInt32Array())
	list.append(value)
	index[cell] = list


func _cell_of_tile(tile: Vector2i) -> Vector2i:
	return Vector2i(floori(float(tile.x) / float(tiles_per_cell)), floori(float(tile.y) / float(tiles_per_cell)))


## The 2500 tile bytes of one cell from its runs (checked when the pack was
## read).
func _decode(offset: int, length: int) -> PackedByteArray:
	var tiles: PackedByteArray = []
	tiles.resize(tiles_per_cell * tiles_per_cell)
	var at: int = 0
	for pair: int in range(_tiles_at + offset, _tiles_at + offset + length, RLE_PAIR_BYTES):
		var value: int = _data[pair + 1]
		var end: int = at + _data[pair]
		if value != 0:
			while at < end:
				tiles[at] = value
				at += 1
		at = end
	return tiles


static func _is_whole(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	return typeof(value) == TYPE_FLOAT and is_finite(float(value)) and float(value) == roundf(float(value))


## Vector2i of a JSON pair of whole numbers, or null.
static func _pair(value: Variant) -> Variant:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 2 or not _is_whole((value as Array)[0]) or not _is_whole((value as Array)[1]):
		return null
	return Vector2i(int((value as Array)[0]), int((value as Array)[1]))
