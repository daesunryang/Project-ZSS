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


## The first swing or shot shows the colours of the model, also when no such
## item was drawn on the ground before (that used to switch them on).
func test_held_items_are_never_plain_white() -> void:
	var melee: MeleeWeaponCatalog = MeleeWeaponCatalog.load_directory()
	var checked: int = 0
	for model_set: String in [PILOT, STYLE_A]:
		for file: String in DirAccess.get_files_at(StyleAModels.DIRECTORY + "items/"):
			var id: String = file.get_basename()
			var gun: bool = id.begins_with("gun_")
			if not file.ends_with(".glb") or not (gun or melee.has(id)):
				continue
			var scene: Node = StyleAModels.actor_scene_for("items/" + id).instantiate()
			for part: MeshInstance3D in _mesh_parts(scene):
				(part.mesh.surface_get_material(0) as StandardMaterial3D).vertex_color_use_as_albedo = false
			scene.free()
			# Switching the set forgets the meshes that are already prepared.
			StyleAModels.use_environment_model_set(PILOT if model_set == STYLE_A else STYLE_A)
			StyleAModels.use_environment_model_set(model_set)
			var held: Node3D = StyleAActor.firearm_model(id) if gun else StyleAActor._weapon_model(id)
			for part: MeshInstance3D in _mesh_parts(held):
				var material: StandardMaterial3D = part.mesh.surface_get_material(0) as StandardMaterial3D
				assert_true(material == null or material.albedo_texture != null or material.vertex_color_use_as_albedo, "%s in the %s set" % [id, model_set])
				checked += 1
			held.free()
	assert_true(checked >= 2 * melee.weapon_ids().size(), "held models were checked (%d)" % checked)


func _mesh_parts(root: Node) -> Array[Node]:
	var parts: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		parts.append(root)
	return parts
