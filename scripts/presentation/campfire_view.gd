class_name CampfireView
extends Node3D
## The flames, the smoke and the light of one completed campfire (docs/11
## §2.23). Presentation only: StructureVisuals puts one on every completed
## piece named DEFINITION_ID and frees it with the piece. The base (stones
## and logs) is an ordinary structure model.
##
## The firewood that still burns (`fuel`, the server's count) decides how
## large it is: the area of the flames grows with the wood, so the size with
## its square root. A change is not a jump, and without wood nothing burns.
##
## Both pictures are flipbooks (CREDITS.md) played by the shaders, the same
## moment for everybody who looks at the same fire. Sizes, brightness, reach
## and loudness are PROVISIONAL (docs/15 §52).
##
## It is heard as well: the fire as loud as it is large, a sizzle while
## somebody cooks, a knock when wood is added (tools/audio/campfire_sounds.mjs
## makes the files; the two loops repeat by their import setting).

const DEFINITION_ID: String = "campfire"
const FLAMES_SHADER: Shader = preload("res://assets/shaders/campfire_flames.gdshader")
const SMOKE_SHADER: Shader = preload("res://assets/shaders/campfire_smoke.gdshader")
const FLAMES_ATLAS: String = "res://assets/textures/campfire/flames.png"
const SMOKE_ATLAS: String = "res://assets/textures/campfire/smoke.png"
const FLAMES_LOOP_SEC: float = 5.0
const SMOKE_LOOP_SEC: float = 3.5714
const FLAMES_SIZE_M: float = 1.5
const SMOKE_SIZE_M: float = 3.2
## Where the foot of the fire and of the smoke stands in its picture (0 top, 1 bottom).
const FLAMES_FOOT: float = 0.80
const SMOKE_FOOT: float = 0.76
const FLAMES_HEIGHT_M: float = 0.06
const SMOKE_HEIGHT_M: float = 0.75
const FLAMES_GAIN: float = 1.0
const SMOKE_GAIN: float = 1.5
## Name tags and item names (priority 0) stay readable in front of the smoke.
const SMOKE_PRIORITY: int = -3
const FLAMES_PRIORITY: int = -2
const VISIBLE_M: float = 90.0
const LIGHT_COLOR: Color = Color(1.0, 0.62, 0.3)
const LIGHT_ENERGY: float = 2.2
const LIGHT_RANGE_M: float = 8.0
const LIGHT_HEIGHT_M: float = 0.7
const LIGHT_FADE_FROM_M: float = 45.0
const LIGHT_FADE_M: float = 15.0
## The sizes above are those of a fire of this many pieces of wood (what it
## is built of); sizes a second while it grows or dies down.
const FULL_SIZE_FUEL: float = 4.0
const GROWTH_PER_SEC: float = 0.6
const FIRE_SOUND: AudioStream = preload("res://assets/audio/campfire/fire.ogg")
const SIZZLE_SOUND: AudioStream = preload("res://assets/audio/campfire/sizzle.ogg")
const WOOD_SOUND: AudioStream = preload("res://assets/audio/campfire/wood.ogg")
const SOUND_BUS: StringName = &"SFX"
## At size 1, heard from SOUND_UNIT_M; closer and larger is louder.
const FIRE_DB: float = 0.0
const SIZZLE_DB: float = -14.0
const WOOD_DB: float = -4.0
const SOUND_UNIT_M: float = 4.0
const SOUND_REACH_M: float = 25.0
const SOUND_UNFILTERED_HZ: float = 20500.0
const SIZZLE_FADE_SEC: float = 0.6

static var _flames_material: ShaderMaterial = null
static var _smoke_material: ShaderMaterial = null

## Pieces of firewood that burn now. More of them on a fire that stands: a
## piece was put on it.
var fuel: int = 0:
	set(value):
		if value > fuel and is_inside_tree():
			_wood_sound.play()
		fuel = value
## Somebody cooks at it.
var cooking: bool = false

var _phase_sec: float = 0.0
var _size: float = 0.0
var _flames: MeshInstance3D = null
var _smoke: MeshInstance3D = null
var _light: OmniLight3D = OmniLight3D.new()
var _fire_sound: AudioStreamPlayer3D = null
var _sizzle_sound: AudioStreamPlayer3D = null
var _wood_sound: AudioStreamPlayer3D = null
var _sizzle: float = 0.0


## `place` (its tile) decides how far ahead of the others this fire is, so a
## rebuilt campfire goes on where it was, at the size it has.
func _init(place: Vector2i, burning_fuel: int) -> void:
	name = "Campfire_%d_%d" % [place.x, place.y]
	_phase_sec = float(posmod(place.x * 7 + place.y * 13, 50)) * 0.1
	if _flames_material == null:
		_flames_material = _material(FLAMES_SHADER, FLAMES_ATLAS, FLAMES_LOOP_SEC, FLAMES_GAIN, FLAMES_PRIORITY)
		_smoke_material = _material(SMOKE_SHADER, SMOKE_ATLAS, SMOKE_LOOP_SEC, SMOKE_GAIN, SMOKE_PRIORITY)
	_smoke = _add_quad(_smoke_material, SMOKE_SIZE_M, SMOKE_FOOT)
	_flames = _add_quad(_flames_material, FLAMES_SIZE_M, FLAMES_FOOT)
	_flames.position.y = FLAMES_HEIGHT_M
	_light.light_color = LIGHT_COLOR
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = LIGHT_FADE_FROM_M
	_light.distance_fade_length = LIGHT_FADE_M
	add_child(_light)
	_fire_sound = _add_sound(FIRE_SOUND)
	_sizzle_sound = _add_sound(SIZZLE_SOUND)
	_wood_sound = _add_sound(WOOD_SOUND)
	_wood_sound.volume_db = WOOD_DB
	fuel = burning_fuel
	_resize(size_for(fuel))
	_process(0.0)


static func size_for(units: int) -> float:
	return sqrt(float(units) / FULL_SIZE_FUEL)


## The size it is shown at now.
func shown_size() -> float:
	return _size


## Growing, dying down, and the flicker of the light.
func _process(delta: float) -> void:
	if _size != size_for(fuel):
		_resize(move_toward(_size, size_for(fuel), delta * GROWTH_PER_SEC))
	var now: float = Time.get_ticks_msec() * 0.001 + _phase_sec
	_light.light_energy = LIGHT_ENERGY * _size * (1.0 + 0.11 * sin(now * 9.0) + 0.07 * sin(now * 17.3))
	_sizzle = move_toward(_sizzle, 1.0 if cooking and _size > 0.0 else 0.0, delta / SIZZLE_FADE_SEC)
	_sound(_fire_sound, FIRE_DB, _size, now)
	_sound(_sizzle_sound, SIZZLE_DB, _sizzle, now)


## A loop at `level` (0 = silent). It goes on where the clock is, so that a
## campfire that is built again does not start its sound anew.
func _sound(player: AudioStreamPlayer3D, full_db: float, level: float, now: float) -> void:
	if level <= 0.0:
		player.stop()
		return
	player.volume_db = full_db + linear_to_db(level)
	if not player.playing and is_inside_tree():
		player.play(fmod(now, player.stream.get_length()))


func _add_sound(stream: AudioStream) -> AudioStreamPlayer3D:
	var player: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = SOUND_BUS
	player.unit_size = SOUND_UNIT_M
	# The engine takes the high notes away from quiet sounds: no filter, or
	# nothing is left of the sizzle.
	player.attenuation_filter_cutoff_hz = SOUND_UNFILTERED_HZ
	player.max_distance = SOUND_REACH_M
	player.position.y = LIGHT_HEIGHT_M
	add_child(player)
	return player


func _resize(size: float) -> void:
	_size = size
	visible = size > 0.0
	_flames.set_instance_shader_parameter(&"fire_size", size)
	_smoke.set_instance_shader_parameter(&"fire_size", size)
	_smoke.position.y = SMOKE_HEIGHT_M * size
	_light.position.y = LIGHT_HEIGHT_M * size
	_light.omni_range = maxf(LIGHT_RANGE_M * size, 0.01)
	for quad: MeshInstance3D in [_flames, _smoke]:
		# The shader turns the quad: whichever way, it stays in this box.
		var reach_m: float = (quad.mesh as QuadMesh).size.x * size
		quad.custom_aabb = AABB(-Vector3.ONE * reach_m, Vector3.ONE * reach_m * 2.0)


func _add_quad(material: ShaderMaterial, size_m: float, foot: float) -> MeshInstance3D:
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = Vector2(size_m, size_m)
	mesh.center_offset = Vector3(0.0, (foot - 0.5) * size_m, 0.0)
	mesh.material = material
	var quad: MeshInstance3D = MeshInstance3D.new()
	quad.mesh = mesh
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.visibility_range_end = VISIBLE_M
	quad.set_instance_shader_parameter(&"phase_sec", _phase_sec)
	add_child(quad)
	return quad


static func _material(shader: Shader, atlas: String, loop_sec: float, gain: float, priority: int) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	material.set_shader_parameter(&"atlas", load(atlas))
	material.set_shader_parameter(&"loop_sec", loop_sec)
	material.set_shader_parameter(&"gain", gain)
	return material
