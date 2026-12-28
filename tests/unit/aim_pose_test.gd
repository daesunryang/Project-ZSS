extends TestCase
## A survivor with a gun in the hand points it (AimPose, docs/11 §2.25).

const STEP_SEC: float = 1.0 / 60.0
const PISTOL: String = "gun_k17_service"
const RIFLE: String = "gun_cr7_carbine"


func _standing(sex: String) -> SurvivorParts:
	var parts: SurvivorParts = SurvivorParts.create(sex)
	tree.root.add_child(parts.actor)
	parts.follow_clips()
	parts.set_look({"frame": 1.0, "muscle": 1.0})
	parts.actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, INF)
	return parts


func _aim_of(actor: StyleAActor) -> AimPose:
	return actor.get_node_or_null("AimPose") as AimPose


## The game's order: the node moves on, then the clip is applied.
func _frames(actor: StyleAActor, count: int) -> void:
	for _frame: int in count:
		if _aim_of(actor) != null:
			_aim_of(actor)._process(STEP_SEC)
		actor._animation.advance(STEP_SEC)


func _at(actor: StyleAActor, bone: String) -> Vector3:
	return actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(BodyPose.BONE + bone)).origin


## Gun space in skeleton space.
func _gun(actor: StyleAActor) -> Transform3D:
	return actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(StyleAActor.RIGHT_HAND_BONE)) * actor._firearm_pivot.transform


func test_every_gun_points_ahead_with_both_hands_on_it() -> void:
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _standing(sex).actor
		for id: String in FirearmCatalog.load_directory().firearm_ids():
			actor.show_firearm(id)
			_frames(actor, 30)
			var name: String = "%s %s" % [sex, id]
			assert_eq(_aim_of(actor).amount(), 1.0, name)
			var gun: Transform3D = _gun(actor)
			assert_true((-gun.basis.z.normalized()).angle_to(Vector3.BACK) < 0.02, "%s: the muzzle is ahead, %s" % [name, -gun.basis.z])
			assert_true(gun.basis.y.normalized().angle_to(Vector3.UP) < 0.02, "%s: upright" % name)
			assert_true(gun.origin.y > 1.35 and gun.origin.y < 1.6, "%s: at the height of the shoulders, %f" % [name, gun.origin.y])
			# The palm of the left hand: ahead of its wrist, on or beside the gun.
			var left: Vector3 = gun.affine_inverse() * _at(actor, "LeftHandMiddle1")
			assert_true(absf(left.x) < 0.10 and left.y > -0.16 and left.y < 0.12 and left.z < 0.06, "%s: the left hand holds it too, %s" % [name, left])
			assert_true(left.z > (AimPose.shape_of(actor._firearm)[AimPose.MUZZLE] as Vector3).z + 0.05, "%s: it keeps behind the muzzle, %s" % [name, left])
			var chest: Vector3 = _at(actor, "Spine2")
			assert_true(gun.origin.z > chest.z + 0.1, "%s: in front of the body" % name)
			var muzzle: Vector3 = actor.gun_muzzle()
			assert_true(muzzle.is_finite() and (actor._skeleton.global_transform.affine_inverse() * muzzle).z > gun.origin.z + 0.1, "%s: %s" % [name, muzzle])
			actor.hide_firearm()
		actor.free()


func test_the_stock_of_a_long_gun_is_at_the_right_shoulder() -> void:
	var actor: StyleAActor = _standing("male").actor
	actor.show_firearm(RIFLE)
	_frames(actor, 30)
	var butt: Vector3 = _gun(actor) * Vector3(0.0, 0.0, AimPose.shape_of(actor._firearm)[AimPose.BUTT_M])
	assert_true(butt.distance_to(_at(actor, "RightArm")) < 0.16, "%s, the shoulder %s" % [butt, _at(actor, "RightArm")])
	actor.free()


## The triggers of the models are 3 to 6 cm ahead of the grip and at its height.
func test_the_index_finger_is_on_the_trigger_and_the_others_around_the_grip() -> void:
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _standing(sex).actor
		for id: String in [RIFLE, PISTOL]:
			actor.show_firearm(id)
			_frames(actor, 30)
			var into: Transform3D = _gun(actor).affine_inverse()
			var index: Vector3 = into * _at(actor, "RightHandIndex3")
			assert_true(absf(index.x) < 0.03 and absf(index.y) < 0.025 and index.z < -0.045 and index.z > -0.075, "%s %s: the index finger is at %s" % [sex, id, index])
			for finger: String in ["Middle", "Ring", "Pinky"]:
				var knuckle: Vector3 = into * _at(actor, "RightHand%s1" % finger)
				var end: Vector3 = into * _at(actor, "RightHand%s3" % finger)
				assert_true(end.y < 0.0 and end.x < knuckle.x - 0.02, "%s %s: %s goes around the grip, %s to %s" % [sex, id, finger, knuckle, end])
			actor.hide_firearm()
		actor.free()


## A bag hangs on the hips and on the chest: what turns between them wrings it.
func test_the_body_turns_from_the_hips_and_the_legs_do_not() -> void:
	var actor: StyleAActor = _standing("male").actor
	var before: Array[Basis] = []
	var bones: PackedStringArray = ["Hips", "Spine2", "LeftUpLeg", "RightUpLeg"]
	for bone: String in bones:
		before.append(actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(BodyPose.BONE + bone)).basis)
	actor.show_firearm(RIFLE)
	_frames(actor, 30)
	var turned: Array[float] = []
	for index: int in bones.size():
		var now: Basis = actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(BodyPose.BONE + bones[index])).basis
		turned.append((now * before[index].inverse()).get_rotation_quaternion().get_angle())
	assert_true(turned[1] > 0.4, "the chest is turned: %s" % [turned])
	assert_true(absf(turned[1] - turned[0]) < 0.3, "the bag is not wrung: %s" % [turned])
	assert_true(turned[2] < 0.1 and turned[3] < 0.1, "the legs keep their way: %s" % [turned])
	actor.free()


func test_the_arms_come_down_when_the_gun_is_gone() -> void:
	for sex: String in ["male", "female"]:
		var parts: SurvivorParts = _standing(sex)
		var actor: StyleAActor = parts.actor
		_frames(actor, 1)
		assert_null(_aim_of(actor), "nobody without a gun carries the pose")
		var wrist: Vector3 = _at(actor, "RightHand")
		var hand: MeshInstance3D = actor._parts.filter(func(part: MeshInstance3D) -> bool: return part.name == "hands")[0]
		var room: int = hand.find_blend_shape_by_name("arm_room")
		var standing_room: float = hand.get_blend_shape_value(room)
		actor.show_firearm(RIFLE)
		_frames(actor, 30)
		assert_true(_at(actor, "RightHand").y > wrist.y + 0.3, sex)
		assert_eq(hand.get_blend_shape_value(room), 0.0, "the shape for hanging arms is off")
		actor.hide_firearm()
		var aim: AimPose = _aim_of(actor)
		_frames(actor, 40)
		assert_true(aim.is_queued_for_deletion(), "nothing is left of it")
		assert_true(_at(actor, "RightHand").distance_to(wrist) < 0.03, "%s: %s, before %s" % [sex, _at(actor, "RightHand"), wrist])
		assert_eq(hand.get_blend_shape_value(room), standing_room)
		actor.free()


func test_the_pose_does_not_drift_while_it_is_held() -> void:
	var actor: StyleAActor = _standing("male").actor
	actor.show_firearm(RIFLE)
	_frames(actor, 60)
	var wrist: Vector3 = _at(actor, "LeftHand")
	_frames(actor, 900)
	assert_true(_at(actor, "LeftHand").distance_to(wrist) < 0.03, "%s, then %s" % [wrist, _at(actor, "LeftHand")])
	for bone: int in actor._skeleton.get_bone_count():
		assert_true(actor._skeleton.get_bone_pose_scale(bone).is_equal_approx(Vector3.ONE), actor._skeleton.get_bone_name(bone))
	actor.free()


## The legs go on walking; a blow with something else takes both arms.
func test_it_is_held_while_walking_and_left_for_a_blow() -> void:
	var actor: StyleAActor = _standing("female").actor
	actor.show_firearm(PISTOL)
	_frames(actor, 30)
	actor.sync_pose(Vector3(0.0, 0.0, -0.1), 0.0, 2, 20.0, INF)
	var steps_m: float = 0.0
	for _step: int in 20:
		_frames(actor, 1)
		steps_m = maxf(steps_m, absf(_at(actor, "LeftFoot").z - _at(actor, "RightFoot").z))
		assert_true((-_gun(actor).basis.z.normalized()).angle_to(Vector3.BACK) < 0.02)
	assert_true(steps_m > 0.15, "the feet step: %f" % steps_m)
	actor.play_attack(StyleAActor.SWING, 0.0, "melee_wooden_bat")
	_frames(actor, 1)
	assert_eq(_aim_of(actor).amount(), 0.0)
	actor.free()


## Nobody tells this client that somebody else aims: the shot raises the gun.
func test_a_shot_raises_the_gun_at_once() -> void:
	var actor: StyleAActor = _standing("male").actor
	_frames(actor, 1)
	actor.show_firearm(PISTOL)
	actor.fire_firearm(FirearmCatalog.load_directory().get_definition(PISTOL), false)
	assert_eq(_aim_of(actor).amount(), 1.0)
	assert_true((-_gun(actor).basis.z.normalized()).angle_to(Vector3.BACK) < 0.02, "the bones follow in the same frame")
	actor.free()


## The model used without the parts has other bones: no pose, the same gun.
func test_another_model_keeps_its_arms() -> void:
	var actor: StyleAActor = StyleAActor.create("person", "player_000001")
	tree.root.add_child(actor)
	actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, INF)
	actor.show_firearm(PISTOL)
	actor.fire_firearm(FirearmCatalog.load_directory().get_definition(PISTOL), false)
	if actor._skeleton.find_bone(BodyPose.BONE + "Hips") < 0:
		assert_null(_aim_of(actor))
	assert_true((actor.gun_muzzle() as Vector3).is_finite())
	actor.free()
