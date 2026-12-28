class_name LooseRounds
extends Node3D
## The rounds a hand brings to a gun that is loaded without a magazine
## (docs/11 §2.27): shells, rifle rounds, or a ring of them for a cylinder. Their
## middle is at the origin, the bullets point to -Z. Presentation only.

const BRASS: Color = Color(0.72, 0.53, 0.24)
const COPPER: Color = Color(0.62, 0.36, 0.22)
const RED_HULL: Color = Color(0.55, 0.09, 0.07)
## [radius, length of the back piece, radius, length of the front piece at its tip].
const SHELL: Array[float] = [0.0103, 0.014, 0.0100, 0.046]
const RIFLE: Array[float] = [0.0058, 0.050, 0.0038, 0.022]
const SMALL: Array[float] = [0.0048, 0.031, 0.0046, 0.009]
const RING_M: float = 0.0115
const RING_MIN: int = 5

static var _meshes: Dictionary[String, ArrayMesh] = {}

var _shown: int = 0


## Shows `count` rounds for a gun that is loaded by `action`; `apart`: how far the
## barrels of a double gun are from their middle.
func show_rounds(action: GunParts.Action, count: int, apart: Vector3) -> void:
	visible = count > 0
	if count == _shown:
		return
	_shown = count
	for old: Node in get_children():
		old.free()
	for index: int in count:
		var round_mesh := MeshInstance3D.new()
		round_mesh.mesh = _round(action)
		match action:
			GunParts.Action.CYLINDER:
				var turn: float = TAU * float(index) / float(maxi(count, RING_MIN))
				round_mesh.position = Vector3(sin(turn), cos(turn), 0.0) * RING_M
			GunParts.Action.BREAK:
				round_mesh.position = apart * (1.0 - 2.0 * float(index))
			_:
				round_mesh.position = Vector3.DOWN * 2.1 * _size(action)[0] * float(index)
		add_child(round_mesh)


static func _size(action: GunParts.Action) -> Array[float]:
	if action == GunParts.Action.CYLINDER:
		return SMALL
	return SHELL if action == GunParts.Action.PUMP or action == GunParts.Action.BREAK else RIFLE


static func _round(action: GunParts.Action) -> ArrayMesh:
	var size: Array[float] = _size(action)
	var key: String = str(size)
	if not _meshes.has(key):
		var mesh := ArrayMesh.new()
		var front: float = -(size[1] + size[3]) * 0.5
		_add(mesh, size[0], size[0], size[1], front + size[3] + size[1] * 0.5, BRASS, 0.9)
		var shell: bool = size == SHELL
		_add(mesh, size[2] if shell else size[2] * 0.3, size[2], size[3], front + size[3] * 0.5, RED_HULL if shell else COPPER, 0.0 if shell else 0.9)
		_meshes[key] = mesh
	return _meshes[key]


static func _add(mesh: ArrayMesh, front_m: float, back_m: float, length_m: float, middle_z: float, color: Color, metallic: float) -> void:
	var piece := CylinderMesh.new()
	piece.top_radius = front_m
	piece.bottom_radius = back_m
	piece.height = length_m
	piece.radial_segments = 10
	piece.rings = 0
	var tool := SurfaceTool.new()
	tool.append_from(piece, 0, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.0, middle_z)))
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.45
	tool.set_material(material)
	tool.commit(mesh)
