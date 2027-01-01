extends TestCase
## The build menu (F-12, docs/11 §2.35): what it lists and says about a piece, and how one
## gets into the hand. In a client session: tests/integration/build_menu_view_test.gd.

const SELF: String = "player_000001"
const LISTED: PackedStringArray = ["dev_floor 1", "dev_wall 2", "dev_door 3", "window_wall 7", "fence 8", "fence_gate 9", "barricade ", "dev_storage_box 4", "campfire 5", "workbench 6", "bed 0", "garden_bed ", "rain_barrel "]

var _stage: Node3D = null
var _canvas: Control = null
var _hud: Label = null
var _module: StructureNetModule = null
var _build: BuildPresentation = null
var _window: BuildWindow = null
var _catalog: StructureCatalog = null
var _may_open: bool = true
var _closed: int = 0


func before_each() -> void:
	var settings: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	ClientInputActions.register(CameraSettings.new(), settings)
	_catalog = StructureCatalog.load_directory()
	_module = StructureNetModule.new(StructureNetSettings.new(), _catalog)
	_stage = Node3D.new()
	tree.root.add_child(_stage)
	_hud = Label.new()
	var world: ClientWorldState = ClientWorldState.new()
	world.local_player_id = SELF
	_build = BuildPresentation.new(_stage, _hud, settings, BuildingSettings.load_or_default(), _catalog, ItemCatalog.load_directory(), _module, world)
	_may_open = true
	_closed = 0
	# The headless window is a few pixels large.
	_canvas = Control.new()
	_canvas.size = Vector2(1280.0, 720.0)
	tree.root.add_child(_canvas)
	_window = BuildWindow.new()
	_canvas.add_child(_window)
	_window.setup(_build, ItemCatalog.load_directory(), SettingsMenuSettings.load_or_default(), func() -> bool: return _may_open)
	_window.closed.connect(func() -> void: _closed += 1)


func after_each() -> void:
	_canvas.free()
	_stage.free()
	_hud.free()
	_module.free()
	for action: StringName in InputMap.get_actions():
		if not str(action).begins_with("ui_"):
			InputMap.erase_action(action)


# ------------------------------------------------------------ helpers

func _row(definition_id: String) -> Button:
	return _window.find_child(BuildWindow.ROW_PREFIX + definition_id, true, false) as Button


## "piece key" of every row, from the top.
func _rows() -> PackedStringArray:
	var lines: PackedStringArray = []
	for row: Node in _window.find_children(BuildWindow.ROW_PREFIX + "*", "Button", true, false):
		lines.append("%s %s" % [str(row.name).trim_prefix(BuildWindow.ROW_PREFIX), (row.get_node(BuildWindow.NODE_REASON) as Label).text])
	return lines


## The name, the line and the needs of the chosen piece.
func _about() -> PackedStringArray:
	var needs: Node = _window.find_child(BuildWindow.NODE_NEEDS, true, false)
	var lines: PackedStringArray = [(needs.get_parent().get_child(1) as Label).text, (needs.get_parent().get_child(2) as Label).text]
	for index: int in range(0, needs.get_child_count(), 2):
		lines.append(("%s %s" % [(needs.get_child(index) as Label).text, (needs.get_child(index + 1) as Label).text]).strip_edges())
	return lines


func _bag(units: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for definition_id: String in units:
		var item: ItemInstance = ItemInstance.new()
		item.item_instance_id = "item_%06d" % (rows.size() + 1)
		item.definition_id = definition_id
		item.quantity = units[definition_id]
		item.location_type = ItemInstance.LOCATION_INVENTORY
		item.location_id = "inventory_000001"
		item.slot_id = "%s%d" % [InventoryService.SLOT_PREFIX, rows.size()]
		rows.append(item.to_dict())
	return rows


## The mouse on a row, as the interface tells it.
func _mouse(definition_id: String, pressed: bool, double_click: bool = false, inside: bool = true) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.double_click = double_click
	_row(definition_id).gui_input.emit(event)
	if not pressed and inside:
		_row(definition_id).pressed.emit()


func _key(key: Key, pressed: bool = true) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


# ------------------------------------------------------------ tests

func test_every_piece_a_player_can_build_is_listed_with_its_key() -> void:
	_window.open()
	assert_eq(_rows(), LISTED, "nothing that only the map places")
	assert_eq(LISTED.size(), _catalog.player_buildable_ids().size())
	# A key that is bound anew is shown from the next time on.
	_window.close()
	ClientInputActions.rebind_key(ClientInputActions.BUILD_BED, KEY_J, 0.5)
	_window.open()
	assert_true(_rows().has("bed J"), str(_rows()))


func test_every_piece_says_what_it_is_for_and_has_a_model() -> void:
	_window.open()
	for piece: StructureDefinition in _build.pieces():
		_row(piece.definition_id).pressed.emit()
		assert_eq(_about()[0], piece.display_name)
		assert_false(_about()[1].is_empty(), piece.definition_id)
		assert_eq(_window._model.mesh, StructureVisuals.model_of(piece.definition_id), piece.definition_id)
		assert_not_null(_window._model.mesh, piece.definition_id)
		assert_eq(_window._leaf.mesh != null, piece.is_door, "%s: a door is shown with its leaf" % piece.definition_id)
		assert_eq(_window._slant.rotation.z, 0.0, "%s stands" % piece.definition_id)
		assert_true(_row(piece.definition_id).button_pressed)
	await tree.process_frame
	await tree.process_frame
	# The longest list and the longest text stay inside the window.
	_row("barricade").pressed.emit()
	await tree.process_frame
	var panel: Rect2 = (_window.find_child("Panel", true, false) as Control).get_global_rect()
	assert_eq(panel.size, BuildWindow.PANEL_SIZE)
	assert_true(panel.encloses(_row("bed").get_global_rect()), "%s in %s" % [_row("bed").get_global_rect(), panel])
	assert_true(panel.encloses((_window.find_child(BuildWindow.NODE_PICK, true, false) as Button).get_global_rect()))


func test_it_says_what_a_piece_takes_and_how_long_it_holds() -> void:
	_window.open()
	_window.refresh(_bag({"dev_wood": 10, "dev_nails": 3}))
	_row("barricade").pressed.emit()
	assert_eq(_about().slice(2), PackedStringArray(["재료 못 3/6  모자람", "목재 10/6", "고철 0/2  모자람", "시간 12초", "버팀 좀비 하나가 부수는 데 90초"]))
	_window.refresh(_bag({"dev_wood": 10, "dev_nails": 6, "scrap_metal": 2}))
	assert_eq(_about().slice(2, 5), PackedStringArray(["재료 못 6/6", "목재 10/6", "고철 2/2"]), "told at once")
	# [piece, seconds one zombie needs; "" = zombies leave it alone]
	for row: Array in [["dev_wall", "60"], ["window_wall", "45"], ["dev_door", "30"], ["fence", "18"], ["dev_floor", ""], ["bed", ""], ["campfire", ""]]:
		_row(row[0]).pressed.emit()
		assert_eq(_about()[-1], "버팀 좀비 하나가 부수는 데 %s초" % row[1] if row[1] != "" else "시간 %d초" % roundi(_catalog.get_definition(row[0]).build_work_sec), str(row))


func test_costs_fall_with_the_construction_level_while_it_is_open() -> void:
	var settings: SkillSettings = SkillSettings.load_or_default()
	var skills: ClientSkillState = ClientSkillState.new(settings)
	_build.set_skills(skills, settings)
	_build.select("bed")
	_window.open()
	_window.refresh(_bag({}))
	assert_eq(_about()[2], "재료 못 0/8  모자람")
	var full: Dictionary[String, int] = _catalog.get_definition("bed").build_costs
	skills.rows = [{SkillService.KEY_SKILL_ID: SkillService.SKILL_CONSTRUCTION, SkillService.KEY_LEVEL: settings.max_level}]
	var lower: Dictionary[String, int] = _build.shown_costs(_catalog.get_definition("bed"))
	assert_true(lower["dev_nails"] < full["dev_nails"], "setup")
	_window.refresh(_bag({}))
	assert_eq(_about()[2], "재료 못 0/%d  모자람" % lower["dev_nails"])


func test_picking_a_piece_takes_it_in_the_hand_and_closes() -> void:
	_build.select("dev_wall")
	_window.open()
	assert_eq(_about()[0], "벽", "it opens with what is in the hand")
	_mouse("barricade", true)
	_mouse("barricade", false)
	assert_eq([_window.is_open(), _build.selected_definition_id(), _about()[0]], [true, "dev_wall", "바리케이드"], "one click only shows it")
	(_window.find_child(BuildWindow.NODE_PICK, true, false) as Button).pressed.emit()
	assert_eq([_window.is_open(), _closed, _build.selected_definition_id()], [false, 1, "barricade"], "although nothing for it is carried")


func test_a_double_click_picks_when_the_button_is_let_go() -> void:
	_window.open()
	_mouse("fence", true)
	_mouse("fence", false)
	_mouse("fence", true, true)
	assert_true(_window.is_open(), "the press would place the piece as well")
	_mouse("fence", false)
	assert_eq([_window.is_open(), _build.selected_definition_id()], [false, "fence"])
	# Let go elsewhere it was no double click, and the next click is a first one.
	_window.open()
	_mouse("bed", true, true)
	_mouse("bed", false, false, false)
	_mouse("workbench", true)
	_mouse("workbench", false)
	assert_eq([_window.is_open(), _build.selected_definition_id()], [true, "fence"])


func test_the_crafting_key_opens_it_when_the_owner_says_so() -> void:
	_may_open = false
	_key(KEY_TAB)
	_key(KEY_TAB, false)
	assert_false(_window.is_open())
	_may_open = true
	_key(KEY_TAB)
	_key(KEY_TAB, false)
	assert_true(_window.is_open() and _window.blocks_game_input())
	_key(KEY_TAB)
	assert_eq([_window.is_open(), _window.blocks_game_input()], [false, true], "the closing key is still held")
	_key(KEY_TAB, false)
	assert_false(_window.blocks_game_input())


func test_the_hud_names_the_menu_only_while_building() -> void:
	_build.select("barricade")
	_build._refresh_hud()
	assert_contains(_hud.text, "건축 모드 [L]: 꺼짐 | 바리케이드 | 회전 0 [.]")
	_build._build_mode = true
	_build._refresh_hud()
	assert_contains(_hud.text, "건축 모드 [L]: 켜짐 | 바리케이드 | 고르기 [Tab] | 회전 0 [.]")
