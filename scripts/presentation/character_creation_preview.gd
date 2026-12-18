class_name CharacterCreationPreview
extends VBoxContainer
## Local dressing view. The viewport owns the whole 3D scene for one opening.
## It shows either the 13-slot actor or, for the detailed look (C plan 3D),
## the SurvivorParts model standing front-on in its breathing idle.

const PREVIEW_ID: String = "player_preview"
const CAMERA_POSITION := Vector3(0.0, 1.30, 4.35)
const CAMERA_TARGET := Vector3(0.0, 0.96, 0.0)
const CAMERA_FOV_DEG: float = 28.0
## Face close-up. The preview is tall and narrow, so the close-up fixes the
## width (KEEP_WIDTH): FACE_FOV_DEG is horizontal and shows about 0.38 m at
## FACE_DISTANCE_M, enough for the trail hat's brim with a margin.
const FACE_TARGET_M: float = 1.58
const FACE_DISTANCE_M: float = 2.55
const FACE_FOV_DEG: float = 8.5
## Low enough that a hat brim's shadow ends on the forehead, not across the
## eyes (at -35 its soft edge drew a grainy band under them).
const LIGHT_ANGLES_DEG := Vector3(-20.0, -25.0, 0.0)
## The key light's shadows only need the stage: a short range gives the
## shadow map enough texels that a hat brim does not draw a blocky grid
## over the eyes.
const SHADOW_DISTANCE_M: float = 6.0
const SHADOW_BLUR: float = 1.5
## A shadowless fill from the camera side lifts what the brim shades (eyes,
## face) and keeps the key light's modelling.
const FILL_ANGLES_DEG := Vector3(-10.0, 20.0, 0.0)
const FILL_ENERGY: float = 0.45
const FLOOR_SIZE := Vector2(12.0, 12.0)
const FLOOR_COLOR := Color("454e57")
const BUTTON_TURN: float = PI / 6.0
const DRAG_RAD_PER_PIXEL: float = 0.01
const IDLE_TICK_RATE: float = 30.0
const FACE_TEXT: String = "얼굴 확대"
const BODY_TEXT: String = "전신 보기"

@onready var _container: SubViewportContainer = %PreviewContainer
@onready var _face_button: Button = %FaceButton
var _viewport: SubViewport
var _camera: Camera3D
var _actor: StyleAActor
## Set while the detailed model is shown (its actor is _actor).
var _parts: SurvivorParts
var _selection: Dictionary = {}
var _look: Dictionary = {}
var _face: bool = false
var _dragging: bool = false


func _ready() -> void:
	%RotateLeft.pressed.connect(_turn.bind(-BUTTON_TURN))
	%RotateRight.pressed.connect(_turn.bind(BUTTON_TURN))
	%PreviewArea.gui_input.connect(_on_preview_input)
	_face_button.pressed.connect(func() -> void: set_face(not _face))
	_face_button.text = FACE_TEXT


## Create the stage only for a visible screen. `look` is a checked
## SurvivorLook document ({} = show the 13 slots).
func open(catalog: AppearanceCatalog, selection: Dictionary, look: Dictionary = {}) -> void:
	if _viewport == null:
		_viewport = SubViewport.new()
		_viewport.own_world_3d = true
		_container.add_child(_viewport)
		_build_stage()
	show_choice(catalog, selection, look)


## No appearance work on animation frames, dragging or an unchanged choice.
func show_choice(catalog: AppearanceCatalog, selection: Dictionary, look: Dictionary = {}) -> void:
	if _viewport == null:
		return
	var model: String = str(look.get(SurvivorLook.KEY_SEX, ""))
	var shown: String = _parts.sex if _parts != null else ""
	if _actor == null or model != shown:
		if not _replace_actor(model):
			return
		_selection.clear()
		_look.clear()
	if _parts != null:
		if _look != look:
			_parts.apply(SurvivorLook.to_values(look), true, false)
			_look = look.duplicate(true)
	elif _selection != selection:
		_actor.apply_appearance(catalog, selection, StyleAActor.MODEL_HEIGHT_M)
		_selection = selection.duplicate()
	_frame()


## The 13-slot actor (kept for callers of the older path).
func update_selection(catalog: AppearanceCatalog, selection: Dictionary) -> void:
	show_choice(catalog, selection)


## The model's current actor (tests and tools).
func actor() -> StyleAActor:
	return _actor


func is_face() -> bool:
	return _face


## Close-up on the face, or the whole figure. The angle stays.
func set_face(enabled: bool) -> void:
	_face = enabled
	_face_button.text = BODY_TEXT if enabled else FACE_TEXT
	_frame()


## The screen stays in ClientView after confirmation. Release the stage now.
func close() -> void:
	_dragging = false
	_selection.clear()
	_look.clear()
	_actor = null
	_parts = null
	_camera = null
	if _viewport != null:
		_viewport.free()
		_viewport = null


## Swaps the model and keeps the angle. "" = the 13-slot actor.
func _replace_actor(model: String) -> bool:
	var angle: float = _actor.rotation.y if _actor != null else 0.0
	var turned: bool = _actor != null
	if _actor != null:
		_actor.free()
	_actor = null
	_parts = null
	if model.is_empty():
		_actor = StyleAActor.create("person", PREVIEW_ID)
	else:
		_parts = SurvivorParts.create(model)
		_actor = _parts.actor if _parts != null else null
	if _actor == null:
		GameLogger.error("character", "preview actor unavailable", {"entity_id": PREVIEW_ID, "operation": "open_preview", "model": model})
		_parts = null
		hide()
		return false
	show()
	_viewport.add_child(_actor)
	# The camera is on +Z. Gameplay yaw PI faces it.
	_actor.sync_pose(Vector3.ZERO, PI, 1, IDLE_TICK_RATE, INF)
	if turned:
		_actor.rotation.y = angle
	return true


func _build_stage() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = load("res://data/tuning/environment_mood_settings.tres") as Environment
	_viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = LIGHT_ANGLES_DEG
	light.shadow_enabled = true
	light.shadow_blur = SHADOW_BLUR
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = SHADOW_DISTANCE_M
	_viewport.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = FILL_ANGLES_DEG
	fill.light_energy = FILL_ENERGY
	_viewport.add_child(fill)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = FLOOR_SIZE
	var material := StandardMaterial3D.new()
	material.albedo_color = FLOOR_COLOR
	floor_mesh.material = material
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	_viewport.add_child(ground)
	_camera = Camera3D.new()
	_viewport.add_child(_camera)
	_camera.make_current()


func _frame() -> void:
	if _camera == null:
		return
	if _face and _actor != null:
		var target: float = FACE_TARGET_M * _actor.scale.y
		_camera.keep_aspect = Camera3D.KEEP_WIDTH
		_camera.fov = FACE_FOV_DEG
		_camera.look_at_from_position(Vector3(0.0, target, FACE_DISTANCE_M), Vector3.UP * target)
	else:
		_camera.keep_aspect = Camera3D.KEEP_HEIGHT
		_camera.fov = CAMERA_FOV_DEG
		_camera.look_at_from_position(CAMERA_POSITION, CAMERA_TARGET)


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		_dragging = (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if _dragging:
			_turn(event.relative.x * DRAG_RAD_PER_PIXEL)


func _turn(angle: float) -> void:
	if _actor != null:
		_actor.rotation.y += angle
