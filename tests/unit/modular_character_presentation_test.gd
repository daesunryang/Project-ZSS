extends TestCase
## Player and NPC appearance in realpilot. Always restore the caller's model set.

const COVER_PATH: String = "res://assets/models/realpilot/people/person_modular_cover.json"
const BASE_HEIGHT: float = 1.75
const SAMPLE_COUNT: int = 50
const ELDER: Dictionary = {
	"sex": "male", "age": "old", "face_shape": "square", "hair_style": "parted",
	"brow_style": "thick", "beard": "full", "glasses": "glasses", "body_type": "sturdy",
	"height": "very_tall", "skin_tone": "tone_8", "hair_color": "gray",
	"top_color": "red", "bottom_color": "olive",
}
var _previous_set: String


func before_each() -> void:
	_previous_set = StyleAModels.actor_model_set()
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)


func after_each() -> void:
	StyleAModels.use_actor_model_set(_previous_set)


func test_modular_clothing_matches_every_cover_and_style_a_alias() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COVER_PATH))
	var covers: Dictionary = data["covers"]
	assert_eq(covers.size(), ModularPersonLook.COVERS.size() * 2)
	for garment: String in ModularPersonLook.COVERS:
		for suffix: String in ["__m", "__f"]:
			var expected: Array = []
			for region: String in ModularPersonLook.COVERS[garment]:
				expected.append("body_" + region + suffix)
			assert_eq(covers[garment + suffix], expected, garment + suffix)
	var outfit := {"top": "vest", "bottom": "skirt", "shoes": "work_shoes", "hat": "beanie"}
	var parts := ModularPersonLook.parts_for({"sex": "female", "beard": "full"}, outfit)
	assert_eq(parts, PackedStringArray(["body_head__f", "hair_short__f", "brow_base__f",
		"top_tee__f", "bottom_shorts__f", "shoes_boots__f", "body_collar__f",
		"body_forearm__f", "body_shin__f"]))
	for top: String in ["scrubs", "apron", "security", "coveralls"]:
		outfit["top"] = top
		outfit["bottom"] = "pants"
		outfit["hat"] = "cap"
		parts = ModularPersonLook.parts_for(ELDER, outfit)
		var tee: bool = top in ["scrubs", "apron"]
		assert_true(parts.has("top_tee__m" if tee else "top_jacket__m"), top)
		assert_eq(parts.has("body_forearm__m"), tee)
		assert_true(parts.has("body_headaged__m") and parts.has("beard_full__m"))
		assert_false(parts.has("body_head__m") or parts.has("body_shin__m"))
		assert_false(parts.has("hat_cap__m") or parts.has("acc_mask__m"))
	assert_false(ModularPersonLook.parts_for({"beard": "none"}, outfit).has("beard_none__m"))


func test_modular_shape_combinations_and_palette_without_nodes() -> void:
	var builds := {
		"slim": {"body_thin": 1.0}, "lean": {"body_thin": 0.5}, "average": {},
		"athletic": {"body_muscle": 1.0}, "sturdy": {"body_heavy": 0.5, "body_muscle": 0.5},
		"heavy": {"body_heavy": 1.0},
	}
	for build: String in builds:
		assert_eq(ModularPersonLook.shapes_for({"body_type": build}), builds[build], build)
	assert_eq(ModularPersonLook.shapes_for(ELDER), {
		"age_old": 1.0, "face_square": 1.0, "body_heavy": 0.5, "body_muscle": 0.5})
	assert_eq(ModularPersonLook.shapes_for({"face_shape": "long", "age": "middle"}),
		{"face_long": 1.0, "age_middle": 1.0})
	assert_eq(ModularPersonLook.shapes_for({"face_shape": "base", "age": "young"}), {})
	var colors := ModularPersonLook.colors_for(AppearanceCatalog.load_directory(), ELDER, {})
	assert_eq(ModularPersonLook.surface_color("skin_aged", Color.WHITE, colors, 1.0, false), colors["skin_tone"])
	for id: String in ["eye", "shoes", "acc"]:
		assert_eq(ModularPersonLook.surface_color(id, Color.BLUE, colors, 1.0, false), Color.BLUE)


func _assert_shapes(part: MeshInstance3D, expected: Dictionary) -> void:
	var face_part: bool = str(part.name).get_slice("_", 0) in ["hair", "beard", "brow", "acc"] or str(part.name).begins_with("body_head")
	for key: String in ModularPersonLook.SHAPE_KEYS:
		var index: int = part.find_blend_shape_by_name(key)
		if key.begins_with("body_") or face_part:
			assert_true(index >= 0, str(part.name) + " " + key)
		if index >= 0:
			assert_eq(part.get_blend_shape_value(index), expected.get(key, 0.0), str(part.name) + " " + key)


func test_realpilot_character_keeps_only_selected_parts_and_tints_all_surfaces() -> void:
	var catalog := AppearanceCatalog.load_directory()
	var actor := StyleAActor.create("person", "elder", "security")
	assert_not_null(actor)
	if actor == null:
		return
	tree.root.add_child(actor)
	assert_true(actor.get_child(0).scene_file_path.ends_with("/people/person_modular.glb"))
	var original: Array[Node] = actor.find_children("*", "MeshInstance3D", true, false)
	assert_eq(original.size(), 64)
	var removed: Node = actor.find_child("acc_mask__m", true, false)
	assert_not_null(removed)
	actor.apply_appearance(catalog, ELDER, BASE_HEIGHT)
	assert_false(is_instance_valid(removed))
	assert_true(actor.scale.is_equal_approx(Vector3(1.0, 1.05, 1.0)))
	var names: PackedStringArray = ["acc_glasses__m", "beard_full__m", "body_collar__m",
		"body_headaged__m", "bottom_pants__m", "brow_thick__m", "hair_parted__m",
		"shoes_boots__m", "top_jacket__m"]
	var remaining: Array[Node] = actor.find_children("*", "MeshInstance3D", true, false)
	assert_eq(remaining.size(), names.size())
	var freed: int = 0
	for node: Variant in original:
		if not is_instance_valid(node):
			freed += 1
	assert_eq(freed, 55)
	var colors: Dictionary = {}
	for pair: Array in [["skin", "skin_tone"], ["skin_aged", "skin_tone"], ["hair", "hair_color"],
			["pants", "bottom_color"], ["jacket", "top_color"]]:
		colors[pair[0]] = catalog.get_slot(pair[1]).get_option(ELDER[pair[1]]).color
	var hair: Color = colors["hair"]
	colors["brow"] = hair.lerp(Color("826451"), 0.23).darkened(0.45 * hair.get_luminance())
	colors["beard"] = hair.lightened(0.25)
	var seen: Dictionary = {}
	for dead: bool in [false, true, false]:
		var alpha: float = 0.6 if dead else 1.0
		actor.apply_appearance(catalog, ELDER, BASE_HEIGHT, alpha, dead)
		for part: MeshInstance3D in remaining:
			assert_true(part.visible and names.has(str(part.name)), str(part.name))
			_assert_shapes(part, {"face_square": 1.0, "age_old": 1.0, "body_heavy": 0.5, "body_muscle": 0.5})
			for surface: int in part.mesh.get_surface_count():
				var source := part.mesh.surface_get_material(surface) as StandardMaterial3D
				var id: String = source.resource_name
				seen[id] = true
				var key: String = ModularPersonLook.material_key(str(part.name), id)
				var expected: Color = colors.get(key, source.albedo_color)
				if dead:
					expected = expected.darkened(0.35)
				expected.a *= alpha
				var active := part.get_active_material(surface) as StandardMaterial3D
				assert_true(active.albedo_color.is_equal_approx(expected), key)
				if id == "brow":
					assert_true(is_equal_approx(active.alpha_scissor_threshold, ModularPersonLook.BROW_ALPHA_SCISSOR if key == "brow" else source.alpha_scissor_threshold), key)
				assert_not_null(source.albedo_texture, id)
				assert_eq(source.albedo_color.a, 1.0)
	assert_eq(seen.size(), 9)
	actor.free()


func test_realpilot_character_rebuilds_missing_parts_on_the_live_rig() -> void:
	var actor := StyleAActor.create("person", "new_life", "scrubs")
	assert_not_null(actor)
	if actor == null:
		return
	tree.root.add_child(actor)
	var catalog := AppearanceCatalog.load_directory()
	actor.apply_appearance(catalog, ELDER, BASE_HEIGHT)
	var rig := actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var player := actor.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip: String in ["idle", "walk", "run", "swing", "hit", "die", "lie", "prone", "crawl", "crouch_walk", "pickup"]:
		assert_true(player.has_animation(clip), clip)
	actor.sync_pose(Vector3.ZERO, 0.0, 0, 30.0, 4.0)
	actor.sync_pose(Vector3.RIGHT * 0.92, 0.0, 30, 30.0, 4.0)
	assert_eq(player.assigned_animation, StyleAActor.WALK)
	assert_true(is_equal_approx(player.speed_scale, 1.0))
	actor.sync_pose(Vector3.RIGHT * 3.24, 0.0, 60, 30.0, 4.0)
	assert_eq(player.assigned_animation, StyleAActor.RUN)
	assert_true(is_equal_approx(player.speed_scale, 1.0))
	actor.play_attack(StyleAActor.SWING, 0.0, "melee_wooden_bat")
	var hand := rig.find_child(StyleAActor.WEAPON_ATTACHMENT_NAME, true, false) as BoneAttachment3D
	assert_not_null(hand)
	if hand != null:
		assert_eq(hand.bone_name, "b_hand_r")
		assert_eq(hand.bone_idx, rig.find_bone("b_hand_r"))
		assert_not_null(hand.find_child(StyleAActor.WEAPON_MODEL_NAME, true, false))
	var flash := StandardMaterial3D.new()
	actor.set_combat_flash(flash)
	actor.apply_appearance(catalog, {"sex": "female", "age": "middle", "face_shape": "round",
		"hair_style": "crop", "brow_style": "fine", "body_type": "lean"}, BASE_HEIGHT)
	player.advance(0.1)
	assert_eq(player.assigned_animation, StyleAActor.SWING)
	assert_true(is_instance_valid(hand))
	assert_null(actor.find_child("*__m", true, false))
	assert_eq(actor.find_children("*__f", "MeshInstance3D", true, false).size(), 8)
	for node: Node in actor.find_children("*__f", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		assert_eq(part.get_node_or_null(part.skeleton), rig)
		assert_eq(part.material_overlay, flash)
		_assert_shapes(part, {"age_middle": 1.0, "face_round": 1.0, "body_thin": 0.5})
	actor.set_combat_flash(null)
	var head := actor.find_child("body_head__f", true, false) as MeshInstance3D
	assert_not_null(head)
	actor.apply_appearance(catalog, {"sex": "female"}, BASE_HEIGHT)
	assert_true(is_instance_valid(head))
	if is_instance_valid(head):
		assert_null(head.material_overlay)
		_assert_shapes(head, {})
	actor.apply_appearance(catalog, ELDER, BASE_HEIGHT)
	assert_not_null(actor.find_child("body_headaged__m", true, false))
	assert_null(actor.find_child("*__f", true, false))
	actor.sync_pose(Vector3.RIGHT * 3.46, 0.0, 90, 30.0, 4.0, StyleAActor.PRONE)
	assert_eq(player.assigned_animation, StyleAActor.CRAWL)
	assert_true(is_equal_approx(player.speed_scale, 1.0))
	actor._process(StyleAActor.MOVEMENT_HOLD_SEC + 0.01)
	assert_eq(player.assigned_animation, StyleAActor.PRONE)
	assert_null(actor.find_child(StyleAActor.WEAPON_MODEL_NAME, true, false))
	actor.free()


func test_realpilot_npc_visuals_use_public_appearance_and_job_then_lie_dead() -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	var visuals := NpcVisuals.new(root, ClientPresentationSettings.new())
	var catalog := AppearanceCatalog.load_directory()
	var nurse := NpcCatalog.load_directory().get_definition("dev_npc_seoyun")
	var row := {
		NpcNetProtocol.KEY_NAME: nurse.display_name, NpcNetProtocol.KEY_APPEARANCE: nurse.appearance,
		NpcNetProtocol.KEY_POSITION: Vector3.ZERO, NpcNetProtocol.KEY_YAW: 0.0,
		NpcNetProtocol.KEY_POSTURE: NpcNetProtocol.POSTURE_STANDING,
	}
	visuals.sync({"nurse": row}, catalog, 1)
	var tee := root.find_child("top_tee__f", true, false) as MeshInstance3D
	assert_not_null(tee)
	assert_not_null(root.find_child("hair_long__f", true, false))
	assert_not_null(root.find_child("body_forearm__f", true, false))
	assert_not_null(root.find_child("shoes_boots__f", true, false))
	row[NpcNetProtocol.KEY_CONDITION] = NpcNetProtocol.CONDITION_DEAD
	visuals.sync({"nurse": row}, catalog, 2)
	var player := root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	assert_eq(player.assigned_animation, StyleAActor.LIE)
	if is_instance_valid(tee):
		var top: Color = catalog.get_slot("top_color").get_option(nurse.appearance["top_color"]).color
		assert_true((tee.get_active_material(0) as StandardMaterial3D).albedo_color.is_equal_approx(top.darkened(0.35)))
	visuals.sync({}, catalog, 3)
	assert_false(is_instance_valid(tee))
	root.free()


func test_realpilot_capture_frames_player_and_three_npcs() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1600, 900)
	viewport.own_world_3d = true
	tree.root.add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	preload("res://tests/capture_modular_people.gd").populate(world)
	var camera := viewport.get_camera_3d()
	var bounds := viewport.get_visible_rect()
	var actors := world.find_children("*", "StyleAActor", true, false)
	assert_eq(actors.size(), 4)
	assert_eq(world.find_children("NpcBody_*", "Node3D", true, false).size(), 3)
	for actor: StyleAActor in actors:
		assert_true(actor.get_child(0).scene_file_path.ends_with("/people/person_modular.glb"))
		for height: float in [0.0, 2.0]:
			assert_true(bounds.has_point(camera.unproject_position(actor.global_position + Vector3.UP * height)))
	viewport.free()


## Measure creation, tree entry and first appearance, excluding disk load,
## generation of selections, counting, and teardown. No wall-clock assertion.
func test_realpilot_character_batch_cost() -> void:
	var catalog := AppearanceCatalog.load_directory()
	var rng := RandomNumberGenerator.new()
	rng.seed = 52
	var selections: Array[Dictionary] = []
	for i: int in SAMPLE_COUNT:
		selections.append(catalog.random_selection(rng))
	assert_not_null(StyleAModels.pilot_actor_scene_for("person"))
	var actors: Array[StyleAActor] = []
	var start: int = Time.get_ticks_usec()
	for i: int in SAMPLE_COUNT:
		var actor := StyleAActor.create("person", "sample_%d" % i)
		if actor == null:
			break
		tree.root.add_child(actor)
		actor.apply_appearance(catalog, selections[i], BASE_HEIGHT)
		actors.append(actor)
	var ms: float = (Time.get_ticks_usec() - start) / 1000.0
	assert_eq(actors.size(), SAMPLE_COUNT)
	var mesh_counts: Dictionary[int, int] = {}
	var surfaces: int = 0
	for actor: StyleAActor in actors:
		var parts := actor.find_children("*", "MeshInstance3D", true, false)
		var count: int = 0
		for part: MeshInstance3D in parts:
			assert_true(part.visible)
			count += part.mesh.get_surface_count()
		assert_true(parts.size() >= 7 and parts.size() <= 11)
		assert_eq(count, parts.size() + 1, "head has a second surface for eyes")
		mesh_counts[parts.size()] = mesh_counts.get(parts.size(), 0) + 1
		surfaces += count
		actor.free()
	print("[modular] actors=%d ms=%.3f meshes=%s surfaces=%d" % [actors.size(), ms, mesh_counts, surfaces])
