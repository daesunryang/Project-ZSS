extends TestCase
## Grenades on the client (docs/09 §14.32, docs/11 §2.26). Headless: the
## rules and the nodes, not how it looks.

const THROWER: String = "player_000001"
const NOW: float = 100.0
const FUSE_SEC: float = 3.0
const FROM: Vector3 = Vector3(2, 0, 3)
const LANDING: Vector3 = Vector3(2, 0, -7)
const STEEPEST: float = -1.2

var _settings: GrenadeSettings = null
var _view: GrenadeView = null
var _actor: StyleAActor = null


func before_each() -> void:
	_settings = GrenadeSettings.new()
	_actor = null
	_view = GrenadeView.new(_settings, func(id: String) -> StyleAActor: return _actor if id == THROWER else null)
	_view.set_process(false)


func after_each() -> void:
	_view.free()
	if _actor != null:
		_actor.free()


func _row(item_id: String, definition_id: String, quantity: int) -> Dictionary:
	var item: ItemInstance = ItemInstance.new()
	item.item_instance_id = item_id
	item.definition_id = definition_id
	item.quantity = quantity
	return item.to_dict()


func _event(event_type: String, landing: Vector3 = LANDING) -> Dictionary:
	return {
		GrenadeNetModule.KEY_EVENT_TYPE: event_type,
		GrenadeNetModule.KEY_ATTACKER_ID: THROWER,
		GrenadeNetModule.KEY_POSITION: FROM,
		GrenadeNetModule.KEY_LANDING: landing,
		GrenadeNetModule.KEY_FUSE: FUSE_SEC,
	}


func _blasts() -> int:
	return _view.get_children().filter(func(child: Node) -> bool: return child is ExplosionView).size()


func test_the_first_blast_is_read_ahead_when_the_game_starts() -> void:
	assert_eq(_blasts(), 0)
	tree.root.add_child(_view)
	var blasts: Array[Node] = _view.get_children().filter(func(child: Node) -> bool: return child is ExplosionView)
	assert_eq(blasts.size(), 1)
	assert_eq((blasts[0] as ExplosionView)._picture.layers, 0, "nobody sees it")


func test_only_a_grenade_under_the_cursor_is_aimed() -> void:
	var inventory: Array[Dictionary] = [_row("item_1", "dev_bandage", 2), _row("item_2", _settings.item_id, 3)]
	assert_eq(_view.selected_row(inventory, "item_1"), {})
	assert_eq(_view.selected_row(inventory, ""), {})
	var row: Dictionary = _view.selected_row(inventory, "item_2")
	assert_eq(str(row.get("item_instance_id", "")), "item_2")


func test_the_camera_says_how_far() -> void:
	assert_eq(_view.distance_for(0.0, STEEPEST), _settings.max_range_m, "level")
	assert_eq(_view.distance_for(0.2, STEEPEST), _settings.max_range_m, "looking up")
	assert_true(is_equal_approx(_view.distance_for(STEEPEST, STEEPEST), _settings.min_range_m), "straight down")
	assert_true(is_equal_approx(_view.distance_for(STEEPEST * 0.5, STEEPEST), (_settings.max_range_m + _settings.min_range_m) * 0.5))


func test_the_aim_shows_and_hides() -> void:
	assert_false(_view.is_aiming())
	_view.set_aim(FROM, 0.0, 10.0)
	assert_true(_view.is_aiming())
	assert_eq(_view._mesh.get_surface_count(), 2, "the arc and the ring of the blast")
	assert_true(_view._aim[1].is_equal_approx(LANDING), "yaw 0 is towards -Z")
	_view.clear_aim()
	assert_eq(_view._mesh.get_surface_count(), 0)


func test_a_grenade_flies_lies_and_blows_up() -> void:
	_view.on_event(_event(GrenadeService.EVENT_THROWN), NOW)
	assert_eq(_view.flight_count(), 1)
	var body: MeshInstance3D = _view._flights[0].body
	assert_not_null(body.mesh, "the model of the item")
	assert_false(body.visible, "still in the hand")
	_view.update(NOW + GrenadeView.RELEASE_SEC)
	assert_true(body.visible)
	assert_true(body.position.is_equal_approx(FROM + Vector3.UP * GrenadeView.HAND_HEIGHT_M), "it leaves the hand: %s" % str(body.position))
	_view.update(NOW + GrenadeView.RELEASE_SEC + _view._flights[0].flight_sec * 0.5)
	assert_true(body.position.y > GrenadeView.HAND_HEIGHT_M, "over the hand half way")
	_view.update(NOW + FUSE_SEC - 0.1)
	assert_true(body.position.is_equal_approx(LANDING + Vector3.UP * GrenadeView.REST_HEIGHT_M), "it lies there: %s" % str(body.position))
	_view.on_event(_event(GrenadeService.EVENT_EXPLODED, LANDING + Vector3(1, 0, 0)), NOW + FUSE_SEC)
	assert_eq(_view.flight_count(), 1, "another grenade blew up")
	_view.on_event(_event(GrenadeService.EVENT_EXPLODED), NOW + FUSE_SEC)
	assert_eq(_view.flight_count(), 0)
	assert_eq(_blasts(), 2)


func test_a_farthest_throw_lands_before_the_fuse_ends() -> void:
	assert_true(GrenadeView.RELEASE_SEC + _settings.max_range_m / GrenadeView.FLIGHT_MPS < _settings.fuse_sec)


func test_a_grenade_whose_blast_is_never_told_goes() -> void:
	_view.on_event(_event(GrenadeService.EVENT_THROWN), NOW)
	_view.update(NOW + FUSE_SEC + GrenadeView.LOST_AFTER_SEC - 0.1)
	assert_eq(_view.flight_count(), 1)
	_view.update(NOW + FUSE_SEC + GrenadeView.LOST_AFTER_SEC)
	assert_eq(_view.flight_count(), 0)


func test_the_thrower_swings_with_the_grenade_and_lets_it_go() -> void:
	_actor = StyleAActor.create("person", THROWER)
	assert_not_null(_actor)
	tree.root.add_child(_actor)
	_view.on_event(_event(GrenadeService.EVENT_THROWN), NOW)
	assert_not_null(_actor._weapon, "in the hand")
	assert_eq(_actor._weapon_id, _settings.item_id)
	_view.update(NOW + GrenadeView.RELEASE_SEC)
	assert_null(_actor._weapon, "gone from the hand when it flies")


func test_refusals_have_a_text_and_the_interval_has_none() -> void:
	assert_eq(GrenadeView.result_text(true, ""), "")
	assert_eq(GrenadeView.result_text(false, GrenadeService.REASON_ON_COOLDOWN), "")
	assert_eq(GrenadeView.result_text(false, GrenadeService.REASON_NO_GRENADE), "수류탄이 없습니다")
	assert_true(GrenadeView.result_text(false, "player_resting").contains("player_resting"))
