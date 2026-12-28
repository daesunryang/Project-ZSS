class_name AimPose
extends BodyPose
## A survivor who points a gun: a long gun with the stock at the right shoulder,
## the chest turned and the left hand under the barrel; a short one with both
## arms out in front. The legs go on with their clip. Presentation only
## (docs/11 §2.25); StyleAActor.show_firearm() makes it, hide_firearm() ends it.
## All numbers PROVISIONAL.

const RAISE_SEC: float = 0.18
const LOWER_SEC: float = 0.25
## Keys of shape_of(), all in the space of the gun (grip at the origin, the
## muzzle along -Z, up +Y): how far the butt is behind the grip, the muzzle, and
## where the left hand goes.
const BUTT_M: String = "butt_m"
const MUZZLE: String = "muzzle"
const UNDER: String = "under"
## A gun reaching further ahead of the grip than this is held like a rifle.
const LONG_FROM_M: float = 0.27
## The gun in skeleton space: half a turn, the body faces +Z and the muzzle -Z.
const AHEAD: Basis = Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)
const SPINE: PackedStringArray = ["Spine", "Spine1", "Spine2"]
const LEGS: PackedStringArray = ["LeftUpLeg", "RightUpLeg"]
## The chest, and the part of it that the hips do: a bag hangs on both, so what
## is left between them wrings it.
const CHEST_TURN_RAD: float = 0.6
const HIPS_TURN_RAD: float = 0.42
const HEAD_NOD_RAD: float = 0.16
const HEAD_TILT_RAD: float = 0.16
## From the neck joint: the butt of a long gun, the grip of a short one.
const BUTT_AT_M: Vector3 = Vector3(-0.13, -0.06, -0.02)
const SHORT_GRIP_AT_M: Vector3 = Vector3(-0.01, -0.02, 0.46)
## A long gun without a stock is held as if it had one this long.
const STOCK_MIN_M: float = 0.24
## From the shoulder joints to where the elbows point.
const RIGHT_ELBOW_M: Vector3 = Vector3(-0.30, -0.28, 0.0)
const LEFT_ELBOW_M: Vector3 = Vector3(0.12, -0.40, 0.10)
## The middle of a thing held in the left hand, from the wrist, in the rest pose
## (arm out to the left, palm down).
const LEFT_PALM_M: Vector3 = Vector3(0.085, -0.03, 0.0)
## The left hand stays this far behind the muzzle.
const BEHIND_MUZZLE_M: float = 0.08
## Left hand: the way its fingers and its palm look. Under a barrel, and around
## the right hand on a short grip, there with its place from the grip.
const LONG_FINGERS: Vector3 = Vector3(-0.85, 0.15, 0.50)
const LONG_PALM: Vector3 = Vector3(0.0, 1.0, 0.0)
const SHORT_FINGERS: Vector3 = Vector3(-0.45, -0.10, 0.90)
const SHORT_PALM: Vector3 = Vector3(-1.0, 0.0, 0.0)
const SHORT_LEFT_AT_M: Vector3 = Vector3(0.025, -0.035, 0.01)
const FINGERS: PackedStringArray = ["Index", "Middle", "Ring", "Pinky"]
const CURL_RAD: Array[float] = [0.75, 0.95, 0.6]

var _shape: Dictionary[String, Variant] = {}


func _init(actor: StyleAActor) -> void:
	super(actor)
	name = "AimPose"


## The gun the hands are to fit; it stays the last one while they come down.
func set_gun(model: Node3D) -> void:
	_shape = shape_of(model)


## A shot by somebody whose aiming nobody announced: up in this very frame.
func raise_now() -> void:
	if _is_busy() or _is_cooking():
		return
	_move(true, 0.0001, LOWER_SEC, 1.0)
	_actor._animation.advance(0.0)


static func shape_of(model: Node3D) -> Dictionary[String, Variant]:
	var box: AABB = AABB()
	var sockets: Dictionary[String, Vector3] = {}
	var nodes: Array[Node] = model.find_children("*", "Node3D", true, false)
	nodes.push_front(model)
	for node: Node3D in nodes:
		var at: Transform3D = node.transform
		var above: Node3D = node
		while above != model:
			above = above.get_parent() as Node3D
			at = above.transform * at
		if node is MeshInstance3D:
			var part: AABB = at * (node as MeshInstance3D).get_aabb()
			box = part if box.size == Vector3.ZERO else box.merge(part)
		sockets[String(node.name)] = at.origin
	var muzzle: Vector3 = sockets.get("socket_muzzle", Vector3(0.0, box.end.y * 0.75, box.position.z))
	var under: Vector3 = sockets.get("socket_under", Vector3(0.0, 0.01, box.position.z * 0.45))
	under.z = maxf(under.z, muzzle.z + BEHIND_MUZZLE_M)
	return {BUTT_M: box.end.z, MUZZLE: muzzle, UNDER: under}


func _is_cooking() -> bool:
	return is_instance_valid(_actor._cook) and _actor._cook.amount() > 0.0


func _process(delta: float) -> void:
	var held: bool = not _actor.shown_firearm_id().is_empty()
	if _is_cooking():
		_move(false, RAISE_SEC, 0.0001, 1.0)
	else:
		_move(held, RAISE_SEC, LOWER_SEC, delta)
	if not held and _amount == 0.0:
		queue_free()


func _lay_over() -> void:
	if _amount <= 0.0:
		return
	var share: float = _eased()
	var long: bool = (_shape[MUZZLE] as Vector3).z < -LONG_FROM_M
	var turn: float = CHEST_TURN_RAD * share if long else 0.0
	if long:
		var hips_turn: float = HIPS_TURN_RAD * share
		var legs: Array[Basis] = [_pose(LEGS[0]).basis, _pose(LEGS[1]).basis]
		_turn_to("Hips", Basis(Vector3.UP, -hips_turn) * _pose("Hips").basis)
		for leg: int in LEGS.size():
			_turn_to(LEGS[leg], legs[leg])
		for part: String in SPINE:
			_turn_to(part, Basis(Vector3.UP, -(turn - hips_turn) / SPINE.size()) * _pose(part).basis)
	_turn_to("Neck", Basis(Vector3.UP, turn * 0.5) * _pose("Neck").basis)
	var head: Basis = Basis(Vector3.BACK, HEAD_TILT_RAD * share if long else 0.0) * Basis(Vector3.RIGHT, HEAD_NOD_RAD * share)
	_turn_to("Head", head * Basis(Vector3.UP, turn * 0.5) * _pose("Head").basis)
	var grip: Vector3 = _pose("Neck").origin
	if long:
		grip += BUTT_AT_M + Vector3.BACK * maxf(_shape[BUTT_M], STOCK_MIN_M)
	else:
		grip += SHORT_GRIP_AT_M
	_lay_right(grip, share)
	if long:
		_lay_left(grip + AHEAD * ((_shape[UNDER] as Vector3) + Vector3.UP * 0.015), LONG_FINGERS, LONG_PALM, share)
	else:
		_lay_left(grip + SHORT_LEFT_AT_M, SHORT_FINGERS, SHORT_PALM, share)


## The hand so that the gun in it looks ahead with its grip at `grip`.
func _lay_right(grip: Vector3, share: float) -> void:
	var hand: Transform3D = _pose("RightHand")
	var held: Transform3D = _rig.get_bone_global_pose(_rig.find_bone(StyleAActor.RIGHT_HAND_BONE))
	var turn: Quaternion = (AHEAD * _actor._firearm_pivot.basis.inverse() * held.basis.inverse()).get_rotation_quaternion()
	var wrist: Vector3 = grip - Basis(turn) * (held.origin - hand.origin)
	_bend("RightArm", "RightForeArm", "RightHand", hand.origin.lerp(wrist, share), _pose("RightForeArm").origin.lerp(_pose("RightArm").origin + RIGHT_ELBOW_M, share))
	_turn_to("RightHand", Basis(Quaternion.IDENTITY.slerp(turn, share)) * hand.basis)
	_close_hand(share)


## The hand around a thing whose middle is at `middle`; where the arm is too
## short for that, it holds it nearer to the body.
func _lay_left(middle: Vector3, fingers: Vector3, palm: Vector3, share: float) -> void:
	var along: Vector3 = fingers.normalized()
	var thumb: Vector3 = palm.cross(along).normalized()
	var turned: Basis = Basis(along, thumb.cross(along), thumb)
	var hand: Transform3D = _pose("LeftHand")
	var shoulder: Vector3 = _pose("LeftArm").origin
	var elbow: Vector3 = _pose("LeftForeArm").origin
	var wrist: Vector3 = middle - turned * LEFT_PALM_M
	var arm_m: float = (shoulder.distance_to(elbow) + elbow.distance_to(hand.origin)) * 0.985
	var aside: Vector3 = wrist - shoulder
	wrist.z = minf(wrist.z, shoulder.z + sqrt(maxf(arm_m * arm_m - aside.x * aside.x - aside.y * aside.y, 0.0)))
	_bend("LeftArm", "LeftForeArm", "LeftHand", hand.origin.lerp(wrist, share), elbow.lerp(shoulder + LEFT_ELBOW_M, share))
	var full: Basis = turned * _rig.get_bone_global_rest(_bone("LeftHand")).basis
	_turn_to("LeftHand", Basis(hand.basis.get_rotation_quaternion().slerp(full.get_rotation_quaternion(), share)))
	for finger: String in FINGERS:
		for joint: int in CURL_RAD.size():
			var bone: int = _bone("LeftHand%s%d" % [finger, joint + 1])
			var closed: Quaternion = _rig.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion(Vector3.BACK, -CURL_RAD[joint])
			_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone).slerp(closed, share))
