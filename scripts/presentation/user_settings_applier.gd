class_name UserSettingsApplier
extends RefCounted
## Puts UserSettings into the running client (docs/11 §22.3): the view's own
## copies of CameraSettings, ClientPresentationSettings and
## CombatFeelSettings, the input map, the camera, the window, the renderer,
## the shadows, the environment's SSAO, the audio buses and the UI
## scale. Nothing here is sent to the server.
##
## Without a display (headless: the dedicated server never makes a client
## view, tests and the smoke clients run headless) only the in-memory values
## change: no window, mouse, frame limit, renderer, audio or UI-scale call is
## made.

const MASTER_BUS: StringName = &"Master"
## Linear volume at or below which a bus is muted instead of turned down.
const SILENT_VOLUME: float = 0.0001
## Project settings that make the window the engine opens.
const PROJECT_VIEWPORT_WIDTH: String = "display/window/size/viewport_width"
const PROJECT_VIEWPORT_HEIGHT: String = "display/window/size/viewport_height"
const PROJECT_WINDOW_WIDTH: String = "display/window/size/window_width_override"
const PROJECT_WINDOW_HEIGHT: String = "display/window/size/window_height_override"
const PROJECT_WINDOW_MODE: String = "display/window/size/mode"
const SHADOW_16_BITS_SETTING: String = "rendering/lights_and_shadows/directional_shadow/16_bits"
const LAMP_SHADOW_SIZE_SETTING: String = "rendering/lights_and_shadows/positional_shadow/atlas_size"

var menu: SettingsMenuSettings
## The view's own copies (never the shared loaded resources).
var camera_settings: CameraSettings
var presentation: ClientPresentationSettings
var combat_feel: CombatFeelSettings = null
## Scene parts, set by attach() (null until then: their values wait).
var camera: Camera3D = null
var sun: DirectionalLight3D = null
var world_environment: WorldEnvironment = null
var window: Window = null
## False on a headless display.
var has_display: bool = false
## True when the window did not start as the project settings make it (the
## command line chose its size or mode: tools and captures); the settings
## then leave the window mode and size alone for this run.
var window_from_command_line: bool = false
var _environment_owned: bool = false


func _init(menu_settings: SettingsMenuSettings, camera_copy: CameraSettings, presentation_copy: ClientPresentationSettings, display: bool) -> void:
	menu = menu_settings
	camera_settings = camera_copy
	presentation = presentation_copy
	has_display = display


## Mouse sensitivity and keys. `rebind_input` also changes the input map
## (false before ClientInputActions.register() made the actions).
func apply_controls(settings: UserSettings, rebind_input: bool) -> void:
	camera_settings.mouse_sensitivity_rad_per_pixel = settings.mouse_sensitivity
	KeyBindingCatalog.write_keys(settings.keys, camera_settings, presentation)
	if not rebind_input:
		return
	for setting: String in KeyBindingCatalog.setting_names():
		if settings.keys.has(setting):
			ClientInputActions.rebind_key(KeyBindingCatalog.action_of(setting), settings.keys[setting], camera_settings.input_deadzone)


## Field of view, default camera distance and camera shake.
func apply_camera(settings: UserSettings) -> void:
	camera_settings.camera_distance_m = settings.camera_distance_m
	if combat_feel != null:
		combat_feel.shake_enabled = settings.camera_shake
	if camera != null:
		camera.fov = settings.fov_deg


## Window, frame pacing, render scale, anti-aliasing, shadows and SSAO.
func apply_display(settings: UserSettings) -> void:
	if not has_display:
		return
	if window != null:
		if not window_from_command_line:
			_apply_window(settings)
		window.scaling_3d_scale = settings.render_scale
		window.msaa_3d = msaa_of(settings.anti_aliasing)
		window.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if settings.anti_aliasing == UserSettings.AntiAliasing.FXAA else Viewport.SCREEN_SPACE_AA_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = settings.frame_limit
	_apply_shadows(settings.shadow_quality)
	_apply_ssao(settings.ssao)


## The three volume sliders, on the Master bus and the effect and music
## buses (made when missing).
func apply_sound(settings: UserSettings) -> void:
	if not has_display:
		return
	set_bus_volume(AudioServer.get_bus_index(MASTER_BUS), settings.master_volume)
	set_bus_volume(ensure_bus(menu.sfx_bus_name), settings.effects_volume)
	set_bus_volume(ensure_bus(menu.music_bus_name), settings.music_volume)


## The UI scale, limited so the canvas keeps menu.ui_min_canvas_size.
func apply_ui(settings: UserSettings) -> void:
	if not has_display or window == null:
		return
	window.content_scale_factor = effective_ui_scale(settings.ui_scale, window.size, menu.ui_min_canvas_size)


func apply_all(settings: UserSettings, rebind_input: bool) -> void:
	apply_controls(settings, rebind_input)
	apply_camera(settings)
	apply_display(settings)
	apply_sound(settings)
	apply_ui(settings)


## The UI scale that is used for `wanted` in a window of `window_size`: a
## value up to 1 as chosen; a larger one only as far as the canvas keeps
## `min_canvas` (never below 1 because of that).
static func effective_ui_scale(wanted: float, window_size: Vector2i, min_canvas: Vector2) -> float:
	if wanted <= 1.0 or min_canvas.x <= 0.0 or min_canvas.y <= 0.0:
		return wanted
	var fit: float = minf(float(window_size.x) / min_canvas.x, float(window_size.y) / min_canvas.y)
	return maxf(1.0, minf(wanted, fit))


## True when a window that started at `start_size` in `start_mode` was not
## made by the project settings alone: --resolution, --fullscreen,
## --maximized and the like chose it. (The engine keeps its own options out
## of OS.get_cmdline_args(), so the window itself is compared.)
static func window_chosen_outside(start_size: Vector2i, start_mode: Window.Mode, project_size: Vector2i, project_mode: Window.Mode) -> bool:
	return start_size != project_size or start_mode != project_mode


## The size and mode of the window the project settings open.
static func project_window_size() -> Vector2i:
	var width: int = int(ProjectSettings.get_setting(PROJECT_WINDOW_WIDTH, 0))
	var height: int = int(ProjectSettings.get_setting(PROJECT_WINDOW_HEIGHT, 0))
	if width <= 0 or height <= 0:
		width = int(ProjectSettings.get_setting(PROJECT_VIEWPORT_WIDTH, 1152))
		height = int(ProjectSettings.get_setting(PROJECT_VIEWPORT_HEIGHT, 648))
	return Vector2i(width, height)


static func project_window_mode() -> Window.Mode:
	return int(ProjectSettings.get_setting(PROJECT_WINDOW_MODE, Window.MODE_WINDOWED)) as Window.Mode


static func msaa_of(anti_aliasing: UserSettings.AntiAliasing) -> Viewport.MSAA:
	match anti_aliasing:
		UserSettings.AntiAliasing.MSAA_2X:
			return Viewport.MSAA_2X
		UserSettings.AntiAliasing.MSAA_4X:
			return Viewport.MSAA_4X
	return Viewport.MSAA_DISABLED


## The index of the bus `bus_name`, added (sending to Master) when missing.
static func ensure_bus(bus_name: StringName) -> int:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index >= 0:
		return index
	AudioServer.add_bus()
	index = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, MASTER_BUS)
	return index


## Sets a bus to a linear volume 0..1 (0 mutes it).
static func set_bus_volume(index: int, linear: float) -> void:
	if index < 0:
		return
	var volume: float = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(index, volume <= SILENT_VOLUME)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, SILENT_VOLUME)))


## The window sizes of `menu` that fit `screen_size` (always at least the
## smallest), plus `current` when it is not one of them.
static func window_sizes_for(menu_settings: SettingsMenuSettings, screen_size: Vector2i, current: Vector2i) -> Array[Vector2i]:
	var sizes: Array[Vector2i] = []
	for size: Vector2i in menu_settings.window_sizes:
		if sizes.is_empty() or (size.x <= screen_size.x and size.y <= screen_size.y):
			sizes.append(size)
	if not sizes.has(current):
		sizes.append(current)
	return sizes


func _apply_window(settings: UserSettings) -> void:
	match settings.window_mode:
		UserSettings.WindowMode.FULLSCREEN:
			if window.mode != Window.MODE_EXCLUSIVE_FULLSCREEN:
				window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		UserSettings.WindowMode.BORDERLESS:
			if window.mode != Window.MODE_FULLSCREEN:
				window.mode = Window.MODE_FULLSCREEN
		_:
			var was_windowed: bool = window.mode == Window.MODE_WINDOWED
			if not was_windowed:
				window.mode = Window.MODE_WINDOWED
				# Full screen sets the borderless flag; a window needs its frame back.
				window.borderless = false
			var usable: Rect2i = DisplayServer.screen_get_usable_rect(window.current_screen)
			var wanted: Vector2i = settings.window_size
			if usable.size.x > 0 and usable.size.y > 0:
				wanted = Vector2i(mini(wanted.x, usable.size.x), mini(wanted.y, usable.size.y))
			if window.size != wanted or not was_windowed:
				window.size = wanted
				window.move_to_center()


func _apply_shadows(quality: UserSettings.ShadowQuality) -> void:
	if sun != null:
		sun.shadow_enabled = quality != UserSettings.ShadowQuality.OFF
	if window != null:
		# Every light that is not the sun; with no room the engine draws none.
		window.positional_shadow_atlas_size = 0 if quality == UserSettings.ShadowQuality.OFF else int(ProjectSettings.get_setting(LAMP_SHADOW_SIZE_SETTING))
	if quality == UserSettings.ShadowQuality.OFF:
		return
	var low: bool = quality == UserSettings.ShadowQuality.LOW
	var use_16_bits: bool = bool(ProjectSettings.get_setting(SHADOW_16_BITS_SETTING, true))
	RenderingServer.directional_shadow_atlas_set_size(menu.shadow_low_atlas_size if low else menu.shadow_high_atlas_size, use_16_bits)
	RenderingServer.directional_soft_shadow_filter_set_quality((menu.shadow_low_filter_quality if low else menu.shadow_high_filter_quality) as RenderingServer.ShadowQuality)


## SSAO lives in the shared mood Environment resource: it is copied once
## before the first change so the loaded resource stays as shipped.
func _apply_ssao(enabled: bool) -> void:
	if world_environment == null or world_environment.environment == null:
		return
	if world_environment.environment.ssao_enabled == enabled:
		return
	if not _environment_owned:
		world_environment.environment = world_environment.environment.duplicate() as Environment
		_environment_owned = true
	world_environment.environment.ssao_enabled = enabled
