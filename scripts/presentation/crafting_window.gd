class_name CraftingWindow
extends Control
## The crafting window and the small bar that is left of it while it is
## closed (F-8, docs/11 §2.32): what can be made, what it takes, what of that
## the player has; and in a second list what is worn and can be repaired
## (F-10). It looks like the settings screen (SettingsMenuTheme).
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
## `item_id`: what is to be repaired, "" = something is made.
signal start_requested(recipe_id: String, item_id: String)
signal stop_requested

const ROW_PREFIX: String = "Recipe_"
## ... of the second list, before an item instance id.
const REPAIR_ROW_PREFIX: String = "Repair_"
const NODE_MAKING_TAB: String = "MakingTab"
const NODE_REPAIR_TAB: String = "RepairTab"
const NODE_NOTHING_WORN: String = "NothingWorn"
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

var _catalog: RecipeCatalog = null
var _recipes: Array[RecipeDefinition] = []
var _items: ItemCatalog = null
var _look: SettingsMenuSettings = null
var _skills: SkillSettings = null
## () -> bool: whether the player may open the window now.
var _may_open: Callable = Callable()
var _open: bool = false
## The key that closed the window; game input stays off until it is released.
var _held_key: Key = KEY_NONE
var _chosen: RecipeDefinition = null
## Which list is shown.
var _repairing: bool = false
var _chosen_item_id: String = ""
## The name of what this player last asked to have repaired: the server's
## rows name the recipe only.
var _asked: String = ""
## What the player has, as last told by refresh().
var _inventory: Array[Dictionary] = []
var _bag: Array[ItemInstance] = []
var _carried: Dictionary[String, int] = {}
## What of it is worn and can be repaired, the most worn first.
var _worn: Array[ItemInstance] = []
var _fire_near: bool = false
## The recipe the player is making now, "" = none.
var _working: String = ""
var _repair_level: int = SkillSettings.MIN_LEVEL

var _screen: Control = null
var _rows: Dictionary[String, Button] = {}
var _making_tab: Button = null
var _repair_tab: Button = null
var _making_list: Control = null
var _repair_list: ScrollContainer = null
var _worn_rows: BoxContainer = null
var _nothing_worn: Label = null
var _details: Control = null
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
	_catalog = recipes
	_recipes = recipes.all()
	_items = items
	_look = look
	_skills = SkillSettings.load_or_default()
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


## Shows what the player has now: the rows of its inventory
## (ItemInstance.to_dict), whether a fire burns within reach, what it is
## making ("" = nothing), how far it is, and its repair level.
func refresh(inventory: Array[Dictionary], fire_near: bool, working: String, share: float, repair_level: int = SkillSettings.MIN_LEVEL) -> void:
	_bar.value = share
	_hud_bar.value = share
	if inventory == _inventory and fire_near == _fire_near and working == _working and repair_level == _repair_level:
		return
	_inventory = inventory.duplicate(true)
	_fire_near = fire_near
	_working = working
	_repair_level = repair_level
	_bag.clear()
	for row: Dictionary in _inventory:
		var item: ItemInstance = ItemInstance.from_dict(row)
		if item != null:
			_bag.append(item)
	_carried = CraftingRules.carried_of(_bag)
	_list_worn()
	_show_all()


## Selects a recipe of the list.
func choose(recipe_id: String) -> void:
	for recipe: RecipeDefinition in _recipes:
		if recipe.recipe_id == recipe_id:
			_chosen = recipe
	_show_all()


## Selects a thing of the repair list.
func choose_item(item_id: String) -> void:
	_chosen_item_id = item_id
	_show_all()


## Shows what can be made, or what can be repaired.
func show_repairs(on: bool) -> void:
	_repairing = on
	_show_all()


## What the player lacks for a recipe as far as this client knows ("" =
## nothing): the reason code the server would answer.
func missing_for(recipe: RecipeDefinition) -> String:
	return CraftingRules.missing(recipe, _carried, _fire_near)


## The same for the repair of a thing it carries.
func missing_for_item(item: ItemInstance) -> String:
	return CraftingRules.missing_to_repair(_repair_of(item), _bag, item.item_instance_id, _fire_near)


## One line at the bottom: what the server said ("" clears it).
func show_message(text: String) -> void:
	_message.text = text


## The name of what a recipe makes, or of what was last asked to be repaired
## ("" for an unknown recipe).
func result_name(recipe_id: String) -> String:
	var recipe: RecipeDefinition = _catalog.get_recipe(recipe_id)
	if recipe == null:
		return ""
	return _name_of(recipe.result_id) if recipe.repairs.is_empty() else _asked


func is_repair(recipe_id: String) -> bool:
	return _catalog.get_recipe(recipe_id) != null and not _catalog.get_recipe(recipe_id).repairs.is_empty()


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
	var busy: bool = not _working.is_empty()
	_hud.visible = busy and not _open
	_hud_name.text = "%s %s 중" % [result_name(_working), "고치는" if is_repair(_working) else "만드는"]
	if not _open:
		return
	_making_tab.set_pressed_no_signal(not _repairing)
	_repair_tab.set_pressed_no_signal(_repairing)
	_making_list.visible = not _repairing
	_repair_list.visible = _repairing
	_nothing_worn.visible = _worn.is_empty()
	for recipe: RecipeDefinition in _recipes:
		_show_row(_rows[recipe.recipe_id], recipe == _chosen, _lacks_text(recipe, missing_for(recipe)))
	var chosen_item: ItemInstance = null
	for item: ItemInstance in _worn:
		var is_chosen: bool = item.item_instance_id == _chosen_item_id
		_show_row(_worn_rows.get_node(REPAIR_ROW_PREFIX + item.item_instance_id) as Button, is_chosen, _lacks_text(_repair_of(item), missing_for_item(item)))
		if is_chosen:
			chosen_item = item
	_details.visible = not _repairing or chosen_item != null
	if not _details.visible:
		return
	if _repairing:
		_title.text = _name_of(chosen_item.definition_id)
		_effect.text = "%s → %s" % [ClientPresentationFormatter.wear_text(chosen_item.condition), ClientPresentationFormatter.wear_text(CraftingRules.repaired(chosen_item.condition))]
		_show_needs(_repair_of(chosen_item), CraftingRules.carried_of(_bag.filter(func(item: ItemInstance) -> bool: return item != chosen_item)))
		_show_model(chosen_item.definition_id)
	else:
		_title.text = _name_of(_chosen.result_id) + (" x%d" % _chosen.result_quantity if _chosen.result_quantity > 1 else "")
		_effect.text = _effect_text(_items.get_definition(_chosen.result_id))
		_show_needs(_chosen, _carried)
		_show_model(_chosen.result_id)
	_make.text = "고치기" if _repairing else "만들기"
	_make.visible = not busy
	_make.disabled = not (missing_for_item(chosen_item) if _repairing else missing_for(_chosen)).is_empty()
	_work.visible = busy
	_work_name.text = _hud_name.text


func _show_row(row: Button, is_chosen: bool, lacks: String) -> void:
	row.set_pressed_no_signal(is_chosen)
	row.add_theme_color_override(&"font_color", Color.WHITE if lacks.is_empty() else _look.note_color.darkened(0.25))
	(row.get_node(NODE_REASON) as Label).text = lacks


## Lists the worn things anew; the chosen one stays chosen while it is there.
func _list_worn() -> void:
	_worn = _bag.filter(func(item: ItemInstance) -> bool: return item.condition < ItemInstance.MAX_UNIT_VALUE and _catalog.repair_of(item.definition_id) != null)
	_worn.sort_custom(func(a: ItemInstance, b: ItemInstance) -> bool:
		if a.condition != b.condition:
			return a.condition < b.condition
		return InventoryService.slot_index_of(a.slot_id) < InventoryService.slot_index_of(b.slot_id))
	for old: Node in _worn_rows.get_children():
		_worn_rows.remove_child(old)
		old.queue_free()
	var is_there: bool = false
	for item: ItemInstance in _worn:
		is_there = is_there or item.item_instance_id == _chosen_item_id
		_worn_rows.add_child(_list_row(REPAIR_ROW_PREFIX + item.item_instance_id, "%s %s" % [_name_of(item.definition_id), ClientPresentationFormatter.wear_text(item.condition)], choose_item.bind(item.item_instance_id)))
	if not is_there and not _worn.is_empty():
		_chosen_item_id = _worn[0].item_instance_id


## The repair of a thing with the materials this player needs for it.
func _repair_of(item: ItemInstance) -> RecipeDefinition:
	var recipe: RecipeDefinition = _catalog.repair_of(item.definition_id).duplicate() as RecipeDefinition
	recipe.ingredients = SkillRules.reduced_costs(recipe.ingredients, _repair_level, _skills)
	return recipe


func _show_needs(recipe: RecipeDefinition, carried: Dictionary[String, int]) -> void:
	for old: Node in _needs.get_children():
		_needs.remove_child(old)
		old.queue_free()
	var title: String = "재료"
	for item_id: String in recipe.ingredients:
		var has: int = int(carried.get(item_id, 0))
		var wanted: int = recipe.ingredients[item_id]
		_add_need(title, "%s %d/%d" % [_name_of(item_id), has, wanted] + ("" if has >= wanted else "  모자람"), has >= wanted)
		title = ""
	if not recipe.any_tool_of.is_empty():
		var carried_tool: String = ""
		var names: PackedStringArray = []
		for tool_id: String in recipe.any_tool_of:
			names.append(_name_of(tool_id))
			if carried_tool.is_empty() and carried.has(tool_id):
				carried_tool = _name_of(tool_id)
		_add_need("도구", carried_tool if not carried_tool.is_empty() else "%s  없음" % " 또는 ".join(names), not carried_tool.is_empty())
	if recipe.needs_fire:
		_add_need("곳", "타는 모닥불 옆" if _fire_near else "타는 모닥불 옆  불 없음", _fire_near)
	else:
		_add_need("곳", "아무 데서나", true)
	_add_need("시간", "%d초" % roundi(recipe.work_sec), true)


func _add_need(title: String, text: String, fulfilled: bool) -> void:
	_needs.add_child(_label(title, SettingsMenuTheme.NOTE))
	_needs.add_child(_label(text, &"" if fulfilled else SettingsMenuTheme.WARNING))


## The first thing missing, in a few words for the list ("" = nothing).
func _lacks_text(recipe: RecipeDefinition, reason: String) -> String:
	match reason:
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


## Puts the model of a thing on the turntable, as large as fits.
func _show_model(item_id: String) -> void:
	var mesh: Mesh = StyleAModels.mesh_for(StyleAModels.item_asset_for(item_id))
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
	header.add_child(_label("제작", SettingsMenuTheme.TITLE))
	_making_tab = _button(NODE_MAKING_TAB, "만들기", show_repairs.bind(false))
	_repair_tab = _button(NODE_REPAIR_TAB, "수리", show_repairs.bind(true))
	for tab: Button in [_making_tab, _repair_tab]:
		tab.toggle_mode = true
		header.add_child(tab)
	var close_button: Button = _button(NODE_CLOSE, "닫기", close)
	close_button.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	header.add_child(close_button)
	var columns: BoxContainer = _box(false, 24)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(columns)
	_making_list = _build_list()
	columns.add_child(_making_list)
	columns.add_child(_build_repair_list())
	_details = _build_details()
	columns.add_child(_details)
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
		_rows[recipe.recipe_id] = _list_row(ROW_PREFIX + recipe.recipe_id, _name_of(recipe.result_id), choose.bind(recipe.recipe_id))
		list.add_child(_rows[recipe.recipe_id])
	return list


## Filled by _list_worn: it can be as long as the bag is large.
func _build_repair_list() -> Control:
	_repair_list = ScrollContainer.new()
	_repair_list.custom_minimum_size.x = LIST_WIDTH_PX
	_repair_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list: BoxContainer = _box(true, 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_repair_list.add_child(list)
	list.add_child(_label("닳은 무기", SettingsMenuTheme.HEADING))
	_nothing_worn = _label("고칠 것이 없습니다", SettingsMenuTheme.NOTE)
	_nothing_worn.name = NODE_NOTHING_WORN
	list.add_child(_nothing_worn)
	_worn_rows = _box(true, 6)
	list.add_child(_worn_rows)
	return _repair_list


## A button of a list with what is missing for it at its right end.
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
	_make = _button(NODE_MAKE, "", _ask)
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


func _ask() -> void:
	show_message("")
	if not _repairing:
		start_requested.emit(_chosen.recipe_id, "")
		return
	for item: ItemInstance in _worn:
		if item.item_instance_id == _chosen_item_id:
			_asked = _name_of(item.definition_id)
			start_requested.emit(_catalog.repair_of(item.definition_id).recipe_id, item.item_instance_id)
			return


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
