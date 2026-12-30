class_name CraftingWindow
extends Control
## The crafting window and the small bar that is left of it while it is
## closed (F-8, docs/11 §2.32): what can be made, what it takes, what of that
## the player has. It looks like the settings screen (SettingsMenuTheme).
##
## What it says about "can be made" is CraftingRules' answer to what the
## client knows; the server decides. It sends nothing itself: the owner
## (ClientView) connects start_requested and stop_requested, calls refresh()
## while it is open or something is made, and sends no game input while
## blocks_game_input(). The world keeps running behind it.
##
## Client only. Built in code; tests and tools find the widgets by the node
## names below.

signal opened
signal closed
signal start_requested(recipe_id: String)
signal stop_requested

const ROW_PREFIX: String = "Recipe_"
const NODE_REASON: String = "Reason"
const NODE_NEEDS: String = "Needs"
const NODE_MAKE: String = "MakeButton"
const NODE_STOP: String = "StopButton"
const NODE_CLOSE: String = "CloseButton"
const NODE_WORK: String = "Work"
const NODE_MESSAGE: String = "Message"
const NODE_HUD: String = "CraftingHud"
const COOKING_TITLE: String = "요리"
const WEAPONS_TITLE: String = "무기"

const PANEL_SIZE: Vector2 = Vector2(860.0, 560.0)
const LIST_WIDTH_PX: float = 330.0
const PREVIEW_HEIGHT_PX: float = 190.0
const HUD_WIDTH_PX: float = 260.0
## Above the lines that tell the results of what the player did.
const HUD_BOTTOM_PX: float = 118.0
const TURN_RAD_PER_SEC: float = 0.7
const CAMERA_FOV_DEG: float = 32.0
const CAMERA_PITCH_RAD: float = 0.35
## What is much taller than wide (a weapon standing on its handle) lies
## slanted and turns about its length, so that it always shows its side.
const SLANT_RAD: float = 1.2
const SLANT_FROM: float = 2.0

var _recipes: Array[RecipeDefinition] = []
var _items: ItemCatalog = null
var _look: SettingsMenuSettings = null
## () -> bool: whether the player may open the window now.
var _may_open: Callable = Callable()
var _open: bool = false
## The key that closed the window; game input stays off until it is released.
var _held_key: Key = KEY_NONE
var _chosen: RecipeDefinition = null
## What the player has, as last told by refresh().
var _carried: Dictionary[String, int] = {}
var _fire_near: bool = false
## The recipe the player is making now, "" = none.
var _working: String = ""

var _screen: Control = null
var _rows: Dictionary[String, Button] = {}
var _title: Label = null
var _effect: Label = null
var _needs: GridContainer = null
var _make: Button = null
var _work: Control = null
var _work_name: Label = null
var _bar: ProgressBar = null
var _message: Label = null
var _hud: Control = null
var _hud_name: Label = null
var _hud_bar: ProgressBar = null
var _viewport: SubViewport = null
var _camera: Camera3D = null
var _slant: Node3D = null
var _turntable: Node3D = null
var _model: MeshInstance3D = null


func setup(recipes: RecipeCatalog, items: ItemCatalog, look: SettingsMenuSettings, may_open: Callable) -> void:
	_recipes = recipes.all()
	_items = items
	_look = look
	_may_open = may_open
	theme = SettingsMenuTheme.build(look)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_screen()
	_build_hud()
	resized.connect(_fit)
	_fit()
	set_process(false)
	choose(_recipes[0].recipe_id)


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


## Shows what the player has now: item definition id -> units, whether a fire
## burns within reach, what it is making ("" = nothing) and how far it is.
func refresh(carried: Dictionary[String, int], fire_near: bool, working: String, share: float) -> void:
	_bar.value = share
	_hud_bar.value = share
	if carried == _carried and fire_near == _fire_near and working == _working:
		return
	_carried = carried
	_fire_near = fire_near
	_working = working
	_show_all()


## Selects a recipe of the list.
func choose(recipe_id: String) -> void:
	for recipe: RecipeDefinition in _recipes:
		if recipe.recipe_id == recipe_id:
			_chosen = recipe
	_show_model()
	_show_all()


## What the player lacks for a recipe as far as this client knows ("" =
## nothing): the reason code the server would answer.
func missing_for(recipe: RecipeDefinition) -> String:
	return CraftingRules.missing(recipe, _carried, _fire_near)


## One line at the bottom: what the server said ("" clears it).
func show_message(text: String) -> void:
	_message.text = text


## The name of what a recipe makes ("" for an unknown recipe).
func result_name(recipe_id: String) -> String:
	for recipe: RecipeDefinition in _recipes:
		if recipe.recipe_id == recipe_id:
			return _name_of(recipe.result_id)
	return ""


func _set_open(on: bool) -> void:
	if on == _open:
		return
	_open = on
	_held_key = KEY_NONE
	_screen.visible = on
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	set_process(on)
	show_message("")
	_show_all()
	(opened if on else closed).emit()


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

func _show_all() -> void:
	var making: bool = not _working.is_empty()
	_hud.visible = making and not _open
	_hud_name.text = "%s 만드는 중" % result_name(_working)
	if not _open:
		return
	for recipe: RecipeDefinition in _recipes:
		var row: Button = _rows[recipe.recipe_id]
		var lacks: String = _lacks_text(recipe)
		row.set_pressed_no_signal(recipe == _chosen)
		row.add_theme_color_override(&"font_color", Color.WHITE if lacks.is_empty() else _look.note_color.darkened(0.25))
		(row.get_node(NODE_REASON) as Label).text = lacks
	_title.text = _name_of(_chosen.result_id) + (" x%d" % _chosen.result_quantity if _chosen.result_quantity > 1 else "")
	_effect.text = _effect_text(_items.get_definition(_chosen.result_id))
	_show_needs()
	_make.visible = not making
	_make.disabled = not missing_for(_chosen).is_empty()
	_work.visible = making
	_work_name.text = _hud_name.text


func _show_needs() -> void:
	for old: Node in _needs.get_children():
		_needs.remove_child(old)
		old.queue_free()
	var title: String = "재료"
	for item_id: String in _chosen.ingredients:
		var has: int = int(_carried.get(item_id, 0))
		var wanted: int = _chosen.ingredients[item_id]
		_add_need(title, "%s %d/%d" % [_name_of(item_id), has, wanted] + ("" if has >= wanted else "  모자람"), has >= wanted)
		title = ""
	if not _chosen.any_tool_of.is_empty():
		var carried_tool: String = ""
		var names: PackedStringArray = []
		for tool_id: String in _chosen.any_tool_of:
			names.append(_name_of(tool_id))
			if carried_tool.is_empty() and _carried.has(tool_id):
				carried_tool = _name_of(tool_id)
		_add_need("도구", carried_tool if not carried_tool.is_empty() else "%s  없음" % " 또는 ".join(names), not carried_tool.is_empty())
	if _chosen.needs_fire:
		_add_need("곳", "타는 모닥불 옆" if _fire_near else "타는 모닥불 옆  불 없음", _fire_near)
	else:
		_add_need("곳", "아무 데서나", true)
	_add_need("시간", "%d초" % roundi(_chosen.work_sec), true)


func _add_need(title: String, text: String, fulfilled: bool) -> void:
	_needs.add_child(_label(title, SettingsMenuTheme.NOTE))
	_needs.add_child(_label(text, &"" if fulfilled else SettingsMenuTheme.WARNING))


## The first thing missing, in a few words for the list ("" = nothing).
func _lacks_text(recipe: RecipeDefinition) -> String:
	match missing_for(recipe):
		CraftingRules.REASON_FIRE_OUT:
			return "불 없음"
		CraftingRules.REASON_TOOL_MISSING:
			return ("%s 없음" % _name_of(recipe.any_tool_of[0])) if recipe.any_tool_of.size() == 1 else "도구 없음"
		CraftingRules.REASON_MATERIALS_MISSING:
			for item_id: String in recipe.ingredients:
				var has: int = int(_carried.get(item_id, 0))
				if has < recipe.ingredients[item_id]:
					return "%s %s" % [_name_of(item_id), "없음" if has == 0 else "모자람"]
	return ""


## What eating one does ("" for what is not eaten).
static func _effect_text(item: ItemDefinition) -> String:
	var parts: PackedStringArray = []
	if item.consume_hunger_reduction > 0.0:
		parts.append("허기 -%d" % roundi(item.consume_hunger_reduction))
	if item.consume_thirst_reduction > 0.0:
		parts.append("갈증 -%d" % roundi(item.consume_thirst_reduction))
	if item.consume_fatigue_reduction > 0.0:
		parts.append("피로 -%d" % roundi(item.consume_fatigue_reduction))
	if item.consume_health_restore > 0.0:
		parts.append("체력 +%d" % roundi(item.consume_health_restore))
	return "" if parts.is_empty() else "하나 먹으면 " + "  ".join(parts)


func _name_of(item_id: String) -> String:
	return ClientPresentationFormatter.item_display_name(item_id, _items)


## Puts the model of the chosen thing on the turntable, as large as fits.
func _show_model() -> void:
	var mesh: Mesh = StyleAModels.mesh_for(StyleAModels.item_asset_for(_chosen.result_id))
	_model.mesh = mesh
	if mesh == null:
		return
	var bounds: AABB = mesh.get_aabb()
	_model.position = -bounds.get_center()
	# It turns inside a cylinder; the camera shows all of that.
	var around: float = Vector2(bounds.size.x, bounds.size.z).length() * 0.5
	var half: float = bounds.size.y * 0.5
	var slant: float = SLANT_RAD if bounds.size.y > SLANT_FROM * maxf(bounds.size.x, bounds.size.z) else 0.0
	_slant.rotation.z = -slant
	var half_height: float = half * cos(slant) + around * maxf(sin(slant), sin(CAMERA_PITCH_RAD))
	var half_width: float = half * sin(slant) + around * cos(slant)
	var aspect: float = (PANEL_SIZE.x - LIST_WIDTH_PX) / PREVIEW_HEIGHT_PX * 0.8
	var away: float = maxf(half_height, half_width / aspect) / tan(deg_to_rad(CAMERA_FOV_DEG) * 0.5) + around
	_camera.position = Vector3(0.0, sin(CAMERA_PITCH_RAD), cos(CAMERA_PITCH_RAD)) * away
	_camera.rotation = Vector3(-CAMERA_PITCH_RAD, 0.0, 0.0)
	_camera.near = away * 0.05
	_camera.far = away * 4.0


# ------------------------------------------------------------ building

func _build_screen() -> void:
	_screen = CenterContainer.new()
	_screen.name = "Screen"
	_screen.visible = false
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_screen)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = PANEL_SIZE
	_screen.add_child(panel)
	var layout: BoxContainer = _box(true, 12)
	panel.add_child(layout)
	var header: BoxContainer = _box(false, 12)
	layout.add_child(header)
	var heading: Label = _label("제작", SettingsMenuTheme.TITLE)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	header.add_child(_button(NODE_CLOSE, "닫기", close))
	var columns: BoxContainer = _box(false, 24)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(columns)
	columns.add_child(_build_list())
	columns.add_child(_build_details())
	_message = _label("", SettingsMenuTheme.WARNING)
	_message.name = NODE_MESSAGE
	layout.add_child(_message)


## Covers the game window; in one the panel does not fit in, all of it is
## drawn smaller.
func _fit() -> void:
	var share: float = clampf(minf(size.x / PANEL_SIZE.x, size.y / PANEL_SIZE.y), 0.1, 1.0)
	_screen.scale = Vector2.ONE * share
	_screen.size = size / share


func _build_list() -> Control:
	var list: BoxContainer = _box(true, 6)
	list.custom_minimum_size.x = LIST_WIDTH_PX
	var skill: String = ""
	for recipe: RecipeDefinition in _recipes:
		if recipe.skill_id != skill:
			skill = recipe.skill_id
			list.add_child(_label(COOKING_TITLE if skill == SkillCatalog.COOKING else WEAPONS_TITLE, SettingsMenuTheme.HEADING))
		var row: Button = _button(ROW_PREFIX + recipe.recipe_id, _name_of(recipe.result_id), choose.bind(recipe.recipe_id))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.toggle_mode = true
		var reason: Label = _label("", SettingsMenuTheme.WARNING)
		reason.name = NODE_REASON
		reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		reason.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(reason)
		reason.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		reason.offset_right = -SettingsMenuTheme.BUTTON_PADDING.x
		list.add_child(row)
		_rows[recipe.recipe_id] = row
	return list


func _build_details() -> Control:
	var details: BoxContainer = _box(true, 8)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(_build_preview())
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
	_make = _button(NODE_MAKE, "만들기", func() -> void:
		show_message("")
		start_requested.emit(_chosen.recipe_id))
	details.add_child(_make)
	_work = _box(false, 12)
	_work.name = NODE_WORK
	_work_name = _label("", &"")
	_work.add_child(_work_name)
	_bar = _progress_bar()
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_work.add_child(_bar)
	_work.add_child(_button(NODE_STOP, "그만두기", stop_requested.emit))
	details.add_child(_work)
	return details


func _build_preview() -> Control:
	var frame: SubViewportContainer = SubViewportContainer.new()
	frame.name = "Preview"
	frame.stretch = true
	frame.custom_minimum_size.y = PREVIEW_HEIGHT_PX
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	frame.add_child(_viewport)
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
	return frame


func _build_hud() -> void:
	_hud = PanelContainer.new()
	_hud.name = NODE_HUD
	_hud.visible = false
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	var lines: BoxContainer = _box(true, 6)
	_hud.add_child(lines)
	_hud_name = _label("", &"")
	_hud_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_hud_name)
	_hud_bar = _progress_bar()
	_hud_bar.custom_minimum_size.x = HUD_WIDTH_PX
	lines.add_child(_hud_bar)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hud.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hud.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hud.offset_top = -HUD_BOTTOM_PX
	_hud.offset_bottom = -HUD_BOTTOM_PX


func _progress_bar() -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size.y = 14.0
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return bar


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
