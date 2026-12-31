extends TestCase
## CraftingWindow (F-8, docs/11 §2.32): what it shows and asks for, without a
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
	_window.start_requested.connect(func(recipe_id: String) -> void: _started.append(recipe_id))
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


## recipe id -> what the list says beside it.
func _reasons() -> Dictionary[String, String]:
	var reasons: Dictionary[String, String] = {}
	for recipe: RecipeDefinition in _recipes.all():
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
		"stew": "불 없음", "fried_rice": "불 없음", "cooked_ramen": "불 없음", "mixed_grill": "불 없음", "jam": "불 없음", "boiled_water": "불 없음", "salad": "채소 없음",
		"melee_spear": "도구 없음", "melee_nail_bat": "망치 없음", "melee_barbed_wire_bat": "망치 없음"})
	_window.refresh({"vegetable": 1, "melee_hammer": 1, "melee_machete": 1, "dev_wood": 1, "melee_wooden_bat": 1, "dev_nails": 9}, true, "", 0.0)
	assert_eq(_reasons(), {
		"stew": "냄비 없음", "fried_rice": "프라이팬 없음", "cooked_ramen": "양은 냄비 없음", "mixed_grill": "석쇠 없음", "jam": "냄비 없음", "boiled_water": "주전자 없음", "salad": "채소 모자람",
		"melee_spear": "목재 모자람", "melee_nail_bat": "못 모자람", "melee_barbed_wire_bat": "철사 없음"})
	await tree.process_frame
	for row_name: String in ["stew", "melee_spear"]:
		var row: Rect2 = _button(CraftingWindow.ROW_PREFIX + row_name).get_global_rect()
		var reason: Rect2 = (_button(CraftingWindow.ROW_PREFIX + row_name).get_node(CraftingWindow.NODE_REASON) as Label).get_global_rect()
		assert_true(row.encloses(reason) and absf(row.get_center().y - reason.get_center().y) <= 1.0, "the reason is inside its row: %s %s" % [row, reason])
	for recipe: RecipeDefinition in _recipes.all():
		_window.refresh(_all_for(recipe.recipe_id), true, "", 0.0)
		assert_eq(_reasons()[recipe.recipe_id], "", recipe.recipe_id + " can be made")


func test_the_details_count_what_the_player_has() -> void:
	_window.open()
	_window.choose("stew")
	_window.refresh({"raw_meat": 3, "vegetable": 1, "dev_water_bottle": 1}, false, "", 0.0)
	assert_eq(Array(_needs()), ["재료 생고기 3/1", "감자 0/1  모자람", "채소 1/1", "생수 1/1", "도구 냄비  없음", "곳 타는 모닥불 옆  불 없음", "시간 40초"])
	assert_true(_button(CraftingWindow.NODE_MAKE).disabled)
	_window.refresh(_all_for("stew"), true, "", 0.0)
	assert_eq(Array(_needs()).slice(4), ["도구 냄비", "곳 타는 모닥불 옆", "시간 40초"])
	assert_false(_button(CraftingWindow.NODE_MAKE).disabled)
	_window.choose("melee_spear")
	assert_eq(Array(_needs()), ["재료 목재 0/2  모자람", "도구 부엌칼 또는 사냥칼 또는 마체테  없음", "곳 아무 데서나", "시간 20초"])
	_window.refresh({"dev_wood": 2, "melee_machete": 1}, false, "", 0.0)
	assert_eq(_needs()[1], "도구 마체테", "any of the knives will do")


func test_make_asks_for_the_chosen_recipe_and_a_running_work_can_be_stopped() -> void:
	_window.open()
	_button(CraftingWindow.ROW_PREFIX + "salad").pressed.emit()
	_window.refresh(_all_for("salad"), false, "", 0.0)
	_button(CraftingWindow.NODE_MAKE).pressed.emit()
	assert_eq(_started, ["salad"] as Array[String])
	var work: Control = _find(CraftingWindow.NODE_WORK) as Control
	assert_false(work.visible)
	_window.refresh(_all_for("salad"), false, "salad", 0.25)
	assert_true(work.visible, "a bar in the place of the button")
	assert_false(_button(CraftingWindow.NODE_MAKE).visible)
	assert_eq((work.get_child(1) as ProgressBar).value, 0.25)
	_button(CraftingWindow.NODE_STOP).pressed.emit()
	assert_eq(_stops, 1)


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
	_window.refresh({}, false, "stew", 0.5)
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
	_window.refresh({}, false, "", 0.0)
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
	_window.close()
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	assert_false(_window.is_processing())


## What the player can do something about has a sentence of its own.
func test_the_reasons_are_told_in_korean() -> void:
	var refusals: PackedStringArray = ["player_resting", PostureService.REASON_PLAYER_PRONE, CraftingService.REASON_BUSY, CraftingService.REASON_ALREADY_CRAFTING, CraftingRules.REASON_FIRE_OUT, CraftingRules.REASON_TOOL_MISSING, CraftingRules.REASON_MATERIALS_MISSING, NetworkService.RATE_LIMITED]
	for reason: String in refusals:
		assert_false(ClientPresentationFormatter.format_crafting_refusal(reason).contains(reason), reason)
	var ends: PackedStringArray = [CraftingService.STOP_FINISHED, CraftingService.STOP_STOPPED, CraftingService.STOP_MOVED, CraftingService.STOP_INTERRUPTED, CraftingService.STOP_SWITCHED, CraftingRules.REASON_FIRE_OUT, CraftingRules.REASON_TOOL_MISSING, CraftingRules.REASON_MATERIALS_MISSING, "player_resting", PostureService.REASON_PLAYER_PRONE]
	for reason: String in ends:
		var text: String = ClientPresentationFormatter.format_crafting_end("스튜", reason)
		assert_false(text.is_empty() or text.contains(reason), reason)
	assert_eq(ClientPresentationFormatter.format_crafting_end("스튜", CraftingService.STOP_FINISHED), "스튜 완성")
	assert_eq(ClientPresentationFormatter.format_crafting_end("스튜", "player_dead"), "")
