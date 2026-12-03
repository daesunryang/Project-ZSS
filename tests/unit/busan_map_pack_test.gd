extends TestCase
## busan-phase0: the region packs of the real Busan map (BusanMapPack,
## BusanMapIndex, BusanRegionSet; notes/busan-phase0.md §3.1, §3.2).
## Behaviour under test:
##   - a pack written as the format says is read back exactly: cells,
##     tiles, heights, real buildings, lots, spawns;
##   - every kind of damage refuses the whole pack: magic, version,
##     reserved bytes, a truncated header or section, bytes after the last
##     section, wrong counts, a bad run length, rows out of order, values
##     out of range, a lot that leaves its cell, a spawn outside;
##   - the index: its rows, the default regions, refusals (overlapping
##     regions, a region twice, a file name with a path);
##   - a region set: the sha256 of every pack is checked, pack and index
##     must say the same, regions must not overlap, the order is the
##     caller's;
##   - the shipped packs, when they are there, are read without an error.

const SCRATCH: String = "user://test_busan/pack_test"
const SHIPPED: String = BusanMapSettings.DEFAULT_PACKS_PATH


func before_each() -> void:
	GameLogger.set_capture(true)


func after_each() -> void:
	BusanTestPacks.remove(SCRATCH)
	GameLogger.set_capture(false)


func _pack_a() -> PackedByteArray:
	return BusanTestPacks.pack_bytes(BusanTestPacks.standard_spec_a())


func _refused(bytes: PackedByteArray, expected: String, what: String) -> void:
	var pack: BusanMapPack = BusanMapPack.parse(bytes)
	assert_false(pack.is_usable(), "%s: the pack is refused" % what)
	assert_contains(pack.error, expected, what)
	assert_eq(pack.tiles_per_cell, 0, "%s: nothing of a refused pack is left" % what)
	assert_true(pack.tiles_of(Vector2i(2, 2)).is_empty(), "%s: a refused pack has no tiles" % what)


# ------------------------------------------------------------ reading

func test_a_pack_is_read_back_as_it_was_written() -> void:
	var pack: BusanMapPack = BusanMapPack.parse(_pack_a())
	assert_eq(pack.error, "", "the synthetic pack follows the format")
	assert_eq(pack.map_id, BusanTestPacks.MAP_ID)
	assert_eq(pack.region_id, BusanTestPacks.REGION_A)
	assert_eq(pack.content_version, 1)
	assert_eq(pack.cell_min, Vector2i(2, 2))
	assert_eq(pack.cell_max, Vector2i(4, 3))
	assert_eq(pack.margin_cells, 1)
	assert_eq(pack.tiles_per_cell, BusanTestPacks.TILES)
	assert_eq(pack.lattice_m, BusanTestPacks.LATTICE_M)
	assert_eq(pack.height_origin_tile, Vector2i(50, 50))
	assert_eq(pack.height_size, Vector2i(51, 41), "5 x 4 cells of 50 m on a 5 m lattice")
	assert_eq(pack.spawns, [BusanTestPacks.A_SPAWN] as Array[Vector2i])
	assert_eq(pack.building_count, BusanTestPacks.A_BUILDINGS.size())
	assert_eq(pack.lot_count, BusanTestPacks.A_LOTS.size())
	# Basement levels and the use code of a building (0 where none was written).
	var with_basement: int = 0
	for building: int in range(pack.building_count):
		if pack.building_rect(building).position == Vector2i(140, 108):
			assert_eq(pack.building_basement_levels(building), 2)
			assert_eq(pack.building_use_code(building), 2000)
			with_basement += 1
		else:
			assert_eq(pack.building_basement_levels(building) + pack.building_use_code(building), 0)
	assert_eq(with_basement, 1)
	assert_eq(pack.projection["kind"], BusanMapPack.PROJECTION_KIND)
	# Cells: the walkable ones and the margin.
	assert_true(pack.is_walkable_cell(Vector2i(2, 2)) and pack.is_walkable_cell(Vector2i(4, 3)))
	assert_false(pack.is_walkable_cell(Vector2i(5, 2)), "a margin cell cannot be walked in")
	assert_true(pack.has_cell(Vector2i(5, 2)) and pack.has_cell(Vector2i(1, 1)) and pack.has_cell(Vector2i(5, 4)), "the margin has tiles")
	assert_false(pack.has_cell(Vector2i(6, 2)) or pack.has_cell(Vector2i(0, 2)), "beyond the margin there is nothing")
	assert_eq(pack.cell_flags(Vector2i(2, 2)), BusanMapPack.CELL_WALKABLE)
	assert_eq(pack.cell_flags(Vector2i(1, 2)), BusanMapPack.CELL_BACKDROP)
	# Every tile and every lattice point is what was written.
	var wrong_tiles: int = 0
	for cx: int in range(1, 6):
		for cz: int in range(1, 5):
			var tiles: PackedByteArray = pack.tiles_of(Vector2i(cx, cz))
			assert_eq(tiles.size(), BusanTestPacks.TILES * BusanTestPacks.TILES)
			for index: int in range(tiles.size()):
				@warning_ignore("integer_division")
				var tile: Vector2i = Vector2i(cx, cz) * BusanTestPacks.TILES + Vector2i(index % BusanTestPacks.TILES, index / BusanTestPacks.TILES)
				if tiles[index] != BusanTestPacks.standard_tile(tile):
					wrong_tiles += 1
	assert_eq(wrong_tiles, 0, "every tile byte of every cell")
	assert_eq(pack.tile_byte(Vector2i(150, 129)), BusanMapPack.SURFACE_ROAD_MINOR, "a tile of the street")
	assert_eq(BusanMapPack.water_of(pack.tile_byte(Vector2i(211, 129))), BusanMapPack.WATER_BRIDGE, "the bridge")
	assert_eq(BusanMapPack.water_of(pack.tile_byte(Vector2i(211, 110))), BusanMapPack.WATER_WATER, "the stream")
	assert_eq(pack.tile_byte(Vector2i(9999, 9999)), 0, "a tile outside the pack")
	var wrong_heights: int = 0
	for x: int in range(50, 301, BusanTestPacks.LATTICE_M):
		for z: int in range(50, 251, BusanTestPacks.LATTICE_M):
			if pack.height_cm_at(Vector2i(x, z)) != BusanTestPacks.standard_height_cm(Vector2i(x, z)):
				wrong_heights += 1
	assert_eq(wrong_heights, 0, "every lattice point")
	# Between lattice points: evenly, in whole centimetres.
	assert_eq(pack.height_cm_at(Vector2i(102, 100)), BusanTestPacks.BASE_HEIGHT_CM + 2 * BusanTestPacks.SLOPE_X_CM)
	assert_eq(pack.height_cm_at(Vector2i(183, 163)), BusanTestPacks.BASE_HEIGHT_CM + 83 * BusanTestPacks.SLOPE_X_CM + 63 * BusanTestPacks.SLOPE_Z_CM + 8 * BusanTestPacks.RAMP_CM_PER_M)
	assert_eq(pack.height_cm_at(Vector2i(-500, -500)), pack.height_cm_at(Vector2i(50, 50)), "outside the lattice: its nearest edge")


func test_buildings_and_lots_are_found_by_cell() -> void:
	var pack: BusanMapPack = BusanMapPack.parse(_pack_a())
	# Sorted (z, x): the house at (106, 106) is the first real building.
	assert_eq(pack.building_rect(0), Rect2i(106, 106, 8, 8))
	assert_eq(pack.building_kind(0), BusanMapSettings.KIND_HOUSE)
	assert_eq(pack.building_levels(0), 2)
	assert_eq(pack.building_sides(0), [MapBuildingPlan.SIDE_HIGH_Z] as Array[int])
	var owned: PackedInt32Array = pack.buildings_owned_by(Vector2i(2, 2))
	var rects: Array = []
	for index: int in owned:
		rects.append(pack.building_rect(index))
	assert_eq(rects, [Rect2i(106, 106, 8, 8), Rect2i(140, 108, 20, 10), Rect2i(125, 140, 10, 20)], "the cell of a building's first tile owns it, in pack order")
	var near_east: Array = []
	for index: int in pack.buildings_near(Vector2i(3, 2)):
		near_east.append(pack.building_rect(index))
	assert_true(near_east.has(Rect2i(140, 108, 20, 10)), "a building that crosses into a cell is near it")
	assert_false(near_east.has(Rect2i(106, 106, 8, 8)))
	var near_four: Array = []
	for index: int in pack.buildings_near(Vector2i(4, 2)):
		near_four.append(pack.building_rect(index))
	assert_true(near_four.has(Rect2i(188, 118, 12, 8)), "a building that ends on the last tile of a cell is near the next one (its wall stands on the border)")
	var lots: PackedInt32Array = pack.lots_of(Vector2i(2, 2))
	assert_eq(lots.size(), 2)
	assert_eq(pack.lot_rect(lots[0]), Rect2i(102, 133, 16, 14))
	assert_eq(pack.lot_zone(lots[0]), BusanMapPack.ZONE_DETACHED)
	assert_eq(pack.lot_sides(lots[0]), [MapBuildingPlan.SIDE_LOW_Z] as Array[int])
	assert_eq(pack.lots_of(Vector2i(9, 9)).size(), 0)
	assert_eq(BusanMapPack.sides_of_mask(15), [0, 1, 2, 3] as Array[int])


func test_decoded_cells_are_kept_up_to_a_limit() -> void:
	var pack: BusanMapPack = BusanMapPack.parse(_pack_a(), 2)
	pack.tiles_of(Vector2i(2, 2))
	pack.tiles_of(Vector2i(2, 2))
	assert_eq(pack.decoded_cell_count, 1, "a decoded cell is kept")
	pack.tiles_of(Vector2i(3, 2))
	pack.tiles_of(Vector2i(4, 2))
	pack.tiles_of(Vector2i(2, 2))
	assert_eq(pack.decoded_cell_count, 4, "the cache is emptied when it is full, and the cell is decoded again")
	assert_eq(pack.tiles_of(Vector2i(2, 2))[29 * BusanTestPacks.TILES + 10], BusanMapPack.SURFACE_ROAD_MINOR)


# ------------------------------------------------------------ refusals

func test_a_damaged_preamble_or_header_is_refused() -> void:
	var bytes: PackedByteArray = _pack_a()
	_refused(PackedByteArray(), "truncated", "an empty file")
	var magic: PackedByteArray = bytes.duplicate()
	magic[0] = 0x58
	_refused(magic, "bad magic", "another magic")
	var version: PackedByteArray = bytes.duplicate()
	version.encode_u16(4, 2)
	_refused(version, "format_version", "another format version")
	var reserved: PackedByteArray = bytes.duplicate()
	reserved.encode_u16(6, 1)
	_refused(reserved, "reserved", "reserved bytes that are not zero")
	var long_header: PackedByteArray = bytes.duplicate()
	long_header.encode_u32(8, bytes.size())
	_refused(long_header, "truncated", "a header longer than the file")
	var broken_json: PackedByteArray = bytes.duplicate()
	broken_json[BusanMapPack.PREAMBLE_BYTES] = 0x5B
	_refused(broken_json, "header", "a header that is no JSON object")
	_refused(bytes.slice(0, BusanMapPack.PREAMBLE_BYTES + 20), "truncated", "a file that ends in its header")


func test_truncated_and_extended_files_are_refused() -> void:
	var bytes: PackedByteArray = _pack_a()
	for tag: String in BusanMapPack.SECTION_TAGS:
		var section: Vector2i = BusanTestPacks.section_of(bytes, tag)
		assert_true(section.x > 0, "test setup: section %s is there" % tag)
		_refused(bytes.slice(0, section.x + section.y - 1), "truncated", "a file cut inside %s" % tag)
		_refused(bytes.slice(0, section.x - BusanMapPack.SECTION_HEAD_BYTES), "truncated", "a file without %s" % tag)
	var longer: PackedByteArray = bytes.duplicate()
	longer.append(0)
	_refused(longer, "after the last section", "bytes after LOTS")
	var renamed: PackedByteArray = bytes.duplicate()
	var cell_tag: int = BusanTestPacks.section_of(bytes, BusanMapPack.TAG_CELLS).x - BusanMapPack.SECTION_HEAD_BYTES
	renamed[cell_tag] = 0x58
	_refused(renamed, "CELL expected", "sections in another order")


func test_wrong_counts_and_lengths_are_refused() -> void:
	var bytes: PackedByteArray = _pack_a()
	var buildings: Vector2i = BusanTestPacks.section_of(bytes, BusanMapPack.TAG_BUILDINGS)
	var fewer: PackedByteArray = bytes.duplicate()
	fewer.encode_u32(buildings.x, BusanTestPacks.A_BUILDINGS.size() - 1)
	_refused(fewer, "BLDG count", "a BLDG count that is not counts.buildings")
	var lots: Vector2i = BusanTestPacks.section_of(bytes, BusanMapPack.TAG_LOTS)
	var more: PackedByteArray = bytes.duplicate()
	more.encode_u32(lots.x, BusanTestPacks.A_LOTS.size() + 1)
	_refused(more, "LOTS count", "a LOTS count that is not counts.lots")
	var cells: Vector2i = BusanTestPacks.section_of(bytes, BusanMapPack.TAG_CELLS)
	var cell_count: PackedByteArray = bytes.duplicate()
	cell_count.encode_u32(cells.x, 19)
	_refused(cell_count, "CELL does not hold every cell", "a CELL count that is not the region and its margin")
	# One building row less in the header's counts: the section is too long.
	var spec: Dictionary = BusanTestPacks.standard_spec_a()
	var one_more: PackedByteArray = BusanTestPacks.pack_bytes(spec)
	var section: Vector2i = BusanTestPacks.section_of(one_more, BusanMapPack.TAG_HEIGHTS)
	var short_heights: PackedByteArray = one_more.slice(0, section.x - BusanMapPack.TAG_BYTES)
	var shorter: PackedByteArray = PackedByteArray([0, 0, 0, 0])
	shorter.encode_u32(0, section.y - 2)
	short_heights.append_array(shorter)
	short_heights.append_array(one_more.slice(section.x, section.x + section.y - 2))
	short_heights.append_array(one_more.slice(section.x + section.y))
	_refused(short_heights, "HGT1 has the wrong length", "a height section that is two bytes short")


func test_bad_tile_runs_are_refused() -> void:
	var bytes: PackedByteArray = _pack_a()
	var tiles: Vector2i = BusanTestPacks.section_of(bytes, BusanMapPack.TAG_TILES)
	var longer_run: PackedByteArray = bytes.duplicate()
	longer_run[tiles.x] = longer_run[tiles.x] - 1 if longer_run[tiles.x] > 1 else 2
	_refused(longer_run, "its runs give", "a cell whose runs do not give 2500 tiles")
	var empty_run: PackedByteArray = bytes.duplicate()
	empty_run[tiles.x] = 0
	_refused(empty_run, "bad tile run", "a run of no tiles")
	var reserved_bit: PackedByteArray = bytes.duplicate()
	reserved_bit[tiles.x + 1] = BusanMapPack.FLAG_RESERVED
	_refused(reserved_bit, "bad tile run", "a tile with the reserved bit")
	var cells: Vector2i = BusanTestPacks.section_of(bytes, BusanMapPack.TAG_CELLS)
	var beyond: PackedByteArray = bytes.duplicate()
	beyond.encode_u32(cells.x + BusanMapPack.COUNT_BYTES + 6, tiles.y)
	_refused(beyond, "outside TILE", "a cell whose tiles lie behind the end of TILE")
	var flags: PackedByteArray = bytes.duplicate()
	flags[cells.x + BusanMapPack.COUNT_BYTES + 4] = BusanMapPack.CELL_WALKABLE
	_refused(flags, "wrong flags", "a margin cell marked walkable")
	var order: PackedByteArray = bytes.duplicate()
	order.encode_s16(cells.x + BusanMapPack.COUNT_BYTES, 7)
	_refused(order, "(cz, cx) order", "cells out of order")


func test_buildings_and_lots_out_of_range_or_order_are_refused() -> void:
	var small: Dictionary = BusanTestPacks.standard_spec_a()
	(small[BusanTestPacks.KEY_BUILDINGS] as Array).append([110, 190, 3, 8, 1, 1, 0])
	_refused(BusanTestPacks.pack_bytes(small), "out of range", "a building three tiles wide")
	var kind: Dictionary = BusanTestPacks.standard_spec_a()
	(kind[BusanTestPacks.KEY_BUILDINGS] as Array).append([110, 190, 8, 8, 9, 1, 0])
	_refused(BusanTestPacks.pack_bytes(kind), "out of range", "an unknown building kind")
	var deep: Dictionary = BusanTestPacks.standard_spec_a()
	(deep[BusanTestPacks.KEY_BUILDINGS] as Array).append([110, 190, 8, 8, 1, 1, 0, BusanMapPack.BUILDING_BASEMENT_MAX + 1, 0])
	_refused(BusanTestPacks.pack_bytes(deep), "out of range", "more basement levels than a pack can name")
	var use: Dictionary = BusanTestPacks.standard_spec_a()
	(use[BusanTestPacks.KEY_BUILDINGS] as Array).append([110, 190, 8, 8, 1, 1, 0, 0, BusanMapPack.BUILDING_USE_MAX + 1])
	_refused(BusanTestPacks.pack_bytes(use), "out of range", "a use code no register has")
	var bytes: PackedByteArray = _pack_a()
	var buildings: Vector2i = BusanTestPacks.section_of(bytes, BusanMapPack.TAG_BUILDINGS)
	var swapped: PackedByteArray = bytes.duplicate()
	var first_row: int = buildings.x + BusanMapPack.COUNT_BYTES
	for offset: int in range(BusanMapPack.BUILDING_ROW_BYTES):
		swapped[first_row + offset] = bytes[first_row + BusanMapPack.BUILDING_ROW_BYTES + offset]
		swapped[first_row + BusanMapPack.BUILDING_ROW_BYTES + offset] = bytes[first_row + offset]
	_refused(swapped, "(z, x) order", "buildings out of order")
	var crossing: Dictionary = BusanTestPacks.standard_spec_a()
	(crossing[BusanTestPacks.KEY_LOTS] as Array).append([140, 180, 20, 8, 0, 0])
	_refused(BusanTestPacks.pack_bytes(crossing), "not inside one walkable cell", "a lot that crosses a cell border")
	var on_border: Dictionary = BusanTestPacks.standard_spec_a()
	(on_border[BusanTestPacks.KEY_LOTS] as Array).append([100, 180, 8, 8, 0, 0])
	_refused(BusanTestPacks.pack_bytes(on_border), "not inside one walkable cell", "a lot on the border of its cell")
	var in_margin: Dictionary = BusanTestPacks.standard_spec_a()
	(in_margin[BusanTestPacks.KEY_LOTS] as Array).append([60, 110, 8, 8, 0, 0])
	_refused(BusanTestPacks.pack_bytes(in_margin), "not inside one walkable cell", "a lot in the margin")
	var zone: Dictionary = BusanTestPacks.standard_spec_a()
	(zone[BusanTestPacks.KEY_LOTS] as Array).append([110, 180, 8, 8, 3, 0])
	_refused(BusanTestPacks.pack_bytes(zone), "out of range", "an unknown zone")
	var spawn: Dictionary = BusanTestPacks.standard_spec_a()
	spawn[BusanTestPacks.KEY_SPAWNS] = [Vector2i(60, 129)]
	_refused(BusanTestPacks.pack_bytes(spawn), "spawn", "a spawn tile in the margin")
	var none: Dictionary = BusanTestPacks.standard_spec_a()
	none[BusanTestPacks.KEY_SPAWNS] = []
	_refused(BusanTestPacks.pack_bytes(none), "spawns", "no spawn tile at all")


# ------------------------------------------------------------ index and set

func test_the_index_names_regions_and_defaults() -> void:
	var index: BusanMapIndex = BusanMapIndex.load_directory(BusanTestPacks.standard_directory())
	assert_eq(index.error, "")
	assert_eq(index.map_id, BusanTestPacks.MAP_ID)
	assert_eq(index.regions.size(), 2)
	assert_eq(index.default_ids(), PackedStringArray([BusanTestPacks.REGION_A]))
	assert_true(index.has_region(BusanTestPacks.REGION_B) and not index.has_region("nowhere"))
	assert_eq(index.region(BusanTestPacks.REGION_B)[BusanMapIndex.KEY_CELL_MIN], Vector2i(5, 2))
	assert_true(index.region("nowhere").is_empty())
	assert_true(BusanMapIndex.is_sha256(str(index.region(BusanTestPacks.REGION_A)[BusanMapIndex.KEY_SHA256])))
	assert_false(BusanMapIndex.load_directory("user://test_busan/no_such_directory").is_usable(), "a directory without an index")


func test_a_bad_index_is_refused_as_a_whole() -> void:
	var good: Dictionary = {"id": "one", "file": "one.lhmap", "content_version": 1, "sha256": "a".repeat(64), "cell_min": [0, 0], "cell_max": [3, 3], "default": true}
	var cases: Dictionary = {
		"overlap": [good, {"id": "two", "file": "two.lhmap", "content_version": 1, "sha256": "b".repeat(64), "cell_min": [3, 3], "cell_max": [5, 5], "default": false}],
		"twice": [good, good],
		"plain *.lhmap name": [{"id": "one", "file": "../one.lhmap", "content_version": 1, "sha256": "a".repeat(64), "cell_min": [0, 0], "cell_max": [3, 3]}],
		"sha256": [{"id": "one", "file": "one.lhmap", "content_version": 1, "sha256": "ABC", "cell_min": [0, 0], "cell_max": [3, 3]}],
		"content_version": [{"id": "one", "file": "one.lhmap", "content_version": 0, "sha256": "a".repeat(64), "cell_min": [0, 0], "cell_max": [3, 3]}],
		"no cell rectangle": [{"id": "one", "file": "one.lhmap", "content_version": 1, "sha256": "a".repeat(64), "cell_min": [4, 0], "cell_max": [3, 3]}],
		"snake_case": [{"id": "One Region", "file": "one.lhmap", "content_version": 1, "sha256": "a".repeat(64), "cell_min": [0, 0], "cell_max": [3, 3]}],
	}
	for expected: String in cases:
		var index: BusanMapIndex = BusanMapIndex.parse(JSON.stringify({"map_id": "busan_namgu", "format_version": 1, "regions": cases[expected]}), SCRATCH)
		assert_false(index.is_usable(), "refused: %s" % expected)
		assert_contains(index.error, expected)
		assert_eq(index.regions.size(), 0, "nothing of a refused index is left")
	assert_false(BusanMapIndex.parse("[]", SCRATCH).is_usable(), "no object")
	assert_false(BusanMapIndex.parse(JSON.stringify({"map_id": "busan_namgu", "format_version": 2, "regions": []}), SCRATCH).is_usable(), "another format version")
	var touching: BusanMapIndex = BusanMapIndex.parse(JSON.stringify({"map_id": "busan_namgu", "format_version": 1, "regions": [good, {"id": "two", "file": "two.lhmap", "content_version": 1, "sha256": "b".repeat(64), "cell_min": [4, 0], "cell_max": [5, 3]}]}), SCRATCH)
	assert_eq(touching.error, "", "regions side by side do not overlap")


func test_a_region_set_checks_every_pack() -> void:
	var directory: String = BusanTestPacks.standard_directory()
	var index: BusanMapIndex = BusanMapIndex.load_directory(directory)
	var both: BusanRegionSet = BusanRegionSet.open(index, PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_B]))
	assert_eq(both.error, "")
	assert_eq(both.region_ids(), PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_B]))
	assert_eq(both.region_of_cell(Vector2i(4, 3)), 0)
	assert_eq(both.region_of_cell(Vector2i(5, 2)), 1)
	assert_eq(both.region_of_cell(Vector2i(7, 2)), -1, "a margin cell of test_b belongs to no region")
	assert_eq(both.source_of_cell(Vector2i(7, 2)), 1, "but test_b has its tiles")
	assert_eq(both.source_of_cell(Vector2i(1, 2)), 0)
	assert_eq(both.source_of_cell(Vector2i(20, 20)), -1)
	assert_eq(both.first_spawn_tile(), BusanTestPacks.A_SPAWN)
	assert_eq(both.rows()[1][0], BusanTestPacks.REGION_B)
	assert_eq(both.describe()[0][BusanRegionSet.KEY_SHA256], FileAccess.get_sha256(directory.path_join("test_a.lhmap")))
	var reversed: BusanRegionSet = BusanRegionSet.open(index, PackedStringArray([BusanTestPacks.REGION_B, BusanTestPacks.REGION_A]))
	assert_eq(reversed.region_of_cell(Vector2i(5, 2)), 0, "the order is the caller's")
	assert_eq(BusanRegionSet.ordered_ids(index, PackedStringArray(), PackedStringArray()), PackedStringArray([BusanTestPacks.REGION_A]), "a new world: the default regions")
	assert_eq(BusanRegionSet.ordered_ids(index, PackedStringArray([BusanTestPacks.REGION_B]), PackedStringArray()), PackedStringArray([BusanTestPacks.REGION_B, BusanTestPacks.REGION_A]), "saved regions keep their place, the others follow")
	assert_eq(BusanRegionSet.ordered_ids(index, PackedStringArray(), PackedStringArray([BusanTestPacks.REGION_B, BusanTestPacks.REGION_A])), PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_B]))
	assert_contains(BusanRegionSet.open(index, PackedStringArray()).error, "no region")
	assert_contains(BusanRegionSet.open(index, PackedStringArray(["nowhere"])).error, "not in the index")
	assert_contains(BusanRegionSet.open(index, PackedStringArray([BusanTestPacks.REGION_A, BusanTestPacks.REGION_A])).error, "twice")


func test_a_changed_or_missing_pack_file_is_refused() -> void:
	var spec_a: Dictionary = BusanTestPacks.standard_spec_a()
	assert_eq(BusanTestPacks.write_world(SCRATCH, [spec_a], PackedStringArray([BusanTestPacks.REGION_A])), OK)
	var path: String = SCRATCH.path_join("test_a.lhmap")
	assert_true(BusanRegionSet.open(BusanMapIndex.load_directory(SCRATCH), PackedStringArray([BusanTestPacks.REGION_A])).is_usable())
	# Another file under the same name: one more lot.
	var changed: Dictionary = BusanTestPacks.standard_spec_a()
	(changed[BusanTestPacks.KEY_LOTS] as Array).append([110, 180, 8, 8, 0, 0])
	BusanTestPacks.write_bytes(path, BusanTestPacks.pack_bytes(changed))
	var mismatch: BusanRegionSet = BusanRegionSet.open(BusanMapIndex.load_directory(SCRATCH), PackedStringArray([BusanTestPacks.REGION_A]))
	assert_false(mismatch.is_usable())
	assert_contains(mismatch.error, "sha256 mismatch")
	assert_eq(mismatch.packs.size(), 0, "nothing of a refused set is left")
	# The right hash of a file that says something else than the index.
	var row: Dictionary = BusanTestPacks.index_row(SCRATCH, changed, true)
	row["cell_max"] = [4, 4]
	BusanTestPacks.write_index(SCRATCH, [row])
	assert_contains(BusanRegionSet.open(BusanMapIndex.load_directory(SCRATCH), PackedStringArray([BusanTestPacks.REGION_A])).error, "do not say the same")
	# The right hash of a file that is no pack.
	BusanTestPacks.write_bytes(path, PackedByteArray([1, 2, 3]))
	BusanTestPacks.write_index(SCRATCH, [BusanTestPacks.index_row(SCRATCH, spec_a, true)])
	assert_contains(BusanRegionSet.open(BusanMapIndex.load_directory(SCRATCH), PackedStringArray([BusanTestPacks.REGION_A])).error, "truncated")
	DirAccess.remove_absolute(path)
	assert_contains(BusanRegionSet.open(BusanMapIndex.load_directory(SCRATCH), PackedStringArray([BusanTestPacks.REGION_A])).error, "missing")


func test_packs_that_overlap_are_refused_even_when_the_index_hides_it() -> void:
	var spec_a: Dictionary = BusanTestPacks.standard_spec_a()
	var over: Dictionary = BusanTestPacks.standard_spec_b()
	over[BusanTestPacks.KEY_CELL_MIN] = Vector2i(4, 2)
	over[BusanTestPacks.KEY_BUILDINGS] = []
	over[BusanTestPacks.KEY_LOTS] = []
	assert_eq(BusanTestPacks.write_world(SCRATCH, [spec_a, over], PackedStringArray([BusanTestPacks.REGION_A])), OK)
	assert_contains(BusanMapIndex.load_directory(SCRATCH).error, "overlap", "the index itself refuses overlapping regions")


func test_the_shipped_packs_are_read_when_they_are_there() -> void:
	var index: BusanMapIndex = BusanMapIndex.load_directory(SHIPPED)
	if not FileAccess.file_exists(SHIPPED.path_join(BusanMapIndex.FILE_NAME)):
		print("[busan] SKIPPED: no shipped region index at %s" % SHIPPED)
		return
	assert_eq(index.error, "", "the shipped index is usable")
	assert_eq(index.map_id, BusanMapSettings.MAP_ID_BUSAN)
	assert_true(index.default_ids().size() > 0, "it names a default region")
	var ids: PackedStringArray = []
	for row: Dictionary in index.regions:
		ids.append(str(row[BusanMapIndex.KEY_ID]))
	var started: int = Time.get_ticks_usec()
	var regions: BusanRegionSet = BusanRegionSet.open(index, ids)
	assert_eq(regions.error, "", "every shipped pack follows the format and has the sha256 of the index")
	print("[busan] shipped packs: %d region(s) read in %.1f ms" % [regions.size(), float(Time.get_ticks_usec() - started) / 1000.0])
	for pack: BusanMapPack in regions.packs:
		print("[busan]   %s v%d: cells %s..%s, margin %d, %d real buildings, %d lots, %d spawns" % [pack.region_id, pack.content_version, str(pack.cell_min), str(pack.cell_max), pack.margin_cells, pack.building_count, pack.lot_count, pack.spawns.size()])
