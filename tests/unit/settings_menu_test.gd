extends TestCase
## The settings screen on its own (docs/11 §22.1): what the menu key does
## (open, close, cancel a key capture, wait while another panel uses it),
## game input off while it is open and while the closing key is still held,
## changing a key through the screen (refusals say why), the per-tab reset,
## the widgets changing the settings, and saving when it closes.
## The screen inside a running client view: settings_menu_view_test.gd.

const FOLDER: String = "user://settings_menu_test"
const FILE: String = FOLDER + "/settings.cfg"

var _menu: SettingsMenu = null
var _controller: UserSettingsController = null
var _taken: bool = false
var _opened: int = 0
var _closed: int = 0


func before_each() -> void:
	GameLogger.set_capture(true)
	_remove_files()
	_taken = false
	_opened = 0
	_closed = 0
	_controller = UserSettingsController.new(SettingsMenuSettings.new(), CameraSettings.new(), ClientPresentationSettings.new(), CombatFeelSettings.new(), FILE, false)
	_menu = SettingsMenu.instantiate()
	tree.root.add_child(_menu)
	_menu.setup(_controller, func() -> bool: return _taken)
	_menu.opened.connect(func() -> void: _opened += 1)
	_menu.closed.connect(func() -> void: _closed += 1)


func after_each() -> void:
	if _menu != null and is_instance_valid(_menu):
		_menu.free()
	_menu = null
	_controller = null
	Input.parse_input_event(_release_event(KEY_ESCAPE))
	Input.flush_buffered_events()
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


func _key_event(key: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	return event


func _release_event(key: Key) -> InputEventKey:
	var event: InputEventKey = _key_event(key)
	event.pressed = false
	return event


## A key press as the screen's own input callbacks get it: _input() first
## while it is open, _unhandled_input() otherwise.
func _press(key: Key) -> bool:
	if _menu.is_open():
		return _menu.handle_key_event(_key_event(key), false)
	return _menu.handle_key_event(_key_event(key), true)


func _row(id: String) -> Node:
	return _menu.find_child(SettingsMenu.ROW_PREFIX + id, true, false)


# ------------------------------------------------------------ the menu key

func test_what_the_menu_key_does() -> void:
	var open: SettingsMenu.EscAction = SettingsMenu.EscAction.OPEN
	var close: SettingsMenu.EscAction = SettingsMenu.EscAction.CLOSE
	assert_eq(SettingsMenu.esc_action(false, false, false), open)
	assert_eq(SettingsMenu.esc_action(false, false, true), SettingsMenu.EscAction.NONE, "another panel uses the key")
	assert_eq(SettingsMenu.esc_action(true, false, false), close)
	assert_eq(SettingsMenu.esc_action(true, false, true), close, "an open screen always closes")
	assert_eq(SettingsMenu.esc_action(true, true, false), SettingsMenu.EscAction.CANCEL_CAPTURE)
	assert_false(SettingsMenu.other_panel_takes_key(false, false, KEY_ESCAPE, KEY_ESCAPE))
	assert_true(SettingsMenu.other_panel_takes_key(true, false, KEY_ESCAPE, KEY_ESCAPE), "the character creation screen keeps Esc")
	assert_true(SettingsMenu.other_panel_takes_key(false, true, KEY_ESCAPE, KEY_ESCAPE), "Esc ends a conversation first")
	assert_false(SettingsMenu.other_panel_takes_key(false, true, KEY_BACKSPACE, KEY_ESCAPE), "a conversation ended by another key does not")


func test_esc_opens_and_closes_and_waits_while_another_panel_uses_it() -> void:
	assert_false(_menu.is_open())
	assert_false(_menu.visible)
	assert_false(_menu.blocks_game_input())
	assert_false(_menu.handle_key_event(_key_event(KEY_ESCAPE), false), "a closed screen opens only from unhandled input")
	assert_false(_press(KEY_W), "other keys pass")
	assert_true(_press(KEY_ESCAPE))
	assert_true(_menu.is_open())
	assert_true(_menu.visible)
	assert_eq(_opened, 1)
	assert_true(_menu.blocks_game_input())
	assert_false(_menu.handle_key_event(_key_event(KEY_ESCAPE), true), "an open screen closes only from _input")
	assert_true(_press(KEY_ESCAPE))
	assert_false(_menu.is_open())
	assert_false(_menu.visible)
	assert_eq(_closed, 1)
	assert_false(_menu.blocks_game_input(), "Esc is not physically held here")
	_taken = true
	assert_false(_press(KEY_ESCAPE), "the conversation or the creation screen uses Esc")
	assert_false(_menu.is_open())
	_taken = false
	var echo: InputEventKey = _key_event(KEY_ESCAPE)
	echo.echo = true
	assert_false(_menu.handle_key_event(echo, true), "a held key's repeats do nothing")
	_menu.open()
	_menu.open()
	assert_eq(_opened, 2, "opening an open screen does nothing")
	_menu.close()
	_menu.close()
	assert_eq(_closed, 2)


func test_game_input_stays_off_until_the_closing_key_is_released() -> void:
	# Through the engine's input: the press reaches _unhandled_input() and
	# opens the screen; the next press reaches _input() and closes it.
	Input.parse_input_event(_key_event(KEY_ESCAPE))
	Input.flush_buffered_events()
	assert_true(_menu.is_open(), "Esc opened the screen")
	Input.parse_input_event(_release_event(KEY_ESCAPE))
	Input.flush_buffered_events()
	assert_true(_menu.is_open())
	Input.parse_input_event(_key_event(KEY_ESCAPE))
	Input.flush_buffered_events()
	assert_false(_menu.is_open(), "Esc closed it")
	assert_true(Input.is_physical_key_pressed(KEY_ESCAPE))
	assert_true(_menu.blocks_game_input(), "the closing press must not reach the game's own Esc use")
	Input.parse_input_event(_release_event(KEY_ESCAPE))
	Input.flush_buffered_events()
	assert_false(_menu.blocks_game_input(), "released: game input is back")


# ------------------------------------------------------------ keys

func test_a_key_is_changed_through_the_screen() -> void:
	_menu.open()
	assert_eq(_menu.key_button_text("drop_key"), "Q")
	_menu.begin_key_capture("drop_key")
	assert_true(_menu.is_capturing_key())
	assert_eq(_menu.capturing_setting(), "drop_key")
	assert_contains(_menu.key_button_text("drop_key"), "새 키를 누르세요")
	assert_true(_press(KEY_BACKSPACE))
	assert_false(_menu.is_capturing_key())
	assert_eq(_controller.current.keys["drop_key"], KEY_BACKSPACE)
	assert_eq(_controller.presentation_settings().drop_key, KEY_BACKSPACE)
	var backspace: String = KeyBindingCatalog.key_label(KEY_BACKSPACE)
	assert_eq(_menu.key_button_text("drop_key"), backspace)
	assert_contains(_menu.message_text(), "'내려놓기'를 Q에서 %s 키로 바꿨습니다." % backspace)
	assert_eq(ClientInputActions.bound_key(ClientInputActions.DROP), KEY_BACKSPACE, "the game's input follows")


func test_refused_keys_say_why_and_change_nothing() -> void:
	_menu.open()
	_menu.begin_key_capture("drop_key")
	_press(KEY_W)
	assert_eq(_controller.current.keys["drop_key"], KEY_Q)
	assert_eq(_menu.key_button_text("drop_key"), "Q")
	assert_contains(_menu.message_text(), "W 키는 이미 '앞으로'에 쓰고 있습니다")
	_menu.begin_key_capture("consume_key")
	_press(KEY_7)
	assert_eq(_controller.current.keys["consume_key"], KEY_F)
	assert_contains(_menu.message_text(), "숫자 1~9")
	_menu.begin_key_capture("consume_key")
	_press(KEY_META)
	assert_eq(_controller.current.keys["consume_key"], KEY_F)
	assert_contains(_menu.message_text(), "Windows")
	assert_false(_controller.is_dirty(), "nothing changed")
	assert_true(_menu.is_open(), "a refusal keeps the screen open")


func test_esc_during_a_capture_cancels_it_and_keeps_the_screen_open() -> void:
	_menu.open()
	_menu.begin_key_capture("pickup_key")
	assert_true(_press(KEY_ESCAPE))
	assert_false(_menu.is_capturing_key())
	assert_true(_menu.is_open(), "Esc cancelled the capture only")
	assert_eq(_controller.current.keys["pickup_key"], KEY_E)
	assert_eq(_menu.key_button_text("pickup_key"), "E")
	assert_contains(_menu.message_text(), "취소")
	assert_true(_press(KEY_ESCAPE))
	assert_false(_menu.is_open(), "the next Esc closes")
	# The conversation end key may stay Esc: capturing it, Esc still cancels.
	_menu.open()
	_menu.begin_key_capture("npc_talk_end_key")
	_press(KEY_ESCAPE)
	assert_eq(_controller.current.keys["npc_talk_end_key"], KEY_ESCAPE)
	assert_true(_menu.is_open())


func test_closing_or_switching_tabs_ends_a_capture() -> void:
	_menu.open()
	_menu.begin_key_capture("drop_key")
	_menu.show_section(UserSettings.Section.CAMERA)
	assert_false(_menu.is_capturing_key(), "another tab")
	assert_eq(_menu.key_button_text("drop_key"), "Q")
	_menu.show_section(UserSettings.Section.CONTROLS)
	_menu.begin_key_capture("drop_key")
	_menu.close()
	assert_false(_menu.is_capturing_key(), "closed")
	_menu.open()
	_press(KEY_H)
	assert_eq(_controller.current.keys["drop_key"], KEY_Q, "a key after closing is no capture")


# ------------------------------------------------------------ values

func test_widgets_change_the_settings_and_reset_one_tab() -> void:
	_menu.open()
	var fov: HSlider = _row("fov").get_node("Slider") as HSlider
	fov.value = 80.0
	assert_true(is_equal_approx(_controller.current.fov_deg, 80.0))
	assert_eq((_row("fov").get_node("Value") as Label).text, "80°")
	var shake: CheckBox = _row("shake").get_node("Check") as CheckBox
	shake.button_pressed = false
	assert_false(_controller.current.camera_shake)
	assert_false(_controller.combat_feel_settings().shake_enabled)
	var invert: CheckBox = _row("invert_y").get_node("Check") as CheckBox
	invert.button_pressed = true
	assert_true(_controller.current.invert_y)
	var shadows: OptionButton = _row("shadows").get_node("Option") as OptionButton
	shadows.select(0)
	shadows.item_selected.emit(0)
	assert_eq(_controller.current.shadow_quality, UserSettings.ShadowQuality.OFF)
	var music: HSlider = _row("music_volume").get_node("Slider") as HSlider
	music.value = 0.3
	assert_true(is_equal_approx(_controller.current.music_volume, 0.3))
	assert_eq((_row("music_volume").get_node("Value") as Label).text, "30%")
	var sensitivity: HSlider = _row("sensitivity").get_node("Slider") as HSlider
	assert_eq((_row("sensitivity").get_node("Value") as Label).text, "×1.00", "the shipped sensitivity is ×1")
	assert_true(sensitivity.min_value < _controller.defaults.mouse_sensitivity and sensitivity.max_value > _controller.defaults.mouse_sensitivity, "in the middle of the slider")
	# Reset the camera tab: only its values.
	_menu.show_section(UserSettings.Section.CAMERA)
	_menu.reset_current_section()
	assert_true(is_equal_approx(_controller.current.fov_deg, _controller.defaults.fov_deg))
	assert_true(_controller.current.camera_shake)
	assert_true(is_equal_approx(fov.value, _controller.defaults.fov_deg), "the slider shows it")
	assert_true(shake.button_pressed)
	assert_true(_controller.current.invert_y, "the controls tab is untouched")
	assert_eq(_controller.current.shadow_quality, UserSettings.ShadowQuality.OFF, "the display tab is untouched")
	assert_contains(_menu.message_text(), "'카메라' 탭을 기본값으로 되돌렸습니다.")
	# Reset the controls tab, keys included.
	_controller.try_bind_key("drop_key", KEY_BACKSPACE)
	_menu.show_section(UserSettings.Section.CONTROLS)
	_menu.reset_current_section()
	assert_false(_controller.current.invert_y)
	assert_eq(_controller.current.keys["drop_key"], KEY_Q)
	assert_eq(_menu.key_button_text("drop_key"), "Q")


func test_the_screen_lists_every_key_and_section() -> void:
	for setting: String in KeyBindingCatalog.setting_names():
		var row: Node = _menu.find_child(SettingsMenu.KEY_ROW_PREFIX + setting, true, false)
		assert_not_null(row, "a row for " + setting)
		assert_eq(_menu.key_button_text(setting), KeyBindingCatalog.key_label(_controller.current.keys[setting]))
	var tabs: TabContainer = _menu.find_child(SettingsMenu.NODE_TABS, true, false) as TabContainer
	assert_eq(tabs.get_tab_count(), SettingsMenu.SECTION_TITLES.size())
	for index: int in tabs.get_tab_count():
		assert_eq(tabs.get_tab_title(index), SettingsMenu.SECTION_TITLES[index])
	for id: String in ["sensitivity", "invert_y", "invert_x", "fov", "distance", "shake", "window_mode", "window_size", "vsync", "frame_limit", "render_scale", "shadows", "ssao", "anti_aliasing", "master_volume", "effects_volume", "music_volume", "ui_scale"]:
		assert_not_null(_row(id), "a row for " + id)
	var note: Label = _menu.find_child("WorldNote", true, false) as Label
	assert_eq(note.text, SettingsMenu.WORLD_KEEPS_RUNNING_TEXT, "the screen says the world keeps running")


func test_closing_saves_what_changed() -> void:
	_menu.open()
	(_row("fov").get_node("Slider") as HSlider).value = 70.0
	_controller.try_bind_key("drop_key", KEY_BACKSPACE)
	assert_false(FileAccess.file_exists(FILE), "saved when the screen closes, not on every change")
	_menu.close()
	assert_true(FileAccess.file_exists(FILE))
	var loaded: UserSettings = UserSettings.load_from(FILE, _controller.defaults, _controller.menu, CameraSettings.new())
	assert_true(is_equal_approx(loaded.fov_deg, 70.0))
	assert_eq(loaded.keys["drop_key"], KEY_BACKSPACE)
	assert_false(_controller.is_dirty())
