extends TestCase
## P2-T9 (docs/00 ADR-015): pure client-side logic of the character
## creation screen and the placeholder look, no nodes: appearance -> capsule
## size and colour, the selection model of the screen (cycling, random),
## the texts of refusal reasons, when the screen opens, and the launch
## argument that creates a character without a screen.

const BASE_RADIUS: float = 0.4
const BASE_HEIGHT: float = 1.8
const FALLBACK: Color = Color(0.1, 0.2, 0.3, 1.0)
const EPSILON: float = 0.0001
const INFECTED_SKIN: Dictionary[String, Color] = {
	"workwear": Color("8b9178"), "suit": Color("a19883"), "patient": Color("b3b295"),
	"police": Color("87948a"), "firefighter": Color("8a7a68"), "student": Color("9baa91"),
	"delivery": Color("9a8b82"), "zombie": Color("899486"),
}


func _option(option_id: String, color: Color = Color.WHITE, scale: float = 1.0) -> AppearanceOption:
	var option: AppearanceOption = AppearanceOption.new()
	option.option_id = option_id
	option.display_name = "name of " + option_id
	option.color = color
	option.scale = scale
	return option


func _slot(slot_id: String, kind: String, role: String, options: Array[AppearanceOption], default_id: String, order: int) -> AppearanceSlot:
	var slot: AppearanceSlot = AppearanceSlot.new()
	slot.slot_id = slot_id
	slot.display_name = "name of " + slot_id
	slot.kind = kind
	slot.visual_role = role
	slot.options = options
	slot.default_option_id = default_id
	slot.sort_order = order
	return slot


func _catalog() -> AppearanceCatalog:
	var catalog: AppearanceCatalog = AppearanceCatalog.new()
	catalog.add(_slot("height", AppearanceSlot.KIND_SCALE, AppearanceSlot.ROLE_CAPSULE_HEIGHT, [_option("short", Color.WHITE, 0.9), _option("average"), _option("tall", Color.WHITE, 1.1)], "average", 10))
	catalog.add(_slot("body_type", AppearanceSlot.KIND_SCALE, AppearanceSlot.ROLE_CAPSULE_RADIUS, [_option("slim", Color.WHITE, 0.8), _option("average"), _option("heavy", Color.WHITE, 1.25)], "average", 20))
	catalog.add(_slot("hair_style", AppearanceSlot.KIND_STYLE, AppearanceSlot.ROLE_NONE, [_option("short"), _option("long"), _option("bald")], "short", 30))
	catalog.add(_slot("top_color", AppearanceSlot.KIND_COLOR, AppearanceSlot.ROLE_CAPSULE_COLOR, [_option("red", Color.RED), _option("green", Color.GREEN), _option("blue", Color.BLUE)], "blue", 40))
	return catalog


func _rules() -> CharacterRules:
	return CharacterRules.new(CharacterSettings.new(), _catalog())


func _look(selection: Dictionary) -> Dictionary:
	return CharacterCapsuleLook.build(_catalog(), selection, BASE_RADIUS, BASE_HEIGHT, FALLBACK)


# ------------------------------------------------------------ appearance -> capsule

func test_the_default_look_is_the_usual_capsule_in_the_default_colour() -> void:
	var look: Dictionary = _look(_catalog().default_selection())
	assert_true(absf(float(look[CharacterCapsuleLook.KEY_RADIUS]) - BASE_RADIUS) < EPSILON)
	assert_true(absf(float(look[CharacterCapsuleLook.KEY_HEIGHT]) - BASE_HEIGHT) < EPSILON)
	assert_eq(look[CharacterCapsuleLook.KEY_COLOR], Color.BLUE)


func test_top_colour_height_and_body_type_show_on_the_capsule() -> void:
	var look: Dictionary = _look({"height": "tall", "body_type": "heavy", "hair_style": "bald", "top_color": "red"})
	assert_eq(look[CharacterCapsuleLook.KEY_COLOR], Color.RED, "the top colour is the capsule colour")
	assert_true(absf(float(look[CharacterCapsuleLook.KEY_HEIGHT]) - BASE_HEIGHT * 1.1) < EPSILON, "height scales the capsule height")
	assert_true(absf(float(look[CharacterCapsuleLook.KEY_RADIUS]) - BASE_RADIUS * 1.25) < EPSILON, "body type scales the radius")
	var small: Dictionary = _look({"height": "short", "body_type": "slim", "hair_style": "long", "top_color": "green"})
	assert_true(float(small[CharacterCapsuleLook.KEY_HEIGHT]) < BASE_HEIGHT and float(small[CharacterCapsuleLook.KEY_RADIUS]) < BASE_RADIUS)
	# A slot without a visual role changes nothing that is drawn.
	assert_eq(_look({"height": "tall", "body_type": "heavy", "hair_style": "short", "top_color": "red"}), look)


func test_an_unknown_or_missing_selection_falls_back_to_the_base_capsule() -> void:
	var look: Dictionary = _look({})
	assert_eq(look[CharacterCapsuleLook.KEY_COLOR], FALLBACK, "no row yet: the caller's colour")
	assert_true(absf(float(look[CharacterCapsuleLook.KEY_RADIUS]) - BASE_RADIUS) < EPSILON)
	assert_true(absf(float(look[CharacterCapsuleLook.KEY_HEIGHT]) - BASE_HEIGHT) < EPSILON)
	var broken: Dictionary = _look({"height": "gigantic", "body_type": 7, "top_color": "ultraviolet"})
	assert_eq(broken, look, "ids this client does not know are ignored")
	# No appearance data at all.
	var bare: Dictionary = CharacterCapsuleLook.build(AppearanceCatalog.new(), {"top_color": "red"}, BASE_RADIUS, BASE_HEIGHT, FALLBACK)
	assert_eq(bare, look)


func test_the_capsule_stays_a_valid_capsule() -> void:
	# The widest body on the shortest height: a capsule is at least as high as
	# it is wide.
	var catalog: AppearanceCatalog = AppearanceCatalog.new()
	catalog.add(_slot("height", AppearanceSlot.KIND_SCALE, AppearanceSlot.ROLE_CAPSULE_HEIGHT, [_option("flat", Color.WHITE, 0.25)], "flat", 10))
	catalog.add(_slot("body_type", AppearanceSlot.KIND_SCALE, AppearanceSlot.ROLE_CAPSULE_RADIUS, [_option("round", Color.WHITE, 4.0)], "round", 20))
	var look: Dictionary = CharacterCapsuleLook.build(catalog, catalog.default_selection(), BASE_RADIUS, BASE_HEIGHT, FALLBACK)
	assert_true(float(look[CharacterCapsuleLook.KEY_HEIGHT]) >= 2.0 * float(look[CharacterCapsuleLook.KEY_RADIUS]) - EPSILON)


func test_every_shipped_selection_gives_a_valid_capsule() -> void:
	var catalog: AppearanceCatalog = AppearanceCatalog.load_directory()
	var settings: CameraSettings = CameraSettings.load_or_default()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9
	var colors: Dictionary = {}
	var heights: Dictionary = {}
	var radii: Dictionary = {}
	for round_index: int in range(200):
		var look: Dictionary = CharacterCapsuleLook.build(catalog, catalog.random_selection(rng), settings.capsule_radius_m, settings.capsule_height_m, FALLBACK)
		var radius: float = float(look[CharacterCapsuleLook.KEY_RADIUS])
		var height: float = float(look[CharacterCapsuleLook.KEY_HEIGHT])
		if radius <= 0.0 or height < radius * 2.0:
			fail("invalid capsule %s" % str(look))
			return
		colors[look[CharacterCapsuleLook.KEY_COLOR]] = true
		heights[snappedf(height, 0.001)] = true
		radii[snappedf(radius, 0.001)] = true
	assert_true(colors.size() >= 8, "top colours are visible (%d)" % colors.size())
	assert_true(heights.size() >= 4, "heights are visible (%d)" % heights.size())
	assert_true(radii.size() >= 4, "body types are visible (%d)" % radii.size())
	assert_false(colors.has(FALLBACK))


# ------------------------------------------------------------ the selection model of the screen

func test_the_model_starts_with_the_default_selection() -> void:
	var model: CharacterCreationModel = CharacterCreationModel.new(_rules())
	assert_eq(model.selection(), _catalog().default_selection())
	assert_eq(model.option_id("top_color"), "blue")
	assert_eq(model.option("top_color").color, Color.BLUE)
	assert_eq(model.option_id("no_such_slot"), "")
	assert_null(model.option("no_such_slot"))
	# The model hands out copies.
	model.selection()["top_color"] = "red"
	assert_eq(model.option_id("top_color"), "blue")


func test_cycling_walks_the_options_of_a_slot_and_wraps() -> void:
	var model: CharacterCreationModel = CharacterCreationModel.new(_rules())
	assert_eq(model.cycle("top_color", 1), "red", "after the last option comes the first")
	assert_eq(model.cycle("top_color", 1), "green")
	assert_eq(model.cycle("top_color", 1), "blue")
	assert_eq(model.cycle("top_color", -1), "green")
	assert_eq(model.cycle("top_color", -1), "red")
	assert_eq(model.cycle("top_color", -1), "blue", "before the first comes the last")
	assert_eq(model.cycle("top_color", 7), "red", "any step wraps")
	assert_eq(model.cycle("no_such_slot", 1), "")
	assert_eq(model.option_id("hair_style"), "short", "other slots are untouched")
	assert_true(_catalog().is_complete_selection(model.selection()))


func test_selecting_randomising_and_resetting() -> void:
	var model: CharacterCreationModel = CharacterCreationModel.new(_rules())
	assert_true(model.select("hair_style", "bald"))
	assert_false(model.select("hair_style", "mohawk"), "only options of the slot")
	assert_false(model.select("tail", "long"))
	assert_eq(model.option_id("hair_style"), "bald")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	var seen: Dictionary = {}
	for round_index: int in range(60):
		model.randomize_selection(rng)
		if not _catalog().is_complete_selection(model.selection()):
			fail("a random selection must be valid: %s" % str(model.selection()))
			return
		seen[str(model.selection())] = true
	assert_true(seen.size() > 10, "the random button gives different looks (%d)" % seen.size())
	model.reset()
	assert_eq(model.selection(), _catalog().default_selection())


func test_beard_is_cleared_on_selection_and_cycling_and_stays_cleared() -> void:
	var model := CharacterCreationModel.new(CharacterRules.new(CharacterSettings.new(), AppearanceCatalog.load_directory()))
	assert_true(model.select("beard", "full"))
	assert_true(model.select("sex", "female"))
	assert_eq(model.option_id("beard"), AppearanceCatalog.NO_BEARD)
	assert_false(model.is_slot_visible("beard"))
	assert_true(model.check("김철수").ok)
	assert_false(model.select("beard", "mustache"))
	assert_eq(model.cycle("beard", -1), AppearanceCatalog.NO_BEARD)
	assert_true(model.check("김철수").ok)
	assert_eq(model.cycle("sex", -1), "male")
	assert_true(model.is_slot_visible("beard"))
	assert_eq(model.option_id("beard"), AppearanceCatalog.NO_BEARD)
	assert_eq(model.cycle("beard", 1), "stubble")
	assert_true(model.check("김철수").ok)
	assert_eq(model.cycle("sex", 1), "female")
	assert_true(model.select("sex", "male"))
	assert_eq(model.option_id("beard"), AppearanceCatalog.NO_BEARD)
	assert_true(model.check("김철수").ok)


func test_random_creation_looks_pass_the_server_check_across_seeds() -> void:
	var model := CharacterCreationModel.new(CharacterRules.new(CharacterSettings.new(), AppearanceCatalog.load_directory()))
	var rng := RandomNumberGenerator.new()
	var saw_female: bool = false
	var saw_beard: bool = false
	for fixed_seed: int in [0, 1, 52, 20261216]:
		rng.seed = fixed_seed
		for sample: int in 32:
			model.randomize_selection(rng)
			var result := model.check("김철수")
			assert_true(result.ok, "seed %d sample %d: %s" % [fixed_seed, sample, result.reason])
			assert_eq(result.event.get("appearance"), model.selection())
			if model.option_id("sex") == "female":
				saw_female = true
				assert_eq(model.option_id("beard"), AppearanceCatalog.NO_BEARD)
			elif model.option_id("beard") != AppearanceCatalog.NO_BEARD:
				saw_beard = true
	assert_true(saw_female and saw_beard)


func test_the_model_checks_a_name_with_the_rules_of_the_server() -> void:
	var model: CharacterCreationModel = CharacterCreationModel.new(_rules())
	model.select("top_color", "red")
	var result: ActionResult = model.check("  Rick   Grimes ")
	assert_true(result.ok, result.reason)
	assert_eq(result.event["name"], "Rick Grimes")
	assert_eq(result.event["appearance"]["top_color"], "red")
	assert_eq(model.check("a").reason, CharacterNameRules.REASON_TOO_SHORT)
	assert_eq(model.check("al!ce").reason, CharacterNameRules.REASON_BAD_CHARACTERS)
	# The same answers as the server-side rules give.
	for raw: String in ["", "a", "al!ce", "x".repeat(40), "김철수", "Rick Grimes"]:
		assert_eq(model.check(raw).reason, _rules().check_request(raw, model.selection()).reason, "same rule: %s" % raw)


# ------------------------------------------------------------ texts and policy

func test_every_refusal_reason_has_a_text() -> void:
	var settings: CharacterSettings = CharacterSettings.new()
	var reasons: PackedStringArray = [
		CharacterNameRules.REASON_EMPTY, CharacterNameRules.REASON_TOO_SHORT, CharacterNameRules.REASON_TOO_LONG,
		CharacterNameRules.REASON_BAD_CHARACTERS, CharacterNameRules.REASON_BANNED, ServerWorld.REASON_NAME_TAKEN,
		AppearanceCatalog.REASON_UNKNOWN_SLOT, AppearanceCatalog.REASON_UNKNOWN_OPTION, AppearanceCatalog.REASON_TOO_LARGE,
		SurvivalService.REASON_CHARACTER_ALIVE, SurvivalService.REASON_RESPAWN_WAIT, NetworkService.RATE_LIMITED,
		CharacterNetModule.REASON_PAYLOAD_TOO_LARGE, IntentValidator.REASON_BAD_TYPE,
	]
	var texts: Dictionary = {}
	for reason: String in reasons:
		var text: String = ClientPresentationFormatter.format_creation_reason(reason, settings)
		assert_false(text.is_empty(), reason)
		assert_not_contains(text, reason, "a known reason is explained, not shown as a code")
		texts[text] = true
	assert_true(texts.size() >= 10, "different reasons read differently")
	assert_contains(ClientPresentationFormatter.format_creation_reason(CharacterNameRules.REASON_TOO_SHORT, settings), str(settings.name_min_length))
	assert_contains(ClientPresentationFormatter.format_creation_reason(CharacterNameRules.REASON_TOO_LONG, settings), str(settings.name_max_length))
	assert_contains(ClientPresentationFormatter.format_creation_reason("some_new_code", settings), "some_new_code", "an unknown code is shown as it is")
	assert_eq(ClientPresentationFormatter.format_creation_reason("", settings), "")
	var rule: String = ClientPresentationFormatter.format_name_rule(settings)
	assert_contains(rule, str(settings.name_min_length))
	assert_contains(rule, str(settings.name_max_length))


func test_the_hud_shows_the_name_of_the_local_character() -> void:
	var settings: ClientPresentationSettings = ClientPresentationSettings.new()
	var vitals: Dictionary = {
		"alive": true, "health": 80.0, "stamina": 50.0,
		"needs": {"hunger": "good", "thirst": "good", "fatigue": "good"},
		"wounds": [], "infection_stage": "none", "character_generation": 2, "resting": false,
	}
	assert_eq(ClientPresentationFormatter.build_survival_lines(vitals, settings)[0], "캐릭터 #2", "no name known: the generation alone, as before")
	vitals["character_name"] = "김철수"
	assert_eq(ClientPresentationFormatter.build_survival_lines(vitals, settings)[0], "김철수 | 캐릭터 #2")
	vitals["character_generation"] = 0
	assert_not_contains(ClientPresentationFormatter.build_survival_lines(vitals, settings)[0], "김철수", "nothing before the server told which character this is")
	assert_false(ClientPresentationFormatter.creation_hint(true).is_empty())
	assert_ne(ClientPresentationFormatter.creation_hint(true), ClientPresentationFormatter.creation_hint(false), "the first character and the one after a death read differently")


func test_the_screen_opens_only_when_the_player_must_create_a_character() -> void:
	assert_true(CharacterCreationScreen.should_open(true, false), "the server allows it and nothing creates automatically")
	assert_false(CharacterCreationScreen.should_open(false, false), "a living character, or the wait after a death")
	assert_false(CharacterCreationScreen.should_open(true, true), "--character-name creates without a screen")
	assert_false(CharacterCreationScreen.should_open(false, true))


func test_presentation_settings_carry_the_name_tag_tuning() -> void:
	var settings: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	assert_eq(settings.validate().size(), 0, "; ".join(settings.validate()))
	assert_true(settings.name_tag_margin_m > 0.0 and settings.name_tag_pixel_size > 0.0 and settings.name_tag_font_size > 0)
	var broken: ClientPresentationSettings = ClientPresentationSettings.new()
	broken.name_tag_pixel_size = 0.0
	assert_true(broken.validate().size() > 0)
	broken = ClientPresentationSettings.new()
	broken.name_tag_font_size = 0
	assert_true(broken.validate().size() > 0)
	assert_contains(settings.death_message, "새 캐릭터")
	assert_not_contains(settings.death_message, "부활")


# ------------------------------------------------------------ launch argument

func test_the_character_name_argument_is_parsed_for_clients() -> void:
	var config: LaunchConfig = LaunchConfig.parse(PackedStringArray(["--client", "--connect=127.0.0.1:24680", "--player-key=alice", "--character-name=Rick Grimes"]), false)
	assert_eq(config.errors.size(), 0, "; ".join(config.errors))
	assert_eq(config.character_name, "Rick Grimes")
	var korean: LaunchConfig = LaunchConfig.parse(PackedStringArray(["--client", "--character-name=김철수"]), false)
	assert_eq(korean.errors.size(), 0, "; ".join(korean.errors))
	assert_eq(korean.character_name, "김철수")
	assert_eq(LaunchConfig.parse(PackedStringArray(["--client"]), false).character_name, "", "no argument: the creation screen is used")
	assert_true(LaunchConfig.parse(PackedStringArray(["--client", "--character-name="]), false).errors.size() > 0, "an empty name is an error")
	assert_true(LaunchConfig.parse(PackedStringArray(["--client", "--character-name=" + "x".repeat(CharacterNameRules.HARD_MAX_LENGTH + 1)]), false).errors.size() > 0, "far too long")
	assert_true(LaunchConfig.parse(PackedStringArray(["--server", "--character-name=Rick"]), false).errors.size() > 0, "a server has no character")


func test_style_a_character_uses_selected_parts_and_private_materials() -> void:
	var actor: StyleAActor = StyleAActor.create("person")
	var other: StyleAActor = StyleAActor.create("person")
	assert_not_null(actor)
	assert_not_null(other)
	if actor == null or other == null:
		if actor != null:
			actor.free()
		if other != null:
			other.free()
		return
	tree.root.add_child(actor)
	tree.root.add_child(other)
	var catalog: AppearanceCatalog = AppearanceCatalog.load_directory()
	var selection: Dictionary = {"body_type": "heavy", "height": "tall", "hair_style": "afro",
		"top_color": "red", "bottom_color": "olive", "skin_tone": "tone_6", "hair_color": "auburn"}
	actor.apply_appearance(catalog, selection, BASE_HEIGHT, 0.6)
	other.apply_appearance(catalog, {"hair_style": "buzz"}, BASE_HEIGHT)
	assert_true(actor.scale.x > 1.0 and actor.scale.z > 1.0)
	assert_true(actor.scale.y > BASE_HEIGHT / StyleAActor.MODEL_HEIGHT_M)
	assert_true((actor.find_child("hair_curly", true, false) as Node3D).visible)
	assert_false((actor.find_child("hair_short", true, false) as Node3D).visible)
	assert_false((other.find_child("hair_curly", true, false) as Node3D).visible)
	var slots: Dictionary[String, String] = {"jacket": "top_color", "pants": "bottom_color", "skin": "skin_tone", "hair": "hair_color"}
	var matched: Dictionary[String, bool] = {}
	for node: Node in actor.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		for surface: int in range(part.mesh.get_surface_count()):
			var source: StandardMaterial3D = part.mesh.surface_get_material(surface) as StandardMaterial3D
			if not slots.has(source.resource_name):
				continue
			var slot_id: String = slots[source.resource_name]
			var expected: Color = catalog.get_slot(slot_id).get_option(selection[slot_id]).color
			expected.a = 0.6
			var override: StandardMaterial3D = part.get_surface_override_material(surface) as StandardMaterial3D
			assert_true(override.albedo_color.is_equal_approx(expected), slot_id)
			assert_eq(source.albedo_color.a, 1.0, "the shared model keeps its source material")
			matched[slot_id] = true
	assert_eq(matched.size(), 4)
	actor.free()
	other.free()


func test_style_a_appearance_hair_and_cap_at_both_distances() -> void:
	var actor: StyleAActor = StyleAActor.create("person", "guard", "security")
	assert_not_null(actor)
	if actor == null:
		return
	tree.root.add_child(actor)
	var catalog: AppearanceCatalog = AppearanceCatalog.load_directory()
	var parts: Dictionary = {"short": "short", "buzz": "buzz", "long": "long", "crop": "short", "parted": "medium", "afro": "curly"}
	for style: String in parts:
		actor.apply_appearance(catalog, {"hair_style": style}, BASE_HEIGHT)
		for prefix: String in ["", "lod_"]:
			var visible_hair: Array[String] = []
			for part: Node in actor.find_children(prefix + "hair_*", "MeshInstance3D", true, false):
				if (part as MeshInstance3D).visible:
					visible_hair.append(str(part.name))
			assert_eq(visible_hair, [prefix + "hair_" + parts[style]], style)
			var cap: Node3D = actor.find_child(prefix + "hat_cap", true, false) as Node3D
			assert_eq(cap.visible, style in ["short", "buzz", "crop"], style)
	actor.free()


func _style_a_triangles(part: MeshInstance3D) -> int:
	var count: int = 0
	for surface: int in range(part.mesh.get_surface_count()):
		var arrays: Array = part.mesh.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		count += indices.size()
	return int(count / 3.0)


func test_style_a_skin_stays_warm_on_each_tone_and_mesh() -> void:
	var catalog: AppearanceCatalog = AppearanceCatalog.load_directory()
	var tones: AppearanceSlot = catalog.get_slot("skin_tone")
	for asset: String in ["actors/person", "person"]:
		var actor: StyleAActor = StyleAActor._instantiate(asset, false)
		assert_not_null(actor, asset)
		if actor == null:
			continue
		var skin_surfaces: Dictionary[MeshInstance3D, int] = {}
		for node: Node in actor.find_children("*", "MeshInstance3D", true, false):
			var part: MeshInstance3D = node as MeshInstance3D
			for surface: int in range(part.mesh.get_surface_count()):
				var source: StandardMaterial3D = part.mesh.surface_get_material(surface) as StandardMaterial3D
				if source.resource_name != "skin":
					continue
				skin_surfaces[part] = surface
				assert_true(_style_a_is_skin(source.albedo_color), asset + ":" + part.name)
				if source.vertex_color_use_as_albedo and (part.mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR) != 0:
					var colors: PackedColorArray = part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
					var neutral: bool = colors.size() > 0
					for color: Color in colors:
						neutral = neutral and color.r >= 0.98 and color.g >= 0.98 and color.b >= 0.98
					assert_true(neutral, "cloth tint leaves skin vertices neutral: " + part.name)
		assert_true(skin_surfaces.size() >= (10 if asset == "actors/person" else 8), asset)
		for tone: AppearanceOption in tones.options:
			actor.apply_appearance(catalog, {"skin_tone": tone.option_id}, BASE_HEIGHT)
			for part: MeshInstance3D in skin_surfaces:
				var active: StandardMaterial3D = part.get_active_material(skin_surfaces[part]) as StandardMaterial3D
				var label: String = "%s/%s/%s" % [asset, part.name, tone.option_id]
				assert_true(active.albedo_color.is_equal_approx(tone.color), label)
				assert_true(_style_a_is_skin(active.albedo_color), label)
		actor.free()


func _style_a_is_skin(color: Color) -> bool:
	return color.h > 0.03 and color.h < 0.12 and color.s >= 0.29 and color.s <= 0.71 and color.v >= 0.26 and color.v <= 0.96


func test_style_a_infected_each_have_skin_vertex_colors_at_both_distances() -> void:
	for variant: String in INFECTED_SKIN:
		var legacy: bool = variant == "zombie"
		var actor: StyleAActor = StyleAActor._instantiate(variant if legacy else "actors/" + variant, true)
		assert_not_null(actor, variant)
		if actor == null:
			continue
		# The Blender palette desaturates and darkens the source swatch before converting it to linear RGB.
		var swatch: Color = INFECTED_SKIN[variant]
		var gray: float = swatch.get_luminance()
		var expected: Color = (Color(gray, gray, gray).lerp(swatch, 0.78) * 0.93).srgb_to_linear()
		var name: String = "head" if legacy else "outfit"
		for prefix: String in ["", StyleAActor.LOD_PREFIX]:
			var node: MeshInstance3D = actor.find_child(prefix + name, true, false) as MeshInstance3D
			assert_not_null(node, variant + ":" + prefix + name)
			if node == null:
				continue
			var colors: PackedColorArray = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var count: int = 0
			for vertex: Color in colors:
				if absf(vertex.r - expected.r) < 0.009 and absf(vertex.g - expected.g) < 0.009 and absf(vertex.b - expected.b) < 0.009:
					count += 1
			assert_true(count >= 75, "%s/%s skin vertices: %d" % [variant, node.name, count])
		actor.free()


func test_style_a_prone_extends_all_shoes_and_resets_on_standing() -> void:
	for asset: String in ["actors/person", "person"]:
		var actor: StyleAActor = StyleAActor._instantiate(asset, false)
		assert_not_null(actor, asset)
		if actor == null:
			continue
		tree.root.add_child(actor)
		var shoes: Dictionary[MeshInstance3D, int] = {}
		var pattern: String = "*shoes_*" if asset == "actors/person" else "*leg_*"
		for node: Node in actor.find_children(pattern, "MeshInstance3D", true, false):
			var part: MeshInstance3D = node as MeshInstance3D
			var shape: int = part.find_blend_shape_by_name(StyleAActor.PRONE_FEET_SHAPE)
			assert_true(shape >= 0, part.name)
			if shape >= 0:
				shoes[part] = shape
		assert_eq(shoes.size(), 6 if asset == "actors/person" else 4, asset)
		actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, 5.0, StyleAActor.PRONE)
		for part: MeshInstance3D in shoes:
			assert_eq(part.get_blend_shape_value(shoes[part]), 1.0, part.name)
		actor.sync_pose(Vector3.ZERO, 0.0, 2, 20.0, 5.0)
		for part: MeshInstance3D in shoes:
			assert_eq(part.get_blend_shape_value(shoes[part]), 0.0, part.name)
		actor.free()


func test_style_a_lod_shares_rig_and_appearance_with_the_near_mesh() -> void:
	var actor: StyleAActor = StyleAActor.create("person")
	assert_not_null(actor)
	if actor == null:
		return
	tree.root.add_child(actor)
	var catalog: AppearanceCatalog = AppearanceCatalog.load_directory()
	actor.apply_appearance(catalog, {"hair_style": "long", "top_color": "brown"}, BASE_HEIGHT, 0.55)
	var counts: Dictionary[String, int] = {}
	var hat_hair_triangles: int = 0
	for node: Node in actor.find_children("lod_*", "MeshInstance3D", true, false):
		var far: MeshInstance3D = node as MeshInstance3D
		var near: MeshInstance3D = actor.find_child(str(far.name).trim_prefix(StyleAActor.LOD_PREFIX), true, false) as MeshInstance3D
		assert_not_null(near, str(far.name))
		if near == null:
			continue
		assert_not_null(far.skin, str(far.name))
		assert_eq(near.skeleton, far.skeleton)
		assert_eq(near.custom_aabb, far.custom_aabb)
		assert_eq(near.visibility_range_end, StyleAModels.actor_lod_distance_m())
		assert_eq(far.visibility_range_begin, near.visibility_range_end)
		assert_eq(far.visible, near.visible, str(near.name))
		var near_count: int = _style_a_triangles(near)
		var far_count: int = _style_a_triangles(far)
		assert_true(far_count > 0 and far_count < near_count * 0.5, str(far.name))
		var slot: String = str(near.name).get_slice("_", 0)
		counts[slot] = maxi(near_count, counts.get(slot, 0))
		if slot == "hair" and StyleAActor.HAT_HAIR.has(str(near.name).trim_prefix("hair_")):
			hat_hair_triangles = maxi(hat_hair_triangles, near_count)
		if slot == "top":
			var tinted: bool = false
			for surface: int in range(far.mesh.get_surface_count()):
				var source: Material = far.mesh.surface_get_material(surface)
				var material: StandardMaterial3D = far.get_surface_override_material(surface) as StandardMaterial3D
				if source.resource_name == "jacket" and material != null:
					tinted = is_equal_approx(material.albedo_color.a, 0.55)
			assert_true(tinted, str(far.name))
	assert_eq(counts.size(), 7)
	var body_triangles: int = 0
	for slot: String in ["head", "hands", "top", "bottom", "shoes"]:
		body_triangles += counts.get(slot, 0)
	var uncovered: int = counts.get("hair", 0)
	var covered: int = counts.get("hat", 0) + hat_hair_triangles
	assert_true(body_triangles + maxi(uncovered, covered) <= 6000, "the heaviest wearable combination fits the triangle budget")
	actor.free()


func test_style_a_actor_plays_snapshot_motion_attack_and_lying_pose() -> void:
	for asset: String in ["person", "zombie"]:
		var actor: StyleAActor = StyleAActor.create(asset)
		assert_not_null(actor, asset)
		if actor == null:
			continue
		tree.root.add_child(actor)
		var animation: AnimationPlayer = actor.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var skeleton: Skeleton3D = actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		assert_eq(skeleton.get_bone_count(), 12 if asset == "person" else 11)
		actor.sync_pose(Vector3.ZERO, 0, 1, 20.0, 5.0)
		assert_eq(animation.assigned_animation, StyleAActor.IDLE)
		actor.sync_pose(Vector3.RIGHT * 0.2, 0, 2, 20.0, 5.0)
		assert_eq(animation.assigned_animation, StyleAActor.WALK)
		actor.sync_pose(Vector3.RIGHT * 0.5, 0, 3, 20.0, 5.0)
		var locomotion: StringName = StyleAActor.RUN if asset == "person" else StyleAActor.WALK
		assert_eq(animation.assigned_animation, locomotion)
		assert_eq(animation.get_animation(locomotion).loop_mode, Animation.LOOP_LINEAR)
		var attack: StringName = StyleAActor.SWING if asset == "person" else StyleAActor.ATTACK
		actor.play_attack(attack, 0.9)
		assert_eq(animation.assigned_animation, attack)
		assert_true(is_equal_approx(actor.rotation.y, PI + 0.9))
		animation.advance(animation.get_animation(attack).length + 0.1)
		assert_eq(animation.assigned_animation, locomotion)
		actor.sync_pose(Vector3.RIGHT * 0.5, 0, 4, 20.0, 5.0, StyleAActor.LIE)
		animation.advance(0.2)
		assert_eq(animation.assigned_animation, StyleAActor.LIE)
		var root_bone: int = skeleton.find_bone("b_root")
		assert_true(root_bone >= 0)
		assert_true(absf(skeleton.get_bone_pose_rotation(root_bone).get_angle()) > 1.0, "the lying keyframes rotate the skeleton")
		actor.play_attack(attack, 0.1)
		assert_eq(animation.assigned_animation, StyleAActor.LIE)
		if asset == "person":
			actor.sync_pose(Vector3.ZERO, 0.0, 5, 20.0, 5.0, StyleAActor.PRONE)
			animation.advance(0.2)
			assert_eq(animation.assigned_animation, StyleAActor.PRONE)
			assert_true(skeleton.get_bone_pose_position(root_bone).y < 0.30, "the prone clip stays near the ground")
		actor.free()


func test_style_a_zombies_use_all_seven_stable_outfits() -> void:
	var ids: Dictionary[int, String] = {}
	for index: int in range(100):
		var zombie_id: String = "zombie_%06d" % index
		var variant: int = CharacterCapsuleLook.cosmetic_index(zombie_id, "zombie", StyleAActor.ZOMBIE_VARIANTS.size())
		ids[variant] = zombie_id
	assert_eq(ids.size(), 7, "sequential IDs select every outfit")
	for index: int in ids:
		var actor: StyleAActor = StyleAActor.create("zombie", ids[index])
		assert_not_null(actor)
		if actor == null:
			continue
		var expected: String = "/%s.glb" % StyleAActor.ZOMBIE_VARIANTS[index]
		assert_true(actor.get_child(0).scene_file_path.ends_with(expected), expected)
		var outfit: MeshInstance3D = actor.find_child("outfit", true, false) as MeshInstance3D
		assert_not_null(outfit)
		if outfit != null:
			assert_eq(outfit.mesh.get_surface_count(), 1)
			assert_true((outfit.mesh.surface_get_material(0) as StandardMaterial3D).vertex_color_use_as_albedo)
			var far: MeshInstance3D = actor.find_child("lod_outfit", true, false) as MeshInstance3D
			assert_not_null(far)
			if far != null:
				assert_not_null(far.skin)
				assert_eq(outfit.skeleton, far.skeleton)
				assert_eq(outfit.visibility_range_end, far.visibility_range_begin)
				assert_eq(far.mesh.get_surface_count(), 1)
				assert_true((far.mesh.surface_get_material(0) as StandardMaterial3D).vertex_color_use_as_albedo)
				assert_true(_style_a_triangles(outfit) <= 6000)
				assert_true(_style_a_triangles(far) >= 1000 and _style_a_triangles(far) <= 1900)
		actor.free()
	var id: String = ids.get(0, "zombie_000000")
	var first: StyleAActor = StyleAActor.create("zombie", id)
	var again: StyleAActor = StyleAActor.create("zombie", id)
	assert_not_null(first)
	assert_not_null(again)
	if first != null and again != null:
		assert_eq(first.get_child(0).scene_file_path, again.get_child(0).scene_file_path)
	if first != null:
		first.free()
	if again != null:
		again.free()


func test_style_a_person_shows_one_cosmetic_per_slot() -> void:
	var player_id: String = "player_000012"
	var first: StyleAActor = StyleAActor.create("person", player_id)
	var again: StyleAActor = StyleAActor.create("person", player_id)
	assert_not_null(first)
	assert_not_null(again)
	if first != null and again != null:
		for prefix: String in ["top_", "bottom_", "shoes_", "hat_"]:
			var active: Array[Node] = first.find_children(prefix + "*", "MeshInstance3D", true, false).filter(func(part: MeshInstance3D) -> bool: return part.visible)
			var repeated: Array[Node] = again.find_children(prefix + "*", "MeshInstance3D", true, false).filter(func(part: MeshInstance3D) -> bool: return part.visible)
			assert_eq(active.size(), repeated.size())
			if prefix != "hat_":
				assert_eq(active.size(), 1, prefix)
			if not active.is_empty() and not repeated.is_empty():
				assert_eq(active[0].name, repeated[0].name, prefix)
	if first != null:
		first.free()
	if again != null:
		again.free()


func test_style_a_displays_a_confirmed_weapon_only_during_its_swing() -> void:
	var actor: StyleAActor = StyleAActor.create("person", "player_000001")
	assert_not_null(actor)
	if actor == null:
		return
	tree.root.add_child(actor)
	var animation: AnimationPlayer = actor.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeleton: Skeleton3D = actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	assert_not_null(animation)
	assert_not_null(skeleton)
	actor.sync_pose(Vector3.ZERO, 0.0, 1, 20.0, 5.0)
	actor.play_attack(StyleAActor.SWING, 0.0, "melee_wooden_bat")
	var attachment: BoneAttachment3D = actor.find_child(StyleAActor.WEAPON_ATTACHMENT_NAME, true, false) as BoneAttachment3D
	var weapon: Node3D = actor.find_child(StyleAActor.WEAPON_MODEL_NAME, true, false) as Node3D
	assert_not_null(attachment)
	assert_not_null(weapon)
	if attachment != null and weapon != null:
		var hand: int = skeleton.find_bone(StyleAActor.RIGHT_HAND_BONE)
		assert_true(hand >= 0)
		assert_eq(attachment.bone_idx, hand)
		assert_eq(skeleton.get_bone_name(skeleton.get_bone_parent(hand)), "b_forearm_r")
		assert_true(skeleton.get_bone_global_rest(hand).origin.x < 0.0, "an actor facing +Z has its right hand at -X")
		assert_true(weapon.global_position.distance_to(attachment.global_position) < 0.5)
	animation.advance(animation.get_animation(StyleAActor.SWING).length + 0.1)
	assert_null(actor.find_child(StyleAActor.WEAPON_MODEL_NAME, true, false))
	actor.play_attack(StyleAActor.SWING, 0.0, "unarmed")
	assert_null(actor.find_child(StyleAActor.WEAPON_MODEL_NAME, true, false))
	actor.play_attack(StyleAActor.SWING, 0.0, "dev_melee_pipe")
	assert_not_null(actor.find_child(StyleAActor.WEAPON_MODEL_NAME, true, false))
	actor.sync_pose(Vector3.ZERO, 0.0, 2, 20.0, 5.0, StyleAActor.LIE)
	assert_null(actor.find_child(StyleAActor.WEAPON_MODEL_NAME, true, false))
	actor.free()


func test_actor_model_set_defaults_to_style_a_and_rejects_unknown_names() -> void:
	var settings: ClientPresentationSettings = ClientPresentationSettings.new()
	assert_eq(settings.actor_model_set, ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A)
	assert_eq(ClientPresentationSettings.load_or_default().actor_model_set, ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A)
	assert_true(settings.validate().is_empty())
	settings.actor_model_set = "photo"
	assert_false(settings.validate().is_empty())
	StyleAModels.use_actor_model_set("photo")
	assert_eq(StyleAModels.actor_model_set(), ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A)
	assert_null(StyleAModels.pilot_actor_scene_for("person"))


## Keep the original pilot's two-LOD asset budgets covered even though the
## live person now uses the modular GLB (modular_character_presentation_test).
func test_realpilot_set_runs_on_the_style_a_actor_code() -> void:
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	for asset: String in ["person", "zombie"]:
		var actor: StyleAActor
		if asset == "person":
			var original := load(StyleAModels.PILOT_DIRECTORY + "person.glb") as PackedScene
			actor = StyleAActor._instantiate_scene(original, false)
		else:
			actor = StyleAActor.create(asset, "pilot_test")
		assert_not_null(actor, asset)
		if actor == null:
			continue
		tree.root.add_child(actor)
		var near: MeshInstance3D = actor.find_child("body", true, false) as MeshInstance3D
		var far: MeshInstance3D = actor.find_child("lod_body", true, false) as MeshInstance3D
		assert_not_null(near, asset)
		assert_not_null(far, asset)
		if near == null or far == null:
			actor.free()
			continue
		assert_true(_style_a_triangles(near) <= 15000, "%s near %d" % [asset, _style_a_triangles(near)])
		assert_true(_style_a_triangles(far) <= 3000, "%s far %d" % [asset, _style_a_triangles(far)])
		assert_eq(near.visibility_range_end, StyleAModels.actor_lod_distance_m())
		assert_eq(far.visibility_range_begin, near.visibility_range_end)
		assert_eq(near.skeleton, far.skeleton)
		assert_eq(near.mesh.get_surface_count(), 2, asset)
		for surface: int in range(near.mesh.get_surface_count()):
			var material: StandardMaterial3D = near.mesh.surface_get_material(surface) as StandardMaterial3D
			assert_not_null(material, asset)
			if material == null or material.albedo_texture == null:
				assert_true(false, "%s surface %d has no texture" % [asset, surface])
				continue
			assert_true(material.albedo_texture.get_width() <= 1024 and material.albedo_texture.get_height() <= 1024, asset)
		var player: AnimationPlayer = actor.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var clips: Array[StringName] = [StyleAActor.IDLE, StyleAActor.WALK, StyleAActor.RUN, StyleAActor.LIE, StyleAActor.HIT, &"die"]
		clips.append_array([StyleAActor.ATTACK, StyleAActor.CRAWL, &"bite"] if asset == "zombie" else [StyleAActor.SWING, StyleAActor.PRONE, StyleAActor.CRAWL, &"crouch_walk", &"pickup"])
		var skeleton: Skeleton3D = actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		assert_true(skeleton.find_bone("mixamorig_Hips") >= 0, asset)
		assert_true(skeleton.find_bone("mixamorig_RightHandIndex3") >= 0, asset)
		for clip: StringName in clips:
			assert_true(player.has_animation(clip), "%s %s" % [asset, clip])
		if asset == "person":
			actor.sync_pose(Vector3.ZERO, 0.0, 1, 30.0, 4.0)
			actor.play_attack(StyleAActor.SWING, 0.0, "melee_wooden_bat")
			var attachment: BoneAttachment3D = actor.find_child(StyleAActor.WEAPON_ATTACHMENT_NAME, true, false) as BoneAttachment3D
			assert_not_null(attachment)
			if attachment != null:
				assert_eq(attachment.bone_name, StyleAActor.RIGHT_HAND_BONE)
				assert_not_null(attachment.find_child(StyleAActor.WEAPON_MODEL_NAME, true, false))
		actor.free()
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A)
	var style_a: StyleAActor = StyleAActor.create("zombie", "pilot_test")
	assert_not_null(style_a)
	if style_a != null:
		assert_null(style_a.find_child("body", true, false))
		style_a.free()


## The motion-capture pilot matches its travel clips to the measured speed, runs
## from its own threshold, flinches on a hit and crawls while prone. Style A
## models have none of these clips and keep their timing.
func test_realpilot_motion_follows_speed_hits_and_prone_movement() -> void:
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	var zombie: StyleAActor = StyleAActor.create("zombie", "pilot_motion")
	var person: StyleAActor = StyleAActor.create("person", "pilot_motion")
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A)
	var plain: StyleAActor = StyleAActor.create("zombie", "pilot_motion")
	assert_not_null(zombie)
	assert_not_null(person)
	assert_not_null(plain)
	if zombie == null or person == null or plain == null:
		return
	for actor: StyleAActor in [zombie, person, plain]:
		tree.root.add_child(actor)
	var zombie_player: AnimationPlayer = zombie.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var person_player: AnimationPlayer = person.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var plain_player: AnimationPlayer = plain.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	# Zombies are synced with an infinite run threshold: 0.8 m/s shambles, 3.2 m/s runs.
	zombie.sync_pose(Vector3.ZERO, 0.0, 10, 30.0, INF)
	zombie.sync_pose(Vector3(0.0, 0.0, -0.8), 0.0, 40, 30.0, INF)
	assert_eq(str(zombie_player.assigned_animation), str(StyleAActor.WALK))
	assert_true(is_equal_approx(zombie_player.speed_scale, StyleAActor.PACE_MAX), str(zombie_player.speed_scale))
	zombie.sync_pose(Vector3(0.0, 0.0, -4.0), 0.0, 70, 30.0, INF)
	assert_eq(str(zombie_player.assigned_animation), str(StyleAActor.RUN))
	assert_true(is_equal_approx(zombie_player.speed_scale, 3.2 / 2.54), str(zombie_player.speed_scale))
	plain.sync_pose(Vector3.ZERO, 0.0, 10, 30.0, INF)
	plain.sync_pose(Vector3(0.0, 0.0, -3.2), 0.0, 40, 30.0, INF)
	assert_eq(str(plain_player.assigned_animation), str(StyleAActor.WALK))
	assert_eq(plain_player.speed_scale, 1.0)
	# A flash starts the flinch once. Style A has no such clip.
	var flash := StandardMaterial3D.new()
	zombie.set_combat_flash(flash)
	assert_eq(str(zombie_player.assigned_animation), str(StyleAActor.HIT))
	assert_eq(zombie_player.speed_scale, 1.0)
	zombie.set_combat_flash(null)
	plain.set_combat_flash(flash)
	assert_eq(str(plain_player.assigned_animation), str(StyleAActor.WALK))
	plain.set_combat_flash(null)
	# The fall still blends to the lying pose and ends on it.
	assert_true(zombie.begin_combat_fall(0.26))
	zombie.advance_combat_fall(0.26)
	zombie.finish_combat_fall()
	assert_eq(str(zombie_player.assigned_animation), str(StyleAActor.LIE))
	# Prone: crawl while the position changes, the prone pose once it stops.
	person.sync_pose(Vector3.ZERO, 0.0, 10, 30.0, 4.0, StyleAActor.PRONE)
	assert_eq(str(person_player.assigned_animation), str(StyleAActor.PRONE))
	person.sync_pose(Vector3(0.0, 0.0, -0.3), 0.0, 40, 30.0, 4.0, StyleAActor.PRONE)
	assert_eq(str(person_player.assigned_animation), str(StyleAActor.CRAWL))
	person._process(StyleAActor.MOVEMENT_HOLD_SEC + 0.01)
	assert_eq(str(person_player.assigned_animation), str(StyleAActor.PRONE))
	for actor: StyleAActor in [zombie, person, plain]:
		actor.free()
