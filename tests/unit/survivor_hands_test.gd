extends TestCase
## The hands and gloves of the detailed survivors close with the finger bones.
## Measured on skinned vertices of the real imports, morphs at rest.

const VIEW = preload("res://tests/capture_survivor_parts.gd")
const SIDES: PackedStringArray = ["Left", "Right"]
const FINGERS: PackedStringArray = ["Index", "Middle", "Ring", "Pinky"]
## A joint moves skin when this many vertices follow it by half or more.
const MIN_FOLLOWERS: int = 3
## Distance from fingertip to palm, against the rest pose: 0.30..0.76 on a
## closed hand, 0.91..0.95 on a relaxed one, 1.00 on a rigid one.
const CLOSED_RATIO: float = 0.85
## Across the handle, metres: a fingertip that goes round it is 0.036..0.061 in
## front of its knuckle (0 on an open hand) and 0.013..0.046 from its axis.
const WRAP_M: float = 0.03
const HANDLE_REACH_M: float = 0.05
## Farthest skin from the wrist: 0.20 on the hand, 0.21 on the work glove.
const HAND_REACH_M: float = 0.25
## Rest skin farther than this from every finger axis is not a fingertip.
const FINGER_RADIUS_M: float = 0.02
## Palm to gun, against the plain body: up to 0.122 before the gun followed.
const GUN_M: float = 0.006
## Skin in the weapon: 0.004..0.022 before the grips were fitted.
const SINK_M: float = 0.006
## The palm touches the handle.
const FLOAT_M: float = 0.003
const SLICE_M: float = 0.005
## The middle of the pan in its model: the handle points to +Z.
const PAN_MIDDLE: Vector3 = Vector3(0.0, 0.02, -0.10)
## The pot in its model: the middle of the rod of its right ear (it runs along z),
## the half thickness and the straight half length of it, the body round y.
const EAR: Vector2 = Vector2(0.1245, 0.1005)
const EAR_THICK_M: float = 0.006
const EAR_LONG_M: float = 0.027
const POT_RADIUS_M: float = 0.0895
const POT_HIGH_M: float = 0.15
## Slices from the end of the handle to above the hand on a shovel.
const HAND_SLICES: int = 80
## No weapon in the hand, one that is held by its body instead of a handle, and
## one that is held by an ear (test_the_pot_is_held_by_its_ear).
const NOT_GRIPPED: PackedStringArray = ["unarmed", "melee_chainsaw", "cooking_pot"]
## Weapons whose head sticks out to one side: that side is the one that hits.
const ONE_SIDED: PackedStringArray = ["dev_melee_pipe", "melee_crowbar", "melee_fire_axe", "melee_hatchet", "melee_kitchen_knife", "melee_sickle"]
## The sliders that reach the hand, one by one, together, and the plain body
## again. All together move the hand by 0.098.
const BODIES: Array[Dictionary] = [{}, {"arms": 1.0}, {"arms": -1.0}, {"shoulders": 1.0}, {"frame": -1.0}, {"muscle": 1.0},
	{"arms": 1.0, "shoulders": 1.0, "frame": 1.0, "muscle": 1.0}, {"arms": -1.0, "shoulders": -1.0, "frame": -1.0}, {}]
## The model's own muscle and shoulder sliders bend the fingers by 0.007 and the
## wrist and thumb base, which are not measured, by 0.018.
const SHAPE_M: float = 0.01

var _outline_cache: Dictionary[String, Dictionary] = {}
var _owner_cache: Dictionary[Mesh, PackedStringArray] = {}
var _shape_cache: Dictionary[Mesh, Array] = {}


func test_bare_hands_follow_every_finger_joint() -> void:
	_check_joints("hands", 3)


func test_work_gloves_follow_every_finger_joint() -> void:
	_check_joints("gloves_work", 3)


func test_half_gloves_follow_the_first_finger_joints() -> void:
	_check_joints("gloves_half", 1)


func test_bare_hands_close() -> void:
	_check_closing("hands")


func test_work_gloves_close() -> void:
	_check_closing("gloves_work")


func test_bare_hands_hold_every_weapon() -> void:
	_check_hold("none", ["hands"])


func test_work_gloves_hold_every_weapon() -> void:
	_check_hold("work", ["gloves_work"])


func test_half_gloves_hold_every_weapon() -> void:
	_check_hold("half", ["hands", "gloves_half"])


## The models look along +X (the edge, the claw, the hook), and that side leads
## when the swing hits. Cooking tools have their own tests below.
func test_the_edge_of_every_weapon_leads() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	var contact := (load(CombatFeelSettings.DEFAULT_PATH) as CombatFeelSettings).swing_contact_sec
	for sex: String in VIEW.SEXES:
		var actor := _spawn(sex).actor
		for weapon: String in MeleeWeaponCatalog.load_directory().weapon_ids():
			if weapon == "unarmed" or StyleAActor.HELD_POSES.has(weapon):
				continue
			var places: Array[Transform3D] = []
			for sec: float in [contact - 0.03, contact]:
				actor.play_attack(StyleAActor.SWING, 0.0, weapon)
				actor.seek_swing_contact(sec)
				places.append(_model_place(actor))
			var box := (actor._weapon.get_child(0) as MeshInstance3D).get_aabb()
			var head := Vector3(0.0, box.end.y * 0.85, 0.0)
			var way := places[1].basis.inverse() * (places[1] * head - places[0] * head)
			way.y = 0.0
			assert_true(way.normalized().x > 0.9, "%s %s moves along its front by %.2f" % [sex, weapon, way.normalized().x])
			if weapon in ONE_SIDED:
				assert_true(box.end.x > -1.2 * box.position.x, "the front of the model of %s is +X" % weapon)
		actor.free()


## The pan is made to stand on the ground. In the swing its flat bottom leads.
func test_the_frying_pan_hits_with_its_bottom() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	var parts := _spawn("male")
	var actor := parts.actor
	var contact := (load(CombatFeelSettings.DEFAULT_PATH) as CombatFeelSettings).swing_contact_sec
	var pans: Array[Transform3D] = []
	for sec: float in [contact - 0.03, contact]:
		actor.play_attack(StyleAActor.SWING, 0.0, "frying_pan")
		actor.seek_swing_contact(sec)
		pans.append(_model_place(actor))
	var way := (pans[1] * PAN_MIDDLE - pans[0] * PAN_MIDDLE).normalized()
	var bottom := -pans[1].basis.y.normalized()
	assert_true(way.dot(bottom) > 0.7, "the pan moves along its bottom by %.2f" % way.dot(bottom))
	actor.free()


## The palm is at the rod of the ear, no finger is in the rod or in the body
## behind it, and the lid is on top when the pot hits.
func test_the_pot_is_held_by_its_ear() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		var actor := parts.actor
		var rig := actor._skeleton
		for gloves: Array in [["none", "hands"], ["work", "gloves_work"], ["half", "gloves_half"]]:
			parts.set_look({"outer": "none", "top": "tee", "gloves": gloves[0]})
			_swing_contact(parts, "cooking_pot")
			var pot := _model_place(actor)
			var part := _part(parts, gloves[1])
			var owners := _owners(part, rig)
			var skin := _skinned(part, rig)
			var body := -INF
			var rod := INF
			var palm := INF
			for vertex: int in skin.size():
				if not owners[vertex].begins_with("mixamorig_RightHand"):
					continue
				var at := pot.affine_inverse() * skin[vertex]
				if at.y > 0.0 and at.y < POT_HIGH_M:
					body = maxf(body, POT_RADIUS_M - Vector2(at.x, at.z).length())
				if absf(at.z) < EAR_LONG_M:
					var far := Vector2(at.x, at.y).distance_to(EAR) - EAR_THICK_M
					rod = minf(rod, far)
					if owners[vertex] == "mixamorig_RightHand":
						palm = minf(palm, far)
			var what := "%s gloves %s" % [sex, gloves[0]]
			assert_true(body < SINK_M, "%s: %.1f mm in the body of the pot" % [what, body * 1000.0])
			assert_true(rod > -SINK_M and palm < FLOAT_M, "%s: %.1f mm from the ear, palm %.1f mm" % [what, rod * 1000.0, palm * 1000.0])
			var up := (rig.global_transform.basis * pot.basis.y).normalized().y
			assert_true(up > 0.8, "%s: the lid points up by %.2f" % [what, up])
		actor.free()


## The opened fingers belong to the weapon: they do not open more with every
## frame, and the hand is as before in the clip after the swing.
func test_the_hand_keeps_its_grip_and_lets_go() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	var parts := _spawn("male")
	var rig := parts.actor._skeleton
	_pose(parts, &"idle", 0.5)
	var idle := _right_fingers(rig)
	_swing_contact(parts, "unarmed")
	var fist := _right_fingers(rig)
	_swing_contact(parts, "melee_fire_axe")
	var grip := _right_fingers(rig)
	assert_true(_largest_turn(fist, grip) > 0.2, "the axe opens the fist by %.2f rad" % _largest_turn(fist, grip))
	parts.actor.set_combat_hitstop(true)
	for i: int in 3:
		await tree.process_frame
	assert_true(_largest_turn(grip, _right_fingers(rig)) < 0.01, "the grip moves %.3f rad in a hitstop" % _largest_turn(grip, _right_fingers(rig)))
	parts.actor.set_combat_hitstop(false)
	_swing_contact(parts, "unarmed")
	assert_true(_largest_turn(fist, _right_fingers(rig)) < 0.01, "a fist after the axe")
	_pose(parts, &"idle", 0.5)
	assert_true(_largest_turn(idle, _right_fingers(rig)) < 0.01, "the idle hand after the axe")
	parts.actor.free()


## The body sliders move the skin of the hand along the arm. Its joints go with
## it, or the fingers bend beside them and the weapon stays behind.
func test_the_fingers_close_alike_on_every_body() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		var rig := parts.actor._skeleton
		for id: String in ["hands", "gloves_work", "gloves_half"]:
			var part := _part(parts, id)
			var owners := _owners(part, rig)
			var plain: Dictionary[String, PackedVector3Array] = {}
			for body: Dictionary in BODIES:
				var look := body.duplicate()
				look["gloves"] = id.trim_prefix("gloves_") if id != "hands" else "none"
				parts.apply(look, false)
				for side: String in SIDES:
					if side == "Right":
						_swing_contact(parts, "unarmed")
					else:
						_pose(parts, &"run", 0.5)
					var hand := "mixamorig_%sHand" % side
					var skin := rig.get_bone_global_pose(rig.find_bone(hand)).affine_inverse() * _skinned(part, rig, true)
					if not plain.has(side):
						plain[side] = skin
					var widest := 0.0
					for v: int in skin.size():
						if owners[v].begins_with(hand) and owners[v] != hand and not owners[v].ends_with("Thumb1"):
							widest = maxf(widest, skin[v].distance_to(plain[side][v]))
					assert_true(widest < SHAPE_M, "%s %s %s, %s: a finger is %.1f mm from that of the plain body" % [sex, id, side, body, widest * 1000.0])
		parts.actor.free()


## A wide body holds its arms further out in the idle clip: the skin moves, the
## bones do not, and the gun hangs on a bone.
func test_a_gun_stays_in_the_hand_on_every_body() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		parts.actor.show_firearm(FirearmCatalog.load_directory().firearm_ids()[0])
		var rig := parts.actor._skeleton
		var part := _part(parts, "hands")
		var palm: Array = Array(range(part.mesh.surface_get_array_len(0))).filter(
				func(v: int) -> bool: return _owners(part, rig)[v] == "mixamorig_RightHand")
		for clip: StringName in [&"idle", &"walk"]:
			var plain := Vector3.INF
			for body: Dictionary in [{}, {"fat": 1.0, "hips": 1.0, "waist": 1.0}, {"arms": 1.0, "fat": 0.5}, {"arms": -1.0}]:
				parts.apply(body, clip == &"idle")
				_pose(parts, clip, 0.5)
				var hand := rig.get_bone_global_pose(rig.find_bone(StyleAActor.RIGHT_HAND_BONE))
				var at := (hand * parts.actor._firearm_pivot.transform).affine_inverse() * _mean(_skinned(part, rig, true), palm)
				if not plain.is_finite():
					plain = at
				assert_true(at.distance_to(plain) < GUN_M, "%s %s %s: the palm is %.1f mm from its place at the gun" % [sex, clip, body, at.distance_to(plain) * 1000.0])
		parts.actor.free()


func test_hands_and_gloves_stay_at_the_wrist_in_ordinary_clips() -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		var rig := parts.actor._skeleton
		for id: String in ["hands", "gloves_work", "gloves_half"]:
			var part := _part(parts, id)
			var rest := _rest(part, rig)
			for clip: StringName in [&"idle", &"walk", &"pickup"]:
				_pose(parts, clip, 0.5)
				var skin := _skinned(part, rig)
				var reach := 0.0
				var finite := true
				for v: int in skin.size():
					finite = finite and skin[v].is_finite()
					reach = maxf(reach, skin[v].distance_to(_joint(rig, "Left" if rest[v].x > 0.0 else "Right")))
				assert_true(finite and reach < HAND_REACH_M, "%s %s %s reach %.3f" % [sex, id, clip, reach])
		parts.actor.free()


func _check_joints(id: String, joints: int) -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		var part := _part(parts, id)
		var arrays := part.mesh.surface_get_arrays(0)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var followers: Dictionary[int, int] = {}
		for i: int in bones.size():
			if weights[i] >= 0.5:
				var bone := _bone(part, parts.actor._skeleton, bones[i])
				followers[bone] = followers.get(bone, 0) + 1
		for side: String in SIDES:
			for finger: String in FINGERS + PackedStringArray(["Thumb"]):
				for joint: int in range(1, joints + 1):
					var bone := parts.actor._skeleton.find_bone("mixamorig_%sHand%s%d" % [side, finger, joint])
					var count: int = followers.get(bone, 0)
					assert_true(bone >= 0 and count >= MIN_FOLLOWERS, "%s %s %s %s%d moves %d vertices" % [sex, id, side, finger, joint, count])
		parts.actor.free()


## The swing closes the weapon hand only (the left one stays open in the clip),
## so the left hand is measured in the run.
func _check_closing(id: String) -> void:
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		var rig := parts.actor._skeleton
		var part := _part(parts, id)
		var rest := _rest(part, rig)
		for side: String in SIDES:
			rig.reset_bone_poses()
			var tips := _fingertips(rest, rig, side)
			var open: Dictionary[String, float] = {}
			for finger: String in FINGERS:
				open[finger] = _palm_gap(rest, tips[finger], rig, side)
			if side == "Right":
				_swing_contact(parts, "unarmed")
			else:
				_pose(parts, &"run", 0.5)
			var skin := _skinned(part, rig)
			for finger: String in FINGERS:
				var ratio := _palm_gap(skin, tips[finger], rig, side) / open[finger]
				assert_true(ratio < CLOSED_RATIO, "%s %s %s %s tip (%d vertices) to palm: %.2f of the rest pose" % [sex, id, side, finger, (tips[finger] as Array).size(), ratio])
		parts.actor.free()


## The right hand on each weapon: how deep it is in it, whether the palm touches
## it and the fingers go round it (the little one is too short). Every SLICE_M
## along the handle the weapon counts as the convex outline of its cross-section.
func _check_hold(gloves: String, ids: PackedStringArray) -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)
	for sex: String in VIEW.SEXES:
		var parts := _spawn(sex)
		parts.set_look({"outer": "none", "top": "tee", "gloves": gloves})
		var rig := parts.actor._skeleton
		var first := _part(parts, ids[0])
		var tips := _fingertips(_rest(first, rig), rig, "Right")
		for weapon: String in MeleeWeaponCatalog.load_directory().weapon_ids():
			if weapon in NOT_GRIPPED:
				continue
			_swing_contact(parts, weapon)
			assert_not_null(parts.actor._weapon, sex + " holds " + weapon)
			var outlines := _outlines(weapon, parts.actor._weapon)
			var hand := rig.get_bone_global_pose(rig.find_bone(StyleAActor.RIGHT_HAND_BONE))
			var to_weapon := (hand * parts.actor._weapon_pivot.transform * parts.actor._weapon.transform).affine_inverse()
			var deepest := -INF
			var palm := -INF
			for id: String in ids:
				var part := _part(parts, id)
				var owners := _owners(part, rig)
				var skin := _skinned(part, rig)
				for finger: String in (["Index", "Middle", "Ring"] if part == first else []):
					# The handle runs along y; +z is the palm side of the hand.
					var tip := to_weapon * _mean(skin, tips[finger])
					var wrap := tip.z - (to_weapon * _joint(rig, "Right", finger + "1")).z
					var reach := Vector2(tip.x, tip.z).distance_to(_middle(outlines[roundi(tip.y / SLICE_M)]))
					assert_true(wrap > WRAP_M and reach < HANDLE_REACH_M,
							"%s gloves %s, %s: %s tip %.1f mm from the middle of the handle, %.1f mm round it" % [sex, gloves, weapon, finger, reach * 1000.0, wrap * 1000.0])
				for v: int in skin.size():
					if not owners[v].begins_with("mixamorig_RightHand"):
						continue
					var at := to_weapon * skin[v]
					var outline: PackedVector2Array = outlines.get(roundi(at.y / SLICE_M), PackedVector2Array())
					if outline.is_empty():
						continue
					var depth := _depth(Vector2(at.x, at.z), outline)
					deepest = maxf(deepest, depth)
					if owners[v] == "mixamorig_RightHand":
						palm = maxf(palm, depth)
			assert_true(deepest < SINK_M and palm > -FLOAT_M,
					"%s gloves %s, %s: %.1f mm deep, palm %.1f mm" % [sex, gloves, weapon, deepest * 1000.0, palm * 1000.0])
		parts.actor.free()


func _middle(outline: PackedVector2Array) -> Vector2:
	var box := Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		box = box.expand(point)
	return box.get_center()


## Positive inside the outline.
func _depth(at: Vector2, outline: PackedVector2Array) -> float:
	var nearest := INF
	for i: int in outline.size() - 1:
		nearest = minf(nearest, at.distance_to(Geometry2D.get_closest_point_to_segment(at, outline[i], outline[i + 1])))
	return nearest if Geometry2D.is_point_in_polygon(at, outline) else -nearest


## Slice number along the handle -> closed convex outline (x, z), as far up as a hand can be.
func _outlines(id: String, weapon: Node3D) -> Dictionary:
	if _outline_cache.has(id):
		return _outline_cache[id]
	var points: Dictionary[int, PackedVector2Array] = {}
	for node: Node in [weapon] + weapon.find_children("*", "MeshInstance3D", true, false):
		if not node is MeshInstance3D:
			continue
		var place := Transform3D.IDENTITY
		var at: Node3D = node as MeshInstance3D
		while at != weapon:
			place = at.transform * place
			at = at.get_parent_node_3d()
		var faces: PackedVector3Array = place * (node as MeshInstance3D).mesh.get_faces()
		for i: int in faces.size():
			var a := faces[i]
			var b := faces[i + 1 if i % 3 < 2 else i - 2]
			for slice: int in range(ceili(minf(a.y, b.y) / SLICE_M), mini(floori(maxf(a.y, b.y) / SLICE_M), HAND_SLICES) + 1):
				var cut := a.lerp(b, 0.0 if is_equal_approx(a.y, b.y) else (slice * SLICE_M - a.y) / (b.y - a.y))
				if not points.has(slice):
					points[slice] = PackedVector2Array()
				points[slice].append(Vector2(cut.x, cut.z))
	for slice: int in points:
		points[slice] = Geometry2D.convex_hull(points[slice])
	_outline_cache[id] = points
	return points


## The bone that moves each vertex most.
func _owners(part: MeshInstance3D, rig: Skeleton3D) -> PackedStringArray:
	if _owner_cache.has(part.mesh):
		return _owner_cache[part.mesh]
	var arrays := part.mesh.surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var each: int = bones.size() / count
	var owners := PackedStringArray()
	for v: int in count:
		var first := v * each
		var best := first
		for i: int in range(first, first + each):
			if weights[i] > weights[best]:
				best = i
		owners.append(rig.get_bone_name(_bone(part, rig, bones[best])))
	_owner_cache[part.mesh] = owners
	return owners


func _right_fingers(rig: Skeleton3D) -> Array[Quaternion]:
	var turns: Array[Quaternion] = []
	for finger: String in FINGERS + PackedStringArray(["Thumb"]):
		for joint: int in range(1, 4):
			turns.append(rig.get_bone_pose_rotation(rig.find_bone("mixamorig_RightHand%s%d" % [finger, joint])))
	return turns


func _largest_turn(from: Array[Quaternion], to: Array[Quaternion]) -> float:
	var largest := 0.0
	for i: int in from.size():
		largest = maxf(largest, from[i].angle_to(to[i]))
	return largest


## Where the model in the hand is, in the space of the skeleton.
func _model_place(actor: StyleAActor) -> Transform3D:
	var hand := actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(StyleAActor.RIGHT_HAND_BONE))
	return hand * actor._weapon_pivot.transform * actor._weapon.transform * (actor._weapon.get_child(0) as Node3D).transform


func _spawn(sex: String) -> SurvivorParts:
	var parts := SurvivorParts.create(sex)
	tree.root.add_child(parts.actor)
	return parts


func _part(parts: SurvivorParts, id: String) -> MeshInstance3D:
	for node: MeshInstance3D in parts.actor._parts:
		if node.name == id:
			return node
	return null


func _pose(parts: SurvivorParts, clip: StringName, phase: float) -> void:
	var player := parts.actor._animation
	player.play(clip, 0.0)
	player.seek(player.get_animation(clip).length * phase, true)


## As CombatFeel shows a confirmed hit.
func _swing_contact(parts: SurvivorParts, weapon: String) -> void:
	var feel := load(CombatFeelSettings.DEFAULT_PATH) as CombatFeelSettings
	parts.actor.play_attack(StyleAActor.SWING, 0.0, weapon)
	parts.actor.seek_swing_contact(feel.swing_contact_sec)


func _bone(part: MeshInstance3D, rig: Skeleton3D, bind: int) -> int:
	var bone := part.skin.get_bind_bone(bind)
	return bone if bone >= 0 else rig.find_bone(part.skin.get_bind_name(bind))


func _joint(rig: Skeleton3D, side: String, tail: String = "") -> Vector3:
	return rig.get_bone_global_pose(rig.find_bone("mixamorig_%sHand%s" % [side, tail])).origin


func _rest(part: MeshInstance3D, rig: Skeleton3D) -> PackedVector3Array:
	rig.reset_bone_poses()
	return _skinned(part, rig)


## `shaped` adds the blend shapes the part shows.
func _skinned(part: MeshInstance3D, rig: Skeleton3D, shaped: bool = false) -> PackedVector3Array:
	var binds: Array[Transform3D] = []
	for bind: int in part.skin.get_bind_count():
		binds.append(rig.get_bone_global_pose(_bone(part, rig, bind)) * part.skin.get_bind_pose(bind))
	var arrays := part.mesh.surface_get_arrays(0)
	var skin: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var each: int = bones.size() / skin.size()
	if shaped:
		skin = _with_shapes(part, skin)
	for v: int in skin.size():
		var at := Vector3.ZERO
		for i: int in range(v * each, (v + 1) * each):
			at += weights[i] * (binds[bones[i]] * skin[v])
		skin[v] = at
	return skin


## A blend shape of the import holds whole positions, not offsets.
func _with_shapes(part: MeshInstance3D, plain: PackedVector3Array) -> PackedVector3Array:
	var mesh := part.mesh as ArrayMesh
	assert_eq(mesh.blend_shape_mode, Mesh.BLEND_SHAPE_MODE_NORMALIZED)
	if not _shape_cache.has(mesh):
		_shape_cache[mesh] = mesh.surface_get_blend_shape_arrays(0)
	var skin := plain.duplicate()
	for index: int in mesh.get_blend_shape_count():
		var weight := part.get_blend_shape_value(index)
		if weight != 0.0:
			var moved: PackedVector3Array = _shape_cache[mesh][index][Mesh.ARRAY_VERTEX]
			for v: int in skin.size():
				skin[v] += (moved[v] - plain[v]) * weight
	return skin


## Rest skin past the last joint of its nearest finger, whatever bone it
## follows: a rigid hand has fingertips too. The rig must be at rest.
func _fingertips(rest: PackedVector3Array, rig: Skeleton3D, side: String) -> Dictionary[String, Array]:
	var tips: Dictionary[String, Array] = {}
	for finger: String in FINGERS:
		tips[finger] = []
	for v: int in rest.size():
		var nearest := FINGER_RADIUS_M
		var owner := ""
		for finger: String in FINGERS:
			var last := _joint(rig, side, finger + "3")
			var along := (last - _joint(rig, side, finger + "2")).normalized()
			var ahead := (rest[v] - last).dot(along)
			var aside := rest[v].distance_to(last + along * ahead)
			if ahead > 0.0 and aside < nearest:
				nearest = aside
				owner = finger
		if not owner.is_empty():
			tips[owner].append(v)
	return tips


## NAN without vertices, which fails every comparison.
func _mean(skin: PackedVector3Array, chosen: Array) -> Vector3:
	var sum := Vector3.ZERO
	for v: int in chosen:
		sum += skin[v]
	return sum / chosen.size() if not chosen.is_empty() else Vector3(NAN, NAN, NAN)


func _palm_gap(skin: PackedVector3Array, tip: Array, rig: Skeleton3D, side: String) -> float:
	return _mean(skin, tip).distance_to((_joint(rig, side) + _joint(rig, side, "Middle1")) * 0.5)
