class_name UserSettings
extends RefCounted
## What the player chose on the settings screen (docs/11 §22): kept on this
## machine in a ConfigFile (SettingsMenuSettings.settings_path, normally
## user://settings.cfg) and never sent to the server. Pure data plus its
## file format; UserSettingsApplier puts the values into the game.
##
## File format (schema_version 1):
##   [meta]     schema_version
##   [controls] mouse_sensitivity (rad/px), invert_x, invert_y
##   [keys]     <key setting name> = "<engine key name>" (KeyBindingCatalog)
##   [camera]   fov_deg, distance_m, shake
##   [display]  window_mode ("windowed" | "fullscreen" | "borderless"),
##              window_size (Vector2i), vsync, frame_limit, render_scale,
##              shadows ("off" | "low" | "high"), ssao,
##              anti_aliasing ("off" | "fxaa" | "msaa_2x" | "msaa_4x")
##   [sound]    master, effects, music (0..1)
##   [ui]       scale
## A missing file gives the defaults silently. A missing or invalid value
## gives that value's default and a warning; an invalid set of keys gives
## the default keys. A newer schema_version is read as far as it is known.

const SCHEMA_VERSION: int = 1

## The screen's sections, also the sections "기본값으로 되돌리기" resets.
enum Section { CONTROLS, CAMERA, DISPLAY, SOUND, UI }

## 창 / 전체 화면 (exclusive) / 테두리 없는 전체 화면 (DisplayServer's
## WINDOW_MODE_FULLSCREEN, which keeps the desktop's video mode).
enum WindowMode { WINDOWED, FULLSCREEN, BORDERLESS }
enum ShadowQuality { OFF, LOW, HIGH }
enum AntiAliasing { OFF, FXAA, MSAA_2X, MSAA_4X }

const WINDOW_MODE_NAMES: PackedStringArray = ["windowed", "fullscreen", "borderless"]
const SHADOW_NAMES: PackedStringArray = ["off", "low", "high"]
const ANTI_ALIASING_NAMES: PackedStringArray = ["off", "fxaa", "msaa_2x", "msaa_4x"]

const SECTION_META: String = "meta"
const SECTION_CONTROLS: String = "controls"
const SECTION_KEYS: String = "keys"
const SECTION_CAMERA: String = "camera"
const SECTION_DISPLAY: String = "display"
const SECTION_SOUND: String = "sound"
const SECTION_UI: String = "ui"
const KEY_SCHEMA_VERSION: String = "schema_version"

var mouse_sensitivity: float = 0.003
var invert_x: bool = false
var invert_y: bool = false
## Key setting name -> key, one per KeyBindingCatalog entry.
var keys: Dictionary[String, Key] = {}
var fov_deg: float = 75.0
var camera_distance_m: float = 6.0
var camera_shake: bool = true
var window_mode: WindowMode = WindowMode.WINDOWED
var window_size: Vector2i = Vector2i(1280, 720)
var vsync: bool = true
var frame_limit: int = 0
var render_scale: float = 1.0
var shadow_quality: ShadowQuality = ShadowQuality.HIGH
var ssao: bool = true
var anti_aliasing: AntiAliasing = AntiAliasing.OFF
var master_volume: float = 1.0
var effects_volume: float = 1.0
var music_volume: float = 1.0
var ui_scale: float = 1.0


## The defaults: the game as it was before the screen existed. The mouse
## sensitivity, the camera distance and the keys are read from the shipped
## camera and presentation settings, the rest from `menu`.
static func defaults(menu: SettingsMenuSettings, camera: CameraSettings, presentation: ClientPresentationSettings, combat_feel: CombatFeelSettings = null) -> UserSettings:
	var settings: UserSettings = UserSettings.new()
	settings.mouse_sensitivity = camera.mouse_sensitivity_rad_per_pixel
	settings.keys = KeyBindingCatalog.read_keys(camera, presentation)
	settings.fov_deg = menu.fov_default_deg
	settings.camera_distance_m = camera.camera_distance_m
	settings.camera_shake = combat_feel.shake_enabled if combat_feel != null else menu.camera_shake_default
	settings.window_size = menu.window_size_default
	settings.vsync = menu.vsync_default
	settings.frame_limit = menu.frame_limit_default
	settings.render_scale = menu.render_scale_default
	return settings


func duplicate_settings() -> UserSettings:
	var copy: UserSettings = UserSettings.new()
	copy.copy_from(self)
	return copy


## Takes every value of `other` (the keys are copied, not shared).
func copy_from(other: UserSettings) -> void:
	for section: int in Section.values():
		copy_section(other, section as Section)


## Takes the values of one section of `other` ("기본값으로 되돌리기" copies a
## section of the defaults).
func copy_section(other: UserSettings, section: Section) -> void:
	match section:
		Section.CONTROLS:
			mouse_sensitivity = other.mouse_sensitivity
			invert_x = other.invert_x
			invert_y = other.invert_y
			keys = other.keys.duplicate()
		Section.CAMERA:
			fov_deg = other.fov_deg
			camera_distance_m = other.camera_distance_m
			camera_shake = other.camera_shake
		Section.DISPLAY:
			window_mode = other.window_mode
			window_size = other.window_size
			vsync = other.vsync
			frame_limit = other.frame_limit
			render_scale = other.render_scale
			shadow_quality = other.shadow_quality
			ssao = other.ssao
			anti_aliasing = other.anti_aliasing
		Section.SOUND:
			master_volume = other.master_volume
			effects_volume = other.effects_volume
			music_volume = other.music_volume
		Section.UI:
			ui_scale = other.ui_scale


## True when every value equals `other`'s (floats approximately).
func equals(other: UserSettings) -> bool:
	return to_config().encode_to_text() == other.to_config().encode_to_text()


## The mouse movement the orbit camera turns by: inverted per axis as chosen.
## CameraOrbitMath.apply_mouse_delta() then multiplies it by the sensitivity.
func mouse_look_delta(relative: Vector2) -> Vector2:
	return Vector2(-relative.x if invert_x else relative.x, -relative.y if invert_y else relative.y)


# ------------------------------------------------------------ file format

func to_config() -> ConfigFile:
	var config: ConfigFile = ConfigFile.new()
	config.set_value(SECTION_META, KEY_SCHEMA_VERSION, SCHEMA_VERSION)
	config.set_value(SECTION_CONTROLS, "mouse_sensitivity", mouse_sensitivity)
	config.set_value(SECTION_CONTROLS, "invert_x", invert_x)
	config.set_value(SECTION_CONTROLS, "invert_y", invert_y)
	for setting: String in KeyBindingCatalog.setting_names():
		if keys.has(setting):
			config.set_value(SECTION_KEYS, setting, KeyBindingCatalog.key_to_text(keys[setting]))
	config.set_value(SECTION_CAMERA, "fov_deg", fov_deg)
	config.set_value(SECTION_CAMERA, "distance_m", camera_distance_m)
	config.set_value(SECTION_CAMERA, "shake", camera_shake)
	config.set_value(SECTION_DISPLAY, "window_mode", WINDOW_MODE_NAMES[window_mode])
	config.set_value(SECTION_DISPLAY, "window_size", window_size)
	config.set_value(SECTION_DISPLAY, "vsync", vsync)
	config.set_value(SECTION_DISPLAY, "frame_limit", frame_limit)
	config.set_value(SECTION_DISPLAY, "render_scale", render_scale)
	config.set_value(SECTION_DISPLAY, "shadows", SHADOW_NAMES[shadow_quality])
	config.set_value(SECTION_DISPLAY, "ssao", ssao)
	config.set_value(SECTION_DISPLAY, "anti_aliasing", ANTI_ALIASING_NAMES[anti_aliasing])
	config.set_value(SECTION_SOUND, "master", master_volume)
	config.set_value(SECTION_SOUND, "effects", effects_volume)
	config.set_value(SECTION_SOUND, "music", music_volume)
	config.set_value(SECTION_UI, "scale", ui_scale)
	return config


## Writes the file (creating its folder). Returns the error of the write.
func save(path: String) -> Error:
	var folder: String = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder):
		var made: Error = DirAccess.make_dir_recursive_absolute(folder)
		if made != OK:
			GameLogger.warning("settings", "could not create the settings folder", {"path": folder, "error": error_string(made), "operation": "save_user_settings"})
			return made
	var error: Error = to_config().save(path)
	if error != OK:
		GameLogger.warning("settings", "could not save the user settings", {"path": path, "error": error_string(error), "operation": "save_user_settings"})
	return error


## Reads `path` on top of `defaults` (never changed). No file = the defaults.
static func load_from(path: String, defaults_settings: UserSettings, menu: SettingsMenuSettings, camera: CameraSettings) -> UserSettings:
	if path.is_empty() or not FileAccess.file_exists(path):
		return defaults_settings.duplicate_settings()
	var config: ConfigFile = ConfigFile.new()
	var error: Error = config.load(path)
	if error != OK:
		GameLogger.warning("settings", "user settings file unreadable, using defaults", {"path": path, "error": error_string(error), "operation": "load_user_settings"})
		return defaults_settings.duplicate_settings()
	return from_config(config, defaults_settings, menu, camera, path)


## Builds settings from `config`; every missing or invalid value falls back
## to its default in `defaults_settings` with a warning.
static func from_config(config: ConfigFile, defaults_settings: UserSettings, menu: SettingsMenuSettings, camera: CameraSettings, source: String = "") -> UserSettings:
	var reader: _Reader = _Reader.new(config, source)
	var settings: UserSettings = defaults_settings.duplicate_settings()
	var version: Variant = reader.value_of(SECTION_META, KEY_SCHEMA_VERSION)
	if version == null:
		reader.warn(SECTION_META, KEY_SCHEMA_VERSION, "missing; read as version %d" % SCHEMA_VERSION)
	elif typeof(version) != TYPE_INT or int(version) < 1:
		reader.warn(SECTION_META, KEY_SCHEMA_VERSION, "invalid; read as version %d" % SCHEMA_VERSION)
	elif int(version) > SCHEMA_VERSION:
		reader.warn(SECTION_META, KEY_SCHEMA_VERSION, "newer than this game (%d > %d); reading the known values" % [int(version), SCHEMA_VERSION])
	# Version 1 is the first format: nothing to migrate yet. A later format
	# converts older files here, before the values are read.
	var base_sensitivity: float = defaults_settings.mouse_sensitivity
	settings.mouse_sensitivity = reader.number(SECTION_CONTROLS, "mouse_sensitivity", settings.mouse_sensitivity, base_sensitivity * menu.sensitivity_min_scale, base_sensitivity * menu.sensitivity_max_scale)
	settings.invert_x = reader.flag(SECTION_CONTROLS, "invert_x", settings.invert_x)
	settings.invert_y = reader.flag(SECTION_CONTROLS, "invert_y", settings.invert_y)
	settings.keys = _read_keys(reader, defaults_settings.keys, menu.menu_key)
	settings.fov_deg = reader.number(SECTION_CAMERA, "fov_deg", settings.fov_deg, menu.fov_min_deg, menu.fov_max_deg)
	settings.camera_distance_m = reader.number(SECTION_CAMERA, "distance_m", settings.camera_distance_m, camera.min_camera_distance_m, camera.max_camera_distance_m)
	settings.camera_shake = reader.flag(SECTION_CAMERA, "shake", settings.camera_shake)
	settings.window_mode = reader.choice(SECTION_DISPLAY, "window_mode", WINDOW_MODE_NAMES, settings.window_mode) as WindowMode
	settings.window_size = reader.size(SECTION_DISPLAY, "window_size", settings.window_size, menu.window_size_min, menu.window_size_max)
	settings.vsync = reader.flag(SECTION_DISPLAY, "vsync", settings.vsync)
	settings.frame_limit = reader.one_of(SECTION_DISPLAY, "frame_limit", menu.frame_limits, settings.frame_limit)
	settings.render_scale = reader.number(SECTION_DISPLAY, "render_scale", settings.render_scale, menu.render_scale_min, menu.render_scale_max)
	settings.shadow_quality = reader.choice(SECTION_DISPLAY, "shadows", SHADOW_NAMES, settings.shadow_quality) as ShadowQuality
	settings.ssao = reader.flag(SECTION_DISPLAY, "ssao", settings.ssao)
	settings.anti_aliasing = reader.choice(SECTION_DISPLAY, "anti_aliasing", ANTI_ALIASING_NAMES, settings.anti_aliasing) as AntiAliasing
	settings.master_volume = reader.number(SECTION_SOUND, "master", settings.master_volume, 0.0, 1.0)
	settings.effects_volume = reader.number(SECTION_SOUND, "effects", settings.effects_volume, 0.0, 1.0)
	settings.music_volume = reader.number(SECTION_SOUND, "music", settings.music_volume, 0.0, 1.0)
	settings.ui_scale = reader.number(SECTION_UI, "scale", settings.ui_scale, menu.ui_scale_min, menu.ui_scale_max)
	return settings


## The keys of the file, each checked; if the set as a whole breaks a
## KeyBindingCatalog rule the default keys are used (a half-changed set
## could leave two actions on one key).
static func _read_keys(reader: _Reader, default_keys: Dictionary[String, Key], menu_key: Key) -> Dictionary[String, Key]:
	var keys: Dictionary[String, Key] = default_keys.duplicate()
	if not reader.config.has_section(SECTION_KEYS):
		reader.warn(SECTION_KEYS, "*", "is missing; every key uses its default")
		return keys
	for setting: String in KeyBindingCatalog.setting_names():
		var value: Variant = reader.value_of(SECTION_KEYS, setting)
		if value == null:
			reader.warn(SECTION_KEYS, setting, "is missing; default kept")
			continue
		var key: Key = KeyBindingCatalog.key_from_text(str(value)) if typeof(value) == TYPE_STRING else KEY_NONE
		if key == KEY_NONE:
			reader.warn(SECTION_KEYS, setting, "not a key name (%s); default kept" % str(value))
			continue
		keys[setting] = key
	for setting: String in reader.config.get_section_keys(SECTION_KEYS):
		if not KeyBindingCatalog.has_setting(setting):
			reader.warn(SECTION_KEYS, setting, "unknown key setting; ignored")
	var problems: PackedStringArray = KeyBindingCatalog.validate_keys(keys, menu_key)
	if not problems.is_empty():
		reader.warn(SECTION_KEYS, "*", "the keys break the binding rules (%s); every key uses its default" % "; ".join(problems))
		return default_keys.duplicate()
	return keys


## Reads typed, checked values from a ConfigFile and warns about each value
## it cannot use.
class _Reader:
	extends RefCounted

	var config: ConfigFile
	var _source: String

	func _init(file: ConfigFile, source: String) -> void:
		config = file
		_source = source

	## The value, or null when the file does not have it (ConfigFile.get_value()
	## with a null default prints an engine error for a missing key).
	func value_of(section: String, key: String) -> Variant:
		return config.get_value(section, key) if config.has_section_key(section, key) else null

	func warn(section: String, key: String, problem: String) -> void:
		GameLogger.warning("settings", "user setting %s/%s %s" % [section, key, problem], {"path": _source, "operation": "load_user_settings"})

	func number(section: String, key: String, fallback: float, minimum: float, maximum: float) -> float:
		var value: Variant = value_of(section, key)
		if value == null:
			warn(section, key, "is missing; default used")
			return fallback
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			warn(section, key, "is not a number; default used")
			return fallback
		var number_value: float = float(value)
		if not is_finite(number_value) or number_value < minimum - 0.000001 or number_value > maximum + 0.000001:
			warn(section, key, "is outside %s..%s; default used" % [minimum, maximum])
			return fallback
		return clampf(number_value, minimum, maximum)

	func flag(section: String, key: String, fallback: bool) -> bool:
		var value: Variant = value_of(section, key)
		if value == null:
			warn(section, key, "is missing; default used")
			return fallback
		if typeof(value) != TYPE_BOOL:
			warn(section, key, "is not true/false; default used")
			return fallback
		return bool(value)

	func choice(section: String, key: String, names: PackedStringArray, fallback: int) -> int:
		var value: Variant = value_of(section, key)
		if value == null:
			warn(section, key, "is missing; default used")
			return fallback
		var index: int = names.find(str(value)) if typeof(value) == TYPE_STRING else -1
		if index < 0:
			warn(section, key, "is not one of %s; default used" % ", ".join(names))
			return fallback
		return index

	func one_of(section: String, key: String, allowed: PackedInt32Array, fallback: int) -> int:
		var value: Variant = value_of(section, key)
		if value == null:
			warn(section, key, "is missing; default used")
			return fallback
		if typeof(value) != TYPE_INT or not allowed.has(int(value)):
			warn(section, key, "is not one of %s; default used" % str(allowed))
			return fallback
		return int(value)

	func size(section: String, key: String, fallback: Vector2i, minimum: Vector2i, maximum: Vector2i) -> Vector2i:
		var value: Variant = value_of(section, key)
		if value == null:
			warn(section, key, "is missing; default used")
			return fallback
		if typeof(value) != TYPE_VECTOR2I:
			warn(section, key, "is not a Vector2i; default used")
			return fallback
		var wanted: Vector2i = value
		if wanted.x < minimum.x or wanted.y < minimum.y or wanted.x > maximum.x or wanted.y > maximum.y:
			warn(section, key, "is outside %s..%s; default used" % [minimum, maximum])
			return fallback
		return wanted
