class_name CombatFeel
extends Node
## Plays local-only effects from already validated combat and damage events.

class ActorImpact:
	var actor: StyleAActor
	var flash_left: float = 0.0
	var recoil_left: float = 0.0
	var recoil: Vector3 = Vector3.ZERO
	var hitstop_left: float = 0.0
	var fall_left: float = 0.0

var _settings: CombatFeelSettings
var _camera: Camera3D
var _find_actor: Callable
var _find_position: Callable
var _camera_base_offset: Vector2
var _shake_left: float = 0.0
var _shake_strength: float = 0.0
var _flash: StandardMaterial3D
var _shard: BoxMesh
var _bursts: Array[CPUParticles3D] = []
var _next_burst: int = 0
var _numbers: Array[Label3D] = []
var _impacts: Dictionary[int, ActorImpact] = {}


func _init(settings: CombatFeelSettings, camera: Camera3D, find_actor: Callable, find_position: Callable) -> void:
	_settings = settings
	_camera = camera
	_find_actor = find_actor
	_find_position = find_position


func _ready() -> void:
	if is_instance_valid(_camera):
		_camera_base_offset = Vector2(_camera.h_offset, _camera.v_offset)
	_flash = StandardMaterial3D.new()
	_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash.albedo_color = _settings.flash_color
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = _settings.shard_color
	_shard = BoxMesh.new()
	_shard.size = _settings.shard_size_m
	_shard.material = material
	set_process(false)


## The event position belongs to the attacker. The target mirror supplies the contact anchor.
func on_melee_event(event: Dictionary, local_player_id: String) -> void:
	if event.get(ClientCombatState.KEY_EVENT_TYPE) != ClientCombatState.EVENT_MELEE_ATTACK or not bool(event.get(ClientCombatState.KEY_HIT, false)):
		return
	var target_id: String = event.get(ClientCombatState.KEY_TARGET_ID, "")
	if target_id.is_empty():
		return
	var attacker_id: String = event[ClientCombatState.KEY_ATTACKER_ID]
	var died: bool = event[ClientCombatState.KEY_TARGET_DIED]
	var is_zombie: bool = not NpcState.is_valid_npc_id(target_id)
	var yaw: float = event[ClientCombatState.KEY_AIM_YAW]
	var fallback: Vector3 = Vector3(-sin(yaw), 0.0, -cos(yaw))
	var target: StyleAActor = _show_hit(target_id, event[ClientCombatState.KEY_POSITION], fallback, is_zombie, died, event.get(ClientCombatState.KEY_DAMAGE))
	if attacker_id == local_player_id:
		var attacker: StyleAActor = _find_actor.call(attacker_id) as StyleAActor
		if attacker != null:
			attacker.seek_swing_contact(_settings.swing_contact_sec)
			_hold_animation(attacker)
		if is_zombie:
			_hold_animation(target)
		_shake(_settings.shake_kill_m if is_zombie and died else _settings.shake_hit_m)


## A zombie attack names the victim. A zombie damage event names the NPC that connected.
func on_zombie_event(event: Dictionary, local_player_id: String) -> void:
	var zombie_id: String = event.get(ZombieNetProtocol.KEY_ZOMBIE_ID, "")
	match event.get(ZombieNetProtocol.KEY_EVENT_TYPE):
		ZombieService.EVENT_ATTACKED:
			var target_id: String = event["target_id"]
			if target_id == local_player_id:
				_show_hit(target_id, _find_position.call(zombie_id), Vector3.ZERO, false, bool(event["target_died"]), event.get("damage"))
				_shake(_settings.shake_hurt_m)
		ZombieService.EVENT_DAMAGED:
			var source_id: String = event["source_id"]
			if NpcState.is_valid_npc_id(source_id):
				_show_hit(zombie_id, _find_position.call(source_id), Vector3.ZERO, true, bool(event["died"]), event.get("damage"))


## The NPC swing message carries only yaw. The owner's wound event confirms a hit on the player.
func on_survival_event(event: Dictionary, local_player_id: String) -> void:
	if event.get("event_type") != SurvivalService.EVENT_PLAYER_WOUNDED or event.get("player_id") != local_player_id:
		return
	var source_id: String = event["source_id"]
	if NpcState.is_valid_npc_id(source_id):
		_show_hit(local_player_id, _find_position.call(source_id), Vector3.ZERO, false, bool(event["died"]), event.get("damage"))
		_shake(_settings.shake_hurt_m)


## The dead mirror row and the lethal attack can arrive in either order.
## A body that takes the place of `from` falls on from where that one is.
func show_fall(actor: StyleAActor, from: StyleAActor = null) -> void:
	if actor == null or not actor.begin_combat_fall(_settings.fall_sec, from):
		return
	var left: float = _settings.fall_sec - actor.combat_fall_sec()
	if left <= 0.0:
		actor.finish_combat_fall()
		return
	_impact_of(actor).fall_left = left
	set_process(true)


func _show_hit(target_id: String, source_position: Variant, fallback_direction: Vector3, recoil: bool, died: bool, damage: Variant) -> StyleAActor:
	var actor: StyleAActor = _find_actor.call(target_id) as StyleAActor
	var target_position: Variant = _find_position.call(target_id)
	var direction: Vector3 = fallback_direction
	if target_position is Vector3 and source_position is Vector3:
		var separation: Vector3 = (target_position as Vector3) - (source_position as Vector3)
		separation.y = 0.0
		if not separation.is_zero_approx():
			direction = separation.normalized()
	if actor != null:
		var impact: ActorImpact = _impact_of(actor)
		impact.flash_left = _settings.flash_sec
		actor.set_combat_flash(_flash)
		if recoil:
			impact.recoil_left = _settings.recoil_sec
			impact.recoil = direction * _settings.recoil_m
			actor.set_combat_offset(impact.recoil)
		if died:
			show_fall(actor)
		set_process(true)
	if target_position is Vector3:
		var point: Vector3 = target_position
		_spawn_burst(point + Vector3.UP * _settings.impact_height_m - direction * _settings.impact_surface_offset_m, direction, died)
		if _settings.damage_numbers_enabled and damage != null:
			_spawn_number(point, float(damage))
	return actor


func _impact_of(actor: StyleAActor) -> ActorImpact:
	var id: int = actor.get_instance_id()
	if not _impacts.has(id):
		var impact: ActorImpact = ActorImpact.new()
		impact.actor = actor
		_impacts[id] = impact
	return _impacts[id]


func _hold_animation(actor: StyleAActor) -> void:
	if actor == null:
		return
	_impact_of(actor).hitstop_left = _settings.hitstop_sec
	actor.set_combat_hitstop(true)
	set_process(true)


func _process(delta: float) -> void:
	for id: int in _impacts.keys():
		var impact: ActorImpact = _impacts[id]
		if not is_instance_valid(impact.actor) or not impact.actor.is_inside_tree():
			if is_instance_valid(impact.actor):
				_clear_impact(impact.actor)
			_impacts.erase(id)
			continue
		_step_impact(impact, delta)
		if impact.flash_left <= 0.0 and impact.recoil_left <= 0.0 and impact.hitstop_left <= 0.0 and impact.fall_left <= 0.0:
			_impacts.erase(id)
	if _shake_left > 0.0:
		_shake_left = maxf(0.0, _shake_left - delta) if _settings.shake_enabled else 0.0
		_apply_shake()
	set_process(not _impacts.is_empty() or _shake_left > 0.0)


func _step_impact(impact: ActorImpact, delta: float) -> void:
	var actor: StyleAActor = impact.actor
	var fall_delta: float = maxf(0.0, delta - impact.hitstop_left)
	if impact.flash_left > 0.0:
		impact.flash_left = maxf(0.0, impact.flash_left - delta)
		if is_zero_approx(impact.flash_left):
			impact.flash_left = 0.0
			actor.set_combat_flash(null)
	if impact.recoil_left > 0.0:
		impact.recoil_left = maxf(0.0, impact.recoil_left - delta)
		actor.set_combat_offset(impact.recoil * (impact.recoil_left / _settings.recoil_sec))
	if impact.hitstop_left > 0.0:
		impact.hitstop_left = maxf(0.0, impact.hitstop_left - delta)
		if is_zero_approx(impact.hitstop_left):
			impact.hitstop_left = 0.0
			actor.set_combat_hitstop(false)
	if impact.fall_left > 0.0 and fall_delta > 0.0:
		actor.advance_combat_fall(minf(impact.fall_left, fall_delta))
		impact.fall_left = maxf(0.0, impact.fall_left - fall_delta)
		if is_zero_approx(impact.fall_left):
			impact.fall_left = 0.0
			actor.finish_combat_fall()


func _clear_impact(actor: StyleAActor) -> void:
	actor.set_combat_flash(null)
	actor.set_combat_offset(Vector3.ZERO)
	actor.set_combat_hitstop(false)
	actor.finish_combat_fall()


func _shake(strength: float) -> void:
	if not _settings.shake_enabled or not is_instance_valid(_camera):
		return
	var remaining: float = _shake_left / _settings.shake_sec
	_shake_strength = maxf(strength, _shake_strength * remaining * remaining)
	_shake_left = _settings.shake_sec
	_apply_shake()
	set_process(true)


func _apply_shake() -> void:
	if not is_instance_valid(_camera):
		return
	var remaining: float = _shake_left / _settings.shake_sec
	var phase: float = TAU * _settings.shake_hz * (_settings.shake_sec - _shake_left)
	var offset: Vector2 = Vector2(cos(phase), sin(phase) * _settings.shake_vertical_ratio)
	offset *= _shake_strength * remaining * remaining
	# Build targeting and movement use the unshaken transform and yaw.
	_camera.h_offset = _camera_base_offset.x + offset.x
	_camera.v_offset = _camera_base_offset.y + offset.y


func _spawn_burst(point: Vector3, direction: Vector3, died: bool) -> void:
	if _settings.burst_pool_size <= 0:
		return
	if _next_burst == _bursts.size():
		var fresh: CPUParticles3D = CPUParticles3D.new()
		fresh.emitting = false
		fresh.one_shot = true
		fresh.explosiveness = 1.0
		fresh.mesh = _shard
		fresh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fresh.lifetime = _settings.shard_lifetime_sec
		fresh.gravity = Vector3.DOWN * _settings.shard_gravity_mps2
		fresh.spread = _settings.shard_spread_deg
		fresh.initial_velocity_min = _settings.shard_speed_min_mps
		fresh.initial_velocity_max = _settings.shard_speed_max_mps
		fresh.particle_flag_align_y = true
		add_child(fresh)
		_bursts.append(fresh)
	var burst: CPUParticles3D = _bursts[_next_burst]
	_next_burst = (_next_burst + 1) % _settings.burst_pool_size
	burst.global_position = point
	burst.direction = (-direction + Vector3.UP * _settings.shard_lift).normalized()
	burst.amount = _settings.lethal_shard_count if died else _settings.shard_count
	var shard_scale: float = _settings.lethal_shard_scale if died else 1.0
	burst.scale_amount_max = shard_scale
	burst.scale_amount_min = shard_scale
	burst.restart()


func _spawn_number(point: Vector3, damage: float) -> void:
	var label: Label3D
	for candidate: Label3D in _numbers:
		if not candidate.visible:
			label = candidate
			break
	if label == null:
		if _numbers.size() >= _settings.damage_number_pool_size:
			return
		label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = _settings.damage_number_font_size
		label.outline_size = _settings.damage_number_outline_size
		label.pixel_size = _settings.damage_number_pixel_size
		add_child(label)
		_numbers.append(label)
	label.global_position = point + Vector3.UP * _settings.damage_number_height_m
	label.modulate = _settings.damage_number_color
	label.outline_modulate = _settings.damage_number_outline_color
	label.text = String.num(damage, 1)
	label.show()
	var tween: Tween = label.create_tween().set_parallel()
	tween.tween_property(label, "global_position:y", label.global_position.y + _settings.damage_number_rise_m, _settings.damage_number_sec)
	tween.tween_property(label, "modulate:a", 0.0, _settings.damage_number_sec)
	tween.tween_property(label, "outline_modulate:a", 0.0, _settings.damage_number_sec)
	tween.chain().tween_callback(label.hide)


func _exit_tree() -> void:
	for impact: ActorImpact in _impacts.values():
		if is_instance_valid(impact.actor):
			_clear_impact(impact.actor)
	_impacts.clear()
	if _shake_left > 0.0:
		_shake_left = 0.0
		_apply_shake()
