class_name TerrainPresentationSettings
extends Resource
## Looks of the client's placeholder terrain (F-34, docs/09 §15.3.2): how
## far around the local player rivers, bridges, trees, ground kinds and
## streets are drawn, how fast they are built, and their colours and sizes.
## Presentation only: nothing here changes where anybody can walk (the
## server decides that) and nothing here is sent.

const DEFAULT_PATH: String = "res://data/tuning/terrain_presentation_settings.tres"
const MAX_RADIUS_CELLS: int = 16
const MAX_YARD_PIECES_PER_CELL: int = 256
const MIN_TREE_SIDES: int = 3
const MAX_TREE_SIDES: int = 32

@export_group("Range")
## Terrain is drawn for the cells at most this many cells from the cell the
## local player is in (a square).
@export_range(0, 16) var radius_cells: int = 3
## A drawn cell is kept until it is this many cells beyond the radius, so
## walking along a cell border does not build and free the same cells.
@export_range(0, 16) var keep_margin_cells: int = 1
## Cells worked out and built per frame at most.
@export_range(1, 64) var cells_built_per_frame: int = 2

@export_group("Yards")
## Cosmetic lawn, paving, fence panels and props per nearby cell. Zero disables yards.
@export_range(0, 256) var yard_pieces_per_cell: int = 144

@export_group("Heights")
## Heights above the flat ground (y = 0), metres. The ground is an opaque
## plane, so everything lies a little above it, in this order.
@export_range(0.0, 1.0) var ground_tint_height_m: float = 0.02
@export_range(0.0, 1.0) var road_height_m: float = 0.04
@export_range(0.0, 1.0) var water_height_m: float = 0.06
@export_range(0.0, 2.0) var bridge_height_m: float = 0.14

@export_group("Colours")
@export var water_color: Color = Color(0.28, 0.36, 0.38, 1.0)
@export var bridge_color: Color = Color(0.46, 0.39, 0.33, 1.0)
@export var road_color: Color = Color(0.48, 0.45, 0.39, 1.0)
@export var forest_ground_color: Color = Color(0.35, 0.39, 0.30, 1.0)
@export var field_ground_color: Color = Color(0.47, 0.49, 0.37, 1.0)
@export var town_ground_color: Color = Color(0.43, 0.44, 0.40, 1.0)
@export var tree_trunk_color: Color = Color(0.29, 0.25, 0.21, 1.0)
@export var tree_crown_color: Color = Color(0.23, 0.30, 0.22, 1.0)

@export_group("Trees")
@export_range(0.01, 2.0) var tree_trunk_radius_m: float = 0.18
@export_range(0.1, 20.0) var tree_trunk_height_m: float = 2.2
## The crown is a cone; its base is this high above the ground.
@export_range(0.0, 20.0) var tree_crown_base_m: float = 1.5
@export_range(0.1, 10.0) var tree_crown_radius_m: float = 1.3
@export_range(0.1, 40.0) var tree_crown_height_m: float = 4.2
## Sides of the trunk and of the crown.
@export_range(3, 32) var tree_sides: int = 6
## Every tree is scaled by a factor between these two, chosen by its tile
## (the same tree always looks the same).
@export_range(0.1, 4.0) var tree_scale_min: float = 0.8
@export_range(0.1, 4.0) var tree_scale_max: float = 1.25
## Off by default: what tree shadows cost has not been measured.
@export var trees_cast_shadows: bool = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if radius_cells < 0 or radius_cells > MAX_RADIUS_CELLS or keep_margin_cells < 0 or keep_margin_cells > MAX_RADIUS_CELLS:
		errors.append("terrain radius_cells and keep_margin_cells must be within [0, %d]" % MAX_RADIUS_CELLS)
	if cells_built_per_frame < 1:
		errors.append("terrain cells_built_per_frame must be >= 1")
	if yard_pieces_per_cell < 0 or yard_pieces_per_cell > MAX_YARD_PIECES_PER_CELL:
		errors.append("terrain yard_pieces_per_cell must be within [0, %d]" % MAX_YARD_PIECES_PER_CELL)
	for height: float in [ground_tint_height_m, road_height_m, water_height_m, bridge_height_m]:
		if not is_finite(height) or height < 0.0:
			errors.append("terrain heights must be finite and >= 0")
			break
	if not (ground_tint_height_m < road_height_m and road_height_m < water_height_m and water_height_m < bridge_height_m):
		errors.append("terrain heights must rise: ground tint < road < water < bridge")
	for size: float in [tree_trunk_radius_m, tree_trunk_height_m, tree_crown_radius_m, tree_crown_height_m, tree_scale_min, tree_scale_max]:
		if not is_finite(size) or size <= 0.0:
			errors.append("terrain tree sizes and scales must be finite and > 0")
			break
	if not is_finite(tree_crown_base_m) or tree_crown_base_m < 0.0:
		errors.append("terrain tree_crown_base_m must be finite and >= 0")
	if tree_scale_min > tree_scale_max:
		errors.append("terrain tree_scale_min must not be above tree_scale_max")
	if tree_sides < MIN_TREE_SIDES or tree_sides > MAX_TREE_SIDES:
		errors.append("terrain tree_sides must be within [%d, %d]" % [MIN_TREE_SIDES, MAX_TREE_SIDES])
	return errors


## The settings at `path` when they are there and valid, otherwise the
## built-in defaults (logged).
static func load_or_default(path: String = DEFAULT_PATH) -> TerrainPresentationSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if not loaded is TerrainPresentationSettings:
		GameLogger.warning("config", "terrain presentation settings missing, using defaults", {"path": path, "operation": "load_settings"})
		return TerrainPresentationSettings.new()
	var errors: PackedStringArray = (loaded as TerrainPresentationSettings).validate()
	if not errors.is_empty():
		GameLogger.error("config", "invalid terrain presentation settings; using built-in defaults", {"path": path, "errors": "; ".join(errors), "operation": "load_settings"})
		return TerrainPresentationSettings.new()
	return loaded as TerrainPresentationSettings
