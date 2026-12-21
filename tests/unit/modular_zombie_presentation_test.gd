extends TestCase
## Exercise the real rig and the mirror signal order without changing the game preset.

const JSON_PATH: String = "res://assets/models/realpilot/people/person_modular_zombie.json"
const ELDER: Dictionary = {
	"sex": "male", "age": "old", "face_shape": "square", "hair_style": "parted",
	"brow_style": "thick", "beard": "full", "glasses": "glasses", "body_type": "sturdy",
	"height": "very_tall", "skin_tone": "tone_8", "hair_color": "gray",
	"top_color": "red", "bottom_color": "olive",
}
const HEIGHT: float = StyleAActor.MODEL_HEIGHT_M
const COUNT: int = 50
var _previous: String
var _catalog: AppearanceCatalog


func before_each() -> void:
	_previous = StyleAModels.actor_model_set()
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	_catalog = AppearanceCatalog.load_directory()


func after_each() -> void:
	StyleAModels.use_actor_model_set(_previous)


func test_modular_zombie_palette_atlases_and_roles_match_art() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH))
	assert_eq(data["rule"], "Y=dot(rgb,[0.2126,0.7152,0.0722]); zombie=0.22*rgb+0.61*Y+[0.117,0.154,0.155]")
	assert_eq(data["blend"], "linear mix(base * tint, detail.rgb, detail.a); same alpha for tangent normal")
	assert_eq(data["skin_tone"].size(), ModularZombieLook.SKIN_TONES.size())
	for tone: String in data["skin_tone"]:
		var values: Array = data["skin_tone"][tone]
		var expected := Color(values[0], values[1], values[2])
		var original := _catalog.get_slot("skin_tone").get_option(tone).color
		assert_eq(ModularZombieLook.skin_for(tone, Color.BLACK), expected)
		assert_true(ModularZombieLook.skin_for("future", original).is_equal_approx(expected), tone)
	for i: int in 3:
		var id := "zombie_%d" % i
		var pattern := ModularZombieLook.pattern_for(id)
		assert_eq(pattern, ["a", "b", "c"][i])
		assert_eq(pattern, ModularZombieLook.pattern_for(id))
		for atlas: String in ["skin", "jacket", "pants", "shoes"]:
			var textures: Dictionary = data["patterns"][pattern][atlas]
			for kind: String in ["albedo", "normal"]:
				var path := ModularZombieLook.detail_path(atlas, pattern, kind == "normal")
				if not textures.has(kind):
					assert_eq(path, "")
					continue
				assert_eq(path.get_file(), textures[kind])
				assert_true(ResourceLoader.exists(path))
		assert_eq(ModularZombieLook.detail_path("skin_aged", pattern), ModularZombieLook.detail_path("skin", pattern))
	assert_eq(ModularZombieLook.EYE_PATH.get_file(), data["eye"])
	assert_true(ResourceLoader.exists(ModularZombieLook.EYE_PATH))
	for role: StringName in [&"idle", &"walk", &"run", &"attack", &"bite", &"hit", &"die", &"lie", &"crawl", &"rise"]:
		assert_eq(str(ModularZombieLook.clip_for(role)), "zombie_" + str(role))
	assert_eq(ModularZombieLook.attack_role("bite"), &"bite")
	assert_eq(ModularZombieLook.attack_role("scratch"), &"attack")


func _zombie(id: String, look: Dictionary) -> StyleAActor:
	var actor := StyleAActor.create("zombie", id, "", true)
	tree.root.add_child(actor)
	actor.apply_zombie_look(_catalog, look, HEIGHT)
	return actor


func _same_parts(person: StyleAActor, zombie: StyleAActor) -> void:
	assert_eq(person.scale, zombie.scale)
	assert_eq(person._parts.size(), zombie._parts.size())
	for part: MeshInstance3D in person._parts:
		var other := zombie.find_child(str(part.name), true, false) as MeshInstance3D
		assert_not_null(other, str(part.name))
		if other == null:
			continue
		assert_true(part.visible and other.visible)
		assert_eq(part.mesh, other.mesh)
		for index: int in part.get_blend_shape_count():
			assert_eq(part.get_blend_shape_value(index), other.get_blend_shape_value(index))


func test_realpilot_modular_zombie_same_face_shared_overrides_and_runner() -> void:
	var look := ZombieLook.inherited(ELDER, "old_guard", "security")
	var person := StyleAActor.create("person", "old_guard", "security")
	tree.root.add_child(person)
	person.apply_appearance(_catalog, ELDER, HEIGHT)
	var actor := _zombie("zombie_0", look)
	var other := _zombie("zombie_7", look)
	var variant := _zombie("zombie_1", look)
	_same_parts(person, actor)
	var seen: Dictionary = {}
	for part: MeshInstance3D in actor._parts:
		var twin := other.find_child(str(part.name), true, false) as MeshInstance3D
		var different := variant.find_child(str(part.name), true, false) as MeshInstance3D
		for index: int in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(index) as StandardMaterial3D
			var mat := part.get_surface_override_material(index) as StandardMaterial3D
			assert_not_null(mat)
			assert_ne(mat, source)
			assert_eq(mat, twin.get_surface_override_material(index))
			assert_false(source.detail_enabled)
			assert_false(source.vertex_color_use_as_albedo)
			var id := source.resource_name
			seen[id] = true
			if id == "eye":
				assert_eq(mat.albedo_texture.resource_path, ModularZombieLook.EYE_PATH)
				assert_ne(mat.albedo_texture, source.albedo_texture)
			if id in ["skin", "skin_aged", "jacket", "pants", "shoes"]:
				assert_ne(mat, different.get_active_material(index))
				assert_true(mat.detail_enabled)
				assert_eq(mat.detail_blend_mode, BaseMaterial3D.BLEND_MODE_MIX)
				assert_eq(mat.detail_albedo.resource_path, ModularZombieLook.detail_path(id, "a"))
				assert_eq(mat.albedo_texture, source.albedo_texture)
				if id.begins_with("skin"):
					assert_eq(mat.detail_normal.resource_path, ModularZombieLook.detail_path("skin", "a", true))
					assert_eq(mat.albedo_color, ModularZombieLook.SKIN_TONES["tone_8"])
	for id: String in ["skin", "skin_aged", "jacket", "pants", "shoes", "eye", "hair", "brow", "acc"]:
		assert_true(seen.has(id), id)
	var top := actor.find_child("top_jacket__m", true, false) as MeshInstance3D
	var before := top.get_active_material(0) as StandardMaterial3D
	actor.set_runner(true)
	other.set_runner(true)
	var red := top.get_active_material(0) as StandardMaterial3D
	assert_eq(red.albedo_color, before.albedo_color * StyleAActor.RUNNER_TINT)
	assert_eq(red.detail_albedo, before.detail_albedo)
	assert_eq(red, (other.find_child("top_jacket__m", true, false) as MeshInstance3D).get_active_material(0))
	assert_true(is_equal_approx(actor._combat_model.rotation.x, StyleAActor.RUNNER_LEAN_RAD))
	actor.set_runner(false)
	assert_eq(top.get_active_material(0), before)
	assert_true(is_zero_approx(actor._combat_model.rotation.x))
	actor.apply_zombie_look(_catalog, look, HEIGHT, true)
	assert_eq((top.get_active_material(0) as StandardMaterial3D).albedo_color, before.albedo_color.darkened(0.35))
	actor.apply_zombie_look(_catalog, look, HEIGHT)
	assert_eq(top.get_active_material(0), before)
	for model: StyleAActor in [actor, other, variant, person]:
		model.free()


func test_realpilot_modular_zombie_clips_contact_and_fall() -> void:
	var actor := _zombie("zombie_1", {})
	var player := actor._animation
	actor.sync_pose(Vector3.ZERO, 0.0, 0, 30.0, INF)
	assert_eq(player.assigned_animation, &"zombie_idle")
	actor.sync_pose(Vector3.RIGHT * 0.39, 0.0, 30, 30.0, INF)
	assert_eq(player.assigned_animation, &"zombie_walk")
	assert_true(is_equal_approx(player.speed_scale, 1.0))
	actor.sync_pose(Vector3.RIGHT * 2.76, 0.0, 60, 30.0, INF)
	assert_eq(player.assigned_animation, &"zombie_run")
	assert_true(is_equal_approx(player.speed_scale, 1.0))
	actor.play_zombie_attack("scratch", PI)
	assert_eq(player.assigned_animation, &"zombie_attack")
	assert_true(is_equal_approx(player.current_animation_position, 11.0 / 30.0))
	player.advance(1.0)
	assert_eq(player.assigned_animation, &"zombie_run")
	actor.play_zombie_attack("bite", PI)
	assert_eq(player.assigned_animation, &"zombie_bite")
	actor.sync_pose(Vector3.RIGHT * 2.92, 0.0, 90, 30.0, INF, StyleAActor.PRONE)
	assert_eq(player.assigned_animation, &"zombie_crawl")
	assert_true(is_equal_approx(player.speed_scale, 1.0))
	actor._process(1.0)
	assert_eq(player.assigned_animation, &"zombie_lie")
	actor.sync_pose(Vector3.RIGHT * 2.92, 0.0, 91, 30.0, INF)
	actor.set_combat_flash(StandardMaterial3D.new())
	assert_eq(player.assigned_animation, &"zombie_hit")
	actor.set_combat_flash(null)
	assert_true(actor.begin_combat_fall(0.26))
	actor.advance_combat_fall(0.26)
	actor.finish_combat_fall()
	actor.sync_pose(Vector3.RIGHT * 2.92, 0.0, 92, 30.0, INF, StyleAActor.LIE)
	assert_eq(player.assigned_animation, &"zombie_die")
	player.advance(3.0)
	assert_eq(player.assigned_animation, &"zombie_lie")
	assert_false(actor.begin_combat_fall(0.26))
	actor.free()


## zombie-rise: how a person's zombie gets up, whoever watches from when.
func test_realpilot_modular_zombie_rises_once_from_the_right_moment() -> void:
	var actor := _zombie("zombie_1", {})
	var player := actor._animation
	actor.set_runner(true)
	actor.play_rise(1.0, 0.5)
	assert_eq(player.assigned_animation, &"zombie_rise")
	assert_true(is_equal_approx(player.current_animation_position, 1.0), "a late watcher sees the same moment")
	assert_true(is_equal_approx(actor.rotation.y, 0.5 + PI))
	assert_eq(actor._combat_model.rotation.x, 0.0, "a runner does not lean into the ground")
	actor.sync_pose(Vector3.ZERO, 0.5, 1, 60.0, INF)
	player.advance(0.5)
	# The state comes again with every snapshot, and it can be hit meanwhile.
	actor.play_rise(1.5, 0.5)
	actor.set_combat_flash(StandardMaterial3D.new())
	actor.set_combat_flash(null)
	actor.sync_pose(Vector3.ZERO, 0.5, 7, 60.0, INF)
	assert_eq(player.assigned_animation, &"zombie_rise")
	assert_true(is_equal_approx(player.current_animation_position, 1.5), "neither starts it again nor breaks it off")
	player.advance(3.0)
	assert_eq(player.assigned_animation, &"zombie_idle")
	actor._process(StyleAActor.RUNNER_LEAN_SEC)
	assert_true(is_equal_approx(actor._combat_model.rotation.x, StyleAActor.RUNNER_LEAN_RAD))
	actor.play_rise(3.0, 0.5)
	assert_eq(player.assigned_animation, &"zombie_idle", "once")
	actor.free()
	# Seen when it is all but over; the clip must not outlast the server.
	var late := _zombie("zombie_2", {})
	late.play_rise(99.0, 0.0)
	late.sync_pose(Vector3.ZERO, 0.0, 1, 60.0, INF)
	assert_eq(late._animation.assigned_animation, &"zombie_idle")
	late.free()
	# Moving ends it, whatever is left.
	var hurried := _zombie("zombie_3", {})
	hurried.sync_pose(Vector3.ZERO, 0.0, 0, 30.0, INF)
	hurried.play_rise(2.9, 0.0)
	hurried.sync_pose(Vector3.RIGHT * 0.39, 0.0, 30, 30.0, INF)
	assert_eq(hurried._animation.assigned_animation, &"zombie_walk")
	hurried.free()


func test_realpilot_modular_zombie_killed_while_it_rises() -> void:
	# Low: back down on its back, and it stays that way.
	var low := _zombie("zombie_1", {})
	low.play_rise(0.5, 0.0)
	low.sync_pose(Vector3.ZERO, 0.0, 1, 60.0, INF)
	assert_true(low.begin_combat_fall(0.26))
	assert_eq(low._animation.assigned_animation, &"lie")
	low.advance_combat_fall(0.26)
	low.finish_combat_fall()
	low.sync_pose(Vector3.ZERO, 0.0, 2, 60.0, INF, StyleAActor.LIE)
	assert_eq(low._animation.assigned_animation, &"lie")
	low.play_rise(0.6, 0.0)
	assert_eq(low._animation.assigned_animation, &"lie", "the dead do not get up")
	low.free()
	# Almost standing: it falls like any other zombie.
	var high := _zombie("zombie_1", {})
	high.play_rise(2.9, 0.0)
	high.sync_pose(Vector3.ZERO, 0.0, 1, 60.0, INF)
	assert_true(high.begin_combat_fall(0.26))
	assert_eq(high._animation.assigned_animation, &"zombie_die")
	high.advance_combat_fall(0.26)
	high.finish_combat_fall()
	high.sync_pose(Vector3.ZERO, 0.0, 2, 60.0, INF, StyleAActor.LIE)
	high._animation.advance(3.0)
	assert_eq(high._animation.assigned_animation, &"zombie_lie")
	high.free()


func test_realpilot_client_view_modular_zombie_join_late_look_and_removal() -> void:
	var view := (load("res://scenes/main/client_view.tscn") as PackedScene).instantiate() as ClientView
	tree.root.add_child(view)
	var module := ZombieNetModule.new()
	view._bind_zombies(module)
	var state := module.client_state
	var id := "zombie_1"
	var row := {"id": id, "position": Vector3.ZERO, "yaw": 0.0, "state": "idle", "health_fraction": 1.0, "type": "runner"}
	var look := ZombieLook.inherited(ELDER, "old_guard", "security")
	module.apply_join_fragment({"tick": 0, "event_sequence": 0, "rows": [ZombieNetProtocol.encode_row(row)]})
	var actor: StyleAActor = view._zombie_actors[id]
	var generic := ZombieLook.generic_for(id, _catalog)
	assert_eq(actor._outfit, generic["outfit"])
	for name: String in ModularPersonLook.parts_for(generic["appearance"], generic["outfit"]):
		assert_not_null(actor.find_child(name, true, false))
	assert_eq(state.apply_events(1, 1, [ZombieNetProtocol.entered_event(row, 1.0, look)]), "")
	assert_eq(actor, view._zombie_actors[id])
	assert_true(actor.is_runner())
	assert_not_null(actor.find_child("body_headaged__m", true, false))
	assert_eq(actor._outfit, look["outfit"])
	var head := actor.find_child("body_headaged__m", true, false) as MeshInstance3D
	var index := head.find_blend_shape_by_name("age_old")
	head.set_blend_shape_value(index, 0.5)
	row["position"] = Vector3.RIGHT
	assert_eq(state.apply_snapshot(2, [ZombieNetProtocol.encode_row(row)]), "")
	assert_eq(head.get_blend_shape_value(index), 0.5, "movement must not reapply shapes")
	var npc := NpcCatalog.load_directory().get_definition("dev_npc_seoyun")
	var nurse := ZombieLook.inherited(npc.appearance, "npc_1", PersonOutfit.job_for(npc), ZombieLook.ORIGIN_NPC)
	assert_eq(state.apply_events(3, 2, [ZombieNetProtocol.entered_event(row, 2.0, nurse)]), "")
	assert_false(is_instance_valid(head))
	assert_eq(actor, view._zombie_actors[id])
	var living := StyleAActor.create("person", "npc_1", "scrubs")
	tree.root.add_child(living)
	living.apply_appearance(_catalog, npc.appearance, view._presentation.npc_capsule_height_m)
	_same_parts(living, actor)
	# A turned NPC keeps the living NPC height instead of the generic zombie height.
	assert_true(is_equal_approx(actor.scale.y, living.scale.y), "turned npc height")
	assert_eq(view._zombie_reference_height({"origin": "player"}), view._settings.capsule_height_m)
	assert_eq(view._zombie_reference_height({}), view._presentation.zombie_capsule_height_m)
	living.free()
	var attack := {"event_type": ZombieService.EVENT_ATTACKED, "zombie_id": id, "world_time": 3.0,
		"target_id": "player_1", "wound_type": "bite", "body_part": "torso", "damage": 1.0, "target_died": false}
	assert_eq(state.apply_events(4, 3, [attack]), "")
	assert_eq(actor._animation.assigned_animation, &"zombie_bite")
	row["state"] = "dead"
	row["health_fraction"] = 0.0
	assert_eq(state.apply_snapshot(5, [ZombieNetProtocol.encode_row(row)]), "")
	assert_false(actor.is_runner())
	assert_eq(actor._animation.assigned_animation, &"zombie_die")
	var left := {"event_type": ZombieNetProtocol.EVENT_LEFT, "zombie_id": id, "world_time": 4.0}
	assert_eq(state.apply_events(6, 4, [left]), "")
	assert_false(is_instance_valid(actor))
	assert_false(view.has_zombie_visual(id))
	assert_eq(state.apply_events(7, 5, [ZombieNetProtocol.entered_event(row, 5.0, look)]), "")
	actor = view._zombie_actors[id]
	assert_eq(actor._animation.assigned_animation, &"zombie_lie")
	assert_eq(actor._outfit, look["outfit"])
	module.apply_join_fragment({"tick": 8, "event_sequence": 5, "rows": [ZombieNetProtocol.encode_row(row)], "looks": {id: nurse}})
	assert_eq(actor._outfit, nurse["outfit"])
	module.apply_join_fragment({})
	assert_false(is_instance_valid(actor))
	assert_eq(state.rejected_payload_count, 0)
	view.free()
	module.free()


func test_realpilot_modular_zombie_capture_pairs_and_attack_framing() -> void:
	const CAPTURE = preload("res://tests/capture_modular_zombies.gd")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	viewport.own_world_3d = true
	tree.root.add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	var actors := CAPTURE.populate(world)
	assert_eq(actors.size(), 8)
	for i: int in 3:
		_same_parts(actors[i * 2], actors[i * 2 + 1])
		assert_eq(actors[i * 2 + 1]._pattern, ["a", "b", "c"][i])
	var camera := viewport.get_camera_3d()
	var bounds := viewport.get_visible_rect()
	for actor: StyleAActor in actors:
		assert_eq(actor._animation.assigned_animation, &"zombie_idle" if actor.is_modular_zombie() else &"idle")
		for height: float in [0.0, 2.0]:
			for offset: float in [-0.45, 0.45]:
				assert_true(bounds.has_point(camera.unproject_position(actor.global_position + Vector3(offset, height, 0.0))))
	CAPTURE.attack(actors)
	var count: int = 0
	for actor: StyleAActor in actors:
		if actor.is_modular_zombie():
			assert_eq(actor._animation.assigned_animation, &"zombie_attack")
			assert_true(is_equal_approx(actor._animation.current_animation_position, 11.0 / 30.0))
			count += 1
		assert_eq(actor._animation.speed_scale, 0.0)
	assert_eq(count, 5)
	viewport.free()


func test_style_a_zombie_ignores_modular_look_and_keeps_attack_for_bites() -> void:
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A)
	var actor := StyleAActor.create("zombie", "zombie_0")
	tree.root.add_child(actor)
	var parts := actor._parts.duplicate()
	actor.apply_zombie_look(_catalog, ZombieLook.inherited(ELDER, "guard", "security"), HEIGHT)
	assert_eq(actor._parts, parts)
	assert_false(actor.is_modular_zombie())
	actor.play_zombie_attack("bite", PI)
	assert_eq(actor._animation.assigned_animation, StyleAActor.ATTACK)
	actor.free()
	# This set has no rise clip: the zombie stands, without an error.
	var risen := StyleAActor.create("zombie", "zombie_1")
	tree.root.add_child(risen)
	risen.play_rise(1.0, 0.0)
	risen.sync_pose(Vector3.ZERO, 0.0, 1, 60.0, INF)
	assert_eq(risen._animation.assigned_animation, StyleAActor.IDLE)
	risen.free()


## Preload only the rig. The first pass includes cold wound texture loads
## in an isolated run. The second pass repeats the same ids with warm caches.
func test_realpilot_modular_zombie_batch_cost() -> void:
	assert_not_null(StyleAModels.pilot_actor_scene_for("zombie"))
	var previous: Dictionary = {}
	for batch: int in 2:
		var actors: Array[StyleAActor] = []
		var start := Time.get_ticks_usec()
		for i: int in COUNT:
			actors.append(_zombie("sample_%d" % i, {}))
		var ms := (Time.get_ticks_usec() - start) / 1000.0
		var meshes: Dictionary[int, int] = {}
		var surfaces: int = 0
		var unique: Dictionary = {}
		for actor: StyleAActor in actors:
			var parts := actor.find_children("*", "MeshInstance3D", true, false)
			meshes[parts.size()] = meshes.get(parts.size(), 0) + 1
			var count: int = 0
			for part: MeshInstance3D in parts:
				assert_true(part.visible)
				for index: int in part.mesh.get_surface_count():
					var mat := part.get_surface_override_material(index)
					assert_not_null(mat)
					unique[mat] = true
					count += 1
			assert_eq(count, parts.size() + 1)
			surfaces += count
			actor.free()
		assert_true(unique.size() < surfaces)
		if batch > 0:
			assert_eq(unique, previous)
		previous = unique
		print("[zombie batch] n=%d batch=%d ms=%.3f meshes=%s surfaces=%d overrides=%d" % [
			COUNT, batch, ms, meshes, surfaces, unique.size()])
