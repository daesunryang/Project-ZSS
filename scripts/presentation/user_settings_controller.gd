class_name UserSettingsController
extends RefCounted
## The player's settings for one client view (docs/11 §22): the defaults,
## what was loaded or changed, the file and the applier. ClientView makes one
## at start (before the first frame) and gives its camera, sun, environment
## and window to attach(); the settings screen changes `current` and calls
## commit() or try_bind_key(). Client only; nothing is sent to the server.
##
## The file is SettingsMenuSettings.settings_path (user://settings.cfg). With
## no display (headless) no file is read or written: tests and the headless
## smoke clients always play with the defaults. Tools may set the environment
## variable ZSS_SETTINGS_FILE to another user:// file, or to "none" for the
## defaults without a file.

## A section changed and was applied.
signal changed(section: UserSettings.Section)
## The default camera distance changed (the view's zoom starts again there).
signal camera_distance_changed(distance_m: float)

const ENV_SETTINGS_FILE: String = "ZSS_SETTINGS_FILE"
const SETTINGS_FILE_NONE: String = "none"
const USER_PREFIX: String = "user://"

var menu: SettingsMenuSettings
var defaults: UserSettings
var current: UserSettings
var applier: UserSettingsApplier
## "" = kept in memory only.
var path: String = ""
var _dirty: bool = false
var _applied_distance_m: float = 0.0


## The controller ClientView uses: the shipped menu settings, the file of
## SettingsMenuSettings (or ZSS_SETTINGS_FILE), the real display.
static func for_client(camera: CameraSettings, presentation: ClientPresentationSettings, combat_feel: CombatFeelSettings) -> UserSettingsController:
	var menu_settings: SettingsMenuSettings = SettingsMenuSettings.load_or_default()
	var errors: PackedStringArray = menu_settings.validate()
	if not errors.is_empty():
		GameLogger.warning("settings", "invalid settings menu settings; using built-in defaults", {"errors": "; ".join(errors), "operation": "settings_for_client"})
		menu_settings = SettingsMenuSettings.new()
	var has_display: bool = DisplayServer.get_name() != "headless"
	var file: String = resolve_path(menu_settings.settings_path, has_display, OS.get_environment(ENV_SETTINGS_FILE))
	return UserSettingsController.new(menu_settings, camera, presentation, combat_feel, file, has_display)


## The settings file to use: none without a display; otherwise `override`
## when it is a user:// path, no file for "none", else `configured`.
static func resolve_path(configured: String, has_display: bool, override: String) -> String:
	if not has_display:
		return ""
	var wanted: String = override.strip_edges()
	if wanted == SETTINGS_FILE_NONE:
		return ""
	if not wanted.is_empty():
		if wanted.begins_with(USER_PREFIX) and not wanted.contains(".."):
			return wanted
		GameLogger.warning("settings", "%s must be a user:// path or none; using the normal file" % ENV_SETTINGS_FILE, {"value": wanted, "operation": "settings_path"})
	return configured


## Copies `camera`, `presentation` and `combat_feel` (the shared loaded
## resources stay as shipped), reads the defaults from them, loads `file`
## and applies the controls and the camera values to the copies. The input
## map is changed only when the loaded keys differ from the defaults and the
## actions already exist; otherwise ClientInputActions.register() makes them
## from the copies.
func _init(menu_settings: SettingsMenuSettings, camera: CameraSettings, presentation: ClientPresentationSettings, combat_feel: CombatFeelSettings, file: String, has_display: bool) -> void:
	menu = menu_settings
	path = file
	var camera_copy: CameraSettings = camera.duplicate() as CameraSettings
	var presentation_copy: ClientPresentationSettings = presentation.duplicate() as ClientPresentationSettings
	applier = UserSettingsApplier.new(menu, camera_copy, presentation_copy, has_display)
	if combat_feel != null:
		applier.combat_feel = combat_feel.duplicate() as CombatFeelSettings
	defaults = UserSettings.defaults(menu, camera, presentation, combat_feel)
	current = UserSettings.load_from(path, defaults, menu, camera)
	var keys_changed: bool = current.keys != defaults.keys
	applier.apply_controls(current, keys_changed and _actions_exist())
	applier.apply_camera(current)
	_applied_distance_m = current.camera_distance_m


## The view's camera settings (with the player's sensitivity, distance and keys).
func camera_settings() -> CameraSettings:
	return applier.camera_settings


## The view's presentation settings (with the player's keys).
func presentation_settings() -> ClientPresentationSettings:
	return applier.presentation


## The view's combat feel settings (with the player's camera shake), or null.
func combat_feel_settings() -> CombatFeelSettings:
	return applier.combat_feel


## The mouse movement the orbit camera turns by (inverted as chosen).
func mouse_look_delta(relative: Vector2) -> Vector2:
	return current.mouse_look_delta(relative)


## Gives the scene parts and applies everything that needs them (the window
## values only with a display). Window resizes re-apply the UI scale.
func attach(camera: Camera3D, sun: DirectionalLight3D, world_environment: WorldEnvironment, window: Window) -> void:
	applier.camera = camera
	applier.sun = sun
	applier.world_environment = world_environment
	applier.window = window
	if window != null and applier.has_display:
		applier.window_from_command_line = UserSettingsApplier.window_chosen_outside(window.size, window.mode, UserSettingsApplier.project_window_size(), UserSettingsApplier.project_window_mode())
		if applier.window_from_command_line:
			GameLogger.info("settings", "the window was chosen on the command line; the saved window mode and size wait for the next run", {"size": str(window.size), "mode": int(window.mode), "operation": "settings_attach"})
	applier.apply_camera(current)
	applier.apply_display(current)
	applier.apply_sound(current)
	applier.apply_ui(current)
	if window != null and applier.has_display and not window.size_changed.is_connected(_on_window_resized):
		window.size_changed.connect(_on_window_resized)


## Applies the values of `section` in `current` (after the screen changed
## them) and remembers to save.
func commit(section: UserSettings.Section) -> void:
	match section:
		UserSettings.Section.CONTROLS:
			applier.apply_controls(current, true)
		UserSettings.Section.CAMERA:
			applier.apply_camera(current)
			if not is_equal_approx(current.camera_distance_m, _applied_distance_m):
				_applied_distance_m = current.camera_distance_m
				camera_distance_changed.emit(current.camera_distance_m)
		UserSettings.Section.DISPLAY:
			applier.apply_display(current)
			applier.apply_ui(current)
		UserSettings.Section.SOUND:
			applier.apply_sound(current)
		UserSettings.Section.UI:
			applier.apply_ui(current)
	_dirty = true
	changed.emit(section)


## "기본값으로 되돌리기" for one section.
func reset_section(section: UserSettings.Section) -> void:
	current.copy_section(defaults, section)
	commit(section)


## Gives `setting` the key `key` when the binding rules allow it; returns
## KeyBindingCatalog.check_binding()'s answer.
func try_bind_key(setting: String, key: Key) -> Dictionary:
	var result: Dictionary = KeyBindingCatalog.check_binding(current.keys, setting, key, menu.menu_key)
	if not bool(result["ok"]):
		return result
	if current.keys.get(setting, KEY_NONE) != key:
		current.keys[setting] = key
		commit(UserSettings.Section.CONTROLS)
	return result


## True when something changed since the last save.
func is_dirty() -> bool:
	return _dirty


## Writes the file when something changed (nothing without a file).
func save_if_dirty() -> Error:
	if not _dirty:
		return OK
	_dirty = false
	if path.is_empty():
		return OK
	var error: Error = current.save(path)
	if error == OK:
		GameLogger.info("settings", "user settings saved", {"path": path, "operation": "save_user_settings"})
	else:
		_dirty = true
	return error


## The UI scale in use now (the chosen one may be limited by the window).
func effective_ui_scale() -> float:
	if applier.window == null:
		return current.ui_scale
	return UserSettingsApplier.effective_ui_scale(current.ui_scale, applier.window.size, menu.ui_min_canvas_size)


## Window sizes to offer: those that fit the screen, and the current one.
func window_sizes() -> Array[Vector2i]:
	var screen: Vector2i = DisplayServer.screen_get_size() if applier.has_display else menu.window_size_max
	return UserSettingsApplier.window_sizes_for(menu, screen, current.window_size)


func _on_window_resized() -> void:
	applier.apply_ui(current)


func _actions_exist() -> bool:
	for setting: String in KeyBindingCatalog.setting_names():
		if InputMap.has_action(KeyBindingCatalog.action_of(setting)):
			return true
	return false
