class_name FarZombieLook
extends RefCounted
## The one light mesh of a far generic zombie (docs/09 §14.24): every part of
## one sex, of which the shader shows the worn ones. All share one material;
## what differs is per instance.

const SCENE_PATH: String = StyleAModels.PILOT_DIRECTORY + "people/person_modular_far.glb"
const LAYERS_PATH: String = StyleAModels.PILOT_DIRECTORY + "people/person_modular_far_layers.png"
const SHADER_PATH: String = "res://assets/shaders/far_zombie.gdshader"
## The order is the part index in the mesh (tools/blender/build_far_people.py).
## Parts of the near model that are not here are too small to see.
const PARTS: PackedStringArray = [
	"body_ankle", "body_collar", "body_foot", "body_forearm", "body_shin", "body_thigh", "body_torso", "body_waist",
	"body_head", "body_headaged", "top_jacket", "top_hoodie", "top_tee", "bottom_pants", "bottom_shorts",
	"shoes_boots", "shoes_sneakers", "hair_short", "hair_buzz", "hair_long", "hair_crop", "hair_parted", "hair_afro",
	"beard_full", "beard_mustache", "beard_goatee",
]
const SHOWN_PARTS: StringName = &"shown_parts"
const PATTERN: StringName = &"pattern"
const FLASH: StringName = &"flash_color"
## Material key of a near surface (ModularPersonLook.material_key) -> the colour
## it gives the far mesh.
const COLORS: Dictionary[String, StringName] = {
	"skin": &"skin_color", "skin_aged": &"skin_color", "jacket": &"top_color", "pants": &"bottom_color",
	"hair": &"hair_color", "beard": &"beard_color", "shoes": &"plain_color", "eye": &"plain_color",
}

static var _loaded: bool = false
static var _scene: PackedScene
static var _material: ShaderMaterial


## The mesh `mesh_name` ("far__m", "far__f") for a skeleton of the near model.
## Null when the far model is missing or broken: then the near one stays.
static func create(mesh_name: String) -> MeshInstance3D:
	if not _loaded:
		_load()
	if _scene == null:
		return null
	var model: Node = _scene.instantiate()
	var far := model.find_child(mesh_name, true, false) as MeshInstance3D
	if far != null:
		far.owner = null
		far.get_parent().remove_child(far)
		far.material_override = _material
	model.free()
	return far


static func _load() -> void:
	_loaded = true
	for path: String in [SCENE_PATH, LAYERS_PATH, SHADER_PATH]:
		if not ResourceLoader.exists(path):
			return
	var layers := load(LAYERS_PATH) as TextureLayered
	var shader := load(SHADER_PATH) as Shader
	if layers == null or shader == null:
		return
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter(&"layers", layers)
	_scene = load(SCENE_PATH) as PackedScene


## One bit for each worn part, without the sex suffix of its name.
static func mask_for(parts: Array[MeshInstance3D]) -> int:
	var mask: int = 0
	for part: MeshInstance3D in parts:
		var index: int = PARTS.find(str(part.name).get_slice("__", 0))
		if index >= 0:
			mask |= 1 << index
	return mask
