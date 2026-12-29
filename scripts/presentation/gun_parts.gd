class_name GunParts
extends RefCounted
## What of a gun moves while it is reloaded or fired (docs/11 §2.27, §2.28): the magazine, and
## the slide, bolt, pump, lever, cylinder or barrels. In the CC0 models these are
## pieces of their own that touch nothing, inside the one mesh of the gun: they
## are cut out of it here. Presentation only.

## How a gun is loaded and closed; the magazine is changed first, where it has one.
enum Action {
	CATCH, ## stays open after the last round, a catch on the left lets the bolt go
	SLIDE, ## stays open, the slide is drawn back and let go
	TOGGLE, ## the same with a knee joint
	OP_ROD, ## the same with a handle on the right
	HANDLE, ## stays closed, a handle on the right is drawn back and let go
	FINGER, ## the bolt is drawn back by a finger in its port
	KNOB, ## a knob at the back is drawn and pushed home
	BOLT, ## turned up, back, forward, down
	PUMP, ## rounds go in from below; the pump
	LEVER, ## rounds go in at the right side; the lever
	CYLINDER, ## swings out to the left
	BREAK, ## the barrels tip down
}
const ACTION: String = "action"
const MAGAZINE: String = "magazine"
const HOLD: String = "hold"
const PARTS: String = "parts"
const KNOB: String = "knob"
const ROUNDS_APART: String = "rounds_apart"
## The rail for sights is not on the slide but on the barrel, which stands still.
const TOP_STAYS: String = "top_stays"
## Open after the last round, until the reload is over.
const STAYS_OPEN: Array[Action] = [Action.CATCH, Action.SLIDE, Action.TOGGLE, Action.OP_ROD]
## Opened by a hand after every shot but the last.
const BY_HAND: Array[Action] = [Action.BOLT, Action.PUMP, Action.LEVER]
## Keeps the empty cases until it is loaded.
const KEEPS_CASES: Array[Action] = [Action.CYLINDER, Action.BREAK]
## A magazine with half as many rounds again is this much longer.
const LONG_MAGAZINE: float = 1.5
## Of the time one shot takes the gun by itself, how much it opens.
const OPENING_SHARE: float = 0.4
## How a case leaves the gun, m/s in its space (the others: DOWN_THE_SIDE).
const DOWN_THE_SIDE: Vector3 = Vector3(1.9, 1.3, 0.4)
const CASE_WAYS: Dictionary[Action, Vector3] = {
	Action.HANDLE: Vector3(2.6, 1.0, -1.2),
	Action.TOGGLE: Vector3(0.4, 2.2, 0.6),
	Action.BOLT: Vector3(1.0, 0.8, 0.3),
	Action.PUMP: Vector3(1.2, 0.5, 0.3),
	Action.LEVER: Vector3(0.6, 1.4, 0.4),
	Action.CYLINDER: Vector3(0.0, 0.0, 0.6),
	Action.BREAK: Vector3(0.0, 0.5, 1.2),
}

const CATCH_BACK_M: float = 0.055
const SLIDE_BACK_M: float = 0.032
const BOLT_BACK_M: float = 0.085
const FINGER_BACK_M: float = 0.06
const KNOB_BACK_M: float = 0.05
const BOLT_AXIS: Vector3 = Vector3(0.0005, 0.0625, 0.0)
const BOLT_TURN_RAD: float = 1.05
const LEVER_AXIS: Vector3 = Vector3(0.0, 0.004, -0.070)
const LEVER_TURN_RAD: float = 0.95
const CRANE_AXIS: Vector3 = Vector3(-0.010, 0.012, 0.0)
const CRANE_TURN_RAD: float = 1.75
const BREAK_TURN_RAD: float = 0.8
## The knee of the toggle: its rear joint, the joint between, their lengths.
const TOGGLE_REAR: Vector3 = Vector3(0.0, 0.0385, 0.0345)
const TOGGLE_REAR_M: float = 0.0285
const TOGGLE_FRONT_M: float = 0.044
const TOGGLE_TURN_RAD: float = 1.15

## In the space of the gun (grip at the origin, muzzle -Z, up +Y). MAGAZINE and
## every one of PARTS: boxes; a loose piece that is inside one as a whole belongs
## to it. HOLD: the middle of the hand on the magazine. KNOB: the middle of what a
## hand takes to open the gun (for BREAK the hinge). Measured from the models.
const GUNS: Dictionary[String, Dictionary] = {
	"gun_ars_short": {ACTION: Action.CATCH, MAGAZINE: [AABB(Vector3(-0.0131, -0.1527, -0.1960), Vector3(0.0244, 0.2115, 0.1006))], HOLD: Vector3(0.000, -0.100, -0.150), PARTS: [[AABB(Vector3(-0.0082, 0.0662, -0.1676), Vector3(0.0218, 0.0214, 0.0839))]], KNOB: Vector3(-0.016, 0.054, -0.089)},
	"gun_bp3_bullpup": {ACTION: Action.CATCH, MAGAZINE: [AABB(Vector3(-0.0113, -0.1343, 0.0693), Vector3(0.0226, 0.1806, 0.0750)), AABB(Vector3(-0.0129, -0.1423, 0.0656), Vector3(0.0258, 0.0098, 0.0666)), AABB(Vector3(-0.0047, 0.0437, 0.0797), Vector3(0.0093, 0.0098, 0.0586))], HOLD: Vector3(0.000, -0.092, 0.107), KNOB: Vector3(0.000, -0.012, 0.190)},
	"gun_c10_classic": {ACTION: Action.BOLT, PARTS: [[AABB(Vector3(-0.0086, 0.0168, -0.1799), Vector3(0.0431, 0.0559, 0.1577))]], KNOB: Vector3(0.027, 0.028, -0.063)},
	"gun_c45_smg": {ACTION: Action.FINGER, MAGAZINE: [AABB(Vector3(-0.0106, -0.1916, -0.2392), Vector3(0.0214, 0.2629, 0.0394))], HOLD: Vector3(0.000, -0.141, -0.219), PARTS: [[AABB(Vector3(-0.0201, 0.0499, -0.2322), Vector3(0.0371, 0.0372, 0.1671))]], KNOB: Vector3(-0.002, 0.069, -0.149)},
	"gun_cr7_carbine": {ACTION: Action.CATCH, MAGAZINE: [AABB(Vector3(-0.0118, -0.1378, -0.1768), Vector3(0.0221, 0.1909, 0.0908))], HOLD: Vector3(0.000, -0.085, -0.128), PARTS: [[AABB(Vector3(-0.0075, 0.0597, -0.1512), Vector3(0.0198, 0.0193, 0.0758))]], KNOB: Vector3(-0.015, 0.048, -0.080)},
	"gun_db_coach": {ACTION: Action.BREAK, PARTS: [[AABB(Vector3(-0.0225, 0.0085, -0.6755), Vector3(0.0450, 0.0614, 0.5359))]], KNOB: Vector3(-0.000, 0.024, -0.129), ROUNDS_APART: Vector3(0.011, 0.0, 0.0)},
	"gun_db_over_under": {ACTION: Action.BREAK, PARTS: [[AABB(Vector3(-0.0189, 0.0116, -0.7554), Vector3(0.0378, 0.0684, 0.6058))]], KNOB: Vector3(-0.000, 0.022, -0.139), ROUNDS_APART: Vector3(0.0, 0.0115, 0.0)},
	"gun_db_sawn_off": {ACTION: Action.BREAK, PARTS: [[AABB(Vector3(-0.0225, 0.0175, -0.3505), Vector3(0.0450, 0.0457, 0.2159))]], KNOB: Vector3(-0.000, 0.024, -0.124), ROUNDS_APART: Vector3(0.011, 0.0, 0.0)},
	"gun_db_side_by_side": {ACTION: Action.BREAK, PARTS: [[AABB(Vector3(-0.0225, 0.0156, -0.7455), Vector3(0.0450, 0.0541, 0.6059))]], KNOB: Vector3(-0.000, 0.024, -0.129), ROUNDS_APART: Vector3(0.011, 0.0, 0.0)},
	"gun_dr_semi_sniper": {ACTION: Action.HANDLE, MAGAZINE: [AABB(Vector3(-0.0119, -0.0793, -0.2526), Vector3(0.0237, 0.1053, 0.1368))], HOLD: Vector3(0.000, -0.045, -0.193), PARTS: [[AABB(Vector3(-0.0146, 0.0545, -0.2076), Vector3(0.0399, 0.0189, 0.0828))]], KNOB: Vector3(0.019, 0.058, -0.204)},
	"gun_ds9_target": {ACTION: Action.TOGGLE, MAGAZINE: [AABB(Vector3(-0.0065, -0.0918, -0.0273), Vector3(0.0130, 0.1070, 0.0624))], HOLD: Vector3(0.000, -0.075, 0.022), PARTS: [[AABB(Vector3(-0.0115, 0.0302, -0.0045), Vector3(0.0252, 0.0197, 0.0407))], [AABB(Vector3(-0.0096, 0.0376, -0.0436), Vector3(0.0192, 0.0106, 0.0597))], [AABB(Vector3(-0.0060, 0.0332, -0.0714), Vector3(0.0140, 0.0115, 0.0513))]]},
	"gun_h30_semi": {ACTION: Action.OP_ROD, MAGAZINE: [AABB(Vector3(-0.0065, -0.0373, -0.1820), Vector3(0.0148, 0.0691, 0.0705))], HOLD: Vector3(0.000, -0.017, -0.147), PARTS: [[AABB(Vector3(-0.0085, 0.0166, -0.1784), Vector3(0.0427, 0.0555, 0.1564))]], KNOB: Vector3(0.027, 0.028, -0.062)},
	"gun_h7_bolt": {ACTION: Action.BOLT, PARTS: [[AABB(Vector3(-0.0085, 0.0166, -0.1777), Vector3(0.0426, 0.0552, 0.1557))]], KNOB: Vector3(0.027, 0.028, -0.062)},
	"gun_hm_mountain": {ACTION: Action.BOLT, PARTS: [[AABB(Vector3(-0.0084, 0.0164, -0.1759), Vector3(0.0421, 0.0547, 0.1542))]], KNOB: Vector3(0.027, 0.027, -0.061)},
	"gun_hx45_heavy": {ACTION: Action.SLIDE, MAGAZINE: [AABB(Vector3(-0.0075, -0.0923, -0.0375), Vector3(0.0150, 0.1090, 0.0641)), AABB(Vector3(-0.0121, -0.0983, -0.0142), Vector3(0.0242, 0.0066, 0.0482))], HOLD: Vector3(0.000, -0.075, 0.004), PARTS: [[AABB(Vector3(-0.0149, 0.0137, -0.1178), Vector3(0.0298, 0.0382, 0.1651)), AABB(Vector3(-0.0099, 0.0497, 0.0222), Vector3(0.0198, 0.0102, 0.0153)), AABB(Vector3(0.0137, 0.0228, 0.0073), Vector3(0.0032, 0.0082, 0.0273)), AABB(Vector3(-0.0169, 0.0228, 0.0073), Vector3(0.0032, 0.0082, 0.0273)), AABB(Vector3(0.0039, 0.0559, 0.0373), Vector3(0.0026, 0.0026, 0.0006)), AABB(Vector3(-0.0065, 0.0559, 0.0373), Vector3(0.0026, 0.0026, 0.0006))]], TOP_STAYS: true},
	"gun_k17_service": {ACTION: Action.SLIDE, MAGAZINE: [AABB(Vector3(-0.0148, -0.0881, -0.0401), Vector3(0.0296, 0.1102, 0.0762))], HOLD: Vector3(0.000, -0.078, 0.000), PARTS: [[AABB(Vector3(-0.0135, 0.0175, -0.1534), Vector3(0.0270, 0.0367, 0.1873))]]},
	"gun_k45_military": {ACTION: Action.SLIDE, MAGAZINE: [AABB(Vector3(-0.0072, -0.0889, -0.0414), Vector3(0.0144, 0.1072, 0.0659)), AABB(Vector3(-0.0088, -0.0953, -0.0116), Vector3(0.0176, 0.0076, 0.0397))], HOLD: Vector3(0.000, -0.079, 0.004), PARTS: [[AABB(Vector3(-0.0120, 0.0084, -0.1499), Vector3(0.0240, 0.0365, 0.1872)), AABB(Vector3(-0.0098, 0.0237, -0.1516), Vector3(0.0195, 0.0195, 0.0109)), AABB(Vector3(-0.0077, 0.0098, -0.1515), Vector3(0.0154, 0.0154, 0.0118)), AABB(Vector3(-0.0097, 0.0433, 0.0145), Vector3(0.0194, 0.0084, 0.0168)), AABB(Vector3(-0.0020, 0.0427, -0.1471), Vector3(0.0041, 0.0083, 0.0104)), AABB(Vector3(-0.0049, 0.0289, 0.0352), Vector3(0.0098, 0.0120, 0.0028)), AABB(Vector3(-0.0045, 0.0207, -0.1513), Vector3(0.0090, 0.0054, 0.0022)), AABB(Vector3(-0.0018, 0.0334, 0.0367), Vector3(0.0037, 0.0037, 0.0017)), AABB(Vector3(-0.0014, 0.0474, -0.1369), Vector3(0.0028, 0.0028, 0.0006)), AABB(Vector3(0.0039, 0.0479, 0.0311), Vector3(0.0026, 0.0026, 0.0006)), AABB(Vector3(-0.0065, 0.0479, 0.0311), Vector3(0.0026, 0.0026, 0.0006))]]},
	"gun_kr5_rifle": {ACTION: Action.HANDLE, MAGAZINE: [AABB(Vector3(-0.0111, -0.1468, -0.2495), Vector3(0.0221, 0.1740, 0.1351))], HOLD: Vector3(0.000, -0.091, -0.199), PARTS: [[AABB(Vector3(-0.0144, 0.0538, -0.2050), Vector3(0.0394, 0.0187, 0.0817))]], KNOB: Vector3(0.019, 0.057, -0.202)},
	"gun_kr62_rifle": {ACTION: Action.HANDLE, MAGAZINE: [AABB(Vector3(-0.0124, -0.1659, -0.2724), Vector3(0.0247, 0.1947, 0.1614))], HOLD: Vector3(0.000, -0.110, -0.212), PARTS: [[AABB(Vector3(-0.0151, 0.0566, -0.2157), Vector3(0.0414, 0.0197, 0.0859))]], KNOB: Vector3(0.020, 0.060, -0.212)},
	"gun_l9_lever": {ACTION: Action.LEVER, PARTS: [[AABB(Vector3(-0.0061, -0.0442, -0.0754), Vector3(0.0122, 0.0531, 0.1470))]], KNOB: Vector3(0.000, -0.030, 0.020)},
	"gun_p9_compact": {ACTION: Action.SLIDE, MAGAZINE: [AABB(Vector3(-0.0088, -0.0932, -0.0304), Vector3(0.0187, 0.1073, 0.0562))], HOLD: Vector3(0.000, -0.077, 0.004), PARTS: [[AABB(Vector3(-0.0150, 0.0158, -0.1457), Vector3(0.0292, 0.0373, 0.1793))]]},
	"gun_q9_machine_pistol": {ACTION: Action.SLIDE, MAGAZINE: [AABB(Vector3(-0.0102, -0.2170, -0.0351), Vector3(0.0216, 0.1677, 0.0651))], HOLD: Vector3(0.000, -0.167, -0.003), PARTS: [[AABB(Vector3(-0.0163, 0.0173, -0.1752), Vector3(0.0318, 0.0384, 0.2118))]]},
	"gun_r6_service": {ACTION: Action.CYLINDER, PARTS: [[AABB(Vector3(-0.0200, 0.0160, -0.0649), Vector3(0.0400, 0.0400, 0.0470))]]},
	"gun_r6_snub": {ACTION: Action.CYLINDER, PARTS: [[AABB(Vector3(-0.0190, 0.0171, -0.0649), Vector3(0.0380, 0.0378, 0.0470))]]},
	"gun_r8_longbarrel": {ACTION: Action.CYLINDER, PARTS: [[AABB(Vector3(-0.0222, 0.0138, -0.0627), Vector3(0.0445, 0.0445, 0.0445))], [AABB(Vector3(-0.0043, 0.0316, -0.1061), Vector3(0.0086, 0.0088, 0.0434))], [AABB(Vector3(-0.0092, 0.0080, -0.0731), Vector3(0.0178, 0.0367, 0.0086))]]},
	"gun_rx_hunter": {ACTION: Action.CYLINDER, PARTS: [[AABB(Vector3(-0.0226, 0.0134, -0.0627), Vector3(0.0453, 0.0453, 0.0445))], [AABB(Vector3(-0.0043, 0.0316, -0.1061), Vector3(0.0086, 0.0088, 0.0434))], [AABB(Vector3(-0.0092, 0.0080, -0.0731), Vector3(0.0178, 0.0367, 0.0086))]]},
	"gun_s24_marksman": {ACTION: Action.CATCH, MAGAZINE: [AABB(Vector3(-0.0113, -0.0823, -0.1684), Vector3(0.0211, 0.1312, 0.0865))], HOLD: Vector3(0.000, -0.055, -0.127), PARTS: [[AABB(Vector3(-0.0071, 0.0568, -0.1441), Vector3(0.0189, 0.0185, 0.0723))]], KNOB: Vector3(-0.014, 0.046, -0.076)},
	"gun_s308_precision": {ACTION: Action.BOLT, MAGAZINE: [AABB(Vector3(-0.0065, -0.0485, -0.1822), Vector3(0.0148, 0.0812, 0.0706))], HOLD: Vector3(0.000, -0.028, -0.147), PARTS: [[AABB(Vector3(-0.0085, 0.0166, -0.1785), Vector3(0.0427, 0.0556, 0.1564))]], KNOB: Vector3(0.027, 0.028, -0.062)},
	"gun_sg5_field": {ACTION: Action.PUMP, PARTS: [[AABB(Vector3(-0.0242, -0.0011, -0.5079), Vector3(0.0482, 0.0524, 0.1553))]]},
	"gun_sg6_pump": {ACTION: Action.PUMP, PARTS: [[AABB(Vector3(-0.0242, -0.0011, -0.5087), Vector3(0.0482, 0.0525, 0.1556))]]},
	"gun_sgs_short": {ACTION: Action.PUMP, PARTS: [[AABB(Vector3(-0.0263, -0.0011, -0.5325), Vector3(0.0524, 0.0570, 0.1692))]]},
	"gun_sgt_tactical": {ACTION: Action.PUMP, PARTS: [[AABB(Vector3(-0.0236, -0.0010, -0.4959), Vector3(0.0471, 0.0511, 0.1517))]]},
	"gun_t9_tactical": {ACTION: Action.KNOB, MAGAZINE: [AABB(Vector3(-0.0125, -0.1400, -0.2135), Vector3(0.0250, 0.1684, 0.0362))], HOLD: Vector3(0.000, -0.090, -0.195), PARTS: [[AABB(Vector3(-0.0044, 0.0380, 0.0204), Vector3(0.0458, 0.0104, 0.0100))]], KNOB: Vector3(0.036, 0.043, 0.025)},
	"gun_tl_longshot": {ACTION: Action.BOLT, PARTS: [[AABB(Vector3(-0.0083, 0.0163, -0.1749), Vector3(0.0418, 0.0544, 0.1533))]], KNOB: Vector3(0.027, 0.027, -0.061)},
	"gun_v9_compact": {ACTION: Action.FINGER, MAGAZINE: [AABB(Vector3(-0.0098, -0.1260, -0.2198), Vector3(0.0197, 0.1815, 0.0363))], HOLD: Vector3(0.000, -0.076, -0.202), PARTS: [[AABB(Vector3(-0.0185, 0.0459, -0.2134), Vector3(0.0342, 0.0342, 0.1536))]], KNOB: Vector3(-0.001, 0.063, -0.137)},
}

## By the path of the whole mesh: another set of models has other guns.
static var _cut: Dictionary[String, Array] = {}


static func knows(firearm_id: String) -> bool:
	return GUNS.has(firearm_id)


static func action_of(firearm_id: String) -> Action:
	return GUNS[firearm_id][ACTION]


static func mesh_of(model: Node3D) -> MeshInstance3D:
	if model is MeshInstance3D:
		return model as MeshInstance3D
	var found: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	return null if found.is_empty() else found[0] as MeshInstance3D


## [what stays, the magazine (null: none), every moving part]; [] when nothing is
## known about this gun or its model is all one piece. Made once for every gun.
static func cut(firearm_id: String, whole: Mesh) -> Array[Mesh]:
	var result: Array[Mesh] = []
	if not GUNS.has(firearm_id) or whole == null or whole.get_surface_count() != 1:
		return result
	if not _cut.has(whole.resource_path):
		_cut[whole.resource_path] = _pieces(GUNS[firearm_id], whole)
	result.assign(_cut[whole.resource_path])
	return result


static func _pieces(gun: Dictionary, whole: Mesh) -> Array:
	var arrays: Array = whole.surface_get_arrays(0)
	var groups: Array[Array] = []
	if gun.has(MAGAZINE):
		groups.append(gun[MAGAZINE])
	groups.append_array(gun.get(PARTS, []))
	var boxes: Array[AABB] = []
	var group_of: PackedInt32Array = []
	for group: int in groups.size():
		for box: AABB in groups[group]:
			boxes.append(box)
			group_of.append(group)
	var rows: Array[PackedInt32Array] = _sorted_triangles(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX], boxes)
	var taken: Array[PackedInt32Array] = []
	taken.resize(groups.size())
	for box: int in boxes.size():
		taken[group_of[box]].append_array(rows[box + 1])
	var pieces: Array = [_mesh(_with(arrays, rows[0]), whole)]
	if not gun.has(MAGAZINE):
		pieces.append(null)
	for indices: PackedInt32Array in taken:
		if indices.is_empty() or rows[0].is_empty():
			return []
		pieces.append(_mesh(_compact(arrays, indices), whole))
	return pieces


## The indices of [the rest, the pieces inside the first box, the second, ...]. A
## piece ends where no other triangle has a corner at the same place.
static func _sorted_triangles(places: PackedVector3Array, indices: PackedInt32Array, boxes: Array[AABB]) -> Array[PackedInt32Array]:
	var rest: PackedInt32Array = []
	var maybe: Array[PackedInt32Array] = []
	var near: AABB = boxes[0]
	for box: AABB in boxes:
		maybe.append(PackedInt32Array())
		near = near.merge(box)
	var outside: Dictionary[Vector3, bool] = {}
	for at: int in range(0, indices.size(), 3):
		var a: Vector3 = places[indices[at]]
		var b: Vector3 = places[indices[at + 1]]
		var c: Vector3 = places[indices[at + 2]]
		var home: int = -1
		if near.has_point(a) or near.has_point(b) or near.has_point(c):
			for box: int in boxes.size():
				if boxes[box].has_point(a) and boxes[box].has_point(b) and boxes[box].has_point(c):
					home = box
					break
			if home < 0:
				outside[a] = true
				outside[b] = true
				outside[c] = true
		if home < 0:
			rest.append(indices[at])
			rest.append(indices[at + 1])
			rest.append(indices[at + 2])
		else:
			maybe[home].append_array(indices.slice(at, at + 3))
	# What hangs on something outside is outside too, until nothing changes.
	for box: int in boxes.size():
		var before: int = -1
		while before != maybe[box].size():
			before = maybe[box].size()
			var kept: PackedInt32Array = []
			for at: int in range(0, before, 3):
				var corners: PackedInt32Array = maybe[box].slice(at, at + 3)
				if outside.has(places[corners[0]]) or outside.has(places[corners[1]]) or outside.has(places[corners[2]]):
					rest.append_array(corners)
					for corner: int in corners:
						outside[places[corner]] = true
				else:
					kept.append_array(corners)
			maybe[box] = kept
	maybe.push_front(rest)
	return maybe


## Where moving part number `part` is (from where it is in the closed gun).
## `amount`: 0 closed, 1 open; a turning bolt is up at 1 and back at 2.
static func moved(firearm_id: String, part: int, amount: float) -> Transform3D:
	match action_of(firearm_id):
		Action.CATCH:
			return _back(CATCH_BACK_M * amount)
		Action.SLIDE:
			return _back(SLIDE_BACK_M * amount)
		Action.TOGGLE:
			return _toggle(part, amount)
		Action.OP_ROD, Action.HANDLE, Action.PUMP:
			return _back(BOLT_BACK_M * amount)
		Action.FINGER:
			return _back(FINGER_BACK_M * amount)
		Action.KNOB:
			return _back(KNOB_BACK_M * amount)
		Action.BOLT:
			return _back(BOLT_BACK_M * maxf(amount - 1.0, 0.0)) * _about(BOLT_AXIS, Vector3.BACK, BOLT_TURN_RAD * minf(amount, 1.0))
		Action.LEVER:
			return _about(LEVER_AXIS, Vector3.RIGHT, LEVER_TURN_RAD * amount)
		Action.CYLINDER:
			return _about(CRANE_AXIS, Vector3.BACK, CRANE_TURN_RAD * amount)
	return _about(GUNS[firearm_id][KNOB], Vector3.RIGHT, -BREAK_TURN_RAD * amount)


## The moving part that what sits in `slot` at `at` (gun space) goes with, -1: it
## stays with the gun.
static func carrier_of(firearm_id: String, slot: String, at: Vector3) -> int:
	match action_of(firearm_id):
		Action.PUMP:
			return 0 if slot == "under" else -1
		Action.SLIDE:
			return 0 if slot == "top" and not GUNS[firearm_id].has(TOP_STAYS) else -1
		Action.BREAK:
			return 0 if at.z < (GUNS[firearm_id][KNOB] as Vector3).z else -1
	return -1


## What makes the loose `magazine` a longer one: down along its own slant, its
## mouth stays where the rounds go in.
static func lengthened(magazine: Mesh) -> Transform3D:
	var box: AABB = magazine.get_aabb()
	# The sums of z and the numbers of the corners in the upper and the lower third.
	var upper: Vector2 = Vector2.ZERO
	var lower: Vector2 = Vector2.ZERO
	for corner: Vector3 in magazine.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
		var height: float = (corner.y - box.position.y) / box.size.y
		if height > 2.0 / 3.0:
			upper += Vector2(corner.z, 1.0)
		elif height < 1.0 / 3.0:
			lower += Vector2(corner.z, 1.0)
	var slant: float = (upper.x / maxf(upper.y, 1.0) - lower.x / maxf(lower.y, 1.0)) / (box.size.y * 2.0 / 3.0)
	return _about_top(Basis(Vector3.RIGHT, Vector3(0.0, LONG_MAGAZINE, slant * (LONG_MAGAZINE - 1.0)), Vector3.BACK), box.end.y)


## How far the gun is open while it is aimed: 0 or 1. The bolt of an open-bolt gun
## waits behind until there is nothing left to fire.
static func at_rest(firearm_id: String, emptied: bool) -> float:
	if action_of(firearm_id) == Action.FINGER:
		return 0.0 if emptied else 1.0
	return 1.0 if emptied and STAYS_OPEN.has(action_of(firearm_id)) else 0.0


## How far a gun that works by itself is open at `share` (0 .. 1) of its shot. The
## handle of the KNOB guns does not move with the bolt.
static func worked_by_the_shot(firearm_id: String, share: float, emptied: bool) -> float:
	var action: Action = action_of(firearm_id)
	if action == Action.KNOB or KEEPS_CASES.has(action) or BY_HAND.has(action):
		return at_rest(firearm_id, emptied)
	if share < OPENING_SHARE:
		return share / OPENING_SHARE
	return lerpf(1.0, at_rest(firearm_id, emptied), minf((share - OPENING_SHARE) / (1.0 - OPENING_SHARE), 1.0))


## The cylinder on its way to the next of its `chambers`.
static func turned_cylinder(firearm_id: String, share: float, chambers: int) -> Transform3D:
	var middle: Vector3 = (GUNS[firearm_id][PARTS][0][0] as AABB).get_center()
	return _about(middle, Vector3.BACK, TAU / float(chambers) * (minf(share, 1.0) - 1.0))


## Where the cases come out, in the space of the gun.
static func port(firearm_id: String) -> Vector3:
	var gun: Dictionary = GUNS[firearm_id]
	var parts: Array = gun.get(PARTS, [])
	var box: AABB = parts[0][0] if not parts.is_empty() else AABB(Vector3(-0.015, 0.03, 0.0), Vector3(0.03, 0.02, 0.0))
	var at: Vector3 = Vector3(box.end.x, box.get_center().y, box.get_center().z)
	match action_of(firearm_id):
		Action.CYLINDER:
			return Vector3(0.0, box.get_center().y, box.end.z)
		Action.BREAK:
			return (gun[KNOB] as Vector3) + Vector3(0.0, 0.03, 0.03)
		Action.PUMP:
			return Vector3(0.02, 0.045, -0.15)
		Action.LEVER:
			return Vector3(0.01, 0.06, -0.10)
		Action.SLIDE, Action.TOGGLE:
			return Vector3(0.012, box.end.y, -0.05)
	if gun.has(MAGAZINE):
		at.z = (gun[HOLD] as Vector3).z
	return at


static func case_way(firearm_id: String) -> Vector3:
	return CASE_WAYS.get(action_of(firearm_id), DOWN_THE_SIDE)


static func _back(way_m: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3.BACK * way_m)


static func _about_top(turned: Basis, top_y: float) -> Transform3D:
	return Transform3D(turned, Vector3.UP * top_y - turned * (Vector3.UP * top_y))


static func _about(joint: Vector3, axis: Vector3, angle: float) -> Transform3D:
	var turn: Basis = Basis(axis, angle)
	return Transform3D(turn, joint - turn * joint)


## 0: the rear link with the knobs, 1: the front link, 2: the bolt before it.
static func _toggle(part: int, amount: float) -> Transform3D:
	var rear: Transform3D = _about(TOGGLE_REAR, Vector3.RIGHT, TOGGLE_TURN_RAD * amount)
	if part == 0:
		return rear
	var closed_knee: Vector3 = TOGGLE_REAR + Vector3.FORWARD * TOGGLE_REAR_M
	var knee: Vector3 = rear * closed_knee
	var down: float = asin((knee.y - TOGGLE_REAR.y) / TOGGLE_FRONT_M)
	if part == 1:
		var turn: Basis = Basis(Vector3.RIGHT, -down)
		return Transform3D(turn, knee - turn * closed_knee)
	return _back(knee.z - closed_knee.z + TOGGLE_FRONT_M * (1.0 - cos(down)))


static func _with(arrays: Array, indices: PackedInt32Array) -> Array:
	var result: Array = arrays.duplicate()
	result[Mesh.ARRAY_INDEX] = indices
	return result


## Only the corners that `indices` uses, so that the box of the mesh is right.
static func _compact(arrays: Array, indices: PackedInt32Array) -> Array:
	var number: Dictionary[int, int] = {}
	var renamed: PackedInt32Array = []
	for index: int in indices:
		if not number.has(index):
			number[index] = number.size()
		renamed.append(number[index])
	var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var result: Array = []
	result.resize(Mesh.ARRAY_MAX)
	for channel: int in Mesh.ARRAY_MAX:
		if arrays[channel] == null or channel == Mesh.ARRAY_INDEX:
			continue
		var each: int = arrays[channel].size() / count
		var picked: Variant = arrays[channel].slice(0, 0)
		for index: int in number:
			picked.append_array(arrays[channel].slice(index * each, (index + 1) * each))
		result[channel] = picked
	result[Mesh.ARRAY_INDEX] = renamed
	return result


static func _mesh(arrays: Array, whole: Mesh) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, whole.surface_get_material(0))
	return mesh
