extends SceneTree
## Development tool: tools/capture_view.gd plus walking, the orbit camera
## and a free camera. Runs the game's main scene in a real window as a
## client, walks the local player by pressing the game's own input actions
## (the server still decides every step), and saves what the game's own
## viewport shows as PNG files. It captures only the game window, never the
## desktop. Not used by the game or the tests. Made for the Busan map
## screenshots (notes/busan-phase0.md §6), usable on any map.
##
## Settings come from environment variables so they never mix with the
## game's own command-line arguments (LaunchConfig):
##   ZSS_CAPTURE_PATH    a file path; PNG files are saved in its directory
##   ZSS_CAPTURE_SCRIPT  semicolon-separated steps (below)
##
## Steps:
##   ready[:cells]            wait until the terrain of this many cells is drawn (default 20)
##   wait:120                 wait this many rendered frames
##   sleep:2.5                wait this many seconds
##   press:action             press an input action and release it on the next frame
##   hold:action:120          hold an input action for this many frames
##   cam:yaw,pitch,distance   set the orbit camera (radians, metres)
##   face:x,z                 turn the orbit camera so that it looks toward a world point
##   goto:x,z[,seconds]       sprint in a straight line toward a world point, until it
##                            is nearer than 1.5 m, the time is over (default 40 s) or
##                            the player has not moved for 3 s (logged as "stuck")
##   eye:x,y,z,tx,ty,tz[,fov] look from a free camera (world metres) at a point
##   eyerel:x,y,z,tx,ty,tz[,fov]  the same, counted from where the local player stands
##                            on the drawn ground (metres east, up, south)
##   uneye                    back to the game's camera
##   settle[:seconds]         wait until no new structure has come for 5 s (the first
##                            storeys of buildings arrive cell by cell), at most this
##                            many seconds (default 90)
##   cutout:0|1               0: buildings are not cut open around the line from the
##                            camera to the player (for pictures from a free camera)
##   signs:metres             show the text of every shop sign within this distance
##                            (Busan map; a look for wide shots, not what a player sees)
##   farground:0|1            hide or show the far ground of the Busan map (to count
##                            what it costs: info, farground:0, wait:30, info)
##   info                     print where the player is, zombies, draw calls
##   gpu:frames               measure the GPU time of the game's viewport over this many
##                            frames: median, 95th percentile, draw calls, primitives
##   scan                     print what the Busan map drew for every cell
##   buildings:metres         print the buildings of the Busan map within this distance
##                            (type, storeys, footprint, door, how far people get in)
##   surface:x,z,half         print the surfaces of the Busan map around a world tile, a letter a
##                            tile (. ground, M major road, m minor road, a alley, f footpath,
##                            s steps, S sand, p paved, # levelled ground of a building, ^ forest, , green)
##   door:1|0                 ask the server to open (1) or close (0) the nearest door within 4 m
##   zombie:x,z[,kind]        show a standing zombie (kind: normal, runner; F-2) at a world point on this client only (the
##                            server knows nothing of it): for pictures of who is drawn and who is not
##   layout:metres            print, for every building within this distance, its outer doors and the
##                            walls and doors inside it
##   vision                   print what the local player's vision is doing (docs/11 §2.22)
##   capture:a.png            save the viewport beside ZSS_CAPTURE_PATH
##   key:Escape               press a key through the engine's input (Input.parse_input_event,
##                            engine key name) and release it on the next frame
##   settings:2 | settings:close  show this tab of the settings screen (0 조작, 1 카메라,
##                            2 화면, 3 소리, 4 글자·UI), opening it; or close it
##   settingsscroll:600       scroll the shown settings tab to this many pixels from its top
##   rebind:drop_key          start changing that key on the settings screen (the next key:
##                            step is the new key)
##   uiscale:1.3              set and apply the settings screen's UI scale
##   quit                     end the client now (otherwise it runs until --run-seconds)
##
## The settings screen uses the player's settings file; set ZSS_SETTINGS_FILE=none
## (or another user:// file) so captures never change it.
##
## Example (window, no --headless):
##   ZSS_CAPTURE_PATH=C:/tmp/x.png \
##   ZSS_CAPTURE_SCRIPT="ready;sleep:3;info;capture:a.png;goto:500,700;capture:b.png" \
##   "$GODOT" --path . --resolution 1280x720 --script res://tools/capture_walk.gd \
##       -- --client --connect=127.0.0.1:24567 --player-key=shots --character-name=A --run-seconds=60

const MAIN_SCENE: String = "res://scenes/main/main.tscn"
const VIEW_NODE: String = "ClientView"
const DEFAULT_READY_CELLS: int = 20
const GOTO_NEAR_M: float = 1.5
const GOTO_DEFAULT_SEC: float = 40.0
const GOTO_STUCK_SEC: float = 3.0
const GOTO_STUCK_M: float = 0.5
const EYE_FAR_M: float = 900.0
const MSEC: float = 1000.0
const FRAME_WINDOW: int = 120
const SETTLE_DEFAULT_SEC: float = 90.0
const SETTLE_QUIET_MSEC: int = 5000
const SETTLE_SAY_MSEC: int = 1000
const CUTOUT_PARAM: StringName = &"cutout_radius"
const GPU_SKIP_FRAMES: int = 30
const DOOR_REACH_M: float = 4.0
const FAKE_ZOMBIE_PREFIX: String = "walk_zombie_"

var _dir: String = ""
var _steps: PackedStringArray = []
var _index: int = 0
var _wait: int = 0
var _held: StringName = &""
var _release: StringName = &""
var _release_key: Key = KEY_NONE
var _done: bool = false
var _eye: Camera3D = null
var _until_msec: int = 0
var _ready_cells: int = 0
var _settle_until_msec: int = 0
var _settle_count: int = -1
var _settle_mark_msec: int = 0
var _settle_said_msec: int = 0
var _goto_active: bool = false
var _goto_target: Vector2 = Vector2.ZERO
var _goto_until_msec: int = 0
var _goto_mark: Vector3 = Vector3.ZERO
var _goto_mark_msec: int = 0
var _frame_usec: int = 0
## Real time between the last frames, microseconds.
var _frames: PackedInt64Array = []
## gpu step: frames still to measure, and what was measured (ms, draw calls, primitives).
var _gpu_left: int = 0
var _gpu_skipped: int = 0
var _gpu_ms: PackedFloat64Array = []
var _gpu_draws: PackedInt64Array = []
var _gpu_primitives: PackedInt64Array = []
## zombie step: where the zombies of this client only stand.
var _fake_zombies: Array[Vector3] = []
var _fake_kinds: PackedStringArray = []


func _initialize() -> void:
	var path: String = OS.get_environment("ZSS_CAPTURE_PATH")
	if path.is_empty():
		push_error("[walk] ZSS_CAPTURE_PATH is not set; nothing will be captured")
		_done = true
	_dir = path.get_base_dir()
	_steps = OS.get_environment("ZSS_CAPTURE_SCRIPT").split(";", false)
	# ZSS_ENV_SET=style_a|realpilot: the building and ground models, whatever the settings file says.
	var env_set: String = OS.get_environment("ZSS_ENV_SET")
	if not env_set.is_empty():
		StyleAModels.use_environment_model_set(env_set)
		print("[walk] environment model set: %s" % StyleAModels.environment_model_set())
	var scene: PackedScene = load(MAIN_SCENE) as PackedScene
	if scene == null:
		push_error("[walk] main scene could not be loaded: " + MAIN_SCENE)
		quit(1)
		return
	root.add_child(scene.instantiate())


func _view() -> Node:
	return root.find_child(VIEW_NODE, true, false)


func _player_position() -> Vector3:
	var view: Node = _view()
	return view.call("_local_player_position") if view != null else Vector3.ZERO


func _process(_delta: float) -> bool:
	var now_usec: int = Time.get_ticks_usec()
	if _frame_usec > 0:
		_frames.append(now_usec - _frame_usec)
		if _frames.size() > FRAME_WINDOW:
			_frames.remove_at(0)
	_frame_usec = now_usec
	_show_fake_zombies()
	if _done:
		return false
	if not _release.is_empty():
		Input.action_release(_release)
		_release = &""
		return false
	if _release_key != KEY_NONE:
		_send_key(_release_key, false)
		_release_key = KEY_NONE
		return false
	if _until_msec > 0:
		if Time.get_ticks_msec() < _until_msec:
			return false
		_until_msec = 0
	if _ready_cells > 0:
		var view: Node = _view()
		if view == null or view.get("_terrain_visuals") == null or view.get("_terrain_visuals").cell_count() < _ready_cells:
			return false
		_ready_cells = 0
		print("[walk] ready at %d ms" % Time.get_ticks_msec())
	if _settle_until_msec > 0:
		if _settling():
			return false
		_settle_until_msec = 0
	if _goto_active:
		if _walk():
			return false
	if _gpu_left > 0:
		_gpu_sample()
		return false
	if _wait > 0:
		_wait -= 1
		if _wait == 0 and not _held.is_empty():
			Input.action_release(_held)
			_held = &""
		return false
	while _index < _steps.size():
		var step: String = _steps[_index].strip_edges()
		_index += 1
		var separator: int = step.find(":")
		var kind: String = step if separator < 0 else step.left(separator)
		var value: String = "" if separator < 0 else step.substr(separator + 1)
		match kind:
			"wait":
				_wait = int(value)
				return false
			"sleep":
				_until_msec = Time.get_ticks_msec() + int(float(value) * MSEC)
				return false
			"ready":
				_ready_cells = int(value) if value.is_valid_int() else DEFAULT_READY_CELLS
				return false
			"settle":
				_settle_until_msec = Time.get_ticks_msec() + int((float(value) if value.is_valid_float() else SETTLE_DEFAULT_SEC) * MSEC)
				_settle_count = -1
				return false
			"cutout":
				var busan: Variant = _busan()
				var material: ShaderMaterial = busan.get("_shell_material") if busan != null else null
				if material != null:
					material.set_shader_parameter(CUTOUT_PARAM, busan.settings().shell_cutout_radius if value != "0" else 0.0)
			"press":
				Input.action_press(StringName(value))
				_release = StringName(value)
				return false
			"hold":
				var parts: PackedStringArray = value.split(":")
				_held = StringName(parts[0])
				Input.action_press(_held)
				_wait = int(parts[1])
				return false
			"cam":
				var numbers: PackedFloat64Array = value.split_floats(",")
				var view: Node = _view()
				if view != null and numbers.size() >= 3:
					view.set("_yaw", numbers[0])
					view.set("_pitch", numbers[1])
					view.set("_camera_distance_m", numbers[2])
			"face":
				var numbers: PackedFloat64Array = value.split_floats(",")
				_face(Vector2(numbers[0], numbers[1]))
			"goto":
				var numbers: PackedFloat64Array = value.split_floats(",")
				_goto_target = Vector2(numbers[0], numbers[1])
				_goto_until_msec = Time.get_ticks_msec() + int((numbers[2] if numbers.size() > 2 else GOTO_DEFAULT_SEC) * MSEC)
				_goto_mark = _player_position()
				_goto_mark_msec = Time.get_ticks_msec()
				_goto_active = true
				return false
			"eye", "eyerel":
				var numbers: PackedFloat64Array = value.split_floats(",")
				if kind == "eyerel":
					var base: Vector3 = GroundHeight.lifted(_player_position())
					for axis: int in range(6):
						numbers[axis] += base[axis % 3]
				if _eye == null:
					_eye = Camera3D.new()
					_eye.far = EYE_FAR_M
					root.add_child(_eye)
				if numbers.size() > 6:
					_eye.fov = numbers[6]
				_eye.look_at_from_position(Vector3(numbers[0], numbers[1], numbers[2]), Vector3(numbers[3], numbers[4], numbers[5]), Vector3.UP)
				_eye.make_current()
			"uneye":
				if _eye != null:
					_eye.clear_current()
			"signs":
				var busan: Variant = _busan()
				if busan != null:
					busan.settings().sign_text_distance_m = float(value)
					busan.set("_signs_stale", true)
			"farground":
				var busan: Variant = _busan()
				var far: MeshInstance3D = null if busan == null else busan.far_ground() as MeshInstance3D
				if far != null:
					far.visible = value != "0"
			"hud":
				# hud:0 hides the text panels for a picture, hud:1 shows them.
				var view: Node = _view()
				var hud: CanvasLayer = null if view == null else view.get_node_or_null("Hud") as CanvasLayer
				if hud != null:
					hud.visible = value != "0"
			"info":
				_info()
			"prims":
				_prims()
			"gpu":
				# gpu:240 measures the GPU time of this many frames (after 30 frames).
				RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
				_gpu_left = maxi(int(value), 1) + GPU_SKIP_FRAMES
				_gpu_ms.clear()
				_gpu_draws.clear()
				_gpu_primitives.clear()
				return false
			"dressed":
				_dressed()
			"scan":
				_scan()
			"buildings":
				_buildings(float(value))
			"surface":
				var numbers: PackedFloat64Array = value.split_floats(",")
				_surface(Vector2i(int(numbers[0]), int(numbers[1])), int(numbers[2]) if numbers.size() > 2 else 30)
			"door":
				_door(value != "0")
			"zombie":
				var numbers: PackedFloat64Array = value.split_floats(",")
				_fake_zombies.append(Vector3(numbers[0], 0.0, numbers[1]))
				var parts: PackedStringArray = value.split(",")
				_fake_kinds.append(parts[2] if parts.size() > 2 else ZombieTypeDefinition.NORMAL_ID)
			"layout":
				_layout(float(value))
			"vision":
				_vision()
			"visionpause":
				# visionpause:1 switches the vision (docs/11 §2.22) off, visionpause:0 on again: to compare.
				var paused_presenter: VisionPresenter = _view().get("_vision") as VisionPresenter
				if paused_presenter != null:
					paused_presenter.paused = value == "1"
			"capture":
				_capture(value)
			"key":
				var key: Key = OS.find_keycode_from_string(value) as Key
				if key == KEY_NONE:
					push_error("[walk] unknown key: %s" % value)
				else:
					_send_key(key, true)
					_release_key = key
					return false
			"settings":
				_settings_step(value)
			"settingsscroll":
				_settings_scroll(int(value))
			"rebind":
				var menu: SettingsMenu = _settings_menu()
				if menu != null:
					menu.begin_key_capture(value)
			"uiscale":
				var view: Node = _view()
				var user_settings: UserSettingsController = view.call("user_settings") if view != null else null
				if user_settings != null:
					user_settings.current.ui_scale = float(value)
					user_settings.commit(UserSettings.Section.UI)
					print("[walk] ui scale %.2f (applied %.2f)" % [user_settings.current.ui_scale, user_settings.effective_ui_scale()])
			"quit":
				_done = true
				quit(0)
				return false
			_:
				push_error("[walk] unknown step: %s" % step)
	_done = true
	return false


## Keeps the zombies of the zombie step in the client's mirror (a snapshot of
## the server drops them) and has them drawn.
func _show_fake_zombies() -> void:
	if _fake_zombies.is_empty():
		return
	var view: Node = _view()
	var mirror: ClientZombieState = view.get("_zombie_state") as ClientZombieState if view != null else null
	if mirror == null:
		return
	var added: bool = false
	for index: int in range(_fake_zombies.size()):
		var zombie_id: String = FAKE_ZOMBIE_PREFIX + str(index)
		if not mirror.zombies.has(zombie_id):
			mirror.zombies[zombie_id] = {"position": _fake_zombies[index], "yaw": 0.0, "state": ClientZombieState.STATE_IDLE, "type": _fake_kinds[index]}
			added = true
	if added:
		view.call("_sync_zombie_visuals")


## Asks the server to open or close the nearest door within DOOR_REACH_M.
func _door(open: bool) -> void:
	var view: Node = _view()
	var network: Variant = view.get("_network") if view != null else null
	var module: StructureNetModule = network.get_module(StructureNetModule.MODULE_NAME) as StructureNetModule if network != null else null
	if module == null:
		print("[walk] door: no structure module")
		return
	var mirror: ClientStructureState = module.client_state
	var here: Vector3 = _player_position()
	var best: String = ""
	var best_distance: float = DOOR_REACH_M
	for structure_id: String in mirror.structure_ids():
		var entry: Dictionary = mirror.get_structure(structure_id)
		if not str(entry.get(ClientStructureState.KEY_DEFINITION_ID, "")).contains("door"):
			continue
		var slot: Vector3i = mirror.slot_of(structure_id)
		var at: Vector2 = Vector2(float(slot.x) + (0.0 if slot.z == StructureGrid.Layer.EDGE_LOW_X else 0.5), float(slot.y) + (0.0 if slot.z == StructureGrid.Layer.EDGE_LOW_Z else 0.5))
		var distance: float = at.distance_to(Vector2(here.x, here.z))
		if distance < best_distance:
			best_distance = distance
			best = structure_id
	if best.is_empty():
		print("[walk] door: none within %.1f m" % DOOR_REACH_M)
		return
	print("[walk] door %s at %s (%.1f m): asked to %s, request %d" % [best, str(mirror.slot_of(best)), best_distance, "open" if open else "close", module.request_door(best, open)])


## Prints the outer doors and the inner walls and doors of the buildings within reach.
func _layout(reach_m: float) -> void:
	var view: Node = _view()
	var terrain: Variant = view.get("_terrain_visuals") if view != null else null
	var client: ClientTerrain = terrain.get("_terrain") if terrain != null else null
	var generator: ProceduralMapGenerator = client.generator() if client != null else null
	if generator == null:
		print("[walk] layout: no generated map")
		return
	var here: Vector3 = _player_position()
	var cell_m: float = generator.cell_size_m()
	var center: Vector2i = Vector2i(floori(here.x / cell_m), floori(here.z / cell_m))
	for z: int in range(center.y - 1, center.y + 2):
		for x: int in range(center.x - 1, center.x + 2):
			var plan: ProceduralCellPlan = generator.plan_cell(Vector2i(x, z))
			if plan == null:
				continue
			for building: ProceduralBuilding in plan.buildings:
				var footprint: Rect2i = building.footprint()
				if (Vector2(footprint.position) + Vector2(footprint.size) * 0.5).distance_to(Vector2(here.x, here.z)) > reach_m:
					continue
				var door: Dictionary = MapBuildingPlan.door_piece(building.definition)
				print("[walk] layout %s at %s size %s: door %s side %d; extra doors %s" % [building.building_id(), footprint.position, footprint.size, str(door[MapBuildingPlan.KEY_TILE]), int(door[MapBuildingPlan.KEY_ROTATION]), str(building.extra_doors.map(func(piece: Dictionary) -> String: return "%s/%d" % [str(piece[MapBuildingPlan.KEY_TILE]), int(piece[MapBuildingPlan.KEY_ROTATION])]))])
				var inner: PackedStringArray = []
				for piece: Dictionary in building.interior_pieces:
					inner.append("%s %s/%d" % [str(piece[MapBuildingPlan.KEY_DEFINITION_ID]).trim_prefix("dev_"), str(piece[MapBuildingPlan.KEY_TILE]), int(piece[MapBuildingPlan.KEY_ROTATION])])
				print("[walk] layout   inside: %s" % ", ".join(inner))


## Prints what the local player's vision is doing.
func _vision() -> void:
	var view: Node = _view()
	var presenter: VisionPresenter = view.get("_vision") as VisionPresenter if view != null else null
	var field: VisionField = presenter.field() if presenter != null else null
	if field == null:
		print("[walk] vision: off")
		return
	var shown: int = 0
	var mirror: ClientZombieState = view.get("_zombie_state") as ClientZombieState
	var total: int = mirror.zombie_count() if mirror != null else 0
	if mirror != null:
		for zombie_id: String in mirror.zombie_ids():
			shown += int(presenter.shows(mirror.get_zombie(zombie_id).get("position", Vector3.ZERO) as Vector3))
	var camera: Camera3D = view.get("_camera") as Camera3D
	print("[walk] vision on %s, inside %s (%s), eye tile %s, sight worked out %d times, zombies drawn %d of %d, camera %.2f m from the player" % [str(presenter.is_on()), str(field.is_inside()), field.building_id(field.own_building()), str(field.eye_tile()), field.recompute_count(), shown, total, camera.global_position.distance_to(GroundHeight.lifted(_player_position())) if camera != null else 0.0])


## One frame of the gpu step; prints the result after the last one.
func _gpu_sample() -> void:
	_gpu_left -= 1
	if _gpu_skipped < GPU_SKIP_FRAMES:
		_gpu_skipped += 1
		return
	_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	_gpu_draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_gpu_primitives.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	if _gpu_left > 0:
		return
	_gpu_skipped = 0
	_gpu_ms.sort()
	_gpu_draws.sort()
	_gpu_primitives.sort()
	var count: int = _gpu_ms.size()
	var gpu_sum: float = 0.0
	for gpu_time: float in _gpu_ms:
		gpu_sum += gpu_time
	@warning_ignore("integer_division")
	print("[walk] gpu %d frames: mean %.3f ms, min %.3f ms, p10 %.3f ms, median %.3f ms, p95 %.3f ms, max %.3f ms; draw calls median %d (min %d, max %d); primitives median %d; texture memory %.1f MB, video memory %.1f MB" % [count, gpu_sum / float(count), _gpu_ms[0], _gpu_ms[count / 10], _gpu_ms[count / 2], _gpu_ms[mini(count * 95 / 100, count - 1)], _gpu_ms[count - 1], _gpu_draws[count / 2], _gpu_draws[0], _gpu_draws[count - 1], _gpu_primitives[count / 2], Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])


## prims: the triangles of everything in the scene by mesh, the largest first
## (whether seen or not): where a jump in "primitives" comes from.
func _prims() -> void:
	var totals: Dictionary[String, int] = {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		var mesh: Mesh = null
		var count: int = 1
		if node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
			mesh = (node as MultiMeshInstance3D).multimesh.mesh
			count = (node as MultiMeshInstance3D).multimesh.visible_instance_count
			if count < 0:
				count = (node as MultiMeshInstance3D).multimesh.instance_count
		elif node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
		if mesh == null or not (node as Node3D).is_visible_in_tree():
			continue
		var faces: int = 0
		for surface: int in range(mesh.get_surface_count()):
			var length: int = mesh.surface_get_array_index_len(surface) if mesh is ArrayMesh else 0
			if length <= 0 and mesh is ArrayMesh:
				length = mesh.surface_get_array_len(surface)
			faces += length / 3
		if not (mesh is ArrayMesh):
			faces = mesh.get_faces().size() / 3
		var label: String = mesh.resource_path.get_file() if not mesh.resource_path.is_empty() else (mesh.resource_name if not mesh.resource_name.is_empty() else str(node.name).rstrip("0123456789_-"))
		totals[label] = totals.get(label, 0) + faces * count
	var names: Array = totals.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return totals[a] > totals[b])
	for index: int in range(mini(names.size(), 18)):
		print("[walk] prims %9d %s" % [totals[names[index]], names[index]])


func _busan() -> Variant:
	var view: Node = _view()
	var terrain: Variant = view.get("_terrain_visuals") if view != null else null
	return terrain.get("_busan") if terrain != null else null


## How many structures the client knows now (-1: none are drawn yet).
func _structure_count() -> int:
	var view: Node = _view()
	var build: Variant = view.get("_build_presentation") if view != null else null
	var visuals: StructureVisuals = build.visuals() if build != null else null
	if visuals == null:
		return -1
	var mirror: ClientStructureState = visuals.get("_mirror")
	return mirror.structure_count() if mirror != null else -1


## One frame of settle. False when it is over.
func _settling() -> bool:
	var now: int = Time.get_ticks_msec()
	var count: int = _structure_count()
	if count != _settle_count:
		_settle_count = count
		_settle_mark_msec = now
	# How fast they come in (the join load of the Busan map is read from this).
	if now - _settle_said_msec >= SETTLE_SAY_MSEC:
		_settle_said_msec = now
		print("[walk] settle: %d structures at %d ms" % [count, now])
	if now >= _settle_until_msec:
		print("[walk] settle: time over with %d structures" % count)
		return false
	if count > 0 and now - _settle_mark_msec >= SETTLE_QUIET_MSEC:
		print("[walk] settled with %d structures at %d ms" % [count, now])
		return false
	return true


## Turns the orbit camera so that "forward" points at a world point.
func _face(target: Vector2) -> void:
	var view: Node = _view()
	if view == null:
		return
	var at: Vector3 = _player_position()
	var offset: Vector2 = target - Vector2(at.x, at.z)
	if offset.length_squared() > 0.0001:
		view.set("_yaw", atan2(-offset.x, -offset.y))


## One frame of goto. False when it is over.
func _walk() -> bool:
	var at: Vector3 = _player_position()
	var now: int = Time.get_ticks_msec()
	var left: float = Vector2(at.x, at.z).distance_to(_goto_target)
	var reason: String = ""
	if left <= GOTO_NEAR_M:
		reason = "arrived"
	elif now >= _goto_until_msec:
		reason = "time over"
	elif now - _goto_mark_msec >= int(GOTO_STUCK_SEC * MSEC):
		if at.distance_to(_goto_mark) < GOTO_STUCK_M:
			reason = "stuck"
		_goto_mark = at
		_goto_mark_msec = now
	if reason.is_empty():
		_face(_goto_target)
		Input.action_press(&"move_forward")
		Input.action_press(&"sprint")
		return true
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	_goto_active = false
	print("[walk] goto %s: %s at (%.1f, %.1f), %.1f m left" % [_goto_target, reason, at.x, at.z, left])
	return false


func _info() -> void:
	var view: Node = _view()
	if view == null:
		print("[walk] no client view yet")
		return
	var at: Vector3 = _player_position()
	var zombies: Variant = view.get("_zombie_state")
	var nearest: float = INF
	var count: int = 0
	var within_20: int = 0
	if zombies != null:
		for zombie_id: String in zombies.zombie_ids():
			var row: Dictionary = zombies.get_zombie(zombie_id)
			var where: Variant = row.get("position", null)
			if where is Vector3:
				count += 1
				var distance: float = (where as Vector3).distance_to(at)
				nearest = minf(nearest, distance)
				if distance <= 20.0:
					within_20 += 1
	var terrain: Variant = view.get("_terrain_visuals")
	print("[walk] player (%.1f, %.1f) ground %.2f m, flat %s, cells drawn %d, zombies seen %d (nearest %.1f m, within 20 m: %d)" % [at.x, at.z, GroundHeight.at(at), GroundHeight.is_flat(), terrain.cell_count() if terrain != null else 0, count, nearest, within_20])
	var sorted: PackedInt64Array = _frames.duplicate()
	sorted.sort()
	var total: int = 0
	for frame: int in sorted:
		total += frame
	var frame_count: int = maxi(sorted.size(), 1)
	print("[walk] draw calls %d, objects %d, primitives %d, fps monitor %d; last %d frames: mean %.1f ms, median %.1f ms, max %.1f ms; process %.2f ms, physics %.2f ms" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.TIME_FPS), sorted.size(), float(total) / float(frame_count) / MSEC, float(sorted[sorted.size() / 2]) / MSEC if not sorted.is_empty() else 0.0, float(sorted[sorted.size() - 1]) / MSEC if not sorted.is_empty() else 0.0, Performance.get_monitor(Performance.TIME_PROCESS) * MSEC, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * MSEC])


func _scan() -> void:
	var busan: Variant = _busan()
	if busan == null:
		print("[walk] scan: no Busan map is drawn")
		return
	print("[walk] sign texts %s" % [busan.sign_texts()])
	var cells: Dictionary = busan.get("_cells")
	for cell: Vector2i in cells:
		var look: Variant = cells[cell]
		print("[walk] cell %s walk %s vertices %d triangles %d texture %d steps %d walls %d boards %d shells %d items %d" % [cell, look.walkable, look.vertex_count, look.triangle_count, look.texture_side, look.step_boxes, look.wall_boxes, look.sign_boards, look.shell_boxes, look.draw_items])
		for place: Variant in look.signs:
			print("[walk] sign %s at (%.1f, %.1f, %.1f) facing (%.0f, %.0f) of %s" % [place.text, place.anchor.x, place.anchor.y, place.anchor.z, place.normal.x, place.normal.y, place.building_id])
	print("[walk] far boxes %d" % busan.far_box_count())


## Prints the buildings of the Busan map around the player.
func _buildings(reach_m: float) -> void:
	var view: Node = _view()
	var terrain: Variant = view.get("_terrain_visuals") if view != null else null
	var client: ClientTerrain = terrain.get("_terrain") if terrain != null else null
	var generator: BusanMapGenerator = client.generator() as BusanMapGenerator if client != null else null
	if generator == null:
		print("[walk] buildings: no Busan map")
		return
	var here: Vector3 = _player_position()
	var cell_m: float = generator.cell_size_m()
	var reach: int = ceili(reach_m / cell_m)
	var center: Vector2i = Vector2i(floori(here.x / cell_m), floori(here.z / cell_m))
	for z: int in range(center.y - reach, center.y + reach + 1):
		for x: int in range(center.x - reach, center.x + reach + 1):
			var plan: ProceduralCellPlan = generator.plan_cell(Vector2i(x, z))
			if plan == null:
				continue
			for building: ProceduralBuilding in plan.buildings:
				var footprint: Rect2i = building.footprint()
				var middle: Vector2 = Vector2(footprint.position) + Vector2(footprint.size) * 0.5
				if middle.distance_to(Vector2(here.x, here.z)) > reach_m:
					continue
				var access: BusanBuildingAccess = generator.access_of(building)
				print("[walk] building %s %s storeys %d at %s size %s door side %d ground %.1f m%s%s" % [building.building_id(), building.definition.building_type, generator.levels_of(building), footprint.position, footprint.size, building.definition.door_side, generator.tile_height_m(building.definition.origin_tile), " ENTRANCE BLOCKED" if access.entrance_blocked else "", " stair pile at %s" % str(access.stair_tile) if access.has_stair_pile() else ""])


## Prints the surfaces of the Busan map around a world tile, north (low z) first.
func _surface(middle: Vector2i, half: int) -> void:
	var view: Node = _view()
	var terrain: Variant = view.get("_terrain_visuals") if view != null else null
	var client: ClientTerrain = terrain.get("_terrain") if terrain != null else null
	var generator: BusanMapGenerator = client.generator() as BusanMapGenerator if client != null else null
	if generator == null:
		print("[walk] surface: no Busan map")
		return
	var letters: String = ".MmafsSp"
	var size: int = roundi(generator.cell_size_m())
	print("[walk] surface x %d .. %d" % [middle.x - half, middle.x + half])
	for z: int in range(middle.y - half, middle.y + half + 1):
		var line: String = ""
		for x: int in range(middle.x - half, middle.x + half + 1):
			var tile: Vector2i = Vector2i(x, z)
			var cell: Vector2i = Vector2i(floori(float(x) / float(size)), floori(float(z) / float(size)))
			var land: BusanCellTerrain = generator.terrain_of(cell) as BusanCellTerrain
			var surface: int = generator.surface_at(tile)
			var local: Vector2i = tile - cell * size
			var letter: String = letters[clampi(surface, 0, letters.length() - 1)]
			if surface == BusanMapPack.SURFACE_GROUND and land != null and not land.surface.is_empty():
				var flags: int = land.flags[local.x + local.y * size]
				letter = "#" if land.is_pad_at(local) else ("^" if flags & BusanCellTerrain.FLAG_FOREST != 0 else ("," if flags & BusanCellTerrain.FLAG_GREEN != 0 else "."))
			line += letter
		print("[walk] surface %4d %s" % [z, line])


## Prints where the blocked doors and the furniture piles the client knows
## are: how many, and the nearest ones.
func _dressed() -> void:
	var view: Node = _view()
	var build: Variant = view.get("_build_presentation") if view != null else null
	var visuals: StructureVisuals = build.visuals() if build != null else null
	if visuals == null:
		print("[walk] dressed: no structures are drawn")
		return
	var mirror: ClientStructureState = visuals.get("_mirror")
	var here: Vector3 = _player_position()
	var found: Array[Dictionary] = []
	for structure_id: String in mirror.structure_ids():
		var definition_id: String = str(mirror.get_structure(structure_id).get(ClientStructureState.KEY_DEFINITION_ID, ""))
		if not StructureDressing.has_dressing(definition_id):
			continue
		var at: Vector3 = visuals.transform_of(structure_id).origin
		found.append({"distance": Vector2(at.x - here.x, at.z - here.z).length(), "at": at, "kind": definition_id})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["distance"] < b["distance"])
	print("[walk] dressed: %d known of %d structures, %d drawn with models" % [found.size(), mirror.structure_count(), visuals.dressed_count()])
	for index: int in range(mini(found.size(), 12)):
		print("[walk] dressed %s at %s, %.1f m" % [found[index]["kind"], found[index]["at"], found[index]["distance"]])


## A key event through the engine's input, as a keyboard would send it.
func _send_key(key: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _settings_menu() -> SettingsMenu:
	var view: Node = _view()
	var menu: SettingsMenu = view.call("settings_menu") if view != null else null
	if menu == null:
		push_error("[walk] the view has no settings screen yet")
	return menu


func _settings_step(value: String) -> void:
	var menu: SettingsMenu = _settings_menu()
	if menu == null:
		return
	if value == "close":
		menu.close()
		return
	if not menu.is_open():
		menu.open()
	menu.show_section(int(value))
	print("[walk] settings tab %d" % menu.current_section())


func _settings_scroll(pixels: int) -> void:
	var menu: SettingsMenu = _settings_menu()
	var tabs: TabContainer = menu.find_child(SettingsMenu.NODE_TABS, true, false) as TabContainer if menu != null else null
	var scroll: ScrollContainer = tabs.get_current_tab_control() as ScrollContainer if tabs != null else null
	if scroll != null:
		scroll.scroll_vertical = pixels


func _capture(file_name: String) -> void:
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("[walk] the viewport gave no image (headless run?)")
		return
	var path: String = file_name if file_name.is_absolute_path() else _dir.path_join(file_name)
	var error: Error = image.save_png(path)
	if error != OK:
		push_error("[walk] could not save %s: %s" % [path, error_string(error)])
	else:
		print("[walk] saved %s (%dx%d)" % [path, image.get_width(), image.get_height()])
