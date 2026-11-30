extends TestCase
## Step 2 environment pilot (branch art-real-env): the default stays Style A,
## every pilot piece can stand in for its Style A piece (same name, same
## bounds, shared pilot materials) and the textures stay inside the budget.

const STYLE_A: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A
const PILOT: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT
const BOUNDS_TOLERANCE_M: float = 0.035
const BOUNDS_TOLERANCE_FRACTION: float = 0.035
const MAX_PIECE_TRIANGLES: int = 3500
const MAX_TEXTURE_PX: int = 1024
const MAX_TEXTURE_FILES: int = 60
## One detached house: cladding, window, structure wall, door, roof, floor and fence.
const HOUSE_KIT: PackedStringArray = ["buildings/house_siding", "buildings/house_siding_window",
	"dev_wall", "dev_door", "door_leaf", "buildings/roof_gable", "buildings/floor_wood", "yards/wood_fence"]
const MAX_HOUSE_KIT_TRIANGLES: int = 4000
const MAX_HOUSE_KIT_MATERIALS: int = 9


func after_each() -> void:
	StyleAModels.use_environment_model_set(STYLE_A)


func test_environment_model_set_defaults_to_style_a_and_rejects_unknown_names() -> void:
	var settings: ClientPresentationSettings = ClientPresentationSettings.new()
	assert_eq(settings.environment_model_set, STYLE_A)
	assert_eq(ClientPresentationSettings.load_or_default().environment_model_set, STYLE_A)
	assert_true(settings.validate().is_empty())
	settings.environment_model_set = "photo"
	assert_false(settings.validate().is_empty())
	StyleAModels.use_environment_model_set("photo")
	assert_eq(StyleAModels.environment_model_set(), STYLE_A)
	assert_false(StyleAModels.environment_is_pilot())
	var wall: Mesh = StyleAModels.mesh_for("buildings/house_siding")
	assert_not_null(wall)
	if wall != null:
		assert_eq(wall.get_surface_count(), 1)
		assert_true(wall.surface_get_material(0) is StandardMaterial3D, "Style A keeps its palette material")


func test_every_pilot_piece_matches_its_style_a_piece() -> void:
	var assets: PackedStringArray = _pilot_assets(RealPilotEnv.DIRECTORY, "")
	assert_true(assets.size() >= 40, "pilot pieces found: %d" % assets.size())
	var style_bounds: Dictionary[String, AABB] = {}
	StyleAModels.use_environment_model_set(STYLE_A)
	for asset: String in assets:
		var plain: Mesh = StyleAModels.mesh_for(asset)
		assert_not_null(plain, asset + " has a Style A piece of the same name")
		if plain != null:
			style_bounds[asset] = plain.get_aabb()
	StyleAModels.use_environment_model_set(PILOT)
	for asset: String in assets:
		var mesh: Mesh = StyleAModels.mesh_for(asset)
		assert_not_null(mesh, asset)
		if mesh == null or not style_bounds.has(asset):
			continue
		assert_true(mesh.get_surface_count() >= 1 and mesh.get_surface_count() <= RealPilotEnv.MAX_SURFACES, asset)
		for surface: int in range(mesh.get_surface_count()):
			var key: String = RealPilotEnv.material_key(mesh.surface_get_material(surface))
			assert_true(RealPilotEnv.has_key(key), "%s surface %d uses a pilot material" % [asset, surface])
			assert_eq(mesh.surface_get_material(surface), RealPilotEnv.material_for(key), asset + " shares the material of its key")
		assert_true(_triangles(mesh) <= MAX_PIECE_TRIANGLES, "%s triangles %d" % [asset, _triangles(mesh)])
		var mine: AABB = mesh.get_aabb()
		var theirs: AABB = style_bounds[asset]
		for axis: int in range(3):
			var allowed: float = maxf(BOUNDS_TOLERANCE_M, theirs.size[axis] * BOUNDS_TOLERANCE_FRACTION)
			assert_true(absf(mine.position[axis] - theirs.position[axis]) <= allowed,
				"%s axis %d low %.3f, Style A %.3f" % [asset, axis, mine.position[axis], theirs.position[axis]])
			assert_true(absf(mine.end[axis] - theirs.end[axis]) <= allowed,
				"%s axis %d high %.3f, Style A %.3f" % [asset, axis, mine.end[axis], theirs.end[axis]])


func test_a_missing_pilot_piece_falls_back_to_style_a() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	assert_null(RealPilotEnv.mesh_for("buildings/sofa"), "furniture is not part of the pilot")
	var sofa: Mesh = StyleAModels.mesh_for("buildings/sofa")
	assert_not_null(sofa)
	if sofa != null:
		assert_true(sofa.surface_get_material(0) is StandardMaterial3D)
	assert_not_null(StyleAModels.mesh_for("items/dev_bandage"))


func test_house_kit_and_textures_stay_inside_the_budget() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var triangles: int = 0
	var keys: Dictionary[String, bool] = {}
	for asset: String in HOUSE_KIT:
		var mesh: Mesh = RealPilotEnv.mesh_for(asset)
		assert_not_null(mesh, asset)
		if mesh == null:
			continue
		triangles += _triangles(mesh)
		for surface: int in range(mesh.get_surface_count()):
			keys[RealPilotEnv.material_key(mesh.surface_get_material(surface))] = true
	print("[measure] pilot house kit: %d triangles in %d pieces, %d shared materials %s" % [
		triangles, HOUSE_KIT.size(), keys.size(), keys.keys()])
	assert_true(triangles <= MAX_HOUSE_KIT_TRIANGLES, "house kit triangles %d" % triangles)
	assert_true(keys.size() <= MAX_HOUSE_KIT_MATERIALS, "house kit materials %d" % keys.size())
	for key: String in RealPilotEnv.MATERIALS:
		assert_false(RealPilotEnv.albedo_path(key).is_empty(), key + " has an albedo texture")
		assert_not_null(RealPilotEnv.material_for(key), key)
	var files: int = 0
	var directory: DirAccess = DirAccess.open(RealPilotEnv.TEXTURE_DIRECTORY)
	assert_not_null(directory)
	if directory == null:
		return
	for file: String in directory.get_files():
		if not (file.ends_with(".jpg") or file.ends_with(".png")):
			continue
		files += 1
		var texture: Texture2D = load(RealPilotEnv.TEXTURE_DIRECTORY + file) as Texture2D
		assert_not_null(texture, file)
		if texture != null:
			assert_true(texture.get_width() <= MAX_TEXTURE_PX and texture.get_height() <= MAX_TEXTURE_PX, file)
	assert_true(files <= MAX_TEXTURE_FILES, "texture files %d" % files)


func test_pavement_strips_lie_on_the_inner_edge_of_wide_streets() -> void:
	var sides: int = ProceduralCellTerrain.ROAD_LOW_Z | ProceduralCellTerrain.ROAD_HIGH_X
	assert_true(TerrainPresentation.pavement_rects(sides, 2, 50).is_empty(), "narrow streets get no pavement")
	var strips: Array[Rect2i] = TerrainPresentation.pavement_rects(sides, 3, 50)
	assert_eq(strips.size(), 2)
	if strips.size() == 2:
		assert_eq(strips[0], Rect2i(0, 2, 50, 1))
		assert_eq(strips[1], Rect2i(47, 3, 1, 47))


func _pilot_assets(path: String, prefix: String) -> PackedStringArray:
	var found: PackedStringArray = []
	var directory: DirAccess = DirAccess.open(path)
	if directory == null:
		return found
	for file: String in directory.get_files():
		if file.ends_with(".glb"):
			found.append(prefix + file.get_basename())
	for folder: String in directory.get_directories():
		if folder != "textures":
			found.append_array(_pilot_assets(path + folder + "/", prefix + folder + "/"))
	return found


func _triangles(mesh: Mesh) -> int:
	var total: int = 0
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		@warning_ignore("integer_division")
		total += indices.size() / 3 if not indices.is_empty() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total
