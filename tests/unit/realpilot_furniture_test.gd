extends TestCase
## Step 2 furniture pass (branch art-real-furniture, 2026-12-04): every indoor
## Style A piece has a realistic pilot piece of the same name and bounds, drawn
## in one opaque call with the shared pilot material, inside its triangle budget.
## The numbers are PROVISIONAL (notes/art-real-furniture.md).

const STYLE_A: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A
const PILOT: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT
const BOUNDS_TOLERANCE_M: float = 0.035
const BOUNDS_TOLERANCE_FRACTION: float = 0.035
const MAX_FURNITURE_TRIANGLES: int = 2200
const MAX_VEHICLE_TRIANGLES: int = 4000
const MAX_AVERAGE_TRIANGLES: int = 1500
const VEHICLES: PackedStringArray = ["buildings/repair_car", "buildings/fire_engine"]
## Built by tools/blender/realpilot_env_furniture2.py, 3.py and 4.py. Round 3 (2026-12-05):
## dev_cabinet, buildings/table, buildings/wall_display and buildings/repair_car come from
## tools/blender/realpilot_env_furniture_fab.py (CC BY 4.0 models, see CREDITS.md). campfire: tools/blender/campfire.py;
## workbench: tools/blender/workbench.py.
const PIECES: PackedStringArray = [
	"buildings/bed", "buildings/sofa", "buildings/table", "buildings/chair", "buildings/kitchen", "buildings/shelf",
	"buildings/counter", "dev_cabinet", "dev_crate", "dev_storage_box", "dev_storage_box_container",
	"buildings/stacked_boxes", "buildings/trailer_bed", "buildings/trailer_kitchen", "buildings/trailer_table",
	"buildings/cabin_stove", "buildings/desk",
	"buildings/market_shelf", "buildings/wall_display", "buildings/medicine_shelf", "buildings/pharmacy_counter",
	"buildings/checkout", "buildings/cart", "buildings/display_case", "buildings/school_desk", "buildings/board",
	"buildings/lockers", "buildings/pew", "buildings/altar", "buildings/clinic_bed", "buildings/curtain",
	"buildings/bars", "buildings/hose_rack",
	"buildings/workbench", "buildings/tool_rack", "buildings/machine", "buildings/conveyor", "buildings/drums",
	"buildings/lumber", "buildings/hay_bales", "buildings/pen", "buildings/pump", "buildings/canopy",
	"buildings/repair_car", "buildings/fire_engine", "campfire", "workbench",
]


func after_each() -> void:
	StyleAModels.use_environment_model_set(STYLE_A)


## The budget of one piece (also used by realpilot_env_test.gd).
static func triangle_budget(asset: String, fallback: int) -> int:
	if VEHICLES.has(asset):
		return MAX_VEHICLE_TRIANGLES
	return MAX_FURNITURE_TRIANGLES if PIECES.has(asset) else fallback


func test_every_furniture_piece_stands_in_for_its_style_a_piece() -> void:
	var style_bounds: Dictionary[String, AABB] = {}
	var style_triangles: int = 0
	StyleAModels.use_environment_model_set(STYLE_A)
	for asset: String in PIECES:
		var plain: Mesh = StyleAModels.mesh_for(asset)
		assert_not_null(plain, asset + " has a Style A piece of the same name")
		if plain != null:
			style_bounds[asset] = plain.get_aabb()
			style_triangles += _triangles(plain)
	StyleAModels.use_environment_model_set(PILOT)
	var total: int = 0
	var furniture_total: int = 0
	for asset: String in PIECES:
		var mesh: Mesh = RealPilotEnv.mesh_for(asset)
		assert_not_null(mesh, asset + " has a pilot piece")
		if mesh == null:
			continue
		assert_eq(StyleAModels.mesh_for(asset), mesh, asset + " is what the game draws in the pilot set")
		assert_eq(mesh.get_surface_count(), 1, asset + " is one draw call")
		assert_eq(mesh.surface_get_material(0), RealPilotEnv.opaque_material(), asset + " uses the shared opaque material")
		var layers: Dictionary[int, bool] = {}
		var colors: Variant = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		assert_not_null(colors, asset + " carries vertex colours")
		if colors != null:
			for color: Color in (colors as PackedColorArray):
				layers[roundi(color.a * 255.0)] = true
		assert_false(layers.is_empty(), asset)
		for layer: int in layers:
			assert_true(layer >= 0 and layer < RealPilotEnv.layer_count(), "%s layer %d" % [asset, layer])
		var triangles: int = _triangles(mesh)
		total += triangles
		if not VEHICLES.has(asset):
			furniture_total += triangles
		assert_true(triangles <= triangle_budget(asset, 0), "%s triangles %d" % [asset, triangles])
		if not style_bounds.has(asset):
			continue
		var mine: AABB = mesh.get_aabb()
		var theirs: AABB = style_bounds[asset]
		for axis: int in range(3):
			var allowed: float = maxf(BOUNDS_TOLERANCE_M, theirs.size[axis] * BOUNDS_TOLERANCE_FRACTION)
			assert_true(absf(mine.position[axis] - theirs.position[axis]) <= allowed,
				"%s axis %d low %.3f, Style A %.3f" % [asset, axis, mine.position[axis], theirs.position[axis]])
			assert_true(absf(mine.end[axis] - theirs.end[axis]) <= allowed,
				"%s axis %d high %.3f, Style A %.3f" % [asset, axis, mine.end[axis], theirs.end[axis]])
	@warning_ignore("integer_division")
	var average: int = furniture_total / (PIECES.size() - VEHICLES.size())
	print("[measure] pilot furniture: %d pieces, %d triangles (Style A %d), average without vehicles %d" % [
		PIECES.size(), total, style_triangles, average])
	assert_true(average <= MAX_AVERAGE_TRIANGLES, "average furniture triangles %d" % average)


func test_every_indoor_style_a_piece_has_a_pilot_piece() -> void:
	var directory: DirAccess = DirAccess.open("res://assets/models/style_a/buildings/")
	assert_not_null(directory)
	if directory == null:
		return
	var missing: PackedStringArray = []
	for file: String in directory.get_files():
		if file.ends_with(".glb") and not ResourceLoader.exists(RealPilotEnv.DIRECTORY + "buildings/" + file):
			missing.append(file)
	assert_true(missing.is_empty(), "Style A building pieces without a pilot piece: " + ", ".join(missing))


func _triangles(mesh: Mesh) -> int:
	var total: int = 0
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		@warning_ignore("integer_division")
		total += indices.size() / 3 if not indices.is_empty() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total
