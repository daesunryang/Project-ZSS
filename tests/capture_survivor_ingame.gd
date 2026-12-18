extends "res://tools/capture_view.gd"
## C plan 3D: checks the detailed look end to end in the real game window
## against a separate server, and saves PNGs beside ZSS_CAPTURE_PATH
## (<base>-<shot>.png). Not used by the game or the tests.
##
## ZSS_CAPTURE_MODE=ui (with ZSS_CAPTURE_SEX=female|male): no --character-name
## and no --character-look. The client opens the real creation screen; the
## tool drives its widgets to TARGETS, shoots the preview (front, back, face),
## really clicks the confirm button, waits for the character in the world and
## shoots it (gameplay camera front/back, close-ups front/back/face).
## ZSS_CAPTURE_MODE=reconnect: the same player key after a server restart;
## no screen opens. The tool waits for the character and shoots it again.
##
## Both modes compare the 46 detailed values and the shown parts of the
## preview, of what the client received and of the world model, write one
## JSON line per stage to ZSS_CAPTURE_LOG and print "[capture-ui] RESULT".
## ui writes what it sent to ZSS_CAPTURE_EXPECT; reconnect reads it back.
## Only the capture camera moves; the game's rules are untouched.
## Example (Git Bash, build/parts/test; see build/parts/creation3d/uiflow/run_uiflow.sh):
## ZSS_CAPTURE_MODE=ui ZSS_CAPTURE_SEX=female ZSS_CAPTURE_PATH=.../female.png \
##   ZSS_CAPTURE_LOG=.../female-ui.jsonl ZSS_CAPTURE_EXPECT=.../female-expect.json \
##   "$GODOT" --path . --resolution 1600x900 --script res://tests/capture_survivor_ingame.gd \
##   -- --client --connect=127.0.0.1:24567 --player-key=a --run-seconds=60

## What the player picks. Choices are reached with the rows' arrow buttons.
const TARGETS: Dictionary = {
	"female": {"hair": "long", "top": "hoodie", "top_color": "original", "hat": "trail",
		"height": 0.4, "waist": -0.2, "hips": 0.3},
	"male": {"outer": "original", "top": "tee", "beard": "full", "bag": "pack",
		"shoulders": 0.3, "muscle": 0.4, "jaw": 0.4},
}
const NAMES: Dictionary = {"female": "이지수", "male": "김민호"}
const WAIT_FRAMES: int = 2400
const SETTLE_FRAMES: int = 60
const MAX_CYCLE: int = 8
const TURN_STEPS: int = 6
const CLOSE_FOV_DEG: float = 35.0
const CLOSE_SIZE := Vector2i(1200, 900)
const CLOSE_BODY_DISTANCE_M: float = 2.2
const CLOSE_BODY_HEIGHT_M: float = 1.1
const CLOSE_FACE_DISTANCE_M: float = 0.85
const CLOSE_FACE_HEIGHT_M: float = 1.6

var _view: ClientView
var _log: FileAccess
var _ok: bool = true


func _build_steps() -> void:
	# This tool runs its own flow, not ZSS_CAPTURE_SCRIPT.
	pass


func _process(_delta: float) -> bool:
	return false


func _initialize() -> void:
	super()
	if _done:
		return
	var log_path: String = OS.get_environment("ZSS_CAPTURE_LOG")
	_log = FileAccess.open(log_path, FileAccess.WRITE) if not log_path.is_empty() else null
	if _log == null:
		push_error("[capture-ui] set ZSS_CAPTURE_LOG to a writable path")
		_done = true
		return
	_run.call_deferred()


func _run() -> void:
	var mode: String = OS.get_environment("ZSS_CAPTURE_MODE")
	if mode == "ui":
		await _run_ui(OS.get_environment("ZSS_CAPTURE_SEX"))
	elif mode == "reconnect":
		await _run_reconnect()
	else:
		_fail("ZSS_CAPTURE_MODE must be ui or reconnect")
	print("[capture-ui] RESULT mode=%s ok=%s" % [mode, _ok])
	_log.close()
	_done = true


# ------------------------------------------------------------ ui

func _run_ui(sex: String) -> void:
	if not TARGETS.has(sex):
		_fail("ZSS_CAPTURE_SEX must be female or male")
		return
	if not await _until(func() -> bool: return _screen() != null and _screen().is_open()):
		_fail("the creation screen never opened")
		return
	var screen: CharacterCreationScreen = _screen()
	if not screen.is_detail_mode():
		_fail("the screen did not open on the detailed look")
		return
	(screen.get_node("%NameEdit") as LineEdit).text = NAMES[sex]
	(screen.get_node("%LookRows").get_node("LookSexes/LookSex_" + sex) as Button).pressed.emit()
	for key: String in TARGETS[sex]:
		_pick(screen, key, TARGETS[sex][key])
	screen.select_look_tab(SurvivorLookLabels.CLOTHING_TAB)
	(screen.get_node("%NameEdit") as LineEdit).release_focus()
	var doc: Dictionary = screen.look_document()
	var preview: CharacterCreationPreview = screen.get_node("%CharacterPreview") as CharacterCreationPreview
	await _frames(SETTLE_FRAMES)
	_shoot("screen-front")
	for step: int in TURN_STEPS:
		(screen.get_node("%RotateRight") as Button).pressed.emit()
	await _frames(SETTLE_FRAMES)
	_shoot("screen-back")
	for step: int in TURN_STEPS:
		(screen.get_node("%RotateLeft") as Button).pressed.emit()
	(screen.get_node("%FaceButton") as Button).pressed.emit()
	await _frames(SETTLE_FRAMES)
	_shoot("screen-face")
	(screen.get_node("%FaceButton") as Button).pressed.emit()
	var shown: Array = _visible_parts(preview.actor())
	var targets_met: bool = true
	for key: String in TARGETS[sex]:
		var value: Variant = SurvivorLook.to_values(doc)[key]
		targets_met = targets_met and (is_equal_approx(float(value), float(TARGETS[sex][key])) if typeof(value) == TYPE_FLOAT else value == TARGETS[sex][key])
	_write({"stage": "preview", "sex": sex, "targets_met": targets_met, "doc": doc,
		"values_match": _compare(SurvivorLook.to_values(doc), preview._parts._values if preview._parts != null else {}),
		"visible_parts": shown})
	if not targets_met:
		_fail("the widgets did not reach the targets")
	var expect := FileAccess.open(OS.get_environment("ZSS_CAPTURE_EXPECT"), FileAccess.WRITE)
	if expect == null:
		_fail("ZSS_CAPTURE_EXPECT is not writable")
		return
	expect.store_string(JSON.stringify({"doc": doc, "visible_parts": shown}))
	expect.close()
	# The real button, through the window's input.
	await _click(screen.get_node("%ConfirmButton") as Control)
	if not await _until(func() -> bool: return not screen.is_open() and _local_parts() != null):
		_fail("the character never appeared in the world")
		return
	await _check_world("entered", doc, shown)


# ------------------------------------------------------------ reconnect

func _run_reconnect() -> void:
	var text: String = FileAccess.get_file_as_string(OS.get_environment("ZSS_CAPTURE_EXPECT"))
	var expected: Variant = JSON.parse_string(text)
	if typeof(expected) != TYPE_DICTIONARY:
		_fail("ZSS_CAPTURE_EXPECT has no expectation")
		return
	if not await _until(func() -> bool: return _local_parts() != null):
		_fail("the character never appeared after reconnecting")
		return
	# JSON reads the integer document back as floats; compare as the server does.
	var checked: ActionResult = SurvivorLook.check_document(expected["doc"])
	if not checked.ok:
		_fail("the expected document no longer checks: " + checked.reason)
		return
	await _check_world("reconnected", checked.event["look"] if checked.event.has("look") else expected["doc"], expected["visible_parts"])


# ------------------------------------------------------------ world

func _check_world(stage_name: String, doc: Dictionary, preview_parts: Array) -> void:
	var local_id: String = _view._state.local_player_id
	var parts: SurvivorParts = _local_parts()
	var received: Dictionary = _view._character_state.look(local_id)
	var received_values: Dictionary = SurvivorLook.to_values(received) if not received.is_empty() else {}
	var shown: Array = _visible_parts(parts.actor)
	var entry: Dictionary = {"stage": stage_name, "player_id": local_id, "sex": parts.sex,
		"received_equals_sent": received == doc,
		"received_values_match": _compare(SurvivorLook.to_values(doc), received_values),
		"world_values_match": _compare(SurvivorLook.to_values(doc), parts._values),
		"parts_equal_preview": shown == preview_parts, "visible_parts": shown}
	if not received_values.is_empty():
		entry["received_doc"] = received
	_write(entry)
	if not (entry["received_equals_sent"] and entry["parts_equal_preview"] and int(entry["world_values_match"]["matched"]) == SurvivorLook.keys().size()):
		_fail("%s: the world does not show what was sent" % stage_name)
	await _frames(SETTLE_FRAMES)
	_shoot(stage_name + "-world-back")
	_view._yaw += PI
	await _frames(SETTLE_FRAMES)
	_shoot(stage_name + "-world-front")
	_view._yaw -= PI
	# Close-ups render the same world through their own viewport: no HUD,
	# and the game's camera and window stay as they are.
	var stage := SubViewport.new()
	stage.size = CLOSE_SIZE
	stage.world_3d = root.world_3d
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera := Camera3D.new()
	camera.fov = CLOSE_FOV_DEG
	stage.add_child(camera)
	root.add_child(stage)
	camera.make_current()
	var origin: Vector3 = parts.actor.global_position
	var front: Vector3 = Vector3(parts.actor.global_basis.z.x, 0.0, parts.actor.global_basis.z.z).normalized()
	var scale_y: float = parts.actor.scale.y
	for shot: Array in [["close-front", front, CLOSE_BODY_DISTANCE_M, CLOSE_BODY_HEIGHT_M],
			["close-back", -front, CLOSE_BODY_DISTANCE_M, CLOSE_BODY_HEIGHT_M],
			["close-face", front, CLOSE_FACE_DISTANCE_M, CLOSE_FACE_HEIGHT_M]]:
		var height: float = float(shot[3]) * scale_y
		camera.look_at_from_position(origin + shot[1] * float(shot[2]) + Vector3.UP * height, origin + Vector3.UP * height)
		await _frames(SETTLE_FRAMES)
		_shoot("%s-%s" % [stage_name, shot[0]], stage)
	stage.queue_free()


# ------------------------------------------------------------ helpers

func _pick(screen: CharacterCreationScreen, key: String, target: Variant) -> void:
	for index: int in SurvivorLookLabels.GROUPS.size():
		for heading: String in SurvivorLookLabels.GROUPS[index]:
			if key in SurvivorLookLabels.GROUPS[index][heading]:
				screen.select_look_tab(index)
	var row: Control = screen.look_row(key)
	if row == null:
		_fail("no row for " + key)
		return
	if typeof(target) == TYPE_FLOAT:
		(row.get_node("Slider") as HSlider).value = target
		return
	for step: int in MAX_CYCLE:
		if _value(screen, key) == target:
			return
		(screen.look_row(key).get_node("Next") as Button).pressed.emit()
	if _value(screen, key) != target:
		_fail("could not reach %s=%s" % [key, target])


func _value(screen: CharacterCreationScreen, key: String) -> Variant:
	return SurvivorLook.to_values(screen.look_document())[key]


## {matched, total, differ: [keys]} over the 46 keys.
func _compare(expected: Dictionary, actual: Dictionary) -> Dictionary:
	var differ: PackedStringArray = []
	for key: String in SurvivorLook.keys():
		var a: Variant = expected.get(key)
		var b: Variant = actual.get(key)
		var same: bool = is_equal_approx(float(a), float(b)) if typeof(a) == TYPE_FLOAT and typeof(b) == TYPE_FLOAT else a == b
		if not same:
			differ.append(key)
	return {"matched": SurvivorLook.keys().size() - differ.size(), "total": SurvivorLook.keys().size(), "differ": differ}


func _visible_parts(actor: StyleAActor) -> Array:
	var names: Array = []
	if actor != null:
		for part: MeshInstance3D in actor._parts:
			if part.visible:
				names.append(str(part.name))
	names.sort()
	return names


func _screen() -> CharacterCreationScreen:
	if _view == null:
		for node: Node in root.find_children("*", "Node", true, false):
			if node is ClientView:
				_view = node as ClientView
				break
	return _view.get_node_or_null("%CharacterCreationScreen") as CharacterCreationScreen if _view != null else null


func _local_parts() -> SurvivorParts:
	_screen()
	if _view == null or _view._state == null or _view._state.local_player_id.is_empty():
		return null
	return _view._player_parts.get(_view._state.local_player_id, null)


func _click(control: Control) -> void:
	var at: Vector2 = control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(event)
		await process_frame


func _until(condition: Callable) -> bool:
	for frame: int in WAIT_FRAMES:
		if condition.call():
			return true
		await process_frame
	return bool(condition.call())


func _frames(count: int) -> void:
	for frame: int in count:
		await process_frame


func _shoot(shot: String, viewport: Viewport = null) -> void:
	var target: String = "%s-%s.png" % [_path.get_basename(), shot]
	if FileAccess.file_exists(target):
		_fail("refusing to overwrite " + target)
		return
	if viewport == null:
		_capture(target)
		return
	var image: Image = viewport.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(target) != OK:
		_fail("could not save " + target)
	else:
		print("[capture] saved %s (%dx%d)" % [target, image.get_width(), image.get_height()])


func _write(entry: Dictionary) -> void:
	_log.store_line(JSON.stringify(entry))
	print("[capture-ui] ", JSON.stringify(entry))


func _fail(message: String) -> void:
	_ok = false
	push_error("[capture-ui] " + message)
	if _log != null:
		_log.store_line(JSON.stringify({"stage": "error", "message": message}))
