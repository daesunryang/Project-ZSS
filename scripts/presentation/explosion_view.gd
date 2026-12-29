class_name ExplosionView
extends Node3D
## One explosion: the picture, the flash that lights what is around and the
## sound (docs/11 §2.24). Presentation only: it hurts nobody and moves
## nothing. Add it where something blew up, on the ground; it plays once and
## frees itself.
##
## The picture is a flipbook (CREDITS.md). Size, brightness, times and
## loudness are PROVISIONAL (docs/15 §53).

const SHADER: Shader = preload("res://assets/shaders/explosion.gdshader")
const ATLAS: Texture2D = preload("res://assets/textures/explosion/blast.png")
const SOUND: AudioStream = preload("res://assets/audio/explosion/blast.ogg")
const SOUND_BUS: StringName = &"SFX"
const LAST_PICTURE: float = 63.0
const PICTURE_SEC: float = 3.0
## Below 1 the fire bursts out fast and the smoke stays longer.
const PICTURE_PACE: float = 0.8
const SIZE_M: float = 8.0
## Where the ground is in the picture (0 top, 1 bottom).
const FOOT: float = 0.8
const GAIN: float = 1.6
## Name tags and item names (priority 0) stay readable in front of it.
const PRIORITY: int = -1
const VISIBLE_M: float = 150.0
const LIGHT_COLOR: Color = Color(1.0, 0.7, 0.4)
const LIGHT_ENERGY: float = 9.0
const LIGHT_RANGE_M: float = 18.0
const LIGHT_HEIGHT_M: float = 1.6
const LIGHT_SEC: float = 1.2
const SOUND_DB: float = 6.0
const SOUND_UNIT_M: float = 12.0
const SOUND_REACH_M: float = 150.0

static var _material: ShaderMaterial = null

var _age_sec: float = 0.0
var _picture: MeshInstance3D = MeshInstance3D.new()
var _light: OmniLight3D = OmniLight3D.new()
var _sound: AudioStreamPlayer3D = AudioStreamPlayer3D.new()


func _init() -> void:
	name = "Explosion"
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.render_priority = PRIORITY
		_material.set_shader_parameter(&"atlas", ATLAS)
		_material.set_shader_parameter(&"gain", GAIN)
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = Vector2(SIZE_M, SIZE_M)
	mesh.center_offset = Vector3(0.0, (FOOT - 0.5) * SIZE_M, 0.0)
	mesh.material = _material
	_picture.mesh = mesh
	_picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_picture.visibility_range_end = VISIBLE_M
	# The shader turns the quad: whichever way, it stays in this box.
	_picture.custom_aabb = AABB(-Vector3.ONE * SIZE_M, Vector3.ONE * SIZE_M * 2.0)
	add_child(_picture)
	_light.light_color = LIGHT_COLOR
	_light.omni_range = LIGHT_RANGE_M
	_light.position.y = LIGHT_HEIGHT_M
	_light.shadow_enabled = true
	add_child(_light)
	_sound.stream = SOUND
	_sound.bus = SOUND_BUS
	_sound.volume_db = SOUND_DB
	_sound.unit_size = SOUND_UNIT_M
	_sound.max_distance = SOUND_REACH_M
	_sound.position.y = LIGHT_HEIGHT_M
	_sound.autoplay = true
	add_child(_sound)
	_process(0.0)


## One that nobody sees or hears. The engine builds the shaders of a picture
## and of a lamp's shadows the first time they are in the world, and the game
## stands still meanwhile: do it before a real blast needs them.
static func unseen() -> ExplosionView:
	var blast: ExplosionView = ExplosionView.new()
	blast._picture.layers = 0
	blast._light.light_color = Color.BLACK
	blast._sound.autoplay = false
	return blast


func _process(delta: float) -> void:
	_age_sec += delta
	_picture.visible = _age_sec < PICTURE_SEC
	_picture.set_instance_shader_parameter(&"cursor", picture_at(_age_sec))
	_light.light_energy = LIGHT_ENERGY * pow(maxf(1.0 - _age_sec / LIGHT_SEC, 0.0), 2.0)
	_light.visible = _age_sec < LIGHT_SEC
	if _age_sec >= maxf(PICTURE_SEC, SOUND.get_length()):
		queue_free()


## The picture (0 to 63, and between two of them) shown this long after the blast.
static func picture_at(age_sec: float) -> float:
	return LAST_PICTURE * pow(clampf(age_sec / PICTURE_SEC, 0.0, 1.0), PICTURE_PACE)
