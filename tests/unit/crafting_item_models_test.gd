extends TestCase
## The models of the crafting items (tools/blender/crafting_items.py): one
## textured surface each, standing on its origin, of the size of the real
## thing, the same in both model sets.

const MAX_TRIANGLES: int = 3000
## Item -> [smallest, largest width, smallest, largest height] in metres.
const SIZES_M: Dictionary[String, Array] = {
	"stew": [0.15, 0.20, 0.05, 0.08],
	"fried_rice": [0.15, 0.20, 0.05, 0.08],
	"salad": [0.15, 0.20, 0.07, 0.10],
	"jam": [0.06, 0.09, 0.08, 0.12],
	"cooked_ramen": [0.15, 0.20, 0.05, 0.08],
	"mixed_grill": [0.15, 0.20, 0.04, 0.08],
	"cooking_pot": [0.24, 0.32, 0.15, 0.22],
	"frying_pan": [0.42, 0.50, 0.05, 0.09],
	"ramen_pot": [0.21, 0.27, 0.07, 0.10],
	"kettle": [0.23, 0.29, 0.19, 0.25],
	"grill_grate": [0.42, 0.50, 0.01, 0.03],
	"wire": [0.13, 0.20, 0.03, 0.08],
	"scrap_metal": [0.15, 0.22, 0.04, 0.08],
	"gunpowder": [0.07, 0.10, 0.11, 0.15],
	"bullet_casings": [0.08, 0.13, 0.015, 0.04],
	"firearm_parts": [0.13, 0.19, 0.02, 0.05],
}


func after_each() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)


func test_each_new_item_has_a_single_surface_model_of_its_size() -> void:
	for model_set: String in ClientPresentationSettings.ENVIRONMENT_MODEL_SETS:
		StyleAModels.use_environment_model_set(model_set)
		for item: String in SIZES_M:
			var what: String = "%s in the %s set" % [item, model_set]
			var mesh: Mesh = StyleAModels.mesh_for("items/" + item)
			assert_not_null(mesh, what)
			if mesh == null:
				continue
			assert_eq(mesh.get_surface_count(), 1, what)
			assert_true(mesh.surface_get_array_index_len(0) / 3 <= MAX_TRIANGLES, "%s has %d triangles" % [what, mesh.surface_get_array_index_len(0) / 3])
			var material: StandardMaterial3D = mesh.surface_get_material(0) as StandardMaterial3D
			assert_true(material != null and material.albedo_texture != null and material.normal_texture != null, what + " carries its textures")
			var box: AABB = mesh.get_aabb()
			var sizes: Array = SIZES_M[item]
			var width: float = maxf(box.size.x, box.size.z)
			assert_true(width >= float(sizes[0]) and width <= float(sizes[1]), "%s is %.3f m wide" % [what, width])
			assert_true(box.size.y >= float(sizes[2]) and box.size.y <= float(sizes[3]), "%s is %.3f m high" % [what, box.size.y])
			assert_true(absf(box.position.y) < 0.002, what + " stands on its origin")
			assert_true(absf(box.get_center().x) < 0.01 and absf(box.get_center().z) < 0.01, what + " is centred")
