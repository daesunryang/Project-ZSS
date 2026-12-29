extends TestCase
## What is on a gun is seen on it: at its place, in the hand that holds it, and
## going with the part it sits on (GunAttachments, AimPose, GunParts;
## docs/11 §2.29).

const STEP_SEC: float = 1.0 / 60.0
const PISTOL: String = "gun_k17_service"
const RIFLE: String = "gun_cr7_carbine"
const PUMP_GUN: String = "gun_sg6_pump"

static var _firearms: FirearmCatalog = null


## The CC0 models have the sockets.
func before_each() -> void:
	if _firearms == null:
		_firearms = FirearmCatalog.load_directory()
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_REALPILOT)


func after_each() -> void:
	StyleAModels.use_environment_model_set(ClientPresentationSettings.ENVIRONMENT_MODEL_SET_STYLE_A)


func _survivor(sex: String = "male") -> StyleAActor:
	var parts: SurvivorParts = SurvivorParts.create(sex)
	tree.root.add_child(parts.actor)
	parts.follow_clips()
	parts.actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, INF)
	return parts.actor


func _aim(actor: StyleAActor) -> AimPose:
	return actor.get_node("AimPose") as AimPose


func _go(actor: StyleAActor, sec: float) -> void:
	for _frame: int in roundi(sec / STEP_SEC):
		_aim(actor)._process(STEP_SEC)
		actor._animation.advance(STEP_SEC)


## Gun space in skeleton space.
func _gun(actor: StyleAActor) -> Transform3D:
	return actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(StyleAActor.RIGHT_HAND_BONE)) * actor._firearm_pivot.transform


func _left_middle(actor: StyleAActor) -> Vector3:
	return _aim(actor)._hand("LeftHand") * AimPose.LEFT_PALM_M


## The model of what is in `slot`, null when nothing is.
func _on(actor: StyleAActor, slot: String) -> Node3D:
	var socket: Node = actor._firearm.find_child("socket_" + slot, true, false)
	return null if socket == null or socket.get_child_count() == 0 else socket.get_child(0) as Node3D


func _muzzle(actor: StyleAActor) -> Vector3:
	return _gun(actor).affine_inverse() * (actor._skeleton.global_transform.affine_inverse() * actor.gun_muzzle())


func test_every_attachment_is_seen_on_every_gun_that_takes_it() -> void:
	var actor: StyleAActor = _survivor()
	for firearm_id: String in _firearms.firearm_ids():
		for attachment_id: String in _firearms.attachment_ids():
			if not _firearms.can_fit(firearm_id, attachment_id):
				continue
			var name: String = "%s on %s" % [attachment_id, firearm_id]
			var slot: String = _firearms.get_attachment(attachment_id).slot
			actor.show_firearm(firearm_id, PackedStringArray([attachment_id]))
			_go(actor, 0.05)
			if slot == "magazine":
				assert_null(_on(actor, slot), "%s: the gun's own magazine is longer instead" % name)
				assert_true(_aim(actor)._pieces[0].transform.basis.y.y > 1.3, name)
			else:
				assert_not_null(_on(actor, slot), name)
			actor.show_firearm(firearm_id, PackedStringArray())
			assert_null(_on(actor, slot), "%s: taken off" % name)
	actor.free()


func test_a_shot_leaves_the_end_of_what_is_on_the_muzzle() -> void:
	var actor: StyleAActor = _survivor()
	for row: Array in [[PISTOL, "att_suppressor_pistol", 0.148], [RIFLE, "att_suppressor_rifle", 0.198], ["gun_h7_bolt", "att_long_barrel", 0.172]]:
		actor.show_firearm(row[0])
		_go(actor, 0.5)
		var bare: Vector3 = _muzzle(actor)
		var hand: Vector3 = _gun(actor).affine_inverse() * _left_middle(actor)
		actor.show_firearm(row[0], PackedStringArray([row[1]]))
		_go(actor, 0.1)
		assert_true(absf(bare.z - _muzzle(actor).z - float(row[2])) < 0.002, "%s: %s, before %s" % [row[1], _muzzle(actor), bare])
		assert_true((_gun(actor).affine_inverse() * _left_middle(actor)).distance_to(hand) < 0.01, "%s: the gun is held as before" % row[0])
	actor.free()


## A pistol does not become a rifle with a suppressor, and a stock is at the shoulder.
func test_a_stock_is_at_the_shoulder() -> void:
	var actor: StyleAActor = _survivor()
	for id: String in ["gun_ars_short", "gun_v9_compact", "gun_sgs_short"]:
		actor.show_firearm(id, PackedStringArray(["att_stock"]))
		_go(actor, 0.5)
		var stock: Node3D = _on(actor, "stock")
		var butt: Vector3 = _gun(actor) * Vector3(0.0, 0.0, (stock.get_parent() as Node3D).position.z + 0.248)
		var shoulder: Vector3 = actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(BodyPose.BONE + "RightArm")).origin
		assert_true(butt.distance_to(shoulder) < 0.17, "%s: the butt %s, the shoulder %s" % [id, butt, shoulder])
	actor.free()


func test_the_left_hand_holds_a_vertical_grip() -> void:
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _survivor(sex)
		for id: String in _firearms.firearm_ids():
			if not _firearms.can_fit(id, "att_vertical_grip"):
				continue
			actor.show_firearm(id, PackedStringArray(["att_vertical_grip"]))
			_go(actor, 0.5)
			var middle: Vector3 = _gun(actor) * GunAttachments.box_of(actor._firearm, "under").get_center()
			assert_true(_left_middle(actor).distance_to(middle) < 0.035, "%s %s: %f m beside it" % [sex, id, _left_middle(actor).distance_to(middle)])
		actor.free()


## The left hand is not in the middle of a lamp or a laser: it holds the gun beside
## it, or takes the lamp itself.
func test_the_left_hand_leaves_room_for_a_lamp() -> void:
	var actor: StyleAActor = _survivor()
	for id: String in _firearms.firearm_ids():
		for attachment_id: String in ["att_tactical_light", "att_laser_sight"]:
			if not _firearms.can_fit(id, attachment_id):
				continue
			actor.show_firearm(id, PackedStringArray([attachment_id]))
			_go(actor, 0.5)
			var box: AABB = GunAttachments.box_of(actor._firearm, "under")
			var hand: Vector3 = _gun(actor).affine_inverse() * _left_middle(actor)
			var taken: bool = Vector2(hand.x, hand.y).distance_to(Vector2(box.get_center().x, box.get_center().y)) < 0.006
			assert_true(taken or not box.grow(0.02).has_point(hand), "%s %s: the hand %s is in it, %s" % [id, attachment_id, hand, box])
	actor.free()


func test_a_longer_magazine_is_the_magazine_of_that_gun() -> void:
	var actor: StyleAActor = _survivor()
	for id: String in _firearms.firearm_ids():
		if not _firearms.get_definition(id).slots.has("magazine"):
			continue
		var attachment_id: String = "att_ext_mag_pistol" if _firearms.can_fit(id, "att_ext_mag_pistol") else "att_ext_mag_rifle"
		actor.show_firearm(id, PackedStringArray([attachment_id]))
		_go(actor, 0.5)
		var magazine: MeshInstance3D = _aim(actor)._pieces[0]
		var bare: AABB = magazine.mesh.get_aabb()
		var longer: AABB = magazine.transform * bare
		assert_true(absf(longer.end.y - bare.end.y) < 0.001, "%s: the top stays where the rounds go in" % id)
		assert_true(longer.size.y > bare.size.y * 1.4, "%s: %f, before %f" % [id, longer.size.y, bare.size.y])
		# In the hand it is the same one.
		actor.start_reload(2.0, false, 5)
		_go(actor, 2.0 * 0.6)
		var carried: MeshInstance3D = _aim(actor).get_node("Magazine") as MeshInstance3D
		assert_true(carried.visible, "%s: the hand brings it" % id)
		assert_true(is_equal_approx(carried.global_basis.y.length() / carried.global_basis.x.length(), magazine.transform.basis.y.length()), "%s: as long in the hand" % id)
		# An AK's goes on forward as it goes down, a pistol's back.
		if id in ["gun_kr62_rifle", PISTOL]:
			assert_true(magazine.transform.basis.y.z * (1.0 if id != PISTOL else -1.0) > 0.03, "%s: along its own slant, %f" % [id, magazine.transform.basis.y.z])
		_go(actor, 1.0)
		assert_true(_aim(actor)._pieces[0].visible and _aim(actor)._pieces[0].transform.basis.y.y > 1.3, "%s: after it too" % id)
	actor.show_firearm(PISTOL, PackedStringArray(["att_ext_mag_pistol"]))
	actor.show_firearm(PISTOL)
	assert_true(_aim(actor)._pieces.is_empty(), "taken off: the gun is one piece again")
	actor.free()


## [gun, attachment, slot, moving part open, moves].
func test_an_attachment_goes_with_the_part_it_sits_on() -> void:
	var actor: StyleAActor = _survivor()
	for row: Array in [
		[PUMP_GUN, "att_tactical_light", "under", true],
		[PUMP_GUN, "att_red_dot", "top", false],
		[PISTOL, "att_red_dot", "top", true],
		[PISTOL, "att_suppressor_pistol", "muzzle", false],
		# Its rail is on the barrel, which stands still.
		["gun_hx45_heavy", "att_red_dot", "top", false],
		["gun_db_over_under", "att_red_dot", "top", true],
		["gun_db_coach", "att_tactical_light", "under", true],
		["gun_h7_bolt", "att_scope_4x", "top", false],
	]:
		actor.show_firearm(row[0], PackedStringArray([row[1]]))
		_go(actor, 0.3)
		var part: Node3D = _on(actor, row[2])
		var socket: Transform3D = (part.get_parent() as Node3D).transform
		assert_true(part.transform.is_equal_approx(Transform3D.IDENTITY), "%s: at its place" % row[1])
		_aim(actor)._take_apart()
		_aim(actor)._place_pieces(1.0, true)
		var wanted: Transform3D = GunParts.moved(row[0], 0, 1.0) * socket if row[3] else socket
		assert_true((socket * part.transform).is_equal_approx(wanted), "%s on %s: %s, not %s" % [row[1], row[0], socket * part.transform, wanted])
		actor.hide_firearm()
	actor.free()


## Putting something on a gun: the left hand goes to that place, the gun stays
## loaded, and after the time it is aimed again.
func test_the_hand_goes_to_the_place_of_an_attachment() -> void:
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _survivor(sex)
		for id: String in _firearms.firearm_ids():
			for slot: String in _firearms.get_definition(id).slots:
				var name: String = "%s %s %s" % [sex, id, slot]
				actor.show_firearm(id)
				actor.set_firearm_emptied(true)
				_go(actor, 0.4)
				actor.start_fitting(2.0, slot)
				assert_true(_aim(actor).is_reloading(), name)
				var nearest: float = INF
				var last: Vector3 = _left_middle(actor)
				var worst: float = 0.0
				for _frame: int in roundi(1.95 / STEP_SEC):
					_go(actor, STEP_SEC)
					var place: Vector3 = _gun(actor) * GunAttachments.place_of(actor._firearm, slot)
					nearest = minf(nearest, _left_middle(actor).distance_to(place))
					worst = maxf(worst, last.distance_to(_left_middle(actor)))
					last = _left_middle(actor)
				assert_true(nearest < 0.06, "%s: %f m away" % [name, nearest])
				assert_true(worst < 0.085, "%s: the hand jumps %f m" % [name, worst])
				_go(actor, 0.4)
				assert_false(_aim(actor).is_reloading(), "%s: it is over" % name)
				assert_true(_aim(actor)._emptied, "%s: nobody loaded it" % name)
				actor.hide_firearm()
		actor.free()


func test_an_attachment_appears_under_the_hand() -> void:
	var actor: StyleAActor = _survivor()
	for row: Array in [[PISTOL, "top", "att_red_dot"], [RIFLE, "under", "att_tactical_light"], [RIFLE, "muzzle", "att_suppressor_rifle"]]:
		actor.show_firearm(row[0])
		_go(actor, 0.4)
		actor.start_fitting(2.0, row[1], PackedStringArray([row[2]]))
		var waited: int = 0
		while _on(actor, row[1]) == null and waited < 130:
			_go(actor, STEP_SEC)
			waited += 1
		var place: Vector3 = _gun(actor) * GunAttachments.place_of(actor._firearm, row[1])
		assert_true(waited > 30 and _left_middle(actor).distance_to(place) < 0.07, "%s: the hand is %f m away after %d pictures" % [row[2], _left_middle(actor).distance_to(place), waited])
		_go(actor, 2.0)
		actor.hide_firearm()
	actor.free()


func test_a_change_of_attachments_does_not_end_a_reload() -> void:
	var actor: StyleAActor = _survivor()
	actor.show_firearm(RIFLE)
	_go(actor, 0.4)
	actor.start_reload(2.0, true, 30)
	_go(actor, 0.5)
	actor.show_firearm(RIFLE, PackedStringArray(["att_red_dot"]))
	assert_true(_aim(actor).is_reloading())
	assert_not_null(_on(actor, "top"))
	assert_eq(actor.shown_attachments(), PackedStringArray(["att_red_dot"]))
	actor.free()


## A lamp lights the way ahead, a laser leaves a dot; both on the gun itself, so
## everybody who sees the gun sees them.
func test_a_lamp_and_a_laser_shine_along_the_barrel() -> void:
	var actor: StyleAActor = _survivor()
	for attachment_id: String in ["att_tactical_light", "att_laser_sight"]:
		actor.show_firearm(RIFLE, PackedStringArray([attachment_id]))
		_go(actor, 0.4)
		var lights: Array[Node] = actor._firearm.find_children("*", "SpotLight3D", true, false)
		assert_eq(lights.size(), 1, attachment_id)
		var way: Vector3 = _gun(actor).basis * -GunAttachments.in_gun(actor._firearm, lights[0] as SpotLight3D).basis.z
		# The body looks along +Z of its skeleton.
		assert_true(way.angle_to(Vector3.BACK) < 0.03, "%s: %s" % [attachment_id, way])
	actor.show_firearm(RIFLE, PackedStringArray(["att_red_dot"]))
	assert_true(actor._firearm.find_children("*", "SpotLight3D", true, false).is_empty())
	actor.free()
