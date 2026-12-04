extends SceneTree
## Development tool of the step 2 furniture pass (branch art-real-furniture).
## Renders contact sheets of furniture pieces and small furnished rooms with
## the game's own meshes, shared pilot material and overcast mood, or measures
## GPU time in one of the rooms. Not used by the game or the tests. Needs a
## real window (no --headless).
##
##   ZSS_REALFURN_MODE    sheet | room | perf
##   ZSS_REALFURN_SET     style_a | realpilot        (default realpilot)
##   ZSS_REALFURN_OUT     PNG path (sheet, room) or text file path (perf)
##   ZSS_REALFURN_CAM     optional camera "ex,ey,ez;tx,ty,tz;fov"
## sheet:
##   ZSS_REALFURN_ASSETS  comma list of asset keys ("buildings/sofa,dev_crate")
##   ZSS_REALFURN_COLUMNS pieces per row (default 4)
##   ZSS_REALFURN_CELL    cell size in metres "x,z" (default: the largest piece)
##   ZSS_REALFURN_TURN    yaw of every piece in degrees (default 0)
##   ZSS_REALFURN_SEARCHED_FROM  pieces from this index on are drawn the way ContainerMarkers draws a
##                        searched container (a MultiMesh instance colour of white darkened by 0.28)
## room, perf:
##   ZSS_REALFURN_ROOM    home | shop | pharmacy | school | workshop | clinic | church | garage
##   ZSS_REALFURN_COPIES  perf only: how many copies of the room are drawn (default 1)
##
## Example:
##   ZSS_REALFURN_MODE=room ZSS_REALFURN_ROOM=home ZSS_REALFURN_OUT=D:/tmp/home.png \
##   "$GODOT" --path . --resolution 1600x900 --script res://tools/realfurn_view.gd

const MOOD_PATH: String = "res://data/tuning/environment_mood_settings.tres"
const WINDOW_SIZE: Vector2i = Vector2i(1600, 900)
# The sun of scenes/main/client_view.tscn.
const SUN_TRANSFORM: Transform3D = Transform3D(Vector3(0.777511, 0, 0.628869), Vector3(0.440923, 0.713027, -0.545141), Vector3(-0.448401, 0.701136, 0.554387), Vector3(0, 10, 0))
const SETTLE_FRAMES: int = 40
const PERF_WARMUP_FRAMES: int = 120
const PERF_FRAMES: int = 240
const STUDIO_GROUND: Color = Color(0.46, 0.47, 0.48)
const SHEET_GAP_M: float = 0.45
const WALL_HEIGHT_M: float = 2.4
const WALL: String = "dev_wall"
const PREFIX: String = "buildings/"
const KEY_SIZE: String = "size"
const KEY_FLOOR: String = "floor"
const KEY_ITEMS: String = "items"
const KEY_EYE: String = "eye"
const KEY_TARGET: String = "target"
const KEY_FOV: String = "fov"
## Rooms: x runs along the back wall (z = 0), +z is towards the camera. An item
## is [asset, x, z, yaw degrees]; yaw 0 puts its back to the back wall, 90 to
## the left wall (x = 0), -90 to the right wall.
const ROOMS: Dictionary = {
	"home": {KEY_SIZE: Vector2(6.0, 4.6), KEY_FLOOR: "floor_wood", KEY_EYE: Vector3(4.9, 2.5, 5.6), KEY_TARGET: Vector3(2.6, 0.55, 1.4), KEY_FOV: 58.0,
		KEY_ITEMS: [["sofa", 1.3, 0.47, 0.0], ["table", 3.9, 2.55, 0.0], ["chair", 3.5, 1.85, 0.0], ["chair", 4.3, 3.25, 180.0],
			["chair", 3.0, 2.6, 90.0], ["kitchen", 4.6, 0.4, 0.0], ["bed", 0.55, 2.9, 90.0], ["dev_cabinet", 2.75, 0.3, 0.0],
			["shelf", 5.72, 2.3, -90.0], ["dev_storage_box", 1.9, 3.9, 20.0], ["stacked_boxes", 5.2, 4.0, -70.0]]},
	"shop": {KEY_SIZE: Vector2(7.0, 5.4), KEY_FLOOR: "floor_tile", KEY_EYE: Vector3(6.3, 2.7, 6.6), KEY_TARGET: Vector3(3.0, 0.7, 1.8), KEY_FOV: 58.0,
		KEY_ITEMS: [["market_shelf", 1.3, 1.3, 0.0], ["market_shelf", 3.3, 1.3, 0.0], ["market_shelf", 1.3, 3.0, 0.0], ["market_shelf", 3.3, 3.0, 0.0],
			["checkout", 5.6, 3.4, -90.0], ["cart", 4.7, 4.5, 30.0], ["cart", 5.1, 1.2, -10.0], ["wall_display", 5.6, 0.28, 0.0],
			["display_case", 1.2, 4.7, 180.0], ["counter", 6.6, 1.3, -90.0], ["stacked_boxes", 0.5, 0.45, 0.0]]},
	"pharmacy": {KEY_SIZE: Vector2(5.6, 4.4), KEY_FLOOR: "floor_tile", KEY_EYE: Vector3(4.8, 2.4, 5.4), KEY_TARGET: Vector3(2.5, 0.8, 1.2), KEY_FOV: 56.0,
		KEY_ITEMS: [["medicine_shelf", 1.0, 0.28, 0.0], ["medicine_shelf", 2.8, 0.28, 0.0], ["medicine_shelf", 4.6, 0.28, 0.0],
			["pharmacy_counter", 2.6, 2.0, 0.0], ["display_case", 0.45, 2.6, 90.0], ["chair", 4.6, 3.2, -140.0], ["chair", 3.9, 3.6, 170.0],
			["dev_cabinet", 5.3, 1.6, -90.0]]},
	"school": {KEY_SIZE: Vector2(6.4, 6.0), KEY_FLOOR: "floor_wood", KEY_EYE: Vector3(5.9, 2.6, 7.0), KEY_TARGET: Vector3(2.9, 0.7, 2.0), KEY_FOV: 58.0,
		KEY_ITEMS: [["board", 2.2, 0.3, 0.0], ["desk", 4.9, 1.1, 0.0], ["school_desk", 1.2, 2.5, 180.0], ["school_desk", 2.5, 2.5, 180.0],
			["school_desk", 3.8, 2.5, 180.0], ["school_desk", 1.2, 4.1, 180.0], ["school_desk", 2.5, 4.1, 172.0], ["school_desk", 3.8, 4.1, 180.0],
			["lockers", 6.1, 3.2, -90.0], ["lockers", 6.1, 4.6, -90.0]]},
	"workshop": {KEY_SIZE: Vector2(7.4, 6.0), KEY_FLOOR: "floor_concrete", KEY_EYE: Vector3(6.6, 2.8, 7.2), KEY_TARGET: Vector3(3.2, 0.8, 2.0), KEY_FOV: 58.0,
		KEY_ITEMS: [["workbench", 1.3, 0.4, 0.0], ["tool_rack", 3.0, 0.3, 0.0], ["machine", 5.2, 1.0, 0.0], ["conveyor", 3.4, 3.2, 0.0],
			["drums", 6.6, 3.2, 0.0], ["lumber", 1.7, 4.9, 0.0], ["bricks", 0.6, 2.5, 90.0], ["hose_rack", 0.25, 3.8, 90.0],
			["dev_crate", 5.6, 4.8, 15.0], ["stacked_boxes", 6.7, 5.2, -90.0]]},
	"clinic": {KEY_SIZE: Vector2(6.0, 4.6), KEY_FLOOR: "floor_tile", KEY_EYE: Vector3(5.2, 2.5, 5.6), KEY_TARGET: Vector3(2.6, 0.7, 1.4), KEY_FOV: 58.0,
		KEY_ITEMS: [["clinic_bed", 1.0, 1.05, 0.0], ["curtain", 1.9, 1.2, 90.0], ["clinic_bed", 2.9, 1.05, 0.0], ["medicine_shelf", 4.9, 0.28, 0.0],
			["desk", 4.9, 2.9, 180.0], ["chair", 4.9, 3.6, 180.0], ["lockers", 0.3, 3.3, 90.0], ["bars", 3.4, 4.3, 0.0]]},
	"church": {KEY_SIZE: Vector2(6.4, 6.4), KEY_FLOOR: "floor_wood", KEY_EYE: Vector3(5.8, 2.6, 7.4), KEY_TARGET: Vector3(3.0, 0.6, 2.2), KEY_FOV: 58.0,
		KEY_ITEMS: [["altar", 3.2, 0.6, 0.0], ["pew", 1.8, 2.4, 180.0], ["pew", 4.6, 2.4, 180.0], ["pew", 1.8, 3.7, 180.0],
			["pew", 4.6, 3.7, 176.0], ["pew", 1.8, 5.0, 180.0], ["cabin_stove", 5.9, 0.5, 0.0], ["trailer_bed", 1.0, 0.42, 0.0]]},
	"garage": {KEY_SIZE: Vector2(9.0, 7.0), KEY_FLOOR: "floor_concrete", KEY_EYE: Vector3(8.6, 3.2, 8.6), KEY_TARGET: Vector3(4.0, 0.9, 2.6), KEY_FOV: 60.0,
		KEY_ITEMS: [["repair_car", 2.6, 1.6, 0.0], ["fire_engine", 6.4, 2.6, 0.0], ["pump", 4.6, 5.4, 0.0], ["hay_bales", 1.4, 4.2, 0.0],
			["pen", 1.4, 5.6, 180.0], ["trailer_kitchen", 4.6, 0.32, 0.0], ["trailer_table", 3.4, 4.2, 0.0], ["workbench", 8.6, 5.2, -90.0],
			["tool_rack", 0.25, 2.6, 90.0]]},
}

var _mode: String = "sheet"
var _out: String = ""
var _frame: int = 0
var _world: Node3D
var _camera: Camera3D
var _done: bool = false
var _pieces: int = 0
var _mesh_triangles: int = 0
var _samples: PackedFloat64Array = []
var _triangles: PackedFloat64Array = []
var _draws: PackedFloat64Array = []


func _initialize() -> void:
	_mode = OS.get_environment("ZSS_REALFURN_MODE")
	_out = OS.get_environment("ZSS_REALFURN_OUT")
	if _out.is_empty():
		push_error("[realfurn] ZSS_REALFURN_OUT is not set")
		quit(1)
		return
	var env_set: String = OS.get_environment("ZSS_REALFURN_SET")
	StyleAModels.use_environment_model_set(env_set if not env_set.is_empty() else ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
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
	sun.directional_shadow_max_distance = 40.0
	mood.apply_to_sun(sun)
	_world.add_child(sun)
	_camera = Camera3D.new()
	_world.add_child(_camera)
	_camera.make_current()
	match _mode:
		"sheet":
			_build_sheet()
		"room", "perf":
			_build_rooms()
		_:
			push_error("[realfurn] unknown ZSS_REALFURN_MODE: " + _mode)
			quit(1)
			return
	_apply_camera_override()


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frame += 1
	if _mode == "perf":
		return _measure()
	if _frame < SETTLE_FRAMES:
		return false
	var image: Image = root.get_texture().get_image()
	var result: Error = image.save_png(_out)
	print("[realfurn] saved %s %s result %d, %d pieces, %d mesh triangles" % [_out, image.get_size(), result, _pieces, _mesh_triangles])
	_done = true
	return true


func _measure() -> bool:
	var viewport: RID = root.get_viewport_rid()
	if _frame == 1:
		RenderingServer.viewport_set_measure_render_time(viewport, true)
	if _frame <= PERF_WARMUP_FRAMES:
		return false
	_samples.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
	_triangles.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	_draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	if _samples.size() < PERF_FRAMES:
		return false
	var line: String = "env=%s room=%s copies=%s pieces=%d mesh_triangles=%d gpu_ms median=%.3f p95=%.3f frame_triangles=%d draws=%d texture_mem_mb=%.1f frames=%d adapter=%s" % [
		StyleAModels.environment_model_set(), OS.get_environment("ZSS_REALFURN_ROOM"), OS.get_environment("ZSS_REALFURN_COPIES"),
		_pieces, _mesh_triangles, _percentile(_samples, 0.5), _percentile(_samples, 0.95),
		int(_percentile(_triangles, 0.5)), int(_percentile(_draws, 0.5)),
		float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0,
		_samples.size(), RenderingServer.get_video_adapter_name()]
	print("[realfurn] ", line)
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


# ------------------------------------------------------------ sheet

func _build_sheet() -> void:
	var assets: PackedStringArray = OS.get_environment("ZSS_REALFURN_ASSETS").split(",", false)
	var columns: int = maxi(1, int(OS.get_environment("ZSS_REALFURN_COLUMNS")) if not OS.get_environment("ZSS_REALFURN_COLUMNS").is_empty() else 4)
	var turn: float = deg_to_rad(float(OS.get_environment("ZSS_REALFURN_TURN")))
	var meshes: Array[Mesh] = []
	var cell: Vector2 = Vector2(0.6, 0.6)
	var tallest: float = 0.5
	for asset: String in assets:
		var mesh: Mesh = StyleAModels.mesh_for(asset.strip_edges())
		meshes.append(mesh)
		if mesh == null:
			push_warning("[realfurn] missing piece " + asset)
			continue
		var bounds: AABB = mesh.get_aabb()
		var reach: float = maxf(bounds.size.x, bounds.size.z) if turn != 0.0 else bounds.size.x
		cell.x = maxf(cell.x, reach)
		cell.y = maxf(cell.y, maxf(bounds.size.x, bounds.size.z) if turn != 0.0 else bounds.size.z)
		tallest = maxf(tallest, bounds.end.y)
	var wanted: PackedStringArray = OS.get_environment("ZSS_REALFURN_CELL").split(",", false)
	if wanted.size() == 2:
		cell = Vector2(float(wanted[0]), float(wanted[1]))
	cell += Vector2.ONE * SHEET_GAP_M
	var rows: int = ceili(float(assets.size()) / float(columns))
	for index: int in range(assets.size()):
		var mesh: Mesh = meshes[index]
		if mesh == null:
			continue
		var bounds: AABB = mesh.get_aabb()
		var middle: Vector3 = bounds.get_center()
		var at := Vector3((float(index % columns) + 0.5) * cell.x, 0.0, (float(index / columns) + 0.5) * cell.y)
		var basis := Basis(Vector3.UP, turn)
		var searched_from: String = OS.get_environment("ZSS_REALFURN_SEARCHED_FROM")
		if not searched_from.is_empty() and index >= int(searched_from):
			_add_searched(mesh, Transform3D(basis, at - basis * Vector3(middle.x, 0.0, middle.z)))
		else:
			_add_mesh(mesh, Transform3D(basis, at - basis * Vector3(middle.x, 0.0, middle.z)))
		var label := Label3D.new()
		label.text = "%s  %d" % [assets[index].get_file(), _triangles_of(mesh)]
		label.font_size = 36
		label.pixel_size = 0.004
		label.modulate = Color(0.05, 0.05, 0.05)
		label.outline_modulate = Color(1, 1, 1, 0.0)
		label.rotation.x = -PI * 0.5
		label.position = at + Vector3(0.0, 0.004, cell.y * 0.5 - 0.09)
		_world.add_child(label)
	var width: float = cell.x * float(columns)
	var depth: float = cell.y * float(rows)
	_slab(Vector3(width * 0.5, -0.05, depth * 0.5), Vector3(width + 40.0, 0.1, depth + 40.0), STUDIO_GROUND)
	_camera.fov = 34.0
	var reach: float = maxf(width * 0.80, depth * 1.12) + tallest * 0.6
	_camera.look_at_from_position(Vector3(width * 0.5 + reach * 0.20, reach * 0.86, depth + reach * 0.50),
		Vector3(width * 0.5, tallest * 0.25, depth * 0.52))


# ------------------------------------------------------------ rooms

func _build_rooms() -> void:
	var room_name: String = OS.get_environment("ZSS_REALFURN_ROOM")
	if not ROOMS.has(room_name):
		push_error("[realfurn] unknown ZSS_REALFURN_ROOM: " + room_name)
		quit(1)
		return
	var room: Dictionary = ROOMS[room_name]
	var size: Vector2 = room[KEY_SIZE]
	var copies: int = maxi(1, int(OS.get_environment("ZSS_REALFURN_COPIES"))) if _mode == "perf" else 1
	for copy: int in range(copies):
		_build_room(room, Vector3(0.0, 0.0, -float(copy) * (size.y + 0.4)))
	_slab(Vector3(size.x * 0.5, -0.08, size.y * 0.5), Vector3(size.x + 60.0, 0.1, size.y + 60.0), STUDIO_GROUND)
	_camera.fov = room[KEY_FOV]
	_camera.look_at_from_position(room[KEY_EYE], room[KEY_TARGET])


func _build_room(room: Dictionary, origin: Vector3) -> void:
	var size: Vector2 = room[KEY_SIZE]
	var floor_mesh: Mesh = StyleAModels.mesh_for(PREFIX + str(room[KEY_FLOOR]))
	if floor_mesh != null:
		var bounds: AABB = floor_mesh.get_aabb()
		var scale := Vector3(size.x / bounds.size.x, 1.0, size.y / bounds.size.z)
		_add_mesh(floor_mesh, Transform3D(Basis.from_scale(scale), origin + Vector3(-bounds.position.x * scale.x, 0.0, -bounds.position.z * scale.z)))
	var wall: Mesh = StyleAModels.mesh_for(WALL)
	if wall != null:
		var bounds: AABB = wall.get_aabb()
		var tall: float = WALL_HEIGHT_M / bounds.size.y
		# Back wall along x, then the two side walls along z. The back wall runs past both ends by
		# one wall thickness so the corners are closed (round 2: they used to meet on a line only).
		_add_mesh(wall, Transform3D(Basis.from_scale(Vector3((size.x + bounds.size.z * 2.0) / bounds.size.x, tall, 1.0)), origin + Vector3(size.x * 0.5, 0.0, -bounds.size.z * 0.5)))
		for side: float in [0.0, 1.0]:
			var basis: Basis = Basis(Vector3.UP, PI * 0.5).scaled_local(Vector3(size.y / bounds.size.x, tall, 1.0))
			_add_mesh(wall, Transform3D(basis, origin + Vector3(size.x * side + (side - 0.5) * bounds.size.z, 0.0, size.y * 0.5)))
	for item: Array in room[KEY_ITEMS]:
		var asset: String = str(item[0])
		var mesh: Mesh = StyleAModels.mesh_for(asset if asset.begins_with("dev_") else PREFIX + asset)
		if mesh == null:
			push_warning("[realfurn] missing piece " + asset)
			continue
		_add_mesh(mesh, Transform3D(Basis(Vector3.UP, deg_to_rad(float(item[3]))), origin + Vector3(float(item[1]), 0.0, float(item[2]))))


func _apply_camera_override() -> void:
	var text: String = OS.get_environment("ZSS_REALFURN_CAM")
	var parts: PackedStringArray = text.split(";")
	if text.is_empty() or parts.size() < 2:
		return
	_camera.look_at_from_position(_vector(parts[0]), _vector(parts[1]))
	if parts.size() > 2:
		_camera.fov = float(parts[2])


static func _vector(text: String) -> Vector3:
	var numbers: PackedStringArray = text.split(",")
	return Vector3(float(numbers[0]), float(numbers[1]), float(numbers[2])) if numbers.size() == 3 else Vector3.ZERO


static func _triangles_of(mesh: Mesh) -> int:
	var total: int = 0
	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		total += (indices as PackedInt32Array).size() / 3 if indices != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


func _add_mesh(mesh: Mesh, pose: Transform3D) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.transform = pose
	_world.add_child(instance)
	_pieces += 1
	_mesh_triangles += _triangles_of(mesh)


## One piece as ContainerMarkers batches a searched container of the pilot set.
func _add_searched(mesh: Mesh, pose: Transform3D) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = 1
	multimesh.set_instance_transform(0, pose)
	multimesh.set_instance_color(0, Color.WHITE.darkened(0.28))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	_world.add_child(instance)
	_pieces += 1
	_mesh_triangles += _triangles_of(mesh)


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
