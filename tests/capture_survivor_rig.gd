extends "res://tools/capture_view.gd"
## Windowed rig review, separate from the live appearance catalog.
## Without ZSS_CAPTURE_PATH, drag to turn, 1..4 change motion, F toggles
## faces, Space pauses, arrows turn 30 degrees and Esc closes the window.
## A new ZSS_CAPTURE_PATH saves one deterministic PNG. Optional variables:
## ZSS_RIG_CLIP=idle|walk|run|crouch_walk, ZSS_RIG_VIEW=front|side|back|faces,
## ZSS_RIG_PHASE=0..1 (fraction of the clip), ZSS_RIG_YAW=degrees (override).

const MODELS: PackedStringArray = [
	"res://assets/models/realpilot/survivors/survivor_male.glb",
	"res://assets/models/realpilot/survivors/survivor_female.glb",
]
const CLIPS: Array[StringName] = [&"idle", &"walk", &"run", &"crouch_walk"]
const VIEWS: Dictionary[String, float] = {"front": 0.0, "side": 90.0, "back": 180.0, "faces": 0.0}
const FEMALE_SCALE: float = 1.68 / 1.80
const BODY_OFFSET_M: float = 0.58
const FACE_OFFSET_M: float = 0.31
const FACE_CAMERA := Vector3(0.0, 1.61, 2.6)
const FACE_FOV_DEG: float = 15.0
const SETTLE_FRAMES: int = 40
const DEFAULT_PHASE: float = 0.20

var _subjects: Array[StyleAActor] = []
var _camera: Camera3D
var _clip: StringName = &"idle"
var _phase: float = DEFAULT_PHASE
var _angle: float = 0.0
var _faces: bool = false
var _frozen: bool = false


func _initialize() -> void:
	_path = OS.get_environment("ZSS_CAPTURE_PATH")
	if DisplayServer.get_name() == "headless" or not _read_options():
		push_error("[survivor] use a window, valid shot options and a new PNG path")
		quit(1)
		return
	var world := Node3D.new()
	root.add_child(world)
	_build_stage(world)
	for i: int in MODELS.size():
		var actor := load_actor(i)
		if actor == null:
			push_error("[survivor] could not load rig " + MODELS[i])
			quit(1)
			return
		world.add_child(actor)
		_subjects.append(actor)
	_frame_pair()
	_frozen = not _path.is_empty()
	_play()
	if _frozen:
		_wait_frames = SETTLE_FRAMES
	else:
		root.title = "LAST HAVEN   |   1 대기   2 걷기   3 달리기   4 웅크리기   F 얼굴   드래그 회전   Space 일시정지   Esc 닫기"
		root.window_input.connect(_on_input)


func _read_options() -> bool:
	var view := OS.get_environment("ZSS_RIG_VIEW")
	if view.is_empty():
		view = "front"
	var motion := OS.get_environment("ZSS_RIG_CLIP")
	if not motion.is_empty():
		_clip = StringName(motion)
	var phase := OS.get_environment("ZSS_RIG_PHASE")
	var yaw := OS.get_environment("ZSS_RIG_YAW")
	if not valid_shot(view, _clip, phase, yaw):
		return false
	_faces = view == "faces"
	_angle = deg_to_rad(VIEWS[view] if yaw.is_empty() else yaw.to_float())
	if not phase.is_empty():
		_phase = phase.to_float()
	return _path.is_empty() or (_path.get_extension().to_lower() == "png" and not FileAccess.file_exists(_path))


## A bad option must not silently produce a plausible shot of a different pose.
static func valid_shot(view: String, motion: StringName, phase: String, yaw: String) -> bool:
	if not VIEWS.has(view) or not CLIPS.has(motion) or (view == "faces" and motion != &"idle"):
		return false
	if not phase.is_empty() and (not phase.is_valid_float() or not (phase.to_float() >= 0.0 and phase.to_float() <= 1.0)):
		return false
	return yaw.is_empty() or (yaw.is_valid_float() and is_finite(yaw.to_float()))


## Load through the same actor and skeleton setup used in the game.
static func load_actor(index: int) -> StyleAActor:
	var scene := load(MODELS[index]) as PackedScene
	var actor := StyleAActor._instantiate_scene(scene, false)
	if actor == null:
		return null
	if actor._skeleton == null or not actor._animation.has_animation(&"crouch_walk"):
		actor.free()
		return null
	actor.scale = Vector3.ONE if index == 0 else Vector3.ONE * FEMALE_SCALE
	return actor


func _build_stage(world: Node3D) -> void:
	var environment := WorldEnvironment.new()
	environment.environment = load("res://data/tuning/environment_mood_settings.tres") as Environment
	world.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = CharacterCreationPreview.LIGHT_ANGLES_DEG
	light.shadow_enabled = true
	light.shadow_opacity = 0.72
	light.directional_shadow_max_distance = 12.0
	world.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15.0, 50.0, 0.0)
	fill.light_energy = 0.22
	fill.light_color = Color("dfebff")
	world.add_child(fill)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = CharacterCreationPreview.FLOOR_SIZE
	var material := StandardMaterial3D.new()
	material.albedo_color = CharacterCreationPreview.FLOOR_COLOR
	plane.material = material
	ground.mesh = plane
	world.add_child(ground)
	_camera = Camera3D.new()
	world.add_child(_camera)
	_camera.make_current()


func _frame_pair() -> void:
	if _faces:
		_camera.fov = FACE_FOV_DEG
		_camera.look_at_from_position(FACE_CAMERA, Vector3.UP * FACE_CAMERA.y)
	else:
		_camera.fov = CharacterCreationPreview.CAMERA_FOV_DEG
		_camera.look_at_from_position(CharacterCreationPreview.CAMERA_POSITION, CharacterCreationPreview.CAMERA_TARGET)
	for i: int in _subjects.size():
		var actor := _subjects[i]
		actor.position.x = (-1.0 if i == 0 else 1.0) * (FACE_OFFSET_M if _faces else BODY_OFFSET_M)
		actor.position.y = FACE_CAMERA.y * (1.0 - actor.scale.y) if _faces else 0.0
		actor.rotation.y = _angle


func _play() -> void:
	for actor: StyleAActor in _subjects:
		var player := actor._animation
		var clip: StringName = &"idle" if _faces else _clip
		var animation := player.get_animation(clip)
		animation.loop_mode = Animation.LOOP_LINEAR
		player.play(clip, 0.0)
		player.seek(_phase * animation.length, true)
		player.speed_scale = 0.0 if _frozen else 1.0


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_angle += event.relative.x * CharacterCreationPreview.DRAG_RAD_PER_PIXEL
		_frame_pair()
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			_clip = CLIPS[key.keycode - KEY_1]
			_faces = false
			_frame_pair()
			_play()
		KEY_F:
			_faces = not _faces
			_frame_pair()
			_play()
		KEY_LEFT, KEY_RIGHT:
			_angle += CharacterCreationPreview.BUTTON_TURN * (-1.0 if key.keycode == KEY_LEFT else 1.0)
			_frame_pair()
		KEY_SPACE:
			_frozen = not _frozen
			for actor: StyleAActor in _subjects:
				actor._animation.speed_scale = 0.0 if _frozen else 1.0
		KEY_ESCAPE:
			quit()


func _process(_delta: float) -> bool:
	if _path.is_empty():
		return false
	if _wait_frames > 0:
		_wait_frames -= 1
		return false
	_capture(_path)
	if not FileAccess.file_exists(_path):
		quit(1)
		return false
	return true
