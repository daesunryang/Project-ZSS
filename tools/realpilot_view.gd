extends SceneTree
## Development tool for the step 2 character pilot (branch art-real-pilot).
## Renders comparison stills of the Style A (step 1) and pilot actors under the
## game's overcast mood, or measures GPU frame time for a zombie crowd.
## Not used by the game or the tests. Needs a real window (no --headless).
##
##   ZSS_REALPILOT_MODE  lineup | closeup | grip | firearm | street | strip | perf
##   ZSS_REALPILOT_ROWS  strip only: two rows as asset:clip, e.g. person:walk,zombie:walk
##   ZSS_REALPILOT_SET   style_a | realpilot   (street and perf only)
##   ZSS_REALPILOT_OUT   PNG path (stills) or text file path (perf)
##
## Example:
##   ZSS_REALPILOT_MODE=lineup ZSS_REALPILOT_OUT=C:/tmp/lineup.png \
##   "$GODOT" --path . --resolution 1600x900 --script res://tools/realpilot_view.gd

const MOOD_PATH: String = "res://data/tuning/environment_mood_settings.tres"
const WINDOW_SIZE: Vector2i = Vector2i(1600, 900)
# The sun of scenes/main/client_view.tscn.
const SUN_TRANSFORM: Transform3D = Transform3D(Vector3(0.777511, 0, 0.628869), Vector3(0.440923, 0.713027, -0.545141), Vector3(-0.448401, 0.701136, 0.554387), Vector3(0, 10, 0))
const GROUND_COLOR: Color = Color(0.17, 0.25, 0.17)
const ROAD_COLOR: Color = Color(0.20, 0.20, 0.215)
const STILL_FRAMES: int = 40
const POSE_FRAME: int = 4
const PERF_WARMUP_FRAMES: int = 120
const PERF_FRAMES: int = 240
const PERF_NEAR: int = 20
const PERF_FAR: int = 200

var _mode: String = "lineup"
var _out: String = ""
var _frame: int = 0
var _samples: PackedFloat64Array = []
var _triangles: PackedFloat64Array = []
var _draws: PackedFloat64Array = []
var _frames_ms: PackedFloat64Array = []
var _world: Node3D
var _camera: Camera3D
var _done: bool = false
# A new StyleAActor plays its idle on its first frame, so poses are set after that.
var _pending: Array[Dictionary] = []


func _initialize() -> void:
	_mode = OS.get_environment("ZSS_REALPILOT_MODE")
	_out = OS.get_environment("ZSS_REALPILOT_OUT")
	if _out.is_empty():
		push_error("[realpilot] ZSS_REALPILOT_OUT is not set")
		quit(1)
		return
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
	if _mode != "strip":
		_slab(Vector3(0, -0.05, 0), Vector3(400, 0.1, 400), GROUND_COLOR)
	var model_set: String = OS.get_environment("ZSS_REALPILOT_SET")
	match _mode:
		"lineup":
			_build_compare([-2.1, -0.85, 0.85, 2.0], Vector3(0, 1.0, 4.9), Vector3(0, 0.92, 0), 34.0)
		"closeup":
			_build_compare([-0.98, -0.40, 0.22, 0.70], Vector3(0, 1.56, 3.2), Vector3(0, 1.50, 0), 22.0)
		"grip":
			_build_grip()
		"firearm":
			_build_firearm()
		"street":
			_build_street(model_set)
		"strip":
			_build_strip(model_set)
		"perf":
			_build_perf(model_set)
		_:
			push_error("[realpilot] unknown ZSS_REALPILOT_MODE: " + _mode)
			quit(1)


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frame += 1
	if _frame == POSE_FRAME:
		_apply_pending()
	if _mode == "perf":
		return _measure()
	if _frame < STILL_FRAMES:
		return false
	var image: Image = root.get_texture().get_image()
	var result: Error = image.save_png(_out)
	print("[realpilot] saved ", _out, " ", image.get_size(), " result ", result)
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
	_frames_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	if _samples.size() < PERF_FRAMES:
		return false
	var line: String = "set=%s gpu_median_ms=%.3f gpu_p95_ms=%.3f frame_median_ms=%.3f frame_p95_ms=%.3f primitives_median=%d draw_calls_median=%d frames=%d adapter=%s" % [
		StyleAModels.actor_model_set(), _percentile(_samples, 0.5), _percentile(_samples, 0.95),
		_percentile(_frames_ms, 0.5), _percentile(_frames_ms, 0.95),
		int(_percentile(_triangles, 0.5)), int(_percentile(_draws, 0.5)), _samples.size(),
		RenderingServer.get_video_adapter_name()]
	print("[realpilot] ", line)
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


func _actor(model_set: String, asset: String, entity_id: String, at: Vector3, facing: float, clip: StringName = &"idle", seconds: float = 0.0, moving: bool = false, fraction: float = -1.0) -> StyleAActor:
	StyleAModels.use_actor_model_set(model_set)
	var actor: StyleAActor = StyleAActor.create(asset, entity_id)
	if actor == null:
		push_error("[realpilot] actor could not be created: %s/%s" % [model_set, asset])
		return null
	_world.add_child(actor)
	actor.position = at
	actor.rotation.y = facing
	var players: Array[Node] = actor.find_children("*", "AnimationPlayer", true, false)
	var player: AnimationPlayer = players[0] as AnimationPlayer
	if not player.has_animation(clip):
		push_warning("[realpilot] missing clip %s" % clip)
		return actor
	var at_seconds: float = player.get_animation(clip).length * fraction if fraction >= 0.0 else seconds
	_pending.append({"player": player, "clip": clip, "seconds": at_seconds, "moving": moving})
	return actor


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


## Step 1 person and zombie on the left, pilot person and zombie on the right.
func _build_compare(places: Array[float], eye: Vector3, target: Vector3, fov: float) -> void:
	_camera.fov = fov
	_camera.look_at_from_position(eye, target)
	_slab(Vector3(0, 0.0, 0), Vector3(30, 0.02, 30), Color(0.20, 0.22, 0.24))
	var cast: Array[PackedStringArray] = [
		["style_a", "person"], ["style_a", "zombie"], ["realpilot", "person"], ["realpilot", "zombie"]]
	for index: int in range(cast.size()):
		_actor(cast[index][0], cast[index][1], "realpilot_compare_%d" % index, Vector3(places[index], 0, 0), 0.0)


## F-17: pilot people at idle holding guns (ZSS_REALPILOT_GUNS, comma list) the way
## FirearmView shows them; with the photo-textured set the CC0 pieces are used.
func _build_firearm() -> void:
	StyleAModels.use_environment_model_set("realpilot")
	_camera.fov = 26.0
	_camera.look_at_from_position(Vector3(1.4, 1.55, 3.6), Vector3(0, 1.1, 0))
	_slab(Vector3(0, 0.0, 0), Vector3(30, 0.02, 30), Color(0.20, 0.22, 0.24))
	var guns: PackedStringArray = OS.get_environment("ZSS_REALPILOT_GUNS").split(",", false)
	for index: int in range(guns.size()):
		var x: float = (float(index) - float(guns.size() - 1) * 0.5) * 0.9
		var actor: StyleAActor = _actor("realpilot", "person", "realpilot_gun_%d" % index, Vector3(x, 0, 0), 0.5)
		actor.show_firearm(guns[index].strip_edges())


## The swing at its contact key with a server-style weapon ID: step 1 left, pilot right.
func _build_grip() -> void:
	_camera.fov = 30.0
	_camera.look_at_from_position(Vector3(1.9, 1.5, 3.4), Vector3(0, 1.05, 0))
	_slab(Vector3(0, 0.0, 0), Vector3(30, 0.02, 30), Color(0.20, 0.22, 0.24))
	# ZSS_REALPILOT_WEAPONS: optional comma list of two melee weapon IDs.
	var weapons: PackedStringArray = OS.get_environment("ZSS_REALPILOT_WEAPONS").split(",", false)
	if weapons.is_empty():
		weapons = ["melee_wooden_bat", "melee_fire_axe"]
	var index: int = 0
	for model_set: String in ["style_a", "realpilot"]:
		StyleAModels.use_environment_model_set(model_set)
		for weapon: String in weapons:
			var actor: StyleAActor = _actor(model_set, "person", "realpilot_grip_%d" % index, Vector3(-1.65 + float(index) * 1.1, 0, 0), 0.0)
			_pending.pop_back()
			actor.sync_pose(actor.position, PI, 1, 30.0, 4.0)
			actor.play_attack(StyleAActor.SWING, PI, weapon)
			actor.seek_swing_contact(8.0 / 24.0)
			actor.set_combat_hitstop(true)
			index += 1


## Six evenly spaced moments of one clip per row (two rows), seen from the front quarter.
func _build_strip(model_set: String) -> void:
	var style: String = model_set if not model_set.is_empty() else "realpilot"
	var rows: PackedStringArray = OS.get_environment("ZSS_REALPILOT_ROWS").split(",", false)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 4.9
	_camera.look_at_from_position(Vector3(0, -0.15, 12.0), Vector3(0, -0.15, 0))
	for row: int in range(mini(rows.size(), 2)):
		var asset: String = rows[row].get_slice(":", 0)
		var clip: StringName = StringName(rows[row].get_slice(":", 1))
		var floor_y: float = 0.25 - float(row) * 2.45
		_slab(Vector3(0, floor_y - 0.03, 0), Vector3(9.4, 0.06, 2.6), Color(0.22, 0.24, 0.26))
		for column: int in range(6):
			var at := Vector3((float(column) - 2.5) * 1.42, floor_y, 0)
			_actor(style, asset, "realpilot_strip", at, 0.6, clip, 0.0, false, float(column) / 6.0)


## A reconstructed house street from the Style A building pieces.
func _build_street(model_set: String) -> void:
	_camera.fov = 50.0
	_camera.look_at_from_position(Vector3(-0.8, 3.6, 12.6), Vector3(0.6, 1.0, 2.0))
	_slab(Vector3(13.0, 0.0, -10.0), Vector3(5.0, 0.02, 80.0), ROAD_COLOR)
	_slab(Vector3(-2.0, 0.0, 6.2), Vector3(22.0, 0.02, 1.6), ROAD_COLOR.lightened(0.04))
	_house(Vector3(-9.5, 0, -6.5), 9, 6, "buildings/house_siding", "buildings/roof_gable")
	_house(Vector3(2.5, 0, -14.0), 8, 5, "buildings/cabin_logs", "buildings/roof_gable_slate")
	_house(Vector3(18.0, 0, -12.0), 8, 5, "buildings/villa_brick", "buildings/roof_flat")
	for spot: Vector3 in [Vector3(-12.0, 0, 1.5), Vector3(1.5, 0, -6.0), Vector3(3.0, 0, -18.0), Vector3(22.0, 0, -4.0), Vector3(9.0, 0, -22.0)]:
		_piece("tree_conifer" if int(absf(spot.x)) % 2 == 0 else "tree_broadleaf", Transform3D(Basis.IDENTITY, spot))
	_piece("rock", Transform3D(Basis.from_scale(Vector3.ONE * 1.6), Vector3(0.6, 0, 4.6)))
	_piece("bush", Transform3D(Basis.IDENTITY, Vector3(-9.6, 0, 3.0)))
	var style: String = model_set if not model_set.is_empty() else "realpilot"
	_actor(style, "person", "realpilot_street_person", Vector3(-4.6, 0, 6.3), 0.35)
	_actor(style, "person", "realpilot_street_walker", Vector3(-1.2, 0, 7.4), -0.9, &"walk", 0.30)
	_actor(style, "zombie", "realpilot_street_zombie", Vector3(3.4, 0, 6.0), -0.5, &"walk", 0.45)
	_actor(style, "zombie", "realpilot_street_far", Vector3(7.5, 0, -1.0), -0.2, &"idle", 0.2)


## Twenty walking zombies near the camera and two hundred behind them.
func _build_perf(model_set: String) -> void:
	_camera.fov = 60.0
	_camera.look_at_from_position(Vector3(0, 1.7, 0), Vector3(0, 1.0, -10.0))
	var style: String = model_set if not model_set.is_empty() else "style_a"
	for index: int in range(PERF_NEAR):
		var at := Vector3((float(index % 10) - 4.5) * 1.3, 0, -8.0 - float(index / 10) * 3.0)
		_actor(style, "zombie", "perf_near_%d" % index, at, 0.0, &"walk", float(index) * 0.07, true)
	for index: int in range(PERF_FAR):
		var at := Vector3((float(index % 20) - 9.5) * 1.9, 0, -25.0 - float(index / 20) * 2.5)
		_actor(style, "zombie", "perf_far_%d" % index, at, 0.0, &"walk", float(index) * 0.05, true)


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


func _piece(asset: String, pose: Transform3D) -> void:
	var mesh: Mesh = StyleAModels.mesh_for(asset)
	if mesh == null:
		push_warning("[realpilot] missing piece " + asset)
		return
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.transform = pose
	_world.add_child(instance)


## One-metre wall modules around a footprint whose front faces +Z.
func _house(corner: Vector3, width: int, depth: int, siding: String, roof: String) -> void:
	for index: int in range(width):
		var x: float = corner.x + float(index) + 0.5
		var door: bool = index == width / 2
		var window: bool = index == 1 or index == width - 2
		_wall(Transform3D(Basis.IDENTITY, Vector3(x, 0, corner.z + float(depth))), siding, door, window)
		_wall(Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0, corner.z)), siding, false, window)
	for index: int in range(depth):
		var z: float = corner.z + float(index) + 0.5
		var window: bool = index == depth / 2
		_wall(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(corner.x, 0, z)), siding, false, window)
		_wall(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(corner.x + float(width), 0, z)), siding, false, window)
	var centre := corner + Vector3(float(width) * 0.5, 2.6, float(depth) * 0.5)
	var height: float = 2.4 if roof.contains("gable") else 1.0
	_piece(roof, Transform3D(Basis.from_scale(Vector3(float(width) + 0.7, height, float(depth) + 0.7)), centre))


func _wall(pose: Transform3D, siding: String, door: bool, window: bool) -> void:
	if door:
		_piece("dev_door", pose)
		_piece("door_leaf", pose * Transform3D(Basis.IDENTITY, Vector3(-0.368, 0, 0)))
		return
	_piece("window_wall" if window else "dev_wall", pose)
	_piece(siding + ("_window" if window else ""), pose)
