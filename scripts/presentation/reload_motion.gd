class_name ReloadMotion
extends RefCounted
## Where the gun and the left hand are while a magazine is changed, by the
## share of the reload that is over (0 .. 1): the gun comes down with the muzzle
## up and the magazine turned to the left hand, the hand takes the magazine to
## the belt, brings one back, seats it, works the bolt and goes back to the
## barrel. Numbers only; AimPose lays them over the body (docs/11 §2.26).
## All numbers PROVISIONAL.

## The hand has the magazine from GRAB to AWAY and from BACK to SEATED;
## between them it is at the belt, where nothing of it is seen.
const GRAB: float = 0.20
const AWAY: float = 0.40
const BACK: float = 0.49
const SEATED: float = 0.68

enum From { AIM, GUN, BELT }

## [share, how far the grip moves (skeleton space: left +X, ahead +Z), turn of
## the gun in its own space: muzzle up, muzzle left, magazine to the right].
const GUN_LONG: Array[Array] = [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.15, Vector3(-0.25, 0.00, -0.04), Vector3(0.50, -0.05, -0.45)],
	[0.30, Vector3(-0.25, -0.01, -0.04), Vector3(0.44, -0.05, -0.50)],
	[0.64, Vector3(-0.25, 0.00, -0.04), Vector3(0.52, -0.05, -0.45)],
	[0.69, Vector3(-0.25, 0.02, -0.04), Vector3(0.58, -0.05, -0.42)],
	[0.75, Vector3(-0.21, 0.01, -0.04), Vector3(0.42, -0.04, -0.25)],
	[0.83, Vector3(-0.16, 0.00, -0.03), Vector3(0.34, -0.03, -0.20)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]
const GUN_SHORT: Array[Array] = [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.15, Vector3(-0.28, 0.02, -0.08), Vector3(0.45, 0.10, -0.40)],
	[0.30, Vector3(-0.28, 0.01, -0.09), Vector3(0.40, 0.10, -0.45)],
	[0.64, Vector3(-0.28, 0.02, -0.08), Vector3(0.48, 0.10, -0.40)],
	[0.69, Vector3(-0.28, 0.04, -0.08), Vector3(0.52, 0.10, -0.35)],
	[0.77, Vector3(-0.22, 0.02, -0.09), Vector3(0.20, 0.10, -0.10)],
	[0.86, Vector3(-0.20, 0.02, -0.10), Vector3(0.18, 0.08, -0.08)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]
## [share, whose space, the middle of what the hand holds, where the fingers
## and where the palm look]. AIM: where the hand is on the aimed gun.
const HAND_LONG: Array[Array] = [
	[0.0, From.AIM],
	[0.16, From.GUN, Vector3(-0.01, -0.105, -0.15), Vector3(0.35, 0.35, -0.85), Vector3(1.0, 0.0, 0.3)],
	[GRAB, From.GUN, Vector3(0.0, -0.10, -0.15), Vector3(0.35, 0.35, -0.85), Vector3(1.0, 0.0, 0.3)],
	[0.29, From.GUN, Vector3(-0.03, -0.25, -0.12), Vector3(0.35, 0.30, -0.85), Vector3(1.0, 0.0, 0.3)],
	[AWAY, From.BELT, Vector3(0.17, 0.05, 0.08), Vector3(-0.2, -0.9, 0.35), Vector3(-1.0, 0.0, -0.2)],
	[BACK, From.BELT, Vector3(0.17, 0.05, 0.08), Vector3(-0.2, -0.9, 0.35), Vector3(-1.0, 0.0, -0.2)],
	[0.61, From.GUN, Vector3(-0.02, -0.23, -0.13), Vector3(0.35, 0.30, -0.85), Vector3(1.0, 0.0, 0.3)],
	[SEATED, From.GUN, Vector3(0.0, -0.10, -0.15), Vector3(0.35, 0.35, -0.85), Vector3(1.0, 0.0, 0.3)],
	[0.71, From.GUN, Vector3(0.0, -0.10, -0.15), Vector3(0.35, 0.35, -0.85), Vector3(1.0, 0.0, 0.3)],
	[0.74, From.GUN, Vector3(-0.055, -0.05, -0.13), Vector3(0.05, 0.40, -0.85), Vector3(1.0, 0.0, 0.0)],
	[0.78, From.GUN, Vector3(-0.05, 0.04, -0.09), Vector3(0.0, 0.45, -0.85), Vector3(1.0, 0.0, 0.0)],
	[0.82, From.GUN, Vector3(-0.025, 0.04, -0.09), Vector3(0.0, 0.45, -0.85), Vector3(1.0, 0.0, 0.0)],
	[0.85, From.GUN, Vector3(-0.03, 0.04, -0.11), Vector3(0.0, 0.40, -0.85), Vector3(1.0, 0.0, 0.0)],
	[1.0, From.AIM],
]
const HAND_SHORT: Array[Array] = [
	[0.0, From.AIM],
	[0.16, From.GUN, Vector3(-0.01, -0.09, 0.0), Vector3(0.6, 0.1, -0.7), Vector3(0.2, 1.0, 0.0)],
	[GRAB, From.GUN, Vector3(0.0, -0.075, 0.0), Vector3(0.6, 0.1, -0.7), Vector3(0.2, 1.0, 0.0)],
	[0.29, From.GUN, Vector3(-0.02, -0.21, 0.01), Vector3(0.6, 0.0, -0.7), Vector3(0.3, 1.0, 0.0)],
	[AWAY, From.BELT, Vector3(0.17, 0.05, 0.08), Vector3(-0.2, -0.9, 0.35), Vector3(-1.0, 0.0, -0.2)],
	[BACK, From.BELT, Vector3(0.17, 0.05, 0.08), Vector3(-0.2, -0.9, 0.35), Vector3(-1.0, 0.0, -0.2)],
	[0.61, From.GUN, Vector3(-0.02, -0.20, 0.01), Vector3(0.6, 0.0, -0.7), Vector3(0.3, 1.0, 0.0)],
	[SEATED, From.GUN, Vector3(0.0, -0.075, 0.0), Vector3(0.6, 0.1, -0.7), Vector3(0.2, 1.0, 0.0)],
	[0.71, From.GUN, Vector3(0.0, -0.075, 0.0), Vector3(0.6, 0.1, -0.7), Vector3(0.2, 1.0, 0.0)],
	[0.79, From.GUN, Vector3(0.0, 0.035, -0.02), Vector3(0.95, -0.1, -0.3), Vector3(0.0, -1.0, 0.0)],
	[0.85, From.GUN, Vector3(0.0, 0.035, 0.03), Vector3(0.95, -0.1, -0.3), Vector3(0.0, -1.0, 0.0)],
	[1.0, From.AIM],
]


## The gun at `moment`, from where it is aimed (skeleton space).
static func gun_at(long: bool, moment: float, aimed: Transform3D) -> Transform3D:
	var keys: Array[Array] = GUN_LONG if long else GUN_SHORT
	var next: int = _next(keys, moment)
	var shifts: Array[Vector3] = []
	var turns: Array[Vector3] = []
	for index: int in _around(keys, next):
		shifts.append(keys[index][1])
		turns.append(keys[index][2])
	var turn: Vector3 = _between(keys, next, moment, turns)
	return Transform3D(aimed.basis * Basis.from_euler(turn), aimed.origin + _between(keys, next, moment, shifts))


## The left hand at `moment` (skeleton space): origin = wrist, x = where the
## fingers point, y = the back of the hand. `gun`: the gun at this moment;
## `aiming`: the hand on the aimed gun, in the space of the gun.
static func hand_at(long: bool, moment: float, gun: Transform3D, belt: Transform3D, aiming: Transform3D) -> Transform3D:
	var keys: Array[Array] = HAND_LONG if long else HAND_SHORT
	var next: int = _next(keys, moment)
	var places: Array[Vector3] = []
	var turns: Array[Quaternion] = []
	for index: int in _around(keys, next):
		var key: Array = keys[index]
		var hand: Transform3D = gun * aiming if key[1] == From.AIM else (belt if key[1] == From.BELT else gun) * AimPose.hand_around(key[2], key[3], key[4])
		places.append(hand.origin)
		turns.append(hand.basis.get_rotation_quaternion())
	var share: float = smoothstep(float(keys[next - 1][0]), float(keys[next][0]), moment)
	return Transform3D(Basis(turns[1].slerp(turns[2], share)), _between(keys, next, moment, places))


## The hand that holds the magazine in the gun, in the space of the gun.
static func hand_on_magazine(long: bool) -> Transform3D:
	for key: Array in (HAND_LONG if long else HAND_SHORT):
		if key[0] == GRAB:
			return AimPose.hand_around(key[2], key[3], key[4])
	return Transform3D.IDENTITY


## How far the left hand is closed: it strikes the bolt catch of a long gun open.
static func closed(long: bool, moment: float) -> float:
	return 1.0 - smoothstep(0.71, 0.76, moment) * (1.0 - smoothstep(0.85, 0.94, moment)) if long else 1.0


## How far the body is turned to the work, 0 .. 1.
static func working(moment: float) -> float:
	return smoothstep(0.0, 0.15, moment) * (1.0 - smoothstep(0.80, 1.0, moment))


static func _next(keys: Array[Array], moment: float) -> int:
	for index: int in range(1, keys.size()):
		if moment < float(keys[index][0]):
			return index
	return keys.size() - 1


static func _around(keys: Array[Array], next: int) -> Array[int]:
	return [maxi(next - 2, 0), next - 1, next, mini(next + 1, keys.size() - 1)]


## A smooth way through the four `places` around the moment.
static func _between(keys: Array[Array], next: int, moment: float, places: Array[Vector3]) -> Vector3:
	var from: float = keys[next - 1][0]
	var length: float = float(keys[next][0]) - from
	var before: float = float(keys[maxi(next - 2, 0)][0]) - from
	var after: float = float(keys[mini(next + 1, keys.size() - 1)][0]) - from
	return places[1].cubic_interpolate_in_time(places[2], places[0], places[3], clampf((moment - from) / length, 0.0, 1.0), length, before, after)
