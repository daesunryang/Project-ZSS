extends TestCase
## Import and animation checks on the actual preview GLBs, not the default people.

const VIEW = preload("res://tests/capture_survivor_rig.gd")
const BONE_COUNT: int = 53
const EXPECTED_CLIPS: PackedStringArray = [
	"idle", "walk", "run", "swing", "hit", "die", "lie", "prone", "crawl", "crouch_walk", "pickup",
	"zombie_idle", "zombie_walk", "zombie_run", "zombie_attack", "zombie_hit", "zombie_die",
	"zombie_lie", "zombie_crawl", "zombie_bite", "zombie_rise",
]


func test_survivor_rig_shots_reject_ambiguous_or_invalid_options() -> void:
	assert_true(VIEW.valid_shot("front", &"idle", "", ""))
	assert_true(VIEW.valid_shot("side", &"walk", "0", "-90"))
	assert_true(VIEW.valid_shot("back", &"run", "1", "180"))
	assert_true(VIEW.valid_shot("faces", &"idle", "0.5", "25"))
	assert_false(VIEW.valid_shot("faces", &"crouch_walk", "", ""))
	assert_false(VIEW.valid_shot("unknown", &"idle", "", ""))
	assert_false(VIEW.valid_shot("front", &"missing", "", ""))
	assert_false(VIEW.valid_shot("side", &"run", "", "abc"))
	for phase: String in ["-0.1", "1.01", "nan", "1/2"]:
		assert_false(VIEW.valid_shot("front", &"walk", phase, ""))


func test_survivor_rig_pair_has_skinned_geometry_and_shared_clip_names() -> void:
	assert_eq(VIEW.MODELS.size(), 2)
	for i: int in VIEW.MODELS.size():
		var actor := VIEW.load_actor(i)
		var path: String = VIEW.MODELS[i]
		assert_not_null(actor, path)
		if actor == null:
			continue
		tree.root.add_child(actor)
		assert_eq(actor.get_child(0).scene_file_path, path)
		var scale_factor: float = 1.0 if i == 0 else VIEW.FEMALE_SCALE
		assert_true(actor.scale.is_equal_approx(Vector3.ONE * scale_factor), path)
		assert_eq(actor._skeleton.get_bone_count(), BONE_COUNT, path)
		for bone: String in ["mixamorig_Hips", "mixamorig_Head", "mixamorig_RightHand", "mixamorig_LeftFoot"]:
			assert_true(actor._skeleton.find_bone(bone) >= 0, path + " " + bone)
		for clip: String in EXPECTED_CLIPS:
			assert_true(actor._animation.has_animation(clip), path + " " + clip)
		assert_false(actor._parts.is_empty(), path)
		for part: MeshInstance3D in actor._parts:
			assert_not_null(part.skin, path)
			assert_eq(part.get_node_or_null(part.skeleton), actor._skeleton, path)
			assert_eq(part.mesh.get_surface_count(), 2, path)
			var outfit := part.get_active_material(0) as StandardMaterial3D
			assert_true(outfit != null and outfit.albedo_texture != null and outfit.normal_enabled, path)
			var eyes := part.get_active_material(1) as StandardMaterial3D
			assert_true(eyes != null and eyes.vertex_color_use_as_albedo and eyes.resource_name == "cornea", path)
		actor.free()


## The rise follows the lying person and hands over to the standing zombie.
func test_rise_clip_joins_the_lying_and_idle_poses_of_every_model() -> void:
	var paths: Array[String] = ["res://assets/models/realpilot/people/person_modular.glb"]
	paths.append_array(VIEW.MODELS)
	paths.append_array(SurvivorParts.MODELS.values())
	for path: String in paths:
		var model := (load(path) as PackedScene).instantiate()
		tree.root.add_child(model)
		var player := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var length := player.get_animation(&"zombie_rise").length
		assert_true(absf(length - 3.1) < 0.01, path + " length")
		assert_eq(player.get_animation(&"zombie_rise").loop_mode, Animation.LOOP_NONE, path)
		assert_true(_pose_gap(player, skeleton, &"zombie_rise", 0.0, &"lie") < 0.01, path + " start")
		assert_true(_pose_gap(player, skeleton, &"zombie_rise", length, &"zombie_idle") < 0.01, path + " end")
		# The body lies behind the origin and must not stay there.
		assert_true(_pose_gap(player, skeleton, &"zombie_rise", 0.0, &"zombie_idle") > 0.5, path + " moved")
		model.free()


## Largest distance between the joints of two poses, metres.
func _pose_gap(player: AnimationPlayer, skeleton: Skeleton3D, clip: StringName, at: float, other: StringName) -> float:
	player.play(clip, 0.0)
	player.seek(at, true)
	var joints: PackedVector3Array = []
	for bone: int in skeleton.get_bone_count():
		joints.append(skeleton.get_bone_global_pose(bone).origin)
	player.play(other, 0.0)
	player.seek(0.0, true)
	var gap: float = 0.0
	for bone: int in joints.size():
		gap = maxf(gap, joints[bone].distance_to(skeleton.get_bone_global_pose(bone).origin))
	return gap


func test_survivor_rig_locomotion_drives_the_imported_leg() -> void:
	for i: int in VIEW.MODELS.size():
		var actor := VIEW.load_actor(i)
		var path: String = VIEW.MODELS[i]
		assert_not_null(actor, path)
		if actor == null:
			continue
		tree.root.add_child(actor)
		var leg := actor._skeleton.find_bone("mixamorig_LeftUpLeg")
		assert_true(leg >= 0, path)
		if leg >= 0:
			var player := actor._animation
			for clip: StringName in [&"walk", &"run", &"crouch_walk"]:
				player.play(clip, 0.0)
				var length := player.get_animation(clip).length
				assert_true(length > 0.0, path + " " + str(clip))
				player.seek(0.0, true)
				var first := actor._skeleton.get_bone_pose_rotation(leg)
				var moved := false
				for fraction: float in [0.25, 0.5, 0.75]:
					player.seek(length * fraction, true)
					var sample := actor._skeleton.get_bone_pose_rotation(leg)
					assert_true(sample.is_finite())
					moved = moved or not sample.is_equal_approx(first)
				assert_true(moved, path + " " + str(clip))
		actor.free()
