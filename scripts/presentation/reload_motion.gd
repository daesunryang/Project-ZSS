class_name ReloadMotion
extends RefCounted
## Where the gun, the hands and the moving part of the gun are while it is
## reloaded, by the share of the reload that is over (0 .. 1). Numbers only;
## AimPose lays them over the body (docs/11 §2.27). All numbers PROVISIONAL.
##
## A magazine is changed by the left hand. The gun is opened and closed after
## that only when its last round was fired: with one left in the chamber nobody
## touches the bolt. Rounds that go in one by one are brought by the handful.
## With no rounds at all it is the hand that works a gun between two shots, or
## one that puts something on the gun or takes it off (docs/11 §2.29).

## In whose space a place is. AIM: where that hand is on the aimed gun; PART:
## the moving part of the gun; AIM_PART: the aiming hand rides on it (a pump);
## WAS: where it was on the gun when a reload was stopped (a Transform3D).
enum From { AIM, GUN, BELT, PART, AIM_PART, WAS }
enum Thing { MAGAZINE, ROUNDS }

## [share, how far the grip moves (skeleton space: left +X, ahead +Z), turn of
## the gun in its own space: muzzle up, muzzle left, magazine to the right].
const LOWERED_LONG: Array[Array] = [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.15, Vector3(-0.16, 0.00, -0.04), Vector3(0.50, -0.05, -0.45)],
	[0.30, Vector3(-0.16, -0.01, -0.04), Vector3(0.44, -0.05, -0.50)],
	[0.64, Vector3(-0.16, 0.00, -0.04), Vector3(0.52, -0.05, -0.45)],
	[0.69, Vector3(-0.16, 0.02, -0.04), Vector3(0.58, -0.05, -0.42)],
]
const LOWERED_SHORT: Array[Array] = [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.15, Vector3(-0.28, 0.02, -0.08), Vector3(0.45, 0.10, -0.40)],
	[0.30, Vector3(-0.28, 0.01, -0.09), Vector3(0.40, 0.10, -0.45)],
	[0.64, Vector3(-0.28, 0.02, -0.08), Vector3(0.48, 0.10, -0.40)],
	[0.69, Vector3(-0.28, 0.04, -0.08), Vector3(0.52, 0.10, -0.35)],
]
## [share, from the middle of the hand on the magazine], null: at the belt.
const TO_MAGAZINE_LONG: Array[Array] = [
	[0.16, Vector3(-0.01, -0.005, 0.0)], [0.20, Vector3.ZERO], [0.29, Vector3(-0.03, -0.15, 0.03)], [0.40, null],
	[0.49, null], [0.61, Vector3(-0.02, -0.13, 0.02)], [0.68, Vector3.ZERO], [0.71, Vector3.ZERO],
]
const TO_MAGAZINE_SHORT: Array[Array] = [
	[0.16, Vector3(-0.01, -0.015, 0.0)], [0.20, Vector3.ZERO], [0.29, Vector3(-0.02, -0.135, 0.01)], [0.40, null],
	[0.49, null], [0.61, Vector3(-0.02, -0.125, 0.01)], [0.68, Vector3.ZERO], [0.71, Vector3.ZERO],
]
## The hand has the magazine from GRAB to AWAY and from BACK to SEATED; between
## them it is at the belt, where nothing of it is seen.
const GRAB: float = 0.20
const AWAY: float = 0.40
const BACK: float = 0.49
const SEATED: float = 0.68
## The end when nothing has to be done after that.
const DONE: float = 0.87
## Putting something on the muzzle, or farther from the grip than FAR_M: the gun is
## held lower and upright, a long one under the arm, for the other hand to reach
## it; and when it is on.
const FAR_M: float = 0.41
const UPRIGHT_LONG: Array[Vector3] = [Vector3(-0.10, -0.40, -0.36), Vector3(0.90, -0.05, -0.20)]
const UPRIGHT_SHORT: Array[Vector3] = [Vector3(-0.12, -0.10, -0.10), Vector3(0.90, -0.05, -0.20)]
const PUT_ON: float = 0.52

## [the middle of what the hand holds, where the fingers and where the palm look].
const HOLD_LONG: Array[Vector3] = [Vector3(0.35, 0.35, -0.85), Vector3(1.0, 0.0, 0.3)]
const HOLD_SHORT: Array[Vector3] = [Vector3(0.6, 0.1, -0.7), Vector3(0.2, 1.0, 0.0)]
const AT_BELT: Array[Vector3] = [Vector3(0.17, 0.05, 0.08), Vector3(-0.2, -0.9, 0.35), Vector3(-1.0, 0.0, -0.2)]
const OVER_THE_TOP: Array[Vector3] = [Vector3(0.95, -0.1, -0.3), Vector3(0.0, -1.0, 0.0)]
const AROUND_THE_TOP: Array[Vector3] = [Vector3(0.75, -0.62, -0.2), Vector3(-0.62, -0.75, 0.0)]
const ON_THE_KNOB: Array[Vector3] = [Vector3(-0.70, -0.10, -0.70), Vector3(-0.35, -0.90, 0.15)]
const FROM_BELOW: Array[Vector3] = [Vector3(0.45, 0.15, -0.88), Vector3(0.0, 1.0, 0.1)]
## An AK's magazine is rocked in and out, the front edge first.
const ROCK_RAD: float = 0.4

## Rounds that go in one by one: how many a hand brings, and the seconds (they
## are drawn out or together to the time the server takes).
const HANDFUL: int = 4
const TO_BELT_SEC: float = 0.36
const AT_BELT_SEC: float = 0.12
const PUSH_SEC: float = 0.10
## A long gun is loaded this much nearer than it is aimed, where the hands reach
## all of it.
const NEARER_M: Vector3 = Vector3(-0.03, -0.04, -0.04)
## A hand that a stopped reload calls to the bolt, pump or lever has this much
## farther to go than one between two shots.
const COME_BACK_SEC: float = 0.20

## What closes faster than this is thrown forward by a spring.
const SPRING_SEC: float = 0.03

var gun: Array[Array] = []
## [share, From, middle, fingers, palm, how far the hand is closed (1)].
var left: Array[Array] = []
## Empty: the right hand never leaves the grip.
var right: Array[Array] = []
## [share, how far the moving part is open (GunParts.moved)].
var part: Array[Array] = [[0.0, 0.0]]
## [from, to, Thing, the right hand has it, how many].
var carried: Array[Array] = []
## While the magazine is not in the gun.
var out_from: float = INF
var out_to: float = INF
## The seconds the hands would like to have.
var sec: float = 0.0
## When empty cases leave the gun, and how many.
var cases_at: float = INF
var cases: int = 1
## What is heard, in order: [share at which it is loudest, name of a GunSounds sound].
var sounds: Array[Array] = []

var _id: String
var _action: GunParts.Action
var _knob: Vector3
var _between_shots: bool = false
var _fitting: bool = false
## How far the body was turned to the work that was stopped.
var _was_turned: float = 0.0


## The reload of the gun `firearm_id`. `emptied`: its last round was fired;
## `rounds`: how many go in (0: it is only worked, for a gun of GunParts.BY_HAND).
## `place` (gun space): nothing goes in, something is put on there, `on_muzzle` or
## somewhere nearer. `stopped`: the gun is worked out of that reload, which ends at
## its `moment` with the `hands` there (left, right; gun space).
func _init(firearm_id: String, long: bool, emptied: bool, rounds: int, place: Vector3 = Vector3.INF, on_muzzle: bool = false, stopped: ReloadMotion = null, moment: float = 0.0, hands: Array[Transform3D] = []) -> void:
	_id = firearm_id
	_action = GunParts.action_of(firearm_id)
	_knob = GunParts.GUNS[firearm_id].get(GunParts.KNOB, Vector3.ZERO)
	part = [[0.0, GunParts.at_rest(firearm_id, emptied)]]
	var end: float
	if place.is_finite():
		_fitting = true
		end = _put_on(long, place, on_muzzle)
	elif rounds == 0:
		_between_shots = true
		end = _work_by_hand()
		if stopped != null:
			end += _go_on_from(stopped, moment, hands)
	elif GunParts.GUNS[firearm_id].has(GunParts.MAGAZINE):
		end = _change_magazine(long, emptied)
		if _knob.y < 0.0:
			# The deep stock of a bullpup has to stay on this side of the forearm.
			for key: Array in gun:
				key[1] = (key[1] as Vector3) * Vector3(0.35, 1.0, 1.0)
	else:
		left = [[0.0, From.AIM]]
		match _action:
			GunParts.Action.PUMP:
				end = _load_pump(emptied, rounds)
			GunParts.Action.LEVER:
				end = _load_lever(emptied, rounds)
			GunParts.Action.CYLINDER:
				end = _load_cylinder(rounds)
			GunParts.Action.BREAK:
				end = _load_barrels(rounds)
			_:
				end = _load_bolt(emptied, rounds)
	if long and not _between_shots:
		for key: Array in gun:
			if key[2] != Vector3.ZERO:
				key[1] += NEARER_M
	sec = end
	_note_sounds()
	cases_at /= end
	for keys: Array[Array] in [gun, left, right, part, sounds]:
		for key: Array in keys:
			key[0] = float(key[0]) / end
	for row: Array in carried:
		row[0] = float(row[0]) / end
		row[1] = float(row[1]) / end
	out_from /= end
	out_to /= end


## The magazine, the rounds and the moving part say what is heard and when.
func _note_sounds() -> void:
	if _fitting:
		sounds = [[PUT_ON, GunSounds.CLICK]]
		return
	if out_to < INF:
		sounds.append([out_from, GunSounds.OUT])
		sounds.append([out_to, "seat"])
	for row: Array in carried:
		if row[2] == Thing.ROUNDS:
			sounds.append([row[1], "round"])
	for index: int in range(1, part.size()):
		_note_step(part[index - 1][0], part[index][0], part[index - 1][1], part[index][1])
	if not _between_shots:
		_note_moves()
	for row: Array in sounds:
		row[1] = GunSounds.handling_name(_id, row[1])
	sounds = sounds.filter(func(row: Array) -> bool: return row[1] != "")
	sounds.sort_custom(func(one: Array, other: Array) -> bool: return one[0] < other[0])


## The gun comes down, a hand is at the belt, the gun goes up again.
func _note_moves() -> void:
	sounds.append([0.0, "down"])
	for keys: Array[Array] in [left, right]:
		for index: int in range(1, keys.size()):
			if keys[index][1] == From.BELT and keys[index - 1][1] != From.BELT:
				sounds.append([keys[index][0], "pouch" if out_to < INF else "shells"])
	sounds.append([gun[-2][0], "up"])


func _note_step(from_sec: float, to_sec: float, open_before: float, open: float) -> void:
	if open == open_before:
		return
	match _action:
		GunParts.Action.CYLINDER, GunParts.Action.BREAK:
			sounds.append([from_sec, GunSounds.CLICK] if open > open_before else [to_sec, "seat"])
			return
		GunParts.Action.BOLT:
			# Turned up or down; drawn and pushed is the other half of the way.
			if maxf(open, open_before) <= 1.0:
				sounds.append([from_sec, GunSounds.CLICK] if open > open_before else [to_sec, "shut"])
				return
	if open < open_before:
		sounds.append([to_sec, "slam" if to_sec - from_sec < SPRING_SEC else "forward"])
	elif open_before < 0.5 or _action == GunParts.Action.BOLT:
		sounds.append([to_sec, "back"])


## Only worked, nothing goes in.
func is_between_shots() -> bool:
	return _between_shots


## Something is put on the gun or taken off, no round goes in.
func is_fitting() -> bool:
	return _fitting


## The left hand brings it from the belt and works on it there.
func _put_on(long: bool, place: Vector3, on_muzzle: bool) -> float:
	var held: Array = (LOWERED_LONG if long else LOWERED_SHORT)[1].slice(1)
	if on_muzzle or place.z < -FAR_M:
		held = UPRIGHT_LONG if long else UPRIGHT_SHORT
	gun = [[0.0, Vector3.ZERO, Vector3.ZERO], [0.22, held[0], held[1]], [0.80, held[0], held[1]], [1.0, Vector3.ZERO, Vector3.ZERO]]
	left = [[0.0, From.AIM], [0.15, From.BELT] + AT_BELT, [0.25, From.BELT] + AT_BELT]
	var ways: Array[Vector3] = HOLD_LONG
	left.append([0.40, From.GUN, place + Vector3(-0.06, -0.02, 0.0), ways[0], ways[1], 0.4])
	for step: int in 5:
		# To and fro about the barrel, as one turns a screw.
		var turn: Basis = Basis(Vector3.FORWARD, 0.45 if step % 2 == 1 else 0.0)
		left.append([PUT_ON - 0.06 + 0.07 * step, From.GUN, place, turn * ways[0], turn * ways[1]])
	left.append([1.0, From.AIM])
	return 1.0


# ------------------------------------------------------------- magazines

func _change_magazine(long: bool, emptied: bool) -> float:
	var hold: Vector3 = GunParts.GUNS[_id][GunParts.HOLD]
	var ways: Array[Vector3] = HOLD_LONG if long else HOLD_SHORT
	gun.assign((LOWERED_LONG if long else LOWERED_SHORT).duplicate(true))
	left = [[0.0, From.AIM]]
	for key: Array in (TO_MAGAZINE_LONG if long else TO_MAGAZINE_SHORT):
		if key[1] == null:
			left.append([key[0], From.BELT] + AT_BELT)
			continue
		var turn: Basis = Basis(Vector3.RIGHT, ROCK_RAD if _action == GunParts.Action.HANDLE and (key[1] as Vector3).y < -0.1 else 0.0)
		left.append([key[0], From.GUN, hold + (key[1] as Vector3), turn * ways[0], turn * ways[1]])
	carried = [[GRAB, AWAY, Thing.MAGAZINE, false, 1], [BACK, SEATED, Thing.MAGAZINE, false, 1]]
	out_from = GRAB
	out_to = SEATED
	if not emptied:
		gun.append([DONE, Vector3.ZERO, Vector3.ZERO])
		left.append([DONE, From.AIM])
		return DONE
	return _close(long)


## After the last round: the bolt has to go forward before the gun fires.
func _close(long: bool) -> float:
	var open: float = part[0][1]
	match _action:
		GunParts.Action.CATCH:
			_work_gun([[0.75, Vector3(-0.21, 0.01, -0.04), Vector3(0.42, -0.04, -0.25)], [0.83, Vector3(-0.16, 0.00, -0.03), Vector3(0.34, -0.03, -0.20)]], 1.0)
			if _knob.y < 0.0:
				# Behind the magazine of a bullpup, struck from below.
				for key: Array in [[0.76, -0.09], [0.80, -0.05], [0.82, -0.01], [0.86, -0.05]]:
					left.append([key[0], From.GUN, _knob + Vector3.UP * float(key[1]), FROM_BELOW[0], FROM_BELOW[1], 0.0])
			else:
				var strike: Array[Vector3] = [Vector3(0.0, 0.45, -0.85), Vector3(1.0, 0.0, 0.0)]
				left.append([0.74, From.GUN, _knob + Vector3(-0.039, -0.104, -0.041), Vector3(0.05, 0.40, -0.85), strike[1], 0.0])
				left.append([0.78, From.GUN, _knob + Vector3(-0.034, -0.014, 0.0), strike[0], strike[1], 0.0])
				left.append([0.82, From.GUN, _knob + Vector3(-0.009, -0.014, 0.0), strike[0], strike[1], 0.0])
				left.append([0.85, From.GUN, _knob + Vector3(-0.014, -0.014, -0.02), strike[0], strike[1], 0.0])
			part.append_array([[0.815, open], [0.835, 0.0]])
			left.append([1.0, From.AIM])
			return 1.0
		GunParts.Action.SLIDE, GunParts.Action.TOGGLE:
			if long:
				_work_gun([[0.77, Vector3(-0.21, 0.01, -0.04), Vector3(0.30, -0.04, -0.12)], [0.86, Vector3(-0.18, 0.01, -0.04), Vector3(0.26, -0.03, -0.10)]], 1.0)
			else:
				_work_gun([[0.77, Vector3(-0.22, 0.02, -0.09), Vector3(0.20, 0.10, -0.10)], [0.86, Vector3(-0.20, 0.02, -0.10), Vector3(0.18, 0.08, -0.08)]], 1.0)
			var top: Vector3 = Vector3(0.0, 0.037, 0.018) if _action == GunParts.Action.SLIDE else Vector3(0.0, 0.060, 0.022)
			left.append([0.79, From.GUN, top, OVER_THE_TOP[0], OVER_THE_TOP[1]])
			left.append([0.83, From.GUN, top + Vector3(0.0, 0.0, 0.010), OVER_THE_TOP[0], OVER_THE_TOP[1]])
			left.append([0.87, From.GUN, top + Vector3(0.0, 0.02, 0.040), OVER_THE_TOP[0], OVER_THE_TOP[1], 0.4])
			left.append([1.0, From.AIM])
			part.append_array([[0.79, open], [0.83, 1.25], [0.85, 0.0]])
			return 1.0
		GunParts.Action.HANDLE, GunParts.Action.FINGER:
			_work_gun([[0.77, Vector3(-0.22, -0.02, -0.04), Vector3(0.30, -0.04, 0.10)], [0.90, Vector3(-0.21, -0.02, -0.04), Vector3(0.28, -0.04, 0.10)]], 1.06)
			left.append([0.76, From.GUN, _knob + Vector3(-0.06, 0.09, -0.01), AROUND_THE_TOP[0], AROUND_THE_TOP[1], 0.5])
			left.append([0.81, From.PART, _knob, AROUND_THE_TOP[0], AROUND_THE_TOP[1]])
			left.append([0.87, From.PART, _knob, AROUND_THE_TOP[0], AROUND_THE_TOP[1]])
			left.append([0.91, From.GUN, _knob + Vector3(0.0, 0.06, 0.10), AROUND_THE_TOP[0], AROUND_THE_TOP[1], 0.5])
			left.append([1.06, From.AIM])
			part.append_array([[0.81, 0.0], [0.87, 1.0], [0.89, GunParts.at_rest(_id, false)]])
			return 1.06
	# The right hand works the bolt, the left one holds the gun meanwhile.
	left.append([0.82, From.AIM])
	right = [[0.0, From.AIM], [0.71, From.AIM]]
	var end: float
	match _action:
		GunParts.Action.OP_ROD:
			end = 1.06
			part.append_array([[0.83, open], [0.87, 1.15], [0.89, 0.0]])
			_hold_knob([0.82, 0.87])
			right.append([0.91, From.GUN, _knob + Vector3(0.05, 0.02, 0.10), ON_THE_KNOB[0], ON_THE_KNOB[1], 0.4])
		GunParts.Action.KNOB:
			end = 1.10
			part.append_array([[0.83, 0.0], [0.89, 1.0], [0.94, 0.0]])
			_hold_knob([0.82, 0.95])
		_:
			end = 1.16
			part.append_array([[0.82, 0.0], [0.87, 1.0], [0.92, 2.0], [0.97, 1.0], [1.01, 0.0]])
			cases_at = 0.92
			_hold_knob([0.81, 1.02])
	right.append([end, From.AIM])
	_work_gun([[0.80, Vector3(-0.06, -0.05, -0.04), Vector3(0.16, 0.0, 0.10)], [end - 0.15, Vector3(-0.06, -0.05, -0.04), Vector3(0.16, 0.0, 0.10)]], end)
	return end


func _work_gun(keys: Array[Array], end: float) -> void:
	gun.append_array(keys)
	gun.append([end, Vector3.ZERO, Vector3.ZERO])


func _hold_knob(at: Array[float]) -> void:
	for moment: float in at:
		right.append([moment, From.PART, _knob, ON_THE_KNOB[0], ON_THE_KNOB[1]])


# ------------------------------------------------------- round by round

## Brings `rounds` in handfuls from the belt and pushes them in; `keys` are those
## of the hand that does it. `ready` and `inside`: [From, middle, fingers, palm].
## Returns when the last one is in.
func _feed(keys: Array[Array], from_sec: float, rounds: int, handful: int, together: bool, ready: Array, inside: Array) -> float:
	var on_right: bool = is_same(keys, right)
	var at: float = from_sec
	var rest: int = maxi(rounds, 1)
	while rest > 0:
		at += TO_BELT_SEC
		keys.append([at, From.BELT] + AT_BELT)
		at += AT_BELT_SEC
		keys.append([at, From.BELT] + AT_BELT)
		var brought: int = mini(rest, handful)
		var since: float = at
		at += TO_BELT_SEC
		keys.append([at] + ready)
		for pushed: int in (1 if together else brought):
			at += PUSH_SEC * (2.0 if together else 1.0)
			keys.append([at] + inside)
			carried.append([since, at, Thing.ROUNDS, on_right, brought - pushed])
			since = at
			at += PUSH_SEC
			keys.append([at] + ready)
		rest -= brought
	return at


func _load_pump(emptied: bool, rounds: int) -> float:
	var ways: Array[Vector3] = [Vector3(0.30, 0.20, -0.93), Vector3(0.1, 1.0, 0.1)]
	var at: float = _feed(left, 0.05, rounds, HANDFUL, false, [From.GUN, Vector3(0.0, -0.030, -0.115)] + ways, [From.GUN, Vector3(0.0, 0.005, -0.165)] + ways)
	var end: float = at + 0.55
	_lower_gun(at, Vector3(-0.10, -0.01, -0.08), Vector3(0.36, -0.05, -0.55))
	left.append([at + 0.27, From.AIM_PART])
	if emptied:
		end += 0.35
		part.append_array([[at + 0.32, 0.0], [at + 0.46, 1.0], [at + 0.60, 0.0]])
		cases_at = at + 0.46
		left.append([at + 0.62, From.AIM_PART])
		gun.append_array([[at + 0.30, Vector3(-0.10, -0.02, -0.03), Vector3(0.16, -0.02, -0.12)], [at + 0.60, Vector3(-0.10, -0.02, -0.03), Vector3(0.16, -0.02, -0.12)]])
	left.append([end, From.AIM])
	gun.append([end, Vector3.ZERO, Vector3.ZERO])
	return end


func _load_lever(emptied: bool, rounds: int) -> float:
	var ways: Array[Vector3] = [Vector3(-0.45, 0.05, -0.90), Vector3(-0.9, 0.1, 0.45)]
	right = [[0.0, From.AIM], [0.10, From.AIM]]
	var at: float = _feed(right, 0.10, rounds, HANDFUL, false, [From.GUN, Vector3(0.032, 0.022, -0.07)] + ways, [From.GUN, Vector3(0.018, 0.030, -0.125)] + ways)
	var end: float = at + 0.55
	_lower_gun(at, Vector3(-0.07, -0.07, -0.06), Vector3(0.20, 0.06, 0.35))
	if emptied:
		end += 0.40
		var grip: Array[Vector3] = [Vector3(-0.60, 0.10, -0.80), Vector3(-0.8, 0.0, 0.6)]
		part.append_array([[at + 0.32, 0.0], [at + 0.48, 1.0], [at + 0.64, 0.0]])
		cases_at = at + 0.48
		for moment: float in [at + 0.30, at + 0.65]:
			right.append([moment, From.PART, _knob] + grip)
		gun.append_array([[at + 0.30, Vector3(-0.06, -0.05, -0.06), Vector3(0.10, 0.0, 0.05)], [at + 0.65, Vector3(-0.06, -0.05, -0.06), Vector3(0.10, 0.0, 0.05)]])
	right.append([end, From.AIM])
	left.append([end, From.AIM])
	gun.append([end, Vector3.ZERO, Vector3.ZERO])
	return end


## No magazine to take out: the bolt has to be open for the rounds to go in, so
## it is worked however many are left.
func _load_bolt(emptied: bool, rounds: int) -> float:
	var ways: Array[Vector3] = [Vector3(-0.55, -0.35, -0.80), Vector3(-0.35, -0.90, 0.0)]
	if emptied:
		cases_at = 0.56
	right = [[0.0, From.AIM]]
	part = [[0.0, 0.0], [0.30, 0.0], [0.42, 1.0], [0.56, 2.0]]
	_hold_knob([0.28, 0.57])
	var at: float = _feed(right, 0.62, rounds, HANDFUL + 1, false, [From.GUN, Vector3(0.014, 0.115, -0.135)] + ways, [From.GUN, Vector3(0.006, 0.078, -0.145)] + ways)
	_hold_knob([at + 0.30, at + 0.64])
	part.append_array([[at + 0.32, 2.0], [at + 0.48, 1.0], [at + 0.60, 0.0]])
	var end: float = at + 1.0
	_lower_gun(at + 0.62, Vector3(-0.08, -0.07, -0.03), Vector3(0.18, 0.05, 0.25))
	right.append([end, From.AIM])
	left.append([end, From.AIM])
	gun.append([end, Vector3.ZERO, Vector3.ZERO])
	return end


## The empty cases fall out with the muzzle up, the rounds go in with it down.
func _load_cylinder(rounds: int) -> float:
	var beside: Array = [From.PART, Vector3(-0.012, 0.036, -0.042), Vector3(0.45, 0.35, -0.80), Vector3(0.9, -0.1, 0.4)]
	var behind: Array[Vector3] = [Vector3(0.50, -0.10, -0.85), Vector3(0.75, -0.55, 0.3)]
	left.append_array([[0.28] + beside, [0.62] + beside])
	left.append([0.72, From.PART, Vector3(-0.012, 0.036, -0.020), beside[2], beside[3]])
	part = [[0.0, 0.0], [0.30, 0.0], [0.45, 1.0]]
	cases_at = 0.60
	cases = rounds
	var at: float = _feed(left, 0.74, rounds, rounds, true, [From.PART, Vector3(0.0, 0.036, 0.055)] + behind, [From.PART, Vector3(0.0, 0.036, -0.012)] + behind)
	left.append_array([[at + 0.22] + beside, [at + 0.40] + beside])
	part.append_array([[at + 0.24, 1.0], [at + 0.38, 0.0]])
	var end: float = at + 0.75
	gun = [
		[0.0, Vector3.ZERO, Vector3.ZERO],
		[0.28, Vector3(-0.17, -0.02, -0.12), Vector3(0.35, 0.15, -0.10)],
		[0.58, Vector3(-0.17, 0.0, -0.15), Vector3(1.15, 0.15, -0.05)],
		[0.74, Vector3(-0.17, 0.0, -0.15), Vector3(1.10, 0.15, -0.05)],
		[1.20, Vector3(-0.19, 0.0, -0.11), Vector3(-0.45, 0.20, -0.15)],
		[at, Vector3(-0.19, 0.0, -0.11), Vector3(-0.45, 0.20, -0.15)],
		[at + 0.38, Vector3(-0.16, 0.0, -0.10), Vector3(0.05, 0.10, -0.05)],
		[end, Vector3.ZERO, Vector3.ZERO],
	]
	left.append([end, From.AIM])
	return end


func _load_barrels(rounds: int) -> float:
	var ways: Array[Vector3] = [Vector3(0.50, -0.05, -0.86), Vector3(0.50, -0.85, 0.0)]
	var mouth: Vector3 = _knob + Vector3(0.0, 0.028, -0.012)
	left.append_array([[0.15, From.AIM_PART], [0.50, From.AIM_PART]])
	part = [[0.0, 0.0], [0.18, 0.0], [0.45, 1.0]]
	cases_at = 0.45
	cases = rounds
	var at: float = _feed(left, 0.50, rounds, rounds, true, [From.PART, mouth + Vector3(0.0, 0.01, 0.075)] + ways, [From.PART, mouth + Vector3(0.0, 0.0, 0.005)] + ways)
	left.append_array([[at + 0.32, From.AIM_PART], [at + 0.55, From.AIM_PART]])
	part.append_array([[at + 0.33, 1.0], [at + 0.52, 0.0]])
	var end: float = at + 0.90
	gun = [
		[0.0, Vector3.ZERO, Vector3.ZERO],
		[0.40, Vector3(-0.11, -0.07, -0.06), Vector3(0.42, 0.05, -0.15)],
		[at + 0.30, Vector3(-0.11, -0.07, -0.06), Vector3(0.40, 0.05, -0.15)],
		[at + 0.55, Vector3(-0.08, -0.04, -0.04), Vector3(0.22, 0.03, -0.10)],
		[end, Vector3.ZERO, Vector3.ZERO],
	]
	left.append([end, From.AIM])
	return end


## Between two shots, the gun still at the shoulder.
func _work_by_hand() -> float:
	left = [[0.0, From.AIM]]
	gun = [[0.0, Vector3.ZERO, Vector3.ZERO]]
	if _action == GunParts.Action.PUMP:
		left = [[0.0, From.AIM_PART], [0.70, From.AIM_PART]]
		part.append_array([[0.20, 0.0], [0.38, 1.0], [0.56, 0.0]])
		cases_at = 0.38
		_work_gun([[0.36, Vector3(0.0, -0.01, -0.01), Vector3(0.05, -0.02, 0.06)]], 0.70)
		return 0.70
	left.append([1.0, From.AIM])
	if _action == GunParts.Action.LEVER:
		var grip: Array[Vector3] = [Vector3(-0.60, 0.10, -0.80), Vector3(-0.8, 0.0, 0.6)]
		right = [[0.0, From.AIM], [0.10, From.AIM], [0.20, From.PART, _knob] + grip, [0.58, From.PART, _knob] + grip, [0.75, From.AIM]]
		part.append_array([[0.21, 0.0], [0.38, 1.0], [0.56, 0.0]])
		cases_at = 0.38
		_work_gun([[0.36, Vector3(-0.03, -0.04, -0.01), Vector3(0.08, 0.0, 0.05)], [0.50, Vector3(-0.03, -0.04, -0.01), Vector3(0.08, 0.0, 0.05)]], 0.75)
		return 0.75
	right = [[0.0, From.AIM], [0.08, From.AIM]]
	_hold_knob([0.28, 0.78])
	right.append([1.0, From.AIM])
	part.append_array([[0.30, 0.0], [0.40, 1.0], [0.53, 2.0], [0.66, 1.0], [0.76, 0.0]])
	cases_at = 0.53
	_work_gun([[0.28, Vector3(-0.05, -0.05, -0.02), Vector3(0.12, 0.02, 0.15)], [0.78, Vector3(-0.05, -0.05, -0.02), Vector3(0.12, 0.02, 0.15)]], 1.0)
	return 1.0


## _work_by_hand() out of a reload that is stopped: hands and gun come from where
## they are, and what that has opened already is only closed. Returns how much
## longer it takes.
func _go_on_from(stopped: ReloadMotion, moment: float, hands: Array[Transform3D]) -> float:
	var way: Array[Vector3] = stopped._gun_way(moment)
	var open: float = stopped.part_at(moment)
	var ready_sec: float = part[1][0]
	var top_sec: float = cases_at
	var top: float = part.reduce(func(most: float, key: Array) -> float: return maxf(most, key[1]), 0.0)
	var was_open: bool = stopped.part.any(func(key: Array) -> bool: return float(key[0]) <= moment and float(key[1]) >= top)
	var saved_sec: float = top_sec - ready_sec if was_open else 0.0
	var rest: Array[Array] = part.slice(2).filter(func(key: Array) -> bool:
		if float(key[0]) <= top_sec:
			return not was_open and float(key[1]) > open
		return not was_open or float(key[1]) < open)
	for keys: Array[Array] in [gun, left, right, part]:
		for key: Array in keys.slice(1):
			key[0] = float(key[0]) + COME_BACK_SEC - (saved_sec if float(key[0]) > top_sec else 0.0)
	cases_at = INF if was_open else top_sec + COME_BACK_SEC
	part.assign([[0.0, open], [ready_sec + COME_BACK_SEC, open]] + rest)
	gun[0] = [0.0, way[0], way[1]]
	_was_turned = stopped.turned(moment)
	if _action == GunParts.Action.PUMP:
		left = [[0.0, From.WAS, hands[0], null, null, stopped.closed(false, moment)], [ready_sec + COME_BACK_SEC, From.AIM_PART], left[-1]]
	else:
		right.assign([[0.0, From.WAS, hands[1], null, null, stopped.closed(true, moment)]] + right.slice(2))
	return COME_BACK_SEC - saved_sec


func _lower_gun(until: float, shift: Vector3, turn: Vector3) -> void:
	gun = [[0.0, Vector3.ZERO, Vector3.ZERO], [0.34, shift, turn], [until, shift, turn]]


# ------------------------------------------------------------ at a moment

## The gun, from where it is aimed (skeleton space).
func gun_at(moment: float, aimed: Transform3D) -> Transform3D:
	var way: Array[Vector3] = _gun_way(moment)
	return Transform3D(aimed.basis * Basis.from_euler(way[1]), aimed.origin + way[0])


## Its shift and its turn.
func _gun_way(moment: float) -> Array[Vector3]:
	var next: int = _next(gun, moment)
	var shifts: Array[Vector3] = []
	var turns: Array[Vector3] = []
	for index: int in _around(gun, next):
		shifts.append(gun[index][1])
		turns.append(gun[index][2])
	return [_between(gun, next, moment, shifts), _between(gun, next, moment, turns)]


## The bolt, pump or lever of a gun a hand works still has to move at `moment`
## before the gun can fire.
func is_unready(moment: float) -> bool:
	return GunParts.BY_HAND.has(_action) and part.size() > 1 and moment < float(part[-1][0])


## How far the moving part is open.
func part_at(moment: float) -> float:
	var next: int = _next(part, moment)
	if part.size() == 1:
		return part[0][1]
	return lerpf(part[next - 1][1], part[next][1], smoothstep(float(part[next - 1][0]), float(part[next][0]), moment))


## A hand (skeleton space): origin = wrist, x = away from the thumb side's palm
## as in the rest pose, y = its back. `held`: the gun at this moment; `aiming`:
## that hand on the aimed gun, in the space of the gun.
func hand_at(on_right: bool, moment: float, held: Transform3D, belt: Transform3D, aiming: Transform3D) -> Transform3D:
	var keys: Array[Array] = right if on_right else left
	var opened: Transform3D = held * GunParts.moved(_id, 0, part_at(moment)) if not GunParts.GUNS[_id].get(GunParts.PARTS, []).is_empty() else held
	var next: int = _next(keys, moment)
	var places: Array[Vector3] = []
	var turns: Array[Quaternion] = []
	for index: int in _around(keys, next):
		var hand: Transform3D
		match keys[index][1]:
			From.AIM:
				hand = held * aiming
			From.AIM_PART:
				hand = opened * aiming
			From.WAS:
				hand = held * (keys[index][2] as Transform3D)
			From.BELT:
				hand = belt * _placed(keys[index], on_right)
			From.PART:
				hand = opened * _placed(keys[index], on_right)
				if _action == GunParts.Action.BOLT:
					# The knob goes around the bolt, the hand hardly turns with it.
					hand = _on_the_bolt(held, opened, keys[index])
			_:
				hand = held * _placed(keys[index], on_right)
		places.append(hand.origin)
		turns.append(hand.basis.get_rotation_quaternion())
	var share: float = smoothstep(float(keys[next - 1][0]), float(keys[next][0]), moment)
	return Transform3D(Basis(turns[1].slerp(turns[2], share)), _between(keys, next, moment, places))


func _on_the_bolt(held: Transform3D, opened: Transform3D, key: Array) -> Transform3D:
	var turned: Basis = held.basis.orthonormalized().slerp(opened.basis.orthonormalized(), 0.3)
	return AimPose.hand_around(opened * (key[2] as Vector3), turned * (key[3] as Vector3), turned * (key[4] as Vector3), true)


static func _placed(key: Array, on_right: bool) -> Transform3D:
	var middle: Vector3 = key[2]
	var fingers: Vector3 = key[3]
	var palm: Vector3 = key[4]
	if on_right and key[1] == From.BELT:
		middle.x = -middle.x
		fingers.x = -fingers.x
		palm.x = -palm.x
	return AimPose.hand_around(middle, fingers, palm, on_right)


## How far a hand is closed.
func closed(on_right: bool, moment: float) -> float:
	var keys: Array[Array] = right if on_right else left
	if keys.is_empty():
		return 1.0
	var next: int = _next(keys, moment)
	var ends: Array[float] = []
	for index: int in [next - 1, next]:
		ends.append(float(keys[index][5]) if keys[index].size() > 5 else 1.0)
	return lerpf(ends[0], ends[1], smoothstep(float(keys[next - 1][0]), float(keys[next][0]), moment))


## What is in a hand: a row of `carried`, [] for nothing.
func carried_at(moment: float) -> Array:
	for row: Array in carried:
		if moment >= float(row[0]) and moment < float(row[1]):
			return row
	return []


func is_magazine_out(moment: float) -> bool:
	return moment >= out_from and moment < out_to


## The hand that puts `thing` into the gun at that very moment, in the space of
## what it goes into: the thing is held as it lies then.
func hand_on(thing: Thing, on_right: bool) -> Transform3D:
	var keys: Array[Array] = right if on_right else left
	var when: float = out_to
	if thing == Thing.ROUNDS:
		when = carried[0][1]
	for key: Array in keys:
		if is_equal_approx(float(key[0]), when):
			return _placed(key, on_right)
	return Transform3D.IDENTITY


## The middle of the rounds at that moment, in the same space.
func rounds_place(on_right: bool) -> Vector3:
	for key: Array in (right if on_right else left):
		if not carried.is_empty() and is_equal_approx(float(key[0]), float(carried[0][1])):
			return key[2]
	return Vector3.ZERO


## How far the body is turned to the work, 0 .. 1.
func turned(moment: float) -> float:
	if _between_shots:
		return _was_turned * (1.0 - smoothstep(0.0, 0.6, moment))
	return smoothstep(0.0, 0.15, moment) * (1.0 - smoothstep(0.80, 1.0, moment))


static func _next(keys: Array[Array], moment: float) -> int:
	for index: int in range(1, keys.size()):
		if moment < float(keys[index][0]):
			return index
	return keys.size() - 1


static func _around(keys: Array[Array], next: int) -> Array[int]:
	return [maxi(next - 2, 0), maxi(next - 1, 0), next, mini(next + 1, keys.size() - 1)]


## A smooth way through the four `places` around the moment.
static func _between(keys: Array[Array], next: int, moment: float, places: Array[Vector3]) -> Vector3:
	var from: float = keys[next - 1][0]
	var length: float = float(keys[next][0]) - from
	if keys[next - 1].slice(1) == keys[next].slice(1):
		# It stays there: a curve would swing out and back.
		return places[1].lerp(places[2], clampf((moment - from) / length, 0.0, 1.0))
	var before: float = float(keys[maxi(next - 2, 0)][0]) - from
	var after: float = float(keys[mini(next + 1, keys.size() - 1)][0]) - from
	return places[1].cubic_interpolate_in_time(places[2], places[0], places[3], clampf((moment - from) / length, 0.0, 1.0), length, before, after)
