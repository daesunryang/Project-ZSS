extends TestCase
## The client mirror of who is making what (F-8, docs/09 §14.33). Over the
## network: tests/integration/crafting_net_test.gd.

const ALICE: String = "player_000001"
const BOB: String = "player_000002"

var _state: ClientCraftingState = null
var _changes: Array[String] = []
var _endings: Array[Array] = []


func before_each() -> void:
	GameLogger.set_capture(true)
	_state = ClientCraftingState.new()
	_changes = []
	_endings = []
	_state.crafting_changed.connect(func(player_id: String) -> void: _changes.append(player_id))
	_state.crafting_ended.connect(func(player_id: String, recipe_id: String, reason: String) -> void: _endings.append([player_id, recipe_id, reason]))


func after_each() -> void:
	GameLogger.set_capture(false)
	# The lambdas above hold this test, which holds the state.
	_state = null


func _row(player_id: String, recipe_id: String, done: float = 0.0, left_sec: float = 10.0, reason: String = "", fire_id: String = "") -> Dictionary:
	return {"player_id": player_id, "recipe_id": recipe_id, "place_id": fire_id, "done": done, "left_sec": left_sec, "reason": reason}


func test_the_progress_goes_on_by_itself_but_never_past_the_end() -> void:
	assert_eq([_state.recipe_of(ALICE), _state.place_of(ALICE), _state.share_of(ALICE, 0)], ["", "", 0.0])
	assert_eq(_state.apply_rows([_row(ALICE, "stew", 0.5, 20.0, "", "structure_000001")], 1000), 1)
	assert_eq([_state.recipe_of(ALICE), _state.place_of(ALICE)], ["stew", "structure_000001"])
	assert_eq(_state.share_of(ALICE, 1000), 0.5)
	assert_true(is_equal_approx(_state.share_of(ALICE, 11000), 0.75))
	assert_eq(_state.share_of(ALICE, 900000), 1.0, "done is what the server says, not the clock")
	assert_eq(_state.recipe_of(ALICE), "stew")
	# A wound makes the rest take longer.
	assert_eq(_state.apply_rows([_row(ALICE, "stew", 0.75, 40.0)], 11000), 1)
	assert_true(is_equal_approx(_state.share_of(ALICE, 31000), 0.875))
	assert_eq(_changes, [ALICE, ALICE] as Array[String])


func test_an_end_names_what_was_made_and_why_it_ended() -> void:
	_state.apply_rows([_row(ALICE, "salad"), _row(BOB, "jam")], 0)
	_state.apply_rows([_row(ALICE, "", 0.0, 0.0, "finished")], 0)
	assert_eq(_endings, [[ALICE, "salad", "finished"]] as Array[Array])
	assert_eq([_state.recipe_of(ALICE), _state.recipe_of(BOB)], ["", "jam"])
	# An end nobody knew the start of, and a player that left, are no endings.
	_state.apply_rows([_row(ALICE, "", 0.0, 0.0, "moved")], 0)
	_state.remove_player(BOB)
	assert_eq(_endings.size(), 1)
	assert_eq(_state.recipe_of(BOB), "")


func test_a_join_replaces_everything() -> void:
	_state.apply_rows([_row(ALICE, "salad")], 0)
	assert_true(_state.apply_join({"schema_version": 1, "players": [_row(BOB, "stew", 0.25, 30.0)]}, 5000))
	assert_eq([_state.recipe_of(ALICE), _state.recipe_of(BOB), _state.share_of(BOB, 5000)], ["", "stew", 0.25])
	for bad: Dictionary in [{}, {"schema_version": 2, "players": []}, {"schema_version": 1, "players": {}}, {"schema_version": 1, "players": [], "more": 1}]:
		assert_false(_state.apply_join(bad, 0), str(bad))
		assert_eq(_state.recipe_of(BOB), "", "nobody is at work after a bad fragment")


func test_rows_that_are_no_rows_are_dropped() -> void:
	assert_true(ClientCraftingState.is_valid_row(_row(ALICE, "stew")), "setup")
	var bad: Array = [
		null, 5, [], {}, _row("", "stew"), _row(ALICE, "stew", 1.5), _row(ALICE, "stew", -0.1), _row(ALICE, "stew", NAN), _row(ALICE, "stew", 0.0, INF),
		_row(ALICE, "stew", 0.0, -1.0), _row(ALICE, "stew", 0.0, 1.0, "moved"), _row(ALICE, ""), _row(ALICE, "s".repeat(65)), _row("p".repeat(65), "stew"),
	]
	var wrong_type: Dictionary = _row(ALICE, "stew")
	wrong_type["done"] = "0.5"
	var too_much: Dictionary = _row(ALICE, "stew")
	too_much["materials"] = []
	bad.append_array([wrong_type, too_much])
	for value: Variant in bad:
		assert_eq(_state.apply_rows([value], 0), 0, str(value))
	assert_eq(_changes.size(), 0)
	var many: Array = []
	many.resize(ClientCraftingState.MAX_ROWS + 1)
	many.fill(_row(ALICE, "stew"))
	assert_eq(_state.apply_rows(many, 0), 0, "too many rows")
	assert_eq(_state.recipe_of(ALICE), "")
