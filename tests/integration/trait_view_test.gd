extends TestCase
## The trait picker of the character creation screen (docs/11 "특성
## 고르기"), in a real (headless) SceneTree: the rows are built from the
## trait data in three groups, a toggle changes the points, a trait a chosen
## one excludes is disabled and says why, the confirm button is off while
## the points are below 0, and what leaves the screen carries the traits.

var _screen: CharacterCreationScreen = null
var _requests: Array[Array] = []


func before_each() -> void:
	GameLogger.set_capture(true)
	_screen = null
	_requests = []


func after_each() -> void:
	if _screen != null and is_instance_valid(_screen):
		_screen.free()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _shipped_rules() -> CharacterRules:
	return CharacterRules.new(CharacterSettings.load_or_default(), AppearanceCatalog.load_directory(), TraitRules.new(TraitSettings.load_or_default(), TraitCatalog.load_directory()))


func _open_screen(rules: CharacterRules) -> CharacterCreationScreen:
	var scene: PackedScene = load(CharacterCreationScreen.SCENE_PATH) as PackedScene
	if scene == null:
		fail("the creation screen scene does not load")
		return null
	_screen = scene.instantiate() as CharacterCreationScreen
	if _screen == null:
		fail("the scene root is not a CharacterCreationScreen")
		return null
	tree.root.add_child(_screen)
	_screen.setup(rules, 20261130)
	_screen.create_requested.connect(func(character_name: String, appearance: Dictionary, traits: PackedStringArray, look: Dictionary) -> void: _requests.append([character_name, appearance, traits, look]))
	_screen.open(true)
	return _screen


## Clicks the toggle of a trait the way a player does.
func _click(trait_id: String) -> void:
	var toggle: CheckBox = _screen.trait_toggle(trait_id)
	if toggle == null or toggle.disabled:
		fail("toggle of %s missing or disabled" % trait_id)
		return
	toggle.button_pressed = not toggle.button_pressed


func _description(trait_id: String) -> String:
	return (_screen.trait_row(trait_id).get_node(CharacterCreationScreen.NODE_TRAIT_DESCRIPTION) as Label).text


func _cost(trait_id: String) -> String:
	return (_screen.trait_row(trait_id).get_node(CharacterCreationScreen.NODE_TRAIT_HEAD).get_node(CharacterCreationScreen.NODE_TRAIT_COST) as Label).text


# ------------------------------------------------------------ tests

func test_the_picker_builds_one_row_per_trait_in_three_groups() -> void:
	var rules: CharacterRules = _shipped_rules()
	var screen: CharacterCreationScreen = _open_screen(rules)
	if screen == null:
		return
	var catalog: TraitCatalog = rules.traits.catalog
	assert_eq(screen.trait_ids().size(), catalog.size(), "one row per trait of the data")
	var expected: PackedStringArray = []
	var rows: VBoxContainer = screen.get_node("%TraitRows") as VBoxContainer
	for kind: String in TraitDefinition.KINDS:
		var title: Label = rows.get_node_or_null(CharacterCreationScreen.TRAIT_GROUP_PREFIX + kind) as Label
		assert_not_null(title, "group %s" % kind)
		if title != null:
			assert_eq(title.text, TraitPresentationFormatter.group_title(kind))
		for definition: TraitDefinition in catalog.definitions_of_kind(kind):
			expected.append(definition.trait_id)
	assert_eq(screen.trait_ids(), expected, "good, skill, bad; cheapest first")
	for trait_id: String in catalog.trait_ids():
		var definition: TraitDefinition = catalog.get_definition(trait_id)
		var toggle: CheckBox = screen.trait_toggle(trait_id)
		assert_not_null(toggle, trait_id)
		if toggle == null:
			continue
		assert_eq(toggle.text, definition.display_name, "the name comes from the data")
		assert_false(toggle.button_pressed)
		assert_false(toggle.disabled)
		assert_eq(_description(trait_id), definition.description)
		assert_eq(_cost(trait_id), TraitPresentationFormatter.format_cost(definition.point_cost))
	assert_eq(_cost("steady_nerves").left(1), "−", "a good trait costs points")
	assert_eq(_cost("faint_hearted").left(1), "+", "a bad trait gives points")
	assert_eq((screen.get_node("%TraitPointsLabel") as Label).text, TraitPresentationFormatter.format_points(0))
	assert_eq((screen.get_node("%TraitHintLabel") as Label).text, "")
	assert_false(screen.is_confirm_disabled(), "no traits: the character can be created")
	assert_true((screen.get_node("%TraitRows") as Control).get_parent() is ScrollContainer, "the list scrolls")


func test_points_conflicts_and_the_confirm_button() -> void:
	var rules: CharacterRules = _shipped_rules()
	var screen: CharacterCreationScreen = _open_screen(rules)
	if screen == null:
		return
	var catalog: TraitCatalog = rules.traits.catalog
	var nerves_cost: int = catalog.get_definition("steady_nerves").point_cost
	var points: Label = screen.get_node("%TraitPointsLabel") as Label
	var hint: Label = screen.get_node("%TraitHintLabel") as Label
	(screen.get_node("%NameEdit") as LineEdit).text = "김철수"
	# A good trait first: the points fall below 0 and the button goes off.
	_click("steady_nerves")
	assert_eq(screen.chosen_traits(), PackedStringArray(["steady_nerves"]))
	assert_eq(screen.remaining_points(), -nerves_cost)
	assert_eq(points.text, TraitPresentationFormatter.format_points(-nerves_cost))
	assert_true(screen.is_confirm_disabled(), "below 0: cannot start")
	assert_eq(hint.text, TraitPresentationFormatter.format_points_problem(-nerves_cost), "and the screen says why")
	(screen.get_node("%ConfirmButton") as Button).pressed.emit()
	assert_eq(_requests.size(), 0, "nothing leaves the screen below 0")
	# What it excludes is disabled, with the reason.
	var blocked: CheckBox = screen.trait_toggle("faint_hearted")
	assert_true(blocked.disabled)
	assert_eq(_description("faint_hearted"), TraitPresentationFormatter.format_conflict(catalog.get_definition("steady_nerves").display_name))
	assert_eq(_description("faint_hearted"), "담력과 함께 고를 수 없음")
	assert_false(screen.trait_toggle("clumsy").disabled, "other traits stay free")
	# A bad trait pays for it.
	_click("clumsy")
	assert_eq(screen.remaining_points(), -nerves_cost - catalog.get_definition("clumsy").point_cost)
	assert_true(screen.remaining_points() >= 0)
	assert_false(screen.is_confirm_disabled())
	assert_eq(hint.text, "")
	assert_true(screen.trait_toggle("cat_step").disabled, "clumsy excludes cat step")
	# Taking the good trait off frees what it excluded.
	_click("steady_nerves")
	assert_false(screen.trait_toggle("faint_hearted").disabled)
	assert_eq(_description("faint_hearted"), catalog.get_definition("faint_hearted").description)
	_click("steady_nerves")
	# While a request waits the button is off; a refusal turns it on again.
	(screen.get_node("%ConfirmButton") as Button).pressed.emit()
	assert_eq(_requests.size(), 1, "one request")
	if _requests.size() == 1:
		assert_eq(_requests[0][0], "김철수")
		assert_eq(_requests[0][2], PackedStringArray(["clumsy", "steady_nerves"]), "the chosen traits, sorted")
		assert_true(rules.check_request(_requests[0][0], _requests[0][1], _requests[0][2]).ok, "what leaves the screen passes the server's rules")
	assert_true(screen.is_confirm_disabled(), "waiting for the answer")
	screen.show_server_reason(TraitRules.REASON_POINTS_NEGATIVE)
	assert_false(screen.is_confirm_disabled())
	assert_eq((screen.get_node("%ErrorLabel") as Label).text, TraitPresentationFormatter.format_reason(TraitRules.REASON_POINTS_NEGATIVE))
	# Closing and opening again keeps the choice (a variation of the last one).
	screen.close()
	screen.open(false)
	assert_eq(screen.chosen_traits(), PackedStringArray(["clumsy", "steady_nerves"]))
	assert_true(screen.trait_toggle("clumsy").button_pressed)


func test_a_screen_without_trait_data_has_no_picker_rows() -> void:
	var screen: CharacterCreationScreen = _open_screen(CharacterRules.new(CharacterSettings.load_or_default(), AppearanceCatalog.load_directory()))
	if screen == null:
		return
	assert_eq(screen.trait_ids().size(), 0)
	assert_false(screen.is_confirm_disabled())
	(screen.get_node("%NameEdit") as LineEdit).text = "김철수"
	(screen.get_node("%ConfirmButton") as Button).pressed.emit()
	assert_eq(_requests.size(), 1)
	if _requests.size() == 1:
		assert_eq(_requests[0][2], PackedStringArray())
