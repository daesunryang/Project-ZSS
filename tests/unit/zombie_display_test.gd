extends TestCase
## Zombies are drawn between two snapshots (docs/15 ZS-02) on a real ClientView
## fed by the real mirror, without a network: only what is drawn moves.

const ID: String = "zombie_000001"
const TICKS: int = 6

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
