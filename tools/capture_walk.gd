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
##   uneye                    back to the game's camera
##   signs:metres             show the text of every shop sign within this distance
##                            (Busan map; a look for wide shots, not what a player sees)
##   info                     print where the player is, zombies, draw calls
##   scan                     print what the Busan map drew for every cell
##   capture:a.png            save the viewport beside ZSS_CAPTURE_PATH
##   quit                     end the client now (otherwise it runs until --run-seconds)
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

var _dir: String = ""
var _steps: PackedStringArray = []
var _index: int = 0
var _wait: int = 0
var _held: StringName = &""
var _release: StringName = &""
var _done: bool = false
var _eye: Camera3D = null
var _until_msec: int = 0
var _ready_cells: int = 0
var _goto_active: bool = false
var _goto_target: Vector2 = Vector2.ZERO
var _goto_until_msec: int = 0
var _goto_mark: Vector3 = Vector3.ZERO
var _goto_mark_msec: int = 0
var _frame_usec: int = 0
## Real time between the last frames, microseconds.
var _frames: PackedInt64Array = []


func _initialize() -> void:
	var path: String = OS.get_environment("ZSS_CAPTURE_PATH")
	if path.is_empty():
		push_error("[walk] ZSS_CAPTURE_PATH is not set; nothing will be captured")
		_done = true
	_dir = path.get_base_dir()
	_steps = OS.get_environment("ZSS_CAPTURE_SCRIPT").split(";", false)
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
	if _done:
		return false
	if not _release.is_empty():
		Input.action_release(_release)
		_release = &""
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
	if _goto_active:
		if _walk():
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
			"eye":
				var numbers: PackedFloat64Array = value.split_floats(",")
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
			"hud":
				# hud:0 hides the text panels for a picture, hud:1 shows them.
				var view: Node = _view()
				var hud: CanvasLayer = null if view == null else view.get_node_or_null("Hud") as CanvasLayer
				if hud != null:
					hud.visible = value != "0"
			"info":
				_info()
			"dressed":
				_dressed()
			"scan":
				_scan()
			"capture":
				_capture(value)
			"quit":
				_done = true
				quit(0)
				return false
			_:
				push_error("[walk] unknown step: %s" % step)
	_done = true
	return false


func _busan() -> Variant:
	var view: Node = _view()
	var terrain: Variant = view.get("_terrain_visuals") if view != null else null
	return terrain.get("_busan") if terrain != null else null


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
