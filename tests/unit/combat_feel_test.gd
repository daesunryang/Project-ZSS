extends TestCase
## Deterministic client impact coverage with imported actors and explicit deltas.

const LOCAL: String = "player_1"
const OTHER: String = "player_2"
const ZOMBIE: String = "zombie_1"
const NPC: String = "npc_1"

var _root: Node3D
var _camera: Camera3D
var _settings: CombatFeelSettings
var _feel: CombatFeel
var _actors: Dictionary[String, StyleAActor] = {}
var _positions: Dictionary[String, Vector3] = {}


func before_each() -> void:
	_root = Node3D.new()
	tree.root.add_child(_root)
	_camera = Camera3D.new()
	_root.add_child(_camera)
	_settings = CombatFeelSettings.new()
	_feel = CombatFeel.new(_settings, _camera, _actor_of, _position_of)
	_root.add_child(_feel)
	_add_actor(LOCAL, "person", Vector3.ZERO)
	_add_actor(OTHER, "person", Vector3.RIGHT * 5.0)
	_add_actor(ZOMBIE, "zombie", Vector3.FORWARD)
	_positions[NPC] = Vector3.RIGHT


func after_each() -> void:
	_root.free()
	_actors.clear()
	_positions.clear()


func test_shipped_settings_have_expected_defaults() -> void:
	var settings: CombatFeelSettings = load(CombatFeelSettings.DEFAULT_PATH) as CombatFeelSettings
	assert_not_null(settings)
	assert_true(settings.shake_enabled)
	assert_false(settings.damage_numbers_enabled)
	assert_eq(settings.hitstop_sec, 0.06)
	assert_true(settings.lethal_shard_count > settings.shard_count)


func test_local_hit_flashes_recoils_and_pauses_only_two_models() -> void:
	var target: StyleAActor = _actors[ZOMBIE]
	var part: MeshInstance3D = target._parts[0]
	var original_overlay: StandardMaterial3D = StandardMaterial3D.new()
	part.material_overlay = original_overlay
	var base_material: Material = part.get_active_material(0)
	var time_scale: float = Engine.time_scale
	var attack_animation: AnimationPlayer = _actors[LOCAL]._animation
	attack_animation.speed_scale = 0.8
	_actors[LOCAL].play_attack(StyleAActor.SWING, 0.0)
	_feel.on_melee_event(_melee(), LOCAL)
	var flash: StandardMaterial3D = part.material_overlay as StandardMaterial3D
	assert_ne(flash, original_overlay)
	assert_true(flash.albedo_color.is_equal_approx(_settings.flash_color))
	assert_eq(part.get_active_material(0), base_material)
	assert_null(_actors[LOCAL]._parts[0].material_overlay)
	assert_true((target._combat_model.global_position - target.global_position).is_equal_approx(Vector3.FORWARD * _settings.recoil_m))
	assert_eq(target.global_position, _positions[ZOMBIE])
	assert_eq(attack_animation.speed_scale, 0.0)
	assert_true(is_equal_approx(attack_animation.current_animation_position, _settings.swing_contact_sec))
	attack_animation.advance(_settings.hitstop_sec)
	assert_true(is_equal_approx(attack_animation.current_animation_position, _settings.swing_contact_sec))
	assert_eq(target._animation.speed_scale, 0.0)
	assert_eq(_actors[OTHER]._animation.speed_scale, 1.0)
	assert_eq(Engine.time_scale, time_scale)

	_feel._process(_settings.hitstop_sec)
	assert_true(is_equal_approx(attack_animation.speed_scale, 0.8))
	attack_animation.advance(_settings.hitstop_sec)
	assert_true(attack_animation.current_animation_position > _settings.swing_contact_sec)
	assert_eq(target._animation.speed_scale, 1.0)
	assert_eq(part.material_overlay, flash)
	target.position += Vector3.RIGHT
	target.sync_pose(target.position, 0.0, 2, 60.0, INF)
	_feel._process(_settings.recoil_sec - _settings.hitstop_sec)
	assert_eq(target._combat_model.position, target._combat_origin)
	assert_eq(target.position, _positions[ZOMBIE] + Vector3.RIGHT)
	assert_eq(part.material_overlay, flash)
	_feel._process(_settings.flash_sec - _settings.recoil_sec)
	assert_eq(part.material_overlay, original_overlay)
	assert_eq(part.get_active_material(0), base_material)


func test_miss_and_missing_target_id_have_no_impact_effects() -> void:
	_feel.on_melee_event(_melee(false), LOCAL)
	var event: Dictionary = _melee()
	event[ClientCombatState.KEY_TARGET_ID] = ""
	_feel.on_melee_event(event, LOCAL)
	assert_true(_feel._impacts.is_empty())
	assert_true(_feel._bursts.is_empty())
	assert_true(_feel._numbers.is_empty())
	assert_eq(_camera.h_offset, 0.0)
	assert_eq(_camera.v_offset, 0.0)


func test_camera_shake_can_be_disabled_for_all_impacts() -> void:
	_settings.shake_enabled = false
	_feel.on_melee_event(_melee(), LOCAL)
	_feel.on_zombie_event(_zombie_attack(LOCAL), LOCAL)
	_feel.on_melee_event(_melee(true, true), LOCAL)
	_feel._process(_settings.shake_sec * 0.2)
	assert_eq(_camera.h_offset, 0.0)
	assert_eq(_camera.v_offset, 0.0)
	assert_not_null(_actors[LOCAL]._parts[0].material_overlay)


func test_local_hurt_and_kill_shake_stronger_and_return_to_rest() -> void:
	var transform: Transform3D = _camera.transform
	_feel.on_zombie_event(_zombie_attack(OTHER), LOCAL)
	assert_eq(_camera.h_offset, 0.0)
	assert_null(_actors[LOCAL]._parts[0].material_overlay)
	_feel.on_melee_event(_melee(), LOCAL)
	assert_true(is_equal_approx(_camera.h_offset, _settings.shake_hit_m))
	_feel.on_zombie_event(_zombie_attack(LOCAL), LOCAL)
	assert_true(is_equal_approx(_camera.h_offset, _settings.shake_hurt_m))
	assert_not_null(_actors[LOCAL]._parts[0].material_overlay)
	_feel.on_melee_event(_melee(true, true), LOCAL)
	assert_true(is_equal_approx(_camera.h_offset, _settings.shake_kill_m))
	assert_eq(_camera.transform, transform)
	_feel._process(_settings.shake_sec * 0.5)
	assert_true(absf(_camera.h_offset) < _settings.shake_kill_m)
	_feel._process(_settings.shake_sec * 0.5)
	assert_eq(_camera.h_offset, 0.0)
	assert_eq(_camera.v_offset, 0.0)


func test_fallback_capsule_and_bounded_particle_reuse() -> void:
	_actors[ZOMBIE].free()
	_actors.erase(ZOMBIE)
	var capsule: MeshInstance3D = MeshInstance3D.new()
	capsule.mesh = CapsuleMesh.new()
	_root.add_child(capsule)
	capsule.position = _positions[ZOMBIE]
	_settings.burst_pool_size = 2
	_feel.on_melee_event(_melee(), OTHER)
	assert_true(_feel._impacts.is_empty())
	assert_eq(_feel._bursts.size(), 1)
	var first: CPUParticles3D = _feel._bursts[0]
	assert_eq(first.amount, _settings.shard_count)
	var expected: Vector3 = _positions[ZOMBIE] + Vector3.UP * _settings.impact_height_m - Vector3.FORWARD * _settings.impact_surface_offset_m
	assert_true(first.global_position.is_equal_approx(expected))
	_feel.on_melee_event(_melee(), OTHER)
	_feel.on_melee_event(_melee(true, true), OTHER)
	assert_eq(_feel._bursts.size(), 2)
	assert_eq(_feel.get_child_count(), 2)
	assert_eq(capsule.position, _positions[ZOMBIE])
	assert_null(capsule.material_overlay)
	assert_eq(_feel._bursts[0], first)
	assert_eq(first.amount, _settings.lethal_shard_count)
	assert_true(is_equal_approx(first.scale_amount_max, _settings.lethal_shard_scale))


func test_confirmed_npc_hit_reuses_impact_without_double_counting_player_melee() -> void:
	var damage: Dictionary = {
		"event_type": ZombieService.EVENT_DAMAGED, "zombie_id": ZOMBIE,
		"source_id": LOCAL, "died": false, "damage": 5.0,
	}
	_feel.on_zombie_event(damage, LOCAL)
	assert_true(_feel._impacts.is_empty())
	damage["source_id"] = NPC
	_feel.on_zombie_event(damage, LOCAL)
	assert_not_null(_actors[ZOMBIE]._parts[0].material_overlay)
	assert_eq(_feel._bursts.size(), 1)
	assert_eq(_camera.h_offset, 0.0)
	assert_eq(_actors[ZOMBIE]._animation.speed_scale, 1.0)
	_feel.on_survival_event({
		"event_type": SurvivalService.EVENT_PLAYER_WOUNDED, "player_id": LOCAL,
		"source_id": NPC, "died": false, "damage": 5.0,
	}, LOCAL)
	assert_not_null(_actors[LOCAL]._parts[0].material_overlay)
	assert_true(is_equal_approx(_camera.h_offset, _settings.shake_hurt_m))


func test_damage_numbers_require_opt_in_and_damage_field() -> void:
	var event: Dictionary = _melee()
	_feel.on_melee_event(event, LOCAL)
	assert_true(_feel._numbers.is_empty())
	_settings.damage_numbers_enabled = true
	event.erase(ClientCombatState.KEY_DAMAGE)
	_feel.on_melee_event(event, LOCAL)
	assert_true(_feel._numbers.is_empty())
	event[ClientCombatState.KEY_DAMAGE] = 12.5
	_feel.on_melee_event(event, LOCAL)
	assert_eq(_feel._numbers.size(), 1)
	var label: Label3D = _feel._numbers[0]
	assert_true(label.visible)
	assert_eq(label.text, "12.5")
	assert_true(label.global_position.is_equal_approx(_positions[ZOMBIE] + Vector3.UP * _settings.damage_number_height_m))
	var tween: Tween = tree.get_processed_tweens().back()
	tween.custom_step(_settings.damage_number_sec * 0.5)
	assert_true(label.global_position.y > _settings.damage_number_height_m)
	tween.custom_step(_settings.damage_number_sec)
	assert_false(label.visible)


func test_lethal_hit_blends_and_holds_the_lying_pose_after_hitstop() -> void:
	var target: StyleAActor = _actors[ZOMBIE]
	var animation: AnimationPlayer = target._animation
	var skeleton: Skeleton3D = target.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	animation.advance(0.0)
	var upright: Quaternion = skeleton.get_bone_pose_rotation(0)
	# The mirror's death may reach the view just ahead of the melee event.
	_feel.show_fall(target)
	_feel.on_melee_event(_melee(true, true), LOCAL)
	target.sync_pose(target.position, 0.0, 2, 60.0, INF, StyleAActor.LIE)
	assert_true(target._combat_falling)
	_feel._process(_settings.hitstop_sec * 0.5)
	assert_true(skeleton.get_bone_pose_rotation(0).is_equal_approx(upright))
	_feel._process(_settings.hitstop_sec * 0.5 + _settings.fall_sec * 0.25)
	_feel._process(_settings.fall_sec * 0.25)
	var falling: Quaternion = skeleton.get_bone_pose_rotation(0)
	_feel._process(_settings.fall_sec * 0.5)
	var lying: Quaternion = skeleton.get_bone_pose_rotation(0)
	assert_false(target._combat_falling)
	assert_eq(animation.assigned_animation, StyleAActor.LIE)
	assert_false(animation.is_playing())
	assert_false(falling.is_equal_approx(upright), "fall has started after hitstop")
	assert_false(falling.is_equal_approx(lying), "fall blends through an intermediate pose")
	assert_false(lying.is_equal_approx(upright), "final pose lies down")
	_feel.show_fall(target)
	assert_false(target._combat_falling)


func _actor_of(id: String) -> StyleAActor:
	return _actors.get(id)


func _position_of(id: String) -> Variant:
	return _positions.get(id)


func _add_actor(id: String, kind: String, place: Vector3) -> void:
	var actor: StyleAActor = StyleAActor.create(kind, id)
	assert_not_null(actor, "the tests need the imported actor " + id)
	_root.add_child(actor)
	actor.position = place
	actor.sync_pose(place, 0.0, 1, 60.0, INF)
	_actors[id] = actor
	_positions[id] = place


func _melee(hit: bool = true, died: bool = false) -> Dictionary:
	return {
		"event_type": ClientCombatState.EVENT_MELEE_ATTACK, "attacker_id": LOCAL,
		"aim_yaw": 0.0, "position": _positions[LOCAL], "hit": hit,
		"target_id": ZOMBIE if hit else "", "target_died": died, "damage": 12.5,
	}


func _zombie_attack(target_id: String) -> Dictionary:
	return {
		"event_type": ZombieService.EVENT_ATTACKED, "zombie_id": ZOMBIE,
		"target_id": target_id, "target_died": false, "damage": 5.0,
	}
