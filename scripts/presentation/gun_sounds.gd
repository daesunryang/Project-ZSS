class_name GunSounds
extends Node3D
## What is heard of the guns (docs/11 §2.31): shots, and the hands that work a gun.
## Recordings of guns (CREDITS.md), cut by tools/audio/gun_sounds.mjs and reload_sounds.mjs.
## How loud a shot is follows how far the zombies hear it. Times are seconds of the
## caller's clock.

const FOLDER: String = "res://assets/audio/firearm/"
const BUS: StringName = &"SFX"
## How many recordings there are of a sound, where there is more than one.
const TAKES: Dictionary[String, int] = {
	"pistol_9mm": 3, "smg_9mm": 3, "pistol_45": 2, "smg_45": 3, "revolver_357": 2, "rifle_556": 2, "rifle_762x39": 3,
	"rifle_308": 2, "rifle_sniper": 2, "rifle_lever": 2, "shotgun_pump": 2, "shotgun_double": 2,
	"rifle_out": 2, "rifle_seat": 2, "rifle_slam": 2, "bolt_click": 3, "bolt_back": 3, "bolt_forward": 3, "bolt_shut": 3,
	"bolt_round": 3, "lever_back": 2, "lever_forward": 2, "pump_round": 3, "pump_back": 2, "pump_forward": 2,
	"ak_slam": 2, "ar_out": 2, "ar_seat": 3, "ar_slam": 3, "kr_out": 2, "kr_seat": 2, "kr_back": 2, "kr_slam": 3,
	"hands_down": 3, "hands_pouch": 3, "hands_shells": 3, "hands_up": 3,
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
## A magazine lets go.
const OUT: String = "out"
## On what kind of gun the hands are heard. Pistols and revolvers are not here: the user
## wanted theirs left as they were.
const HANDLED: Dictionary[GunParts.Action, String] = {
	GunParts.Action.CATCH: "rifle", GunParts.Action.OP_ROD: "rifle", GunParts.Action.HANDLE: "ak",
	GunParts.Action.FINGER: "smg", GunParts.Action.KNOB: "smg", GunParts.Action.BOLT: "bolt",
	GunParts.Action.LEVER: "lever", GunParts.Action.PUMP: "pump", GunParts.Action.BREAK: "double",
}
## What the hands do between that (ReloadMotion): the gun comes down, they reach for a
## magazine or for loose rounds, the gun goes up. Heard on every gun of HANDLED.
const MOVING: PackedStringArray = ["down", "pouch", "shells", "up"]
## Not after its kind of action: an SMG that has the slide of a pistol, and the assault
## rifles, which are heard doing it step by step.
const HANDLED_AS: Dictionary[String, String] = {
	"gun_q9_machine_pistol": "smg", "gun_ars_short": "ar", "gun_cr7_carbine": "ar", "gun_bp3_bullpup": "ar",
	"gun_kr5_rifle": "kr", "gun_kr62_rifle": "kr",
}
## What there is no recording of on that gun.
const BORROWED: Dictionary[String, String] = {"bolt_out": "rifle_out", "bolt_seat": "rifle_seat", "ak_out": "rifle_out", "ak_seat": "rifle_seat", "lever_round": "bolt_round"}
## How far into a recording of the hands its loudest moment is, by the end of its name;
## the others are loudest at once.
const LEAD_SEC: Dictionary[String, float] = {
	"ar_out": 0.08, "ar_seat": 0.19, "ar_slam": 0.05, "kr_out": 0.12, "kr_seat": 0.21, "kr_back": 0.14, "kr_slam": 0.05,
	"seat": 0.08, "ak_back": 0.14, "back": 0.10, "forward": 0.15, "slam": 0.03, "shut": 0.08, "_round": 0.10,
}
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
## What the engine takes from the high notes of a quiet sound (its own default). The metal
## of the recorded hands is heard whole.
const DULLED_DB: float = -24.0
## Sound needs time; what is this near is heard at once.
const SPEED_M_PER_SEC: float = 343.0
const NEAR_M: float = 20.0

static var _streams: Dictionary[String, AudioStream] = {}

var _next: int = 0
## Shots still on their way: [at_sec, name, position, dB, unit_m, pitch, dulled by dB].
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


## Which sound it is when `done` (ReloadMotion) is done to that gun, "" for none.
static func handling_name(firearm_id: String, done: String) -> String:
	var kind: String = HANDLED_AS.get(firearm_id, HANDLED.get(GunParts.action_of(firearm_id), ""))
	if MOVING.has(done):
		return "" if kind.is_empty() else "hands_" + done
	if kind.is_empty():
		return CLICK if done == OUT else done
	var sound: String = "%s_%s" % [kind, done]
	return BORROWED.get(sound, sound)


static func lead_sec(sound: String) -> float:
	for ending: String in LEAD_SEC:
		if sound.ends_with(ending):
			return LEAD_SEC[ending]
	return 0.0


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
	var row: Array = [now_sec + (distance / SPEED_M_PER_SEC if distance > NEAR_M else 0.0), shot_name(firearm, suppressed), at, level_db(firearm.noise_loudness), firearm.noise_loudness * UNIT_SHARE, pitch_of(firearm.firearm_id), DULLED_DB]
	if row[0] > now_sec:
		_coming.append(row)
	else:
		_play(row)


## A sound of the hands (ReloadMotion.sounds), `at` the gun.
func handling(sound: String, at: Vector3) -> void:
	# The plain ones, which pistols and revolvers keep, have one word.
	_play([0.0, sound, at, HANDLING_DB, HANDLING_UNIT_M, 1.0, 0.0 if sound.contains("_") else DULLED_DB])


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
	voice.attenuation_filter_db = row[6]
	voice.play()


func _ear(otherwise: Vector3) -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera.global_position if camera != null else otherwise
