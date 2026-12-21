extends TestCase
## zombie-rise-polish: how the dead fall, darken, brighten again while they get
## up, and how a runner takes its lean. Real models, explicit time steps.

const STEP: float = 1.0 / 60.0
const HEIGHT: float = StyleAActor.MODEL_HEIGHT_M
## More than one frame of the fall or the rise moves anything.
const POSE_JUMP_M: float = 0.12
const SHADE_JUMP: float = 0.05

var _previous: String
var _catalog: AppearanceCatalog
var _root: Node3D
var _feel: CombatFeel


func before_each() -> void:
	_previous = StyleAModels.actor_model_set()
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_REALPILOT)
	_catalog = AppearanceCatalog.load_directory()
	_root = Node3D.new()
	tree.root.add_child(_root)
	_feel = CombatFeel.new(CombatFeelSettings.new(), null, Callable(), Callable())
	_root.add_child(_feel)


func after_each() -> void:
	_root.free()
	StyleAModels.use_actor_model_set(_previous)


func _survivor(sex: String, zombie_id: String = "") -> SurvivorParts:
	var parts := SurvivorParts.create(sex)
	if zombie_id.is_empty():
		parts.follow_clips()
	else:
		parts.turn_into_zombie(zombie_id)
	_root.add_child(parts.actor)
	parts.set_shade(1.0, false)
	return parts


func _person() -> StyleAActor:
	var actor := StyleAActor.create("person", "npc_1")
	_root.add_child(actor)
	actor.apply_appearance(_catalog, _catalog.default_selection(), HEIGHT)
	return actor


func _zombie(id: String = "zombie_1") -> StyleAActor:
	var actor := StyleAActor.create("zombie", id)
	_root.add_child(actor)
	return actor


func _stand(actor: StyleAActor, posture: StringName = &"") -> StyleAActor:
	actor.sync_pose(Vector3.ZERO, 0.0, 1, 60.0, INF, posture)
	return actor


## One drawn frame, in the order of the game: effects, actor, animation.
func _step(actor: StyleAActor, delta: float = STEP) -> void:
	var manual: bool = actor._animation.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_feel._process(delta)
	if actor.is_processing():
		actor._process(delta)
	if not manual and actor._animation.is_playing():
		actor._animation.advance(delta)


func _run(actor: StyleAActor, seconds: float) -> void:
	for frame: int in roundi(seconds / STEP):
		_step(actor)


func _bone(actor: StyleAActor, part: String) -> Vector3:
	var skeleton := actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for bone: int in skeleton.get_bone_count():
		if skeleton.get_bone_name(bone).to_lower().ends_with(part):
			return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
	fail("no bone " + part)
	return Vector3.ZERO


## 0 = the living colours, 1 = as dark as a dead body, from what is drawn.
func _shade_of(actor: StyleAActor, living: Color = Color.BLACK) -> float:
	var shown: float = 1.0
	if living == Color.BLACK:
		var part: MeshInstance3D = actor._parts[0]
		var overlay := (actor._combat_overlays[part] if actor._combat_overlays.has(part) else part.material_overlay) as StandardMaterial3D
		shown = overlay.albedo_color.r if overlay != null else 1.0
	else:
		shown = _top(actor).albedo_color.r / living.r
	return (1.0 - shown) / ModularPersonLook.DEAD_DARKEN


func _top(actor: StyleAActor) -> StandardMaterial3D:
	for part: MeshInstance3D in actor._parts:
		if part.visible and str(part.name).begins_with("top_"):
			return part.get_active_material(0) as StandardMaterial3D
	return null


func test_a_standing_person_falls_with_the_die_clip_and_lies() -> void:
	for actor: StyleAActor in [_survivor("male").actor, _survivor("female").actor, _person()]:
		_stand(actor)
		_run(actor, 0.5)
		_feel.show_fall(actor)
		actor.sync_pose(Vector3.ZERO, 0.0, 2, 60.0, INF, StyleAActor.LIE)
		var before := _bone(actor, "hips")
		var jump: float = 0.0
		var frames: int = 0
		while actor._combat_falling and frames < 200:
			assert_eq(actor._animation.assigned_animation, StyleAActor.DIE)
			_step(actor)
			frames += 1
			jump = maxf(jump, before.distance_to(_bone(actor, "hips")))
			before = _bone(actor, "hips")
		assert_true(absf(frames * STEP - 1.8) < 0.05, "it takes the clip: %d frames" % frames)
		for frame: int in 15:
			_step(actor)
			jump = maxf(jump, before.distance_to(_bone(actor, "hips")))
			before = _bone(actor, "hips")
		assert_true(jump < 0.06, "no jump, also not into the lying pose: %.3f" % jump)
		assert_eq(actor._animation.assigned_animation, StyleAActor.LIE)
		assert_false(actor._animation.is_playing(), "it lies still")
		var lying := _bone(actor, "head")
		actor._animation.play(StyleAActor.LIE, 0.0)
		actor._animation.advance(0.0)
		assert_true(lying.distance_to(_bone(actor, "head")) < 0.002, "the whole lying pose")


func test_who_is_down_already_does_not_stand_up_to_fall() -> void:
	var prone := _stand(_survivor("male").actor, StyleAActor.PRONE)
	_feel.show_fall(prone)
	assert_true(prone._combat_falling)
	var highest: float = 0.0
	for frame: int in 60:
		_step(prone)
		assert_ne(prone._animation.assigned_animation, StyleAActor.DIE)
		highest = maxf(highest, _bone(prone, "hips").y)
	assert_true(highest < 0.6, "hips stay low: %.2f" % highest)
	assert_eq(prone._animation.assigned_animation, StyleAActor.LIE)
	var lying := _stand(_survivor("female").actor, StyleAActor.LIE)
	_feel.show_fall(lying)
	assert_false(lying._combat_falling)
	# This set has no die clip: the short blend, as before.
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A)
	var plain := _stand(_person())
	_feel.show_fall(plain)
	_run(plain, 0.3)
	assert_false(plain._combat_falling)
	assert_eq(plain._animation.assigned_animation, StyleAActor.LIE)


func test_hitstop_holds_the_fall() -> void:
	var actor := _stand(_survivor("male").actor)
	_feel.show_fall(actor)
	_run(actor, 0.6)
	_feel._hold_animation(actor)
	var held := _bone(actor, "hips")
	var shade := _shade_of(actor)
	_step(actor, 0.03)
	assert_true(held.is_equal_approx(_bone(actor, "hips")))
	assert_true(is_equal_approx(shade, _shade_of(actor)))
	_run(actor, 0.2)
	assert_false(held.is_equal_approx(_bone(actor, "hips")))


## The body container (another model) goes on where the player's figure was.
func test_the_body_takes_the_fall_over_in_the_same_pose_and_shade() -> void:
	for seconds: float in [0.05, 0.2, 0.9]:
		var player := _stand(_survivor("female").actor)
		_run(player, 0.7)
		_feel.show_fall(player)
		_run(player, seconds)
		var parts := _survivor("female")
		parts.set_shade(1.0, true)
		var body := _stand(parts.actor)
		_feel.show_fall(body, player)
		for frame: int in 30:
			# One frame of the blend out of the standing pose is 2 cm.
			assert_true(_bone(body, "head").distance_to(_bone(player, "head")) < 0.03, "%.2f s, frame %d: %.3f" % [seconds, frame, _bone(body, "head").distance_to(_bone(player, "head"))])
			assert_true(absf(_shade_of(body) - _shade_of(player)) < 0.01, "%.2f s, frame %d" % [seconds, frame])
			# Both at once: the effects run one time per frame.
			var manual: Dictionary = {}
			for actor: StyleAActor in [player, body]:
				manual[actor] = actor._animation.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			_feel._process(STEP)
			for actor: StyleAActor in [player, body]:
				actor._process(STEP)
				if not manual[actor]:
					actor._animation.advance(STEP)
	# Its owner fell long ago, or was never seen falling: it just lies.
	var late := _stand(_survivor("male").actor)
	_feel.show_fall(late, _stand(_survivor("male").actor))
	assert_false(late._combat_falling)


func test_the_dead_darken_while_they_fall() -> void:
	var survivor := _survivor("male")
	var person := _person()
	var zombie := _zombie()
	var living: Dictionary = {person: _top(person).albedo_color, zombie: _top(zombie).albedo_color, survivor.actor: Color.BLACK}
	var die: Dictionary = {
		survivor.actor: func() -> void: survivor.set_shade(1.0, true),
		person: func() -> void: person.apply_appearance(_catalog, _catalog.default_selection(), HEIGHT, 1.0, true),
		zombie: func() -> void: zombie.apply_zombie_look(_catalog, {}, HEIGHT, true),
	}
	for actor: StyleAActor in living:
		_stand(actor)
		_feel.show_fall(actor)
		(die[actor] as Callable).call()
		var last := _shade_of(actor, living[actor])
		assert_true(last < 0.01, "%s starts in its own colours: %.2f" % [actor.name, last])
		for frame: int in 200:
			_step(actor)
			var now := _shade_of(actor, living[actor])
			assert_true(now >= last - 0.001 and now - last < SHADE_JUMP, "%.3f -> %.3f" % [last, now])
			if frame == 50:
				assert_true(now > 0.2 and now < 0.8, "halfway: %.2f" % now)
			last = now
		assert_true(absf(last - 1.0) < 0.01, "as dark as every body: %.3f" % last)
		assert_false(actor.is_processing(), "nothing runs on")
	# Seen for the first time when dead: dark at once.
	var found := _survivor("male")
	found.set_shade(1.0, true)
	_stand(found.actor, StyleAActor.LIE)
	assert_true(absf(_shade_of(found.actor) - 1.0) < 0.01)


func test_a_rising_zombie_brightens_from_the_body_shade_by_the_time_of_the_rise() -> void:
	var survivor := _survivor("female", "zombie_1")
	var zombie := _zombie("zombie_2")
	var shared := _top(zombie)
	var living: Dictionary = {zombie: shared.albedo_color, survivor.actor: Color.BLACK}
	for actor: StyleAActor in living:
		actor.play_rise(0.0, 0.0)
		_stand(actor)
		assert_true(absf(_shade_of(actor, living[actor]) - 1.0) < 0.01, "the shade of the body")
		var last: float = 1.0
		for frame: int in 190:
			_step(actor)
			var now := _shade_of(actor, living[actor])
			assert_true(now <= last + 0.001 and last - now < SHADE_JUMP)
			last = now
		assert_true(absf(last) < 0.01, "its own colours: %.3f" % last)
		assert_false(actor.is_processing(), "nothing runs on")
	assert_eq(_top(zombie), shared, "the shared material is back")
	assert_null(survivor.actor._parts[0].material_overlay, "no overlay is left")
	assert_null(survivor.actor._shade_overlay)
	# Whoever comes later sees the same moment; at the end there is no shade.
	for late: float in [1.24, 99.0]:
		var actor := _survivor("male", "zombie_3").actor
		actor.play_rise(late, 0.0)
		_stand(actor)
		assert_true(absf(_shade_of(actor) - maxf(0.0, 1.0 - late / 3.1)) < 0.02, "%.2f: %.2f" % [late, _shade_of(actor)])
	# Its look, applied again meanwhile (a runner, a change), keeps the shade.
	var changed := _zombie("zombie_4")
	var own := _top(changed).albedo_color
	changed.play_rise(1.55, 0.0)
	_stand(changed)
	changed.set_runner(true)
	assert_true(absf(_top(changed).albedo_color.r / own.r - 0.825) < 0.02)


func test_a_style_a_zombie_brightens_too_and_keeps_its_own_colours_when_killed() -> void:
	StyleAModels.use_actor_model_set(ClientPresentationSettings.ACTOR_MODEL_SET_STYLE_A)
	var actor := _zombie()
	var source: Material = actor._parts[0].get_active_material(0)
	var living := (source as StandardMaterial3D).albedo_color
	actor.play_rise(0.0, 0.0)
	_stand(actor)
	assert_true((actor._parts[0].get_active_material(0) as StandardMaterial3D).albedo_color.is_equal_approx(living.darkened(ModularPersonLook.DEAD_DARKEN)))
	_run(actor, 3.2)
	assert_eq(actor._parts[0].get_active_material(0), source)
	assert_false(actor.is_processing())
	_feel.show_fall(actor)
	_run(actor, 0.5)
	assert_eq(actor._parts[0].get_active_material(0), source, "as before: this set has no dead colours for zombies")


func test_a_hit_flash_and_the_shade_do_not_erase_each_other() -> void:
	var survivor := _survivor("male", "zombie_1")
	var part: MeshInstance3D = survivor.actor._parts[0]
	survivor.actor.play_rise(1.0, 0.0)
	_stand(survivor.actor)
	var flash := StandardMaterial3D.new()
	survivor.actor.set_combat_flash(flash)
	_run(survivor.actor, 0.1)
	assert_eq(part.material_overlay, flash, "the flash is seen")
	survivor.actor.set_combat_flash(null)
	assert_true(absf(_shade_of(survivor.actor) - (1.0 - 1.1 / 3.1)) < 0.02, "the shade went on under it: %.2f" % _shade_of(survivor.actor))
	assert_not_null(part.material_overlay)
	# The shade ends during a flash: nothing comes back after it.
	_run(survivor.actor, 1.9)
	survivor.actor.set_combat_flash(flash)
	_run(survivor.actor, 0.3)
	survivor.actor.set_combat_flash(null)
	assert_null(part.material_overlay)


func test_killed_while_it_rises_it_darkens_from_the_shade_it_had() -> void:
	for seconds: float in [0.6, 2.6]:
		var survivor := _survivor("male", "zombie_1")
		var actor := survivor.actor
		actor.play_rise(0.0, 0.0)
		_stand(actor)
		_run(actor, seconds)
		var last := _shade_of(actor)
		_feel.show_fall(actor)
		survivor.set_shade(1.0, true)
		for frame: int in 200:
			assert_true(absf(_shade_of(actor) - last) < 0.08, "killed at %.1f, frame %d: %.2f -> %.2f" % [seconds, frame, last, _shade_of(actor)])
			last = _shade_of(actor)
			_step(actor)
		assert_true(absf(last - 1.0) < 0.01)
		assert_false(actor.is_processing())


func test_a_runner_leans_in_after_the_rise_and_is_met_leaning() -> void:
	var met := _zombie("zombie_1")
	met.set_runner(true)
	_stand(met)
	assert_true(is_equal_approx(met._combat_model.rotation.x, StyleAActor.RUNNER_LEAN_RAD), "a runner that never rose leans at once")
	for moves: bool in [false, true]:
		var actor := _zombie("zombie_2")
		actor.set_runner(true)
		actor.play_rise(0.0 if moves else 2.9, 0.0)
		_stand(actor)
		if moves:
			_run(actor, 1.0)
			actor.sync_pose(Vector3.RIGHT * 0.3, 0.0, 7, 60.0, INF)
		var last: float = 0.0
		var largest: float = 0.0
		for frame: int in 60:
			_step(actor)
			largest = maxf(largest, absf(actor._combat_model.rotation.x - last))
			last = actor._combat_model.rotation.x
		assert_true(is_equal_approx(last, StyleAActor.RUNNER_LEAN_RAD))
		assert_true(largest < deg_to_rad(1.0), "moves %s: %.2f degrees in a frame" % [moves, rad_to_deg(largest)])


## Something is taken out of the body while it falls: it is built again.
func test_a_body_built_again_while_it_falls_falls_on() -> void:
	var bodies := BodyVisuals.new(_root)
	var body: Dictionary = {"kind": "player", "owner_id": "player_1", "yaw": 0.0, "look": SurvivorLook.default_document("male"), "wear": {}, "appearance": {}}
	var player := _stand(_survivor("male").actor)
	_feel.show_fall(player)
	_run(player, 0.3)
	var start: Callable = func(_player_id: String, actor: StyleAActor, before: StyleAActor) -> void: _feel.show_fall(actor, before if before != null else player)
	bodies.sync({"container_1": _entry(body)}, _catalog, HEIGHT, start)
	var first := bodies.actor_of("container_1")
	_run(first, 0.6)
	var height := _bone(first, "hips").y
	body["look"] = SurvivorLook.default_document("male")
	body["look"]["outfit"]["hat"] = "cap"
	bodies.sync({"container_1": _entry(body)}, _catalog, HEIGHT, start)
	var second := bodies.actor_of("container_1")
	assert_ne(second, first)
	assert_true(second._combat_falling)
	assert_true(absf(_bone(second, "hips").y - height) < 0.02, "%.2f -> %.2f" % [height, _bone(second, "hips").y])


## The name of a dead NPC sinks with the body instead of crossing it.
func test_the_name_of_a_dead_npc_sinks_with_its_fall() -> void:
	var visuals := NpcVisuals.new(_root, ClientPresentationSettings.new())
	visuals.start_fall = _feel.show_fall
	var row: Dictionary = {
		NpcNetProtocol.KEY_NAME: "Minho", NpcNetProtocol.KEY_APPEARANCE: _catalog.default_selection(),
		NpcNetProtocol.KEY_POSITION: Vector3.ZERO, NpcNetProtocol.KEY_YAW: 0.0,
		NpcNetProtocol.KEY_POSTURE: NpcNetProtocol.POSTURE_STANDING,
	}
	visuals.sync({"npc_1": row}, _catalog, 1)
	var label := visuals.label_of("npc_1")
	var standing: float = label.position.y
	var others: Array[Tween] = tree.get_processed_tweens()
	row[NpcNetProtocol.KEY_CONDITION] = NpcNetProtocol.CONDITION_DEAD
	visuals.sync({"npc_1": row}, _catalog, 2)
	assert_eq(label.position.y, standing)
	visuals.sync({"npc_1": row}, _catalog, 3)
	assert_eq(label.position.y, standing)
	var tweens: Array[Tween] = tree.get_processed_tweens().filter(func(tween: Tween) -> bool: return not others.has(tween))
	assert_eq(tweens.size(), 1, "one drop, however often the mirror repeats the row")
	if tweens.is_empty():
		return
	tweens[0].custom_step(0.9)
	var halfway: float = label.position.y
	assert_true(halfway < standing and halfway > standing * 0.4, "%.2f of %.2f" % [halfway, standing])
	tweens[0].custom_step(1.0)
	assert_true(label.position.y < 1.0, "%.2f" % label.position.y)


func _entry(body: Dictionary) -> Dictionary:
	return {ClientContainerState.KEY_BODY: body.duplicate(true), ClientContainerState.KEY_POSITION: Vector3.ZERO}
