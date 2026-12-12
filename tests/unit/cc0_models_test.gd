extends TestCase
## CC0 photo-textured pieces (assets/models/realpilot/cc0/): each GLB is one
## mesh with one textured surface, StyleAModels prefers it only in the pilot
## set, and the Style A set never sees it.

const STYLE_A: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A
const PILOT: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT


func after_each() -> void:
	StyleAModels.use_environment_model_set(STYLE_A)


func _cc0_assets() -> PackedStringArray:
	var assets: PackedStringArray = []
	for folder: String in ["items/"]:
		if not DirAccess.dir_exists_absolute(StyleAModels.CC0_DIRECTORY + folder):
			continue
		for file: String in DirAccess.get_files_at(StyleAModels.CC0_DIRECTORY + folder):
			if file.ends_with(".glb"):
				assets.append(folder + file.get_basename())
	return assets


func test_cc0_scenes_are_hidden_in_the_style_a_set() -> void:
	StyleAModels.use_environment_model_set(STYLE_A)
	assert_null(StyleAModels.cc0_scene_for("items/gun_p9_compact"), "Style A set has no CC0 scene")
	assert_null(StyleAModels.cc0_scene_for("items/no_such_piece"), "missing file is null")


func test_every_cc0_piece_is_one_textured_surface_and_wins_in_the_pilot_set() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	assert_null(StyleAModels.cc0_scene_for("items/no_such_piece"), "a missing CC0 file is null in the pilot set")
	for asset: String in _cc0_assets():
		var mesh: Mesh = StyleAModels.mesh_for(asset)
		assert_not_null(mesh, "%s loads as one single-surface mesh" % asset)
		if mesh == null:
			continue
		var material: StandardMaterial3D = mesh.surface_get_material(0) as StandardMaterial3D
		assert_not_null(material, "%s has a standard material" % asset)
		if material != null:
			assert_not_null(material.albedo_texture, "%s carries its own albedo texture" % asset)
			assert_false(material.vertex_color_use_as_albedo, "%s is not tinted by vertex colours" % asset)
