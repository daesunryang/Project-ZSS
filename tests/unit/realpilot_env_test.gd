extends TestCase
## The photo-textured environment set (branches art-real-env, art-real-busan):
## it is the client's default, Style A can still be chosen, every pilot piece can stand in for its Style A piece (same name, same
## bounds, the two shared pilot materials) and the cost stays inside the budget.

const STYLE_A: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A
const PILOT: String = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT
const BOUNDS_TOLERANCE_M: float = 0.035
const BOUNDS_TOLERANCE_FRACTION: float = 0.035
const MAX_PIECE_TRIANGLES: int = 1200
const MAX_EXTRA_TRIANGLES: int = 120
## The trees of the Busan map: Style A has none of that name.
const OWN_PIECES: PackedStringArray = ["tree_pine", "tree_zelkova"]
## Furniture and vehicles have their own budgets (art-real-furniture, 2026-12-04).
const FurnitureTest: GDScript = preload("res://tests/unit/realpilot_furniture_test.gd")
## Guns and attachments (F-17 round 4): more detail, and real proportions on
## the user's choice ("A"), so their length may differ from Style A by more.
const FIREARM_PREFIXES: PackedStringArray = ["items/gun_", "items/att_"]
const MAX_FIREARM_TRIANGLES: int = 6000
const FIREARM_BOUNDS_TOLERANCE_FRACTION: float = 0.25
const TEXTURE_PX: int = 512
const MAX_TEXTURE_FILES: int = 56
## One detached house: cladding, window, corner, door surround, structure wall,
## door, roof, floor and fence.
const HOUSE_KIT: PackedStringArray = ["buildings/house_siding", "buildings/house_siding_window",
	"buildings/house_siding_corner", "buildings/house_siding_door", "dev_wall", "dev_door", "door_leaf",
	"buildings/roof_gable", "buildings/floor_wood", "yards/wood_fence"]
const MAX_HOUSE_KIT_TRIANGLES: int = 1700


func after_each() -> void:
	StyleAModels.use_environment_model_set(STYLE_A)


func test_environment_model_set_defaults_to_the_photo_set_and_rejects_unknown_names() -> void:
	var settings: ClientPresentationSettings = ClientPresentationSettings.new()
	assert_eq(settings.environment_model_set, PILOT)
	assert_eq(ClientPresentationSettings.load_or_default().environment_model_set, PILOT)
	# People and zombies stay Style A.
	assert_eq(settings.actor_model_set, ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A)
	StyleAModels.use_environment_model_set(STYLE_A)
	assert_false(StyleAModels.environment_is_pilot(), "Style A can still be chosen")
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
	assert_null(StyleAModels.mesh_for("buildings/house_siding_corner"), "Style A has no corner piece")
	assert_null(StyleAModels.mesh_for("buildings/villa_brick~tile"), "Style A has no variants")


func test_every_pilot_piece_matches_its_style_a_piece() -> void:
	var assets: PackedStringArray = _pilot_assets(RealPilotEnv.DIRECTORY, "")
	assert_true(assets.size() >= 70, "pilot pieces found: %d" % assets.size())
	var style_bounds: Dictionary[String, AABB] = {}
	StyleAModels.use_environment_model_set(STYLE_A)
	for asset: String in assets:
		if RealPilotEnv.is_extra_piece(asset) or OWN_PIECES.has(asset):
			continue
		var plain: Mesh = StyleAModels.mesh_for(asset)
		assert_not_null(plain, asset + " has a Style A piece of the same name")
		if plain != null:
			style_bounds[asset] = plain.get_aabb()
	StyleAModels.use_environment_model_set(PILOT)
	var total: int = 0
	for asset: String in assets:
		# The pilot piece itself: StyleAModels.mesh_for prefers a CC0 piece of the same name.
		var mesh: Mesh = RealPilotEnv.mesh_for(asset)
		assert_not_null(mesh, asset)
		if mesh == null:
			continue
		assert_true(mesh.get_surface_count() >= 1 and mesh.get_surface_count() <= RealPilotEnv.MAX_SURFACES, asset)
		for surface: int in range(mesh.get_surface_count()):
			var material: Material = mesh.surface_get_material(surface)
			var opaque: bool = material == RealPilotEnv.opaque_material()
			assert_true(opaque or material == RealPilotEnv.cutout_material(), "%s surface %d uses a shared pilot material" % [asset, surface])
			_check_layers(asset, mesh, surface, RealPilotEnv.MAX_LAYERS)
		var triangles: int = _triangles(mesh)
		total += triangles
		var extra: bool = RealPilotEnv.is_extra_piece(asset)
		var firearm: bool = Array(FIREARM_PREFIXES).any(func(prefix: String) -> bool: return asset.begins_with(prefix))
		var budget: int = MAX_EXTRA_TRIANGLES if extra else (MAX_FIREARM_TRIANGLES if firearm else FurnitureTest.triangle_budget(asset, MAX_PIECE_TRIANGLES))
		assert_true(triangles <= budget, "%s triangles %d" % [asset, triangles])
		if not style_bounds.has(asset):
			continue
		var mine: AABB = mesh.get_aabb()
		var theirs: AABB = style_bounds[asset]
		for axis: int in range(3):
			var allowed: float = maxf(BOUNDS_TOLERANCE_M, theirs.size[axis] * (FIREARM_BOUNDS_TOLERANCE_FRACTION if firearm else BOUNDS_TOLERANCE_FRACTION))
			assert_true(absf(mine.position[axis] - theirs.position[axis]) <= allowed,
				"%s axis %d low %.3f, Style A %.3f" % [asset, axis, mine.position[axis], theirs.position[axis]])
			assert_true(absf(mine.end[axis] - theirs.end[axis]) <= allowed,
				"%s axis %d high %.3f, Style A %.3f" % [asset, axis, mine.end[axis], theirs.end[axis]])
	for asset: String in OWN_PIECES:
		var box: AABB = RealPilotEnv.mesh_for(asset).get_aabb()
		assert_true(box.position.y < 0.001 and box.position.y > -0.1, "%s stands in the ground, never above it: %s" % [asset, box])
		assert_true(box.end.y > 9.0, "%s has its crown above the camera: %s" % [asset, box])
	print("[measure] pilot environment: %d pieces, %d triangles in all" % [assets.size(), total])


func test_a_missing_pilot_piece_falls_back_to_style_a() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	assert_null(RealPilotEnv.mesh_for("roof_tile"), "not part of the pilot")
	var engine: Mesh = StyleAModels.mesh_for("roof_tile")
	assert_not_null(engine)
	if engine != null:
		assert_true(engine.surface_get_material(0) is StandardMaterial3D)
	assert_not_null(StyleAModels.mesh_for("items/dev_bandage"))


func test_variants_swap_layers_without_touching_the_base_piece() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var base: Mesh = RealPilotEnv.mesh_for("buildings/villa_brick")
	var tile: Mesh = RealPilotEnv.mesh_for("buildings/villa_brick~tile")
	assert_not_null(base)
	assert_not_null(tile)
	if base == null or tile == null:
		return
	assert_ne(base, tile)
	assert_eq(tile.get_aabb(), base.get_aabb())
	var brick: int = RealPilotEnv.layer_of("brick")
	var ext_tile: int = RealPilotEnv.layer_of("ext_tile_s")
	assert_true(_layers_of(base, 0).has(brick) and not _layers_of(base, 0).has(ext_tile))
	assert_true(_layers_of(tile, 0).has(ext_tile) and not _layers_of(tile, 0).has(brick))
	assert_null(RealPilotEnv.mesh_for("buildings/villa_brick~nothing"))
	assert_not_null(RealPilotEnv.mesh_for("buildings/roof_villa~green"))


func test_corner_posts_stand_on_every_outer_corner() -> void:
	var building: MapBuildingDefinition = MapBuildingDefinition.new()
	building.building_id = "corner_test"
	building.origin_tile = Vector2i(10, 20)
	building.size_tiles = Vector2i(4, 3)
	var corners: Array[BuildingDecorLayout.Prop] = BuildingDecorLayout._corner_props("post", building, 1.0, Color.WHITE)
	assert_eq(corners.size(), 4)
	var places: Array[Vector3] = []
	for prop: BuildingDecorLayout.Prop in corners:
		places.append(prop.pose.origin)
		# The piece's +X +Z quadrant must point away from the footprint centre.
		var outward: Vector3 = prop.pose.basis * Vector3(1, 0, 1)
		assert_true(outward.dot(prop.pose.origin - Vector3(12.0, 0.0, 21.5)) > 0.0, str(prop.pose.origin))
	for wanted: Vector3 in [Vector3(10, 0, 20), Vector3(14, 0, 20), Vector3(14, 0, 23), Vector3(10, 0, 23)]:
		assert_true(places.has(wanted), str(wanted))
	building.cut_rects = [Rect2i(0, 0, 2, 1)]
	assert_eq(BuildingDecorLayout._corner_props("post", building, 1.0, Color.WHITE).size(), 5, "an L shape has five outer corners")


func test_house_kit_and_textures_stay_inside_the_budget() -> void:
	StyleAModels.use_environment_model_set(PILOT)
	var triangles: int = 0
	var surfaces: int = 0
	for asset: String in HOUSE_KIT:
		var mesh: Mesh = RealPilotEnv.mesh_for(asset)
		assert_not_null(mesh, asset)
		if mesh == null:
			continue
		triangles += _triangles(mesh)
		surfaces += mesh.get_surface_count()
	print("[measure] pilot house kit: %d triangles, %d surfaces in %d pieces, 1 shared material" % [triangles, surfaces, HOUSE_KIT.size()])
	assert_true(triangles <= MAX_HOUSE_KIT_TRIANGLES, "house kit triangles %d" % triangles)
	assert_eq(surfaces, HOUSE_KIT.size(), "one draw per piece, like Style A")
	assert_true(RealPilotEnv.layer_count() <= RealPilotEnv.MAX_LAYERS)
	assert_not_null(RealPilotEnv.opaque_material().get_shader_parameter(&"layers_tex"))
	assert_not_null(RealPilotEnv.cutout_material().get_shader_parameter(&"layers_tex"))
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
			assert_true(texture.get_width() == TEXTURE_PX and texture.get_height() == TEXTURE_PX, file + " is one array layer")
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
		# "busan": the details of the Busan map (BusanKit) have no Style A pieces; busan_real_visuals_test.
		if folder != "textures" and folder != "busan":
			found.append_array(_pilot_assets(path + folder + "/", prefix + folder + "/"))
	return found


func _layers_of(mesh: Mesh, surface: int) -> Dictionary[int, bool]:
	var layers: Dictionary[int, bool] = {}
	var arrays: Array = mesh.surface_get_arrays(surface)
	if arrays[Mesh.ARRAY_COLOR] != null:
		for color: Color in (arrays[Mesh.ARRAY_COLOR] as PackedColorArray):
			layers[roundi(color.a * 255.0)] = true
	return layers


func _check_layers(asset: String, mesh: Mesh, surface: int, limit: int) -> void:
	var layers: Dictionary[int, bool] = _layers_of(mesh, surface)
	assert_false(layers.is_empty(), asset + " carries its texture layers in the vertex colours")
	for layer: int in layers:
		assert_true(layer >= 0 and layer < limit, "%s layer %d" % [asset, layer])


func _triangles(mesh: Mesh) -> int:
	var total: int = 0
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		@warning_ignore("integer_division")
		total += indices.size() / 3 if not indices.is_empty() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total
