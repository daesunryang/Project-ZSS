extends SceneTree
## Development tool for the step 2 environment pilot (branch art-real-env).
## Renders stills of Style A or pilot building / ground / tree pieces under the
## game's overcast mood, or measures GPU frame time in a generated town.
## Not used by the game or the tests. Needs a real window (no --headless).
##
##   ZSS_REALENV_MODE     pieces | town | perf
##   ZSS_REALENV_SET      style_a | realpilot      environment pieces (default realpilot)
##   ZSS_REALENV_ACTORS   style_a | realpilot      people and zombies (default: same as SET)
##   ZSS_REALENV_OUT      PNG path (stills) or text file path (perf)
##   ZSS_REALENV_NORMALS  1 = pilot normal maps on
##   ZSS_REALENV_CAM      optional camera "ex,ey,ez;tx,ty,tz;fov" (town: relative to the chosen house door)
## pieces:
##   ZSS_REALENV_ASSETS   comma list of asset keys, each optionally ":sx*sy*sz"
##                        e.g. buildings/house_siding:4*1*1,buildings/roof_gable:8*2*6,tree_broadleaf
##   ZSS_REALENV_COMPARE  1 = also draw the Style A piece behind each pilot piece
## town (a real generated town cell, the game's own streaming code):
##   ZSS_REALENV_VIEW     street | house | top     camera preset (default street)
##   ZSS_REALENV_HOUSE    building type looked for (default house)
##   ZSS_REALENV_PICK     which matching building, 0 = first (default 0)
##
## Example:
##   ZSS_REALENV_MODE=town ZSS_REALENV_VIEW=street ZSS_REALENV_SET=realpilot ZSS_REALENV_OUT=C:/tmp/street.png \
##   "$GODOT" --path . --resolution 1600x900 --script res://tools/realenv_view.gd

const MOOD_PATH: String = "res://data/tuning/environment_mood_settings.tres"
const WINDOW_SIZE: Vector2i = Vector2i(1600, 900)
# The sun of scenes/main/client_view.tscn.
const SUN_TRANSFORM: Transform3D = Transform3D(Vector3(0.777511, 0, 0.628869), Vector3(0.440923, 0.713027, -0.545141), Vector3(-0.448401, 0.701136, 0.554387), Vector3(0, 10, 0))
const SEED: int = 777
const CELL_M: float = 50.0
const HALF_M: float = 2000.0
const MODULE_M: float = 1.0
const BUILD_FRAMES: int = 300
const SETTLE_FRAMES: int = 30
const PIECES_FRAMES: int = 40
const PERF_WARMUP_FRAMES: int = 120
const PERF_FRAMES: int = 240
const PERF_NEAR: int = 20
const PERF_FAR: int = 200
const WALL_RADIUS_CELLS: int = 1
const DOOR_HINGE_M: float = -0.37
const PIECE_GAP_M: float = 0.8
const COMPARE_BACK_M: float = 5.0
const STUDIO_GROUND: Color = Color(0.42, 0.44, 0.46)

var _mode: String = "pieces"
var _out: String = ""
var _frame: int = 0
var _ready_frame: int = -1
var _world: Node3D
var _camera: Camera3D
var _done: bool = false
var _terrain_visuals: TerrainVisuals
var _focus: Vector3 = Vector3.ZERO
var _samples: PackedFloat64Array = []
var _triangles: PackedFloat64Array = []
var _draws: PackedFloat64Array = []
var _frames_ms: PackedFloat64Array = []
var _pending: Array[Dictionary] = []


func _initialize() -> void:
	_mode = OS.get_environment("ZSS_REALENV_MODE")
	_out = OS.get_environment("ZSS_REALENV_OUT")
	if _out.is_empty():
		push_error("[realenv] ZSS_REALENV_OUT is not set")
		quit(1)
		return
	var env_set: String = OS.get_environment("ZSS_REALENV_SET")
	if env_set.is_empty():
		env_set = ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT
	var actor_set: String = OS.get_environment("ZSS_REALENV_ACTORS")
	RealPilotEnv.set_normal_maps(OS.get_environment("ZSS_REALENV_NORMALS") == "1")
	StyleAModels.use_environment_model_set(env_set)
	StyleAModels.use_actor_model_set(actor_set if not actor_set.is_empty() else env_set)
	DisplayServer.window_set_size(WINDOW_SIZE)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_world = Node3D.new()
	root.add_child(_world)
	var mood: EnvironmentMoodSettings = load(MOOD_PATH) as EnvironmentMoodSettings
	var environment := WorldEnvironment.new()
	environment.environment = mood
	_world.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.transform = SUN_TRANSFORM
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 64.0
	mood.apply_to_sun(sun)
	_world.add_child(sun)
	_camera = Camera3D.new()
	_world.add_child(_camera)
	_camera.make_current()
	match _mode:
		"pieces":
			_build_pieces()
		"town", "perf":
			_build_town()
		_:
			push_error("[realenv] unknown ZSS_REALENV_MODE: " + _mode)
			quit(1)


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frame += 1
	if _terrain_visuals != null and _ready_frame < 0:
		_terrain_visuals.update(_focus)
		_terrain_visuals.update_building_decor(_focus, true)
		var decor_done: bool = _terrain_visuals.pending_count() == 0 and _frame > SETTLE_FRAMES
		if decor_done and _frame > BUILD_FRAMES:
			_ready_frame = _frame
			_apply_pending()
		return false
	if _mode == "perf":
		return _measure(_frame - _ready_frame)
	var waited: int = _frame - _ready_frame if _ready_frame >= 0 else _frame
	if _ready_frame < 0 and _frame == 4:
		_apply_pending()
	if waited < (SETTLE_FRAMES if _ready_frame >= 0 else PIECES_FRAMES):
		return false
	var image: Image = root.get_texture().get_image()
	var result: Error = image.save_png(_out)
	print("[realenv] saved ", _out, " ", image.get_size(), " result ", result)
	_done = true
	return true


func _measure(frame: int) -> bool:
	var viewport: RID = root.get_viewport_rid()
	if frame == 1:
		RenderingServer.viewport_set_measure_render_time(viewport, true)
	if frame <= PERF_WARMUP_FRAMES:
		return false
	_samples.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
	_frames_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
	_triangles.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	_draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	if _samples.size() < PERF_FRAMES:
		return false
	var line: String = "env=%s actors=%s normals=%s gpu_ms median=%.3f p95=%.3f cpu_render_ms median=%.3f triangles=%d draws=%d texture_mem_mb=%.1f frames=%d adapter=%s" % [
		StyleAModels.environment_model_set(), StyleAModels.actor_model_set(), str(RealPilotEnv.use_normal_maps),
		_percentile(_samples, 0.5), _percentile(_samples, 0.95), _percentile(_frames_ms, 0.5),
		int(_percentile(_triangles, 0.5)), int(_percentile(_draws, 0.5)),
		float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0,
		_samples.size(), RenderingServer.get_video_adapter_name()]
	print("[realenv] ", line)
	var file: FileAccess = FileAccess.open(_out, FileAccess.WRITE)
	if file != null:
		file.store_line(line)
		file.close()
	_done = true
	return true


static func _percentile(values: PackedFloat64Array, fraction: float) -> float:
	var sorted: PackedFloat64Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(int(round(fraction * float(sorted.size() - 1))), 0, sorted.size() - 1)]


# ------------------------------------------------------------ pieces

func _build_pieces() -> void:
	var compare: bool = OS.get_environment("ZSS_REALENV_COMPARE") == "1"
	var entries: PackedStringArray = OS.get_environment("ZSS_REALENV_ASSETS").split(",", false)
	var wanted_set: String = StyleAModels.environment_model_set()
	var cursor: float = 0.0
	var tallest: float = 1.0
	var deepest: float = 1.0
	for entry: String in entries:
		var asset: String = entry.get_slice(":", 0).strip_edges()
		var scale: Vector3 = Vector3.ONE
		if entry.contains(":"):
			var numbers: PackedStringArray = entry.get_slice(":", 1).split("*")
			if numbers.size() == 3:
				scale = Vector3(float(numbers[0]), float(numbers[1]), float(numbers[2]))
		StyleAModels.use_environment_model_set(wanted_set)
		var mesh: Mesh = StyleAModels.mesh_for(asset)
		if mesh == null:
			push_warning("[realenv] missing piece " + asset)
			continue
		var bounds: AABB = mesh.get_aabb()
		var size: Vector3 = bounds.size * scale
		var at := Vector3(cursor - bounds.position.x * scale.x, 0.0, 0.0)
		_add_mesh(mesh, Transform3D(Basis.from_scale(scale), at))
		print("[realenv] %s surfaces=%d aabb=%s" % [asset, mesh.get_surface_count(), bounds])
		if compare and wanted_set != ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A:
			StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)
			var plain: Mesh = StyleAModels.mesh_for(asset)
			if plain != null:
				_add_mesh(plain, Transform3D(Basis.from_scale(scale), at + Vector3(0, 0, -COMPARE_BACK_M - size.z)))
				print("[realenv] %s style_a aabb=%s" % [asset, plain.get_aabb()])
		cursor += size.x + PIECE_GAP_M
		tallest = maxf(tallest, size.y + bounds.position.y * scale.y)
		deepest = maxf(deepest, size.z)
	StyleAModels.use_environment_model_set(wanted_set)
	var width: float = maxf(cursor - PIECE_GAP_M, 1.0)
	_slab(Vector3(width * 0.5, -0.05, 0), Vector3(width + 60.0, 0.1, 80.0), STUDIO_GROUND)
	_camera.fov = 40.0
	var reach: float = maxf(width * 0.62, tallest * 1.3) + deepest * 0.5
	var eye := Vector3(width * 0.5 - reach * 0.3, tallest * 0.7 + reach * 0.22, reach)
	var target := Vector3(width * 0.5, tallest * 0.45, -COMPARE_BACK_M * 0.5 if compare else 0.0)
	_camera.look_at_from_position(eye, target)
	_apply_camera_override(Vector3.ZERO, 0.0)


# ------------------------------------------------------------ town

func _build_town() -> void:
	var cells: WorldCellSettings = WorldCellSettings.new()
	cells.cell_size_m = CELL_M
	cells.bounds_min_m = Vector2.ONE * -HALF_M
	cells.bounds_max_m = Vector2.ONE * HALF_M
	var map: ClientWorldMap = ClientWorldMap.new()
	map.apply(ClientWorldMap.describe(WorldCellGrid.new(cells)))
	var source: ProceduralMapGenerator = ProceduralMapGenerator.new(ProceduralMapSettings.load_or_null(), SEED,
		CELL_M, cells.bounds_min_m, cells.bounds_max_m, HALF_M, MODULE_M)
	var terrain: ClientTerrain = ClientTerrain.new()
	terrain.bind_map(map)
	terrain.apply(ClientTerrain.describe({
		ClientTerrain.KEY_WORLD_SEED: str(SEED),
		ClientTerrain.KEY_GENERATOR_VERSION: ProceduralMapGenerator.GENERATOR_VERSION,
		ClientTerrain.KEY_LEGACY_CELLS: PackedStringArray(),
		ClientTerrain.KEY_LEGACY_CELLS_2: PackedStringArray(),
		ClientTerrain.KEY_HALF_EXTENT: HALF_M,
		ClientTerrain.KEY_MODULE: MODULE_M,
		ClientTerrain.KEY_FINGERPRINT: source.layout_fingerprint(),
	}))
	var generator: ProceduralMapGenerator = terrain.generator()
	var wanted_type: String = OS.get_environment("ZSS_REALENV_HOUSE")
	if wanted_type.is_empty():
		wanted_type = "house"
	var pick: int = int(OS.get_environment("ZSS_REALENV_PICK"))
	var chosen: ProceduralBuilding = null
	var chosen_cell: Vector2i = Vector2i.ZERO
	var matches: int = 0
	for cell: Vector2i in _town_cells(generator):
		for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
			if building.definition.building_type == wanted_type:
				if matches == pick:
					chosen = building
					chosen_cell = cell
				matches += 1
		if chosen != null:
			break
	if chosen == null:
		push_error("[realenv] no %s (pick %d) in the generated towns" % [wanted_type, pick])
		quit(1)
		return
	var door: Dictionary = MapBuildingPlan.door_piece(chosen.definition)
	var door_tile: Vector2i = door[MapBuildingPlan.KEY_TILE]
	var side: int = door[MapBuildingPlan.KEY_ROTATION]
	var outward: Vector2 = Vector2(StructureGrid.SIDE_DIRECTIONS[side])
	var door_at := Vector3((float(door_tile.x) + 0.5 + outward.x * 0.5) * MODULE_M, 0.0, (float(door_tile.y) + 0.5 + outward.y * 0.5) * MODULE_M)
	var yaw: float = atan2(outward.x, outward.y)
	_focus = door_at + Vector3(outward.x, 0, outward.y) * 6.0
	print("[realenv] %s %s in cell %s, door %s facing side %d, district %d" % [wanted_type, chosen.definition.building_id,
		chosen_cell, door_at, side, generator.plan_cell(chosen_cell).district])
	var looks: TerrainPresentationSettings = TerrainPresentationSettings.load_or_default()
	var map_root := Node3D.new()
	_world.add_child(map_root)
	var map_visuals: WorldMapVisuals = WorldMapVisuals.new(map_root, ClientPresentationSettings.load_or_default())
	map_visuals.sync(map)
	_terrain_visuals = TerrainVisuals.new(_world, looks)
	_terrain_visuals.bind(terrain)
	_terrain_visuals.enable_building_decor(map, null, MODULE_M)
	set_meta(&"keep", [map, terrain, map_visuals])
	var center: Vector2i = TerrainPresentation.cell_of(_focus, CELL_M)
	for cell: Vector2i in TerrainPresentation.wanted_cells(center, WALL_RADIUS_CELLS, generator.min_cell(), generator.max_cell()):
		for building: ProceduralBuilding in generator.plan_cell(cell).buildings:
			_add_walls(building)
	var frame: Transform3D = Transform3D(Basis(Vector3.UP, yaw), door_at)
	# Camera presets are in the door's frame: +Z leaves the house, +X runs along the wall.
	_camera.fov = 60.0
	match OS.get_environment("ZSS_REALENV_VIEW"):
		"house":
			_look(frame, Vector3(3.2, 2.3, 7.5), Vector3(-0.6, 1.5, 0.0))
		"top":
			# The game camera at its farthest (10 m) and steepest (-1.2 rad) orbit.
			_look(frame, Vector3(0.0, 1.5 + 10.0 * sin(1.2), 4.0 + 10.0 * cos(1.2)), Vector3(0.0, 1.5, 4.0))
		_:
			_look(frame, Vector3(-9.0, 3.4, 13.0), Vector3(1.5, 1.2, 1.0))
	_apply_camera_override(door_at, yaw)
	if _mode == "perf":
		_look(frame, Vector3(0.0, 1.7, 26.0), Vector3(0.0, 1.0, 6.0))
		for index: int in range(PERF_NEAR):
			var at := frame * Vector3((float(index % 10) - 4.5) * 1.3, 0, 16.0 - float(index / 10) * 3.0)
			_actor("zombie", "perf_near_%d" % index, at, yaw, &"walk", float(index) * 0.07, true)
		for index: int in range(PERF_FAR):
			var at := frame * Vector3((float(index % 20) - 9.5) * 1.9, 0, 1.5 - float(index / 20) * 2.5)
			_actor("zombie", "perf_far_%d" % index, at, yaw, &"walk", float(index) * 0.05, true)
	else:
		_actor("person", "realenv_person", frame * Vector3(-1.4, 0, 3.2), yaw + 0.5)
		_actor("person", "realenv_walker", frame * Vector3(1.8, 0, 5.4), yaw - 1.9, &"walk", 0.30)
		_actor("zombie", "realenv_zombie", frame * Vector3(4.6, 0, 4.0), yaw - 1.4, &"walk", 0.45)
		_actor("zombie", "realenv_far", frame * Vector3(-5.5, 0, 8.5), yaw + 2.2, &"idle", 0.2)


func _town_cells(generator: ProceduralMapGenerator) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var low: Vector2i = generator.min_cell()
	var high: Vector2i = generator.max_cell()
	for x: int in range(low.x, high.x + 1):
		for z: int in range(low.y, high.y + 1):
			var cell := Vector2i(x, z)
			if generator.district_of(cell) != ProceduralMapGenerator.District.NONE and absi(x) + absi(z) > 6:
				cells.append(cell)
	return cells


## The server's wall, window and door structures of one building, drawn the way StructureVisuals draws them.
func _add_walls(building: ProceduralBuilding) -> void:
	var grid: StructureGrid = StructureGrid.new(MODULE_M)
	for piece: Dictionary in building.pieces(false):
		var definition_id: String = piece[MapBuildingPlan.KEY_DEFINITION_ID]
		if definition_id.contains("floor"):
			continue
		var mesh: Mesh = StyleAModels.mesh_for(definition_id)
		if mesh == null:
			continue
		var slot: Vector3i = StructureGrid.slot_of(StructureDefinition.Placement.EDGE, piece[MapBuildingPlan.KEY_TILE], piece[MapBuildingPlan.KEY_ROTATION])
		var yaw: float = PI * 0.5 if slot.z == StructureGrid.Layer.EDGE_LOW_X else 0.0
		var pose := Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(MODULE_M, 1.0, MODULE_M)), grid.slot_anchor(slot))
		_add_mesh(mesh, pose)
		if definition_id.contains("door"):
			var leaf: Mesh = StyleAModels.mesh_for("door_leaf")
			if leaf != null:
				_add_mesh(leaf, pose * Transform3D(Basis.IDENTITY, Vector3(DOOR_HINGE_M, 0, 0)))


func _look(frame: Transform3D, eye: Vector3, target: Vector3) -> void:
	_camera.look_at_from_position(frame * eye, frame * target)


func _apply_camera_override(origin: Vector3, yaw: float) -> void:
	var text: String = OS.get_environment("ZSS_REALENV_CAM")
	if text.is_empty():
		return
	var parts: PackedStringArray = text.split(";")
	if parts.size() < 2:
		return
	var frame := Transform3D(Basis(Vector3.UP, yaw), origin)
	_camera.look_at_from_position(frame * _vector(parts[0]), frame * _vector(parts[1]))
	if parts.size() > 2:
		_camera.fov = float(parts[2])


static func _vector(text: String) -> Vector3:
	var numbers: PackedStringArray = text.split(",")
	return Vector3(float(numbers[0]), float(numbers[1]), float(numbers[2])) if numbers.size() == 3 else Vector3.ZERO


func _actor(asset: String, entity_id: String, at: Vector3, facing: float, clip: StringName = &"idle", seconds: float = 0.0, moving: bool = false) -> void:
	var actor: StyleAActor = StyleAActor.create(asset, entity_id)
	if actor == null:
		push_error("[realenv] actor could not be created: " + asset)
		return
	_world.add_child(actor)
	actor.position = at
	actor.rotation.y = facing
	var players: Array[Node] = actor.find_children("*", "AnimationPlayer", true, false)
	var player: AnimationPlayer = players[0] as AnimationPlayer
	if player.has_animation(clip):
		_pending.append({"player": player, "clip": clip, "seconds": seconds, "moving": moving})


func _apply_pending() -> void:
	for entry: Dictionary in _pending:
		var player: AnimationPlayer = entry["player"]
		player.speed_scale = 1.0
		player.play(entry["clip"], 0.0)
		player.seek(entry["seconds"], true)
		# A paused player drops the sought pose. A stopped clock keeps it.
		if not entry["moving"]:
			player.speed_scale = 0.0
	_pending.clear()


func _add_mesh(mesh: Mesh, pose: Transform3D) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.transform = pose
	_world.add_child(instance)


func _slab(at: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	_world.add_child(instance)
