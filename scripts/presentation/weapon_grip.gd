class_name WeaponGrip
extends RefCounted
## Fits a detailed survivor's right hand to the weapon it swings. The swing clip
## closes the hand on one thin handle, so a thicker one sank into the palm.
## Presentation only (notes/weapon-grip.md).

## Weapon id -> x, y, z: where the weapon moves from the grip socket (metres, y
## along the handle towards the head); degrees the thumb turns about the handle;
## how far the index, middle, ring and little finger open (0 = as in the clip,
## 1 = flat hand). Measured on both sexes; a weapon without a row stays as it is.
const ROWS: Dictionary[String, Array] = {
	"dev_melee_pipe": [-0.016, 0.0, 0.018, 24.0, 0.25, 0.25, 0.40, 0.45],
	"cooking_pot": [-0.016, -0.010, -0.002, 3.0, 0.0, 0.0, 0.03, 0.30],
	"frying_pan": [-0.009, 0.0, 0.012, 18.0, 0.15, 0.10, 0.25, 0.30],
	"melee_barbed_wire_bat": [-0.014, 0.0, 0.016, 18.0, 0.20, 0.20, 0.35, 0.40],
	# Nearer the end, so that the thumb clears the side handle.
	"melee_baton": [-0.011, 0.015, 0.013, 15.0, 0.15, 0.10, 0.25, 0.35],
	"melee_crowbar": [-0.023, 0.0, 0.007, 15.0, 0.0, 0.0, 0.05, 0.30],
	"melee_fire_axe": [-0.021, 0.0, 0.016, 36.0, 0.35, 0.30, 0.45, 0.55],
	"melee_hammer": [-0.014, 0.0, 0.016, 18.0, 0.20, 0.20, 0.35, 0.40],
	"melee_hatchet": [-0.009, 0.0, 0.010, 15.0, 0.10, 0.05, 0.20, 0.25],
	"melee_hunting_knife": [-0.007, 0.0, 0.007, 9.0, 0.0, 0.0, 0.10, 0.20],
	"melee_katana": [-0.012, 0.0, 0.010, 18.0, 0.05, 0.0, 0.20, 0.35],
	"melee_kitchen_knife": [-0.012, 0.0, 0.004, 3.0, 0.0, 0.0, 0.15, 0.30],
	"melee_machete": [-0.009, 0.0, 0.010, 27.0, 0.25, 0.10, 0.30, 0.40],
	"melee_metal_bat": [-0.014, 0.0, 0.016, 18.0, 0.20, 0.20, 0.35, 0.40],
	"melee_nail_bat": [-0.015, 0.0, 0.017, 21.0, 0.20, 0.20, 0.35, 0.45],
	"melee_pickaxe": [-0.017, 0.0, 0.019, 24.0, 0.25, 0.25, 0.40, 0.45],
	# On the shaft, past the D-shaped end.
	"melee_shovel": [-0.011, -0.160, 0.013, 15.0, 0.15, 0.10, 0.25, 0.35],
	"melee_sickle": [-0.011, 0.0, 0.013, 15.0, 0.15, 0.10, 0.25, 0.35],
	"melee_sledgehammer": [-0.017, 0.0, 0.019, 27.0, 0.45, 0.30, 0.45, 0.50],
	"melee_spear": [-0.012, 0.0, 0.013, 18.0, 0.15, 0.10, 0.25, 0.35],
	"melee_stun_baton": [-0.016, 0.0, 0.018, 21.0, 0.25, 0.25, 0.40, 0.45],
	"melee_wooden_bat": [-0.015, 0.0, 0.017, 21.0, 0.25, 0.20, 0.35, 0.45],
	"melee_wrench": [-0.011, 0.0, 0.010, 21.0, 0.30, 0.15, 0.30, 0.35],
}
## Added to a row for the thickness of a glove: both kinds cover the palm.
const GLOVE: Array[float] = [-0.0035, 0.0, 0.0035, 3.0, 0.10, 0.10, 0.10, 0.10]
const HAND: String = "mixamorig_RightHand"
const FINGERS: PackedStringArray = ["Index", "Middle", "Ring", "Pinky"]


## Call after every pose the animation wrote: it changes that pose. The hand
## keeps its shape during the whole swing, so one row fits every moment of it.
static func fit(actor: StyleAActor, gloved: bool) -> void:
	if not ROWS.has(actor._weapon_id):
		return
	var row: Array = ROWS[actor._weapon_id].duplicate()
	if gloved:
		for i: int in row.size():
			row[i] += GLOVE[i]
	actor._weapon.position = Vector3(row[0], row[1], row[2])
	var rig: Skeleton3D = actor._skeleton
	var thumb: int = rig.find_bone(HAND + "Thumb1")
	var handle: Vector3 = (rig.get_bone_global_rest(rig.get_bone_parent(thumb)).basis.inverse() * StyleAActor.GRIP_DIRECTION).normalized()
	rig.set_bone_pose_rotation(thumb, Quaternion(handle, deg_to_rad(row[3])) * rig.get_bone_pose_rotation(thumb))
	for finger: int in FINGERS.size():
		for joint: int in range(1, 4):
			var bone: int = rig.find_bone(HAND + FINGERS[finger] + str(joint))
			var open: Quaternion = rig.get_bone_rest(bone).basis.get_rotation_quaternion()
			rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(open, row[4 + finger]))
