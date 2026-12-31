extends TestCase
## A survivor who reloads works the gun the way that gun is worked: magazines
## are changed, rounds go in one by one, and the bolt or slide is touched only
## when the last round was fired (AimPose, ReloadMotion, GunParts; docs/11 §2.27).

const STEP_SEC: float = 1.0 / 60.0
const RELOAD_SEC: float = 2.0
const RIFLE: String = "gun_ars_short"
const PISTOL: String = "gun_k17_service"
const PUMP_GUN: String = "gun_sg6_pump"
## Opened for every reload: there is no other way in for the rounds.
const ALWAYS_OPENED: Array[GunParts.Action] = [GunParts.Action.BOLT, GunParts.Action.CYLINDER, GunParts.Action.BREAK]
## A hand or a gun is never faster than this from frame to frame.
const STEP_M: float = 0.085
## The same in the moment between a stopped reload and the shot.
const STOP_STEP_M: float = 0.12
const STOP_TURN_RAD: float = 0.06

static var _firearms: FirearmCatalog = null


## The parts are loose pieces of the CC0 models.
func before_each() -> void:
	if _firearms == null:
		_firearms = FirearmCatalog.load_directory()
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)


func after_each() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)


func _whole(id: String) -> Mesh:
	var model: Node3D = StyleAActor.firearm_model(id)
	var mesh: Mesh = GunParts.mesh_of(model).mesh
	model.free()
	return mesh


func _has_magazine(id: String) -> bool:
	return GunParts.GUNS[id].has(GunParts.MAGAZINE)


func _survivor(sex: String) -> StyleAActor:
	var parts: SurvivorParts = SurvivorParts.create(sex)
	tree.root.add_child(parts.actor)
	parts.follow_clips()
	parts.actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, INF)
	return parts.actor


func _aiming(sex: String, id: String) -> StyleAActor:
	var actor: StyleAActor = _survivor(sex)
	actor.show_firearm(id)
	_go(actor, 0.5)
	return actor


func _aim(actor: StyleAActor) -> AimPose:
	return actor.get_node("AimPose") as AimPose


## The game's order: the node moves on, then the clip is applied.
func _go(actor: StyleAActor, sec: float) -> void:
	for _frame: int in roundi(sec / STEP_SEC):
		_aim(actor)._process(STEP_SEC)
		actor._animation.advance(STEP_SEC)


func _bone(actor: StyleAActor, bone: String) -> Transform3D:
	return actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(BodyPose.BONE + bone))


## Gun space in skeleton space.
func _gun(actor: StyleAActor) -> Transform3D:
	return actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(StyleAActor.RIGHT_HAND_BONE)) * actor._firearm_pivot.transform


## The middle of the left palm, by its bones.
func _palm(actor: StyleAActor) -> Vector3:
	return _bone(actor, "LeftHand").origin.lerp(_bone(actor, "LeftHandMiddle1").origin, 0.9)


## The middle of what a hand holds.
func _middle(actor: StyleAActor, on_right: bool) -> Vector3:
	return _aim(actor)._hand("RightHand" if on_right else "LeftHand") * (AimPose.RIGHT_PALM_M if on_right else AimPose.LEFT_PALM_M)


func _magazine(actor: StyleAActor) -> MeshInstance3D:
	return _aim(actor).get_node("Magazine") as MeshInstance3D


func _rounds(actor: StyleAActor) -> LooseRounds:
	return _aim(actor).get_node("Rounds") as LooseRounds


func test_every_gun_is_cut_into_its_parts_without_losing_a_triangle() -> void:
	for id: String in _firearms.firearm_ids():
		assert_true(GunParts.knows(id), id)
		var whole: Mesh = _whole(id)
		var cut: Array[Mesh] = GunParts.cut(id, whole)
		assert_eq(cut.size(), 2 + (GunParts.GUNS[id].get(GunParts.PARTS, []) as Array).size(), id)
		assert_eq(cut[1] != null, _has_magazine(id), id)
		var corners: int = 0
		for piece: Mesh in cut:
			if piece != null:
				corners += piece.get_faces().size()
				assert_eq(piece.surface_get_material(0), whole.surface_get_material(0), id)
		assert_eq(corners, whole.get_faces().size(), id)
		if _has_magazine(id):
			var magazine: AABB = cut[1].get_aabb()
			assert_true(magazine.size.x < 0.03 and magazine.size.z < 0.17 and magazine.size.y > 0.06, "%s: %s" % [id, magazine])
	assert_eq(GunParts.GUNS.size(), _firearms.size())
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)
	assert_eq(GunParts.cut(RIFLE, _whole(RIFLE)).size(), 0, "a model in one piece")


## With a round left in the chamber nobody touches the bolt, slide, pump or
## lever; after the last one it is closed (or worked) once.
func test_the_bolt_is_worked_only_after_the_last_round() -> void:
	for id: String in _firearms.firearm_ids():
		var action: GunParts.Action = GunParts.action_of(id)
		var always: bool = ALWAYS_OPENED.has(action) and not _has_magazine(id)
		for emptied: bool in [false, true]:
			var plan: ReloadMotion = ReloadMotion.new(id, true, emptied, 2)
			var moved: float = 0.0
			for step: int in 101:
				moved = maxf(moved, absf(plan.part_at(step / 100.0) - plan.part_at(0.0)))
			assert_eq(moved > 0.0, emptied or always, "%s emptied %s: moved %f" % [id, emptied, moved])
			# An open bolt waits behind for as long as there is something to fire.
			var waits: bool = action == GunParts.Action.FINGER
			assert_eq(plan.part_at(1.0), 1.0 if waits else 0.0, "%s: ready to fire at the end" % id)
			assert_eq(plan.part_at(0.0) > 0.0, GunParts.STAYS_OPEN.has(action) if emptied else waits, "%s: how the shot left it" % id)
			if not emptied and _has_magazine(id):
				assert_eq(plan.right.size(), 0, "%s: the right hand stays at the grip" % id)
				assert_true(float(plan.left[-2][0]) < 0.83, "%s: the magazine is the last thing" % id)


func test_as_many_rounds_go_in_as_the_server_says() -> void:
	for id: String in _firearms.firearm_ids():
		if _has_magazine(id):
			continue
		for rounds: int in range(1, _firearms.get_definition(id).magazine_size + 1):
			var pushed: int = 0
			var last: Array = []
			var plan: ReloadMotion = ReloadMotion.new(id, true, true, rounds)
			for index: int in plan.carried.size():
				var row: Array = plan.carried[index]
				var after: Array = plan.carried[index + 1] if index + 1 < plan.carried.size() else []
				var same_hand: bool = not after.is_empty() and is_equal_approx(float(after[0]), float(row[1]))
				pushed += int(row[4]) - (int(after[4]) if same_hand else 0)
				assert_true(float(row[0]) < float(row[1]) and (last.is_empty() or float(row[0]) >= float(last[1]) - 0.0001), "%s %s" % [id, row])
				last = row
			assert_eq(pushed, rounds, "%s" % id)


func test_the_left_hand_takes_the_magazine_to_the_belt_and_back() -> void:
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _survivor(sex)
		for id: String in _firearms.firearm_ids():
			if not _has_magazine(id):
				continue
			var name: String = "%s %s" % [sex, id]
			actor.show_firearm(id)
			_go(actor, 0.5)
			var before: Vector3 = _bone(actor, "LeftHand").origin
			var held: MeshInstance3D = GunParts.mesh_of(actor._firearm)
			var whole: Mesh = held.mesh
			var children: int = held.get_child_count()
			var hold: Vector3 = GunParts.GUNS[id][GunParts.HOLD]
			var share: float = RELOAD_SEC / ReloadMotion.DONE
			actor.start_reload(RELOAD_SEC, false, 5)
			_go(actor, share * ReloadMotion.GRAB)
			assert_true(_palm(actor).distance_to(_gun(actor) * hold) < 0.09, "%s: at the magazine, %f m away" % [name, _palm(actor).distance_to(_gun(actor) * hold)])
			assert_true((_gun(actor).basis * Vector3.FORWARD).normalized().y > 0.2, "%s: the muzzle is up" % name)
			_go(actor, share * (ReloadMotion.AWAY - ReloadMotion.GRAB) * 0.6)
			assert_true(_magazine(actor).visible, name)
			assert_false(_aim(actor)._pieces[0].visible, "%s: the gun has none now" % name)
			var there: Vector3 = actor._skeleton.global_transform.affine_inverse() * (_magazine(actor).global_transform * hold)
			assert_true(there.distance_to(_palm(actor)) < 0.09, "%s: it is in the hand, %f m away" % [name, there.distance_to(_palm(actor))])
			_go(actor, share * ((ReloadMotion.BACK - ReloadMotion.AWAY) * 0.5 + (ReloadMotion.AWAY - ReloadMotion.GRAB) * 0.4))
			assert_false(_magazine(actor).visible, "%s: at the belt" % name)
			var hips: Vector3 = _bone(actor, "Hips").origin
			assert_true(_palm(actor).distance_to(hips) < 0.36 and _palm(actor).x > hips.x + 0.05, "%s: at the left hip, %s, the hips %s" % [name, _palm(actor), hips])
			_go(actor, share * ((ReloadMotion.SEATED - ReloadMotion.BACK) + (ReloadMotion.BACK - ReloadMotion.AWAY) * 0.5) + STEP_SEC * 2.0)
			assert_true(_aim(actor)._pieces[0].visible and not _magazine(actor).visible, "%s: it is in the gun again" % name)
			_go(actor, share * (ReloadMotion.DONE - ReloadMotion.SEATED) + 0.1)
			if GunParts.at_rest(id, false) == 0.0:
				assert_true(held.mesh == whole and held.get_child_count() == children, "%s: the gun is one again" % name)
			assert_true(_bone(actor, "LeftHand").origin.distance_to(before) < 0.03, "%s: aiming as before" % name)
			assert_true((_gun(actor).basis * Vector3.FORWARD).normalized().angle_to(Vector3.BACK) < 0.02, name)
		actor.free()


## The arms are long enough for everything they are to do at the gun: the
## middle of the hand comes to every place of the plan.
func test_the_hands_reach_every_place_at_the_gun() -> void:
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _survivor(sex)
		for id: String in _firearms.firearm_ids():
			actor.show_firearm(id)
			_go(actor, 0.5)
			actor.start_reload(RELOAD_SEC, true, _firearms.get_definition(id).magazine_size)
			var plan: ReloadMotion = _aim(actor)._plan
			var clock: float = 0.0
			var places: Array[Array] = []
			for keys: Array[Array] in [plan.left, plan.right]:
				for key: Array in keys:
					if key[1] == ReloadMotion.From.GUN or key[1] == ReloadMotion.From.PART:
						places.append([key[0], key, is_same(keys, plan.right)])
			places.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
			for place: Array in places:
				var moment: float = place[0]
				var key: Array = place[1]
				_aim(actor)._process(moment * RELOAD_SEC - clock)
				actor._animation.advance(STEP_SEC)
				clock = moment * RELOAD_SEC
				var middle: Vector3 = _middle(actor, place[2])
				var wanted: Vector3 = _gun(actor) * ((GunParts.moved(id, 0, plan.part_at(moment)) if key[1] == ReloadMotion.From.PART else Transform3D.IDENTITY) * (key[2] as Vector3))
				assert_true(middle.distance_to(wanted) < 0.03, "%s %s: right %s, at %f, is %f m away" % [sex, id, place[2], moment, middle.distance_to(wanted)])
			_go(actor, 0.5)
		actor.free()


## Whatever a hand moves on a gun, it is there while that opens.
func test_a_hand_is_at_what_it_opens() -> void:
	var actor: StyleAActor = _survivor("male")
	for id: String in _firearms.firearm_ids():
		var action: GunParts.Action = GunParts.action_of(id)
		if not [GunParts.Action.HANDLE, GunParts.Action.FINGER, GunParts.Action.OP_ROD, GunParts.Action.KNOB, GunParts.Action.BOLT, GunParts.Action.LEVER].has(action):
			continue
		actor.show_firearm(id)
		_go(actor, 0.5)
		var on_right: bool = action != GunParts.Action.HANDLE and action != GunParts.Action.FINGER
		actor.start_reload(RELOAD_SEC, true, 1)
		var plan: ReloadMotion = _aim(actor)._plan
		var opening: int = 0
		var last: float = plan.part_at(0.0)
		while _aim(actor).is_reloading():
			_go(actor, STEP_SEC)
			var open: float = plan.part_at(_aim(actor)._reload_clock_sec / RELOAD_SEC)
			if _aim(actor).is_reloading() and open > last + 0.02:
				opening += 1
				var at: Vector3 = _gun(actor) * GunParts.moved(id, 0, open) * (GunParts.GUNS[id][GunParts.KNOB] as Vector3)
				assert_true(_middle(actor, on_right).distance_to(at) < 0.03, "%s: open %f, the hand is %f m away" % [id, open, _middle(actor, on_right).distance_to(at)])
			last = open
		assert_true(opening > 1, id)
		_go(actor, 0.2)
	actor.free()


## The last round is fired: the slide is seen open until the gun is loaded.
func test_the_last_shot_leaves_the_slide_open() -> void:
	var actor: StyleAActor = _aiming("male", PISTOL)
	var held: MeshInstance3D = GunParts.mesh_of(actor._firearm)
	var whole: Mesh = held.mesh
	var children: int = held.get_child_count()
	actor.set_firearm_emptied(false)
	assert_true(held.mesh == whole)
	actor.set_firearm_emptied(true)
	_go(actor, 0.2)
	assert_true(_aim(actor)._pieces[1].position.z > 0.02, "open")
	assert_true(_aim(actor)._pieces[0].visible, "the magazine is in it")
	actor.start_reload(RELOAD_SEC, true, 17)
	_go(actor, RELOAD_SEC * 0.5)
	assert_true(_aim(actor)._pieces[1].position.z > 0.02, "open while the magazine is changed")
	actor.stop_reload()
	_go(actor, 0.5)
	assert_true(_aim(actor)._pieces[1].position.z > 0.02 and _aim(actor)._pieces[0].visible, "a cancelled reload leaves it open")
	actor.start_reload(RELOAD_SEC, true, 17)
	_go(actor, RELOAD_SEC + 0.1)
	assert_true(held.mesh == whole and held.get_child_count() == children, "closed")
	actor.show_firearm(PUMP_GUN)
	actor.set_firearm_emptied(true)
	_go(actor, 0.5)
	assert_eq(_aim(actor)._pieces.size(), 0, "nothing stays open on this one")
	actor.free()


## The open hand strikes the bolt catch on the left side of the rifle: closed,
## its fingers would come out on the other side.
func test_no_finger_goes_through_the_rifle_at_the_bolt() -> void:
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _aiming(sex, RIFLE)
		actor.start_reload(RELOAD_SEC, true, 30)
		_go(actor, RELOAD_SEC * 0.74)
		for _frame: int in roundi(RELOAD_SEC * 0.12 / STEP_SEC):
			_go(actor, STEP_SEC)
			for finger: String in AimPose.FINGERS:
				var last: Vector3 = _bone(actor, "LeftHand%s3" % finger).origin
				var tip: Vector3 = _gun(actor).affine_inverse() * (last * 2.0 - _bone(actor, "LeftHand%s2" % finger).origin)
				assert_true(tip.x < 0.005, "%s: the %s finger is at %s" % [sex, finger, tip])
		actor.free()


## Hands, gun, magazine and rounds move on from frame to frame, and the gun
## stays where it was when the right hand leaves it and comes back.
func test_nothing_jumps_during_a_reload_of_any_gun() -> void:
	var actor: StyleAActor = _survivor("male")
	for id: String in _firearms.firearm_ids():
		var firearm: FirearmDefinition = _firearms.get_definition(id)
		actor.show_firearm(id)
		_go(actor, 0.5)
		var grip: Transform3D = actor._firearm_pivot.transform
		for emptied: bool in [true, false]:
			actor.start_reload(firearm.reload_sec, emptied, firearm.magazine_size if emptied else 1)
			var last: Array[Vector3] = []
			var worst: float = 0.0
			var where: String = ""
			for frame: int in roundi((firearm.reload_sec + 0.2) / STEP_SEC):
				_go(actor, STEP_SEC)
				var gun: Transform3D = _gun(actor)
				var now: Array[Vector3] = [_bone(actor, "LeftHand").origin, _bone(actor, "RightHand").origin, gun.origin, gun * Vector3(0.0, 0.0, -0.2), Vector3.INF, Vector3.INF]
				var back: Transform3D = actor._skeleton.global_transform.affine_inverse()
				if _has_magazine(id):
					var hold: Vector3 = GunParts.GUNS[id][GunParts.HOLD]
					if _magazine(actor).visible:
						now[4] = back * (_magazine(actor).global_transform * hold)
					elif _aim(actor)._pieces.is_empty() or _aim(actor)._pieces[0].visible:
						now[4] = gun * hold
				if _rounds(actor).visible:
					now[5] = back * _rounds(actor).global_position
				for index: int in last.size():
					if now[index].is_finite() and last[index].is_finite() and now[index].distance_to(last[index]) > worst:
						worst = now[index].distance_to(last[index])
						where = "%d at %f" % [index, frame * STEP_SEC / firearm.reload_sec]
				last = now
			assert_true(worst < STEP_M, "%s emptied %s: %s moved %f m" % [id, emptied, where, worst])
			assert_true(actor._firearm_pivot.transform.is_equal_approx(grip), "%s: in the hand as before" % id)
	actor.free()


func test_a_cancelled_reload_goes_back_to_aiming_with_the_gun_as_it_was() -> void:
	for id: String in [RIFLE, "gun_h7_bolt", "gun_r6_service", "gun_db_coach", PUMP_GUN, "gun_l9_lever"]:
		var actor: StyleAActor = _aiming("male", id)
		var hands: Array[Vector3] = [_bone(actor, "LeftHand").origin, _bone(actor, "RightHand").origin]
		var grip: Transform3D = actor._firearm_pivot.transform
		var held: MeshInstance3D = GunParts.mesh_of(actor._firearm)
		var whole: Mesh = held.mesh
		actor.start_reload(RELOAD_SEC, false, 2)
		_go(actor, RELOAD_SEC * 0.45)
		var away: Array[Vector3] = [_bone(actor, "LeftHand").origin, _bone(actor, "RightHand").origin]
		actor.stop_reload()
		_go(actor, STEP_SEC)
		assert_true(_bone(actor, "LeftHand").origin.distance_to(away[0]) < STEP_M and _bone(actor, "RightHand").origin.distance_to(away[1]) < STEP_M, "%s: no jump" % id)
		_go(actor, 0.5)
		assert_true(held.mesh == whole and not _magazine(actor).visible and not _rounds(actor).visible, id)
		assert_true(_bone(actor, "LeftHand").origin.distance_to(hands[0]) < 0.03 and _bone(actor, "RightHand").origin.distance_to(hands[1]) < 0.03, id)
		assert_true(actor._firearm_pivot.transform.is_equal_approx(grip), id)
		actor.free()


## The trigger ends a reload that goes round by round: a gun that was empty gets
## its first round into the chamber and an open bolt is closed, by the hand that
## does that, before the server lets the next shot go.
func test_a_stopped_reload_makes_the_gun_ready_for_the_shot() -> void:
	var stop_sec: float = FirearmSettings.new().reload_stop_sec
	var actor: StyleAActor = _survivor("male")
	var cases: Array[int] = [0]
	actor.cases_out.connect(func(_at: Transform3D, _way: Vector3, count: int) -> void: cases[0] += count)
	var heard: Array[String] = []
	actor.gun_handled.connect(func(sound: String, _at: Vector3) -> void: heard.append(sound))
	for id: String in [PUMP_GUN, "gun_l9_lever", "gun_h7_bolt"]:
		var firearm: FirearmDefinition = _firearms.get_definition(id)
		var bolt: bool = GunParts.action_of(id) == GunParts.Action.BOLT
		var top: float = 2.0 if bolt else 1.0
		actor.show_firearm(id)
		_go(actor, 0.5)
		var hands: Array[Vector3] = [_bone(actor, "LeftHand").origin, _bone(actor, "RightHand").origin]
		var grip: Transform3D = actor._firearm_pivot.transform
		var whole: Mesh = GunParts.mesh_of(actor._firearm).mesh
		for emptied: bool in [true, false]:
			for tenth: int in range(3, 10):
				var name: String = "%s emptied %s at %d/10" % [id, emptied, tenth]
				cases[0] = 0
				actor.start_reload(firearm.reload_sec, emptied, firearm.magazine_size)
				var opened: float = 0.0
				for _frame: int in roundi(firearm.reload_sec * tenth / 10.0 / STEP_SEC):
					_go(actor, STEP_SEC)
					opened = maxf(opened, _aim(actor)._plan.part_at(_aim(actor)._reload_clock_sec / firearm.reload_sec))
				heard.clear()
				actor.stop_reload(stop_sec)
				assert_false(_aim(actor).is_reloading(), name)
				if emptied and tenth < 7 or bolt and _aim(actor)._plan.is_between_shots():
					assert_true(_aim(actor)._plan.is_between_shots(), name)
					assert_eq(_aim(actor)._plan.part_at(1.0), 0.0, "%s: closed by the hand" % name)
				var last: Array[Vector3] = [_bone(actor, "LeftHand").origin, _bone(actor, "RightHand").origin, _gun(actor) * Vector3(0.0, 0.0, -0.2)]
				var worst: float = 0.0
				var chest: Basis = _bone(actor, "Spine2").basis.orthonormalized()
				var worst_turn: float = 0.0
				for _frame: int in roundi(stop_sec / STEP_SEC):
					_go(actor, STEP_SEC)
					var aim: AimPose = _aim(actor)
					var turned: Basis = _bone(actor, "Spine2").basis.orthonormalized()
					worst_turn = maxf(worst_turn, chest.get_rotation_quaternion().angle_to(turned.get_rotation_quaternion()))
					chest = turned
					if aim._plan != null:
						opened = maxf(opened, aim._plan.part_at(aim._reload_clock_sec / aim._reload_sec))
					var now: Array[Vector3] = [_bone(actor, "LeftHand").origin, _bone(actor, "RightHand").origin, _gun(actor) * Vector3(0.0, 0.0, -0.2)]
					for index: int in now.size():
						worst = maxf(worst, now[index].distance_to(last[index]))
					last = now
				assert_true(worst < STOP_STEP_M, "%s: a hand or the gun went %f m in a frame" % [name, worst])
				assert_true(worst_turn < STOP_TURN_RAD, "%s: the chest turned %f rad in a frame" % [name, worst_turn])
				assert_eq(opened > top * 0.9, emptied or bolt, "%s: opened as far as %f" % [name, opened])
				assert_eq(cases[0], 1 if emptied else 0, "%s: the case of the last shot" % name)
				if emptied and tenth < 7:
					assert_true(heard.any(func(sound: String) -> bool: return sound.ends_with("_forward")), "%s: it is heard to close, %s" % [name, heard])
				assert_true(_aim(actor)._plan == null and GunParts.mesh_of(actor._firearm).mesh == whole, "%s: closed before the next shot" % name)
				assert_true(last[0].distance_to(hands[0]) < 0.03 and last[1].distance_to(hands[1]) < 0.03, "%s: aiming again" % name)
				assert_true(actor._firearm_pivot.transform.is_equal_approx(grip), name)
	actor.free()


func test_a_gun_put_away_during_a_reload_leaves_nothing() -> void:
	for id: String in [RIFLE, "gun_h7_bolt", PUMP_GUN]:
		var actor: StyleAActor = _aiming("male", id)
		var grip: Transform3D = actor._firearm_pivot.transform
		actor.start_reload(RELOAD_SEC, true, 2)
		_go(actor, RELOAD_SEC * 0.35)
		actor.hide_firearm()
		_go(actor, STEP_SEC)
		assert_false(_magazine(actor).visible or _rounds(actor).visible, id)
		actor.show_firearm(PISTOL)
		_go(actor, 0.5)
		assert_false(_magazine(actor).visible or _rounds(actor).visible, "another gun does not go on with it")
		assert_true((_gun(actor).basis * Vector3.FORWARD).normalized().angle_to(Vector3.BACK) < 0.02, id)
		assert_true(actor._firearm_pivot.transform.is_equal_approx(grip), id)
		actor.free()


func test_simple_bodies_and_unknown_guns_reload_without_the_motion() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)
	var actor: StyleAActor = _aiming("male", RIFLE)
	var before: Vector3 = _bone(actor, "LeftHand").origin
	actor.set_firearm_emptied(true)
	actor.start_reload(RELOAD_SEC, true, 30)
	_go(actor, RELOAD_SEC * 0.45)
	assert_true(_bone(actor, "LeftHand").origin.distance_to(before) < 0.03, "a gun in one piece: it goes on aiming")
	actor.show_firearm("gun_nobody_knows")
	actor.set_firearm_emptied(true)
	actor.start_reload(RELOAD_SEC, true, 30)
	_go(actor, 0.5)
	actor.free()
	var simple: StyleAActor = StyleAActor.create("person")
	simple.start_reload(RELOAD_SEC, true, 30)
	simple.show_firearm(RIFLE)
	simple.start_reload(RELOAD_SEC, true, 30)
	simple.set_firearm_emptied(true)
	simple.stop_reload()
	assert_eq(simple.shown_firearm_id(), RIFLE)
	simple.free()
