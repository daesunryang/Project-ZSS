class_name GunAttachments
extends RefCounted
## What is on a gun, in the picture (docs/11 §2.29): the models in its sockets,
## the light of a lamp and the dot of a laser. A longer magazine is the gun's own
## one made longer (AimPose, GunParts.lengthened). Presentation only: the rules
## read the same ids from the item of the gun. All numbers PROVISIONAL.

const SOCKET: String = "socket_"
const MUZZLE: String = "muzzle"
const UNDER: String = "under"
const MAGAZINE: String = "magazine"
const GRIP: String = "att_vertical_grip"
const LAMP: String = "att_tactical_light"
const LASER: String = "att_laser_sight"
const LAMP_COLOR: Color = Color(1.0, 0.97, 0.88)
const LAMP_ENERGY: float = 9.0
const LAMP_RANGE_M: float = 32.0
const LAMP_ANGLE_DEG: float = 17.0
const LASER_COLOR: Color = Color(1.0, 0.0, 0.0)
## Red up to 8 or so: the tone mapping makes what is brighter white.
const LASER_ENERGY: float = 5.0
const LASER_RANGE_M: float = 60.0
const LASER_ANGLE_DEG: float = 0.32
## A vertical grip sits this much nearer to the body on a long fore-end, so that
## the arm reaches it: up to there, and no farther than a pump is long.
const GRIP_NEAR_Z: float = -0.32
const GRIP_BACK_MAX_M: float = 0.055
## Before the glass, out of its own housing.
const BEFORE_THE_GLASS_M: float = 0.01


## Puts the models of `attachments` on `gun` (StyleAActor.firearm_model) in place
## of those that are there. A gun without sockets shows none.
static func put_on(gun: Node3D, attachments: PackedStringArray) -> void:
	for socket: Node in gun.find_children(SOCKET + "*", "Node3D", true, false):
		for old: Node in socket.get_children():
			old.free()
	for attachment_id: String in attachments:
		var slot: String = slot_of(attachment_id)
		var socket: Node3D = socket_of(gun, slot)
		if socket == null or slot == MAGAZINE:
			continue
		var model: Node3D = StyleAActor.firearm_model(attachment_id)
		if attachment_id == LAMP or attachment_id == LASER:
			model.add_child(_light(attachment_id == LASER, GunParts.mesh_of(model).get_aabb()))
		if attachment_id == GRIP:
			model.position.z = clampf(GRIP_NEAR_Z - in_gun(gun, socket).origin.z, 0.0, GRIP_BACK_MAX_M)
		# It is this node that goes with a moving part.
		var holder: Node3D = Node3D.new()
		holder.add_child(model)
		socket.add_child(holder)


## "" for an unknown attachment.
static func slot_of(attachment_id: String) -> String:
	var path: String = FirearmCatalog.ATTACHMENT_DIRECTORY.path_join(attachment_id + ".tres")
	var definition: AttachmentDefinition = load(path) as AttachmentDefinition if ResourceLoader.exists(path) else null
	return "" if definition == null else definition.slot


static func has_magazine(attachments: PackedStringArray) -> bool:
	for attachment_id: String in attachments:
		if slot_of(attachment_id) == MAGAZINE:
			return true
	return false


static func socket_of(gun: Node3D, slot: String) -> Node3D:
	return gun.find_child(SOCKET + slot, true, false) as Node3D


## The model in `slot`, null when there is none.
static func on(gun: Node3D, slot: String) -> Node3D:
	var socket: Node3D = socket_of(gun, slot)
	return null if socket == null or socket.get_child_count() == 0 else socket.get_child(0) as Node3D


## Where `slot` is, in the space of the gun.
static func place_of(gun: Node3D, slot: String) -> Vector3:
	var socket: Node3D = socket_of(gun, slot)
	return Vector3.ZERO if socket == null else in_gun(gun, socket).origin


## The box of the model in `slot`, in the space of the gun.
static func box_of(gun: Node3D, slot: String) -> AABB:
	var mesh: MeshInstance3D = GunParts.mesh_of(on(gun, slot))
	return in_gun(gun, mesh) * mesh.get_aabb()


static func in_gun(gun: Node3D, node: Node3D) -> Transform3D:
	var at: Transform3D = Transform3D.IDENTITY
	while node != gun:
		at = node.transform * at
		node = node.get_parent() as Node3D
	return at


static func _light(laser: bool, box: AABB) -> SpotLight3D:
	var light: SpotLight3D = SpotLight3D.new()
	light.light_color = LASER_COLOR if laser else LAMP_COLOR
	light.light_energy = LASER_ENERGY if laser else LAMP_ENERGY
	light.spot_range = LASER_RANGE_M if laser else LAMP_RANGE_M
	light.spot_angle = LASER_ANGLE_DEG if laser else LAMP_ANGLE_DEG
	# The dot of a laser is as bright far away.
	light.spot_attenuation = 0.0 if laser else 0.6
	light.light_specular = 0.0 if laser else 0.5
	# Not through a wall.
	light.shadow_enabled = true
	light.position = Vector3(box.get_center().x, box.get_center().y, box.position.z - BEFORE_THE_GLASS_M)
	return light
