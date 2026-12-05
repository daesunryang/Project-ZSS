class_name SettingsMenuSettings
extends Resource
## Ranges, choices, defaults and looks of the settings screen (docs/11 §22,
## user request 2026-12-05 "설정기능도 만들어주고"). Client only: the server
## never loads it. Every value is PROVISIONAL (docs/15 §37).
##
## What a player chose is kept in UserSettings (user://settings.cfg), never
## here: this resource only says what may be chosen and what the defaults are.
## The defaults of the mouse sensitivity, the camera distance and the keys come
## from CameraSettings and ClientPresentationSettings, so the game plays as
## before until the player changes something.

const DEFAULT_PATH: String = "res://data/tuning/settings_menu_settings.tres"

## Where the player's settings are kept on this machine.
@export var settings_path: String = "user://settings.cfg"
## Opens and closes the screen. Fixed (not in the key list); while a
## conversation is open and its end key is this key, the conversation is
## ended first (docs/11 §22.1).
@export var menu_key: Key = KEY_ESCAPE

@export_group("Controls")
## The sensitivity slider is a multiple of CameraSettings'
## mouse_sensitivity_rad_per_pixel (×1 = 0.003 rad/px, the middle).
@export_range(0.05, 1.0) var sensitivity_min_scale: float = 0.2
@export_range(1.0, 5.0) var sensitivity_max_scale: float = 1.8
@export_range(0.01, 0.5) var sensitivity_step_scale: float = 0.05

@export_group("Camera")
## Vertical field of view in degrees (Camera3D keeps the height). 75 is the
## camera's value before this screen existed.
@export_range(30.0, 120.0) var fov_default_deg: float = 75.0
@export_range(30.0, 120.0) var fov_min_deg: float = 55.0
@export_range(30.0, 120.0) var fov_max_deg: float = 90.0
@export_range(0.5, 10.0) var fov_step_deg: float = 1.0
## The default camera distance moves in these steps between CameraSettings'
## min_camera_distance_m and max_camera_distance_m.
@export_range(0.1, 5.0) var camera_distance_step_m: float = 0.5
## Camera shake on hits (CombatFeelSettings.shake_enabled is the default).
@export var camera_shake_default: bool = true

@export_group("Display")
## Window sizes offered in windowed mode (only those that fit the screen are
## listed; the project's 1280×720 is the default).
@export var window_sizes: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
@export var window_size_default: Vector2i = Vector2i(1280, 720)
## Smallest and largest window size a settings file may ask for.
@export var window_size_min: Vector2i = Vector2i(640, 360)
@export var window_size_max: Vector2i = Vector2i(7680, 4320)
@export var vsync_default: bool = true
## Frame limits offered (0 = no limit, the engine's default).
@export var frame_limits: PackedInt32Array = [0, 30, 60, 90, 120, 144, 165, 240]
@export_range(0, 1000) var frame_limit_default: int = 0
## 3D render scale (Viewport.scaling_3d_scale, bilinear). 1 = full size.
@export_range(0.25, 1.0) var render_scale_min: float = 0.5
@export_range(0.25, 2.0) var render_scale_max: float = 1.0
@export_range(0.01, 0.5) var render_scale_step: float = 0.05
@export_range(0.25, 2.0) var render_scale_default: float = 1.0
## Shadow quality "높음" is what the game drew before this screen existed
## (project defaults: 4096 atlas, soft filter "Soft Low"); "낮음" halves the
## atlas and uses the cheapest soft filter; "끄기" turns the sun's shadow off.
@export_range(256, 16384) var shadow_low_atlas_size: int = 2048
@export_range(0, 5) var shadow_low_filter_quality: int = 1
@export_range(256, 16384) var shadow_high_atlas_size: int = 4096
@export_range(0, 5) var shadow_high_filter_quality: int = 2

@export_group("Sound")
## Buses the volume sliders drive. Created at start when the project's bus
## layout does not have them, each sending to Master.
@export var sfx_bus_name: StringName = &"SFX"
@export var music_bus_name: StringName = &"Music"
@export_range(0.01, 0.25) var volume_step: float = 0.05

@export_group("Text and UI")
## UI scale (Window.content_scale_factor on the root window). It applies to
## the HUD, the character creation screen and this screen.
@export_range(0.5, 1.0) var ui_scale_min: float = 0.8
@export_range(1.0, 3.0) var ui_scale_max: float = 1.5
@export_range(0.05, 0.5) var ui_scale_step: float = 0.1
## The UI is never scaled so far that less than this many canvas pixels are
## left: the two HUD columns (420 px and 660 px) must not meet.
@export var ui_min_canvas_size: Vector2 = Vector2(1120.0, 630.0)

@export_group("Look")
## The screen's font: the installed system font of this name (Noto Sans KR
## only; no other Korean font is asked for). A missing font is logged.
@export var font_names: PackedStringArray = ["Noto Sans KR"]
@export_range(100, 900) var font_weight: int = 400
@export_range(100, 900) var heading_font_weight: int = 700
@export_range(8, 64) var title_font_size: int = 26
@export_range(8, 64) var heading_font_size: int = 18
@export_range(8, 64) var body_font_size: int = 16
@export_range(8, 64) var note_font_size: int = 14
@export var dim_color: Color = Color(0.0, 0.0, 0.0, 0.55)
@export var panel_color: Color = Color(0.05, 0.065, 0.08, 0.96)
@export var panel_border_color: Color = Color(0.32, 0.38, 0.44, 1.0)
@export var accent_color: Color = Color(0.45, 0.72, 0.95, 1.0)
@export var note_color: Color = Color(0.72, 0.78, 0.84, 1.0)
@export var warning_color: Color = Color(1.0, 0.62, 0.45, 1.0)
@export var button_color: Color = Color(0.13, 0.16, 0.2, 1.0)
@export var button_hover_color: Color = Color(0.19, 0.24, 0.3, 1.0)
@export var button_pressed_color: Color = Color(0.25, 0.36, 0.48, 1.0)
## The panel's largest size and the smallest margin around it (canvas px).
@export var panel_max_size: Vector2 = Vector2(1000.0, 660.0)
@export_range(0, 200) var panel_margin_px: int = 24
@export_range(0, 64) var panel_padding_px: int = 20
@export_range(0, 32) var corner_radius_px: int = 8
@export_range(60, 600) var row_label_width_px: int = 260
@export_range(60, 600) var key_button_width_px: int = 200
@export_range(60, 600) var slider_width_px: int = 300


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not settings_path.begins_with("user://") or settings_path.contains(".."):
		errors.append("settings_path must be inside user://")
	if menu_key == KEY_NONE:
		errors.append("menu_key must not be KEY_NONE")
	if sensitivity_min_scale <= 0.0 or sensitivity_min_scale >= 1.0 or sensitivity_max_scale <= 1.0 or sensitivity_step_scale <= 0.0:
		errors.append("sensitivity scale range must contain 1 and its step must be > 0")
	if fov_min_deg > fov_default_deg or fov_default_deg > fov_max_deg or fov_step_deg <= 0.0:
		errors.append("fov range must contain fov_default_deg and its step must be > 0")
	if camera_distance_step_m <= 0.0:
		errors.append("camera_distance_step_m must be > 0")
	if window_sizes.is_empty() or not window_sizes.has(window_size_default):
		errors.append("window_sizes must contain window_size_default")
	if window_size_min.x <= 0 or window_size_min.y <= 0 or window_size_max.x < window_size_min.x or window_size_max.y < window_size_min.y:
		errors.append("window size bounds must be > 0 and ordered")
	for size: Vector2i in window_sizes:
		if size.x < window_size_min.x or size.y < window_size_min.y or size.x > window_size_max.x or size.y > window_size_max.y:
			errors.append("every offered window size must be within the bounds")
			break
	if not frame_limits.has(frame_limit_default) or not frame_limits.has(0):
		errors.append("frame_limits must contain 0 (no limit) and frame_limit_default")
	for limit: int in frame_limits:
		if limit < 0:
			errors.append("frame limits must be >= 0")
			break
	if render_scale_min <= 0.0 or render_scale_min > render_scale_default or render_scale_default > render_scale_max or render_scale_step <= 0.0:
		errors.append("render scale range must contain render_scale_default and its step must be > 0")
	if shadow_low_atlas_size <= 0 or shadow_high_atlas_size < shadow_low_atlas_size:
		errors.append("shadow atlas sizes must be > 0 and low <= high")
	if shadow_low_filter_quality < 0 or shadow_low_filter_quality > shadow_high_filter_quality or shadow_high_filter_quality > RenderingServer.SHADOW_QUALITY_SOFT_ULTRA:
		errors.append("shadow filter qualities must be valid and low <= high")
	if String(sfx_bus_name).is_empty() or String(music_bus_name).is_empty() or sfx_bus_name == music_bus_name or sfx_bus_name == &"Master" or music_bus_name == &"Master":
		errors.append("the effect and music bus names must be set, different and not Master")
	if volume_step <= 0.0:
		errors.append("volume_step must be > 0")
	if ui_scale_min <= 0.0 or ui_scale_min > 1.0 or ui_scale_max < 1.0 or ui_scale_step <= 0.0:
		errors.append("ui scale range must contain 1 and its step must be > 0")
	if ui_min_canvas_size.x <= 0.0 or ui_min_canvas_size.y <= 0.0:
		errors.append("ui_min_canvas_size must be > 0")
	if font_names.is_empty():
		errors.append("font_names must name a font")
	if title_font_size < 1 or heading_font_size < 1 or body_font_size < 1 or note_font_size < 1:
		errors.append("font sizes must be >= 1")
	if panel_max_size.x <= 0.0 or panel_max_size.y <= 0.0:
		errors.append("panel_max_size must be > 0")
	return errors


static func load_or_default(path: String = DEFAULT_PATH) -> SettingsMenuSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is SettingsMenuSettings:
		return loaded as SettingsMenuSettings
	GameLogger.warning("config", "settings menu settings missing, using defaults", {"path": path, "operation": "load_settings"})
	return SettingsMenuSettings.new()
