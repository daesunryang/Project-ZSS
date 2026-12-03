class_name BusanTestPacks
extends RefCounted
## Synthetic region packs of the real Busan map for tests (busan-phase0).
## pack_bytes() writes a `.lhmap` strictly as notes/busan-phase0.md §3.2
## says, from a small description, so the tests never depend on
## res://data/maps/busan and the reader is checked against a second writer
## (the first is tools/busan/, in Node).
##
## The standard world: two regions side by side.
##   test_a  cells x 2..4, z 2..3 (tiles x 100..249, z 100..199)
##   test_b  cells x 5..6, z 2..3 (tiles x 250..349), east of test_a
## Both have a backdrop margin of one cell. What is in them (tiles of the
## world):
##   - a street (ROAD_MINOR) z 128..131 through both regions, an alley
##     x 174..175 and one x 290..291 from north to south, a footpath x 120
##     south of the street, steps x 226..227 south of the street;
##   - a stream x 210..212 from north to south with a bridge where the
##     street crosses it, a pond x 105..118, z 160..175;
##   - forest x 230..249, z 100..125, grass x 300..320, z 160..190;
##   - ground that rises gently to the east and south, a ramp of 30 cm per
##     metre (x 180..195, z 155..175) and a cliff of 2 m per metre
##     (x 225..230, z 150..180);
##   - real buildings (A_BUILDINGS, B_BUILDINGS) and lots (A_LOTS, B_LOTS).

const MAP_ID: String = "busan_namgu"
const REGION_A: String = "test_a"
const REGION_B: String = "test_b"
const TILES: int = 50
const LATTICE_M: int = 5
const RUN_MAX: int = 255
const STANDARD_DIRECTORY: String = "user://test_busan/standard"
## Spec keys.
const KEY_REGION_ID: String = "region_id"
const KEY_CONTENT_VERSION: String = "content_version"
const KEY_CELL_MIN: String = "cell_min"
const KEY_CELL_MAX: String = "cell_max"
const KEY_MARGIN: String = "margin"
const KEY_BUILDINGS: String = "buildings"
const KEY_LOTS: String = "lots"
const KEY_SPAWNS: String = "spawns"
const KEY_TILE: String = "tile"
const KEY_HEIGHT: String = "height"
## Tile bytes of the standard world.
const WATER: int = BusanMapPack.WATER_WATER << BusanMapPack.WATER_SHIFT
const BRIDGE: int = BusanMapPack.WATER_BRIDGE << BusanMapPack.WATER_SHIFT
const STREET_Z: Vector2i = Vector2i(128, 131)
const STREET_X: Vector2i = Vector2i(100, 349)
const ALLEY_A_X: Vector2i = Vector2i(174, 175)
const ALLEY_B_X: Vector2i = Vector2i(290, 291)
const FOOTPATH_X: int = 120
const FOOTPATH_Z: Vector2i = Vector2i(132, 190)
const STEPS_X: Vector2i = Vector2i(226, 227)
const STEPS_Z: Vector2i = Vector2i(132, 170)
const STREAM_X: Vector2i = Vector2i(210, 212)
const POND: Rect2i = Rect2i(105, 160, 14, 16)
const FOREST: Rect2i = Rect2i(230, 100, 20, 26)
const GRASS: Rect2i = Rect2i(300, 160, 21, 31)
const BASE_HEIGHT_CM: int = 500
const SLOPE_X_CM: int = 3
const SLOPE_Z_CM: int = 2
const RAMP_X: Vector2i = Vector2i(180, 195)
const RAMP_Z: Vector2i = Vector2i(155, 175)
const RAMP_CM_PER_M: int = 30
const CLIFF_FROM_X: int = 230
const CLIFF_Z: Vector2i = Vector2i(150, 180)
const CLIFF_CM: int = 1000
## Real buildings: [x, z, w, d, kind, levels, sides_mask] and, when given,
## [.., basement levels, use code] (0 and 0 without them).
## 0 crosses the border of cells (2,2)|(3,2); 1 lies inside cell (2,2);
## 2 crosses (2,2)|(2,3) and fits no archetype of its kind (a school);
## 3 ends on the last tile of cell (3,2), so its east wall belongs to cell
## (4,2); 4 stands on the corner of four cells; 5 stands on the ramp;
## 6 touches the stream and is left out; 7 stands by the border to test_b.
const A_BUILDINGS: Array = [
	[140, 108, 20, 10, 0, 12, 4, 2, 2000],
	[106, 106, 8, 8, 1, 2, 4],
	[125, 140, 10, 20, 4, 3, 2],
	[188, 118, 12, 8, 3, 4, 4],
	[192, 142, 16, 16, 6, 1, 1],
	[180, 160, 12, 8, 1, 2, 1],
	[213, 110, 8, 8, 1, 2, 4],
	[240, 140, 9, 8, 2, 4, 1],
]
const B_BUILDINGS: Array = [
	[251, 140, 8, 8, 2, 3, 1],
	[260, 108, 10, 10, 2, 5, 4],
]
## Lots: [x, z, w, d, zone, sides_mask].
const A_LOTS: Array = [
	[102, 133, 16, 14, 1, 1],
	[137, 133, 11, 6, 0, 1],
	[152, 133, 20, 14, 2, 1],
	[177, 102, 10, 14, 0, 8],
	[137, 165, 11, 20, 1, 8],
	[122, 178, 12, 10, 0, 8],
	[152, 160, 18, 18, 1, 2],
	[180, 180, 16, 12, 2, 8],
	[215, 133, 10, 8, 0, 1],
	[232, 186, 14, 12, 1, 8],
]
const B_LOTS: Array = [
	[275, 133, 14, 14, 2, 1],
	[305, 105, 14, 14, 0, 4],
	[255, 160, 20, 20, 1, 2],
	[325, 165, 14, 12, 0, 8],
]
const A_SPAWN: Vector2i = Vector2i(160, 129)
const B_SPAWN: Vector2i = Vector2i(300, 129)

static var _standard_written: bool = false


# ------------------------------------------------------------ the standard world

## The directory of the standard world (index.json and both packs), written
## once per process. test_a is a default region, test_b is not.
static func standard_directory() -> String:
	if not _standard_written:
		write_world(STANDARD_DIRECTORY, [standard_spec_a(), standard_spec_b()], PackedStringArray([REGION_A]))
		_standard_written = true
	return STANDARD_DIRECTORY


static func standard_spec_a() -> Dictionary:
	return {KEY_REGION_ID: REGION_A, KEY_CONTENT_VERSION: 1, KEY_CELL_MIN: Vector2i(2, 2), KEY_CELL_MAX: Vector2i(4, 3), KEY_MARGIN: 1, KEY_BUILDINGS: A_BUILDINGS.duplicate(true), KEY_LOTS: A_LOTS.duplicate(true), KEY_SPAWNS: [A_SPAWN], KEY_TILE: standard_tile, KEY_HEIGHT: standard_height_cm}


static func standard_spec_b() -> Dictionary:
	return {KEY_REGION_ID: REGION_B, KEY_CONTENT_VERSION: 1, KEY_CELL_MIN: Vector2i(5, 2), KEY_CELL_MAX: Vector2i(6, 3), KEY_MARGIN: 1, KEY_BUILDINGS: B_BUILDINGS.duplicate(true), KEY_LOTS: B_LOTS.duplicate(true), KEY_SPAWNS: [B_SPAWN], KEY_TILE: standard_tile, KEY_HEIGHT: standard_height_cm}


## Busan map settings that read the packs of `directory`.
static func settings(directory: String, extra_region_ids: PackedStringArray = PackedStringArray()) -> BusanMapSettings:
	var made: BusanMapSettings = BusanMapSettings.new()
	made.packs_path = directory
	made.extra_region_ids = extra_region_ids
	return made


## The tile byte of a tile of the standard world.
static func standard_tile(tile: Vector2i) -> int:
	var x: int = tile.x
	var z: int = tile.y
	if x >= STREAM_X.x and x <= STREAM_X.y:
		return BusanMapPack.SURFACE_ROAD_MINOR | BRIDGE if z >= STREET_Z.x and z <= STREET_Z.y else WATER
	if POND.has_point(tile):
		return WATER
	if z >= STREET_Z.x and z <= STREET_Z.y and x >= STREET_X.x and x <= STREET_X.y:
		return BusanMapPack.SURFACE_ROAD_MINOR
	if (x >= ALLEY_A_X.x and x <= ALLEY_A_X.y) or (x >= ALLEY_B_X.x and x <= ALLEY_B_X.y):
		return BusanMapPack.SURFACE_ALLEY if z >= 100 and z <= 199 else BusanMapPack.SURFACE_GROUND
	if x == FOOTPATH_X and z >= FOOTPATH_Z.x and z <= FOOTPATH_Z.y:
		return BusanMapPack.SURFACE_FOOTPATH
	if x >= STEPS_X.x and x <= STEPS_X.y and z >= STEPS_Z.x and z <= STEPS_Z.y:
		return BusanMapPack.SURFACE_STEPS
	if FOREST.has_point(tile):
		return BusanMapPack.FLAG_FOREST
	if GRASS.has_point(tile):
		return BusanMapPack.FLAG_GREEN
	return BusanMapPack.SURFACE_GROUND


## The surveyed height (centimetres) at a lattice point of the standard
## world (a tile corner whose coordinates are multiples of LATTICE_M).
static func standard_height_cm(corner: Vector2i) -> int:
	var height: int = BASE_HEIGHT_CM + SLOPE_X_CM * maxi(corner.x - 100, 0) + SLOPE_Z_CM * maxi(corner.y - 100, 0)
	if corner.x >= RAMP_X.x and corner.x <= RAMP_X.y:
		height += RAMP_CM_PER_M * (clampi(corner.y, RAMP_Z.x, RAMP_Z.y) - RAMP_Z.x)
	if corner.x >= CLIFF_FROM_X and corner.y >= CLIFF_Z.x and corner.y <= CLIFF_Z.y:
		height += CLIFF_CM
	return height


# ------------------------------------------------------------ writing

## Writes the packs of `specs` and an index.json into `directory` (made
## when missing). `default_ids`: the regions marked `default`.
static func write_world(directory: String, specs: Array, default_ids: PackedStringArray) -> Error:
	DirAccess.make_dir_recursive_absolute(directory)
	var rows: Array = []
	for spec: Dictionary in specs:
		var file_name: String = str(spec[KEY_REGION_ID]) + BusanMapIndex.PACK_EXTENSION
		var error: Error = write_bytes(directory.path_join(file_name), pack_bytes(spec))
		if error != OK:
			return error
		rows.append(index_row(directory, spec, default_ids.has(str(spec[KEY_REGION_ID]))))
	return write_index(directory, rows)


## The index row of a pack that lies in `directory`.
static func index_row(directory: String, spec: Dictionary, is_default: bool) -> Dictionary:
	var low: Vector2i = spec[KEY_CELL_MIN]
	var high: Vector2i = spec[KEY_CELL_MAX]
	var file_name: String = str(spec[KEY_REGION_ID]) + BusanMapIndex.PACK_EXTENSION
	return {"id": str(spec[KEY_REGION_ID]), "file": file_name, "content_version": int(spec[KEY_CONTENT_VERSION]), "sha256": FileAccess.get_sha256(directory.path_join(file_name)), "cell_min": [low.x, low.y], "cell_max": [high.x, high.y], "margin_cells": int(spec[KEY_MARGIN]), "default": is_default}


static func write_index(directory: String, rows: Array, map_id: String = MAP_ID) -> Error:
	var file: FileAccess = FileAccess.open(directory.path_join(BusanMapIndex.FILE_NAME), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"map_id": map_id, "format_version": BusanMapPack.FORMAT_VERSION, "regions": rows}, " "))
	file.close()
	return OK


static func write_bytes(path: String, bytes: PackedByteArray) -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.close()
	return OK


## Removes a directory this helper wrote.
static func remove(directory: String) -> void:
	var dir: DirAccess = DirAccess.open(directory)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(directory)


## A `.lhmap` file from a description (see the KEY_* constants; `tile` and
## `height` are Callables that take a Vector2i: a tile, a lattice point).
## Buildings and lots are sorted as the format wants them.
static func pack_bytes(spec: Dictionary, map_id: String = MAP_ID) -> PackedByteArray:
	var low: Vector2i = spec[KEY_CELL_MIN]
	var high: Vector2i = spec[KEY_CELL_MAX]
	var margin: int = int(spec[KEY_MARGIN])
	var covered_low: Vector2i = low - Vector2i(margin, margin)
	var covered_high: Vector2i = high + Vector2i(margin, margin)
	var origin: Vector2i = covered_low * TILES
	@warning_ignore("integer_division")
	var lattice_size: Vector2i = (covered_high - covered_low + Vector2i.ONE) * TILES / LATTICE_M + Vector2i.ONE
	var buildings: Array = (spec[KEY_BUILDINGS] as Array).duplicate()
	buildings.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) < int(b[1]) or (int(a[1]) == int(b[1]) and int(a[0]) < int(b[0])))
	var lots: Array = (spec[KEY_LOTS] as Array).duplicate()
	lots.sort_custom(func(a: Array, b: Array) -> bool: return _lot_order(a) < _lot_order(b))
	var spawns: Array = []
	for spawn: Vector2i in (spec[KEY_SPAWNS] as Array):
		spawns.append("[%d,%d]" % [spawn.x, spawn.y])
	var header: String = "{\"map_id\":\"%s\",\"region_id\":\"%s\",\"content_version\":%d,\"projection\":{\"kind\":\"equirect_v1\",\"lat0\":35.12,\"lon0\":129.105,\"radius_m\":6378137},\"cell_size_m\":%d,\"tile_m\":1,\"cell_min\":[%d,%d],\"cell_max\":[%d,%d],\"margin_cells\":%d,\"height\":{\"lattice_m\":%d,\"unit\":\"cm\",\"origin_tile\":[%d,%d],\"size\":[%d,%d]},\"spawns\":[%s],\"sources\":[{\"file\":\"synthetic\",\"sha256\":\"\",\"license\":\"test\"}],\"counts\":{\"cells\":%d,\"buildings\":%d,\"lots\":%d}}" % [map_id, str(spec[KEY_REGION_ID]), int(spec[KEY_CONTENT_VERSION]), TILES, low.x, low.y, high.x, high.y, margin, LATTICE_M, origin.x, origin.y, lattice_size.x, lattice_size.y, ",".join(PackedStringArray(spawns)), (high.x - low.x + 1) * (high.y - low.y + 1), buildings.size(), lots.size()]
	var out: StreamPeerBuffer = StreamPeerBuffer.new()
	out.put_data(BusanMapPack.MAGIC.to_ascii_buffer())
	out.put_u16(BusanMapPack.FORMAT_VERSION)
	out.put_u16(0)
	var header_bytes: PackedByteArray = header.to_utf8_buffer()
	out.put_u32(header_bytes.size())
	out.put_data(header_bytes)
	# HGT1
	var heights: StreamPeerBuffer = StreamPeerBuffer.new()
	var height_of: Callable = spec[KEY_HEIGHT]
	for iz: int in range(lattice_size.y):
		for ix: int in range(lattice_size.x):
			heights.put_u16(clampi(int(height_of.call(origin + Vector2i(ix, iz) * LATTICE_M)), 0, 65535))
	_put_section(out, BusanMapPack.TAG_HEIGHTS, heights.data_array)
	# CELL and TILE
	var cells: StreamPeerBuffer = StreamPeerBuffer.new()
	var tiles: StreamPeerBuffer = StreamPeerBuffer.new()
	var tile_of: Callable = spec[KEY_TILE]
	cells.put_u32((covered_high.x - covered_low.x + 1) * (covered_high.y - covered_low.y + 1))
	for cz: int in range(covered_low.y, covered_high.y + 1):
		for cx: int in range(covered_low.x, covered_high.x + 1):
			var values: PackedByteArray = []
			values.resize(TILES * TILES)
			var all_water: bool = true
			for z: int in range(TILES):
				for x: int in range(TILES):
					var value: int = int(tile_of.call(Vector2i(cx * TILES + x, cz * TILES + z)))
					values[x + z * TILES] = value
					if BusanMapPack.water_of(value) != BusanMapPack.WATER_WATER:
						all_water = false
			var runs: PackedByteArray = run_length(values)
			var walkable: bool = cx >= low.x and cz >= low.y and cx <= high.x and cz <= high.y
			var flags: int = (BusanMapPack.CELL_WALKABLE if walkable else BusanMapPack.CELL_BACKDROP) | (BusanMapPack.CELL_ALL_WATER if all_water else 0)
			cells.put_16(cx)
			cells.put_16(cz)
			cells.put_u8(flags)
			cells.put_u8(0)
			cells.put_u32(tiles.get_size())
			cells.put_u32(runs.size())
			tiles.put_data(runs)
	_put_section(out, BusanMapPack.TAG_CELLS, cells.data_array)
	_put_section(out, BusanMapPack.TAG_TILES, tiles.data_array)
	# BLDG
	var rows: StreamPeerBuffer = StreamPeerBuffer.new()
	rows.put_u32(buildings.size())
	for building: Array in buildings:
		rows.put_32(int(building[0]))
		rows.put_32(int(building[1]))
		for field: int in range(2, 7):
			rows.put_u8(int(building[field]))
		rows.put_u8(int(building[7]) if building.size() > 7 else 0)
		rows.put_u16(int(building[8]) if building.size() > 8 else 0)
	_put_section(out, BusanMapPack.TAG_BUILDINGS, rows.data_array)
	# LOTS
	rows = StreamPeerBuffer.new()
	rows.put_u32(lots.size())
	for lot: Array in lots:
		rows.put_32(int(lot[0]))
		rows.put_32(int(lot[1]))
		for field: int in range(2, 6):
			rows.put_u8(int(lot[field]))
	_put_section(out, BusanMapPack.TAG_LOTS, rows.data_array)
	return out.data_array


## The (count, value) runs of a cell's tile bytes.
static func run_length(values: PackedByteArray) -> PackedByteArray:
	var runs: PackedByteArray = []
	var at: int = 0
	while at < values.size():
		var value: int = values[at]
		var count: int = 1
		while at + count < values.size() and values[at + count] == value and count < RUN_MAX:
			count += 1
		runs.append(count)
		runs.append(value)
		at += count
	return runs


## Where a section starts in a pack: the offset of its content and its
## length ([-1, 0] = not found). For tests that damage a pack.
static func section_of(bytes: PackedByteArray, tag: String) -> Vector2i:
	var at: int = BusanMapPack.PREAMBLE_BYTES + bytes.decode_u32(8)
	while at + BusanMapPack.SECTION_HEAD_BYTES <= bytes.size():
		var length: int = bytes.decode_u32(at + BusanMapPack.TAG_BYTES)
		if bytes.slice(at, at + BusanMapPack.TAG_BYTES).get_string_from_ascii() == tag:
			return Vector2i(at + BusanMapPack.SECTION_HEAD_BYTES, length)
		at += BusanMapPack.SECTION_HEAD_BYTES + length
	return Vector2i(-1, 0)


static func _put_section(out: StreamPeerBuffer, tag: String, content: PackedByteArray) -> void:
	out.put_data(tag.to_ascii_buffer())
	out.put_u32(content.size())
	out.put_data(content)


static func _lot_order(lot: Array) -> Array:
	return [floori(float(int(lot[1])) / float(TILES)), floori(float(int(lot[0])) / float(TILES)), int(lot[1]), int(lot[0])]
