class_name BodyPose
extends Node3D
## A pose laid over the clip that a detailed survivor plays (the breathing idle,
## the walk), so it needs no clip of its own and fits every body. Whoever
## strikes, lies or falls leaves it for as long as that takes.
## Presentation only. StyleAActor makes and ends the poses; see CookPose, AimPose.

const BONE: String = "mixamorig_"
## The moment of the swing clip at which the right hand holds a handle.
const GRIP_CLIP_SEC: float = 0.3

var _actor: StyleAActor
## Null for a model of another set: it has other bones.
var _rig: Skeleton3D
var _amount: float = 0.0


func _init(actor: StyleAActor) -> void:
	_actor = actor
	if actor._skeleton != null and actor._skeleton.find_bone(BONE + "Hips") >= 0:
		_rig = actor._skeleton
		actor._animation.mixer_applied.connect(_lay_over)


## How much of the pose is on, 0 .. 1.
func amount() -> float:
	return _amount


func _is_busy() -> bool:
	return _actor._one_shot != &"" or _actor._posture != &"" or _actor._combat_falling


func _move(wanted: bool, on_sec: float, off_sec: float, delta: float) -> void:
	var was_on: bool = _amount > 0.0
	if _is_busy():
		_amount = 0.0
	else:
		_amount = move_toward(_amount, 1.0 if wanted else 0.0, delta / (on_sec if wanted else off_sec))
	if (_amount > 0.0) != was_on:
		_actor.pose_changed.emit()


func _eased() -> float:
	return smoothstep(0.0, 1.0, _amount)


## After every pose the clip wrote.
## Skeleton space: the body faces +Z, its left is +X.
func _lay_over() -> void:
	pass


# ---------------------------------------------------------------- bones

func _bone(part: String) -> int:
	return _rig.find_bone(BONE + part)


func _pose(part: String) -> Transform3D:
	return _rig.get_bone_global_pose(_bone(part))


## Only the turn is written: the clip sets it anew every frame, but it has no
## tracks for the scale, where the smallest error would grow from frame to frame.
func _turn_to(part: String, basis_now: Basis) -> void:
	var bone: int = _bone(part)
	var above: int = _rig.get_bone_parent(bone)
	var parent: Basis = _rig.get_bone_global_pose(above).basis if above >= 0 else Basis.IDENTITY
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


## Fingers of the right hand around a handle, as in the swing clip.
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
