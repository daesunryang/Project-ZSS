extends "res://tools/capture_view.gd"
## Windowed visual check. Keep the same four subjects in frame independent
## of map, session or AI movement. See notes/people-game-link.md.

const SUBJECTS: PackedStringArray = ["dev_npc_seoyun", "dev_npc_malsun", "dev_npc_dohyun"]
const CAMERA_POSITION := Vector3(0.0, 1.35, 5.0)
const SPACING_M: float = 1.05
const SETTLE_FRAMES: int = 60


func _initialize() -> void:
	_path = OS.get_environment("ZSS_CAPTURE_PATH")
	if _path.is_empty():
		push_error("Set ZSS_CAPTURE_PATH to the output PNG path")
		quit(1)
		return
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	var world := Node3D.new()
	root.add_child(world)
	populate(world)
	_wait_frames = SETTLE_FRAMES
	_steps = [{"kind": STEP_CAPTURE, "path": _path}]


## Shared with the headless check of subject count and camera framing.
static func populate(world: Node3D) -> void:
	var environment := WorldEnvironment.new()
	environment.environment = load("res://data/tuning/environment_mood_settings.tres") as Environment
	world.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	world.add_child(light)
	var camera := Camera3D.new()
	camera.fov = 28.0
	world.add_child(camera)
	camera.look_at_from_position(CAMERA_POSITION, Vector3.UP)
	camera.make_current()
	var catalog := AppearanceCatalog.load_directory()
	var actor := StyleAActor.create("person", "player_000001")
	world.add_child(actor)
	actor.position.x = -1.5 * SPACING_M
	actor.apply_appearance(catalog, {"age": "old", "beard": "full", "face_shape": "square",
		"hair_color": "gray", "body_type": "sturdy"}, StyleAActor.MODEL_HEIGHT_M)
	actor.sync_pose(actor.position, PI, 1, 30.0, INF)
	var definitions := NpcCatalog.load_directory()
	var rows: Dictionary = {}
	for i: int in SUBJECTS.size():
		var npc := definitions.get_definition(SUBJECTS[i])
		rows[SUBJECTS[i]] = {
			NpcNetProtocol.KEY_NAME: npc.display_name, NpcNetProtocol.KEY_APPEARANCE: npc.appearance,
			NpcNetProtocol.KEY_POSITION: Vector3.RIGHT * (i - 0.5) * SPACING_M,
			NpcNetProtocol.KEY_YAW: PI, NpcNetProtocol.KEY_POSTURE: NpcNetProtocol.POSTURE_STANDING,
		}
	var visuals := NpcVisuals.new(world, ClientPresentationSettings.new())
	visuals.sync(rows, catalog, 1)


func _process(delta: float) -> bool:
	super._process(delta)
	return _done
