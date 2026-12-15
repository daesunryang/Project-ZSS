extends "res://tools/capture_view.gd"
## Windowed before/after sheet. The same poses are projected in headless tests.

const SUBJECTS: PackedStringArray = ["player_000001", "dev_npc_seoyun", "dev_npc_dohyun"]
const SHOTS: PackedStringArray = ["idle", "attack"]
const SETTLE_FRAMES: int = 60
const PAIR_SPACING_M: float = 1.95
const MEMBER_SPACING_M: float = 0.84
const CAMERA_HEIGHT_M: float = 0.98
const VIEW_HEIGHT_M: float = 4.55
const IDLE_SEC: float = 0.5

var _shot: int = 0
var _subjects: Array[StyleAActor] = []


func _initialize() -> void:
	_path = OS.get_environment("ZSS_CAPTURE_PATH")
	if _path.is_empty() or DisplayServer.get_name() == "headless":
		push_error("[capture] use a window and set ZSS_CAPTURE_PATH to a new PNG path")
		quit(1)
		return
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	var world := Node3D.new()
	root.add_child(world)
	_subjects = populate(world)
	_wait_frames = SETTLE_FRAMES


## Three inherited pairs (a/b/c), followed by two generic zombies.
static func populate(world: Node3D) -> Array[StyleAActor]:
	var environment := WorldEnvironment.new()
	environment.environment = load("res://data/tuning/environment_mood_settings.tres") as Environment
	world.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	world.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = VIEW_HEIGHT_M
	camera.position = Vector3(0.0, CAMERA_HEIGHT_M, 5.0)
	world.add_child(camera)
	camera.make_current()
	var catalog := AppearanceCatalog.load_directory()
	var npcs := NpcCatalog.load_directory()
	var actors: Array[StyleAActor] = []
	for i: int in SUBJECTS.size():
		var id := SUBJECTS[i]
		var selection := catalog.restore_selection({"age": "old", "beard": "full", "face_shape": "square",
			"hair_color": "gray", "body_type": "sturdy", "skin_tone": "tone_6", "glasses": "glasses"})
		var job := ""
		if i > 0:
			var npc := npcs.get_definition(id)
			selection = npc.appearance
			job = PersonOutfit.job_for(npc)
		var human := StyleAActor.create("person", id, job)
		human.apply_appearance(catalog, selection, StyleAActor.MODEL_HEIGHT_M)
		actors.append(human)
		var zombie := StyleAActor.create("zombie", "zombie_%d" % i, "", true)
		zombie.apply_zombie_look(catalog, ZombieLook.inherited(selection, id, job), StyleAActor.MODEL_HEIGHT_M)
		actors.append(zombie)
	actors.append(StyleAActor.create("zombie", "zombie_3"))
	actors.append(StyleAActor.create("zombie", "zombie_4"))
	for i: int in actors.size():
		var actor := actors[i]
		world.add_child(actor)
		var pair_center: float = (floorf(i * 0.5) - 1.5) * PAIR_SPACING_M
		actor.position.x = pair_center + (i % 2 - 0.5) * MEMBER_SPACING_M
		actor.sync_pose(actor.position, PI, 1, 30.0, INF)
		actor._animation.advance(IDLE_SEC)
		actor._animation.speed_scale = 0.0
	return actors


## Freeze the actual confirmed contact pose, independent of frame rate.
static func attack(actors: Array[StyleAActor]) -> void:
	for actor: StyleAActor in actors:
		if actor.is_modular_zombie():
			actor.play_zombie_attack("scratch", PI)
			actor._animation.speed_scale = 0.0


func _process(_delta: float) -> bool:
	if _wait_frames > 0:
		_wait_frames -= 1
		return false
	var target := "%s-%s.png" % [_path.get_basename(), SHOTS[_shot]]
	if FileAccess.file_exists(target) or _subjects.size() != 8:
		push_error("[capture] existing file or missing subjects: " + target)
		quit(1)
		return false
	_capture(target)
	if not FileAccess.file_exists(target):
		quit(1)
		return false
	_shot += 1
	if _shot == SHOTS.size():
		return true
	attack(_subjects)
	_wait_frames = SETTLE_FRAMES
	return false
