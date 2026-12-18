extends TestCase
## C plan step 4: hair_growth / beard_growth and the wear shader values of
## SurvivorParts, on the real imported models.


func _part(parts: SurvivorParts, id: String) -> MeshInstance3D:
	for node: MeshInstance3D in parts.actor._parts:
		if node.name == id:
			return node
	return null


func _key(parts: SurvivorParts, id: String, key: String) -> float:
	var node := _part(parts, id)
	var index := node.find_blend_shape_by_name(key)
	assert_true(index >= 0, id + " has " + key)
	return node.get_blend_shape_value(index)


func _wear(hair: int, beard: int, soil: int = 0, marks: Array = []) -> Dictionary:
	return SurvivorGrooming.document(hair, beard, soil, marks if not marks.is_empty() else SurvivorGrooming.no_marks())


func test_hair_grows_per_style_and_hat() -> void:
	var full := _wear(SurvivorGrooming.GROWTH_STEPS, SurvivorGrooming.GROWTH_STEPS)
	var half := _wear(SurvivorGrooming.GROWTH_STEPS / 2, 0)
	for sex: String in ["male", "female"]:
		var parts := SurvivorParts.create(sex)
		parts.set_look({}, full)
		assert_eq(_key(parts, "hair_original", "hair_growth"), 1.0, sex + " original grows")
		parts.set_look({"hat": "cap"}, full)
		assert_eq(_key(parts, "hair_original", "hair_growth"), 0.0, sex + " a hat hides the grown crown")
		parts.set_look({"hair": "crop"}, full)
		assert_eq(_key(parts, "hair_original", "hair_growth"), 0.0, sex + " crop never adds the crown key")
		assert_true(is_equal_approx(_key(parts, "hair_original", "trim"), SurvivorParts.CROP_TRIM_GROWN), sex + " grown crop")
		parts.set_look({"hair": "crop"}, half)
		assert_true(is_equal_approx(_key(parts, "hair_original", "trim"), lerpf(1.0, SurvivorParts.CROP_TRIM_GROWN, 0.5)), sex + " half grown crop")
		parts.set_look({"hair": "crop"}, {})
		assert_eq(_key(parts, "hair_original", "trim"), 1.0, sex + " trimmed crop")
		parts.set_look({"hair": "long"}, full)
		assert_eq(_key(parts, "hair_original", "hair_growth"), 0.0, sex + " long adds no crown growth")
		assert_eq(_key(parts, "hair_long", "hair_growth"), 1.0, sex + " long ends grow")
		parts.set_look({"hair": "long", "hat": "beanie"}, full)
		assert_eq(_key(parts, "hair_long", "hair_growth"), 1.0, sex + " long ends grow under a hat")
		# Trimmed: back to the starting length, the look itself untouched.
		var look := {"hair": "long", "hat": "beanie"}
		parts.set_look(look, {})
		assert_eq(_key(parts, "hair_long", "hair_growth"), 0.0, sex + " trimmed")
		assert_eq(look, {"hair": "long", "hat": "beanie"})
		parts.actor.free()


func test_beard_grows_and_bare_men_get_stubble() -> void:
	var parts := SurvivorParts.create("male")
	var full := _wear(0, SurvivorGrooming.GROWTH_STEPS)
	var quarter := _wear(0, SurvivorGrooming.GROWTH_STEPS / 4)
	parts.set_look({"beard": "full"}, full)
	assert_eq(_key(parts, "beard_full", "beard_growth"), 1.0)
	parts.set_look({"beard": "mustache"}, quarter)
	assert_true(is_equal_approx(_key(parts, "beard_mustache", "beard_growth"), 0.25))
	parts.set_look({"beard": "stubble"}, quarter)
	assert_true(is_equal_approx(_key(parts, "beard_stubble", "beard_growth"), 0.25))
	# No beard chosen: nothing while trimmed, stubble from -1 (no length) up.
	parts.set_look({}, {})
	assert_false(_part(parts, "beard_stubble").visible, "trimmed bare man")
	parts.set_look({}, quarter)
	assert_true(_part(parts, "beard_stubble").visible)
	assert_true(is_equal_approx(_key(parts, "beard_stubble", "beard_growth"), -0.5))
	parts.set_look({}, full)
	assert_eq(_key(parts, "beard_stubble", "beard_growth"), 1.0)
	parts.set_look({"mask": "cloth"}, full)
	assert_false(_part(parts, "beard_stubble").visible, "a mask hides the beard")
	parts.set_look({"beard": "full", "mask": "cloth"}, full)
	assert_false(_part(parts, "beard_full").visible)
	parts.set_look({}, {})
	assert_false(_part(parts, "beard_stubble").visible)
	parts.actor.free()
	var woman := SurvivorParts.create("female")
	woman.set_look({}, full)
	assert_false(SurvivorParts.visible_names("female", {}, 1.0).has("beard_stubble"), "no beard for women")
	for node: MeshInstance3D in woman.actor._parts:
		assert_false(str(node.name).begins_with("beard_") and node.visible)
	woman.actor.free()


func test_wear_shader_values_follow_the_surfaces_and_reset() -> void:
	var marks := SurvivorGrooming.no_marks()
	marks[0] = SurvivorGrooming.MARK_BLEEDING
	marks[1] = 2
	marks[4] = SurvivorGrooming.MARK_CLOSED
	marks[9] = SurvivorGrooming.MARK_BRUISE
	var dirty := _wear(0, 0, SurvivorGrooming.SOIL_STEPS / 2, marks)
	for sex: String in ["male", "female"]:
		var parts := SurvivorParts.create(sex)
		var look := {"outer": "none", "top": "tee", "bottom": "shorts", "gloves": "work", "shoes": "sneakers"}
		parts.set_look(look, {})
		var untouched: Dictionary = {}
		for node: MeshInstance3D in parts.actor._parts:
			untouched[str(node.name)] = node.material_override
		assert_null(_part(parts, "shoes_sneakers").material_override, sex + " clean shoes keep the model material")
		parts.set_look(look, dirty)
		for node: MeshInstance3D in parts.actor._parts:
			var id := str(node.name)
			if not node.visible:
				continue
			var expected := 1 if SurvivorParts.WEAR_SKIN.has(id) else (2 if SurvivorParts.WEAR_CLOTH.has(id) else 0)
			var mat := node.material_override as ShaderMaterial
			if expected == 0:
				assert_eq(node.material_override, untouched[id], sex + id + " shows no wear")
				continue
			assert_not_null(mat, sex + id)
			assert_eq(int(mat.get_shader_parameter("wear_surface")), expected, sex + id)
			assert_true(is_equal_approx(float(mat.get_shader_parameter("soil")), 0.5), sex + id)
			assert_eq(mat.get_shader_parameter("marks_upper"), Vector4(2.0, 0.5, 0.0, 0.0), sex + id)
			assert_eq(mat.get_shader_parameter("marks_limbs"), Vector4(-2.0, 0.0, 0.0, 0.0), sex + id)
			assert_eq(mat.get_shader_parameter("marks_feet"), Vector2(0.0, -1.0), sex + id)
		# Washed and healed: the earlier materials come back, cached ones reset.
		parts.set_look(look, {})
		for node: MeshInstance3D in parts.actor._parts:
			var id := str(node.name)
			if node.visible:
				assert_eq(node.material_override, untouched[id], sex + id + " restored")
			var mat := node.material_override as ShaderMaterial
			if mat != null:
				assert_eq(int(mat.get_shader_parameter("wear_surface")), 0, sex + id)
				assert_eq(float(mat.get_shader_parameter("soil")), 0.0, sex + id)
		# Another outfit keeps the wear (the document is kept apart).
		parts.set_look({"outer": "original"}, dirty)
		var coat := _part(parts, "outer_original").material_override as ShaderMaterial
		assert_eq(int(coat.get_shader_parameter("wear_surface")), 2, sex)
		# A malformed document shows a clean survivor.
		parts.set_look({"outer": "original"}, {"hair": 99})
		var after := _part(parts, "outer_original").material_override as ShaderMaterial
		assert_true(after == null or int(after.get_shader_parameter("wear_surface")) == 0, sex + " bad document")
		parts.actor.free()


func test_grooming_hint_and_results_are_korean_and_follow_the_keys() -> void:
	var settings := ClientPresentationSettings.new()
	assert_eq(ClientPresentationFormatter.grooming_hint_line({}, settings), "", "a clean survivor gets no hint")
	var grown := _wear(1, 0)
	assert_eq(ClientPresentationFormatter.grooming_hint_line(grown, settings), "몸단장: 다듬기 ; 키 / 씻기 ' 키")
	settings.trim_key = KEY_F9
	assert_true(ClientPresentationFormatter.grooming_hint_line(_wear(0, 0, 1), settings).contains("F9"), "a rebound key shows")
	assert_eq(ClientPresentationFormatter.format_wardrobe_result(CharacterNetModule.ACTION_TRIM, true, ""), "원래 길이로 다듬었습니다", "the same words for women and men")
	assert_false(KeyBindingCatalog.label_of("trim_key").contains("수염"), "the key label fits women too")
	assert_eq(ClientPresentationFormatter.format_wardrobe_result(CharacterNetModule.ACTION_WASH, true, ""), "먼지와 흙을 씻어 냈습니다")
	assert_eq(ClientPresentationFormatter.format_wardrobe_result(CharacterNetModule.ACTION_WASH, false, GroomingService.REASON_NOTHING_TO_WASH), "씻기 거부: 씻을 먼지나 흙이 없습니다")
	assert_eq(ClientPresentationFormatter.format_wardrobe_result(CharacterNetModule.ACTION_TRIM, false, "player_dead"), "다듬기 거부: 쓰러진 상태에서는 할 수 없습니다")
	assert_eq(ClientPresentationFormatter.format_wardrobe_result(CharacterNetModule.ACTION_WEAR, true, ""), "옷을 입었습니다", "wardrobe texts unchanged")
	# The default keys are free: no other key of the client uses them.
	var defaults := ClientPresentationSettings.new()
	var used: Array = defaults.assigned_keys().values()
	assert_eq(used.count(KEY_SEMICOLON), 1)
	assert_eq(used.count(KEY_APOSTROPHE), 1)
