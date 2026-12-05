class_name VisionSettings
extends Resource
## What the local player sees (docs/11 §2.22). Client-only presentation tuning;
## the server never reads it. Every default is provisional (docs/15).

const SETTINGS_PATH: String = "res://data/tuning/vision_settings.tres"

@export var enabled: bool = true
@export_group("Line of sight")
## How far a straight line of sight reaches (metres).
@export_range(4.0, 60.0, 1.0) var sight_radius_m: float = 30.0
## Everything within this angle to either side of where the camera looks is in view (degrees).
@export_range(10.0, 180.0, 1.0) var view_half_angle_deg: float = 80.0
## Whichever way the camera looks, this near is always in view (metres).
@export_range(0.0, 20.0, 0.5) var behind_radius_m: float = 3.0
## The local player's eyes above the feet (metres).
@export_range(0.5, 2.5, 0.05) var eye_height_m: float = 1.6
## Directions the sight ring is divided into.
@export_range(90, 2880, 1) var angle_bins: int = 720
## The view is narrowed again when the camera has turned this far (degrees).
@export_range(0.5, 45.0, 0.5) var yaw_step_deg: float = 4.0
@export_group("Darkening")
## Brightness of a room seen before and not in view now.
@export_range(0.0, 1.0, 0.01) var remembered_brightness: float = 0.28
## Brightness of the inside of a building never seen.
@export_range(0.0, 1.0, 0.01) var unseen_brightness: float = 0.08
## Brightness of the open air out of view while the player is inside a building.
@export_range(0.0, 1.0, 0.01) var outdoor_unseen_brightness: float = 0.45
## Side of the square of tiles the screen knows about (one texel a tile).
@export_range(64, 256, 1) var window_tiles: int = 96
## A building's ground floor ends this high above its floor (metres): roofs and storeys above stay lit from outside.
@export_range(1.0, 6.0, 0.05) var ceiling_height_m: float = 2.55
@export_group("Inside a building")
## Walls on the camera's side of the player are cut down to this height (metres).
@export_range(0.2, 3.0, 0.05) var cut_height_m: float = 1.0
## The cut starts this far on the camera's side of the player (metres).
@export_range(-2.0, 4.0, 0.05) var cut_start_m: float = 0.4
@export_group("Camera")
## While the player is outside, the camera stays this far (metres) out of buildings.
@export_range(0.0, 2.0, 0.05) var camera_wall_margin_m: float = 0.35
## The camera never comes nearer to the player than this (metres).
@export_range(0.1, 3.0, 0.05) var camera_min_distance_m: float = 0.8
## How fast the camera moves back out once the building is no longer in the way (metres a second).
@export_range(0.5, 60.0, 0.5) var camera_release_mps: float = 12.0


static func load_or_default() -> VisionSettings:
	if ResourceLoader.exists(SETTINGS_PATH):
		var loaded: VisionSettings = load(SETTINGS_PATH) as VisionSettings
		if loaded != null and loaded.validate().is_empty():
			return loaded
		push_warning("VisionSettings: %s is missing or invalid; using defaults" % SETTINGS_PATH)
	return VisionSettings.new()


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	for value: float in [sight_radius_m, view_half_angle_deg, behind_radius_m, eye_height_m, yaw_step_deg, remembered_brightness, unseen_brightness, outdoor_unseen_brightness, ceiling_height_m, cut_height_m, cut_start_m, camera_wall_margin_m, camera_min_distance_m, camera_release_mps]:
		if not is_finite(value):
			errors.append("vision settings must be finite numbers")
			break
	if sight_radius_m < 1.0:
		errors.append("sight_radius_m must be >= 1")
	if view_half_angle_deg <= 0.0 or view_half_angle_deg > 180.0:
		errors.append("view_half_angle_deg must be in (0, 180]")
	if behind_radius_m < 0.0:
		errors.append("behind_radius_m must be >= 0")
	if angle_bins < 8:
		errors.append("angle_bins must be >= 8")
	if yaw_step_deg <= 0.0:
		errors.append("yaw_step_deg must be > 0")
	if window_tiles < 8:
		errors.append("window_tiles must be >= 8")
	if camera_release_mps <= 0.0 or camera_min_distance_m <= 0.0:
		errors.append("camera_release_mps and camera_min_distance_m must be > 0")
	return errors
