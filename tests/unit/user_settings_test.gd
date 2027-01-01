extends TestCase
## The player's settings file and how the values reach the game (docs/11
## §22.3): defaults, save and load round trip, every invalid or missing
## value falling back to its default with a warning, the mouse sensitivity
## and inversion in the orbit math, and nothing touching the window, the
## renderer, the audio or the file on a headless display.

const FOLDER: String = "user://user_settings_test"
const FILE: String = FOLDER + "/settings.cfg"


func before_each() -> void:
	GameLogger.set_capture(true)
	_remove_files()


func after_each() -> void:
	_remove_files()
	for action: StringName in InputMap.get_actions():
		if not str(action).begins_with("ui_"):
			InputMap.erase_action(action)
	GameLogger.set_capture(false)


func _remove_files() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	for file: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)


func _menu() -> SettingsMenuSettings:
	return SettingsMenuSettings.new()


func _defaults() -> UserSettings:
	return UserSettings.defaults(_menu(), CameraSettings.new(), ClientPresentationSettings.new(), CombatFeelSettings.new())


func _warnings() -> String:
	return "\n".join(GameLogger.captured_lines())


func _controller(path: String = "") -> UserSettingsController:
	return UserSettingsController.new(_menu(), CameraSettings.new(), ClientPresentationSettings.new(), CombatFeelSettings.new(), path, false)


## Settings with every value away from its default.
func _changed() -> UserSettings:
	var settings: UserSettings = _defaults()
	settings.mouse_sensitivity = 0.0045
	settings.invert_x = true
	settings.invert_y = true
	settings.keys["move_forward_key"] = KEY_UP
	settings.keys["drop_key"] = KEY_W
	# The number keys all have a piece: these two change places.
	settings.keys["build_rotate_key"] = KEY_9
	settings.keys["build_gate_key"] = KEY_PERIOD
	settings.fov_deg = 82.0
	settings.camera_distance_m = 8.5
	settings.camera_shake = false
	settings.window_mode = UserSettings.WindowMode.BORDERLESS
	settings.window_size = Vector2i(1600, 900)
	settings.vsync = false
	settings.frame_limit = 144
	settings.render_scale = 0.75
	settings.shadow_quality = UserSettings.ShadowQuality.LOW
	settings.ssao = false
	settings.anti_aliasing = UserSettings.AntiAliasing.MSAA_4X
	settings.master_volume = 0.5
	settings.effects_volume = 0.25
	settings.music_volume = 0.0
	settings.ui_scale = 1.3
	return settings


func test_the_defaults_are_the_game_as_shipped() -> void:
	var menu: SettingsMenuSettings = SettingsMenuSettings.load_or_default()
	assert_eq(menu.validate(), PackedStringArray(), "shipped settings menu settings")
	var camera: CameraSettings = CameraSettings.load_or_default()
	var presentation: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	var feel: CombatFeelSettings = CombatFeelSettings.load_or_default()
	var settings: UserSettings = UserSettings.defaults(menu, camera, presentation, feel)
	assert_true(is_equal_approx(settings.mouse_sensitivity, camera.mouse_sensitivity_rad_per_pixel), "sensitivity of the camera settings")
	assert_true(is_equal_approx(settings.camera_distance_m, camera.camera_distance_m))
	assert_eq(settings.camera_shake, feel.shake_enabled)
	assert_eq(settings.keys, KeyBindingCatalog.read_keys(camera, presentation))
	assert_false(settings.invert_x or settings.invert_y)
	assert_eq(settings.window_mode, UserSettings.WindowMode.WINDOWED)
	assert_eq(settings.shadow_quality, UserSettings.ShadowQuality.HIGH)
	assert_eq(settings.anti_aliasing, UserSettings.AntiAliasing.OFF, "the project has no anti-aliasing")
	assert_true(settings.ssao, "the mood environment has SSAO on")
	assert_true(is_equal_approx(settings.render_scale, 1.0))
	assert_true(is_equal_approx(settings.ui_scale, 1.0))
	assert_true(is_equal_approx(settings.master_volume, 1.0))
	# The middle of the sensitivity slider is the shipped value.
	assert_true(menu.sensitivity_min_scale < 1.0 and menu.sensitivity_max_scale > 1.0)
	assert_true(camera.camera_distance_m >= camera.min_camera_distance_m and camera.camera_distance_m <= camera.max_camera_distance_m)


func test_saved_settings_load_back_unchanged() -> void:
	var menu: SettingsMenuSettings = _menu()
	var changed: UserSettings = _changed()
	assert_eq(KeyBindingCatalog.validate_keys(changed.keys), PackedStringArray(), "test setup: allowed keys")
	assert_eq(changed.save(FILE), OK)
	assert_true(FileAccess.file_exists(FILE))
	var loaded: UserSettings = UserSettings.load_from(FILE, _defaults(), menu, CameraSettings.new())
	assert_true(loaded.equals(changed), "round trip:\n%s\nvs\n%s" % [loaded.to_config().encode_to_text(), changed.to_config().encode_to_text()])
	assert_eq(loaded.keys["drop_key"], KEY_W)
	assert_eq(loaded.window_mode, UserSettings.WindowMode.BORDERLESS)
	assert_eq(loaded.window_size, Vector2i(1600, 900))
	assert_false(_warnings().contains("[WARNING]"), "a complete file warns nothing: " + _warnings())
	# Keys are written by name, enums as words.
	var text: String = FileAccess.get_file_as_string(FILE)
	assert_contains(text, "drop_key=\"W\"")
	assert_contains(text, "build_rotate_key=\"9\"")
	assert_contains(text, "window_mode=\"borderless\"")
	assert_contains(text, "schema_version=1")


func test_no_file_gives_the_defaults_without_a_warning() -> void:
	var defaults: UserSettings = _defaults()
	var loaded: UserSettings = UserSettings.load_from(FILE, defaults, _menu(), CameraSettings.new())
	assert_true(loaded.equals(defaults))
	assert_eq(GameLogger.captured_lines().size(), 0)
	loaded.keys["drop_key"] = KEY_H
	assert_eq(defaults.keys["drop_key"], KEY_Q, "the defaults are copied, not shared")
	assert_true(UserSettings.load_from("", defaults, _menu(), CameraSettings.new()).equals(defaults), "no path")


func test_each_invalid_value_falls_back_to_its_default_with_a_warning() -> void:
	var defaults: UserSettings = _defaults()
	var config: ConfigFile = _changed().to_config()
	config.set_value("controls", "mouse_sensitivity", 5.0)
	config.set_value("controls", "invert_x", "yes")
	config.set_value("camera", "fov_deg", NAN)
	config.set_value("camera", "distance_m", 50.0)
	config.set_value("display", "window_mode", "huge")
	config.set_value("display", "window_size", Vector2i(10, 10))
	config.set_value("display", "frame_limit", 75)
	config.set_value("display", "shadows", 2)
	config.set_value("sound", "music", -1.0)
	config.erase_section_key("ui", "scale")
	var loaded: UserSettings = UserSettings.from_config(config, defaults, _menu(), CameraSettings.new(), "test")
	assert_true(is_equal_approx(loaded.mouse_sensitivity, defaults.mouse_sensitivity))
	assert_eq(loaded.invert_x, defaults.invert_x)
	assert_true(loaded.invert_y, "valid values are kept")
	assert_true(is_equal_approx(loaded.fov_deg, defaults.fov_deg))
	assert_true(is_equal_approx(loaded.camera_distance_m, defaults.camera_distance_m))
	assert_eq(loaded.window_mode, defaults.window_mode)
	assert_eq(loaded.window_size, defaults.window_size)
	assert_eq(loaded.frame_limit, defaults.frame_limit)
	assert_eq(loaded.shadow_quality, defaults.shadow_quality)
	assert_true(is_equal_approx(loaded.music_volume, defaults.music_volume))
	assert_true(is_equal_approx(loaded.ui_scale, defaults.ui_scale))
	assert_true(is_equal_approx(loaded.effects_volume, 0.25), "valid values are kept")
	assert_eq(loaded.keys["drop_key"], KEY_W, "valid keys are kept")
	var log: String = _warnings()
	for name: String in ["controls/mouse_sensitivity", "controls/invert_x", "camera/fov_deg", "camera/distance_m", "display/window_mode", "display/window_size", "display/frame_limit", "display/shadows", "sound/music", "ui/scale is missing"]:
		assert_contains(log, name)
	assert_eq(log.count("[WARNING]"), 10, "one warning per bad value:\n" + log)
	assert_false(log.contains("[ERROR]"))


func test_bad_keys_fall_back_one_by_one_or_all_together() -> void:
	var defaults: UserSettings = _defaults()
	var config: ConfigFile = _defaults().to_config()
	config.set_value("keys", "drop_key", "NoSuchKey")
	config.set_value("keys", "rest_key", 82)
	config.set_value("keys", "made_up_key", "J")
	config.erase_section_key("keys", "prone_key")
	var loaded: UserSettings = UserSettings.from_config(config, defaults, _menu(), CameraSettings.new())
	assert_eq(loaded.keys, defaults.keys, "each bad key keeps its default")
	var log: String = _warnings()
	assert_contains(log, "keys/drop_key not a key name")
	assert_contains(log, "keys/rest_key not a key name")
	assert_contains(log, "keys/made_up_key unknown key setting")
	assert_contains(log, "keys/prone_key is missing")

	GameLogger.set_capture(true)
	var clash: ConfigFile = _defaults().to_config()
	clash.set_value("keys", "drop_key", "W")
	clash.set_value("keys", "build_rotate_key", "Escape")
	var reset: UserSettings = UserSettings.from_config(clash, defaults, _menu(), CameraSettings.new())
	assert_eq(reset.keys, defaults.keys, "a set that breaks the rules gives every default key")
	assert_contains(_warnings(), "every key uses its default")

	GameLogger.set_capture(true)
	var no_keys: ConfigFile = _defaults().to_config()
	no_keys.erase_section("keys")
	assert_eq(UserSettings.from_config(no_keys, defaults, _menu(), CameraSettings.new()).keys, defaults.keys)
	assert_eq(_warnings().count("[WARNING]"), 1, "one warning for a missing [keys] section")


func test_schema_versions_and_unreadable_files() -> void:
	var defaults: UserSettings = _defaults()
	var newer: ConfigFile = _changed().to_config()
	newer.set_value("meta", "schema_version", UserSettings.SCHEMA_VERSION + 1)
	newer.set_value("future", "thing", 1)
	var loaded: UserSettings = UserSettings.from_config(newer, defaults, _menu(), CameraSettings.new())
	assert_true(loaded.equals(_changed()), "a newer file is read as far as it is known")
	assert_contains(_warnings(), "newer than this game")

	GameLogger.set_capture(true)
	var unversioned: ConfigFile = _changed().to_config()
	unversioned.erase_section("meta")
	assert_true(UserSettings.from_config(unversioned, defaults, _menu(), CameraSettings.new()).equals(_changed()))
	assert_contains(_warnings(), "meta/schema_version missing")
	# (A file ConfigFile cannot parse also gives the defaults with a warning,
	# but the engine prints its own parse ERROR line, which the test runner
	# counts as a failure; that path is not driven here.)

	GameLogger.set_capture(true)
	var wrong_version: ConfigFile = _changed().to_config()
	wrong_version.set_value("meta", "schema_version", "one")
	assert_true(UserSettings.from_config(wrong_version, defaults, _menu(), CameraSettings.new()).equals(_changed()))
	assert_contains(_warnings(), "meta/schema_version invalid")


func test_sections_copy_and_reset_on_their_own() -> void:
	var defaults: UserSettings = _defaults()
	var settings: UserSettings = _changed()
	settings.copy_section(defaults, UserSettings.Section.SOUND)
	assert_true(is_equal_approx(settings.music_volume, defaults.music_volume))
	assert_true(is_equal_approx(settings.fov_deg, 82.0), "other sections stay")
	settings.copy_section(defaults, UserSettings.Section.CONTROLS)
	assert_eq(settings.keys, defaults.keys)
	settings.keys["drop_key"] = KEY_H
	assert_eq(defaults.keys["drop_key"], KEY_Q, "keys are copied, not shared")
	var copy: UserSettings = _changed().duplicate_settings()
	assert_true(copy.equals(_changed()))


func test_sensitivity_and_inversion_turn_the_orbit_camera() -> void:
	var settings: UserSettings = _defaults()
	var motion: Vector2 = Vector2(10.0, 5.0)
	var normal: Vector2 = CameraOrbitMath.apply_mouse_delta(0.0, 0.0, settings.mouse_look_delta(motion), settings.mouse_sensitivity, -1.0, 1.0)
	assert_true(is_equal_approx(normal.x, -10.0 * settings.mouse_sensitivity), "moving right turns left in yaw: %s" % normal)
	assert_true(is_equal_approx(normal.y, -5.0 * settings.mouse_sensitivity))
	settings.invert_x = true
	var inverted_x: Vector2 = CameraOrbitMath.apply_mouse_delta(0.0, 0.0, settings.mouse_look_delta(motion), settings.mouse_sensitivity, -1.0, 1.0)
	assert_true(is_equal_approx(inverted_x.x, -normal.x), "left-right inverted")
	assert_true(is_equal_approx(inverted_x.y, normal.y), "up-down unchanged")
	settings.invert_x = false
	settings.invert_y = true
	var inverted_y: Vector2 = CameraOrbitMath.apply_mouse_delta(0.0, 0.0, settings.mouse_look_delta(motion), settings.mouse_sensitivity, -1.0, 1.0)
	assert_true(is_equal_approx(inverted_y.x, normal.x))
	assert_true(is_equal_approx(inverted_y.y, -normal.y), "up-down inverted")

	# The controller gives the view's camera settings the chosen sensitivity.
	var controller: UserSettingsController = _controller()
	controller.current.mouse_sensitivity = controller.defaults.mouse_sensitivity * 1.5
	controller.current.invert_y = true
	controller.commit(UserSettings.Section.CONTROLS)
	var turned: Vector2 = CameraOrbitMath.apply_mouse_delta(0.0, 0.0, controller.mouse_look_delta(motion), controller.camera_settings().mouse_sensitivity_rad_per_pixel, -1.0, 1.0)
	assert_true(is_equal_approx(turned.x, normal.x * 1.5), "faster: %s" % turned)
	assert_true(is_equal_approx(turned.y, -normal.y * 1.5), "faster and inverted")
	assert_true(is_equal_approx(CameraSettings.load_or_default().mouse_sensitivity_rad_per_pixel, controller.defaults.mouse_sensitivity), "the shared resource is unchanged")


func test_the_controller_applies_keys_camera_and_saves_only_with_a_file() -> void:
	var controller: UserSettingsController = _controller(FILE)
	assert_false(controller.is_dirty())
	var refused: Dictionary = controller.try_bind_key("drop_key", KEY_W)
	assert_false(bool(refused["ok"]))
	assert_false(controller.is_dirty(), "a refused key changes nothing")
	var taken: Dictionary = controller.try_bind_key("drop_key", KEY_H)
	assert_false(bool(taken["ok"]), "H opens containers")
	assert_true(bool(controller.try_bind_key("drop_key", KEY_BACKSPACE)["ok"]))
	assert_eq(controller.presentation_settings().drop_key, KEY_BACKSPACE, "the view's presentation copy")
	assert_eq(ClientInputActions.bound_key(ClientInputActions.DROP), KEY_BACKSPACE, "the input map")
	assert_eq(ClientPresentationSettings.load_or_default().drop_key, KEY_Q, "the shared resource is unchanged")
	var distances: Array[float] = []
	controller.camera_distance_changed.connect(func(distance_m: float) -> void: distances.append(distance_m))
	controller.current.camera_distance_m = 9.0
	controller.current.camera_shake = false
	controller.commit(UserSettings.Section.CAMERA)
	var expected_distances: Array[float] = [9.0]
	assert_eq(distances, expected_distances)
	assert_true(is_equal_approx(controller.camera_settings().camera_distance_m, 9.0))
	assert_false(controller.combat_feel_settings().shake_enabled)
	controller.commit(UserSettings.Section.CAMERA)
	assert_eq(distances.size(), 1, "no signal when the distance did not change")
	assert_true(controller.is_dirty())
	assert_eq(controller.save_if_dirty(), OK)
	assert_false(controller.is_dirty())
	assert_true(FileAccess.file_exists(FILE))
	var again: UserSettingsController = _controller(FILE)
	assert_eq(again.current.keys["drop_key"], KEY_BACKSPACE, "loaded at start")
	assert_eq(again.presentation_settings().drop_key, KEY_BACKSPACE)
	assert_true(is_equal_approx(again.camera_settings().camera_distance_m, 9.0))
	assert_false(again.combat_feel_settings().shake_enabled)
	again.reset_section(UserSettings.Section.CONTROLS)
	assert_eq(again.presentation_settings().drop_key, KEY_Q, "기본값으로 되돌리기")
	assert_eq(ClientInputActions.bound_key(ClientInputActions.DROP), KEY_Q)

	var memory_only: UserSettingsController = _controller("")
	memory_only.current.fov_deg = 60.0
	memory_only.commit(UserSettings.Section.CAMERA)
	_remove_files()
	assert_eq(memory_only.save_if_dirty(), OK)
	assert_false(DirAccess.dir_exists_absolute(FOLDER), "no file without a path")


func test_without_a_display_no_file_is_used() -> void:
	assert_eq(UserSettingsController.resolve_path("user://settings.cfg", false, ""), "", "headless: no file")
	assert_eq(UserSettingsController.resolve_path("user://settings.cfg", false, "user://other.cfg"), "")
	assert_eq(UserSettingsController.resolve_path("user://settings.cfg", true, ""), "user://settings.cfg")
	assert_eq(UserSettingsController.resolve_path("user://settings.cfg", true, "none"), "")
	assert_eq(UserSettingsController.resolve_path("user://settings.cfg", true, "user://capture.cfg"), "user://capture.cfg")
	assert_eq(GameLogger.captured_lines().size(), 0)
	assert_eq(UserSettingsController.resolve_path("user://settings.cfg", true, "C:/somewhere.cfg"), "user://settings.cfg")
	assert_eq(UserSettingsController.resolve_path("user://settings.cfg", true, "user://../x.cfg"), "user://settings.cfg")
	assert_eq(_warnings().count("[WARNING]"), 2)
	# The tests run headless: the client controller has no file.
	var client: UserSettingsController = UserSettingsController.for_client(CameraSettings.load_or_default(), ClientPresentationSettings.load_or_default(), CombatFeelSettings.load_or_default())
	assert_eq(client.path, "")
	assert_false(client.applier.has_display)


func test_headless_changes_no_window_renderer_audio_or_ui_scale() -> void:
	var root: Window = tree.root
	var mode: Window.Mode = root.mode
	var size: Vector2i = root.size
	var scale_3d: float = root.scaling_3d_scale
	var msaa: Viewport.MSAA = root.msaa_3d
	var content_scale: float = root.content_scale_factor
	var max_fps: int = Engine.max_fps
	var bus_count: int = AudioServer.bus_count
	var master_db: float = AudioServer.get_bus_volume_db(0)
	var controller: UserSettingsController = _controller()
	var camera: Camera3D = Camera3D.new()
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.shadow_enabled = true
	controller.current.copy_from(_changed())
	controller.attach(camera, sun, null, root)
	for section: int in UserSettings.Section.values():
		controller.commit(section as UserSettings.Section)
	assert_eq(root.mode, mode, "window mode")
	assert_eq(root.size, size, "window size")
	assert_eq(root.scaling_3d_scale, scale_3d, "render scale")
	assert_eq(root.msaa_3d, msaa, "MSAA")
	assert_eq(root.content_scale_factor, content_scale, "UI scale")
	assert_eq(Engine.max_fps, max_fps, "frame limit")
	assert_eq(AudioServer.bus_count, bus_count, "no bus added")
	assert_eq(AudioServer.get_bus_volume_db(0), master_db, "master volume")
	assert_true(sun.shadow_enabled, "shadows")
	# What does not need a display still applies.
	assert_true(is_equal_approx(camera.fov, 82.0), "field of view")
	assert_true(is_equal_approx(controller.camera_settings().camera_distance_m, 8.5))
	camera.free()
	sun.free()


func test_shadows_off_is_for_lamps_and_blasts_too() -> void:
	var window: Window = Window.new()
	var usual: int = tree.root.positional_shadow_atlas_size
	var applier: UserSettingsApplier = _controller().applier
	applier.window = window
	applier._apply_shadows(UserSettings.ShadowQuality.OFF)
	assert_eq(window.positional_shadow_atlas_size, 0, "no room for shadows: none drawn")
	for quality: UserSettings.ShadowQuality in [UserSettings.ShadowQuality.LOW, UserSettings.ShadowQuality.HIGH]:
		applier._apply_shadows(quality)
		assert_eq(window.positional_shadow_atlas_size, usual, "as the project has it")
	assert_true(usual > 0)
	window.free()


func test_ui_scale_window_sizes_command_line_and_buses() -> void:
	var canvas: Vector2 = Vector2(1120.0, 630.0)
	assert_true(is_equal_approx(UserSettingsApplier.effective_ui_scale(0.8, Vector2i(1280, 720), canvas), 0.8), "smaller always as chosen")
	assert_true(is_equal_approx(UserSettingsApplier.effective_ui_scale(1.5, Vector2i(1280, 720), canvas), 1280.0 / 1120.0), "limited so the HUD keeps 1120 px")
	assert_true(is_equal_approx(UserSettingsApplier.effective_ui_scale(1.5, Vector2i(1920, 1080), canvas), 1.5))
	assert_true(is_equal_approx(UserSettingsApplier.effective_ui_scale(1.3, Vector2i(800, 600), canvas), 1.0), "never below 1 because of the limit")
	var project: Vector2i = Vector2i(1280, 720)
	assert_false(UserSettingsApplier.window_chosen_outside(project, Window.MODE_WINDOWED, project, Window.MODE_WINDOWED), "as the project opens it")
	assert_true(UserSettingsApplier.window_chosen_outside(Vector2i(1920, 1080), Window.MODE_WINDOWED, project, Window.MODE_WINDOWED), "--resolution")
	assert_true(UserSettingsApplier.window_chosen_outside(project, Window.MODE_FULLSCREEN, project, Window.MODE_WINDOWED), "--fullscreen")
	assert_eq(UserSettingsApplier.project_window_size(), Vector2i(1280, 720), "this project's window")
	assert_eq(UserSettingsApplier.project_window_mode(), Window.MODE_WINDOWED)
	var menu: SettingsMenuSettings = _menu()
	var small: Array[Vector2i] = UserSettingsApplier.window_sizes_for(menu, Vector2i(1600, 900), Vector2i(1280, 720))
	var fitting: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900)]
	assert_eq(small, fitting, "sizes that fit the screen")
	var odd: Array[Vector2i] = UserSettingsApplier.window_sizes_for(menu, Vector2i(1600, 900), Vector2i(1000, 700))
	assert_eq(odd[odd.size() - 1], Vector2i(1000, 700), "the current odd size stays choosable")
	assert_eq(UserSettingsApplier.msaa_of(UserSettings.AntiAliasing.MSAA_4X), Viewport.MSAA_4X)
	assert_eq(UserSettingsApplier.msaa_of(UserSettings.AntiAliasing.FXAA), Viewport.MSAA_DISABLED)
	# A missing bus is made, sending to Master; a zero volume mutes it.
	var bus_name: StringName = &"SettingsTestBus"
	assert_eq(AudioServer.get_bus_index(bus_name), -1)
	var index: int = UserSettingsApplier.ensure_bus(bus_name)
	assert_eq(AudioServer.get_bus_index(bus_name), index)
	assert_eq(UserSettingsApplier.ensure_bus(bus_name), index, "made once")
	assert_eq(AudioServer.get_bus_send(index), &"Master")
	UserSettingsApplier.set_bus_volume(index, 0.5)
	assert_true(absf(AudioServer.get_bus_volume_db(index) - linear_to_db(0.5)) < 0.01)
	assert_false(AudioServer.is_bus_mute(index))
	UserSettingsApplier.set_bus_volume(index, 0.0)
	assert_true(AudioServer.is_bus_mute(index))
	AudioServer.remove_bus(index)
