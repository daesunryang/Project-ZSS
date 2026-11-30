class_name ClientTerrain
extends RefCounted
## The land of the generated map as this client works it out (F-34, docs/09
## §15.3.2): rivers, bridges, trees, ground kinds and streets. Nothing of the
## land itself is sent: the server sends what decides it (the join fragment
## of TerrainNetModule) and the client runs the same pure generator
## (ProceduralMapGenerator) with its own shipped ProceduralMapSettings.
## Never authoritative and never sent back: what is drawn from it is
## cosmetic, the server alone decides where anybody can walk.
##
## Fragment (ProceduralMapService.describe_for_clients(), the legacy cells
## as a plain list):
##   {world_seed: String, a whole number 1..ProceduralMapSettings.MAX_WORLD_SEED
##      written the way str() writes it,
##    generator_version: int >= 1,
##    legacy_cells: [cell id, ...] (WorldCellGrid.id_of), no id twice, at
##      most MAX_LEGACY_CELLS,
##    world_half_extent_m: finite number > 0,
##    grid_module_m: finite number > 0,
##    fingerprint: String of FINGERPRINT_LENGTH hex digits,
##    map_id: one of BusanMapSettings.MAP_IDS,
##    regions: [] for the procedural map; for the Busan map 1 ..
##      BusanMapSettings.MAX_REGIONS rows [region id, content version (int
##      >= 1), sha256 (64 lower-case hex digits)], no id twice}
## busan-phase0: a Busan world is worked out from this client's OWN region
## packs (BusanMapSettings.packs_path), and only when every listed region
## is there with the same content version and the same sha256 (the file is
## hashed again when it is opened). Otherwise the terrain stays unknown
## (REASON_MAP_PACK_MISMATCH) and a warning is logged.
## An EMPTY fragment means the server has no generated map: the terrain is
## unknown and that is no error. Anything else is refused.
##
## Two fragments make the terrain: this one and the map layout
## (ClientWorldMap, the fragment of WorldCellNetModule) which gives the cell
## size and the map rectangle. Both come in the same join snapshot; the
## layout is applied first because its module is registered first, but
## nothing here depends on that order:
##   - a description that arrives while the layout is unknown waits for it;
##   - when the layout changes, the terrain is worked out again from the
##     description that is kept (unless it is still the layout the terrain
##     was worked out for).
## The terrain is KNOWN only when the client's generator gives the same
## layout_fingerprint() as the server's. With other settings or another
## build the texts differ: the terrain stays unknown, a warning is logged
## and nothing is drawn (a map that may be wrong is never drawn).

signal changed

const KEY_WORLD_SEED: String = ProceduralMapService.KEY_WORLD_SEED
const KEY_GENERATOR_VERSION: String = ProceduralMapService.KEY_GENERATOR_VERSION
const KEY_LEGACY_CELLS: String = ProceduralMapService.KEY_LEGACY_CELLS
const KEY_HALF_EXTENT: String = "world_half_extent_m"
const KEY_MODULE: String = "grid_module_m"
const KEY_FINGERPRINT: String = "fingerprint"
## The cells that keep the plan of generator version 2 (F-35).
const KEY_LEGACY_CELLS_2: String = ProceduralMapService.KEY_LEGACY_CELLS_2
## busan-phase0: the kind of map and the region packs of a Busan world.
const KEY_MAP_ID: String = ProceduralMapService.KEY_MAP_ID
const KEY_REGIONS: String = ProceduralMapService.KEY_REGIONS
const FRAGMENT_KEY_COUNT: int = 9
## A row of `regions`: [id, content version, sha256].
const REGION_ROW_SIZE: int = 3
const LEGACY_LISTS: Dictionary[String, int] = {KEY_LEGACY_CELLS: ProceduralMapGenerator.FIRST_VERSION, KEY_LEGACY_CELLS_2: ProceduralMapGenerator.FIRST_TERRAIN_VERSION}
## MAX_WORLD_SEED has 16 digits.
const MAX_SEED_TEXT_LENGTH: int = 16
## A SHA-256 as hex text.
const FINGERPRINT_LENGTH: int = 64
## A client refuses a description with more legacy cells than this, and
## works out no terrain for a map with more cells than MAX_MAP_CELLS or
## with more tiles along a cell than MAX_TILES_PER_CELL (the generator
## keeps one byte per tile of a river cell and walks the whole map once).
const MAX_LEGACY_CELLS: int = 262144
const MAX_MAP_CELLS: int = 262144
const MAX_TILES_PER_CELL: int = 256

## Why the terrain is unknown ("" when it is known). Refused fragments:
const REASON_BAD_FRAGMENT: String = "bad_terrain_fragment"
const REASON_BAD_SEED: String = "bad_world_seed"
const REASON_BAD_VERSION: String = "bad_generator_version"
const REASON_BAD_LEGACY_CELLS: String = "bad_legacy_cells"
const REASON_BAD_SIZE: String = "bad_world_size"
const REASON_BAD_FINGERPRINT: String = "bad_fingerprint"
const REASON_BAD_MAP: String = "bad_map_id"
const REASON_BAD_REGIONS: String = "bad_regions"
## No error:
const REASON_NO_GENERATED_MAP: String = "no_generated_map"
const REASON_WAITING_FOR_MAP: String = "waiting_for_map_layout"
## A usable description this client cannot draw (logged as a warning):
const REASON_NO_SETTINGS: String = "no_procedural_map_settings"
const REASON_VERSION_MISMATCH: String = "generator_version_mismatch"
const REASON_MAP_TOO_LARGE: String = "map_too_large"
const REASON_BAD_TILE_SIZE: String = "bad_tile_size"
const REASON_TOO_MANY_LEGACY_CELLS: String = "too_many_legacy_cells"
const REASON_GENERATOR_UNUSABLE: String = "generator_unusable"
const REASON_FINGERPRINT_MISMATCH: String = "fingerprint_mismatch"
## busan-phase0: this client has no region index, or a region pack the
## server names is missing here or is another file.
const REASON_NO_MAP_PACKS: String = "no_map_packs"
const REASON_MAP_PACK_MISMATCH: String = "map_pack_mismatch"

## Diagnostics: counts every change of the terrain (known or not).
var revision: int = 0
## Diagnostics: usable descriptions this client could not draw.
var unusable_description_count: int = 0
## Diagnostics: generators built (each walks the towns, roads and rivers of
## the whole map once).
var generator_build_count: int = 0

var _settings: ProceduralMapSettings = null
var _settings_given: bool = false
## The Busan map settings of this client (null = the shipped ones, loaded
## when a Busan world is first described).
var _busan: BusanMapSettings = null
var _map: ClientWorldMap = null
## The last usable description ({} = none).
var _description: Dictionary = {}
var _generator: ProceduralMapGenerator = null
var _module_m: float = 0.0
var _reason: String = REASON_NO_GENERATED_MAP
## The map layout the terrain was last worked out for.
var _built_layout: String = ""


## `settings`: the generator settings of this client; null = the shipped
## ones (ProceduralMapSettings.load_or_null()), loaded when first needed.
## `busan_settings`: the Busan map settings of this client (where its
## region packs are); null = the shipped ones.
func _init(settings: ProceduralMapSettings = null, busan_settings: BusanMapSettings = null) -> void:
	_settings = settings
	_settings_given = settings != null
	_busan = busan_settings


## True when this client works out the same land as the server.
func is_known() -> bool:
	return _generator != null


## The client's own generator (null while the terrain is unknown).
func generator() -> ProceduralMapGenerator:
	return _generator


## The land of one world cell, or null while the terrain is unknown.
func terrain_of(cell: Vector2i) -> ProceduralCellTerrain:
	return _generator.terrain_of(cell) if _generator != null else null


## Edge of one tile, metres (0 while the terrain is unknown).
func grid_module_m() -> float:
	return _module_m if _generator != null else 0.0


## "" while the terrain is known, otherwise why it is not (REASON_*).
func reason() -> String:
	return _reason


## The layout fingerprint of the client's generator ("" while unknown).
func fingerprint() -> String:
	return _generator.layout_fingerprint() if _generator != null else ""


## Server: `description` (ProceduralMapService.describe_for_clients()) as a
## join fragment: the same values, the legacy cells as a plain list.
static func describe(description: Dictionary) -> Dictionary:
	if description.is_empty():
		return {}
	var fragment: Dictionary = description.duplicate()
	for key: String in LEGACY_LISTS:
		var legacy: Variant = description.get(key, null)
		if typeof(legacy) == TYPE_PACKED_STRING_ARRAY:
			fragment[key] = Array(legacy as PackedStringArray)
	return fragment


## "" when `fragment` is a usable description, otherwise a reason code. An
## empty fragment is no description at all (apply() treats it apart).
static func fragment_error(fragment: Variant) -> String:
	if typeof(fragment) != TYPE_DICTIONARY:
		return REASON_BAD_FRAGMENT
	var data: Dictionary = fragment
	if data.size() != FRAGMENT_KEY_COUNT:
		return REASON_BAD_FRAGMENT
	if seed_of(data.get(KEY_WORLD_SEED, null)) < 1:
		return REASON_BAD_SEED
	var version: Variant = data.get(KEY_GENERATOR_VERSION, null)
	if typeof(version) != TYPE_INT or int(version) < ProceduralMapGenerator.FIRST_VERSION:
		return REASON_BAD_VERSION
	for key: String in [KEY_HALF_EXTENT, KEY_MODULE]:
		var size: Variant = data.get(key, null)
		if (typeof(size) != TYPE_FLOAT and typeof(size) != TYPE_INT) or not is_finite(float(size)) or float(size) <= 0.0:
			return REASON_BAD_SIZE
	var text: Variant = data.get(KEY_FINGERPRINT, null)
	if typeof(text) != TYPE_STRING or (text as String).length() != FINGERPRINT_LENGTH or not (text as String).is_valid_hex_number():
		return REASON_BAD_FINGERPRINT
	var map_id: Variant = data.get(KEY_MAP_ID, null)
	if typeof(map_id) != TYPE_STRING or not BusanMapSettings.is_map_id(map_id as String):
		return REASON_BAD_MAP
	var regions: Variant = data.get(KEY_REGIONS, null)
	if typeof(regions) != TYPE_ARRAY or (regions as Array).size() > BusanMapSettings.MAX_REGIONS or ((regions as Array).is_empty() != (str(map_id) != BusanMapSettings.MAP_ID_BUSAN)):
		return REASON_BAD_REGIONS
	var region_ids: Dictionary[String, bool] = {}
	for row: Variant in (regions as Array):
		if typeof(row) != TYPE_ARRAY or (row as Array).size() != REGION_ROW_SIZE:
			return REASON_BAD_REGIONS
		var region_id: Variant = (row as Array)[0]
		var content_version: Variant = (row as Array)[1]
		var sha256: Variant = (row as Array)[2]
		if typeof(region_id) != TYPE_STRING or not BusanMapIndex.is_region_id(region_id as String) or region_ids.has(region_id as String) or typeof(content_version) != TYPE_INT or int(content_version) < 1 or typeof(sha256) != TYPE_STRING or not BusanMapIndex.is_sha256(sha256 as String):
			return REASON_BAD_REGIONS
		region_ids[region_id as String] = true
	var seen: Dictionary[Vector2i, bool] = {}
	for key: String in LEGACY_LISTS:
		var legacy: Variant = data.get(key, null)
		if typeof(legacy) != TYPE_ARRAY or (legacy as Array).size() + seen.size() > MAX_LEGACY_CELLS:
			return REASON_BAD_LEGACY_CELLS
		for cell_id: Variant in (legacy as Array):
			var cell: Variant = WorldCellGrid.parse_id(cell_id as String) if typeof(cell_id) == TYPE_STRING else null
			if cell == null or seen.has(cell as Vector2i):
				return REASON_BAD_LEGACY_CELLS
			seen[cell as Vector2i] = true
	return ""


## The seed a fragment's seed text stands for, or 0 when it is no whole
## number 1..MAX_WORLD_SEED written the way str() writes it.
static func seed_of(text: Variant) -> int:
	if typeof(text) != TYPE_STRING:
		return 0
	var digits: String = text
	if digits.is_empty() or digits.length() > MAX_SEED_TEXT_LENGTH or not digits.is_valid_int():
		return 0
	var value: int = digits.to_int()
	if value < 1 or value > ProceduralMapSettings.MAX_WORLD_SEED or str(value) != digits:
		return 0
	return value


## The map layout this terrain is combined with (see the header). Called by
## TerrainNetModule before a fragment is applied; calling it again with the
## same object does nothing.
func bind_map(map: ClientWorldMap) -> void:
	if map == _map:
		return
	if _map != null and _map.changed.is_connected(_on_map_changed):
		_map.changed.disconnect(_on_map_changed)
	_map = map
	if _map != null:
		_map.changed.connect(_on_map_changed)
	_on_map_changed()


## Takes the description of a join fragment. Returns "" or the reason the
## fragment was refused. An empty fragment (no generated map) and a refused
## one both leave the terrain unknown; a usable one makes it known when the
## client works out the same map (reason() says why not otherwise).
func apply(fragment: Dictionary) -> String:
	if fragment.is_empty():
		_description = {}
		_set_unknown(REASON_NO_GENERATED_MAP)
		return ""
	var error: String = fragment_error(fragment)
	if not error.is_empty():
		_description = {}
		_set_unknown(error)
		return error
	if _generator != null and fragment == _description and _layout_key() == _built_layout:
		return ""
	_description = fragment.duplicate(true)
	_build()
	return ""


## Forgets everything (the terrain is unknown again).
func clear() -> void:
	_description = {}
	_set_unknown(REASON_NO_GENERATED_MAP)


func _on_map_changed() -> void:
	if _description.is_empty():
		return
	if _generator != null and _layout_key() == _built_layout:
		return
	_build()


## Text of the map layout the terrain depends on ("" while it is unknown).
func _layout_key() -> String:
	if _map == null or not _map.is_known():
		return ""
	return "%s|%s|%s" % [str(_map.cell_size_m), str(_map.bounds_min), str(_map.bounds_max)]


## Works the terrain out from the kept description and the map layout.
func _build() -> void:
	var layout: String = _layout_key()
	if layout.is_empty():
		_set_unknown(REASON_WAITING_FOR_MAP)
		return
	_built_layout = layout
	if int(_description[KEY_GENERATOR_VERSION]) != ProceduralMapGenerator.GENERATOR_VERSION:
		_refuse(REASON_VERSION_MISMATCH)
		return
	if not _settings_given and _settings == null:
		_settings = ProceduralMapSettings.load_or_null()
	if _settings == null:
		_refuse(REASON_NO_SETTINGS)
		return
	var module_m: float = float(_description[KEY_MODULE])
	if _map.cell_size_m / module_m > float(MAX_TILES_PER_CELL):
		_refuse(REASON_BAD_TILE_SIZE)
		return
	var cell_count: int = _map.grid.cell_count()
	if cell_count > MAX_MAP_CELLS:
		_refuse(REASON_MAP_TOO_LARGE)
		return
	if (_description[KEY_LEGACY_CELLS] as Array).size() + (_description[KEY_LEGACY_CELLS_2] as Array).size() > cell_count:
		_refuse(REASON_TOO_MANY_LEGACY_CELLS)
		return
	var legacy: Dictionary = {}
	for key: String in LEGACY_LISTS:
		for cell_id: String in (_description[key] as Array):
			legacy[WorldCellGrid.parse_id(cell_id) as Vector2i] = LEGACY_LISTS[key]
	var maker: ProceduralMapGenerator = null
	if str(_description[KEY_MAP_ID]) == BusanMapSettings.MAP_ID_BUSAN:
		var regions: BusanRegionSet = _open_regions()
		if regions == null:
			return
		maker = BusanMapGenerator.new(_settings, _busan, regions, seed_of(_description[KEY_WORLD_SEED]), _map.cell_size_m, _map.bounds_min, _map.bounds_max, float(_description[KEY_HALF_EXTENT]), module_m)
	else:
		maker = ProceduralMapGenerator.new(_settings, seed_of(_description[KEY_WORLD_SEED]), _map.cell_size_m, _map.bounds_min, _map.bounds_max, float(_description[KEY_HALF_EXTENT]), module_m, legacy)
	generator_build_count += 1
	if not maker.is_usable():
		_refuse(REASON_GENERATOR_UNUSABLE)
		return
	if maker.layout_fingerprint() != str(_description[KEY_FINGERPRINT]):
		_refuse(REASON_FINGERPRINT_MISMATCH)
		return
	_generator = maker
	_module_m = module_m
	_reason = ""
	revision += 1
	changed.emit()


## busan-phase0: this client's own packs of the regions the server names,
## in the server's order, or null (refused, see the header) when one of
## them is missing here or is not the same file.
func _open_regions() -> BusanRegionSet:
	if _busan == null:
		_busan = BusanMapSettings.load_or_default()
	var index: BusanMapIndex = BusanMapIndex.load_directory(_busan.packs_path)
	if not index.is_usable():
		_refuse(REASON_NO_MAP_PACKS)
		return null
	var ids: PackedStringArray = []
	for row: Array in (_description[KEY_REGIONS] as Array):
		var known: Dictionary = index.region(str(row[0]))
		if known.is_empty() or int(known[BusanMapIndex.KEY_CONTENT_VERSION]) != int(row[1]) or str(known[BusanMapIndex.KEY_SHA256]) != str(row[2]):
			_refuse(REASON_MAP_PACK_MISMATCH)
			return null
		ids.append(str(row[0]))
	var regions: BusanRegionSet = BusanRegionSet.open(index, ids, _busan.tile_cache_cells)
	if not regions.is_usable():
		_refuse(REASON_MAP_PACK_MISMATCH)
		return null
	return regions


## A usable description this client cannot draw: unknown, and a warning.
func _refuse(why: String) -> void:
	unusable_description_count += 1
	GameLogger.warning("net", "the generated map of the server cannot be worked out here; no terrain is drawn", {"reason": why, "server_generator_version": int(_description[KEY_GENERATOR_VERSION]), "client_generator_version": ProceduralMapGenerator.GENERATOR_VERSION, "operation": "client_terrain_build"})
	_set_unknown(why)


func _set_unknown(why: String) -> void:
	var was_known: bool = _generator != null
	var was: String = _reason
	_generator = null
	_module_m = 0.0
	_reason = why
	if was_known or was != why:
		revision += 1
		changed.emit()
