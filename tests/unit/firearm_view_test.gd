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
