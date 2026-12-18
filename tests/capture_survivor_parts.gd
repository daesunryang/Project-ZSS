extends "res://tools/capture_view.gd"
## Local part fitting, with no player creation, save or network traffic.
## Set ZSS_PARTS_CONFIG to a JSON object for a reproducible starting view.
## ZSS_CAPTURE_PATH selects a frozen pose and one new PNG instead of live review.

const TABS: PackedStringArray = ["얼굴", "체형", "머리", "옷", "장신구"]
const CLIPS: PackedStringArray = ["idle", "walk", "run", "crouch_walk"]
const MOTIONS: PackedStringArray = ["대기", "걷기", "달리기", "웅크리기"]
const SEXES: PackedStringArray = ["male", "female"]
const NONNEGATIVE: PackedStringArray = ["age", "freckles", "muscle", "fat"]
# Section headings and parameter order are also the scroll focus order.
const GROUPS: Array[Dictionary] = [
	{"얼굴형": ["face_width", "face_length", "cheek", "jaw", "chin"],
	 "눈": ["eye_size", "eye_spacing", "eye_tilt", "eye_height"],
	 "코와 입": ["nose_width", "nose_height", "nose_depth", "mouth_width", "lip_size"],
	 "피부": ["skin", "age", "freckles"]},
	{"체격": ["height", "frame", "fat", "muscle"],
	 "비율": ["shoulders", "arms", "legs", "waist", "hips"]},
	{"머리카락": ["hair", "hair_color"], "눈썹": ["brow", "brow_color"],
	 "수염": ["beard", "beard_color"]},
	{"상의": ["outer", "top", "top_color"], "하의와 신발": ["bottom", "bottom_color", "shoes"]},
	{"머리와 얼굴": ["hat", "glasses", "mask", "ears"], "소지품": ["neck", "bag", "gloves", "wrist"]},
]
const LABELS: Dictionary = {
	"face_width": "얼굴 너비", "face_length": "얼굴 길이", "cheek": "광대", "jaw": "턱 너비", "chin": "턱끝",
	"eye_size": "눈 크기", "eye_spacing": "눈 간격", "eye_tilt": "눈꼬리", "eye_height": "눈 높이",
	"nose_width": "코 너비", "nose_height": "코 위치", "nose_depth": "콧대", "mouth_width": "입 너비",
	"lip_size": "입술 두께", "skin": "피부 밝기", "age": "나이", "freckles": "주근깨",
	"height": "키", "frame": "골격", "fat": "체지방", "muscle": "근육량", "shoulders": "어깨너비",
	"arms": "팔 길이", "legs": "다리 길이", "waist": "허리", "hips": "골반",
	"hair": "모양", "hair_color": "머리색", "brow": "모양", "brow_color": "눈썹 색",
	"beard": "모양", "beard_color": "수염 색", "outer": "겉옷", "top": "상의", "top_color": "상의 색",
	"bottom": "하의", "bottom_color": "하의 색", "shoes": "신발", "hat": "모자", "glasses": "안경",
	"ears": "귀", "mask": "마스크", "bag": "가방", "gloves": "장갑", "wrist": "손목", "neck": "목",
}
const OPTIONS: Dictionary = {
	"hair": {"original":"기본", "crop":"짧은 머리", "long":"긴 머리"},
	"hair_color": {"original":"기본", "brown":"갈색", "blond":"금발", "gray":"회색"},
	"brow": {"original":"기본", "straight":"일자", "arched":"아치"},
	"brow_color": {"original":"기본", "brown":"갈색", "gray":"회색"},
	"beard": {"none":"없음", "stubble":"짧게", "mustache":"콧수염", "full":"덥수룩"},
	"beard_color": {"original":"기본", "brown":"갈색", "gray":"회색"},
	"outer": {"original":"재킷", "none":"없음"}, "top": {"tee":"티셔츠", "hoodie":"후드", "base":"기본 이너"},
	"top_color": {"original":"기본", "olive":"올리브", "blue":"파랑", "red":"빨강", "black":"검정"},
	"bottom": {"original":"긴바지", "shorts":"반바지", "base":"기본 이너"},
	"bottom_color": {"original":"기본", "olive":"올리브", "blue":"파랑", "black":"검정"},
	"shoes": {"original":"기본", "sneakers":"운동화"}, "hat": {"none":"없음", "cap":"캡", "beanie":"비니", "trail":"등산 모자"},
	"glasses": {"none":"없음", "round":"원형", "square":"사각", "sun":"선글라스", "goggles":"고글"}, "mask": {"none":"없음", "cloth":"천 마스크"},
	"bag": {"none":"없음", "pack":"백팩", "sling":"크로스백", "hip":"힙색"}, "gloves": {"none":"없음", "work":"작업 장갑", "half":"반장갑"},
	"wrist": {"none":"없음", "watch":"손목시계", "band":"가죽 팔찌"}, "neck": {"none":"없음", "scarf":"목도리", "chain":"목걸이"},
	"ears": {"none":"없음", "stud":"링 귀걸이"},
}
const ACCENT := Color("f2bd76")
const MUTED := Color("a8b9c7")
const BODY_DISTANCE_M: float = 4.56
const FACE_TARGET_M: float = 1.61
const TURN_DEG: float = 30.0
const SETTLE_FRAMES: int = 40
const POSE_PHASE: float = 0.2

var parts: SurvivorParts
var values: Dictionary = {}
var sex: String = "male"
var tab: int = 0
var clip: String = "idle"
var face: bool = false
var angle: float = 0.0
var _paused: bool = false
var _saved: Dictionary = {"male": {}, "female": {}}
var _world := Node3D.new()
var _camera := Camera3D.new()
var _rows := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _sex_buttons: Array[Button] = []
var _tabs: Array[Button] = []
var _motion_buttons: Array[Button] = []
var _zoom: Button
var _pause: Button
var _sliders: Dictionary[String, HSlider] = {}
var _numbers: Dictionary[String, Button] = {}
var _choices: Dictionary[String, Dictionary] = {}


func _initialize() -> void:
	root.title = "LAST HAVEN   |   생존자 외형"
	_path = OS.get_environment("ZSS_CAPTURE_PATH")
	_build_layout()
	var raw := OS.get_environment("ZSS_PARTS_CONFIG")
	var config: Variant = {} if raw.is_empty() else JSON.parse_string(raw)
	if typeof(config) != TYPE_DICTIONARY or not apply_config(config):
		push_error("[parts] invalid configuration or unavailable model")
		quit(1)
		return
	if _path.is_empty():
		root.window_input.connect(_keyboard)
	elif DisplayServer.get_name() == "headless" or FileAccess.file_exists(_path) or _path.get_extension().to_lower() != "png":
		push_error("[parts] use a window and a new PNG path")
		quit(1)
	else:
		set_paused(true)
		_wait_frames = SETTLE_FRAMES


## Set a complete initial view. Reject stale parameter names instead of showing a false match.
func apply_config(config: Dictionary) -> bool:
	var next_sex := str(config.get("sex", "male"))
	var next_clip := str(config.get("clip", "idle"))
	var next_tab := int(config.get("tab", 0))
	var next_values: Variant = config.get("values", {})
	if not SEXES.has(next_sex) or not CLIPS.has(next_clip) or next_tab < 0 or next_tab >= TABS.size():
		return false
	if typeof(next_values) != TYPE_DICTIONARY:
		return false
	for key: String in next_values:
		if not _valid_value(key, next_values[key]):
			push_error("[parts] invalid option " + key)
			return false
	var normalized: Dictionary = (next_values as Dictionary).duplicate()
	if normalized.get("top", "tee") != "tee" or (normalized.has("top") and not normalized.has("outer")):
		normalized["outer"] = "none"
	if next_sex == "female":
		normalized["beard"] = "none"
	# The same rules as the creation screen and the server (SurvivorLook).
	var checked: ActionResult = SurvivorLook.from_values(next_sex, normalized)
	if not checked.ok:
		push_error("[parts] invalid look: " + checked.reason)
		return false
	if not _load_model(next_sex):
		return false
	values = normalized
	angle = float(config.get("angle", 0.0))
	face = bool(config.get("face", false))
	clip = next_clip
	_update_model()
	select_tab(next_tab)
	_play()
	return true


func _valid_value(key: String, value: Variant) -> bool:
	return LABELS.has(key) and SurvivorLook.is_valid_value(key, value)


func _load_model(next_sex: String) -> bool:
	if parts != null and sex == next_sex:
		return true
	var next := SurvivorParts.create(next_sex)
	if next == null or next.actor == null:
		push_error("[parts] could not create " + next_sex)
		return false
	if parts != null:
		parts.actor.free()
	parts = next
	sex = next_sex
	mount_preview(_world, parts)
	return true


static func mount_preview(parent: Node, model: SurvivorParts) -> void:
	parent.add_child(model.actor)
	# The fitting room owns playback. The gameplay movement timer would
	# switch a newly spawned preview back to idle on its first process tick.
	model.actor.set_process(false)


## Keep each model's edits in memory when switching.
func select_sex(next_sex: String) -> void:
	if not SEXES.has(next_sex) or next_sex == sex:
		_mark(_sex_buttons, SEXES.find(sex))
		return
	_saved[sex] = values
	if not _load_model(next_sex):
		_mark(_sex_buttons, SEXES.find(sex))
		return
	values = _saved[sex]
	_update_model()
	select_tab(tab)
	_play()


## Rebuild only the controls in the selected tab.
func select_tab(index: int) -> void:
	if index < 0 or index >= TABS.size():
		return
	tab = index
	_mark(_tabs, index)
	_mark(_sex_buttons, SEXES.find(sex))
	_sliders.clear()
	_numbers.clear()
	_choices.clear()
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_scroll.scroll_vertical = 0
	for title: String in GROUPS[tab]:
		if sex == "female" and title == "수염":
			continue
		var heading := _label(_rows, title, 14, ACCENT)
		heading.custom_minimum_size.y = 34
		for key: String in GROUPS[tab][title]:
			_add_row(key)
	if tab == 3:
		_label(_rows, "상의를 선택하면 겉옷을 벗습니다.", 14, MUTED)
	_sync_rows()


## One edit applies the full model state, including linked clothing choices.
func set_value(key: String, value: Variant) -> void:
	if not _valid_value(key, value) or (sex == "female" and key == "beard" and value != "none"):
		return
	values[key] = value
	if key == "top":
		values["outer"] = "none"
	elif key == "outer" and value == "original":
		values["top"] = "tee"
	_update_model()
	_sync_rows()


## Return only the current character to the approved outfit and shape.
func reset_values() -> void:
	values.clear()
	_update_model()
	_sync_rows()


func _update_model() -> void:
	parts.apply(values, face or clip == "idle", clip == "crouch_walk")
	parts.actor.rotation.y = deg_to_rad(angle)
	_frame_model()


func _frame_model() -> void:
	if face:
		var target := FACE_TARGET_M * parts.actor.scale.y
		_camera.fov = 15.0
		_camera.look_at_from_position(Vector3(0, target, 2.55), Vector3.UP * target)
	else:
		_camera.fov = CharacterCreationPreview.CAMERA_FOV_DEG
		_camera.look_at_from_position(Vector3(0, 1.30, BODY_DISTANCE_M), CharacterCreationPreview.CAMERA_TARGET)
	_zoom.text = "전신 보기" if face else "얼굴 확대"


## A close-up always uses idle and returning restores the chosen motion.
func set_face(enabled: bool) -> void:
	face = enabled
	_frame_model()
	_play()


## Selecting a motion returns to the full figure.
func set_clip(next_clip: String) -> void:
	if not CLIPS.has(next_clip):
		return
	clip = next_clip
	set_face(false)


func _play() -> void:
	var player := parts.actor._animation
	var motion := "idle" if face else clip
	parts.apply(values, motion == "idle", motion == "crouch_walk")
	var animation := player.get_animation(motion)
	animation.loop_mode = Animation.LOOP_LINEAR
	player.play(motion, 0.0)
	player.seek(POSE_PHASE * animation.length, true)
	_mark(_motion_buttons, CLIPS.find(motion))
	set_paused(_paused)


## Pause in place instead of seeking back to the reference pose.
func set_paused(enabled: bool) -> void:
	_paused = enabled
	parts.actor._animation.speed_scale = 0.0 if enabled else 1.0
	_pause.text = "재생" if enabled else "일시정지"


## Relative turn in degrees, shared by the arrow buttons and drag input.
func turn(degrees: float) -> void:
	angle = wrapf(angle + degrees, -180.0, 180.0)
	parts.actor.rotation.y = deg_to_rad(angle)


func _build_layout() -> void:
	var layout := HBoxContainer.new()
	root.add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 0)
	layout.theme = _theme()
	var preview := VBoxContainer.new()
	layout.add_child(preview)
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.add_theme_constant_override("separation", 0)
	_build_stage(preview)
	_build_toolbar(preview)
	_build_panel(layout)


func _theme() -> Theme:
	var menu := SettingsMenuSettings.new()
	menu.panel_color = Color("121b24")
	menu.panel_border_color = Color("2e404d")
	menu.button_color = Color("22303e")
	menu.button_hover_color = Color("33485b")
	menu.button_pressed_color = Color("4c3927")
	menu.accent_color = ACCENT
	menu.body_font_size = 15
	var style := SettingsMenuTheme.build(menu)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var active := state == &"pressed" or state == &"hover_pressed"
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(6)
		box.content_margin_left = 5.0
		box.content_margin_right = 5.0
		box.content_margin_top = 5.0
		box.content_margin_bottom = 5.0
		if active:
			box.bg_color = ACCENT
		else:
			box.bg_color = menu.button_hover_color if state == &"hover" else menu.button_color
		style.set_stylebox(state, &"Button", box)
	style.set_color("font_color", "Button", Color("dce7ef"))
	style.set_color("font_pressed_color", "Button", menu.panel_color)
	style.set_color("font_hover_pressed_color", "Button", menu.panel_color)
	return style


func _build_stage(parent: Control) -> void:
	var stage := Control.new()
	parent.add_child(stage)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var surface := SubViewportContainer.new()
	stage.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.stretch = true
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	surface.add_child(viewport)
	viewport.add_child(_world)
	var environment := WorldEnvironment.new()
	environment.environment = load("res://data/tuning/environment_mood_settings.tres") as Environment
	_world.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = CharacterCreationPreview.LIGHT_ANGLES_DEG
	light.shadow_enabled = true
	light.shadow_opacity = 0.72
	light.directional_shadow_max_distance = 12.0
	_world.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15.0, 50.0, 0.0)
	fill.light_energy = 0.22
	fill.light_color = Color("dfebff")
	_world.add_child(fill)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = CharacterCreationPreview.FLOOR_SIZE
	var material := StandardMaterial3D.new()
	material.albedo_color = CharacterCreationPreview.FLOOR_COLOR
	plane.material = material
	ground.mesh = plane
	_world.add_child(ground)
	_world.add_child(_camera)
	_camera.make_current()
	var drag := Control.new()
	stage.add_child(drag)
	drag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	drag.mouse_default_cursor_shape = Control.CURSOR_MOVE
	drag.gui_input.connect(_drag_preview)
	for side: int in [-1, 1]:
		var arrow := _button(stage, "◀" if side < 0 else "▶", turn.bind(TURN_DEG * side))
		arrow.set_anchors_preset(Control.PRESET_CENTER_LEFT if side < 0 else Control.PRESET_CENTER_RIGHT)
		arrow.offset_left = 24 if side < 0 else -70
		arrow.offset_right = 70 if side < 0 else -24
		arrow.offset_top = -23
		arrow.offset_bottom = 23
	_zoom = _button(stage, "얼굴 확대", func() -> void: set_face(not face))
	_zoom.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_zoom.offset_left = -138
	_zoom.offset_right = -24
	_zoom.offset_top = 22
	_zoom.offset_bottom = 62


func _build_toolbar(parent: Control) -> void:
	var bar := _panel(parent, 18, 13)
	var row := _line(bar, 7)
	_label(row, "동작", 14, MUTED).custom_minimum_size.x = 46
	for i: int in CLIPS.size():
		_motion_buttons.append(_button(row, MOTIONS[i], set_clip.bind(CLIPS[i]), true))
	_pause = _button(row, "일시정지", func() -> void: set_paused(not _paused))


func _build_panel(parent: Control) -> void:
	var panel := _panel(parent, 24, 24)
	panel.custom_minimum_size.x = 464
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	stack.add_theme_constant_override("separation", 13)
	var header := _line(stack, 7)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(identity)
	_label(identity, "LAST  HAVEN", 13, ACCENT)
	var title := _label(identity, "생존자 외형", 26, Color.WHITE)
	title.theme_type_variation = SettingsMenuTheme.TITLE
	for i: int in SEXES.size():
		var button := _button(header, "남성" if i == 0 else "여성", select_sex.bind(SEXES[i]), true)
		button.size_flags_horizontal = Control.SIZE_SHRINK_END
		button.custom_minimum_size.x = 72
		_sex_buttons.append(button)
	var nav := _line(stack, 6)
	for i: int in TABS.size():
		_tabs.append(_button(nav, TABS[i], select_tab.bind(i), true))
	stack.add_child(_scroll)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(_rows)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 8)
	var actions := _line(stack, 10)
	var hint := _label(actions, "드래그 회전   ·   F 확대   ·   Space 정지", 13, MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var reset := _button(actions, "외형 초기화", reset_values)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_END
	reset.custom_minimum_size.x = 106


func _add_row(key: String) -> void:
	var row := _line(_rows, 6)
	row.name = key
	var caption := _label(row, LABELS[key], 15, Color("e5edf4"))
	caption.custom_minimum_size.x = 81
	if OPTIONS.has(key):
		_choices[key] = {}
		var choices: Control = row
		if OPTIONS[key].size() > 4:
			var grid := GridContainer.new()
			grid.columns = 3
			grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(grid)
			choices = grid
		for option: String in OPTIONS[key]:
			var button := _button(choices, OPTIONS[key][option], set_value.bind(key, option), true)
			button.name = option
			button.add_theme_font_size_override("font_size", 14)
			_choices[key][option] = button
	else:
		var slider := HSlider.new()
		slider.name = "Slider"
		slider.min_value = 0.0 if NONNEGATIVE.has(key) else -1.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.focus_mode = Control.FOCUS_NONE
		slider.scrollable = false
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(func(value: float) -> void: set_value(key, value))
		row.add_child(slider)
		_sliders[key] = slider
		var number := _button(row, "0", set_value.bind(key, 0.0))
		number.size_flags_horizontal = Control.SIZE_SHRINK_END
		number.custom_minimum_size = Vector2(54, 32)
		number.tooltip_text = "클릭하면 이 값만 초기화됩니다."
		_numbers[key] = number


func _sync_rows() -> void:
	for key: String in _sliders:
		var current := float(values.get(key, 0.0))
		_sliders[key].set_value_no_signal(current)
		_numbers[key].text = str(roundi(current * 100.0))
	for key: String in _choices:
		var chosen := str(values.get(key, OPTIONS[key].keys()[0]))
		for option: String in _choices[key]:
			var button: Button = _choices[key][option]
			button.set_pressed_no_signal(option == chosen)


func _mark(buttons: Array[Button], selected: int) -> void:
	for i: int in buttons.size():
		buttons[i].set_pressed_no_signal(i == selected)


func _panel(parent: Control, horizontal: int, vertical: int) -> PanelContainer:
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color("121b24")
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
	panel.add_theme_stylebox_override("panel", box)
	parent.add_child(panel)
	return panel


func _line(parent: Control, gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	return row


func _label(parent: Control, content: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Control, content: String, action: Callable, toggle: bool = false) -> Button:
	var button := Button.new()
	button.text = content
	button.toggle_mode = toggle
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size.y = 39
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _drag_preview(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		turn(rad_to_deg(event.relative.x * CharacterCreationPreview.DRAG_RAD_PER_PIXEL))
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_face(true)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_face(false)


func _keyboard(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			set_clip(CLIPS[key.keycode - KEY_1])
		KEY_F:
			set_face(not face)
		KEY_LEFT, KEY_RIGHT:
			turn(-TURN_DEG if key.keycode == KEY_LEFT else TURN_DEG)
		KEY_SPACE:
			set_paused(not _paused)
		KEY_ESCAPE:
			quit()


func _process(_delta: float) -> bool:
	if _wait_frames <= 0:
		return false
	_wait_frames -= 1
	if _wait_frames == 0:
		_capture(_path)
		if FileAccess.file_exists(_path):
			return true
		quit(1)
	return false
