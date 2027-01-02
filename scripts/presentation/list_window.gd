class_name ListWindow
extends Control
## What the crafting window (CraftingWindow) and the build menu (BuildWindow) have in
## common: a list at the left, and of what is chosen in it a turning model, its name, a
## line about it and what it takes. It looks like the settings screen (SettingsMenuTheme).
##
## Both open and close with the crafting key; `may_open` says which of them it is. The
## owner (ClientView) sends no game input while blocks_game_input(). The world keeps
## running behind it.
##
## Client only. Built in code; tests and tools find the widgets by the node names below.

signal opened
signal closed

const NODE_REASON: String = "Reason"
const NODE_NEEDS: String = "Needs"
const NODE_CLOSE: String = "CloseButton"

const PANEL_SIZE: Vector2 = Vector2(860.0, 560.0)
const LIST_WIDTH_PX: float = 330.0
const TURN_RAD_PER_SEC: float = 0.7
const CAMERA_FOV_DEG: float = 32.0
const CAMERA_PITCH_RAD: float = 0.35
## What is much taller than wide (a weapon standing on its handle) lies
## slanted and turns about its length, so that it always shows its side.
const SLANT_RAD: float = 1.2
const SLANT_FROM: float = 2.0

var _items: ItemCatalog = null
var _look: SettingsMenuSettings = null
## () -> bool: whether the player may open the window now.
var _may_open: Callable = Callable()
var _open: bool = false
## The key that closed the window; game input stays off until it is released.
var _held_key: Key = KEY_NONE

var _screen: Control = null
var _layout: BoxContainer = null
var _header: BoxContainer = null
var _columns: BoxContainer = null
var _title: Label = null
var _effect: Label = null
var _needs: GridContainer = null
var _preview: SubViewportContainer = null
var _viewport: SubViewport = null
var _camera: Camera3D = null
var _slant: Node3D = null
var _turntable: Node3D = null
var _model: MeshInstance3D = null


func is_open() -> bool:
	return _open


## True while game input must stay off: the window is open, or the key that
## closed it is still held (Esc also ends a conversation).
func blocks_game_input() -> bool:
	if not _open and (_held_key == KEY_NONE or not Input.is_physical_key_pressed(_held_key)):
		_held_key = KEY_NONE
	return _open or _held_key != KEY_NONE


func open() -> void:
	_set_open(true)


func close() -> void:
	_set_open(false)


func _set_open(on: bool) -> void:
	if on == _open:
		return
	_open = on
	_held_key = KEY_NONE
	_screen.visible = on
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	set_process(on)
	_on_open_changed()
	(opened if on else closed).emit()


## For the windows: show what there is now, or that it is closed.
func _on_open_changed() -> void:
	return


## Closes before the interface gets the key (Tab would move its focus) ...
func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not _open or key == null or not key.pressed or key.echo:
		return
	if key.is_action(ClientInputActions.CRAFT) or key.physical_keycode == _look.menu_key:
		close()
		_held_key = key.physical_keycode
		get_viewport().set_input_as_handled()


## ... and opens only when nobody else wanted it.
func _unhandled_input(event: InputEvent) -> void:
	if not _open and event is InputEventKey and event.is_action_pressed(ClientInputActions.CRAFT) and bool(_may_open.call()):
		open()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_turntable.rotate_y(delta * TURN_RAD_PER_SEC)


# ------------------------------------------------------------ what it shows

## The materials of something, with what of them the player carries.
func _add_materials(costs: Dictionary[String, int], carried: Dictionary[String, int]) -> void:
	var title: String = "재료"
	for item_id: String in costs:
		var has: int = int(carried.get(item_id, 0))
		var wanted: int = costs[item_id]
		var others: Array = CraftingRules.KIND_OF.keys().filter(func(other: String) -> bool: return CraftingRules.KIND_OF[other] == item_id)
		var kind_note: String = "" if others.is_empty() else "(%s도)" % _name_of(others[0]) if others.size() == 1 else "(아무거나)"
		_add_need(title, "%s%s %d/%d" % [_name_of(item_id), kind_note, has, wanted] + ("" if has >= wanted else "  모자람"), has >= wanted)
		title = ""


func _add_need(title: String, text: String, fulfilled: bool) -> void:
	_needs.add_child(_label(title, SettingsMenuTheme.NOTE))
	_needs.add_child(_label(text, &"" if fulfilled else SettingsMenuTheme.WARNING))


func _clear_needs() -> void:
	for old: Node in _needs.get_children():
		_needs.remove_child(old)
		old.queue_free()


func _name_of(item_id: String) -> String:
	return ClientPresentationFormatter.item_display_name(item_id, _items)


## Puts a model on the turntable, as large as fits. `upright`: also one that is much taller
## than wide (SLANT_RAD).
func _show_mesh(mesh: Mesh, upright: bool = false) -> void:
	_model.mesh = mesh
	if mesh == null:
		return
	var bounds: AABB = mesh.get_aabb()
	_model.position = -bounds.get_center()
	# It turns inside a cylinder; the camera shows all of that.
	var around: float = Vector2(bounds.size.x, bounds.size.z).length() * 0.5
	var half: float = bounds.size.y * 0.5
	var slant: float = SLANT_RAD if not upright and bounds.size.y > SLANT_FROM * maxf(bounds.size.x, bounds.size.z) else 0.0
	_slant.rotation.z = -slant
	var half_height: float = half * cos(slant) + around * maxf(sin(slant), sin(CAMERA_PITCH_RAD))
	var half_width: float = half * sin(slant) + around * cos(slant)
	var aspect: float = (PANEL_SIZE.x - LIST_WIDTH_PX) / _preview.custom_minimum_size.y * 0.8
	var away: float = maxf(half_height, half_width / aspect) / tan(deg_to_rad(CAMERA_FOV_DEG) * 0.5) + around
	_camera.position = Vector3(0.0, sin(CAMERA_PITCH_RAD), cos(CAMERA_PITCH_RAD)) * away
	_camera.rotation = Vector3(-CAMERA_PITCH_RAD, 0.0, 0.0)
	_camera.near = away * 0.05
	_camera.far = away * 4.0


# ------------------------------------------------------------ building

## The empty window: its frame, its title and the close button. The caller fills
## _columns.
func _build_frame(title: String, items: ItemCatalog, look: SettingsMenuSettings, may_open: Callable) -> void:
	_items = items
	_look = look
	_may_open = may_open
	theme = SettingsMenuTheme.build(look)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen = CenterContainer.new()
	_screen.name = "Screen"
	_screen.visible = false
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_screen)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = PANEL_SIZE
	_screen.add_child(panel)
	_layout = _box(true, 12)
	panel.add_child(_layout)
	_header = _box(false, 12)
	_layout.add_child(_header)
	_header.add_child(_label(title, SettingsMenuTheme.TITLE))
	var close_button: Button = _button(NODE_CLOSE, "닫기", close)
	close_button.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	_header.add_child(close_button)
	_columns = _box(false, 24)
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout.add_child(_columns)
	resized.connect(_fit)
	_fit()
	set_process(false)


## Covers the game window; in one the panel does not fit in, all of it is
## drawn smaller.
func _fit() -> void:
	var share: float = clampf(minf(size.x / PANEL_SIZE.x, size.y / PANEL_SIZE.y), 0.1, 1.0)
	_screen.scale = Vector2.ONE * share
	_screen.size = size / share


## A list can be longer than the window is high.
func _scroll_list() -> ScrollContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size.x = LIST_WIDTH_PX
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list: BoxContainer = _box(true, 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return scroll


## A button of a list with a few words (NODE_REASON) at its right end.
func _list_row(node_name: String, text: String, pressed: Callable) -> Button:
	var row: Button = _button(node_name, text, pressed)
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.toggle_mode = true
	var reason: Label = _label("", SettingsMenuTheme.WARNING)
	reason.name = NODE_REASON
	reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	reason.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(reason)
	reason.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reason.offset_right = -SettingsMenuTheme.BUTTON_PADDING.x
	return row


## The right side: the model, the name, the line and the needs of what is chosen.
func _build_about(preview_height_px: float) -> BoxContainer:
	var details: BoxContainer = _box(true, 8)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(_build_preview(preview_height_px))
	_title = _label("", SettingsMenuTheme.HEADING)
	details.add_child(_title)
	_effect = _label("", SettingsMenuTheme.NOTE)
	details.add_child(_effect)
	_needs = GridContainer.new()
	_needs.name = NODE_NEEDS
	_needs.columns = 2
	_needs.add_theme_constant_override(&"h_separation", 20)
	_needs.add_theme_constant_override(&"v_separation", 2)
	_needs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(_needs)
	return details


func _build_preview(height_px: float) -> Control:
	_preview = SubViewportContainer.new()
	_preview.name = "Preview"
	_preview.stretch = true
	_preview.custom_minimum_size.y = height_px
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_preview.add_child(_viewport)
	_camera = Camera3D.new()
	_camera.fov = CAMERA_FOV_DEG
	_viewport.add_child(_camera)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
	light.light_energy = 1.4
	_viewport.add_child(light)
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.6
	_viewport.add_child(world)
	_slant = Node3D.new()
	_viewport.add_child(_slant)
	_turntable = Node3D.new()
	_slant.add_child(_turntable)
	_model = MeshInstance3D.new()
	_turntable.add_child(_model)
	return _preview


func _button(node_name: String, text: String, pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.pressed.connect(pressed)
	return button


func _label(text: String, variation: StringName) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	return label


func _box(vertical: bool, separation: int) -> BoxContainer:
	var box: BoxContainer = BoxContainer.new()
	box.vertical = vertical
	box.add_theme_constant_override(&"separation", separation)
	return box
