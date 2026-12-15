class_name CharacterCreationPreview
extends VBoxContainer
## Local dressing view. The viewport owns the whole 3D scene for one opening.

const PREVIEW_ID: String = "player_preview"
const CAMERA_POSITION := Vector3(0.0, 1.30, 4.35)
const CAMERA_TARGET := Vector3(0.0, 0.96, 0.0)
const CAMERA_FOV_DEG: float = 28.0
const LIGHT_ANGLES_DEG := Vector3(-35.0, -25.0, 0.0)
const FLOOR_SIZE := Vector2(12.0, 12.0)
const FLOOR_COLOR := Color("454e57")
const BUTTON_TURN: float = PI / 6.0
const DRAG_RAD_PER_PIXEL: float = 0.01
const IDLE_TICK_RATE: float = 30.0

@onready var _container: SubViewportContainer = %PreviewContainer
var _viewport: SubViewport
var _actor: StyleAActor
var _selection: Dictionary = {}
var _dragging: bool = false


func _ready() -> void:
	%RotateLeft.pressed.connect(_turn.bind(-BUTTON_TURN))
	%RotateRight.pressed.connect(_turn.bind(BUTTON_TURN))
	%PreviewArea.gui_input.connect(_on_preview_input)


## Create the rig only for a visible screen, using the current model set.
func open(catalog: AppearanceCatalog, selection: Dictionary) -> void:
	if _viewport == null:
		_actor = StyleAActor.create("person", PREVIEW_ID)
		if _actor == null:
			GameLogger.error("character", "preview actor unavailable", {"entity_id": PREVIEW_ID, "operation": "open_preview"})
			hide()
			return
		show()
		_viewport = SubViewport.new()
		_viewport.own_world_3d = true
		_container.add_child(_viewport)
		_build_stage()
		_viewport.add_child(_actor)
		# The camera is on +Z. Gameplay yaw PI faces it.
		_actor.sync_pose(Vector3.ZERO, PI, 1, IDLE_TICK_RATE, INF)
	update_selection(catalog, selection)


## No appearance work on animation frames, dragging or an unchanged choice.
func update_selection(catalog: AppearanceCatalog, selection: Dictionary) -> void:
	if _actor == null or _selection == selection:
		return
	_actor.apply_appearance(catalog, selection, StyleAActor.MODEL_HEIGHT_M)
	_selection = selection.duplicate()


## The screen stays in ClientView after confirmation. Release the stage now.
func close() -> void:
	_dragging = false
	_selection.clear()
	_actor = null
	if _viewport != null:
		_viewport.free()
		_viewport = null


func _build_stage() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = load("res://data/tuning/environment_mood_settings.tres") as Environment
	_viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = LIGHT_ANGLES_DEG
	light.shadow_enabled = true
	_viewport.add_child(light)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = FLOOR_SIZE
	var material := StandardMaterial3D.new()
	material.albedo_color = FLOOR_COLOR
	floor_mesh.material = material
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	_viewport.add_child(ground)
	var camera := Camera3D.new()
	camera.fov = CAMERA_FOV_DEG
	_viewport.add_child(camera)
	camera.look_at_from_position(CAMERA_POSITION, CAMERA_TARGET)
	camera.make_current()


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
