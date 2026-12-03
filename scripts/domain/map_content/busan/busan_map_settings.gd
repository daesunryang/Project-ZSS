class_name BusanMapSettings
extends Resource
## Tuning of the real Busan map (busan-phase0, notes/busan-phase0.md §3):
## whether a new world is made as Busan, which region packs it uses besides
## the default ones, how heights become blocked edges, how many trees stand
## on forest tiles, and which building archetypes a real building of each
## pack kind becomes. Everything is PROVISIONAL (user decisions pending,
## notes §2).
##
## A world remembers what it was made as (ProceduralMapService): changing
## `enabled` later never turns a procedural world into Busan or back.

const DEFAULT_PATH: String = "res://data/tuning/busan_map_settings.tres"
## The map ids a world can be made as (LaunchConfig `--map=`).
const MAP_ID_PROCEDURAL: String = "procedural"
const MAP_ID_BUSAN: String = "busan_namgu"
const MAP_IDS: PackedStringArray = [MAP_ID_PROCEDURAL, MAP_ID_BUSAN]
const DEFAULT_PACKS_PATH: String = "res://data/maps/busan"
const PERMILLE: int = 1000
const PER_10000_MAX: int = 10000
## A world uses at most this many regions (also what a client accepts).
const MAX_REGIONS: int = 64
## Pack BLDG kinds (notes §3.2).
const KIND_APARTMENT: int = 0
const KIND_HOUSE: int = 1
const KIND_VILLA: int = 2
const KIND_COMMERCIAL: int = 3
const KIND_SCHOOL: int = 4
const KIND_CHURCH: int = 5
const KIND_WAREHOUSE: int = 6
const KIND_OTHER: int = 7
const KIND_COUNT: int = 8

@export_group("Selection")
## True = a NEW world of a server started without `--map=` is the Busan
## map. False (shipped): the procedural map.
@export var enabled: bool = false
## Where index.json and the region packs are (FileAccess path).
@export var packs_path: String = DEFAULT_PACKS_PATH
## Regions used besides the `default: true` ones of the index (ids).
@export var extra_region_ids: PackedStringArray = []

@export_group("Heights (H1: shown only, they decide blocked edges)")
## Pack heights are multiplied by this (1000 = as surveyed).
@export_range(0, 4000) var height_scale_permille: int = 1000
## An edge between two tiles whose heights differ by at least this, one of
## them part of a building's levelled ground, cannot be crossed.
@export_range(1, 100000) var wall_step_cm: int = 100
## The same for two tiles of plain ground (no street, path or steps).
@export_range(1, 100000) var cliff_step_cm: int = 150

@export_group("Trees")
## Share of the forest tiles, and of the park and grass tiles, that hold a
## tree (per ten thousand).
@export_range(0, 6000) var forest_tree_per_10000: int = 1200
@export_range(0, 6000) var green_tree_per_10000: int = 200

@export_group("Lots")
## Free tiles between a generated building and the edge of its lot.
@export_range(1, 16) var lot_margin_tiles: int = 1

@export_group("Real buildings: archetypes by pack kind, first choice first")
@export var apartment_archetypes: PackedStringArray = ["apartment_block", "apartment_slab", "villa_row"]
@export var house_archetypes: PackedStringArray = ["wide_house", "bungalow", "duplex", "ranch_house", "starter_house", "narrow_house"]
@export var villa_archetypes: PackedStringArray = ["villa_block", "villa_row", "villa_pair"]
@export var commercial_archetypes: PackedStringArray = ["corner_store", "hardware_store", "pharmacy", "clinic"]
@export var school_archetypes: PackedStringArray = ["school"]
@export var church_archetypes: PackedStringArray = ["church"]
@export var warehouse_archetypes: PackedStringArray = ["storage_depot", "warehouse", "workshop"]
@export var other_archetypes: PackedStringArray = ["villa_block", "villa_row", "villa_pair"]
## Tried after the list of the kind, for a rectangle none of them fits.
@export var fallback_archetypes: PackedStringArray = ["villa_pair", "bungalow", "cottage", "starter_house", "garden_shed", "yard_shed"]

@export_group("Tall buildings: how far people get in (docs/15 §35 BSN-15..19, PROVISIONAL)")
## A real building with at least this many storeys is tall: it is either
## closed at the entrance or open only up to a few storeys
## (BusanBuildingAccess). User, 2026-11-30: "아파트 같은 경우는 2,3,4
## 층정도만 구현하고 나머지는 계단이 물건으로 막혀있는 식으로 하거나 아니면
## 입구부터 막혀있는 식으로 조절해".
@export_range(2, 255) var tall_building_levels_from: int = 5
## Share of the tall buildings whose entrance is blocked (per ten thousand).
@export_range(0, 10000) var entrance_blocked_per_10000: int = 2500
## A tall building that can be entered is open up to a number of storeys
## drawn from this range; above it the stairs are blocked by a pile.
@export_range(1, 255) var tall_open_levels_min: int = 2
@export_range(1, 255) var tall_open_levels_max: int = 4
## The structure an outer door of a closed building is placed as, and the
## pieces of the pile around blocked stairs (edge pieces that block and are
## no doors).
@export var blocked_door_definition_id: String = "dev_blocked_door"
@export var stair_pile_definition_id: String = "dev_furniture_pile"
## How many tiles by the outer wall are tried as the stair tile, after the
## corners, before a building goes without a pile.
@export_range(0, 256) var stair_tile_tries: int = 16

@export_group("Start (docs/15 §35 BSN-20, PROVISIONAL)")
## No first zombie of a cell stands nearer than this to where a new
## character starts (BusanMapGenerator.spawn_position), metres; 0 = no
## such rule. The same distance the development zombies of the generated
## map keep from its start (ZombieSettings.dev_spawn_min_radius_m), well
## beyond a zombie's sight (25 m) plus its wandering (8 m).
@export_range(0.0, 1000.0) var spawn_safe_radius_m: float = 40.0

@export_group("Storeys (shown only)")
## Building types that are low: a generated building of such a type has
## `low_levels_min..max` storeys, any other `tall_levels_min..max`.
@export var low_building_types: PackedStringArray = ["house", "shed", "garage", "cabin", "trailer", "workshop", "church"]
@export_range(1, 100) var low_levels_min: int = 1
@export_range(1, 100) var low_levels_max: int = 2
@export_range(1, 100) var tall_levels_min: int = 2
@export_range(1, 100) var tall_levels_max: int = 5

@export_group("Signs")
## Building types that get a shop sign (BusanMapGenerator.sign_of).
@export var sign_building_types: PackedStringArray = ["store", "clinic", "pharmacy", "supermarket", "gas_station", "garage", "workshop", "materials_warehouse", "hospital", "warehouse"]
## Share (percent) of the shops that belong to one of the invented chains.
@export_range(0, 100) var chain_sign_percent: int = 15

@export_group("Caches (cells)")
@export_range(8, 4096) var plan_cache_cells: int = 96
@export_range(8, 4096) var terrain_cache_cells: int = 96
@export_range(8, 4096) var tile_cache_cells: int = 128
@export_range(16, 100000) var building_cache_size: int = 512


## The archetype ids a real building of pack kind `kind` is made from.
func archetypes_of_kind(kind: int) -> PackedStringArray:
	match kind:
		KIND_APARTMENT:
			return apartment_archetypes
		KIND_HOUSE:
			return house_archetypes
		KIND_VILLA:
			return villa_archetypes
		KIND_COMMERCIAL:
			return commercial_archetypes
		KIND_SCHOOL:
			return school_archetypes
		KIND_CHURCH:
			return church_archetypes
		KIND_WAREHOUSE:
			return warehouse_archetypes
	return other_archetypes


## The numbers that decide what a client works out (the generator's layout
## fingerprint): a client with other numbers draws another map.
func geometry_numbers() -> Array:
	var kinds: Array = []
	for kind: int in range(KIND_COUNT):
		kinds.append(Array(archetypes_of_kind(kind)))
	return [height_scale_permille, wall_step_cm, cliff_step_cm, forest_tree_per_10000, green_tree_per_10000, lot_margin_tiles, kinds, Array(fallback_archetypes), access_numbers(), roundi(spawn_safe_radius_m * float(PERMILLE))]


## The numbers that decide how far people get into a building.
func access_numbers() -> Array:
	return [tall_building_levels_from, entrance_blocked_per_10000, tall_open_levels_min, tall_open_levels_max, blocked_door_definition_id, stair_pile_definition_id, stair_tile_tries]


static func is_map_id(map_id: String) -> bool:
	return MAP_IDS.has(map_id)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if packs_path.is_empty():
		errors.append("busan map packs_path must not be empty")
	if extra_region_ids.size() > MAX_REGIONS:
		errors.append("busan map: at most %d extra regions" % MAX_REGIONS)
	for region_id: String in extra_region_ids:
		if not BusanMapIndex.is_region_id(region_id):
			errors.append("busan map: '%s' is no region id" % region_id)
	if height_scale_permille < 0:
		errors.append("busan map height_scale_permille must be >= 0")
	if wall_step_cm < 1 or cliff_step_cm < 1:
		errors.append("busan map wall_step_cm and cliff_step_cm must be >= 1")
	if forest_tree_per_10000 < 0 or forest_tree_per_10000 > PER_10000_MAX or green_tree_per_10000 < 0 or green_tree_per_10000 > PER_10000_MAX:
		errors.append("busan map tree shares must be within [0, 10000]")
	if lot_margin_tiles < 1:
		errors.append("busan map lot_margin_tiles must be >= 1 (a generated building never touches the edge of its lot)")
	if low_levels_min < 1 or low_levels_max < low_levels_min or tall_levels_min < 1 or tall_levels_max < tall_levels_min:
		errors.append("busan map storeys must be 1 <= min <= max")
	if tall_building_levels_from < 2:
		errors.append("busan map tall_building_levels_from must be >= 2 (a building of one storey has no stairs to block)")
	if entrance_blocked_per_10000 < 0 or entrance_blocked_per_10000 > PER_10000_MAX:
		errors.append("busan map entrance_blocked_per_10000 must be within [0, 10000]")
	if tall_open_levels_min < 1 or tall_open_levels_max < tall_open_levels_min:
		errors.append("busan map tall open storeys must be 1 <= min <= max")
	if not is_finite(spawn_safe_radius_m) or spawn_safe_radius_m < 0.0:
		errors.append("busan map spawn_safe_radius_m must be finite and >= 0")
	if stair_tile_tries < 0:
		errors.append("busan map stair_tile_tries must be >= 0")
	for definition_id: String in [blocked_door_definition_id, stair_pile_definition_id]:
		if not ItemInstance.is_valid_definition_id(definition_id):
			errors.append("busan map: '%s' is no structure definition id" % definition_id)
	if chain_sign_percent < 0 or chain_sign_percent > 100:
		errors.append("busan map chain_sign_percent must be within [0, 100]")
	if plan_cache_cells < 1 or terrain_cache_cells < 1 or tile_cache_cells < 1 or building_cache_size < 1:
		errors.append("busan map caches must hold at least one entry")
	return errors


## Errors of the archetype lists against the archetypes of the generated
## map: every id must name an archetype with a plain rectangle. With
## `structures`: the blocked door and the stair pile must be blocking edge
## pieces of the catalog.
func validate_against(procedural: ProceduralMapSettings, structures: StructureCatalog = null) -> PackedStringArray:
	var errors: PackedStringArray = []
	if structures != null:
		# What closes a building or its stairs must stop people and stay shut.
		for definition_id: String in [blocked_door_definition_id, stair_pile_definition_id]:
			var blocker: StructureDefinition = structures.get_definition(definition_id)
			if blocker == null:
				errors.append("busan map: unknown structure definition %s" % definition_id)
			elif not blocker.is_edge() or not blocker.blocks_movement or blocker.is_door:
				errors.append("busan map: structure %s must be an edge piece that blocks and is no door" % definition_id)
	if procedural == null:
		errors.append("busan map: needs the procedural map settings (its building archetypes)")
		return errors
	var lists: Array[PackedStringArray] = [fallback_archetypes]
	for kind: int in range(KIND_COUNT):
		lists.append(archetypes_of_kind(kind))
	for ids: PackedStringArray in lists:
		for archetype_id: String in ids:
			var archetype: ProceduralBuildingArchetype = procedural.archetype_by_id(archetype_id)
			if archetype == null:
				errors.append("busan map: unknown archetype %s" % archetype_id)
			elif archetype.shape != ProceduralBuildingArchetype.Shape.RECTANGLE:
				errors.append("busan map: archetype %s has no plain rectangle" % archetype_id)
	if fallback_archetypes.is_empty():
		errors.append("busan map: fallback_archetypes must not be empty")
	return errors


static func load_or_default(path: String = DEFAULT_PATH) -> BusanMapSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is BusanMapSettings:
		return loaded as BusanMapSettings
	GameLogger.warning("config", "busan map settings missing, using defaults", {"path": path, "operation": "load_settings"})
	return BusanMapSettings.new()
