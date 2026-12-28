extends TestCase
## What a shot does to the gun and to who fires it: the kick, the slide or bolt
## that works by itself, the hand that works the pump, bolt or lever, and the
## empty case (AimPose, ReloadMotion, GunParts, SpentCases; docs/11 §2.28).

const STEP_SEC: float = 1.0 / 60.0
const Act := GunParts.Action
const BY_HAND: Array[GunParts.Action] = [Act.BOLT, Act.PUMP, Act.LEVER]
## The case stays in the gun until it is opened to load it.
const KEEPS_CASES: Array[GunParts.Action] = [Act.CYLINDER, Act.BREAK]
## A hand is never faster than this from frame to frame.
const STEP_M: float = 0.085

static var _firearms: FirearmCatalog = null
var _cases: Array[Array] = []


func before_each() -> void:
	if _firearms == null:
		_firearms = FirearmCatalog.load_directory()
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	_cases.clear()


func after_each() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)


func _survivor() -> StyleAActor:
	var parts: SurvivorParts = SurvivorParts.create("male")
	tree.root.add_child(parts.actor)
	parts.follow_clips()
	parts.actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, INF)
	parts.actor.cases_out.connect(func(at: Transform3D, way: Vector3, count: int) -> void: _cases.append([at, way, count]))
	return parts.actor


func _take(actor: StyleAActor, id: String) -> void:
	actor.show_firearm(id)
	_go(actor, 0.5)
	_cases.clear()


func _aim(actor: StyleAActor) -> AimPose:
	return actor.get_node("AimPose") as AimPose


func _go(actor: StyleAActor, sec: float) -> void:
	for _frame: int in roundi(sec / STEP_SEC):
		_aim(actor)._process(STEP_SEC)
		actor._animation.advance(STEP_SEC)


func _hand(actor: StyleAActor, side: String) -> Vector3:
	return actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(BodyPose.BONE + side + "Hand")).origin


## Gun space in skeleton space.
func _gun(actor: StyleAActor) -> Transform3D:
	return actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(StyleAActor.RIGHT_HAND_BONE)) * actor._firearm_pivot.transform


## The first moving part, from where it is in the closed gun.
func _part(actor: StyleAActor) -> Transform3D:
	var pieces: Array[MeshInstance3D] = _aim(actor)._pieces
	return pieces[1].transform if pieces.size() > 1 else Transform3D.IDENTITY


func _is_open(actor: StyleAActor, id: String) -> bool:
	return not _part(actor).is_equal_approx(Transform3D.IDENTITY) and _part(actor).is_equal_approx(GunParts.moved(id, 0, 1.0))


## The rules of the server and the pictures of the guns say the same.
func test_the_definitions_fit_the_models() -> void:
	for id: String in _firearms.firearm_ids():
		var firearm: FirearmDefinition = _firearms.get_definition(id)
		var action: GunParts.Action = GunParts.action_of(id)
		assert_eq(firearm.loading() == FirearmDefinition.Loading.MAGAZINE, GunParts.GUNS[id].has(GunParts.MAGAZINE), id)
		assert_eq(firearm.loading() == FirearmDefinition.Loading.TOGETHER, KEEPS_CASES.has(action), id)
		assert_eq(firearm.open_bolt, action == Act.FINGER or action == Act.KNOB, id)


## A gun works once at every shot and is ready before the next one; each shot
## leaves one case, at the gun.
func test_every_gun_works_once_at_a_shot() -> void:
	var actor: StyleAActor = _survivor()
	for id: String in _firearms.firearm_ids():
		var firearm: FirearmDefinition = _firearms.get_definition(id)
		var action: GunParts.Action = GunParts.action_of(id)
		_take(actor, id)
		var grip: Transform3D = actor._firearm_pivot.transform
		var rest: Transform3D = _part(actor)
		assert_eq(_is_open(actor, id), action == Act.FINGER, "%s: only an open bolt waits behind" % id)
		actor.fire_firearm(firearm, false)
		var farthest: float = 0.0
		var hand_away: float = 0.0
		for _frame: int in ceili(firearm.fire_interval_sec / STEP_SEC):
			_go(actor, STEP_SEC)
			var part: Transform3D = _part(actor)
			farthest = maxf(farthest, part.origin.distance_to(rest.origin) + part.basis.get_rotation_quaternion().angle_to(rest.basis.get_rotation_quaternion()))
			hand_away = maxf(hand_away, (_gun(actor).affine_inverse() * _hand(actor, "Right")).distance_to(grip.affine_inverse() * Vector3.ZERO))
		var moves: bool = not (action in [Act.KNOB, Act.BREAK] or not GunParts.GUNS[id].has(GunParts.PARTS))
		assert_eq(farthest > 0.012, moves, "%s: the part went %f" % [id, farthest])
		assert_true(_part(actor).is_equal_approx(rest), "%s: ready again" % id)
		assert_true(actor._firearm_pivot.transform.is_equal_approx(grip), "%s: in the hand as before" % id)
		assert_eq(_cases.size(), 0 if KEEPS_CASES.has(action) else 1, "%s: cases" % id)
		if not _cases.is_empty():
			assert_eq(_cases[0][2], 1, id)
			assert_true((_cases[0][0] as Transform3D).origin.distance_to(actor._skeleton.global_transform * _gun(actor).origin) < 0.35, "%s: out of the gun" % id)
			assert_true((_cases[0][1] as Vector3).length() > 0.5, id)
		assert_false(_aim(actor).is_reloading(), "%s: that is no reload" % id)
	actor.free()


## After the last round a slide stays behind, an open bolt is forward, and a gun
## worked by hand keeps the case until it is opened to be loaded.
func test_the_last_round_leaves_the_gun_as_it_would() -> void:
	var actor: StyleAActor = _survivor()
	for id: String in _firearms.firearm_ids():
		var firearm: FirearmDefinition = _firearms.get_definition(id)
		var action: GunParts.Action = GunParts.action_of(id)
		_take(actor, id)
		actor.fire_firearm(firearm, true)
		_go(actor, 1.0)
		if GunParts.GUNS[id].has(GunParts.PARTS):
			assert_eq(_is_open(actor, id), GunParts.STAYS_OPEN.has(action), id)
		var kept: bool = BY_HAND.has(action) or KEEPS_CASES.has(action)
		assert_eq(_cases.size(), 0 if kept else 1, "%s: cases" % id)
		_cases.clear()
		var rounds: int = mini(firearm.magazine_size, 6)
		actor.start_reload(firearm.reload_sec, true, rounds)
		_go(actor, firearm.reload_sec + 0.1)
		assert_eq(_cases.size(), 1 if kept else 0, "%s: cases of the reload" % id)
		if kept and not _cases.is_empty():
			assert_eq(_cases[0][2], rounds if KEEPS_CASES.has(action) else 1, id)
		assert_eq(_is_open(actor, id), action == Act.FINGER, "%s: ready" % id)
	actor.free()


## Back and up, the harder the stronger the gun, then where it was; the hands
## stay on the gun.
func test_a_shot_kicks() -> void:
	var actor: StyleAActor = _survivor()
	var rises: Dictionary[String, float] = {}
	for id: String in ["gun_cr7_carbine", "gun_k17_service", "gun_rx_hunter", "gun_dr_semi_sniper", "gun_db_sawn_off"]:
		_take(actor, id)
		var before: Transform3D = _gun(actor)
		var left: Vector3 = before.affine_inverse() * _hand(actor, "Left")
		actor.fire_firearm(_firearms.get_definition(id), false)
		assert_true(_gun(actor).origin.distance_to(before.origin) < 0.001, "%s: the flash is where the muzzle was" % id)
		var rise: float = 0.0
		var back: float = 0.0
		for _frame: int in 24:
			var last: Vector3 = _gun(actor).origin
			_go(actor, STEP_SEC)
			var now: Transform3D = _gun(actor)
			rise = maxf(rise, asin((now.basis * Vector3.FORWARD).normalized().y))
			back = maxf(back, before.origin.z - now.origin.z)
			assert_true(now.origin.distance_to(last) < STEP_M, id)
			var slid: float = (now.affine_inverse() * _hand(actor, "Left")).distance_to(left)
			# An arm that is all but straight stays a little behind.
			assert_true(slid < 0.03, "%s: the left hand goes with it, slid %f" % [id, slid])
		rises[id] = rise
		assert_true(rise > 0.01 and rise < 0.5 and back > 0.004 and back < 0.09, "%s: %f rad, %f m" % [id, rise, back])
		assert_true(_gun(actor).origin.distance_to(before.origin) < 0.004, "%s: back in place" % id)
	assert_true(rises["gun_k17_service"] < rises["gun_rx_hunter"], str(rises))
	assert_true(rises["gun_cr7_carbine"] < rises["gun_dr_semi_sniper"], str(rises))
	actor.free()


## Two shots heard of in one frame leave two cases.
func test_no_case_is_lost_when_shots_come_together() -> void:
	var actor: StyleAActor = _survivor()
	_take(actor, "gun_cr7_carbine")
	for _shot: int in 2:
		actor.fire_firearm(_firearms.get_definition("gun_cr7_carbine"), false)
	_go(actor, 0.2)
	assert_eq(_cases.size(), 2)
	actor.free()


## Holding the trigger does not carry the gun away.
func test_a_burst_stays_on_the_target() -> void:
	var actor: StyleAActor = _survivor()
	for id: String in ["gun_q9_machine_pistol", "gun_kr62_rifle", "gun_v9_compact"]:
		var firearm: FirearmDefinition = _firearms.get_definition(id)
		_take(actor, id)
		var before: Transform3D = _gun(actor)
		var wait: float = 0.0
		var rise: float = 0.0
		for _frame: int in 120:
			wait -= STEP_SEC
			if wait <= 0.0:
				wait += firearm.fire_interval_sec
				actor.fire_firearm(firearm, false)
			_go(actor, STEP_SEC)
			rise = maxf(rise, asin((_gun(actor).basis * Vector3.FORWARD).normalized().y))
		assert_true(rise < 0.35, "%s rose %f" % [id, rise])
		assert_eq(_cases.size(), ceili(2.0 / firearm.fire_interval_sec), "%s: a case for every shot" % id)
		_go(actor, 0.5)
		assert_true(_gun(actor).origin.distance_to(before.origin) < 0.004, id)
	actor.free()


## The hand that works the gun takes hold of the part and never jumps.
func test_a_hand_works_the_pump_the_bolt_and_the_lever() -> void:
	var actor: StyleAActor = _survivor()
	for id: String in _firearms.firearm_ids():
		var action: GunParts.Action = GunParts.action_of(id)
		if not BY_HAND.has(action):
			continue
		var firearm: FirearmDefinition = _firearms.get_definition(id)
		_take(actor, id)
		actor.fire_firearm(firearm, false)
		var side: String = "Left" if action == Act.PUMP else "Right"
		var last: Array[Vector3] = [_hand(actor, "Left"), _hand(actor, "Right")]
		var farthest: float = 0.0
		for _frame: int in ceili(firearm.fire_interval_sec / STEP_SEC):
			_go(actor, STEP_SEC)
			var now: Array[Vector3] = [_hand(actor, "Left"), _hand(actor, "Right")]
			for index: int in 2:
				assert_true(now[index].distance_to(last[index]) < STEP_M, "%s: hand %d went %f" % [id, index, now[index].distance_to(last[index])])
			last = now
			var part: Transform3D = _part(actor)
			if action != Act.PUMP and not part.is_equal_approx(Transform3D.IDENTITY):
				var knob: Vector3 = _gun(actor) * part * (GunParts.GUNS[id][GunParts.KNOB] as Vector3)
				farthest = maxf(farthest, (_aim(actor)._hand(side + "Hand") * AimPose.RIGHT_PALM_M).distance_to(knob))
		assert_true(farthest < 0.03, "%s: the part moves with the hand %f m from the knob" % [id, farthest])
		assert_true(_aim(actor)._plan == null, "%s: over before the next shot" % id)
	actor.free()


func test_a_case_flies_falls_and_stays() -> void:
	var cases: SpentCases = SpentCases.new()
	tree.root.add_child(cases)
	var at: Transform3D = Transform3D(Basis(Vector3.UP, 0.5), Vector3(3.0, 1.4, -2.0))
	cases.throw_out("ammo_556", at, Vector3(1.6, 1.2, 0.0), 1, 0.0)
	var case: Node3D = cases.get_child(0) as Node3D
	assert_true(case.position.distance_to(at.origin) < 0.001)
	cases._process(STEP_SEC * 4.0)
	assert_true(case.position.y > 1.4, "it goes up first")
	for _frame: int in 120:
		cases._process(STEP_SEC)
	var lies: Vector3 = case.position
	assert_true(lies.y > 0.0 and lies.y < 0.02, "on the ground: %s" % lies)
	assert_true(Vector2(lies.x - 3.0, lies.z + 2.0).length() > 0.3 and Vector2(lies.x - 3.0, lies.z + 2.0).length() < 3.0, "beside the shooter: %s" % lies)
	assert_true(absf(case.basis.z.normalized().y) < 0.01, "it lies, it does not stand")
	cases._process(STEP_SEC)
	assert_eq(case.position, lies)
	for ammo_id: String in ["ammo_9mm", "ammo_45", "ammo_357", "ammo_556", "ammo_762", "ammo_762x39", "ammo_12ga"]:
		cases.throw_out(ammo_id, at, Vector3.RIGHT, 1, 0.0)
		var box: AABB = (cases.get_child(-1) as MeshInstance3D).mesh.get_aabb()
		assert_true(box.size.z > 0.018 and box.size.z < 0.075 and box.size.x < 0.024, "%s: %s" % [ammo_id, box.size])
	cases.throw_out("ammo_9mm", at, Vector3.RIGHT, 200, 0.0)
	assert_eq(cases.get_child_count(), SpentCases.MOST, "the oldest ones go")
	cases.free()
