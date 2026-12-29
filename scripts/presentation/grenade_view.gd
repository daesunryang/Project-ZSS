class_name GrenadeView
extends Node3D
## What a client shows of the grenades (docs/09 §14.32, docs/11 §2.26): where
## a throw would land and how far its blast reaches while aiming, the grenade
## that flies and lies there until it blows up, and the explosion.
##
## Presentation only: the aim is an estimate (a wall can stop the grenade
## earlier; the server decides), and the flight is drawn between two places
## the server named. Times are seconds of the caller's clock, passed in.
## Sizes, times and colours are PROVISIONAL (docs/15 §55).

## Where a grenade leaves the hand: above the feet of the thrower.
const HAND_HEIGHT_M: float = 1.5
## The arm swings this long before the grenade leaves the hand.
const RELEASE_SEC: float = 0.25
const FLIGHT_MPS: float = 14.0
const MIN_FLIGHT_SEC: float = 0.45
## The top of the arc above the straight line, for each metre thrown.
const ARC_PER_M: float = 0.16
const TURNS_PER_SEC: float = 2.0
## Lying on the ground it rests on its side.
const REST_TILT: Basis = Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))
const REST_HEIGHT_M: float = 0.034
## A grenade whose blast is never told (the player walked out of reach) goes.
const LOST_AFTER_SEC: float = 1.0
const ARC_STEPS: int = 20
const RING_STEPS: int = 48
const LINE_LIFT_M: float = 0.06
const ARC_COLOR: Color = Color(1.0, 1.0, 1.0, 0.85)
const RING_COLOR: Color = Color(1.0, 0.35, 0.15, 0.9)
## The line under the inventory while a grenade is chosen.
const HUD_TEXT: String = "수류탄: 조준한 채 공격하면 던집니다"
## Refusals of normal play that need no text.
const QUIET_REASONS: PackedStringArray = [GrenadeService.REASON_ON_COOLDOWN]
const REASON_TEXTS: Dictionary[String, String] = {
	GrenadeService.REASON_NO_GRENADE: "수류탄이 없습니다",
	PostureService.REASON_PLAYER_PRONE: "엎드린 채로는 던질 수 없습니다",
}


## One grenade in the air or on the ground.
class Flight extends RefCounted:
	var attacker_id: String
	var from: Vector3
	var landing: Vector3
	var start_sec: float
	var flight_sec: float
	var until_sec: float
	var body: MeshInstance3D


var _settings: GrenadeSettings
## id -> StyleAActor (or null): the body of a player this view shows.
var _actor_of: Callable
var _mesh: ImmediateMesh = ImmediateMesh.new()
var _flights: Array[Flight] = []
## [from: Vector3, landing: Vector3] drawn places, or empty.
var _aim: Array[Vector3] = []


func _init(settings: GrenadeSettings, actor_of: Callable) -> void:
	_settings = settings
	_actor_of = actor_of
	var lines: MeshInstance3D = MeshInstance3D.new()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lines.mesh = _mesh
	lines.material_override = material
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lines)


func _ready() -> void:
	add_child(ExplosionView.unseen())


# ------------------------------------------------------------ pure rules

## The row of the local inventory mirror under the cursor when that is a
## grenade, otherwise {}: only a chosen grenade is aimed and thrown.
func selected_row(inventory: Array[Dictionary], selected_id: String) -> Dictionary:
	for entry: Dictionary in inventory:
		if str(entry["item_instance_id"]) == selected_id and str(entry.get("definition_id", "")) == _settings.item_id:
			return entry
	return {}


## The text for the answer to a throw ("" = show nothing).
static func result_text(ok: bool, reason: String) -> String:
	if ok or QUIET_REASONS.has(reason):
		return ""
	return REASON_TEXTS.get(reason, "던지기 거부: %s" % reason)


## How far a throw goes with the camera at `pitch`: the farthest from level
## on, the nearest with the camera looking down as steeply as it can.
func distance_for(pitch: float, steepest_pitch: float) -> float:
	return lerpf(_settings.max_range_m, _settings.min_range_m, clampf(pitch / steepest_pitch, 0.0, 1.0) if steepest_pitch < 0.0 else 0.0)


## The place on the arc after `part` (0..1) of the way.
static func arc_point(from: Vector3, to: Vector3, part: float) -> Vector3:
	var top_m: float = Vector2(to.x - from.x, to.z - from.z).length() * ARC_PER_M
	return from.lerp(to, part) + Vector3.UP * (top_m * 4.0 * part * (1.0 - part))


# ------------------------------------------------------------ local player

## Shows where a throw of the local player standing at `position` (server
## position) along `yaw` would land. clear_aim() hides it.
func set_aim(position: Vector3, yaw: float, distance_m: float) -> void:
	var landing: Vector3 = FirearmHitRules.point_along(position, yaw, distance_m)
	_aim = [GroundHeight.lifted(position) + Vector3.UP * HAND_HEIGHT_M, GroundHeight.lifted(landing)]
	_redraw()


func clear_aim() -> void:
	if not _aim.is_empty():
		_aim = []
		_redraw()


func is_aiming() -> bool:
	return not _aim.is_empty()


# ------------------------------------------------------------ events

## One checked event of GrenadeNetModule.
func on_event(event: Dictionary, now_sec: float) -> void:
	var attacker_id: String = event[GrenadeNetModule.KEY_ATTACKER_ID]
	var landing: Vector3 = event[GrenadeNetModule.KEY_LANDING]
	if str(event[GrenadeNetModule.KEY_EVENT_TYPE]) == GrenadeService.EVENT_EXPLODED:
		for flight: Flight in _flights:
			if flight.attacker_id == attacker_id and flight.landing.is_equal_approx(landing):
				_drop(flight)
				break
		var blast: ExplosionView = ExplosionView.new()
		blast.position = GroundHeight.lifted(landing)
		add_child(blast)
		return
	var from: Vector3 = event[GrenadeNetModule.KEY_POSITION]
	var actor: StyleAActor = _actor_of.call(attacker_id) as StyleAActor
	if actor != null:
		actor.play_attack(StyleAActor.SWING, ZombiePerception.yaw_towards(landing - from, 0.0), _settings.item_id)
	var flight: Flight = Flight.new()
	flight.attacker_id = attacker_id
	flight.from = from
	flight.landing = landing
	flight.start_sec = now_sec + RELEASE_SEC
	flight.flight_sec = maxf(from.distance_to(landing) / FLIGHT_MPS, MIN_FLIGHT_SEC)
	flight.until_sec = now_sec + float(event[GrenadeNetModule.KEY_FUSE]) + LOST_AFTER_SEC
	flight.body = MeshInstance3D.new()
	flight.body.mesh = StyleAModels.mesh_for("items/" + _settings.item_id)
	flight.body.visible = false
	add_child(flight.body)
	_flights.append(flight)
	update(now_sec)


## How many grenades fly or lie (tests).
func flight_count() -> int:
	return _flights.size()


# ------------------------------------------------------------ drawing

func _process(_delta: float) -> void:
	update(float(Time.get_ticks_msec()) / 1000.0)


func update(now_sec: float) -> void:
	for flight: Flight in _flights.duplicate():
		if now_sec >= flight.until_sec:
			_drop(flight)
			continue
		var part: float = clampf((now_sec - flight.start_sec) / flight.flight_sec, 0.0, 1.0)
		if now_sec >= flight.start_sec and not flight.body.visible:
			flight.body.visible = true
			var actor: StyleAActor = _actor_of.call(flight.attacker_id) as StyleAActor
			if actor != null:
				actor.let_go()
		if part < 1.0:
			flight.body.position = arc_point(GroundHeight.lifted(flight.from) + Vector3.UP * HAND_HEIGHT_M, GroundHeight.lifted(flight.landing), part)
			flight.body.basis = Basis(Vector3.RIGHT, (now_sec - flight.start_sec) * TURNS_PER_SEC * TAU)
		else:
			flight.body.position = GroundHeight.lifted(flight.landing) + Vector3.UP * REST_HEIGHT_M
			flight.body.basis = REST_TILT


func _drop(flight: Flight) -> void:
	flight.body.queue_free()
	_flights.erase(flight)


func _redraw() -> void:
	_mesh.clear_surfaces()
	if _aim.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	_mesh.surface_set_color(ARC_COLOR)
	for step: int in range(ARC_STEPS + 1):
		_mesh.surface_add_vertex(arc_point(_aim[0], _aim[1], float(step) / ARC_STEPS))
	_mesh.surface_end()
	_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	_mesh.surface_set_color(RING_COLOR)
	for step: int in range(RING_STEPS + 1):
		var out: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * step / RING_STEPS) * _settings.blast_radius_m
		_mesh.surface_add_vertex(_aim[1] + out + Vector3.UP * LINE_LIFT_M)
	_mesh.surface_end()
