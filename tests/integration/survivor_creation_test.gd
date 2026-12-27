extends TestCase
## C plan 3D: the detailed survivor look in the creation screen and in the
## world, in a real (headless) SceneTree.
##   - the screen opens on the detailed look: presets, tabs, sliders,
##     choices, random, reset, face close-up and turning drive the preview;
##     swapping the model frees the old one; confirming sends exactly what
##     the preview shows; a refusal keeps every choice; the 13-slot path
##     stays reachable and sends no detailed look;
##   - a narrow window shrinks the panel and its buttons still take clicks;
##   - a real server with a ClientView session and another client: the
##     created looks appear on both, equal to the preview; the actor follows
##     yaw and clips, fades in build mode, darkens when dead; a next
##     character without a detailed look gets the 13-slot model back and the
##     detailed one is freed; nothing is re-applied per position update.

const WORLD: String = "survivor_creation_test_world"
const WAIT_MSEC: int = 8000
const SETTLE_TICKS: int = 30
const LETHAL_DAMAGE: float = 100000.0
const DELAY_SEC: float = 0.5
const EPSILON: float = 0.0001
const SMALL_WINDOW := Vector2i(1024, 600)

var _screen: CharacterCreationScreen = null
var _requests: Array[Array] = []
var _cluster: NetTestCluster = null
var _config: CompositionConfig = null
var _world: ServerWorld = null
var _session_root: Node = null
var _extra: Array[Node] = []


func before_each() -> void:
	GameLogger.set_capture(true)
	_screen = null
	_requests = []
	_cluster = null
	_session_root = null
	_world = null
	_extra = []


func after_each() -> void:
	if _screen != null and is_instance_valid(_screen):
		_screen.free()
	for node: Node in _extra:
		if is_instance_valid(node):
			node.free()
	if _session_root != null and is_instance_valid(_session_root):
		var path: NodePath = _session_root.get_path()
		_session_root.free()
		tree.set_multiplayer(null, path)
	if _cluster != null:
		await _cluster.shutdown()
	GameLogger.set_capture(false)


# ------------------------------------------------------------ helpers

func _rules() -> CharacterRules:
	return CharacterRules.new(CharacterSettings.load_or_default(), AppearanceCatalog.load_directory())


func _open_screen(parent: Node = null) -> CharacterCreationScreen:
	_screen = (load(CharacterCreationScreen.SCENE_PATH) as PackedScene).instantiate() as CharacterCreationScreen
	(parent if parent != null else tree.root).add_child(_screen)
	_screen.setup(_rules(), 20261216)
	_screen.create_requested.connect(func(character_name: String, appearance: Dictionary, traits: PackedStringArray, look: Dictionary) -> void: _requests.append([character_name, appearance, traits, look]))
	return _screen


func _press(button: Variant) -> void:
	var control: BaseButton = button as BaseButton
	if control == null or control.disabled:
		fail("button missing or disabled")
		return
	control.pressed.emit()


func _press_action(action: StringName) -> void:
	await tree.physics_frame
	Input.action_press(action)
	await tree.physics_frame
	await tree.physics_frame
	Input.action_release(action)
	await tree.physics_frame


func _preview(screen: CharacterCreationScreen) -> CharacterCreationPreview:
	return screen.get_node("%CharacterPreview") as CharacterCreationPreview


func _wait(condition: Callable, timeout_msec: int = WAIT_MSEC) -> bool:
	var last_tick: int = Engine.get_physics_frames() + NetTestCluster.ticks_in_msec(timeout_msec)
	while Engine.get_physics_frames() < last_tick:
		if condition.call():
			return true
		await tree.process_frame
	return bool(condition.call())


func _settle() -> void:
	for tick: int in range(SETTLE_TICKS):
		await tree.physics_frame


## What a detailed model shows, apart from the motion channels that follow
## the clip's time: scale, visible parts, their shape weights and tints.
func _shown(actor: StyleAActor) -> Dictionary:
	var result: Dictionary = {"scale": actor.scale}
	for part: MeshInstance3D in actor._parts:
		if not part.visible:
			continue
		var weights: Array = []
		var mesh: ArrayMesh = part.mesh as ArrayMesh
		for index: int in mesh.get_blend_shape_count():
			if not str(mesh.get_blend_shape_name(index)) in SurvivorParts.SWAY.CHANNELS:
				weights.append(snappedf(part.get_blend_shape_value(index), EPSILON))
		var material: ShaderMaterial = part.material_override as ShaderMaterial
		result[str(part.name)] = [weights, material.get_shader_parameter("tint") if material != null else null]
	return result


func _fresh(look: Dictionary) -> Dictionary:
	var parts: SurvivorParts = SurvivorParts.create(str(look[SurvivorLook.KEY_SEX]))
	parts.apply(SurvivorLook.to_values(look))
	var shown: Dictionary = _shown(parts.actor)
	parts.actor.free()
	return shown


func _visible(actor: StyleAActor, part_name: String) -> bool:
	var part: MeshInstance3D = actor.find_child(part_name, true, false) as MeshInstance3D if actor != null else null
	return part != null and part.visible


# ------------------------------------------------------------ the screen alone

func test_the_screen_opens_on_the_detailed_look_and_drives_the_preview() -> void:
	var screen := _open_screen()
	screen.open(true)
	assert_true(screen.is_detail_mode(), "the detailed look is the main path")
	assert_true((screen.get_node("%LookScroll") as Control).visible)
	assert_false((screen.get_node("%SlotScroll") as Control).visible)
	var preview := _preview(screen)
	var male: StyleAActor = preview.actor()
	assert_true(_visible(male, "face"), "the survivor model, not the 13-slot one")
	assert_eq(male._animation.current_animation, StyleAActor.IDLE, "front-on breathing idle")
	assert_true(male._animation.is_playing())
	# A slider and a choice reach the model.
	var jaw: HSlider = screen.look_row("jaw").get_node("Slider") as HSlider
	jaw.value = -0.5
	assert_eq(screen.look_document()[SurvivorLook.KEY_BASE]["jaw"], -50)
	assert_eq((screen.look_row("jaw").get_node("Value") as Label).text, "-50")
	var face: MeshInstance3D = male.find_child("face", true, false) as MeshInstance3D
	assert_true(absf(face.get_blend_shape_value(face.find_blend_shape_by_name(&"jaw")) + 0.5) < EPSILON)
	screen.select_look_tab(4)
	assert_null(screen.look_row("jaw"), "only the shown tab has rows")
	_press(screen.look_row("hat").get_node("Next"))
	assert_eq((screen.look_row("hat").get_node("Value") as Label).text, "캡")
	assert_true(_visible(male, "hat_cap"))
	# Turn, then the woman preset: a new model at the same angle, the old one freed.
	_press(screen.get_node("%RotateRight"))
	var angle: float = male.rotation.y
	_press(screen.get_node("%LookRows").get_node("LookSexes/LookSex_female"))
	var female: StyleAActor = preview.actor()
	assert_false(is_instance_valid(male), "the male preview model is freed")
	assert_true(is_equal_approx(female.rotation.y, angle))
	assert_eq(screen.selection()["sex"], "female")
	assert_eq(screen.look_tab(), 4, "the tab stays")
	assert_false(_visible(female, "hat_cap"), "the woman keeps her own edits")
	screen.select_look_tab(2)
	assert_null(screen.look_row("beard"), "no beard row for her")
	screen.select_look_sex("male")
	assert_not_null(screen.look_row("beard"))
	assert_eq(screen.look_document()[SurvivorLook.KEY_OUTFIT]["hat"], "cap", "his edits came back")
	screen.select_look_sex("female")
	# Face close-up and back.
	_press(screen.get_node("%FaceButton"))
	assert_true(preview.is_face())
	assert_eq((screen.get_node("%FaceButton") as Button).text, CharacterCreationPreview.BODY_TEXT)
	var camera: Camera3D = (screen.get_node("%PreviewContainer").get_child(0) as SubViewport).get_camera_3d()
	assert_eq(camera.fov, CharacterCreationPreview.FACE_FOV_DEG)
	assert_eq(camera.keep_aspect, Camera3D.KEEP_WIDTH, "the close-up keeps the hat brim's width")
	_press(screen.get_node("%FaceButton"))
	assert_eq(camera.fov, CharacterCreationPreview.CAMERA_FOV_DEG)
	assert_eq(camera.keep_aspect, Camera3D.KEEP_HEIGHT)
	# Random and reset (only the current preset).
	_press(screen.get_node("%RandomButton"))
	var random: Dictionary = screen.look_document()
	assert_true(SurvivorLook.check_document(random).ok)
	assert_ne(random, SurvivorLook.default_document("female"))
	assert_eq(random[SurvivorLook.KEY_SEX], "female")
	assert_eq(_shown(preview.actor()), _fresh(random), "the preview shows the random look")
	_press(screen.get_node("%ResetButton"))
	assert_eq(screen.look_document(), SurvivorLook.default_document("female"))
	var last: StyleAActor = preview.actor()
	screen.close()
	assert_false(is_instance_valid(last), "closing frees the model")
	assert_eq(screen.get_node("%PreviewContainer").get_child_count(), 0)


func test_confirming_sends_the_previewed_look_and_a_refusal_keeps_it() -> void:
	var screen := _open_screen()
	screen.open(true)
	(screen.get_node("%NameEdit") as LineEdit).text = "Mina Park"
	screen.select_look_sex("female")
	screen.select_look_tab(1)
	(screen.look_row("height").get_node("Slider") as HSlider).value = 0.42
	screen.select_look_tab(3)
	_press(screen.look_row("top").get_node("Next"))
	assert_eq(screen.look_document()[SurvivorLook.KEY_OUTFIT]["outer"], "none", "a hoodie takes the jacket off")
	assert_eq((screen.look_row("outer").get_node("Value") as Label).text, "없음")
	var shown: Dictionary = _shown(_preview(screen).actor())
	_press(screen.get_node("%ConfirmButton"))
	assert_eq(_requests.size(), 1)
	if _requests.is_empty():
		return
	var request: Array = _requests[0]
	assert_eq(request[0], "Mina Park")
	assert_eq((request[1] as Dictionary)["sex"], "female", "the 13 slots name the same sex")
	assert_eq(request[3], screen.look_document())
	assert_eq(int(request[3][SurvivorLook.KEY_BASE]["height"]), 42)
	assert_eq(_fresh(request[3]), shown, "the world will show what the preview showed")
	assert_true(screen.is_busy())
	screen.show_server_reason(ServerWorld.REASON_NAME_TAKEN)
	assert_false(screen.is_busy())
	assert_eq(screen.look_document(), request[3], "the refusal keeps the look")
	screen.close()
	screen.open(false)
	assert_eq(screen.look_document(), request[3], "reopening keeps the look")
	_press(screen.get_node("%ConfirmButton"))
	assert_eq(_requests.size(), 2, "the player can send again")


func test_the_13_slot_path_stays_reachable() -> void:
	var screen := _open_screen()
	screen.open(true)
	screen.select_look_sex("female")
	var survivor: StyleAActor = _preview(screen).actor()
	_press(screen.get_node("%ModeSimple"))
	assert_false(screen.is_detail_mode())
	assert_true((screen.get_node("%SlotScroll") as Control).visible)
	assert_false((screen.get_node("%LookScroll") as Control).visible)
	assert_true((screen.get_node("%ModeSimple") as Button).button_pressed)
	assert_false((screen.get_node("%ModeSurvivor") as Button).button_pressed)
	assert_false(is_instance_valid(survivor), "the survivor model is freed")
	assert_false(_visible(_preview(screen).actor(), "face"), "the 13-slot model")
	assert_eq(screen.selection()["sex"], "female", "the sex carries over")
	assert_eq(screen.look_document(), {})
	(screen.get_node("%NameEdit") as LineEdit).text = "Old Path"
	_press(screen.slot_row("top_color").get_node("Next"))
	_press(screen.get_node("%ConfirmButton"))
	assert_eq(_requests.size(), 1)
	if not _requests.is_empty():
		assert_eq(_requests[0][3], {}, "no detailed look on the 13-slot path")
	screen.show_server_reason("")
	_press(screen.get_node("%ResetButton"))
	assert_eq(screen.selection(), AppearanceCatalog.load_directory().default_selection())
	_press(screen.get_node("%ModeSurvivor"))
	assert_true(screen.is_detail_mode())
	assert_true(_visible(_preview(screen).actor(), "face"))
	screen.close()


func test_a_narrow_window_shrinks_the_panel_and_keeps_it_usable() -> void:
	var ui := SubViewport.new()
	ui.size = SMALL_WINDOW
	tree.root.add_child(ui)
	_extra.append(ui)
	var screen := _open_screen(ui)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.open(true)
	await tree.process_frame
	await tree.process_frame
	assert_true(screen.panel_scale() < 1.0 and screen.panel_scale() >= CharacterCreationScreen.PANEL_MIN_SCALE, "scale %f" % screen.panel_scale())
	var visible_rect: Rect2 = ui.get_visible_rect()
	var panel: Control = screen.get_node("%Panel") as Control
	assert_true(visible_rect.encloses(panel.get_global_rect()), "panel %s" % panel.get_global_rect())
	for button_name: String in ["%ConfirmButton", "%RandomButton", "%ResetButton", "%FaceButton", "%ModeSimple"]:
		assert_true(visible_rect.encloses((screen.get_node(button_name) as Control).get_global_rect()), button_name)
	# A real click on the scaled woman preset.
	var preset: Button = screen.get_node("%LookRows").get_node("LookSexes/LookSex_female") as Button
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = preset.get_global_rect().get_center()
	click.pressed = true
	click.button_mask = MOUSE_BUTTON_MASK_LEFT
	ui.push_input(click, true)
	var release := click.duplicate() as InputEventMouseButton
	release.pressed = false
	release.button_mask = 0
	ui.push_input(release, true)
	assert_eq(screen.look_document()[SurvivorLook.KEY_SEX], "female", "the click reached the preset")
	ui.size = Vector2i(1600, 900)
	await tree.process_frame
	await tree.process_frame
	assert_eq(screen.panel_scale(), 1.0, "a wide window shows it at full size")
	screen.close()


# ------------------------------------------------------------ a real client session

func _start_server() -> bool:
	var net_settings: NetworkSettings = NetworkSettings.new()
	net_settings.autosave_interval_sec = 0.0
	_config = CompositionConfig.from_defaults()
	_config.clock = WorldClockSettings.new()
	_config.dev_seed = DevWorldSeed.new()
	_config.survival = SurvivalSettings.new()
	_config.survival.respawn_delay_sec = DELAY_SEC
	_config.zombie = ZombieSettings.new()
	_config.zombie.dev_spawn_count = 0
	_config.character = CharacterSettings.new()
	_config.character.create_intent_rate_per_sec = 60.0
	_config.character.create_intent_burst = 60
	_config.require_character_creation = true
	_cluster = NetTestCluster.new(tree, net_settings, _config)
	_world = ServerComposition.create_world(WORLD, _config)
	if _world == null:
		return false
	_world.seed_new_world(_config.dev_seed)
	return _cluster.start_server(_world, null) == OK


func _start_session(player_key: String) -> GameBootstrap:
	var bootstrap: GameBootstrap = GameBootstrap.new()
	bootstrap.name = "SurvivorSession_%d" % Time.get_ticks_usec()
	_session_root = bootstrap
	tree.root.add_child(bootstrap)
	tree.set_multiplayer(SceneMultiplayer.new(), bootstrap.get_path())
	var args := PackedStringArray(["--client", "--connect=%s:%d" % [NetTestCluster.HOST, _cluster.port], "--player-key=" + player_key])
	var launch: LaunchConfig = LaunchConfig.parse(args, false)
	if not launch.errors.is_empty() or bootstrap.start(launch, AppSettings.load_or_default()) != OK:
		fail("the client session did not start: %s" % "; ".join(launch.errors))
		return null
	return bootstrap


func _kill(player_id: String) -> void:
	var survival: SurvivalService = _world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService
	var result: ActionResult = survival.apply_damage(player_id, DamageInput.create("test", BodyPart.Part.TORSO, Wound.Type.BRUISE, LETHAL_DAMAGE))
	if not result.ok:
		fail("test setup: kill failed: " + result.reason)


func _visual(view: ClientView, player_id: String) -> Node3D:
	return view.get_node("%Players").get_node_or_null("Player_" + player_id) as Node3D


func _tag_text(view: ClientView, player_id: String) -> String:
	var visual: Node3D = _visual(view, player_id)
	return (visual.get_node("NameTag") as Label3D).text if visual != null else "<no visual>"


func _actor(view: ClientView, player_id: String) -> StyleAActor:
	return view._player_actors.get(player_id, null)


func _parts(view: ClientView, player_id: String) -> SurvivorParts:
	return view._player_parts.get(player_id, null)


func _look(sex: String, values: Dictionary) -> Dictionary:
	var checked: ActionResult = SurvivorLook.from_values(sex, values)
	assert_true(checked.ok, checked.reason)
	return checked.event["look"] if checked.ok else {}


## The preview shows a man, so only reading ahead brings the woman in. Without
## it the first woman who came by stopped the game for over half a second.
func test_opening_the_game_reads_both_models_ahead() -> void:
	assert_true(_start_server(), "server started")
	SurvivorParts._scenes.clear()
	if _start_session("viewer") == null:
		return
	for sex: String in SurvivorParts.MODELS:
		assert_true(await _wait(func() -> bool: return ResourceLoader.has_cached(SurvivorParts.MODELS[sex])), sex + " is in memory before anybody needs it")
	assert_not_null(SurvivorParts._scene("female"), "and is taken from there")


func test_created_looks_show_in_the_world_and_follow_the_character() -> void:
	assert_true(_start_server(), "server started")
	var bootstrap := _start_session("viewer")
	if bootstrap == null:
		return
	var network: NetworkService = bootstrap.get_network()
	var view: ClientView = bootstrap.get_client_view() as ClientView
	assert_true(await _wait(func() -> bool: return not network.client_state.local_player_id.is_empty()), "joined")
	var viewer_id: String = network.client_state.local_player_id
	var screen := view.get_node("%CharacterCreationScreen") as CharacterCreationScreen
	assert_true(await _wait(func() -> bool: return screen.is_open()), "the screen opened")
	assert_true(screen.is_detail_mode())

	# Another player creates a bearded man with a cap from code.
	var b: NetworkService = await _cluster.join_client("bob")
	if b == null:
		fail("bob did not join")
		return
	var bob_id: String = b.client_state.local_player_id
	var bob_module := b.get_module(CharacterNetModule.MODULE_NAME) as CharacterNetModule
	var bob_look: Dictionary = _look("male", {"beard": "full", "hat": "cap", "jaw": 0.3})
	bob_module.request_create_character("Bob", {"sex": "male"}, PackedStringArray(), bob_look)
	assert_true(await _wait(func() -> bool: return _tag_text(view, bob_id) == "Bob"), "bob appears (%s)" % _tag_text(view, bob_id))
	var bob_parts: SurvivorParts = _parts(view, bob_id)
	assert_not_null(bob_parts, "bob is shown with the detailed model")
	if bob_parts == null:
		return
	assert_eq(bob_parts.sex, "male")
	assert_eq(_actor(view, bob_id), bob_parts.actor)
	assert_eq(bob_parts.actor.get_parent(), _visual(view, bob_id))
	assert_false((_visual(view, bob_id).get_node("Body") as Node3D).visible, "the capsule hides behind the model")
	assert_eq(_shown(bob_parts.actor), _fresh(bob_look))
	assert_true((_visual(view, bob_id).get_node("NameTag") as Label3D).position.y > bob_parts.height_m(), "the name sits above the head")

	# The viewer makes a woman through the widgets; the world shows the preview.
	(screen.get_node("%NameEdit") as LineEdit).text = "Mina"
	screen.select_look_sex("female")
	screen.select_look_tab(1)
	(screen.look_row("height").get_node("Slider") as HSlider).value = 0.5
	screen.select_look_tab(4)
	for step: int in 3:
		_press(screen.look_row("hat").get_node("Next"))
	assert_eq(screen.look_document()[SurvivorLook.KEY_OUTFIT]["hat"], "trail")
	var sent: Dictionary = screen.look_document()
	var preview_shown: Dictionary = _shown(_preview(screen).actor())
	_press(screen.get_node("%ConfirmButton"))
	assert_true(await _wait(func() -> bool: return _world.has_character(viewer_id) and not screen.is_open()), "the server created her")
	assert_true(_world.get_player(viewer_id).character.look == sent, "the server keeps the look as sent")
	assert_eq(_world.get_player(viewer_id).character.appearance["sex"], "female")
	assert_true(await _wait(func() -> bool: return _parts(view, viewer_id) != null), "her own model")
	var own: SurvivorParts = _parts(view, viewer_id)
	if own == null:
		return
	assert_eq(own.sex, "female")
	assert_eq(_shown(own.actor), preview_shown, "the world shows exactly the preview")
	assert_true(await _wait(func() -> bool: return bob_module.client_state.look(viewer_id) == sent), "bob's client has her look")

	# Positions change many times a second; the looks are not re-applied.
	var own_values: Dictionary = own._values
	var bob_values: Dictionary = bob_parts._values
	await _settle()
	assert_true(is_same(own._values, own_values) and is_same(bob_parts._values, bob_values), "no per-update re-apply")
	var yaw: float = float(network.client_state.players[viewer_id].get("yaw", 0.0))
	assert_true(absf(wrapf(own.actor.rotation.y - yaw - PI, -PI, PI)) < EPSILON, "the model faces the replicated yaw")

	# Build mode fades only the viewer's own model.
	var presentation: ClientPresentationSettings = ClientPresentationSettings.load_or_default()
	await _press_action(ClientInputActions.BUILD_MODE)
	var face: MeshInstance3D = own.actor.find_child("face", true, false) as MeshInstance3D
	assert_true(absf(face.transparency - (1.0 - presentation.build_mode_local_player_alpha)) < EPSILON, "own model fades (%f)" % face.transparency)
	assert_eq((bob_parts.actor.find_child("face", true, false) as MeshInstance3D).transparency, 0.0, "bob stays opaque")
	await _press_action(ClientInputActions.BUILD_MODE)
	assert_eq(face.transparency, 0.0)

	# Bob dies: darkened and lying. His next character has no detailed look:
	# the 13-slot model comes back and the detailed one is freed.
	_kill(bob_id)
	assert_true(await _wait(func() -> bool: return (bob_parts.actor.find_child("face", true, false) as MeshInstance3D).material_overlay != null), "the dead model darkens")
	assert_true(await _wait(func() -> bool: return bob_parts.actor._animation.assigned_animation == StyleAActor.LIE), "and lies down")
	assert_false(bob_parts._at_rest, "the idle-only arm room follows the clip")
	var old_bob: StyleAActor = bob_parts.actor
	assert_true(await _wait(func() -> bool: return bob_module.client_state.can_create_character()), "bob may create again")
	bob_module.request_create_character("Bob Two", {"sex": "male", "top_color": "green"})
	assert_true(await _wait(func() -> bool: return _tag_text(view, bob_id) == "Bob Two"), "bob's next character")
	assert_null(_parts(view, bob_id), "no detailed model for a 13-slot character")
	assert_not_null(_actor(view, bob_id))
	assert_false(_visible(_actor(view, bob_id), "face"), "the 13-slot model")
	bob_parts = null
	await tree.process_frame
	assert_false(is_instance_valid(old_bob), "the old detailed model is freed")

	# The viewer's next character is a man: the female model goes away.
	var old_own: StyleAActor = own.actor
	own = null
	_kill(viewer_id)
	assert_true(await _wait(func() -> bool: return screen.is_open()), "the screen opens after her death")
	assert_true(screen.is_detail_mode())
	assert_eq(screen.look_document(), sent, "the last look is offered again")
	screen.select_look_sex("male")
	(screen.get_node("%NameEdit") as LineEdit).text = "Minho"
	_press(screen.get_node("%ConfirmButton"))
	assert_true(await _wait(func() -> bool: return _parts(view, viewer_id) != null and _parts(view, viewer_id).sex == "male"), "his model")
	await tree.process_frame
	assert_false(is_instance_valid(old_own), "her model is freed")
	assert_eq(_visual(view, viewer_id).get_children().filter(func(child: Node) -> bool: return child is StyleAActor).size(), 1, "one actor per player")
	assert_false(_visible(_actor(view, viewer_id), "hat_trail"), "nothing of her look is left")
	assert_eq(_shown(_actor(view, viewer_id)), _fresh(screen.look_document()))

	# Bob leaves: his visual and every cache go away.
	_cluster.remove_client(b)
	assert_true(await _wait(func() -> bool: return _visual(view, bob_id) == null), "bob is gone")
	assert_false(view._player_parts.has(bob_id) or view._player_looks.has(bob_id) or view._player_look_hashes.has(bob_id))
