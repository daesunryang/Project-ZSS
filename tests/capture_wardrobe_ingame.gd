extends "res://tools/capture_view.gd"
## C plan 3E-2: the wardrobe keys in the real game window against a separate
## server whose save tests/capture_wardrobe_seed.gd prepared (a female
## character in a hoodie and trail hat carrying a cap, sunglasses, a jacket,
## a tee and water). Real key events go through the game's InputMap: the
## inventory cursor keys, "[" (wear / take off) and "]" (back to the start).
## Shots beside ZSS_CAPTURE_PATH (<base>-<shot>.png): the whole window with
## its HUD, plus a close-up of the character from the front.
## One JSON line per stage goes to ZSS_CAPTURE_LOG; prints
## "[capture-wardrobe] RESULT ok=<bool>". Only the capture camera moves.
## Steps: before; cap on; sunglasses on; jacket refused over the hoodie;
## tee then jacket on; "]" restores the start. See
## build/parts/wardrobe3e2/run_wardrobe.sh for the whole procedure.

const WAIT_FRAMES: int = 2400
const SETTLE_FRAMES: int = 45
const HOLD_FRAMES: int = 4
const CLOSE_SIZE := Vector2i(900, 1000)
const CLOSE_FOV_DEG: float = 35.0
const CLOSE_DISTANCE_M: float = 2.4
const CLOSE_HEIGHT_M: float = 1.05

var _view: ClientView
var _log: FileAccess
var _ok: bool = true


func _build_steps() -> void:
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
		push_error("[capture-wardrobe] set ZSS_CAPTURE_LOG to a writable path")
		_done = true
		return
	_run.call_deferred()


func _run() -> void:
	await _flow()
	print("[capture-wardrobe] RESULT ok=%s" % _ok)
	_log.close()
	_done = true


func _flow() -> void:
	if not await _until(func() -> bool: return _parts() != null and _carried("wear_cap") != ""):
		_fail("the character or its items never arrived")
		return
	var start_look: Dictionary = _look()
	await _stage("1-before", {})
	await _wear("wear_cap")
	await _stage("2-cap", {"hat": _carried("wear_cap")})
	await _wear("wear_sunglasses")
	await _stage("3-sunglasses", {"hat": _carried("wear_cap"), "glasses": _carried("wear_sunglasses")})
	await _select("wear_jacket")
	await _key(ClientInputActions.WEAR_TOGGLE)
	if not await _until(func() -> bool: return _notice().contains("거부")):
		_fail("no refusal shown for the jacket over the hoodie")
	await _stage("4-jacket-refused", {"hat": _carried("wear_cap"), "glasses": _carried("wear_sunglasses")})
	await _wear("wear_tee")
	await _wear("wear_jacket")
	await _stage("5-tee-jacket", {"hat": _carried("wear_cap"), "glasses": _carried("wear_sunglasses"), "top": _carried("wear_tee"), "outer": _carried("wear_jacket")})
	await _key(ClientInputActions.WEAR_RESTORE)
	if not await _until(func() -> bool: return _view._character_state.own_worn().is_empty() and _look() == start_look):
		_fail("] did not restore the start")
	await _stage("6-restored", {})
	if _look() != start_look:
		_fail("the restored look differs from the start")


## Selects the stack and presses "[" once; waits for the server's answer.
func _wear(definition_id: String) -> void:
	await _select(definition_id)
	var item_id: String = _carried(definition_id)
	await _key(ClientInputActions.WEAR_TOGGLE)
	if not await _until(func() -> bool: return _view._character_state.own_worn().values().has(item_id)):
		_fail("%s was not put on" % definition_id)


func _select(definition_id: String) -> void:
	var item_id: String = _carried(definition_id)
	for step: int in range(12):
		if _view.selected_item_id() == item_id:
			return
		await _key(ClientInputActions.SELECT_NEXT)
	if _view.selected_item_id() != item_id:
		_fail("the cursor never reached " + definition_id)


## A real key event of the action's first binding, held a few frames.
func _key(action: StringName) -> void:
	var bound: Array[InputEvent] = InputMap.action_get_events(action)
	if bound.is_empty():
		_fail("no key bound to " + action)
		return
	# The wardrobe keys ignore presses closer than wear_min_interval_sec.
	await create_timer(ClientPresentationSettings.load_or_default().wear_min_interval_sec + 0.05).timeout
	for pressed: bool in [true, false]:
		var event: InputEventKey = (bound[0] as InputEventKey).duplicate() as InputEventKey
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(HOLD_FRAMES)


func _stage(stage_name: String, expected_worn: Dictionary) -> void:
	if not await _until(func() -> bool: return _view._character_state.own_worn() == expected_worn):
		_fail("%s: worn %s, expected %s" % [stage_name, _view._character_state.own_worn(), expected_worn])
	await _frames(SETTLE_FRAMES)
	var hud: String = (_view.get_node("%InventoryLabel") as Label).text
	_write({"stage": stage_name, "worn": _view._character_state.own_worn(), "outfit": _look().get(SurvivorLook.KEY_OUTFIT, {}),
		"notice": _notice(), "hud": hud, "marks": hud.count(ClientPresentationFormatter.WORN_MARK),
		"model_matches_look": _parts()._values == SurvivorLook.to_values(_look())})
	if hud.count(ClientPresentationFormatter.WORN_MARK) != expected_worn.size():
		_fail("%s: the HUD marks %d items" % [stage_name, hud.count(ClientPresentationFormatter.WORN_MARK)])
	_shoot(stage_name + "-window")
	await _close_up(stage_name + "-close")


func _close_up(shot: String) -> void:
	var stage := SubViewport.new()
	stage.size = CLOSE_SIZE
	stage.world_3d = root.world_3d
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera := Camera3D.new()
	camera.fov = CLOSE_FOV_DEG
	stage.add_child(camera)
	root.add_child(stage)
	camera.make_current()
	var actor: Node3D = _parts().actor
	var origin: Vector3 = actor.global_position
	var front: Vector3 = Vector3(actor.global_basis.z.x, 0.0, actor.global_basis.z.z).normalized()
	var height: float = CLOSE_HEIGHT_M * actor.scale.y
	camera.look_at_from_position(origin + front * CLOSE_DISTANCE_M + Vector3.UP * height, origin + Vector3.UP * height)
	await _frames(SETTLE_FRAMES)
	_shoot(shot, stage)
	stage.queue_free()


# ------------------------------------------------------------ helpers

func _client_view() -> ClientView:
	if _view == null:
		for node: Node in root.find_children("*", "Node", true, false):
			if node is ClientView:
				_view = node as ClientView
				break
	return _view


func _parts() -> SurvivorParts:
	if _client_view() == null or _view._state == null or _view._state.local_player_id.is_empty():
		return null
	return _view._player_parts.get(_view._state.local_player_id, null)


func _look() -> Dictionary:
	return _view._character_state.look(_view._state.local_player_id)


func _carried(definition_id: String) -> String:
	if _client_view() == null or _view._state == null:
		return ""
	for entry: Dictionary in _view._state.inventory:
		if str(entry.get("definition_id", "")) == definition_id:
			return str(entry.get("item_instance_id", ""))
	return ""


func _notice() -> String:
	var label: Label = _view.get_node("%ConsumeResultLabel") as Label
	return label.text if label.visible else ""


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
	print("[capture-wardrobe] ", JSON.stringify(entry))


func _fail(message: String) -> void:
	_ok = false
	push_error("[capture-wardrobe] " + message)
	if _log != null:
		_log.store_line(JSON.stringify({"stage": "error", "message": message}))
