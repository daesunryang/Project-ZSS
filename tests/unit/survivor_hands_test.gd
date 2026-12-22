extends TestCase
## The hands and gloves of the detailed survivors close with the finger bones.
## Measured on skinned vertices of the real imports, morphs at rest.

const VIEW = preload("res://tests/capture_survivor_parts.gd")
const SIDES: PackedStringArray = ["Left", "Right"]
const FINGERS: PackedStringArray = ["Index", "Middle", "Ring", "Pinky"]
## A joint moves skin when this many vertices follow it by half or more.
const MIN_FOLLOWERS: int = 3
## Distance from fingertip to palm, against the rest pose: 0.30..0.76 on a
## closed hand, 0.91..0.95 on a relaxed one, 1.00 on a rigid one.
const CLOSED_RATIO: float = 0.85
## Across the handle, metres: the knuckles sit 0.018..0.035 behind its axis, a
## closed fingertip 0.020..0.027 in front of it and 0.023..0.034 away from it.
const HANDLE_SIDE_M: float = 0.01
const HANDLE_REACH_M: float = 0.05
## Farthest skin from the wrist: 0.20 on the hand, 0.21 on the work glove.
const HAND_REACH_M: float = 0.25
## Rest skin farther than this from every finger axis is not a fingertip.
const FINGER_RADIUS_M: float = 0.02


func test_bare_hands_follow_every_finger_joint() -> void:
	_check_joints("hands", 3)


func test_work_gloves_follow_every_finger_joint() -> void:
	_check_joints("gloves_work", 3)


func test_half_gloves_follow_the_first_finger_joints() -> void:
	_check_joints("gloves_half", 1)


func test_bare_hands_close() -> void:
	_check_closing("hands")


func test_work_gloves_close() -> void:
	_check_closing("gloves_work")


func test_bare_fingers_go_round_the_weapon_handle() -> void:
	_check_grip("hands")


func test_work_glove_fingers_go_round_the_weapon_handle() -> void:
	_check_grip("gloves_work")


func test_hands_and_gloves_stay_at_the_wrist_in_ordinary_clips() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		var rig := parts.actor._skeleton
		for id: String in ["hands", "gloves_work", "gloves_half"]:
			var part := _part(parts, id)
			var rest := _rest(part, rig)
			for clip: StringName in [&"idle", &"walk", &"pickup"]:
				_pose(parts, clip, 0.5)
				var skin := _skinned(part, rig)
				var reach := 0.0
				var finite := true
				for v: int in skin.size():
					finite = finite and skin[v].is_finite()
					reach = maxf(reach, skin[v].distance_to(_joint(rig, "Left" if rest[v].x > 0.0 else "Right")))
				assert_true(finite and reach < HAND_REACH_M, "%s %s %s reach %.3f" % [sex, id, clip, reach])
		parts.actor.free()


func _check_joints(id: String, joints: int) -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		var part := _part(parts, id)
		var arrays := part.mesh.surface_get_arrays(0)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var followers: Dictionary[int, int] = {}
		for i: int in bones.size():
			if weights[i] >= 0.5:
				var bone := _bone(part, parts.actor._skeleton, bones[i])
				followers[bone] = followers.get(bone, 0) + 1
		for side: String in SIDES:
			for finger: String in FINGERS + PackedStringArray(["Thumb"]):
				for joint: int in range(1, joints + 1):
					var bone := parts.actor._skeleton.find_bone("mixamorig_%sHand%s%d" % [side, finger, joint])
					var count: int = followers.get(bone, 0)
					assert_true(bone >= 0 and count >= MIN_FOLLOWERS, "%s %s %s %s%d moves %d vertices" % [sex, id, side, finger, joint, count])
		parts.actor.free()


## The swing closes the weapon hand only (the left one stays open in the clip),
## so the left hand is measured in the run.
func _check_closing(id: String) -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		var rig := parts.actor._skeleton
		var part := _part(parts, id)
		var rest := _rest(part, rig)
		for side: String in SIDES:
			rig.reset_bone_poses()
			var tips := _fingertips(rest, rig, side)
			var open: Dictionary[String, float] = {}
			for finger: String in FINGERS:
				open[finger] = _palm_gap(rest, tips[finger], rig, side)
			if side == "Right":
				_swing_contact(parts)
			else:
				_pose(parts, &"run", 0.5)
			var skin := _skinned(part, rig)
			for finger: String in FINGERS:
				var ratio := _palm_gap(skin, tips[finger], rig, side) / open[finger]
				assert_true(ratio < CLOSED_RATIO, "%s %s %s %s tip (%d vertices) to palm: %.2f of the rest pose" % [sex, id, side, finger, (tips[finger] as Array).size(), ratio])
		parts.actor.free()


## The little finger is short and only reaches the side of the handle.
func _check_grip(id: String) -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		var rig := parts.actor._skeleton
		var part := _part(parts, id)
		var rest := _rest(part, rig)
		var tips := _fingertips(rest, rig, "Right")
		_swing_contact(parts)
		assert_not_null(parts.actor._weapon, sex + " holds the weapon")
		var hand := rig.get_bone_global_pose(rig.find_bone(StyleAActor.RIGHT_HAND_BONE))
		# The handle runs along y; +z is the palm side of the hand.
		var to_handle := (hand * parts.actor._weapon_pivot.transform).affine_inverse()
		var skin := _skinned(part, rig)
		for finger: String in ["Index", "Middle", "Ring"]:
			var knuckle := to_handle * _joint(rig, "Right", finger + "1")
			var tip := to_handle * _mean(skin, tips[finger])
			assert_true(knuckle.z < -HANDLE_SIDE_M and tip.z > HANDLE_SIDE_M and Vector2(tip.x, tip.z).length() < HANDLE_REACH_M,
					"%s %s %s knuckle %s, tip %s from the handle" % [sex, id, finger, knuckle.snappedf(0.001), tip.snappedf(0.001)])
		parts.actor.free()


func _spawn(sex: String) -> SurvivorParts:
	var parts := SurvivorParts.create(sex)
	tree.root.add_child(parts.actor)
	return parts


func _part(parts: SurvivorParts, id: String) -> MeshInstance3D:
	for node: MeshInstance3D in parts.actor._parts:
		if node.name == id:
			return node
	return null


func _pose(parts: SurvivorParts, clip: StringName, phase: float) -> void:
	var player := parts.actor._animation
	player.play(clip, 0.0)
	player.seek(player.get_animation(clip).length * phase, true)


## As CombatFeel shows a confirmed hit.
func _swing_contact(parts: SurvivorParts) -> void:
	var feel := load(CombatFeelSettings.DEFAULT_PATH) as CombatFeelSettings
	parts.actor.play_attack(StyleAActor.SWING, 0.0, "melee_wooden_bat")
	parts.actor.seek_swing_contact(feel.swing_contact_sec)


func _bone(part: MeshInstance3D, rig: Skeleton3D, bind: int) -> int:
	var bone := part.skin.get_bind_bone(bind)
	return bone if bone >= 0 else rig.find_bone(part.skin.get_bind_name(bind))


func _joint(rig: Skeleton3D, side: String, tail: String = "") -> Vector3:
	return rig.get_bone_global_pose(rig.find_bone("mixamorig_%sHand%s" % [side, tail])).origin


func _rest(part: MeshInstance3D, rig: Skeleton3D) -> PackedVector3Array:
	rig.reset_bone_poses()
	return _skinned(part, rig)


func _skinned(part: MeshInstance3D, rig: Skeleton3D) -> PackedVector3Array:
	var binds: Array[Transform3D] = []
	for bind: int in part.skin.get_bind_count():
		binds.append(rig.get_bone_global_pose(_bone(part, rig, bind)) * part.skin.get_bind_pose(bind))
	var arrays := part.mesh.surface_get_arrays(0)
	var skin: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var each: int = bones.size() / skin.size()
	for v: int in skin.size():
		var at := Vector3.ZERO
		for i: int in range(v * each, (v + 1) * each):
			at += weights[i] * (binds[bones[i]] * skin[v])
		skin[v] = at
	return skin


## Rest skin past the last joint of its nearest finger, whatever bone it
## follows: a rigid hand has fingertips too. The rig must be at rest.
func _fingertips(rest: PackedVector3Array, rig: Skeleton3D, side: String) -> Dictionary[String, Array]:
	var tips: Dictionary[String, Array] = {}
	for finger: String in FINGERS:
		tips[finger] = []
	for v: int in rest.size():
		var nearest := FINGER_RADIUS_M
		var owner := ""
		for finger: String in FINGERS:
			var last := _joint(rig, side, finger + "3")
			var along := (last - _joint(rig, side, finger + "2")).normalized()
			var ahead := (rest[v] - last).dot(along)
			var aside := rest[v].distance_to(last + along * ahead)
			if ahead > 0.0 and aside < nearest:
				nearest = aside
				owner = finger
		if not owner.is_empty():
			tips[owner].append(v)
	return tips


## NAN without vertices, which fails every comparison.
func _mean(skin: PackedVector3Array, chosen: Array) -> Vector3:
	var sum := Vector3.ZERO
	for v: int in chosen:
		sum += skin[v]
	return sum / chosen.size() if not chosen.is_empty() else Vector3(NAN, NAN, NAN)


func _palm_gap(skin: PackedVector3Array, tip: Array, rig: Skeleton3D, side: String) -> float:
	return _mean(skin, tip).distance_to((_joint(rig, side) + _joint(rig, side, "Middle1")) * 0.5)
