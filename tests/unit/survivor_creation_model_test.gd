extends TestCase
## C plan 3D: the creation screen's detailed survivor look, without nodes.
##   - the detailed look is the default and its sex drives the "sex" slot;
##   - each sex keeps its own edits, presets and reset work per sex;
##   - linked clothing rules and the beard rule never let an invalid look out;
##   - random looks are always valid and keep the sex;
##   - check() sends exactly look_document(), and the 13-slot path sends none;
##   - every SurvivorLook key has a Korean label, an option text and a tab.

const SEEDS: int = 60


func _model() -> CharacterCreationModel:
	return CharacterCreationModel.new(CharacterRules.new(CharacterSettings.load_or_default(), AppearanceCatalog.load_directory()))


func test_the_detailed_look_is_the_default_and_its_sex_drives_the_slot() -> void:
	var model := _model()
	assert_true(model.is_detail_enabled())
	assert_eq(model.look_sex(), "male")
	assert_eq(model.look_document(), SurvivorLook.default_document("male"), "untouched = the scanned survivor")
	assert_true(model.select_look_sex("female"))
	assert_eq(model.option_id("sex"), "female", "the 13-slot sex follows the preset")
	assert_eq(model.look_document()[SurvivorLook.KEY_SEX], "female")
	assert_false(model.select_look_sex("other"))
	assert_eq(model.look_sex(), "female")
	# The 13-slot path keeps its own sex row in step both ways.
	model.set_detail_enabled(false)
	assert_eq(model.look_document(), {}, "the 13-slot path sends no detailed look")
	assert_true(model.select("sex", "male"))
	model.set_detail_enabled(true)
	assert_eq(model.look_sex(), "male")


func test_each_sex_keeps_its_edits_and_reset_clears_only_the_current_one() -> void:
	var model := _model()
	assert_true(model.set_look_value("jaw", -0.4))
	assert_true(model.set_look_value("beard", "full"))
	model.select_look_sex("female")
	assert_eq(model.look_value("jaw"), 0.0, "the woman starts at her own default")
	assert_true(model.set_look_value("hair", "long"))
	model.select_look_sex("male")
	assert_eq(model.look_value("jaw"), -0.4)
	assert_eq(model.look_value("beard"), "full")
	model.reset_look()
	assert_eq(model.look_values(), {})
	model.select_look_sex("female")
	assert_eq(model.look_value("hair"), "long", "reset leaves the other preset alone")
	assert_eq(model.look_document()[SurvivorLook.KEY_BASE]["hair"], "long")


func test_values_out_of_range_beards_on_women_and_jacket_rules() -> void:
	var model := _model()
	for bad: Array in [["jaw", 1.5], ["age", -0.1], ["hair", "mohawk"], ["unknown", 0.0], ["jaw", "0.5"], ["height", NAN]]:
		assert_false(model.set_look_value(bad[0], bad[1]), "refused %s" % str(bad))
	assert_eq(model.look_values(), {}, "a refused value changes nothing")
	model.select_look_sex("female")
	assert_false(model.set_look_value("beard", "stubble"))
	assert_true(model.set_look_value("beard", "none"))
	# A top other than the tee takes the jacket off; the jacket brings the tee back.
	assert_true(model.set_look_value("top", "hoodie"))
	assert_eq(model.look_value("outer"), "none")
	assert_true(model.set_look_value("outer", "original"))
	assert_eq(model.look_value("top"), "tee")
	assert_true(SurvivorLook.check_document(model.look_document()).ok)
	# A man with a beard who switches to the woman preset does not carry it.
	model.select_look_sex("male")
	model.set_look_value("beard", "full")
	model.select_look_sex("female")
	assert_eq(model.look_document()[SurvivorLook.KEY_BASE]["beard"], "none")
	assert_eq(model.option_id("beard"), AppearanceCatalog.NO_BEARD, "the 13-slot beard is cleared for her too")


func test_random_looks_are_valid_and_keep_the_sex() -> void:
	var model := _model()
	var rng := RandomNumberGenerator.new()
	var seen: Dictionary = {}
	for index: int in SEEDS:
		rng.seed = 7000 + index
		var sex: String = SurvivorLook.SEXES[index % 2]
		model.select_look_sex(sex)
		model.randomize_look(rng)
		var document: Dictionary = model.look_document()
		assert_eq(document.get(SurvivorLook.KEY_SEX), sex)
		assert_true(SurvivorLook.check_document(document).ok, "seed %d" % index)
		for key: String in SurvivorLook.SLIDERS:
			var steps: int = int(document[SurvivorLook.KEY_BASE][key])
			assert_true(absf(steps) <= CharacterCreationModel.LOOK_RANDOM_SPAN * SurvivorLook.SLIDER_STEPS)
		seen[document[SurvivorLook.KEY_OUTFIT]["hat"]] = true
	assert_true(seen.size() > 1, "random picks more than one hat")


func test_check_sends_exactly_the_shown_look() -> void:
	var model := _model()
	model.select_look_sex("female")
	model.set_look_value("height", 0.37)
	model.set_look_value("hat", "trail")
	var checked: ActionResult = model.check("Mina")
	assert_true(checked.ok, checked.reason)
	assert_eq(checked.event[CharacterProfile.KEY_LOOK], model.look_document())
	assert_eq(checked.event[CharacterProfile.KEY_APPEARANCE]["sex"], "female")
	assert_eq(int(checked.event[CharacterProfile.KEY_LOOK][SurvivorLook.KEY_BASE]["height"]), 37)
	# What the preview shows is what every client shows after the server accepts it.
	assert_eq(SurvivorLook.to_values(checked.event[CharacterProfile.KEY_LOOK])["height"], 0.37)
	assert_true(CharacterRules.profile_of(checked).look == model.look_document())
	model.set_detail_enabled(false)
	checked = model.check("Mina")
	assert_true(checked.ok)
	assert_eq(checked.event[CharacterProfile.KEY_LOOK], {}, "the 13-slot path stays a 13-slot request")


func test_every_look_key_has_korean_labels_and_one_tab() -> void:
	var placed: Dictionary = {}
	for groups: Dictionary in SurvivorLookLabels.GROUPS:
		for title: String in groups:
			for key: String in groups[title]:
				assert_false(placed.has(key), "%s appears once" % key)
				placed[key] = true
	for key: String in SurvivorLook.keys():
		assert_true(placed.has(key), "%s has a tab" % key)
		assert_true(SurvivorLookLabels.LABELS.has(key), "%s has a label" % key)
		for option: String in SurvivorLook.options_of(key):
			assert_ne(SurvivorLookLabels.option_text(key, option), option, "%s/%s has a text" % [key, option])
	assert_eq(placed.size(), SurvivorLook.keys().size())
	assert_eq(SurvivorLookLabels.TABS.size(), SurvivorLookLabels.GROUPS.size())
	assert_true(SurvivorLookLabels.GROUPS[SurvivorLookLabels.CLOTHING_TAB].has("상의"))
	for sex: String in SurvivorLook.SEXES:
		assert_true(SurvivorLookLabels.SEX.has(sex))
