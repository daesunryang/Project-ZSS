class_name AimPose
extends BodyPose
## A survivor who points a gun: a long gun with the stock at the right shoulder,
## the chest turned and the left hand under the barrel; a short one with both
## arms out in front. The legs go on with their clip. Presentation only
## (docs/11 §2.25); StyleAActor.show_firearm() makes it, hide_firearm() ends it.
## A reload goes on in between (docs/11 §2.27): ReloadMotion has the places,
## GunParts what moves on the gun. A shot (docs/11 §2.28) kicks and works the gun.
## What is on the gun (GunAttachments, docs/11 §2.29) changes where it is held.
## All numbers PROVISIONAL.

const RAISE_SEC: float = 0.18
const LOWER_SEC: float = 0.25
## Keys of shape_of(), all in the space of the gun (grip at the origin, the
## muzzle along -Z, up +Y): how far the butt is behind the grip, the muzzle, where
## the left hand goes, and whether it is a long gun, whatever is on its muzzle.
const BUTT_M: String = "butt_m"
const MUZZLE: String = "muzzle"
const UNDER: String = "under"
const LONG: String = "long"
## A gun reaching further ahead of the grip than this is held like a rifle.
const LONG_FROM_M: float = 0.27
## The gun in skeleton space: half a turn, the body faces +Z and the muzzle -Z.
const AHEAD: Basis = Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)
const SPINE: PackedStringArray = ["Spine", "Spine1", "Spine2"]
const LEGS: PackedStringArray = ["LeftUpLeg", "RightUpLeg"]
## The chest, and the part of it that the hips do: a bag hangs on both, so what
## is left between them wrings it.
const CHEST_TURN_RAD: float = 0.6
const HIPS_TURN_RAD: float = 0.42
const HEAD_NOD_RAD: float = 0.16
const HEAD_TILT_RAD: float = 0.16
## During a reload the eyes go down to the hands, and the body turns farther to
## the right: the camera stands behind that shoulder and sees the hands.
const RELOAD_NOD_RAD: float = 0.24
const RELOAD_CHEST_TURN_RAD: float = 0.42
const RELOAD_HIPS_TURN_RAD: float = 0.32
## From the neck joint: the butt of a long gun (clear of the shoulders of the
## jackets), the grip of a short one.
const BUTT_AT_M: Vector3 = Vector3(-0.10, -0.02, 0.02)
const SHORT_GRIP_AT_M: Vector3 = Vector3(-0.01, -0.02, 0.46)
## A long gun without a stock is held as if it had one this long.
const STOCK_MIN_M: float = 0.24
## From the shoulder joints to where the elbows point.
const RIGHT_ELBOW_M: Vector3 = Vector3(-0.30, -0.28, 0.0)
const LEFT_ELBOW_M: Vector3 = Vector3(0.12, -0.40, 0.10)
## The same for a hand that takes something from above, its back up.
const RIGHT_ELBOW_UP_M: Vector3 = Vector3(-0.40, -0.10, -0.05)
const LEFT_ELBOW_UP_M: Vector3 = Vector3(0.38, -0.16, 0.12)
## The middle of a thing held in the left hand, from the wrist, in the rest pose
## (arm out to the left, palm down).
const LEFT_PALM_M: Vector3 = Vector3(0.085, -0.03, 0.0)
const RIGHT_PALM_M: Vector3 = Vector3(-0.085, -0.03, 0.0)
## The middle of what the left hand holds is this much above the socket.
const UNDER_M: float = 0.015
## The left hand stays this far behind the muzzle.
const BEHIND_MUZZLE_M: float = 0.08
## Its middle goes this far behind a lamp under the barrel, where that much is
## left before the magazine; otherwise it takes the lamp.
const BEHIND_LAMP_M: float = 0.045
const BEFORE_MAGAZINE_M: float = 0.035
const TRIGGER_GUARD_Z: float = -0.09
## For a grip farther ahead than this the chest turns more: the left shoulder
## goes with the arm.
const FAR_GRIP_Z: float = -0.30
const FAR_TURN_RAD: float = 0.30
## Left hand: the way its fingers and its palm look. Under a barrel, and around
## the right hand on a short grip, there with its place from the grip.
const LONG_FINGERS: Vector3 = Vector3(-0.85, 0.15, 0.50)
const LONG_PALM: Vector3 = Vector3(0.0, 1.0, 0.0)
const SHORT_FINGERS: Vector3 = Vector3(-0.45, -0.10, 0.90)
const SHORT_PALM: Vector3 = Vector3(-1.0, 0.0, 0.0)
const SHORT_LEFT_AT_M: Vector3 = Vector3(0.025, -0.035, 0.01)
const FINGERS: PackedStringArray = ["Index", "Middle", "Ring", "Pinky"]
const CURL_RAD: Array[float] = [0.75, 0.95, 0.6]
## The right hand holds the gun this much lower than in the middle of its palm, so
## that the index finger is at the height of the trigger. It pulls with the shot,
## the others are around the grip. Farther from the grip than OFF_TRIGGER_M the
## hand is closed as it was.
const GRIP_BELOW_M: float = 0.022
const GRIP_CURL_RAD: Array[float] = [1.15, 1.45, 0.80]
const TRIGGER_CURL_RAD: Array[float] = [0.35, 0.80, 0.55]
const TRIGGER_PULL_RAD: float = 0.25
const OFF_TRIGGER_M: float = 0.05
## A shot: the seconds until the kick is at its height, and that height for a
## gun without recoil and for every 1 of FirearmDefinition.recoil: how far a long
## or a short gun goes back, how far its muzzle rises, how far the chest leans.
const KICK_SEC: float = 0.035
const KICK_LEAST: float = 0.25
const KICK_BACK_M: float = 0.032
const LONG_RISE_RAD: float = 0.09
const SHORT_RISE_RAD: float = 0.26
const KICK_LEAN_RAD: float = 0.05
## A gun that works by itself does it this fast, or faster if it fires faster.
const CYCLE_SEC: float = 0.07
## The hand that works a gun is done after this much of the time between shots.
const BY_HAND_SHARE: float = 0.95
const CYLINDER_SEC: float = 0.09

var _shape: Dictionary[String, Variant] = {}
var _reload_sec: float = 0.0
var _reload_clock_sec: float = 0.0
var _stopping: bool = false
## How much of the reload is on, 0 .. 1: a cancelled one fades.
var _reload_share: float = 0.0
var _plan: ReloadMotion = null
## The last round was fired.
var _emptied: bool = false
var _gun_id: String = ""
var _gun: Node3D = null
var _gun_mesh: MeshInstance3D = null
## On the gun: a grip for the left hand, what makes its magazine a longer one, and
## the models that go with a moving part (its number).
var _has_grip: bool = false
var _longer: Transform3D = Transform3D.IDENTITY
var _riders: Dictionary[Node3D, int] = {}
## What is on the gun once the hand has done its work there.
var _attachments_after: PackedStringArray = []
## The gun taken apart: its whole mesh, what GunParts.cut() made of it, and the
## pieces that lie in the gun (children of its mesh; the first is the magazine).
var _whole: Mesh = null
var _cut: Array[Mesh] = []
var _pieces: Array[MeshInstance3D] = []
## What a hand has.
var _magazine: MeshInstance3D = MeshInstance3D.new()
var _rounds: LooseRounds = LooseRounds.new()
## How the gun lies in the right hand, while that is away from the grip.
var _pivot_rest: Transform3D = Transform3D.IDENTITY
var _pivot_moved: bool = false
## Where the hands are during a reload, left and right (gun space).
var _hands_on_gun: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
## The kick, a spring that swings back once, and its speed.
var _kick: float = 0.0
var _kick_speed: float = 0.0
## The gun works by itself: seconds since the shot and how long it takes (0: not).
var _shot_clock_sec: float = 0.0
var _cycle_sec: float = 0.0
var _chambers: int = 1
var _case_waits: bool = false


func _init(actor: StyleAActor) -> void:
	super(actor)
	name = "AimPose"
	_magazine.name = "Magazine"
	_magazine.top_level = true
	_magazine.visible = false
	add_child(_magazine)
	_rounds.name = "Rounds"
	_rounds.top_level = true
	_rounds.visible = false
	add_child(_rounds)


## The gun the hands are to fit; it stays the last one while they come down.
func set_gun(model: Node3D, attachments: PackedStringArray = []) -> void:
	_emptied = false
	_pieces.clear()
	_whole = null
	_gun = model
	_gun_mesh = GunParts.mesh_of(model)
	_gun_id = _actor.shown_firearm_id()
	_kick = 0.0
	_kick_speed = 0.0
	_cycle_sec = 0.0
	_case_waits = false
	# Now, not at the first shot: it takes a moment.
	if _gun_mesh != null:
		GunParts.cut(_gun_id, _gun_mesh.mesh)
	_plan = null
	set_attachments(attachments)
	_end_reload()


## Other things are on the same gun now (GunAttachments.put_on).
func set_attachments(attachments: PackedStringArray) -> void:
	_shape = shape_of(_gun)
	_has_grip = attachments.has(GunAttachments.GRIP) and GunAttachments.on(_gun, GunAttachments.UNDER) != null
	_riders.clear()
	_longer = Transform3D.IDENTITY
	if GunParts.knows(_gun_id):
		for slot: String in FirearmDefinition.SLOT_NAMES:
			var model: Node3D = GunAttachments.on(_gun, slot)
			var part: int = GunParts.carrier_of(_gun_id, slot, GunAttachments.place_of(_gun, slot)) if model != null else -1
			if part >= 0:
				_riders[model] = part
		if GunAttachments.has_magazine(attachments):
			var pieces: Array[Mesh] = GunParts.cut(_gun_id, _whole if _whole != null else _gun_mesh.mesh)
			if pieces.size() > 1 and pieces[1] != null:
				_longer = GunParts.lengthened(pieces[1])
	if GunAttachments.on(_gun, GunAttachments.UNDER) != null:
		_shape[UNDER] = _beside_the_lamp(GunAttachments.box_of(_gun, GunAttachments.UNDER))
	if _plan == null and _cycle_sec == 0.0:
		_show_open()


## Where the left hand holds a gun that has something under its barrel.
func _beside_the_lamp(box: AABB) -> Vector3:
	var behind: Vector3 = Vector3(0.0, (_shape[UNDER] as Vector3).y, box.end.z + BEHIND_LAMP_M)
	var room_z: float = TRIGGER_GUARD_Z
	if GunParts.knows(_gun_id) and GunParts.GUNS[_gun_id].has(GunParts.MAGAZINE):
		room_z = minf(room_z, (GunParts.GUNS[_gun_id][GunParts.HOLD] as Vector3).z - BEFORE_MAGAZINE_M)
	var on_a_pump: bool = _riders.has(GunAttachments.on(_gun, GunAttachments.UNDER)) and GunParts.action_of(_gun_id) == GunParts.Action.PUMP
	if _has_grip:
		return box.get_center()
	if on_a_pump or behind.z + BEFORE_MAGAZINE_M > room_z:
		return box.get_center() + Vector3.DOWN * UNDER_M
	return behind


## Loads the gun within `sec`: `rounds` go in; `emptied`: none was left. A gun
## nothing is known about stays aimed.
func start_reload(sec: float, emptied: bool, rounds: int) -> void:
	_emptied = emptied
	_end_reload()
	if sec <= 0.0 or not _take_apart():
		return
	_plan = ReloadMotion.new(_gun_id, _is_long(), emptied, maxi(rounds, 1))
	_reload_sec = sec
	_reload_share = 1.0


## Puts something in `slot` of the gun or takes it off within `sec`; `after`: what
## is on the gun then.
func start_fitting(sec: float, slot: String, after: PackedStringArray) -> void:
	_end_reload()
	if sec <= 0.0 or not _take_apart():
		return
	_plan = ReloadMotion.new(_gun_id, _is_long(), _emptied, 0, GunAttachments.place_of(_gun, slot), slot == GunAttachments.MUZZLE)
	_attachments_after = after
	_reload_sec = sec
	_reload_share = 1.0


## One shot: the gun is up in this very frame, kicks, and is worked, by itself or
## by a hand. `emptied`: that was the last round.
func fire(firearm: FirearmDefinition, emptied: bool) -> void:
	raise_now()
	if _case_waits:
		_throw_cases(1)
	_emptied = emptied
	_kick_speed += (KICK_LEAST + firearm.recoil) * exp(1.0) / KICK_SEC
	if not GunParts.knows(_gun_id) or not _take_apart():
		return
	_shot_clock_sec = 0.0
	_chambers = firearm.magazine_size
	var action: GunParts.Action = GunParts.action_of(_gun_id)
	if GunParts.BY_HAND.has(action):
		if not emptied:
			_plan = ReloadMotion.new(_gun_id, _is_long(), false, 0)
			_reload_sec = minf(firearm.fire_interval_sec * BY_HAND_SHARE, _plan.sec)
			_reload_share = 1.0
		return
	_case_waits = not GunParts.KEEPS_CASES.has(action)
	_cycle_sec = CYLINDER_SEC if action == GunParts.Action.CYLINDER else minf(CYCLE_SEC, firearm.fire_interval_sec * BY_HAND_SHARE)
	_work_by_itself()


## Back to aiming, the gun as it was before. `ready_sec`: rounds went in and it can
## fire again after that; what has to be done to the gun for that is done.
func stop_reload(ready_sec: float = 0.0) -> void:
	var moment: float = _reload_clock_sec / _reload_sec if is_reloading() else 0.0
	if ready_sec > 0.0 and _amount > 0.0 and is_reloading() and _plan.is_unready(moment):
		_plan = ReloadMotion.new(_gun_id, _is_long(), false, 0, Vector3.INF, false, _plan, moment, _hands_on_gun)
		_reload_sec = minf(ready_sec * BY_HAND_SHARE, _plan.sec)
		_reload_clock_sec = 0.0
		_empty_hands()
		return
	_stopping = _reload_share > 0.0


func is_reloading() -> bool:
	return _reload_share > 0.0 and not _stopping and not _plan.is_between_shots()


func reload_sec() -> float:
	return _reload_sec


## How far the muzzle is up from the last shots.
func kick_rad() -> float:
	return (LONG_RISE_RAD if _is_long() else SHORT_RISE_RAD) * _kick


## The slide or the bolt of a gun that has one stays open after the last round.
func set_emptied(emptied: bool) -> void:
	if emptied == _emptied:
		return
	_emptied = emptied
	if _plan == null:
		_show_open()


func _is_long() -> bool:
	return _shape[LONG]


func _end_reload() -> void:
	_plan = null
	_reload_share = 0.0
	_reload_clock_sec = 0.0
	_stopping = false
	_empty_hands()
	_put_gun_back()
	_show_open()


func _show_open() -> void:
	if GunParts.knows(_gun_id) and (GunParts.at_rest(_gun_id, _emptied) > 0.0 or _longer != Transform3D.IDENTITY) and _take_apart():
		_place_pieces(GunParts.at_rest(_gun_id, _emptied), true)
		return
	if is_instance_valid(_gun_mesh) and _whole != null:
		_place_pieces(0.0, true)
		_gun_mesh.mesh = _whole
		for piece: MeshInstance3D in _pieces:
			if is_instance_valid(piece):
				piece.free()
	_pieces.clear()
	_whole = null


## The gun in pieces that lie where they were; false when it is all one.
func _take_apart() -> bool:
	if not is_instance_valid(_gun_mesh):
		return false
	if _whole != null:
		return true
	_cut = GunParts.cut(_gun_id, _gun_mesh.mesh)
	if _cut.is_empty():
		return false
	_whole = _gun_mesh.mesh
	_gun_mesh.mesh = _cut[0]
	for index: int in range(1, _cut.size()):
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.mesh = _cut[index]
		piece.layers = _gun_mesh.layers
		_gun_mesh.add_child(piece)
		_pieces.append(piece)
	_magazine.mesh = _cut[1]
	return true


func _place_pieces(open: float, magazine_in: bool) -> void:
	# They go with a gun that is put away, while the hands still come down.
	if not is_instance_valid(_gun_mesh):
		return
	_pieces[0].visible = magazine_in
	_pieces[0].transform = _longer
	for index: int in range(1, _pieces.size()):
		_pieces[index].transform = GunParts.moved(_gun_id, index - 1, open)
	for rider: Node3D in _riders:
		var socket: Transform3D = (rider.get_parent() as Node3D).transform
		rider.transform = socket.affine_inverse() * GunParts.moved(_gun_id, _riders[rider], open) * socket


func _work_by_itself() -> void:
	var share: float = minf(_shot_clock_sec / _cycle_sec, 1.0)
	if _case_waits and share >= GunParts.OPENING_SHARE:
		_throw_cases(1)
	_place_pieces(GunParts.worked_by_the_shot(_gun_id, share, _emptied), true)
	if GunParts.action_of(_gun_id) == GunParts.Action.CYLINDER and is_instance_valid(_gun_mesh):
		_pieces[1].transform = GunParts.turned_cylinder(_gun_id, share, _chambers)


func _throw_cases(count: int) -> void:
	_case_waits = false
	if not is_instance_valid(_gun_mesh) or not _rig.is_inside_tree():
		return
	var gun: Transform3D = _gun_in_world()
	var port: Vector3 = GunParts.port(_gun_id)
	if GunParts.KEEPS_CASES.has(GunParts.action_of(_gun_id)) and _pieces.size() > 1:
		port = _pieces[1].transform * port
	_actor.cases_out.emit(gun * Transform3D(Basis.IDENTITY, port), GunParts.case_way(_gun_id), count)


func _gun_in_world() -> Transform3D:
	return _rig.global_transform * _rig.get_bone_global_pose(_rig.find_bone(StyleAActor.RIGHT_HAND_BONE)) * _actor._firearm_pivot.transform


func _empty_hands() -> void:
	_magazine.visible = false
	_rounds.visible = false


func _put_gun_back() -> void:
	if _pivot_moved and is_instance_valid(_actor._firearm_pivot):
		_actor._firearm_pivot.transform = _pivot_rest
	_pivot_moved = false


## A shot by somebody whose aiming nobody announced: up in this very frame.
func raise_now() -> void:
	if _is_busy() or _is_cooking():
		return
	if _plan != null:
		_end_reload()
	_move(true, 0.0001, LOWER_SEC, 1.0)
	_actor._animation.advance(0.0)


static func shape_of(model: Node3D) -> Dictionary[String, Variant]:
	var box: AABB = AABB()
	var sockets: Dictionary[String, Vector3] = {}
	var nodes: Array[Node] = model.find_children("*", "Node3D", true, false)
	nodes.push_front(model)
	for node: Node3D in nodes:
		var at: Transform3D = GunAttachments.in_gun(model, node)
		if node is MeshInstance3D:
			var part: AABB = at * (node as MeshInstance3D).get_aabb()
			box = part if box.size == Vector3.ZERO else box.merge(part)
		sockets[String(node.name)] = at.origin
	var muzzle: Vector3 = sockets.get("socket_muzzle", Vector3(0.0, box.end.y * 0.75, box.position.z))
	var under: Vector3 = sockets.get("socket_under", Vector3(0.0, 0.01, box.position.z * 0.45))
	under.z = maxf(under.z, muzzle.z + BEHIND_MUZZLE_M)
	var long: bool = muzzle.z < -LONG_FROM_M
	if GunAttachments.on(model, GunAttachments.MUZZLE) != null:
		muzzle.z = GunAttachments.box_of(model, GunAttachments.MUZZLE).position.z
	return {BUTT_M: box.end.z, MUZZLE: muzzle, UNDER: under, LONG: long}


func _is_cooking() -> bool:
	return is_instance_valid(_actor._cook) and _actor._cook.amount() > 0.0


func _process(delta: float) -> void:
	var held: bool = not _actor.shown_firearm_id().is_empty()
	if _is_cooking():
		_move(false, RAISE_SEC, 0.0001, 1.0)
	else:
		_move(held, RAISE_SEC, LOWER_SEC, delta)
	_go_on_after_a_shot(delta)
	_go_on_reloading(held, delta)
	if not held and _amount == 0.0:
		queue_free()


func _go_on_after_a_shot(delta: float) -> void:
	# A critically damped spring, exact for any length of a frame.
	var fading: float = exp(-delta / KICK_SEC)
	var pull: float = _kick_speed + _kick / KICK_SEC
	_kick = (_kick + pull * delta) * fading
	_kick_speed = (_kick_speed - pull * delta / KICK_SEC) * fading
	if _cycle_sec > 0.0:
		_shot_clock_sec += delta
		_work_by_itself()
		if _shot_clock_sec >= _cycle_sec:
			_cycle_sec = 0.0


func _go_on_reloading(held: bool, delta: float) -> void:
	if _reload_share == 0.0:
		return
	if not held:
		stop_reload()
	if _stopping:
		_reload_share = move_toward(_reload_share, 0.0, delta / LOWER_SEC)
	else:
		var cases_at_sec: float = _plan.cases_at * _reload_sec
		if _reload_clock_sec < cases_at_sec and _reload_clock_sec + delta >= cases_at_sec:
			_throw_cases(_plan.cases)
		var put_on_at_sec: float = ReloadMotion.PUT_ON * _reload_sec
		if _plan.is_fitting() and _reload_clock_sec < put_on_at_sec and _reload_clock_sec + delta >= put_on_at_sec:
			# Under the hand, where nobody sees it appear.
			_actor.show_firearm(_gun_id, _attachments_after)
		for row: Array in _plan.sounds:
			var at_sec: float = maxf(float(row[0]) * _reload_sec - GunSounds.lead_sec(row[1]), 0.0)
			if _reload_clock_sec <= at_sec and _reload_clock_sec + delta > at_sec and _rig.is_inside_tree():
				_actor.gun_handled.emit(row[1], _gun_in_world().origin)
		_reload_clock_sec += delta
	if _reload_share > 0.0 and _reload_clock_sec >= _reload_sec:
		_emptied = _emptied and _plan.is_fitting()
		_end_reload()
	elif _reload_share == 0.0:
		_end_reload()
	elif _stopping or _amount == 0.0:
		_empty_hands()


func _lay_over() -> void:
	_put_gun_back()
	if _amount <= 0.0:
		return
	var share: float = _eased()
	var long: bool = _is_long()
	var moment: float = _reload_clock_sec / _reload_sec if _reload_share > 0.0 else 0.0
	var reloading: float = smoothstep(0.0, 1.0, _reload_share)
	var working: float = 0.0 if _plan == null else _plan.turned(moment) * reloading * share
	var turn: float = (CHEST_TURN_RAD * share if long else 0.0) + RELOAD_CHEST_TURN_RAD * working
	if _has_grip and (_shape[UNDER] as Vector3).z < FAR_GRIP_Z:
		turn += FAR_TURN_RAD * share * (1.0 - working)
	var hips_turn: float = (HIPS_TURN_RAD * share if long else 0.0) + RELOAD_HIPS_TURN_RAD * working
	if turn > 0.0:
		var legs: Array[Basis] = [_pose(LEGS[0]).basis, _pose(LEGS[1]).basis]
		_turn_to("Hips", Basis(Vector3.UP, -hips_turn) * _pose("Hips").basis)
		for leg: int in LEGS.size():
			_turn_to(LEGS[leg], legs[leg])
		for part: String in SPINE:
			_turn_to(part, Basis(Vector3.UP, -(turn - hips_turn) / SPINE.size()) * _pose(part).basis)
	if _kick > 0.0:
		_turn_to(SPINE[0], Basis(Vector3.RIGHT, -KICK_LEAN_RAD * _kick * share) * _pose(SPINE[0]).basis)
	_turn_to("Neck", Basis(Vector3.UP, turn * 0.5) * _pose("Neck").basis)
	var head: Basis = Basis(Vector3.BACK, HEAD_TILT_RAD * share if long else 0.0) * Basis(Vector3.RIGHT, HEAD_NOD_RAD * share + RELOAD_NOD_RAD * working)
	_turn_to("Head", head * Basis(Vector3.UP, turn * 0.5) * _pose("Head").basis)
	var grip: Vector3 = _pose("Neck").origin
	if long:
		grip += BUTT_AT_M + Vector3.BACK * maxf(_shape[BUTT_M], STOCK_MIN_M)
	else:
		grip += SHORT_GRIP_AT_M
	var gun: Transform3D = Transform3D(AHEAD, grip)
	var left: Transform3D = hand_around(grip + SHORT_LEFT_AT_M, SHORT_FINGERS, SHORT_PALM)
	if _has_grip:
		left = hand_around(gun * (_shape[UNDER] as Vector3), SHORT_FINGERS, SHORT_PALM)
	elif long:
		left = hand_around(gun * ((_shape[UNDER] as Vector3) + Vector3.UP * UNDER_M), LONG_FINGERS, LONG_PALM)
	var kicked: Transform3D = Transform3D(gun.basis * Basis(Vector3.RIGHT, (LONG_RISE_RAD if long else SHORT_RISE_RAD) * _kick), gun.origin + Vector3.FORWARD * KICK_BACK_M * _kick)
	left = kicked * gun.affine_inverse() * left
	gun = kicked
	if _plan == null:
		_lay_right(gun, share)
		_lay_on_grip(share)
		_lay_left(left, share, 1.0)
		return
	var belt: Transform3D = Transform3D(Basis(Vector3.UP, -hips_turn), _pose("Hips").origin)
	var aiming: Transform3D = gun.affine_inverse() * left
	var moved: Transform3D = _plan.gun_at(moment, gun)
	left = left.interpolate_with(_plan.hand_at(false, moment, moved, belt, aiming), reloading)
	gun = gun.interpolate_with(moved, reloading)
	_hands_on_gun[0] = gun.affine_inverse() * left
	_lay_right(gun, share)
	_lay_left(left, share, lerpf(1.0, _plan.closed(false, moment), reloading))
	var gripping: Vector3 = _pose("RightHand").origin
	if not _plan.right.is_empty():
		_take_right_away(gun, belt, moment, reloading * share)
	_lay_on_grip(share * (1.0 - smoothstep(0.0, OFF_TRIGGER_M, gripping.distance_to(_pose("RightHand").origin))))
	var on: bool = is_reloading()
	_place_pieces(lerpf(_plan.part_at(0.0), _plan.part_at(moment), reloading), not (on and _plan.is_magazine_out(moment)))
	_empty_hands()
	if on:
		_lay_carried(moment)


## The right hand works beside the gun, which stays where it was.
func _take_right_away(gun: Transform3D, belt: Transform3D, moment: float, share: float) -> void:
	var bone: int = _rig.find_bone(StyleAActor.RIGHT_HAND_BONE)
	var pivot: Node3D = _actor._firearm_pivot
	var held: Transform3D = _rig.get_bone_global_pose(bone) * pivot.transform
	var hand: Transform3D = _hand("RightHand")
	var wanted: Transform3D = hand.interpolate_with(_plan.hand_at(true, moment, gun, belt, gun.affine_inverse() * hand), share)
	_hands_on_gun[1] = gun.affine_inverse() * wanted
	var elbow: Vector3 = _pose("RightArm").origin + RIGHT_ELBOW_M.lerp(RIGHT_ELBOW_UP_M, clampf(wanted.basis.y.y, 0.0, 1.0))
	_bend("RightArm", "RightForeArm", "RightHand", wanted.origin, elbow)
	_turn_to("RightHand", wanted.basis * _rig.get_bone_global_rest(_bone("RightHand")).basis.orthonormalized())
	_pivot_rest = pivot.transform
	_pivot_moved = true
	pivot.transform = _rig.get_bone_global_pose(bone).affine_inverse() * held


## A hand as its turn from the rest pose: origin = wrist.
func _hand(part: String) -> Transform3D:
	var hand: Transform3D = _pose(part)
	hand.basis = hand.basis.orthonormalized() * _rig.get_bone_global_rest(_bone(part)).basis.orthonormalized().inverse()
	return hand


## The magazine or the rounds, held as they lie when they go in.
func _lay_carried(moment: float) -> void:
	var row: Array = _plan.carried_at(moment)
	if row.is_empty():
		return
	var on_right: bool = row[3]
	var size: Vector3 = (_rig.get_bone_global_pose(_rig.find_bone(StyleAActor.RIGHT_HAND_BONE)) * _actor._firearm_pivot.transform).basis.get_scale()
	var in_hand: Transform3D = _rig.global_transform * _hand("RightHand" if on_right else "LeftHand") * _plan.hand_on(row[2], on_right).affine_inverse() * Transform3D(Basis.from_scale(size), Vector3.ZERO)
	if row[2] == ReloadMotion.Thing.MAGAZINE:
		_magazine.visible = true
		_magazine.global_transform = in_hand * _longer
		return
	_rounds.show_rounds(GunParts.action_of(_gun_id), row[4], GunParts.GUNS[_gun_id].get(GunParts.ROUNDS_APART, Vector3.ZERO))
	_rounds.global_transform = in_hand * Transform3D(Basis.IDENTITY, _plan.rounds_place(on_right))


## The hand so that the gun in it lies like `gun` (skeleton space).
func _lay_right(gun: Transform3D, share: float) -> void:
	var hand: Transform3D = _pose("RightHand")
	var held: Transform3D = _rig.get_bone_global_pose(_rig.find_bone(StyleAActor.RIGHT_HAND_BONE)) * _actor._firearm_pivot.transform
	var turn: Quaternion = (gun.basis * held.basis.inverse()).get_rotation_quaternion()
	var wrist: Vector3 = gun.origin - Basis(turn) * (held.origin - hand.origin)
	_bend("RightArm", "RightForeArm", "RightHand", hand.origin.lerp(wrist, share), _pose("RightForeArm").origin.lerp(_pose("RightArm").origin + RIGHT_ELBOW_M, share))
	_turn_to("RightHand", Basis(Quaternion.IDENTITY.slerp(turn, share)) * hand.basis)
	_close_hand(share)


func _lay_on_grip(share: float) -> void:
	for finger: String in FINGERS:
		for joint: int in GRIP_CURL_RAD.size():
			var curl: float = GRIP_CURL_RAD[joint]
			if finger == FINGERS[0]:
				curl = TRIGGER_CURL_RAD[joint] + (TRIGGER_PULL_RAD * minf(_kick, 1.0) if joint > 0 else 0.0)
			var bone: int = _bone("RightHand%s%d" % [finger, joint + 1])
			var bent: Quaternion = _rig.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion(Vector3.BACK, curl)
			_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone).slerp(bent, share))


## A hand around a thing whose middle is at `middle`, as its turn from the rest
## pose: origin = wrist, y = the back of the hand.
static func hand_around(middle: Vector3, fingers: Vector3, palm: Vector3, on_right: bool = false) -> Transform3D:
	var along: Vector3 = fingers.normalized()
	var thumb: Vector3 = palm.cross(along).normalized()
	if on_right:
		along = -along
	var turned: Basis = Basis(along, thumb.cross(along), thumb)
	if on_right:
		turned = Basis(along, (-thumb).cross(along), -thumb)
	return Transform3D(turned, middle - turned * (RIGHT_PALM_M if on_right else LEFT_PALM_M))


## The left hand like `wanted`; where the arm is too short for that, it is
## nearer to the body. `closed`: how far the fingers are around the thing.
func _lay_left(wanted: Transform3D, share: float, closed: float) -> void:
	var hand: Transform3D = _pose("LeftHand")
	var shoulder: Vector3 = _pose("LeftArm").origin
	var elbow: Vector3 = _pose("LeftForeArm").origin
	var wrist: Vector3 = wanted.origin
	var arm_m: float = (shoulder.distance_to(elbow) + elbow.distance_to(hand.origin)) * 0.985
	var aside: Vector3 = wrist - shoulder
	wrist.z = minf(wrist.z, shoulder.z + sqrt(maxf(arm_m * arm_m - aside.x * aside.x - aside.y * aside.y, 0.0)))
	_bend("LeftArm", "LeftForeArm", "LeftHand", hand.origin.lerp(wrist, share), elbow.lerp(shoulder + LEFT_ELBOW_M.lerp(LEFT_ELBOW_UP_M, clampf(wanted.basis.y.y, 0.0, 1.0)), share))
	var full: Basis = wanted.basis * _rig.get_bone_global_rest(_bone("LeftHand")).basis
	_turn_to("LeftHand", Basis(hand.basis.get_rotation_quaternion().slerp(full.get_rotation_quaternion(), share)))
	for finger: String in FINGERS:
		for joint: int in CURL_RAD.size():
			var bone: int = _bone("LeftHand%s%d" % [finger, joint + 1])
			var bent: Quaternion = _rig.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion(Vector3.BACK, -CURL_RAD[joint])
			_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone).slerp(bent, share * closed))
