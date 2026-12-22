extends TestCase
## The one light mesh of far generic zombies (docs/09 §14.24): its lists match
## the model, and it always shows what the near parts show.

const NEAR_PATH: String = "res://assets/models/realpilot/people/person_modular.glb"
const ELDER: Dictionary = {
	"sex": "male", "age": "old", "face_shape": "square", "hair_style": "parted",
	"brow_style": "thick", "beard": "full", "glasses": "glasses", "body_type": "sturdy",
	"height": "tall", "skin_tone": "tone_8", "hair_color": "gray",
	"top_color": "red", "bottom_color": "olive",
}
const WOMAN: Dictionary = {
	"sex": "female", "age": "young", "face_shape": "base", "hair_style": "long",
	"brow_style": "base", "beard": "none", "glasses": "none", "body_type": "slim",
	"height": "average", "skin_tone": "tone_2", "hair_color": "black",
	"top_color": "white", "bottom_color": "navy",
}
const LAYER_COUNT: int = 20
const LAYER_PX: int = 256

var _previous: String
var _catalog: AppearanceCatalog
var _actor: StyleAActor


func before_each() -> void:
	_previous = StyleAModels.actor_model_set()
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	_catalog = AppearanceCatalog.load_directory()


func after_each() -> void:
	if _actor != null:
		_actor.free()
		_actor = null
	StyleAModels.use_actor_model_set(_previous)


func _zombie(look: Dictionary, id: String = "zombie_0") -> StyleAActor:
	_actor = StyleAActor.create("zombie", id, "", true)
	tree.root.add_child(_actor)
	_actor.apply_zombie_look(_catalog, look, StyleAActor.MODEL_HEIGHT_M)
	_actor.sync_pose(Vector3.ZERO, 0.0, 1, 60.0, INF)
	return _actor


func _look(values: Dictionary, outfit: Dictionary) -> Dictionary:
	var look: Dictionary = ZombieLook.inherited(values, "someone", "")
	look["outfit"] = outfit
	return look


func _param(name: StringName) -> Variant:
	return _actor._far_mesh.get_instance_shader_parameter(name)


## The far mesh has the colour of every near surface it stands for.
func _assert_same_colors(message: String) -> void:
	var seen: int = 0
	for part: MeshInstance3D in _actor._parts:
		for surface: int in part.mesh.get_surface_count():
			var key: String = ModularPersonLook.material_key(part.name, part.mesh.surface_get_material(surface).resource_name)
			if FarZombieLook.COLORS.has(key):
				seen += 1
				assert_eq(_param(FarZombieLook.COLORS[key]), (part.get_active_material(surface) as StandardMaterial3D).albedo_color, "%s: %s %s" % [message, part.name, key])
	assert_true(seen >= 5, message)


func test_the_lists_match_the_model() -> void:
	var near: Node = (load(NEAR_PATH) as PackedScene).instantiate()
	var far: Node = (load(FarZombieLook.SCENE_PATH) as PackedScene).instantiate()
	for part: String in FarZombieLook.PARTS:
		assert_not_null(near.find_child(part + "__m", true, false), part)
	var near_bones := near.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var far_bones := far.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	assert_eq(far_bones.get_bone_count(), near_bones.get_bone_count())
	for bone: int in near_bones.get_bone_count():
		assert_eq(far_bones.get_bone_name(bone), near_bones.get_bone_name(bone))
		assert_true(far_bones.get_bone_rest(bone).is_equal_approx(near_bones.get_bone_rest(bone)), near_bones.get_bone_name(bone))
	for sex: String in ["__m", "__f"]:
		var body := near.find_child("body_head" + sex, true, false) as MeshInstance3D
		var mesh := far.find_child("far" + sex, true, false) as MeshInstance3D
		assert_eq(mesh.skeleton, body.skeleton)
		assert_eq(mesh.transform, body.transform)
		assert_eq(mesh.skin.get_bind_count(), body.skin.get_bind_count())
		for bind: int in body.skin.get_bind_count():
			assert_eq(mesh.skin.get_bind_name(bind), body.skin.get_bind_name(bind))
			assert_true(mesh.skin.get_bind_pose(bind).is_equal_approx(body.skin.get_bind_pose(bind)))
		for key: String in ModularPersonLook.SHAPE_KEYS:
			assert_true(mesh.find_blend_shape_by_name(key) >= 0, key)
		assert_eq(mesh.mesh.get_surface_count(), 1)
		var used: Dictionary[int, bool] = {}
		for uv2: Vector2 in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:
			used[roundi(uv2.x)] = true
			assert_true(roundi(uv2.y) >= 0 and roundi(uv2.y) < 8 and absf(uv2.x - roundf(uv2.x)) < 0.01 and absf(uv2.y - roundf(uv2.y)) < 0.01, str(uv2))
		for index: int in FarZombieLook.PARTS.size():
			assert_eq(used.has(index), near.find_child(FarZombieLook.PARTS[index] + sex, true, false) != null, FarZombieLook.PARTS[index] + sex)
		assert_true(used.keys().max() < FarZombieLook.PARTS.size())
	near.free()
	far.free()


func test_the_layers_and_their_premultiplied_wounds() -> void:
	var layers := load(FarZombieLook.LAYERS_PATH) as TextureLayered
	assert_eq(layers.get_layers(), LAYER_COUNT)
	assert_eq(Vector2i(layers.get_width(), layers.get_height()), Vector2i(LAYER_PX, LAYER_PX))
	assert_true(layers.has_mipmaps())
	# Headless keeps no pixels: only a real renderer can read them back.
	if DisplayServer.get_name() == "headless":
		return
	var source := Image.load_from_file(ProjectSettings.globalize_path(FarZombieLook.LAYERS_PATH))
	for index: int in [0, 8, 13, 19]:
		var image: Image = layers.get_layer_data(index)
		assert_eq(image.decompress(), OK)
		var error: float = 0.0
		var count: int = 0
		for y: int in range(0, LAYER_PX, 4):
			for x: int in range(0, LAYER_PX, 4):
				var expected: Color = source.get_pixel(index % 4 * LAYER_PX + x, index / 4 * LAYER_PX + y)
				var actual: Color = image.get_pixel(x, y)
				error += absf(expected.r - actual.r) + absf(expected.g - actual.g) + absf(expected.b - actual.b) + absf(expected.a - actual.a)
				count += 4
		assert_true(error / float(count) < 0.02, "layer %d differs by %f" % [index, error / float(count)])


func test_it_shows_the_worn_parts_in_the_colours_of_the_near_ones() -> void:
	var looks: Array[Dictionary] = [
		_look(ELDER, {"top": "jacket", "bottom": "pants", "shoes": "boots"}),
		_look(ELDER.merged({"age": "young", "beard": "goatee"}, true), {"top": "tee", "bottom": "shorts"}),
		_look(WOMAN, {"top": "hoodie", "bottom": "pants", "shoes": "sneakers"}),
		_look(WOMAN.merged({"hair_style": "afro", "age": "old"}, true), {"top": "scrubs", "bottom": "skirt", "shoes": "work_shoes"}),
	]
	_zombie(looks[0])
	for look: Dictionary in looks:
		_actor.apply_zombie_look(_catalog, look, StyleAActor.MODEL_HEIGHT_M)
		var suffix: String = "__f" if look["appearance"]["sex"] == "female" else "__m"
		assert_eq(str(_actor._far_mesh.name), "far" + suffix)
		assert_eq(_actor._far_mesh.get_parent(), _actor._parts[0].get_parent())
		assert_eq(_actor.find_children("far__*", "MeshInstance3D", true, false).size(), 1)
		var expected: PackedStringArray = []
		for part: String in ModularPersonLook.parts_for(look["appearance"], look["outfit"]):
			if FarZombieLook.PARTS.has(part.trim_suffix(suffix)):
				expected.append(part)
		var shown: PackedStringArray = []
		for index: int in FarZombieLook.PARTS.size():
			if int(_param(FarZombieLook.SHOWN_PARTS)) >> index & 1:
				shown.append(FarZombieLook.PARTS[index] + suffix)
		expected.sort()
		shown.sort()
		assert_eq(shown, expected)
		_assert_same_colors(suffix)
		for key: String in ModularPersonLook.SHAPE_KEYS:
			var weight: float = ModularPersonLook.shapes_for(look["appearance"]).get(key, 0.0)
			assert_eq(_actor._far_mesh.get_blend_shape_value(_actor._far_mesh.find_blend_shape_by_name(key)), weight, key)
	for index: int in 3:
		_actor.free()
		_zombie(looks[0], "zombie_%d" % index)
		assert_eq(_param(FarZombieLook.PATTERN), index)


func _assert_shown(light: bool, message: String) -> void:
	assert_eq(_actor._far_mesh.visible, light, message)
	# No distance of the engine's own: it would hide what should be shown.
	assert_eq([_actor._far_mesh.visibility_range_begin, _actor._far_mesh.visibility_range_end], [0.0, 0.0], message)
	for part: MeshInstance3D in _actor._parts:
		assert_eq(part.visible, not light, "%s: %s" % [message, part.name])
		assert_eq([part.visibility_range_begin, part.visibility_range_end], [0.0, 0.0], message)
		assert_eq(part.transform, _actor._far_mesh.transform)


func test_either_the_parts_or_the_light_mesh_is_shown() -> void:
	_zombie(_look(ELDER, {"top": "tee"}))
	_assert_shown(false, "detailed at first")
	_actor.show_light(true)
	_assert_shown(true, "light")
	_actor.apply_zombie_look(_catalog, _look(ELDER, {"top": "jacket", "bottom": "pants"}), StyleAActor.MODEL_HEIGHT_M)
	_assert_shown(true, "still light in new clothes")
	_actor.apply_zombie_look(_catalog, _look(WOMAN, {"top": "tee"}), StyleAActor.MODEL_HEIGHT_M)
	_assert_shown(true, "still light with a new mesh")
	_actor.show_light(false)
	_assert_shown(false, "detailed again")


func test_runner_flash_fall_and_death_reach_it_and_go_back() -> void:
	_zombie(_look(ELDER, {"top": "jacket", "bottom": "pants", "shoes": "boots"}))
	var skin: Color = _param(&"skin_color")
	assert_eq(_param(&"plain_color"), Color.WHITE)
	_actor.set_runner(true)
	_assert_same_colors("runner")
	assert_ne(_param(&"skin_color"), skin)
	_actor.set_runner(false)
	assert_eq(_param(&"skin_color"), skin)
	var flash := StandardMaterial3D.new()
	flash.albedo_color = CombatFeelSettings.new().flash_color
	_actor.set_combat_flash(flash)
	assert_eq(_param(FarZombieLook.FLASH), flash.albedo_color)
	assert_null(_actor._far_mesh.material_overlay)
	_actor.apply_zombie_look(_catalog, _look(WOMAN, {"top": "tee"}), StyleAActor.MODEL_HEIGHT_M)
	assert_eq(_param(FarZombieLook.FLASH), flash.albedo_color, "a new mesh takes the flash over")
	_actor.set_combat_flash(null)
	assert_eq(_param(FarZombieLook.FLASH), Color.TRANSPARENT)
	_assert_same_colors("after the flash")
	assert_true(_actor.begin_combat_fall(0.26))
	_actor._process(0.5)
	_assert_same_colors("falling")
	var plain: float = (_param(&"plain_color") as Color).r
	assert_true(plain < 1.0 and plain > StyleAActor.DEAD_SHADE.r, str(plain))
	_actor.apply_zombie_look(_catalog, _look(WOMAN, {"top": "tee"}), StyleAActor.MODEL_HEIGHT_M, true)
	_actor._process(10.0)
	_assert_same_colors("dead")
	assert_eq(_param(&"plain_color"), StyleAActor.DEAD_SHADE)
	_actor.settle_shade(false)
	_actor.apply_zombie_look(_catalog, _look(WOMAN, {"top": "tee"}), StyleAActor.MODEL_HEIGHT_M)
	_assert_same_colors("alive")
	assert_eq(_param(&"plain_color"), Color.WHITE)


func test_only_generic_zombies_have_it_and_it_goes_with_them() -> void:
	_zombie({})
	var far: MeshInstance3D = _actor._far_mesh
	assert_not_null(far)
	_actor.free()
	assert_false(is_instance_valid(far))
	_actor = StyleAActor.create("person", "someone", "security")
	tree.root.add_child(_actor)
	_actor.apply_appearance(_catalog, ELDER, StyleAActor.MODEL_HEIGHT_M)
	assert_null(_actor._far_mesh)
	for part: MeshInstance3D in _actor._parts:
		assert_eq(part.visibility_range_end, 0.0)
	_actor.free()
	var turned: SurvivorParts = SurvivorParts.create("male")
	_actor = turned.actor
	assert_true(turned.turn_into_zombie("zombie_0"))
	turned.set_look({}, {})
	assert_null(_actor._far_mesh)


func test_without_the_far_model_the_near_parts_stay() -> void:
	assert_null(FarZombieLook.create("far__x"))
	var scene: PackedScene = FarZombieLook._scene
	FarZombieLook._scene = null
	_zombie(_look(ELDER, {"top": "tee"}))
	FarZombieLook._scene = scene
	assert_null(_actor._far_mesh)
	_actor.show_light(true)
	for part: MeshInstance3D in _actor._parts:
		assert_true(part.visible, str(part.name))
	_actor.set_runner(true)
