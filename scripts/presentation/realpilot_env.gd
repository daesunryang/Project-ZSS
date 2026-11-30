class_name RealPilotEnv
extends RefCounted
## Step 2 environment pilot (branch art-real-env): the Style A building, yard
## and tree pieces redone with CC0 photo textures. Presentation only.
##
## A pilot GLB has the same name, pivot and bounds as its Style A piece and
## one to three surfaces whose material names are "rp_<key>". The textures are
## not in the GLB: each key maps to one shared material built here, so every
## piece of a kind shares its texture.

enum Mapping { UV = 0, BOX = 1, TRIPLANAR = 2, WORLD = 3 }

const DIRECTORY: String = "res://assets/models/realpilot/env/"
const TEXTURE_DIRECTORY: String = DIRECTORY + "textures/"
const MATERIAL_PREFIX: String = "rp_"
const MAX_SURFACES: int = 3
const SHADER: Shader = preload("res://assets/shaders/realpilot_env.gdshader")
const SHADER_DOUBLE: Shader = preload("res://assets/shaders/realpilot_env_double.gdshader")
const SHADER_CUTOUT: Shader = preload("res://assets/shaders/realpilot_env_cutout.gdshader")
const KEY_MAPPING: String = "mapping"
const KEY_METRES: String = "metres"
const KEY_ROUGHNESS: String = "roughness"
const KEY_METALLIC: String = "metallic"
const KEY_TINT: String = "tint"
const KEY_CUTOUT: String = "cutout"
const KEY_MACRO: String = "macro"
const KEY_NORMAL: String = "normal"
const DEFAULT_ROUGHNESS: float = 0.9
const GLASS_COLOR: Color = Color(0.20, 0.27, 0.31)
const GLASS_ROUGHNESS: float = 0.18
const GLASS_METALLIC: float = 0.35
const PLASTIC_ROUGHNESS: float = 0.55
## Ground kinds drawn by TerrainVisuals and WorldMapVisuals.
const GROUND_BASE: String = "grass"
const GROUND_FOREST: String = "forest_floor"
const GROUND_FIELD: String = "grass"
const GROUND_TOWN: String = "grass"
const TOWN_TINT: Color = Color(0.92, 0.90, 0.84)
const GROUND_ROAD: String = "asphalt"
const GROUND_PAVEMENT: String = "sidewalk"
const GROUND_GRAVEL: String = "gravel"
const GROUND_BRIDGE: String = "planks"
## Tint by ProceduralCellTerrain.Ground (2 = field, 3 = town).
const GROUND_TINTS: Dictionary[int, Color] = {2: Color(1.08, 1.02, 0.80), 3: TOWN_TINT}
const GROUND_MACRO: float = 0.3

## Textured keys. "metres" is the ground covered by one texture repeat.
const MATERIALS: Dictionary[String, Dictionary] = {
	"siding": {KEY_TINT: Color(1.5, 1.45, 1.32), KEY_METRES: 2.0, KEY_NORMAL: true},
	"brick": {KEY_TINT: Color(1.3, 1.2, 1.15), KEY_METRES: 2.0, KEY_NORMAL: true},
	"panel": {KEY_TINT: Color(1.2, 1.2, 1.18), KEY_METRES: 3.0, KEY_NORMAL: true},
	"logs": {KEY_TINT: Color(1.45, 1.35, 1.2), KEY_METRES: 2.0, KEY_NORMAL: true},
	"metal_siding": {KEY_TINT: Color(1.25, 1.25, 1.22), KEY_METRES: 2.0, KEY_ROUGHNESS: 0.7, KEY_NORMAL: true},
	"corrugated": {KEY_TINT: Color(1.25, 1.2, 1.15), KEY_METRES: 2.0, KEY_ROUGHNESS: 0.65, KEY_METALLIC: 0.3, KEY_NORMAL: true},
	"plaster": {KEY_TINT: Color(1.3, 1.28, 1.2), KEY_METRES: 2.5, KEY_NORMAL: true},
	"trim": {KEY_TINT: Color(1.45, 1.4, 1.28), KEY_METRES: 1.0, KEY_ROUGHNESS: 0.75},
	"door": {KEY_TINT: Color(1.2, 1.15, 1.1), KEY_MAPPING: Mapping.UV, KEY_ROUGHNESS: 0.7},
	"roof_tile": {KEY_TINT: Color(1.4, 1.25, 1.15), KEY_METRES: 2.0, KEY_ROUGHNESS: 0.8, KEY_NORMAL: true},
	"roof_slate": {KEY_TINT: Color(1.3, 1.32, 1.38), KEY_METRES: 2.0, KEY_ROUGHNESS: 0.7, KEY_NORMAL: true},
	"roof_tar": {KEY_TINT: Color(1.5, 1.5, 1.5), KEY_METRES: 3.0, KEY_NORMAL: true},
	"floor_wood": {KEY_TINT: Color(1.6, 1.5, 1.35), KEY_METRES: 2.0, KEY_ROUGHNESS: 0.7, KEY_NORMAL: true},
	"floor_tile": {KEY_TINT: Color(1.25, 1.25, 1.22), KEY_METRES: 2.0, KEY_ROUGHNESS: 0.5, KEY_NORMAL: true},
	"concrete": {KEY_TINT: Color(1.3, 1.3, 1.28), KEY_METRES: 3.0, KEY_NORMAL: true},
	"grass": {KEY_TINT: Color(1.0, 1.0, 0.9), KEY_METRES: 4.0, KEY_ROUGHNESS: 1.0, KEY_NORMAL: true},
	"forest_floor": {KEY_TINT: Color(1.2, 1.2, 1.1), KEY_METRES: 4.0, KEY_ROUGHNESS: 1.0, KEY_NORMAL: true},
	"dirt": {KEY_TINT: Color(1.1, 1.1, 1.05), KEY_METRES: 3.0, KEY_ROUGHNESS: 1.0, KEY_NORMAL: true},
	"asphalt": {KEY_TINT: Color(1.25, 1.25, 1.3), KEY_METRES: 4.0, KEY_ROUGHNESS: 0.85, KEY_NORMAL: true},
	"sidewalk": {KEY_TINT: Color(1.1, 1.1, 1.1), KEY_METRES: 2.0, KEY_NORMAL: true},
	"gravel": {KEY_TINT: Color(1.15, 1.15, 1.12), KEY_METRES: 2.0, KEY_ROUGHNESS: 1.0, KEY_NORMAL: true},
	"bark": {KEY_TINT: Color(1.4, 1.35, 1.25), KEY_MAPPING: Mapping.UV, KEY_ROUGHNESS: 1.0},
	"leaves": {KEY_TINT: Color(1.15, 1.2, 1.0), KEY_MAPPING: Mapping.UV, KEY_CUTOUT: true, KEY_ROUGHNESS: 0.8},
	"needles": {KEY_TINT: Color(1.3, 1.4, 1.2), KEY_MAPPING: Mapping.UV, KEY_CUTOUT: true, KEY_ROUGHNESS: 0.8},
	"rock": {KEY_TINT: Color(1.3, 1.3, 1.3), KEY_MAPPING: Mapping.TRIPLANAR, KEY_METRES: 2.0, KEY_ROUGHNESS: 1.0},
	"planks": {KEY_TINT: Color(1.5, 1.4, 1.28), KEY_METRES: 1.5, KEY_NORMAL: true},
	"chain_link": {KEY_TINT: Color(1.2, 1.2, 1.2), KEY_MAPPING: Mapping.UV, KEY_CUTOUT: true, KEY_ROUGHNESS: 0.5, KEY_METALLIC: 0.6},
	"rust_metal": {KEY_TINT: Color(1.35, 1.3, 1.25), KEY_METRES: 1.0, KEY_ROUGHNESS: 0.6, KEY_METALLIC: 0.4},
}
## Keys without a texture: constant colour times the vertex colour.
const PLAIN_KEYS: PackedStringArray = ["glass", "plastic"]

## Normal maps cost GPU time on every textured pixel. Off unless measured worth it.
static var use_normal_maps: bool = false

static var _materials: Dictionary[String, Material] = {}
static var _ground: Dictionary[String, Material] = {}


static func has_key(key: String) -> bool:
	return MATERIALS.has(key) or PLAIN_KEYS.has(key)


## Path of a key's albedo, "" when the file is not there.
static func albedo_path(key: String) -> String:
	for extension: String in ["jpg", "png"]:
		var path: String = "%s%s_albedo.%s" % [TEXTURE_DIRECTORY, key, extension]
		if ResourceLoader.exists(path, "Texture2D"):
			return path
	return ""


## The pilot mesh for a Style A asset key ("buildings/house_siding"), with its
## shared materials set. Null when the pilot has no such piece or it breaks the rules.
static func mesh_for(asset: String) -> Mesh:
	var path: String = DIRECTORY + asset + ".glb"
	if not ResourceLoader.exists(path, "PackedScene"):
		return null
	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		return null
	var root: Node = scene.instantiate()
	var parts: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		parts.push_front(root)
	var mesh: Mesh = (parts[0] as MeshInstance3D).mesh if parts.size() == 1 else null
	root.free()
	if mesh == null or mesh.get_surface_count() < 1 or mesh.get_surface_count() > MAX_SURFACES:
		push_warning("[realpilot_env] %s: needs one mesh with 1 to %d surfaces" % [asset, MAX_SURFACES])
		return null
	var materials: Array[Material] = []
	for surface: int in range(mesh.get_surface_count()):
		var source: Material = mesh.surface_get_material(surface)
		var key: String = material_key(source)
		var material: Material = material_for(key)
		if material == null:
			push_warning("[realpilot_env] %s: surface %d has no pilot material (%s)" % [
				asset, surface, source.resource_name if source != null else "none"])
			return null
		materials.append(material)
	for surface: int in range(materials.size()):
		mesh.surface_set_material(surface, materials[surface])
	return mesh


## "rp_brick" -> "brick". Also reads the key back from a material made here.
static func material_key(material: Material) -> String:
	if material == null:
		return ""
	var name: String = material.resource_name
	return name.trim_prefix(MATERIAL_PREFIX) if name.begins_with(MATERIAL_PREFIX) else ""


## The one shared material of a key, null for an unknown key or a missing texture.
static func material_for(key: String) -> Material:
	if _materials.has(key):
		return _materials[key]
	var material: Material = null
	if PLAIN_KEYS.has(key):
		material = _plain_material(key)
	elif MATERIALS.has(key):
		material = _textured_material(key, int(MATERIALS[key].get(KEY_MAPPING, Mapping.BOX)), Color.WHITE, 0.0)
	if material != null:
		material.resource_name = MATERIAL_PREFIX + key
	_materials[key] = material
	return material


## Flat ground rectangles have no UVs: the texture is laid out in world metres.
static func ground_material(key: String, tint: Color = Color.WHITE) -> Material:
	var cache_key: String = "%s|%s" % [key, tint.to_html(false)]
	if not _ground.has(cache_key):
		var material: ShaderMaterial = _textured_material(key, Mapping.WORLD, tint, GROUND_MACRO)
		if material != null:
			material.shader = SHADER_DOUBLE
			material.resource_name = MATERIAL_PREFIX + "ground_" + key
		_ground[cache_key] = material
	return _ground[cache_key]


## Tools switch normal maps to measure them; materials are rebuilt on next use.
static func set_normal_maps(enabled: bool) -> void:
	use_normal_maps = enabled
	_materials.clear()
	_ground.clear()


static func _textured_material(key: String, mapping: int, tint: Color, macro: float) -> ShaderMaterial:
	if not MATERIALS.has(key):
		return null
	var path: String = albedo_path(key)
	if path.is_empty():
		return null
	var spec: Dictionary = MATERIALS[key]
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER_CUTOUT if bool(spec.get(KEY_CUTOUT, false)) else SHADER
	material.set_shader_parameter(&"albedo_tex", load(path) as Texture2D)
	material.set_shader_parameter(&"mapping", mapping)
	var metres: float = float(spec.get(KEY_METRES, 1.0))
	material.set_shader_parameter(&"metres_per_repeat", Vector2(metres, metres))
	material.set_shader_parameter(&"surface_roughness", float(spec.get(KEY_ROUGHNESS, DEFAULT_ROUGHNESS)))
	material.set_shader_parameter(&"surface_metallic", float(spec.get(KEY_METALLIC, 0.0)))
	material.set_shader_parameter(&"tint", (spec.get(KEY_TINT, Color.WHITE) as Color) * tint)
	material.set_shader_parameter(&"macro_variation", macro)
	var normal_path: String = "%s%s_normal.jpg" % [TEXTURE_DIRECTORY, key]
	if use_normal_maps and bool(spec.get(KEY_NORMAL, false)) and ResourceLoader.exists(normal_path, "Texture2D"):
		material.set_shader_parameter(&"normal_tex", load(normal_path) as Texture2D)
		material.set_shader_parameter(&"use_normal", true)
	return material


static func _plain_material(key: String) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	if key == "glass":
		material.albedo_color = GLASS_COLOR
		material.roughness = GLASS_ROUGHNESS
		material.metallic = GLASS_METALLIC
	else:
		material.roughness = PLASTIC_ROUGHNESS
	return material
