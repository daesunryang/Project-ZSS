class_name StyleAModels
extends RefCounted
## Loads imported art lazily. Each static GLB has one mesh at its origin.

const DIRECTORY: String = "res://assets/models/style_a/"
const ITEM_DIRECTORY: String = "items/"

static var _meshes: Dictionary[String, Mesh] = {}
static var _actors: Dictionary[String, PackedScene] = {}
static var _actor_lod_distance_m: float = 0.0


static func actor_scene_for(asset: String) -> PackedScene:
	if not _actors.has(asset):
		_actors[asset] = _load_scene(asset)
	return _actors[asset]


## Read display tuning once for the shared actor assets.
static func actor_lod_distance_m() -> float:
	if _actor_lod_distance_m <= 0.0:
		var distance_m: float = ClientPresentationSettings.load_or_default().actor_lod_distance_m
		if not is_finite(distance_m) or distance_m <= 0.0:
			distance_m = ClientPresentationSettings.new().actor_lod_distance_m
		_actor_lod_distance_m = distance_m
	return _actor_lod_distance_m


static func _load_scene(asset: String) -> PackedScene:
	var path: String = DIRECTORY + asset + ".glb"
	return load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null


## Gets the model key for an exact item definition when a usable mesh is imported.
static func item_asset_for(definition_id: String) -> String:
	if not definition_id.is_valid_identifier():
		return ""
	var asset: String = ITEM_DIRECTORY + definition_id
	return asset if mesh_for(asset) != null else ""


static func mesh_for(asset: String) -> Mesh:
	if _meshes.has(asset):
		return _meshes[asset]
	var scene: PackedScene = _load_scene(asset)
	var mesh: Mesh = null
	if scene != null:
		var root: Node = scene.instantiate()
		var parts: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			parts.push_front(root)
		if parts.size() == 1:
			var candidate: Mesh = (parts[0] as MeshInstance3D).mesh
			if candidate != null and candidate.get_surface_count() == 1:
				var material: StandardMaterial3D = candidate.surface_get_material(0) as StandardMaterial3D
				if material != null:
					material.vertex_color_use_as_albedo = true
					mesh = candidate
		root.free()
	_meshes[asset] = mesh
	return mesh


## The box fallback has a centre origin. Imported assets stand on their origin.
static func body_transform(mesh: Mesh, at: Vector3, yaw: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), at - Vector3.UP * mesh.get_aabb().position.y)


static func make_batch(mesh: Mesh, poses: Array[Transform3D], tints: PackedColorArray = PackedColorArray()) -> MultiMesh:
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.use_colors = not tints.is_empty()
	batch.instance_count = poses.size()
	for index: int in range(poses.size()):
		batch.set_instance_transform(index, poses[index])
		if batch.use_colors:
			batch.set_instance_color(index, tints[index])
	return batch
