class_name SettingsMenu
extends Control
## The settings screen (docs/11 §22, user request 2026-12-05 "설정기능도
## 만들어주고"): 조작, 카메라, 화면, 소리, 글자·UI. Each change is applied at
## once through UserSettingsController and saved when the screen closes.
##
## Opening: the menu key (Esc) opens and closes it when no other panel uses
## that key at the moment (esc_action(); a conversation whose end key is Esc
## is ended first, the character creation screen keeps Esc). While it is open
## the owner (ClientView) frees the mouse and sends no game input; the world
## keeps running (multiplayer, no pause), which the header says.
##
## Client only. Built in code from SettingsMenuSettings so tests and tools
## find the widgets by the node names below.

signal opened
signal closed

## What the menu key does now.
enum EscAction { NONE, OPEN, CLOSE, CANCEL_CAPTURE }

const SCENE_PATH: String = "res://scenes/ui/settings_menu.tscn"
## Tab order = UserSettings.Section order.
const SECTION_TITLES: PackedStringArray = ["조작", "카메라", "화면", "소리", "글자·UI"]
const NODE_PANEL: String = "Panel"
const NODE_TABS: String = "Tabs"
const NODE_MESSAGE: String = "Message"
const NODE_RESET: String = "ResetButton"
const NODE_CLOSE: String = "CloseButton"
const KEY_ROW_PREFIX: String = "Key_"
const NODE_KEY_BUTTON: String = "KeyButton"
const ROW_PREFIX: String = "Row_"
const WORLD_KEEPS_RUNNING_TEXT: String = "멀티플레이라 이 화면을 연 동안에도 게임은 멈추지 않습니다."
const CAPTURE_TEXT: String = "새 키를 누르세요"
const PERCENT: float = 100.0

var _controller: UserSettingsController = null
var _menu: SettingsMenuSettings = null
## Returns true while another panel uses the menu key (see esc_action()).
var _menu_key_taken: Callable = Callable()
var _open: bool = false
## The key setting waiting for a key ("" = none).
var _capturing: String = ""
## After the menu key closed the screen, game input stays off until that key
## is released (otherwise the same press would reach the game's own Esc use).
var _held_key: Key = KEY_NONE
## Widgets that show a value, refreshed from the settings by _refresh().
var _widgets: Dictionary[String, Control] = {}
var _value_labels: Dictionary[String, Label] = {}
var _key_buttons: Dictionary[String, Button] = {}
var _ui_scale_dragging: bool = false
var _building: bool = false

var _panel: PanelContainer = null
var _tabs: TabContainer = null
var _message: Label = null
var _reset_button: Button = null
var _close_button: Button = null


## What the menu key does: cancel a key capture, close an open screen, open
## a closed one unless another panel uses the key now.
static func esc_action(menu_open: bool, capturing: bool, taken_by_other_panel: bool) -> EscAction:
	if menu_open:
		return EscAction.CANCEL_CAPTURE if capturing else EscAction.CLOSE
	if taken_by_other_panel:
		return EscAction.NONE
	return EscAction.OPEN


## True while another panel uses the menu key: the character creation screen
## is open, or a conversation is open and its end key is the menu key (the
## conversation is ended first; the next press opens the screen).
static func other_panel_takes_key(creation_open: bool, talking: bool, talk_end_key: Key, menu_key: Key) -> bool:
	return creation_open or (talking and talk_end_key == menu_key)


## Instantiates the screen scene (null and an error when it cannot).
static func instantiate() -> SettingsMenu:
	var scene: PackedScene = load(SCENE_PATH) as PackedScene
	var screen: SettingsMenu = scene.instantiate() as SettingsMenu if scene != null else null
	if screen == null:
		GameLogger.error("settings", "settings screen scene does not load", {"path": SCENE_PATH, "operation": "settings_menu_instantiate"})
	return screen


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_layout_panel)


## Builds the screen for `controller`. `menu_key_taken` (no arguments,
## returns bool) says whether another panel uses the menu key now.
func setup(controller: UserSettingsController, menu_key_taken: Callable = Callable()) -> void:
	_controller = controller
	_menu = controller.menu
	_menu_key_taken = menu_key_taken
	theme = SettingsMenuTheme.build(_menu)
	_build()
	_controller.changed.connect(_on_settings_changed)
	_refresh()
	_layout_panel()


func is_open() -> bool:
	return _open


## True while game input must stay off: the screen is open, or the menu key
## that closed it is still held.
func blocks_game_input() -> bool:
	if _open:
		return true
	if _held_key != KEY_NONE and Input.is_physical_key_pressed(_held_key):
		return true
	_held_key = KEY_NONE
	return false


func is_capturing_key() -> bool:
	return not _capturing.is_empty()


## The key setting waiting for a key ("" = none).
func capturing_setting() -> String:
	return _capturing


func open() -> void:
	if _open or _controller == null:
		return
	_open = true
	_held_key = KEY_NONE
	_refresh()
	_set_message("", false)
	visible = true
	_layout_panel()
	opened.emit()


## Closes the screen (ending a key capture) and saves what changed.
func close() -> void:
	if not _open:
		return
	_end_capture()
	_open = false
	visible = false
	_controller.save_if_dirty()
	closed.emit()


## Shows the tab of `section` (UserSettings.Section).
func show_section(section: int) -> void:
	if _tabs != null and section >= 0 and section < _tabs.get_tab_count():
		_tabs.current_tab = section


func current_section() -> int:
	return _tabs.current_tab if _tabs != null else 0


## The message line (key refusals, what changed).
func message_text() -> String:
	return _message.text if _message != null else ""


## Text of the key button of `setting` ("" when there is none).
func key_button_text(setting: String) -> String:
	return _key_buttons[setting].text if _key_buttons.has(setting) else ""


## The menu key or a key capture, as a key event would do it. Returns true
## when the event was used. ClientView never calls this; _input() and
## _unhandled_input() do, and tests may.
func handle_key_event(event: InputEventKey, unhandled: bool) -> bool:
	if event == null or not event.pressed or event.echo or _controller == null:
		return false
	var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if not _capturing.is_empty():
		if unhandled:
			return false
		if key == _menu.menu_key:
			_end_capture()
			_set_message("키 바꾸기를 취소했습니다.", false)
		else:
			_finish_capture(key)
		return true
	if key != _menu.menu_key:
		return false
	var taken: bool = _menu_key_taken.is_valid() and bool(_menu_key_taken.call())
	match esc_action(_open, false, taken):
		EscAction.CLOSE:
			if unhandled:
				return false
			close()
			_held_key = key
			return true
		EscAction.OPEN:
			if not unhandled:
				return false
			open()
			return true
	return false


## Starts waiting for a key for `setting`.
func begin_key_capture(setting: String) -> void:
	if not _key_buttons.has(setting):
		return
	_end_capture()
	_capturing = setting
	_key_buttons[setting].text = CAPTURE_TEXT
	_key_buttons[setting].add_theme_color_override(&"font_color", _menu.accent_color)
	_set_message("'%s'에 쓸 키를 누르세요. Esc를 누르면 그대로 둡니다." % KeyBindingCatalog.label_of(setting), false)


## "기본값으로 되돌리기" for the shown tab.
func reset_current_section() -> void:
	_end_capture()
	_controller.reset_section(current_section() as UserSettings.Section)
	_set_message("'%s' 탭을 기본값으로 되돌렸습니다." % SECTION_TITLES[current_section()], false)


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and handle_key_event(event as InputEventKey, false):
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and not _capturing.is_empty():
		# A click elsewhere ends the capture; the click itself still works.
		_end_capture()
		_set_message("키 바꾸기를 취소했습니다.", false)


func _unhandled_input(event: InputEvent) -> void:
	if _open:
		return
	if event is InputEventKey and handle_key_event(event as InputEventKey, true):
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if _controller != null:
		_controller.save_if_dirty()


# ------------------------------------------------------------ building

func _build() -> void:
	_building = true
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = _menu.dim_color
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.name = NODE_PANEL
	add_child(_panel)
	var layout: VBoxContainer = VBoxContainer.new()
	layout.add_theme_constant_override(&"separation", 12)
	_panel.add_child(layout)
	layout.add_child(_build_header())
	_tabs = TabContainer.new()
	_tabs.name = NODE_TABS
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(func(_tab: int) -> void:
		_end_capture()
		_set_message("", false))
	layout.add_child(_tabs)
	_add_tab(SECTION_TITLES[UserSettings.Section.CONTROLS], _build_controls())
	_add_tab(SECTION_TITLES[UserSettings.Section.CAMERA], _build_camera())
	_add_tab(SECTION_TITLES[UserSettings.Section.DISPLAY], _build_display())
	_add_tab(SECTION_TITLES[UserSettings.Section.SOUND], _build_sound())
	_add_tab(SECTION_TITLES[UserSettings.Section.UI], _build_ui())
	layout.add_child(_build_footer())
	_building = false


func _build_header() -> Control:
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 16)
	var title: Label = Label.new()
	title.name = "Title"
	title.text = "설정"
	title.theme_type_variation = SettingsMenuTheme.TITLE
	header.add_child(title)
	var note: Label = Label.new()
	note.name = "WorldNote"
	note.text = WORLD_KEEPS_RUNNING_TEXT
	note.theme_type_variation = SettingsMenuTheme.NOTE
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(note)
	return header


func _build_footer() -> Control:
	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 12)
	_message = Label.new()
	_message.name = NODE_MESSAGE
	_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(0.0, float(_menu.body_font_size) * 2.6)
	footer.add_child(_message)
	_reset_button = Button.new()
	_reset_button.name = NODE_RESET
	_reset_button.text = "이 탭 기본값으로"
	_reset_button.tooltip_text = "지금 보고 있는 탭의 값만 처음 값으로 되돌립니다."
	_reset_button.pressed.connect(reset_current_section)
	footer.add_child(_reset_button)
	_close_button = Button.new()
	_close_button.name = NODE_CLOSE
	_close_button.text = "닫기 (Esc)"
	_close_button.pressed.connect(close)
	footer.add_child(_close_button)
	return footer


func _add_tab(title: String, content: Control) -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Tab%d" % _tabs.get_tab_count()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin: MarginContainer = MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(StringName(side), 14)
	margin.add_child(content)
	scroll.add_child(margin)
	_tabs.add_child(scroll)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, title)


func _new_section() -> VBoxContainer:
	var rows: VBoxContainer = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override(&"separation", 8)
	return rows


func _build_controls() -> Control:
	var rows: VBoxContainer = _new_section()
	var base: float = _controller.defaults.mouse_sensitivity
	_add_slider(rows, "sensitivity", "마우스 감도", base * _menu.sensitivity_min_scale, base * _menu.sensitivity_max_scale, base * _menu.sensitivity_step_scale,
		func(value: float) -> void: _change(UserSettings.Section.CONTROLS, func() -> void: _controller.current.mouse_sensitivity = value),
		func(value: float) -> String: return "×%.2f" % (value / base))
	_add_check(rows, "invert_y", "상하 반전", "마우스를 위로 밀면 카메라가 아래를 봅니다",
		func(on: bool) -> void: _change(UserSettings.Section.CONTROLS, func() -> void: _controller.current.invert_y = on))
	_add_check(rows, "invert_x", "좌우 반전", "마우스를 오른쪽으로 밀면 카메라가 왼쪽으로 돕니다",
		func(on: bool) -> void: _change(UserSettings.Section.CONTROLS, func() -> void: _controller.current.invert_x = on))
	rows.add_child(_heading("키 바꾸기"))
	rows.add_child(_note("바꿀 조작의 버튼을 누른 뒤 새 키를 누르세요. Esc를 누르면 취소합니다. 한 키는 한 조작에만 쓸 수 있습니다."))
	for group: String in KeyBindingCatalog.groups():
		rows.add_child(_subheading(group))
		for setting: String in KeyBindingCatalog.setting_names():
			if KeyBindingCatalog.group_of(setting) == group:
				_add_key_row(rows, setting)
	rows.add_child(_subheading("바꿀 수 없는 키"))
	rows.add_child(_fixed_row("공격", "마우스 왼쪽 버튼"))
	rows.add_child(_fixed_row("대화 답 고르기", "숫자 1~9"))
	rows.add_child(_fixed_row("카메라 줌", "마우스 휠"))
	rows.add_child(_fixed_row("설정 화면 열기·닫기", KeyBindingCatalog.key_label(_menu.menu_key)))
	return rows


func _build_camera() -> Control:
	var rows: VBoxContainer = _new_section()
	_add_slider(rows, "fov", "시야각", _menu.fov_min_deg, _menu.fov_max_deg, _menu.fov_step_deg,
		func(value: float) -> void: _change(UserSettings.Section.CAMERA, func() -> void: _controller.current.fov_deg = value),
		func(value: float) -> String: return "%d°" % roundi(value))
	rows.add_child(_note("세로 시야각입니다. 넓히면 주변이 더 보이고 가운데가 작아집니다."))
	var camera: CameraSettings = _controller.camera_settings()
	_add_slider(rows, "distance", "카메라 기본 거리", camera.min_camera_distance_m, camera.max_camera_distance_m, _menu.camera_distance_step_m,
		func(value: float) -> void: _change(UserSettings.Section.CAMERA, func() -> void: _controller.current.camera_distance_m = value),
		func(value: float) -> String: return "%.1f m" % value)
	rows.add_child(_note("휠로 %.0f~%.0f m 사이에서 당기고 밀 수 있고, 이 값을 바꾸면 지금 거리도 이 값이 됩니다." % [camera.min_camera_distance_m, camera.max_camera_distance_m]))
	_add_check(rows, "shake", "전투 화면 흔들림", "때리거나 맞을 때 화면이 짧게 흔들립니다",
		func(on: bool) -> void: _change(UserSettings.Section.CAMERA, func() -> void: _controller.current.camera_shake = on))
	return rows


func _build_display() -> Control:
	var rows: VBoxContainer = _new_section()
	_add_option(rows, "window_mode", "창 모드", PackedStringArray(["창", "전체 화면", "테두리 없는 전체 화면"]),
		func(index: int) -> void: _change(UserSettings.Section.DISPLAY, func() -> void: _controller.current.window_mode = index as UserSettings.WindowMode))
	_add_option(rows, "window_size", "창 크기", PackedStringArray(),
		func(index: int) -> void: _change(UserSettings.Section.DISPLAY, func() -> void: _controller.current.window_size = _window_size_at(index)))
	var window_note: Label = _note("")
	window_note.name = "WindowNote"
	rows.add_child(window_note)
	_widgets["window_note"] = window_note
	_add_check(rows, "vsync", "수직 동기화", "화면 찢김을 막고 프레임을 모니터에 맞춥니다",
		func(on: bool) -> void: _change(UserSettings.Section.DISPLAY, func() -> void: _controller.current.vsync = on))
	var limits: PackedStringArray = []
	for limit: int in _menu.frame_limits:
		limits.append("제한 없음" if limit == 0 else "%d FPS" % limit)
	_add_option(rows, "frame_limit", "프레임 제한", limits,
		func(index: int) -> void: _change(UserSettings.Section.DISPLAY, func() -> void: _controller.current.frame_limit = _menu.frame_limits[index]))
	_add_slider(rows, "render_scale", "3D 렌더 배율", _menu.render_scale_min, _menu.render_scale_max, _menu.render_scale_step,
		func(value: float) -> void: _change(UserSettings.Section.DISPLAY, func() -> void: _controller.current.render_scale = value),
		func(value: float) -> String: return "%d%%" % roundi(value * PERCENT))
	rows.add_child(_note("낮추면 3D 화면을 작게 그려 늘립니다. 흐려지는 대신 가벼워집니다. 글자와 HUD는 그대로입니다."))
	_add_option(rows, "shadows", "그림자 품질", PackedStringArray(["끄기", "낮음", "높음"]),
		func(index: int) -> void: _change(UserSettings.Section.DISPLAY, func() -> void: _controller.current.shadow_quality = index as UserSettings.ShadowQuality))
	_add_check(rows, "ssao", "주변광 가림 (SSAO)", "구석과 틈을 어둡게 해 입체감을 줍니다",
		func(on: bool) -> void: _change(UserSettings.Section.DISPLAY, func() -> void: _controller.current.ssao = on))
	_add_option(rows, "anti_aliasing", "안티에일리어싱", PackedStringArray(["끄기", "FXAA", "MSAA 2×", "MSAA 4×"]),
		func(index: int) -> void: _change(UserSettings.Section.DISPLAY, func() -> void: _controller.current.anti_aliasing = index as UserSettings.AntiAliasing))
	return rows


func _build_sound() -> Control:
	var rows: VBoxContainer = _new_section()
	var percent: Callable = func(value: float) -> String: return "%d%%" % roundi(value * PERCENT)
	_add_slider(rows, "master_volume", "전체 음량", 0.0, 1.0, _menu.volume_step,
		func(value: float) -> void: _change(UserSettings.Section.SOUND, func() -> void: _controller.current.master_volume = value), percent)
	_add_slider(rows, "effects_volume", "효과음", 0.0, 1.0, _menu.volume_step,
		func(value: float) -> void: _change(UserSettings.Section.SOUND, func() -> void: _controller.current.effects_volume = value), percent)
	_add_slider(rows, "music_volume", "배경음", 0.0, 1.0, _menu.volume_step,
		func(value: float) -> void: _change(UserSettings.Section.SOUND, func() -> void: _controller.current.music_volume = value), percent)
	rows.add_child(_note("아직 게임에 소리가 없어 바꿔도 들리는 차이가 없습니다. 소리가 들어오면 이 값을 따릅니다."))
	return rows


func _build_ui() -> Control:
	var rows: VBoxContainer = _new_section()
	var on_scale: Callable = func(value: float) -> void:
		if not _ui_scale_dragging:
			_change(UserSettings.Section.UI, func() -> void: _controller.current.ui_scale = value)
	var slider: HSlider = _add_slider(rows, "ui_scale", "글자·UI 크기", _menu.ui_scale_min, _menu.ui_scale_max, _menu.ui_scale_step,
		on_scale, func(value: float) -> String: return "%d%%" % roundi(value * PERCENT))
	# The screen itself grows with the scale: apply when the drag ends.
	slider.drag_started.connect(func() -> void: _ui_scale_dragging = true)
	slider.drag_ended.connect(func(_changed: bool) -> void:
		_ui_scale_dragging = false
		_change(UserSettings.Section.UI, func() -> void: _controller.current.ui_scale = slider.value))
	var applied: Label = _note("")
	applied.name = "UiScaleApplied"
	rows.add_child(applied)
	_widgets["ui_scale_applied"] = applied
	rows.add_child(_note("HUD, 캐릭터 만들기 화면, 이 설정 화면의 글자와 패널을 함께 키우거나 줄입니다. 머리 위 이름표 같은 3D 글자는 바뀌지 않습니다."))
	return rows


# ------------------------------------------------------------ rows

func _row(id: String, title: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = ROW_PREFIX + id
	row.add_theme_constant_override(&"separation", 12)
	var label: Label = Label.new()
	label.name = "Name"
	label.text = title
	label.custom_minimum_size = Vector2(float(_menu.row_label_width_px), 0.0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	return row


func _add_slider(rows: VBoxContainer, id: String, title: String, minimum: float, maximum: float, step: float, on_change: Callable, format: Callable) -> HSlider:
	var row: HBoxContainer = _row(id, title)
	var slider: HSlider = HSlider.new()
	slider.name = "Slider"
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.custom_minimum_size = Vector2(float(_menu.slider_width_px), 0.0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var value_label: Label = Label.new()
	value_label.name = "Value"
	value_label.custom_minimum_size = Vector2(float(_menu.body_font_size) * 5.0, 0.0)
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = str(format.call(value))
		if not _building:
			on_change.call(value))
	row.add_child(slider)
	row.add_child(value_label)
	rows.add_child(row)
	_widgets[id] = slider
	_value_labels[id] = value_label
	value_label.set_meta(&"format", format)
	return slider


func _add_check(rows: VBoxContainer, id: String, title: String, explanation: String, on_change: Callable) -> CheckBox:
	var row: HBoxContainer = _row(id, title)
	var check: CheckBox = CheckBox.new()
	check.name = "Check"
	check.text = explanation
	check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	check.toggled.connect(func(on: bool) -> void:
		if not _building:
			on_change.call(on))
	row.add_child(check)
	rows.add_child(row)
	_widgets[id] = check
	return check


func _add_option(rows: VBoxContainer, id: String, title: String, items: PackedStringArray, on_change: Callable) -> OptionButton:
	var row: HBoxContainer = _row(id, title)
	var option: OptionButton = OptionButton.new()
	option.name = "Option"
	option.custom_minimum_size = Vector2(float(_menu.slider_width_px), 0.0)
	for item: String in items:
		option.add_item(item)
	option.item_selected.connect(func(index: int) -> void:
		if not _building:
			on_change.call(index))
	row.add_child(option)
	rows.add_child(row)
	_widgets[id] = option
	return option


func _add_key_row(rows: VBoxContainer, setting: String) -> void:
	var row: HBoxContainer = _row(setting, KeyBindingCatalog.label_of(setting))
	row.name = KEY_ROW_PREFIX + setting
	var button: Button = Button.new()
	button.name = NODE_KEY_BUTTON
	button.custom_minimum_size = Vector2(float(_menu.key_button_width_px), 0.0)
	button.pressed.connect(func() -> void: begin_key_capture(setting))
	row.add_child(button)
	rows.add_child(row)
	_key_buttons[setting] = button


func _fixed_row(title: String, value: String) -> HBoxContainer:
	var row: HBoxContainer = _row("fixed_" + title, title)
	var label: Label = Label.new()
	label.text = value
	label.theme_type_variation = SettingsMenuTheme.NOTE
	label.custom_minimum_size = Vector2(float(_menu.key_button_width_px), 0.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(label)
	return row


func _heading(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = SettingsMenuTheme.HEADING
	return label


func _subheading(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = SettingsMenuTheme.SUBHEADING
	return label


func _note(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = SettingsMenuTheme.NOTE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(1.0, 0.0)
	return label


# ------------------------------------------------------------ values

## Changes `current` with `edit` and applies its section.
func _change(section: UserSettings.Section, edit: Callable) -> void:
	if _building or _controller == null:
		return
	edit.call()
	_controller.commit(section)


func _on_settings_changed(_section: UserSettings.Section) -> void:
	_refresh()


## Shows the values of the controller's settings without emitting changes.
func _refresh() -> void:
	if _controller == null or _tabs == null:
		return
	_building = true
	var settings: UserSettings = _controller.current
	_set_slider("sensitivity", settings.mouse_sensitivity)
	_set_check("invert_y", settings.invert_y)
	_set_check("invert_x", settings.invert_x)
	for setting: String in _key_buttons:
		if setting != _capturing:
			_key_buttons[setting].text = KeyBindingCatalog.key_label(settings.keys.get(setting, KEY_NONE))
	_set_slider("fov", settings.fov_deg)
	_set_slider("distance", settings.camera_distance_m)
	_set_check("shake", settings.camera_shake)
	_set_option("window_mode", settings.window_mode)
	_refresh_window_sizes(settings)
	_set_check("vsync", settings.vsync)
	_set_option("frame_limit", maxi(0, _menu.frame_limits.find(settings.frame_limit)))
	_set_slider("render_scale", settings.render_scale)
	_set_option("shadows", settings.shadow_quality)
	_set_check("ssao", settings.ssao)
	_set_option("anti_aliasing", settings.anti_aliasing)
	_set_slider("master_volume", settings.master_volume)
	_set_slider("effects_volume", settings.effects_volume)
	_set_slider("music_volume", settings.music_volume)
	if not _ui_scale_dragging:
		_set_slider("ui_scale", settings.ui_scale)
	var applied: Label = _widgets["ui_scale_applied"] as Label
	var effective: float = _controller.effective_ui_scale()
	if is_equal_approx(effective, settings.ui_scale):
		applied.text = "지금 적용: %d%%" % roundi(effective * PERCENT)
	else:
		applied.text = "지금 적용: %d%% (창이 작아 HUD가 겹치지 않는 만큼만 키웠습니다)" % roundi(effective * PERCENT)
	_building = false


func _refresh_window_sizes(settings: UserSettings) -> void:
	var option: OptionButton = _widgets["window_size"] as OptionButton
	var sizes: Array[Vector2i] = _controller.window_sizes()
	option.clear()
	for size: Vector2i in sizes:
		option.add_item("%d × %d" % [size.x, size.y])
	option.select(maxi(0, sizes.find(settings.window_size)))
	option.set_meta(&"sizes", sizes)
	var windowed: bool = settings.window_mode == UserSettings.WindowMode.WINDOWED
	var from_command_line: bool = _controller.applier.window_from_command_line
	option.disabled = not windowed or from_command_line
	var note: Label = _widgets["window_note"] as Label
	if from_command_line:
		note.text = "실행할 때 명령줄로 창 크기나 모드를 정해서, 이번 실행에서는 창 모드와 창 크기가 바뀌지 않습니다."
	elif not windowed:
		note.text = "창 크기는 창 모드에서만 고를 수 있습니다. 전체 화면은 모니터 크기를 씁니다."
	else:
		note.text = "모니터에 들어가는 크기만 보입니다."


func _window_size_at(index: int) -> Vector2i:
	var option: OptionButton = _widgets["window_size"] as OptionButton
	var sizes: Array = option.get_meta(&"sizes", []) as Array
	return sizes[index] if index >= 0 and index < sizes.size() else _controller.current.window_size


func _set_slider(id: String, value: float) -> void:
	var slider: HSlider = _widgets.get(id) as HSlider
	if slider == null:
		return
	slider.set_value_no_signal(value)
	var label: Label = _value_labels.get(id)
	if label != null:
		label.text = str((label.get_meta(&"format") as Callable).call(slider.value))


func _set_check(id: String, on: bool) -> void:
	var check: CheckBox = _widgets.get(id) as CheckBox
	if check != null:
		check.set_pressed_no_signal(on)


func _set_option(id: String, index: int) -> void:
	var option: OptionButton = _widgets.get(id) as OptionButton
	if option != null and index >= 0 and index < option.item_count:
		option.select(index)


# ------------------------------------------------------------ key capture

func _finish_capture(key: Key) -> void:
	var setting: String = _capturing
	var old_key: Key = _controller.current.keys.get(setting, KEY_NONE)
	_end_capture()
	var result: Dictionary = _controller.try_bind_key(setting, key)
	if bool(result["ok"]):
		if old_key == key:
			_set_message("'%s'는 그대로 %s 키입니다." % [KeyBindingCatalog.label_of(setting), KeyBindingCatalog.key_label(key)], false)
		else:
			_set_message("'%s'를 %s에서 %s 키로 바꿨습니다." % [KeyBindingCatalog.label_of(setting), KeyBindingCatalog.key_label(old_key), KeyBindingCatalog.key_label(key)], false)
	else:
		_set_message(str(result["message"]), true)


func _end_capture() -> void:
	if _capturing.is_empty():
		return
	var setting: String = _capturing
	_capturing = ""
	if _key_buttons.has(setting) and _controller != null:
		_key_buttons[setting].text = KeyBindingCatalog.key_label(_controller.current.keys.get(setting, KEY_NONE))
		_key_buttons[setting].remove_theme_color_override(&"font_color")


func _set_message(text: String, warning: bool) -> void:
	if _message == null:
		return
	_message.text = text
	_message.theme_type_variation = SettingsMenuTheme.WARNING if warning else SettingsMenuTheme.NOTE


## Centres the panel at its largest size that leaves the margin free.
func _layout_panel() -> void:
	if _panel == null or _menu == null:
		return
	var margin: float = float(_menu.panel_margin_px)
	var room: Vector2 = Vector2(maxf(size.x - margin * 2.0, 1.0), maxf(size.y - margin * 2.0, 1.0))
	var wanted: Vector2 = Vector2(minf(_menu.panel_max_size.x, room.x), minf(_menu.panel_max_size.y, room.y))
	_panel.size = wanted
	_panel.position = ((size - wanted) * 0.5).floor()
