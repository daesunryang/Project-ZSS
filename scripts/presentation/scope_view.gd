class_name ScopeView
extends CanvasLayer
## Looking through the scope on the own gun (docs/11 §2.30): the camera is at the
## glass and sees that much nearer, around the round picture it is black, and the
## own body is not in it. Presentation only: where a shot goes is the server's.
## All numbers PROVISIONAL.

const SHADER: Shader = preload("res://assets/shaders/scope.gdshader")
## Under the HUD.
const LAYER: int = 0
## The glass, from the muzzle up and from the middle of the body ahead.
const ABOVE_BARREL_M: float = 0.05
const AHEAD_M: float = 0.25
## The height of a chest, over the ground this far ahead: there the middle of the
## picture is, up a slope and down.
const AT_CHEST_M: float = 1.25
const LOOKED_AT_M: float = 30.0
## Drawn on this layer only, the own body is seen by no camera but still throws
## its shadow.
const UNSEEN_LAYERS: int = 1 << 19
## The words over things on the ground: so near they would fill the picture.
const LABEL_LAYERS: int = 1 << 18
const HIDDEN_LAYERS: int = UNSEEN_LAYERS | LABEL_LAYERS

var _usual_fov_deg: float = 0.0
## Rows [what was taken out of the picture, its layers before].
var _unseen: Array[Array] = []
var _line: Label = Label.new()


func _init() -> void:
	layer = LAYER
	visible = false
	var glass: ColorRect = ColorRect.new()
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	glass.material = material
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(glass)
	_line.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_line.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_line.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_line)


## One frame of it. `feet`: where the own player is drawn, `muzzle_y`: the height
## of the muzzle, `raised_rad`: up from the usual, `body`: what must not be seen,
## `line`: what is written under the picture.
func look(camera: Camera3D, feet: Vector3, muzzle_y: float, yaw: float, raised_rad: float, zoom: float, body: Node, line: String = "") -> void:
	if not visible:
		visible = true
		_usual_fov_deg = camera.fov
		camera.cull_mask &= ~HIDDEN_LAYERS
	_line.text = line
	# Every frame: a shot takes the gun into its pieces, clothes may change.
	for drawn: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		if drawn.layers != UNSEEN_LAYERS:
			_unseen.append([drawn, drawn.layers])
			drawn.layers = UNSEEN_LAYERS
	camera.fov = narrowed_fov_deg(_usual_fov_deg, zoom)
	var eye: Vector3 = FirearmHitRules.point_along(Vector3(feet.x, muzzle_y + ABOVE_BARREL_M, feet.z), yaw, AHEAD_M)
	var chest: Vector3 = GroundHeight.lifted(FirearmHitRules.point_along(Vector3(feet.x, 0.0, feet.z), yaw, LOOKED_AT_M)) + Vector3.UP * AT_CHEST_M
	var pitch: float = atan2(chest.y - eye.y, LOOKED_AT_M) + raised_rad
	camera.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), eye)


func leave(camera: Camera3D) -> void:
	if not visible:
		return
	visible = false
	camera.fov = _usual_fov_deg
	camera.cull_mask |= HIDDEN_LAYERS
	for row: Array in _unseen:
		if is_instance_valid(row[0]):
			(row[0] as GeometryInstance3D).layers = row[1]
	_unseen.clear()


## The angle of view that makes everything `zoom` times as large.
static func narrowed_fov_deg(fov_deg: float, zoom: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov_deg) * 0.5) / zoom))
