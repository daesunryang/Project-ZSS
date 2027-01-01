class_name CraftingWindow
extends ListWindow
## The crafting window and the small bar that is left of it while it is
## closed (F-8, docs/11 §2.32): what can be made, what it takes, what of that
## the player has; and in lists of their own guns and rounds (F-18), what is
## worn and can be repaired (F-10), and the guns that can be taken apart.
##
## What it says about "can be made" is CraftingRules' answer to what the
## client knows; the server decides. It sends nothing itself: the owner
## (ClientView) connects start_requested and stop_requested, and calls refresh()
## while it is open or something is made.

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
const NODE_MAKE: String = "MakeButton"
const NODE_STOP: String = "StopButton"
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

## The works of FarmingService, which are on no page -> ["... 중", what it is called].
const GARDEN_WORKS: Dictionary[String, Array] = {
	FarmRules.ACTION_PLANT: ["심는", "심기"],
	FarmRules.ACTION_HARVEST: ["거두는", "거두기"],
}

const PREVIEW_HEIGHT_PX: float = 190.0
const HUD_WIDTH_PX: float = 260.0
## Above the lines that tell the results of what the player did.
const HUD_BOTTOM_PX: float = 118.0

var _catalog: RecipeCatalog = null
var _recipes: Array[RecipeDefinition] = []
var _skills: SkillSettings = null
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

var _rows: Dictionary[String, Button] = {}
var _tabs: Dictionary[Page, Button] = {}
var _lists: Dictionary[Page, Control] = {}
var _thing_rows: Dictionary[Page, BoxContainer] = {}
var _nothing: Dictionary[Page, Label] = {}
var _details: Control = null
var _make: Button = null
var _work: Control = null
var _work_name: Label = null
var _bar: ProgressBar = null
var _message: Label = null
var _hud: Control = null
var _hud_name: Label = null
var _hud_bar: ProgressBar = null


func setup(recipes: RecipeCatalog, items: ItemCatalog, look: SettingsMenuSettings, may_open: Callable) -> void:
	_catalog = recipes
	_recipes = recipes.all()
	_skills = SkillSettings.load_or_default()
	_build_frame("제작", items, look, may_open)
	_build_lists()
	_build_hud()
	choose(_recipes[0].recipe_id)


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
	if GARDEN_WORKS.has(recipe_id):
		return GARDEN_WORKS[recipe_id][1]
	return PAGES[_page_of(_catalog.get_recipe(recipe_id))][4]


## The page a recipe belongs to.
static func _page_of(recipe: RecipeDefinition) -> Page:
	if recipe == null or not recipe.needs_item():
		return Page.MAKING if recipe == null or recipe.group.is_empty() else Page.GUNS
	return Page.DISMANTLE if recipe.repairs.is_empty() else Page.REPAIR


func _on_open_changed() -> void:
	show_message("")
	_show_all()


# ------------------------------------------------------------ what it shows

func _show_all() -> void:
	var busy: bool = not _working.is_empty()
	_hud.visible = busy and not _open
	_hud_name.text = "%s 중" % GARDEN_WORKS[_working][0] if GARDEN_WORKS.has(_working) else "%s %s 중" % [result_name(_working), PAGES[_page_of(_catalog.get_recipe(_working))][3]]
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
	_clear_needs()
	_add_materials(recipe.ingredients, carried)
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


func _show_model(item_id: String) -> void:
	_show_mesh(StyleAModels.mesh_for(StyleAModels.item_asset_for(item_id)))


# ------------------------------------------------------------ building

func _build_lists() -> void:
	for page: Page in PAGES:
		_tabs[page] = _button(PAGES[page][0], PAGES[page][1], show_page.bind(page))
		_tabs[page].toggle_mode = true
		_header.add_child(_tabs[page])
	_header.move_child(_header.get_node(NODE_CLOSE), -1)
	for page: Page in PAGES:
		_lists[page] = _build_thing_list(page) if THING_PAGES.has(page) else _build_list(page)
		# All of them beside each other would be wider than the game window.
		_lists[page].visible = page == _page
		_columns.add_child(_lists[page])
	_details = _build_details()
	_columns.add_child(_details)
	_message = _label("", SettingsMenuTheme.WARNING)
	_message.name = NODE_MESSAGE
	_layout.add_child(_message)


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


func _build_details() -> Control:
	var details: BoxContainer = _build_about(PREVIEW_HEIGHT_PX)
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


