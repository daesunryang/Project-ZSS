class_name GunSounds
extends Node3D
## What is heard of the guns (docs/11 §2.31): shots, and the hands that work a gun.
## Recordings of real guns (CREDITS.md), cut by tools/audio/gun_sounds.mjs. How loud a
## shot is follows how far the zombies hear it. Times are seconds of the caller's clock.

const FOLDER: String = "res://assets/audio/firearm/"
const BUS: StringName = &"SFX"
## How many recordings there are of a sound; the handling sounds have one.
const TAKES: Dictionary[String, int] = {
	"pistol_9mm": 3, "smg_9mm": 3, "pistol_45": 2, "smg_45": 3, "revolver_357": 2, "rifle_556": 2, "rifle_762x39": 3,
	"rifle_308": 2, "rifle_sniper": 2, "rifle_lever": 2, "shotgun_pump": 2, "shotgun_double": 2,
}
const BY_AMMO: Dictionary[String, String] = {
	"ammo_9mm": "pistol_9mm", "ammo_45": "pistol_45", "ammo_357": "revolver_357", "ammo_556": "rifle_556",
	"ammo_762x39": "rifle_762x39", "ammo_762": "rifle_308", "ammo_12ga": "shotgun_pump",
}
## Long guns that share a recording are played a little higher or lower each (1.0: the rest,
## and every pistol, revolver and 9 mm gun).
const PITCH_OF: Dictionary[String, float] = {
	"gun_ars_short": 1.04, "gun_kr5_rifle": 0.96, "gun_bp3_bullpup": 0.92,
	"gun_c10_classic": 1.04, "gun_h7_bolt": 0.96, "gun_hm_mountain": 0.92,
	"gun_dr_semi_sniper": 1.04, "gun_s308_precision": 0.96, "gun_tl_longshot": 0.92,
	"gun_sg5_field": 1.04, "gun_sgt_tactical": 0.96, "gun_sgs_short": 0.92,
	"gun_db_over_under": 1.04, "gun_db_coach": 0.96, "gun_db_sawn_off": 0.92,
}
const SUPPRESSED: String = "_suppressed"
const CLICK: String = "click"
const PITCH: float = 1.03
## The oldest gives way to a new one.
const VOICES: int = 16
## [noise_loudness, dB]: a pistol with a suppressor, and the strongest rifle.
const QUIETEST: Vector2 = Vector2(29.0, -15.0)
const LOUDEST: Vector2 = Vector2(80.0, -2.0)
## Full volume within this share of the distance at which a zombie hears it.
const UNIT_SHARE: float = 0.2
const HANDLING_DB: float = -6.0
const HANDLING_UNIT_M: float = 2.0
## Sound needs time; what is this near is heard at once.
const SPEED_M_PER_SEC: float = 343.0
const NEAR_M: float = 20.0

static var _streams: Dictionary[String, AudioStream] = {}

var _next: int = 0
## Shots still on their way: [at_sec, name, position, dB, unit_m, pitch].
var _coming: Array[Array] = []


func _init() -> void:
	for index: int in range(VOICES):
		var voice: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		voice.bus = BUS
		# Not louder close by: a burst would be torn.
		voice.max_db = 0.0
		add_child(voice)


static func shot_name(firearm: FirearmDefinition, suppressed: bool) -> String:
	var heard: String = BY_AMMO.get(firearm.ammo_item_id, "")
	if firearm.kind == FirearmDefinition.Kind.DOUBLE_SHOTGUN:
		heard = "shotgun_double"
	elif firearm.kind == FirearmDefinition.Kind.SMG and heard == "pistol_9mm":
		heard = "smg_9mm"
	elif firearm.kind == FirearmDefinition.Kind.SMG and heard == "pistol_45":
		heard = "smg_45"
	elif firearm.kind == FirearmDefinition.Kind.SNIPER_RIFLE and heard == "rifle_308":
		heard = "rifle_sniper"
	elif GunParts.action_of(firearm.firearm_id) == GunParts.Action.LEVER:
		heard = "rifle_lever"
	return heard + (SUPPRESSED if suppressed else "")


static func pitch_of(firearm_id: String) -> float:
	return PITCH_OF.get(firearm_id, 1.0)


## The sound of that name, another take and a little higher or lower every time.
static func stream(sound: String) -> AudioStream:
	if not _streams.has(sound):
		var takes: int = TAKES.get(sound.trim_suffix(SUPPRESSED), 0)
		var files: PackedStringArray = [sound]
		if takes > 0:
			files = range(1, takes + 1).map(func(take: int) -> String: return "%s_%d" % [sound, take])
		var any: AudioStreamRandomizer = AudioStreamRandomizer.new()
		any.random_pitch = PITCH
		for file: String in files:
			any.add_stream(-1, load(FOLDER + file + ".ogg") as AudioStream)
		_streams[sound] = any
	return _streams[sound]


static func level_db(noise_loudness: float) -> float:
	return clampf(remap(noise_loudness, QUIETEST.x, LOUDEST.x, QUIETEST.y, LOUDEST.y), QUIETEST.y, LOUDEST.y)


## `firearm`: with what is on it (FirearmCatalog.fitted).
func shot(firearm: FirearmDefinition, suppressed: bool, at: Vector3, now_sec: float) -> void:
	var distance: float = _ear(at).distance_to(at)
	var row: Array = [now_sec + (distance / SPEED_M_PER_SEC if distance > NEAR_M else 0.0), shot_name(firearm, suppressed), at, level_db(firearm.noise_loudness), firearm.noise_loudness * UNIT_SHARE, pitch_of(firearm.firearm_id)]
	if row[0] > now_sec:
		_coming.append(row)
	else:
		_play(row)


## A sound of the hands (ReloadMotion.sounds), `at` the gun.
func handling(sound: String, at: Vector3) -> void:
	_play([0.0, sound, at, HANDLING_DB, HANDLING_UNIT_M, 1.0])


func update(now_sec: float) -> void:
	for row: Array in _coming.duplicate():
		if now_sec >= float(row[0]):
			_coming.erase(row)
			_play(row)


## For tests.
func playing_count() -> int:
	return get_children().filter(func(voice: AudioStreamPlayer3D) -> bool: return voice.playing).size()


func _play(row: Array) -> void:
	if not is_inside_tree():
		return
	var voice: AudioStreamPlayer3D = get_child(_next) as AudioStreamPlayer3D
	_next = (_next + 1) % VOICES
	voice.stream = stream(row[1])
	voice.position = row[2]
	voice.volume_db = row[3]
	voice.unit_size = row[4]
	voice.pitch_scale = row[5]
	voice.play()


func _ear(otherwise: Vector3) -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera.global_position if camera != null else otherwise
