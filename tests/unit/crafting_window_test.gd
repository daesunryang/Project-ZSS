extends TestCase
## CraftingWindow (F-8, F-10, docs/11 §2.32): what it shows and asks for, without a
## server. In a client session: tests/integration/crafting_view_test.gd.

var _canvas: Control = null
var _window: CraftingWindow = null
var _recipes: RecipeCatalog = null
var _started: Array[String] = []
var _stops: int = 0
var _may_open: bool = true


func before_each() -> void:
	ClientInputActions.register(CameraSettings.load_or_default(), ClientPresentationSettings.load_or_default())
	_recipes = RecipeCatalog.load_directory()
	_started = []
	_stops = 0
	_may_open = true
	# The headless window is a few pixels large.
	_canvas = Control.new()
	_canvas.size = Vector2(1280.0, 720.0)
	tree.root.add_child(_canvas)
	_window = CraftingWindow.new()
	_canvas.add_child(_window)
	_window.setup(_recipes, ItemCatalog.load_directory(), SettingsMenuSettings.load_or_default(), func() -> bool: return _may_open)
	_window.start_requested.connect(func(recipe_id: String, item_id: String) -> void: _started.append(recipe_id + ("" if item_id.is_empty() else " " + item_id)))
	_window.stop_requested.connect(func() -> void: _stops += 1)


func after_each() -> void:
	_canvas.free()
	_canvas = null
	_window = null


# ------------------------------------------------------------ helpers

func _find(node_name: String) -> Node:
	return _window.find_child(node_name, true, false)


func _button(node_name: String) -> Button:
	return _find(node_name) as Button


## recipe id -> what the first list (`guns`: that of guns and rounds) says beside it.
func _reasons(guns: bool = false) -> Dictionary[String, String]:
	var reasons: Dictionary[String, String] = {}
	for recipe: RecipeDefinition in _recipes.all():
		if recipe.group.is_empty() == guns:
			continue
		reasons[recipe.recipe_id] = (_button(CraftingWindow.ROW_PREFIX + recipe.recipe_id).get_node(CraftingWindow.NODE_REASON) as Label).text
	return reasons


## The lines of the details, "title text".
func _needs() -> PackedStringArray:
	var lines: PackedStringArray = []
	var cells: Array[Node] = _find(CraftingWindow.NODE_NEEDS).get_children()
	for index: int in range(0, cells.size(), 2):
		lines.append(("%s %s" % [(cells[index] as Label).text, (cells[index + 1] as Label).text]).strip_edges())
	return lines


## Everything one recipe needs.
func _all_for(recipe_id: String) -> Dictionary[String, int]:
	var recipe: RecipeDefinition = _recipes.get_recipe(recipe_id)
	var carried: Dictionary[String, int] = recipe.ingredients.duplicate()
	if not recipe.any_tool_of.is_empty():
		carried[recipe.any_tool_of[0]] = 1
	return carried


## An inventory as the client mirrors it: item id -> units, new.
func _bag(units: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for definition_id: String in units:
		rows.append(_row(definition_id, 1.0, rows.size(), int(units[definition_id])))
	return rows


func _row(definition_id: String, condition: float, slot: int, quantity: int = 1) -> Dictionary:
	var item: ItemInstance = ItemInstance.new()
	item.item_instance_id = "item_%06d" % (slot + 1)
	item.definition_id = definition_id
	item.quantity = quantity
	item.condition = condition
	item.location_type = ItemInstance.LOCATION_INVENTORY
	item.location_id = "inventory_000001"
	item.slot_id = "%s%d" % [InventoryService.SLOT_PREFIX, slot]
	return item.to_dict()


## The repair list from its top, "text | what is missing"; or that of what can be taken apart.
func _worn(prefix: String = CraftingWindow.REPAIR_ROW_PREFIX) -> PackedStringArray:
	var lines: PackedStringArray = []
	for row: Node in _window.find_children(prefix + "*", "Button", true, false):
		lines.append("%s | %s" % [(row as Button).text, (row.get_node(CraftingWindow.NODE_REASON) as Label).text])
	return lines


func _texts() -> PackedStringArray:
	var details: Node = _find(CraftingWindow.NODE_NEEDS).get_parent()
	return PackedStringArray([(details.get_child(1) as Label).text, (details.get_child(2) as Label).text])


func _key(key: Key, pressed: bool = true) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


# ------------------------------------------------------------ tests

func test_every_recipe_is_listed_and_says_what_is_missing_first() -> void:
	_window.open()
	assert_eq(_reasons(), {
		"stew": "불 없음", "fried_rice": "불 없음", "cooked_ramen": "불 없음", "mixed_grill": "불 없음", "jam": "불 없음", "boiled_water": "불 없음", "salad": "채소 없음", "bread": "불 없음", "flour": "밀 없음",
		"melee_spear": "도구 없음", "melee_nail_bat": "망치 없음", "melee_barbed_wire_bat": "망치 없음"})
	_window.refresh(_bag({"vegetable": 1, "melee_hammer": 1, "melee_machete": 1, "dev_wood": 1, "melee_wooden_bat": 1, "dev_nails": 9}), true, "", 0.0)
	assert_eq(_reasons(), {
		"stew": "냄비 없음", "fried_rice": "프라이팬 없음", "cooked_ramen": "양은 냄비 없음", "mixed_grill": "석쇠 없음", "jam": "냄비 없음", "boiled_water": "주전자 없음", "salad": "채소 모자람", "bread": "냄비 없음", "flour": "밀 없음",
		"melee_spear": "목재 모자람", "melee_nail_bat": "못 모자람", "melee_barbed_wire_bat": "철사 없음"})
	await tree.process_frame
	for row_name: String in ["stew", "melee_spear"]:
		var row: Rect2 = _button(CraftingWindow.ROW_PREFIX + row_name).get_global_rect()
		var reason: Rect2 = (_button(CraftingWindow.ROW_PREFIX + row_name).get_node(CraftingWindow.NODE_REASON) as Label).get_global_rect()
		assert_true(row.encloses(reason) and absf(row.get_center().y - reason.get_center().y) <= 1.0, "the reason is inside its row: %s %s" % [row, reason])
	for recipe: RecipeDefinition in _recipes.all():
		_window.refresh(_bag(_all_for(recipe.recipe_id)), true, "", 0.0, SkillSettings.MIN_LEVEL, true)
		assert_eq(_reasons(not recipe.group.is_empty())[recipe.recipe_id], "", recipe.recipe_id + " can be made")


## F-18: guns and their rounds have a list of their own.
func test_guns_and_rounds_are_made_in_the_second_list() -> void:
	_window.open()
	assert_false(_button(CraftingWindow.ROW_PREFIX + "gun_k17_service").is_visible_in_tree(), "not among the food")
	_button(CraftingWindow.NODE_GUNS_TAB).pressed.emit()
	assert_true(_button(CraftingWindow.ROW_PREFIX + "ammo_9mm").is_visible_in_tree())
	assert_false(_button(CraftingWindow.ROW_PREFIX + "stew").is_visible_in_tree())
	assert_eq(_reasons(true).size(), 42)
	assert_eq(_texts()[0], "9mm 탄 x10", "the first one is chosen")
	var bag: Array[Dictionary] = _bag({"gunpowder": 1, "bullet_casings": 10, "scrap_metal": 4, "firearm_parts": 5, "melee_wrench": 1})
	# A fire is no workbench (F-12); rounds need none.
	_window.refresh(bag, true, "", 0.0)
	var reasons: Dictionary[String, String] = _reasons(true)
	assert_eq([reasons["ammo_9mm"], reasons["gun_k17_service"], reasons["gun_r6_service"]], ["망치 없음", "작업대 없음", "작업대 없음"])
	_button(CraftingWindow.ROW_PREFIX + "gun_k17_service").pressed.emit()
	assert_eq(_needs()[3], "곳 작업대 옆  작업대 없음")
	assert_true(_button(CraftingWindow.NODE_MAKE).disabled)
	_window.refresh(bag, false, "", 0.0, SkillSettings.MIN_LEVEL, true)
	reasons = _reasons(true)
	assert_eq([reasons["ammo_9mm"], reasons["gun_k17_service"], reasons["gun_r6_service"], reasons["gun_db_side_by_side"]], ["망치 없음", "", "총 부품 모자람", "고철 모자람"])
	_button(CraftingWindow.ROW_PREFIX + "gun_k17_service").pressed.emit()
	assert_eq(_texts()[0], "K17 제식 권총")
	assert_eq(Array(_needs()), ["재료 총 부품 5/4", "고철 4/4", "도구 렌치", "곳 작업대 옆", "시간 60초"])
	_button(CraftingWindow.NODE_MAKE).pressed.emit()
	assert_eq(_started, ["gun_k17_service"] as Array[String])
	_window.refresh(_bag({}), false, "gun_k17_service", 0.5)
	assert_eq(((_find(CraftingWindow.NODE_WORK) as Control).get_child(0) as Label).text, "K17 제식 권총 만드는 중")
	# Each list keeps what was chosen in it.
	_button(CraftingWindow.NODE_MAKING_TAB).pressed.emit()
	assert_eq(_texts()[0], "스튜 x2")
	_button(CraftingWindow.NODE_GUNS_TAB).pressed.emit()
	assert_eq(_texts()[0], "K17 제식 권총")


func test_carried_guns_are_taken_apart_in_the_last_list() -> void:
	_window.open()
	_button(CraftingWindow.NODE_DISMANTLE_TAB).pressed.emit()
	assert_true((_find(CraftingWindow.NODE_NO_GUNS) as Label).is_visible_in_tree(), "no gun is carried")
	assert_false(_button(CraftingWindow.NODE_MAKE).is_visible_in_tree())
	var loaded: Dictionary = _row("gun_k17_service", 1.0, 0)
	loaded["loaded_rounds"] = 5
	loaded["attachments"] = ["att_red_dot"]
	var bag: Array[Dictionary] = [loaded, _row("gun_h7_bolt", 0.0, 1), _row("melee_hammer", 0.5, 2)]
	_window.refresh(bag, false, "", 0.0)
	assert_eq(_worn(CraftingWindow.DISMANTLE_ROW_PREFIX), PackedStringArray(["H7 볼트액션 소총 부서짐 | 렌치 없음", "K17 제식 권총 | 렌치 없음"]), "new ones too, the most worn first")
	assert_eq(_texts(), PackedStringArray(["H7 볼트액션 소총", "나오는 것: 총 부품 2"]))
	bag.append(_row("melee_wrench", 1.0, 3))
	_window.refresh(bag, false, "", 0.0)
	_button(CraftingWindow.DISMANTLE_ROW_PREFIX + "item_000001").pressed.emit()
	assert_eq(_texts(), PackedStringArray(["K17 제식 권총", "나오는 것: 총 부품 2, 남은 탄 5, 레드 도트"]))
	assert_eq(Array(_needs()), ["도구 렌치", "곳 아무 데서나", "시간 20초"])
	var ask: Button = _button(CraftingWindow.NODE_MAKE)
	assert_eq([ask.disabled, ask.text], [false, "분해하기"])
	ask.pressed.emit()
	assert_eq(_started, ["dismantle_gun item_000001"] as Array[String])
	_window.refresh(bag, false, "dismantle_gun", 0.5)
	assert_eq(((_find(CraftingWindow.NODE_WORK) as Control).get_child(0) as Label).text, "K17 제식 권총 분해하는 중")
	assert_eq([_window.result_name("dismantle_gun"), _window.work_name("dismantle_gun")], ["K17 제식 권총", "분해"])


func test_the_details_count_what_the_player_has() -> void:
	_window.open()
	_window.choose("stew")
	_window.refresh(_bag({"raw_meat": 3, "vegetable": 1, "dev_water_bottle": 1}), false, "", 0.0)
	assert_eq(Array(_needs()), ["재료 생고기 3/1", "감자 0/1  모자람", "채소(아무거나) 1/1", "생수 1/1", "도구 냄비  없음", "곳 타는 모닥불 옆  불 없음", "시간 40초"])
	assert_true(_button(CraftingWindow.NODE_MAKE).disabled)
	_window.refresh(_bag(_all_for("stew")), true, "", 0.0)
	assert_eq(Array(_needs()).slice(4), ["도구 냄비", "곳 타는 모닥불 옆", "시간 40초"])
	assert_false(_button(CraftingWindow.NODE_MAKE).disabled)
	_window.choose("bread")
	_window.refresh(_bag({"dev_water_bottle": 1, "flour": 2}), true, "", 0.0)
	assert_eq(Array(_needs()).slice(0, 2), ["재료 밀가루 2/2", "끓인 물(생수도) 1/1"])
	_window.choose("melee_spear")
	_window.refresh(_bag(_all_for("stew")), true, "", 0.0)
	assert_eq(Array(_needs()), ["재료 목재 0/2  모자람", "도구 부엌칼 또는 사냥칼 또는 마체테  없음", "곳 아무 데서나", "시간 20초"])
	_window.refresh(_bag({"dev_wood": 2, "melee_machete": 1}), false, "", 0.0)
	assert_eq(_needs()[1], "도구 마체테", "any of the knives will do")


func test_make_asks_for_the_chosen_recipe_and_a_running_work_can_be_stopped() -> void:
	_window.open()
	_button(CraftingWindow.ROW_PREFIX + "salad").pressed.emit()
	_window.refresh(_bag(_all_for("salad")), false, "", 0.0)
	_button(CraftingWindow.NODE_MAKE).pressed.emit()
	assert_eq(_started, ["salad"] as Array[String])
	var work: Control = _find(CraftingWindow.NODE_WORK) as Control
	assert_false(work.visible)
	_window.refresh(_bag(_all_for("salad")), false, "salad", 0.25)
	assert_true(work.visible, "a bar in the place of the button")
	assert_false(_button(CraftingWindow.NODE_MAKE).visible)
	assert_eq((work.get_child(1) as ProgressBar).value, 0.25)
	_button(CraftingWindow.NODE_STOP).pressed.emit()
	assert_eq(_stops, 1)


## F-10: the most worn first, what is missing, and what comes out of it.
func test_worn_weapons_are_listed_and_repaired_in_the_second_list() -> void:
	_window.open()
	_window.refresh(_bag({"dev_wood": 5}), false, "", 0.0)
	_button(CraftingWindow.NODE_REPAIR_TAB).pressed.emit()
	assert_false(_button(CraftingWindow.ROW_PREFIX + "stew").is_visible_in_tree(), "one list at a time")
	assert_true((_find(CraftingWindow.NODE_NOTHING_WORN) as Label).is_visible_in_tree(), "nothing is worn")
	assert_false(_button(CraftingWindow.NODE_MAKE).is_visible_in_tree(), "so nothing can be asked for")
	var bag: Array[Dictionary] = [
		_row("melee_hammer", 0.5, 0), _row("melee_fire_axe", 0.372, 1), _row("melee_wooden_bat", 0.0, 2), _row("melee_katana", 1.0, 3),
		_row("scrap_metal", 1.0, 4, 3), _row("gun_k17_service", 0.2, 5)]
	_window.refresh(bag, false, "", 0.0)
	assert_eq(_worn(), PackedStringArray(["나무 방망이 부서짐 | 목재 없음", "K17 제식 권총 20% | 렌치 없음", "소방도끼 37% | 고철 모자람", "망치 50% | 도구 없음"]), "nothing new, and a hammer does not repair itself")
	assert_false((_find(CraftingWindow.NODE_NOTHING_WORN) as Label).visible)
	assert_eq(_texts(), PackedStringArray(["나무 방망이", "부서짐 → 50%"]), "the first one is chosen")
	_button(CraftingWindow.REPAIR_ROW_PREFIX + "item_000002").pressed.emit()
	assert_eq(_texts(), PackedStringArray(["소방도끼", "37% → 87%"]))
	assert_eq(Array(_needs()), ["재료 고철 3/4  모자람", "도구 망치", "곳 아무 데서나", "시간 20초"])
	var ask: Button = _button(CraftingWindow.NODE_MAKE)
	assert_true(ask.disabled)
	# A better repairer needs less (level 10: half).
	_window.refresh(bag, false, "", 0.0, 10)
	assert_eq(_needs()[0], "재료 고철 3/2")
	assert_eq([ask.disabled, ask.text], [false, "고치기"])
	_button(CraftingWindow.REPAIR_ROW_PREFIX + "item_000001").pressed.emit()
	assert_eq(_needs()[1], "도구 망치 또는 렌치  없음")
	assert_eq(_texts()[1], "50% → 100%")
	_window.choose_item("item_000002")
	ask.pressed.emit()
	assert_eq(_started, ["repair_metal item_000002"] as Array[String])
	_window.refresh(bag, false, "repair_metal", 0.5, 10)
	assert_eq(((_find(CraftingWindow.NODE_WORK) as Control).get_child(0) as Label).text, "소방도끼 고치는 중")
	# Still the same one while another is looked at, and in the small bar.
	_window.choose_item("item_000001")
	_window.close()
	assert_eq(((_find(CraftingWindow.NODE_HUD) as Control).get_child(0).get_child(0) as Label).text, "소방도끼 고치는 중")
	assert_eq([_window.result_name("repair_metal"), _window.work_name("repair_metal"), _window.work_name("stew")], ["소방도끼", "수리", "제작"])
	# Repaired: it goes down the list, or off it, and the next one is chosen.
	_window.open()
	bag[0]["condition"] = 1.0
	_window.refresh(bag, false, "", 0.0, 10)
	assert_eq(_worn().size(), 3)
	assert_eq(_texts()[0], "나무 방망이")
	_button(CraftingWindow.NODE_MAKING_TAB).pressed.emit()
	assert_true(_button(CraftingWindow.ROW_PREFIX + "stew").is_visible_in_tree())
	assert_eq(_button(CraftingWindow.NODE_MAKE).text, "만들기")


func test_a_bag_full_of_worn_weapons_does_not_stretch_the_window() -> void:
	var bag: Array[Dictionary] = []
	for slot: int in 24:
		bag.append(_row("melee_barbed_wire_bat", 0.01 * slot, slot))
	_window.open()
	_window.refresh(bag, false, "", 0.0)
	assert_eq(_worn().size(), 24)
	var rows: Dictionary[CraftingWindow.Page, Array] = {
		CraftingWindow.Page.REPAIR: [_button(CraftingWindow.REPAIR_ROW_PREFIX + "item_000001"), _button(CraftingWindow.REPAIR_ROW_PREFIX + "item_000006")],
		CraftingWindow.Page.GUNS: _window.find_children(CraftingWindow.ROW_PREFIX + "*", "Button", true, false).filter(func(row: Node) -> bool: return not _recipes.get_recipe(str(row.name).trim_prefix(CraftingWindow.ROW_PREFIX)).group.is_empty()),
	}
	assert_eq(rows[CraftingWindow.Page.GUNS].size(), 42)
	for page: CraftingWindow.Page in rows:
		_window.show_page(page)
		await tree.process_frame
		await tree.process_frame
		assert_eq((_find("Panel") as Control).size, CraftingWindow.PANEL_SIZE)
		_assert_words_do_not_touch(rows[page])


func _assert_words_do_not_touch(rows: Array) -> void:
	for row: Button in rows:
		var reason: Label = row.get_node(CraftingWindow.NODE_REASON) as Label
		var words: float = row.get_theme_font(&"font").get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size(&"font_size")).x + reason.get_theme_font(&"font").get_string_size(reason.text, HORIZONTAL_ALIGNMENT_LEFT, -1, reason.get_theme_font_size(&"font_size")).x
		assert_true(words + 3.0 * SettingsMenuTheme.BUTTON_PADDING.x < row.size.x, "%s: the words do not touch: %.0f of %.0f px" % [row.text, words, row.size.x])


## 1280x720 and larger show it in its own size.
func test_the_whole_window_is_seen_in_a_small_game_window() -> void:
	_window.open()
	for size: Vector2 in [Vector2(1280.0, 720.0), Vector2(800.0, 450.0), Vector2(640.0, 480.0), Vector2(1920.0, 1080.0)]:
		_canvas.size = size
		await tree.process_frame
		await tree.process_frame
		var panel: Control = _find("Panel") as Control
		var place: Rect2 = panel.get_global_transform() * Rect2(Vector2.ZERO, panel.size)
		assert_true(Rect2(Vector2.ZERO, size).grow(1.0).encloses(place), "%s: %s" % [size, place])
		assert_true((place.get_center() - size * 0.5).length() < 2.0, "in the middle: %s" % place)
		assert_eq(place.size.x < CraftingWindow.PANEL_SIZE.x - 1.0, size.x < CraftingWindow.PANEL_SIZE.x, "smaller only when it must be: %s" % place)
		var screen: Control = _find("Screen") as Control
		assert_true((screen.get_global_transform() * screen.size - size).length() < 1.0, "no click goes past it: %s" % size)


func test_the_hud_bar_stays_while_the_window_is_closed() -> void:
	var hud: Control = _find(CraftingWindow.NODE_HUD) as Control
	assert_false(hud.visible, "nothing is made")
	_window.refresh(_bag({}), false, "stew", 0.5)
	assert_true(hud.visible)
	assert_eq((hud.get_child(0).get_child(0) as Label).text, "스튜 만드는 중")
	await tree.process_frame
	var place: Rect2 = hud.get_global_rect()
	assert_true(absf(place.get_center().x - _window.size.x * 0.5) <= 1.0, "in the middle of the screen: %s" % place)
	assert_true(place.end.y <= _window.size.y - CraftingWindow.HUD_BOTTOM_PX + 1.0 and place.position.y > _window.size.y * 0.5, "above the result lines: %s" % place)
	_window.open()
	assert_false(hud.visible, "the window has its own bar")
	_window.close()
	assert_true(hud.visible)
	_window.refresh(_bag({}), false, "", 0.0)
	assert_false(hud.visible, "it is done")


func test_the_key_opens_and_closes_and_escape_closes() -> void:
	_key(KEY_TAB)
	assert_true(_window.is_open(), "Tab opens")
	_key(KEY_TAB, false)
	_key(KEY_TAB)
	assert_false(_window.is_open(), "Tab closes")
	assert_true(_window.blocks_game_input(), "the closing key is still held")
	_key(KEY_TAB, false)
	assert_false(_window.blocks_game_input())
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE, false)
	assert_false(_window.is_open(), "Esc opens nothing")
	_window.open()
	_key(KEY_ESCAPE)
	assert_false(_window.is_open(), "Esc closes")
	_key(KEY_ESCAPE, false)
	_window.open()
	_button(CraftingWindow.NODE_CLOSE).pressed.emit()
	assert_false(_window.is_open(), "the button closes")
	_may_open = false
	_key(KEY_TAB)
	_key(KEY_TAB, false)
	assert_false(_window.is_open(), "not while the owner says no")


func test_every_result_has_a_model_and_it_is_drawn_only_while_open() -> void:
	var viewport: SubViewport = _window.find_children("*", "SubViewport", true, false)[0]
	var model: MeshInstance3D = viewport.find_children("*", "MeshInstance3D", true, false)[0]
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	_window.open()
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_ALWAYS)
	for recipe: RecipeDefinition in _recipes.all():
		_window.choose(recipe.recipe_id)
		assert_not_null(model.mesh, recipe.recipe_id + " has a model")
	_window.show_page(CraftingWindow.Page.REPAIR)
	for recipe_id: String in ["repair_wood", "repair_metal", "repair_machine", "repair_gun"]:
		for item_id: String in _recipes.get_recipe(recipe_id).repairs:
			_window.refresh([_row(item_id, 0.5, 0)], false, "", 0.0)
			assert_eq(model.mesh, StyleAModels.mesh_for(StyleAModels.item_asset_for(item_id)), item_id)
			assert_not_null(model.mesh, item_id + " has a model")
	_window.close()
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	assert_false(_window.is_processing())


## What the player can do something about has a sentence of its own.
func test_the_reasons_are_told_in_korean() -> void:
	var refusals: PackedStringArray = ["player_resting", PostureService.REASON_PLAYER_PRONE, CraftingService.REASON_BUSY, CraftingService.REASON_ALREADY_CRAFTING, CraftingRules.REASON_FIRE_OUT, CraftingRules.REASON_BENCH_MISSING, CraftingRules.REASON_TOOL_MISSING, CraftingRules.REASON_MATERIALS_MISSING, CraftingRules.REASON_ITEM_MISSING, CraftingRules.REASON_NOT_WORN, NetworkService.RATE_LIMITED]
	for reason: String in refusals:
		assert_false(ClientPresentationFormatter.format_crafting_refusal(reason).contains(reason), reason)
	var ends: PackedStringArray = [CraftingService.STOP_FINISHED, CraftingService.STOP_STOPPED, CraftingService.STOP_MOVED, CraftingService.STOP_INTERRUPTED, CraftingService.STOP_SWITCHED, CraftingRules.REASON_FIRE_OUT, CraftingRules.REASON_BENCH_MISSING, CraftingRules.REASON_TOOL_MISSING, CraftingRules.REASON_MATERIALS_MISSING, CraftingRules.REASON_ITEM_MISSING, "player_resting", PostureService.REASON_PLAYER_PRONE]
	for reason: String in ends:
		var works: PackedStringArray = [ClientPresentationFormatter.WORK_MAKING, ClientPresentationFormatter.WORK_REPAIR, ClientPresentationFormatter.WORK_DISMANTLING]
		for work: String in works:
			var text: String = ClientPresentationFormatter.format_crafting_end("스튜", reason, work)
			assert_false(text.is_empty() or text.contains(reason), reason)
			assert_false(Array(works).any(func(other: String) -> bool: return other != work and text.contains(other)), text)
	assert_eq(ClientPresentationFormatter.format_crafting_end("삽", CraftingService.STOP_FINISHED, "수리"), "삽 수리 완료")
	assert_eq(ClientPresentationFormatter.format_crafting_end("삽", CraftingService.STOP_STOPPED, "분해"), "분해를 그만뒀습니다")
	assert_eq(ClientPresentationFormatter.format_crafting_end("삽", CraftingService.STOP_MOVED, "분해"), "움직여서 분해가 멈췄습니다")
	assert_eq(ClientPresentationFormatter.format_crafting_end("스튜", CraftingService.STOP_FINISHED), "스튜 완성")
	assert_eq(ClientPresentationFormatter.format_crafting_end("스튜", "player_dead"), "")
