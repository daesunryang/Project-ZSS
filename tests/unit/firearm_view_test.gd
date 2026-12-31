extends TestCase
## F-17: what the client shows of the guns (FirearmView, the aim button and
## the gun in a StyleAActor's hand). Headless: the rules and the nodes, not
## how it looks.

const RIFLE: String = "gun_ars_short"
const RIFLE_AMMO: String = "ammo_556"
const LOCAL: String = "player_000001"
const OTHER: String = "player_000002"
const NOW: float = 100.0
const TICK: float = 0.016

var _firearms: FirearmCatalog = null
var _items: ItemCatalog = null
var _rules: FirearmSettings = null
var _actors: Dictionary[String, StyleAActor] = {}
var _view: FirearmView = null


func before_each() -> void:
	_firearms = FirearmCatalog.load_directory()
	_items = ItemCatalog.load_directory()
	_rules = FirearmSettings.new()
	_actors = {}
	_view = FirearmView.new(_firearms, _rules, func(id: String) -> StyleAActor: return _actors.get(id, null))
	_view.follow(LOCAL)


func after_each() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)
	_view.free()
	for actor: StyleAActor in _actors.values():
		actor.free()


func _row(item_id: String, definition_id: String, slot: int, quantity: int = 1, rounds: int = 0) -> Dictionary:
	var item: ItemInstance = ItemInstance.new()
	item.item_instance_id = item_id
	item.definition_id = definition_id
	item.quantity = quantity
	item.slot_id = "slot_%03d" % slot
	item.loaded_rounds = rounds
	return item.to_dict()


func _inventory() -> Array[Dictionary]:
	return [
		_row("item_000001", "dev_bandage", 0, 2),
		_row("item_000002", RIFLE_AMMO, 1, 40),
		_row("item_000003", "gun_c10_classic", 3, 1, 5),
		_row("item_000004", RIFLE, 2, 1, 12),
		_row("item_000005", RIFLE_AMMO, 4, 7),
	]


func _shot(shooter_id: String, pellets: int = 1) -> Dictionary:
	var rows: Array = []
	for index: int in range(pellets):
		rows.append({ClientFirearmState.PELLET_END: Vector2(float(index), -20.0), ClientFirearmState.PELLET_TARGET_ID: "", ClientFirearmState.PELLET_TARGET_DIED: false})
	return {
		ClientFirearmState.KEY_SEQUENCE: 1,
		ClientFirearmState.KEY_EVENT_TYPE: ClientFirearmState.EVENT_SHOT,
		ClientFirearmState.KEY_ATTACKER_ID: shooter_id,
		ClientFirearmState.KEY_FIREARM_ID: RIFLE,
		ClientFirearmState.KEY_POSITION: Vector3.ZERO,
		ClientFirearmState.KEY_WORLD_TIME: 1.0,
		ClientFirearmState.KEY_AIM_YAW: 0.0,
		ClientFirearmState.KEY_PELLETS: rows,
	}


func _reload_event(event_type: String) -> Dictionary:
	return {
		ClientFirearmState.KEY_SEQUENCE: 1,
		ClientFirearmState.KEY_EVENT_TYPE: event_type,
		ClientFirearmState.KEY_ATTACKER_ID: LOCAL,
		ClientFirearmState.KEY_FIREARM_ID: RIFLE,
		ClientFirearmState.KEY_POSITION: Vector3.ZERO,
		ClientFirearmState.KEY_WORLD_TIME: 1.0,
		ClientFirearmState.KEY_DURATION: 2.0,
	}


func test_the_cursor_chooses_the_gun_and_the_hud_line_counts_its_rounds() -> void:
	var inventory: Array[Dictionary] = _inventory()
	var rifle: FirearmDefinition = _firearms.get_definition(RIFLE)
	assert_not_null(rifle, "test setup: the shipped rifle")
	assert_eq(rifle.ammo_item_id, RIFLE_AMMO)
	# The cursor on a gun: that gun, and its id is sent.
	assert_eq(FirearmView.gun_row(inventory, "item_000003", _firearms)["definition_id"], "gun_c10_classic")
	assert_eq(FirearmView.request_item_id(inventory, "item_000003", _firearms), "item_000003")
	# The cursor on something else: "" is sent and the server takes the gun
	# in the lowest slot; the HUD shows that one.
	for selected: String in ["item_000001", "item_000002", "", "item_999999"]:
		assert_eq(FirearmView.request_item_id(inventory, selected, _firearms), "", selected)
		assert_eq(FirearmView.gun_row(inventory, selected, _firearms)["item_instance_id"], "item_000004", "the lowest slot: " + selected)
	assert_eq(FirearmView.spare_rounds(inventory, RIFLE_AMMO), 47, "every stack of that ammunition")
	assert_eq(FirearmView.spare_rounds(inventory, "ammo_12ga"), 0)
	var rifle_name: String = _items.get_definition(RIFLE).display_name
	assert_eq(FirearmView.hud_text(inventory, "item_000004", _firearms, _items, false), "%s · 탄창 12/%d · 예비 47" % [rifle_name, rifle.magazine_size])
	assert_eq(FirearmView.hud_text(inventory, "item_000004", _firearms, _items, true), "%s · 탄창 12/%d · 예비 47 · 장전 중" % [rifle_name, rifle.magazine_size])
	var no_guns: Array[Dictionary] = [_row("item_000001", "dev_bandage", 0, 2)]
	assert_eq(FirearmView.gun_row(no_guns, "item_000001", _firearms), {})
	assert_eq(FirearmView.hud_text(no_guns, "item_000001", _firearms, _items, false), "", "no gun, no line")
	assert_eq(FirearmView.hud_text([], "", _firearms, _items, false), "")


func test_a_broken_gun_is_passed_over() -> void:
	var inventory: Array[Dictionary] = _inventory()
	inventory[3]["condition"] = 0.0
	inventory.append(_row("item_000006", "att_suppressor_rifle", 5))
	assert_eq(FirearmView.request_item_id(inventory, "item_000004", _firearms), "")
	assert_eq(FirearmView.gun_row(inventory, "item_000004", _firearms)["item_instance_id"], "item_000003", "the next gun is aimed")
	assert_eq(FirearmView.fit_target(inventory, "item_000006", "item_000004", _firearms), "", "nothing goes on it")
	assert_false(FirearmView.is_for_fitting(inventory, "item_000004", _firearms))
	assert_eq(FirearmView.fit_line(inventory, "item_000004", _firearms, _items, "K"), "")
	inventory[2]["condition"] = 0.0
	assert_eq(FirearmView.hud_text(inventory, "item_000004", _firearms, _items, false), "", "no gun left")


func test_results_are_worded_and_the_interval_refusal_is_quiet() -> void:
	assert_eq(FirearmView.result_text(true, ""), "")
	assert_eq(FirearmView.result_text(false, FirearmService.REASON_ON_COOLDOWN), "", "a held trigger must not flicker texts")
	assert_eq(FirearmView.result_text(false, FirearmService.REASON_RELOADING), "")
	for reason: String in [FirearmService.REASON_MAGAZINE_EMPTY, FirearmService.REASON_NO_AMMO, FirearmService.REASON_NO_FIREARM, FirearmService.REASON_MAGAZINE_FULL]:
		assert_false(FirearmView.result_text(false, reason).is_empty(), reason)
		assert_false(FirearmView.result_text(false, reason).contains(reason), "worded, not the code: " + reason)
	assert_contains(FirearmView.result_text(false, "something_new"), "something_new", "an unknown reason is shown as it is")


func test_the_trigger_asks_once_per_pull_or_per_interval_when_held() -> void:
	var automatic: FirearmDefinition = _firearms.get_definition(RIFLE)
	assert_true(automatic.automatic, "test setup: an automatic gun")
	var single: FirearmDefinition = _firearms.get_definition("gun_c10_classic")
	assert_false(single.automatic, "test setup: a gun that is not")
	assert_false(_view.wants_shot(false, false, single, NOW), "no trigger, no shot")
	assert_true(_view.wants_shot(true, true, single, NOW), "the pull")
	assert_false(_view.wants_shot(false, true, single, NOW + single.fire_interval_sec * 2.0), "holding fires a single-shot gun once")
	assert_false(_view.wants_shot(true, true, single, NOW + single.fire_interval_sec * 0.5), "a second pull inside the interval is not sent")
	assert_true(_view.wants_shot(true, true, single, NOW + single.fire_interval_sec), "after it, it is")
	# Held with an automatic gun: one request per interval.
	var shots: int = 0
	var start: float = NOW + 10.0
	var frames: int = roundi(automatic.fire_interval_sec * 10.0 / 0.001)
	for frame: int in range(frames):
		if _view.wants_shot(frame == 0, true, automatic, start + frame * 0.001):
			shots += 1
	assert_true(shots == 10 or shots == 11, "ten intervals held: %d shots" % shots)
	# At 60 pictures a second a held trigger still asks at the rate of the gun.
	automatic = automatic.duplicate() as FirearmDefinition
	automatic.fire_interval_sec = 0.075
	var asked: int = 0
	for frame: int in range(600):
		asked += 1 if _view.wants_shot(false, true, automatic, start + 50.0 + frame / 60.0) else 0
	assert_true(absi(asked - 133) <= 1, "10 s at 800 a minute: %d" % asked)
	# No gun in the mirror: every pull asks, the server answers.
	assert_true(_view.wants_shot(true, true, null, start + 100.0))
	assert_false(_view.wants_shot(false, true, null, start + 101.0))
	# Reloading: nothing is asked until it ended.
	_view.on_event(_reload_event(ClientFirearmState.EVENT_RELOAD_STARTED), start + 200.0)
	assert_true(_view.is_reloading())
	assert_false(_view.wants_shot(true, true, automatic, start + 201.0))
	# Rounds that go in one by one: a pull ends that, a held trigger does not.
	assert_eq(single.loading(), FirearmDefinition.Loading.ONE_BY_ONE, "test setup")
	assert_false(_view.wants_shot(false, true, single, start + 201.0))
	assert_true(_view.wants_shot(true, true, single, start + 201.0))
	_view.on_event(_reload_event(ClientFirearmState.EVENT_RELOADED), start + 202.0)
	assert_false(_view.is_reloading())
	assert_true(_view.wants_shot(true, true, single, start + 203.0))
	_view.on_event(_reload_event(ClientFirearmState.EVENT_RELOAD_STARTED), start + 204.0)
	_view.on_event(_reload_event(ClientFirearmState.EVENT_RELOAD_CANCELLED), start + 205.0)
	assert_false(_view.is_reloading(), "a cancelled reload ends the mark too")


func test_a_shot_flashes_draws_its_pellets_and_widens_the_local_spread() -> void:
	var rifle: FirearmDefinition = _firearms.get_definition(RIFLE)
	assert_true(rifle.recoil > 0.0, "test setup: a gun that kicks")
	assert_eq(_view.expected_spread_deg(rifle, NOW), rifle.spread_deg, "steady before the first shot")
	_view.on_event(_shot(OTHER, 8), NOW)
	assert_eq(_view.tracer_count(), 8, "one line per pellet")
	assert_true(_view.is_flashing())
	assert_eq(_view.expected_spread_deg(rifle, NOW), rifle.spread_deg, "somebody else's shot does not move my aim")
	_view.update(NOW + FirearmView.FLASH_SEC + TICK)
	assert_false(_view.is_flashing(), "the flash is short")
	_view.update(NOW + FirearmView.TRACER_SEC + TICK)
	assert_eq(_view.tracer_count(), 0, "the lines are gone after about a tenth of a second")
	# My own shot: the expected spread is the server's rule on my events.
	_view.on_event(_shot(LOCAL), NOW + 1.0)
	assert_true(absf(_view.expected_spread_deg(rifle, NOW + 1.0) - FirearmHitRules.current_spread_deg(rifle.spread_deg, rifle.recoil)) < 0.0001)
	assert_eq(_view.expected_spread_deg(rifle, NOW + 1.0 + rifle.recoil / _rules.bloom_recovery_per_sec + TICK), rifle.spread_deg, "and it recovers")
	for shot: int in range(100):
		_view.on_event(_shot(LOCAL), NOW + 2.0)
	assert_true(absf(_view.expected_spread_deg(rifle, NOW + 2.0) - rifle.spread_deg * (1.0 + _rules.max_bloom)) < 0.0001, "capped like the server's")
	# The aim line can be drawn and removed (no window here: no errors is the check).
	_view.set_aim(rifle, Vector3.ZERO, 0.5, NOW + 2.0)
	_view.update(NOW + 2.0)
	_view.set_aim(null, Vector3.ZERO, 0.0, NOW + 3.0)
	_view.update(NOW + 3.0)
	# The muzzle is ahead of the shooter along the aim (yaw 0 = -Z).
	var muzzle: Vector3 = FirearmView.muzzle_point(Vector3(1.0, 0.0, 2.0), 0.0)
	assert_true(is_equal_approx(muzzle.x, 1.0) and is_equal_approx(muzzle.z, 2.0 - FirearmView.MUZZLE_FORWARD_M), str(muzzle))


func test_no_aim_line_is_drawn_from_a_gun_that_is_being_reloaded() -> void:
	var rifle: FirearmDefinition = _firearms.get_definition(RIFLE)
	_view.set_aim(rifle, Vector3.ZERO, 0.0, NOW)
	_view.update(NOW)
	assert_eq(_view._mesh.get_surface_count(), 1, "test setup: the line")
	_view.on_event(_reload_event(ClientFirearmState.EVENT_RELOAD_STARTED), NOW + 0.1)
	_view.update(NOW + 0.1)
	assert_eq(_view._mesh.get_surface_count(), 0)
	_view.on_event(_reload_event(ClientFirearmState.EVENT_RELOADED), NOW + 2.1)
	_view.update(NOW + 2.1)
	assert_eq(_view._mesh.get_surface_count(), 1)


func test_the_flame_of_a_shot_points_along_the_aim_and_goes_with_the_flash() -> void:
	for yaw: float in [0.0, 0.9, -2.4]:
		var shot: Dictionary = _shot(OTHER)
		shot[ClientFirearmState.KEY_AIM_YAW] = yaw
		_view.on_event(shot, NOW)
		var flames: Array[Node] = _view.find_children("*", "Sprite3D", true, false)
		assert_eq(flames.size(), 2, "two crossed pictures, seen from every side")
		for flame: Sprite3D in flames:
			var flash: Node3D = flame.get_parent()
			assert_true(flash.visible, "lit together with the light")
			var along: Vector3 = (flash.basis * flame.basis).y.normalized()
			assert_true(along.is_equal_approx(FirearmHitRules.point_along(Vector3.ZERO, yaw, 1.0)), "%s at yaw %s" % [along, yaw])
	_view.update(NOW + FirearmView.FLASH_SEC + TICK)
	assert_false(_view.is_flashing())


## Nobody announces the aim of somebody else: the shot itself raises the gun.
func test_a_shot_leaves_the_muzzle_of_the_gun_in_the_hand() -> void:
	var parts: SurvivorParts = SurvivorParts.create("male")
	var actor: StyleAActor = parts.actor
	_actors[OTHER] = actor
	tree.root.add_child(actor)
	actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, INF)
	actor._animation.advance(TICK)
	_view.on_event(_shot(OTHER), NOW)
	var muzzle: Vector3 = actor.gun_muzzle()
	assert_true(muzzle.y > 1.2 and muzzle.z < -0.4, "the gun is up and ahead (yaw 0 = -Z): %s" % muzzle)
	assert_true(_view._flash.position.distance_to(muzzle) < 0.001, "%s, the muzzle %s" % [_view._flash.position, muzzle])
	assert_true((_view._tracers[0][0] as Vector3).distance_to(muzzle) < 0.001)


func test_the_gun_is_in_the_hand_for_a_shot_and_while_the_local_player_aims() -> void:
	var rifle: FirearmDefinition = _firearms.get_definition(RIFLE)
	for id: String in [LOCAL, OTHER]:
		_actors[id] = StyleAActor.create("person")
		assert_not_null(_actors[id], "test setup: a body")
	# No model yet: a box with the grip at the origin and the muzzle along -Z.
	var stand_in: Node3D = StyleAActor.firearm_model("gun_without_a_model")
	assert_true(stand_in is MeshInstance3D)
	var box: AABB = (stand_in as MeshInstance3D).mesh.get_aabb()
	assert_true(stand_in.position.z + box.position.z < 0.0 and stand_in.position.z + box.end.z > 0.0 and absf(stand_in.position.z + box.position.z) > stand_in.position.z + box.end.z, "the long end points along -Z")
	stand_in.free()
	# Somebody's shot: the gun appears, and leaves after a moment.
	_view.on_event(_shot(OTHER), NOW)
	assert_eq(_actors[OTHER].shown_firearm_id(), RIFLE)
	assert_not_null(_actors[OTHER].find_child(StyleAActor.FIREARM_MODEL_NAME, true, false), "a model in the hand")
	assert_eq(_actors[LOCAL].shown_firearm_id(), "")
	_view.update(NOW + FirearmView.HELD_SEC + TICK)
	assert_eq(_actors[OTHER].shown_firearm_id(), "")
	# The local player aims: it stays for as long as the aim does.
	_view.set_aim(rifle, Vector3.ZERO, 0.0, NOW + 10.0)
	assert_eq(_actors[LOCAL].shown_firearm_id(), RIFLE)
	_view.on_event(_shot(LOCAL), NOW + 10.0)
	_view.update(NOW + 10.0 + FirearmView.HELD_SEC + TICK)
	assert_eq(_actors[LOCAL].shown_firearm_id(), RIFLE, "still aiming")
	_view.set_aim(null, Vector3.ZERO, 0.0, NOW + 20.0)
	assert_eq(_actors[LOCAL].shown_firearm_id(), "", "the aim ended")
	# A shot from the hip of the local player shows it for a moment too.
	_view.on_event(_shot(LOCAL), NOW + 30.0)
	assert_eq(_actors[LOCAL].shown_firearm_id(), RIFLE)
	_view.update(NOW + 30.0 + FirearmView.HELD_SEC + TICK)
	assert_eq(_actors[LOCAL].shown_firearm_id(), "")
	# A shooter this view has no body for is no error.
	_view.on_event(_shot("player_000099"), NOW + 40.0)


## The view comes near over the right shoulder for as long as the aim is held,
## and looks the same way all the time: the aim does not move with it.
func test_the_camera_comes_near_while_the_local_player_aims() -> void:
	var client: ClientView = (load("res://scenes/main/client_view.tscn") as PackedScene).instantiate() as ClientView
	tree.root.add_child(client)
	client._state = ClientWorldState.new()
	client._state.local_player_id = LOCAL
	client._player_visuals[LOCAL] = client._make_player_visual(LOCAL)
	client._players_root.add_child(client._player_visuals[LOCAL])
	client._firearm_view.follow(LOCAL)
	client._update_camera(TICK)
	var tag: Label3D = client._player_visuals[LOCAL].get_node(ClientView.PLAYER_TAG_NODE) as Label3D
	assert_eq(tag.transparency, 0.0)
	var camera: Camera3D = client._camera
	var target: Vector3 = Vector3.UP * client._settings.target_height_m
	var far: Transform3D = camera.global_transform
	assert_true(absf(far.origin.distance_to(target) - client._settings.camera_distance_m) < 0.001, "test setup: the usual distance")
	client._firearm_view.set_aim(_firearms.get_definition(RIFLE), Vector3.ZERO, 0.0, NOW)
	client._update_camera(TICK)
	assert_true(camera.global_position.distance_to(far.origin) < 0.6, "it moves, it does not jump: %s" % camera.global_position)
	for _tick: int in 30:
		client._update_camera(TICK)
	var beside: Vector3 = target + far.basis.x * client._settings.aim_shoulder_m
	assert_true(absf(camera.global_position.distance_to(beside) - client._settings.aim_camera_distance_m) < 0.001, str(camera.global_position))
	assert_true(camera.global_basis.is_equal_approx(far.basis), "the same direction")
	assert_eq(tag.transparency, 1.0, "the own name is not in the way of the aim")
	client._firearm_view.set_aim(null, Vector3.ZERO, 0.0, NOW + 1.0)
	for _tick: int in 60:
		client._update_camera(TICK)
	assert_eq(tag.transparency, 0.0)
	assert_true(camera.global_transform.is_equal_approx(far), "back where it was: %s, before %s" % [camera.global_position, far.origin])
	client.free()


## Who fired the last round, or takes an empty gun in the hand, has it open.
func test_an_emptied_gun_is_seen_open() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	for id: String in [LOCAL, OTHER]:
		_actors[id] = SurvivorParts.create("male").actor
		tree.root.add_child(_actors[id])
	var shot: Dictionary = _shot(OTHER)
	_view.on_event(shot, NOW)
	var aim: AimPose = _actors[OTHER].get_node("AimPose") as AimPose
	assert_false(aim._emptied)
	shot[ClientFirearmState.KEY_EMPTIED] = true
	_view.on_event(shot, NOW + 0.1)
	assert_true(aim._emptied, "the last round")
	_view.set_aim(_firearms.get_definition(RIFLE), Vector3.ZERO, 0.0, NOW, true)
	aim = _actors[LOCAL].get_node("AimPose") as AimPose
	assert_true(aim._emptied, "taken in the hand empty")
	var event: Dictionary = _reload_event(ClientFirearmState.EVENT_RELOAD_STARTED)
	event[ClientFirearmState.KEY_EMPTIED] = true
	event[ClientFirearmState.KEY_ROUNDS] = 12
	_view.on_event(event, NOW + 1.0)
	assert_eq(aim._plan.part_at(0.0), 1.0, "the bolt waits for the magazine")
	_view.on_event(_reload_event(ClientFirearmState.EVENT_RELOAD_STARTED), NOW + 9.0)
	assert_eq(aim._plan.part_at(0.0), 0.0, "an event without the word: a round is left")


## Two guns of the same kind: the one taken up looks as it is, not as the last one.
func test_another_gun_of_the_same_kind_is_another_gun() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	for id: String in [LOCAL, OTHER]:
		_actors[id] = SurvivorParts.create("male").actor
		tree.root.add_child(_actors[id])
	var rifle: FirearmDefinition = _firearms.get_definition(RIFLE)
	for emptied: bool in [true, false, true]:
		_view.set_aim(rifle, Vector3.ZERO, 0.0, NOW, emptied, [], "item_%s" % emptied)
		assert_eq((_actors[LOCAL].get_node("AimPose") as AimPose)._emptied, emptied, "the own gun")
		var event: Dictionary = _handled(ClientFirearmState.EVENT_AIMED, OTHER)
		event[ClientFirearmState.KEY_EMPTIED] = emptied
		_view.on_event(event, NOW)
		assert_eq((_actors[OTHER].get_node("AimPose") as AimPose)._emptied, emptied, "somebody else's")
	# The same gun is not opened by the inventory before its last shot is seen.
	_view.set_aim(rifle, Vector3.ZERO, 0.0, NOW, false, [], "item_a")
	_view.set_aim(rifle, Vector3.ZERO, 0.0, NOW, true, [], "item_a")
	assert_false((_actors[LOCAL].get_node("AimPose") as AimPose)._emptied)
	# A reload stays with the gun it was begun with.
	_view.on_event(_reload_event(ClientFirearmState.EVENT_RELOAD_STARTED), NOW)
	assert_true(_actors[LOCAL].is_reloading())
	_view.set_aim(rifle, Vector3.ZERO, 0.0, NOW, false, [], "item_b")
	assert_false(_actors[LOCAL].is_reloading())


## The server says whether something is in the gun when a reload ends early.
func test_a_reload_that_put_rounds_in_ends_with_a_ready_gun() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	_actors[OTHER] = SurvivorParts.create("male").actor
	tree.root.add_child(_actors[OTHER])
	for loaded: bool in [true, false]:
		var event: Dictionary = _handled(ClientFirearmState.EVENT_RELOAD_STARTED, OTHER)
		event[ClientFirearmState.KEY_FIREARM_ID] = "gun_sg6_pump"
		event[ClientFirearmState.KEY_DURATION] = 3.0
		event[ClientFirearmState.KEY_EMPTIED] = true
		event[ClientFirearmState.KEY_ROUNDS] = 5
		_view.on_event(event, NOW)
		var aim: AimPose = _actors[OTHER].get_node("AimPose") as AimPose
		for _tick: int in 60:
			aim._process(TICK)
			_actors[OTHER]._animation.advance(TICK)
		event = _handled(ClientFirearmState.EVENT_RELOAD_CANCELLED, OTHER)
		event[ClientFirearmState.KEY_FIREARM_ID] = "gun_sg6_pump"
		event[ClientFirearmState.KEY_EMPTIED] = not loaded
		_view.on_event(event, NOW + 1.0)
		assert_eq(aim._plan.is_between_shots(), loaded, "worked only with a round to bring into the chamber")
		assert_eq(aim._stopping, not loaded)
		for _tick: int in 60:
			aim._process(TICK)
			_actors[OTHER]._animation.advance(TICK)


## The case of somebody's shot lies on the ground they stand on.
func test_a_shot_leaves_a_case_on_the_ground() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	_actors[OTHER] = SurvivorParts.create("male").actor
	tree.root.add_child(_actors[OTHER])
	_actors[OTHER].position = Vector3(4.0, 2.0, 1.0)
	_actors[OTHER].sync_pose(_actors[OTHER].position, 0.0, 1, 20.0, INF)
	for shot: int in 3:
		_view.on_event(_shot(OTHER), NOW + shot)
		(_actors[OTHER].get_node("AimPose") as AimPose)._process(0.05)
	assert_eq(_view._cases.get_child_count(), 3, "one for every shot")
	for _tick: int in 120:
		_view._cases._process(TICK)
	for case: Node3D in _view._cases.get_children():
		assert_true(absf(case.position.y - 2.0) < 0.02 and case.position.distance_to(Vector3(4.0, 2.0, 1.0)) < 3.0, str(case.position))


## Everybody near sees the reload, for exactly as long as the server takes.
func test_a_reload_moves_the_body_of_whoever_reloads() -> void:
	# The magazines are pieces of the CC0 models.
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	for id: String in [LOCAL, OTHER]:
		var actor: StyleAActor = SurvivorParts.create("male").actor
		_actors[id] = actor
		tree.root.add_child(actor)
		actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, INF)
		var event: Dictionary = _reload_event(ClientFirearmState.EVENT_RELOAD_STARTED)
		event[ClientFirearmState.KEY_ATTACKER_ID] = id
		_view.on_event(event, NOW)
		var aim: AimPose = actor.get_node("AimPose") as AimPose
		assert_true(aim.is_reloading(), id)
		assert_eq(aim.reload_sec(), 2.0, "as long as the event says")
		_view.update(NOW + 1.9)
		assert_eq(actor.shown_firearm_id(), RIFLE, "%s: the gun stays in the hand to the end" % id)
		event = _reload_event(ClientFirearmState.EVENT_RELOAD_CANCELLED)
		event[ClientFirearmState.KEY_ATTACKER_ID] = id
		_view.on_event(event, NOW + 1.9)
		assert_false(aim.is_reloading(), id)
		_view.update(NOW + 1.9 + FirearmView.HELD_SEC + TICK)
		assert_eq(actor.shown_firearm_id(), "", "%s: and is put away a moment after" % id)


## What is on a gun counts in the line of the chosen gun, and the wear key is for it.
func test_the_attachments_of_the_chosen_gun_are_worded() -> void:
	var inventory: Array[Dictionary] = _inventory()
	inventory[3][ItemInstance.KEY_ATTACHMENTS] = ["att_ext_mag_rifle", "att_red_dot"]
	inventory.append(_row("item_000006", "att_suppressor_rifle", 5))
	var bare: FirearmDefinition = _firearms.get_definition(RIFLE)
	assert_true(FirearmView.hud_text(inventory, "item_000004", _firearms, _items, false).contains("탄창 12/%d " % ceili(bare.magazine_size * 1.5)), FirearmView.hud_text(inventory, "item_000004", _firearms, _items, false))
	var line: String = FirearmView.fit_line(inventory, "item_000004", _firearms, _items, "K")
	assert_true(line.contains(_items.get_definition("att_red_dot").display_name) and line.contains("떼기 K"), line)
	# The other gun, a bolt rifle, has no thread for a suppressor.
	assert_false(_firearms.can_fit("gun_c10_classic", "att_suppressor_rifle"), "test setup")
	assert_eq(FirearmView.fit_target(inventory, "item_000006", "item_000003", _firearms), "item_000004")
	inventory.append(_row("item_000007", "gun_cr7_carbine", 6))
	assert_eq(FirearmView.fit_target(inventory, "item_000006", "", _firearms), "item_000004", "the first that takes it")
	assert_eq(FirearmView.fit_target(inventory, "item_000006", "item_000007", _firearms), "item_000007", "the one that was chosen last")
	line = FirearmView.fit_line(inventory, "item_000006", _firearms, _items, "K", "item_000007")
	assert_true(line.contains("CR-7") and line.contains("붙이기 K"), line)
	assert_eq(FirearmView.fit_target([_row("item_000006", "att_suppressor_rifle", 5)], "item_000006", "item_000007", _firearms), "")
	assert_true(FirearmView.fit_line([_row("item_000006", "att_suppressor_rifle", 5)], "item_000006", _firearms, _items, "K").contains("맞는 총 없음"))
	line = FirearmView.fit_line(inventory, "item_000001", _firearms, _items, "K")
	assert_true(line.contains(_items.get_definition("att_red_dot").display_name) and not line.contains("K"), "the gun that would be aimed, no key for a bandage: %s" % line)
	assert_eq(FirearmView.fit_line(_inventory(), "item_000004", _firearms, _items, "K"), "", "a bare gun")
	for row: Array in [["item_000006", true], ["item_000004", true], ["item_000003", true], ["item_000001", false], ["item_000002", false], ["", false]]:
		assert_eq(FirearmView.is_for_fitting(inventory, row[0], _firearms), row[1], row[0])
	for reason: String in [FirearmService.REASON_FITTING, FirearmService.REASON_NO_ATTACHMENT, FirearmService.REASON_NOTHING_FITTED, FirearmService.REASON_NO_FITTING_GUN]:
		assert_false(FirearmView.result_text(false, reason).contains(reason), "%s has words" % reason)


func _handled(event_type: String, player_id: String, attachments: Array = []) -> Dictionary:
	var event: Dictionary = _reload_event(event_type)
	event[ClientFirearmState.KEY_ATTACKER_ID] = player_id
	event[ClientFirearmState.KEY_DURATION] = 0.0
	event[ClientFirearmState.KEY_ATTACHMENTS] = attachments
	return event


## Others see who aims: the gun comes up when they are told, is kept up by the
## word that comes every second, and goes down with the last one.
func test_somebody_who_aims_is_seen_aiming() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	for id: String in [LOCAL, OTHER]:
		_actors[id] = SurvivorParts.create("male").actor
		tree.root.add_child(_actors[id])
	for second: int in 3:
		_view.on_event(_handled(ClientFirearmState.EVENT_AIMED, OTHER, ["att_red_dot"]), NOW + second)
		_view.update(NOW + second + 0.95)
		assert_eq(_actors[OTHER].shown_firearm_id(), RIFLE)
		assert_eq(_actors[OTHER].shown_attachments(), PackedStringArray(["att_red_dot"]))
	_view.on_event(_handled(ClientFirearmState.EVENT_LOWERED, OTHER), NOW + 3.0)
	_view.update(NOW + 3.0 + TICK)
	assert_eq(_actors[OTHER].shown_firearm_id(), "", "lowered")
	# The word that somebody aims is lost with them: the gun does not stay up.
	_view.on_event(_handled(ClientFirearmState.EVENT_AIMED, OTHER), NOW + 10.0)
	_view.update(NOW + 10.0 + FirearmView.AIMED_SEC + TICK)
	assert_eq(_actors[OTHER].shown_firearm_id(), "")
	# Lowering the gun does not end a reload.
	var event: Dictionary = _handled(ClientFirearmState.EVENT_RELOAD_STARTED, OTHER)
	event[ClientFirearmState.KEY_DURATION] = 2.0
	_view.on_event(event, NOW + 20.0)
	_view.on_event(_handled(ClientFirearmState.EVENT_LOWERED, OTHER), NOW + 20.5)
	_view.update(NOW + 21.5)
	assert_eq(_actors[OTHER].shown_firearm_id(), RIFLE)
	# The own aim is shown at once, not when the server says it.
	_view.on_event(_handled(ClientFirearmState.EVENT_AIMED, LOCAL), NOW + 30.0)
	assert_eq(_actors[LOCAL].shown_firearm_id(), "")


func test_fitting_moves_the_body_and_ends_with_the_new_gun() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	var actor: StyleAActor = SurvivorParts.create("male").actor
	_actors[LOCAL] = actor
	tree.root.add_child(actor)
	_view.set_aim(_firearms.fitted(RIFLE, ["att_red_dot"]), Vector3.ZERO, 0.0, NOW, false, ["att_red_dot"])
	var event: Dictionary = _handled(ClientFirearmState.EVENT_FIT_STARTED, LOCAL, ["att_red_dot"])
	event[ClientFirearmState.KEY_DURATION] = 3.0
	event[ClientFirearmState.KEY_ATTACHMENT_ID] = "att_scope_4x"
	_view.on_event(event, NOW)
	var aim: AimPose = actor.get_node("AimPose") as AimPose
	assert_true(_view.is_fitting() and aim.is_reloading())
	assert_eq(aim.reload_sec(), 3.0)
	assert_eq(aim._attachments_after, PackedStringArray(["att_scope_4x"]), "it takes the place of the other")
	_view.set_aim(_firearms.fitted(RIFLE, ["att_red_dot"]), Vector3.ZERO, 0.0, NOW + 1.0, false, ["att_red_dot"])
	assert_true(aim.is_reloading(), "holding the aim changes nothing")
	assert_false(_view.wants_shot(true, true, _firearms.get_definition(RIFLE), NOW + 1.0), "both hands are busy")
	assert_eq(_view.scope_zoom(), 1.0)
	_view.on_event(_handled(ClientFirearmState.EVENT_FITTED, LOCAL, ["att_scope_4x"]), NOW + 3.0)
	assert_false(_view.is_fitting())
	assert_eq(actor.shown_attachments(), PackedStringArray(["att_scope_4x"]))
	_view.set_aim(_firearms.fitted(RIFLE, ["att_scope_4x"]), Vector3.ZERO, 0.0, NOW + 3.1, false, ["att_scope_4x"])
	assert_eq(_view.scope_zoom(), 4.0, "now it can be looked through")
	_view.on_event(_reload_event(ClientFirearmState.EVENT_RELOAD_STARTED), NOW + 4.0)
	assert_eq(_view.scope_zoom(), 1.0, "not during a reload")
	_view.on_event(_handled(ClientFirearmState.EVENT_AIMED, LOCAL, ["att_scope_4x"]), NOW + 4.5)
	assert_true(_view.is_reloading(), "being told of the aim ends no reload")
	# What is taken off is gone from the gun in the middle of it.
	event = _handled(ClientFirearmState.EVENT_FIT_STARTED, LOCAL, ["att_scope_4x", "att_vertical_grip"])
	event[ClientFirearmState.KEY_ATTACHMENT_ID] = "att_vertical_grip"
	event[ClientFirearmState.KEY_DURATION] = 2.0
	_view.on_event(event, NOW + 9.0)
	assert_eq(aim._attachments_after, PackedStringArray(["att_scope_4x"]))
	_view.on_event(_handled(ClientFirearmState.EVENT_FIT_CANCELLED, LOCAL, ["att_scope_4x", "att_vertical_grip"]), NOW + 9.5)
	assert_false(aim.is_reloading() or _view.is_fitting())
	assert_eq(actor.shown_attachments(), PackedStringArray(["att_scope_4x", "att_vertical_grip"]))


func test_a_suppressor_hides_the_flame() -> void:
	var shot: Dictionary = _shot(OTHER)
	_view.on_event(shot, NOW)
	var flame: Sprite3D = _view._flash.get_child(0) as Sprite3D
	var bare: Vector2 = Vector2(flame.scale.x, _view._flash.light_energy)
	shot[ClientFirearmState.KEY_ATTACHMENTS] = ["att_suppressor_rifle"]
	_view.on_event(shot, NOW + 1.0)
	assert_true(flame.scale.x < bare.x * 0.25 and _view._flash.light_energy < bare.y * 0.25, "%f %f" % [flame.scale.x, _view._flash.light_energy])
	shot.erase(ClientFirearmState.KEY_ATTACHMENTS)
	_view.on_event(shot, NOW + 2.0)
	assert_eq(Vector2(flame.scale.x, _view._flash.light_energy), bare)


## The gun the cursor was on last stays the one that is aimed while the cursor is
## on its rounds or on something to put on it.
func test_the_last_chosen_gun_is_the_one_in_use() -> void:
	var client: ClientView = (load("res://scenes/main/client_view.tscn") as PackedScene).instantiate() as ClientView
	tree.root.add_child(client)
	client._state = ClientWorldState.new()
	client._state.local_player_id = LOCAL
	client._state.inventory = _inventory()
	client._selected_item_id = "item_000001"
	assert_eq(client._gun_cursor(), "", "never chosen one: the server takes the first")
	assert_eq(client._aimed_firearm().firearm_id, RIFLE)
	client._selected_item_id = "item_000003"
	assert_eq(client._aimed_firearm().firearm_id, "gun_c10_classic")
	client._selected_item_id = "item_000001"
	assert_eq(client._aimed_firearm().firearm_id, "gun_c10_classic", "still")
	assert_eq(client._gun_cursor(), "item_000003")
	client._state.inventory.remove_at(2)
	assert_eq(client._aimed_firearm().firearm_id, RIFLE, "it is gone")
	client.free()


## Whoever stands and aims points the gun where the view goes, without a step.
func test_the_own_body_turns_with_the_aim() -> void:
	var client: ClientView = (load("res://scenes/main/client_view.tscn") as PackedScene).instantiate() as ClientView
	tree.root.add_child(client)
	client._state = ClientWorldState.new()
	client._state.local_player_id = LOCAL
	client._state.players[LOCAL] = {"position": Vector3.ZERO, "yaw": 0.0}
	client._state.inventory = _inventory()
	client._sync_player_visuals()
	var actor: StyleAActor = client._player_actors[LOCAL]
	var before: Vector3 = actor.global_basis.z
	client._yaw = 1.0
	client._update_firearm_aim(false)
	client._sync_player_visuals()
	assert_true(actor.global_basis.z.is_equal_approx(before), "without a gun up the body keeps its facing")
	client._update_firearm_aim(true)
	# The body looks along +Z of its node, yaw 0 along -Z.
	var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, 1.0)
	assert_true(actor.global_basis.z.normalized().angle_to(way) < 0.001, str(actor.global_basis.z))
	client._sync_player_visuals()
	assert_true(actor.global_basis.z.normalized().angle_to(way) < 0.001, "a snapshot with the old facing does not turn it back")
	client.free()


## Through a scope: the camera at the glass, along the aim, a narrower angle, the
## own body out of the picture; and everything as before when the gun comes down.
func test_a_scope_is_looked_through_while_its_gun_is_aimed() -> void:
	var client: ClientView = (load("res://scenes/main/client_view.tscn") as PackedScene).instantiate() as ClientView
	tree.root.add_child(client)
	client._state = ClientWorldState.new()
	client._state.local_player_id = LOCAL
	client._player_visuals[LOCAL] = client._make_player_visual(LOCAL)
	client._players_root.add_child(client._player_visuals[LOCAL])
	client._firearm_view.follow(LOCAL)
	client._yaw = 0.7
	client._update_camera(TICK)
	var camera: Camera3D = client._camera
	var before: Transform3D = camera.global_transform
	var fov: float = camera.fov
	client._firearm_view.set_aim(_firearms.fitted("gun_h7_bolt", ["att_scope_4x"]), Vector3.ZERO, client._yaw, NOW, false, ["att_scope_4x"])
	client._update_camera(TICK)
	assert_false(client._scope.visible, "the gun has to come up first")
	for _tick: int in 30:
		client._update_camera(TICK)
	assert_true(client._scope.visible)
	assert_true(is_equal_approx(tan(deg_to_rad(camera.fov) * 0.5), tan(deg_to_rad(fov) * 0.5) / 4.0), "%f, before %f" % [camera.fov, fov])
	var ahead: Vector3 = -camera.global_basis.z
	assert_true(Vector2(ahead.x, ahead.z).angle_to(Vector2(-sin(0.7), -cos(0.7))) < 0.001 and absf(ahead.y) < 0.03, "along the aim: %s" % ahead)
	assert_true(camera.global_position.y > 1.2 and camera.global_position.y < 1.8 and Vector2(camera.global_position.x, camera.global_position.z).length() < 0.5, str(camera.global_position))
	for drawn: GeometryInstance3D in client._player_visuals[LOCAL].find_children("*", "GeometryInstance3D", true, false):
		assert_eq(drawn.layers & camera.cull_mask, 0, "%s is not in the picture" % drawn.name)
	# The mouse turns it that much slower, up and down as well.
	var step: float = client._settings.mouse_sensitivity_rad_per_pixel
	assert_true(is_equal_approx(client._mouse_step_rad(), step / 4.0))
	client._pitch += 0.02
	client._update_camera(TICK)
	assert_true(absf((-camera.global_basis.z).y - ahead.y - 0.02) < 0.001, "it can be raised")
	client._firearm_view.set_aim(null, Vector3.ZERO, 0.0, NOW + 1.0)
	for _tick: int in 60:
		client._update_camera(TICK)
	assert_false(client._scope.visible)
	assert_true(is_equal_approx(camera.fov, fov))
	assert_true(camera.global_transform.is_equal_approx(before), "back where it was")
	assert_true(is_equal_approx(client._mouse_step_rad(), step))
	for drawn: GeometryInstance3D in client._player_visuals[LOCAL].find_children("*", "GeometryInstance3D", true, false):
		assert_true(drawn.layers & camera.cull_mask != 0, "%s is seen again" % drawn.name)
	client.free()


func test_the_aim_button_is_a_setting_and_an_action() -> void:
	var presentation: ClientPresentationSettings = ClientPresentationSettings.new()
	assert_eq(presentation.aim_mouse_button, MOUSE_BUTTON_RIGHT, "user: right button aims")
	assert_eq(presentation.attack_mouse_button, MOUSE_BUTTON_LEFT, "user: left button fires")
	assert_eq(presentation.validate().size(), 0, "; ".join(presentation.validate()))
	assert_eq(ClientPresentationSettings.load_or_default().aim_mouse_button, MOUSE_BUTTON_RIGHT, "the shipped settings")
	presentation.aim_mouse_button = presentation.attack_mouse_button
	assert_true(presentation.validate().size() > 0, "one button cannot aim and fire")
	presentation.aim_mouse_button = MOUSE_BUTTON_NONE
	assert_true(presentation.validate().size() > 0)
	if InputMap.has_action(ClientInputActions.AIM):
		InputMap.erase_action(ClientInputActions.AIM)
	ClientInputActions.register(CameraSettings.new(), ClientPresentationSettings.new())
	var events: Array[InputEvent] = InputMap.action_get_events(ClientInputActions.AIM)
	assert_eq(events.size(), 1)
	assert_eq((events[0] as InputEventMouseButton).button_index, MOUSE_BUTTON_RIGHT)
