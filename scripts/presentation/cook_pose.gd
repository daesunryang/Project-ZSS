class_name CookPose
extends Node3D
## A survivor who cooks: down on the right knee, the left hand on the thigh,
## a stick with the food held over the fire and turned now and then.
## Presentation only (docs/11 §2.23); StyleAActor.tend() makes and ends it.
##
## No clip of its own: the pose is laid over the clip that plays (the breathing
## idle), so feet and hands fit every body. Whoever walks, strikes or falls
## leaves the pose for as long as that takes. All numbers PROVISIONAL.

const BONE: String = "mixamorig_"
const KNEEL_SEC: float = 0.55
const RISE_SEC: float = 0.3
## The right knee on the ground; how far the hips go back; how far in front of
## the hip the left foot stands, in lengths of the thigh.
const KNEE_HEIGHT_M: float = 0.075
const HIPS_BACK_M: float = 0.16
const FRONT_FOOT: float = 0.92
const HEEL_UP_RAD: float = 1.25
const LEAN_RAD: Dictionary[String, float] = {"Spine": 0.10, "Spine1": 0.10, "Neck": 0.12}
## From the shoulder joints to the wrists and to where the elbows point.
const RIGHT_WRIST_M: Vector3 = Vector3(0.03, -0.30, 0.32)
const RIGHT_ELBOW_M: Vector3 = Vector3(-0.30, -0.12, 0.10)
const LEFT_ELBOW_M: Vector3 = Vector3(0.22, -0.25, -0.05)
const HAND_ON_THIGH: float = 0.92
const HAND_OVER_THIGH_M: float = 0.115
## The moment of the swing clip at which the hand holds a handle.
const GRIP_CLIP_SEC: float = 0.3
## Where the food is: over the edge of the fire nearest to the cook.
const FOOD_HEIGHT_M: float = 0.52
const FOOD_FROM_MIDDLE_M: float = 0.16
const STICK_MIN_M: float = 0.45
const STICK_BUTT_M: float = 0.10
const STICK_RADIUS_M: float = 0.008
const STICK_COLOR: Color = Color(0.30, 0.20, 0.12)
const FOOD_SIZE_M: float = 0.17
## No stick goes through these: they hang over the fire in an old can.
const IN_A_CAN: PackedStringArray = ["raw_egg", "dirty_water"]
const CAN: String = "canned_beans"
const CAN_SIZE_M: float = 0.13
## The part of the can that is below the tip of the stick.
const CAN_BELOW: float = 0.85
const TURN_EVERY_SEC: float = 2.6
const TURN_SEC: float = 0.7

## The fire (world place), while somebody cooks there; null = stand up.
var fire: Variant = null

var _actor: StyleAActor
var _rig: Skeleton3D
var _amount: float = 0.0
var _clock_sec: float = 0.0
var _stick: MeshInstance3D = MeshInstance3D.new()
var _food: MeshInstance3D = MeshInstance3D.new()
var _food_id: String = ""
var _in_a_can: bool = false
var _place: Vector3 = Vector3.ZERO


func _init(actor: StyleAActor) -> void:
	_actor = actor
	name = "CookPose"
	top_level = true
	# A model of another set has other bones: it only turns to the fire.
	if actor._skeleton != null and actor._skeleton.find_bone(BONE + "Hips") >= 0:
		_rig = actor._skeleton
		actor._animation.mixer_applied.connect(_lay_over)
	var wood: CylinderMesh = CylinderMesh.new()
	wood.top_radius = STICK_RADIUS_M * 0.7
	wood.bottom_radius = STICK_RADIUS_M
	wood.height = 1.0
	wood.radial_segments = 6
	wood.rings = 1
	var bark: StandardMaterial3D = StandardMaterial3D.new()
	bark.albedo_color = STICK_COLOR
	bark.roughness = 1.0
	wood.material = bark
	_stick.mesh = wood
	add_child(_stick)
	add_child(_food)
	_stick.visible = false
	_food.visible = false


## What hangs over the fire: the model the ground shows for this item.
func set_food(definition_id: String) -> void:
	if definition_id == _food_id:
		return
	_food_id = definition_id
	_in_a_can = definition_id in IN_A_CAN
	_food.mesh = StyleAModels.mesh_for("items/" + (CAN if _in_a_can else definition_id)) if not definition_id.is_empty() else null


## How far down the cook is, 0 standing .. 1 kneeling.
func amount() -> float:
	return _amount


func _process(delta: float) -> void:
	var knelt: bool = _amount > 0.0
	var busy: bool = _actor._one_shot != &"" or _actor._posture != &"" or _actor._combat_falling
	if busy:
		_amount = 0.0
	elif fire != null and _actor._locomotion == StyleAActor.IDLE:
		_place = fire
		_amount = move_toward(_amount, 1.0, delta / KNEEL_SEC)
	else:
		_amount = move_toward(_amount, 0.0, delta / RISE_SEC)
	if (_amount > 0.0) != knelt:
		_actor.kneeling_changed.emit(not knelt)
	_clock_sec += delta
	if _actor._firearm_pivot != null:
		_actor._firearm_pivot.visible = _amount == 0.0
	if not busy:
		var away: Vector3 = _place - _actor.global_position
		var facing: float = atan2(away.x, away.z) if Vector2(away.x, away.z).length() > 0.05 else _actor._yaw + PI
		_actor.rotation.y = lerp_angle(_actor._yaw + PI, facing, _eased())
	if _rig == null or _amount < 0.6:
		_stick.visible = false
		_food.visible = false
	if fire == null and _amount == 0.0:
		queue_free()


func _eased() -> float:
	return smoothstep(0.0, 1.0, _amount)


# ---------------------------------------------------------------- the pose
# Skeleton space: the body faces +Z, its left is +X.

func _lay_over() -> void:
	if _amount <= 0.0:
		return
	var share: float = _eased()
	var hips: Transform3D = _pose("Hips")
	var left_foot: Transform3D = _pose("LeftFoot")
	var right_foot: Transform3D = _pose("RightFoot")
	var right_toes: Transform3D = _pose("RightToeBase")
	var left_knee: Vector3 = _pose("LeftLeg").origin
	var right_knee: Vector3 = _pose("RightLeg").origin
	var thigh_m: float = _pose("RightUpLeg").origin.distance_to(right_knee)
	var shin_m: float = right_knee.distance_to(right_foot.origin)
	var drop_m: float = _pose("RightUpLeg").origin.y - KNEE_HEIGHT_M - thigh_m * 0.985
	hips.origin += Vector3(0.0, -drop_m, -HIPS_BACK_M) * share
	_rig.set_bone_pose_position(_bone("Hips"), hips.origin)
	# The right leg: knee under the hip, the foot behind it on its toes.
	var joint: Vector3 = _pose("RightUpLeg").origin
	var heel_up: Basis = Basis(Vector3.RIGHT, HEEL_UP_RAD * share)
	var ankle_height: float = right_toes.origin.y - (Basis(Vector3.RIGHT, HEEL_UP_RAD) * (right_toes.origin - right_foot.origin)).y
	var knee: Vector3 = Vector3(joint.x, KNEE_HEIGHT_M, joint.z + thigh_m * 0.1)
	var ankle: Vector3 = Vector3(joint.x, ankle_height, knee.z - sqrt(maxf(shin_m * shin_m - pow(ankle_height - KNEE_HEIGHT_M, 2.0), 0.0)))
	_bend("RightUpLeg", "RightLeg", "RightFoot", right_foot.origin.lerp(ankle, share), right_knee.lerp(knee, share))
	_turn_to("RightFoot", heel_up * right_foot.basis)
	_turn_to("RightToeBase", right_toes.basis)
	# The left leg: the foot flat in front, the thigh level.
	joint = _pose("LeftUpLeg").origin
	ankle = Vector3(joint.x + 0.02, left_foot.origin.y, joint.z + thigh_m * FRONT_FOOT)
	_bend("LeftUpLeg", "LeftLeg", "LeftFoot", left_foot.origin.lerp(ankle, share), left_knee.lerp(ankle + Vector3(0.03, shin_m, 0.10), share))
	_turn_to("LeftFoot", left_foot.basis)
	for part: String in LEAN_RAD:
		_turn_to(part, Basis(Vector3.RIGHT, LEAN_RAD[part] * share) * _pose(part).basis)
	_lay_arms(share)


func _lay_arms(share: float) -> void:
	var wrist: Vector3 = _pose("LeftHand").origin
	var elbow: Vector3 = _pose("LeftForeArm").origin
	var shoulder: Vector3 = _pose("LeftArm").origin
	var rest: Vector3 = _pose("LeftUpLeg").origin.lerp(_pose("LeftLeg").origin, HAND_ON_THIGH) + Vector3.UP * HAND_OVER_THIGH_M
	_bend("LeftArm", "LeftForeArm", "LeftHand", wrist.lerp(rest, share), elbow.lerp(shoulder + LEFT_ELBOW_M, share))
	wrist = _pose("RightHand").origin
	elbow = _pose("RightForeArm").origin
	shoulder = _pose("RightArm").origin
	_bend("RightArm", "RightForeArm", "RightHand", wrist.lerp(shoulder + RIGHT_WRIST_M, share), elbow.lerp(shoulder + RIGHT_ELBOW_M, share))
	_close_hand(share)
	# The stick goes from the hand to the food, whatever is between them.
	var to_rig: Transform3D = _rig.global_transform.affine_inverse()
	var back: Vector3 = _actor.global_position - _place
	back.y = 0.0
	var food: Vector3 = to_rig * (_place + Vector3.UP * FOOD_HEIGHT_M + back.limit_length(FOOD_FROM_MIDDLE_M))
	var hand: Transform3D = _pose("RightHand")
	var along: Vector3 = (food - _grip()).normalized()
	var handle: Vector3 = (hand.basis * (_rig.get_bone_global_rest(_bone("RightHand")).basis.inverse() * StyleAActor.GRIP_DIRECTION)).normalized()
	var bend: Quaternion = Quaternion(handle, along)
	_turn_to("RightHand", Basis(Quaternion.IDENTITY.slerp(bend, share)) * hand.basis)
	_hold(_grip(), food)


## Fingers around a handle, as in the swing clip.
func _close_hand(share: float) -> void:
	if not _actor._animation.has_animation(StyleAActor.SWING):
		return
	var clip: Animation = _actor._animation.get_animation(StyleAActor.SWING)
	for track: int in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone_name: String = clip.track_get_path(track).get_concatenated_subnames()
		if not bone_name.begins_with(BONE + "RightHand") or bone_name == BONE + "RightHand":
			continue
		var bone: int = _rig.find_bone(bone_name)
		_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone).slerp(clip.rotation_track_interpolate(track, GRIP_CLIP_SEC), share))


## The middle of the closed fingers: where every held thing hangs.
func _grip() -> Vector3:
	return _rig.get_bone_global_pose(_rig.find_bone(StyleAActor.RIGHT_HAND_BONE)).origin


func _hold(grip: Vector3, food: Vector3) -> void:
	_stick.visible = _amount >= 0.6
	_food.visible = _stick.visible and _food.mesh != null
	if not _stick.visible:
		return
	var from: Vector3 = _rig.global_transform * grip
	var to: Vector3 = _rig.global_transform * food
	var along: Vector3 = (to - from).normalized()
	to = from + along * maxf(from.distance_to(to), STICK_MIN_M)
	# A turn now and then, half a round at a time.
	var turns: float = floorf(_clock_sec / TURN_EVERY_SEC) + smoothstep(0.0, TURN_SEC, fmod(_clock_sec, TURN_EVERY_SEC))
	var basis_along: Basis = Basis(Quaternion(Vector3.UP, along)) * Basis(Vector3.UP, turns * PI)
	from -= along * STICK_BUTT_M
	_stick.global_transform = Transform3D(basis_along * Basis.from_scale(Vector3(1.0, from.distance_to(to), 1.0)), (from + to) * 0.5)
	if _food.mesh == null:
		return
	var box: AABB = _food.mesh.get_aabb()
	if _in_a_can:
		var can_scale: float = CAN_SIZE_M / maxf(box.size.y, 0.01)
		var top: Vector3 = box.get_center()
		top.y = box.position.y + box.size.y * CAN_BELOW
		_food.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * can_scale), to) * Transform3D(Basis.IDENTITY, -top)
		return
	var size: float = FOOD_SIZE_M / maxf(box.get_longest_axis_size(), 0.01)
	var lengthwise: Basis = Basis(Quaternion(box.get_longest_axis(), Vector3.UP)) * Basis.from_scale(Vector3.ONE * size)
	_food.global_transform = Transform3D(basis_along * lengthwise, to - along * FOOD_SIZE_M * 0.4) * Transform3D(Basis.IDENTITY, -box.get_center())


# ---------------------------------------------------------------- bones

func _bone(part: String) -> int:
	return _rig.find_bone(BONE + part)


func _pose(part: String) -> Transform3D:
	return _rig.get_bone_global_pose(_bone(part))


## Only the turn is written: the clip sets it anew every frame, but it has no
## tracks for the scale, where the smallest error would grow from frame to frame.
func _turn_to(part: String, basis_now: Basis) -> void:
	var bone: int = _bone(part)
	var parent: Basis = _rig.get_bone_global_pose(_rig.get_bone_parent(bone)).basis
	_rig.set_bone_pose_rotation(bone, (parent.inverse() * basis_now).get_rotation_quaternion())


## Bends a limb of two bones so that its end comes to `target` (as near as the
## limb reaches), the joint between them towards `pole`.
func _bend(upper: String, lower: String, end: String, target: Vector3, pole: Vector3) -> void:
	var root: Vector3 = _pose(upper).origin
	var middle: Vector3 = _pose(lower).origin
	var upper_m: float = root.distance_to(middle)
	var lower_m: float = middle.distance_to(_pose(end).origin)
	var reach: Vector3 = target - root
	var reach_m: float = clampf(reach.length(), absf(upper_m - lower_m) + 0.001, (upper_m + lower_m) * 0.999)
	var axis: Vector3 = reach.normalized()
	var side: Vector3 = (pole - root) - axis * (pole - root).dot(axis)
	var along_m: float = (upper_m * upper_m - lower_m * lower_m + reach_m * reach_m) / (2.0 * reach_m)
	var joint: Vector3 = root + axis * along_m + side.normalized() * sqrt(maxf(upper_m * upper_m - along_m * along_m, 0.0))
	_turn_to(upper, Basis(Quaternion((middle - root).normalized(), (joint - root).normalized())) * _pose(upper).basis)
	var tip: Vector3 = _pose(end).origin
	_turn_to(lower, Basis(Quaternion((tip - joint).normalized(), (root + axis * reach_m - joint).normalized())) * _pose(lower).basis)
