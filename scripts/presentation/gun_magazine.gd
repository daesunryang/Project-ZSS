class_name GunMagazine
extends RefCounted
## Cuts the magazine out of a gun's model, so that a hand can take it out
## (docs/11 §2.26). In the CC0 models it is a piece of its own that touches
## nothing, inside the one mesh of the gun. Presentation only.

## Where the magazine is, in the space of the gun (grip at the origin, muzzle
## -Z, up +Y): every loose piece that is inside as a whole. Guns that are not
## here reload without the motion.
const BOXES: Dictionary[String, AABB] = {
	"gun_ars_short": AABB(Vector3(-0.0135, -0.16, -0.20), Vector3(0.026, 0.2185, 0.1045)),
	"gun_k17_service": AABB(Vector3(-0.0095, -0.095, -0.032), Vector3(0.019, 0.1095, 0.059)),
}

## By the path of the whole mesh: another set of models has other guns.
static var _cut: Dictionary[String, Array] = {}


static func mesh_of(model: Node3D) -> MeshInstance3D:
	if model is MeshInstance3D:
		return model as MeshInstance3D
	var found: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	return null if found.is_empty() else found[0] as MeshInstance3D


## [the gun without its magazine, the magazine]; [] when nothing is known about
## this gun or its model is all one piece. Made once for every kind of gun.
static func split(firearm_id: String, whole: Mesh) -> Array[Mesh]:
	var result: Array[Mesh] = []
	if not BOXES.has(firearm_id) or whole == null or whole.get_surface_count() != 1:
		return result
	if not _cut.has(whole.resource_path):
		var arrays: Array = whole.surface_get_arrays(0)
		var rows: Array[PackedInt32Array] = _sorted_triangles(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX], BOXES[firearm_id])
		_cut[whole.resource_path] = [] if rows[0].is_empty() or rows[1].is_empty() else [_mesh(_with(arrays, rows[0]), whole), _mesh(_compact(arrays, rows[1]), whole)]
	result.assign(_cut[whole.resource_path])
	return result


## The indices of [the rest, the pieces inside `box`]. A piece ends where no
## other triangle has a corner at the same place.
static func _sorted_triangles(places: PackedVector3Array, indices: PackedInt32Array, box: AABB) -> Array[PackedInt32Array]:
	var rest: PackedInt32Array = []
	var maybe: Array[PackedInt32Array] = []
	var outside: Dictionary[Vector3, bool] = {}
	for at: int in range(0, indices.size(), 3):
		var corners: PackedInt32Array = indices.slice(at, at + 3)
		if box.has_point(places[corners[0]]) and box.has_point(places[corners[1]]) and box.has_point(places[corners[2]]):
			maybe.append(corners)
			continue
		rest.append_array(corners)
		for corner: int in corners:
			outside[places[corner]] = true
	# What hangs on something outside is outside too, until nothing changes.
	var before: int = -1
	while before != maybe.size():
		before = maybe.size()
		var kept: Array[PackedInt32Array] = []
		for corners: PackedInt32Array in maybe:
			if outside.has(places[corners[0]]) or outside.has(places[corners[1]]) or outside.has(places[corners[2]]):
				rest.append_array(corners)
				for corner: int in corners:
					outside[places[corner]] = true
			else:
				kept.append(corners)
		maybe = kept
	var inside: PackedInt32Array = []
	for corners: PackedInt32Array in maybe:
		inside.append_array(corners)
	return [rest, inside]


static func _with(arrays: Array, indices: PackedInt32Array) -> Array:
	var result: Array = arrays.duplicate()
	result[Mesh.ARRAY_INDEX] = indices
	return result


## Only the corners that `indices` uses, so that the box of the mesh is right.
static func _compact(arrays: Array, indices: PackedInt32Array) -> Array:
	var number: Dictionary[int, int] = {}
	var renamed: PackedInt32Array = []
	for index: int in indices:
		if not number.has(index):
			number[index] = number.size()
		renamed.append(number[index])
	var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var result: Array = []
	result.resize(Mesh.ARRAY_MAX)
	for channel: int in Mesh.ARRAY_MAX:
		if arrays[channel] == null or channel == Mesh.ARRAY_INDEX:
			continue
		var each: int = arrays[channel].size() / count
		var picked: Variant = arrays[channel].slice(0, 0)
		for index: int in number:
			picked.append_array(arrays[channel].slice(index * each, (index + 1) * each))
		result[channel] = picked
	result[Mesh.ARRAY_INDEX] = renamed
	return result


static func _mesh(arrays: Array, whole: Mesh) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, whole.surface_get_material(0))
	return mesh
