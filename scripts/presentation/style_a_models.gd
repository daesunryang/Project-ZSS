class_name StyleAModels
extends RefCounted
## Loads imported art lazily. Each static GLB has one mesh at its origin.

const DIRECTORY: String = "res://assets/models/style_a/"
const ITEM_DIRECTORY: String = "items/"
## Both realpilot roles share a single modular rig and scene cache.
const PILOT_DIRECTORY: String = "res://assets/models/realpilot/"
const MODULAR_PERSON: String = "person_modular"
const MODULAR_ZOMBIE: String = "person_modular_zombie"
## CC0 photo-textured pieces, one GLB each with its own 1K textures (2026-12-12).
const CC0_DIRECTORY: String = "res://assets/models/realpilot/cc0/"
## Contact speeds in m/s. Original pilots measured on the source FBX,
## modular person on the baked GLB (notes/people-game-link.md).
const PILOT_STRIDE_MPS: Dictionary[String, Dictionary] = {
	"person": {&"walk": 0.93, &"run": 2.32, &"crawl": 0.24},
	MODULAR_PERSON: {&"walk": 0.92, &"run": 2.32, &"crawl": 0.22},
	MODULAR_ZOMBIE: {&"walk": 0.39, &"run": 2.37, &"crawl": 0.16},
	"zombie": {&"walk": 0.40, &"run": 2.54, &"crawl": 0.16},
}
## From this ground speed the pilot shows its run clip instead of a sped-up walk.
const PILOT_RUN_FROM_MPS: Dictionary[String, float] = {"person": 1.6, "zombie": 1.3}

static var _meshes: Dictionary[String, Mesh] = {}
static var _actors: Dictionary[String, PackedScene] = {}
static var _actor_lod_distance_m: float = 0.0
static var _actor_model_set: String = ""
static var _environment_model_set: String = ""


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


## The model set is read once. Unknown values fall back to Style A.
static func actor_model_set() -> String:
	if _actor_model_set.is_empty():
		use_actor_model_set(ClientPresentationSettings.load_or_default().actor_model_set)
	return _actor_model_set


## Development tools and tests switch the set without editing the settings file.
static func use_actor_model_set(model_set: String) -> void:
	var known: bool = ClientPresentationSettings.ACTOR_MODEL_SETS.has(model_set)
	_actor_model_set = model_set if known else ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A


## The environment set is read once. Unknown values fall back to Style A.
static func environment_model_set() -> String:
	if _environment_model_set.is_empty():
		use_environment_model_set(ClientPresentationSettings.load_or_default().environment_model_set)
	return _environment_model_set


## Development tools and tests switch the set without editing the settings file.
## Meshes loaded for the other set are forgotten.
static func use_environment_model_set(model_set: String) -> void:
	var known: bool = ClientPresentationSettings.ENVIRONMENT_MODEL_SETS.has(model_set)
	var wanted: String = model_set if known else ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A
	if wanted != _environment_model_set:
		_meshes.clear()
	_environment_model_set = wanted


static func environment_is_pilot() -> bool:
	return environment_model_set() == ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT


## The pilot has exactly "person" and "zombie". Null when the set is Style A or the file is missing.
static func pilot_actor_scene_for(asset: String) -> PackedScene:
	if actor_model_set() != ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT:
		return null
	var model: String = "people/" + MODULAR_PERSON if asset in ["person", "zombie"] else asset
	var key: String = "pilot/" + model
	if not _actors.has(key):
		var path: String = PILOT_DIRECTORY + model + ".glb"
		_actors[key] = load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	return _actors[key]


static func pilot_stride_mps(asset: String) -> Dictionary[StringName, float]:
	var strides: Dictionary[StringName, float] = {}
	var measured: Dictionary = PILOT_STRIDE_MPS.get(asset, {})
	for clip: StringName in measured:
		strides[clip] = float(measured[clip])
	return strides


static func pilot_run_from_mps(asset: String) -> float:
	return PILOT_RUN_FROM_MPS.get(asset, INF)


static func _load_scene(asset: String) -> PackedScene:
	var path: String = DIRECTORY + asset + ".glb"
	return load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null


## Gets the model key for an exact item definition when a usable mesh is imported.
static func item_asset_for(definition_id: String) -> String:
	if not definition_id.is_valid_identifier():
		return ""
	var asset: String = ITEM_DIRECTORY + definition_id
	return asset if mesh_for(asset) != null else ""


## The photo-textured CC0 piece of `asset` (it carries its own textures, same
## key, pivot and sockets rule as Style A). Null unless the environment set is
## the pilot and the file exists.
static func cc0_scene_for(asset: String) -> PackedScene:
	if not environment_is_pilot():
		return null
	var key: String = "cc0/" + asset
	if not _actors.has(key):
		var path: String = CC0_DIRECTORY + asset + ".glb"
		_actors[key] = load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	return _actors[key]


## CC0 piece first, then the shared-layer pilot piece, then Style A.
static func mesh_for(asset: String) -> Mesh:
	if _meshes.has(asset):
		return _meshes[asset]
	var mesh: Mesh = _single_mesh(cc0_scene_for(asset), false)
	if mesh == null and environment_is_pilot():
		mesh = RealPilotEnv.mesh_for(asset)
	if mesh == null:
		mesh = _single_mesh(_load_scene(asset), true)
	_meshes[asset] = mesh
	return mesh


## The one single-surface mesh of `scene`, or null. Style A colours live in the
## vertex colours; CC0 pieces keep their textured material as it is.
static func _single_mesh(scene: PackedScene, vertex_colour_albedo: bool) -> Mesh:
	if scene == null:
		return null
	var mesh: Mesh = null
	var root: Node = scene.instantiate()
	var parts: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		parts.push_front(root)
	if parts.size() == 1:
		var candidate: Mesh = (parts[0] as MeshInstance3D).mesh
		if candidate != null and candidate.get_surface_count() == 1:
			var material: StandardMaterial3D = candidate.surface_get_material(0) as StandardMaterial3D
			if material != null:
				if vertex_colour_albedo:
					material.vertex_color_use_as_albedo = true
				mesh = candidate
	root.free()
	return mesh


## The box fallback has a centre origin. Imported assets stand on their origin.
static func body_transform(mesh: Mesh, at: Vector3, yaw: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), at - Vector3.UP * mesh.get_aabb().position.y)


## `customs` (optional, one a pose): INSTANCE_CUSTOM of each instance.
static func make_batch(mesh: Mesh, poses: Array[Transform3D], tints: PackedColorArray = PackedColorArray(), customs: PackedColorArray = PackedColorArray()) -> MultiMesh:
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.use_colors = not tints.is_empty()
	batch.use_custom_data = not customs.is_empty()
	batch.instance_count = poses.size()
	for index: int in range(poses.size()):
		batch.set_instance_transform(index, poses[index])
		if batch.use_colors:
			batch.set_instance_color(index, tints[index])
		if batch.use_custom_data:
			batch.set_instance_custom_data(index, customs[index])
	return batch
