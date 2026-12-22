extends TestCase
## Zombies are drawn between two snapshots (docs/15 ZS-02) on a real ClientView
## fed by the real mirror, without a network: only what is drawn moves.

const ID: String = "zombie_000001"
const TICKS: int = 6

## Calls the step from a node's _process, as ClientView does: the engine then
## plays a clip or not in the same frame depending on that place.
class Stepper extends Node:
	var actor: StyleAActor
	var frame: int = 0
	var elapsed: float = 0.0

	func _process(delta: float) -> void:
		actor.step_distance(delta, 40.0 if frame % 20 < 10 else 5.0, 3, 1.0)
		frame += 1
		elapsed += delta


var _view: ClientView = null
var _module: ZombieNetModule = null
var _state: ClientZombieState = null
var _row: Dictionary = {}
var _tick: int = 0
var _sequence: int = 0
var _model_set: String = ""


func before_each() -> void:
	_model_set = StyleAModels.actor_model_set()


func after_each() -> void:
	if _view != null:
		_view.free()
		_module.free()
		_view = null
	StyleAModels.use_actor_model_set(_model_set)


func _start(model_set: String) -> StyleAActor:
	StyleAModels.use_actor_model_set(model_set)
	_view = (load("res://scenes/main/client_view.tscn") as PackedScene).instantiate() as ClientView
	tree.root.add_child(_view)
	_view.set_process(false)
	_module = ZombieNetModule.new()
	_view._bind_zombies(_module)
	_state = _module.client_state
	_tick = 100
	_sequence = 0
	_row = {"id": ID, "position": Vector3.ZERO, "yaw": 0.0, "state": "chase", "health_fraction": 1.0, "type": "normal"}
	_module.apply_join_fragment({"tick": _tick, "event_sequence": 0, "rows": [ZombieNetProtocol.encode_row(_row)]})
	return _view._zombie_actors[ID]


func _snapshot(at: Vector3, yaw: float = 0.0) -> void:
	_tick += TICKS
	_row["position"] = at
	_row["yaw"] = yaw
	assert_eq(_state.apply_snapshot(_tick, [ZombieNetProtocol.encode_row(_row)]), "")


func _event(event: Dictionary) -> void:
	_sequence += 1
	event.merge({"zombie_id": ID, "world_time": 1.0})
	assert_eq(_state.apply_events(_tick, _sequence, [event]), "")


func _near(actual: float, expected: float, message: String) -> void:
	assert_true(absf(actual - expected) < 0.0002, "%s: %f, expected %f" % [message, actual, expected])


func _period() -> float:
	return float(TICKS) / float(Engine.physics_ticks_per_second)


func test_a_walking_zombie_moves_every_frame_and_keeps_its_clip_and_pace() -> void:
	for model_set: String in ClientPresentationSettings.ACTOR_MODEL_SETS:
		var actor: StyleAActor = _start(model_set)
		_snapshot(Vector3(0.0, 0.0, 0.08), 0.2)
		assert_eq(actor.position, Vector3.ZERO, "%s: the snapshot alone does not move it" % model_set)
		var clip: String = actor._animation.current_animation
		var pace: float = actor._animation.speed_scale
		assert_true(clip.contains("walk"), "%s: it walks (%s)" % [model_set, clip])
		var last: float = 0.0
		for step: int in 12:
			if step > 0 and step % 4 == 0:
				_snapshot(Vector3(0.0, 0.0, 0.08 * float(step / 4 + 1)), 0.2)
			_view._process(_period() / 4.0)
			_near(actor.position.z - last, 0.02, "%s: step %d" % [model_set, step])
			last = actor.position.z
			assert_eq(str(actor._animation.current_animation), clip, "%s: same clip" % model_set)
			_near(actor._animation.speed_scale, pace, "%s: same pace" % model_set)
		assert_eq(actor.position, Vector3(0.0, 0.0, 0.24))
		assert_eq(_state.get_zombie(ID)["position"], Vector3(0.0, 0.0, 0.24), "the mirror is the snapshot")
		_near(actor.rotation.y, 0.2 + PI, "%s: facing" % model_set)
		assert_eq(_view._combat_position(ID), actor.position, "effects appear where it is drawn")
		_view._process(1.0)
		assert_eq(actor.position, Vector3(0.0, 0.0, 0.24), "no snapshot: it waits")
		after_each()


func test_a_strike_keeps_its_facing_and_a_death_a_teleport_and_a_return_are_drawn_at_once() -> void:
	var actor: StyleAActor = _start(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	_snapshot(Vector3(0.0, 0.0, 0.3), 1.0)
	_event({"event_type": ZombieService.EVENT_ATTACKED, "target_id": "player_1", "wound_type": "scratch", "body_part": "torso", "damage": 1.0, "target_died": false})
	_view._process(_period() * 0.5)
	_near(actor.position.z, 0.15, "it still closes in")
	_near(actor.rotation.y, 1.0 + PI, "the strike faces its target")
	_snapshot(Vector3(20.0, 0.0, 0.3), 1.0)
	assert_eq(actor.position, Vector3(20.0, 0.0, 0.3), "a teleport")
	_snapshot(Vector3(20.0, 0.0, 0.8), 1.0)
	_view._process(_period() * 0.5)
	_event({"event_type": ZombieService.EVENT_DIED, "source_id": "player_1"})
	assert_eq(actor.position, Vector3(20.0, 0.0, 0.8), "a corpse lies where the server has it")
	_event({"event_type": ZombieNetProtocol.EVENT_LEFT})
	assert_false(_view.has_zombie_visual(ID))
	_row["position"] = Vector3(21.0, 0.0, 0.0)
	_sequence += 1
	assert_eq(_state.apply_events(_tick, _sequence, [ZombieNetProtocol.entered_event(_row, 2.0, {})]), "")
	assert_eq((_view._zombie_actors[ID] as StyleAActor).position, Vector3(21.0, 0.0, 0.0), "back in view: at once")


## A standing zombie of the realistic set, this far from the camera.
func _start_at(distance_m: float) -> StyleAActor:
	var actor: StyleAActor = _start(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	_row["state"] = "idle"
	_move_to(distance_m)
	# The walk that brought it there is over.
	actor._process(StyleAActor.MOVEMENT_HOLD_SEC)
	# Play what a far one still has to, so that a test starts at zero.
	for frame: int in _view._presentation.zombie_far_pose_frames:
		_view._process(0.0)
	return actor


## Straight away from the camera, far enough to be a teleport or not.
func _move_to(distance_m: float) -> void:
	var camera: Vector3 = tree.root.get_camera_3d().global_position
	_snapshot(camera + Vector3(distance_m, 0.0, 0.0))
	_view._process(1.0)
	_near((_view._zombie_actors[ID] as StyleAActor).global_position.distance_to(camera), distance_m, "distance")


func _settings() -> ClientPresentationSettings:
	return ClientPresentationSettings.load_or_default()


func _is_manual(actor: StyleAActor) -> bool:
	return actor._animation.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func test_a_far_zombie_is_posed_every_few_frames_at_its_real_speed() -> void:
	var actor: StyleAActor = _start_at(40.0)
	var every: int = _view._presentation.zombie_far_pose_frames
	assert_eq(every, 3)
	var player: AnimationPlayer = actor._animation
	var poses: Array[int] = [0]
	player.mixer_applied.connect(func() -> void: poses[0] += 1)
	var from: float = player.current_animation_position
	var frame_sec: float = 1.0 / 60.0
	for frame: int in range(1, 10 * every + 1):
		_view._process(frame_sec)
		var behind: float = float(frame) * frame_sec - (player.current_animation_position - from)
		assert_true(absf(behind) < float(every) * frame_sec, "frame %d is %f behind" % [frame, behind])
	assert_eq(poses[0], 10, "one pose every %d frames" % every)
	assert_true(_is_manual(actor))


func test_far_zombies_do_not_all_pose_in_the_same_frame() -> void:
	_start_at(40.0)
	var rows: Array = []
	var poses: Dictionary[int, int] = {}
	var frame: Array[int] = [0]
	for index: int in 6:
		var row: Dictionary = _row.duplicate()
		row["id"] = "zombie_%06d" % (index + 10)
		rows.append(ZombieNetProtocol.encode_row(row))
	_tick += TICKS
	_module.apply_join_fragment({"tick": _tick, "event_sequence": _sequence, "rows": rows})
	assert_eq(_view._zombie_actors.size(), 6)
	for actor: StyleAActor in _view._zombie_actors.values():
		actor._animation.mixer_applied.connect(func() -> void: poses[frame[0]] = poses.get(frame[0], 0) + 1)
	# A new player reports its very first pose twice.
	for step: int in 3:
		_view._process(1.0 / 60.0)
	poses.clear()
	for step: int in 6:
		frame[0] = step
		_view._process(1.0 / 60.0)
	for step: int in 6:
		assert_eq(poses.get(step, 0), 2, "frame %d" % step)


func test_near_zombies_and_a_view_without_a_camera_keep_the_player_running_by_itself() -> void:
	var actor: StyleAActor = _start_at(10.0)
	var at: float = actor._animation.current_animation_position
	for frame: int in 6:
		_view._process(1.0 / 60.0)
	assert_false(_is_manual(actor))
	assert_eq(actor._animation.current_animation_position, at, "the view does not touch its clip")
	_move_to(40.0)
	assert_true(_is_manual(actor))
	tree.root.get_camera_3d().current = false
	_view._process(1.0 / 60.0)
	assert_false(_is_manual(actor), "no camera")


func test_the_border_of_far_has_a_margin() -> void:
	var border: float = StyleAModels.actor_lod_distance_m()
	var margin: float = _settings().zombie_far_margin_m
	var actor: StyleAActor = _start_at(border - margin * 0.5)
	assert_false(_is_manual(actor), "not far yet")
	_move_to(border + margin * 0.5)
	assert_true(_is_manual(actor))
	_move_to(border - margin * 0.5)
	assert_true(_is_manual(actor), "still far")
	_move_to(border - margin * 1.5)
	assert_false(_is_manual(actor))


func test_the_detail_distance_has_a_margin() -> void:
	var border: float = _settings().zombie_detail_distance_m
	var margin: float = _settings().zombie_far_margin_m
	assert_eq(border, 12.0)
	var actor: StyleAActor = _start_at(border - margin * 0.5)
	assert_false(actor.is_light(), "not beyond it yet")
	_move_to(border + margin * 0.5)
	assert_true(actor.is_light())
	assert_false(_is_manual(actor), "posed every frame up to actor_lod_distance_m")
	_move_to(border - margin * 0.5)
	assert_true(actor.is_light(), "still light")
	_move_to(border - margin * 1.5)
	assert_false(actor.is_light())


## This many zombies away from the camera, the first at 3 m and each 0.1 m
## farther than the one before. `changes`: index -> what its row has instead.
func _horde(count: int, changes: Dictionary = {}) -> void:
	var camera: Vector3 = tree.root.get_camera_3d().global_position
	var rows: Array = []
	for index: int in count:
		var row: Dictionary = _row.duplicate()
		row["id"] = "zombie_%06d" % (index + 10)
		row["position"] = camera + Vector3(3.0 + 0.1 * float(index), 0.0, 0.0)
		row.merge(changes.get(index, {}), true)
		rows.append(ZombieNetProtocol.encode_row(row))
	_tick += TICKS
	_module.apply_join_fragment({"tick": _tick, "event_sequence": _sequence, "rows": rows})
	_view._process(1.0)
	assert_eq(_view._zombie_actors.size(), count)


func _light_ones() -> Array[int]:
	var light: Array[int] = []
	for id: String in _view._zombie_actors:
		if _view._zombie_actors[id].is_light():
			light.append(int(id.trim_prefix("zombie_")) - 10)
	light.sort()
	return light


func test_only_the_nearest_zombies_are_detailed() -> void:
	assert_eq(_settings().zombie_detail_count, 24)
	_start_at(5.0)
	_horde(24)
	assert_eq(_light_ones(), [] as Array[int])
	_horde(28)
	assert_eq(_light_ones(), [24, 25, 26, 27] as Array[int])
	# The farthest detailed one is at 5.3 m.
	var camera: Vector3 = tree.root.get_camera_3d().global_position
	_horde(28, {27: {"position": camera + Vector3(4.5, 0.0, 0.0)}})
	assert_eq(_light_ones(), [24, 25, 26, 27] as Array[int], "not closer by the margin")
	_horde(28, {27: {"position": camera + Vector3(4.0, 0.0, 0.0)}})
	assert_eq(_light_ones(), [23, 24, 25, 26] as Array[int], "it takes the place of the farthest")
	_horde(28)
	assert_eq(_light_ones(), [23, 24, 25, 26] as Array[int], "0.4 m farther than 23: within the margin")
	_horde(28, {27: {"position": camera + Vector3(6.5, 0.0, 0.0)}})
	assert_eq(_light_ones(), [24, 25, 26, 27] as Array[int])


func test_bodies_do_not_take_the_place_of_standing_zombies() -> void:
	_start_at(5.0)
	var dead: Dictionary = {"state": "dead", "health_fraction": 0.0}
	_horde(27, {0: dead, 1: dead, 26: dead})
	assert_eq(_light_ones(), [] as Array[int], "24 stand; a body follows the distance alone")
	var camera: Vector3 = tree.root.get_camera_3d().global_position
	_horde(27, {0: dead, 1: dead, 26: dead.merged({"position": camera + Vector3(13.0, 0.0, 0.0)})})
	assert_eq(_light_ones(), [26] as Array[int])


func test_the_engine_plays_a_clip_at_its_speed_across_far_and_near() -> void:
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	var actor: StyleAActor = StyleAActor.create("zombie", ID)
	var stepper := Stepper.new()
	stepper.actor = actor
	stepper.add_child(actor)
	tree.root.add_child(stepper)
	actor.sync_pose(Vector3.ZERO, 0.0, 1, 60.0, INF)
	var player: AnimationPlayer = actor._animation
	var length: float = player.current_animation_length
	var from: float = player.current_animation_position
	while stepper.frame < 40:
		await next_frame()
	assert_false(_is_manual(actor))
	var behind: float = fposmod(stepper.elapsed - (player.current_animation_position - from), length)
	_near(minf(behind, length - behind), 0.0, "no frame is lost or played twice in %f s" % stepper.elapsed)
	stepper.free()


## What the body shows every frame of its fall, played by the engine or not.
func _fall(distance_m: float, near_at_frame: int = -1) -> Array:
	var actor: StyleAActor = _start_at(distance_m)
	var log: Array = []
	_event({"event_type": ZombieService.EVENT_DIED, "source_id": "player_1"})
	for frame: int in 220:
		if frame == near_at_frame:
			actor.position = tree.root.get_camera_3d().global_position
		_view._combat_feel._process(1.0 / 60.0)
		_view._process(1.0 / 60.0)
		if not _is_manual(actor) and actor._animation.is_playing():
			actor._animation.advance(1.0 / 60.0)
		log.append([str(actor._animation.assigned_animation), snappedf(actor._animation.current_animation_position if actor._animation.is_playing() else 0.0, 0.0001), actor._combat_falling])
	assert_eq(str(actor._animation.assigned_animation), str(actor._clip(StyleAActor.LIE)))
	assert_false(actor._combat_falling)
	assert_false(actor._animation.is_playing(), "the lying pose is held")
	assert_false(_is_manual(actor), "a body is not left without its engine clock")
	after_each()
	return log


func test_a_far_fall_is_the_same_as_a_near_one_and_ends_lying() -> void:
	var near: Array = _fall(10.0)
	assert_eq(_fall(40.0), near)
	assert_eq(_fall(40.0, 5), near, "it comes near while it falls")
	assert_eq(_fall(40.0, 60), near, "it comes near in the rest of the clip")


func test_a_far_strike_ends_and_a_stop_holds_the_pose() -> void:
	var actor: StyleAActor = _start_at(40.0)
	var player: AnimationPlayer = actor._animation
	_event({"event_type": ZombieService.EVENT_ATTACKED, "target_id": "player_1", "wound_type": "scratch", "body_part": "torso", "damage": 1.0, "target_died": false})
	assert_ne(actor._one_shot, &"")
	var at: float = player.current_animation_position
	actor.set_combat_hitstop(true)
	for frame: int in 7:
		_view._process(1.0 / 60.0)
	assert_eq(player.current_animation_position, at, "stopped")
	actor.set_combat_hitstop(false)
	for frame: int in 3:
		_view._process(1.0 / 60.0)
	assert_true(player.current_animation_position - at < 5.5 / 60.0, "the time of the stop is not played afterwards")
	for frame: int in 240:
		_view._process(1.0 / 60.0)
	assert_eq(actor._one_shot, &"", "the strike ended")
	assert_eq(str(player.current_animation), str(actor._clip(StyleAActor.IDLE)))
	assert_true(_is_manual(actor))


func test_a_far_rise_ends_on_its_feet() -> void:
	var actor: StyleAActor = _start_at(40.0)
	actor.play_rise(0.5, 0.0)
	assert_eq(actor._one_shot, StyleAActor.RISE)
	var frames: int = 0
	while actor._one_shot == StyleAActor.RISE and frames < 400:
		_view._process(1.0 / 60.0)
		frames += 1
	var left: float = actor._animation.get_animation(actor._clip(StyleAActor.RISE)).length - 0.5
	assert_true(absf(float(frames) / 60.0 - left) < 4.5 / 60.0, "%d frames for %f s" % [frames, left])


func test_a_capsule_without_a_model_moves_with_its_transform() -> void:
	var actor: StyleAActor = _start(ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A)
	_view._remove_zombie_actor(ID)
	_view._zombie_actors[ID] = null
	_snapshot(Vector3(0.4, 0.0, 0.0))
	_view._process(_period() * 0.5)
	var batch: MultiMesh = _view._zombie_batches["chase"].multimesh
	assert_eq(batch.instance_count, 1)
	assert_eq(_view._zombie_batch_ids["chase"], PackedStringArray([ID]))
	_near(_view.zombie_visual_transform(ID).origin.x, 0.2, "halfway")
	# Headless keeps no instance transforms: only a real renderer can read them back.
	if DisplayServer.get_name() != "headless":
		_near(batch.get_instance_transform(0).origin.x, 0.2, "the capsule itself")
