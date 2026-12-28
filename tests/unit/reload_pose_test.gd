extends TestCase
## A survivor who reloads changes the magazine: the left hand takes it out of
## the gun, brings one from the belt and puts it in (AimPose, ReloadMotion,
## GunMagazine; docs/11 §2.26).

const STEP_SEC: float = 1.0 / 60.0
const RELOAD_SEC: float = 2.0
const GUNS: PackedStringArray = ["gun_ars_short", "gun_k17_service"]
## No magazine is cut out of this one yet.
const ANOTHER_GUN: String = "gun_sg6_pump"


## The magazines are pieces of the CC0 models.
func before_each() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)


func after_each() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)


func _whole(id: String) -> Mesh:
	var model: Node3D = StyleAActor.firearm_model(id)
	var mesh: Mesh = GunMagazine.mesh_of(model).mesh
	model.free()
	return mesh


func _aiming(sex: String, id: String) -> StyleAActor:
	var parts: SurvivorParts = SurvivorParts.create(sex)
	tree.root.add_child(parts.actor)
	parts.follow_clips()
	parts.actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, INF)
	parts.actor.show_firearm(id)
	_go(parts.actor, 0.5)
	return parts.actor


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


## The middle of the left palm.
func _palm(actor: StyleAActor) -> Vector3:
	return _bone(actor, "LeftHand").origin.lerp(_bone(actor, "LeftHandMiddle1").origin, 0.9)


func _magazine(actor: StyleAActor) -> MeshInstance3D:
	return _aim(actor).get_node("Magazine") as MeshInstance3D


func test_the_magazine_is_cut_out_of_the_gun_without_losing_a_triangle() -> void:
	for id: String in GUNS:
		var whole: Mesh = _whole(id)
		var cut: Array[Mesh] = GunMagazine.split(id, whole)
		assert_eq(cut.size(), 2, id)
		assert_eq(cut[0].get_faces().size() + cut[1].get_faces().size(), whole.get_faces().size(), id)
		var magazine: AABB = cut[1].get_aabb()
		assert_true(magazine.size.y > 0.08 and magazine.position.y < -0.08, "%s: %s" % [id, magazine])
		assert_true(magazine.size.x < 0.03 and magazine.size.z < 0.12, "%s: nothing of the gun is in it, %s" % [id, magazine])
		assert_eq(cut[1].surface_get_material(0), whole.surface_get_material(0), id)
	assert_eq(GunMagazine.split(ANOTHER_GUN, _whole(ANOTHER_GUN)).size(), 0)
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)
	assert_eq(GunMagazine.split(GUNS[0], _whole(GUNS[0])).size(), 0, "a model in one piece")


func test_the_left_hand_takes_the_magazine_to_the_belt_and_back() -> void:
	for sex: String in ["male", "female"]:
		for id: String in GUNS:
			var name: String = "%s %s" % [sex, id]
			var actor: StyleAActor = _aiming(sex, id)
			var before: Vector3 = _bone(actor, "LeftHand").origin
			var held: MeshInstance3D = GunMagazine.mesh_of(actor._firearm)
			var whole: Mesh = held.mesh
			var middle: Vector3 = GunMagazine.split(id, whole)[1].get_aabb().get_center()
			actor.start_reload(RELOAD_SEC)
			_go(actor, RELOAD_SEC * ReloadMotion.GRAB)
			assert_true(_palm(actor).distance_to(_gun(actor) * middle) < 0.11, "%s: at the magazine, %f m away" % [name, _palm(actor).distance_to(_gun(actor) * middle)])
			assert_true((_gun(actor).basis * Vector3.FORWARD).normalized().y > 0.2, "%s: the muzzle is up" % name)
			_go(actor, RELOAD_SEC * (ReloadMotion.AWAY - ReloadMotion.GRAB) * 0.6)
			assert_true(_magazine(actor).visible, name)
			assert_true(held.mesh != whole, "%s: the gun has none now" % name)
			var there: Vector3 = actor._skeleton.global_transform.affine_inverse() * (_magazine(actor).global_transform * middle)
			assert_true(there.distance_to(_palm(actor)) < 0.11, "%s: it is in the hand, %f m away" % [name, there.distance_to(_palm(actor))])
			_go(actor, RELOAD_SEC * (ReloadMotion.BACK - ReloadMotion.AWAY) * 0.5 + RELOAD_SEC * (ReloadMotion.AWAY - ReloadMotion.GRAB) * 0.4)
			assert_false(_magazine(actor).visible, "%s: at the belt" % name)
			var hips: Vector3 = _bone(actor, "Hips").origin
			assert_true(_palm(actor).distance_to(hips) < 0.36 and _palm(actor).x > hips.x + 0.05, "%s: at the left hip, %s, the hips %s" % [name, _palm(actor), hips])
			_go(actor, RELOAD_SEC * (ReloadMotion.SEATED - ReloadMotion.BACK) + RELOAD_SEC * (ReloadMotion.BACK - ReloadMotion.AWAY) * 0.5 + STEP_SEC)
			assert_true(held.mesh == whole and not _magazine(actor).visible, "%s: it is in the gun again" % name)
			_go(actor, RELOAD_SEC * (1.0 - ReloadMotion.SEATED) + 0.1)
			assert_true(_bone(actor, "LeftHand").origin.distance_to(before) < 0.03, "%s: aiming as before" % name)
			assert_true((_gun(actor).basis * Vector3.FORWARD).normalized().angle_to(Vector3.BACK) < 0.02, name)
			actor.free()


## The open hand strikes the bolt catch on the left side of the rifle: closed,
## its fingers would come out on the other side.
func test_no_finger_goes_through_the_rifle_at_the_bolt() -> void:
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _aiming(sex, GUNS[0])
		actor.start_reload(RELOAD_SEC)
		_go(actor, RELOAD_SEC * 0.74)
		for _frame: int in roundi(RELOAD_SEC * 0.12 / STEP_SEC):
			_go(actor, STEP_SEC)
			for finger: String in AimPose.FINGERS:
				var last: Vector3 = _bone(actor, "LeftHand%s3" % finger).origin
				var tip: Vector3 = _gun(actor).affine_inverse() * (last * 2.0 - _bone(actor, "LeftHand%s2" % finger).origin)
				assert_true(tip.x < 0.005, "%s: the %s finger is at %s" % [sex, finger, tip])
		actor.free()


## Hands and gun move on from frame to frame, the magazine with them.
func test_nothing_jumps_during_a_reload() -> void:
	for id: String in GUNS:
		var actor: StyleAActor = _aiming("male", id)
		var middle: Vector3 = GunMagazine.split(id, GunMagazine.mesh_of(actor._firearm).mesh)[1].get_aabb().get_center()
		actor.start_reload(RELOAD_SEC)
		var last: Array[Vector3] = []
		for frame: int in roundi((RELOAD_SEC + 0.2) / STEP_SEC):
			_go(actor, STEP_SEC)
			var gun: Transform3D = _gun(actor)
			var magazine: Vector3 = gun * middle
			if _magazine(actor).visible:
				magazine = actor._skeleton.global_transform.affine_inverse() * (_magazine(actor).global_transform * middle)
			elif GunMagazine.mesh_of(actor._firearm).mesh != _aim(actor)._whole:
				magazine = Vector3.INF
			var now: Array[Vector3] = [_bone(actor, "LeftHand").origin, _bone(actor, "RightHand").origin, gun * Vector3(0.0, 0.0, -0.2), magazine]
			for index: int in last.size():
				if now[index].is_finite() and last[index].is_finite():
					assert_true(now[index].distance_to(last[index]) < 0.075, "%s frame %d: %d moved %f m" % [id, frame, index, now[index].distance_to(last[index])])
			last = now
		actor.free()


func test_a_cancelled_reload_goes_back_to_aiming_with_the_magazine_in_the_gun() -> void:
	var actor: StyleAActor = _aiming("male", GUNS[0])
	var before: Vector3 = _bone(actor, "LeftHand").origin
	var held: MeshInstance3D = GunMagazine.mesh_of(actor._firearm)
	var whole: Mesh = held.mesh
	actor.start_reload(RELOAD_SEC)
	_go(actor, RELOAD_SEC * 0.45)
	var away: Vector3 = _bone(actor, "LeftHand").origin
	actor.stop_reload()
	_go(actor, STEP_SEC)
	assert_true(_bone(actor, "LeftHand").origin.distance_to(away) < 0.08, "no jump")
	_go(actor, 0.5)
	assert_true(held.mesh == whole and not _magazine(actor).visible)
	assert_true(_bone(actor, "LeftHand").origin.distance_to(before) < 0.03)
	actor.free()


func test_a_gun_put_away_during_a_reload_leaves_nothing() -> void:
	var actor: StyleAActor = _aiming("male", GUNS[0])
	actor.start_reload(RELOAD_SEC)
	_go(actor, RELOAD_SEC * 0.35)
	actor.hide_firearm()
	_go(actor, STEP_SEC)
	assert_false(_magazine(actor).visible)
	actor.show_firearm(GUNS[1])
	_go(actor, 0.5)
	assert_false(_magazine(actor).visible, "another gun does not go on with it")
	assert_true((_gun(actor).basis * Vector3.FORWARD).normalized().angle_to(Vector3.BACK) < 0.02)
	actor.free()


func test_other_guns_and_simple_bodies_reload_without_the_motion() -> void:
	var actor: StyleAActor = _aiming("male", ANOTHER_GUN)
	var before: Vector3 = _bone(actor, "LeftHand").origin
	actor.start_reload(RELOAD_SEC)
	_go(actor, RELOAD_SEC * 0.45)
	assert_true(_bone(actor, "LeftHand").origin.distance_to(before) < 0.03, "it goes on aiming")
	actor.free()
	var simple: StyleAActor = StyleAActor.create("person")
	simple.start_reload(RELOAD_SEC)
	simple.show_firearm(GUNS[0])
	simple.start_reload(RELOAD_SEC)
	simple.stop_reload()
	assert_eq(simple.shown_firearm_id(), GUNS[0])
	simple.free()
