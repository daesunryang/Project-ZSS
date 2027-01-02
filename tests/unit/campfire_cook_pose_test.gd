extends TestCase
## A survivor who cooks kneels at the fire (CookPose, docs/11 §2.23).

const FIRE: Vector3 = Vector3(1.3, 0.0, 0.0)
const STEP_SEC: float = 1.0 / 60.0
const POT: String = "cooking_pot"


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
func _frames(actor: StyleAActor, count: int, fire: Variant, food: String = "raw_meat", by_hand: bool = false, bench: Variant = null, garden: Variant = null) -> void:
	for _frame: int in count:
		actor.tend(fire, food, by_hand, bench, garden)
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
	for work: Array in [[FIRE, "raw_meat", false], [FIRE, POT, false], [FIRE, "frying_pan", false], [null, POT, true], [null, POT, true, FIRE]]:
		var actor: StyleAActor = _standing("male").actor
		var bench: Variant = work[3] if work.size() > 3 else null
		_frames(actor, 60, work[0], work[1], work[2], bench)
		var toes: Vector3 = _at(actor, "RightToeBase")
		_frames(actor, 900, work[0], work[1], work[2], bench)
		assert_true(_at(actor, "RightToeBase").distance_to(toes) < 0.01, "%s: %s, then %s" % [work, toes, _at(actor, "RightToeBase")])
		for bone: int in actor._skeleton.get_bone_count():
			assert_true(actor._skeleton.get_bone_pose_scale(bone).is_equal_approx(Vector3.ONE), actor._skeleton.get_bone_name(bone))
		actor.free()


## The furthest either hand moves from one frame to the next in `count` frames.
func _largest_step(actor: StyleAActor, count: int, fire: Variant, by_hand: bool, ware: String = POT, bench: Variant = null, garden: Variant = null) -> float:
	# The clip poses the body for the first time in its first frame.
	_frames(actor, 1, null)
	var largest: float = 0.0
	var before: Array[Vector3] = [_at(actor, "RightHand"), _at(actor, "LeftHand")]
	for _frame: int in count:
		_frames(actor, 1, fire, ware, by_hand, bench, garden)
		var now: Array[Vector3] = [_at(actor, "RightHand"), _at(actor, "LeftHand")]
		largest = maxf(largest, maxf(now[0].distance_to(before[0]), now[1].distance_to(before[1])))
		before = now
	return largest


## F-8: a pot stands on the fire instead of the stick.
func test_a_pot_stands_upright_on_the_fire() -> void:
	for sex: String in ["male", "female"]:
		for ware: String in [POT, "kettle"]:
			var actor: StyleAActor = _standing(sex).actor
			var step_m: float = _largest_step(actor, 300, FIRE, false, ware)
			assert_true(step_m < 0.05, "%s: no jump, %f m" % [sex, step_m])
			var cook: CookPose = _cook_of(actor)
			assert_eq(cook._food.mesh, StyleAModels.mesh_for("items/" + ware))
			assert_true(cook._food.visible and not cook._stick.visible, "%s and no stick" % ware)
			_assert_stands_on_the_fire(cook, ware)
			assert_true((actor.global_basis.z.normalized() - Vector3.RIGHT).length() < 0.01, "looks at the fire")
			var chest: Vector3 = _at(actor, "RightArm")
			assert_true(_at(actor, "RightHand").z > chest.z + 0.25, "the right hand is held out to the %s" % ware)
			# From the pot back to a piece on the stick.
			_frames(actor, 1, FIRE, "raw_potato")
			assert_true(cook._stick.visible and cook._food.visible)
			_frames(actor, 1, FIRE, ware)
			assert_true(cook._food.visible and not cook._stick.visible, "the stick goes when a %s follows" % ware)
			_frames(actor, 1, null, ware, true)
			assert_false(cook._food.visible or cook._stick.visible, "the %s goes when work by hand follows" % ware)
			_frames(actor, 60, null)
			assert_true(cook.is_queued_for_deletion(), "gets up")
			actor.free()


func _assert_stands_on_the_fire(cook: CookPose, ware: String) -> void:
	var stands: Transform3D = cook._food.global_transform
	assert_true(stands.origin.is_equal_approx(FIRE + Vector3.UP * CookPose.WARE_HEIGHT_M), "%s is on the wood: %s" % [ware, stands.origin])
	assert_true(stands.basis.y.is_equal_approx(Vector3.UP) and stands.basis.get_scale().is_equal_approx(Vector3.ONE), "%s is upright, in its real size" % ware)


## What is open is stirred with the stick, from near and from far.
func test_an_open_pan_is_stirred_with_the_stick() -> void:
	for ware: String in ["frying_pan", "ramen_pot", "grill_grate"]:
		for away_m: float in [0.4, 1.3, 2.4]:
			var what: String = "%s at %.1f m" % [ware, away_m]
			var fire: Vector3 = Vector3(away_m, 0.0, 0.0)
			var actor: StyleAActor = _standing("female").actor
			var step_m: float = _largest_step(actor, 200, fire, false, ware)
			assert_true(step_m < 0.05, "%s: no jump, %f m" % [what, step_m])
			var cook: CookPose = _cook_of(actor)
			assert_eq(cook._food.mesh, StyleAModels.mesh_for("items/%s_full" % ware), "with the food in it")
			assert_true(cook._food.visible and cook._stick.visible, what)
			assert_true((cook._food.global_position - fire).is_equal_approx(Vector3.UP * CookPose.WARE_HEIGHT_M), what + " stands on the wood")
			# Its handle points past the cook, not through the stick.
			var handle: Vector3 = cook._food.global_basis.z
			assert_true(handle.dot(Vector3.LEFT) > 0.5 and handle.dot(Vector3.LEFT) < 0.95, "%s: the handle points %s" % [what, handle])
			var box: AABB = cook._food.mesh.get_aabb()
			var tips: Array[Vector3] = []
			for _look: int in 4:
				_frames(actor, 33, fire, ware)
				var stick: Transform3D = cook._stick.global_transform
				var tip: Vector3 = stick * (Vector3.UP * 0.5)
				var inside: Vector3 = tip - cook._food.global_position
				assert_true(Vector2(inside.x, inside.z).length() < 0.08 and inside.y > 0.005 and inside.y < box.end.y + 0.01, "%s: the stick ends in it, %s" % [what, inside])
				var hand: Vector3 = actor._skeleton.global_transform * cook._grip()
				assert_true(Geometry3D.get_closest_point_to_segment(hand, stick * (Vector3.DOWN * 0.5), tip).distance_to(hand) < 0.01, what + ": the hand holds the stick")
				tips.append(tip)
			assert_true(tips[0].distance_to(tips[1]) > 0.02 or tips[1].distance_to(tips[2]) > 0.02, what + " is stirred")
			actor.free()


## Whatever a recipe puts on a fire has a model to show there.
func test_every_recipe_at_a_fire_has_something_that_stands_on_it() -> void:
	var seen: int = 0
	for recipe: RecipeDefinition in RecipeCatalog.load_directory().all():
		if not recipe.needs_fire:
			continue
		seen += 1
		assert_true(CookPose.WARE.has(recipe.any_tool_of[0]), recipe.recipe_id)
		assert_not_null(StyleAModels.mesh_for("items/" + str(CookPose.WARE[recipe.any_tool_of[0]][0])), recipe.recipe_id)
	assert_true(seen >= 6)


## F-8: what needs no fire is made on one knee, with both hands.
func test_work_without_a_fire_is_done_with_both_hands() -> void:
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _standing(sex).actor
		var hips_m: float = _at(actor, "Hips").y
		var facing: Vector3 = actor.global_basis.z.normalized()
		var step_m: float = _largest_step(actor, 300, null, true)
		assert_true(step_m < 0.05, "%s: no jump, %f m" % [sex, step_m])
		var cook: CookPose = _cook_of(actor)
		assert_eq(cook.amount(), 1.0)
		assert_true(_at(actor, "Hips").y < hips_m - 0.25, "%s is down" % sex)
		assert_false(cook._stick.visible or cook._food.visible, "no stick and no pot")
		assert_true((actor.global_basis.z.normalized() - facing).length() < 0.01, "goes on looking where it looked")
		var right: Vector3 = _at(actor, "RightHand")
		var left: Vector3 = _at(actor, "LeftHand")
		var middle: Vector3 = (_at(actor, "RightArm") + _at(actor, "LeftArm")) * 0.5
		assert_true(right.x < left.x and right.distance_to(left) < 0.3 and right.distance_to(left) > 0.2, "%s: side by side and apart, %s %s" % [sex, right, left])
		assert_true(right.z > middle.z + 0.15 and left.z > middle.z + 0.15 and right.y < middle.y and left.y < middle.y, "%s: in front of the chest" % sex)
		_frames(actor, 20, null, POT, true)
		assert_true(_at(actor, "RightHand").distance_to(right) > 0.004, "the right hand works")
		_frames(actor, 60, null)
		assert_true(cook.is_queued_for_deletion(), "nothing is left of it")
		assert_true(absf(_at(actor, "Hips").y - hips_m) < 0.02, "%s stands" % sex)
		actor.free()


## F-12: at a workbench one stands, turned to it, with both hands over its top.
func test_work_at_a_bench_is_done_standing() -> void:
	var top_m: float = 0.92
	var bench: Vector3 = Vector3(0.65, 0.0, 0.0)
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _standing(sex).actor
		var hips_m: float = _at(actor, "Hips").y
		var step_m: float = _largest_step(actor, 300, null, true, POT, bench)
		assert_true(step_m < 0.05, "%s: no jump, %f m" % [sex, step_m])
		var cook: CookPose = _cook_of(actor)
		assert_eq(cook.amount(), 1.0)
		assert_true(absf(_at(actor, "Hips").y - hips_m) < 0.03, "%s stands" % sex)
		assert_false(cook._stick.visible or cook._food.visible, "no stick and no pot")
		assert_true((actor.global_basis.z.normalized() - Vector3.RIGHT).length() < 0.01, "looks at the bench")
		var before: Vector3 = _at(actor, "RightHand")
		for hand: String in ["RightHand", "LeftHand"]:
			var wrist: Vector3 = actor._skeleton.global_transform * _at(actor, hand) - bench
			assert_true(wrist.y > top_m + 0.02 and wrist.y < top_m + 0.25, "%s: the %s is over the top, %s" % [sex, hand, wrist])
			assert_true(absf(wrist.x) < 0.40 and absf(wrist.z) < 0.40, "%s: and over the bench or its edge, %s" % [sex, wrist])
		assert_true(_at(actor, "RightHand").x < _at(actor, "LeftHand").x - 0.15, "side by side")
		_frames(actor, 20, null, POT, true, bench)
		assert_true(_at(actor, "RightHand").distance_to(before) > 0.004, "the right hand works")
		_frames(actor, 60, null)
		assert_true(cook.is_queued_for_deletion(), "nothing is left of it")
		actor.free()


## F-7: at a garden bed one kneels, turned to it, with one hand down to the soil.
func test_work_at_a_garden_bed_is_done_in_its_soil() -> void:
	# Right at the frame: the bed begins 0.4 m in front of the body.
	var bed: Vector3 = Vector3(0.88, 0.0, 0.0)
	for sex: String in ["male", "female"]:
		var actor: StyleAActor = _standing(sex).actor
		var step_m: float = _largest_step(actor, 300, null, true, "", null, bed)
		assert_true(step_m < 0.05, "%s: no jump, %f m" % [sex, step_m])
		assert_true((actor.global_basis.z.normalized() - Vector3.RIGHT).length() < 0.01, "looks at the bed")
		var lowest: float = INF
		var highest: float = -INF
		for _frame: int in 60:
			_frames(actor, 1, null, "", true, null, bed)
			var wrist: Vector3 = actor._skeleton.global_transform * _at(actor, "RightHand")
			lowest = minf(lowest, wrist.y)
			highest = maxf(highest, wrist.y)
			assert_true(wrist.x > bed.x - 0.60, "%s: the fingers are over the frame, %s" % [sex, wrist])
		assert_true(lowest > StructureVisuals.SOIL_M + 0.05 and highest < StructureVisuals.SOIL_M + 0.28, "%s: a hand's length over the soil, %f to %f" % [sex, lowest, highest])
		assert_true(highest - lowest > 0.03, "and it digs")
		assert_true(_at(actor, "LeftHand").distance_to(_at(actor, "LeftLeg")) < 0.25, "the left one rests on the knee")
		_frames(actor, 60, null)
		assert_true(_cook_of(actor).is_queued_for_deletion(), "nothing is left of it")
		actor.free()


## Every stroke is heard: soil while one plants, leaves while one picks.
func test_the_hand_in_a_garden_bed_is_heard() -> void:
	for harvests: bool in [false, true]:
		# In the game a node that stands where the player is carries the model.
		var around: Node3D = Node3D.new()
		tree.root.add_child(around)
		var actor: StyleAActor = _standing("female").actor
		actor.reparent(around)
		around.position = Vector3(4.5, 0.0, -3.3)
		var bed: Vector3 = around.position + Vector3(0.9, 0.0, 0.0)
		# (Up to just before the fourth.)
		for _frame: int in roundi(3.7 * CookPose.WORK_STROKE_SEC / STEP_SEC):
			actor.tend(null, "", true, null, bed, harvests)
			_cook_of(actor)._process(STEP_SEC)
			actor._animation.advance(STEP_SEC)
		var heard: Array = around.get_children().filter(func(child: Node) -> bool: return child is GardenSound)
		assert_eq(heard.size(), 3, "one for every stroke")
		for sound: GardenSound in heard:
			assert_true(sound.stream in (GardenSound.PICKS if harvests else GardenSound.DIGS) and sound.global_position.distance_to(bed) < 0.5, str(sound.global_position))
		# Getting up, or at work somewhere else, it is quiet.
		_frames(actor, 60, null)
		await tree.process_frame
		_frames(actor, 120, null, "", true)
		assert_eq(_cook_of(actor).amount(), 1.0)
		assert_eq(around.get_children().filter(func(child: Node) -> bool: return child is GardenSound).size(), 3)
		around.free()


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
