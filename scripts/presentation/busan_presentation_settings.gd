class_name BusanPresentationSettings
extends Resource
## Looks of the real Busan map on a client (busan-phase0, notes/busan-phase0.md
## "2026-12-03 화면"): the colours of its ground, how fine the ground mesh and
## its colour texture are, the boxes of steps and retaining walls, the cheap
## shells of the storeys above the one storey that can be entered, and the
## shop signs. Presentation only: nothing here changes where anybody can
## walk and nothing here is sent. Not used at all on the procedural map.
## Every number is PROVISIONAL (no art direction approved them).

const DEFAULT_PATH: String = "res://data/tuning/busan_presentation_settings.tres"
const MAX_PIXELS_PER_TILE: int = 8
const MAX_TREADS: int = 8
const MAX_SIGN_POOL: int = 64

@export_group("Ground")
## Pixels of the colour texture along one tile, in a cell people walk in
## and in a cell of the backdrop margin.
@export_range(1, 8) var ground_pixels_per_tile: int = 2
@export_range(1, 8) var backdrop_pixels_per_tile: int = 1
## The backdrop mesh has a vertex every this many tiles (the surveyed
## heights are 5 m apart, so 5 loses nothing). A walked cell has one per
## tile corner, because buildings level single tiles.
@export_range(1, 25) var backdrop_step_tiles: int = 5
## A pixel is brighter or darker than its tile's colour by at most this
## share (a hash of the pixel: the same on every client).
@export_range(0.0, 0.5) var color_variation: float = 0.06
@export var ground_color: Color = Color(0.62, 0.56, 0.43)
@export var road_major_color: Color = Color(0.52, 0.5, 0.46)
@export var road_minor_color: Color = Color(0.56, 0.54, 0.49)
@export var alley_color: Color = Color(0.61, 0.59, 0.54)
@export var footpath_color: Color = Color(0.76, 0.73, 0.66)
@export var steps_color: Color = Color(0.62, 0.61, 0.58)
@export var sand_color: Color = Color(0.78, 0.71, 0.53)
@export var paved_color: Color = Color(0.58, 0.56, 0.52)
@export var green_color: Color = Color(0.33, 0.46, 0.24)
@export var forest_color: Color = Color(0.2, 0.33, 0.17)
@export var water_bed_color: Color = Color(0.2, 0.3, 0.34)
## The levelled ground under a building.
@export var pad_color: Color = Color(0.66, 0.63, 0.57)
## Every colour of a backdrop cell is multiplied by this.
@export var backdrop_tint: Color = Color(0.92, 0.95, 0.98)

@export_group("Steps")
## Flat slabs per tile of steps, along the way the tile rises.
@export_range(1, 8) var step_treads_per_tile: int = 3
## A tile of steps that rises less than this gets no slabs (colour only).
@export_range(0.0, 2.0) var step_min_rise_m: float = 0.08
## How far a slab goes into the ground below its riser.
@export_range(0.0, 1.0) var step_sink_m: float = 0.05
@export var step_color: Color = Color(0.66, 0.65, 0.62)

@export_group("Retaining walls")
## A box stands beside an edge that is blocked by a step in the ground
## (BusanCellTerrain.wall_edge_keys), on the side that is not levelled,
## when that side is at least this much higher or lower.
@export_range(0.0, 5.0) var wall_min_rise_m: float = 0.25
@export_range(0.02, 1.0) var wall_thickness_m: float = 0.3
## Free space between the edge (where the building's own wall stands) and
## the box.
@export_range(0.0, 1.0) var wall_gap_m: float = 0.14
## How far the box goes into the ground at its foot.
@export_range(0.0, 2.0) var wall_sink_m: float = 0.2
## How far below the levelled ground the top of a box under it stays.
@export_range(0.0, 0.5) var wall_top_inset_m: float = 0.02
@export var wall_color: Color = Color(0.5, 0.49, 0.47)

@export_group("Storey shells")
## Height of one storey above the first, metres.
@export_range(1.0, 6.0) var storey_height_m: float = 2.8
## More storeys than this are not drawn.
@export_range(1, 100) var shell_max_levels: int = 40
## How far a shell stands out beyond the footprint.
@export_range(0.0, 1.0) var shell_outset_m: float = 0.1
## Width of one window bay, metres.
@export_range(0.5, 10.0) var shell_bay_m: float = 2.4
## The colour of the walls of the storeys above the first, by the cladding
## of the first storey (BuildingDecorLayout.FACADES: the model that covers
## its walls), so that a building is one colour from the ground to its
## roof. Multiplied by the tint that building's cladding has
## (BuildingDecorLayout.WALL_TINTS).
@export var shell_facade_colors: Dictionary[String, Color] = {"house_siding": Color(0.65, 0.56, 0.45), "villa_brick": Color(0.55, 0.42, 0.37), "apartment_panel": Color(0.57, 0.59, 0.59)}
## The same for a building without cladding: the colour of a plain wall
## piece (dev_wall).
@export var shell_plain_color: Color = Color(0.66, 0.59, 0.46)
## The glass of a window of the storeys above the first (BSN-27). A window
## is as large as a window of the first storey: its width and height, how
## high its sill is above the floor of its storey, how wide its frame is
## (also the bar down its middle).
@export var shell_window_color: Color = Color(0.34, 0.46, 0.54)
@export_range(0.2, 5.0) var shell_window_width_m: float = 0.95
@export_range(0.2, 5.0) var shell_window_height_m: float = 1.1
@export_range(0.0, 3.0) var shell_window_sill_m: float = 0.9
@export_range(0.0, 0.5) var shell_window_frame_m: float = 0.07
@export var shell_window_frame_color: Color = Color(0.8, 0.82, 0.8)
## This share of the windows has a drawn curtain of this colour.
@export_range(0.0, 1.0) var shell_curtain_share: float = 0.22
@export var shell_curtain_color: Color = Color(0.7, 0.68, 0.6)
@export var shell_roof_color: Color = Color(0.34, 0.34, 0.35)
## A building one of whose cells is at least this many cells from the
## player's cell is drawn from the ground up as one plain box (BSN-22): the
## server sends the structures of its first storey only within its interest
## radius (InterestSettings.interest_radius_cells, 2), the ground is drawn
## one cell farther.
@export_range(1, 16) var shell_far_from_cells: int = 3
## How far such a box goes into the ground.
@export_range(0.0, 2.0) var shell_far_sink_m: float = 0.3
## The box of a building is narrower than its neighbour's by a multiple of
## this (0 to SHELL_NUDGE_STEPS - 1 times, by its name), so that the walls
## of two buildings that touch are never in one plane (no flicker).
@export_range(0.0, 0.1) var shell_nudge_m: float = 0.012
## The shells are cut open around the line from the camera to the local
## player: tangent of the half angle of the hole (0 = never cut).
@export_range(0.0, 1.0) var shell_cutout_radius: float = 0.3
## Only a shell that hides the player is cut open (BSN-28): one whose box,
## grown by this much, the line from the camera to the player passes
## through.
@export_range(0.0, 5.0) var shell_cutout_margin_m: float = 0.4

@export_group("Shop windows")
## A building with a sign gets a shop window on each side of its door
## (BSN-29): boxes on the wall, nothing can be seen through them. A window
## is at most this many tiles wide (0 = no shop windows).
@export_range(0, 8) var shop_window_max_tiles: int = 3
## Its lower edge above the ground of the building, and its height.
@export_range(0.0, 2.0) var shop_window_sill_m: float = 0.55
@export_range(0.2, 2.5) var shop_window_height_m: float = 1.5
## Free wall at each end of a window.
@export_range(0.0, 0.45) var shop_window_margin_m: float = 0.18
## Width of the frame, also between the panes (one pane a tile).
@export_range(0.01, 0.4) var shop_window_frame_m: float = 0.08
## How far the back of the frame is from the edge the wall stands on, and
## how thick the frame is; the panes stand out a little more.
@export_range(0.0, 0.5) var shop_window_wall_offset_m: float = 0.085
@export_range(0.01, 0.3) var shop_window_depth_m: float = 0.05
@export_range(0.0, 0.1) var shop_window_pane_out_m: float = 0.012
@export var shop_window_frame_color: Color = Color(0.8, 0.82, 0.8)
@export var shop_window_glass_color: Color = Color(0.38, 0.5, 0.57)

@export_group("Far ground")
## Beyond the cells that are drawn, the ground goes on as one coarse mesh
## (BSN-30): a vertex per cell corner at the surveyed height, this many
## cells from the player's cell each way (0 = none).
@export_range(0, 40) var far_ground_radius_cells: int = 12
## How far it lies under the surveyed height.
@export_range(0.0, 5.0) var far_ground_sink_m: float = 0.3
@export var far_ground_color: Color = Color(0.5, 0.47, 0.38)
## Where no pack has heights (the sea, land that was not baked).
@export var far_unknown_color: Color = Color(0.3, 0.37, 0.41)
## The far ground is made again at most this often, seconds.
@export_range(0.0, 10.0) var far_ground_refresh_sec: float = 0.5

@export_group("Signs")
## Label3D nodes of all signs together: only the nearest signs have text.
@export_range(0, 64) var sign_pool_size: int = 14
## A sign farther than this from the local player has no text.
@export_range(1.0, 200.0) var sign_text_distance_m: float = 34.0
## The middle of a sign board above the ground of its building.
@export_range(0.5, 10.0) var sign_height_m: float = 2.95
@export_range(0.1, 3.0) var sign_board_height_m: float = 0.62
@export_range(0.01, 1.0) var sign_board_thickness_m: float = 0.1
## Board width: a margin and this much per letter, within the two limits.
@export_range(0.05, 2.0) var sign_letter_width_m: float = 0.36
@export_range(0.0, 2.0) var sign_margin_m: float = 0.5
@export_range(0.2, 10.0) var sign_min_width_m: float = 1.4
@export_range(0.2, 20.0) var sign_max_width_m: float = 4.2
## How far the board's back is from the edge the door stands on.
@export_range(0.0, 1.0) var sign_wall_offset_m: float = 0.16
@export var sign_board_colors: PackedColorArray = [Color(0.78, 0.2, 0.17), Color(0.15, 0.36, 0.62), Color(0.16, 0.45, 0.3), Color(0.86, 0.66, 0.16), Color(0.24, 0.24, 0.27), Color(0.85, 0.84, 0.8)]
@export var sign_text_color: Color = Color(0.98, 0.97, 0.93)
@export var sign_text_outline_color: Color = Color(0.08, 0.08, 0.09)
## On a board brighter than this (luminance) the two colours of the text
## change places: dark letters on a yellow or white board.
@export_range(0.0, 1.0) var sign_bright_board_luminance: float = 0.5
@export_range(8, 256) var sign_font_size: int = 72
@export_range(0.0005, 0.05) var sign_pixel_size: float = 0.0044
@export_range(0, 32) var sign_outline_size: int = 10


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if ground_pixels_per_tile < 1 or ground_pixels_per_tile > MAX_PIXELS_PER_TILE or backdrop_pixels_per_tile < 1 or backdrop_pixels_per_tile > MAX_PIXELS_PER_TILE:
		errors.append("busan ground pixels per tile must be within [1, %d]" % MAX_PIXELS_PER_TILE)
	if backdrop_step_tiles < 1:
		errors.append("busan backdrop_step_tiles must be >= 1")
	if step_treads_per_tile < 1 or step_treads_per_tile > MAX_TREADS:
		errors.append("busan step_treads_per_tile must be within [1, %d]" % MAX_TREADS)
	for size: float in [color_variation, step_min_rise_m, step_sink_m, wall_min_rise_m, wall_gap_m, wall_sink_m, wall_top_inset_m, shell_outset_m, shell_far_sink_m, shell_nudge_m, shell_cutout_radius, shell_cutout_margin_m, shell_window_sill_m, shell_window_frame_m, shell_curtain_share, shop_window_sill_m, shop_window_margin_m, shop_window_wall_offset_m, shop_window_pane_out_m, far_ground_sink_m, far_ground_refresh_sec, sign_margin_m, sign_wall_offset_m]:
		if not is_finite(size) or size < 0.0:
			errors.append("busan presentation sizes must be finite and >= 0")
			break
	for size: float in [wall_thickness_m, storey_height_m, shell_bay_m, shell_window_width_m, shell_window_height_m, shop_window_height_m, shop_window_frame_m, shop_window_depth_m, sign_text_distance_m, sign_height_m, sign_board_height_m, sign_board_thickness_m, sign_letter_width_m, sign_min_width_m, sign_max_width_m, sign_pixel_size]:
		if not is_finite(size) or size <= 0.0:
			errors.append("busan presentation sizes must be finite and > 0")
			break
	if sign_min_width_m > sign_max_width_m:
		errors.append("busan sign_min_width_m must not be above sign_max_width_m")
	if shell_max_levels < 1:
		errors.append("busan shell_max_levels must be >= 1")
	if shop_window_max_tiles < 0 or far_ground_radius_cells < 0:
		errors.append("busan shop_window_max_tiles and far_ground_radius_cells must be >= 0")
	if shell_far_from_cells < 1:
		errors.append("busan shell_far_from_cells must be >= 1")
	if sign_board_colors.is_empty():
		errors.append("busan sign_board_colors must not be empty")
	if sign_pool_size < 0 or sign_pool_size > MAX_SIGN_POOL:
		errors.append("busan sign_pool_size must be within [0, %d]" % MAX_SIGN_POOL)
	return errors


## The colour of the walls of a building's upper storeys: `profile` is what
## BuildingDecorLayout.profile_of says of it.
func shell_color_of(profile: String, building_id: String) -> Color:
	var facade: String = BuildingDecorLayout.FACADES.get(profile, "")
	if not shell_facade_colors.has(facade):
		return shell_plain_color
	var tints: Array[Color] = BuildingDecorLayout.WALL_TINTS
	return shell_facade_colors[facade] * tints[(building_id.hash() >> 3) % tints.size()]


## The settings at `path` when they are there and valid, otherwise the
## built-in defaults (logged).
static func load_or_default(path: String = DEFAULT_PATH) -> BusanPresentationSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if not loaded is BusanPresentationSettings:
		GameLogger.warning("config", "busan presentation settings missing, using defaults", {"path": path, "operation": "load_settings"})
		return BusanPresentationSettings.new()
	var errors: PackedStringArray = (loaded as BusanPresentationSettings).validate()
	if not errors.is_empty():
		GameLogger.error("config", "invalid busan presentation settings; using built-in defaults", {"path": path, "errors": "; ".join(errors), "operation": "load_settings"})
		return BusanPresentationSettings.new()
	return loaded as BusanPresentationSettings
