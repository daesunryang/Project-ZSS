extends TestCase
## A survivor who cooks kneels at the fire (CookPose, docs/11 §2.23).

const FIRE: Vector3 = Vector3(1.3, 0.0, 0.0)
const STEP_SEC: float = 1.0 / 60.0


func _standing(sex: String) -> SurvivorParts:
	var parts: SurvivorParts = SurvivorParts.create(sex)
	tree.root.add_child(parts.actor)
	parts.follow_clips()
	parts.set_look({"frame": 1.0, "muscle": 1.0})
	parts.actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, INF)
	return parts


func _cook_of(actor: StyleAActor) -> CookPose:
	return actor.get_node_or_null("CookPose") as CookPose


## The game's order: the client asks, the node moves on, the clip is applied.
func _frames(actor: StyleAActor, count: int, fire: Variant, food: String = "raw_meat") -> void:
	for _frame: int in count:
		actor.tend(fire, food)
		if _cook_of(actor) != null:
			_cook_of(actor)._process(STEP_SEC)
		actor._animation.advance(STEP_SEC)


func _at(actor: StyleAActor, bone: String) -> Vector3:
	return actor._skeleton.get_bone_global_pose(actor._skeleton.find_bone(CookPose.BONE + bone)).origin


func test_a_cook_kneels_and_gets_up_again() -> void:
	for sex: String in ["male", "female"]:
		var parts: SurvivorParts = _standing(sex)
		var actor: StyleAActor = parts.actor
		_frames(actor, 1, null)
		assert_null(_cook_of(actor), "nobody who does not cook carries the pose")
		var hips_m: float = _at(actor, "Hips").y
		var hand: MeshInstance3D = actor._parts.filter(func(part: MeshInstance3D) -> bool: return part.name == "hands")[0]
		var room: int = hand.find_blend_shape_by_name("arm_room")
		var standing_room: float = hand.get_blend_shape_value(room)
		assert_true(standing_room > 0.1)
		_frames(actor, 60, FIRE)
		var cook: CookPose = _cook_of(actor)
		assert_eq(cook.amount(), 1.0)
		assert_true(_at(actor, "Hips").y < hips_m - 0.25, "%s is down" % sex)
		assert_true(absf(_at(actor, "RightLeg").y - CookPose.KNEE_HEIGHT_M) < 0.03, "%s: the right knee is on the ground, %f" % [sex, _at(actor, "RightLeg").y])
		assert_true(_at(actor, "LeftLeg").y > 0.3, "the left one is up")
		assert_true(cook._stick.visible and cook._food.visible)
		var above: Vector3 = cook._food.global_transform * cook._food.mesh.get_aabb().get_center() - FIRE
		assert_true(Vector2(above.x, above.z).length() < 0.35 and above.y > 0.3, "the food is over the fire: %s" % above)
		assert_true((actor.global_basis.z.normalized() - Vector3.RIGHT).length() < 0.01, "looks at the fire")
		assert_eq(hand.get_blend_shape_value(room), 0.0, "the shape for hanging arms is off")
		_frames(actor, 60, null)
		assert_true(cook.is_queued_for_deletion(), "nothing is left of it")
		assert_true(absf(_at(actor, "Hips").y - hips_m) < 0.02, "%s stands" % sex)
		assert_eq(hand.get_blend_shape_value(room), standing_room)
		actor.free()


## The clip sets no scale: written with an error, it grew to 171 times the size
## in 200 frames.
func test_the_pose_does_not_drift_while_it_is_held() -> void:
	var actor: StyleAActor = _standing("male").actor
	_frames(actor, 60, FIRE)
	var toes: Vector3 = _at(actor, "RightToeBase")
	_frames(actor, 900, FIRE)
	assert_true(_at(actor, "RightToeBase").distance_to(toes) < 0.01, "%s, then %s" % [toes, _at(actor, "RightToeBase")])
	for bone: int in actor._skeleton.get_bone_count():
		assert_true(actor._skeleton.get_bone_pose_scale(bone).is_equal_approx(Vector3.ONE), actor._skeleton.get_bone_name(bone))
	actor.free()


func test_a_cook_who_strikes_or_walks_leaves_the_pose_for_it() -> void:
	var actor: StyleAActor = _standing("female").actor
	_frames(actor, 60, FIRE)
	var cook: CookPose = _cook_of(actor)
	actor.play_attack(StyleAActor.SWING, 0.0, "melee_wooden_bat")
	_frames(actor, 1, FIRE)
	assert_eq(cook.amount(), 0.0)
	assert_false(cook._stick.visible or cook._food.visible)
	_frames(actor, 240, FIRE)
	assert_eq(cook.amount(), 1.0, "goes on after the blow")
	actor.free()


func test_eggs_and_water_hang_in_a_can() -> void:
	var actor: StyleAActor = _standing("male").actor
	_frames(actor, 60, FIRE, "raw_egg")
	var food: MeshInstance3D = _cook_of(actor)._food
	assert_eq(food.mesh, StyleAModels.mesh_for("items/" + CookPose.CAN))
	assert_true(food.global_basis.y.normalized().is_equal_approx(Vector3.UP), "upright")
	_frames(actor, 1, FIRE, "raw_potato")
	assert_eq(food.mesh, StyleAModels.mesh_for("items/raw_potato"))
	# Every food that can be cooked has a model to show.
	for id: String in ["raw_meat", "raw_fish", "raw_potato", "raw_egg", "dirty_water"]:
		assert_true(ItemCatalog.load_directory().get_definition(id).can_be_cooked())
		_frames(actor, 1, FIRE, id)
		assert_not_null(food.mesh, id)
	actor.free()


## The model used without the parts has other bones: it turns to the fire only.
func test_another_model_only_turns_to_the_fire() -> void:
	var actor: StyleAActor = StyleAActor.create("person", "player_000001")
	tree.root.add_child(actor)
	actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, INF)
	_frames(actor, 60, FIRE)
	if _cook_of(actor)._rig == null:
		assert_false(_cook_of(actor)._stick.visible)
	assert_true((actor.global_basis.z.normalized() - Vector3.RIGHT).length() < 0.01)
	actor.free()
