extends TestCase
## Instantiate the actual Godot imports, including private material overrides.

const VIEW = preload("res://tests/capture_survivor_parts.gd")
const RIG = preload("res://tests/unit/survivor_rig_test.gd")


func _part(parts: SurvivorParts, id: String) -> MeshInstance3D:
	for node: MeshInstance3D in parts.actor._parts:
		if node.name == id:
			return node
	return null


func test_survivor_parts_retain_bones_clips_and_vertex_pigment() -> void:
	assert_null(SurvivorParts.create("../unknown"))
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		assert_not_null(parts)
		if parts == null:
			continue
		assert_eq(parts.actor._skeleton.get_bone_count(), RIG.BONE_COUNT)
		for clip: String in RIG.EXPECTED_CLIPS:
			assert_true(parts.actor._animation.has_animation(clip), sex + clip)
		for node: MeshInstance3D in parts.actor._parts:
			assert_eq(node.get_node_or_null(node.skeleton), parts.actor._skeleton, str(node.name))
			var mat := node.get_active_material(0) as StandardMaterial3D
			assert_true(mat != null and mat.vertex_color_use_as_albedo, sex + str(node.name))
		assert_true(_part(parts, "eyes").visible)
		assert_eq(_part(parts, "eyes").get_active_material(0).resource_name, "cornea")
		parts.actor.free()


## Reading a model takes over half a second. It used to go with the last person
## of its sex, and the next one stopped the game again.
func test_a_model_stays_in_memory_when_the_last_person_is_gone() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		parts.actor.free()
		parts = null
		assert_true(ResourceLoader.has_cached(SurvivorParts.MODELS[sex]), sex)


func test_survivor_parts_clothing_coverage_and_joint_motion() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		tree.root.add_child(parts.actor)
		var player := parts.actor._animation
		player.play("walk")
		player.seek(0.25, true)
		for top: String in ["jacket", "tee", "base", "hoodie"]:
			for bottom: String in VIEW.OPTIONS.bottom:
				for shoes: String in VIEW.OPTIONS.shoes:
					var original := top == "jacket"
					var look := {"outer": "original" if original else "none", "top": top,
							"bottom": bottom, "shoes": shoes}
					parts.apply(look)
					for id: String in SurvivorParts.visible_names(sex, look):
						var node := _part(parts, id)
						assert_true(node != null and node.visible, sex + id)
					assert_eq(_part(parts, "outer_original").visible, original)
					assert_eq(_part(parts, "arm_original").visible, original)
					assert_eq(_part(parts, "top_hood").visible, top == "hoodie")
					assert_eq(_part(parts, "body_forearm").visible, top in ["tee", "base"])
					assert_eq(_part(parts, "body_shin").visible, bottom != "original")
					assert_eq(_part(parts, "ankle_bridge").visible, bottom != "original")
					assert_eq(_part(parts, "shoes_original").visible, shoes == "original")
					assert_false(_part(parts, "body_torso").visible)
					assert_false(_part(parts, "body_waist").visible)
					assert_eq(player.current_animation, &"walk")
					assert_true(is_equal_approx(player.current_animation_position, 0.25))
		parts.actor.free()


func test_survivor_parts_extreme_morphs_reset_and_share_eye_controls() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		var scale := parts.actor.scale.y
		for amount: float in [-1.0, 0.0, 1.0]:
			var values := {"glasses": "round", "brow": "arched", "hat": "cap", "hair": "long"}
			for key: String in VIEW.LABELS:
				if not VIEW.OPTIONS.has(key):
					values[key] = amount
			parts.apply(values)
			var found: Dictionary = {}
			for node: MeshInstance3D in parts.actor._parts:
				if not node.visible:
					continue
				var mesh := node.mesh as ArrayMesh
				for index: int in mesh.get_blend_shape_count():
					var key := str(mesh.get_blend_shape_name(index))
					if key in SurvivorParts.SWAY.CHANNELS:
						assert_eq(node.get_blend_shape_value(index), 0.0)
						continue
					if key == "hood_fold":
						# The long hair compresses the hood at every body size.
						assert_eq(node.get_blend_shape_value(index), 1.0)
						continue
					if key == "pack_press":
						assert_eq(node.get_blend_shape_value(index), 0.0)
						continue
					if key in ["hair_growth", "beard_growth"]:
						# Not sliders (C plan step 4): no wear means no growth.
						assert_eq(node.get_blend_shape_value(index), 0.0, sex + node.name + key)
						continue
					if key in ["trim", "tuck", "under_hat", "over_mask", "arm_room", "hair_bundle",
							"hair_flat", "hair_bundle_hat", "pack_tee", "pack_hoodie", "bare_wrist", "neck_fit", "draw_in", "draw_up", "crouch_fit"]:
						continue
					found[key] = true
					var expected := maxf(amount, 0.0) if VIEW.NONNEGATIVE.has(key) else amount
					assert_true(is_equal_approx(node.get_blend_shape_value(index), expected), sex + key)
			for key: String in values:
				if key not in ["height", "skin", "freckles"] and not VIEW.OPTIONS.has(key):
					assert_true(found.has(key), sex + key)
			for id: String in ["eyes", "face", "glasses_round", "brow_arched"]:
				assert_true(_part(parts, id).find_blend_shape_by_name("face_width") >= 0, sex + id)
			assert_true(is_equal_approx(parts.actor.scale.y, scale * (1.0 + amount * SurvivorParts.HEIGHT_RANGE)))
		parts.apply({"height": INF, "fat": -10.0, "eye_size": 10.0})
		assert_true(is_equal_approx(parts.actor.scale.y, scale))
		var eyes := _part(parts, "eyes")
		var eye := eyes.find_blend_shape_by_name("eye_size")
		assert_true(eye >= 0)
		if eye >= 0:
			assert_eq(eyes.get_blend_shape_value(eye), 1.0)
			parts.apply({})
			assert_eq(eyes.get_blend_shape_value(eye), 0.0)
		assert_null(_part(parts, "face").material_override)
		parts.actor.free()


func test_survivor_parts_mask_and_dye_are_local_and_reversible() -> void:
	var first := SurvivorParts.create("male")
	var second := SurvivorParts.create("male")
	var look := {"mask": "cloth", "beard": "full", "skin": -0.5, "top_color": "red", "brow_color": "brown"}
	first.apply(look)
	assert_false(_part(first, "beard_full").visible)
	assert_true(_part(first, "brow_straight").visible)
	assert_true(_part(first, "mask_cloth").visible)
	assert_false(_part(second, "mask_cloth").visible)
	assert_not_null(_part(first, "face").material_override)
	assert_null(_part(second, "face").material_override)
	look.erase("mask")
	first.apply(look)
	assert_true(_part(first, "beard_full").visible)
	assert_false(SurvivorParts.visible_names("female", look).has("beard_full"))
	first.apply({})
	assert_null(_part(first, "outer_original").material_override)
	assert_false(_part(first, "beard_full").visible)
	first.actor.free()
	second.actor.free()


func test_survivor_locks_and_collar_keep_their_finish_when_dye_is_removed() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		var look := {"hair": "long", "top_color": "blue", "hair_color": "gray"}
		for dyed: bool in [true, false]:
			parts.apply(look)
			var ids := ["hair_long"]
			if sex == "female":
				ids.append_array(["hair_nape", "hood_inset"])
			for id: String in ids:
				var node := _part(parts, id)
				assert_true(node.visible)
				var mat := node.material_override as ShaderMaterial
				assert_not_null(mat)
				if mat != null:
					assert_eq(mat.get_shader_parameter("locks"), id != "hood_inset")
					assert_eq(mat.get_shader_parameter("nape"), id == "hair_nape")
					assert_eq(mat.get_shader_parameter("yoke"), id == "hood_inset")
					assert_eq(mat.get_shader_parameter("intensity"), 1.0 if dyed else 0.0)
					if dyed:
						var colour := "blue" if id == "hood_inset" else "gray"
						assert_eq(mat.get_shader_parameter("tint"), SurvivorParts.TINTS[colour])
			look.erase("hair_color")
			look.erase("top_color")
		if sex == "female":
			_check_fit(_part(parts, "hood_inset"), "hood_fold", true)
			parts.apply({"hair": "crop", "outer": "none"})
			assert_false(_part(parts, "hood_inset").visible)
			parts.apply({"hair": "crop"})
			assert_true(_part(parts, "hood_inset").visible)
			_check_fit(_part(parts, "hood_inset"), "hood_fold", false)
			parts.apply({})
			assert_false(_part(parts, "hair_nape").visible)
			assert_false(_part(parts, "hood_inset").visible)
		parts.actor.free()


func test_survivor_idle_keeps_gaze_and_feet_still_while_shoulders_breathe() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		tree.root.add_child(parts.actor)
		var rig := parts.actor._skeleton
		var player := parts.actor._animation
		player.play(&"idle", 0.0)
		player.seek(0.0, true)
		var head := rig.find_bone("mixamorig_Head")
		var shoulder := rig.find_bone("mixamorig_LeftArm")
		var left := rig.find_bone("mixamorig_LeftFoot")
		var right := rig.find_bone("mixamorig_RightFoot")
		var gaze := rig.get_bone_global_pose(head)
		var start_y := rig.get_bone_global_pose(shoulder).origin.y
		var foot_l := rig.get_bone_global_pose(left)
		var foot_r := rig.get_bone_global_pose(right)
		var rise := 0.0
		for step: int in range(1, 33):
			player.seek(player.get_animation(&"idle").length * step / 32.0, true)
			var current := rig.get_bone_global_pose(head)
			assert_true(current.origin.distance_to(gaze.origin) < 0.0001, sex + " head movement")
			assert_true(current.basis.z.distance_to(gaze.basis.z) < 0.0001, sex + " gaze")
			assert_true(rig.get_bone_global_pose(left).is_equal_approx(foot_l), sex + " left foot")
			assert_true(rig.get_bone_global_pose(right).is_equal_approx(foot_r), sex + " right foot")
			rise = maxf(rise, rig.get_bone_global_pose(shoulder).origin.y - start_y)
		assert_true(rise > 0.0005 and rise < 0.006, "%s shoulder lift %f" % [sex, rise])
		assert_true(absf(rig.get_bone_global_pose(shoulder).origin.y - start_y) < 0.0001)
		parts.actor.free()


func test_survivor_idle_arm_spacing_clears_the_coat_and_resets_for_motion() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		var bulky := {"frame": 1.0, "fat": 1.0, "waist": 1.0, "hips": 1.0, "muscle": 1.0, "gloves": "work"}
		parts.apply(bulky)
		for id: String in ["hands", "gloves_work", "outer_original", "arm_original"]:
			var piece := _part(parts, id)
			var room := piece.find_blend_shape_by_name("arm_room")
			assert_true(room >= 0, id)
			if room >= 0:
				assert_eq(piece.get_blend_shape_value(room), 1.0)
				parts.apply(bulky, false)
				assert_eq(piece.get_blend_shape_value(room), 0.0)
				parts.apply(bulky)
		var hand := _part(parts, "hands")
		bulky.merge({"outer": "none", "top": "base", "gloves": "none"}, true)
		parts.apply(bulky)
		var adjusted := hand.get_blend_shape_value(hand.find_blend_shape_by_name("arm_room"))
		assert_true(is_equal_approx(adjusted, SurvivorParts.BASE_ARM_LIMIT if sex == "female" else 1.0))
		parts.apply({})
		assert_eq(hand.get_blend_shape_value(hand.find_blend_shape_by_name("arm_room")), 0.0)
		parts.actor.free()


func test_the_idle_arm_spacing_comes_back_after_a_swing() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		tree.root.add_child(parts.actor)
		parts.follow_clips()
		parts.set_look({"frame": 1.0, "muscle": 1.0})
		var hand := _part(parts, "hands")
		var room := hand.find_blend_shape_by_name("arm_room")
		var standing := hand.get_blend_shape_value(room)
		assert_true(standing > 0.1, "%s stands with room %f" % [sex, standing])
		var player := parts.actor._animation
		parts.actor.play_attack(StyleAActor.SWING, 0.0, "melee_wooden_bat")
		player.advance(0.1)
		assert_eq(hand.get_blend_shape_value(room), 0.0, "%s swings" % sex)
		player.advance(player.current_animation_length)
		assert_eq(String(player.current_animation), "idle")
		assert_eq(hand.get_blend_shape_value(room), standing, "%s stands again" % sex)
		parts.actor.free()


func test_survivor_straps_and_hair_follow_every_outfit_and_restore() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		var pack := _part(parts, "bag_pack")
		var hair := _part(parts, "hair_long")
		var tee := pack.find_blend_shape_by_name("pack_tee")
		var hoodie := pack.find_blend_shape_by_name("pack_hoodie")
		var bundle := hair.find_blend_shape_by_name("hair_bundle")
		var flat := hair.find_blend_shape_by_name("hair_flat")
		assert_true(tee >= 0 and hoodie >= 0 and bundle >= 0 and flat >= 0)
		for top: String in ["jacket", "tee", "hoodie", "base", "jacket"]:
			var thin := top == "tee" or top == "base"
			var look := {"hair":"long", "outer":"original" if top == "jacket" else "none",
					"top":"tee" if top == "jacket" else top, "bag":"pack"}
			parts.apply(look)
			assert_true(pack.visible and hair.visible)
			var shirt := _part(parts, "outer_original" if top == "jacket" else "top_" + top)
			_check_fit(shirt, "pack_press", true)
			for layer: String in ["jacket", "tee", "hoodie", "base"]:
				assert_eq(_part(parts, "webbing_" + layer).visible, layer == top)
			var head := _part(parts, "face")
			var neck := head.find_blend_shape_by_name("neck_fit")
			assert_true(neck >= 0)
			assert_eq(head.get_blend_shape_value(neck), 0.0 if top == "jacket" else 1.0)
			var hand := _part(parts, "hands")
			var fit := hand.find_blend_shape_by_name("bare_wrist")
			assert_true(fit >= 0)
			assert_eq(hand.get_blend_shape_value(fit), 0.0 if top == "jacket" else 1.0)
			assert_eq(_part(parts, "wrist_bridge").visible, top != "jacket")
			assert_eq(pack.get_blend_shape_value(tee), 1.0 if thin else 0.0)
			assert_eq(pack.get_blend_shape_value(hoodie), 1.0 if top == "hoodie" else 0.0)
			assert_eq(hair.get_blend_shape_value(bundle), 1.0)
			assert_eq(hair.get_blend_shape_value(flat), 0.0)
			_check_fit(hair, "hair_bundle_hat", false)
			look["hat"] = "trail"
			parts.apply(look)
			_check_fit(hair, "hair_bundle_hat", true)
			look["bag"] = "none"
			parts.apply(look)
			_check_fit(shirt, "pack_press", false)
			_check_fit(hair, "hair_bundle_hat", false)
			assert_false(pack.visible)
			for layer: String in ["jacket", "tee", "hoodie", "base"]:
				assert_false(_part(parts, "webbing_" + layer).visible)
			assert_eq(hair.get_blend_shape_value(bundle), 0.0)
			assert_eq(hair.get_blend_shape_value(flat), 1.0 if thin else 0.0)
		parts.apply({})
		assert_false(pack.visible or hair.visible)
		parts.actor.free()


func test_survivor_crouch_folds_every_shirt_and_resets() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		for top: String in ["tee", "hoodie", "base"]:
			for bottom: String in ["original", "shorts", "base"]:
				var look := {"outer": "none", "top": top, "bottom": bottom}
				for crouch: bool in [false, true, false]:
					parts.apply(look, false, crouch)
					_check_fit(_part(parts, "top_" + top), "crouch_fit", crouch)
					_check_fit(_part(parts, "bottom_" + bottom), "crouch_fit", crouch)
				look["outer"] = "original"
				parts.apply(look, false, true)
				_check_fit(_part(parts, "bottom_" + bottom), "crouch_fit", false)
		parts.actor.free()


func test_survivor_waist_fits_follow_the_body() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		var thin := {"outer": "none", "waist": -1.0}
		var fat := {"outer": "none", "fat": 1.0}
		for key: Array in [["bag_hip", "hip_tee", 0.84, 1.25], ["bag_sling", "sling_tee", 0.84, 1.0],
				["bottom_original", "draw_in", 1.0, 1.25], ["top_tee", "crouch_fit", 0.84, 1.25], ["bag_hip", "crouch_fit", 0.84, 1.25]]:
			thin["bag"] = "sling" if key[0] == "bag_sling" else "hip"
			fat["bag"] = thin["bag"]
			var part := _part(parts, key[0])
			var index := part.find_blend_shape_by_name(key[1])
			parts.apply(thin, false, true)
			assert_true(is_equal_approx(part.get_blend_shape_value(index), key[2]), key[1])
			parts.apply(fat, false, true)
			assert_true(is_equal_approx(part.get_blend_shape_value(index), key[3]), key[1])
		# The jacket needs its own trousers wide. Over others it hides what is left of them.
		parts.apply({"fat": 1.0})
		_check_fit(_part(parts, "bottom_original"), "draw_in", false)
		_check_fit(_part(parts, "outer_original"), "draw_in", false)
		_check_fit(_part(parts, "outer_original"), "draw_up", false)
		parts.apply({"bottom": "shorts"})
		_check_fit(_part(parts, "outer_original"), "draw_in", true)
		# Its lining goes up by the same height on every body.
		parts.apply({"bottom": "shorts", "fat": 1.0})
		_check_fit(_part(parts, "outer_original"), "draw_up", true)
		parts.actor.free()


func _check_fit(part: MeshInstance3D, key: String, active: bool) -> void:
	var i := part.find_blend_shape_by_name(key)
	assert_true(i >= 0, key)
	if i >= 0:
		assert_eq(part.get_blend_shape_value(i), 1.0 if active else 0.0, key)


func test_survivor_everyday_accessories_fit_each_layer_and_reset() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		var watch := _part(parts, "wrist_watch")
		var scarf := _part(parts, "neck_scarf")
		var sling := _part(parts, "bag_sling")
		var shades := _part(parts, "glasses_sun")
		for item: MeshInstance3D in [watch, scarf, sling, shades]:
			assert_not_null(item)
			assert_false(item.visible)
		for top: String in ["tee", "hoodie", "jacket", "base", "hoodie"]:
			var look := {"bag": "sling", "neck": "scarf", "wrist": "watch", "glasses": "sun",
					"outer": "original" if top == "jacket" else "none", "top": "tee" if top == "jacket" else top}
			for glove: String in ["work", "none"]:
				look["gloves"] = glove
				parts.apply(look)
				assert_true(watch.visible and scarf.visible and sling.visible and shades.visible)
				assert_false(_part(parts, "bag_pack").visible or _part(parts, "glasses_round").visible)
				assert_false(_part(parts, "top_hood").visible)
				_check_fit(watch, "watch_glove", glove == "work")
				_check_fit(watch, "watch_hoodie", top == "hoodie")
				_check_fit(watch, "watch_jacket", top == "jacket")
				_check_fit(scarf, "scarf_hoodie", top == "hoodie")
				_check_fit(scarf, "scarf_jacket", top == "jacket")
				_check_fit(sling, "sling_tee", top in ["tee", "base"])
				_check_fit(sling, "sling_hoodie", top == "hoodie")
			look.merge({"bag": "pack", "glasses": "round", "neck": "none"}, true)
			parts.apply(look)
			assert_true(_part(parts, "bag_pack").visible and _part(parts, "glasses_round").visible)
			assert_false(sling.visible or shades.visible or scarf.visible)
			assert_eq(_part(parts, "top_hood").visible, top == "hoodie")
		parts.apply({})
		assert_false(watch.visible or scarf.visible or sling.visible or shades.visible)
		parts.actor.free()


func test_survivor_face_accessories_track_the_mask_and_reset_in_motion() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		VIEW.mount_preview(tree.root, parts)
		assert_false(parts.actor.is_processing(), "Gameplay timer must not cancel preview movement")
		var player := parts.actor._animation
		for clip: String in VIEW.CLIPS:
			player.play(clip)
			player.seek(0.21, true)
			for hat: String in ["cap", "beanie", "trail"]:
				for glasses: String in ["round", "square", "sun", "goggles"]:
					var look := {"hat": hat, "glasses": glasses, "ears": "stud", "face_width": -1.0}
					var frame := _part(parts, "glasses_" + glasses)
					for mask: String in ["cloth", "none"]:
						look["mask"] = mask
						parts.apply(look, clip == "idle", clip == "crouch_walk")
						assert_true(frame.visible and _part(parts, "hat_" + hat).visible)
						assert_true(_part(parts, "ears_stud").visible)
						_check_fit(frame, "over_mask", mask == "cloth")
						_check_fit(_part(parts, "hair_original"), "under_hat", true)
						assert_eq(_part(parts, "mask_cloth").visible, mask == "cloth")
						assert_eq(player.current_animation, StringName(clip))
						assert_true(is_equal_approx(player.current_animation_position, 0.21))
		parts.apply({})
		_check_fit(_part(parts, "hair_original"), "under_hat", false)
		assert_false(_part(parts, "ears_stud").visible)
		for style: String in ["long", "crop", "original"]:
			var look := {"hair": style, "hat": "trail"}
			parts.apply(look)
			_check_fit(_part(parts, "hair_original"), "under_hat", true)
			_check_fit(_part(parts, "hair_original"), "trim", false)
			if style == "long":
				_check_fit(_part(parts, "hair_long"), "under_hat", true)
			if sex == "female" and style != "original":
				var crown := _part(parts, "hair_original").material_override as ShaderMaterial
				assert_not_null(crown)
				if crown != null:
					assert_true(crown.get_shader_parameter("join_crown"))
				for hat: String in ["cap", "beanie", "trail"]:
					look["hat"] = hat
					parts.apply(look)
					_check_fit(_part(parts, "hair_nape"), "under_hat", true)
			look["hat"] = "none"
			parts.apply(look)
			_check_fit(_part(parts, "hair_original"), "trim", style == "crop")
			_check_fit(_part(parts, "hair_original"), "under_hat", false)
			if sex == "female":
				assert_eq(_part(parts, "hair_nape").visible, style != "original")
				if style != "original":
					_check_fit(_part(parts, "hair_nape"), "under_hat", false)
				assert_eq(_part(parts, "hood_inset").visible, style != "original")
				look["outer"] = "none"
				parts.apply(look)
				assert_false(_part(parts, "hood_inset").visible)
		# Returning to the scan must restore the original hair, even if
		# the previous style used a tinted material with shared nape grain.
		parts.apply({"hair": "crop", "hair_color": "gray"})
		var dyed := _part(parts, "hair_original").material_override as ShaderMaterial
		assert_not_null(dyed)
		if dyed != null:
			assert_eq(dyed.get_shader_parameter("join_crown"), sex == "female")
			parts.apply({"hair": "original", "hair_color": "gray"})
			assert_false(dyed.get_shader_parameter("join_crown"))
		parts.apply({})
		assert_null(_part(parts, "hair_original").material_override)
		parts.actor.free()


func test_survivor_trail_and_jewellery_layers_switch_independently() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		var hip := _part(parts, "bag_hip")
		var band := _part(parts, "wrist_band")
		var chain := _part(parts, "neck_chain")
		var half := _part(parts, "gloves_half")
		for top: String in ["jacket", "hoodie", "tee", "base", "jacket"]:
			var look := {"outer": "original" if top == "jacket" else "none", "top": top,
					"bag": "hip", "neck": "chain", "gloves": "half", "wrist": "band"}
			parts.apply(look)
			assert_true(hip.visible and band.visible and chain.visible and half.visible)
			assert_false(_part(parts, "gloves_work").visible or _part(parts, "wrist_watch").visible)
			assert_eq(_part(parts, "top_hood").visible, top == "hoodie")
			_check_fit(hip, "hip_tee", top in ["tee", "base"])
			_check_fit(hip, "hip_hoodie", top == "hoodie")
			_check_fit(band, "band_glove", true)
			for layer: String in ["jacket", "hoodie"]:
				_check_fit(chain, "chain_" + layer, top == layer)
				_check_fit(band, "band_" + layer, top == layer)
			look["wrist"] = "watch"
			parts.apply(look)
			_check_fit(_part(parts, "wrist_watch"), "watch_glove", true)
			look.merge({"wrist": "band", "gloves": "none"}, true)
			parts.apply(look)
			_check_fit(band, "band_glove", false)
			assert_false(half.visible)
		parts.apply({})
		assert_false(hip.visible or band.visible or chain.visible or half.visible)
		parts.actor.free()


func _sway_value(part: MeshInstance3D, key: String) -> float:
	var index := part.find_blend_shape_by_name(key)
	assert_true(index >= 0, key)
	return part.get_blend_shape_value(index) if index >= 0 else 0.0


func test_survivor_secondary_motion_tracks_playback_and_restores() -> void:
	for sex: String in VIEW.SEXES:
		var parts := SurvivorParts.create(sex)
		VIEW.mount_preview(tree.root, parts)
		var player := parts.actor._animation
		var hair := _part(parts, "hair_long")
		var hoodie := _part(parts, "top_hoodie")
		var look := {"outer": "none", "top": "hoodie", "hair": "long"}
		parts.apply({"outer": "none", "top": "hoodie", "hair": "crop"})
		_check_fit(_part(parts, "top_hood"), "hood_fold", false)
		parts.apply(look)
		_check_fit(_part(parts, "top_hood"), "hood_fold", true)
		for clip: String in ["walk", "run", "crouch_walk"]:
			# Match the fitting room. The imported crouch clip is a one-shot.
			var animation := player.get_animation(clip)
			var previous_mode := animation.loop_mode
			animation.loop_mode = Animation.LOOP_LINEAR
			player.play(clip, 0.0)
			player.seek(0.0, true)
			var start := _sway_value(hair, "sway_tip")
			assert_true(is_equal_approx(start, SurvivorParts.SWAY.CURVES[sex][clip][1]), clip)
			var hem_start := _sway_value(hoodie, "hem_drag")
			player.seek(player.current_animation_length - 0.00001, true)
			assert_true(absf(_sway_value(hair, "sway_tip") - start) < 0.002, "loop")
			player.seek(player.current_animation_length * 0.37, true)
			assert_eq(String(player.current_animation), clip)
			var moving := _sway_value(hair, "sway_tip")
			assert_true(absf(moving - start) > 0.001, clip)
			assert_true(absf(_sway_value(hoodie, "hem_drag") - hem_start) > 0.001, clip)
			assert_eq(_sway_value(_part(parts, "bottom_original"), "hem_drag"), 0.0)
			player.speed_scale = 0.0
			player.advance(0.13)
			assert_true(is_equal_approx(moving, _sway_value(hair, "sway_tip")))
			look["bag"] = "pack"
			parts.apply(look, false)
			assert_true(is_equal_approx(_sway_value(hair, "sway_tip"), moving * SurvivorParts.PACKED_HAIR_GAIN))
			look.erase("bag")
			parts.apply(look, false)
			assert_true(is_equal_approx(moving, _sway_value(hair, "sway_tip")))
			parts.apply({"outer": "original"}, false)
			var coat_drag := _sway_value(_part(parts, "outer_original"), "hem_drag")
			assert_true(absf(coat_drag) > 0.001)
			assert_eq(_sway_value(_part(parts, "bottom_original"), "hem_drag"), coat_drag)
			parts.apply(look, false)
			assert_eq(_sway_value(_part(parts, "bottom_original"), "hem_drag"), 0.0)
			player.speed_scale = 1.0
			player.play("idle", 0.0)
			animation.loop_mode = previous_mode
			player.seek(0.0, true)
			assert_eq(_sway_value(hair, "sway_tip"), 0.0)
			assert_eq(_sway_value(hoodie, "hem_wave"), 0.0)
		parts.actor.free()

