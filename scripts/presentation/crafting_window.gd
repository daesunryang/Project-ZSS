class_name CraftingWindow
extends Control
## The crafting window and the small bar that is left of it while it is
## closed (F-8, docs/11 §2.32): what can be made, what it takes, what of that
## the player has; and in lists of their own guns and rounds (F-18), what is
## worn and can be repaired (F-10), and the guns that can be taken apart. It looks like the settings screen (SettingsMenuTheme).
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
## `item_id`: what is to be repaired or taken apart, "" = something is made.
signal start_requested(recipe_id: String, item_id: String)
signal stop_requested

enum Page { MAKING, GUNS, REPAIR, DISMANTLE }

const ROW_PREFIX: String = "Recipe_"
## ... of the lists of things, before an item instance id.
const REPAIR_ROW_PREFIX: String = "Repair_"
const DISMANTLE_ROW_PREFIX: String = "Dismantle_"
const NODE_MAKING_TAB: String = "MakingTab"
const NODE_GUNS_TAB: String = "GunsTab"
const NODE_REPAIR_TAB: String = "RepairTab"
const NODE_DISMANTLE_TAB: String = "DismantleTab"
const NODE_NOTHING_WORN: String = "NothingWorn"
const NODE_NO_GUNS: String = "NoGuns"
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

## Page -> [node of its tab, its tab, its button, "... 중", what the work is called].
const PAGES: Dictionary[Page, Array] = {
	Page.MAKING: [NODE_MAKING_TAB, "만들기", "만들기", "만드는", ClientPresentationFormatter.WORK_MAKING],
	Page.GUNS: [NODE_GUNS_TAB, "총·탄약", "만들기", "만드는", ClientPresentationFormatter.WORK_MAKING],
	Page.REPAIR: [NODE_REPAIR_TAB, "수리", "고치기", "고치는", ClientPresentationFormatter.WORK_REPAIR],
	Page.DISMANTLE: [NODE_DISMANTLE_TAB, "분해", "분해하기", "분해하는", ClientPresentationFormatter.WORK_DISMANTLING],
}
## The pages that list things the player carries -> [prefix of a row, heading, node of
## the line that is there when the list is empty, that line].
const THING_PAGES: Dictionary[Page, Array] = {
	Page.REPAIR: [REPAIR_ROW_PREFIX, "닳은 무기", NODE_NOTHING_WORN, "고칠 것이 없습니다"],
	Page.DISMANTLE: [DISMANTLE_ROW_PREFIX, "가진 총", NODE_NO_GUNS, "분해할 총이 없습니다"],
}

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
## Which list is shown, and what is chosen in each.
var _page: Page = Page.MAKING
var _chosen: Dictionary[Page, RecipeDefinition] = {}
var _chosen_item_id: Dictionary[Page, String] = {Page.REPAIR: "", Page.DISMANTLE: ""}
## The name of what this player last asked to have repaired or taken apart: the server's
## rows name the recipe only.
var _asked: String = ""
## What the player has, as last told by refresh().
var _inventory: Array[Dictionary] = []
var _bag: Array[ItemInstance] = []
var _carried: Dictionary[String, int] = {}
## What of it can be repaired and what taken apart, the most worn first.
var _things: Dictionary[Page, Array] = {Page.REPAIR: [], Page.DISMANTLE: []}
var _fire_near: bool = false
var _bench_near: bool = false
## The recipe the player is making now, "" = none.
var _working: String = ""
var _repair_level: int = SkillSettings.MIN_LEVEL

var _screen: Control = null
var _rows: Dictionary[String, Button] = {}
var _tabs: Dictionary[Page, Button] = {}
var _lists: Dictionary[Page, Control] = {}
var _thing_rows: Dictionary[Page, BoxContainer] = {}
var _nothing: Dictionary[Page, Label] = {}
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
## making ("" = nothing), how far it is, its repair level, and whether a
## workbench stands within reach.
func refresh(inventory: Array[Dictionary], fire_near: bool, working: String, share: float, repair_level: int = SkillSettings.MIN_LEVEL, bench_near: bool = false) -> void:
	_bar.value = share
	_hud_bar.value = share
	if inventory == _inventory and fire_near == _fire_near and working == _working and repair_level == _repair_level and bench_near == _bench_near:
		return
	_inventory = inventory.duplicate(true)
	_fire_near = fire_near
	_bench_near = bench_near
	_working = working
	_repair_level = repair_level
	_bag.clear()
	for row: Dictionary in _inventory:
		var item: ItemInstance = ItemInstance.from_dict(row)
		if item != null:
			_bag.append(item)
	_carried = CraftingRules.carried_of(_bag)
	_list_things()
	_show_all()


## Shows the list a recipe is in and selects it.
func choose(recipe_id: String) -> void:
	for recipe: RecipeDefinition in _recipes:
		if recipe.recipe_id == recipe_id:
			_page = _page_of(recipe)
			_chosen[_page] = recipe
	_show_all()


## Selects a thing of the list that is shown.
func choose_item(item_id: String) -> void:
	_chosen_item_id[_page] = item_id
	_show_all()


func show_page(page: Page) -> void:
	_page = page
	_show_all()


## What the player lacks for a recipe as far as this client knows ("" =
## nothing): the reason code the server would answer.
func missing_for(recipe: RecipeDefinition) -> String:
	return CraftingRules.missing(recipe, _carried, _is_at_place(recipe))


## The same for a thing it carries on that page.
func missing_for_item(page: Page, item: ItemInstance) -> String:
	var recipe: RecipeDefinition = _recipe_for(page, item)
	return CraftingRules.missing_for_item(recipe, _bag, item.item_instance_id, _is_at_place(recipe))


func _is_at_place(recipe: RecipeDefinition) -> bool:
	return _bench_near if recipe.needs_bench else _fire_near


## One line at the bottom: what the server said ("" clears it).
func show_message(text: String) -> void:
	_message.text = text


## The name of what a recipe makes, or of what was last asked to be repaired
## or taken apart ("" for an unknown recipe).
func result_name(recipe_id: String) -> String:
	var recipe: RecipeDefinition = _catalog.get_recipe(recipe_id)
	if recipe == null:
		return ""
	return _asked if recipe.needs_item() else _name_of(recipe.result_id)


## What the work on a recipe is called (ClientPresentationFormatter.WORK_*).
func work_name(recipe_id: String) -> String:
	return PAGES[_page_of(_catalog.get_recipe(recipe_id))][4]


## The page a recipe belongs to.
static func _page_of(recipe: RecipeDefinition) -> Page:
	if recipe == null or not recipe.needs_item():
		return Page.MAKING if recipe == null or recipe.group.is_empty() else Page.GUNS
	return Page.DISMANTLE if recipe.repairs.is_empty() else Page.REPAIR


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
	_hud_name.text = "%s %s 중" % [result_name(_working), PAGES[_page_of(_catalog.get_recipe(_working))][3]]
	if not _open:
		return
	for page: Page in PAGES:
		_tabs[page].set_pressed_no_signal(page == _page)
		_lists[page].visible = page == _page
	for recipe: RecipeDefinition in _recipes:
		_show_row(_rows[recipe.recipe_id], recipe == _chosen[_page_of(recipe)], _lacks_text(recipe, missing_for(recipe)))
	var chosen_item: ItemInstance = null
	for page: Page in THING_PAGES:
		_nothing[page].visible = _things[page].is_empty()
		for item: ItemInstance in _things[page]:
			var is_chosen: bool = item.item_instance_id == _chosen_item_id[page]
			_show_row(_thing_rows[page].get_node(str(THING_PAGES[page][0]) + item.item_instance_id) as Button, is_chosen, _lacks_text(_recipe_for(page, item), missing_for_item(page, item)))
			if is_chosen and page == _page:
				chosen_item = item
	var of_things: bool = THING_PAGES.has(_page)
	_details.visible = not of_things or chosen_item != null
	if not _details.visible:
		return
	if of_things:
		_title.text = _name_of(chosen_item.definition_id)
		_effect.text = _comes_out_text(chosen_item) if _page == Page.DISMANTLE else "%s → %s" % [ClientPresentationFormatter.wear_text(chosen_item.condition), ClientPresentationFormatter.wear_text(CraftingRules.repaired(chosen_item.condition))]
		_show_needs(_recipe_for(_page, chosen_item), CraftingRules.carried_of(_bag.filter(func(item: ItemInstance) -> bool: return item != chosen_item)))
		_show_model(chosen_item.definition_id)
	else:
		var recipe: RecipeDefinition = _chosen[_page]
		_title.text = _name_of(recipe.result_id) + (" x%d" % recipe.result_quantity if recipe.result_quantity > 1 else "")
		_effect.text = _effect_text(_items.get_definition(recipe.result_id))
		_show_needs(recipe, _carried)
		_show_model(recipe.result_id)
	_make.text = PAGES[_page][2]
	_make.visible = not busy
	_make.disabled = not (missing_for_item(_page, chosen_item) if of_things else missing_for(_chosen[_page])).is_empty()
	_work.visible = busy
	_work_name.text = _hud_name.text


func _show_row(row: Button, is_chosen: bool, lacks: String) -> void:
	row.set_pressed_no_signal(is_chosen)
	row.add_theme_color_override(&"font_color", Color.WHITE if lacks.is_empty() else _look.note_color.darkened(0.25))
	(row.get_node(NODE_REASON) as Label).text = lacks


## Lists the things anew; the chosen one of a list stays chosen while it is there.
func _list_things() -> void:
	var sorted: Array[ItemInstance] = _bag.duplicate()
	sorted.sort_custom(func(a: ItemInstance, b: ItemInstance) -> bool:
		if a.condition != b.condition:
			return a.condition < b.condition
		return InventoryService.slot_index_of(a.slot_id) < InventoryService.slot_index_of(b.slot_id))
	_things[Page.REPAIR] = sorted.filter(func(item: ItemInstance) -> bool: return item.condition < ItemInstance.MAX_UNIT_VALUE and _catalog.repair_of(item.definition_id) != null)
	_things[Page.DISMANTLE] = sorted.filter(func(item: ItemInstance) -> bool: return _catalog.dismantle_of(item.definition_id) != null)
	for page: Page in THING_PAGES:
		for old: Node in _thing_rows[page].get_children():
			_thing_rows[page].remove_child(old)
			old.queue_free()
		var is_there: bool = false
		for item: ItemInstance in _things[page]:
			is_there = is_there or item.item_instance_id == _chosen_item_id[page]
			var wear: String = " " + ClientPresentationFormatter.wear_text(item.condition) if item.condition < ItemInstance.MAX_UNIT_VALUE else ""
			_thing_rows[page].add_child(_list_row(str(THING_PAGES[page][0]) + item.item_instance_id, _name_of(item.definition_id) + wear, choose_item.bind(item.item_instance_id)))
		if not is_there and not _things[page].is_empty():
			_chosen_item_id[page] = (_things[page][0] as ItemInstance).item_instance_id


## How a thing is taken apart, or repaired with the materials this player needs for it.
func _recipe_for(page: Page, item: ItemInstance) -> RecipeDefinition:
	if page == Page.DISMANTLE:
		return _catalog.dismantle_of(item.definition_id)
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
	elif recipe.needs_bench:
		_add_need("곳", "작업대 옆" if _bench_near else "작업대 옆  작업대 없음", _bench_near)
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
		CraftingRules.REASON_BENCH_MISSING:
			return "작업대 없음"
		CraftingRules.REASON_TOOL_MISSING:
			return ("%s 없음" % _name_of(recipe.any_tool_of[0])) if recipe.any_tool_of.size() == 1 else "도구 없음"
		CraftingRules.REASON_MATERIALS_MISSING:
			for item_id: String in recipe.ingredients:
				var has: int = int(_carried.get(item_id, 0))
				if has < recipe.ingredients[item_id]:
					return "%s %s" % [_name_of(item_id), "없음" if has == 0 else "모자람"]
	return ""


## What a gun comes apart into.
func _comes_out_text(gun: ItemInstance) -> String:
	var recipe: RecipeDefinition = _catalog.dismantle_of(gun.definition_id)
	var parts: PackedStringArray = ["%s %d" % [_name_of(recipe.result_id), recipe.result_quantity]]
	if gun.loaded_rounds > 0:
		parts.append("남은 탄 %d" % gun.loaded_rounds)
	for attachment_id: String in gun.attachments:
		parts.append(_name_of(attachment_id))
	return "나오는 것: " + ", ".join(parts)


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
	for page: Page in PAGES:
		_tabs[page] = _button(PAGES[page][0], PAGES[page][1], show_page.bind(page))
		_tabs[page].toggle_mode = true
		header.add_child(_tabs[page])
	var close_button: Button = _button(NODE_CLOSE, "닫기", close)
	close_button.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	header.add_child(close_button)
	var columns: BoxContainer = _box(false, 24)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(columns)
	for page: Page in PAGES:
		_lists[page] = _build_thing_list(page) if THING_PAGES.has(page) else _build_list(page)
		# All of them beside each other would be wider than the game window.
		_lists[page].visible = page == _page
		columns.add_child(_lists[page])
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


func _build_list(page: Page) -> Control:
	var scroll: ScrollContainer = _scroll_list()
	var list: BoxContainer = scroll.get_child(0) as BoxContainer
	var heading: String = ""
	for recipe: RecipeDefinition in _recipes:
		if _page_of(recipe) != page:
			continue
		if not _chosen.has(page):
			_chosen[page] = recipe
		var wanted: String = recipe.group if page == Page.GUNS else (COOKING_TITLE if recipe.skill_id == SkillCatalog.COOKING else WEAPONS_TITLE)
		if wanted != heading:
			heading = wanted
			list.add_child(_label(heading, SettingsMenuTheme.HEADING))
		_rows[recipe.recipe_id] = _list_row(ROW_PREFIX + recipe.recipe_id, _name_of(recipe.result_id), choose.bind(recipe.recipe_id))
		list.add_child(_rows[recipe.recipe_id])
	return scroll


## Filled by _list_things.
func _build_thing_list(page: Page) -> Control:
	var scroll: ScrollContainer = _scroll_list()
	var list: BoxContainer = scroll.get_child(0) as BoxContainer
	list.add_child(_label(THING_PAGES[page][1], SettingsMenuTheme.HEADING))
	_nothing[page] = _label(THING_PAGES[page][3], SettingsMenuTheme.NOTE)
	_nothing[page].name = THING_PAGES[page][2]
	list.add_child(_nothing[page])
	_thing_rows[page] = _box(true, 6)
	list.add_child(_thing_rows[page])
	return scroll


## A list can be longer than the window is high.
func _scroll_list() -> ScrollContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size.x = LIST_WIDTH_PX
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list: BoxContainer = _box(true, 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return scroll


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
	if not THING_PAGES.has(_page):
		start_requested.emit(_chosen[_page].recipe_id, "")
		return
	for item: ItemInstance in _things[_page]:
		if item.item_instance_id == _chosen_item_id[_page]:
			_asked = _name_of(item.definition_id)
			start_requested.emit(_recipe_for(_page, item).recipe_id, item.item_instance_id)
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
