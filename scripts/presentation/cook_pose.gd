class_name CookPose
extends BodyPose
## A survivor who cooks: down on the right knee, the left hand on the thigh,
## a stick with the food held over the fire and turned now and then. What a
## recipe needs (F-8) stands on the fire instead: an open pan is stirred with
## the stick, to a pot with a lid the open hand is held out. Who makes something
## away from a fire kneels too, and works with both hands in front of the chest;
## at a workbench it stands, turned to the bench, with both hands over its top;
## at a garden bed it kneels, bent over it, one hand on the thigh, one in the soil.
## Presentation only (docs/11 §2.23); StyleAActor.tend() makes and ends it.
##
## Whoever walks leaves the pose too. All numbers PROVISIONAL.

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
## What stands on the wood in its real size, by the tool of the recipe: [model,
## how far from its middle and how high the stick goes round in it]. Without
## the two numbers it is closed: the hand is held out, up and down a little.
const WARE: Dictionary[String, Array] = {
	"cooking_pot": ["cooking_pot"], "kettle": ["kettle"],
	"frying_pan": ["frying_pan_full", 0.055, 0.032], "ramen_pot": ["ramen_pot_full", 0.045, 0.055], "grill_grate": ["grill_grate_full", 0.06, 0.018],
}
const WARE_HEIGHT_M: float = 0.22
## Its handle points to the right of the cook.
const HANDLE_TURN_RAD: float = 0.7
const STIR_SEC: float = 2.4
## How much of the round in the pan the hand goes.
const STIR_HAND: float = 0.35
const TEND_WRIST_M: Vector3 = Vector3(0.05, -0.27, 0.42)
const TEND_RISE_M: float = 0.02
const TEND_SEC: float = 2.8
## Work without a fire: from the middle between the shoulder joints to the
## wrists; the right hand goes to and fro along the stroke.
const WORK_RIGHT_M: Vector3 = Vector3(-0.12, -0.20, 0.29)
const WORK_LEFT_M: Vector3 = Vector3(0.13, -0.30, 0.26)
const WORK_STROKE_M: Vector3 = Vector3(0.02, -0.01, 0.035)
const WORK_STROKE_SEC: float = 1.1
## At a workbench: how far the wrists are from the middle between the shoulder
## joints (x, z) and how high over the ground (y); its top is at 0.92 m.
const BENCH_RIGHT_M: Vector3 = Vector3(-0.12, 1.04, 0.32)
const BENCH_LEFT_M: Vector3 = Vector3(0.13, 1.02, 0.30)
## At a garden bed: the right wrist in front of the middle between the shoulder
## joints (x, z) and over the ground (y; the soil is at 0.24 m), how it digs,
## and how many times LEAN_RAD the back (not the neck) is bent.
const GARDEN_RIGHT_M: Vector3 = Vector3(-0.10, 0.42, 0.34)
const GARDEN_STROKE_M: Vector3 = Vector3(0.03, 0.04, 0.05)
const GARDEN_LEAN: float = 4.5
const TURN_EVERY_SEC: float = 2.6
const TURN_SEC: float = 0.7

## The fire (world place), while somebody cooks there; null = stand up,
## unless there is work without one.
var fire: Variant = null
var by_hand: bool = false
## The workbench (world place) the work without a fire is done at; null = none.
var bench: Variant = null
## The garden bed (world place) the work without a fire is done at; null = none.
var garden: Variant = null
## What is done there is a harvest (GardenSound), not planting.
var harvests: bool = false

var _clock_sec: float = 0.0
var _stick: MeshInstance3D = MeshInstance3D.new()
var _food: MeshInstance3D = MeshInstance3D.new()
var _food_id: String = ""
var _in_a_can: bool = false
## The row of WARE that stands on the fire, [] = the food is on the stick.
var _ware: Array = []
var _place: Vector3 = Vector3.ZERO
## The work the pose was last laid for; it keeps that while it ends.
var _at_fire: bool = true
var _at_bench: bool = false
var _at_garden: bool = false


func _init(actor: StyleAActor) -> void:
	# A model of another set only turns to the fire.
	super(actor)
	name = "CookPose"
	top_level = true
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


## What hangs over the fire (the model the ground shows for this item), or
## the tool of a recipe that stands on it.
func set_food(definition_id: String) -> void:
	if definition_id == _food_id:
		return
	_food_id = definition_id
	_in_a_can = definition_id in IN_A_CAN
	_ware = WARE.get(definition_id, [])
	var model: String = CAN if _in_a_can else definition_id if _ware.is_empty() else str(_ware[0])
	_food.mesh = StyleAModels.mesh_for("items/" + model) if not model.is_empty() else null


func _process(delta: float) -> void:
	var works: bool = (fire != null or by_hand) and _actor._locomotion == StyleAActor.IDLE
	if works:
		_at_fire = fire != null
		_at_bench = not _at_fire and bench != null
		_at_garden = not _at_fire and not _at_bench and garden != null
		_place = fire if _at_fire else bench if _at_bench else garden if _at_garden else _actor.global_position
	_move(works, KNEEL_SEC, RISE_SEC, delta)
	var strokes: int = _strokes_done()
	_clock_sec += delta
	if works and _at_garden and _amount > 0.6 and _strokes_done() > strokes:
		_actor.get_parent().add_child(GardenSound.new(_place, GardenSound.PICKS if harvests else GardenSound.DIGS))
	if _actor._firearm_pivot != null:
		_actor._firearm_pivot.visible = _amount == 0.0
	if not _is_busy():
		var away: Vector3 = _place - _actor.global_position
		var facing: float = atan2(away.x, away.z) if Vector2(away.x, away.z).length() > 0.05 else _actor._yaw + PI
		_actor.rotation.y = lerp_angle(_actor._yaw + PI, facing, _eased())
	if _rig == null or _amount < 0.6 or not _at_fire:
		_stick.visible = false
		_food.visible = false
	elif _ware.size() == 1:
		_stick.visible = false
	if fire == null and not by_hand and _amount == 0.0:
		queue_free()


func _lay_over() -> void:
	if _amount <= 0.0:
		return
	var share: float = _eased()
	if not _at_bench:
		_kneel(share)
	for part: String in LEAN_RAD:
		_turn_to(part, Basis(Vector3.RIGHT, LEAN_RAD[part] * (GARDEN_LEAN if _at_garden and part != "Neck" else 1.0) * share) * _pose(part).basis)
	if _at_fire:
		_lay_arms(share)
	else:
		_work_by_hand(share)


func _kneel(share: float) -> void:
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


## How often the right hand has been down, at the lowest point of its stroke
## (_work_by_hand).
func _strokes_done() -> int:
	return floori(_clock_sec / WORK_STROKE_SEC + 0.25)


## The left hand holds still what the right one works on.
func _work_by_hand(share: float) -> void:
	var right: Vector3 = _pose("RightArm").origin
	var left: Vector3 = _pose("LeftArm").origin
	var middle: Vector3 = (right + left) * 0.5
	var right_to: Vector3 = middle + WORK_RIGHT_M
	var left_to: Vector3 = middle + WORK_LEFT_M
	if _at_bench:
		middle.y = 0.0
		right_to = middle + BENCH_RIGHT_M
		left_to = middle + BENCH_LEFT_M
	elif _at_garden:
		right_to = Vector3(middle.x, 0.0, middle.z) + GARDEN_RIGHT_M
		left_to = _hand_on_thigh()
	var stroke: Vector3 = (GARDEN_STROKE_M if _at_garden else WORK_STROKE_M) * sin(_clock_sec * TAU / WORK_STROKE_SEC)
	_bend("RightArm", "RightForeArm", "RightHand", _pose("RightHand").origin.lerp(right_to + stroke, share), _pose("RightForeArm").origin.lerp(right + RIGHT_ELBOW_M, share))
	_bend("LeftArm", "LeftForeArm", "LeftHand", _pose("LeftHand").origin.lerp(left_to, share), _pose("LeftForeArm").origin.lerp(left + LEFT_ELBOW_M, share))
	_close_hand(share)


func _lay_arms(share: float) -> void:
	var wrist: Vector3 = _pose("LeftHand").origin
	var elbow: Vector3 = _pose("LeftForeArm").origin
	var shoulder: Vector3 = _pose("LeftArm").origin
	_bend("LeftArm", "LeftForeArm", "LeftHand", wrist.lerp(_hand_on_thigh(), share), elbow.lerp(shoulder + LEFT_ELBOW_M, share))
	wrist = _pose("RightHand").origin
	elbow = _pose("RightForeArm").origin
	shoulder = _pose("RightArm").origin
	var back: Vector3 = _actor.global_position - _place
	back.y = 0.0
	if not _ware.is_empty():
		_food.visible = _amount >= 0.6
		_food.global_transform = Transform3D(Basis(Vector3.UP, atan2(back.x, back.z) + HANDLE_TURN_RAD), _place + Vector3.UP * WARE_HEIGHT_M)
	if _ware.size() == 1:
		var tending: Vector3 = TEND_WRIST_M + Vector3.UP * TEND_RISE_M * sin(_clock_sec * TAU / TEND_SEC)
		_bend("RightArm", "RightForeArm", "RightHand", wrist.lerp(shoulder + tending, share), elbow.lerp(shoulder + RIGHT_ELBOW_M, share))
		return
	# The stick goes from the hand to the food, whatever is between them.
	var to_rig: Transform3D = _rig.global_transform.affine_inverse()
	var stir: Vector3 = Vector3.ZERO
	var food: Vector3 = to_rig * (_place + Vector3.UP * FOOD_HEIGHT_M + back.limit_length(FOOD_FROM_MIDDLE_M))
	if not _ware.is_empty():
		stir = Vector3.RIGHT.rotated(Vector3.UP, _clock_sec * TAU / STIR_SEC) * float(_ware[1])
		food = to_rig * (_place + Vector3.UP * (WARE_HEIGHT_M + float(_ware[2]))) + stir
	_bend("RightArm", "RightForeArm", "RightHand", wrist.lerp(shoulder + RIGHT_WRIST_M + stir * STIR_HAND, share), elbow.lerp(shoulder + RIGHT_ELBOW_M, share))
	_close_hand(share)
	var hand: Transform3D = _pose("RightHand")
	var along: Vector3 = (food - _grip()).normalized()
	var handle: Vector3 = (hand.basis * (_rig.get_bone_global_rest(_bone("RightHand")).basis.inverse() * StyleAActor.GRIP_DIRECTION)).normalized()
	var bend: Quaternion = Quaternion(handle, along)
	_turn_to("RightHand", Basis(Quaternion.IDENTITY.slerp(bend, share)) * hand.basis)
	_hold(_grip(), food)


func _hand_on_thigh() -> Vector3:
	return _pose("LeftUpLeg").origin.lerp(_pose("LeftLeg").origin, HAND_ON_THIGH) + Vector3.UP * HAND_OVER_THIGH_M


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
	if _food.mesh == null or not _ware.is_empty():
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
