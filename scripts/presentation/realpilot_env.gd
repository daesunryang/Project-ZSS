class_name RealPilotEnv
extends RefCounted
## Step 2 environment pilot (branch art-real-env): the Style A building, yard
## and tree pieces redone with CC0 photo textures. Presentation only.
##
## A pilot GLB has the same name, pivot and bounds as its Style A piece. Its
## textures are not in the GLB: every opaque surface of every piece is drawn
## by ONE shared material whose textures are the layers of one array, and
## each vertex carries its layer in the vertex colour alpha (layer / 255).
## Leaf cards and chain link use a second, alpha-scissor material the same
## way. The layer order is assets/models/realpilot/env/layers.json, shared
## with the Blender generators.

const DIRECTORY: String = "res://assets/models/realpilot/env/"
const TEXTURE_DIRECTORY: String = DIRECTORY + "textures/"
const LAYERS_PATH: String = DIRECTORY + "layers.json"
const MATERIAL_OPAQUE: String = "rp_opaque"
const MATERIAL_CUTOUT: String = "rp_cutout"
const MAX_SURFACES: int = 2
const MAX_LAYERS: int = 56
const SHADER: Shader = preload("res://assets/shaders/realpilot_env.gdshader")
const SHADER_CUTOUT: Shader = preload("res://assets/shaders/realpilot_env_cutout.gdshader")
## The merged details of the buildings of one cell of the Busan map (BusanKit).
const SHADER_PARTS: Shader = preload("res://assets/shaders/realpilot_env_parts.gdshader")
## What the local player sees (docs/11 §2.22): a wall piece of the building
## grid (cut away, a window opened where INSTANCE_CUSTOM.r is 1), and doors
## and cladding (cut away).
const SHADER_WALL: Shader = preload("res://assets/shaders/realpilot_env_wall.gdshader")
const SHADER_CUT: Shader = preload("res://assets/shaders/realpilot_env_cut.gdshader")
## The details of the cells of the building the local player stands in:
## SHADER_PARTS, two-sided with a dark top where the cutaway cuts a piece.
const SHADER_PARTS_CAP: Shader = preload("res://assets/shaders/realpilot_env_parts_cap.gdshader")
const PARAM_LAYERS: StringName = &"layers_tex"
const PARAM_SURFACE: StringName = &"layer_surface"
const PARAM_TINT: StringName = &"layer_tint"
const PARAM_MEAN: StringName = &"layer_mean"
## UV2.y of a vertex of a building in a merged mesh (UV2.x: its number), see the shader.
const FLAG_PART: float = 0.75
const SPECIAL_GLASS: String = "glass"
const SPECIAL_PLAIN: String = "plain"
const TINT_FLAG_ROTATED: float = 1.0
const TINT_FLAG_GLASS: float = 2.0
const TINT_FLAG_PLAIN: float = 3.0
const MISSING_FILL: Color = Color(0.5, 0.5, 0.5)
const LAYER_STEP: float = 1.0 / 255.0
## UV2.y of a vertex laid out in world XZ (flat ground), see the shader.
const FLAG_WORLD: float = 0.25
## Variant suffix: the same mesh with some layers swapped (Korean materials).
const VARIANT_SEPARATOR: String = "~"
const VARIANTS: Dictionary[String, Dictionary] = {
	"tile": {"brick": "ext_tile_s"},
	"red": {"brick": "brick_red"},
	"brown": {"brick": "tile_brown"},
	"stripe": {"brick": "tile_stripe"},
	"olive": {"brick": "tile_olive"},
	"stucco": {"brick": "dryvit"},
	"conc": {"panel": "conc_wall"},
	"dryvit": {"panel": "dryvit"},
	"green": {"roof_tar": "roof_green"},
}
## Pilot-only pieces with no Style A piece of the same name (corner posts and
## the cladding above a door). Style A simply has no such piece and skips them.
const EXTRA_SUFFIXES: PackedStringArray = ["_corner", "_door"]
## Ground kinds drawn by TerrainVisuals and WorldMapVisuals.
const GROUND_BASE: String = "grass"
const GROUND_FOREST: String = "forest_floor"
const GROUND_FIELD: String = "grass"
const GROUND_TOWN: String = "grass"
const GROUND_ROAD: String = "asphalt"
const GROUND_PAVEMENT: String = "sidewalk"
const GROUND_GRAVEL: String = "gravel"
const GROUND_BRIDGE: String = "planks"
const TOWN_TINT: Color = Color(0.83, 0.79, 0.68)
## Tint by ProceduralCellTerrain.Ground (2 = field, 3 = town).
const GROUND_TINTS: Dictionary[int, Color] = {2: Color(1.18, 1.04, 0.61), 3: TOWN_TINT}

static var _loaded: bool = false
static var _opaque_index: Dictionary[String, int] = {}
static var _cutout_index: Dictionary[String, int] = {}
static var _opaque: ShaderMaterial = null
static var _cutout: ShaderMaterial = null
static var _parts: ShaderMaterial = null
static var _wall: ShaderMaterial = null
static var _cut: ShaderMaterial = null
static var _parts_cap: ShaderMaterial = null
## Meshes without their panes of glass (without_glass), by the id of the mesh they were made of.
static var _glassless: Dictionary[int, Mesh] = {}
## Mean colour of every opaque layer as it is drawn (linear, texture times tint).
static var _means: Array[Color] = []
static var _variants: Dictionary[String, Mesh] = {}
## The layers whose texture file was found.
static var _textured: Dictionary[String, bool] = {}


## Layer of an opaque key ("brick"), -1 when unknown.
static func layer_of(key: String) -> int:
	_load_layers()
	return _opaque_index.get(key, -1)


static func cutout_layer_of(key: String) -> int:
	_load_layers()
	return _cutout_index.get(key, -1)


static func has_key(key: String) -> bool:
	return layer_of(key) >= 0 or cutout_layer_of(key) >= 0


static func layer_count() -> int:
	_load_layers()
	return _opaque_index.size() + _cutout_index.size()


## The one material of every opaque pilot surface (also the ground).
static func opaque_material() -> ShaderMaterial:
	_load_layers()
	return _opaque


static func cutout_material() -> ShaderMaterial:
	_load_layers()
	return _cutout


## The opaque material with the per-building switches of a merged cell mesh
## (the same texture array; instance parameters part_hide and part_cut).
static func parts_material() -> ShaderMaterial:
	_load_layers()
	if _parts == null and _opaque != null:
		_parts = ShaderMaterial.new()
		_parts.shader = SHADER_PARTS
		_parts.resource_name = "rp_parts"
		for parameter: StringName in [PARAM_LAYERS, PARAM_SURFACE, PARAM_TINT, PARAM_MEAN]:
			_parts.set_shader_parameter(parameter, _opaque.get_shader_parameter(parameter))
	return _parts


## parts_material() for the cells the building the local player stands in
## touches (docs/11 §2.22, BusanTerrainVisuals.set_cut_area): the dark top
## where the cutaway cuts a piece. Its focus and cut-out radius are set with
## those of parts_material().
static func parts_cap_material() -> ShaderMaterial:
	_load_layers()
	if _parts_cap == null and _opaque != null:
		_parts_cap = _like_opaque(SHADER_PARTS_CAP, "rp_parts_cap")
	return _parts_cap


## The opaque material for the wall pieces of the building grid while what
## the local player sees is on (docs/11 §2.22): the same texture array; the
## cutaway cuts them, and INSTANCE_CUSTOM.r 1 opens a window in one.
static func wall_material() -> ShaderMaterial:
	_load_layers()
	if _wall == null and _opaque != null:
		_wall = _like_opaque(SHADER_WALL, "rp_wall")
	return _wall


## The opaque material for doors and cladding while what the local player
## sees is on (docs/11 §2.22): the same texture array; the cutaway cuts them.
static func cut_material() -> ShaderMaterial:
	_load_layers()
	if _cut == null and _opaque != null:
		_cut = _like_opaque(SHADER_CUT, "rp_cut")
	return _cut


## `material` for a mesh drawn with the opaque material only (null otherwise):
## the override that makes a batch of it the same with another shader.
static func override_for(mesh: Mesh, material: ShaderMaterial) -> ShaderMaterial:
	_load_layers()
	if mesh == null or material == null or mesh.get_surface_count() == 0:
		return null
	for surface: int in range(mesh.get_surface_count()):
		if mesh.surface_get_material(surface) != _opaque:
			return null
	return material


static func _like_opaque(shader: Shader, resource_name: String) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	material.resource_name = resource_name
	for parameter: StringName in [PARAM_LAYERS, PARAM_SURFACE, PARAM_TINT, PARAM_MEAN]:
		material.set_shader_parameter(parameter, _opaque.get_shader_parameter(parameter))
	return material


## `mesh` without the triangles of its glass layers, `mesh` itself when it has
## none: the cladding of a ground floor with a window, whose glass the wall
## piece behind it draws as glass one looks through (docs/11 §2.22).
static func without_glass(mesh: Mesh) -> Mesh:
	_load_layers()
	if mesh == null or _opaque == null:
		return mesh
	var id: int = mesh.get_instance_id()
	if _glassless.has(id):
		return _glassless[id]
	var tints: Array = _opaque.get_shader_parameter(PARAM_TINT)
	var clear: ArrayMesh = ArrayMesh.new()
	var changed: bool = false
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var material: Material = mesh.surface_get_material(surface)
		if material == _opaque and arrays[Mesh.ARRAY_COLOR] != null and arrays[Mesh.ARRAY_INDEX] != null:
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var kept: PackedInt32Array = PackedInt32Array()
			for corner: int in range(0, indices.size() - 2, 3):
				var layer: int = roundi(colors[indices[corner]].a * 255.0)
				if layer >= 0 and layer < tints.size() and is_equal_approx((tints[layer] as Vector4).w, TINT_FLAG_GLASS):
					changed = true
				else:
					kept.append(indices[corner])
					kept.append(indices[corner + 1])
					kept.append(indices[corner + 2])
			if kept.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = kept
		clear.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		clear.surface_set_material(clear.get_surface_count() - 1, material)
	_glassless[id] = clear if changed else mesh
	return _glassless[id]


## The mean colour an opaque layer is drawn with (linear), grey when unknown.
static func mean_color(key: String) -> Color:
	var layer: int = layer_of(key)
	return _means[layer] if layer >= 0 and layer < _means.size() else MISSING_FILL


## Vertex colour alpha of an opaque key.
static func layer_alpha(key: String) -> float:
	return float(maxi(layer_of(key), 0)) * LAYER_STEP


## Vertex colour of flat ground: the tint, with the layer in alpha.
static func ground_color(key: String, tint: Color = Color.WHITE) -> Color:
	return Color(tint.r, tint.g, tint.b, float(maxi(layer_of(key), 0)) * LAYER_STEP)


static func is_extra_piece(asset: String) -> bool:
	# "house_siding_corner" belongs to "house_siding"; "dev_door" is a piece of its own.
	for suffix: String in EXTRA_SUFFIXES:
		if asset.ends_with(suffix) and ResourceLoader.exists(DIRECTORY + asset.trim_suffix(suffix) + ".glb", "PackedScene"):
			return true
	return false


## The pilot mesh for a Style A asset key ("buildings/house_siding"), with the
## shared materials set. "name~variant" is the same mesh with layers swapped.
## Null when the pilot has no such piece or it breaks the rules.
static func mesh_for(asset: String) -> Mesh:
	if asset.contains(VARIANT_SEPARATOR):
		if not _variants.has(asset):
			_variants[asset] = _variant_mesh(asset.get_slice(VARIANT_SEPARATOR, 0), asset.get_slice(VARIANT_SEPARATOR, 1))
		return _variants[asset]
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
		var name: String = source.resource_name if source != null else ""
		var material: Material = opaque_material() if name == MATERIAL_OPAQUE else (cutout_material() if name == MATERIAL_CUTOUT else null)
		if material == null:
			push_warning("[realpilot_env] %s: surface %d is not a pilot surface (%s)" % [asset, surface, name])
			return null
		materials.append(material)
	for surface: int in range(materials.size()):
		mesh.surface_set_material(surface, materials[surface])
	return mesh


static func _variant_mesh(asset: String, variant: String) -> Mesh:
	var base: Mesh = mesh_for(asset)
	if base == null or not VARIANTS.has(variant):
		return null
	var swaps: Dictionary[int, int] = {}
	for from: String in VARIANTS[variant]:
		var to: String = VARIANTS[variant][from]
		if layer_of(from) >= 0 and layer_of(to) >= 0 and _textured.has(to):
			swaps[layer_of(from)] = layer_of(to)
	if swaps.is_empty():
		return null
	var changed: bool = false
	var mesh: ArrayMesh = ArrayMesh.new()
	for surface: int in range(base.get_surface_count()):
		var arrays: Array = base.surface_get_arrays(surface)
		var material: Material = base.surface_get_material(surface)
		if material == opaque_material() and arrays[Mesh.ARRAY_COLOR] != null:
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for index: int in range(colors.size()):
				var layer: int = roundi(colors[index].a * 255.0)
				if swaps.has(layer):
					colors[index].a = float(swaps[layer]) * LAYER_STEP
					changed = true
			arrays[Mesh.ARRAY_COLOR] = colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surface, material)
	return mesh if changed else null


static func _texture_path(texture: String) -> String:
	for extension: String in ["jpg", "png"]:
		var path: String = "%s%s_albedo.%s" % [TEXTURE_DIRECTORY, texture, extension]
		if ResourceLoader.exists(path, "Texture2D"):
			return path
	return ""


static func _load_layers() -> void:
	if _loaded:
		return
	_loaded = true
	var document: JSON = load(LAYERS_PATH) as JSON
	if document == null or not (document.data is Dictionary):
		push_error("[realpilot_env] layer table could not be read: " + LAYERS_PATH)
		return
	var table: Dictionary = document.data
	var size: int = int(table.get("size", 512))
	_opaque = _make_material(SHADER, table.get("opaque", []), size, _opaque_index, MATERIAL_OPAQUE, _means)
	_cutout = _make_material(SHADER_CUTOUT, table.get("cutout", []), size, _cutout_index, MATERIAL_CUTOUT, [])


static func _make_material(shader: Shader, rows: Array, size: int, index: Dictionary[String, int], name: String, means: Array[Color]) -> ShaderMaterial:
	var greens: PackedFloat32Array = []
	var surfaces: PackedVector4Array = []
	var tints: PackedVector4Array = []
	var images: Array[Image] = []
	for row: Dictionary in rows:
		if images.size() >= MAX_LAYERS:
			push_error("[realpilot_env] more than %d layers" % MAX_LAYERS)
			break
		var key: String = row["key"]
		index[key] = images.size()
		var special: String = row.get("special", "")
		var tint: Array = row.get("tint", [1.0, 1.0, 1.0])
		var flag: float = 0.0
		if special == SPECIAL_GLASS:
			flag = TINT_FLAG_GLASS
		elif special == SPECIAL_PLAIN:
			flag = TINT_FLAG_PLAIN
		elif bool(row.get("rotate", false)):
			flag = TINT_FLAG_ROTATED
		surfaces.append(Vector4(float(row.get("metres", 2.0)), 1.0 if row.get("mapping", "box") == "box" else 0.0,
			float(row.get("roughness", 0.9)), float(row.get("metallic", 0.0))))
		tints.append(Vector4(float(tint[0]), float(tint[1]), float(tint[2]), flag))
		images.append(_layer_image(str(row.get("texture", "")), special.is_empty()))
		if images[images.size() - 1] != null:
			_textured[key] = true
		var mean: Color = _mean_of(images[images.size() - 1])
		greens.append(mean.g)
		means.append(Color(float(tint[0]), float(tint[1]), float(tint[2])) if not special.is_empty() else Color(mean.r * float(tint[0]), mean.g * float(tint[1]), mean.b * float(tint[2])))
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	material.resource_name = name
	surfaces.resize(MAX_LAYERS)
	tints.resize(MAX_LAYERS)
	greens.resize(MAX_LAYERS)
	material.set_shader_parameter(PARAM_MEAN, greens)
	material.set_shader_parameter(&"layer_surface", surfaces)
	material.set_shader_parameter(&"layer_tint", tints)
	var array: Texture2DArray = _make_array(images, size)
	if array != null:
		material.set_shader_parameter(&"layers_tex", array)
	return material


## The mean colour of an image (linear), mid grey for none.
static func _mean_of(image: Image) -> Color:
	if image == null:
		return MISSING_FILL
	var small: Image = image.duplicate() as Image
	if small.is_compressed() and small.decompress() != OK:
		return MISSING_FILL
	small.clear_mipmaps()
	while small.get_width() > 1 and small.get_height() > 1:
		small.shrink_x2()
	return small.get_pixel(0, 0).srgb_to_linear()


## The compressed image of a texture as imported, or null for a plain or missing layer.
static func _layer_image(texture: String, wanted: bool) -> Image:
	if texture.is_empty():
		return null
	var path: String = _texture_path(texture)
	if path.is_empty():
		if wanted:
			push_warning("[realpilot_env] texture missing, another layer is shown: " + texture)
		return null
	var source: Texture2D = load(path) as Texture2D
	return source.get_image() if source != null else null


## All layers must share size, format and mipmaps. The imported files do (512,
## VRAM compressed). Layers without a file (glass, plain colour, a missing
## texture) reuse the first image; the shader ignores it for glass and plain.
static func _make_array(images: Array[Image], size: int) -> Texture2DArray:
	var reference: Image = null
	var uniform: bool = true
	for image: Image in images:
		if image == null:
			continue
		if reference == null:
			reference = image
		uniform = uniform and image.get_size() == reference.get_size() and image.get_format() == reference.get_format() and image.has_mipmaps() == reference.has_mipmaps()
	if reference == null:
		return null
	var layers: Array[Image] = []
	if uniform:
		for image: Image in images:
			layers.append(image if image != null else reference)
	else:
		# Mixed files (import settings differ): plain RGBA8, larger in memory.
		push_warning("[realpilot_env] textures differ in size or format; using uncompressed layers")
		for image: Image in images:
			var plain: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
			plain.fill(MISSING_FILL)
			if image != null:
				plain = image.duplicate() as Image
				if plain.is_compressed():
					plain.decompress()
				plain.convert(Image.FORMAT_RGBA8)
				plain.resize(size, size)
			plain.generate_mipmaps()
			layers.append(plain)
	var array: Texture2DArray = Texture2DArray.new()
	if array.create_from_images(layers) != OK:
		push_error("[realpilot_env] texture array could not be built")
		return null
	return array
