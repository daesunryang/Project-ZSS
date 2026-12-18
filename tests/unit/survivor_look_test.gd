extends TestCase
## SurvivorLook (C plan stage 3A): the look definition shared by the review
## window, the creation screen and the server. Pure data, no models loaded.

const VIEW = preload("res://tests/capture_survivor_parts.gd")


## A document as it comes back from a JSON save (ints become floats).
func _through_json(document: Dictionary) -> Variant:
	return JSON.parse_string(JSON.stringify(document))


func _round_trip(sex: String, values: Dictionary) -> Dictionary:
	var made := SurvivorLook.from_values(sex, values)
	assert_true(made.ok, "%s %s -> %s" % [sex, values, made.reason])
	if not made.ok:
		return {}
	var loaded := SurvivorLook.check_document(_through_json(made.event["look"]))
	assert_true(loaded.ok, "reload " + loaded.reason)
	if not loaded.ok:
		return {}
	assert_eq(str(loaded.event["look"]), str(made.event["look"]))
	return SurvivorLook.to_values(loaded.event["look"])


func test_definition_matches_the_review_window_and_the_models() -> void:
	assert_eq(SurvivorLook.SLIDERS.size(), 26)
	assert_eq(SurvivorLook.FEATURES.size() + SurvivorLook.OUTFIT.size(), 20)
	var grouped: Array = []
	for group: Dictionary in VIEW.GROUPS:
		for title: String in group:
			grouped.append_array(group[title])
	grouped.sort()
	var keys := Array(SurvivorLook.keys())
	keys.sort()
	assert_eq(keys, grouped)
	var labels: Array = VIEW.LABELS.keys()
	labels.sort()
	assert_eq(keys, labels)
	for key: String in VIEW.OPTIONS:
		assert_eq(SurvivorLook.options_of(key), PackedStringArray(VIEW.OPTIONS[key].keys()), key)
		assert_false(SurvivorLook.SLIDERS.has(key), key)
	var one_sided: PackedStringArray = []
	for key: String in SurvivorLook.SLIDERS:
		assert_false(VIEW.OPTIONS.has(key), key)
		if SurvivorLook.SLIDERS[key] == 0.0:
			one_sided.append(key)
		else:
			assert_eq(SurvivorLook.SLIDERS[key], -1.0, key)
	one_sided.sort()
	var view_one_sided := VIEW.NONNEGATIVE.duplicate()
	view_one_sided.sort()
	var model_one_sided := SurvivorParts.ONE_SIDED.duplicate()
	model_one_sided.sort()
	assert_eq(one_sided, view_one_sided)
	assert_eq(one_sided, model_one_sided)
	for key: String in SurvivorLook.FEATURES:
		assert_false(SurvivorLook.OUTFIT.has(key), key)


func test_defaults_equal_the_scanned_model_for_each_sex() -> void:
	for sex: String in SurvivorLook.SEXES:
		var document := SurvivorLook.default_document(sex)
		var checked := SurvivorLook.check_document(document)
		assert_true(checked.ok, checked.reason)
		assert_eq(str(checked.event["look"]), str(document))
		# Every key present and at the value the models show when it is missing.
		var values := SurvivorLook.to_values(document)
		assert_eq(values.size(), 46)
		assert_eq(SurvivorParts.visible_names(sex, values), SurvivorParts.visible_names(sex, {}))
		for key: String in SurvivorLook.SLIDERS:
			assert_eq(values[key], 0.0, key)
		# Empty and partial requests fill the defaults (docs/15 P2-162).
		assert_eq(str(SurvivorLook.check_document({"sex": sex}).event["look"]), str(document))
		assert_eq(str(SurvivorLook.from_values(sex, {}).event["look"]), str(document))
	assert_eq(SurvivorLook.check_document({}).event["look"][SurvivorLook.KEY_SEX], "male")


func test_every_option_of_every_choice_round_trips() -> void:
	var accepted := 0
	for sex: String in SurvivorLook.SEXES:
		for key: String in SurvivorLook.FEATURES.keys() + SurvivorLook.OUTFIT.keys():
			for option: String in SurvivorLook.options_of(key):
				var values := {key: option}
				if key == "top" and option != "tee":
					values["outer"] = "none"
				var made := SurvivorLook.from_values(sex, values)
				if sex == "female" and key == "beard" and option != "none":
					assert_eq(made.reason, SurvivorLook.REASON_BEARD_NOT_ALLOWED, option)
					continue
				var back := _round_trip(sex, values)
				assert_eq(back.get(key), option, "%s %s" % [sex, key])
				accepted += 1
	# 2 sexes x 65 options, less the three female beards.
	assert_eq(accepted, 127)


func test_every_slider_step_round_trips_as_an_integer() -> void:
	for key: String in SurvivorLook.SLIDERS:
		var lowest := roundi(SurvivorLook.SLIDERS[key] * 100.0)
		for step: int in range(lowest, 101):
			var value := step / 100.0
			var made := SurvivorLook.from_values("female", {key: value})
			assert_true(made.ok, "%s %d" % [key, step])
			if not made.ok:
				continue
			var stored: Variant = made.event["look"]["base"][key]
			assert_eq(typeof(stored), TYPE_INT)
			assert_eq(stored, step)
			var loaded := SurvivorLook.check_document(_through_json(made.event["look"]))
			assert_true(loaded.ok)
			if loaded.ok:
				assert_eq(SurvivorLook.to_values(loaded.event["look"])[key], value, "%s %d" % [key, step])
	# What an HSlider with step 0.01 actually reports.
	var slider := HSlider.new()
	slider.min_value = -1.0
	slider.max_value = 1.0
	slider.step = 0.01
	for raw: float in [-0.67, 0.29, 0.335, 0.999, -0.004]:
		slider.value = raw
		var made := SurvivorLook.from_values("male", {"face_width": slider.value})
		assert_true(made.ok)
		assert_eq(made.event["look"]["base"]["face_width"], roundi(slider.value * 100.0))
	slider.free()


func test_extremes_and_the_review_window_values_round_trip() -> void:
	for sex: String in SurvivorLook.SEXES:
		for end: float in [-1.0, 1.0]:
			var values := {"hair": "long", "hair_color": "blond", "outer": "none", "top": "hoodie",
					"bottom": "shorts", "hat": "trail", "bag": "pack", "gloves": "work",
					"mask": "cloth", "glasses": "goggles", "neck": "scarf", "wrist": "watch", "ears": "stud"}
			for key: String in SurvivorLook.SLIDERS:
				values[key] = maxf(end, SurvivorLook.SLIDERS[key])
			var back := _round_trip(sex, values)
			for key: String in values:
				assert_eq(back[key], values[key], "%s %s" % [sex, key])
	# The values the review window holds after its documented edits.
	var edited := {"face_width": -0.67, "frame": 0.5, "beard": "stubble", "outer": "none",
			"top": "hoodie", "top_color": "blue", "bag": "pack", "hat": "beanie"}
	var back := _round_trip("male", edited)
	for key: String in edited:
		assert_eq(back[key], edited[key], key)
	# A beard stays remembered under the mask; the mask only hides it.
	var masked := _round_trip("male", {"beard": "full", "beard_color": "gray", "mask": "cloth"})
	assert_eq(masked["beard"], "full")
	assert_false(SurvivorParts.visible_names("male", masked).has("beard_full"))
	masked["mask"] = "none"
	assert_true(SurvivorParts.visible_names("male", masked).has("beard_full"))
	# Jacket over the tee, every top without the jacket.
	assert_true(SurvivorLook.from_values("male", {"outer": "original", "top": "tee"}).ok)
	for top: String in SurvivorLook.OUTFIT["top"]:
		assert_true(SurvivorLook.from_values("female", {"outer": "none", "top": top}).ok, top)
		if top != "tee":
			assert_eq(SurvivorLook.from_values("female", {"top": top}).reason, SurvivorLook.REASON_JACKET_NEEDS_TEE)


func test_malformed_documents_are_refused() -> void:
	var good := SurvivorLook.default_document("male")
	var cases: Array = [
		[null, SurvivorLook.REASON_BAD_TYPE],
		[[], SurvivorLook.REASON_BAD_TYPE],
		["male", SurvivorLook.REASON_BAD_TYPE],
		[{"sex": "male", "base": {}, "outfit": {}, "extra": 1}, SurvivorLook.REASON_TOO_LARGE],
		[{"skin": 0}, SurvivorLook.REASON_UNKNOWN_KEY],
		[{1: "male"}, SurvivorLook.REASON_BAD_TYPE],
		[{"sex": "other"}, SurvivorLook.REASON_UNKNOWN_SEX],
		[{"sex": ""}, SurvivorLook.REASON_UNKNOWN_SEX],
		[{"sex": 0}, SurvivorLook.REASON_BAD_TYPE],
		[{"sex": &"male"}, SurvivorLook.REASON_BAD_TYPE],
		[{"base": []}, SurvivorLook.REASON_BAD_TYPE],
		[{"outfit": "pack"}, SurvivorLook.REASON_BAD_TYPE],
		[{"base": {"tail": 0}}, SurvivorLook.REASON_UNKNOWN_KEY],
		[{"base": {"bag": "pack"}}, SurvivorLook.REASON_UNKNOWN_KEY],
		[{"outfit": {"hair": "long"}}, SurvivorLook.REASON_UNKNOWN_KEY],
		[{"outfit": {"skin": 0}}, SurvivorLook.REASON_UNKNOWN_KEY],
		[{"base": {7: 0}}, SurvivorLook.REASON_BAD_TYPE],
		[{"base": {"skin": 101}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"base": {"skin": -101}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"base": {"age": -1}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"base": {"fat": -100}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"base": {"skin": 50.5}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"base": {"skin": 1e300}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"base": {"skin": NAN}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"base": {"skin": INF}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"base": {"skin": -INF}}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"base": {"skin": "50"}}, SurvivorLook.REASON_BAD_TYPE],
		[{"base": {"skin": true}}, SurvivorLook.REASON_BAD_TYPE],
		[{"base": {"skin": null}}, SurvivorLook.REASON_BAD_TYPE],
		[{"base": {"hair": "bald"}}, SurvivorLook.REASON_UNKNOWN_OPTION],
		[{"base": {"hair": ""}}, SurvivorLook.REASON_UNKNOWN_OPTION],
		[{"base": {"hair": "Long"}}, SurvivorLook.REASON_UNKNOWN_OPTION],
		[{"base": {"hair": &"long"}}, SurvivorLook.REASON_BAD_TYPE],
		[{"base": {"hair": 1}}, SurvivorLook.REASON_BAD_TYPE],
		[{"outfit": {"top": "red"}}, SurvivorLook.REASON_UNKNOWN_OPTION],
		[{"outfit": {"top_color": "white"}}, SurvivorLook.REASON_UNKNOWN_OPTION],
		[{"outfit": {"outer": "original", "top": "hoodie"}}, SurvivorLook.REASON_JACKET_NEEDS_TEE],
		[{"sex": "female", "base": {"beard": "stubble"}}, SurvivorLook.REASON_BEARD_NOT_ALLOWED],
		[{"sex": "female", "base": {"beard": "full"}, "outfit": {"mask": "cloth"}}, SurvivorLook.REASON_BEARD_NOT_ALLOWED],
	]
	var oversized: Dictionary = (good["base"] as Dictionary).duplicate()
	oversized["extra"] = 0
	cases.append([{"base": oversized}, SurvivorLook.REASON_TOO_LARGE])
	for entry: Array in cases:
		var raw: Variant = entry[0]
		var before := str(raw)
		var result := SurvivorLook.check_document(raw)
		assert_false(result.ok, before)
		assert_eq(result.reason, entry[1], before)
		assert_eq(str(raw), before, "input unchanged")


func test_malformed_review_values_are_refused() -> void:
	var cases: Array = [
		[{"tail": 0.0}, SurvivorLook.REASON_UNKNOWN_KEY],
		[{"sex": "male"}, SurvivorLook.REASON_UNKNOWN_KEY],
		[{3: 0.0}, SurvivorLook.REASON_BAD_TYPE],
		[{"nose_width": 1.01}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"nose_width": -1.0001}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"freckles": -0.01}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"muscle": -0.5}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"jaw": NAN}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"jaw": INF}, SurvivorLook.REASON_OUT_OF_RANGE],
		[{"jaw": "0.5"}, SurvivorLook.REASON_BAD_TYPE],
		[{"top": "other"}, SurvivorLook.REASON_UNKNOWN_OPTION],
		[{"top": 2}, SurvivorLook.REASON_BAD_TYPE],
	]
	for entry: Array in cases:
		var result := SurvivorLook.from_values("male", entry[0])
		assert_false(result.ok, str(entry[0]))
		assert_eq(result.reason, entry[1], str(entry[0]))
		for key: Variant in (entry[0] as Dictionary):
			if typeof(key) == TYPE_STRING:
				assert_false(SurvivorLook.is_valid_value(key, (entry[0] as Dictionary)[key]), str(entry[0]))
	assert_eq(SurvivorLook.from_values("robot", {}).reason, SurvivorLook.REASON_UNKNOWN_SEX)
	assert_true(SurvivorLook.is_valid_value("age", 1))
	assert_true(SurvivorLook.is_valid_value("skin", -1.0))


func test_the_thirteen_slot_appearance_is_untouched() -> void:
	# 3A adds the detailed look beside the saved 13 slots; it does not replace them.
	var catalog := AppearanceCatalog.load_directory()
	assert_eq(catalog.size(), 13)
	var selection := catalog.default_selection()
	assert_true(catalog.check_selection(selection).ok)
	assert_true(catalog.is_complete_selection(selection))
	var saved := CharacterProfile.create("생존자", selection).to_dict()
	var restored := CharacterProfile.from_dict(_through_json(saved))
	assert_not_null(restored)
	if restored != null:
		assert_true(restored.appearance == selection, str(restored.appearance))  # JSON reorders keys
	assert_eq(SurvivorLook.REASON_BEARD_NOT_ALLOWED, CharacterRules.REASON_BEARD_NOT_ALLOWED)
